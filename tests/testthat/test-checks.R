## Checks of the harvest chain's yearly files (R/checks.R) on a fixture: the disturbanceTable/ folder
## written by a 4 x 4 simulation of disturbanceApply_LandR for 2025 and 2026 with checkMassBalance =
## TRUE (fixtures/make-disturbanceTable.R), with the run manifest of a completed 2025-2026 run
## (fixtures/runManifest.dcf). 2025: clearcuts on pixels 1 and 9, and two rows on pixel 3; 2026: a
## partial cut on pixel 2 and a clearcut on pixel 10. The harvest-constraint files next to them and
## the netdown fixtures in fixtures/netdown/ are written by fixtures/make-constraints.R: zone
## "protected" (noHarvest) on pixels 13-16, zone "uwr" (minAge) on pixels 1, 2, 5 and 9; THLB on
## pixels 1-6; one official THLB polygon per row with thlb_fact 1, 0.5, 0.3 and 0.
## From the project folder (testthat and data.table must be on the library path):
##   Rscript --no-init-file -e 'testthat::test_file("tests/testthat/test-checks.R")'

source(testthat::test_path("..", "..", "R", "checks.R"))
fixture <- testthat::test_path("fixtures")  # the outputPath; the files are in its disturbanceTable/

## a copy of the fixture folder that a test can change
fixtureCopy <- function() {
  tmp <- tempfile("checks_")
  dir.create(file.path(tmp, "disturbanceTable"), recursive = TRUE)
  file.copy(list.files(file.path(fixture, "disturbanceTable"), full.names = TRUE),
            file.path(tmp, "disturbanceTable"))
  file.copy(file.path(fixture, c("runManifest.dcf", "harvestConstraintZones.tif",
                                 "harvestConstraintRules.csv")), tmp)
  tmp
}

## sets fields of the run manifest in a fixture copy
setManifest <- function(dir, ...) {
  f <- file.path(dir, "runManifest.dcf")
  m <- read.dcf(f)
  new <- list(...)
  for (nm in names(new)) m[1, nm] <- as.character(new[[nm]])
  write.dcf(m, f)
}

test_that("readMassBalance() returns every year's row, in year order", {
  mb <- readMassBalance(fixture)
  expect_s3_class(mb, "data.table")
  expect_identical(names(mb), c("year", "removedB_total", "deltaB", "relDiff"))
  expect_identical(mb$year, c(2025L, 2026L))
  expect_equal(mb$removedB_total, c(25000, 12000))
  expect_true(all(mb$relDiff < 1e-6))
})

test_that("checkPlannedVsApplied() counts distinct planned and applied pixels per year", {
  pa <- checkPlannedVsApplied(fixture)
  expect_s3_class(pa, "data.table")
  expect_identical(names(pa), c("year", "plannedCells", "appliedCells"))
  expect_identical(pa$year, c(2025L, 2026L))
  expect_identical(pa$plannedCells, c(3L, 2L))  # pixel 3 has two rows in 2025 but counts once
  expect_identical(pa$appliedCells, pa$plannedCells)
})

test_that("a year with header-only files counts 0 cells; a missing file counts NA", {
  tmp <- fixtureCopy()
  hdr <- function(f) readLines(file.path(tmp, "disturbanceTable", f), n = 1)
  writeLines(hdr("planned_2025.csv"), file.path(tmp, "disturbanceTable", "planned_2027.csv"))
  writeLines(hdr("applied_2025.csv"), file.path(tmp, "disturbanceTable", "applied_2027.csv"))
  file.remove(file.path(tmp, "disturbanceTable", "applied_2026.csv"))
  setManifest(tmp, endYear = 2027)
  pa <- checkPlannedVsApplied(tmp)
  expect_identical(pa$year, c(2025L, 2026L, 2027L))
  expect_identical(pa$plannedCells, c(3L, 2L, 0L))
  expect_identical(pa$appliedCells, c(3L, NA, 0L))
})

test_that("both stop when the folder has none of their files", {
  tmp <- tempfile("checks_")
  dir.create(file.path(tmp, "disturbanceTable"), recursive = TRUE)
  file.copy(file.path(fixture, "runManifest.dcf"), tmp)
  expect_error(readMassBalance(tmp), "massBalance_")
  expect_error(checkPlannedVsApplied(tmp), "planned_")
  expect_error(readMassBalance(file.path(tmp, "nothing")), "No run manifest")
})

test_that("checkPlannedVsApplied() stops on a planned or applied file without pixelIndex or year", {
  ## malformed copies of the fixture: one column dropped from one file
  dropColumn <- function(file, column) {
    tmp <- fixtureCopy()
    f <- file.path(tmp, "disturbanceTable", file)
    x <- utils::read.csv(f, colClasses = "character")
    utils::write.csv(x[setdiff(names(x), column)], f, row.names = FALSE, quote = FALSE)
    tmp
  }
  expect_error(checkPlannedVsApplied(dropColumn("planned_2026.csv", "pixelIndex")),
               "planned_2026\\.csv.*pixelIndex")
  expect_error(checkPlannedVsApplied(dropColumn("applied_2025.csv", "year")),
               "applied_2025\\.csv.*year")
  ## a header-only file without the column is refused too, not counted as 0 cells
  tmp <- fixtureCopy()
  writeLines("year,speciesCode", file.path(tmp, "disturbanceTable", "applied_2027.csv"))
  writeLines(readLines(file.path(tmp, "disturbanceTable", "planned_2025.csv"), n = 1),
             file.path(tmp, "disturbanceTable", "planned_2027.csv"))
  setManifest(tmp, endYear = 2027)
  expect_error(checkPlannedVsApplied(tmp), "applied_2027\\.csv.*pixelIndex")
})

test_that("both stop on a folder without a run manifest", {
  tmp <- fixtureCopy()
  file.remove(file.path(tmp, "runManifest.dcf"))
  expect_error(readMassBalance(tmp), "No run manifest")
  expect_error(checkPlannedVsApplied(tmp), "No run manifest")
})

test_that("an interrupted run (manifest still 'running') is refused", {
  tmp <- fixtureCopy()
  setManifest(tmp, status = "running", completed = "NA")
  expect_error(readMassBalance(tmp), "did not complete \\(manifest status: running")
  expect_error(checkPlannedVsApplied(tmp), "did not complete")
})

test_that("a shorter rerun's leftover years are refused, and so are missing years", {
  ## a completed 2025-only run whose folder still holds 2026 files from an earlier, longer run
  tmp <- fixtureCopy()
  setManifest(tmp, endYear = 2025)
  expect_error(readMassBalance(tmp), "massBalance_<year>.csv .*years not in the run: 2026")
  expect_error(checkPlannedVsApplied(tmp), "planned_<year>.csv .*years not in the run: 2026")
  ## an applied file outside the run is refused too
  tmp <- fixtureCopy()
  setManifest(tmp, endYear = 2025)
  file.remove(file.path(tmp, "disturbanceTable", c("planned_2026.csv", "massBalance_2026.csv")))
  expect_error(checkPlannedVsApplied(tmp), "applied_<year>.csv .*years not in the run: 2026")
  expect_identical(readMassBalance(tmp)$year, 2025L)
  ## a year of the run without its file
  tmp <- fixtureCopy()
  file.remove(file.path(tmp, "disturbanceTable", c("massBalance_2026.csv", "planned_2026.csv")))
  expect_error(readMassBalance(tmp), "years missing: 2026")
  expect_error(checkPlannedVsApplied(tmp), "years missing: 2026")
})

