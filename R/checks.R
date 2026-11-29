## Checks of a run's yearly harvest-chain files, which disturbanceApply_LandR writes in
## <outputPath>/disturbanceTable/: planned_<year>.csv, applied_<year>.csv and (with
## checkMassBalance = TRUE) massBalance_<year>.csv; and the run manifest global.R writes in
## <outputPath>/runManifest.dcf. data.table and base R only.
##   source("R/checks.R"); readMassBalance("outputs/TSA40/clearcut_R100/natural/rep1")

## ---- Run manifest ----
## <outputPath>/runManifest.dcf (a text file in R's DCF format, read with read.dcf()) records the run
## that wrote the folder: status ("running" while the simulation runs, "completed" after it has
## finished), startYear, endYear, the start and completion times and the run's settings, seed
## included. global.R writes it; the checks below read only the years it records as completed, so
## yearly files left from another run in the same folder are never mixed into a result.

runManifestFile <- function(outputPath) file.path(outputPath, "runManifest.dcf")

## The yearly files disturbanceApply_LandR writes, in <outputPath>/disturbanceTable/
yearlyFilePattern <- "^(planned|applied|massBalance)_[0-9]+\\.csv$"

## Before a run: stops if <outputPath>/disturbanceTable/ already holds yearly files (from an earlier
## or interrupted run), unless `overwrite` is TRUE; then that folder and the run manifest are deleted
## first. A manifest without yearly files (a run stopped before its first year) is replaced.
prepareRunFolder <- function(outputPath, overwrite = FALSE) {
  if (!(isTRUE(overwrite) || isFALSE(overwrite)))
    stop(".overwrite must be TRUE or FALSE", call. = FALSE)
  dtDir <- file.path(outputPath, "disturbanceTable")
  old <- list.files(dtDir, pattern = yearlyFilePattern)
  if (length(old) && !overwrite)
    stop("The output folder ", outputPath, " already holds ", length(old), " yearly file(s) in ",
         "disturbanceTable/ from an earlier run. Set .overwrite <- TRUE to delete that run's ",
         "disturbanceTable/ folder and run manifest first, or choose another output folder (e.g. ",
         "another .rep).", call. = FALSE)
  if (length(old)) unlink(dtDir, recursive = TRUE)
  unlink(runManifestFile(outputPath))
  invisible(outputPath)
}

