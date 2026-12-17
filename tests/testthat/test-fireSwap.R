## The fire slot (R/fire.R): fire goes through the project's disturbance framework, and the fire model
## is swapped by changing only the module list and the burn priority. Stand-ins for scfmSpread and
## fireSense_burn (fixtures/fireModules: the real modules' names, `burn` event and priority, and each
## one's rstCurrentBurn convention) run with the pinned disturbanceApply_LandR and regenerate_LandR
## (modules/) and the project's parameters, fireParams(), on a 4 x 4 landscape. No fit and no data
## are needed. Needs the project library (SpaDES.core, LandR, disturbanceTable, terra) and testthat;
## the two framework modules must be checked out in modules/. fireFrameworkParams() is the part of
## fireParams() that both fire models share. Quick:
##   Rscript -e 'testthat::test_file("tests/testthat/test-fireSwap.R")'

source(testthat::test_path("..", "..", "R", "fire.R"))
suppressPackageStartupMessages(library(data.table))

fireModulePath <- function() {
  root <- normalizePath(testthat::test_path("..", ".."))
  fw <- file.path(root, "modules", c("disturbanceApply_LandR", "regenerate_LandR"))
  if (!all(file.exists(file.path(fw, paste0(basename(fw), ".R")))))
    testthat::skip("modules/disturbanceApply_LandR or modules/regenerate_LandR is not checked out")
  ## one module folder holding the stand-ins and the framework modules
  mp <- tempfile("fireModules_")
  dir.create(mp)
  for (m in fw) file.symlink(m, file.path(mp, basename(m)))
  file.copy(list.files(testthat::test_path("fixtures", "fireModules"), full.names = TRUE),
            mp, recursive = TRUE)
  mp
}

## pixelGroup 1 (cells 1-8): aspen 40 y (resprouts), pine 60 y (serotinous); pixelGroup 2 (cells 9-16):
## pine 100 y. Every regeneration draw succeeds (light, establishment and resprouting probabilities 1),
## so the result does not depend on the random numbers.
fireLandscape <- function() {
  rtm <- terra::rast(nrows = 4, ncols = 4, xmin = 0, xmax = 400, ymin = 0, ymax = 400,
                     crs = "EPSG:3005", vals = 1L)
  pgm <- terra::rast(rtm, vals = rep(1:2, each = 8L))
  erm <- terra::rast(rtm, vals = 1L)
  levels(erm) <- data.frame(ID = 1L, ecoregionGroup = "1_01")
  sp <- factor(c("Pinu_con", "Popu_tre"))
  list(
    rasterToMatch = rtm,
    pixelGroupMap = pgm,
    ecoregionMap = erm,
    cohortData = data.table(pixelGroup = c(1L, 1L, 2L), ecoregionGroup = factor("1_01"),
                            speciesCode = factor(c("Popu_tre", "Pinu_con", "Pinu_con"), levels = levels(sp)),
                            age = c(40L, 60L, 100L), B = c(3000L, 5000L, 8000L),
                            mortality = 0L, aNPPAct = 0L),
    species = data.table(speciesCode = sp, postfireregen = c("serotiny", "resprout"),
                         resproutage_min = c(0L, 10L), resproutage_max = c(0L, 150L),
                         resproutprob = c(0, 1), shadetolerance = c(1, 1), sexualmature = c(20L, 10L),
                         longevity = c(250L, 150L)),
    speciesEcoregion = data.table(ecoregionGroup = factor("1_01"), speciesCode = sp,
                                  establishprob = c(1, 1), maxB = c(10000L, 10000L),
                                  maxANPP = c(300L, 300L), year = 0L),
    sufficientLight = data.frame(speciesshadetolerance = 1:5, X0 = 1, X1 = 1, X2 = 1, X3 = 1, X4 = 1, X5 = 1),
    inactivePixelIndex = integer(0),
    treedFirePixelTableSinceLastDisp = data.table(pixelIndex = integer(), pixelGroup = integer(),
                                                  burnTime = numeric())
  )
}

