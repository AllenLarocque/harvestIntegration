## Checks of a run's yearly harvest-chain files, which disturbanceApply_LandR writes in
## <outputPath>/disturbanceTable/: planned_<year>.csv, applied_<year>.csv and (with
## checkMassBalance = TRUE) massBalance_<year>.csv; and the run manifest global.R writes in
## <outputPath>/runManifest.dcf. data.table and base R; terra for the harvest-constraint check and
## the netdown report (end of the file).
##   source("R/checks.R"); readMassBalance("outputs/TSA40/clearcut_R100/natural/rep1")

## ---- Run manifest ----
## <outputPath>/runManifest.dcf (a text file in R's DCF format, read with read.dcf()) records the run
## that wrote the folder: status ("running" while the simulation runs, "completed" after it has
## finished), startYear, endYear, the start and completion times and the run's settings, seed
## included (and yieldSource, the ws3 planner's yield curves, which the output folder name does not
## show, as .planner and .fire do not). global.R writes it; the checks below read only the years it records as completed, so
## yearly files left from another run in the same folder are never mixed into a result.

runManifestFile <- function(outputPath) file.path(outputPath, "runManifest.dcf")

## The yearly files disturbanceApply_LandR writes, in <outputPath>/disturbanceTable/ (appliedFire_
## and massBalanceFire_ only with fire)
yearlyFilePattern <- "^(planned|applied|massBalance|appliedFire|massBalanceFire)_[0-9]+\\.csv$"

## Before a run: stops if <outputPath>/disturbanceTable/ already holds yearly files, or <outputPath>
## holds biomass_ws3Harvest's missing-curve reports (missingCurves_year<YYYY>.csv), from an earlier or
## interrupted run, unless `overwrite` is TRUE; then that folder, those reports and the run manifest
## are deleted first, so check-run.R never counts an earlier run's reports. A manifest without yearly
## files (a run stopped before its first year) is replaced.
prepareRunFolder <- function(outputPath, overwrite = FALSE) {
  if (!(isTRUE(overwrite) || isFALSE(overwrite)))
    stop(".overwrite must be TRUE or FALSE", call. = FALSE)
  dtDir <- file.path(outputPath, "disturbanceTable")
  old <- list.files(dtDir, pattern = yearlyFilePattern)
  oldCurves <- list.files(outputPath, pattern = missingCurvesFilePattern, full.names = TRUE)
  if ((length(old) || length(oldCurves)) && !overwrite)
    stop("The output folder ", outputPath, " already holds ", length(old) + length(oldCurves),
         " yearly file(s) (in disturbanceTable/ and missingCurves_year<YYYY>.csv) from an earlier ",
         "run. Set .overwrite <- TRUE to delete that run's disturbanceTable/ folder, missing-curve ",
         "reports and run manifest first, or choose another output folder (e.g. another .rep).",
         call. = FALSE)
  if (length(old)) unlink(dtDir, recursive = TRUE)
  if (length(oldCurves)) unlink(oldCurves)
  unlink(runManifestFile(outputPath))
  invisible(outputPath)
}

## biomass_ws3Harvest's missing-curve reports, in <outputPath>
missingCurvesFilePattern <- "^missingCurves_year[0-9]+\\.csv$"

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

## ---- Fire ----

## Fire per year, for a run with fire (.fire other than "none"): a data.table with year, burnedCells
## (cells with rstCurrentBurn > 0 in that year's saved map rstCurrentBurn_year<year>.tif that are on
## the landscape, i.e. not NA in the run's grid), fireRowCells (distinct pixelIndex values in
## appliedFire_<year>.csv), fireRows, burned_ha (true cell areas, `cellHa`), removed_t (biomass removed
## by fire, t) and the fire mass balance (massBalanceFire_<year>.csv: removedB_total, deltaB, relDiff).
## `landscape` is a logical vector over the grid's cells: TRUE where a cell has a pixel group (the
## fire event records only those). Stops unless the run manifest records a completed run whose years
## are exactly the years of the appliedFire_ files.
fireByYear <- function(outputPath, cellHa, landscape) {
  years <- completedRunYears(outputPath)
  files <- disturbanceTableFiles(outputPath, "appliedFire")
  checkRunYears(names(files), years, "appliedFire", outputPath)
  mb <- data.table::rbindlist(lapply(disturbanceTableFiles(outputPath, "massBalanceFire"),
                                     data.table::fread))
  data.table::rbindlist(lapply(names(files), function(y) {
    f <- data.table::fread(files[[y]], select = c("pixelIndex", "removedB"))
    burnFile <- file.path(outputPath, sprintf("rstCurrentBurn_year%s.tif", y))
    burned <- if (file.exists(burnFile)) {
      v <- terra::values(terra::rast(burnFile), mat = FALSE)
      sum(!is.na(v) & v > 0 & landscape)
    } else NA_integer_
    m <- mb[mb$year == as.integer(y)]
    data.table::data.table(
      year = as.integer(y), burnedCells = burned, fireRowCells = length(unique(f$pixelIndex)),
      fireRows = nrow(f), burned_ha = sum(cellHa[unique(f$pixelIndex)]),
      removed_t = sum(f$removedB * cellHa[f$pixelIndex] * 1e4) / 1e6,
      fireRemovedB = if (nrow(m)) m$removedB_total else NA_real_,
      fireDeltaB = if (nrow(m)) m$deltaB else NA_real_,
      fireRelDiff = if (nrow(m)) m$relDiff else NA_real_)
  }))
}