test_that("prepareRunFolder() refuses a folder with yearly files unless overwrite = TRUE", {
  tmp <- fixtureCopy()
  expect_error(prepareRunFolder(tmp), "already holds 6 yearly file\\(s\\).*\\.overwrite <- TRUE")
  expect_true(file.exists(file.path(tmp, "runManifest.dcf")))
  expect_length(list.files(file.path(tmp, "disturbanceTable")), 6L)
  prepareRunFolder(tmp, overwrite = TRUE)
  expect_false(dir.exists(file.path(tmp, "disturbanceTable")))
  expect_false(file.exists(file.path(tmp, "runManifest.dcf")))
  ## a new folder, or one with a manifest but no yearly files: nothing to refuse
  expect_silent(prepareRunFolder(file.path(tempfile("checks_"), "new")))
  tmp <- tempfile("checks_")
  dir.create(tmp)
  file.copy(file.path(fixture, "runManifest.dcf"), tmp)
  prepareRunFolder(tmp)
  expect_false(file.exists(file.path(tmp, "runManifest.dcf")))
  expect_error(prepareRunFolder(tmp, overwrite = NA), "TRUE or FALSE")
})

test_that("prepareRunFolder() counts an earlier run's missing-curve reports and deletes them on overwrite", {
  tmp <- fixtureCopy()
  file.copy(file.path(fixture, "missingCurves", "missingCurves_year2025.csv"), tmp)
  writeLines("x", file.path(tmp, "missingCurves_notes.txt"))   # not a report: kept
  expect_error(prepareRunFolder(tmp), "already holds 7 yearly file\\(s\\)")
  expect_true(file.exists(file.path(tmp, "missingCurves_year2025.csv")))
  prepareRunFolder(tmp, overwrite = TRUE)
  expect_false(file.exists(file.path(tmp, "missingCurves_year2025.csv")))
  expect_true(file.exists(file.path(tmp, "missingCurves_notes.txt")))
  expect_false(dir.exists(file.path(tmp, "disturbanceTable")))
  ## reports alone (no disturbanceTable/) also mark an earlier run
  tmp <- tempfile("checks_")
  dir.create(tmp)
  file.copy(file.path(fixture, "missingCurves", "missingCurves_year2025.csv"),
            file.path(tmp, "missingCurves_year2035.csv"))
  expect_error(prepareRunFolder(tmp), "already holds 1 yearly file\\(s\\)")
  prepareRunFolder(tmp, overwrite = TRUE)
  expect_length(list.files(tmp, pattern = "^missingCurves_year"), 0L)
})

test_that("writeRunManifest() and completeRunManifest() record the run and its settings", {
  tmp <- file.path(tempfile("checks_"), "run")
  writeRunManifest(tmp, 2025, 2026, settings = list(unit = "TSA40", prescription = NA, seed = 1L))
  m <- readRunManifest(tmp)
  expect_identical(m$status, "running")
  expect_identical(c(m$startYear, m$endYear), c("2025", "2026"))
  expect_identical(c(m$unit, m$prescription, m$seed), c("TSA40", "NA", "1"))
  expect_error(completedRunYears(tmp), "did not complete")
  completeRunManifest(tmp)
  m <- readRunManifest(tmp)
  expect_identical(m$status, "completed")
  expect_false(identical(m$completed, "NA"))
  expect_identical(m$seed, "1")
  expect_identical(completedRunYears(tmp), 2025:2026)
})

## ---- Harvest constraints ----

test_that("checkNoHarvestZones() counts planned cells in noHarvest zones: zero in a clean run", {
  nh <- checkNoHarvestZones(fixture)
  expect_s3_class(nh, "data.table")
  expect_identical(names(nh), c("year", "plannedCells", "cellsInNoHarvestZones"))
  expect_identical(nh$year, c(2025L, 2026L))
  expect_identical(nh$plannedCells, c(3L, 2L))
  ## pixels 1 and 9 are in the minAge zone, which is not a noHarvest zone
  expect_identical(nh$cellsInNoHarvestZones, c(0L, 0L))
})

test_that("checkNoHarvestZones() stops for a year with a planned pixel in a noHarvest zone", {
  tmp <- fixtureCopy()
  f <- file.path(tmp, "disturbanceTable", "planned_2026.csv")
  x <- data.table::fread(f)
  x <- rbind(x, x[.N][, pixelIndex := 14L])  # pixel 14 is in "protected"
  data.table::fwrite(x, f)
  expect_error(checkNoHarvestZones(tmp), "2026: 1 planned cell.*protected")
})

test_that("checkNoHarvestZones() needs the rules; without zones nothing is constrained", {
  tmp <- fixtureCopy()
  file.remove(file.path(tmp, "harvestConstraintRules.csv"))
  expect_error(checkNoHarvestZones(tmp), "harvestConstraintRules.csv")
  ## no zones: header-only rules and no zones file, as harvestConstraints_BC writes them
  tmp <- fixtureCopy()
  file.remove(file.path(tmp, "harvestConstraintZones.tif"))
  writeLines(readLines(file.path(fixture, "harvestConstraintRules.csv"), n = 1),
             file.path(tmp, "harvestConstraintRules.csv"))
  expect_identical(checkNoHarvestZones(tmp)$cellsInNoHarvestZones, c(0L, 0L))
  ## a noHarvest rule whose zone layer is missing from the zones file is refused
  tmp <- fixtureCopy()
  rules <- data.table::fread(file.path(tmp, "harvestConstraintRules.csv"))
  rules[1, zoneLayer := "elsewhere"]
  data.table::fwrite(rules, file.path(tmp, "harvestConstraintRules.csv"))
  expect_error(checkNoHarvestZones(tmp), "elsewhere")
  ## and so is an interrupted run, as for the other checks
  tmp <- fixtureCopy()
  setManifest(tmp, status = "running")
  expect_error(checkNoHarvestZones(tmp), "did not complete")
})

test_that("checkNoHarvestZones() refuses rules without type or zoneLayer, or a blank noHarvest layer", {
  rulesFile <- function(tmp) file.path(tmp, "harvestConstraintRules.csv")
  for (col in c("type", "zoneLayer")) {
    tmp <- fixtureCopy()
    rules <- data.table::fread(rulesFile(tmp))
    data.table::fwrite(rules[, setdiff(names(rules), col), with = FALSE], rulesFile(tmp))
    expect_error(checkNoHarvestZones(tmp), paste0("harvestConstraintRules.csv.*", col))
  }
  tmp <- fixtureCopy()
  rules <- data.table::fread(rulesFile(tmp), colClasses = c(zoneLayer = "character"))
  rules[1, zoneLayer := ""]
  data.table::fwrite(rules, rulesFile(tmp))
  expect_error(checkNoHarvestZones(tmp), "blank zoneLayer")
  ## a header-only file with the columns: no rules, nothing constrained
  tmp <- fixtureCopy()
  writeLines(readLines(file.path(fixture, "harvestConstraintRules.csv"), n = 1), rulesFile(tmp))
  expect_identical(checkNoHarvestZones(tmp)$cellsInNoHarvestZones, c(0L, 0L))
})

