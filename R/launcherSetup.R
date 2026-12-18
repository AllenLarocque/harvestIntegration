## Setup shared by global.R and the launchers (experiment.R, tests/testthat/test-eventOrder.R).
## Sourced from the project folder.

## Puts setupProject()'s default project library (as in SpaDES.project:::.libPathDefault()) first on
## the library path, so anything installed before setupProject() has set up the library (global.R's
## bootstrap of SpaDES.project) goes there too, not into a site library that may be read-only.
## After the first run, the .Rprofile that setupProject() writes does this. `name` must be the `name`
## given to setupProject() in global.R (not the checkout folder's name, which can differ).
launcherProjectLibrary <- function(name = "harvestIntegration") {
  if (!file.exists(".Rprofile")) {
    projLib <- file.path(tools::R_user_dir(name, which = "data"), "packages",
                         R.version$platform, substr(getRversion(), 1, 3))
    dir.create(projLib, recursive = TRUE, showWarnings = FALSE)
    .libPaths(c(projLib, .libPaths()))
  }
  invisible(.libPaths())
}

## Package repositories: PredictiveEcology's r-universe first (the development versions of PE
## packages that other packages ask for, e.g. SpaDES.tools, are installed from there), then the
## others. An unset CRAN mirror ("@CRAN@", R's default under Rscript) becomes the cloud mirror.
## Set as a plain option: a vector-valued option in setupProject(options =) fails when
## setupProject() reports the changed options.
launcherRepos <- function(pe = "https://predictiveecology.r-universe.dev") {
  repos <- getOption("repos")
  repos[repos == "@CRAN@"] <- "https://cloud.r-project.org"
  options(repos = c(PE = pe, repos[repos != pe]))
  invisible(getOption("repos"))
}

## The output folder of one run: <root>/<unit>/<harvestType>_R<rotationAge>/<prescription>/rep<rep>,
## where an NA prescription is "natural". global.R and experiment.R both use it, so experiment.R
## can refuse rows that would write to the same folder.
runOutputPath <- function(unit, harvestType, rotationAge, prescription, rep, root = "outputs") {
  file.path(root, unit, paste0(harvestType, "_R", rotationAge),
            ifelse(is.na(prescription), "natural", prescription), paste0("rep", rep))
}

## The harvest planner's modules, pinned by commit, for the `.planner` setting: "simple" is
## simpleHarvestPlanning; "ws3" is biomass_ws3Harvest (the ws3 plan, as planned rows) with its yield
## curves, from the `.existingCurves` and `.regenCurves` settings (R/curveSettings.R,
## existingCurvesModule(); `yieldSource` is the old name of `existingCurves`): biomass_yieldTablesWS3
## (LandR's curves, "landrSingleSpecies", the default), yieldCurves_LandR (curves from Biomass_yieldTables'
## bare-ground tables, "landrMixFromBareGround"), yieldCurves_FEMIC (FEMIC's curves and stand classifier,
## "femic") or yieldCurves_RSYC (RSYC's national curves and stand classifier, "rsyc"). Stops on any
## other value or pair.
plannerModules <- function(planner, yieldSource = NULL, existingCurves = NULL, regenCurves = NULL) {
  switch(checkPlanner(planner),
         simple = "AllenLarocque/simpleHarvestPlanning@de3a1ac26d57f6b3fd26bbfea1a8776b8b448641",
         ws3 = c(existingCurvesModule(curveSettings(yieldSource, existingCurves, regenCurves)$existing),
                 "AllenLarocque/biomass_ws3Harvest@c965f76004f54be00e6ba0b062433a6c1708dbac"))
}

## The values `.yieldSource` takes (the old name of `.existingCurves`: "landr" is "landrSingleSpecies")
yieldSourceValues <- c("landr", "femic", "rsyc")

checkYieldSourceValue <- function(yieldSource) {
  if (length(yieldSource) != 1L || is.na(yieldSource) || !yieldSource %in% yieldSourceValues)
    stop(".yieldSource must be one of ", paste0('"', yieldSourceValues, '"', collapse = ", "),
         ", got ", deparse(yieldSource), call. = FALSE)
  yieldSource
}