## ---- Harvest constraints ----

## Planned cells in no-harvest zones per year: a data.table with year, plannedCells (distinct
## pixelIndex values in planned_<year>.csv) and cellsInNoHarvestZones (those inside a zone that has
## a `noHarvest` rule). Reads the files harvestConstraints_BC writes in <outputPath>:
## harvestConstraintRules.csv and harvestConstraintZones.tif (one band per zone, named by zoneLayer;
## absent when there are no zones), on the grid whose cell numbers are the planned pixelIndex
## values. Stops if any planned cell is in a no-harvest zone, naming the years and zones; so a
## returned table has zeros only. Also stops if the rules file lacks the zoneLayer or type column,
## if a noHarvest rule has a blank zoneLayer, or if a planned pixelIndex is outside the zones grid
## (another grid). A rules file with the header only (no zones) is accepted. Reads only completed
## runs, as checkPlannedVsApplied().
checkNoHarvestZones <- function(outputPath) {
  runYears <- completedRunYears(outputPath)
  planned <- disturbanceTableFiles(outputPath, "planned")
  checkRunYears(names(planned), runYears, "planned", outputPath)
  rulesFile <- file.path(outputPath, "harvestConstraintRules.csv")
  if (!file.exists(rulesFile))
    stop("No harvestConstraintRules.csv in ", outputPath, " (written by harvestConstraints_BC with ",
         ".writeOutputs = TRUE)", call. = FALSE)
  header <- names(data.table::fread(rulesFile, nrows = 0))
  missingCols <- setdiff(c("zoneLayer", "type"), header)
  if (length(missingCols))
    stop(rulesFile, " has no column ", paste(missingCols, collapse = ", "),
         " (expected the rule columns written by harvestConstraints_BC)", call. = FALSE)
  rules <- data.table::fread(rulesFile, colClasses = c(zoneLayer = "character", type = "character"),
                             na.strings = NULL)
  isNoHarvest <- rules$type %in% "noHarvest"
  blank <- isNoHarvest & (is.na(rules$zoneLayer) | !nzchar(trimws(rules$zoneLayer)))
  if (any(blank))
    stop(rulesFile, " has ", sum(blank), " noHarvest rule(s) with a blank zoneLayer", call. = FALSE)
  noHarvestLayers <- unique(rules$zoneLayer[isNoHarvest])
  noHarvest <- NULL  # cell numbers of each no-harvest zone, by zone
  zonesFile <- file.path(outputPath, "harvestConstraintZones.tif")
  zones <- if (file.exists(zonesFile)) terra::rast(zonesFile)
  if (length(noHarvestLayers)) {
    if (is.null(zones))
      stop(rulesFile, " has noHarvest rules but there is no harvestConstraintZones.tif", call. = FALSE)
    absent <- setdiff(noHarvestLayers, names(zones))
    if (length(absent))
      stop("noHarvest zone layer(s) ", paste(absent, collapse = ", "), " of ", rulesFile,
           " not in ", zonesFile, call. = FALSE)
    noHarvest <- lapply(stats::setNames(noHarvestLayers, noHarvestLayers), function(z)
      which(terra::values(zones[[z]], mat = FALSE) %in% 1))
  }
  res <- data.table::rbindlist(lapply(names(planned), function(y) {
    px <- unique(data.table::fread(planned[[y]], select = "pixelIndex")$pixelIndex)
    if (!is.null(zones) && any(px < 1 | px > terra::ncell(zones)))
      stop("planned_", y, ".csv has pixelIndex values outside the grid of ", zonesFile, " (",
           terra::ncell(zones), " cells): the zones are on another grid", call. = FALSE)
    hits <- vapply(noHarvest, function(cells) sum(px %in% cells), integer(1))
    data.table::data.table(year = as.integer(y), plannedCells = length(px),
                           cellsInNoHarvestZones = sum(px %in% unlist(noHarvest)),
                           zonesHit = paste(names(hits)[hits > 0], collapse = ", "))
  }))
  bad <- res[cellsInNoHarvestZones > 0]
  if (nrow(bad))
    stop("Planned cells in no-harvest zones (", outputPath, "): ",
         paste0(bad$year, ": ", bad$cellsInNoHarvestZones, " planned cell(s) in ", bad$zonesHit,
                collapse = "; "), call. = FALSE)
  res[, c("year", "plannedCells", "cellsInNoHarvestZones")]
}

## ---- Netdown report ----

