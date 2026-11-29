## R/launcherSetup.R: the project library the launchers put first must be setupProject()'s, whose
## project name is "harvestIntegration" whatever the checkout folder is called.
##   Rscript --no-init-file -e 'testthat::test_file("tests/testthat/test-launcherSetup.R")'

source(testthat::test_path("..", "..", "R", "launcherSetup.R"))

test_that("launcherProjectLibrary() uses the project name, not the checkout folder name", {
  oldLib <- .libPaths()
  oldwd <- getwd()
  on.exit({.libPaths(oldLib); setwd(oldwd)}, add = TRUE)
  checkout <- file.path(tempfile("launcher_"), "my-checkout")  # no .Rprofile in it
  dir.create(checkout, recursive = TRUE)
  setwd(checkout)
  launcherProjectLibrary()
  expected <- file.path(tools::R_user_dir("harvestIntegration", which = "data"), "packages",
                        R.version$platform, substr(getRversion(), 1, 3))
  expect_identical(normalizePath(.libPaths()[1]), normalizePath(expected))
})
