## Checks of the ws3 planner run on TSA 40 (README section "Results: the ws3 planner"), against
## simpleHarvestPlanning's run B of the shared-inventory runs (scripts/check-2b.R). Prints the
## tables and writes, in [outputs]/check-2c-ws3/: perYear.csv (planned and applied cells, harvested
## area and removed biomass per year, both runs) and zoneShares.csv (checkZoneShares() of the ws3
## run); and zoneShares.csv in [outputs]/check-2c-simple/ (checkZoneShares() of the rerun of run B's
## settings, which saves the yearly inventory and plans the same rows as run B); and reforestation.csv
## (reforestation(): new forest pixels per year and zone) in each of the two run folders.
## Usage, from the project folder (needs data.table and terra on the library path, e.g. a library
## with testthat as for the tests):
##   Rscript --no-init-file scripts/check-2c.R [outputs] [wsRun] [simpleRun]
## [wsRun] is the ws3 run's folder under [outputs] (default "check-2c-ws3"; "check-2c-ws3-2044" for
## run W2, 2025-2044); perYear.csv, zoneShares.csv and reforestation.csv are written there.
## [simpleRun] is the folder of the simple planner's rerun (default "check-2c-simple").
## The run folders (under [outputs], default "outputs"):
##   check-2c-ws3/   run W: .planner <- "ws3" (scripts/runMeasured.sh, then scripts/saveRunObjects.R)
##   check-2b-full/  run B: the defaults (simpleHarvestPlanning)
##   check-2c-simple/ run B's settings rerun on this version (optional; for its zone shares)
args <- commandArgs(TRUE)
root <- if (length(args)) args[1] else "outputs"
wsRun <- if (length(args) > 1) args[2] else "check-2c-ws3"
simpleRun <- if (length(args) > 2) args[3] else "check-2c-simple"
suppressPackageStartupMessages(library(data.table))
source(file.path("R", "checks.R"))

runDir <- function(r) file.path(root, r, "TSA40", "clearcut_R100", "natural", "rep1")
W <- runDir(wsRun)
B <- runDir("check-2b-full")
cellHa <- cellArea_ha(terra::rast(file.path(W, "harvestConstraintZones.tif")))

## harvested area (true ha) and removed biomass (t) per year, from the applied rows
perYearOf <- function(d, label) {
  pa <- checkPlannedVsApplied(d)
  files <- disturbanceTableFiles(d, "applied")
  ap <- rbindlist(lapply(files, fread, select = c("year", "pixelIndex", "removedB")))
  px <- unique(ap[, c("year", "pixelIndex")])
  area <- px[, list(area_ha = sum(cellHa[pixelIndex])), by = "year"]
  ## removedB is in g/m2 of the pixel; 1 ha = 1e4 m2; 1 t = 1e6 g
  bio <- ap[, list(removed_t = sum(removedB * cellHa[pixelIndex] * 1e4) / 1e6), by = "year"]
  res <- merge(merge(pa, area, by = "year", all.x = TRUE), bio, by = "year", all.x = TRUE)
  res[is.na(area_ha), `:=`(area_ha = 0, removed_t = 0)]
  setnames(res, setdiff(names(res), "year"), paste0(label, "_", setdiff(names(res), "year")))
  res
}
perYear <- perYearOf(W, "W")
if (file.exists(runManifestFile(B))) perYear <- merge(perYear, perYearOf(B, "B"), by = "year", all = TRUE)
cat("\n== Per year (true ha; removed biomass in t) ==\n")
print(perYear)
## each run's totals over its own years (the merged table is NA where a run has no year)
runTotal <- function(label) {
  a <- perYear[[paste0(label, "_area_ha")]]
  keep <- !is.na(a)
  paste0(label, " ", min(perYear$year[keep]), "-", max(perYear$year[keep]), ": ", round(sum(a[keep])), " ha, ",
         round(sum(perYear[[paste0(label, "_removed_t")]][keep])), " t")
}
cat("\nTotals: ", runTotal("W"), if ("B_area_ha" %in% names(perYear)) paste0("; ", runTotal("B")), "\n", sep = "")
fwrite(perYear, file.path(root, wsRun, "perYear.csv"))

cat("\n== Run W: planned = applied, mass balance, no-harvest zones ==\n")
cat("planned = applied cells every year:", all(perYear$W_plannedCells == perYear$W_appliedCells), "\n")
mb <- readMassBalance(W)
cat("largest yearly relDiff:", max(mb$relDiff), "\n")
print(checkNoHarvestZones(W))

cat("\n== Run W: zone shares (checkZoneShares) ==\n")
zs <- checkZoneShares(W)
print(zs[, list(year, zoneLayer, youngShare = round(youngShare, 4), maxShare, ok, withinOneCell,
                zoneArea_ha = round(zoneArea_ha), youngArea_ha = round(youngArea_ha, 1),
                excess_ha = round(excess_ha, 1), cutArea_ha = round(cutArea_ha, 1))])
fwrite(zs, file.path(root, wsRun, "zoneShares.csv"))
cat("rows ok:", sum(zs$ok), "of", nrow(zs), "; not ok but within one cell:", sum(!zs$ok & zs$withinOneCell),
    "; over by more than one cell:", sum(!zs$withinOneCell), "\n")
if (any(!zs$ok)) print(zs[ok == FALSE, list(year, zoneLayer, youngShare, maxShare, excess_ha, withinOneCell)])

