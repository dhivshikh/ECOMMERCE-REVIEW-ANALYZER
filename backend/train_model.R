suppressPackageStartupMessages({
  library(caret)
  library(dplyr)
  library(e1071)
  library(nnet)
  library(readr)
})

source("preprocess.R")
source("utils.R")

compute_accuracy <- function(y_true, y_pred) {
  mean(as.character(y_true) == as.character(y_pred))
}

cross_validate_models <- function(x_matrix, y_factor, folds = 5L) {
  set.seed(42)
  fold_indices <- caret::createFolds(y_factor, k = folds, returnTrain = FALSE)

  model_names <- c("Naive Bayes", "Logistic Regression", "Support Vector Machine")
  fold_scores <- lapply(model_names, function(x) numeric(length(fold_indices)))
  names(fold_scores) <- model_names

  for (fold_i in seq_along(fold_indices)) {
    valid_idx <- fold_indices[[fold_i]]
    train_idx <- setdiff(seq_len(nrow(x_matrix)), valid_idx)

    x_train <- x_matrix[train_idx, , drop = FALSE]
    y_train <- y_factor[train_idx]
    x_valid <- x_matrix[valid_idx, , drop = FALSE]
    y_valid <- y_factor[valid_idx]

    nb_model <- e1071::naiveBayes(x = x_train, y = y_train)
    nb_pred <- predict(nb_model, x_valid)
    fold_scores[["Naive Bayes"]][fold_i] <- compute_accuracy(y_valid, nb_pred)

    logistic_df <- as.data.frame(x_train)
    logistic_df$sentiment <- y_train
    logistic_model <- nnet::multinom(sentiment ~ ., data = logistic_df, trace = FALSE)
    logistic_pred <- predict(logistic_model, newdata = as.data.frame(x_valid))
    fold_scores[["Logistic Regression"]][fold_i] <- compute_accuracy(y_valid, logistic_pred)

    svm_model <- e1071::svm(x = x_train, y = y_train, kernel = "linear")
    svm_pred <- predict(svm_model, x_valid)
    fold_scores[["Support Vector Machine"]][fold_i] <- compute_accuracy(y_valid, svm_pred)
  }

  metrics <- lapply(names(fold_scores), function(model_name) {
    scores <- fold_scores[[model_name]]
    list(
      model = model_name,
      fold_scores = unname(scores),
      mean_accuracy = unname(mean(scores)),
      sd_accuracy = unname(sd(scores))
    )
  })

  metrics_df <- bind_rows(lapply(metrics, as.data.frame))

  # Prefer SVM or Logistic over Naive Bayes for better text generalization
  svm_idx <- which(metrics_df$model == "Support Vector Machine")
  logistic_idx <- which(metrics_df$model == "Logistic Regression")
  
  if (length(svm_idx) > 0 && metrics_df$mean_accuracy[svm_idx[1]] >= 0.8) {
    best_model <- "Support Vector Machine"
  } else if (length(logistic_idx) > 0 && metrics_df$mean_accuracy[logistic_idx[1]] >= 0.8) {
    best_model <- "Logistic Regression"
  } else {
    best_model <- metrics_df$model[which.max(metrics_df$mean_accuracy)][1]
  }

  list(best_model = best_model, metrics = metrics)
}

train_final_model <- function(model_name, x_matrix, y_factor) {
  if (model_name == "Naive Bayes") {
    return(e1071::naiveBayes(x = x_matrix, y = y_factor))
  }

  if (model_name == "Logistic Regression") {
    final_df <- as.data.frame(x_matrix)
    final_df$sentiment <- y_factor
    return(nnet::multinom(sentiment ~ ., data = final_df, trace = FALSE))
  }

  if (model_name == "Support Vector Machine") {
    return(e1071::svm(x = x_matrix, y = y_factor, kernel = "linear", probability = TRUE))
  }

  stop("Unsupported model selected for training.")
}

train_all_models <- function(x_matrix, y_factor) {
  list(
    "Naive Bayes" = train_final_model("Naive Bayes", x_matrix, y_factor),
    "Logistic Regression" = train_final_model("Logistic Regression", x_matrix, y_factor),
    "Support Vector Machine" = train_final_model("Support Vector Machine", x_matrix, y_factor)
  )
}

train_sentiment_model <- function(dataset_path, model_path, progress_callback = NULL) {
  if (!file.exists(dataset_path)) {
    stop("Dataset file does not exist. Upload a dataset first.")
  }

  update_progress <- function(step, progress, message) {
    if (!is.null(progress_callback) && is.function(progress_callback)) {
      progress_callback(step = step, progress = progress, message = message)
    }
  }

  update_progress("load_dataset", 0.1, "Loading dataset")
  raw_df <- readr::read_csv(dataset_path, show_col_types = FALSE)

  update_progress("prepare_labels", 0.25, "Validating columns and labels")
  prepared_df <- prepare_dataset_labels(raw_df)

  update_progress("vectorize", 0.6, "Building feature matrix with lexicon boost")
  vectorizer_bundle <- create_vectorizer_bundle(prepared_df$review_text)
  feature_matrix <- vectorize_new_text(prepared_df$review_text, vectorizer_bundle)

  y_factor <- factor(prepared_df$sentiment, levels = c("Negative", "Neutral", "Positive"))

  update_progress("cross_validation", 0.8, "Running cross validation")
  cv_result <- cross_validate_models(feature_matrix, y_factor, folds = 5L)

  update_progress("fit_best_model", 0.92, "Training sentiment models")
  all_models <- train_all_models(feature_matrix, y_factor)
  best_model <- all_models[[cv_result$best_model]]

  model_bundle <- list(
    model_name = cv_result$best_model,
    model = best_model,
    models = all_models,
    vectorizer_bundle = vectorizer_bundle,
    preprocess = list(apply_stemming = TRUE),
    metrics = cv_result$metrics,
    trained_at = as.character(Sys.time())
  )

  saveRDS(model_bundle, model_path)
  update_progress("done", 1.0, "Training complete")

  model_bundle
}
