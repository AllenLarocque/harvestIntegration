## R/launcherSetup.R: curveSettings() and the settings .existingCurves and .regenCurves, which choose
## the growth curves the ws3 planner plans on; global.R's module list, init order and parameters under
## them.
##   Rscript --no-init-file -e 'testthat::test_file("tests/testthat/test-curveSettings.R")'

source(testthat::test_path("..", "..", "R", "curveSettings.R"))
source(testthat::test_path("..", "..", "R", "launcherSetup.R"))
source(testthat::test_path("helper-moduleList.R"))

landrMixPin <- "AllenLarocque/yieldCurves_LandR@31da25848885b408ad1728b7dc08b66268fa82f1"  # 0.3.0: both landrMixFromBareGround and landrFromCohorts
ws3HarvestPin <- "AllenLarocque/biomass_ws3Harvest@61c5f0ef0305d8eac4d75d3c40a5e388b01593d9"  # 0.4.0: regenCurveMap
oldWs3HarvestPin <- "AllenLarocque/biomass_ws3Harvest@c965f76004f54be00e6ba0b062433a6c1708dbac"
oldConstraintsPin <- "AllenLarocque/harvestConstraints_BC@76fe3b50c3c9a7d8bd8d916ba7ab0a8d48616f0e"
newConstraintsPin <- "AllenLarocque/harvestConstraints_BC@69b557b131d17c4662cb5350a410a04c1514dc3a"
ws3TablesPin <- "AllenLarocque/biomass_yieldTablesWS3@894daadb71c115b156e718bfb0bd90dec761fbb6"  # 0.4.1: biomassVolumeConversion 0.1.1
oldWs3TablesPin <- "AllenLarocque/biomass_yieldTablesWS3@4fc32e6f9f2088f6bbe67400093542af0d4b3e2c"

test_that("curveSettings(): defaults, the old .yieldSource values as aliases, and the new settings", {
  expect_identical(curveSettings(), list(existing = "landrSingleSpecies", regen = NA_character_))
  expect_identical(curveSettings(yieldSource = "landr"), curveSettings())
  expect_identical(curveSettings(yieldSource = "femic"), list(existing = "femic", regen = NA_character_))
  expect_identical(curveSettings(yieldSource = "rsyc"), list(existing = "rsyc", regen = NA_character_))
  expect_identical(curveSettings(existingCurves = "landrMixFromBareGround"),
                   list(existing = "landrMixFromBareGround", regen = NA_character_))
  expect_identical(curveSettings(existingCurves = "landrMixFromBareGround", regenCurves = "landrMixHeadstart"),
                   list(existing = "landrMixFromBareGround", regen = "landrMixHeadstart"))
  expect_identical(curveSettings(existingCurves = "landrFromCohorts", regenCurves = "landrMixFromBareGround"),
                   list(existing = "landrFromCohorts", regen = "landrMixFromBareGround"))
  expect_identical(curveSettings(existingCurves = "landrFromCohorts", regenCurves = "landrMixHeadstart")$regen,
                   "landrMixHeadstart")
  ## NA (a logical one too) and NULL are "no regeneration curves"
  expect_identical(curveSettings(regenCurves = NA), curveSettings())
  ## resolved values pass through again unchanged
  r <- curveSettings(existingCurves = "landrMixFromBareGround", regenCurves = "landrMixHeadstart")
  expect_identical(curveSettings(existingCurves = r$existing, regenCurves = r$regen), r)
})