## Measures how the run's THLB relates to the official THLB and to the harvest-constraint zones. It
## changes nothing in a run.
##   thlb: the run's THLB (1/NA SpatRaster, sim$thlb); harvestConstraints: list(zones, rules)
##   (sim$harvestConstraints); officialGdb: the official THLB geodatabase of the unit (or any vector
##   file terra::vect() reads) with polygon columns thlb_fact, area_ha and thlb_area_ha;
##   forestedPixels: cell numbers of the forested pixels (e.g. sim$standInventory$pixelIndex), or
##   NULL; threshold: the THLB fraction a "threshold" THLB keeps.
## Returns one data.table, one row per item, with these columns (NA where they do not apply):
##   section "total", item "THLB": officialArea_ha and officialThlbArea_ha, sums of the polygons'
##     area_ha and thlb_area_ha over the whole file; thresholdKeeps_ha, the area_ha of polygons with
##     thlb_fact >= threshold (the area a threshold THLB keeps, whole polygons); gridArea_ha, the
##     area of grid cells whose centre is in a polygon; runThlbArea_ha, the run's THLB area;
##   section "thlbFactClass", item "0", "(0, 0.5)", "[0.5, 1)", "1" (the class limits are 0,
##     threshold and 1): the same columns over the polygons of that class, and the grid cells
##     whose centre is in them (a cell takes the class of the polygon rasterized last there);
##   section "thlbFactClass", item "no polygon": runThlbArea_ha, the THLB cells whose centre is in
##     no (kept) polygon (marked by the yield-curve rule, or from a neighbouring polygon's
##     fraction); gridArea_ha, the same cells (a 1/NA THLB cannot tell the study area's other cells);
##   section "zone", item the zone layer, rule its rule type(s): gridArea_ha (zone area),
##     runThlbArea_ha (in the THLB), forestedArea_ha (forested cells of the zone) and outsideThlb_ha
##     (zone cells not in the THLB: already netted out, so relaxing the zone there frees nothing).
##   note: on the total row, the number of polygons dropped because thlb_fact, area_ha or
##     thlb_area_ha is NA (also given as a message); NA otherwise.
## Stops if the zones are not on the THLB's grid. Areas are sums of true cell areas
## (cellArea_ha() of `thlb`), so a grid that is not equal-area gives true hectares.
netdownReport <- function(thlb, harvestConstraints, officialGdb, forestedPixels = NULL,
                          threshold = 0.5) {
  if (!file.exists(officialGdb))
    stop("Official THLB file not found: ", officialGdb, call. = FALSE)
  official <- terra::vect(officialGdb)
  missingCols <- setdiff(c("thlb_fact", "area_ha", "thlb_area_ha"), names(official))
  if (length(missingCols))
    stop(officialGdb, " has no column ", paste(missingCols, collapse = ", "), call. = FALSE)
  zones <- harvestConstraints$zones
  if (!is.null(zones) && !isTRUE(terra::compareGeom(zones, thlb, stopOnError = FALSE)))
    stop("netdownReport: the harvest-constraint zones are not on the THLB's grid (extent, ",
         "resolution or CRS differ)", call. = FALSE)
  dropped <- is.na(official$thlb_fact) | is.na(official$area_ha) | is.na(official$thlb_area_ha)
  note <- NA_character_
  if (any(dropped)) {
    note <- paste(sum(dropped), "polygon(s) with NA thlb_fact, area_ha or thlb_area_ha dropped")
    message("netdownReport: ", note)
    official <- official[!dropped]
  }
  official <- terra::project(official, terra::crs(thlb))
  cellHa <- cellArea_ha(thlb)
  area <- function(keep) sum(cellHa[keep])
  inThlb <- terra::values(thlb, mat = FALSE) %in% 1

  classes <- c("0", sprintf("(0, %s)", threshold), sprintf("[%s, 1)", threshold), "1")
  classOf <- function(f) ifelse(is.na(f), NA_character_,
                         ifelse(f <= 0, classes[1], ifelse(f < threshold, classes[2],
                         ifelse(f < 1, classes[3], classes[4]))))
  polyClass <- classOf(official$thlb_fact)
  ## cell classes from a rasterized class code (1-4)
  official$classCode <- match(polyClass, classes)
  cellClass <- terra::values(terra::rasterize(official, thlb, field = "classCode"), mat = FALSE)
  polyRow <- function(keep, item, section, cellKeep) {
    data.table::data.table(
      section = section, item = item, rule = NA_character_,
      officialArea_ha = sum(official$area_ha[keep], na.rm = TRUE),
      officialThlbArea_ha = sum(official$thlb_area_ha[keep], na.rm = TRUE),
      thresholdKeeps_ha = sum(official$area_ha[keep & official$thlb_fact >= threshold], na.rm = TRUE),
      gridArea_ha = area(cellKeep),
      runThlbArea_ha = area(cellKeep & inThlb),
      forestedArea_ha = NA_real_, outsideThlb_ha = NA_real_, note = NA_character_)
  }
  total <- polyRow(rep(TRUE, length(polyClass)), "THLB", "total", !is.na(cellClass))
  total$runThlbArea_ha <- area(inThlb)  # the whole THLB, inside a polygon or not
  total$note <- note
  byClass <- lapply(seq_along(classes), function(i)
    polyRow(polyClass %in% classes[i], classes[i], "thlbFactClass", cellClass %in% i))
  noPoly <- inThlb & is.na(cellClass)
  byClass[[length(byClass) + 1]] <- data.table::data.table(
    section = "thlbFactClass", item = "no polygon", rule = NA_character_, officialArea_ha = NA_real_,
    officialThlbArea_ha = NA_real_, thresholdKeeps_ha = NA_real_, gridArea_ha = area(noPoly),
    runThlbArea_ha = area(noPoly), forestedArea_ha = NA_real_, outsideThlb_ha = NA_real_,
    note = NA_character_)

  rules <- harvestConstraints$rules
  byZone <- if (!is.null(zones)) lapply(names(zones), function(z) {
    cells <- terra::values(zones[[z]], mat = FALSE) %in% 1
    data.table::data.table(
      section = "zone", item = z,
      rule = paste(unique(rules$type[rules$zoneLayer == z]), collapse = ", "),
      officialArea_ha = NA_real_, officialThlbArea_ha = NA_real_, thresholdKeeps_ha = NA_real_,
      gridArea_ha = area(cells), runThlbArea_ha = area(cells & inThlb),
      forestedArea_ha = if (is.null(forestedPixels)) NA_real_
                        else area(cells & seq_along(cells) %in% forestedPixels),
      outsideThlb_ha = area(cells & !inThlb), note = NA_character_)
  })
  data.table::rbindlist(c(list(total), byClass, byZone))
}

