suppressPackageStartupMessages({
  library(plumber)
  library(jsonlite)
  library(dplyr)
  library(readr)
  library(stringr)
  library(e1071)
  library(nnet)
})

source("utils.R")
source("train_model.R")
source("scraper.R")

DATASET_PATH <- "dataset/uploaded_reviews.csv"
MODEL_PATH <- "dataset/sentiment_model.rds"
HISTORY_PATH <- "data/analysis_history.csv"

runtime_state <- new.env(parent = emptyenv())
runtime_state$model_status <- "not_trained"
runtime_state$last_error <- NULL
runtime_state$training_progress <- 0
runtime_state$training_message <- "Model not trained yet"
runtime_state$rate_limit <- new.env(parent = emptyenv())

#* @filter cors
cors_filter <- function(req, res) {
  allowed_origin <- Sys.getenv("CORS_ORIGIN", "*")
  res$setHeader("Access-Control-Allow-Origin", allowed_origin)
  res$setHeader("Access-Control-Allow-Headers", "Content-Type, Authorization")
  res$setHeader("Access-Control-Allow-Methods", "GET,POST,OPTIONS")

  if (req$REQUEST_METHOD == "OPTIONS") {
    res$status <- 200
    return(list(message = "CORS preflight success"))
  }

  plumber::forward()
}

#* @filter rate_limit
rate_limit_filter <- function(req, res) {
  max_requests <- as.integer(Sys.getenv("RATE_LIMIT_REQUESTS", "60"))
  window_seconds <- as.numeric(Sys.getenv("RATE_LIMIT_WINDOW_SEC", "60"))

  client <- req$REMOTE_ADDR
  if (is.null(client) || client == "") {
    client <- "unknown"
  }

  now <- as.numeric(Sys.time())
  key <- paste0("ip_", client)

  if (!exists(key, envir = runtime_state$rate_limit, inherits = FALSE)) {
    assign(key, numeric(0), envir = runtime_state$rate_limit)
  }

  requests <- get(key, envir = runtime_state$rate_limit, inherits = FALSE)
  requests <- requests[requests > (now - window_seconds)]

  if (length(requests) >= max_requests) {
    res$status <- 429
    return(make_error("Rate limit exceeded. Try again later.", 429L))
  }

  requests <- c(requests, now)
  assign(key, requests, envir = runtime_state$rate_limit)

  plumber::forward()
}

#* Upload dataset CSV for training
#* @param dataset:file CSV file with review_text + rating/sentiment columns
#* @parser multi
#* @post /upload-dataset
function(req, res, dataset = NULL) {
  if (is.null(dataset) && !is.null(req$files) && length(req$files) > 0) {
    if (!is.null(req$files$dataset)) {
      dataset <- req$files$dataset
    } else {
      dataset <- req$files[[1]]
    }
  }

  if (is.null(dataset) && !is.null(req$postBody) && nchar(req$postBody) > 0) {
    content_type <- ""
    if (!is.null(req$HTTP_CONTENT_TYPE)) {
      content_type <- tolower(as.character(req$HTTP_CONTENT_TYPE))
    }
    if (str_detect(content_type, "text/csv") || str_detect(content_type, "application/csv")) {
      dir.create(dirname(DATASET_PATH), recursive = TRUE, showWarnings = FALSE)
      writeLines(req$postBody, DATASET_PATH, useBytes = TRUE)

      df <- tryCatch(
        readr::read_csv(DATASET_PATH, show_col_types = FALSE),
        error = function(e) NULL
      )

      if (is.null(df)) {
        res$status <- 400
        return(make_error("Uploaded CSV body could not be parsed.", 400L))
      }

      return(list(
        error = FALSE,
        message = "Dataset uploaded successfully.",
        rows = nrow(df),
        columns = names(df),
        dataset_path = DATASET_PATH
      ))
    }
  }

  if (is.null(dataset) || is.null(dataset$datapath) || !file.exists(dataset$datapath)) {
    res$status <- 400
    return(make_error("Missing file input. Use multipart form-data with field name 'dataset'.", 400L))
  }

  if (!str_detect(tolower(dataset$name), "\\.csv$")) {
    res$status <- 400
    return(make_error("Only CSV files are supported.", 400L))
  }

  dir.create(dirname(DATASET_PATH), recursive = TRUE, showWarnings = FALSE)
  file.copy(dataset$datapath, DATASET_PATH, overwrite = TRUE)

  df <- tryCatch(
    readr::read_csv(DATASET_PATH, show_col_types = FALSE),
    error = function(e) NULL
  )

  if (is.null(df)) {
    res$status <- 400
    return(make_error("Uploaded CSV could not be parsed.", 400L))
  }

  list(
    error = FALSE,
    message = "Dataset uploaded successfully.",
    rows = nrow(df),
    columns = names(df),
    dataset_path = DATASET_PATH
  )
}

