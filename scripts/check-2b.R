## Checks of the shared-inventory and constraints runs on TSA 40: the tables of the README section "Results: shared inventory and
## constraints". Reads the output folders of the runs (made with scripts/runMeasured.sh and
## scripts/saveRunObjects.R, see the README) and writes:
##   [outputs]/check-2b-full/netdown.csv (netdownReport() on run B);
##   [outputs]/check-2b-planned.csv (planned cells per year and run).
## Usage, from the project folder (needs data.table, terra and sf on the library path, e.g. a
## library with testthat as for the tests):
##   Rscript --no-init-file scripts/check-2b.R <official THLB geodatabase of the unit> [outputs]
## e.g. Rscript --no-init-file scripts/check-2b.R inputs/THLB/tsa40_thlb.gdb
## The run folders (under [outputs], default "outputs"):
##   check-2b/        run A: .standInventory <- FALSE; .thlbMethod <- "threshold"
##   check-2b-full/   run B: defaults
##   check-2b-deferrals/  run C: .includeDeferrals <- TRUE
##   check-2a-seeded/ the previous project (thlbBC + harvestConstraintsBC) re-run with seed 1,
##                    the reference of run A (optional)
args <- commandArgs(TRUE)
if (!length(args)) stop("usage: Rscript scripts/check-2b.R <official THLB gdb> [outputs folder]")
officialGdb <- args[1]
root <- if (length(args) > 1) args[2] else "outputs"
suppressPackageStartupMessages(library(data.table))
source(file.path("R", "checks.R"))

runDir <- function(r) file.path(root, r, "TSA40", "clearcut_R100", "natural", "rep1")
runs <- c(A = runDir("check-2b"), B = runDir("check-2b-full"), C = runDir("check-2b-deferrals"))
ref <- runDir("check-2a-seeded")
have <- file.exists(file.path(runs, "post", "thlb.tif")); names(have) <- names(runs)
if (!all(have)) message("not found (skipped): ", paste(names(runs)[!have], collapse = ", "))
post <- function(r, f) file.path(runs[[r]], "post", f)
readPlanned <- function(d, y) {
  x <- fread(file.path(d, "disturbanceTable", sprintf("planned_%d.csv", y)), colClasses = "character")
  setorderv(x, names(x)); x
}

## ---- planned cells per year; run A against the seeded reference ----
years <- completedRunYears(runs[[which(have)[1]]])
planned <- data.table(year = years)
if (dir.exists(ref)) {
  planned[, refSeeded := checkPlannedVsApplied(ref)$plannedCells]
  if (have["A"])
    planned[, A_identicalToRef := vapply(years, function(y)
      isTRUE(all.equal(readPlanned(ref, y), readPlanned(runs[["A"]], y), check.attributes = FALSE)),
      logical(1))]
}
for (r in names(runs)[have]) planned[, (r) := checkPlannedVsApplied(runs[[r]])$plannedCells]
print(planned)
fwrite(planned, file.path(root, "check-2b-planned.csv"))

## ---- checks and outputs per run ----
## areas are true cell areas (cellArea_ha(), R/checks.R): the grid is not equal-area
appliedHa <- function(d, cellHa) {
  ## applied cells of every year, from the applied rows of the disturbance table
  sum(vapply(completedRunYears(d), function(y) {
    a <- fread(file.path(d, "disturbanceTable", sprintf("applied_%d.csv", y)),
               select = "pixelIndex")
    sum(cellHa[unique(a$pixelIndex)])
  }, numeric(1)))
}
for (r in names(runs)[have]) {
  d <- runs[[r]]
  pa <- checkPlannedVsApplied(d); mb <- readMassBalance(d); nh <- checkNoHarvestZones(d)
  th <- terra::rast(post(r, "thlb.tif"))
  cellHa <- cellArea_ha(th)
  cat("\n== run", r, "(", d, ")\n",
      "planned = applied every year:", all(pa$plannedCells == pa$appliedCells),
      "| largest relDiff:", max(mb$relDiff),
      "| planned cells in noHarvest zones:", sum(nh$cellsInNoHarvestZones),
      "| harvested ha:", appliedHa(d, cellHa),
      "| THLB ha:", sum(cellHa[terra::values(th, mat = FALSE) %in% 1]), "\n")
  print(fread(file.path(d, "thlbReport.csv")))
}

