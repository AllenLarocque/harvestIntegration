## The standard checks of one completed run, for any unit and either planner (R/checks.R): planned =
## applied cells each year, mass balance, no planned cell in a no-harvest zone, checkZoneShares(),
## reforestation(), harvested area (true ha) and removed biomass (t) per year, and the run's wall time
## and peak memory from its runMeasured.sh log (if given). For a run with fire (.fire other than
## "none"), also fire per year (fireByYear(): burned cells on the landscape against the cells of the
## applied fire rows, area burned, biomass removed and the fire mass balance). The ws3 planner's
## missing-curve reports (missingCurves_year<YYYY>.csv: stands planned on a fallback curve, or skipped)
## are summarised per year; the summary row reads "0" when there are none. Prints a summary and
## writes perYear.csv, zoneShares.csv, reforestation.csv (and fireByYear.csv) in the run folder.
## Usage, from the project folder (needs data.table and terra on the library path):
##   Rscript --no-init-file scripts/check-run.R <run folder> [runMeasured log]
## e.g.
##   Rscript --no-init-file scripts/check-run.R outputs/tsa11-ws3-2050/TSA11/clearcut_R100/natural/rep1 logs/run-tsa11-ws3-2050.log
args <- commandArgs(TRUE)
if (!length(args)) stop("Usage: Rscript scripts/check-run.R <run folder> [runMeasured log]")
d <- args[1]
logFile <- if (length(args) > 1) args[2] else NA_character_
suppressPackageStartupMessages(library(data.table))
source(file.path("R", "checks.R"))

man <- readRunManifest(d)
cellHa <- cellArea_ha(terra::rast(file.path(d, "harvestConstraintZones.tif")))

## harvested area (true ha) and removed biomass (t) per year, from the applied rows
## (removedB is in g/m2 of the pixel; 1 ha = 1e4 m2; 1 t = 1e6 g)
pa <- checkPlannedVsApplied(d)
ap <- rbindlist(lapply(disturbanceTableFiles(d, "applied"), fread, select = c("year", "pixelIndex", "removedB")))
area <- unique(ap[, c("year", "pixelIndex")])[, list(area_ha = sum(cellHa[pixelIndex])), by = "year"]
bio <- ap[, list(removed_t = sum(removedB * cellHa[pixelIndex] * 1e4) / 1e6), by = "year"]
perYear <- merge(merge(pa, area, by = "year", all.x = TRUE), bio, by = "year", all.x = TRUE)
perYear[is.na(area_ha), `:=`(area_ha = 0, removed_t = 0)]
fwrite(perYear, file.path(d, "perYear.csv"))
cat("\n== Per year (true ha; removed biomass in t) ==\n")
print(perYear[, list(year, plannedCells, appliedCells, area_ha = round(area_ha), removed_t = round(removed_t))])

mb <- readMassBalance(d)
nh <- checkNoHarvestZones(d)  # stops on any planned cell in a no-harvest zone
zs <- checkZoneShares(d)
fwrite(zs, file.path(d, "zoneShares.csv"))
rf <- reforestation(d)
fwrite(rf, file.path(d, "reforestation.csv"))

cat("\n== Zone shares (checkZoneShares) ==\n")
if (nrow(zs)) {
  print(zs[, list(rowsOk = sum(ok), rows = .N, withinOneCell = sum(withinOneCell),
                  largestShare = round(max(youngShare), 4), maxShare = maxShare[1],
                  largestExcess_ha = round(max(excess_ha), 1)), by = "zoneLayer"])
} else cat("no maxShareBelowAge rules\n")

cat("\n== Reforestation (zone all, last year) ==\n")
print(rf[zone == "all" & year == max(year), list(year, cumPixels, cumArea_ha = round(cumArea_ha), cumEvents)])

mc <- missingCurveReports(d)
cat("\n== Missing yield curves (missingCurves_year*.csv: curves, stands, ha, by reason) ==\n")
if (nrow(mc)) print(missingCurveSummary(mc)[, list(year, reason, curves, stands, area_ha = round(area_ha, 1))]) else
  cat("none\n")

