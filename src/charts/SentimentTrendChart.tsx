import { CartesianGrid, Legend, Line, LineChart, ResponsiveContainer, Tooltip, XAxis, YAxis } from 'recharts';
import type { SentimentLabel } from '../types';

type TrendPoint = {
  date: string;
  Positive?: number;
  Negative?: number;
  Neutral?: number;
};

type ApiTrendPoint = {
  date: string;
  sentiment: SentimentLabel;
  count: number;
};

function toChartData(raw: ApiTrendPoint[]): TrendPoint[] {
  const byDate = new Map<string, TrendPoint>();

  raw.forEach((row) => {
    if (!byDate.has(row.date)) {
      byDate.set(row.date, { date: row.date });
    }
    const entry = byDate.get(row.date)!;
    entry[row.sentiment] = row.count;
  });

  return Array.from(byDate.values());
}

export default function SentimentTrendChart({ trend }: { trend: ApiTrendPoint[] }) {
  const data = toChartData(trend);

  return (
    <div className="h-80 w-full">
      <ResponsiveContainer>
        <LineChart data={data}>
          <CartesianGrid strokeDasharray="3 3" stroke="rgba(148,163,184,0.35)" />
          <XAxis dataKey="date" />
          <YAxis allowDecimals={false} />
          <Tooltip />
          <Legend />
          <Line type="monotone" dataKey="Positive" stroke="#22c55e" strokeWidth={2.2} />
          <Line type="monotone" dataKey="Negative" stroke="#f43f5e" strokeWidth={2.2} />
          <Line type="monotone" dataKey="Neutral" stroke="#64748b" strokeWidth={2.2} />
        </LineChart>
      </ResponsiveContainer>
    </div>
  );
}
