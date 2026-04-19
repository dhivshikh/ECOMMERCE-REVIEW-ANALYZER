suppressPackageStartupMessages({
  library(plumber)
  library(jsonlite)
  library(dplyr)
  library(readr)
  library(stringr)
  library(e1071)
  library(httr)
})

source("utils.R")
source("train_model.R")
source("scraper.R")

# ── Absolute, resolved paths (safe regardless of cwd) ────────────────────────
BASE_DIR         <- normalizePath(".", winslash = "/")
DATASET_PATH     <- file.path(BASE_DIR, "dataset", "uploaded_reviews.csv")
BUILTIN_DATASET  <- file.path(BASE_DIR, "dataset", "builtin_training_data.csv")
MODEL_PATH       <- file.path(BASE_DIR, "dataset", "sentiment_model.rds")
HISTORY_PATH     <- file.path(BASE_DIR, "data",    "analysis_history.csv")
LOG_PATH         <- file.path(BASE_DIR, "logs",    "api.log")

# ── Structured logger ─────────────────────────────────────────────────────────
api_log <- function(level = "INFO", endpoint = "", msg = "") {
  line <- sprintf("[%s][%s][%s] %s\n", format(Sys.time(), "%Y-%m-%dT%H:%M:%S"), level, endpoint, msg)
  cat(line)
  tryCatch(
    write(line, file = LOG_PATH, append = TRUE),
    error = function(e) invisible(NULL)   # log write failure is non-fatal
  )
}

# ── Runtime state (in-process; persists across requests) ─────────────────────
runtime_state                    <- new.env(parent = emptyenv())
runtime_state$model_status       <- "not_trained"
runtime_state$last_error         <- NULL
runtime_state$training_progress  <- 0
runtime_state$training_message   <- "Model not trained yet"
runtime_state$rate_limit         <- new.env(parent = emptyenv())

# Pre-load model on startup if the RDS file already exists
startup_bundle <- safe_load_model(MODEL_PATH)
if (!is.null(startup_bundle)) {
  runtime_state$model_status      <- "trained"
  runtime_state$training_progress <- 1
  runtime_state$training_message  <- paste("Model loaded on startup:", startup_bundle$trained_at)
  api_log("INFO", "startup", paste("Pre-loaded model:", startup_bundle$model_name))
} else {
  api_log("INFO", "startup", "No saved model found. Train one via /train-model.")
}

# ── CORS filter ───────────────────────────────────────────────────────────────
#* @filter cors
cors_filter <- function(req, res) {
  allowed_origin <- Sys.getenv("CORS_ORIGIN", "*")
  res$setHeader("Access-Control-Allow-Origin", allowed_origin)
  res$setHeader("Access-Control-Allow-Headers", "Content-Type, Authorization, X-Requested-With")
  res$setHeader("Access-Control-Allow-Methods", "GET,POST,PUT,DELETE,OPTIONS")

  if (req$REQUEST_METHOD == "OPTIONS") {
    res$status <- 200
    return(list(message = "CORS preflight success"))
  }
  plumber::forward()
}

# ── Rate-limit filter ─────────────────────────────────────────────────────────
#* @filter rate_limit
rate_limit_filter <- function(req, res) {
  max_requests   <- as.integer(Sys.getenv("RATE_LIMIT_REQUESTS", "60"))
  window_seconds <- as.numeric(Sys.getenv("RATE_LIMIT_WINDOW_SEC", "60"))
  client         <- if (!is.null(req$REMOTE_ADDR) && req$REMOTE_ADDR != "") req$REMOTE_ADDR else "unknown"

  now <- as.numeric(Sys.time())
  key <- paste0("ip_", client)

  if (!exists(key, envir = runtime_state$rate_limit, inherits = FALSE)) {
    assign(key, numeric(0), envir = runtime_state$rate_limit)
  }

  requests <- get(key, envir = runtime_state$rate_limit, inherits = FALSE)
  requests <- requests[requests > (now - window_seconds)]

  if (length(requests) >= max_requests) {
    api_log("WARN", req$PATH_INFO, paste("Rate limit hit for", client))
    res$status <- 429
    return(make_error("Rate limit exceeded. Try again later.", 429L))
  }

  assign(key, c(requests, now), envir = runtime_state$rate_limit)
  plumber::forward()
}

# ─────────────────────────────────────────────────────────────────────────────
#  HEALTH CHECK  (/health)
# ─────────────────────────────────────────────────────────────────────────────
#* Health check — used by frontend, Docker, and load balancers
#* @get /health
function(res) {
  model_bundle <- safe_load_model(MODEL_PATH)
  res$status   <- 200
  list(
    status       = jsonlite::unbox("ok"),
    timestamp    = jsonlite::unbox(as.character(Sys.time())),
    r_version    = jsonlite::unbox(as.character(R.version$version.string)),
    model_ready  = jsonlite::unbox(!is.null(model_bundle)),
    model_status = jsonlite::unbox(runtime_state$model_status)
  )
}

