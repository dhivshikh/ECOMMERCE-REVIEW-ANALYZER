import GlassCard from './GlassCard';

type StatCardProps = {
  label: string;
  value: string | number;
  accent?: string;
};

export default function StatCard({ label, value, accent = 'from-sky-500/70 to-cyan-300/70' }: StatCardProps) {
  return (
    <GlassCard className="overflow-hidden">
      <p className="text-sm uppercase tracking-[0.16em] text-muted">{label}</p>
      <div className="mt-3 flex items-end justify-between">
        <p className="font-display text-4xl font-semibold tracking-tight">{value}</p>
        <div className={`h-2 w-20 rounded-full bg-gradient-to-r ${accent}`} />
      </div>
    </GlassCard>
  );
}