test_that("checkNoHarvestZones() stops when a planned pixel is outside the zones grid", {
  tmp <- fixtureCopy()
  f <- file.path(tmp, "disturbanceTable", "planned_2025.csv")
  x <- data.table::fread(f)
  x <- rbind(x, x[.N][, pixelIndex := 17L])  # the 4 x 4 grid has 16 cells
  data.table::fwrite(x, f)
  expect_error(checkNoHarvestZones(tmp), "2025.*outside.*16 cells")
})

## ---- Netdown report ----

test_that("netdownReport() compares the official THLB with the run's, by class and by zone", {
  thlb <- terra::rast(file.path(fixture, "netdown", "thlb.tif"))
  zones <- terra::rast(file.path(fixture, "harvestConstraintZones.tif"))
  rules <- data.table::fread(file.path(fixture, "harvestConstraintRules.csv"))
  nd <- netdownReport(thlb, list(zones = zones, rules = rules),
                      officialGdb = file.path(fixture, "netdown", "official.gpkg"),
                      forestedPixels = 1:14)
  expect_s3_class(nd, "data.table")
  expect_identical(names(nd), c("section", "item", "rule", "officialArea_ha", "officialThlbArea_ha",
                                "thresholdKeeps_ha", "gridArea_ha", "runThlbArea_ha",
                                "forestedArea_ha", "outsideThlb_ha", "note"))
  expect_identical(nd$section, c("total", rep("thlbFactClass", 5), rep("zone", 2)))
  expect_identical(nd$item, c("THLB", "0", "(0, 0.5)", "[0.5, 1)", "1", "no polygon", "protected", "uwr"))
  ## official: 4 ha per row, THLB 4 x thlb_fact; the 0.5 threshold keeps the two top rows whole
  expect_equal(nd$officialArea_ha, c(16, 4, 4, 4, 4, NA, NA, NA))
  expect_equal(nd$officialThlbArea_ha, c(7.2, 0, 1.2, 2, 4, NA, NA, NA))
  expect_equal(nd$thresholdKeeps_ha, c(8, 0, 0, 4, 4, NA, NA, NA))
  ## the run's THLB (pixels 1-6): the top row and two cells of the second; every cell has a polygon
  expect_equal(nd$gridArea_ha, c(16, 4, 4, 4, 4, 0, 4, 4))
  expect_equal(nd$runThlbArea_ha, c(6, 0, 0, 2, 4, 0, 0, 3))
  ## zones: forested = pixels 1-14; outside the THLB = zone cells not in it
  expect_identical(nd$rule, c(NA, NA, NA, NA, NA, NA, "noHarvest", "minAge"))
  expect_equal(nd$forestedArea_ha, c(NA, NA, NA, NA, NA, NA, 2, 4))
  expect_equal(nd$outsideThlb_ha, c(NA, NA, NA, NA, NA, NA, 4, 1))
  expect_true(all(is.na(nd$note)))
})

test_that("netdownReport() drops polygons with NA attributes (noted), counts THLB outside polygons", {
  thlb <- terra::rast(file.path(fixture, "netdown", "thlb.tif"))
  official <- terra::vect(file.path(fixture, "netdown", "official.gpkg"))
  official$thlb_fact[1] <- NA   # the top row: its cells are now in no (kept) polygon
  gpkg <- file.path(tempfile("netdown_"), "official.gpkg")
  dir.create(dirname(gpkg))
  terra::writeVector(official, gpkg)
  expect_message(nd <- netdownReport(thlb, list(zones = NULL, rules = NULL), officialGdb = gpkg),
                 "1 polygon\\(s\\) with NA")
  expect_match(nd$note[1], "1 polygon\\(s\\) with NA thlb_fact, area_ha or thlb_area_ha dropped")
  expect_equal(nd$officialArea_ha[1], 12)
  expect_equal(nd$runThlbArea_ha[nd$item == "no polygon"], 4)
  expect_equal(nd$gridArea_ha[nd$item == "no polygon"], 4)
  expect_equal(nd$runThlbArea_ha[1], 6)  # the whole THLB, in a polygon or not
})

test_that("netdownReport() refuses zones on another grid than the THLB", {
  thlb <- terra::rast(file.path(fixture, "netdown", "thlb.tif"))
  zones <- terra::rast(file.path(fixture, "harvestConstraintZones.tif"))
  rules <- data.table::fread(file.path(fixture, "harvestConstraintRules.csv"))
  other <- terra::extend(zones, 1)
  expect_error(netdownReport(thlb, list(zones = other, rules = rules),
                             officialGdb = file.path(fixture, "netdown", "official.gpkg")),
               "zones.*grid")
})

test_that("netdownReport() without forested pixels or zones", {
  thlb <- terra::rast(file.path(fixture, "netdown", "thlb.tif"))
  nd <- netdownReport(thlb, list(zones = NULL, rules = NULL),
                      officialGdb = file.path(fixture, "netdown", "official.gpkg"))
  expect_identical(nd$section, c("total", rep("thlbFactClass", 5)))
  expect_error(netdownReport(thlb, list(zones = NULL, rules = NULL),
                             officialGdb = file.path(tempdir(), "none.gdb")), "none.gdb")
})

test_that("cellArea_ha() and netdownReport() use true cell areas on a non-equal-area grid", {
  lcc <- paste("+proj=lcc +lat_0=0 +lon_0=-95 +lat_1=49 +lat_2=77 +x_0=0 +y_0=0",
               "+datum=NAD83 +units=m +no_defs")
  x0 <- -1780000; y0 <- 7300000
  thlb <- terra::rast(nrows = 4, ncols = 4, xmin = x0, xmax = x0 + 400, ymin = y0,
                      ymax = y0 + 400, crs = lcc)
  terra::values(thlb) <- c(rep(1, 6), rep(NA, 10))
  cs <- cellArea_ha(thlb)
  expect_length(cs, 16L)
  expect_equal(cs, terra::values(terra::cellSize(thlb, unit = "ha", transform = TRUE),
                                 mat = FALSE))
  expect_gt(abs(sum(cs) - 16), 0.1)  # nominal 1 ha cells are not the true areas here
  ## one official polygon per row, thlb_fact 1, 0.5, 0.3 and 0 from the top row down
  rows <- lapply(1:4, function(i) terra::vect(terra::ext(x0, x0 + 400, y0 + 400 - 100 * i,
                                                         y0 + 500 - 100 * i), crs = lcc))
  official <- do.call(rbind, rows)
  official$thlb_fact <- c(1, 0.5, 0.3, 0)
  official$area_ha <- 4
  official$thlb_area_ha <- 4 * official$thlb_fact
  gpkg <- file.path(tempfile("netdown_"), "official.gpkg")
  dir.create(dirname(gpkg))
  terra::writeVector(official, gpkg)
  zones <- terra::rast(thlb); terra::values(zones) <- c(NA, NA, NA, NA, 1, 1, 1, 1, rep(NA, 8))
  names(zones) <- "z"
  rules <- data.table::data.table(zoneLayer = "z", type = "noHarvest")
  nd <- netdownReport(thlb, list(zones = zones, rules = rules), officialGdb = gpkg,
                      forestedPixels = c(5, 6, 7))
  expect_equal(nd$gridArea_ha[1], sum(cs))
  expect_equal(nd$runThlbArea_ha[1], sum(cs[1:6]))
  expect_equal(nd$runThlbArea_ha[nd$item == "1"], sum(cs[1:4]))
  z <- nd[item == "z"]
  expect_equal(z$gridArea_ha, sum(cs[5:8]))
  expect_equal(z$runThlbArea_ha, sum(cs[5:6]))
  expect_equal(z$forestedArea_ha, sum(cs[5:7]))
  expect_equal(z$outsideThlb_ha, sum(cs[7:8]))
})

