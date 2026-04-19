import { useCallback, useEffect, useState } from 'react';
import SentimentBarChart from '../charts/SentimentBarChart';
import SentimentPieChart from '../charts/SentimentPieChart';
import SentimentTrendChart from '../charts/SentimentTrendChart';
import GlassCard from '../components/GlassCard';
import ErrorBoundary from '../components/ErrorBoundary';
import ReviewTable from '../components/ReviewTable';
import StatCard from '../components/StatCard';
import { getSentimentSummary } from '../services/api';
import type { SentimentSummaryResponse } from '../types';
import { downloadCsv } from '../utils/csv';

export default function DashboardPage() {
  const [summary, setSummary] = useState<SentimentSummaryResponse | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [loading, setLoading] = useState(true);

  const load = useCallback(async (force = false) => {
    setLoading(true);
    setError(null);
    try {
      const data = await getSentimentSummary(force);
      setSummary(data);
    } catch (err) {
      setError((err as Error).message);
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void load(true);
    // Auto-refresh every 30 s so dashboard stays current
    const interval = setInterval(() => void load(false), 30_000);
    return () => clearInterval(interval);
  }, [load]);

  if (error) {
    return (
      <div className="pt-10 space-y-3">
        <p className="text-sm text-rose-600 dark:text-rose-400">⚠ {error}</p>
        <button
          type="button"
          onClick={() => void load(true)}
          className="rounded-full bg-sky-600 px-4 py-2 text-sm text-white"
        >
          Retry
        </button>
      </div>
    );
  }

  if (loading && !summary) {
    return <p className="pt-10 text-sm text-muted">Loading dashboard analytics…</p>;
  }

  if (!summary) {
    return <p className="pt-10 text-sm text-muted">No data yet. Analyze some reviews first.</p>;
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
