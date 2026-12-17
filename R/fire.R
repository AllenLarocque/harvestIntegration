## The fire slot, set by `.fire` in global.R. Fire goes through the project's disturbance framework
## only (docs/fire.md):
##   fire module, burn event          -> rstCurrentBurn (> 0 = burned this year)
##   disturbanceApply_LandR applyFire -> applied wildfire rows (disturbanceTable::recordBurn()) and
##                                       the burned cohorts removed (applyDisturbanceEvents())
##   regenerate_LandR postFireRegen   -> LandR's serotiny and resprouting on those pixels
##   standInventory_LandR             -> years since disturbance reset by the wildfire rows
## all in the fire year. The fire module is interchangeable: each writes rstCurrentBurn in an event
## named `burn`; only the module list and that event's priority (fireBurnPriority()) differ.
## Sourced from the project folder by global.R and the tests.

## scfm, pinned by commit: the fork's release v2.1.0.9001, and the scfmutils release its modules ask
## for, v2.0.9.9012 (its fireMultiplier argument). The scfm modules' reqdPkgs name the same scfmutils
## commit; keep the two equal.
scfmCommit <- "d0fb5e84c14d65d4846dc56b6b2d7bf7859e8953"  # AllenLarocque/scfm tag v2.1.0.9001
scfmutilsPackage <- "AllenLarocque/scfmutils@2ba92c482e4e4e4742c31d47583505414d33ea8c (>= 2.0.9.9012)"  # tag v2.0.9.9012

## fireSense, predict only: the fireSense child modules pinned by commit (PredictiveEcology
## development heads of 2026-12-16, as FireSenseTesting runs them; the "Baseline" fits of 2026-12-10 need
## them, see fireSenseFitFiles()). The fit modules are included because they read the
## ledger's fits when doFit = FALSE (they fit nothing); fireSense_ignitionPredict and fireSense_burn take
## their outputs. Climate from canClimateData and climateYear, on climateData 3 (ClimateNA v7.70, 1
## arcmin). docs/fire.md.
fireSenseModuleCommits <- c(
  fireSense_ELFs            = "6917c4cc5fc95dad1a3df74ecc07347c4ac7ba21",
  fireSense_dataPrepFit     = "512199c1dd2fb6b4facc5eab0eaee01c61675ac6",
  fireSense_ignitionFit     = "95afcd57102213bf4d22fd10d0c23acedf550253",
  fireSense_spreadFit       = "c8a33c0c04b2b3758cef60d6a198049d6c7cf0e5",
  fireSense_dataPrepPredict = "a8adec193923496fe90fc27c04c27492a8ec3fc6",
  fireSense_ignitionPredict = "dbc29a6375e29cbb962d4743b640b77157793a79",
  fireSense_spreadPredict   = "d4bc669fa527a654d7c9cfad942e49eb50d98320",
  fireSense_burn            = "44d11d9bf4196bdd888f5d8260d9defa52764e19")
## climateYear comes from Allen's fork (its allen-dev), which adds `keepAvailableYears`, which
## "projected-endOfCentury" needs; without it the module behaves as PredictiveEcology's.
climateModuleCommits <- c(
  canClimateData = "71a50a1fc790fbb16ac71a4fe2ddf1584706a3e7",
  climateYear    = "9f6e6b6799e095bc5c77545321ff42d9f78919b9")
## The GitHub account each fire module comes from, when it is not PredictiveEcology
fireModuleAccounts <- c(climateYear = "AllenLarocque")
## Pins carry their own version as the floor: below the modules' floors a fresh library can get the
## development head instead of the pin
fireSenseUtilsPackage <- "PredictiveEcology/fireSenseUtils@03f8c342a7eaeb9f5a681193bc0620adc546fc10 (>= 0.2.3.9206)"
climateDataPackage <- "PredictiveEcology/climateData@63f771670e1b7d8d5625ab9ff44bc4bc85e21e2d (>= 3.0.0.9000)"