## ---- THLB report guard ----

test_that("checkThlbReport() stops on a unit whose official THLB was not read", {
  ok <- data.table::data.table(unit = c("tsa40", "tsa41"), officialArea_ha = c(10, 0),
                               rasterisedArea_ha = c(9.5, 0), note = NA_character_)
  expect_identical(checkThlbReport(ok), ok)
  bad <- data.table::copy(ok)[unit == "tsa41", `:=`(rasterisedArea_ha = NA_real_,
                                                   note = "official THLB not read: timeout")]
  expect_error(checkThlbReport(bad), "tsa41.*not read.*timeout")
  expect_error(checkThlbReport(NULL), "thlbReport")
  expect_error(checkThlbReport(data.table::data.table(unit = "tsa40")), "rasterisedArea_ha")
})

## ---- checkZoneShares() ----

## A completed 2025-2026 run on a 4 x 4 grid (pixel 1 top left, numbered by row), written to a
## temporary folder: zone "vqoM" (maxShareBelowAge 0.25 below 20) on pixels 1-8, zone "vqoR"
## (0.03 below 19) on pixels 9-12, zone "protected" (noHarvest) on 13-16. Inventory 2025: pixel 1
## age 5, pixels 2-7 age 50, 9-12 age 80 (8 and 13-16 not forested). 2025: clearcut on pixel 2
## (two rows), a partial cut on pixel 3. Inventory 2026: pixel 2 gone (no cohorts), the others a
## year older. 2026: clearcuts on pixels 4 and 9. `grid` is the grid (1 ha cells by default).
zoneSharesRun <- function(grid = terra::rast(nrows = 4, ncols = 4, xmin = 1200000, xmax = 1200400,
                                             ymin = 1300000, ymax = 1300400, crs = "EPSG:3005")) {
  dir <- tempfile("zoneShares_")
  dir.create(file.path(dir, "disturbanceTable"), recursive = TRUE)
  layer <- function(pixels, name) {
    r <- terra::rast(grid, vals = NA_real_)
    r[pixels] <- 1
    names(r) <- name
    r
  }
  terra::writeRaster(c(layer(1:8, "vqoM"), layer(9:12, "vqoR"), layer(13:16, "protected")),
                     file.path(dir, "harvestConstraintZones.tif"))
  data.table::fwrite(data.table::data.table(
    ruleID = c("vqoM:maxShareBelowAge", "vqoR:maxShareBelowAge", "protected:noHarvest"),
    zoneLayer = c("vqoM", "vqoR", "protected"),
    type = c("maxShareBelowAge", "maxShareBelowAge", "noHarvest"),
    minAge = NA_real_, maxShare = c(0.25, 0.03, NA), belowAge = c(20, 19, NA), rotationAge = NA_real_),
    file.path(dir, "harvestConstraintRules.csv"))
  inv <- function(year, pixels, age)
    data.table::data.table(pixelIndex = as.integer(pixels), standID = as.integer(pixels),
                           year = as.integer(year), age = as.numeric(age), leadingSpecies = "Pice_gla")
  saveRDS(inv(2025, c(1:7, 9:12), c(5, rep(50, 6), rep(80, 4))),
          file.path(dir, "standInventory_year2025.rds"))
  saveRDS(inv(2026, c(1, 3:7, 9:12), c(6, rep(51, 5), rep(81, 4))),
          file.path(dir, "standInventory_year2026.rds"))
  applied <- function(year, pixels, type)
    data.table::data.table(year = as.integer(year), pixelIndex = as.integer(pixels), type = type)
  data.table::fwrite(applied(2025, c(2, 2, 3), c("clearcut", "clearcut", "partial")),
                     file.path(dir, "disturbanceTable", "applied_2025.csv"))
  data.table::fwrite(applied(2026, c(4, 9), "clearcut"),
                     file.path(dir, "disturbanceTable", "applied_2026.csv"))
  file.copy(file.path(fixture, "runManifest.dcf"), dir)
  dir
}

test_that("checkZoneShares() measures each maxShareBelowAge zone after each year's harvest", {
  zs <- checkZoneShares(zoneSharesRun())
  expect_s3_class(zs, "data.table")
  expect_identical(names(zs)[1:5], c("year", "zoneLayer", "youngShare", "maxShare", "ok"))
  expect_identical(zs$year, c(2025L, 2025L, 2026L, 2026L))
  expect_identical(zs$zoneLayer, c("vqoM", "vqoR", "vqoM", "vqoR"))  # no row for the noHarvest zone
  expect_equal(zs$maxShare, c(0.25, 0.03, 0.25, 0.03))
  ## 2025, vqoM: pixels 1-7 in the model (8 is not forested); young: 1 (age 5) and 2 (cut) -> 2/7,
  ## over 0.25 x 7 = 1.75 ha by 0.25 ha (not ok, within one cell). The partial cut on 3 leaves it old.
  ## 2026, vqoM: 1 (age 6), 2 (cut in 2025, no cohorts: age 1, still in the zone), 4 (cut) -> 3/7,
  ## over the limit by 1.25 ha, more than one cell. vqoR: 0 young in 2025; 1 of 4 in 2026, over
  ## 0.12 ha by 0.88 ha (not ok, within one cell).
  expect_equal(zs$zoneArea_ha, c(7, 4, 7, 4), tolerance = 1e-6)
  expect_equal(zs$youngArea_ha, c(2, 0, 3, 1), tolerance = 1e-6)
  expect_equal(zs$youngShare, c(2 / 7, 0, 3 / 7, 1 / 4), tolerance = 1e-6)
  expect_equal(zs$excess_ha, c(0.25, -0.12, 1.25, 0.88), tolerance = 1e-6)
  ## ok: within the cap; withinOneCell: at most one cell (1 ha) over it
  expect_identical(zs$ok, c(FALSE, TRUE, FALSE, FALSE))
  expect_identical(zs$withinOneCell, c(TRUE, TRUE, FALSE, TRUE))
  expect_equal(zs$cutArea_ha, c(1, 0, 1, 1), tolerance = 1e-6)
})

