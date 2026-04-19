# SentiMind

A production-ready full-stack application that trains sentiment models on e-commerce review datasets and serves live review analysis with a modern analytics dashboard.

## Tech Stack

### Backend
- R
- Plumber
- tidyverse, tm, tidytext, stringr, dplyr, caret, e1071, text2vec, wordcloud, rvest, jsonlite

### Frontend
- React 19
- Vite
- TypeScript
- TailwindCSS
- Framer Motion
- Recharts
- React Wordcloud

## Project Structure

```text
backend/
  api.R
  train_model.R
  preprocess.R
  scraper.R
  utils.R
  run_api.R
  install_packages.R
  Dockerfile
  .env.example
  dataset/
    sample_reviews.csv
  data/
frontend/
  package.json
  .env.example
  src/
    components/
    pages/
    charts/
    hooks/
    services/
    utils/
    styles/
    App.tsx
    main.tsx
docs/
  API.md
  DEPLOYMENT.md
```

## Features

- CSV dataset upload (`review_text + rating/sentiment`)
- NLP preprocessing (lowercase, punctuation/number removal, stopword removal, tokenization, stemming)
- Feature extraction with Bag of Words + TF-IDF
- Model training with Naive Bayes, Logistic Regression, and SVM
- Cross-validation model selection and persistence (`sentiment_model.rds`)
- URL scraping with `rvest` and batch sentiment analysis
- Real-time text sentiment prediction
- Dashboard with:
  - total analyzed reviews
  - positive/negative/neutral counts
  - sentiment pie/bar charts
  - sentiment trend chart
  - word cloud
  - review-level sentiment table
- Export results to CSV
- API request caching in frontend
- CORS and basic rate limiting in backend

## Local Setup

## 1. Backend

```bash
cd backend
Rscript install_packages.R
Rscript run_api.R
```

Backend runs at `http://localhost:8000`.

## 2. Frontend

```bash
cd frontend
cp .env.example .env
npm install
npm run dev
```

Frontend runs at `http://localhost:5173`.

## API Endpoints

- `POST /upload-dataset`
- `POST /train-model`
- `POST /analyze-text`
- `POST /analyze-url`
- `GET /model-status`
- `GET /sentiment-summary`

See `docs/API.md` for request/response details.

## Training Flow

1. Upload CSV dataset from Dataset Upload page.
2. Start training from Model Training page.
3. Best model is auto-selected using cross-validation.
4. Model is saved as `backend/dataset/sentiment_model.rds`.

## Deployment

- Frontend: Vercel or Netlify
- Backend: Dockerized Plumber API on Render or Railway

See `docs/DEPLOYMENT.md` for exact steps.
