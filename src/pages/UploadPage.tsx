import { useRef, useState } from 'react';
import GlassCard from '../components/GlassCard';
import { uploadDataset } from '../services/api';

export default function UploadPage() {
  const [file, setFile] = useState<File | null>(null);
  const [loading, setLoading] = useState(false);
  const [message, setMessage] = useState('Drop your CSV to begin.');
  const inputRef = useRef<HTMLInputElement>(null);

  const onUpload = async () => {
    if (!file) {
      setMessage('Please choose a CSV file first.');
      return;
    }

    setLoading(true);
    setMessage('Uploading dataset...');

    try {
      const result = await uploadDataset(file);
      setMessage(`${result.message} Rows detected: ${result.rows}`);
    } catch (error) {
      setMessage((error as Error).message);
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="space-y-6 pt-8">
      <GlassCard title="Dataset Upload" subtitle="Provide a CSV with review_text and sentiment or rating columns.">
        <div
          className="rounded-3xl border-2 border-dashed border-white/50 bg-white/30 p-10 text-center dark:border-white/20 dark:bg-white/5"
          onDragOver={(e) => e.preventDefault()}
          onDrop={(e) => {
            e.preventDefault();
            const dropped = e.dataTransfer.files?.[0];
            if (dropped) {
              setFile(dropped);
              setMessage(`Selected: ${dropped.name}`);
            }
          }}
        >
          <p className="text-lg">Drag and drop dataset CSV here</p>
          <p className="mt-2 text-sm text-muted">or click to browse local files</p>
          <input
            ref={inputRef}
            type="file"
            accept=".csv"
            className="hidden"
            onChange={(e) => {
              const picked = e.target.files?.[0] ?? null;
              setFile(picked);
              if (picked) {
                setMessage(`Selected: ${picked.name}`);
              }
            }}
          />
          <button
            type="button"
            onClick={() => inputRef.current?.click()}
            className="mt-5 rounded-full bg-white/70 px-5 py-2 text-sm font-medium dark:bg-white/10"
          >
            Browse CSV
          </button>
        </div>

        <div className="mt-6 flex flex-wrap items-center gap-3">
          <button
            type="button"
            disabled={loading || !file}
            onClick={onUpload}
            className="rounded-full bg-sky-600 px-5 py-2.5 text-sm font-medium text-white disabled:opacity-50"
          >
            {loading ? 'Uploading...' : 'Upload Dataset'}
          </button>
          <p className="text-sm text-muted">{message}</p>
        </div>
      </GlassCard>
    </div>
  );
}
