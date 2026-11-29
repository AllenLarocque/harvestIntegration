## Event order of the harvest chain in the real project: runs global.R with .endYear = 2026 (events in
## 2025 and 2026) on the default study area and checks, from completed(sim), that in each of those
## years the planner's harvest, the apply event, the replant event and Biomass_core's growth all ran,
## in that order, that replant's priority is below Dispersal's (5), and that the run manifest records
## a completed 2025-2026 run. Also that each year the stand inventory is built (standInventory_LandR
## `build`, priority 2) before the harvest (2.5) and is for the harvest's year, and that the PE thlbBC
## and harvestConstraintsBC modules are gone (harvestConstraints_BC replaces them).
## Long: the first run installs the project library and downloads the data.
##
## global.R runs in its own Rscript session, as `Rscript global.R` would (the first run in a new
## project installs packages and may then ask for a fresh R session), with its outputs and log in a
## temporary folder, and saves what is checked here.
## From the project folder (--no-init-file: the project's .Rprofile would drop the library with testthat):
##   Rscript --no-init-file -e 'testthat::test_file("tests/testthat/test-eventOrder.R")'

test_that("2025 and 2026: build < harvest < apply < replant < mortalityAndGrowth; no LandRCBM_partialDisturbance", {
  root <- normalizePath(testthat::test_path("..", ".."))
  tmp <- tempfile("eventOrder_")
  dir.create(tmp)
  res <- file.path(tmp, "result.rds")
  log <- file.path(tmp, "global.log")
  code <- paste0(
    'outputRoot <- ', deparse(file.path(tmp, "outputs")), '; .endYear <- 2026; doRun <- TRUE; source("global.R"); ',
    'saveRDS(list(completed = as.data.frame(SpaDES.core::completed(sim)), ',
    'modules = unlist(SpaDES.core::modules(sim)), species = as.character(sim$species$speciesCode), ',
    'planted = unique(names(unlist(sim$regenPrescriptions$speciesMix))), ',
    'inventoryYear = unique(sim$standInventory$year), ',
    'outputPath = SpaDES.core::outputPath(sim)), ', deparse(res), ')')

  oldwd <- setwd(root)
  on.exit(setwd(oldwd), add = TRUE)
  runIt <- function() # R_LIBS cleared: the child uses the project library only
    system2("Rscript", c("-e", shQuote(code)), stdout = log, stderr = log, env = "R_LIBS=")
  runIt()
  if (any(grepl("Please restart R", readLines(log))))
    runIt()
  ## success is the saved result, not the exit status (a crash at R shutdown after a finished run
  ## gives a non-zero status)
  if (!file.exists(res)) {
    fail(paste0("global.R did not finish; last lines of ", log, ":\n",
                paste(utils::tail(readLines(log), 40), collapse = "\n")))
    return(invisible())
  }
  out <- readRDS(res)

  ## the run manifest records a completed 2025-2026 run (R/checks.R)
  source(file.path(root, "R", "checks.R"), local = TRUE)
  expect_identical(completedRunYears(out$outputPath), 2025:2026)

  expect_false("LandRCBM_partialDisturbance" %in% out$modules)
  expect_true(all(c("simpleHarvestPlanning", "disturbanceApply_LandR", "regenerate_LandR",
                    "Biomass_core", "standInventory_LandR", "harvestConstraints_BC") %in% out$modules))
  expect_false(any(c("thlbBC", "harvestConstraintsBC") %in% out$modules))
  ## the manifest records the new settings at their defaults
  m <- readRunManifest(out$outputPath)
  expect_identical(c(m$standInventory, m$thlbMethod, m$includeDeferrals), c("TRUE", "matchArea", "FALSE"))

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
