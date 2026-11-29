## Event order of the harvest chain in the real project: runs global.R with .endYear = 2026 (events in
## 2025 and 2026) on the default study area and checks, from completed(sim), that in each of those
## years the planner's harvest, the apply event, the replant event and Biomass_core's growth all ran,
## in that order, that replant's priority is below Dispersal's (5), and that the run manifest records
## a completed 2025-2026 run. Also that each year the stand inventory is built (standInventory_LandR
## `build`, priority 2) before the harvest (2.5) and is for the harvest's year, and that the PE thlbBC
## and harvestConstraintsBC modules are gone (harvestConstraints_BC replaces them).
## The second test does the same with `.planner = "ws3"`: biomass_ws3Harvest plans at priority 2.25
## (after the inventory) and writes the year's planned rows at 2.5, before apply, replant and growth;
## it is skipped when Python's ws3 1.0.5 cannot be imported.
## Long: the first run installs the project library and downloads the data.
##
## global.R runs in its own Rscript session, as `Rscript global.R` would (the first run in a new
## project installs packages and may then ask for a fresh R session), with its outputs and log in a
## temporary folder, and saves what is checked here.
## From the project folder (--no-init-file: the project's .Rprofile would drop the library with testthat):
##   Rscript --no-init-file -e 'testthat::test_file("tests/testthat/test-eventOrder.R")'

## Runs global.R for 2025-2026 with the settings in `settings` (R code), in its own Rscript session
## (runGlobalR(), helper-project.R), and returns what it saved, or NULL after a failure naming the log.
runEventOrder <- function(settings = "") {
  tmp <- tempfile("eventOrder_")
  dir.create(tmp)
  res <- file.path(tmp, "result.rds")
  code <- paste0(
    if (nzchar(settings)) paste0(settings, '; '), 'outputRoot <- ', deparse(file.path(tmp, "outputs")),
    '; .endYear <- 2026; doRun <- TRUE; source("global.R"); ',
    'saveRDS(list(completed = as.data.frame(SpaDES.core::completed(sim)), ',
    'modules = unlist(SpaDES.core::modules(sim)), species = as.character(sim$species$speciesCode), ',
    'planted = unique(names(unlist(sim$regenPrescriptions$speciesMix))), ',
    'inventoryYear = unique(sim$standInventory$year), ',
    'outputPath = SpaDES.core::outputPath(sim)), ', deparse(res), ')')
  log <- runGlobalR(code, file.path(tmp, "global.log"))
  if (!file.exists(res)) {
    fail(paste0("global.R did not finish; last lines of ", log, ":\n", logTail(log)))
    return(NULL)
  }
  readRDS(res)
}

## Why Python's ws3 1.0.5 cannot be imported through reticulate (as global.R declares it), or "" when
## it can; checked in a separate R session so that this one does not start Python
ws3Unavailable <- function() {
  if (!requireNamespace("reticulate", quietly = TRUE))
    return("the R package reticulate is not on this library path")
  ## the child inherits this session's library path (R_LIBS)
  source(testthat::test_path("..", "..", "R", "launcherSetup.R"), local = TRUE)  # ws3Version
  code <- paste0('reticulate::py_require(c("ws3==', ws3Version, '", "pulp")); ',
                 'v <- tryCatch(as.character(reticulate::import("ws3")$`__version__`), ',
                 'error = function(e) paste("import failed:", conditionMessage(e))); ',
                 'cat("ws3:", gsub("\\n", " ", v), "\\n")')
  out <- suppressWarnings(system2("Rscript", c("--no-init-file", "-e", shQuote(code)),
                                  stdout = TRUE, stderr = FALSE))
  line <- grep("^ws3: ", out, value = TRUE)
  if (!length(line)) return("the reticulate check session printed nothing (Python could not start)")
  v <- sub("^ws3: ", "", trimws(line[1]))
  if (identical(v, ws3Version)) "" else paste0("Python ws3 ", ws3Version, " is required; found: ", v)
}

## the run manifest of a run (R/checks.R, sourced from the project folder `root`)
readRunManifestIn <- function(root, outputPath) {
  env <- new.env()
  sys.source(file.path(root, "R", "checks.R"), envir = env)
  env$readRunManifest(outputPath)
}