## fireSense runs on the modsForFireSense branches of Biomass_borealDataPrep and Biomass_core (as the
## fireSense team runs it; fireSense_dataPrepFit's nested vegetation builds fail with the development
## pins). Pinned at those branches' heads of 2026-12-16. Only for .fire = "fireSense": the other
## settings keep the project's pins, so their results are unchanged.
fireSenseVegetationCommits <- c(
  Biomass_borealDataPrep = "b21a4653aa2ae9ac9202ef56f885e5f70504f9e3",
  Biomass_core           = "8280baf524a0d2716865877c3438229cade87e28")

## The pinned module string of a vegetation module: `defaultCommit` (the project's pin), or for fireSense
## its fireSenseVegetationCommits entry
vegetationModule <- function(module, defaultCommit, fire) {
  sha <- if (identical(fire, "fireSense") && module %in% names(fireSenseVegetationCommits))
    fireSenseVegetationCommits[[module]] else defaultCommit
  paste0("PredictiveEcology/", module, "@", sha)
}

## LandR, pinned by commit: a development commit (1.2.0.9066, 2026-11-27); for fireSense the head of its
## modsForFireSense branch of 2026-12-16 (1.2.0.9074), which its Biomass_borealDataPrep needs
landrCommit <- "af782cb9c13be7918c8d2822cef318ffd201d660"
fireSenseLandRCommit <- "93bcbc0cda066956f962cadac897320a89a0d1dd"
landrPackage <- function(fire) {
  if (identical(fire, "fireSense")) paste0("PredictiveEcology/LandR@", fireSenseLandRCommit, " (>= 1.2.0.9074)")
  else paste0("PredictiveEcology/LandR@", landrCommit, " (>= 1.2.0.9064)")
}

## The `.fire` values global.R accepts
fireOptions <- c("none", "scfm", "fireSense")

## fireSense runs install other package versions (LandR from modsForFireSense, fireSenseUtils, ...):
## they must use their own package library, so the project library, and the results of the other
## settings, stay as they are. The library is set by R_USER_DATA_DIR (launcherProjectLibrary()).
checkFireLibrary <- function(fire, userDataDir = Sys.getenv("R_USER_DATA_DIR")) {
  if (identical(fire, "fireSense") && !nzchar(userDataDir))
    stop('.fire = "fireSense" needs its own package library: start R with R_USER_DATA_DIR set to ',
         'another folder (e.g. R_USER_DATA_DIR=~/.local/share/R/fireSense Rscript global.R); ',
         'see docs/fire.md', call. = FALSE)
  invisible(fire)
}

checkFire <- function(fire) {
  if (length(fire) != 1L || is.na(fire) || !fire %in% fireOptions)
    stop(".fire must be one of ", paste0('"', fireOptions, '"', collapse = ", "), ", got ",
         deparse(fire), call. = FALSE)
  fire
}

## The module that writes `rstCurrentBurn` in its `burn` event, for each fire model
fireProducer <- function(fire) {
  switch(fire,
         scfm = "scfmSpread",
         fireSense = "fireSense_burn",
         stop("no fire producer for .fire = ", deparse(fire), call. = FALSE))
}

## The priority of the producer's burn event: scfm burns after Biomass_core's growth (6) and ageing
## (7); fireSense before growth
fireBurnPriority <- function(fire) {
  switch(fire,
         scfm = 7.5,
         fireSense = 5.13,
         stop("no burn priority for .fire = ", deparse(fire), call. = FALSE))
}

## The priorities of the two framework events that follow the burn in the same year: record and
## remove (disturbanceApply_LandR applyFire), then regenerate (regenerate_LandR postFireRegen).
## Both come before any later event of the year that reads cohorts, and, for fireSense, before growth.
fireEventPriorities <- function(fire) {
  b <- fireBurnPriority(fire)
  list(apply = b + 0.05, regen = b + 0.1)
}