## A simulation of `fire` ("scfm" or "fireSense"): cells 2, 3 and 10 burn in year 1, nothing in
## year 2. The configuration is the project's (fireParams()); the two differ only in the module list
## and the priorities that follow the burn priority.
fireSim <- function(fire, end = 2, apply = TRUE) {
  producer <- fireProducer(fire)
  ## the framework parameters as fireParams() gives them (none with apply = FALSE)
  params <- fireParams(fire, apply = apply)[c("disturbanceApply_LandR", "regenerate_LandR")]
  params <- params[!vapply(params, is.null, logical(1))]
  params$disturbanceApply_LandR$checkMassBalance <- TRUE
  params[[producer]] <- list(burnYears = 1, burnCells = c(2L, 3L, 10L))
  params$.globals <- list(verbose = FALSE)
  out <- tempfile("fireOut_")
  SpaDES.core::simInit(times = list(start = 1, end = end),
                       modules = c(producer, "disturbanceApply_LandR", "regenerate_LandR"),
                       params = params, objects = fireLandscape(),
                       paths = list(modulePath = fireModulePath(), outputPath = out,
                                    inputPath = tempfile(), cachePath = tempfile(),
                                    scratchPath = tempfile()))
}

## the cohorts of each cell, independent of pixel-group numbering
cellCohorts <- function(cohortData, pixelGroupMap) {
  pg <- terra::values(pixelGroupMap, mat = FALSE)
  cd <- cohortData[, c("pixelGroup", "speciesCode", "age", "B")]
  out <- cd[data.table(pixelIndex = seq_along(pg), pixelGroup = pg), on = "pixelGroup",
            allow.cartesian = TRUE]
  out[, speciesCode := as.character(speciesCode)]
  out[, pixelGroup := NULL]
  setorderv(out, c("pixelIndex", "speciesCode", "age"), na.last = TRUE)[]
}

fireFile <- function(sim, prefix, year)
  fread(file.path(SpaDES.core::outputPath(sim), "disturbanceTable", sprintf("%s_%d.csv", prefix, year)))

test_that(".fire = 'none' adds no module, package or parameter", {
  expect_identical(fireModules("none"), character())
  expect_identical(firePackages("none"), character())
  expect_identical(fireParams("none"), list())
  expect_error(checkFire("fire"), ".fire must be one of")
})

test_that("the configurations differ only in the producer and the priorities after its burn", {
  a <- fireParams("scfm")
  expect_identical(a[names(a) != "scfmDataPrep"], fireFrameworkParams("scfm"))
  b <- fireFrameworkParams("fireSense")
  expect_identical(names(a)[names(a) != "scfmDataPrep"], names(b))
  expect_identical(b$disturbanceApply_LandR$fireSource, "fireSense_burn")
  expect_identical(a$regenerate_LandR$postFireTypes, b$regenerate_LandR$postFireTypes)
  expect_identical(a$standInventory_LandR, b$standInventory_LandR)
  expect_identical(a$disturbanceApply_LandR, list(fireApplyPriority = 7.55, fireSource = "scfmSpread"))
  expect_identical(a$regenerate_LandR, list(postFireRegenPriority = 7.6, postFireTypes = "wildfire"))
  expect_identical(a$standInventory_LandR, list(standReplacingTypes = "wildfire"))
  expect_equal(unlist(fireEventPriorities("fireSense")), c(apply = 5.18, regen = 5.23))
  ## fireSense's events come before Biomass_core's growth (6)
  expect_true(fireEventPriorities("fireSense")$regen < 6)
})

