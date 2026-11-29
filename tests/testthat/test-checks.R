## Checks of the harvest chain's yearly files (R/checks.R) on a fixture: the disturbanceTable/ folder
## written by a 4 x 4 simulation of disturbanceApply_LandR for 2025 and 2026 with checkMassBalance =
## TRUE (fixtures/make-disturbanceTable.R). 2025: clearcuts on pixels 1 and 9, and two rows on pixel
## 3; 2026: a partial cut on pixel 2 and a clearcut on pixel 10.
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
  tmp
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
  pa <- checkPlannedVsApplied(tmp)
  expect_identical(pa$year, c(2025L, 2026L, 2027L))
  expect_identical(pa$plannedCells, c(3L, 2L, 0L))
  expect_identical(pa$appliedCells, c(3L, NA, 0L))
})

test_that("both stop when the folder has none of their files", {
  tmp <- tempfile("checks_")
  dir.create(file.path(tmp, "disturbanceTable"), recursive = TRUE)
  expect_error(readMassBalance(tmp), "massBalance_")
  expect_error(checkPlannedVsApplied(tmp), "planned_")
  expect_error(readMassBalance(file.path(tmp, "nothing")), "massBalance_")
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
  expect_error(checkPlannedVsApplied(tmp), "applied_2027\\.csv.*pixelIndex")
})