## fireSense's data-preparation modules, which global.R lists, and inits (its initOrder, simInit's
## loadOrder), ahead of Biomass_borealDataPrep:
## fireSense_dataPrepFit's init (and its dataPrepBuild, at priority 0) must run before the other
## modules' inits, as its code says. It declares `standAgeMap` as an output, so Biomass_borealDataPrep
## does not build one, and sets it only in that init; listed after Biomass_borealDataPrep, its init
## came later and Biomass_borealDataPrep's init found no `standAgeMap`. The climate modules and
## fireSense_ELFs come with it, as its inputs. They follow Biomass_speciesData, whose
## `rasterToMatch_biomassParam` fireSense_dataPrepFit's .inputObjects uses.
fireSenseDataPrepModules <- c("canClimateData", "climateYear", "fireSense_ELFs", "fireSense_dataPrepFit")

fireSenseModuleString <- function(modules) {
  commits <- c(climateModuleCommits, fireSenseModuleCommits)
  accounts <- ifelse(modules %in% names(fireModuleAccounts), fireModuleAccounts[modules], "PredictiveEcology")
  paste0(accounts, "/", modules, "@", commits[modules])
}

## The fire slot's modules listed ahead of Biomass_borealDataPrep in global.R: fireSense's
## data-preparation modules for "fireSense", none otherwise (so the other settings' module lists
## are as before)
fireDataPrepModules <- function(fire) {
  if (identical(checkFire(fire), "fireSense")) fireSenseModuleString(fireSenseDataPrepModules)
  else character()
}

## The modules of the fire slot listed last in global.R, pinned by commit: none for "none"; for
## "scfm", scfm's data preparation (fire regime calibration), ignition, escape and spread (in that
## order: all three yearly events run at priority 7.5, ordered by the module order); for "fireSense",
## its modules other than fireDataPrepModules()
fireModules <- function(fire) {
  switch(checkFire(fire),
         none = character(),
         scfm = paste0("AllenLarocque/scfm@", scfmCommit, "/modules/",
                       c("scfmDataPrep", "scfmIgnition", "scfmEscape", "scfmSpread")),
         fireSense = fireSenseModuleString(setdiff(c(names(climateModuleCommits), names(fireSenseModuleCommits)),
                                                   fireSenseDataPrepModules)))
}

## The packages the fire slot adds to the project library
firePackages <- function(fire) {
  switch(checkFire(fire), none = character(), scfm = scfmutilsPackage,
         fireSense = c(fireSenseUtilsPackage, climateDataPackage, "googledrive"))
}

## The module parameters of the fire slot, to merge into global.R's (utils::modifyList()): the
## framework events at fireEventPriorities(), wildfire rows resetting years since disturbance,
## and the fire model's own settings. "none" adds nothing, so the run is as without the slot.
fireParams <- function(fire, targetN = 2000, climate = "projected", seed = 1L, fireMultiplier = 1,
                       apply = TRUE, fits = "latest") {
  checkClimate(climate, fire)
  checkFireMultiplier(fireMultiplier, fire)
  checkFireApply(apply, fire)
  checkFireSenseFits(fits, fire)
  if (checkFire(fire) == "none") return(list())
  model <- switch(fire,
                  ## fire regime calibration sample size (scfm's default is 4000; 2000 as in the
                  ## WS3-FRESH project)
                  scfm = list(scfmDataPrep = c(list(targetN = targetN),
                                               if (fireMultiplier != 1) list(fireMultiplier = fireMultiplier))),
                  ## predict only: the fit modules read the ledger fits named by `fits` and fit nothing
                  fireSense = list(
                    .globals = as.list(fireSenseFitFiles(fits)),
                    fireSense_dataPrepFit = list(doFit = FALSE),
                    fireSense_ignitionFit = list(doFit = FALSE),
                    fireSense_spreadFit = list(doFit = FALSE)))
  c(if (apply) fireFrameworkParams(fire), model, climateParams(climate, seed))
}

