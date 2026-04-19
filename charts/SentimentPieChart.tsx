import { Cell, Pie, PieChart, ResponsiveContainer, Tooltip } from 'recharts';
import type { SentimentLabel } from '../types';

const colorMap: Record<SentimentLabel, string> = {
  Positive: '#22c55e',
  Negative: '#f43f5e',
  Neutral: '#64748b',
};

type Datum = { sentiment: SentimentLabel; count: number };

export default function SentimentPieChart({ data }: { data: Datum[] }) {
  return (
    <div className="h-72 w-full">
      <ResponsiveContainer>
        <PieChart>
          <Pie data={data} dataKey="count" nameKey="sentiment" cx="50%" cy="50%" outerRadius={95}>
            {data.map((entry) => (
              <Cell key={entry.sentiment} fill={colorMap[entry.sentiment]} />
            ))}
          </Pie>
          <Tooltip />
        </PieChart>
      </ResponsiveContainer>
    </div>
  );
}
