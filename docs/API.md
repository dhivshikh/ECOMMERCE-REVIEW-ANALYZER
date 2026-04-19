# API Documentation

Base URL: `http://localhost:8000`

## Health/Status

### `GET /model-status`
Returns model training state, progress, and metadata.

## Dataset and Training

### `POST /upload-dataset`
Uploads CSV dataset using multipart form-data.

Form field:
- `dataset` (file, required)

Expected CSV columns:
- `review_text`
- `sentiment` OR `rating`

### `POST /train-model`
Runs preprocessing, TF-IDF generation, cross-validation, and trains the best model.

Response includes:
- `best_model`
- `metrics` (accuracy per model)
- `trained_at`

## Inference

### `POST /analyze-text`
Predict sentiment for one review text.

JSON body:
```json
{
  "text": "Great product and very fast shipping"
}
```

### `POST /analyze-url`
Scrape reviews from URL and predict sentiment.

JSON body:
```json
{
  "url": "https://example.com/reviews",
  "max_reviews": 120
}
```

## Analytics

### `GET /sentiment-summary`
Returns aggregated totals, distribution, trend series, and latest reviews.

## Error Model

Error responses follow:
```json
{
  "error": true,
  "status": 400,
  "message": "Descriptive message"
}
```

## Security

- CORS headers applied via Plumber filter
- Basic in-memory IP rate limiting
- Input validation for payloads and URLs
- Structured error responses
