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
## simpleHarvestPlanning; "ws3" is biomass_ws3Harvest (the ws3 plan, as planned rows) with
## biomass_yieldTablesWS3 (its yield curves). Stops on any other value.
plannerModules <- function(planner) {
  switch(checkPlanner(planner),
         simple = "AllenLarocque/simpleHarvestPlanning@de3a1ac26d57f6b3fd26bbfea1a8776b8b448641",
         ws3 = c("AllenLarocque/biomass_yieldTablesWS3@1efe353c1ab374460ba263cde38b296cf989cd7b",
                 "AllenLarocque/biomass_ws3Harvest@3145671385b3d4b446b32064ef5b5d2857715caf"))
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
integrationSchemasVersion <- "0.3.0"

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