test_that("curveSettings(): both .yieldSource and .existingCurves, unknown values and unsupported pairs stop", {
  expect_error(curveSettings(yieldSource = "landr", existingCurves = "landrSingleSpecies"),
               "either .yieldSource or .existingCurves")
  expect_error(curveSettings(yieldSource = "femic", existingCurves = "femic"), "either .yieldSource or .existingCurves")
  expect_error(curveSettings(yieldSource = "x"), ".yieldSource must be one of")
  expect_error(curveSettings(existingCurves = "landr"), ".existingCurves must be one of")
  expect_error(curveSettings(existingCurves = NA_character_), ".existingCurves must be one of")
  expect_error(curveSettings(existingCurves = c("femic", "rsyc")), ".existingCurves must be one of")
  expect_error(curveSettings(regenCurves = "femic"), ".regenCurves must be")
  expect_error(curveSettings(regenCurves = c("landrMixHeadstart", NA)), ".regenCurves must be")
  ## landrFromCohorts needs regeneration curves
  expect_error(curveSettings(existingCurves = "landrFromCohorts"), ".regenCurves")
  expect_error(curveSettings(existingCurves = "landrFromCohorts", regenCurves = NA), "needs .regenCurves")
  ## the pairs that need planting
  for (e in c("landrSingleSpecies", "femic", "rsyc")) for (r in c("landrMixFromBareGround", "landrMixHeadstart"))
    expect_error(curveSettings(existingCurves = e, regenCurves = r), "planting", info = paste(e, r))
  expect_error(curveSettings(existingCurves = "landrMixFromBareGround", regenCurves = "landrMixFromBareGround"),
               "planting")
})

test_that("existingCurvesModule() gives each curve module, pinned by commit; landrFromCohorts is yieldCurves_LandR too", {
  expect_identical(existingCurvesModule("landrSingleSpecies"),
                   ws3TablesPin)
  expect_identical(existingCurvesModule("landrMixFromBareGround"), landrMixPin)
  expect_identical(existingCurvesModule("femic"),
                   "AllenLarocque/yieldCurves_FEMIC@3f14f6f3eb45812555fce3d1d42f3f741cda91ce")
  expect_identical(existingCurvesModule("rsyc"),
                   "AllenLarocque/yieldCurves_RSYC@3ba17d3e2a152938fc572d89cbd5760605a70e41")
  expect_identical(existingCurvesModule("landrFromCohorts"), landrMixPin)
  expect_identical(plannerModules("ws3", existingCurves = "landrFromCohorts", regenCurves = "landrMixHeadstart"),
                   c(landrMixPin, ws3HarvestPin))
  expect_identical(plannerModules("ws3")[2], ws3HarvestPin)
  expect_error(existingCurvesModule("landr"), ".existingCurves must be")
  expect_identical(plannerModules("ws3", existingCurves = "landrMixFromBareGround")[1], landrMixPin)
  expect_identical(plannerModules("ws3", existingCurves = "landrMixFromBareGround"),
                   plannerModules("ws3", existingCurves = "landrMixFromBareGround",
                                  regenCurves = NA_character_))
})

test_that("checkCurveSettings(): the curves need the ws3 planner", {
  expect_true(checkCurveSettings("landrSingleSpecies", NA_character_, "simple"))
  expect_true(checkCurveSettings("landrMixFromBareGround", NA_character_, "ws3"))
  expect_true(checkCurveSettings("landrMixFromBareGround", "landrMixHeadstart", "ws3"))
  expect_error(checkCurveSettings("landrMixFromBareGround", NA_character_, "simple"),
               '.existingCurves "landrMixFromBareGround" needs .planner = "ws3"')
  expect_error(checkCurveSettings("femic", NA_character_, "simple"), '.planner = "ws3"')
  expect_true(checkCurveSettings("landrFromCohorts", "landrMixFromBareGround", "ws3"))
  expect_true(checkCurveSettings("landrFromCohorts", "landrMixHeadstart", "ws3"))
  expect_error(checkCurveSettings("landrFromCohorts", "landrMixHeadstart", "simple"),
               '.existingCurves "landrFromCohorts" needs .planner = "ws3"')
  expect_error(checkCurveSettings("landrFromCohorts", NA_character_, "ws3"), "needs .regenCurves")
  ## femic: the unit must have FEMIC curves, as checkYieldSource() checks
  expect_true(checkCurveSettings("femic", NA_character_, "ws3"))
  expect_error(checkCurveSettings("femic", NA_character_, "ws3", "TSA40", modulePath = tempfile()),
               "is the module checked out")
})