test_that("scfm and fireSense stand-ins give the same fire effects through the framework", {
  withr::local_options(LandR.assertions = TRUE)
  res <- fireRows <- list()
  for (fire in c("scfm", "fireSense")) {
    set.seed(1)
    sim <- SpaDES.core::spades(fireSim(fire, end = 1), debug = FALSE)
    done <- SpaDES.core::completed(sim)
    ## burn, then record and remove, then regenerate, at the priorities of R/fire.R
    pr <- c(fireBurnPriority(fire), unlist(fireEventPriorities(fire)))
    got <- c(done[moduleName == fireProducer(fire) & eventType == "burn"]$eventPriority,
             done[eventType == "applyFire"]$eventPriority,
             done[eventType == "postFireRegen"]$eventPriority)
    expect_equal(got, unname(pr))
    res[[fire]] <- cellCohorts(sim$cohortData, sim$pixelGroupMap)
    f <- fireFile(sim, "appliedFire", 1)
    expect_true(all(f$source == fireProducer(fire)))
    fireRows[[fire]] <- f[, -"source"]
    ## fire mass balance: what the rows record is what left the pixels
    mb <- fireFile(sim, "massBalanceFire", 1)
    expect_equal(mb$relDiff, 0)
    expect_equal(mb$removedB_total, 2 * (3000 + 5000) + 8000)
    ## LandR's table of burned pixels
    expect_identical(sort(sim$treedFirePixelTableSinceLastDisp$pixelIndex), c(2L, 3L, 10L))
  }
  expect_identical(res$scfm, res$fireSense)
  expect_identical(fireRows$scfm, fireRows$fireSense)

  cc <- res$scfm
  burned <- c(2L, 3L, 10L)
  ## one row per burned cohort, severity 1, the cohort's biomass
  expect_identical(fireRows$scfm$pixelIndex, c(2L, 2L, 3L, 3L, 10L))
  expect_true(all(fireRows$scfm$severity == 1 & fireRows$scfm$type == "wildfire"))
  ## the burned cohorts are gone; pine regenerated by serotiny everywhere, aspen resprouted where it grew
  expect_false(any(cc[pixelIndex %in% burned]$age %in% c(40L, 60L, 100L)))
  expect_identical(cc[pixelIndex %in% burned, paste(pixelIndex, speciesCode)],
                   c("2 Pinu_con", "2 Popu_tre", "3 Pinu_con", "3 Popu_tre", "10 Pinu_con"))
  ## unburned cells are unchanged
  before <- fireLandscape()
  expect_identical(cc[!pixelIndex %in% burned],
                   cellCohorts(before$cohortData, before$pixelGroupMap)[!pixelIndex %in% burned])
})

test_that("a year without fire (fireSense: an all-NA map) changes nothing", {
  withr::local_options(LandR.assertions = TRUE)
  for (fire in c("scfm", "fireSense")) {
    set.seed(1)
    sim <- SpaDES.core::spades(fireSim(fire, end = 1), debug = FALSE)
    year1 <- cellCohorts(sim$cohortData, sim$pixelGroupMap)
    SpaDES.core::end(sim) <- 2
    sim <- SpaDES.core::spades(sim, debug = FALSE)
    burn2 <- terra::values(sim$rstCurrentBurn, mat = FALSE)
    if (fire == "fireSense") expect_true(all(is.na(burn2))) else expect_true(all(burn2 %in% 0))
    expect_identical(nrow(fireFile(sim, "appliedFire", 2)), 0L)
    expect_identical(cellCohorts(sim$cohortData, sim$pixelGroupMap), year1)
  }
})

test_that("the scfm pin matches the modules/scfm gitlink", {
  root <- normalizePath(testthat::test_path("..", ".."))
  skip_if_not(file.exists(file.path(root, ".git")), "not a git checkout")
  gitlink <- system2("git", c("-C", shQuote(root), "ls-files", "-s", "modules/scfm"), stdout = TRUE)
  expect_match(paste(gitlink, collapse = ""), scfmCommit, fixed = TRUE)
  expect_true(all(grepl(paste0("@", scfmCommit, "/modules/"), fireModules("scfm"))))
})

test_that("the climateYear pin matches the modules/climateYear gitlink and the .gitmodules URL", {
  root <- normalizePath(testthat::test_path("..", ".."))
  skip_if_not(file.exists(file.path(root, ".git")), "not a git checkout")
  gitlink <- system2("git", c("-C", shQuote(root), "ls-files", "-s", "modules/climateYear"), stdout = TRUE)
  expect_match(paste(gitlink, collapse = ""), climateModuleCommits[["climateYear"]], fixed = TRUE)
  url <- system2("git", c("config", "-f", shQuote(file.path(root, ".gitmodules")),
                          "submodule.modules/climateYear.url"), stdout = TRUE)
  expect_identical(url, paste0("https://github.com/", fireModuleAccounts[["climateYear"]], "/climateYear"))
})