## The stored fits a fireSense run predicts from (`.fireSenseFits` in global.R), as the modules'
## `spreadFitFilename` and `ignitionFitFilename`:
## - "latest" (default): for each zone its newest usable fit, whichever file holds it. One run can mix
##   files (TSA 40 on 2026-12-16: zone 4.3 from the November file, the other zones from Baseline_20261210),
##   and the choice changes when new fits are published.
## - the name of a set fitted on 1986-2025, e.g. "Baseline_20261210": that set's two files only. Every zone
##   that touches the unit must have a fit in both, or fireSense_ELFs stops in its init. The fireSense team still adds zones to a
##   set after it is first published, so the name fixes the set, not the bytes.
fireSenseFitFiles <- function(fits) {
  if (identical(fits, "latest")) return(c(spreadFitFilename = "latest", ignitionFitFilename = "latest"))
  c(spreadFitFilename = paste0("fireSenseParams_1986-2025_linearFuel_esc50_20260925_", fits, ".rds"),
    ignitionFitFilename = paste0("fireSenseIgnitionParams_1986-2025_xgboostPoisson_20261013_", fits, ".rds"))
}

checkFireSenseFits <- function(fits, fire = "fireSense") {
  if (length(fits) != 1L || !is.character(fits) || is.na(fits) || !grepl("^[A-Za-z0-9][A-Za-z0-9_.-]*$", fits) ||
      grepl("[.]rds$", fits))
    stop('.fireSenseFits must be "latest" or the name of one set of fits (e.g. "Baseline_20261210"), got ',
         deparse(fits), call. = FALSE)
  if (fits != "latest" && !identical(fire, "fireSense"))
    stop('.fireSenseFits applies to .fire = "fireSense" only', call. = FALSE)
  invisible(fits)
}

## Reads a named set's two ledger files (into the input folder, so the modules find them there) and stops if
## either has no rows: fireSenseUtils::readFitLedger() would then read the latest fits instead, with only a
## message. Offline, a copy already in the input folder is read. Before the run folder is prepared, so a
## mistyped name does not delete an earlier run's results. `readLedger` returns a ledger file's rows.
checkFireSenseFitFiles <- function(fits, inputPath, readLedger = function(file, folder)
                                     reproducible::CacheGeoRead(reproducible::CacheGeoLedger(
                                       file, remote = folder, destinationPath = inputPath, key = "polygonID"),
                                       area = NULL),
                                   folders = c(spreadFitFilename = fireSenseUtils::spreadFitLedgerFolder(),
                                               ignitionFitFilename = fireSenseUtils::ignitionFitLedgerFolder())) {
  if (identical(fits, "latest")) return(invisible(fits))
  files <- fireSenseFitFiles(fits)
  for (f in names(files))
    if (!NROW(readLedger(files[[f]], folders[[f]])))
      stop('.fireSenseFits = "', fits, '": no fits could be read from ', files[[f]], " (", folders[[f]],
           " or the input folder)", call. = FALSE)
  invisible(fits)
}

## scfm's fire multiplier (`.fireMultiplier` in global.R): scfmDataPrep's `fireMultiplier`, which
## scales the burn rate estimated from the fire history in every fire regime polygon (split between
## ignition, escape and fire size; scfmDataPrep's defaults), as cccandies' fireMultiplier does. The
## default, 1, adds no parameter, so runs are as before. scfm only.
checkFireMultiplier <- function(fireMultiplier, fire) {
  if (length(fireMultiplier) != 1L || !is.numeric(fireMultiplier) || !is.finite(fireMultiplier) || fireMultiplier < 0)
    stop(".fireMultiplier must be one finite number >= 0, got ", deparse(fireMultiplier), call. = FALSE)
  if (fireMultiplier != 1 && !identical(fire, "scfm"))
    stop('.fireMultiplier applies to .fire = "scfm" only (fireSense: see .climate)', call. = FALSE)
  fireMultiplier
}

