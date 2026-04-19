import { useEffect, useMemo, useState } from 'react';
import GlassCard from '../components/GlassCard';
import LoadingBar from '../components/LoadingBar';
import { getModelStatus, trainModel } from '../services/api';
import type { ModelMetric } from '../types';

export default function TrainingPage() {
  const [running, setRunning] = useState(false);
  const [progress, setProgress] = useState(0);
  const [message, setMessage] = useState('Model not trained yet.');
  const [metrics, setMetrics] = useState<ModelMetric[]>([]);
  const [bestModel, setBestModel] = useState<string | null>(null);

  useEffect(() => {
    const interval = setInterval(async () => {
      try {
        const status = await getModelStatus(true);
        setProgress(status.progress ?? 0);
        setMessage(status.message ?? status.status);
        setBestModel(status.model_name);
        if (status.metrics) {
          setMetrics(status.metrics);
        }
      } catch {
        // Polling failures are non-fatal for UX.
      }
    }, 2000);

    return () => clearInterval(interval);
  }, []);

  const sortedMetrics = useMemo(
    () => [...metrics].sort((a, b) => b.mean_accuracy - a.mean_accuracy),
    [metrics],
  );

  const handleTrain = async () => {
    setRunning(true);
    setMessage('Starting training pipeline...');

    try {
      const response = await trainModel();
      setBestModel(response.best_model);
      setMessage(response.message);
      const latestStatus = await getModelStatus(true);
      setProgress(latestStatus.progress);
      if (latestStatus.metrics) {
        setMetrics(latestStatus.metrics);
      }
    } catch (error) {
      setMessage((error as Error).message);
    } finally {
      setRunning(false);
    }
  };

  return (
    <div className="space-y-6 pt-8">
      <GlassCard title="Model Training" subtitle="Cross-validation automatically selects the most accurate model.">
        <LoadingBar progress={progress} label={message} />
        <div className="mt-6 flex flex-wrap items-center gap-3">
          <button
            type="button"
            onClick={handleTrain}
            disabled={running}
            className="rounded-full bg-sky-600 px-5 py-2.5 text-sm font-medium text-white disabled:opacity-60"
          >
            {running ? 'Training...' : 'Train Model'}
          </button>
          <p className="text-sm text-muted">
            Best model: <span className="font-medium text-inherit">{bestModel ?? 'N/A'}</span>
          </p>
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
                  Mean Accuracy: {(metric.mean_accuracy * 100).toFixed(2)}% | Std Dev: {(metric.sd_accuracy * 100).toFixed(2)}%
                </p>
              </div>
            ))
          )}
        </div>
      </GlassCard>
    </div>
  );
}
