suppressPackageStartupMessages({
  library(dplyr)
  library(readr)
  library(jsonlite)
  library(stringr)
  library(e1071)
})

source("preprocess.R")

normalize_sentiment <- function(x) {
  value <- str_to_lower(str_trim(as.character(x)))

  case_when(
    value %in% c("5", "4", "positive", "pos", "good", "great") ~ "Positive",
    value %in% c("1", "2", "negative", "neg", "bad", "poor") ~ "Negative",
    value %in% c("3", "neutral", "mixed", "ok", "average") ~ "Neutral",
    TRUE ~ NA_character_
  )
}

map_rating_to_sentiment <- function(rating_vector) {
  suppressWarnings({
    rating_numeric <- as.numeric(rating_vector)
  })

  case_when(
    is.na(rating_numeric) ~ NA_character_,
    rating_numeric >= 4 ~ "Positive",
    rating_numeric <= 2 ~ "Negative",
    TRUE ~ "Neutral"
  )
}

prepare_dataset_labels <- function(df) {
  names_lower <- tolower(names(df))
  review_col_idx <- which(names_lower == "review_text")
  if (length(review_col_idx) == 0) {
    review_col_idx <- which(names_lower == "review")
  }

  if (length(review_col_idx) == 0) {
    stop("Dataset must include a 'review_text' or 'review' column.")
  }

  review_col <- names(df)[review_col_idx[1]]

  sentiment_col_idx <- which(names_lower == "sentiment")
  rating_col_idx <- which(names_lower == "rating")

  if (length(sentiment_col_idx) > 0) {
    sentiment_col <- names(df)[sentiment_col_idx[1]]
    labels <- normalize_sentiment(df[[sentiment_col]])
  } else if (length(rating_col_idx) > 0) {
    rating_col <- names(df)[rating_col_idx[1]]
    labels <- map_rating_to_sentiment(df[[rating_col]])
  } else {
    stop("Dataset must include either a 'sentiment' column or a 'rating' column.")
  }

  output <- df %>%
    mutate(
      review_text = as.character(.data[[review_col]]),
      sentiment = labels
    ) %>%
    select(review_text, sentiment) %>%
    filter(!is.na(review_text), str_trim(review_text) != "", !is.na(sentiment))

  if (nrow(output) < 30) {
    stop("Dataset is too small after cleaning. Provide at least 30 valid reviews.")
  }

  output
}

safe_load_model <- function(model_path) {
  # Normalize so the path works regardless of working directory at call time
  abs_path <- tryCatch(normalizePath(model_path, winslash = "/", mustWork = FALSE), error = function(e) model_path)

  if (!file.exists(abs_path)) {
    return(NULL)
  }

  bundle <- tryCatch(
    readRDS(abs_path),
    error = function(e) {
      cat(sprintf("[safe_load_model] ERROR reading %s: %s\n", abs_path, conditionMessage(e)))
      NULL
    }
  )

  # Basic sanity check: bundle must be a list with the expected keys
  if (is.null(bundle) || !is.list(bundle) || is.null(bundle$model) || is.null(bundle$vectorizer_bundle)) {
    cat(sprintf("[safe_load_model] WARNING: Model file at %s is present but invalid or incomplete.\n", abs_path))
    return(NULL)
  }

  bundle
}

ensure_history_file <- function(history_path) {
  if (!file.exists(history_path)) {
    dir.create(dirname(history_path), recursive = TRUE, showWarnings = FALSE)
    readr::write_csv(
      tibble(
        timestamp   = character(),
        source      = character(),
        review_text = character(),
        sentiment   = character()
      ),
      history_path
    )
  }
}

append_history <- function(history_path, source, reviews, sentiments) {
  ensure_history_file(history_path)

  new_rows <- tibble(
    timestamp = as.character(Sys.time()),
    source = source,
    review_text = reviews,
    sentiment = sentiments
  )

  suppressWarnings({
    existing <- readr::read_csv(
      history_path, 
      show_col_types = FALSE,
      col_types = readr::cols(.default = readr::col_character())
    )
  })

  combined <- bind_rows(existing, new_rows)
  readr::write_csv(combined, history_path)
}

predict_single_model <- function(model_name, model_obj, feature_matrix) {
  preds <- switch(
    model_name,
    "Naive Bayes"            = predict(model_obj, feature_matrix),
    "Support Vector Machine" = predict(model_obj, feature_matrix),
    stop(paste("Unsupported model:", model_name))
  )
  as.character(preds)
}

resolve_vote <- function(vote_row, fallback_label, lex_pos = 0, lex_neg = 0) {
  vote_table <- sort(table(vote_row), decreasing = TRUE)

  if (length(vote_table) == 0) {
    return(fallback_label)
  }

  if (length(vote_table) == 1 || vote_table[[1]] > vote_table[[2]]) {
    return(names(vote_table)[[1]])
  }

  lex_delta <- lex_pos - lex_neg
  if (lex_delta >= 0.03) {
    return("Positive")
  }

  if (lex_delta <= -0.03) {
    return("Negative")
  }

  fallback_label
}

predict_with_bundle <- function(text_vector, model_bundle) {
  feature_matrix <- vectorize_new_text(text_vector, model_bundle$vectorizer_bundle)

  if (nrow(feature_matrix) == 0) {
    return(character(0))
  }

  model_name <- model_bundle$model_name

  model_set <- model_bundle$models
  if (is.null(model_set) || length(model_set) == 0) {
    model_set <- setNames(list(model_bundle$model), model_name)
  }

  model_preds <- lapply(names(model_set), function(name) {
    predict_single_model(name, model_set[[name]], feature_matrix)
  })
  names(model_preds) <- names(model_set)

  votes <- do.call(cbind, model_preds)
  if (is.null(dim(votes))) {
    votes <- matrix(votes, ncol = 1)
    colnames(votes) <- names(model_set)[1]
  }

  base_preds <- model_preds[[model_name]]
  lex_pos <- if ("LEX_POS" %in% colnames(feature_matrix)) feature_matrix[, "LEX_POS"] else rep(0, nrow(feature_matrix))
  lex_neg <- if ("LEX_NEG" %in% colnames(feature_matrix)) feature_matrix[, "LEX_NEG"] else rep(0, nrow(feature_matrix))

  final_preds <- vapply(seq_len(nrow(votes)), function(i) {
    resolve_vote(votes[i, ], base_preds[[i]], lex_pos[[i]], lex_neg[[i]])
  }, FUN.VALUE = character(1))

  as.character(final_preds)
}

make_error <- function(message, code = 400L) {
  list(error = TRUE, status = code, message = message)
}
