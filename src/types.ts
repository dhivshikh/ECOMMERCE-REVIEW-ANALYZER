export type SentimentLabel = 'Positive' | 'Negative' | 'Neutral';

export type ModelMetric = {
  model: string;
  fold_scores: number[];
  mean_accuracy: number;
  sd_accuracy: number;
};

export type ModelStatusResponse = {
  error: boolean;
  model_trained: boolean;
  status: string;
  progress: number;
  message: string;
  last_error: string | null;
  model_name: string | null;
  trained_at: string | null;
  metrics: ModelMetric[] | null;
};

export type AnalyzeUrlResponse = {
  error: boolean;
  url: string;
  total_reviews: number;
  sentiment_counts: Array<{ sentiment: SentimentLabel; count: number }>;
  reviews: Array<{ review_text: string; predicted_sentiment: SentimentLabel }>;
};

export type SentimentSummaryResponse = {
  error: boolean;
  total_reviews: number;
  positive: number;
  negative: number;
  neutral: number;
  distribution: Array<{ sentiment: SentimentLabel; count: number }>;
  trend: Array<{ date: string; sentiment: SentimentLabel; count: number }>;
  latest_reviews: Array<{ timestamp: string; source: string; review_text: string; sentiment: SentimentLabel }>;
};
