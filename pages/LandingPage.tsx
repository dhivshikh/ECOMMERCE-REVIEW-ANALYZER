import { Link } from 'react-router-dom';
import { motion } from 'framer-motion';
import GlassCard from '../components/GlassCard';

const highlights = [
  'Upload CSV review datasets and train in one click.',
  'Auto-select best model among Naive Bayes, Logistic Regression, and SVM.',
  'Scrape live reviews from URL and view sentiment insights instantly.',
  'Monitor trends with interactive charts, table views, and word cloud analytics.',
];

export default function LandingPage() {
  return (
    <div className="space-y-6 pt-8">
      <motion.section
        initial={{ opacity: 0, y: 20 }}
        animate={{ opacity: 1, y: 0 }}
        transition={{ duration: 0.45 }}
        className="glass-card rounded-[2rem] px-6 py-10 md:px-10"
      >
        <p className="inline-block rounded-full bg-white/60 px-4 py-1 text-xs uppercase tracking-[0.2em] dark:bg-white/10">
          Production ML Analytics
        </p>
        <h1 className="mt-4 max-w-3xl font-display text-4xl font-semibold tracking-tight md:text-6xl">
          SentiMind
        </h1>
        <p className="mt-4 max-w-2xl text-lg text-muted">
          A full-stack intelligence platform that transforms scattered customer opinions into actionable sentiment decisions.
        </p>

        <div className="mt-8 flex flex-wrap gap-3">
          <Link to="/upload" className="rounded-full bg-sky-600 px-6 py-3 text-sm font-medium text-white">
            Start with Dataset Upload
          </Link>
          <Link to="/dashboard" className="rounded-full border border-white/50 bg-white/50 px-6 py-3 text-sm font-medium dark:border-white/20 dark:bg-white/10">
            View Analytics Dashboard
          </Link>
        </div>
      </motion.section>

      <div className="grid gap-4 md:grid-cols-2">
        {highlights.map((item) => (
          <GlassCard key={item}>
            <p className="text-base leading-relaxed text-muted">{item}</p>
          </GlassCard>
        ))}
      </div>
    </div>
  );
}
