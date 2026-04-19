import type { Config } from 'tailwindcss';

export default {
  content: ['./index.html', './src/**/*.{ts,tsx}'],
  darkMode: 'class',
  theme: {
    extend: {
      colors: {
        skyglass: {
          light: '#f3f8ff',
          mid: '#dceafd',
          deep: '#173a5e',
          ink: '#102338',
        },
      },
      fontFamily: {
        display: ['"SF Pro Display"', '"Avenir Next"', '"Helvetica Neue"', 'sans-serif'],
        body: ['"SF Pro Text"', '"Avenir Next"', '"Helvetica Neue"', 'sans-serif'],
      },
      boxShadow: {
        glass: '0 20px 50px rgba(15, 32, 55, 0.14)',
      },
      borderRadius: {
        xl2: '1.25rem',
      },
    },
  },
  plugins: [],
} satisfies Config;
