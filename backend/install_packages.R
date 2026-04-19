packages <- c(
  "plumber", "tidyverse", "tm", "tidytext", "stringr", "dplyr", "caret",
  "e1071", "text2vec", "wordcloud", "rvest", "jsonlite", "nnet", "readr"
)

installed <- rownames(installed.packages())
missing <- setdiff(packages, installed)

if (length(missing) > 0) {
  install.packages(missing, repos = "https://cloud.r-project.org")
}

cat("Package setup complete.\n")