#* Train and persist the best sentiment model
#* @post /train-model
function(req, res) {
  if (!file.exists(DATASET_PATH)) {
    res$status <- 400
    return(make_error("No dataset found. Upload a dataset first.", 400L))
  }

  runtime_state$model_status <- "training"
  runtime_state$last_error <- NULL
  runtime_state$training_progress <- 0
  runtime_state$training_message <- "Starting training"

  progress_callback <- function(step, progress, message) {
    runtime_state$training_progress <- progress
    runtime_state$training_message <- message
  }

  result <- tryCatch(
    train_sentiment_model(DATASET_PATH, MODEL_PATH, progress_callback = progress_callback),
    error = function(e) e
  )

  if (inherits(result, "error")) {
    runtime_state$model_status <- "failed"
    runtime_state$last_error <- result$message
    res$status <- 500
    return(make_error(paste("Model training failed:", result$message), 500L))
  }

  runtime_state$model_status <- "trained"
  runtime_state$training_progress <- 1
  runtime_state$training_message <- "Training complete"

  list(
    error = FALSE,
    message = "Model trained successfully.",
    best_model = result$model_name,
    metrics = result$metrics,
    trained_at = result$trained_at,
    model_path = MODEL_PATH
  )
}

#* Predict sentiment for a single text review
#* @post /analyze-text
function(req, res) {
  model_bundle <- safe_load_model(MODEL_PATH)
  if (is.null(model_bundle)) {
    res$status <- 400
    return(make_error("Model not trained. Please train the model first.", 400L))
  }

  body <- tryCatch(jsonlite::fromJSON(req$postBody), error = function(e) NULL)
  if (is.null(body) || is.null(body$text)) {
    res$status <- 400
    return(make_error("Missing 'text' in JSON body.", 400L))
  }

  text <- as.character(body$text)
  if (str_trim(text) == "") {
    res$status <- 400
    return(make_error("Text cannot be empty.", 400L))
  }

  prediction <- predict_with_bundle(text, model_bundle)

  append_history(HISTORY_PATH, "manual_text", text, prediction)

  list(
    error = FALSE,
    input_text = text,
    predicted_sentiment = prediction[[1]],
    model = model_bundle$model_name
  )
}

#* Scrape reviews from URL and analyze sentiment
#* @post /analyze-url
function(req, res) {
  model_bundle <- safe_load_model(MODEL_PATH)
  if (is.null(model_bundle)) {
    res$status <- 400
    return(make_error("Model not trained. Please train the model first.", 400L))
  }

  body <- tryCatch(jsonlite::fromJSON(req$postBody), error = function(e) NULL)
  if (is.null(body) || is.null(body$url)) {
    res$status <- 400
    return(make_error("Missing 'url' in JSON body.", 400L))
  }

  max_reviews <- if (!is.null(body$max_reviews)) as.integer(body$max_reviews) else 100L
  max_reviews <- min(max(max_reviews, 1L), 300L)

  scraped <- tryCatch(
    scrape_reviews_from_url(as.character(body$url), max_reviews = max_reviews),
    error = function(e) e
  )

  if (inherits(scraped, "error")) {
    res$status <- 400
    return(make_error(paste("Failed to scrape URL:", scraped$message), 400L))
  }

  preds <- predict_with_bundle(scraped, model_bundle)
  append_history(HISTORY_PATH, as.character(body$url), scraped, preds)

  summary <- as.data.frame(table(preds), stringsAsFactors = FALSE)
  names(summary) <- c("sentiment", "count")

  list(
    error = FALSE,
    url = as.character(body$url),
    total_reviews = length(scraped),
    sentiment_counts = summary,
    reviews = dplyr::tibble(review_text = scraped, predicted_sentiment = preds)
  )
}

#* Get model and training status
#* @get /model-status
function() {
  model_bundle <- safe_load_model(MODEL_PATH)

  list(
    error = FALSE,
    model_trained = !is.null(model_bundle),
    status = runtime_state$model_status,
    progress = runtime_state$training_progress,
    message = runtime_state$training_message,
    last_error = runtime_state$last_error,
    model_name = if (!is.null(model_bundle)) model_bundle$model_name else NULL,
    trained_at = if (!is.null(model_bundle)) model_bundle$trained_at else NULL,
    metrics = if (!is.null(model_bundle)) model_bundle$metrics else NULL
  )
}

#* Get aggregated sentiment analytics from historical analyses
#* @get /sentiment-summary
function() {
  ensure_history_file(HISTORY_PATH)
  history <- readr::read_csv(HISTORY_PATH, show_col_types = FALSE)

  if (nrow(history) == 0) {
    return(list(
      error = FALSE,
      total_reviews = 0,
      positive = 0,
      negative = 0,
      neutral = 0,
      distribution = data.frame(sentiment = character(), count = integer()),
      trend = data.frame(date = character(), sentiment = character(), count = integer()),
      latest_reviews = data.frame()
    ))
  }

  distribution <- history %>%
    count(sentiment, name = "count") %>%
    mutate(sentiment = as.character(sentiment))

  trend <- history %>%
    mutate(date = as.Date(timestamp)) %>%
    count(date, sentiment, name = "count") %>%
    arrange(date)

  latest_reviews <- history %>%
    mutate(timestamp = as.POSIXct(timestamp, tz = "UTC")) %>%
    arrange(desc(timestamp)) %>%
    head(100)

  list(
    error = jsonlite::unbox(FALSE),
    total_reviews = jsonlite::unbox(nrow(history)),
    positive = jsonlite::unbox(sum(history$sentiment == "Positive")),
    negative = jsonlite::unbox(sum(history$sentiment == "Negative")),
    neutral = jsonlite::unbox(sum(history$sentiment == "Neutral")),
    distribution = distribution,
    trend = trend,
    latest_reviews = latest_reviews
  )
}
