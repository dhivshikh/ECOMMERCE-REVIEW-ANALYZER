import ReactWordcloud from 'react-wordcloud';

type WordCloudDatum = {
  text: string;
  value: number;
};

export default function WordCloudChart({ words }: { words: WordCloudDatum[] }) {
  return (
    <div className="h-80 w-full rounded-2xl bg-white/30 p-2 dark:bg-white/5">
      <ReactWordcloud
        words={words}
        options={{
          rotations: 2,
          rotationAngles: [0, 90],
          fontSizes: [18, 52],
          padding: 2,
          deterministic: true,
          colors: ['#0ea5e9', '#22c55e', '#f43f5e', '#334155', '#06b6d4'],
        }}
      />
    </div>
  );
}
