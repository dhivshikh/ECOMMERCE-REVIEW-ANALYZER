suppressPackageStartupMessages({
  library(stringr)
  library(tm)
  library(text2vec)
  library(tidytext)
  library(dplyr)
})

# Load Bing lexicon and stem it for better matching with our stemmed tokens
BING_DATA <- tryCatch({
  suppressMessages(tidytext::get_sentiments("bing")) %>%
    mutate(word = tm::stemDocument(word)) %>%
    distinct()
}, error = function(e) {
  # Fallback mini-lexicon if tidytext or internet is unavailable
  tibble(
    word = c("good", "great", "excel", "amaz", "love", "perfect", "worth", "best", "fast", "easi", "breez", "happi", "smooth", "stylish", "lightweight", "incred", "loyal", "satisfi", "bad", "poor", "terribl", "horribl", "disappoint", "broke", "worst", "slow", "late", "fail", "wast", "return", "defect", "issu", "heat", "overheat", "rude", "unhelp", "annoy"),
    sentiment = c(rep("positive", 18), rep("negative", 19))
  )
})

BING_POS <- BING_DATA$word[BING_DATA$sentiment == "positive"]
BING_NEG <- BING_DATA$word[BING_DATA$sentiment == "negative"]

NEGATION_TERMS <- c(
  "not", "no", "never", "none", "hardly", "barely", "rarely",
  "cannot", "cant", "dont", "didnt", "isnt", "wasnt", "werent",
  "wont", "wouldnt", "shouldnt", "couldnt", "aint"
)

apply_negation_scope <- function(token_row, scope_size = 2L) {
  if (length(token_row) == 0) {
    return(token_row)
  }

  augmented <- token_row

  for (i in seq_along(token_row)) {
    if (!(token_row[[i]] %in% NEGATION_TERMS)) {
      next
    }

    if (i == length(token_row)) {
      next
    }

    scope_end <- min(length(token_row), i + scope_size)
    scoped <- token_row[(i + 1):scope_end]
    if (length(scoped) > 0) {
      augmented <- c(augmented, paste0("not_", scoped))
    }
  }

  augmented
}

compute_lexicon_features <- function(tokens_list) {
  vapply(tokens_list, function(tokens) {
    if (length(tokens) == 0) return(c(0, 0))
    n_pos <- sum(tokens %in% BING_POS)
    n_neg <- sum(tokens %in% BING_NEG)
    c(n_pos / (length(tokens) + 1), n_neg / (length(tokens) + 1))
  }, FUN.VALUE = numeric(2)) %>% t()
}

preprocess_text_to_tokens <- function(text_vector, apply_stemming = TRUE) {
  clean_text <- as.character(text_vector)
  clean_text[is.na(clean_text)] <- ""
  clean_text <- str_to_lower(clean_text)
  clean_text <- str_replace_all(clean_text, "[0-9]+", " ")
  clean_text <- str_replace_all(clean_text, "[^a-z\\s]", " ")
  clean_text <- str_replace_all(clean_text, "\\s+", " ")
  clean_text <- str_trim(clean_text)

  # Keep negation words so phrases like "not good" are not flattened.
  stop_words <- setdiff(tm::stopwords("en"), NEGATION_TERMS)
  tokens <- str_split(clean_text, "\\s+")

  lapply(tokens, function(token_row) {
    token_row <- token_row[token_row != ""]
    token_row <- token_row[!token_row %in% stop_words]
    if (apply_stemming && length(token_row) > 0) {
      token_row <- tm::stemDocument(token_row, language = "english")
    }

    token_row <- apply_negation_scope(token_row)
    unique(token_row)
  })
}

preprocess_text <- function(text_vector, apply_stemming = TRUE) {
  tokens <- preprocess_text_to_tokens(text_vector, apply_stemming)
  vapply(tokens, paste, collapse = " ", FUN.VALUE = character(1))
}

create_vectorizer_bundle <- function(train_text, max_features = 5000L, ngram_min = 1L, ngram_max = 2L) {
  tokens <- preprocess_text_to_tokens(train_text)
  train_processed <- vapply(tokens, paste, collapse = " ", FUN.VALUE = character(1))
  
  iterator <- itoken(train_processed, progressbar = FALSE)
  vocabulary <- create_vocabulary(iterator, ngram = c(ngram_min, ngram_max))
  vocabulary <- prune_vocabulary(vocabulary, term_count_min = 2, doc_proportion_max = 0.9)

  if (nrow(vocabulary) == 0) {
    vocabulary <- create_vocabulary(iterator, ngram = c(1L, 1L))
    vocabulary <- prune_vocabulary(vocabulary, term_count_min = 1, doc_proportion_max = 1)
  }

  if (nrow(vocabulary) > max_features) {
    vocabulary <- vocabulary[order(vocabulary$term_count, decreasing = TRUE), ]
    vocabulary <- vocabulary[seq_len(max_features), ]
  }

  vectorizer <- vocab_vectorizer(vocabulary)
  dtm_train <- create_dtm(iterator, vectorizer)
  tfidf <- TfIdf$new(norm = "l2", sublinear_tf = TRUE)
  tfidf_train <- tfidf$fit_transform(dtm_train)

  list(
    vocabulary = vocabulary,
    vectorizer = vectorizer,
    tfidf = tfidf,
    features = colnames(tfidf_train)
  )
}

vectorize_new_text <- function(text_vector, vectorizer_bundle) {
  # Preprocess to tokens for lexicon features
  tokens <- preprocess_text_to_tokens(text_vector)
  processed_text <- vapply(tokens, paste, collapse = " ", FUN.VALUE = character(1))
  
  lex_features <- compute_lexicon_features(tokens)
  colnames(lex_features) <- c("LEX_POS", "LEX_NEG")
  
  iterator <- itoken(processed_text, progressbar = FALSE)
  dtm <- create_dtm(iterator, vectorizer_bundle$vectorizer)
  tfidf_matrix <- vectorizer_bundle$tfidf$transform(dtm)

  # Combine TF-IDF with lexicon features
  combined <- cbind(as.matrix(tfidf_matrix), lex_features)
  combined
}
