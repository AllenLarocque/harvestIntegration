## Checks of a ws3 planner run on TSA 40 (README sections "Results: the ws3 planner" and after),
## against simpleHarvestPlanning's run B of the shared-inventory runs (scripts/check-2b.R) and a
## rerun of run B's settings. Prints the tables and writes, in [outputs]/[wsRun]/: perYear.csv
## (planned and applied cells, harvested area and removed biomass per year, the ws3 run and run B),
## zoneShares.csv (checkZoneShares() of the ws3 run), zoneSharesAgeOnly.csv (the same with the
## inventories' yearsSinceDisturbance column dropped, i.e. the young clock by cohort age only),
## zoneSharesPlanPopulation.csv (runs longer than one plan; below), youngClockAtPlans.csv (the young
## clock in the inventories of the plan years) and reforestation.csv
## (reforestation()); and in [outputs]/[simpleRun]/: zoneShares.csv, zoneSharesAgeOnly.csv and
## reforestation.csv of the rerun. With [wsRef] and [simpleRef] (earlier runs of the same settings),
## it also says whether each run planned the same rows as its reference (planned_<year>.csv
## identical byte for byte).
## Usage, from the project folder (needs data.table and terra on the library path, e.g. a library
## with testthat as for the tests):
##   Rscript --no-init-file scripts/check-2c.R [outputs] [wsRun] [simpleRun] [wsRef] [simpleRef]
## [outputs] defaults to "outputs"; the other arguments are run folders under it:
##   [wsRun]     the ws3 run (.planner <- "ws3"; scripts/runMeasured.sh, then scripts/saveRunObjects.R),
##               default "check-2c-ws3" (run W, 2025-2035); e.g. "check-2c-ws3-2044" (run W2) or
##               "check-2c-ws3-2044-ysd" (run W3)
##   [simpleRun] the rerun of run B's settings (the defaults; optional), default "check-2c-simple";
##               e.g. "check-2c-simple-ysd" (run B2)
##   [wsRef], [simpleRef]  optional references for the planned-rows comparison, e.g.
##               "check-2c-ws3-2044" and "check-2c-simple"
## Run B itself is read from check-2b-full/ (optional).
args <- commandArgs(TRUE)
root <- if (length(args)) args[1] else "outputs"
wsRun <- if (length(args) > 1) args[2] else "check-2c-ws3"
simpleRun <- if (length(args) > 2) args[3] else "check-2c-simple"
wsRef <- if (length(args) > 3) args[4] else NA_character_
simpleRef <- if (length(args) > 4) args[5] else NA_character_
suppressPackageStartupMessages(library(data.table))
source(file.path("R", "checks.R"))

runDir <- function(r) file.path(root, r, "TSA40", "clearcut_R100", "natural", "rep1")

## checkZoneShares() of run folder `d` with each year's inventory replaced by edit(inv, year): in a
## temporary folder holding links to the run's files (never changed) and the edited inventories
zoneSharesWith <- function(d, edit) {
  tmp <- tempfile("zoneShares")
  dir.create(tmp)
  linked <- c(basename(runManifestFile(d)), "harvestConstraintRules.csv", "harvestConstraintZones.tif",
              "disturbanceTable")
  for (f in linked) file.symlink(normalizePath(file.path(d, f)), file.path(tmp, f))
  on.exit({
    ## remove the links first (never their targets), then the copies
    links <- file.path(tmp, linked)
    file.remove(links[nzchar(Sys.readlink(links))])
    unlink(tmp, recursive = TRUE)
  })
  for (y in completedRunYears(d)) {
    f <- sprintf("standInventory_year%d.rds", y)
    saveRDS(edit(readRDS(file.path(d, f)), y), file.path(tmp, f))
  }
  checkZoneShares(tmp)
}

## zone shares by cohort age only (the yearsSinceDisturbance column dropped), against `zs`
ageOnlyComparison <- function(d, zs, run) {
  if (!nrow(zs)) {  # no maxShareBelowAge rule: nothing to compare
    cat("no maxShareBelowAge rules: no age-only comparison\n")
    return(invisible(NULL))
  }
  zsA <- zoneSharesWith(d, function(inv, y) {
    if ("yearsSinceDisturbance" %in% names(inv)) inv[, yearsSinceDisturbance := NULL]
    inv
  })
  fwrite(zsA, file.path(root, run, "zoneSharesAgeOnly.csv"))
  m <- compareZoneSharesByClock(zs, zsA)   # by year, zone and rule
  cat("rows ok, young clock min(age, ysd) / age only, by zone and rule:\n")
  print(m[, list(ok = sum(ok), okAgeOnly = sum(okAgeOnly), rows = .N), by = c("zoneLayer", "ruleID")])
  diff <- m[abs(share - shareAgeOnly) > 1e-12]
  cat("zone-years whose share differs:", nrow(diff), "\n")
  if (nrow(diff)) print(diff[, list(year, zoneLayer, ruleID, share = round(share, 4),
                                    shareAgeOnly = round(shareAgeOnly, 4), ok, okAgeOnly)])
  inv <- readRDS(file.path(d, sprintf("standInventory_year%d.rds", max(zs$year))))
  if ("yearsSinceDisturbance" %in% names(inv))
    cat("last inventory: rows with yearsSinceDisturbance", sum(!is.na(inv$yearsSinceDisturbance)), "of",
        nrow(inv), "; of them with yearsSinceDisturbance < age:",
        sum(inv$yearsSinceDisturbance < inv$age, na.rm = TRUE), "\n")
}