## Whether burns change the forest (`.fireApply` in global.R). TRUE (default): the framework applies
## each year's burned cells (disturbanceApply_LandR removes their cohorts and writes wildfire rows,
## regenerate_LandR regenerates them, wildfire rows reset years since disturbance), as before.
## FALSE: the fire model runs as with TRUE (same modules, versions, species table, climate and fire
## calculations; its burn maps are still saved) but its burns are not applied, so nothing burns in the
## forest: a run that isolates what a fire model's set-up does to the forest apart from fire itself
## (e.g. fireSense's other vegetation pins and species table, against a "none" run). The fire models
## never change cohorts themselves; only the framework events do. Not for .fire = "none".
checkFireApply <- function(apply, fire) {
  if (length(apply) != 1L || !is.logical(apply) || is.na(apply))
    stop(".fireApply must be TRUE or FALSE, got ", deparse(apply), call. = FALSE)
  if (!apply && identical(fire, "none"))
    stop('.fireApply = FALSE applies to a fire model (.fire "scfm" or "fireSense"), not "none"', call. = FALSE)
  apply
}

## Climate of a fireSense run (`.climate` in global.R):
## - "projected" (default): each simulation year uses its own year of canClimateData's projection
##   (CNRM-ESM2-1, SSP3-7.0 at canClimateData's defaults); no parameter is added, so runs are as before.
## - "historical": each simulation year uses an observed year drawn from the fit years
##   (`historicalClimateYears`), so the fire regime is that of the fitting period, the basis scfm is
##   calibrated on. climateYear draws the years (its `samplingRange`) and takes them from the
##   historical stack; its `yearSeed` (= .seed) fixes the sequence apart from the run's other random
##   numbers, so runs with the same .seed draw the same years. climateYearsUsed.csv in the output
##   folder records each year's climate year and source.
## - "projected-endOfCentury": as "projected" to the projection's end (2100); each later year uses a
##   projected year drawn from its last 30 years (`endOfCenturyClimateYears`, 2071-2100), seeded by
##   .seed (climateYear's `keepAvailableYears`, AllenLarocque/climateYear#3), so runs with the same
##   .seed draw the same years. "projected" instead draws later years at random from every available
##   year, historical ones included, unseeded (climateYear's default).
## canClimateData's own `projectedType = "hindcast"` is not used: here fireSense_dataPrepFit supplies
## `climateVariables`, and hindcast then resamples the projected stack (future years), not observed ones.
climateOptions <- c("projected", "historical", "projected-endOfCentury")
## the fit years: fireSenseUtils::defaultFireYears() of the pinned fireSenseUtils (1986-2025)
## without 2025: climateYear gives a simulation year inside `samplingRange` its own observed year, so with
## 2025 in it every replicate's first year would have the same climate
historicalClimateYears <- 1986:2024
## the projection's last 30 years, drawn from after its end in "projected-endOfCentury"
endOfCenturyClimateYears <- 2071:2100

checkClimate <- function(climate, fire) {
  if (length(climate) != 1L || is.na(climate) || !climate %in% climateOptions)
    stop(".climate must be one of ", paste0('"', climateOptions, '"', collapse = ", "), ", got ",
         deparse(climate), call. = FALSE)
  if (climate != "projected" && !identical(fire, "fireSense"))
    stop('.climate = "', climate, '" applies to .fire = "fireSense" only (scfm and "none" use no climate)',
         call. = FALSE)
  climate
}

