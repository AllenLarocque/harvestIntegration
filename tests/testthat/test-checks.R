## Checks of the harvest chain's yearly files (R/checks.R) on a fixture: the disturbanceTable/ folder
## written by a 4 x 4 simulation of disturbanceApply_LandR for 2025 and 2026 with checkMassBalance =
## TRUE (fixtures/make-disturbanceTable.R), with the run manifest of a completed 2025-2026 run
## (fixtures/runManifest.dcf). 2025: clearcuts on pixels 1 and 9, and two rows on pixel 3; 2026: a
## partial cut on pixel 2 and a clearcut on pixel 10.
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
  file.copy(file.path(fixture, "runManifest.dcf"), tmp)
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