# ─────────────────────────────────────────────────────────────────────────────
#  UPLOAD DATASET  (/upload-dataset)
# ─────────────────────────────────────────────────────────────────────────────
#* Upload dataset CSV for training
#* @param dataset:file CSV file with review_text + rating/sentiment columns
#* @parser multi
#* @post /upload-dataset
function(req, res, dataset = NULL) {
  api_log("INFO", "/upload-dataset", "Upload request received")

  # Resolve file from multipart
  if (is.null(dataset) && !is.null(req$files) && length(req$files) > 0) {
    dataset <- if (!is.null(req$files$dataset)) req$files$dataset else req$files[[1]]
  }

  # Fallback: raw CSV body
  if (is.null(dataset) && !is.null(req$postBody) && nchar(req$postBody) > 0) {
    content_type <- tolower(as.character(req$HTTP_CONTENT_TYPE %||% ""))
    if (str_detect(content_type, "text/csv|application/csv")) {
      dir.create(dirname(DATASET_PATH), recursive = TRUE, showWarnings = FALSE)
      writeLines(req$postBody, DATASET_PATH, useBytes = TRUE)
      df <- tryCatch(readr::read_csv(DATASET_PATH, show_col_types = FALSE), error = function(e) NULL)
      if (is.null(df)) {
        res$status <- 400
        return(make_error("Uploaded CSV body could not be parsed.", 400L))
      }
      api_log("INFO", "/upload-dataset", paste("CSV body accepted:", nrow(df), "rows"))
      return(list(error = FALSE, message = "Dataset uploaded successfully.", rows = nrow(df), columns = names(df), dataset_path = DATASET_PATH))
    }
  }

  if (is.null(dataset) || is.null(dataset$datapath) || !file.exists(dataset$datapath)) {
    res$status <- 400
    return(make_error("Missing file. Use multipart form-data with field name 'dataset'.", 400L))
  }

  if (!str_detect(tolower(as.character(dataset$name %||% "")), "\\.csv$")) {
    res$status <- 400
    return(make_error("Only CSV files are supported.", 400L))
  }

  dir.create(dirname(DATASET_PATH), recursive = TRUE, showWarnings = FALSE)
  ok <- file.copy(dataset$datapath, DATASET_PATH, overwrite = TRUE)
  if (!ok) {
    res$status <- 500
    return(make_error("Failed to save uploaded file to disk.", 500L))
  }

  df <- tryCatch(readr::read_csv(DATASET_PATH, show_col_types = FALSE), error = function(e) NULL)
  if (is.null(df)) {
    res$status <- 400
    return(make_error("Uploaded CSV could not be parsed.", 400L))
  }

  # Schema validation
  names_lower <- tolower(names(df))
  has_review  <- any(names_lower %in% c("review_text", "review"))
  has_label   <- any(names_lower %in% c("sentiment", "rating"))
  if (!has_review || !has_label) {
    res$status <- 422
    return(make_error(
      paste0(
        "CSV missing required columns. Found: [", paste(names(df), collapse = ", "), "]. ",
        "Need 'review_text' (or 'review') AND 'sentiment' (or 'rating')."
      ), 422L
    ))
  }

  if (nrow(df) < 30) {
    res$status <- 422
    return(make_error(paste("Dataset too small:", nrow(df), "rows. Need at least 30."), 422L))
  }

  api_log("INFO", "/upload-dataset", paste("Saved dataset:", nrow(df), "rows"))
  list(
    error        = FALSE,
    message      = "Dataset uploaded successfully.",
    rows         = nrow(df),
    columns      = names(df),
    dataset_path = DATASET_PATH
  )
}