## An `.existingCurves` value from either name: a new value as it is, an old `.yieldSource` value
## ("landr") as its new one; stops (as checkYieldSourceValue() does) on anything else
asExistingCurves <- function(x) {
  if (length(x) == 1L && !is.na(x) && x %in% existingCurvesValues) x
  else unname(yieldSourceAliases[checkYieldSourceValue(x)])
}

## The FEMIC unit (yieldCurves_FEMIC's femicUnit) of a `.unit`: the number of a Timber Supply Area
## as written ("TSA40" -> "40"); NA for any other unit (e.g. a Tree Farm Licence), which FEMIC does
## not model
femicUnitOf <- function(unit) {
  if (length(unit) == 1L && !is.na(unit) && grepl("^TSA[0-9]+$", unit)) sub("^TSA", "", unit)
  else NA_character_
}

## Stops on a `.yieldSource` the run cannot honour: it must be "landr", "femic" or "rsyc"; "femic"
## and "rsyc" need `.planner = "ws3"` (the simple planner reads no yield curves). "femic" also needs,
## when `modulePath` is given (the module folders after setupProject(), which has checked out
## yieldCurves_FEMIC), a `.unit` whose FEMIC unit is listed in yieldCurves_FEMIC's
## data/femicUnits.csv. "rsyc" takes any `.unit` (RSYC's curves are national). global.R calls it
## before setupProject() without the module path, and after it with the path.
checkYieldSource <- function(yieldSource, planner, unit = NULL, modulePath = NULL) {
  if (checkYieldSourceValue(yieldSource) == "landr") return(invisible(TRUE))
  if (checkPlanner(planner) != "ws3")
    stop(".yieldSource ", deparse(yieldSource), ' needs .planner = "ws3" (the simple planner reads no ',
         "yield curves), got ", deparse(planner), call. = FALSE)
  if (yieldSource == "femic" && !is.null(modulePath)) {
    femicUnitsFile <- femicUnitsFileOf(modulePath)
    known <- as.character(utils::read.csv(femicUnitsFile, colClasses = "character")$unit)
    fu <- femicUnitOf(unit)
    if (is.na(fu) || !fu %in% known)
      stop('.yieldSource "femic": .unit ', deparse(unit), " has no FEMIC curves (FEMIC unit ", fu,
           "); the units listed in yieldCurves_FEMIC's data/femicUnits.csv are TSA ",
           paste(known, collapse = ", TSA "), call. = FALSE)
  }
  invisible(TRUE)
}

## Stops on `.existingCurves` and `.regenCurves` (as curveSettings() resolves them) that the run cannot
## honour: an unsupported pair, "landrFromCohorts" (not built yet), or curves other than
## "landrSingleSpecies" with the simple planner (it reads no yield curves). "femic" is also checked as
## checkYieldSource() checks it (the unit's FEMIC curves, when `modulePath` is given). global.R calls it
## before setupProject() without the module path, and after it with the path.
checkCurveSettings <- function(existing, regen, planner, unit = NULL, modulePath = NULL) {
  cs <- curveSettings(existingCurves = existing, regenCurves = regen)
  if (cs$existing == "landrFromCohorts") existingCurvesModule(cs$existing)  # stops: not built yet
  if (cs$existing != "landrSingleSpecies" && checkPlanner(planner) != "ws3")
    stop(".existingCurves ", deparse(cs$existing), ' needs .planner = "ws3" (the simple planner reads no ',
         "yield curves), got ", deparse(planner), call. = FALSE)
  if (cs$existing == "femic") checkYieldSource("femic", planner, unit, modulePath)
  invisible(TRUE)
}

## yieldCurves_FEMIC's unit list (data/femicUnits.csv) in the module path. The path may hold several
## folders (setupProject() adds a repository's nested module folder, e.g. modules/scfm/modules, when
## .fire = "scfm"): the module's folder is the first of file.path(modulePath, "yieldCurves_FEMIC")
## that holds yieldCurves_FEMIC.R, as the module's own moduleDir() finds it. Stops if there is none, or
## if that folder has no unit list.
femicUnitsFileOf <- function(modulePath, module = "yieldCurves_FEMIC") {
  d <- file.path(modulePath, module)
  d <- d[file.exists(file.path(d, paste0(module, ".R")))]
  if (!length(d))
    stop(module, ": no folder ", module, "/", module, ".R in the module path (",
         paste(modulePath, collapse = ", "), "): is the module checked out?", call. = FALSE)
  f <- file.path(d[[1L]], "data", "femicUnits.csv")
  if (!file.exists(f))
    stop(module, "'s unit list ", f, " is missing", call. = FALSE)
  f
}

