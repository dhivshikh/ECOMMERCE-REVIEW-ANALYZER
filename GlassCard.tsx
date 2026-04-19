import { motion } from 'framer-motion';
import type { ReactNode } from 'react';

type GlassCardProps = {
  title?: string;
  subtitle?: string;
  className?: string;
  children: ReactNode;
};

export default function GlassCard({ title, subtitle, className, children }: GlassCardProps) {
  return (
    <motion.section
      initial={{ opacity: 0, y: 16 }}
      animate={{ opacity: 1, y: 0 }}
      transition={{ duration: 0.4 }}
      className={[
        'glass-card rounded-3xl p-5 md:p-7',
        className ?? '',
      ].join(' ')}
    >
      {(title || subtitle) && (
        <header className="mb-4">
          {title ? <h2 className="font-display text-2xl font-semibold tracking-tight">{title}</h2> : null}
          {subtitle ? <p className="mt-1 text-sm text-muted">{subtitle}</p> : null}
        </header>
      )}
      {children}
    </motion.section>
  );
}
