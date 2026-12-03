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