test_that("only fireSense changes the vegetation and LandR pins, and it needs its own library", {
  for (fire in c("none", "scfm")) {
    expect_identical(vegetationModule("Biomass_core", "ea4d586466a9cd92b9904cf9ca7e477885b5ce26", fire),
                     "PredictiveEcology/Biomass_core@ea4d586466a9cd92b9904cf9ca7e477885b5ce26")
    expect_identical(vegetationModule("Biomass_borealDataPrep", "b8e4540016f81d05c9d3abfefedeeb988d257de6", fire),
                     "PredictiveEcology/Biomass_borealDataPrep@b8e4540016f81d05c9d3abfefedeeb988d257de6")
    expect_identical(landrPackage(fire), "PredictiveEcology/LandR@af782cb9c13be7918c8d2822cef318ffd201d660 (>= 1.2.0.9064)")
    expect_silent(checkFireLibrary(fire, userDataDir = ""))
  }
  expect_identical(vegetationModule("Biomass_core", "ea4d586", "fireSense"),
                   paste0("PredictiveEcology/Biomass_core@", fireSenseVegetationCommits[["Biomass_core"]]))
  expect_match(landrPackage("fireSense"), fireSenseLandRCommit, fixed = TRUE)
  ## reproducible is pinned once, in global.R, for every setting (no fire-specific version)
  for (fire in c("none", "scfm", "fireSense")) expect_false(any(grepl("reproducible", firePackages(fire))))
  expect_false(exists("fireSenseReproduciblePackage"))
  ## ... and global.R names it exactly once, by a full commit
  g <- readLines(testthat::test_path("..", "..", "global.R"))
  pins <- regmatches(g, regexpr("PredictiveEcology/reproducible@[^\"]*", g))
  expect_length(pins, 1L)
  expect_match(pins, "^PredictiveEcology/reproducible@[0-9a-f]{40} \\(>= [0-9.]+\\)$")
  ## fireSenseUtils' pin has a floor no module's floor exceeds, else a fresh library gets the development head
  floorOf <- function(x) package_version(sub(".*\\(>= ([0-9.]+)\\).*", "\\1", x))
  mods <- list.files(testthat::test_path("..", "..", "modules"), "^(fireSense_.*|canClimateData)[.]R$", recursive = TRUE, full.names = TRUE)
  floors <- unlist(lapply(mods, function(f) regmatches(x <- readLines(f), regexpr("fireSenseUtils@development \\(>= [0-9.]+\\)", x))))
  for (f in floors) expect_true(floorOf(fireSenseUtilsPackage) >= floorOf(f), info = f)
  expect_error(checkFireLibrary("fireSense", userDataDir = ""), "its own package library")
  expect_silent(checkFireLibrary("fireSense", userDataDir = "/tmp/x"))
  ## fireSense's modules are pinned by commit
  expect_true(all(grepl("@[0-9a-f]{40}$", fireModules("fireSense"))))
  p <- fireParams("fireSense")
  expect_identical(p$fireSense_spreadFit$doFit, FALSE)
  expect_identical(p$fireSense_ignitionFit$doFit, FALSE)
})

test_that(".climate: 'projected' adds nothing; 'historical' samples observed fit years, seeded by .seed", {
  ## the default leaves every fire configuration as before
  for (f in c("none", "scfm", "fireSense"))
    expect_identical(fireParams(f, climate = "projected", seed = 7L), fireParams(f), info = f)
  expect_null(fireParams("fireSense")$climateYear)
  h <- fireParams("fireSense", climate = "historical", seed = 3L)
  expect_identical(h[names(h) != "climateYear"], fireParams("fireSense"))
  expect_identical(h$climateYear, list(samplingRange = 1986:2024, yearSeed = 3L))
  expect_identical(historicalClimateYears, 1986:2024)
  expect_error(checkClimate("hindcast", "fireSense"), ".climate must be one of")
  expect_error(checkClimate(NA_character_, "fireSense"), ".climate must be one of")
  expect_error(checkClimate("historical", "scfm"), "applies to .fire = \"fireSense\" only", fixed = TRUE)
  expect_error(fireParams("none", climate = "historical"), "applies to .fire = \"fireSense\" only", fixed = TRUE)
  expect_identical(checkClimate("projected", "scfm"), "projected")
})

