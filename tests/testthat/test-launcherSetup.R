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
  pins <- unique(c(plannerModules("simple"), plannerModules("ws3"), plannerModules("ws3", "femic"),
                   plannerModules("ws3", "rsyc")))
  for (pin in pins) {
    mod <- sub("^[^/]+/([^@]+)@.*$", "\\1", pin)
    sha <- sub("^.*@", "", pin)
    gitlink <- system2("git", c("-C", shQuote(root), "ls-files", "-s", file.path("modules", mod)),
                       stdout = TRUE)  # the gitlink in the index: "160000 <sha> 0 <path>"
    expect_match(paste(gitlink, collapse = ""), sha, fixed = TRUE, label = mod)
  }
})

test_that("plannerModules() takes the ws3 planner's curves from .yieldSource; landr by default", {
  expect_identical(plannerModules("ws3"), plannerModules("ws3", "landr"))
  femic <- plannerModules("ws3", "femic")
  expect_length(femic, 2)
  expect_identical(femic[1], "AllenLarocque/yieldCurves_FEMIC@3f14f6f3eb45812555fce3d1d42f3f741cda91ce")
  expect_identical(femic[2], plannerModules("ws3")[2])  # the same biomass_ws3Harvest
  rsyc <- plannerModules("ws3", "rsyc")
  expect_length(rsyc, 2)
  expect_identical(rsyc[1], "AllenLarocque/yieldCurves_RSYC@3ba17d3e2a152938fc572d89cbd5760605a70e41")
  expect_identical(rsyc[2], plannerModules("ws3")[2])  # the same biomass_ws3Harvest
  expect_identical(plannerModules("simple", "landr"), plannerModules("simple"))
  expect_identical(plannerModules("simple", "rsyc"), plannerModules("simple"))
  for (bad in list("FEMIC", "RSYC", NA_character_, c("landr", "femic"), c("landr", "rsyc"), character(0)))
    expect_error(plannerModules("ws3", bad), ".yieldSource must be")
})

test_that("femicUnitOf() gives the TSA number; other units are NA", {
  expect_identical(femicUnitOf("TSA40"), "40")
  expect_identical(femicUnitOf("TSA24"), "24")
  expect_identical(femicUnitOf("TFL48"), NA_character_)
  expect_identical(femicUnitOf(NA_character_), NA_character_)
  expect_identical(femicUnitOf(c("TSA40", "TSA24")), NA_character_)
})

