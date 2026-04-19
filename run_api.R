# ─────────────────────────────────────────────────────────────
#  run_api.R  –  Stable Plumber API launcher
#  Auto-trains on built-in dataset if no model exists.
# ─────────────────────────────────────────────────────────────

suppressPackageStartupMessages(library(plumber))

# ── 1. Lock working directory to this script's folder ────────────────────────
script_dir <- tryCatch(
  normalizePath(dirname(sys.frame(1)$ofile), winslash = "/", mustWork = FALSE),
  error = function(e) {
    args      <- commandArgs(trailingOnly = FALSE)
    file_flag <- grep("--file=", args, value = TRUE)
    if (length(file_flag) > 0)
      normalizePath(dirname(sub("--file=", "", file_flag[1])), winslash = "/", mustWork = FALSE)
    else
      getwd()
  }
)
setwd(script_dir)
cat("[STARTUP] Working directory:", getwd(), "\n")

# ── 2. Ensure required folders ────────────────────────────────────────────────
for (d in c("dataset", "data", "logs")) {
  if (!dir.exists(d)) { dir.create(d, recursive = TRUE); cat("[STARTUP] Created:", d, "\n") }
}

# ── 3. Validate env vars ──────────────────────────────────────────────────────
port <- as.integer(Sys.getenv("PORT", "8000"))
if (is.na(port) || port < 1 || port > 65535) { port <- 8000L }
cat("[STARTUP] Port:", port, "| CORS:", Sys.getenv("CORS_ORIGIN", "*"), "\n")

# ── 4. Check required source files ───────────────────────────────────────────
for (f in c("utils.R", "train_model.R", "scraper.R", "preprocess.R")) {
  if (!file.exists(f)) stop(paste("[STARTUP] FATAL: Missing required file:", f))
}

# ── 5. Auto-train on built-in data if model not found ────────────────────────
BUILTIN_DATASET <- normalizePath("dataset/builtin_training_data.csv", winslash = "/", mustWork = FALSE)
MODEL_PATH      <- normalizePath("dataset/sentiment_model.rds",       winslash = "/", mustWork = FALSE)

if (!file.exists(MODEL_PATH)) {
  cat("[STARTUP] No trained model found. Auto-training on built-in dataset...\n")

  if (!file.exists(BUILTIN_DATASET)) {
    cat("[STARTUP] WARNING: Built-in dataset missing at:", BUILTIN_DATASET, "\n")
  } else {
    tryCatch({
      # Source the pipeline
      source("utils.R")
      source("preprocess.R")
      source("train_model.R")

      result <- train_sentiment_model(
        dataset_path      = BUILTIN_DATASET,
        model_path        = MODEL_PATH,
        progress_callback = function(step, progress, message) {
          cat(sprintf("[STARTUP] [%.0f%%] %s\n", progress * 100, message))
        }
      )
      cat("[STARTUP] Auto-training complete. Best model:", result$model_name, "\n")
    }, error = function(e) {
      cat("[STARTUP] WARNING: Auto-training failed:", conditionMessage(e), "\n")
      cat("[STARTUP] You can trigger training manually via POST /train-model\n")
    })
  }
} else {
  cat("[STARTUP] Existing model found at:", MODEL_PATH, "\n")
}

# ── 6. Start Plumber ──────────────────────────────────────────────────────────
cat("[STARTUP] Starting Plumber router...\n")
api <- tryCatch(
  plumber::pr("api.R"),
  error = function(e) {
    cat("[STARTUP] FATAL: Failed to parse api.R:", conditionMessage(e), "\n")
    quit(status = 1)
  }
)
cat("[STARTUP] API ready. Listening on port", port, "...\n")
api$run(host = "0.0.0.0", port = port, swagger = FALSE)