test_that(".climate 'projected-endOfCentury': own projected years, then seeded draws from 2071-2100", {
  e <- fireParams("fireSense", climate = "projected-endOfCentury", seed = 2L)
  expect_identical(e[names(e) != "climateYear"], fireParams("fireSense"))
  expect_identical(e$climateYear, list(samplingRange = 2071:2100, yearSeed = 2L, keepAvailableYears = TRUE))
  expect_identical(checkClimate("projected-endOfCentury", "fireSense"), "projected-endOfCentury")
  expect_error(checkClimate("projected-endOfCentury", "scfm"), "applies to .fire = \"fireSense\" only", fixed = TRUE)
})

test_that(".fireApply: TRUE adds nothing; FALSE drops the framework fire events, keeps the fire model", {
  for (f in c("none", "scfm", "fireSense"))
    expect_identical(fireParams(f, apply = TRUE), fireParams(f), info = f)
  for (f in c("scfm", "fireSense")) {
    on <- fireParams(f); off <- fireParams(f, apply = FALSE)
    framework <- names(fireFrameworkParams(f))
    expect_false(any(framework %in% names(off)), info = f)
    expect_identical(off, on[setdiff(names(on), framework)], info = f)
  }
  expect_identical(fireParams("fireSense", climate = "historical", seed = 3L, apply = FALSE)$climateYear,
                   fireParams("fireSense", climate = "historical", seed = 3L)$climateYear)
  expect_error(checkFireApply(FALSE, "none"), "not \"none\"", fixed = TRUE)
  expect_error(checkFireApply(NA, "scfm"), "TRUE or FALSE", fixed = TRUE)
  expect_error(checkFireApply("no", "scfm"), "TRUE or FALSE", fixed = TRUE)
  expect_identical(checkFireApply(TRUE, "none"), TRUE)
  ## global.R passes .fireApply on to fireParams()
  for (f in c("scfm", "fireSense")) {
    on <- globalParams(f, "simple"); off <- globalParams(f, "simple", fireApply = FALSE)
    expect_identical(on$disturbanceApply_LandR$fireApplyPriority, fireEventPriorities(f)$apply, info = f)
    expect_null(off$disturbanceApply_LandR$fireApplyPriority)
    expect_null(off$regenerate_LandR$postFireRegenPriority)
    expect_null(off$standInventory_LandR$standReplacingTypes)
  }
  ## ... and records it in the run manifest
  g <- paste(readLines(testthat::test_path("..", "..", "global.R")), collapse = "\n")
  expect_match(g, "apply = .fireApply", fixed = TRUE)
  expect_match(g, "\".fireApply\", \".rep\"", fixed = TRUE)
})

test_that(".fireApply = FALSE: the fire burns but the forest is untouched", {
  for (fire in c("scfm", "fireSense")) {
    set.seed(1)
    sim <- SpaDES.core::spades(fireSim(fire, end = 1, apply = FALSE), debug = FALSE)
    done <- SpaDES.core::completed(sim)
    expect_true(any(done$moduleName == fireProducer(fire) & done$eventType == "burn"), info = fire)
    expect_false(any(done$eventType %in% c("applyFire", "postFireRegen")), info = fire)
    expect_true(sum(terra::values(sim$rstCurrentBurn, mat = FALSE) > 0, na.rm = TRUE) > 0, info = fire)
    expect_false(file.exists(file.path(SpaDES.core::outputPath(sim), "disturbanceTable", "appliedFire_1.csv")))
    before <- fireLandscape()
    expect_identical(cellCohorts(sim$cohortData, sim$pixelGroupMap),
                     cellCohorts(before$cohortData, before$pixelGroupMap), info = fire)
  }
})

