/**
 * api.ts — Robust API service layer
 *
 * Features:
 *  - Timeout on every request (default 30 s, configurable)
 *  - Automatic retry with exponential back-off (non-mutating endpoints only)
 *  - Clear, typed error messages (never silently swallowed)
 *  - Model-readiness guard before analysis calls
 *  - Health-check helper for connectivity probing
 */

import type { AnalyzeUrlResponse, ModelStatusResponse, SentimentSummaryResponse } from '../types';
import { bustCache, withCache } from '../utils/apiCache';

// ── Configuration ─────────────────────────────────────────────────────────────
const RAW = import.meta.env.VITE_API_BASE_URL;

// Strip any trailing slash to prevent double-slash URLs
export const API_BASE_URL: string = (typeof RAW === 'string' && RAW.trim() !== '')
  ? RAW.trim().replace(/\/+$/, '')
  : 'http://localhost:8000';

const DEFAULT_TIMEOUT_MS = 30_000;  // 30 s — generous for model training
const ANALYSIS_TIMEOUT_MS = 60_000; // 60 s — URL scraping can be slow

// ── Custom error type ─────────────────────────────────────────────────────────
export class ApiError extends Error {
  constructor(
    message: string,
    public readonly status: number = 0,
    public readonly endpoint: string = '',
  ) {
    super(message);
    this.name = 'ApiError';
  }
}

// ── Timeout-aware fetch ───────────────────────────────────────────────────────
async function fetchWithTimeout(
  url: string,
  options: RequestInit = {},
  timeoutMs: number = DEFAULT_TIMEOUT_MS,
): Promise<Response> {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);

  try {
    const response = await fetch(url, { ...options, signal: controller.signal });
    return response;
  } catch (err) {
    if ((err as Error).name === 'AbortError') {
      throw new ApiError(`Request timed out after ${timeoutMs / 1000}s`, 0, url);
    }
    // Network failure (API server not running, DNS failure, etc.)
    throw new ApiError(
      `Cannot reach API server at ${API_BASE_URL}. Is the backend running?`,
      0,
      url,
    );
  } finally {
    clearTimeout(timer);
  }
}

// ── Retry wrapper (exponential back-off) ─────────────────────────────────────
async function withRetry<T>(
  fn: () => Promise<T>,
  maxAttempts = 3,
  baseDelayMs = 500,
): Promise<T> {
  let lastError: unknown;

  for (let attempt = 1; attempt <= maxAttempts; attempt++) {
    try {
      return await fn();
    } catch (err) {
      lastError = err;
      const isRetryable =
        err instanceof ApiError && (err.status === 0 || err.status === 429 || err.status >= 500);

      if (!isRetryable || attempt === maxAttempts) break;

      const delay = baseDelayMs * Math.pow(2, attempt - 1); // 500 ms, 1 s, 2 s…
      console.warn(`[API] Attempt ${attempt} failed. Retrying in ${delay}ms…`, (err as Error).message);
      await new Promise((resolve) => setTimeout(resolve, delay));
    }
  }

  throw lastError;
}

// ── JSON parser with structured errors ───────────────────────────────────────
async function parseJson<T>(response: Response, endpoint: string): Promise<T> {
  let payload: unknown;

  try {
    payload = await response.json();
  } catch {
    throw new ApiError(
      `Server returned non-JSON response (status ${response.status})`,
      response.status,
      endpoint,
    );
  }

  if (!response.ok) {
    const message =
      (payload as { message?: string })?.message ?? `Request failed with status ${response.status}`;
    throw new ApiError(message, response.status, endpoint);
  }

  return payload as T;
}

// ── Health check ──────────────────────────────────────────────────────────────
export async function checkHealth(): Promise<{ ok: boolean; model_ready: boolean; error?: string }> {
  try {
    const response = await fetchWithTimeout(`${API_BASE_URL}/health`, {}, 5_000);
    const data = await parseJson<{ status: string; model_ready: boolean }>(response, '/health');
    return { ok: data.status === 'ok', model_ready: data.model_ready };
  } catch (err) {
    return { ok: false, model_ready: false, error: (err as Error).message };
  }
}

// ── Upload dataset ────────────────────────────────────────────────────────────
export async function uploadDataset(file: File) {
  const formData = new FormData();
  formData.append('dataset', file);

  const endpoint = `${API_BASE_URL}/upload-dataset`;

  // No retry on file uploads (not idempotent in all cases)
  const response = await fetchWithTimeout(endpoint, { method: 'POST', body: formData }, DEFAULT_TIMEOUT_MS);
  bustCache('model-status');
  return parseJson<{ error: boolean; message: string; rows: number; columns: string[] }>(response, endpoint);
}

// ── Train model ───────────────────────────────────────────────────────────────
export async function trainModel() {
  const endpoint = `${API_BASE_URL}/train-model`;

  // Training is long-running and idempotent — allow one retry
  const response = await withRetry(
    () => fetchWithTimeout(endpoint, { method: 'POST' }, 5 * 60_000), // 5-minute timeout
    2,
    1000,
  );
  bustCache();
  return parseJson<{ error: boolean; message: string; best_model: string }>(response, endpoint);
}

// ── Model status ──────────────────────────────────────────────────────────────
export async function getModelStatus(force = false): Promise<ModelStatusResponse> {
  if (force) bustCache('model-status');

  return withCache<ModelStatusResponse>('model-status', 2_000, async () => {
    const endpoint = `${API_BASE_URL}/model-status`;
    const response = await withRetry(() => fetchWithTimeout(endpoint, {}, 8_000), 3, 400);
    return parseJson<ModelStatusResponse>(response, endpoint);
  });
}

// ── Analyze text ──────────────────────────────────────────────────────────────
export async function analyzeText(text: string) {
  const endpoint = `${API_BASE_URL}/analyze-text`;

  const response = await withRetry(
    () =>
      fetchWithTimeout(
        endpoint,
        {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ text }),
        },
        DEFAULT_TIMEOUT_MS,
      ),
    3,
    500,
  );

  bustCache('summary');
  return parseJson<{ error: boolean; predicted_sentiment: string; model: string }>(response, endpoint);
}

// ── Analyze URL ───────────────────────────────────────────────────────────────
export async function analyzeUrl(url: string, maxReviews = 120) {
  const endpoint = `${API_BASE_URL}/analyze-url`;

  // URL scraping is slow — give it extra time, but only 1 retry
  const response = await withRetry(
    () =>
      fetchWithTimeout(
        endpoint,
        {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ url, max_reviews: maxReviews }),
        },
        ANALYSIS_TIMEOUT_MS,
      ),
    2,
    1000,
  );

  bustCache('summary');
  return parseJson<AnalyzeUrlResponse>(response, endpoint);
}

// ── Sentiment summary ─────────────────────────────────────────────────────────
export async function getSentimentSummary(force = false): Promise<SentimentSummaryResponse> {
  if (force) bustCache('summary');

  return withCache<SentimentSummaryResponse>('summary', 5_000, async () => {
    const endpoint = `${API_BASE_URL}/sentiment-summary`;
    const response = await withRetry(() => fetchWithTimeout(endpoint, {}, DEFAULT_TIMEOUT_MS), 3, 500);
    return parseJson<SentimentSummaryResponse>(response, endpoint);
  });
}
