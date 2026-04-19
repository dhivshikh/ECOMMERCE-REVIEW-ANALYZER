import { useCallback, useEffect, useMemo, useState } from 'react';
import GlassCard from '../components/GlassCard';
import LoadingBar from '../components/LoadingBar';
import { getModelStatus, trainModel } from '../services/api';
import type { ModelMetric } from '../types';

export default function TrainingPage() {
  const [running, setRunning] = useState(false);
  const [progress, setProgress] = useState(0);
  const [message, setMessage] = useState('Checking model status…');
  const [metrics, setMetrics] = useState<ModelMetric[]>([]);
  const [bestModel, setBestModel] = useState<string | null>(null);
  const [apiError, setApiError] = useState<string | null>(null);
  const [modelReady, setModelReady] = useState<boolean | null>(null);

  // ── Poll model status ────────────────────────────────────────────────────
  const refreshStatus = useCallback(async () => {
    try {
      const status = await getModelStatus(true);
      setApiError(null);
      setProgress(status.progress ?? 0);
      setMessage(status.message ?? status.status);
      setBestModel(status.model_name ?? null);
      setModelReady(status.model_trained === true);
      if (status.metrics && status.metrics.length > 0) {
        setMetrics(status.metrics);
      }
    } catch (err) {
      setApiError((err as Error).message);
    }
  }, []);

  useEffect(() => {
    void refreshStatus();
    const interval = setInterval(() => void refreshStatus(), 2_000);
    return () => clearInterval(interval);
  }, [refreshStatus]);

  const sortedMetrics = useMemo(
    () => [...metrics].sort((a, b) => b.mean_accuracy - a.mean_accuracy),
    [metrics],
  );

  // ── Trigger training ────────────────────────────────────────────────────
  const handleTrain = useCallback(async () => {
    setRunning(true);
    setApiError(null);
    setMessage('Starting training pipeline…');
    setProgress(0);

    try {
      const response = await trainModel();
      setBestModel(response.best_model);
      setMessage(response.message);
      // Fetch final status once training call completes
      await refreshStatus();
    } catch (error) {
      const msg = (error as Error).message;
      setMessage(`Training failed: ${msg}`);
      setApiError(msg);
      setProgress(0);
    } finally {
      setRunning(false);
    }
  }, [refreshStatus]);

  const modelStatusLabel =
    modelReady === null
      ? '…'
      : modelReady
        ? '✓ Trained'
        : '✗ Not trained';

  const modelStatusColor =
    modelReady === null
      ? 'text-muted'
      : modelReady
        ? 'text-emerald-600 dark:text-emerald-400'
        : 'text-amber-600 dark:text-amber-400';

  return (
    <div className="space-y-6 pt-8">
      {apiError && (
        <div className="rounded-2xl border border-rose-400/40 bg-rose-500/10 px-5 py-4 text-sm text-rose-700 dark:text-rose-300">
          ⚠ <strong>API error:</strong> {apiError}
          <button
            type="button"
            onClick={() => void refreshStatus()}
            className="ml-4 underline"
          >
            Retry
          </button>
        </div>
      )}

      <GlassCard title="Model Training" subtitle="Cross-validation automatically selects the most accurate model.">
        <LoadingBar progress={progress} label={message} />

        <div className="mt-4 flex flex-wrap items-center gap-3">
          <span className={`text-sm font-medium ${modelStatusColor}`}>
            Model status: {modelStatusLabel}
          </span>
          {bestModel && (
            <span className="text-sm text-muted">
              Best model: <span className="font-medium">{bestModel}</span>
            </span>
          )}
        </div>

        <div className="mt-5 flex flex-wrap items-center gap-3">
          <button
            type="button"
            onClick={() => void handleTrain()}
            disabled={running}
            className="rounded-full bg-sky-600 px-5 py-2.5 text-sm font-medium text-white disabled:opacity-60"
          >
            {running ? 'Training…' : modelReady ? 'Retrain Model' : 'Train Model'}
          </button>
          {running && (
            <p className="text-sm text-muted">Training in progress — this may take 1–3 minutes.</p>
          )}
        </div>
      </GlassCard>

      <GlassCard title="Cross Validation Scores">
        <div className="space-y-3">
          {sortedMetrics.length === 0 ? (
            <p className="text-sm text-muted">Run training to view model performance metrics.</p>
          ) : (
            sortedMetrics.map((metric) => (
              <div key={metric.model} className="rounded-2xl bg-white/40 px-4 py-3 dark:bg-white/5">
                <p className="font-medium">{metric.model}</p>
                <p className="text-sm text-muted">
                  Mean Accuracy: {(metric.mean_accuracy * 100).toFixed(2)}% | Std Dev:{' '}
                  {(metric.sd_accuracy * 100).toFixed(2)}%
                </p>
              </div>
            ))
          )}
        </div>
      </GlassCard>
    </div>
  );
}