## True area (ha) of each cell of the SpatRaster `r`, in cell order: terra::cellSize() with
## transform = TRUE, so a grid that is not equal-area (e.g. Lambert Conformal Conic) gives the
## area on the ground rather than the nominal resolution squared.
cellArea_ha <- function(r) {
  terra::values(terra::cellSize(r, unit = "ha", transform = TRUE), mat = FALSE)
}

## Stops if the THLB report of harvestConstraints_BC (sim$thlbReport) has a unit whose official
## THLB was not read (NA rasterisedArea_ha), naming the unit(s) and their notes; the module stops
## on such a unit by default, so this guards a run made with thlbReadFailure = "yieldCurves".
## Returns the report invisibly.
checkThlbReport <- function(thlbReport) {
  if (is.null(thlbReport) || !"rasterisedArea_ha" %in% names(thlbReport))
    stop("checkThlbReport: no thlbReport with a rasterisedArea_ha column", call. = FALSE)
  bad <- is.na(thlbReport$rasterisedArea_ha)
  if (any(bad))
    stop("The official THLB of ", paste(thlbReport$unit[bad], collapse = ", "),
         " was not read (", paste(stats::na.omit(thlbReport$note[bad]), collapse = "; "),
         "); the THLB would use the yield-curve rule there. Re-run when the BC Data Catalogue ",
         "is reachable.", call. = FALSE)
  invisible(thlbReport)
}

## ---- Zone shares ----

## The yearly inventory files of a run, standInventory_year<year>.rds for each of `runYears`
## (global.R saves sim$standInventory each year); stops naming the years without one
runInventoryFiles <- function(outputPath, runYears) {
  invFiles <- file.path(outputPath, paste0("standInventory_year", runYears, ".rds"))
  if (any(!file.exists(invFiles)))
    stop("No standInventory_year<year>.rds in ", outputPath, " for ",
         paste(runYears[!file.exists(invFiles)], collapse = ", "),
         " (global.R saves the inventory each year)", call. = FALSE)
  invFiles
}

## Reads one yearly inventory file; stops if it holds another year than `year` or has pixelIndex
## values outside a grid of `nCell` cells (`gridName` names that grid in the message)
readYearInventory <- function(file, year, nCell, gridName) {
  inv <- readRDS(file)
  if (nrow(inv) && !all(inv$year == year))
    stop(basename(file), " holds the inventory of year(s) ",
         paste(unique(inv$year), collapse = ", "), ", not ", year, call. = FALSE)
  if (any(inv$pixelIndex < 1 | inv$pixelIndex > nCell))
    stop(basename(file), " has pixelIndex values outside the grid of ", gridName, call. = FALSE)
  inv
}

## The clock that decides whether an inventory row is young for the share rules: when `inv` has the
## yearsSinceDisturbance column, the shorter of age and yearsSinceDisturbance, either one alone when
## the other is NA (NA yearsSinceDisturbance: no disturbance recorded; NA age: no biomass); the age
## otherwise. NA when both are NA (the caller counts that young).
youngClock <- function(inv) {
  age <- as.numeric(inv$age)
  if (!"yearsSinceDisturbance" %in% names(inv)) return(age)
  pmin(age, as.numeric(inv$yearsSinceDisturbance), na.rm = TRUE)
}


