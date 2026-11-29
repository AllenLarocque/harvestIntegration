## Reproducibility in the real project: runs global.R twice with .endYear = 2025 and the default settings
## (so the default .seed), each in its own Rscript session and output folder, and checks that the
## harvest planner chose the same cohorts: the two planned_2025.csv files are identical.
## Long: two runs of the project (about 2 minutes each with the data preparation cached).
## From the project folder (--no-init-file: the project's .Rprofile would drop the library with testthat):
##   Rscript --no-init-file -e 'testthat::test_file("tests/testthat/test-seed.R")'

source(testthat::test_path("..", "..", "R", "checks.R"))  # readRunManifest()

test_that("two runs with the same seed plan the same harvest", {
  planned <- lapply(1:2, function(i) {
    tmp <- tempfile(paste0("seed", i, "_"))
    dir.create(tmp)
    root <- file.path(tmp, "outputs")
    res <- file.path(tmp, "result.rds")
    code <- paste0(
      'outputRoot <- ', deparse(root), '; .endYear <- 2025; doRun <- TRUE; source("global.R"); ',
      'saveRDS(list(outputPath = SpaDES.core::outputPath(sim)), ', deparse(res), ')')
    log <- runGlobalR(code, file.path(tmp, "global.log"))
    if (!file.exists(res)) {
      fail(paste0("run ", i, ": global.R did not finish; last lines of ", log, ":\n", logTail(log)))
      return(NULL)
    }
    out <- readRDS(res)$outputPath
    m <- readRunManifest(out)  # the run manifest records the run, its seed included
    expect_identical(c(m$status, m$startYear, m$endYear, m$seed), c("completed", "2025", "2025", "1"))
    f <- file.path(out, "disturbanceTable", "planned_2025.csv")
    expect_true(file.exists(f))
    data.table::fread(f)
  })
  skip_if(any(vapply(planned, is.null, logical(1))), "a run did not finish")
  expect_gt(nrow(planned[[1]]), 0)
  expect_identical(planned[[1]], planned[[2]])
})