test_that("checkZoneShares() uses true cell areas, not cell counts", {
  ## a longitude/latitude grid: cells shrink northwards, so the top row (pixels 1-4) is smaller
  grid <- terra::rast(nrows = 4, ncols = 4, xmin = -120, xmax = -116, ymin = 50, ymax = 70,
                      crs = "EPSG:4326")
  zs <- checkZoneShares(zoneSharesRun(grid))
  cellHa <- terra::values(terra::cellSize(grid, unit = "ha", transform = TRUE), mat = FALSE)
  expect_equal(zs$zoneArea_ha[1], sum(cellHa[1:7]))
  expect_equal(zs$youngShare[1], sum(cellHa[1:2]) / sum(cellHa[1:7]))
  expect_false(isTRUE(all.equal(zs$youngShare[1], 2 / 7)))
})

test_that("checkZoneShares(): no maxShareBelowAge rule gives no rows; a missing inventory year stops", {
  dir <- zoneSharesRun()
  rules <- data.table::fread(file.path(dir, "harvestConstraintRules.csv"))
  data.table::fwrite(rules[type == "noHarvest"], file.path(dir, "harvestConstraintRules.csv"))
  zs <- checkZoneShares(dir)
  expect_identical(nrow(zs), 0L)
  expect_identical(names(zs)[1:5], c("year", "zoneLayer", "youngShare", "maxShare", "ok"))

  dir <- zoneSharesRun()
  file.remove(file.path(dir, "standInventory_year2026.rds"))
  expect_error(checkZoneShares(dir), "standInventory_year<year>.rds .* for 2026")

  dir <- zoneSharesRun()
  setManifest(dir, status = "running")
  expect_error(checkZoneShares(dir), "did not complete")
})

test_that("checkZoneShares(): a cleared pixel stops being young at belowAge; back in the inventory, its age wins", {
  ## belowAge 1 in vqoM: pixel 2, cleared in 2025 and still without cohorts, is 1 year old in 2026,
  ## so not young; pixel 1 (age 6) is not young either; only pixel 4 (cleared in 2026) is
  dir <- zoneSharesRun()
  rules <- data.table::fread(file.path(dir, "harvestConstraintRules.csv"))
  rules[zoneLayer == "vqoM", belowAge := 1]
  data.table::fwrite(rules, file.path(dir, "harvestConstraintRules.csv"))
  zs <- checkZoneShares(dir)[zoneLayer == "vqoM"]
  expect_equal(zs$youngArea_ha, c(1, 1), tolerance = 1e-6)  # 2025: pixel 2 (age 0); 2026: pixel 4
  expect_equal(zs$zoneArea_ha, c(7, 7), tolerance = 1e-6)   # pixel 2 stays in the zone

  ## pixel 2 back in the 2026 inventory at age 30: its inventory age wins (not young below 20)
  dir <- zoneSharesRun()
  inv <- readRDS(file.path(dir, "standInventory_year2026.rds"))
  inv <- rbind(inv, data.table::data.table(pixelIndex = 2L, standID = 2L, year = 2026L, age = 30,
                                           leadingSpecies = "Pice_gla"), fill = TRUE)
  saveRDS(inv, file.path(dir, "standInventory_year2026.rds"))
  zs <- checkZoneShares(dir)[zoneLayer == "vqoM" & year == 2026L]
  expect_equal(zs$youngArea_ha, 2, tolerance = 1e-6)        # pixels 1 (age 6) and 4 (cleared)
  expect_equal(zs$zoneArea_ha, 7, tolerance = 1e-6)
})

test_that("checkZoneShares(): a run without clearcuts gives no warning and inventory ages only", {
  dir <- zoneSharesRun()
  data.table::fwrite(data.table::data.table(year = 2025L, pixelIndex = 3L, type = "partial"),
                     file.path(dir, "disturbanceTable", "applied_2025.csv"))
  writeLines("year,pixelIndex,type", file.path(dir, "disturbanceTable", "applied_2026.csv"))
  expect_no_warning(zs <- checkZoneShares(dir))
  expect_equal(zs[zoneLayer == "vqoM"]$youngArea_ha, c(1, 1), tolerance = 1e-6)  # pixel 1 only
  expect_equal(zs[zoneLayer == "vqoM"]$zoneArea_ha, c(7, 6), tolerance = 1e-6)   # 2 not in 2026's inventory
  expect_true(all(zs$cutArea_ha == 0))
})

test_that("checkZoneShares() stops on missing applied files and on an inventory of another year", {
  dir <- zoneSharesRun()
  file.remove(file.path(dir, "disturbanceTable", "applied_2026.csv"))
  expect_error(checkZoneShares(dir), "applied_<year>.csv .*years missing: 2026")

  dir <- zoneSharesRun()
  unlink(file.path(dir, "disturbanceTable"), recursive = TRUE)
  expect_error(checkZoneShares(dir), "No applied_<year>.csv")

  dir <- zoneSharesRun()
  file.copy(file.path(dir, "standInventory_year2025.rds"), file.path(dir, "standInventory_year2026.rds"),
            overwrite = TRUE)
  expect_error(checkZoneShares(dir), "standInventory_year2026.rds holds the inventory of year\\(s\\) 2025")
})

test_that("checkZoneShares() stops on a missing applied file also when there is no share rule", {
  dir <- zoneSharesRun()
  rules <- data.table::fread(file.path(dir, "harvestConstraintRules.csv"))
  data.table::fwrite(rules[type == "noHarvest"], file.path(dir, "harvestConstraintRules.csv"))
  file.remove(file.path(dir, "disturbanceTable", "applied_2025.csv"))
  expect_error(checkZoneShares(dir), "applied_<year>.csv .*years missing: 2025")
})

## ---- checkZoneShares(): the young clock with yearsSinceDisturbance ----

## adds yearsSinceDisturbance to a year's inventory of a zoneSharesRun() folder: `ysd` is named by
## pixelIndex; the other pixels get NA (no disturbance recorded since the run started)
setYsd <- function(dir, year, ysd) {
  f <- file.path(dir, sprintf("standInventory_year%d.rds", year))
  inv <- readRDS(f)
  inv[, yearsSinceDisturbance := NA_integer_]
  inv[match(as.integer(names(ysd)), pixelIndex), yearsSinceDisturbance := as.integer(ysd)]
  saveRDS(inv, f)
}

test_that("checkZoneShares(): young is min(age, yearsSinceDisturbance) < belowAge; NA ysd means age", {
  dir <- zoneSharesRun()
  ## 2026: pixel 3 (age 51) disturbed 5 years ago -> young; pixel 5 (age 51, NA) -> old; pixel 1
  ## (age 6, ysd 40) -> young (the shorter clock); pixel 6 (age 51, ysd 25) -> old
  setYsd(dir, 2025, c(`1` = 39L))
  setYsd(dir, 2026, c(`1` = 40L, `3` = 5L, `6` = 25L))
  zs <- checkZoneShares(dir)[zoneLayer == "vqoM"]
  expect_equal(zs$youngArea_ha, c(2, 4), tolerance = 1e-6)  # 2025: 1, 2; 2026: 1, 2, 3, 4
  expect_equal(zs$zoneArea_ha, c(7, 7), tolerance = 1e-6)
})

