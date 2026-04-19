import { useEffect, useMemo, useState } from 'react';
import SentimentBarChart from '../charts/SentimentBarChart';
import SentimentPieChart from '../charts/SentimentPieChart';
import SentimentTrendChart from '../charts/SentimentTrendChart';
import WordCloudChart from '../charts/WordCloudChart';
import GlassCard from '../components/GlassCard';
import ErrorBoundary from '../components/ErrorBoundary';
import ReviewTable from '../components/ReviewTable';
import StatCard from '../components/StatCard';
import { getSentimentSummary } from '../services/api';
import type { SentimentSummaryResponse } from '../types';
import { downloadCsv } from '../utils/csv';

function buildWordCloudData(summary: SentimentSummaryResponse) {
  if (!summary.latest_reviews || !Array.isArray(summary.latest_reviews)) return [];
  
  const stop = new Set(['the', 'and', 'for', 'with', 'this', 'that', 'very', 'was', 'are', 'from', 'have', 'not', 'you']);
  const bucket = new Map<string, number>();

  summary.latest_reviews.forEach((row) => {
    if (!row.review_text) return;
    row.review_text
      .toLowerCase()
      .replace(/[^a-z\s]/g, ' ')
      .split(/\s+/)
      .filter((token) => token.length > 2 && !stop.has(token))
      .forEach((token) => bucket.set(token, (bucket.get(token) ?? 0) + 1));
  });

  return Array.from(bucket.entries())
    .sort((a, b) => b[1] - a[1])
    .slice(0, 80)
    .map(([text, value]) => ({ text, value }));
}

export default function DashboardPage() {
  const [summary, setSummary] = useState<SentimentSummaryResponse | null>(null);
  const [error, setError] = useState<string | null>(null);

  useEffect(() => {
    const load = async () => {
      try {
        const data = await getSentimentSummary(true);
        setSummary(data);
      } catch (err) {
        setError((err as Error).message);
      }
    };

    void load();
  }, []);

  const words = useMemo(() => (summary ? buildWordCloudData(summary) : []), [summary]);

  if (error) {
    return <p className="pt-10 text-sm text-rose-600">{error}</p>;
  }

  if (!summary) {
    return <p className="pt-10 text-sm text-muted">Loading dashboard analytics...</p>;
  }

  const reviewRows = (summary.latest_reviews || []).map((row) => ({
    review_text: row.review_text || '',
    sentiment: row.sentiment || 'Neutral',
    timestamp: row.timestamp || '',
  }));

  return (
    <div className="space-y-6 pt-8">
      <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
        <StatCard label="Total Reviews" value={summary.total_reviews} />
        <StatCard label="Positive" value={summary.positive} accent="from-emerald-500/80 to-green-300/80" />
        <StatCard label="Negative" value={summary.negative} accent="from-rose-500/80 to-orange-400/80" />
        <StatCard label="Neutral" value={summary.neutral} accent="from-slate-600/70 to-slate-300/70" />
      </div>

      <div className="grid gap-4 lg:grid-cols-2">
        <GlassCard title="Sentiment Distribution Pie">
          <ErrorBoundary>
            <SentimentPieChart data={summary.distribution} />
          </ErrorBoundary>
        </GlassCard>
        <GlassCard title="Sentiment Count Bars">
          <ErrorBoundary>
            <SentimentBarChart data={summary.distribution} />
          </ErrorBoundary>
        </GlassCard>
      </div>

      <GlassCard title="Sentiment Trend Over Time">
        <ErrorBoundary>
          <SentimentTrendChart trend={summary.trend} />
        </ErrorBoundary>
      </GlassCard>

      <GlassCard title="Common Word Cloud">
        <ErrorBoundary>
          <WordCloudChart words={words} />
        </ErrorBoundary>
      </GlassCard>

      <GlassCard title="Latest Reviewed Text" subtitle="Exportable review-level sentiment results.">
        <div className="mb-4 flex justify-end">
          <button
            type="button"
            onClick={() => downloadCsv('sentiment_results.csv', reviewRows)}
            className="rounded-full bg-sky-600 px-4 py-2 text-sm font-medium text-white"
          >
            Export Results to CSV
          </button>
        </div>
        <ReviewTable rows={reviewRows} />
      </GlassCard>
    </div>
  );
}