## The young share of each zone with a `maxShareBelowAge` rule, in each year of a completed run,
## measured after that year's harvest. It measures; it changes nothing and stops on no exceedance.
## Reads, in <outputPath>: harvestConstraintRules.csv and harvestConstraintZones.tif (as
## checkNoHarvestZones()); standInventory_year<year>.rds for every year of the run (global.R saves
## sim$standInventory each year: the inventory built at priority 2, before that year's harvest); and
## the applied_<year>.csv files in disturbanceTable/, one for every year of the run (a completed run
## writes one each year, header only when nothing was applied).
## A zone's area is the true area (cellArea_ha()) of its pixels in the model: the pixels of that
## year's inventory (forested pixels with cohorts), plus the pixels cleared by a clearcut since the
## run's start that have no cohorts yet (they left the inventory). That is ws3's accounting: harvested
## area stays in its zone at age 0. A pixel's age after year y's harvest is 0 if it was clearcut in
## y, y - (year of its last clearcut) if it was clearcut earlier in the run and is not back in the
## inventory, and its inventory age otherwise; NA inventory ages (no biomass) count as young (but see
## yearsSinceDisturbance below). A
## pixel is young below `belowAge`, so a cleared pixel stops being young once the years since its
## clearcut reach `belowAge`; a pixel back in the inventory (regenerated) takes its inventory age.
## When the inventory has the yearsSinceDisturbance column (integrationSchemas 0.3.0), an inventory
## pixel's clock is min(age, yearsSinceDisturbance), NA yearsSinceDisturbance (no disturbance
## recorded in the run) taking the age and an NA age taking yearsSinceDisturbance (youngClock()):
## LandR re-creates regenerated cohorts in batches at one age, so cohort age can overstate the time
## since a cut. Without the column, the age.
## A pixel cleared in year y counts in y (its inventory row is from before the harvest). Applied rows
## of other types (e.g. partial cuts) leave the inventory age.
## Returns a data.table, one row per rule and year, in year then rule order:
##   year, zoneLayer, youngShare (young area / zone area; NA for a zone with no area), maxShare, ok
##   (young area <= maxShare x zone area), withinOneCell (young area <= that limit plus one cell,
##   the zone's largest true cell area: ws3's spatial allocation cuts whole cells, so a year's cut
##   can exceed a binding cap by up to one cell per zone per year), then ruleID, belowAge,
##   zoneArea_ha, youngArea_ha, limit_ha (maxShare x zoneArea_ha), excess_ha (youngArea_ha -
##   limit_ha; positive = over the cap), cutArea_ha (area clearcut in the zone that year). A zone over its limit with
##   no cut that year is over from earlier (e.g. at the start of a ws3 period, where ws3 then plans
##   no harvest in it).
## Stops if the run did not complete, if an inventory file of a run year is missing or holds another
## year, if the applied files are not exactly the run's years, if a rule's zone layer is not in the
## zones file, or if a rule lacks maxShare or belowAge. A run without
## maxShareBelowAge rules gives a table with no rows.
checkZoneShares <- function(outputPath) {
  runYears <- completedRunYears(outputPath)
  rulesFile <- file.path(outputPath, "harvestConstraintRules.csv")
  if (!file.exists(rulesFile))
    stop("No harvestConstraintRules.csv in ", outputPath, " (written by harvestConstraints_BC with ",
         ".writeOutputs = TRUE)", call. = FALSE)
  rules <- data.table::fread(rulesFile, colClasses = c(zoneLayer = "character", type = "character"),
                             na.strings = c("", "NA"))
  missingCols <- setdiff(c("ruleID", "zoneLayer", "type", "maxShare", "belowAge"), names(rules))
  if (length(missingCols))
    stop(rulesFile, " has no column ", paste(missingCols, collapse = ", "), call. = FALSE)
  rules <- rules[rules$type %in% "maxShareBelowAge"]
  empty <- data.table::data.table(year = integer(), zoneLayer = character(), youngShare = numeric(),
                                  maxShare = numeric(), ok = logical(), withinOneCell = logical(),
                                  ruleID = character(),
                                  belowAge = numeric(), zoneArea_ha = numeric(),
                                  youngArea_ha = numeric(), limit_ha = numeric(),
                                  excess_ha = numeric(), cutArea_ha = numeric())
  ## a completed run has an applied_<year>.csv for every year, whether or not there are share rules
  applied <- disturbanceTableFiles(outputPath, "applied")
  checkRunYears(names(applied), runYears, "applied", outputPath)
  if (!nrow(rules)) return(empty)
  bad <- is.na(rules$maxShare) | is.na(rules$belowAge)
  if (any(bad))
    stop(rulesFile, ": maxShareBelowAge rule(s) without maxShare or belowAge: ",
         paste(rules$ruleID[bad], collapse = ", "), call. = FALSE)
  zonesFile <- file.path(outputPath, "harvestConstraintZones.tif")
  if (!file.exists(zonesFile))
    stop(rulesFile, " has maxShareBelowAge rules but there is no harvestConstraintZones.tif", call. = FALSE)
  zones <- terra::rast(zonesFile)
  absent <- setdiff(rules$zoneLayer, names(zones))
  if (length(absent))
    stop("zone layer(s) ", paste(absent, collapse = ", "), " of ", rulesFile, " not in ", zonesFile,
         call. = FALSE)
  invFiles <- runInventoryFiles(outputPath, runYears)
  cellHa <- cellArea_ha(zones)
  inZone <- lapply(stats::setNames(unique(rules$zoneLayer), unique(rules$zoneLayer)), function(z)
    terra::values(zones[[z]], mat = FALSE) %in% 1)

  ## clearcut pixels by year, from the applied rows: a pixel whose applied rows that year are all
  ## clearcuts (whole pixel)
  cuts <- data.table::rbindlist(lapply(applied, function(f) {
    a <- data.table::fread(f, select = c("year", "pixelIndex", "type"))
    a[, list(clear = all(type %in% "clearcut")), by = c("year", "pixelIndex")][clear == TRUE,
      c("year", "pixelIndex")]
  }))
  if (!nrow(cuts)) cuts <- data.table::data.table(year = integer(), pixelIndex = integer())
  if (nrow(cuts) && any(cuts$pixelIndex < 1 | cuts$pixelIndex > length(cellHa)))
    stop("applied rows have pixelIndex values outside the grid of ", zonesFile, call. = FALSE)

  res <- lapply(seq_along(runYears), function(i) {
    y <- runYears[i]
    inv <- readYearInventory(invFiles[i], y, length(cellHa), zonesFile)
    age <- rep(NA_real_, length(cellHa))       # young clock after year y's harvest; NA = not in the model
    inModel <- logical(length(cellHa))
    age[inv$pixelIndex] <- youngClock(inv)
    inModel[inv$pixelIndex] <- TRUE
    young <- logical(length(cellHa))
    young[inv$pixelIndex] <- is.na(age[inv$pixelIndex])  # no biomass (and no ysd): young
    if (any(cuts$year <= y)) {
      lastCut <- cuts[year <= y, list(last = max(year)), by = "pixelIndex"]
      ## cleared earlier and not back in the inventory, or cleared this year
      cleared <- lastCut[!(pixelIndex %in% inv$pixelIndex) | last == y]
      age[cleared$pixelIndex] <- y - cleared$last
      young[cleared$pixelIndex] <- FALSE
      inModel[cleared$pixelIndex] <- TRUE
    }
    cutNow <- seq_along(cellHa) %in% cuts$pixelIndex[cuts$year == y]
    data.table::rbindlist(lapply(seq_len(nrow(rules)), function(k) {
      z <- inZone[[rules$zoneLayer[k]]] & inModel
      yng <- z & (young | (!is.na(age) & age < rules$belowAge[k]))
      zoneArea <- sum(cellHa[z])
      youngArea <- sum(cellHa[yng])
      limit <- rules$maxShare[k] * zoneArea
      tol <- if (any(z)) max(cellHa[z]) else 0
      data.table::data.table(
        year = as.integer(y), zoneLayer = rules$zoneLayer[k],
        youngShare = if (zoneArea > 0) youngArea / zoneArea else NA_real_,
        maxShare = as.numeric(rules$maxShare[k]), ok = youngArea <= limit,
        withinOneCell = youngArea <= limit + tol,
        ruleID = rules$ruleID[k], belowAge = as.numeric(rules$belowAge[k]),
        zoneArea_ha = zoneArea, youngArea_ha = youngArea, limit_ha = limit,
        excess_ha = youngArea - limit, cutArea_ha = sum(cellHa[z & cutNow]))
    }))
  })
  data.table::rbindlist(c(list(empty), res))
}