test_that(".fireMultiplier: 1 adds nothing; another value sets scfmDataPrep's fireMultiplier (scfm only)", {
  for (f in c("none", "scfm", "fireSense"))
    expect_identical(fireParams(f, fireMultiplier = 1), fireParams(f), info = f)
  expect_null(fireParams("scfm")$scfmDataPrep$fireMultiplier)
  a <- fireParams("scfm", fireMultiplier = 1.5)
  expect_identical(a$scfmDataPrep, list(targetN = 2000, fireMultiplier = 1.5))
  expect_identical(a[names(a) != "scfmDataPrep"], fireParams("scfm")[names(a) != "scfmDataPrep"])
  expect_error(checkFireMultiplier(1.5, "fireSense"), 'applies to .fire = "scfm" only', fixed = TRUE)
  expect_error(checkFireMultiplier(1.5, "none"), 'applies to .fire = "scfm" only', fixed = TRUE)
  expect_error(checkFireMultiplier(-1, "scfm"), "one finite number >= 0", fixed = TRUE)
  expect_error(checkFireMultiplier(Inf, "scfm"), "one finite number >= 0", fixed = TRUE)
  expect_error(checkFireMultiplier("1.5", "scfm"), "one finite number >= 0", fixed = TRUE)
  expect_identical(checkFireMultiplier(1, "fireSense"), 1)
})

test_that(".fireSenseIgnitionClimate: empty supplies nothing; names are added to fireSense's ignition list", {
  def <- list(ignition = c("CMD", "cumMDC", "CMD_sm", "CMD_sp"), spread = "auto")
  expect_null(fireSenseClimateVariablesForFire(character(0), default = def))
  expect_null(fireSenseClimateVariablesForFire(NULL, default = def))
  expect_identical(fireSenseClimateVariablesForFire("Tmax_sm", default = def),
                   list(ignition = c("CMD", "cumMDC", "CMD_sm", "CMD_sp", "Tmax_sm"), spread = "auto"))
  ## a name already in the list is not repeated
  expect_identical(fireSenseClimateVariablesForFire(c("CMD", "Tmax_sm"), default = def)$ignition,
                   c("CMD", "cumMDC", "CMD_sm", "CMD_sp", "Tmax_sm"))
  expect_error(checkFireSenseIgnitionClimate(1), "must be climate variable names")
  expect_error(checkFireSenseIgnitionClimate(""), "must be climate variable names")
  expect_error(checkFireSenseIgnitionClimate("Tmax_sm", "scfm"), 'applies to .fire = "fireSense" only', fixed = TRUE)
  expect_silent(checkFireSenseIgnitionClimate(character(0), "scfm"))
  ## one manifest value whatever the length
  expect_identical(ignitionClimateManifestValue(character(0)), "")
  expect_identical(ignitionClimateManifestValue(NULL), "")
  expect_identical(ignitionClimateManifestValue("Tmax_sm"), "Tmax_sm")
  expect_identical(ignitionClimateManifestValue(c("Tmax_sm", "PPT_sm")), "Tmax_sm, PPT_sm")
})

test_that(".fireSenseFits: 'latest' is as before; a set's name gives its two files, which must exist", {
  expect_identical(fireParams("fireSense")$.globals, list(spreadFitFilename = "latest", ignitionFitFilename = "latest"))
  expect_identical(fireParams("fireSense", fits = "latest"), fireParams("fireSense"))
  n <- fireParams("fireSense", fits = "Baseline_20261210")
  files <- list(spreadFitFilename = "fireSenseParams_1986-2025_linearFuel_esc50_20260925_Baseline_20261210.rds",
                ignitionFitFilename = "fireSenseIgnitionParams_1986-2025_xgboostPoisson_20261013_Baseline_20261210.rds")
  expect_identical(n$.globals, files)
  expect_identical(n[names(n) != ".globals"], fireParams("fireSense")[names(n) != ".globals"])
  for (bad in list(NA_character_, "", 1, c("a", "b"), "x.rds", "a/b"))
    expect_error(checkFireSenseFits(bad), ".fireSenseFits must be", fixed = TRUE)
  expect_error(checkFireSenseFits("Baseline_20261210", "scfm"), 'applies to .fire = "fireSense" only', fixed = TRUE)
  expect_silent(checkFireSenseFits("latest", "scfm"))

  ## every file is read, from its own folder, and must have rows
  folders <- c(spreadFitFilename = "S", ignitionFitFilename = "I")
  rows <- list(data.frame(polygonID = "1"), data.frame(polygonID = "1")); names(rows) <- paste(c("S", "I"), unlist(files))
  check <- function(fits, ledgers) checkFireSenseFitFiles(fits, "in", folders = folders,
                                                          readLedger = function(file, folder) ledgers[[paste(folder, file)]])
  expect_silent(check("latest", list()))
  expect_silent(check("Baseline_20261210", rows))
  expect_error(check("Baselin", rows), "no fits could be read from fireSenseParams_")
  expect_error(check("Baseline_20261210", rows[1]), "no fits could be read from fireSenseIgnitionParams_")
  rows[[1]] <- rows[[1]][0, , drop = FALSE]  # a file with no rows
  expect_error(check("Baseline_20261210", rows), "no fits could be read from fireSenseParams_")
  ## before anything of an earlier run is deleted
  g <- readLines(testthat::test_path("..", "..", "global.R"))
  expect_lt(grep("checkFireSenseFitFiles(", g, fixed = TRUE), grep("prepareRunFolder(out$paths", g, fixed = TRUE))
})