test_that("checkZoneShares(): a pixel aged 30 disturbed 5 years ago counts young", {
  dir <- zoneSharesRun()
  inv <- readRDS(file.path(dir, "standInventory_year2026.rds"))
  inv[pixelIndex == 10L, age := 30]
  saveRDS(inv, file.path(dir, "standInventory_year2026.rds"))
  setYsd(dir, 2026, c(`10` = 5L))
  zs <- checkZoneShares(dir)[zoneLayer == "vqoR" & year == 2026L]
  expect_equal(zs$youngArea_ha, 2, tolerance = 1e-6)  # pixel 9 (cut in 2026) and pixel 10 (ysd 5)
})

test_that("checkZoneShares(): a cut pixel back in the inventory takes min(age, ysd); cleared pixels as before", {
  ## pixel 2, cut in 2025, back in the 2026 inventory at age 30 with ysd 1: young (without the
  ## column its age 30 wins, test above)
  dir <- zoneSharesRun()
  inv <- readRDS(file.path(dir, "standInventory_year2026.rds"))
  inv <- rbind(inv, data.table::data.table(pixelIndex = 2L, standID = 2L, year = 2026L, age = 30,
                                           leadingSpecies = "Pice_gla"), fill = TRUE)
  saveRDS(inv, file.path(dir, "standInventory_year2026.rds"))
  setYsd(dir, 2026, c(`2` = 1L))
  zs <- checkZoneShares(dir)[zoneLayer == "vqoM" & year == 2026L]
  expect_equal(zs$youngArea_ha, 3, tolerance = 1e-6)  # pixels 1, 2 and 4

  ## the column present but all NA gives the same table as without it
  dir <- zoneSharesRun()
  ref <- checkZoneShares(dir)
  setYsd(dir, 2025, integer(0))
  setYsd(dir, 2026, integer(0))
  expect_equal(checkZoneShares(dir), ref)
})

## ---- reforestation() ----

## A completed 2025-2028 run on the zoneSharesRun() grid (1 ha cells; zones vqoM 1-8, vqoR 9-12,
## protected 13-16). Inventories: 2025 pixels 1-7, 9-12; 2026 adds 8, 13 and 14 and loses 2;
## 2027 loses 4, 5, 8, 9, 13 and adds 2 and 16; 2028 has 5, 8 and 13 back. Applied rows: 2025 a
## clearcut on 2, a partial cut on 3 and a fire on 14 (not in the inventory); 2026 clearcuts on 4,
## 9 and 13. So 8 and 13 are reforested in 2026 (14 was disturbed before), 16 in 2027; in 2028 8
## re-enters (a new event: never disturbed), 13 re-enters after its 2026 cut (no event) and 5, of
## the first inventory, re-enters (never reforested).
reforestationRun <- function(grid = terra::rast(nrows = 4, ncols = 4, xmin = 1200000, xmax = 1200400,
                                                ymin = 1300000, ymax = 1300400, crs = "EPSG:3005")) {
  dir <- zoneSharesRun(grid)
  setManifest(dir, endYear = 2028)
  inv <- function(year, pixels)
    data.table::data.table(pixelIndex = as.integer(pixels), standID = as.integer(pixels),
                           year = as.integer(year), age = 10, leadingSpecies = "Pice_gla")
  pix <- list(`2025` = c(1:7, 9:12), `2026` = c(1, 3:14), `2027` = c(1:3, 6, 7, 10:12, 14, 16),
              `2028` = c(1:3, 5:8, 10:14, 16))
  for (y in names(pix)) saveRDS(inv(y, pix[[y]]), file.path(dir, sprintf("standInventory_year%s.rds", y)))
  applied <- function(year, pixels, type)
    data.table::data.table(year = as.integer(year), pixelIndex = as.integer(pixels), type = type)
  data.table::fwrite(applied(2025, c(2, 2, 3, 14), c("clearcut", "clearcut", "partial", "fire")),
                     file.path(dir, "disturbanceTable", "applied_2025.csv"))
  data.table::fwrite(applied(2026, c(4, 9, 13), "clearcut"),
                     file.path(dir, "disturbanceTable", "applied_2026.csv"))
  for (y in 2027:2028)
    writeLines("year,pixelIndex,type", file.path(dir, "disturbanceTable", sprintf("applied_%d.csv", y)))
  dir
}

test_that("reforestation() counts new forest pixels per year and zone, and reforestation events", {
  rf <- reforestation(reforestationRun())
  expect_s3_class(rf, "data.table")
  expect_identical(names(rf), c("year", "zone", "newPixels", "newArea_ha", "events", "cumPixels",
                                "cumArea_ha", "cumEvents"))
  ## the first year is the reference: rows from the second year on, "all" then each zone layer
  expect_identical(rf$year, rep(2026:2028, each = 4))
  expect_identical(rf$zone, rep(c("all", "vqoM", "vqoR", "protected"), 3))
  a <- rf[zone == "all"]
  expect_identical(a$newPixels, c(2L, 1L, 0L))  # 8, 13; 16; none
  expect_equal(a$newArea_ha, c(2, 1, 0), tolerance = 1e-6)
  expect_identical(a$events, c(2L, 1L, 1L))     # 8 again in 2028
  expect_identical(a$cumPixels, c(2L, 3L, 3L))
  expect_equal(a$cumArea_ha, c(2, 3, 3), tolerance = 1e-6)
  expect_identical(a$cumEvents, c(2L, 3L, 4L))
  expect_identical(rf[zone == "vqoM"]$newPixels, c(1L, 0L, 0L))
  expect_identical(rf[zone == "vqoM"]$cumEvents, c(1L, 1L, 2L))
  expect_identical(rf[zone == "vqoR"]$cumEvents, c(0L, 0L, 0L))
  expect_identical(rf[zone == "protected"]$newPixels, c(1L, 1L, 0L))  # 13; 16
  expect_identical(rf[zone == "protected"]$cumEvents, c(1L, 2L, 2L))
})

test_that("reforestation() uses true cell areas", {
  grid <- terra::rast(nrows = 4, ncols = 4, xmin = -120, xmax = -116, ymin = 50, ymax = 70,
                      crs = "EPSG:4326")
  rf <- reforestation(reforestationRun(grid))
  cellHa <- terra::values(terra::cellSize(grid, unit = "ha", transform = TRUE), mat = FALSE)
  expect_equal(rf[zone == "all"]$newArea_ha, c(sum(cellHa[c(8, 13)]), cellHa[16], 0))
  expect_equal(rf[zone == "all" & year == 2028L]$cumArea_ha, sum(cellHa[c(8, 13, 16)]))
})

test_that("reforestation() refuses incomplete runs and missing or wrong yearly files", {
  dir <- reforestationRun()
  setManifest(dir, status = "running")
  expect_error(reforestation(dir), "did not complete")

  dir <- reforestationRun()
  file.remove(file.path(dir, "standInventory_year2027.rds"))
  expect_error(reforestation(dir), "standInventory_year<year>.rds .* for 2027")

  dir <- reforestationRun()
  file.remove(file.path(dir, "disturbanceTable", "applied_2028.csv"))
  expect_error(reforestation(dir), "applied_<year>.csv .*years missing: 2028")

  dir <- reforestationRun()
  file.copy(file.path(dir, "standInventory_year2026.rds"), file.path(dir, "standInventory_year2027.rds"),
            overwrite = TRUE)
  expect_error(reforestation(dir), "standInventory_year2027.rds holds the inventory of year\\(s\\) 2026")

  ## no zones file: the grid must be given
  dir <- reforestationRun()
  grid <- terra::rast(file.path(dir, "harvestConstraintZones.tif"))[[1]]
  file.remove(file.path(dir, "harvestConstraintZones.tif"))
  expect_error(reforestation(dir), "no harvestConstraintZones.tif")
  rf <- reforestation(dir, grid = grid)
  expect_identical(unique(rf$zone), "all")
  expect_identical(rf$cumEvents, c(2L, 3L, 4L))
})

