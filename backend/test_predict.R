source("utils.R")
source("preprocess.R")

MODEL_PATH <- "dataset/sentiment_model.rds"
model_bundle <- safe_load_model(MODEL_PATH)

if (is.null(model_bundle)) {
  stop("Model not found")
}

text <- "This is a great product!"
print("Testing prediction...")
pred <- predict_with_bundle(text, model_bundle)
print(paste("Prediction:", pred))

print("Testing history append...")
HISTORY_PATH <- "data/test_history.csv"
append_history(HISTORY_PATH, "test", text, pred)
print("Success")
