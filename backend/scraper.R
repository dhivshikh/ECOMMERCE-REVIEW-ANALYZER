suppressPackageStartupMessages({
  library(rvest)
  library(stringr)
  library(dplyr)
})

clean_review_line <- function(text) {
  line <- str_squish(as.character(text))
  line <- str_replace_all(line, "\\b(see more|read more)\\b.*$", "")
  line <- str_replace_all(line, "\\b(verified purchase|verified)\\b", "")
  line <- str_replace_all(line, "\\b(jan|feb|mar|apr|may|jun|jul|aug|sep|sept|oct|nov|dec)\\s+\\d{1,2},\\s+\\d{4}\\b", "")
  line <- str_replace_all(line, "\\s+", " ")
  str_trim(line)
}

looks_like_noise <- function(text) {
  text_l <- str_to_lower(text)

  if (nchar(text_l) < 25 || nchar(text_l) > 800) {
    return(TRUE)
  }

  ui_noise <- c(
    "sign in", "log in", "cookie", "privacy policy", "accept all",
    "terms of service", "add to cart", "shipping", "returns"
  )
  has_ui_noise <- any(vapply(ui_noise, function(pattern) {
    str_detect(text_l, fixed(pattern))
  }, FUN.VALUE = logical(1)))

  if (has_ui_noise) {
    return(TRUE)
  }

  words <- unlist(str_split(text_l, "\\s+"))
  words <- words[words != ""]
  if (length(words) == 0) {
    return(TRUE)
  }

  distinct_ratio <- length(unique(words)) / length(words)
  distinct_ratio < 0.25
}

extract_candidate_reviews <- function(html_doc) {
  selectors <- c(
    "[class*='review']",
    "[id*='review']",
    "[class*='comment']",
    "article",
    "p",
    "li"
  )

  raw_text <- unlist(lapply(selectors, function(selector) {
    nodes <- html_elements(html_doc, selector)
    html_text2(nodes)
  }), use.names = FALSE)

  raw_text <- raw_text[!is.na(raw_text)]
  raw_text <- vapply(raw_text, clean_review_line, FUN.VALUE = character(1))
  raw_text <- raw_text[raw_text != ""]
  raw_text <- raw_text[!vapply(raw_text, looks_like_noise, FUN.VALUE = logical(1))]

  unique(raw_text)
}

scrape_reviews_from_url <- function(url, max_reviews = 200L) {
  if (!str_detect(url, "^https?://")) {
    stop("Invalid URL. URL must start with http:// or https://")
  }

  html_doc <- read_html(url)
  reviews <- extract_candidate_reviews(html_doc)

  if (length(reviews) == 0) {
    stop("No review-like text could be extracted from the provided URL.")
  }

  head(reviews, max_reviews)
}
