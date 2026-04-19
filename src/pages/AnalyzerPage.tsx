import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import GlassCard from '../components/GlassCard';
import ReviewTable from '../components/ReviewTable';
import { useDebouncedValue } from '../hooks/useDebouncedValue';
import { analyzeText, analyzeUrl, getModelStatus } from '../services/api';
import type { SentimentLabel } from '../types';

type AnalyzedRow = {
  review_text: string;
  sentiment: SentimentLabel;
  timestamp?: string;
};

type ModelCheck = 'checking' | 'ready' | 'not_ready';

export default function AnalyzerPage() {
  const [url, setUrl] = useState('');
  const [status, setStatus] = useState('Paste a product review URL to begin analysis.');
  const [rows, setRows] = useState<AnalyzedRow[]>([]);
  const [loading, setLoading] = useState(false);

  const [liveText, setLiveText] = useState('');
  const [liveResult, setLiveResult] = useState<string>('Waiting for input...');
  const debouncedLiveText = useDebouncedValue(liveText, 700);

  // ── Model readiness gate ──────────────────────────────────────────────────
  const [modelCheck, setModelCheck] = useState<ModelCheck>('checking');
  const modelCheckRef = useRef<ModelCheck>('checking');

  useEffect(() => {
    let cancelled = false;

    const check = async () => {
      try {
        const status = await getModelStatus(true);
        if (!cancelled) {
          const isReady = status.model_trained === true;
          const result: ModelCheck = isReady ? 'ready' : 'not_ready';
          modelCheckRef.current = result;
          setModelCheck(result);
        }
      } catch {
        if (!cancelled) {
          modelCheckRef.current = 'not_ready';
          setModelCheck('not_ready');
        }
      }
    };

    void check();
    return () => { cancelled = true; };
  }, []);

  // ── Real-time text analysis ───────────────────────────────────────────────
  const liveAbortRef = useRef<AbortController | null>(null);

  useEffect(() => {
    if (debouncedLiveText.trim().length < 6) {
      setLiveResult('Type at least 6 characters for real-time sentiment prediction.');
      return;
    }

    if (modelCheckRef.current === 'checking') {
      setLiveResult('Checking model status…');
      return;
    }

    if (modelCheckRef.current === 'not_ready') {
      setLiveResult('⚠ Model not trained. Go to Model Training first.');
      return;
    }

    // Cancel any in-flight debounced request
    liveAbortRef.current?.abort();
    const ctrl = new AbortController();
    liveAbortRef.current = ctrl;

    const run = async () => {
      try {
        setLiveResult('Analyzing…');
        const result = await analyzeText(debouncedLiveText);
        if (!ctrl.signal.aborted) {
          const emoji = result.predicted_sentiment === 'Positive' ? '😊' : result.predicted_sentiment === 'Negative' ? '😞' : '😐';
          setLiveResult(`${emoji} Predicted Sentiment: ${result.predicted_sentiment}`);
        }
      } catch (error) {
        if (!ctrl.signal.aborted) {
          setLiveResult(`Error: ${(error as Error).message}`);
        }
      }
    };

    void run();
    return () => ctrl.abort();
  }, [debouncedLiveText]);

  // ── URL analysis ──────────────────────────────────────────────────────────
  const handleAnalyzeUrl = useCallback(async () => {
    if (!url.trim()) {
      setStatus('Please enter a valid URL.');
      return;
    }

    if (modelCheck === 'not_ready') {
      setStatus('⚠ Model not trained. Please go to the Model Training page first.');
      return;
    }

    if (modelCheck === 'checking') {
      setStatus('Still verifying model status, please wait a moment…');
      return;
    }

    setLoading(true);
    setRows([]);
    setStatus('Scraping and analyzing reviews from URL…');

    try {
      const result = await analyzeUrl(url);
      setRows(
        result.reviews.map((entry) => ({
          review_text: entry.review_text,
          sentiment: entry.predicted_sentiment,
        })),
      );
      setStatus(`✓ Processed ${result.total_reviews} reviews successfully.`);
    } catch (error) {
      setStatus(`✗ ${(error as Error).message}`);
    } finally {
      setLoading(false);
    }
  }, [url, modelCheck]);

  const summary = useMemo(
    () =>
      rows.reduce(
        (acc, row) => {
          acc[row.sentiment] = (acc[row.sentiment] ?? 0) + 1;
          return acc;
        },
        { Positive: 0, Negative: 0, Neutral: 0 } as Record<SentimentLabel, number>,
      ),
    [rows],
  );

  // ── Model not ready banner ────────────────────────────────────────────────
  const modelBanner =
    modelCheck === 'not_ready' ? (
      <div className="rounded-2xl border border-amber-400/40 bg-amber-500/10 px-5 py-4 text-sm text-amber-700 dark:text-amber-300">
        ⚠ <strong>Model not trained yet.</strong> Go to the <strong>Model Training</strong> tab and click <em>Train Model</em> to get started.
      </div>
    ) : modelCheck === 'checking' ? (
      <div className="rounded-2xl border border-sky-400/30 bg-sky-500/10 px-5 py-4 text-sm text-sky-700 dark:text-sky-300">
        Connecting to API and checking model status…
      </div>
    ) : null;

  return (
    <div className="space-y-6 pt-8">
      {modelBanner}

      <GlassCard title="URL Review Analyzer" subtitle="Supports Trustpilot, Reddit, blog pages, and review-rich HTML documents.">
        <div className="flex flex-col gap-3 md:flex-row">
          <input
            value={url}
            onChange={(e) => setUrl(e.target.value)}
            onKeyDown={(e) => e.key === 'Enter' && void handleAnalyzeUrl()}
            placeholder="https://example.com/reviews"
            className="w-full rounded-full border border-white/50 bg-white/50 px-5 py-3 outline-none dark:border-white/20 dark:bg-white/10"
          />
          <button
            type="button"
            onClick={() => void handleAnalyzeUrl()}
            disabled={loading || modelCheck !== 'ready'}
            className="rounded-full bg-sky-600 px-6 py-3 text-white disabled:opacity-60"
          >
            {loading ? 'Analyzing…' : 'Analyze URL'}
          </button>
        </div>
        <p className="mt-3 text-sm text-muted">{status}</p>
      </GlassCard>

      <GlassCard title="Real-Time Text Sentiment" subtitle="Instant prediction while you type.">
        <textarea
          rows={4}
          value={liveText}
          onChange={(e) => setLiveText(e.target.value)}
          placeholder="Type a customer review and get sentiment in real time…"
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