test_that("checkYieldSource(): femic needs the ws3 planner and a unit in yieldCurves_FEMIC's femicUnits.csv", {
  expect_true(checkYieldSource("landr", "simple"))
  expect_true(checkYieldSource("landr", "ws3", "TFL48", modulePath = tempfile()))  # landr: no unit check
  expect_true(checkYieldSource("femic", "ws3"))  # before setupProject(): no module path yet
  expect_error(checkYieldSource("femic", "simple"), '.yieldSource "femic" needs .planner = "ws3"')
  expect_error(checkYieldSource("femic", "simple", "TSA40"), '.planner = "ws3"')
  expect_error(checkYieldSource("FEMIC", "ws3"), '.yieldSource must be one of "landr", "femic", "rsyc"')
  expect_error(checkYieldSource(NA_character_, "ws3"), ".yieldSource must be")
  expect_error(checkYieldSource("femic", "WS3"), ".planner must be")
  ## a module folder like the module's, with its unit list
  mp <- tempfile("modules")
  dir.create(file.path(mp, "yieldCurves_FEMIC", "data"), recursive = TRUE)
  file.create(file.path(mp, "yieldCurves_FEMIC", "yieldCurves_FEMIC.R"))
  writeLines(c("unit,repo,commit", "40,femic-tsa40-instance,d6c2f50e4a93e0f0a8f54898866f724325f11bc9"),
             file.path(mp, "yieldCurves_FEMIC", "data", "femicUnits.csv"))
  expect_true(checkYieldSource("femic", "ws3", "TSA40", modulePath = mp))
  expect_error(checkYieldSource("femic", "ws3", "TSA24", modulePath = mp),
               'TSA24.*has no FEMIC curves.*femicUnits.csv are TSA 40')
  expect_error(checkYieldSource("femic", "ws3", "TFL48", modulePath = mp), "has no FEMIC curves")
  expect_error(checkYieldSource("femic", "ws3", "TSA40", modulePath = tempfile()), "is the module checked out")
  ## a module path of two folders, as setupProject() gives with .fire = "scfm" (modules/scfm/modules
  ## added): the module is found in whichever folder holds it
  nested <- file.path(mp, "scfm", "modules")
  dir.create(nested, recursive = TRUE)
  expect_identical(femicUnitsFileOf(c(mp, nested)), file.path(mp, "yieldCurves_FEMIC", "data", "femicUnits.csv"))
  expect_identical(femicUnitsFileOf(c(nested, mp)), file.path(mp, "yieldCurves_FEMIC", "data", "femicUnits.csv"))
  expect_true(checkYieldSource("femic", "ws3", "TSA40", modulePath = c(mp, nested)))
  expect_error(checkYieldSource("femic", "ws3", "TSA24", modulePath = c(nested, mp)), "has no FEMIC curves")
  ## the first folder that holds the module wins, as the module's moduleDir()
  dir.create(file.path(nested, "yieldCurves_FEMIC", "data"), recursive = TRUE)
  file.create(file.path(nested, "yieldCurves_FEMIC", "yieldCurves_FEMIC.R"))
  writeLines("unit,repo,commit", file.path(nested, "yieldCurves_FEMIC", "data", "femicUnits.csv"))
  expect_true(checkYieldSource("femic", "ws3", "TSA40", modulePath = c(mp, nested)))
  expect_error(checkYieldSource("femic", "ws3", "TSA40", modulePath = c(nested, mp)), "has no FEMIC curves")
  ## a module folder without its unit list
  unlink(file.path(mp, "yieldCurves_FEMIC", "data"), recursive = TRUE)
  expect_error(femicUnitsFileOf(mp), "unit list .* is missing")
  ## the module's own list, in the checked-out submodule (TSA 40 is listed)
  root <- testthat::test_path("..", "..", "modules")
  skip_if_not(file.exists(file.path(root, "yieldCurves_FEMIC", "data", "femicUnits.csv")),
              "yieldCurves_FEMIC not checked out in modules/")
  expect_true(checkYieldSource("femic", "ws3", "TSA40", modulePath = c(root, file.path(root, "scfm", "modules"))))
  expect_error(checkYieldSource("femic", "ws3", "TSA24", modulePath = root), "has no FEMIC curves")
})

test_that("checkYieldSource(): rsyc needs the ws3 planner and takes any unit", {
  expect_true(checkYieldSource("rsyc", "ws3"))  # before setupProject()
  expect_error(checkYieldSource("rsyc", "simple"), '.yieldSource "rsyc" needs .planner = "ws3"')
  expect_error(checkYieldSource("rsyc", "simple", "TSA40", modulePath = tempfile()), '.planner = "ws3"')
  expect_error(checkYieldSource("RSYC", "ws3"), ".yieldSource must be one of")
  expect_error(checkYieldSource("rsyc", "WS3"), ".planner must be")
  ## after setupProject(): no unit list to check (RSYC is national), and none is read, so a module
  ## path without yieldCurves_FEMIC (or with nothing at all) is fine
  for (u in c("TSA40", "TSA24", "TFL48"))
    expect_true(checkYieldSource("rsyc", "ws3", u, modulePath = tempfile()))
})

test_that("the manifest's yieldSource is the ws3 planner's curve source, NA for the simple planner", {
  expect_identical(manifestYieldSource("landr", "ws3"), "landr")
  expect_identical(manifestYieldSource("femic", "ws3"), "femic")
  expect_identical(manifestYieldSource("rsyc", "ws3"), "rsyc")
  expect_identical(manifestYieldSource("rsyc", "simple"), NA_character_)
  expect_identical(manifestYieldSource("landr", "simple"), NA_character_)
  expect_error(manifestYieldSource("x", "ws3"), ".yieldSource must be")
})

