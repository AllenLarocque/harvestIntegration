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

test_that("plannerModules() and plannerFirstEvent() follow .planner; other values stop", {
  expect_match(plannerModules("simple"), "^AllenLarocque/simpleHarvestPlanning@[0-9a-f]{40}$")
  ws3 <- plannerModules("ws3")
  expect_length(ws3, 2)
  expect_match(ws3[1], "^AllenLarocque/biomass_yieldTablesWS3@[0-9a-f]{40}$")
  expect_match(ws3[2], "^AllenLarocque/biomass_ws3Harvest@[0-9a-f]{40}$")
  expect_identical(plannerFirstEvent("simple"), list(simpleHarvestPlanning = "harvest"))
  expect_identical(plannerFirstEvent("ws3"), list(biomass_ws3Harvest = "ws3Plan"))
  for (bad in list("WS3", NA_character_, c("simple", "ws3"), character(0)))
    expect_error(plannerModules(bad), ".planner must be")
})

test_that("the planner pins match the submodule gitlinks in modules/", {
  root <- normalizePath(testthat::test_path("..", ".."))
  skip_if_not(dir.exists(file.path(root, ".git")) || file.exists(file.path(root, ".git")), "not a git checkout")
  pins <- c(plannerModules("simple"), plannerModules("ws3"))
  for (pin in pins) {
    mod <- sub("^[^/]+/([^@]+)@.*$", "\\1", pin)
    sha <- sub("^.*@", "", pin)
    gitlink <- system2("git", c("-C", shQuote(root), "ls-files", "-s", file.path("modules", mod)),
                       stdout = TRUE)  # the gitlink in the index: "160000 <sha> 0 <path>"
    expect_match(paste(gitlink, collapse = ""), sha, fixed = TRUE, label = mod)
  }
})

test_that("checkWs3Version() accepts the required ws3 and stops on another version", {
  skip_if_not_installed("reticulate")
  ## in a separate R session (it starts Python), with this session's library path (R_LIBS)
  src <- normalizePath(testthat::test_path("..", "..", "R", "launcherSetup.R"))
  code <- paste0('source(', deparse(src), '); reticulate::py_require(c(paste0("ws3==", ws3Version), "pulp")); ',
                 'ok <- tryCatch(checkWs3Version(), error = function(e) "error"); ',
                 'bad <- tryCatch(checkWs3Version("9.9.9"), error = function(e) conditionMessage(e)); ',
                 'cat("ok:", ok, "\\n"); cat("bad:", bad, "\\n")')
  out <- suppressWarnings(system2("Rscript", c("--no-init-file", "-e", shQuote(code)),
                                  stdout = TRUE, stderr = FALSE))
  skip_if_not(any(out == paste0("ok: ", ws3Version, " ")),
              paste("ws3", ws3Version, "not available:", paste(out, collapse = " ")))
  expect_true(any(grepl(paste0("^bad: Python ws3 9.9.9 is required .*found ", ws3Version), out, fixed = FALSE)))
})

test_that("global.R checks the ws3 version only in a run, not in setup-only mode (doRun FALSE)", {
  ## the ws3 block of global.R (`if (out$.planner == "ws3") {...}`), evaluated with stubs: `::` returns
  ## a no-op (so reticulate::py_require() does nothing) and checkWs3Version() records its calls
  exprs <- parse(testthat::test_path("..", "..", "global.R"), keep.source = FALSE)
  isWs3Block <- vapply(exprs, function(e) identical(e[[1]], as.name("if")) &&
                         identical(deparse(e[[2]]), 'out$.planner == "ws3"'), logical(1))
  expect_identical(sum(isWs3Block), 1L)
  block <- exprs[[which(isWs3Block)]]
  oldHash <- Sys.getenv("PYTHONHASHSEED", unset = NA)
  on.exit(if (is.na(oldHash)) Sys.unsetenv("PYTHONHASHSEED") else Sys.setenv(PYTHONHASHSEED = oldHash),
          add = TRUE)
  checks <- function(doRun) {
    env <- new.env()
    env$calls <- 0L
    env$out <- list(.planner = "ws3")
    env$doRun <- doRun
    env$ws3Version <- ws3Version
    env$`::` <- function(pkg, name) function(...) invisible(NULL)
    env$checkWs3Version <- function(...) env$calls <- env$calls + 1L
    eval(block, env)
    env$calls
  }
  expect_identical(checks(FALSE), 0L)
  expect_identical(checks(TRUE), 1L)
})
