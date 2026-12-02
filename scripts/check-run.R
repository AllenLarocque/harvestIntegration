## The standard checks of one completed run, for any unit and either planner (R/checks.R): planned =
## applied cells each year, mass balance, no planned cell in a no-harvest zone, checkZoneShares(),
## reforestation(), harvested area (true ha) and removed biomass (t) per year, and the run's wall time
## and peak memory from its runMeasured.sh log (if given). Prints a summary and writes perYear.csv,
## zoneShares.csv and reforestation.csv in the run folder.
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

timing <- if (!is.na(logFile) && file.exists(logFile)) {
  l <- grep("^runMeasured:", readLines(logFile, warn = FALSE), value = TRUE)
  if (length(l)) tail(l, 1) else NA_character_
} else NA_character_

cat("\n== Summary ==\n")
summ <- data.table(
  check = c("unit", "planner", "years", "planned = applied cells every year", "largest yearly mass-balance relDiff",
            "planned cells in no-harvest zones", "zone-share rows ok (of rows; over by more than one cell)",
            "reforested area, cumulative (ha)", "harvested area, total (ha)", "harvested area per year (ha)",
            "removed biomass, total (t)", "run time and peak memory"),
  value = c(man$unit, man$planner, paste(man$startYear, man$endYear, sep = "-"),
            all(perYear$plannedCells == perYear$appliedCells),
            signif(max(mb$relDiff), 3),
            sum(nh$cellsInNoHarvestZones),
            if (nrow(zs)) paste0(sum(zs$ok), " of ", nrow(zs), "; ", sum(!zs$withinOneCell)) else "no rules",
            round(rf[zone == "all" & year == max(year)]$cumArea_ha),
            round(sum(perYear$area_ha)),
            paste(round(range(perYear$area_ha)), collapse = "-"),
            round(sum(perYear$removed_t)),
            timing))
print(summ)