## The manifest's yieldSource, the field older runs have: the ws3 planner's curve source as it was named
## ("landr" for "landrSingleSpecies", "femic", "rsyc"); NA for the simple planner, which reads no yield
## curves (as rotationAgeUsed is NA for ws3, which does not use .rotationAge), and for the bare-ground
## curves, which `.yieldSource` never named. `yieldSource` takes either name. Analysis scripts that read
## yieldSource read old runs unchanged; the fields existingCurves and regenCurves say what a run used.
manifestYieldSource <- function(yieldSource, planner) {
  existing <- asExistingCurves(yieldSource)
  if (checkPlanner(planner) != "ws3") return(NA_character_)
  old <- names(yieldSourceAliases)[match(existing, yieldSourceAliases)]
  as.character(old)  # NA for the curves `.yieldSource` had no name for
}

## The manifest's existingCurves and regenCurves: the curves the ws3 planner plans on (NA, NA for the
## simple planner, which reads no yield curves; regenCurves NA also means "no regeneration curves")
manifestCurves <- function(existing, regen, planner) {
  cs <- curveSettings(existingCurves = existing, regenCurves = regen)
  if (checkPlanner(planner) != "ws3") return(list(existingCurves = NA_character_, regenCurves = NA_character_))
  list(existingCurves = cs$existing, regenCurves = cs$regen)
}

## The biomass-to-merchantable-volume conversion of LandR's yield curves: `.volumeConversion` is the
## method the curves use (biomass_yieldTablesWS3's and yieldCurves_LandR's parameter volumeConversion),
## `.volumeConversionCompare` further methods whose curves biomass_yieldTablesWS3 writes to
## yieldCurvesCompare for comparison (the plan does not use them; yieldCurves_LandR has no such
## parameter). Method names are those of biomassVolumeConversion::merchVolumeMethods(); the module checks
## them at init.
volumeConversionDefault <- "boudewynSplit"

## The curves of LandR's growth: every `.existingCurves` value but "femic" and "rsyc"
landrCurveValues <- c("landrSingleSpecies", "landrMixFromBareGround", "landrFromCohorts")

## Stops on a conversion setting the run cannot honour: `.volumeConversion` must be one method name and
## `.volumeConversionCompare` a vector of method names (empty for none). `.volumeConversion` applies to
## LandR's yield curves (.planner "ws3" with `.existingCurves` "landrSingleSpecies" or a bare-ground
## value), `.volumeConversionCompare` to "landrSingleSpecies" only; with another planner or curve source
## only the defaults (the default method, no comparison) are accepted, so a run is never labelled with a
## conversion it did not use. `yieldSource` takes either name (the old ones, "landr", or the new).
checkVolumeConversion <- function(volumeConversion, volumeConversionCompare, planner, yieldSource) {
  if (length(volumeConversion) != 1L || !is.character(volumeConversion) || is.na(volumeConversion) ||
      !nzchar(volumeConversion))
    stop(".volumeConversion must be one method name (biomassVolumeConversion::merchVolumeMethods()), ",
         "e.g. \"boudewynSplit\", got ", deparse(volumeConversion), call. = FALSE)
  if (!is.character(volumeConversionCompare) || anyNA(volumeConversionCompare) ||
      !all(nzchar(volumeConversionCompare)))
    stop(".volumeConversionCompare must be method names (biomassVolumeConversion::merchVolumeMethods()), ",
         "or character(0) for none, got ", deparse(volumeConversionCompare), call. = FALSE)
  existing <- asExistingCurves(yieldSource)
  landrCurves <- checkPlanner(planner) == "ws3" && existing %in% landrCurveValues
  if (!landrCurves && (!identical(volumeConversion, volumeConversionDefault) ||
                       length(volumeConversionCompare)))
    stop(".volumeConversion and .volumeConversionCompare apply to LandR's yield curves only ",
         '(.planner = "ws3" with .existingCurves "landrSingleSpecies", "landrMixFromBareGround" or ',
         '"landrFromCohorts"), got .planner ', deparse(planner), ", .existingCurves ", deparse(existing),
         call. = FALSE)
  if (existing != "landrSingleSpecies" && length(volumeConversionCompare))
    stop(".volumeConversionCompare applies to landrSingleSpecies (biomass_yieldTablesWS3) only, got ",
         ".existingCurves ", deparse(existing), call. = FALSE)
  invisible(TRUE)
}