# ─────────────────────────────────────────────────────────────────────────────
#  TRAIN MODEL  (/train-model)
# ─────────────────────────────────────────────────────────────────────────────
#* Train and persist the best sentiment model
#* @post /train-model
function(req, res) {
  api_log("INFO", "/train-model", "Training request received")

  # Auto-select dataset: prefer an uploaded one, fall back to built-in
  active_dataset <- if (file.exists(DATASET_PATH)) DATASET_PATH else BUILTIN_DATASET

  if (!file.exists(active_dataset)) {
    res$status <- 500
    return(make_error("No dataset available. The built-in training data is missing.", 500L))
  }

  api_log("INFO", "/train-model", paste("Using dataset:", active_dataset))

  # Quick row sanity check
  raw_check <- tryCatch(readr::read_csv(active_dataset, show_col_types = FALSE), error = function(e) NULL)
  if (is.null(raw_check) || nrow(raw_check) < 10) {
    res$status <- 422
    return(make_error("Dataset file is corrupt or has fewer than 10 rows.", 422L))
  }

  runtime_state$model_status      <- "training"
  runtime_state$last_error        <- NULL
  runtime_state$training_progress <- 0
  runtime_state$training_message  <- "Starting training"

  progress_callback <- function(step, progress, message) {
    runtime_state$training_progress <- progress
    runtime_state$training_message  <- message
    api_log("INFO", "/train-model", paste0("[", round(progress * 100), "%] ", message))
  }

  # Ensure output directory exists before training
  dir.create(dirname(MODEL_PATH), recursive = TRUE, showWarnings = FALSE)

  result <- tryCatch(
    train_sentiment_model(active_dataset, MODEL_PATH, progress_callback = progress_callback),
    error = function(e) {
      api_log("ERROR", "/train-model", paste("Training failed:", conditionMessage(e)))
      e
    }
  )

  if (inherits(result, "error")) {
    runtime_state$model_status      <- "failed"
    runtime_state$last_error        <- conditionMessage(result)
    runtime_state$training_progress <- 0
    res$status <- 500
    return(make_error(paste("Model training failed:", conditionMessage(result)), 500L))
  }

  runtime_state$model_status      <- "trained"
  runtime_state$training_progress <- 1
  runtime_state$training_message  <- "Training complete"
  api_log("INFO", "/train-model", paste("Training complete. Best model:", result$model_name))

  list(
    error      = FALSE,
    message    = "Model trained and saved successfully.",
    best_model = result$model_name,
    metrics    = result$metrics,
    trained_at = result$trained_at,
    model_path = MODEL_PATH
  )
}

# ─────────────────────────────────────────────────────────────────────────────
#  ANALYZE TEXT  (/analyze-text)
# ─────────────────────────────────────────────────────────────────────────────
#* Predict sentiment for a single text review
#* @post /analyze-text
function(req, res) {
  model_bundle <- safe_load_model(MODEL_PATH)
  if (is.null(model_bundle)) {
    res$status <- 503
    return(make_error("Model not ready. Please train the model first via /train-model.", 503L))
  }

  body <- tryCatch(jsonlite::fromJSON(req$postBody), error = function(e) NULL)
  if (is.null(body) || is.null(body$text)) {
    res$status <- 400
    return(make_error("Missing 'text' field in JSON body.", 400L))
  }

  text <- str_trim(as.character(body$text))
  if (nchar(text) == 0) {
    res$status <- 400
    return(make_error("Text field cannot be empty.", 400L))
  }

  prediction <- tryCatch(
    predict_with_bundle(text, model_bundle),
    error = function(e) {
      api_log("ERROR", "/analyze-text", paste("Prediction failed:", conditionMessage(e)))
      NULL
    }
  )

  if (is.null(prediction) || length(prediction) == 0) {
    res$status <- 500
    return(make_error("Prediction failed. Check server logs.", 500L))
  }

  tryCatch(
    append_history(HISTORY_PATH, "manual_text", text, prediction),
    error = function(e) api_log("WARN", "/analyze-text", paste("History write failed:", conditionMessage(e)))
  )

  api_log("INFO", "/analyze-text", paste("Predicted:", prediction[[1]]))
  list(
    error               = FALSE,
    input_text          = text,
    predicted_sentiment = prediction[[1]],
    model               = model_bundle$model_name
  )
}

# ─────────────────────────────────────────────────────────────────────────────
#  ANALYZE URL  (/analyze-url)
# ─────────────────────────────────────────────────────────────────────────────
#* Scrape reviews from URL and analyze sentiment
#* @post /analyze-url
function(req, res) {
  model_bundle <- safe_load_model(MODEL_PATH)
  if (is.null(model_bundle)) {
    res$status <- 503
    return(make_error("Model not ready. Please train the model first via /train-model.", 503L))
  }

  body <- tryCatch(jsonlite::fromJSON(req$postBody), error = function(e) NULL)
  if (is.null(body) || is.null(body$url)) {
    res$status <- 400
    return(make_error("Missing 'url' field in JSON body.", 400L))
  }

  url         <- str_trim(as.character(body$url))
  max_reviews <- min(max(as.integer(body$max_reviews %||% 500L), 1L), 1000L)
  api_log("INFO", "/analyze-url", paste("Scraping:", url, "max:", max_reviews))

  scraped <- tryCatch(
    scrape_reviews_from_url(url, max_reviews = max_reviews),
    error = function(e) {
      api_log("ERROR", "/analyze-url", paste("Scrape failed:", conditionMessage(e)))
      structure(list(message = conditionMessage(e)), class = "error")
    }
  )

  if (inherits(scraped, "error")) {
    res$status <- 400
    return(make_error(paste("Failed to scrape URL:", scraped$message), 400L))
  }

  if (length(scraped) == 0) {
    res$status <- 422
    return(make_error("No review-like content found at the provided URL.", 422L))
  }

  preds <- tryCatch(
    predict_with_bundle(scraped, model_bundle),
    error = function(e) {
      api_log("ERROR", "/analyze-url", paste("Prediction failed:", conditionMessage(e)))
      NULL
    }
  )

  if (is.null(preds)) {
    res$status <- 500
    return(make_error("Prediction failed after scraping. Check server logs.", 500L))
  }

  tryCatch(
    append_history(HISTORY_PATH, url, scraped, preds),
    error = function(e) api_log("WARN", "/analyze-url", paste("History write failed:", conditionMessage(e)))
  )

  summary_df         <- as.data.frame(table(preds), stringsAsFactors = FALSE)
  names(summary_df)  <- c("sentiment", "count")

  api_log("INFO", "/analyze-url", paste("Done. Reviews:", length(scraped)))
  list(
    error            = FALSE,
    url              = url,
    total_reviews    = length(scraped),
    sentiment_counts = summary_df,
    reviews          = dplyr::tibble(review_text = scraped, predicted_sentiment = preds)
  )
}