## Diagnostic for runs longer than one plan: the zone shares counting only the pixels the latest plan
## could see (in the inventory of its year, or cut by then) and the pixels cut later. Pixels that
## first enter the inventory after that plan (cohorts established later on pixels it did not hold)
## are left out; the difference to the table above is their effect.
planYears <- as.integer(sub("^ws3HarvestSchedule_year([0-9]+)\\.rds$", "\\1",
                            list.files(W, "^ws3HarvestSchedule_year[0-9]+\\.rds$")))
lastPlan <- if (length(planYears)) max(planYears) else NA_integer_
if (!is.na(lastPlan) && max(zs$year) > lastPlan) {
  tmp <- file.path(tempfile("planPopulation"))
  dir.create(tmp)
  for (f in c(basename(runManifestFile(W)), "harvestConstraintRules.csv", "harvestConstraintZones.tif",
              "disturbanceTable"))
    file.symlink(normalizePath(file.path(W, f)), file.path(tmp, f))
  ap <- unique(rbindlist(lapply(disturbanceTableFiles(W, "applied"), fread, select = c("year", "pixelIndex"))))
  seen <- union(readRDS(file.path(W, sprintf("standInventory_year%d.rds", lastPlan)))$pixelIndex,
                ap[year <= lastPlan]$pixelIndex)
  for (y in sort(unique(zs$year))) {
    inv <- readRDS(file.path(W, sprintf("standInventory_year%d.rds", y)))
    if (y > lastPlan) inv <- inv[pixelIndex %in% union(seen, ap$pixelIndex)]
    saveRDS(inv, file.path(tmp, sprintf("standInventory_year%d.rds", y)))
  }
  zsP <- checkZoneShares(tmp)[year >= lastPlan]
  cat("\n== Run W: zone shares from", lastPlan, "on, on the pixels the", lastPlan, "plan could see ==\n")
  print(zsP[, list(year, zoneLayer, youngShare = round(youngShare, 4), ok, excess_ha = round(excess_ha, 1))])
  print(zsP[, list(ok = sum(ok), rows = .N, largestShare = round(max(youngShare), 4),
                   largestExcess_ha = round(max(excess_ha), 1)), by = "zoneLayer"])
  newPx <- setdiff(readRDS(file.path(W, sprintf("standInventory_year%d.rds", max(zs$year))))$pixelIndex,
                   union(seen, ap$pixelIndex))
  cat("pixels in the", max(zs$year), "inventory that the", lastPlan, "plan did not hold and that were never cut:",
      length(newPx), "\n")
  fwrite(zsP, file.path(root, wsRun, "zoneSharesPlanPopulation.csv"))
  ## remove the temporary folder: the links first (never their targets), then the copies
  links <- file.path(tmp, c(basename(runManifestFile(W)), "harvestConstraintRules.csv",
                            "harvestConstraintZones.tif", "disturbanceTable"))
  file.remove(links[nzchar(Sys.readlink(links))])
  unlink(tmp, recursive = TRUE)
}

## the same for the simple planner (the rerun of run B's settings)
S <- runDir(simpleRun)
if (file.exists(runManifestFile(S))) {
  cat("\n== Rerun of run B (simpleHarvestPlanning): zone shares (checkZoneShares) ==\n")
  zsS <- checkZoneShares(S)
  print(zsS[, list(year, zoneLayer, youngShare = round(youngShare, 4), maxShare, ok, withinOneCell,
                   excess_ha = round(excess_ha, 1), cutArea_ha = round(cutArea_ha, 1))])
  fwrite(zsS, file.path(root, simpleRun, "zoneShares.csv"))
  cat("rows ok:", sum(zsS$ok), "of", nrow(zsS), "; not ok but within one cell:",
      sum(!zsS$ok & zsS$withinOneCell), "; over by more than one cell:", sum(!zsS$withinOneCell), "\n")
}

## reforestation (new forest on pixels without forest and undisturbed in the run), each run
reportReforestation <- function(d, run, label) {
  rf <- reforestation(d)
  cat("\n==", label, ": reforestation (reforestation(); from the second year) ==\n")
  print(rf[zone == "all", list(year, newPixels, newArea_ha = round(newArea_ha, 1), events,
                               cumPixels, cumArea_ha = round(cumArea_ha), cumEvents)])
  print(rf[year == max(year), list(zone, cumPixels, cumArea_ha = round(cumArea_ha), cumEvents)])
  fwrite(rf, file.path(root, run, "reforestation.csv"))
}
reportReforestation(W, wsRun, "Run W")
if (file.exists(runManifestFile(S))) reportReforestation(S, simpleRun, "Rerun of run B")

## ws3's planned volume per period (m3, from its own yield curves and areas)
for (f in list.files(W, "^ws3HarvestSchedule_year[0-9]+\\.rds$", full.names = TRUE)) {
  cat("\n==", basename(f), "(ws3's planned volume per period, m3) ==\n")
  print(readRDS(f))
}

## time of each ws3 plan (from the clock times of the events, scripts/saveRunObjects.R)
cf <- file.path(W, "post", "completed.rds")
if (file.exists(cf)) {
  cd <- as.data.table(readRDS(cf))
  ## ._clockTime: when the event finished; ._prevEventTimeFinish: when the one before it did
  cd[, dur_s := as.numeric(difftime(`._clockTime`, `._prevEventTimeFinish`, units = "secs"))]
  cat("\n== Duration of the planner's events (s) ==\n")
  print(cd[moduleName %in% c("biomass_ws3Harvest", "biomass_yieldTablesWS3"),
           list(eventTime, moduleName, eventType, dur_s = round(dur_s, 1))])
}
