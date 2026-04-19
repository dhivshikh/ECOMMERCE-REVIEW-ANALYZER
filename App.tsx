import { NavLink, Route, Routes, useLocation } from 'react-router-dom';
import { AnimatePresence, motion } from 'framer-motion';
import type { ReactNode } from 'react';
import { useTheme } from './hooks/useTheme';
import LandingPage from './pages/LandingPage';
import UploadPage from './pages/UploadPage';
import TrainingPage from './pages/TrainingPage';
import AnalyzerPage from './pages/AnalyzerPage';
import DashboardPage from './pages/DashboardPage';
import AboutPage from './pages/AboutPage';

const navLinks = [
  { to: '/', label: 'Home' },
  { to: '/upload', label: 'Dataset Upload' },
  { to: '/training', label: 'Model Training' },
  { to: '/analyzer', label: 'URL Analyzer' },
  { to: '/dashboard', label: 'Analytics' },
  { to: '/about', label: 'About' },
];

export default function App() {
  const { theme, toggleTheme } = useTheme();
  const location = useLocation();

  return (
    <div className="min-h-screen pb-8">
      <header className="sticky top-4 z-30 mx-auto mt-4 w-[min(1200px,92%)]">
        <div className="glass-card flex flex-wrap items-center justify-between gap-4 rounded-3xl px-5 py-4">
          <div>
            <p className="font-display text-2xl font-semibold tracking-tight">SentiMind</p>
            <p className="text-sm text-muted">E-Commerce Review Intelligence</p>
          </div>
          <nav className="flex flex-wrap items-center gap-2 text-sm">
            {navLinks.map((link) => (
              <NavLink
                key={link.to}
                to={link.to}
                className={({ isActive }) =>
                  [
                    'rounded-full px-3 py-2 transition-colors',
                    isActive ? 'bg-white/60 text-skyglass-ink dark:bg-white/10 dark:text-white' : 'hover:bg-white/40 dark:hover:bg-white/10',
                  ].join(' ')
                }
              >
                {link.label}
              </NavLink>
            ))}
          </nav>
          <button
            type="button"
            onClick={toggleTheme}
            className="rounded-full border border-white/50 bg-white/50 px-4 py-2 text-sm font-medium dark:border-white/20 dark:bg-white/10"
          >
            {theme === 'light' ? 'Dark Mode' : 'Light Mode'}
          </button>
        </div>
      </header>

      <main className="page-shell">
        <AnimatePresence mode="wait">
          <Routes location={location} key={location.pathname}>
            <Route path="/" element={<FadeWrap><LandingPage /></FadeWrap>} />
            <Route path="/upload" element={<FadeWrap><UploadPage /></FadeWrap>} />
            <Route path="/training" element={<FadeWrap><TrainingPage /></FadeWrap>} />
            <Route path="/analyzer" element={<FadeWrap><AnalyzerPage /></FadeWrap>} />
            <Route path="/dashboard" element={<FadeWrap><DashboardPage /></FadeWrap>} />
            <Route path="/about" element={<FadeWrap><AboutPage /></FadeWrap>} />
          </Routes>
        </AnimatePresence>
      </main>
    </div>
  );
}

function FadeWrap({ children }: { children: ReactNode }) {
  return (
    <motion.div
      initial={{ opacity: 0, y: 12 }}
      animate={{ opacity: 1, y: 0 }}
      exit={{ opacity: 0, y: -8 }}
      transition={{ duration: 0.35, ease: 'easeOut' }}
    >
      {children}
    </motion.div>
  );
}