test_that("the run manifest takes every .fireSenseIgnitionClimate value", {
  source(testthat::test_path("..", "..", "R", "checks.R"), local = TRUE)
  for (v in list(character(0), "Tmax_sm", c("Tmax_sm", "PPT_sm"))) {
    d <- tempfile("manifest_")
    expect_silent(writeManifestFields(d, list(status = "running", startYear = "2025", endYear = "2027", fireSenseIgnitionClimate = ignitionClimateManifestValue(v))))
    expect_identical(readRunManifest(d)$fireSenseIgnitionClimate, ignitionClimateManifestValue(v))
  }
})

test_that("global.R's module lists: none and scfm as before; fireSense data prep before Biomass_borealDataPrep", {
  ## fixtures/moduleLists-none-scfm.txt: the lists before fireSense's data prep moved
  fx <- readLines(testthat::test_path("fixtures", "moduleLists-none-scfm.txt"))
  heads <- grep("^## ", fx)
  for (i in seq_along(heads)) {
    key <- strsplit(sub("^## ", "", fx[heads[i]]), " ")[[1]]
    last <- if (i < length(heads)) heads[i + 1] - 1 else length(fx)
    expect_identical(globalModuleList(key[1], key[2]), fx[(heads[i] + 1):last], info = fx[heads[i]])
  }
  for (planner in c("simple", "ws3")) {
    m <- globalModuleList("fireSense", planner)
    nm <- sub("^[^/]+/([^@]+)@.*$", "\\1", m)
    expect_true(all(match(fireSenseDataPrepModules, nm) < match("Biomass_borealDataPrep", nm)))
    expect_true(all(match(fireSenseDataPrepModules, nm) > match("Biomass_speciesData", nm)))
    ## every fireSense module once, pinned by commit, as before
    expect_setequal(nm[grepl("^(fireSense_|canClimateData$|climateYear$)", nm)],
                    c(names(climateModuleCommits), names(fireSenseModuleCommits)))
    expect_false(anyDuplicated(nm) > 0)
    expect_true(all(grepl("@[0-9a-f]{40}$", c(fireDataPrepModules("fireSense"), fireModules("fireSense")))))
  }
  expect_identical(fireDataPrepModules("none"), character())
  expect_identical(fireDataPrepModules("scfm"), character())
  ## climateYear from Allen's fork (keepAvailableYears), the other fire modules from PredictiveEcology
  m <- fireSenseModuleString(c("climateYear", "canClimateData", "fireSense_burn"))
  expect_identical(m[1], paste0("AllenLarocque/climateYear@", climateModuleCommits[["climateYear"]]))
  expect_true(all(startsWith(m[-1], "PredictiveEcology/")))
})