test_that(".volumeConversion applies to the LandR curves, .volumeConversionCompare to landrSingleSpecies only", {
  for (e in c("landrSingleSpecies", "landrMixFromBareGround")) {
    expect_true(checkVolumeConversion("boudewynInverse", character(0), "ws3", e))
  }
  expect_true(checkVolumeConversion("boudewynSplit", "boudewynInverse", "ws3", "landrSingleSpecies"))
  expect_error(checkVolumeConversion("boudewynSplit", "boudewynInverse", "ws3", "landrMixFromBareGround"),
               ".volumeConversionCompare applies to landrSingleSpecies")
  expect_error(checkVolumeConversion("boudewynInverse", character(0), "ws3", "femic"), "LandR's yield curves only")
  expect_error(checkVolumeConversion("boudewynInverse", character(0), "simple", "landrMixFromBareGround"),
               "LandR's yield curves only")
  expect_identical(manifestVolumeConversion("boudewynInverse", character(0), "ws3", "landrMixFromBareGround"),
                   list(volumeConversion = "boudewynInverse", volumeConversionCompare = ""))
  expect_identical(manifestVolumeConversion("boudewynInverse", character(0), "ws3", "landrSingleSpecies"),
                   list(volumeConversion = "boudewynInverse", volumeConversionCompare = ""))
})

test_that("checkVolumeRule(): leadFixed, leadEachAge or perSpecies; others only with the bare-ground curves", {
  expect_identical(volumeRuleDefault, "leadFixed")
  for (v in c("leadFixed", "leadEachAge", "perSpecies"))
    expect_true(checkVolumeRule(v, "ws3", "landrMixFromBareGround"), info = v)
  expect_true(checkVolumeRule("leadFixed", "ws3", "landrSingleSpecies"))
  expect_true(checkVolumeRule("leadFixed", "simple", "landrSingleSpecies"))
  for (e in c("landrSingleSpecies", "femic", "rsyc"))
    expect_error(checkVolumeRule("perSpecies", "ws3", e), "applies to the bare-ground and from-cohorts curves", info = e)
  for (bad in list("lead", NA_character_, c("leadFixed", "perSpecies"), character(0), NULL, 1))
    expect_error(checkVolumeRule(bad, "ws3", "landrMixFromBareGround"), ".volumeRule must be one of")
})

test_that("the manifest records existingCurves and regenCurves; yieldSource keeps its old values", {
  expect_identical(manifestYieldSource("landrSingleSpecies", "ws3"), "landr")
  expect_identical(manifestYieldSource("landr", "ws3"), "landr")
  expect_identical(manifestYieldSource("femic", "ws3"), "femic")
  expect_identical(manifestYieldSource("rsyc", "ws3"), "rsyc")
  expect_identical(manifestYieldSource("landrMixFromBareGround", "ws3"), NA_character_)
  expect_identical(manifestYieldSource("landrFromCohorts", "ws3"), NA_character_)
  expect_identical(manifestYieldSource("landrSingleSpecies", "simple"), NA_character_)
  expect_identical(manifestCurves("landrMixFromBareGround", "landrMixHeadstart", "ws3"),
                   list(existingCurves = "landrMixFromBareGround", regenCurves = "landrMixHeadstart"))
  expect_identical(manifestCurves("landrSingleSpecies", NA_character_, "ws3"),
                   list(existingCurves = "landrSingleSpecies", regenCurves = NA_character_))
  expect_identical(manifestCurves("landrSingleSpecies", NA_character_, "simple"),
                   list(existingCurves = NA_character_, regenCurves = NA_character_))
  expect_identical(manifestVolumeRule("perSpecies", "ws3", "landrMixFromBareGround"), "perSpecies")
  expect_identical(manifestVolumeRule("leadFixed", "ws3", "landrSingleSpecies"), NA_character_)
  expect_identical(manifestVolumeRule("leadFixed", "simple", "landrMixFromBareGround"), NA_character_)
})

