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
  checks <- function(doRun, out = list(.planner = "ws3", .harvestType = "clearcut", .standInventory = TRUE)) {
    env <- new.env()
    env$calls <- 0L
    env$out <- out
    env$doRun <- doRun
    env$ws3Version <- ws3Version
    env$`::` <- function(pkg, name) function(...) invisible(NULL)
    env$checkWs3Version <- function(...) env$calls <- env$calls + 1L
    eval(block, env)
    env$calls
  }
  expect_identical(checks(FALSE), 0L)
  expect_identical(checks(TRUE), 1L)
  ## the startup guard: settings ws3 does not honour stop before Python is set up, run or not
  for (doRun in c(FALSE, TRUE)) {
    expect_error(checks(doRun, list(.planner = "ws3", .harvestType = "partial", .standInventory = TRUE)),
                 'plans whole-pixel clearcuts only: set .harvestType = "clearcut"')
    expect_error(checks(doRun, list(.planner = "ws3", .harvestType = "clearcut", .standInventory = FALSE)),
                 "set .standInventory = TRUE")
  }
})

test_that("checkPlannerSettings() checks only the ws3 planner; the manifest records what the planner uses", {
  expect_true(checkPlannerSettings("ws3", "clearcut", TRUE))
  expect_true(checkPlannerSettings("simple", "partial", FALSE))
  expect_error(checkPlannerSettings("ws3", "partial", TRUE), ".harvestType")
  expect_error(checkPlannerSettings("ws3", NA_character_, TRUE), ".harvestType")
  expect_error(checkPlannerSettings("ws3", "clearcut", NA), ".standInventory")
  expect_error(checkPlannerSettings("WS3", "clearcut", TRUE), ".planner must be")
  st <- list(unit = "TSA40", rotationAge = 100, planner = "ws3")
  ws3 <- effectivePlannerSettings(st, "ws3")
  expect_identical(ws3[names(st)], st)
  expect_identical(ws3$rotationAgeUsed, NA)
  expect_match(ws3$plannerNote, "rotationAge not used")
  simple <- effectivePlannerSettings(modifyList(st, list(planner = "simple")), "simple")
  expect_identical(simple$rotationAgeUsed, 100)
  expect_identical(simple$plannerNote, "simple: Hanzlik cut with rotationAge")
  ## a harvestAreaTarget is named in the note, NA is not
  expect_identical(effectivePlannerSettings(c(st, harvestAreaTarget = NA), "ws3")$plannerNote, ws3$plannerNote)
  expect_match(effectivePlannerSettings(c(st, harvestAreaTarget = 9847), "ws3")$plannerNote,
               "harvestAreaTarget 9847 ha/yr \\(no even flow\\)")
  expect_match(effectivePlannerSettings(c(st, harvestAreaTarget = 9847), "simple")$plannerNote,
               "harvestAreaTarget 9847 ha/yr \\(the Hanzlik targets share it")
  ## the manifest takes them as single values
  source(testthat::test_path("..", "..", "R", "checks.R"), local = TRUE)
  tmp <- tempfile("manifest")
  writeRunManifest(tmp, 2025, 2035, settings = ws3)
  m <- readRunManifest(tmp)
  expect_identical(m$rotationAge, "100")
  expect_identical(m$rotationAgeUsed, "NA")
})

test_that("checkPythonHashSeed() stops only when Python started without PYTHONHASHSEED=0", {
  expect_true(checkPythonHashSeed(started = function() FALSE, hashRandomization = function() stop("not called")))
  expect_true(checkPythonHashSeed(started = function() TRUE, hashRandomization = function() 0L))
  expect_error(checkPythonHashSeed(started = function() TRUE, hashRandomization = function() 1L),
               "already started in this R session without PYTHONHASHSEED=0")
})

test_that("checkPackageVersion() accepts the installed version and names both versions otherwise", {
  v <- as.character(utils::packageVersion("testthat"))
  expect_identical(checkPackageVersion("testthat", v), v)
  expect_error(checkPackageVersion("testthat", "0.0.1"),
               paste0("testthat 0.0.1 is required .*installed version is ", v))
  expect_error(checkPackageVersion("noSuchPackageXYZ", "1.0"), "installed version is none")
})

test_that("global.R checks integrationSchemas after setupProject() against the version of its pin", {
  lines <- readLines(testthat::test_path("..", "..", "global.R"))
  pin <- grep('"AllenLarocque/integrationSchemas@[0-9a-f]{40}', lines, value = TRUE)
  expect_length(pin, 1)
  expect_identical(sub('^.*\\(>= ([0-9.]+)\\)".*$', "\\1", pin), integrationSchemasVersion)
  check <- grep('^checkPackageVersion\\("integrationSchemas", integrationSchemasVersion\\)', lines)
  expect_length(check, 1)
  expect_gt(check, grep("setupProject\\(", lines)[1])
  expect_lt(check, grep("simInit2\\(", lines)[1])
})

test_that("every module in modules/ that pins integrationSchemas pins global.R's commit and version", {
  ## a module pinning another commit makes setupProject() install that one (a failed run in plan 1,
  ## task 6); this finds it before a run does
  root <- testthat::test_path("..", "..")
  pinRe <- "AllenLarocque/integrationSchemas@([0-9a-f]{40})( \\(>= [0-9.]+\\))?"
  pinOf <- function(lines) unique(regmatches(lines, regexpr(pinRe, lines)))
  globalPin <- pinOf(readLines(file.path(root, "global.R")))
  expect_length(globalPin, 1)
  mains <- file.path(root, "modules", list.files(file.path(root, "modules")),
                     paste0(list.files(file.path(root, "modules")), ".R"))
  mains <- mains[file.exists(mains)]   # a module folder absent or not checked out is skipped
  if (!length(mains)) skip("no module folders checked out in modules/")
  pins <- lapply(mains, function(f) pinOf(readLines(f, warn = FALSE)))
  names(pins) <- basename(dirname(mains))
  pinning <- pins[lengths(pins) > 0]
  for (m in names(pinning))
    expect_identical(pinning[[m]], globalPin, info = paste0(m, " pins ", paste(pinning[[m]], collapse = ", "),
                                                            "; global.R pins ", globalPin))
})

test_that("every GitHub package global.R installs is pinned by commit, not by branch", {
  source(testthat::test_path("helper-moduleList.R"), local = TRUE)
  for (fire in c("none", "scfm", "fireSense")) for (planner in c("simple", "ws3")) {
    pkgs <- globalPackageList(fire, planner)
    gh <- grep("/", pkgs, value = TRUE)  # "owner/repo@ref (>= version)"; CRAN packages have no "/"
    expect_gt(length(gh), 0)
    expect_true(all(grepl("^[^/ ]+/[^@ ]+@[0-9a-f]{40}( |$)", gh)),
                info = paste(fire, planner, paste(gh, collapse = ", ")))
    expect_true(any(grepl("^PredictiveEcology/SpaDES.core@", gh)))
    expect_true(any(grepl("^PredictiveEcology/timberSupply@", gh)))
    expect_true(any(grepl("^PredictiveEcology/LandR@", gh)))
  }
})

test_that("runs keep no recovery copies (spades.recoveryMode off)", {
  o <- globalSetupOptions()
  expect_identical(o$spades.recoveryMode, FALSE)
  expect_identical(o$reproducible.shapefileRead, "terra::vect")
})