test_that("youngClock(): NA age takes yearsSinceDisturbance; NA ysd takes the age; both NA is NA", {
  inv <- data.table::data.table(age = c(NA, NA, 30, 6, NA), yearsSinceDisturbance = c(5L, 40L, 5L, NA, NA))
  expect_equal(youngClock(inv), c(5, 40, 5, 6, NA))
  expect_equal(youngClock(inv[, list(age)]), c(NA, NA, 30, 6, NA))
  ## in checkZoneShares(): pixel 5 (no biomass) disturbed 30 years ago is not young; 5 years ago it is
  dir <- zoneSharesRun()
  inv <- readRDS(file.path(dir, "standInventory_year2026.rds"))
  inv[pixelIndex == 5L, age := NA_real_]
  saveRDS(inv, file.path(dir, "standInventory_year2026.rds"))
  expect_equal(checkZoneShares(dir)[zoneLayer == "vqoM" & year == 2026L]$youngArea_ha, 4,
               tolerance = 1e-6)  # 1, 2, 4 and 5 (NA age, no column: young)
  setYsd(dir, 2026, c(`5` = 30L))
  expect_equal(checkZoneShares(dir)[zoneLayer == "vqoM" & year == 2026L]$youngArea_ha, 3,
               tolerance = 1e-6)  # 5 is not young
  setYsd(dir, 2026, c(`5` = 5L))
  expect_equal(checkZoneShares(dir)[zoneLayer == "vqoM" & year == 2026L]$youngArea_ha, 4,
               tolerance = 1e-6)
})

test_that("reforestation(): a pixel entering and disturbed in the same year is reforested", {
  dir <- reforestationRun()
  ## pixel 16 enters in 2027 and is clearcut in 2027: still reforested in 2027 (its first applied
  ## row is not before its entry); it then counts once, with no new event in 2028
  data.table::fwrite(data.table::data.table(year = 2027L, pixelIndex = 16L, type = "clearcut"),
                     file.path(dir, "disturbanceTable", "applied_2027.csv"))
  rf <- reforestation(dir)
  expect_identical(rf[zone == "protected"]$newPixels, c(1L, 1L, 0L))
  expect_identical(rf[zone == "all"]$cumPixels, c(2L, 3L, 3L))
  expect_identical(rf[zone == "all"]$cumEvents, c(2L, 3L, 4L))
})

test_that("reforestation() refuses a grid of another geometry and a zone layer named 'all'", {
  dir <- reforestationRun()
  ## same number of cells (16) but another extent
  other <- terra::rast(nrows = 4, ncols = 4, xmin = 0, xmax = 400, ymin = 0, ymax = 400, crs = "EPSG:3005")
  expect_error(reforestation(dir, grid = other), "is not on the given grid")
  ## the zones' own grid is accepted
  same <- terra::rast(file.path(dir, "harvestConstraintZones.tif"))[[1]]
  expect_identical(reforestation(dir, grid = same), reforestation(dir))

  z <- terra::rast(file.path(dir, "harvestConstraintZones.tif"))
  names(z)[1] <- "all"
  terra::writeRaster(z, file.path(dir, "harvestConstraintZones2.tif"))
  file.rename(file.path(dir, "harvestConstraintZones2.tif"), file.path(dir, "harvestConstraintZones.tif"))
  expect_error(reforestation(dir), "layer named \"all\"")
})

test_that("compareZoneSharesByClock() pairs each rule with itself when a zone has two share rules", {
  dir <- zoneSharesRun()
  rules <- data.table::fread(file.path(dir, "harvestConstraintRules.csv"))
  rules <- rbind(rules, data.table::data.table(ruleID = "vqoM:maxShareBelowAge:60", zoneLayer = "vqoM",
                                               type = "maxShareBelowAge", minAge = NA_real_, maxShare = 0.9,
                                               belowAge = 60, rotationAge = NA_real_))
  data.table::fwrite(rules, file.path(dir, "harvestConstraintRules.csv"))
  zsA <- checkZoneShares(dir)
  setYsd(dir, 2026, c(`3` = 5L))   # pixel 3 (age 51): young by the clock under belowAge 20; by age under 60
  zs <- checkZoneShares(dir)
  m <- compareZoneSharesByClock(zs, zsA)
  expect_identical(nrow(m), nrow(zs))          # 2 years x 3 rules; a join by year and zone gives 10
  expect_identical(nrow(m[zoneLayer == "vqoM"]), 4L)
  expect_identical(names(m), c("year", "zoneLayer", "ruleID", "belowAge", "share", "ok",
                               "shareAgeOnly", "okAgeOnly"))
  ## each row compares one rule's shares: by age only, the two vqoM rules differ (belowAge 20 and 60)
  v <- m[zoneLayer == "vqoM" & year == 2026L]
  data.table::setkeyv(v, "belowAge")
  expect_equal(v$shareAgeOnly, zsA[zoneLayer == "vqoM" & year == 2026L][order(belowAge)]$youngShare)
  expect_equal(v$share, zs[zoneLayer == "vqoM" & year == 2026L][order(belowAge)]$youngShare)
  expect_equal(v$share - v$shareAgeOnly, c(1, 0) / 7, tolerance = 1e-6)  # 3 is young by the clock under 20; under 60 by age
  expect_error(compareZoneSharesByClock(zs, zsA[-1]), "not hold the same")
  expect_error(compareZoneSharesByClock(rbind(zs, zs[1]), zsA), "more than once")
})

test_that("samePlannedRows(): TRUE for identical files every year, FALSE when they differ, NA without files", {
  planned <- function(dir, years = 2025:2026, cells = list(c(1L, 2L), 4L)) {
    for (i in seq_along(years))
      data.table::fwrite(data.table::data.table(year = years[i], pixelIndex = cells[[i]], type = "clearcut"),
                         file.path(dir, "disturbanceTable", sprintf("planned_%d.csv", years[i])))
    dir
  }
  a <- planned(zoneSharesRun())
  expect_true(samePlannedRows(a, planned(zoneSharesRun())))
  expect_false(samePlannedRows(a, planned(zoneSharesRun(), cells = list(c(1L, 2L), 5L))))
  ## neither run has planned files: unavailable, not TRUE
  none <- samePlannedRows(zoneSharesRun(), zoneSharesRun())
  expect_true(is.na(none))
  expect_match(attr(none, "reason"), "no planned files")
  expect_true(is.na(samePlannedRows(a, zoneSharesRun())))
  ## a run year without a planned file: unavailable
  part <- samePlannedRows(a, planned(zoneSharesRun(), years = 2025L, cells = list(c(1L, 2L))))
  expect_true(is.na(part))
  expect_match(attr(part, "reason"), "missing for years 2026")
  ## an incomplete run: unavailable
  b <- planned(zoneSharesRun())
  setManifest(b, status = "running")
  expect_match(attr(samePlannedRows(a, b), "reason"), "no completed run")
})

