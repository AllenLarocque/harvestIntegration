## Runs global.R in its own Rscript session, as `Rscript global.R` would (the first run in a new project
## installs packages and may then ask for a fresh R session, so it is retried once), from the project
## folder, with R_LIBS cleared so the run uses the project library only. `code` is R code run before
## and after source("global.R") (it sets the settings and saves what a test checks). Returns the log
## file. Success is what the code saves, not the exit status (a crash at R shutdown after a finished
## run gives a non-zero status).
runGlobalR <- function(code, log) {
  root <- normalizePath(testthat::test_path("..", ".."))
  oldwd <- setwd(root)
  on.exit(setwd(oldwd), add = TRUE)
  runIt <- function() system2("Rscript", c("-e", shQuote(code)), stdout = log, stderr = log, env = "R_LIBS=")
  runIt()
  if (any(grepl("Please restart R", readLines(log))))
    runIt()
  invisible(log)
}

## The last lines of a log, for a failure message
logTail <- function(log, n = 40) paste(utils::tail(readLines(log), n), collapse = "\n")
