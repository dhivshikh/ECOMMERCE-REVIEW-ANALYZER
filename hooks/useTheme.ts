import { useEffect, useState } from 'react';

type ThemeMode = 'light' | 'dark';

const STORAGE_KEY = 'senti-theme-mode';

export function useTheme() {
  const [theme, setTheme] = useState<ThemeMode>(() => {
    const fromStorage = window.localStorage.getItem(STORAGE_KEY) as ThemeMode | null;
    if (fromStorage === 'light' || fromStorage === 'dark') {
      return fromStorage;
    }
    return window.matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light';
  });

  useEffect(() => {
    document.documentElement.classList.toggle('dark', theme === 'dark');
    window.localStorage.setItem(STORAGE_KEY, theme);
  }, [theme]);

  return {
    theme,
    toggleTheme: () => setTheme((prev) => (prev === 'light' ? 'dark' : 'light')),
  };
}
