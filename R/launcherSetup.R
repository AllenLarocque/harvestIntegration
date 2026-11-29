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

## Printed by global.R when the simulation has finished; the launchers look for it in the log
## (a crash at R shutdown after a finished run can still give a non-zero exit status).
runFinishedMarker <- "harvestIntegration: simulation finished"
