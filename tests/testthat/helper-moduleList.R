## Evaluates in `env` global.R's top-level assignments to the names given (values setupProject()'s
## arguments refer to, such as biomassCoreModule)
evalGlobalAssignments <- function(env, names, root = testthat::test_path("..", "..")) {
  for (e in parse(file.path(root, "global.R"), keep.source = FALSE))
    if (is.call(e) && identical(deparse(e[[1]]), "<-") && deparse(e[[2]]) %in% names) eval(e, env)
  invisible(env)
}

## The `modules` argument of global.R's setupProject() call, evaluated for a `.fire`, `.planner` and
## `.yieldSource` (or `.existingCurves` and `.regenCurves`, which replace it; set at most one of the
## two ways) without running setupProject() (R/launcherSetup.R and R/fire.R give the functions it
## calls).
globalModuleList <- function(fire, planner, yieldSource = NULL, existingCurves = NULL,
                             regenCurves = NULL) {
  root <- testthat::test_path("..", "..")
  env <- new.env(parent = globalenv())
  sys.source(file.path(root, "R", "curveSettings.R"), envir = env)
  sys.source(file.path(root, "R", "launcherSetup.R"), envir = env)
  sys.source(file.path(root, "R", "fire.R"), envir = env)
  env$.fire <- fire
  env$.planner <- planner
  env$.yieldSource <- yieldSource
  env$.curves <- env$curveSettings(yieldSource, existingCurves, regenCurves)
  evalGlobalAssignments(env, "biomassCoreModule", root)
  findModules <- function(e) {
    if (!is.call(e)) return(NULL)
    if (!is.null(names(e)) && "modules" %in% names(e) &&
        identical(deparse(e[[1]]), "SpaDES.project::setupProject"))
      return(e[["modules"]])
    for (a in as.list(e)[-1]) { m <- findModules(a); if (!is.null(m)) return(m) }
    NULL
  }
  for (e in parse(file.path(root, "global.R"), keep.source = FALSE)) {
    m <- findModules(e)
    if (!is.null(m)) return(eval(m, env))
  }
  stop("no setupProject(modules = ) in global.R")
}

## The `loadOrder` global.R gives simInit (its `initOrder`, kept to the run's modules), for a `.fire`,
## `.planner` and `.yieldSource` (or `.existingCurves` and `.regenCurves`)
globalLoadOrder <- function(fire, planner, yieldSource = NULL, existingCurves = NULL,
                            regenCurves = NULL) {
  root <- testthat::test_path("..", "..")
  env <- new.env(parent = globalenv())
  sys.source(file.path(root, "R", "curveSettings.R"), envir = env)
  sys.source(file.path(root, "R", "launcherSetup.R"), envir = env)
  sys.source(file.path(root, "R", "fire.R"), envir = env)
  for (e in parse(file.path(root, "global.R"), keep.source = FALSE))
    if (is.call(e) && identical(deparse(e[[1]]), "<-") && identical(deparse(e[[2]]), "initOrder"))
      eval(e, env)
  ml <- globalModuleList(fire, planner, yieldSource, existingCurves, regenCurves)
  mods <- sub("^.*/([^/@]+)@.*$", "\\1", sub("/modules/", "/", ml))
  ## scfm's are "AllenLarocque/scfm@<sha>/modules/<module>"
  mods <- ifelse(grepl("/modules/", ml), sub("^.*/modules/", "", ml), mods)
  union(intersect(env$initOrder, mods), mods)
}

## The `packages` argument of global.R's setupProject() call, evaluated for a `.fire` and `.planner`
## without running setupProject()
globalPackageList <- function(fire, planner) {
  root <- testthat::test_path("..", "..")
  env <- new.env(parent = globalenv())
  sys.source(file.path(root, "R", "curveSettings.R"), envir = env)
  sys.source(file.path(root, "R", "launcherSetup.R"), envir = env)
  sys.source(file.path(root, "R", "fire.R"), envir = env)
  env$.fire <- fire
  env$.planner <- planner
  findPackages <- function(e) {
    if (!is.call(e)) return(NULL)
    if (!is.null(names(e)) && "packages" %in% names(e) &&
        identical(deparse(e[[1]]), "SpaDES.project::setupProject"))
      return(e[["packages"]])
    for (a in as.list(e)[-1]) { m <- findPackages(a); if (!is.null(m)) return(m) }
    NULL
  }
  for (e in parse(file.path(root, "global.R"), keep.source = FALSE)) {
    m <- findPackages(e)
    if (!is.null(m)) return(eval(m, env))
  }
  stop("no setupProject(packages = ) in global.R")
}

