suppressPackageStartupMessages({
  library(caret)
  library(dplyr)
  library(e1071)
  library(readr)
})

source("preprocess.R")
source("utils.R")

compute_accuracy <- function(y_true, y_pred) {
  mean(as.character(y_true) == as.character(y_pred))
}

# ── Cross-validate Naive Bayes and SVM only ───────────────────────────────────
cross_validate_models <- function(x_matrix, y_factor, folds = 5L) {
  set.seed(42)
  fold_indices <- caret::createFolds(y_factor, k = folds, returnTrain = FALSE)

  model_names <- c("Naive Bayes", "Support Vector Machine")
  fold_scores <- lapply(model_names, function(x) numeric(length(fold_indices)))
  names(fold_scores) <- model_names

  for (fold_i in seq_along(fold_indices)) {
    valid_idx <- fold_indices[[fold_i]]
    train_idx <- setdiff(seq_len(nrow(x_matrix)), valid_idx)

    x_train <- x_matrix[train_idx, , drop = FALSE]
    y_train  <- y_factor[train_idx]
    x_valid  <- x_matrix[valid_idx, , drop = FALSE]
    y_valid  <- y_factor[valid_idx]

    # ── Naive Bayes ──────────────────────────────────────────
    nb_model  <- e1071::naiveBayes(x = x_train, y = y_train)
    nb_pred   <- predict(nb_model, x_valid)
    fold_scores[["Naive Bayes"]][fold_i] <- compute_accuracy(y_valid, nb_pred)

    # ── Support Vector Machine (linear kernel) ───────────────
    svm_model  <- e1071::svm(x = x_train, y = y_train, kernel = "linear")
    svm_pred   <- predict(svm_model, x_valid)
    fold_scores[["Support Vector Machine"]][fold_i] <- compute_accuracy(y_valid, svm_pred)
  }

  metrics <- lapply(names(fold_scores), function(model_name) {
    scores <- fold_scores[[model_name]]
    list(
      model         = model_name,
      fold_scores   = unname(scores),
      mean_accuracy = unname(mean(scores)),
      sd_accuracy   = unname(sd(scores))
    )
  })

  metrics_df <- bind_rows(lapply(metrics, as.data.frame))

  # Prefer SVM when it achieves >= 75% accuracy, otherwise pick highest
  svm_idx <- which(metrics_df$model == "Support Vector Machine")
  best_model <-
    if (length(svm_idx) > 0 && metrics_df$mean_accuracy[svm_idx[1]] >= 0.75)
      "Support Vector Machine"
    else
      metrics_df$model[which.max(metrics_df$mean_accuracy)][1]

  list(best_model = best_model, metrics = metrics)
}

# ── Train a single final model ────────────────────────────────────────────────
train_final_model <- function(model_name, x_matrix, y_factor) {
  if (model_name == "Naive Bayes") {
    return(e1071::naiveBayes(x = x_matrix, y = y_factor))
  }
  if (model_name == "Support Vector Machine") {
    return(e1071::svm(x = x_matrix, y = y_factor, kernel = "linear", probability = TRUE))
  }
  stop(paste("Unsupported model:", model_name))
}

# ── Train both models on the full dataset ─────────────────────────────────────
train_all_models <- function(x_matrix, y_factor) {
  list(
    "Naive Bayes"             = train_final_model("Naive Bayes",             x_matrix, y_factor),
    "Support Vector Machine"  = train_final_model("Support Vector Machine",  x_matrix, y_factor)
  )
}

# ── Main entry point ──────────────────────────────────────────────────────────
train_sentiment_model <- function(dataset_path, model_path, progress_callback = NULL) {
  if (!file.exists(dataset_path)) {
    stop("Dataset file does not exist.")
  }

  update_progress <- function(step, progress, message) {
    if (!is.null(progress_callback) && is.function(progress_callback)) {
      progress_callback(step = step, progress = progress, message = message)
    }
  }

  update_progress("load_dataset", 0.1, "Loading dataset")
  raw_df <- tryCatch(
    readr::read_csv(dataset_path, show_col_types = FALSE),
    error = function(e) stop(paste("Cannot read dataset CSV:", conditionMessage(e)))
  )

  if (nrow(raw_df) == 0) stop("Dataset is empty (0 rows).")

  update_progress("prepare_labels", 0.25, "Validating columns and labels")
  prepared_df <- tryCatch(
    prepare_dataset_labels(raw_df),
    error = function(e) stop(paste("Label preparation failed:", conditionMessage(e)))
  )

  if (nrow(prepared_df) < 30) {
    stop(paste("Only", nrow(prepared_df), "valid rows after cleaning. Need at least 30."))
  }

  update_progress("vectorize", 0.55, "Building TF-IDF feature matrix")
  vectorizer_bundle <- tryCatch(
    create_vectorizer_bundle(prepared_df$review_text),
    error = function(e) stop(paste("Vectorization failed:", conditionMessage(e)))
  )
  feature_matrix <- tryCatch(
    vectorize_new_text(prepared_df$review_text, vectorizer_bundle),
    error = function(e) stop(paste("Feature extraction failed:", conditionMessage(e)))
  )

  if (nrow(feature_matrix) == 0 || ncol(feature_matrix) == 0) {
    stop("Feature matrix is empty — vocabulary too sparse. Add more training data.")
  }

  y_factor <- factor(prepared_df$sentiment, levels = c("Negative", "Neutral", "Positive"))

  update_progress("cross_validation", 0.75, "Cross-validating Naive Bayes and SVM")
  cv_result <- tryCatch(
    cross_validate_models(feature_matrix, y_factor, folds = 5L),
    error = function(e) stop(paste("Cross-validation failed:", conditionMessage(e)))
  )

  update_progress("fit_models", 0.90, paste("Training final models (best:", cv_result$best_model, ")"))
  all_models <- tryCatch(
    train_all_models(feature_matrix, y_factor),
    error = function(e) stop(paste("Final model training failed:", conditionMessage(e)))
  )

  if (is.null(all_models[[cv_result$best_model]])) {
    stop(paste("Best model", cv_result$best_model, "was not found after training."))
  }

  model_bundle <- list(
    model_name        = cv_result$best_model,
    model             = all_models[[cv_result$best_model]],
    models            = all_models,
    vectorizer_bundle = vectorizer_bundle,
    preprocess        = list(apply_stemming = TRUE),
    metrics           = cv_result$metrics,
    trained_at        = as.character(Sys.time())
  )

  # Atomic save
  dir.create(dirname(model_path), recursive = TRUE, showWarnings = FALSE)
  tmp_path <- paste0(model_path, ".tmp", as.integer(Sys.time()))
  tryCatch({
    saveRDS(model_bundle, tmp_path)
    file.rename(tmp_path, model_path)
  }, error = function(e) {
    if (file.exists(tmp_path)) file.remove(tmp_path)
    stop(paste("Failed to save model to disk:", conditionMessage(e)))
  })

  update_progress("done", 1.0, "Training complete")
  model_bundle
}
