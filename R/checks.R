## Checks of a run's yearly harvest-chain files, which disturbanceApply_LandR writes in
## <outputPath>/disturbanceTable/: planned_<year>.csv, applied_<year>.csv and (with
## checkMassBalance = TRUE) massBalance_<year>.csv. data.table and base R only.
##   source("R/checks.R"); readMassBalance("outputs/TSA40/clearcut_R100/natural/rep1")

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
## year, in year order.
readMassBalance <- function(outputPath) {
  files <- disturbanceTableFiles(outputPath, "massBalance")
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
## cohort hit; it does not check that the pixels themselves match.
checkPlannedVsApplied <- function(outputPath) {
  planned <- disturbanceTableFiles(outputPath, "planned")
  applied <- tryCatch(disturbanceTableFiles(outputPath, "applied"), error = function(e) character(0))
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