## fireSense: stops unless the climateYear folder setupProject() has checked out (in one of the
## `modulePath` folders) is at its pin. A checkout made when climateYear came from PredictiveEcology
## can stay at the old commit (setupProject() does not move a submodule to a commit its remote lacks),
## and that commit ignores `keepAvailableYears`, so "projected-endOfCentury" would draw 2025-2070 too.
checkClimateYearCheckout <- function(fire, modulePath, pin = climateModuleCommits[["climateYear"]]) {
  if (!identical(fire, "fireSense")) return(invisible(NA_character_))
  dirs <- file.path(modulePath, "climateYear")
  dir <- dirs[dir.exists(dirs)][1]
  head <- if (is.na(dir)) NA_character_ else
    suppressWarnings(tryCatch(system2("git", c("-C", shQuote(dir), "rev-parse", "HEAD"), stdout = TRUE,
                                      stderr = FALSE)[1], error = function(e) NA_character_))
  if (!identical(head, pin))
    stop("modules/climateYear is at ", if (is.na(head) || !length(head)) "an unknown commit" else head,
         ", not its pin ", pin, " (AllenLarocque/climateYear). In the project folder run:\n",
         "  git submodule sync -- modules/climateYear\n",
         "  git submodule update --init -- modules/climateYear\n",
         "then start the run again (docs/fire.md)", call. = FALSE)
  invisible(head)
}

## climateYear's parameters for `climate` (none for "projected")
climateParams <- function(climate, seed = 1L) {
  if (climate == "projected") return(list())
  if (climate == "projected-endOfCentury")
    return(list(climateYear = list(samplingRange = endOfCenturyClimateYears, yearSeed = as.integer(seed),
                                   keepAvailableYears = TRUE)))
  list(climateYear = list(samplingRange = historicalClimateYears, yearSeed = as.integer(seed)))
}

## The framework part of fireParams(), for either fire model ("scfm" or "fireSense", whether or not
## it is an option of `.fire` yet): the same for both apart from the priorities and fireSource
fireFrameworkParams <- function(fire) {
  pr <- fireEventPriorities(fire)
  list(
    disturbanceApply_LandR = list(fireApplyPriority = pr$apply, fireSource = fireProducer(fire)),
    regenerate_LandR = list(postFireRegenPriority = pr$regen, postFireTypes = "wildfire"),
    ## the fire event runs after the year's growth (scfm), when a stand can hold less biomass
    ## than at the inventory: wildfire rows reset years since disturbance by their severity
    standInventory_LandR = list(standReplacingTypes = "wildfire"))
}

## Before simInit, on setupProject()'s output `out` (returns it): for fireSense,
## - its fit ledgers on Google Drive are public: no sign-in, googledrive's public API key
##   (drive_deauth()); no token is created or read;
## - fireSense_ELFs needs `studyArea_fireSense` (area of interest plus a buffer, within `studyArea`).
##   The study area here is the management unit itself, so it is passed unbuffered: fires that would
##   spread in from outside the unit are not simulated;
## - LandR assertions are turned off (below).
fireSetup <- function(out) {
  if (identical(out$.fire, "fireSense")) {
    googledrive::drive_deauth()
    ## LandR assertions off, as the fireSense team runs fireSense: with them on,
    ## fireSense_dataPrepFit's nested vegetation build stops in LandR::assert2 (code 235) because
    ## fireSense's land-cover map has codes outside Biomass_borealDataPrep's list, so its class-240
    ## replacement is skipped and ecoregion groups such as "3_240" remain (docs/fire.md)
    options(LandR.assertions = FALSE)
    out$studyArea_fireSense <- terra::vect(out$studyArea)
    ## extra ignition climate variables (`.fireSenseIgnitionClimate`; none: fireSense's default)
    cvff <- fireSenseClimateVariablesForFire(out$.fireSenseIgnitionClimate)
    if (!is.null(cvff)) out$climateVariablesForFire <- cvff
    ## the species of the spread fit (docs/fireSense-integration-issues.md)
    out$sppEquiv <- reproducible::Cache(fireSenseSppEquiv, studyArea = out$studyArea,
                                        destinationPath = out$paths$inputPath,
                                        omitArgs = "destinationPath")
  }
  out
}