## ---- scripts/check-2c.R ----

test_that("scripts/check-2c.R runs on completed runs without maxShareBelowAge rules", {
  ## the reforestationRun() fixture with no rules (header only; the zones stay), and the files the script reads
  ## besides (planned_, applied_ with removedB, massBalance_), as the ws3 run and the simple rerun
  root <- tempfile("check2c_")
  runFolder <- function(run) {
    d <- reforestationRun()
    rules <- data.table::fread(file.path(d, "harvestConstraintRules.csv"))
    data.table::fwrite(rules[0], file.path(d, "harvestConstraintRules.csv"))
    for (y in 2025:2028) {
      f <- file.path(d, "disturbanceTable", sprintf("applied_%d.csv", y))
      a <- data.table::fread(f, colClasses = c(type = "character"))
      a[, removedB := rep(1000, .N)]
      if (!nrow(a)) a <- data.table::data.table(year = integer(), pixelIndex = integer(),
                                                type = character(), removedB = numeric())
      data.table::fwrite(a, f)
      data.table::fwrite(a[, c("year", "pixelIndex", "type")],
                         file.path(d, "disturbanceTable", sprintf("planned_%d.csv", y)))
      data.table::fwrite(data.table::data.table(year = y, removedB_total = 0, deltaB = 0, relDiff = 0),
                         file.path(d, "disturbanceTable", sprintf("massBalance_%d.csv", y)))
    }
    dest <- file.path(root, run, "TSA40", "clearcut_R100", "natural", "rep1")
    dir.create(dirname(dest), recursive = TRUE)
    file.rename(d, dest)
  }
  runFolder("ws")
  runFolder("simple")
  projectDir <- normalizePath(testthat::test_path("..", ".."))
  log <- tempfile(fileext = ".log")
  status <- withr::with_dir(projectDir, system2(
    "Rscript", c("--no-init-file", "scripts/check-2c.R", root, "ws", "simple"),
    stdout = log, stderr = log, env = paste0("R_LIBS=", paste(.libPaths(), collapse = ":"))))
  out <- readLines(log)
  expect_identical(status, 0L, info = paste(utils::tail(out, 30), collapse = "\n"))
  expect_identical(sum(grepl("no maxShareBelowAge rules: no age-only comparison", out)), 2L)
  expect_true(file.exists(file.path(root, "ws", "reforestation.csv")))
  expect_true(file.exists(file.path(root, "simple", "reforestation.csv")))
  expect_identical(data.table::fread(file.path(root, "ws", "reforestation.csv"))[zone == "all"]$cumEvents,
                   c(2L, 3L, 4L))
})

test_that("missingCurveReports() reads the run's missing-curve reports; missingCurveSummary() sums them", {
  tmp <- fixtureCopy()
  expect_identical(nrow(missingCurveReports(tmp)), 0L)   # none: zero rows, the report's columns
  expect_identical(names(missingCurveReports(tmp)),
                   c("year", "curveID", "usedCurveID", "reason", "area", "nStands", "exampleStandIDs"))
  file.copy(file.path(fixture, "missingCurves", "missingCurves_year2025.csv"), tmp)
  file.copy(file.path(fixture, "missingCurves", "missingCurves_year2025.csv"),
            file.path(tmp, "missingCurves_year2026.csv"))
  file.copy(file.path(fixture, "missingCurves", "missingCurves_year2025.csv"),
            file.path(tmp, "missingCurves_year2035.csv"))   # outside the 2025-2026 run: ignored
  expect_message(mc <- missingCurveReports(tmp), "missingCurves_year2035.csv")
  expect_identical(mc$year, rep(c(2025L, 2026L), each = 3L))
  expect_identical(mc$exampleStandIDs[1:3], c("4 7 9", "12", "15 16"))
  expect_true(is.na(mc$usedCurveID[3]) || identical(mc$usedCurveID[3], ""))
  s <- missingCurveSummary(mc)
  expect_identical(s[year == 2025L, reason], c("other site quality", "no curve"))
  expect_identical(s[year == 2025L & reason == "other site quality", c(curves, stands)], c(2L, 4L))
  expect_equal(s[year == 2025L & reason == "other site quality", area_ha], 16.5)
  expect_equal(sum(mc$nStands), 12L)
  expect_equal(sum(mc$area), 37.5)
})

test_that("missingCurveReports() stops on a report without its columns, and on an incomplete run", {
  tmp <- fixtureCopy()
  data.table::fwrite(data.table::data.table(curveID = "a|b|c", area = 1),
                     file.path(tmp, "missingCurves_year2025.csv"))
  expect_error(missingCurveReports(tmp), "nStands")
  setManifest(tmp, status = "running")
  expect_error(missingCurveReports(tmp), "did not complete")
})

test_that("scripts/check-run.R reports missing-curve fallbacks: '0' without reports, stands and ha with", {
  ## the reforestationRun() fixture with the files check-run.R reads besides (as in the check-2c test)
  d <- reforestationRun()
  writeManifestFields(d, utils::modifyList(readRunManifest(d), list(planner = "ws3")))  # the summary reads it
  for (y in 2025:2028) {
    f <- file.path(d, "disturbanceTable", sprintf("applied_%d.csv", y))
    a <- data.table::fread(f, colClasses = c(type = "character"))
    a[, removedB := rep(1000, .N)]
    if (!nrow(a)) a <- data.table::data.table(year = integer(), pixelIndex = integer(),
                                              type = character(), removedB = numeric())
    data.table::fwrite(a, f)
    ## no planned rows: the fixture's applied pixels include no-harvest cells, which check-run.R refuses
    data.table::fwrite(a[0, c("year", "pixelIndex", "type")],
                       file.path(d, "disturbanceTable", sprintf("planned_%d.csv", y)))
    data.table::fwrite(data.table::data.table(year = y, removedB_total = 0, deltaB = 0, relDiff = 0),
                       file.path(d, "disturbanceTable", sprintf("massBalance_%d.csv", y)))
  }
  projectDir <- normalizePath(testthat::test_path("..", ".."))
  run <- function() {
    log <- tempfile(fileext = ".log")
    status <- withr::with_dir(projectDir, system2(
      "Rscript", c("--no-init-file", "scripts/check-run.R", d),
      stdout = log, stderr = log, env = paste0("R_LIBS=", paste(.libPaths(), collapse = ":"))))
    out <- readLines(log)
    expect_identical(status, 0L, info = paste(utils::tail(out, 30), collapse = "\n"))
    out
  }
  out <- run()
  expect_true(any(grepl("missing-curve fallbacks \\(stands; ha\\) +0$", out)), info = paste(out, collapse = "\n"))
  file.copy(file.path(fixture, "missingCurves", "missingCurves_year2025.csv"), d)
  out <- run()
  expect_true(any(grepl("missing-curve fallbacks \\(stands; ha\\) +6; 18.8$", out)), info = paste(out, collapse = "\n"))
  expect_true(any(grepl("2025 +other site quality +2 +4 +16.5", out)))
})
