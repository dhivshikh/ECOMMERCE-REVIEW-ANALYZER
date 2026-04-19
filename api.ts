import { AnalyzeUrlResponse, ModelStatusResponse, SentimentSummaryResponse } from '../types';
import { bustCache, withCache } from '../utils/apiCache';

const API_BASE_URL = import.meta.env.VITE_API_BASE_URL ?? 'http://localhost:8000';

async function parseJson<T>(response: Response): Promise<T> {
  const payload = (await response.json()) as T & { message?: string };

  if (!response.ok) {
    const errorMessage = (payload as { message?: string }).message ?? `Request failed with ${response.status}`;
    throw new Error(errorMessage);
  }

  return payload;
}

export async function uploadDataset(file: File) {
  const formData = new FormData();
  formData.append('dataset', file);

  const response = await fetch(`${API_BASE_URL}/upload-dataset`, {
    method: 'POST',
    body: formData,
  });

  bustCache('model-status');
  return parseJson<{ error: boolean; message: string; rows: number; columns: string[] }>(response);
}

export async function trainModel() {
  const response = await fetch(`${API_BASE_URL}/train-model`, { method: 'POST' });
  bustCache();
  return parseJson<{ error: boolean; message: string; best_model: string }>(response);
}

export async function getModelStatus(force = false) {
  if (force) {
    bustCache('model-status');
  }

  return withCache<ModelStatusResponse>('model-status', 2000, async () => {
    const response = await fetch(`${API_BASE_URL}/model-status`);
    return parseJson<ModelStatusResponse>(response);
  });
}

export async function analyzeText(text: string) {
  const response = await fetch(`${API_BASE_URL}/analyze-text`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ text }),
  });

  bustCache('summary');
  return parseJson<{ error: boolean; predicted_sentiment: string; model: string }>(response);
}

export async function analyzeUrl(url: string, maxReviews = 120) {
  const response = await fetch(`${API_BASE_URL}/analyze-url`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ url, max_reviews: maxReviews }),
  });

  bustCache('summary');
  return parseJson<AnalyzeUrlResponse>(response);
}

export async function getSentimentSummary(force = false) {
  if (force) {
    bustCache('summary');
  }

  return withCache<SentimentSummaryResponse>('summary', 5000, async () => {
    const response = await fetch(`${API_BASE_URL}/sentiment-summary`);
    return parseJson<SentimentSummaryResponse>(response);
  });
}