## Two checkZoneShares() tables of one run side by side, `zs` (young clock min(age,
## yearsSinceDisturbance)) and `zsAgeOnly` (the same inventories without yearsSinceDisturbance):
## joined by year, zoneLayer and ruleID, so a zone with several maxShareBelowAge rules pairs each rule
## with itself. Returns a data.table: year, zoneLayer, ruleID, belowAge, share, ok, shareAgeOnly,
## okAgeOnly. Stops if either table has a year, zone and rule more than once, or if the two tables do
## not hold the same year, zone and rule keys.
compareZoneSharesByClock <- function(zs, zsAgeOnly) {
  key <- c("year", "zoneLayer", "ruleID")
  for (t in list(zs, zsAgeOnly))
    if (anyDuplicated(t[, key, with = FALSE]))
      stop("compareZoneSharesByClock(): a year, zone and rule appear more than once", call. = FALSE)
  a <- zs[, list(year, zoneLayer, ruleID, belowAge, share = youngShare, ok)]
  b <- zsAgeOnly[, list(year, zoneLayer, ruleID, shareAgeOnly = youngShare, okAgeOnly = ok)]
  m <- merge(a, b, by = key, all = TRUE)
  if (anyNA(m$ok) || anyNA(m$okAgeOnly))
    stop("compareZoneSharesByClock(): the two tables do not hold the same years, zones and rules",
         call. = FALSE)
  m
}