test_that("2025 and 2026: build < harvest < apply < replant < mortalityAndGrowth; no LandRCBM_partialDisturbance", {
  root <- normalizePath(testthat::test_path("..", ".."))
  out <- runEventOrder()
  if (is.null(out)) return(invisible())
  ## the run manifest records a completed 2025-2026 run (R/checks.R)
  source(file.path(root, "R", "checks.R"), local = TRUE)
  expect_identical(completedRunYears(out$outputPath), 2025:2026)

  expect_false("LandRCBM_partialDisturbance" %in% out$modules)
  expect_true(all(c("simpleHarvestPlanning", "disturbanceApply_LandR", "regenerate_LandR",
                    "Biomass_core", "standInventory_LandR", "harvestConstraints_BC") %in% out$modules))
  expect_false(any(c("thlbBC", "harvestConstraintsBC") %in% out$modules))
  ## the manifest records the new settings at their defaults
  m <- readRunManifest(out$outputPath)
  expect_identical(c(m$standInventory, m$thlbMethod, m$includeDeferrals, m$planner),
                   c("TRUE", "matchArea", "FALSE", "simple"))

  ## the planting prescriptions name species the data prep produced
  expect_true(length(out$planted) > 0 && all(out$planted %in% out$species),
              label = paste0("planted species (", paste(out$planted, collapse = ", "),
                             ") in sim$species (", paste(out$species, collapse = ", "), ")"))

  cd <- out$completed
  cd$order <- seq_len(nrow(cd))  # completed(sim) is in the order the events ran
  chain <- data.frame(moduleName = c("standInventory_LandR", "simpleHarvestPlanning",
                                     "disturbanceApply_LandR", "regenerate_LandR", "Biomass_core"),
                      eventType = c("build", "harvest", "apply", "replant", "mortalityAndGrowth"))
  for (yr in c(2025, 2026)) {  # the configured years, not the years found in completed(sim)
    inYear <- cd[as.numeric(cd$eventTime) == yr, ]
    pos <- vapply(seq_len(nrow(chain)), function(k) {
      i <- inYear$order[inYear$moduleName == chain$moduleName[k] & inYear$eventType == chain$eventType[k]]
      expect_length(i, 1)  # each chain event exactly once a year
      if (length(i) == 1) i else NA_integer_
    }, integer(1))
    expect_false(anyNA(pos),
                 label = paste0("all five chain events ran in ", yr, " (missing: ",
                                paste(chain$eventType[is.na(pos)], collapse = ", "), ")"))
    expect_true(!anyNA(pos) && !is.unsorted(pos, strictly = TRUE),
                label = paste0("order in ", yr, ": ", paste(chain$eventType, pos, collapse = ", ")))
    ## replant before Biomass_core's Dispersal (priority 5), which need not run in these years
    prio <- inYear$eventPriority[inYear$moduleName == "regenerate_LandR" & inYear$eventType == "replant"]
    expect_true(length(prio) == 1 && prio < 5, label = paste0("replant priority in ", yr, " (", prio, ") < 5"))
    ## the inventory is built at priority 2, before the harvest at 2.5
    pr <- function(m, e) inYear$eventPriority[inYear$moduleName == m & inYear$eventType == e]
    expect_equal(c(pr("standInventory_LandR", "build"), pr("simpleHarvestPlanning", "harvest")), c(2, 2.5))
  }
  ## the inventory the last harvest read is for that year (2026); in every year the planner itself
  ## stops when the inventory's year is not time(sim) (useStandInventory = TRUE), so the harvests
  ## that ran above read an inventory of their own year
  expect_identical(as.integer(out$inventoryYear), 2026L)
})


test_that(".planner = \"ws3\", 2025 and 2026: build < ws3Plan < harvest rows < apply < replant < growth", {
  why <- ws3Unavailable()
  skip_if(nzchar(why), why)
  root <- normalizePath(testthat::test_path("..", ".."))
  out <- runEventOrder('.planner <- "ws3"')
  if (is.null(out)) return(invisible())
  m <- readRunManifestIn(root, out$outputPath)
  expect_identical(c(m$status, m$planner), c("completed", "ws3"))
  expect_true(all(c("biomass_ws3Harvest", "biomass_yieldTablesWS3", "disturbanceApply_LandR",
                    "regenerate_LandR", "Biomass_core", "standInventory_LandR",
                    "harvestConstraints_BC") %in% out$modules))
  expect_false("simpleHarvestPlanning" %in% out$modules)

  cd <- out$completed
  cd$order <- seq_len(nrow(cd))
  pr <- function(inYear, m, e) inYear$eventPriority[inYear$moduleName == m & inYear$eventType == e]
  ## ws3 plans once per 10-year period: in 2025 only
  plans <- cd[cd$moduleName == "biomass_ws3Harvest" & cd$eventType == "ws3Plan", ]
  expect_identical(as.numeric(plans$eventTime), 2025)
  chain <- data.frame(moduleName = c("standInventory_LandR", "biomass_ws3Harvest", "biomass_ws3Harvest",
                                     "disturbanceApply_LandR", "regenerate_LandR", "Biomass_core"),
                      eventType = c("build", "ws3Plan", "harvest", "apply", "replant", "mortalityAndGrowth"))
  for (yr in c(2025, 2026)) {
    inYear <- cd[as.numeric(cd$eventTime) == yr, ]
    ch <- if (yr == 2025) chain else chain[chain$eventType != "ws3Plan", ]
    pos <- vapply(seq_len(nrow(ch)), function(k) {
      i <- inYear$order[inYear$moduleName == ch$moduleName[k] & inYear$eventType == ch$eventType[k]]
      expect_length(i, 1)
      if (length(i) == 1) i else NA_integer_
    }, integer(1))
    expect_true(!anyNA(pos) && !is.unsorted(pos, strictly = TRUE),
                label = paste0("order in ", yr, ": ", paste(ch$eventType, pos, collapse = ", ")))
    expect_equal(c(pr(inYear, "standInventory_LandR", "build"), pr(inYear, "biomass_ws3Harvest", "harvest"),
                   pr(inYear, "disturbanceApply_LandR", "apply"), pr(inYear, "regenerate_LandR", "replant")),
                 c(2, 2.5, 3, 3.5))
  }
  expect_equal(pr(cd[as.numeric(cd$eventTime) == 2025, ], "biomass_ws3Harvest", "ws3Plan"), 2.25)
  ## the yield curves are updated before the plan
  y25 <- cd[as.numeric(cd$eventTime) == 2025, ]
  expect_true(y25$order[y25$moduleName == "biomass_yieldTablesWS3" & y25$eventType == "updateCurves"] <
                y25$order[y25$moduleName == "biomass_ws3Harvest" & y25$eventType == "ws3Plan"])
  expect_identical(as.integer(out$inventoryYear), 2026L)
  ## the ws3 plan's rows were applied: planned = applied cells each year (R/checks.R)
  env <- new.env()
  sys.source(file.path(root, "R", "checks.R"), envir = env)
  pa <- env$checkPlannedVsApplied(out$outputPath)
  expect_identical(pa$year, 2025:2026)
  expect_true(all(pa$plannedCells > 0))
  expect_identical(pa$appliedCells, pa$plannedCells)
})
