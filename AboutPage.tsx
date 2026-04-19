import GlassCard from '../components/GlassCard';

export default function AboutPage() {
  return (
    <div className="space-y-6 pt-8">
      <GlassCard title="About Project" subtitle="Architecture and technology overview.">
        <p className="text-muted">
          E-Commerce Review Sentiment Analyzer is a production-focused full-stack system where an R Plumber API performs NLP
          preprocessing, feature vectorization, multi-model training, and live sentiment inference. A React + TypeScript frontend
          presents model operations and analytics in a modern glassmorphism dashboard.
        </p>
      </GlassCard>

      <GlassCard title="Technology Stack">
        <ul className="space-y-2 text-muted">
          <li>Backend: R, Plumber, text2vec, caret, e1071, tidyverse</li>
          <li>Frontend: React 19, Vite, TypeScript, TailwindCSS, Framer Motion, Recharts</li>
          <li>Deployment: Dockerized backend on Render/Railway and frontend on Vercel/Netlify</li>
        </ul>
      </GlassCard>
    </div>
  );
}