## Whether two completed runs planned the same rows: TRUE when both have a planned_<year>.csv for
## every year of their run, for the same years, and the files are identical byte for byte; FALSE when
## the years or a file differ; NA, with the reason in attribute "reason", when either run has no
## planned files, has not completed, or lacks a planned file for a year of its run.
samePlannedRows <- function(outputPath, refPath) {
  na <- function(why) structure(NA, reason = why)
  files <- list()
  for (d in c(outputPath, refPath)) {
    yrs <- tryCatch(completedRunYears(d), error = function(e) NULL)
    if (is.null(yrs)) return(na(paste("no completed run in", d)))
    f <- list.files(file.path(d, "disturbanceTable"), "^planned_[0-9]+\\.csv$", full.names = TRUE)
    if (!length(f)) return(na(paste("no planned files in", d)))
    fy <- as.integer(sub("^planned_([0-9]+)\\.csv$", "\\1", basename(f)))
    if (length(setdiff(yrs, fy)))
      return(na(paste("planned files missing for years", paste(setdiff(yrs, fy), collapse = ", "),
                      "in", d)))
    files[[length(files) + 1L]] <- stats::setNames(f[order(fy)], sort(fy))
  }
  identical(names(files[[1]]), names(files[[2]])) &&
    all(unname(tools::md5sum(files[[1]])) == unname(tools::md5sum(files[[2]])))
}

## ---- Reforestation ----

## Forest that appears during a run on pixels that had none and were not disturbed: in a completed
## run, per year and zone, the pixels that are reforested that year. A pixel is reforested in year y
## when it has a row in that year's inventory (standInventory_year<y>.rds: forested pixels with
## cohorts), had none in any earlier year of the run, and had no applied row (applied_<year>.csv,
## any type, any source) in any earlier year of the run. So regrowth after a harvest or other
## disturbance in the run is not counted, nor are pixels of the first year's inventory. A pixel that
## enters the inventory in year y and is disturbed in y counts as reforested in y: the inventory is
## built before that year's disturbances, so it was new forest when it entered. The first year of
## the run is the reference (every pixel is then "new"): the table starts at the second.
## A reforestation event is an entry of a reforested pixel into the inventory (in the inventory in
## y, not in y - 1) while it is still undisturbed (no applied row before y): its first entry, the
## year it is reforested, and again each later re-entry after it left the inventory (its cohorts
## died). So a never-disturbed pixel that leaves and comes back counts once more each time it comes
## back, while it still counts once in cumPixels. A pixel of the first inventory that leaves and
## re-enters is no event (it was never reforested), nor is one re-entering after a disturbance.
## Zones: "all" (the whole grid) and each layer of harvestConstraintZones.tif (a pixel is in a zone
## where the layer is 1; zones may overlap; a layer named "all" stops). Areas are true cell areas
## (cellArea_ha()) of the grid: the zones file, or `grid` (a SpatRaster or a file path), which must
## then have the zones file's geometry (terra::compareGeom()) when there is one.
## Returns a data.table, one row per year (from the run's second year) and zone, in year then zone
## order: year, zone, newPixels and newArea_ha (pixels reforested that year), events (reforestation
## events that year), cumPixels and cumArea_ha (distinct pixels reforested since the start), cumEvents.
## Stops if the run did not complete, if an inventory file of a run year is missing or holds another
## year, if the applied files are not exactly the run's years, if a pixelIndex is outside the grid,
## or if `grid` and the zones file differ in geometry.
reforestation <- function(outputPath, grid = NULL) {
  runYears <- completedRunYears(outputPath)
  applied <- disturbanceTableFiles(outputPath, "applied")
  checkRunYears(names(applied), runYears, "applied", outputPath)
  invFiles <- runInventoryFiles(outputPath, runYears)
  zonesFile <- file.path(outputPath, "harvestConstraintZones.tif")
  zones <- NULL
  if (is.null(grid)) {
    if (!file.exists(zonesFile))
      stop("reforestation: no harvestConstraintZones.tif in ", outputPath, "; give the run's grid as `grid`",
           call. = FALSE)
    zones <- terra::rast(zonesFile)
    grid <- zones
    gridName <- zonesFile
  } else {
    if (is.character(grid)) grid <- terra::rast(grid)
    if (file.exists(zonesFile)) zones <- terra::rast(zonesFile)
    gridName <- "the given grid"
  }
  cellHa <- cellArea_ha(grid[[1]])
  nCell <- length(cellHa)
  if (!is.null(zones) && !identical(grid, zones) &&
      !isTRUE(terra::compareGeom(grid, zones, stopOnError = FALSE, messages = FALSE)))
    stop("reforestation: ", zonesFile, " is not on the given grid", call. = FALSE)
  if (!is.null(zones) && "all" %in% names(zones))
    stop("reforestation: ", zonesFile, " has a layer named \"all\", the name of the whole-grid zone",
         call. = FALSE)
  inZone <- c(list(all = rep(TRUE, nCell)),
              if (!is.null(zones)) lapply(stats::setNames(names(zones), names(zones)), function(z)
                terra::values(zones[[z]], mat = FALSE) %in% 1))

  ## first year of an applied row of each pixel
  ap <- data.table::rbindlist(lapply(applied, data.table::fread, select = c("year", "pixelIndex")))
  if (nrow(ap) && any(ap$pixelIndex < 1 | ap$pixelIndex > nCell))
    stop("applied rows have pixelIndex values outside the grid of ", gridName, call. = FALSE)
  firstDist <- rep(NA_integer_, nCell)
  if (nrow(ap)) {
    fd <- ap[, list(first = min(as.integer(year))), by = "pixelIndex"]
    firstDist[fd$pixelIndex] <- fd$first
  }

  seen <- logical(nCell)        # in the inventory of an earlier year
  prev <- logical(nCell)        # in the inventory of the year before
  reforested <- logical(nCell)  # reforested in this or an earlier year
  res <- vector("list", length(runYears))
  for (i in seq_along(runYears)) {
    y <- runYears[i]
    now <- logical(nCell)
    now[readYearInventory(invFiles[i], y, nCell, gridName)$pixelIndex] <- TRUE
    if (i > 1) {
      undisturbed <- is.na(firstDist) | firstDist >= y   # no applied row in an earlier year
      newPx <- now & !seen & undisturbed
      reforested <- reforested | newPx
      event <- now & !prev & reforested & undisturbed
      res[[i]] <- data.table::rbindlist(lapply(names(inZone), function(z) {
        zn <- inZone[[z]]
        data.table::data.table(year = as.integer(y), zone = z,
                               newPixels = sum(newPx & zn), newArea_ha = sum(cellHa[newPx & zn]),
                               events = sum(event & zn), cumPixels = sum(reforested & zn),
                               cumArea_ha = sum(cellHa[reforested & zn]))
      }))
    }
    seen <- seen | now
    prev <- now
  }
  empty <- data.table::data.table(year = integer(), zone = character(), newPixels = integer(),
                                  newArea_ha = numeric(), events = integer(), cumPixels = integer(),
                                  cumArea_ha = numeric())
  res <- data.table::rbindlist(c(list(empty), res))
  ## events summed over the years, per zone (rows are in year order)
  res[, cumEvents := cumsum(events), by = "zone"]
  res[]
}