## Writes the manifest of a run that is starting: status "running", startYear and endYear, the start
## time and `settings` (a named list of single values, e.g. list(unit = "TSA40", seed = 1L); NA is
## written as "NA").
writeRunManifest <- function(outputPath, startYear, endYear, settings = list()) {
  fields <- c(list(status = "running", startYear = as.integer(startYear),
                   endYear = as.integer(endYear),
                   started = format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z"), completed = "NA"),
              settings)
  writeManifestFields(outputPath, fields)
}

## Marks the run manifest "completed", with the completion time
completeRunManifest <- function(outputPath) {
  m <- readRunManifest(outputPath)
  m$status <- "completed"
  m$completed <- format(Sys.time(), "%Y-%m-%d %H:%M:%S %Z")
  writeManifestFields(outputPath, m)
}

writeManifestFields <- function(outputPath, fields) {
  vals <- vapply(fields, function(x) if (length(x) != 1L) stop("manifest values must be single values",
                                                              call. = FALSE)
                 else if (is.na(x)) "NA" else as.character(x), "")
  dir.create(outputPath, recursive = TRUE, showWarnings = FALSE)
  write.dcf(as.data.frame(as.list(vals), stringsAsFactors = FALSE, optional = TRUE),
            runManifestFile(outputPath))
  invisible(runManifestFile(outputPath))
}

## The run manifest as a named list of character values; stops if there is none
readRunManifest <- function(outputPath) {
  f <- runManifestFile(outputPath)
  if (!file.exists(f))
    stop("No run manifest (runManifest.dcf) in ", outputPath, ": the folder was not written by a ",
         "run of global.R that records one. Rerun it.", call. = FALSE)
  m <- read.dcf(f)
  if (nrow(m) != 1L || !all(c("status", "startYear", "endYear") %in% colnames(m)))
    stop(f, " is not a run manifest (status, startYear and endYear expected)", call. = FALSE)
  as.list(m[1L, ])
}

## The years of the completed run recorded in the manifest (startYear:endYear); stops if the run
## did not complete (status "running": interrupted, or still running)
completedRunYears <- function(outputPath) {
  m <- readRunManifest(outputPath)
  if (!identical(m$status, "completed"))
    stop("The run in ", outputPath, " did not complete (manifest status: ", m$status, ", started ",
         m$started, "); its yearly files are not a complete run.", call. = FALSE)
  seq(as.integer(m$startYear), as.integer(m$endYear))
}

## Stops unless the years of a kind of yearly file match the run's years: `exact` = TRUE needs every
## year and no other; FALSE allows missing years but no year outside the run
checkRunYears <- function(fileYears, runYears, prefix, outputPath, exact = TRUE) {
  fileYears <- as.integer(fileYears)
  extra <- setdiff(fileYears, runYears)
  missing <- if (exact) setdiff(runYears, fileYears) else integer(0)
  if (length(extra) || length(missing))
    stop(prefix, "_<year>.csv files in ", file.path(outputPath, "disturbanceTable"),
         " do not match the completed run in its manifest (", min(runYears), "-", max(runYears), ")",
         if (length(extra)) paste0("; years not in the run: ", paste(sort(extra), collapse = ", ")),
         if (length(missing)) paste0("; years missing: ", paste(sort(missing), collapse = ", ")),
         ". Files from another run may be mixed in: rerun with .overwrite <- TRUE.", call. = FALSE)
  invisible(NULL)
}

## ---- Yearly files ----

## The yearly files of one kind (`prefix` "planned", "applied" or "massBalance") in
## <outputPath>/disturbanceTable/, named by year and in year order
disturbanceTableFiles <- function(outputPath, prefix) {
  dir <- file.path(outputPath, "disturbanceTable")
  files <- list.files(dir, pattern = paste0("^", prefix, "_[0-9]+\\.csv$"), full.names = TRUE)
  if (!length(files))
    stop("No ", prefix, "_<year>.csv files in ", dir, call. = FALSE)
  years <- as.integer(sub(paste0("^", prefix, "_([0-9]+)\\.csv$"), "\\1", basename(files)))
  stats::setNames(files[order(years)], sort(years))
}

## All years' mass-balance rows of a run: a data.table with year, removedB_total, deltaB and relDiff
## (|deltaB - removedB_total| / removedB_total, or |deltaB| when nothing was removed), one row per
## year, in year order. Stops unless the run manifest records a completed run whose years are
## exactly the years of the massBalance_ files.
readMassBalance <- function(outputPath) {
  years <- completedRunYears(outputPath)
  files <- disturbanceTableFiles(outputPath, "massBalance")
  checkRunYears(names(files), years, "massBalance", outputPath)
  mb <- data.table::rbindlist(lapply(files, data.table::fread))
  data.table::set(mb, j = "year", value = as.integer(mb$year))
  data.table::setorderv(mb, "year")
  mb
}

## Planned against applied cells per year: a data.table with year, plannedCells and appliedCells,
## the numbers of distinct pixelIndex values in that year's planned_ and applied_ files (0 for a
## file with a header only, NA when the year has no such file). Stops if a file lacks the year or
## pixelIndex column. It compares counts only: for the two files of one apply event (the applied
## pixels are among the planned ones), equal counts mean every planned pixel had at least one
## cohort hit; it does not check that the pixels themselves match. Stops unless the run manifest
## records a completed run whose years are exactly the years of the planned_ files; an applied_
## file may be missing (NA) but not be for a year outside the run.
checkPlannedVsApplied <- function(outputPath) {
  runYears <- completedRunYears(outputPath)
  planned <- disturbanceTableFiles(outputPath, "planned")
  applied <- tryCatch(disturbanceTableFiles(outputPath, "applied"), error = function(e) character(0))
  checkRunYears(names(planned), runYears, "planned", outputPath)
  checkRunYears(names(applied), runYears, "applied", outputPath, exact = FALSE)
  nCells <- function(file) {
    header <- names(data.table::fread(file, nrows = 0))
    missingCols <- setdiff(c("year", "pixelIndex"), header)
    if (length(missingCols))
      stop(file, " has no column ", paste(missingCols, collapse = ", "),
           " (expected the disturbanceTable columns written by disturbanceApply_LandR)", call. = FALSE)
    px <- data.table::fread(file, select = "pixelIndex")
    length(unique(px$pixelIndex))
  }
  years <- sort(unique(as.integer(c(names(planned), names(applied)))))
  count <- function(files) vapply(as.character(years), function(y)
    if (y %in% names(files)) nCells(files[[y]]) else NA_integer_, integer(1), USE.NAMES = FALSE)
  data.table::data.table(year = years, plannedCells = count(planned), appliedCells = count(applied))
}