test_that("global.R: module list under .existingCurves and .regenCurves", {
  for (fire in c("none", "scfm")) {
    single <- globalModuleList(fire, "ws3")
    mix <- globalModuleList(fire, "ws3", existingCurves = "landrMixFromBareGround")
    yt <- grep("^AllenLarocque/biomass_yieldTablesWS3@", single)
    expect_length(yt, 1)
    expect_true(landrMixPin %in% mix)
    expect_false(any(grepl("biomass_yieldTablesWS3", mix)))
    expect_identical(mix[-yt], single[-yt])  # only the curve module differs, at the same place
    expect_identical(mix[yt], landrMixPin)
    expect_identical(globalModuleList(fire, "ws3", existingCurves = "landrMixFromBareGround",
                                      regenCurves = "landrMixHeadstart"), mix)
    ## Biomass_yieldTables is in every run
    expect_true(any(grepl("^PredictiveEcology/Biomass_yieldTables@", mix)))
    ## .yieldSource still works, and gives the same lists as .existingCurves
    expect_identical(globalModuleList(fire, "ws3", yieldSource = "femic"),
                     globalModuleList(fire, "ws3", existingCurves = "femic"))
    expect_identical(globalModuleList(fire, "ws3", yieldSource = "landr"), single)
    ## landrFromCohorts: the same module as the bare-ground curves, in the same place
    for (r in c("landrMixFromBareGround", "landrMixHeadstart"))
      expect_identical(globalModuleList(fire, "ws3", existingCurves = "landrFromCohorts", regenCurves = r), mix,
                       info = r)
    expect_identical(mix[grep("biomass_ws3Harvest", mix)], ws3HarvestPin)
  }
})

test_that("global.R: yieldCurves_LandR inits after Biomass_yieldTables and harvestConstraints_BC, before standInventory_LandR", {
  lo <- globalLoadOrder("none", "ws3", existingCurves = "landrMixFromBareGround")
  expect_gt(match("yieldCurves_LandR", lo), match("Biomass_yieldTables", lo))
  expect_gt(match("yieldCurves_LandR", lo), match("harvestConstraints_BC", lo))
  expect_gt(match("yieldCurves_LandR", lo), match("Biomass_core", lo))
  expect_lt(match("yieldCurves_LandR", lo), match("standInventory_LandR", lo))
  expect_false("biomass_yieldTablesWS3" %in% lo)
  ## the same order as with FEMIC's curves
  expect_identical(sub("yieldCurves_LandR", "yieldCurves_FEMIC", lo, fixed = TRUE),
                   globalLoadOrder("none", "ws3", existingCurves = "femic"))
})

test_that("global.R: parameters under .existingCurves; Biomass_yieldTables runs to 300 only with a landrMix curve", {
  single <- globalParams("none", "ws3")
  expect_identical(single$Biomass_yieldTables$maxAge, 160L)
  expect_false("yieldCurves_LandR" %in% names(single))
  for (e in c("femic", "rsyc"))
    expect_identical(globalParams("none", "ws3", existingCurves = e)$Biomass_yieldTables$maxAge, 160L)
  mix <- globalParams("none", "ws3", existingCurves = "landrMixFromBareGround")
  expect_identical(mix$Biomass_yieldTables$maxAge, 300L)
  expect_identical(mix$Biomass_yieldTables$moduleNameAndBranch, single$Biomass_yieldTables$moduleNameAndBranch)
  expect_identical(globalParams("none", "ws3", existingCurves = "landrMixFromBareGround",
                                regenCurves = "landrMixHeadstart")$Biomass_yieldTables$maxAge, 300L)
  ## the THLB age stays what it was, whatever the tables' length
  expect_identical(mix$harvestConstraints_BC, single$harvestConstraints_BC)
  expect_identical(mix$yieldCurves_LandR,
                   list(.useCache = FALSE, existingCurves = "landrMixFromBareGround",
                        regenCurves = NA_character_, volumeRule = "leadFixed",
                        volumeConversion = "boudewynSplit"))
  expect_false("biomass_yieldTablesWS3" %in% names(mix))
  common <- setdiff(names(mix), c("yieldCurves_LandR", "Biomass_yieldTables"))
  expect_identical(mix[common], single[common])
  ## settings go through
  p <- globalParams("none", "ws3", existingCurves = "landrMixFromBareGround", regenCurves = "landrMixHeadstart",
                    volumeConversion = "boudewynInverse", volumeRule = "perSpecies")
  expect_identical(p$yieldCurves_LandR,
                   list(.useCache = FALSE, existingCurves = "landrMixFromBareGround",
                        regenCurves = "landrMixHeadstart", volumeRule = "perSpecies",
                        volumeConversion = "boudewynInverse"))
})