## ---- run A against the seeded reference: THLB and rotation map ----
if (have["A"] && file.exists(file.path(ref, "post", "rotationMap.tif"))) {
  v <- function(f) terra::values(terra::rast(f), mat = FALSE)
  ta <- v(post("A", "thlb.tif")) %in% 1; tr <- v(file.path(ref, "post", "thlb.tif")) %in% 1
  ra <- v(post("A", "rotationMap.tif")); rr <- v(file.path(ref, "post", "rotationMap.tif"))
  differ <- xor(is.na(ra), is.na(rr)) | (!is.na(ra) & !is.na(rr) & abs(ra - rr) > 1e-3)
  cat("\nrun A vs seeded reference: THLB cells differing", sum(ta != tr),
      "| rotation-map cells differing in the THLB", sum(ta & differ), "\n")
}

## ---- leading species: the planner's rule against the inventory's, end of run B ----
if (have["B"]) {
  cd <- as.data.table(readRDS(post("B", "cohortData.rds")))
  cd[, speciesCode := as.character(speciesCode)]
  ## planner: species of the largest single cohort (several = a tie it breaks at random)
  st <- cd[, .(age = sum(B * age) / sum(B), sumB = sum(B),
               shp = paste(sort(unique(speciesCode[B == max(B)])), collapse = "|")), by = pixelGroup]
  ## inventory: largest summed B, ties to the first code in C-locale order (data.table sorts in C locale)
  bySp <- cd[, .(B = sum(B)), by = .(pixelGroup, speciesCode)]
  setorderv(bySp, c("pixelGroup", "B", "speciesCode"), c(1, -1, 1))
  st <- merge(st, bySp[, .SD[1], by = pixelGroup][, .(pixelGroup, inv = speciesCode)], by = "pixelGroup")
  pgm <- terra::values(terra::rast(post("B", "pixelGroupMap.tif")), mat = FALSE)
  th <- terra::values(terra::rast(post("B", "thlb.tif")), mat = FALSE) %in% 1
  px <- merge(data.table(pixelGroup = pgm[th])[!is.na(pixelGroup) & pixelGroup > 0], st,
              by = "pixelGroup")[sumB > 0 & age >= 50]  # minAgesToHarvest
  px[, tie := grepl("|", shp, fixed = TRUE)]
  px[, inTie := mapply(function(s, c) c %in% strsplit(s, "|", fixed = TRUE)[[1]], shp, inv)]
  cat("\nleading species, end of run B (THLB, stand age >= 50):", nrow(px), "pixels;",
      "planner's rule (no tie) differs from the inventory's:", sum(!px$tie & px$shp != px$inv),
      "| planner's rule is a tie:", sum(px$tie),
      "(inventory's species not among the tied:", sum(px$tie & !px$inTie), ")\n")

  ## ---- netdown ----
  zones <- terra::rast(file.path(runs[["B"]], "harvestConstraintZones.tif"))
  rules <- fread(file.path(runs[["B"]], "harvestConstraintRules.csv"))
  inv <- readRDS(post("B", "standInventory.rds"))
  nd <- netdownReport(terra::rast(post("B", "thlb.tif")), list(zones = zones, rules = rules),
                      officialGdb = officialGdb, forestedPixels = inv$pixelIndex)
  fwrite(nd, file.path(root, "check-2b-full", "netdown.csv"))
  cat("\nnetdown (", file.path(root, "check-2b-full", "netdown.csv"), "):\n"); print(nd)
}

## ---- deferrals: run C ----
if (have["C"]) {
  zones <- terra::rast(file.path(runs[["C"]], "harvestConstraintZones.tif"))
  thr <- terra::rast(post("C", "thlb.tif"))
  th <- terra::values(thr, mat = FALSE) %in% 1
  cellHa <- cellArea_ha(thr)
  if ("oldGrowthDeferral" %in% names(zones)) {
    z <- terra::values(zones[["oldGrowthDeferral"]], mat = FALSE) %in% 1
    others <- rowSums(terra::values(zones[[setdiff(names(zones), "oldGrowthDeferral")]]) == 1,
                      na.rm = TRUE) > 0
    cat("\ndeferral zone ha:", sum(cellHa[z]), "| in the THLB:", sum(cellHa[z & th]),
        sprintf("(%.1f%% of the zone, %.2f%% of the THLB)", 100 * sum(cellHa[z & th]) / sum(cellHa[z]),
                100 * sum(cellHa[z & th]) / sum(cellHa[th])),
        "| in the THLB and in no other zone:", sum(cellHa[z & th & !others]), "\n")
  } else cat("\nrun C has no oldGrowthDeferral zone\n")
}