## fireSense: climate variables added to the ignition and escape covariates (`.fireSenseIgnitionClimate` in
## global.R). fireSense_dataPrepFit builds the ignition variables from fireSenseUtils'
## defaultClimateVariablesForFire$ignition (CMD, cumMDC, CMD_sm, CMD_sp) plus the variables of the zones'
## spread fits, not of their stored ignition fits. A stored ignition fit made in a run where another
## variable was among them cannot predict, and fireSense_ignitionPredict stops (TSA 40: zone 9.1.1's fit
## uses Tmax_sm; docs/fireSense-integration-issues.md, entry 8). With `extra`, `climateVariablesForFire`
## is supplied as that default with `extra` added to `ignition`, spread unchanged ("auto"). Empty
## (default): NULL, nothing is supplied and fireSense builds its own, as before. Needs fireSenseUtils
## (the fireSense library), so it is called in fireSetup(), after setupProject().
fireSenseClimateVariablesForFire <- function(extra = character(0),
                                             default = fireSenseUtils::defaultClimateVariablesForFire) {
  checkFireSenseIgnitionClimate(extra)
  if (!length(extra)) return(NULL)
  list(ignition = union(default$ignition, extra), spread = default$spread)
}

## `.fireSenseIgnitionClimate` as one manifest value: the names joined by ", ", "" for none
ignitionClimateManifestValue <- function(extra) paste(as.character(extra), collapse = ", ")

checkFireSenseIgnitionClimate <- function(extra, fire = "fireSense") {
  if (!is.null(extra) && (!is.character(extra) || anyNA(extra) || !all(nzchar(extra))))
    stop(".fireSenseIgnitionClimate must be climate variable names (e.g. \"Tmax_sm\"), got ",
         deparse(extra), call. = FALSE)
  if (length(extra) && !identical(fire, "fireSense"))
    stop(".fireSenseIgnitionClimate applies to .fire = \"fireSense\" only", call. = FALSE)
  invisible(extra)
}

## fireSense: the species table (`sppEquiv`) of a fireSense run. fireSense_dataPrepFit's init replaces
## sim$sppEquiv with the spread fit's, in which the hybrid white x Engelmann spruce (Pice_eng_gla) is
## merged into Engelmann spruce (Pice_eng); with the project's table (Biomass_speciesData's default,
## the hybrid its own species) Biomass_borealDataPrep then finds no traits for Pice_eng_gla.
## LandR::speciesInStudyArea() returns the study area's table with that merge (the table fireSense's
## modules build for themselves). Supplied as `sppEquiv`, Biomass_speciesData merges the hybrid's layer
## into Pice_eng, so the vegetation and the fit have the same species. Only for .fire = "fireSense".
fireSenseSppEquiv <- function(studyArea, destinationPath, speciesInStudyArea = LandR::speciesInStudyArea) {
  sppEquiv <- speciesInStudyArea(studyArea, dPath = destinationPath, mergeHybridSpruce = "engelmann")$sppEquiv
  if (is.null(sppEquiv) || !NROW(sppEquiv))
    stop("LandR::speciesInStudyArea() returned no sppEquiv: LandR >= 1.2.0.9021 is needed", call. = FALSE)
  if ("Pice_eng_gla" %in% sppEquiv$LandR)
    stop("the fireSense species table still has Pice_eng_gla as its own species", call. = FALSE)
  sppEquiv
}

## The fire modules' place in the init order: after the vegetation, harvest and framework modules,
## except fireSense's data preparation (fireSenseDataPrepModules), which global.R's initOrder puts
## before Biomass_borealDataPrep
fireInitOrder <- c("scfmDataPrep", "scfmIgnition", "scfmEscape", "scfmSpread",
                   setdiff(c(names(climateModuleCommits), names(fireSenseModuleCommits)),
                           fireSenseDataPrepModules))
