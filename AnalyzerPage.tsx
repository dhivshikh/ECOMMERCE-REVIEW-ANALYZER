import { useEffect, useMemo, useState } from 'react';
import GlassCard from '../components/GlassCard';
import ReviewTable from '../components/ReviewTable';
import { useDebouncedValue } from '../hooks/useDebouncedValue';
import { analyzeText, analyzeUrl } from '../services/api';
import type { SentimentLabel } from '../types';

type AnalyzedRow = {
  review_text: string;
  sentiment: SentimentLabel;
  timestamp?: string;
};

export default function AnalyzerPage() {
  const [url, setUrl] = useState('');
  const [status, setStatus] = useState('Paste a product review URL to begin analysis.');
  const [rows, setRows] = useState<AnalyzedRow[]>([]);
  const [loading, setLoading] = useState(false);

  const [liveText, setLiveText] = useState('');
  const [liveResult, setLiveResult] = useState<string>('Waiting for input...');
  const debouncedLiveText = useDebouncedValue(liveText, 600);

  useEffect(() => {
    if (debouncedLiveText.trim().length < 6) {
      setLiveResult('Type at least 6 characters for real-time sentiment prediction.');
      return;
    }

    const run = async () => {
      try {
        const result = await analyzeText(debouncedLiveText);
        setLiveResult(`Predicted Sentiment: ${result.predicted_sentiment}`);
      } catch (error) {
        setLiveResult((error as Error).message);
      }
    };

    void run();
  }, [debouncedLiveText]);

  const summary = useMemo(() => {
    return rows.reduce(
      (acc, row) => {
        acc[row.sentiment] += 1;
        return acc;
      },
      { Positive: 0, Negative: 0, Neutral: 0 } as Record<SentimentLabel, number>,
    );
  }, [rows]);

  const handleAnalyzeUrl = async () => {
    if (!url) {
      setStatus('Please enter a valid URL.');
      return;
    }

    setLoading(true);
    setStatus('Scraping and analyzing reviews from URL...');

    try {
      const result = await analyzeUrl(url);
      setRows(result.reviews.map((entry) => ({ review_text: entry.review_text, sentiment: entry.predicted_sentiment })));
      setStatus(`Processed ${result.total_reviews} reviews successfully.`);
    } catch (error) {
      setStatus((error as Error).message);
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="space-y-6 pt-8">
      <GlassCard title="URL Review Analyzer" subtitle="Supports Trustpilot, Reddit, blog pages, and review-rich HTML documents.">
        <div className="flex flex-col gap-3 md:flex-row">
          <input
            value={url}
            onChange={(e) => setUrl(e.target.value)}
            placeholder="https://example.com/reviews"
            className="w-full rounded-full border border-white/50 bg-white/50 px-5 py-3 outline-none dark:border-white/20 dark:bg-white/10"
          />
          <button
            type="button"
            onClick={handleAnalyzeUrl}
            disabled={loading}
            className="rounded-full bg-sky-600 px-6 py-3 text-white disabled:opacity-60"
          >
            {loading ? 'Analyzing...' : 'Analyze URL'}
          </button>
        </div>
        <p className="mt-3 text-sm text-muted">{status}</p>
      </GlassCard>

      <GlassCard title="Real-Time Text Sentiment" subtitle="Instant prediction while you type.">
        <textarea
          rows={4}
          value={liveText}
          onChange={(e) => setLiveText(e.target.value)}
          placeholder="Type a customer review and get sentiment in real time..."
          className="w-full rounded-2xl border border-white/50 bg-white/50 p-4 outline-none dark:border-white/20 dark:bg-white/10"
        />
        <p className="mt-3 text-sm text-muted">{liveResult}</p>
      </GlassCard>

      <GlassCard title="Current URL Analysis Snapshot">
        <div className="mb-4 grid gap-3 sm:grid-cols-3">
          <div className="rounded-2xl bg-emerald-500/10 p-4">Positive: {summary.Positive}</div>
          <div className="rounded-2xl bg-rose-500/10 p-4">Negative: {summary.Negative}</div>
          <div className="rounded-2xl bg-slate-500/10 p-4">Neutral: {summary.Neutral}</div>
        </div>
        <ReviewTable rows={rows} />
      </GlassCard>
    </div>
  );
}