## The manifest's volumeConversion and volumeConversionCompare (the comparison methods as one string,
## "" for none); NA, NA without LandR's curves
manifestVolumeConversion <- function(volumeConversion, volumeConversionCompare, planner, yieldSource) {
  if (checkPlanner(planner) != "ws3" || !asExistingCurves(yieldSource) %in% landrCurveValues)
    return(list(volumeConversion = NA_character_, volumeConversionCompare = NA_character_))
  list(volumeConversion = volumeConversion,
       volumeConversionCompare = paste(as.character(volumeConversionCompare), collapse = ", "))
}

## How yieldCurves_LandR turns a mixed stand's biomass into volume (its parameter volumeRule)
volumeRuleDefault <- "leadFixed"
volumeRuleValues <- c("leadFixed", "leadEachAge", "perSpecies")

## Stops on a `.volumeRule` that is not one of "leadFixed" (default), "leadEachAge" or "perSpecies", and
## on a non-default one with curves other than the bare-ground ones (biomass_yieldTablesWS3, FEMIC and
## RSYC have no such parameter, so the run would not be what its label says)
checkVolumeRule <- function(volumeRule, planner, existingCurves) {
  if (length(volumeRule) != 1L || !is.character(volumeRule) || is.na(volumeRule) ||
      !volumeRule %in% volumeRuleValues)
    stop(".volumeRule must be one of ", paste0('"', volumeRuleValues, '"', collapse = ", "), ", got ",
         deparse(volumeRule), call. = FALSE)
  existing <- asExistingCurves(existingCurves)
  if (volumeRule != volumeRuleDefault &&
      !(checkPlanner(planner) == "ws3" && existing %in% c("landrMixFromBareGround", "landrFromCohorts")))
    stop(".volumeRule ", deparse(volumeRule), " applies to the bare-ground curves only (.planner \"ws3\" ",
         'with .existingCurves "landrMixFromBareGround" or "landrFromCohorts"), got .planner ',
         deparse(planner), ", .existingCurves ", deparse(existing), call. = FALSE)
  invisible(TRUE)
}

## The manifest's volumeRule: the rule when yieldCurves_LandR makes the curves, NA otherwise
manifestVolumeRule <- function(volumeRule, planner, existingCurves) {
  if (checkPlanner(planner) == "ws3" &&
      asExistingCurves(existingCurves) %in% c("landrMixFromBareGround", "landrFromCohorts"))
    volumeRule else NA_character_
}

## The planner's first event of the simulation years, as spades(events = list(.stopBefore = ))
## takes it: global.R runs the inits up to it, then sets the seed
plannerFirstEvent <- function(planner) {
  switch(checkPlanner(planner),
         simple = list(simpleHarvestPlanning = "harvest"),
         ws3 = list(biomass_ws3Harvest = "ws3Plan"))
}

## The Python ws3 version the ws3 planner requires (biomass_ws3Harvest relies on its internals):
## global.R declares it with py_require() and checks it with checkWs3Version(); the tests use it too
ws3Version <- "1.0.5"

## Stops unless the Python ws3 that reticulate imports is version `version` (global.R declares
## ws3==<ws3Version> with py_require(), but reticulate can bind an existing environment holding
## another version)
checkWs3Version <- function(version = ws3Version) {
  v <- tryCatch(as.character(reticulate::import("ws3")$`__version__`),
                error = function(e) paste0("<cannot import ws3: ", conditionMessage(e), ">"))
  if (!identical(v, version))
    stop("Python ws3 ", version, " is required (biomass_ws3Harvest relies on its internals), but ",
         "reticulate found ", v, " in ", reticulate::py_config()$python, ". Install ws3==", version,
         " in that environment or point reticulate at one that has it.", call. = FALSE)
  invisible(v)
}