test_that("checkVolumeConversion(): one method name and method names; non-defaults need LandR's curves", {
  ## the defaults pass with every planner and curve source
  for (planner in c("simple", "ws3")) for (ys in yieldSourceValues)
    expect_true(checkVolumeConversion("boudewynSplit", character(0), planner, ys))
  expect_identical(volumeConversionDefault, "boudewynSplit")
  ## other methods and comparisons: ws3 with landr only
  expect_true(checkVolumeConversion("boudewynInverse", character(0), "ws3", "landr"))
  expect_true(checkVolumeConversion("boudewynSplit", c("boudewynInverse", "boudewynHybrid"), "ws3", "landr"))
  expect_true(checkVolumeConversion("anyRegisteredName", "other", "ws3", "landr"))  # the module checks names
  for (ys in c("femic", "rsyc")) {
    expect_error(checkVolumeConversion("boudewynInverse", character(0), "ws3", ys),
                 "apply to LandR's yield curves only")
    expect_error(checkVolumeConversion("boudewynSplit", "boudewynInverse", "ws3", ys), "LandR's yield curves only")
  }
  expect_error(checkVolumeConversion("boudewynInverse", character(0), "simple", "landr"), "LandR's yield curves only")
  expect_error(checkVolumeConversion("boudewynSplit", "boudewynInverse", "simple", "landr"), "LandR's yield curves only")
  ## malformed values
  for (bad in list(NA_character_, "", c("boudewynSplit", "boudewynInverse"), character(0), 1, NULL))
    expect_error(checkVolumeConversion(bad, character(0), "ws3", "landr"), ".volumeConversion must be one method name")
  for (bad in list(NA_character_, "", c("boudewynInverse", NA), 1, NULL))
    expect_error(checkVolumeConversion("boudewynSplit", bad, "ws3", "landr"), ".volumeConversionCompare must be method names")
  expect_error(checkVolumeConversion("boudewynSplit", character(0), "WS3", "landr"), ".planner must be")
  expect_error(checkVolumeConversion("boudewynSplit", character(0), "ws3", "LANDR"), ".yieldSource must be")
})

test_that("the manifest's volumeConversion and volumeConversionCompare: one value each, NA without LandR's curves", {
  expect_identical(manifestVolumeConversion("boudewynSplit", character(0), "ws3", "landr"),
                   list(volumeConversion = "boudewynSplit", volumeConversionCompare = ""))
  expect_identical(manifestVolumeConversion("boudewynSplit", c("boudewynInverse", "boudewynHybrid"), "ws3", "landr"),
                   list(volumeConversion = "boudewynSplit", volumeConversionCompare = "boudewynInverse, boudewynHybrid"))
  na <- list(volumeConversion = NA_character_, volumeConversionCompare = NA_character_)
  expect_identical(manifestVolumeConversion("boudewynSplit", character(0), "simple", "landr"), na)
  expect_identical(manifestVolumeConversion("boudewynSplit", character(0), "ws3", "femic"), na)
  expect_identical(manifestVolumeConversion("boudewynSplit", character(0), "ws3", "rsyc"), na)
  ## the manifest takes them as single values
  source(testthat::test_path("..", "..", "R", "checks.R"), local = TRUE)
  tmp <- tempfile("manifest")
  writeRunManifest(tmp, 2025, 2035, settings = c(list(unit = "TSA40"),
    manifestVolumeConversion("boudewynInverse", c("boudewynSplit", "boudewynHybrid"), "ws3", "landr")))
  m <- readRunManifest(tmp)
  expect_identical(m$volumeConversion, "boudewynInverse")
  expect_identical(m$volumeConversionCompare, "boudewynSplit, boudewynHybrid")
  writeRunManifest(tmp, 2025, 2035, settings = c(list(unit = "TSA40"),
    manifestVolumeConversion("boudewynSplit", character(0), "simple", "landr")))
  expect_identical(readRunManifest(tmp)$volumeConversion, "NA")
})