test_that("global.R: landrFromCohorts gives yieldCurves_LandR the Biomass_core pin and nCurveGroups; maxAge 300", {
  for (r in c("landrMixFromBareGround", "landrMixHeadstart")) {
    p <- globalParams("none", "ws3", existingCurves = "landrFromCohorts", regenCurves = r)
    expect_identical(p$Biomass_yieldTables$maxAge, 300L, info = r)
    expect_identical(p$yieldCurves_LandR,
                     list(.useCache = FALSE, existingCurves = "landrFromCohorts", regenCurves = r,
                          volumeRule = "leadFixed", volumeConversion = "boudewynSplit",
                          biomassCoreModule = p$Biomass_yieldTables$moduleNameAndBranch,
                          nCurveGroups = 1000L), info = r)
    ## the ws3 plan reads the curve table (and so regenCurveMap), after the inventory
    expect_identical(p$biomass_ws3Harvest$curveSource, "yieldCurves")
    expect_identical(p$biomass_ws3Harvest$planPriority, 2.25)
    expect_identical(p$.globals$ws3PeriodLength, 10L)
  }
  p <- globalParams("none", "ws3", existingCurves = "landrFromCohorts", regenCurves = "landrMixHeadstart",
                    nCurveGroups = 500L, volumeRule = "perSpecies")
  expect_identical(p$yieldCurves_LandR$nCurveGroups, 500L)
  expect_identical(p$yieldCurves_LandR$volumeRule, "perSpecies")
  ## the bare-ground curves do not get the from-cohorts parameters
  expect_false(any(c("nCurveGroups", "biomassCoreModule") %in%
                     names(globalParams("none", "ws3", existingCurves = "landrMixFromBareGround")$yieldCurves_LandR)))
  ## the other modules' parameters are those of the bare-ground curves
  m <- globalParams("none", "ws3", existingCurves = "landrMixFromBareGround", regenCurves = "landrMixHeadstart")
  common <- setdiff(names(m), "yieldCurves_LandR")
  expect_identical(p[common], m[common])
})

test_that("yieldCurves_LandR's init order check passes with global.R's settings", {
  ## checkFromCohortsSchedule() (yieldCurves_LandR 0.2.0): ageClassWidth (10) a multiple of the shared
  ## ws3PeriodLength, equal to biomass_ws3Harvest's, and fromCohorts (1) < inventoryPriority < planPriority
  p <- globalParams("none", "ws3", existingCurves = "landrFromCohorts", regenCurves = "landrMixHeadstart")
  expect_identical(p$.globals$ws3PeriodLength, 10L)           # read by both modules; ageClassWidth is 10 (its default)
  expect_null(p$biomass_ws3Harvest$ws3PeriodLength)
  expect_null(p$standInventory_LandR$inventoryPriority)       # the module's default, 2
  expect_gt(p$biomass_ws3Harvest$planPriority, 2)
  expect_lt(p$biomass_ws3Harvest$planPriority, p$biomass_ws3Harvest$harvestPriority)
})

## The pins that differ from the snapshot's, by design: harvestConstraints_BC (reads the tables only up to
## thlbAge) and biomass_ws3Harvest 0.4.0 (an optional input regenCurveMap; NULL, as at the defaults, is no
## change: its seeded-plan tests give byte-identical plans) and biomass_yieldTablesWS3 0.4.1 (pins
## biomassVolumeConversion 0.1.1, which only adds boudewynKeys(); curves unchanged)
allowedPinChanges <- function(modules)
  sub(oldWs3TablesPin, ws3TablesPin,
      sub(oldWs3HarvestPin, ws3HarvestPin, sub(oldConstraintsPin, newConstraintsPin, modules, fixed = TRUE), fixed = TRUE),
      fixed = TRUE)