## The integrationSchemas version the commit pinned in global.R's `packages` installs. A module pinned
## to an older integrationSchemas commit in its reqdPkgs can make setupProject() install that one
## instead, so global.R checks the installed version after setupProject() (checkPackageVersion()).
integrationSchemasVersion <- "0.5.0"

## Stops unless the installed version of package `pkg` (the first on `lib.loc`) is `version`, naming both
checkPackageVersion <- function(pkg, version, lib.loc = .libPaths()) {
  v <- tryCatch(as.character(utils::packageVersion(pkg, lib.loc = lib.loc)),
                error = function(e) "none (not installed)")
  if (!identical(v, version))
    stop(pkg, " ", version, " is required (the version of the commit pinned in global.R), but the ",
         "installed version is ", v, " (", paste(lib.loc, collapse = ", "), "). A module's reqdPkgs may ",
         "pin another commit: pin every module to the same commit, or reinstall ", pkg, " at the pin.",
         call. = FALSE)
  invisible(v)
}

## Stops on settings the ws3 planner does not honour, so a run is never labelled with a treatment it
## did not get: ws3 plans whole-pixel clearcuts (.harvestType must be "clearcut") and, in this
## project, reads its stands from standInventory (.standInventory must be TRUE). No check for the
## simple planner, which honours both.
checkPlannerSettings <- function(planner, harvestType, standInventory) {
  if (checkPlanner(planner) != "ws3") return(invisible(TRUE))
  if (!identical(harvestType, "clearcut"))
    stop('.planner "ws3" plans whole-pixel clearcuts only: set .harvestType = "clearcut" (got ',
         deparse(harvestType), ")", call. = FALSE)
  if (!isTRUE(standInventory))
    stop('.planner "ws3" reads its stands from standInventory in this project: set ',
         ".standInventory = TRUE (got ", deparse(standInventory), ")", call. = FALSE)
  invisible(TRUE)
}

## The run settings for the manifest, plus what the planner actually uses of them: rotationAgeUsed
## is .rotationAge for the simple planner (its Hanzlik rotation) and NA for ws3, which ignores it
## (ws3's harvest level comes from its objective, the yield curves and the harvestConstraints rules;
## .rotationAge then only names the output folder)
## With a harvestAreaTarget (not NA), the note says so: the area per year is then the target, for
## either planner (simple: the Hanzlik targets only share it among strata; ws3: no even flow).
effectivePlannerSettings <- function(settings, planner) {
  ws3 <- checkPlanner(planner) == "ws3"
  target <- settings[["harvestAreaTarget"]]
  areaNote <- if (length(target) == 1L && !is.na(target))
    paste0("; harvestAreaTarget ", target, " ha/yr", if (ws3) " (no even flow)" else
             " (the Hanzlik targets share it among strata)") else ""
  c(settings, list(rotationAgeUsed = if (ws3) NA else settings[["rotationAge"]],
                   plannerNote = paste0(if (ws3)
                     "ws3: whole-pixel clearcuts from standInventory; rotationAge not used (output folder name only)"
                   else "simple: Hanzlik cut with rotationAge", areaNote)))
}

## Stops if Python has already started without PYTHONHASHSEED=0: the hash seed is read when Python
## starts, so setting it later (e.g. a second source("global.R") in one session) would silently have
## no effect and the run would not be reproducible. `started` and `hashRandomization` are for tests.
checkPythonHashSeed <- function(started = function() reticulate::py_available(initialize = FALSE),
                                hashRandomization = function()
                                  reticulate::py_to_r(reticulate::import("sys")$flags$hash_randomization)) {
  if (isTRUE(started()) && !identical(as.integer(hashRandomization()), 0L))
    stop("Python has already started in this R session without PYTHONHASHSEED=0, so the ws3 run would ",
         "not be reproducible. Start a fresh R session (Rscript global.R).", call. = FALSE)
  invisible(TRUE)
}

checkPlanner <- function(planner) {
  if (length(planner) != 1L || is.na(planner) || !planner %in% c("simple", "ws3"))
    stop('.planner must be "simple" or "ws3", got ', deparse(planner), call. = FALSE)
  planner
}

## Printed by global.R when the simulation has finished; the launchers look for it in the log
## (a crash at R shutdown after a finished run can still give a non-zero exit status).
runFinishedMarker <- "harvestIntegration: simulation finished"