test_that("global.R sets and checks the volume conversion before setupProject() and passes it to biomass_yieldTablesWS3", {
  lines <- readLines(testthat::test_path("..", "..", "global.R"))
  setup <- grep("SpaDES.project::setupProject\\(", lines)[1]
  ys <- grep('^if \\(!exists\\("\\.yieldSource"\\)\\)', lines)
  vc <- grep('^if \\(!exists\\("\\.volumeConversion"\\)\\) \\.volumeConversion <- volumeConversionDefault$', lines)
  vcc <- grep('^if \\(!exists\\("\\.volumeConversionCompare"\\)\\) \\.volumeConversionCompare <- character\\(0\\)$', lines)
  chk <- grep("^checkVolumeConversion\\(\\.volumeConversion, \\.volumeConversionCompare, \\.planner, \\.yieldSource\\)$", lines)
  for (i in list(vc, vcc, chk)) expect_length(i, 1)
  expect_lt(ys, vc)  # after .yieldSource, which the check reads
  expect_lt(vc, chk)
  expect_lt(vcc, chk)
  expect_lt(chk, setup)
  ## the manifest records them
  expect_length(grep("manifestVolumeConversion\\(\\.volumeConversion, \\.volumeConversionCompare,", lines), 1)
  ## the parameters: the defaults at global.R's defaults, the settings otherwise; other modules unchanged
  source(testthat::test_path("helper-moduleList.R"), local = TRUE)
  p <- globalParams("none", "ws3", "landr")
  expect_identical(p$biomass_yieldTablesWS3,
                   list(.useCache = FALSE, siteQualityBins = c(0.33, 0.67),
                        volumeConversion = "boudewynSplit", volumeConversionCompare = character(0)))
  q <- globalParams("none", "ws3", "landr", volumeConversion = "boudewynInverse",
                    volumeConversionCompare = c("boudewynSplit", "boudewynHybrid"))
  expect_identical(q$biomass_yieldTablesWS3$volumeConversion, "boudewynInverse")
  expect_identical(q$biomass_yieldTablesWS3$volumeConversionCompare, c("boudewynSplit", "boudewynHybrid"))
  others <- setdiff(names(p), "biomass_yieldTablesWS3")
  expect_identical(q[others], p[others])
  ## the module's own defaults are the settings' defaults
  f <- testthat::test_path("..", "..", "modules", "biomass_yieldTablesWS3", "biomass_yieldTablesWS3.R")
  skip_if_not(file.exists(f), "biomass_yieldTablesWS3 not checked out in modules/")
  mod <- paste(readLines(f, warn = FALSE), collapse = "\n")
  expect_match(mod, 'defineParameter\\("volumeConversion", "character", "boudewynSplit"')
  expect_match(mod, 'defineParameter\\("volumeConversionCompare", "character", character\\(0\\)')
})

test_that("global.R saves yieldCurves and yieldCurvesCompare at each plan only with comparison methods", {
  source(testthat::test_path("helper-moduleList.R"), local = TRUE)
  ## the defaults: the outputs table as before, whatever the planner and fire
  for (fire in c("none", "scfm")) for (planner in c("simple", "ws3")) {
    o <- globalOutputs(fire, planner)
    expect_false(any(o$objectName %in% c("yieldCurves", "yieldCurvesCompare")), info = paste(fire, planner))
  }
  base <- globalOutputs("none", "ws3")
  cmp <- globalOutputs("none", "ws3", c("boudewynInverse", "boudewynHybrid"))
  extra <- cmp[!cmp$objectName %in% c("yieldCurves", "yieldCurvesCompare"), ]
  rownames(extra) <- NULL
  expect_identical(extra, base)  # the other rows unchanged
  added <- cmp[cmp$objectName %in% c("yieldCurves", "yieldCurvesCompare"), ]
  expect_setequal(added$saveTime[added$objectName == "yieldCurves"], c(2025, 2035))      # each ws3 plan
  expect_setequal(added$saveTime[added$objectName == "yieldCurvesCompare"], c(2025, 2035))
  expect_true(all(added$fun == "saveRDS" & added$package == "base"))
  ## a run of one plan: one row each
  one <- globalOutputs("none", "ws3", "boudewynInverse", endYear = 2030)
  expect_identical(sort(one$objectName[one$objectName %in% c("yieldCurves", "yieldCurvesCompare")]),
                   c("yieldCurves", "yieldCurvesCompare"))
})