test_that("global.R's init order (loadOrder): none and scfm as before; fireSense data prep inits before Biomass_borealDataPrep", {
  ## fixtures/loadOrders-none-scfm.txt: the orders before fireSense's data prep moved
  fx <- readLines(testthat::test_path("fixtures", "loadOrders-none-scfm.txt"))
  heads <- grep("^## ", fx)
  for (i in seq_along(heads)) {
    key <- strsplit(sub("^## ", "", fx[heads[i]]), " ")[[1]]
    last <- if (i < length(heads)) heads[i + 1] - 1 else length(fx)
    expect_identical(globalLoadOrder(key[1], key[2]), fx[(heads[i] + 1):last], info = fx[heads[i]])
  }
  for (planner in c("simple", "ws3")) {
    lo <- globalLoadOrder("fireSense", planner)
    expect_true(all(match(fireSenseDataPrepModules, lo) < match("Biomass_borealDataPrep", lo)))
    expect_true(all(match(fireSenseDataPrepModules, lo) > match("Biomass_speciesData", lo)))
    expect_identical(match(fireSenseDataPrepModules, lo), sort(match(fireSenseDataPrepModules, lo)))
    expect_true(all(match(c("fireSense_ignitionFit", "fireSense_burn"), lo) > match("regenerate_LandR", lo)))
    expect_false(anyDuplicated(lo) > 0)
  }
})

test_that("fireSense's species table merges the hybrid spruce; other settings get no species table", {
  ## none and scfm: fireSetup() leaves setupProject()'s output as it is (no sppEquiv)
  out0 <- list(.fire = "none", studyArea = "sa", paths = list(inputPath = "in"))
  for (fire in c("none", "scfm")) {
    out0$.fire <- fire
    expect_identical(fireSetup(out0), out0)
  }
  ## fireSense: speciesInStudyArea()'s table, asked to merge into Engelmann spruce
  seen <- NULL
  fake <- function(studyArea, dPath, mergeHybridSpruce) {
    seen <<- list(studyArea = studyArea, dPath = dPath, merge = mergeHybridSpruce)
    list(sppEquiv = data.table(LandR = c("Pice_eng", "Pice_eng", "Pinu_con"),
                               SCANFI = c("PICE_ENG", "PICE_ENG_GLA", "PINU_CON_LAT")))
  }
  se <- fireSenseSppEquiv("sa", "in", speciesInStudyArea = fake)
  expect_identical(seen, list(studyArea = "sa", dPath = "in", merge = "engelmann"))
  expect_false("Pice_eng_gla" %in% se$LandR)
  expect_identical(se$LandR[se$SCANFI == "PICE_ENG_GLA"], "Pice_eng")
  unmerged <- function(...) list(sppEquiv = data.table(LandR = c("Pice_eng", "Pice_eng_gla")))
  expect_error(fireSenseSppEquiv("sa", "in", speciesInStudyArea = unmerged), "Pice_eng_gla")
  expect_error(fireSenseSppEquiv("sa", "in", speciesInStudyArea = function(...) list()), "no sppEquiv")
})

test_that("checkClimateYearCheckout(): fireSense stops unless climateYear is at its pin", {
  skip_if(!nzchar(Sys.which("git")), "git not available")
  root <- withr::local_tempdir()
  dir.create(file.path(root, "a"))
  repo <- file.path(root, "b", "climateYear")
  dir.create(repo, recursive = TRUE)
  git <- function(...) system2("git", c("-C", shQuote(repo), ...), stdout = TRUE, stderr = TRUE)
  git("init", "-q")
  git("-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "--allow-empty", "-m", "x")
  head <- git("rev-parse", "HEAD")
  paths <- file.path(root, c("a", "b"))
  ## other fire settings: no check
  expect_identical(checkClimateYearCheckout("none", paths, pin = "0"), NA_character_)
  expect_identical(checkClimateYearCheckout("scfm", character(), pin = "0"), NA_character_)
  ## found in the second module folder, at its pin
  expect_identical(checkClimateYearCheckout("fireSense", paths, pin = head), head)
  ## another commit, or no checkout: stops with the remedy
  expect_error(checkClimateYearCheckout("fireSense", paths, pin = strrep("0", 40)),
               "git submodule sync -- modules/climateYear")
  expect_error(checkClimateYearCheckout("fireSense", file.path(root, "a"), pin = head), "unknown commit")
  ## the default pin is the fork's
  expect_identical(formals(checkClimateYearCheckout)$pin, quote(climateModuleCommits[["climateYear"]]))
})
