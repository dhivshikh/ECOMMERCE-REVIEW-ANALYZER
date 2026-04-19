# Deployment Guide

## Backend (R Plumber) on Render/Railway

1. Build Docker image:
```bash
docker build -t senti-backend ./backend
```

2. Run container locally:
```bash
docker run -p 8000:8000 --env-file backend/.env.example senti-backend
```

3. Push to GitHub and connect repository to Render or Railway.

4. Configure environment variables:
- `PORT=8000`
- `CORS_ORIGIN=https://your-frontend-domain`
- `RATE_LIMIT_REQUESTS=60`
- `RATE_LIMIT_WINDOW_SEC=60`

5. Start command (if needed):
```bash
Rscript run_api.R
```

## Frontend on Vercel/Netlify

1. Set build root to `frontend/`.
2. Install command:
```bash
npm install
```
3. Build command:
```bash
npm run build
```
4. Publish directory: `frontend/dist`
5. Add env variable:
- `VITE_API_BASE_URL=https://your-backend-domain`

## CORS Note
Set backend `CORS_ORIGIN` to your deployed frontend domain in production.