test_that("global.R checks .yieldSource before setupProject() and the FEMIC unit after it", {
  lines <- readLines(testthat::test_path("..", "..", "global.R"))
  setup <- grep("SpaDES.project::setupProject\\(", lines)[1]
  early <- grep("^checkYieldSource\\(\\.yieldSource, \\.planner\\)$", lines)
  expect_length(early, 1)
  expect_lt(early, setup)
  expect_lt(grep('^if \\(!exists\\("\\.yieldSource"\\)\\) \\.yieldSource <- "landr"$', lines), early)
  late <- grep("^checkYieldSource\\(\\.yieldSource, out\\$\\.planner, out\\$\\.unit,", lines)
  expect_length(late, 1)
  expect_gt(late, setup)
  expect_lt(late, grep("simInit2\\(", lines)[1])
  expect_match(lines[late], "modulePath = out$paths$modulePath)", fixed = TRUE)
  ## the manifest records it
  expect_length(grep("^  runSettings\\$yieldSource <- manifestYieldSource\\(\\.yieldSource, out\\$\\.planner\\)", lines), 1)
})

test_that("global.R's module list, init order and parameters under each .yieldSource", {
  source(testthat::test_path("helper-moduleList.R"), local = TRUE)
  for (fire in c("none", "scfm")) {
    ## landr: the module list as before (fixture), whatever the default
    landr <- globalModuleList(fire, "ws3", "landr")
    expect_identical(globalModuleList(fire, "ws3"), landr)
    femic <- globalModuleList(fire, "ws3", "femic")
    yt <- grep("^AllenLarocque/biomass_yieldTablesWS3@", landr)
    expect_length(yt, 1)
    expect_identical(femic[-yt], landr[-yt])  # only the curve module differs, at the same place
    expect_identical(femic[yt], "AllenLarocque/yieldCurves_FEMIC@3f14f6f3eb45812555fce3d1d42f3f741cda91ce")
    expect_false(any(grepl("biomass_yieldTablesWS3", femic)))
    ## the simple planner's list does not depend on it
    expect_identical(globalModuleList(fire, "simple", "femic"), globalModuleList(fire, "simple", "landr"))
    ## init order: yieldCurves_FEMIC after Biomass_core (pixelGroupMap, cohortData) and before
    ## standInventory_LandR (which uses its standClassifier); landr's order without it
    lo <- globalLoadOrder(fire, "ws3", "femic")
    expect_gt(match("yieldCurves_FEMIC", lo), match("Biomass_core", lo))
    expect_lt(match("yieldCurves_FEMIC", lo), match("standInventory_LandR", lo))
    expect_identical(setdiff(lo, "yieldCurves_FEMIC"),
                     setdiff(globalLoadOrder(fire, "ws3", "landr"), "biomass_yieldTablesWS3"))
    ## rsyc: yieldCurves_RSYC in place of biomass_yieldTablesWS3, with the same init order as FEMIC's
    rsyc <- globalModuleList(fire, "ws3", "rsyc")
    expect_identical(rsyc[-yt], landr[-yt])
    expect_identical(rsyc[yt], "AllenLarocque/yieldCurves_RSYC@3ba17d3e2a152938fc572d89cbd5760605a70e41")
    expect_false(any(grepl("biomass_yieldTablesWS3|yieldCurves_FEMIC", rsyc)))
    expect_identical(globalModuleList(fire, "simple", "rsyc"), globalModuleList(fire, "simple", "landr"))
    lr <- globalLoadOrder(fire, "ws3", "rsyc")
    expect_gt(match("yieldCurves_RSYC", lr), match("Biomass_core", lr))
    expect_lt(match("yieldCurves_RSYC", lr), match("standInventory_LandR", lr))
    expect_identical(sub("yieldCurves_RSYC", "yieldCurves_FEMIC", lr, fixed = TRUE), lo)
  }
  ## parameters: femic gives yieldCurves_FEMIC its unit and the unmanaged curves; standInventory_LandR
  ## classifies (with the supplied classifier), ws3 reads the yieldCurves table with fallbacks; the
  ## parameters of the other modules are those of landr
  pl <- globalParams("none", "ws3", "landr")
  pf <- globalParams("none", "ws3", "femic")
  expect_false("yieldCurves_FEMIC" %in% names(pl))
  expect_true("biomass_yieldTablesWS3" %in% names(pl))
  expect_false("biomass_yieldTablesWS3" %in% names(pf))
  expect_identical(pf$yieldCurves_FEMIC, list(.useCache = FALSE, femicUnit = "40", curveSet = "unmanaged"))
  expect_true(pf$standInventory_LandR$classifyStands)
  expect_identical(pf$biomass_ws3Harvest$curveSource, "yieldCurves")
  expect_identical(pf$biomass_ws3Harvest$missingCurveAction, "fallback")
  common <- setdiff(names(pl), "biomass_yieldTablesWS3")
  expect_identical(pf[common], pl[common])
  expect_setequal(names(pf), c(common, "yieldCurves_FEMIC"))
  ## rsyc: yieldCurves_RSYC with BC's Table 14 rows, uncached init; the rest as femic's
  pr <- globalParams("none", "ws3", "rsyc")
  expect_false("yieldCurves_RSYC" %in% names(pl))
  expect_false("yieldCurves_RSYC" %in% names(pf))
  expect_false(any(c("biomass_yieldTablesWS3", "yieldCurves_FEMIC") %in% names(pr)))
  expect_identical(pr$yieldCurves_RSYC, list(.useCache = FALSE, jurisdiction = "BC"))
  expect_identical(pr[common], pl[common])
  expect_setequal(names(pr), c(common, "yieldCurves_RSYC"))
  ## any unit (RSYC is national): a unit FEMIC does not model gives the same parameters
  expect_identical(globalParams("none", "ws3", "rsyc", unit = "TFL48")$yieldCurves_RSYC, pr$yieldCurves_RSYC)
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

test_that("Biomass_yieldTables runs the project's pinned Biomass_core, not a download of its development head", {
  ## the statement in global.R that sets it, evaluated on a stand-in of setupProject()'s output
  exprs <- parse(testthat::test_path("..", "..", "global.R"), keep.source = FALSE)
  hit <- Filter(function(e) any(grepl("moduleNameAndBranch", deparse(e), fixed = TRUE)), as.list(exprs))
  expect_length(hit, 1L)
  env <- new.env()
  env$out <- list(params = list(Biomass_yieldTables = list(maxAge = 160L), Biomass_core = list(.useCache = "init")))
  eval(hit[[1]], env)
  p <- env$out$params$Biomass_yieldTables
  expect_true("moduleNameAndBranch" %in% names(p))
  expect_null(p$moduleNameAndBranch)
  expect_identical(p$maxAge, 160L)
  expect_identical(env$out$params$Biomass_core, list(.useCache = "init"))
  ## without the module's parameters (not in the run) nothing is added
  env$out <- list(params = list(Biomass_core = list()))
  eval(hit[[1]], env)
  expect_null(env$out$params$Biomass_yieldTables)
  ## the module treats NULL as "use the simulation's own module path" (no getModule())
  m <- testthat::test_path("..", "..", "modules", "Biomass_yieldTables", "R", "runBiomass_core.R")
  skip_if_not(file.exists(m), "Biomass_yieldTables not checked out in modules/")
  expect_true(any(grepl("if (!is.null(moduleNameAndBranch))", readLines(m, warn = FALSE), fixed = TRUE)))
})