# ─────────────────────────────────────────────────────────────────────────────
#  MODEL STATUS  (/model-status)
# ─────────────────────────────────────────────────────────────────────────────
#* Get model and training status
#* @get /model-status
function() {
  model_bundle <- safe_load_model(MODEL_PATH)

  # Keep runtime_state in sync with actual file presence
  if (!is.null(model_bundle) && runtime_state$model_status == "not_trained") {
    runtime_state$model_status      <- "trained"
    runtime_state$training_progress <- 1
    runtime_state$training_message  <- paste("Model available (loaded from disk):", model_bundle$trained_at)
  }

  list(
    error         = jsonlite::unbox(FALSE),
    model_trained = jsonlite::unbox(!is.null(model_bundle)),
    status        = jsonlite::unbox(runtime_state$model_status),
    progress      = jsonlite::unbox(runtime_state$training_progress),
    message       = jsonlite::unbox(runtime_state$training_message),
    last_error    = if (is.null(runtime_state$last_error)) NULL else jsonlite::unbox(runtime_state$last_error),
    model_name    = if (!is.null(model_bundle)) jsonlite::unbox(model_bundle$model_name) else NULL,
    trained_at    = if (!is.null(model_bundle)) jsonlite::unbox(model_bundle$trained_at) else NULL,
    metrics       = if (!is.null(model_bundle)) model_bundle$metrics else NULL
  )
}

# ─────────────────────────────────────────────────────────────────────────────
#  SENTIMENT SUMMARY  (/sentiment-summary)
# ─────────────────────────────────────────────────────────────────────────────
#* Get aggregated sentiment analytics from historical analyses
#* @get /sentiment-summary
function() {
  empty_response <- list(
    error          = FALSE,
    total_reviews  = 0L,
    positive       = 0L,
    negative       = 0L,
    neutral        = 0L,
    distribution   = data.frame(sentiment = character(0), count = integer(0)),
    trend          = data.frame(date = character(0), sentiment = character(0), count = integer(0)),
    latest_reviews = data.frame()
  )

  tryCatch({
    ensure_history_file(HISTORY_PATH)
    history <- readr::read_csv(HISTORY_PATH, show_col_types = FALSE,
                               col_types = readr::cols(.default = readr::col_character()))

    if (nrow(history) == 0) return(empty_response)

    distribution <- history %>%
      count(sentiment, name = "count") %>%
      mutate(sentiment = as.character(sentiment))

    trend <- history %>%
      mutate(date = as.Date(timestamp)) %>%
      count(date, sentiment, name = "count") %>%
      arrange(date) %>%
      mutate(date = as.character(date))

    latest_reviews <- history %>%
      arrange(desc(timestamp)) %>%
      head(100)

    list(
      error          = jsonlite::unbox(FALSE),
      total_reviews  = jsonlite::unbox(nrow(history)),
      positive       = jsonlite::unbox(sum(history$sentiment == "Positive", na.rm = TRUE)),
      negative       = jsonlite::unbox(sum(history$sentiment == "Negative", na.rm = TRUE)),
      neutral        = jsonlite::unbox(sum(history$sentiment == "Neutral",  na.rm = TRUE)),
      distribution   = distribution,
      trend          = trend,
      latest_reviews = latest_reviews
    )
  }, error = function(e) {
    api_log("ERROR", "/sentiment-summary", paste("Failed:", conditionMessage(e)))
    empty_response
  })
}

# ── null-coalescing operator (base R doesn't have ??) ────────────────────────
`%||%` <- function(a, b) if (!is.null(a)) a else b