fire <- !is.null(man$fire) && !identical(man$fire, "none")
## .fireApply FALSE: the fire model ran but its burns were not applied, so there are no applied fire
## rows to check; report the burn maps' cells instead, and that no fire rows were written
notApplied <- fire && identical(man$fireApply, "FALSE")
if (notApplied) {
  fire <- FALSE
  ## the burn maps of the manifest's years only
  runYears <- seq(as.integer(man$startYear), as.integer(man$endYear))
  burnFiles <- list.files(d, pattern = "^rstCurrentBurn_year[0-9]{4}\\.tif$", full.names = TRUE)
  burnFiles <- burnFiles[as.integer(sub("^rstCurrentBurn_year([0-9]{4})\\.tif$", "\\1", basename(burnFiles))) %in% runYears]
  burnCells <- vapply(burnFiles, function(f) { v <- terra::values(terra::rast(f), mat = FALSE)
                                               sum(!is.na(v) & v > 0) }, numeric(1))
  fireRowFiles <- tryCatch(disturbanceTableFiles(d, "appliedFire"), error = function(e) character(0))
  burnYears <- as.integer(sub("^rstCurrentBurn_year([0-9]{4})\\.tif$", "\\1", basename(burnFiles)))
  missingBurnYears <- setdiff(runYears, burnYears)
  cat("\n== Fire model ran, burns not applied (.fireApply = FALSE) ==\n")
  cat("burn-map cells over all years:", sum(burnCells), "; applied fire files:", length(fireRowFiles),
      "; years without a burn map:", length(missingBurnYears), "\n")
  ## a valid control: a burn map every year, the fire model burned somewhere, nothing applied
  notAppliedProblems <- c(
    if (length(missingBurnYears)) paste0("no burn map for ", length(missingBurnYears), " year(s), first ",
                                         min(missingBurnYears)),
    if (!sum(burnCells)) "the burn maps have no burned cell (the fire model never burned)",
    if (length(fireRowFiles)) paste0(length(fireRowFiles), " applied fire file(s) written"))
}
if (fire) {
  pgm <- terra::rast(file.path(d, sprintf("pixelGroupMap_year%d.tif", as.integer(man$endYear))))
  fy <- fireByYear(d, cellHa, landscape = !is.na(terra::values(pgm, mat = FALSE)))
  fwrite(fy, file.path(d, "fireByYear.csv"))
  cat("\n== Fire per year (true ha; removed biomass in t) ==\n")
  print(fy[, list(year, burnedCells, fireRowCells, fireRows, burned_ha = round(burned_ha),
                  removed_t = round(removed_t), fireRelDiff = signif(fireRelDiff, 3))])
}

timing <- if (!is.na(logFile) && file.exists(logFile)) {
  l <- grep("^runMeasured:", readLines(logFile, warn = FALSE), value = TRUE)
  if (length(l)) tail(l, 1) else NA_character_
} else NA_character_

cat("\n== Summary ==\n")
summ <- data.table(
  check = c("unit", "planner", "years", "planned = applied cells every year", "largest yearly mass-balance relDiff",
            "planned cells in no-harvest zones", "zone-share rows ok (of rows; over by more than one cell)",
            "reforested area, cumulative (ha)", "harvested area, total (ha)", "harvested area per year (ha)",
            "removed biomass, total (t)", "missing-curve fallbacks (stands; ha)", "run time and peak memory"),
  value = c(man$unit, man$planner, paste(man$startYear, man$endYear, sep = "-"),
            all(perYear$plannedCells == perYear$appliedCells),
            signif(max(mb$relDiff), 3),
            sum(nh$cellsInNoHarvestZones),
            if (nrow(zs)) paste0(sum(zs$ok), " of ", nrow(zs), "; ", sum(!zs$withinOneCell)) else "no rules",
            round(rf[zone == "all" & year == max(year)]$cumArea_ha),
            round(sum(perYear$area_ha)),
            paste(round(range(perYear$area_ha)), collapse = "-"),
            round(sum(perYear$removed_t)),
            if (nrow(mc)) paste0(sum(mc$nStands), "; ", round(sum(mc$area), 1)) else "0",
            timing))
if (fire) summ <- rbind(summ, data.table(
  check = c("fire model", "applied fire cells = burned cells every year", "largest yearly fire mass-balance relDiff",
            "burned area, total (ha)", "burned area per year (ha)", "biomass removed by fire, total (t)"),
  value = c(man$fire, all(fy$fireRowCells == fy$burnedCells), signif(max(fy$fireRelDiff), 3),
            round(sum(fy$burned_ha)), paste(round(range(fy$burned_ha)), collapse = "-"),
            round(sum(fy$removed_t)))))
if (notApplied) summ <- rbind(summ, data.table(
  check = c("fire model", "burns applied", "applied fire files (expected 0)", "burn-map cells, all years"),
  value = c(man$fire, "no (.fireApply = FALSE)", length(fireRowFiles), sum(burnCells))))
print(summ)
if (notApplied && length(notAppliedProblems))
  stop("not a valid run without burn application: ", paste(notAppliedProblems, collapse = "; "), call. = FALSE)