## whether run folder `d` planned the same rows as the reference run `ref` (samePlannedRows():
## byte-identical files for every run year; "unavailable" when either has no planned files or misses a year)
reportSamePlannedRows <- function(d, ref, label) {
  if (is.na(ref)) return(invisible(NULL))
  same <- samePlannedRows(d, runDir(ref))
  cat(label, "planned the same rows as", ref, "in every year:",
      if (is.na(same)) paste0("unavailable (", attr(same, "reason"), ")") else same, "\n")
}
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
ageOnlyComparison(W, zs, wsRun)
reportSamePlannedRows(W, wsRef, "Run W")

## Diagnostic for runs longer than one plan: the zone shares counting only the pixels the latest plan
## could see (in the inventory of its year, or cut by then) and the pixels cut later. Pixels that
## first enter the inventory after that plan (cohorts established later on pixels it did not hold)
## are left out; the difference to the table above is their effect.
planYears <- as.integer(sub("^ws3HarvestSchedule_year([0-9]+)\\.rds$", "\\1",
                            list.files(W, "^ws3HarvestSchedule_year[0-9]+\\.rds$")))
lastPlan <- if (length(planYears)) max(planYears) else NA_integer_
if (!is.na(lastPlan) && nrow(zs) && max(zs$year) > lastPlan) {
  ap <- unique(rbindlist(lapply(disturbanceTableFiles(W, "applied"), fread, select = c("year", "pixelIndex"))))
  seen <- union(readRDS(file.path(W, sprintf("standInventory_year%d.rds", lastPlan)))$pixelIndex,
                ap[year <= lastPlan]$pixelIndex)
  zsP <- zoneSharesWith(W, function(inv, y)
    if (y > lastPlan) inv[pixelIndex %in% union(seen, ap$pixelIndex)] else inv)[year >= lastPlan]
  cat("\n== Run W: zone shares from", lastPlan, "on, on the pixels the", lastPlan, "plan could see ==\n")
  print(zsP[, list(year, zoneLayer, youngShare = round(youngShare, 4), ok, excess_ha = round(excess_ha, 1))])
  print(zsP[, list(ok = sum(ok), rows = .N, largestShare = round(max(youngShare), 4),
                   largestExcess_ha = round(max(excess_ha), 1)), by = "zoneLayer"])
  newPx <- setdiff(readRDS(file.path(W, sprintf("standInventory_year%d.rds", max(zs$year))))$pixelIndex,
                   union(seen, ap$pixelIndex))
  cat("pixels in the", max(zs$year), "inventory that the", lastPlan, "plan did not hold and that were never cut:",
      length(newPx), "\n")
  fwrite(zsP, file.path(root, wsRun, "zoneSharesPlanPopulation.csv"))
}

## The young clock in the inventories the ws3 plans read (plan years): per maxShareBelowAge rule, the
## inventory rows in its zone, those with a yearsSinceDisturbance value, those young by
## min(age, yearsSinceDisturbance) < belowAge, and those young by that clock but not by age alone
rulesW <- fread(file.path(W, "harvestConstraintRules.csv"))[type %in% "maxShareBelowAge"]
if (length(planYears) && nrow(rulesW)) {
  zonesW <- terra::rast(file.path(W, "harvestConstraintZones.tif"))
  clockAtPlans <- rbindlist(lapply(sort(planYears), function(y) {
    inv <- readRDS(file.path(W, sprintf("standInventory_year%d.rds", y)))
    ysd <- if ("yearsSinceDisturbance" %in% names(inv)) inv$yearsSinceDisturbance else rep(NA_integer_, nrow(inv))
    clock <- youngClock(inv)
    rbindlist(lapply(seq_len(nrow(rulesW)), function(k) {
      inZ <- terra::values(zonesW[[rulesW$zoneLayer[k]]], mat = FALSE)[inv$pixelIndex] %in% 1
      b <- rulesW$belowAge[k]
      data.table(planYear = y, ruleID = rulesW$ruleID[k], belowAge = b,
                 invRows = nrow(inv), invRowsWithYsd = sum(!is.na(ysd)),
                 zoneRows = sum(inZ), zoneRowsWithYsd = sum(inZ & !is.na(ysd)),
                 youngByClock = sum(inZ & !is.na(clock) & clock < b),
                 youngByClockNotAge = sum(inZ & !is.na(clock) & clock < b & !(inv$age < b) %in% TRUE))
    }))
  }))
  cat("\n== Run W: the young clock in the plan years' inventories ==\n")
  print(clockAtPlans)
  fwrite(clockAtPlans, file.path(root, wsRun, "youngClockAtPlans.csv"))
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
  ageOnlyComparison(S, zsS, simpleRun)
  reportSamePlannedRows(S, simpleRef, "Rerun of run B")
}

## reforestation (new forest on pixels without forest and undisturbed in the run), each run
reportReforestation <- function(d, run, label) {
  rf <- reforestation(d)
  cat("\n==", label, ": reforestation (reforestation(); from the second year) ==\n")
  print(rf[zone == "all", list(year, newPixels, newArea_ha = round(newArea_ha, 1), events,
                               cumPixels, cumArea_ha = round(cumArea_ha), cumEvents)])
  if (nrow(rf)) print(rf[year == max(year), list(zone, cumPixels, cumArea_ha = round(cumArea_ha), cumEvents)])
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
