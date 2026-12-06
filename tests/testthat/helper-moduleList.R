## The `modules` argument of global.R's setupProject() call, evaluated for a `.fire` and `.planner`
## without running setupProject() (R/launcherSetup.R and R/fire.R give the functions it calls).
globalModuleList <- function(fire, planner) {
  root <- testthat::test_path("..", "..")
  env <- new.env(parent = globalenv())
  sys.source(file.path(root, "R", "launcherSetup.R"), envir = env)
  sys.source(file.path(root, "R", "fire.R"), envir = env)
  env$.fire <- fire
  env$.planner <- planner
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

## The `loadOrder` global.R gives simInit (its `initOrder`, kept to the run's modules), for a `.fire`
## and `.planner`
globalLoadOrder <- function(fire, planner) {
  root <- testthat::test_path("..", "..")
  env <- new.env(parent = globalenv())
  sys.source(file.path(root, "R", "launcherSetup.R"), envir = env)
  sys.source(file.path(root, "R", "fire.R"), envir = env)
  for (e in parse(file.path(root, "global.R"), keep.source = FALSE))
    if (is.call(e) && identical(deparse(e[[1]]), "<-") && identical(deparse(e[[2]]), "initOrder"))
      eval(e, env)
  mods <- sub("^.*/([^/@]+)@.*$", "\\1", sub("/modules/", "/", globalModuleList(fire, planner)))
  ## scfm's are "AllenLarocque/scfm@<sha>/modules/<module>"
  mods <- ifelse(grepl("/modules/", globalModuleList(fire, planner)),
                 sub("^.*/modules/", "", globalModuleList(fire, planner)), mods)
  union(intersect(env$initOrder, mods), mods)
}

## The `packages` argument of global.R's setupProject() call, evaluated for a `.fire` and `.planner`
## without running setupProject()
globalPackageList <- function(fire, planner) {
  root <- testthat::test_path("..", "..")
  env <- new.env(parent = globalenv())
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
