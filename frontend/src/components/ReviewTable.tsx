import type { SentimentLabel } from '../types';

type Row = {
  review_text: string;
  sentiment: SentimentLabel;
  timestamp?: string;
};

export default function ReviewTable({ rows }: { rows: Row[] }) {
  return (
    <div className="overflow-auto rounded-2xl border border-white/40 dark:border-white/10">
      <table className="w-full min-w-[680px] border-collapse text-left text-sm">
        <thead className="bg-white/40 dark:bg-white/5">
          <tr>
            <th className="px-4 py-3 font-medium">Review</th>
            <th className="px-4 py-3 font-medium">Sentiment</th>
            <th className="px-4 py-3 font-medium">Timestamp</th>
          </tr>
        </thead>
        <tbody>
          {rows.map((row, idx) => (
            <tr key={`${row.review_text.slice(0, 12)}-${idx}`} className="border-t border-white/30 dark:border-white/10">
              <td className="px-4 py-3 text-muted">{row.review_text}</td>
              <td className="px-4 py-3">
                <span
                  className={[
                    'rounded-full px-3 py-1 text-xs font-medium',
                    row.sentiment === 'Positive' ? 'bg-emerald-500/20 text-emerald-700 dark:text-emerald-300' : '',
                    row.sentiment === 'Negative' ? 'bg-rose-500/20 text-rose-700 dark:text-rose-300' : '',
                    row.sentiment === 'Neutral' ? 'bg-slate-500/20 text-slate-700 dark:text-slate-300' : '',
                  ].join(' ')}
                >
                  {row.sentiment}
                </span>
              </td>
              <td className="px-4 py-3 text-muted">{row.timestamp ?? '-'}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}