## ---- Missing yield curves (ws3 planner) ----

## The missing-curve reports biomass_ws3Harvest writes in <outputPath>, missingCurves_year<YYYY>.csv
## (one per plan year with a stand whose curveID has no curve: curveID, usedCurveID, reason, area,
## nStands, exampleStandIDs), for the years of the completed run in the manifest, as one data.table
## with a `year` column first, in year order; zero rows when there is none. Files of years outside
## the run (left by another run in the same folder) are ignored, with a message naming them.
missingCurveReports <- function(outputPath) {
  runYears <- completedRunYears(outputPath)
  files <- list.files(outputPath, pattern = missingCurvesFilePattern, full.names = TRUE)
  years <- as.integer(sub("^missingCurves_year([0-9]+)\\.csv$", "\\1", basename(files)))
  out <- !years %in% runYears
  if (any(out))
    message("Ignored missing-curve reports of years outside the run (", min(runYears), "-",
            max(runYears), "): ", paste(basename(files[out]), collapse = ", "))
  files <- files[!out][order(years[!out])]
  years <- sort(years[!out])
  cols <- c("curveID", "usedCurveID", "reason", "area", "nStands", "exampleStandIDs")
  chr <- c("curveID", "usedCurveID", "reason", "exampleStandIDs")
  one <- function(f, y) {
    x <- if (is.null(f)) data.table::data.table(curveID = character(0), usedCurveID = character(0),
                                                reason = character(0), area = numeric(0),
                                                nStands = integer(0), exampleStandIDs = character(0))
         else {
           header <- names(data.table::fread(f, nrows = 0))
           if (!all(cols %in% header))
             stop(f, " lacks column(s) ", paste(setdiff(cols, header), collapse = ", "), call. = FALSE)
           data.table::fread(f, colClasses = list(character = chr))
         }
    data.table::data.table(year = rep(as.integer(y), nrow(x)), curveID = as.character(x$curveID),
                           usedCurveID = as.character(x$usedCurveID), reason = as.character(x$reason),
                           area = as.numeric(x$area), nStands = as.integer(x$nStands),
                           exampleStandIDs = as.character(x$exampleStandIDs))
  }
  data.table::rbindlist(c(list(one(NULL, integer(0))), Map(one, files, years)))
}

## Per plan year and reason (in order of appearance): the number of missing curve IDs, the stands that
## took a fallback (or were skipped) and their area (ha), from missingCurveReports()
missingCurveSummary <- function(reports) {
  g <- unique(data.frame(year = reports$year, reason = reports$reason))
  if (!nrow(g)) return(data.table::data.table(year = integer(0), reason = character(0),
                                              curves = integer(0), stands = integer(0),
                                              area_ha = numeric(0)))
  sel <- lapply(seq_len(nrow(g)), function(i) reports$year == g$year[i] & reports$reason %in% g$reason[i])
  data.table::data.table(year = g$year, reason = g$reason,
                         curves = vapply(sel, sum, integer(1)),
                         stands = vapply(sel, function(k) sum(reports$nStands[k]), integer(1)),
                         area_ha = vapply(sel, function(k) sum(reports$area[k]), numeric(1)))
}
