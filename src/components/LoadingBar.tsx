type LoadingBarProps = {
  progress: number;
  label?: string;
};

export default function LoadingBar({ progress, label }: LoadingBarProps) {
  const pct = Math.max(0, Math.min(100, Math.round(progress * 100)));

  return (
    <div>
      <div className="mb-2 flex items-center justify-between text-sm">
        <span className="text-muted">{label ?? 'In progress'}</span>
        <span className="font-semibold">{pct}%</span>
      </div>
      <div className="h-2 rounded-full bg-white/40 dark:bg-white/10">
        <div
          className="h-2 rounded-full bg-gradient-to-r from-cyan-400 to-sky-600 transition-all duration-300"
          style={{ width: `${pct}%` }}
        />
      </div>
    </div>
  );
}
