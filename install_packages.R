packages <- c(
  "plumber", "tidyverse", "tm", "tidytext", "stringr", "dplyr", "caret",
  "e1071", "text2vec", "rvest", "httr", "jsonlite", "readr"
)

installed <- rownames(installed.packages())
missing <- setdiff(packages, installed)

if (length(missing) > 0) {
  install.packages(missing, repos = "https://cloud.r-project.org")
}

cat("Package setup complete.\n")
