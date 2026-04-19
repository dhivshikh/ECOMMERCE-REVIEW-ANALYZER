/**
 * api.ts — Robust API service layer with timeouts, retries, and model-readiness guard
 */

import type { AnalyzeUrlResponse, ModelStatusResponse, SentimentSummaryResponse } from '../types';
import { bustCache, withCache } from '../utils/apiCache';

// ── Config ────────────────────────────────────────────────────────────────────
const RAW = import.meta.env.VITE_API_BASE_URL;
export const API_BASE_URL: string =
  typeof RAW === 'string' && RAW.trim() !== ''
    ? RAW.trim().replace(/\/+$/, '')
    : 'http://localhost:8000';

const DEFAULT_TIMEOUT_MS  = 30_000;   // 30 s
const ANALYSIS_TIMEOUT_MS = 90_000;   // 90 s — Trustpilot multi-page scrape can be slow
const TRAINING_TIMEOUT_MS = 5 * 60_000; // 5 min

// ── Custom error ──────────────────────────────────────────────────────────────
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
  timeoutMs = DEFAULT_TIMEOUT_MS,
): Promise<Response> {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    return await fetch(url, { ...options, signal: controller.signal });
  } catch (err) {
    if ((err as Error).name === 'AbortError') {
      throw new ApiError(`Request timed out after ${timeoutMs / 1000}s`, 0, url);
    }
    throw new ApiError(
      `Cannot reach API at ${API_BASE_URL}. Is the backend running?`,
      0,
      url,
    );
  } finally {
    clearTimeout(timer);
  }
}

// ── Exponential back-off retry ────────────────────────────────────────────────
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
        err instanceof ApiError &&
        (err.status === 0 || err.status === 429 || err.status >= 500);
      if (!isRetryable || attempt === maxAttempts) break;
      const delay = baseDelayMs * Math.pow(2, attempt - 1);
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
      `Server returned non-JSON (status ${response.status})`,
      response.status,
      endpoint,
    );
  }
  if (!response.ok) {
    const message =
      (payload as { message?: string })?.message ??
      `Request failed with status ${response.status}`;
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

// ── Train model ───────────────────────────────────────────────────────────────
export async function trainModel() {
  const endpoint = `${API_BASE_URL}/train-model`;
  const response = await withRetry(
    () => fetchWithTimeout(endpoint, { method: 'POST' }, TRAINING_TIMEOUT_MS),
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
export async function analyzeUrl(url: string, maxReviews = 500) {
  const endpoint = `${API_BASE_URL}/analyze-url`;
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
