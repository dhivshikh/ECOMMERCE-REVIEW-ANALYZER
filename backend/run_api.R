suppressPackageStartupMessages(library(plumber))

api <- plumber::pr("api.R")
port <- as.integer(Sys.getenv("PORT", "8000"))

api$run(host = "0.0.0.0", port = port)