## The `options` argument of global.R's setupProject() call, evaluated
globalSetupOptions <- function() {
  root <- testthat::test_path("..", "..")
  findOptions <- function(e) {
    if (!is.call(e)) return(NULL)
    if (!is.null(names(e)) && "options" %in% names(e) &&
        identical(deparse(e[[1]]), "SpaDES.project::setupProject"))
      return(e[["options"]])
    for (a in as.list(e)[-1]) { m <- findOptions(a); if (!is.null(m)) return(m) }
    NULL
  }
  for (e in parse(file.path(root, "global.R"), keep.source = FALSE)) {
    m <- findOptions(e)
    if (!is.null(m)) return(eval(m, new.env(parent = baseenv())))
  }
  stop("no setupProject(options = ) in global.R")
}

## The `params` argument of global.R's setupProject() call, evaluated for a `.fire`, `.planner`,
## `.unit`, `.volumeConversion`, `.volumeConversionCompare` and `.volumeRule` (the other settings at
## global.R's defaults) without running setupProject(), and kept to the run's modules as global.R keeps
## them after setupProject()
globalParams <- function(fire, planner, yieldSource = NULL, unit = "TSA40",
                         volumeConversion = "boudewynSplit", volumeConversionCompare = character(0),
                         fireApply = TRUE, existingCurves = NULL, regenCurves = NULL,
                         volumeRule = "leadFixed", nCurveGroups = 1000L) {
  root <- testthat::test_path("..", "..")
  env <- new.env(parent = globalenv())
  sys.source(file.path(root, "R", "curveSettings.R"), envir = env)
  sys.source(file.path(root, "R", "launcherSetup.R"), envir = env)
  sys.source(file.path(root, "R", "fire.R"), envir = env)
  list2env(list(.fire = fire, .planner = planner, .yieldSource = yieldSource, .unit = unit,
                .curves = env$curveSettings(yieldSource, existingCurves, regenCurves),
                .volumeRule = volumeRule, .nCurveGroups = nCurveGroups,
                .harvestType = "clearcut", .rotationAge = 100, .bcLevel = "ZONE", .thlbAge = 160L,
                .thlbMethod = "matchArea", .standInventory = TRUE, .includeDeferrals = FALSE,
                .prescription = NA_character_, .harvestAreaTarget = NA_real_, .seed = 1L,
                .climate = "projected", .fireMultiplier = 1, .fireSenseIgnitionClimate = character(0), .fireSenseFits = "latest",
                .fireApply = fireApply,
                .volumeConversion = volumeConversion, .volumeConversionCompare = volumeConversionCompare,
                startYear = 2025, ws3PeriodLength = 10L, siteQualityBins = c(0.33, 0.67)), env)
  evalGlobalAssignments(env, "biomassCoreModule", root)
  findParams <- function(e) {
    if (!is.call(e)) return(NULL)
    if (!is.null(names(e)) && "params" %in% names(e) &&
        identical(deparse(e[[1]]), "SpaDES.project::setupProject"))
      return(e[["params"]])
    for (a in as.list(e)[-1]) { m <- findParams(a); if (!is.null(m)) return(m) }
    NULL
  }
  for (e in parse(file.path(root, "global.R"), keep.source = FALSE)) {
    m <- findParams(e)
    if (!is.null(m)) {
      p <- eval(m, env)
      mods <- sub("^.*/([^/@]+)@.*$", "\\1",
                  globalModuleList(fire, planner, yieldSource, existingCurves, regenCurves))
      return(p[names(p) %in% c(".globals", mods)])
    }
  }
  stop("no setupProject(params = ) in global.R")
}

## The `outputs` argument of global.R's setupProject() call, evaluated for a `.fire`, `.planner`,
## `.endYear` and `.volumeConversionCompare` without running setupProject()
globalOutputs <- function(fire, planner, volumeConversionCompare = character(0), endYear = 2035) {
  root <- testthat::test_path("..", "..")
  env <- new.env(parent = globalenv())
  list2env(list(.fire = fire, .planner = planner, .endYear = endYear,
                .volumeConversionCompare = volumeConversionCompare, ws3PeriodLength = 10L,
                times = list(start = 2025, end = endYear)), env)
  findOutputs <- function(e) {
    if (!is.call(e)) return(NULL)
    if (!is.null(names(e)) && "outputs" %in% names(e) &&
        identical(deparse(e[[1]]), "SpaDES.project::setupProject"))
      return(e[["outputs"]])
    for (a in as.list(e)[-1]) { m <- findOutputs(a); if (!is.null(m)) return(m) }
    NULL
  }
  for (e in parse(file.path(root, "global.R"), keep.source = FALSE)) {
    m <- findOutputs(e)
    if (!is.null(m)) return(eval(m, env))
  }
  stop("no setupProject(outputs = ) in global.R")
}