test_that("global.R: at the defaults the module lists, init orders and parameters are allen-dev's, bar the harvestConstraints_BC, biomass_ws3Harvest and biomass_yieldTablesWS3 pins", {
  snap <- dget(testthat::test_path("fixtures", "defaultsSnapshot-1c5a103.R"))
  expect_length(snap, 12)
  for (k in names(snap)) {
    key <- strsplit(k, " ")[[1]]
    ## the snapshot was taken with .yieldSource "landr", "femic" or "rsyc"; the new names give the same
    e <- c(landr = "landrSingleSpecies", femic = "femic", rsyc = "rsyc")[[key[3]]]
    expected <- allowedPinChanges(snap[[k]]$modules)
    expect_identical(sum(snap[[k]]$modules == oldConstraintsPin), 1L, info = k)
    expect_identical(sum(snap[[k]]$modules == oldWs3HarvestPin), as.integer(key[2] == "ws3"), info = k)
    expect_identical(sum(snap[[k]]$modules == oldWs3TablesPin), as.integer(key[2] == "ws3" && key[3] == "landr"), info = k)
    expect_identical(globalModuleList(key[1], key[2], existingCurves = e), expected, info = k)
    expect_identical(globalModuleList(key[1], key[2], yieldSource = key[3]), expected, info = k)
    expect_identical(globalLoadOrder(key[1], key[2], existingCurves = e), snap[[k]]$loadOrder, info = k)
    expect_identical(globalParams(key[1], key[2], existingCurves = e), snap[[k]]$params, info = k)
    expect_identical(globalParams(key[1], key[2], yieldSource = key[3]), snap[[k]]$params, info = k)
  }
  ## with no setting at all
  expect_identical(globalModuleList("none", "ws3"), allowedPinChanges(snap[["none ws3 landr"]]$modules))
  expect_identical(globalParams("none", "ws3"), snap[["none ws3 landr"]]$params)
})

test_that("global.R sets .existingCurves, .regenCurves and .volumeRule before setupProject() and records them", {
  lines <- readLines(testthat::test_path("..", "..", "global.R"))
  setup <- grep("SpaDES.project::setupProject\\(", lines)[1]
  for (nm in c(".yieldSource", ".existingCurves", ".regenCurves", ".volumeRule", ".nCurveGroups")) {
    i <- grep(paste0('^if \\(!exists\\("\\', nm, '"\\)\\)'), lines)
    expect_length(i, 1)
    expect_lt(i, setup)
  }
  cs <- grep("^\\.curves <- curveSettings\\(\\.yieldSource, \\.existingCurves, \\.regenCurves\\)", lines)
  expect_length(cs, 1)
  expect_lt(cs, setup)
  expect_length(grep("manifestCurves\\(\\.curves\\$existing, \\.curves\\$regen,", lines), 1)
  expect_length(grep("manifestYieldSource\\(\\.curves\\$existing, out\\$\\.planner\\)", lines), 1)
  expect_length(grep("manifestVolumeRule\\(\\.volumeRule,", lines), 1)
  expect_length(grep("manifestNCurveGroups\\(\\.nCurveGroups,", lines), 1)
  expect_length(grep("checkNCurveGroups\\(\\.nCurveGroups, \\.planner, \\.curves\\$existing\\)", lines), 1)
})

test_that(".nCurveGroups is one positive whole number; the manifest records it with landrFromCohorts only", {
  expect_identical(nCurveGroupsDefault, 1000L)
  expect_true(checkNCurveGroups(1000L))
  expect_true(checkNCurveGroups(250))  # a whole double is fine
  for (bad in list(0L, -5L, NA_integer_, c(10L, 20L), integer(0), NULL, "100", 2.5, TRUE, 3e9))
    expect_error(checkNCurveGroups(bad), ".nCurveGroups must be a single positive whole number", info = deparse(bad))
  expect_identical(manifestNCurveGroups(500, "ws3", "landrFromCohorts"), 500L)
  expect_identical(manifestNCurveGroups(1000L, "ws3", "landrMixFromBareGround"), NA_integer_)
  expect_identical(manifestNCurveGroups(1000L, "ws3", "landrSingleSpecies"), NA_integer_)
  expect_identical(manifestNCurveGroups(1000L, "simple", "landrFromCohorts"), NA_integer_)
  ## a non-default value with other curves would label a run with a setting it did not use
  expect_error(checkNCurveGroups(500L, "ws3", "landrMixFromBareGround"), "applies to .existingCurves \"landrFromCohorts\"")
  expect_error(checkNCurveGroups(500L, "simple", "landrSingleSpecies"), "applies to .existingCurves")
  expect_true(checkNCurveGroups(500L, "ws3", "landrFromCohorts"))
  expect_true(checkNCurveGroups(1000L, "ws3", "femic"))
})
