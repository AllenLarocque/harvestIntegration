## Runs global.R once per row of `runs`, each in its own R session (as `Rscript global.R` would be),
## and writes one log per run in logs/. Each column is one of global.R's `defaultDots` (.unit,
## .harvestType, .rotationAge, .endYear, .bcLevel, .thlbAge, .prescription, .rep, .seed, .overwrite)
## or one of the settings global.R reads before setupProject() (e.g. .planner, .yieldSource, .fire).
## A run stops if its output folder already holds an earlier run's yearly files, unless .overwrite is
## TRUE. Replicates with different .seed values need different .rep values too. The five that name
## the output folder (.unit, .harvestType, .rotationAge, .prescription, .rep) are required; any other
## setting left out keeps global.R's default. Rows that would write to the same output folder are
## refused before anything runs.
##   Rscript experiment.R
## Print the code of every run without running anything:
##   EXPERIMENT_DRYRUN=1 Rscript experiment.R

runs <- data.frame(.unit = "TSA40",
                   .harvestType = "clearcut",
                   .rotationAge = 100,
                   .prescription = c(NA, "pl70sx30"),
                   .rep = 1L)
nAtOnce <- 1  # runs at the same time after the first; each needs a lot of memory
dryRun <- nzchar(Sys.getenv("EXPERIMENT_DRYRUN"))

source("R/launcherSetup.R")  # runOutputPath(), runFinishedMarker

pathCols <- c(".unit", ".harvestType", ".rotationAge", ".prescription", ".rep")
if (length(missing <- setdiff(pathCols, names(runs))))
  stop("`runs` needs the columns that name the output folder; missing: ", paste(missing, collapse = ", "))
outPaths <- runOutputPath(runs$.unit, runs$.harvestType, runs$.rotationAge, runs$.prescription, runs$.rep)
if (anyDuplicated(outPaths)) {
  dup <- outPaths[duplicated(outPaths)]
  stop("These rows would write to the same output folder: ",
       paste(which(outPaths %in% dup), collapse = ", "), " (", paste(unique(dup), collapse = ", "),
       "). Give them different settings, e.g. .rep.")
}

runLabel <- function(i) paste0("run", i, "_", paste(runs[i, ], collapse = "_"))

## The code one run executes in a fresh Rscript session (global.R sets up the project library)
runCode <- function(i) {
  settings <- vapply(names(runs), function(nm) paste0(nm, " <- ", deparse(runs[[nm]][i])), "")
  paste(c(settings, 'source("global.R")'), collapse = "; ")
}

## Runs row i; returns 0 if the log has global.R's completion marker, else 1. (The exit status alone
## is not used: a crash at R shutdown after a finished run gives a non-zero status.)
runOne <- function(i) {
  code <- runCode(i)
  log <- file.path("logs", paste0(runLabel(i), ".log"))
  ## R_LIBS cleared, as in the test: the run uses the project library only
  runIt <- function() system2("Rscript", c("-e", shQuote(code)), stdout = log, stderr = log, env = "R_LIBS=")
  runIt()
  ## the first run in a new project installs packages, then asks for a fresh R session
  if (any(grepl("Please restart R", readLines(log)))) runIt()
  if (any(grepl(runFinishedMarker, readLines(log), fixed = TRUE))) 0L else 1L
}

if (dryRun) {
  for (i in seq_len(nrow(runs))) cat("Rscript -e ", shQuote(runCode(i)), "\n  -> ", outPaths[i], "\n\n", sep = "")
} else {
  dir.create("logs", showWarnings = FALSE)
  status <- rep(NA_integer_, nrow(runs))
  ## the first run alone, so the others do not install packages at the same time
  status[1] <- runOne(1)
  if (status[1] != 0) {
    message("Run 1 (", runLabel(1), ") did not finish; not starting the other runs. See logs/.")
  } else if (nrow(runs) > 1) {
    status[-1] <- unlist(parallel::mclapply(seq_len(nrow(runs))[-1], runOne, mc.cores = nAtOnce))
  }
  print(data.frame(run = seq_len(nrow(runs)), label = vapply(seq_len(nrow(runs)), runLabel, ""),
                   output = outPaths, status = status))  # 0 finished, 1 not finished, NA not started
  if (any(is.na(status) | status != 0)) quit(status = 1)
}
