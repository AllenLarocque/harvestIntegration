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

## scfm, pinned by commit (Allen's fork, as in the WS3-FRESH project), and the scfmutils commit it
## needs (its fireMultiplier argument)
scfmCommit <- "9213cb43a4a0a79d7874a8e0dab568ee5c4110b3"
scfmutilsPackage <- "AllenLarocque/scfmutils@3521c8e945a7f6b9f3a3482d6fbfbb0b592e469d (>= 2.0.9.9012)"

## The `.fire` values global.R accepts. "fireSense" is not one yet: it needs a fit for the study
## area (docs/fire.md).
fireOptions <- c("none", "scfm")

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

## The modules of the fire slot, pinned by commit: none for "none"; for "scfm", scfm's data
## preparation (fire regime calibration), ignition, escape and spread (in that order: all three
## yearly events run at priority 7.5, ordered by the module order)
fireModules <- function(fire) {
  switch(checkFire(fire),
         none = character(),
         scfm = paste0("AllenLarocque/scfm@", scfmCommit, "/modules/",
                       c("scfmDataPrep", "scfmIgnition", "scfmEscape", "scfmSpread")))
}

## The packages the fire slot adds to the project library
firePackages <- function(fire) {
  switch(checkFire(fire), none = character(), scfm = scfmutilsPackage)
}

## The module parameters of the fire slot, to merge into global.R's (utils::modifyList()): the
## framework events at fireEventPriorities(), wildfire rows resetting years since disturbance,
## and the fire model's own settings. "none" adds nothing, so the run is as without the slot.
fireParams <- function(fire, targetN = 2000) {
  if (checkFire(fire) == "none") return(list())
  model <- switch(fire,
                  ## fire regime calibration sample size (scfm's default is 4000; 2000 as in the
                  ## WS3-FRESH project)
                  scfm = list(scfmDataPrep = list(targetN = targetN)))
  c(fireFrameworkParams(fire), model)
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

## The fire modules' place in the init order: after the vegetation, harvest and framework modules
fireInitOrder <- c("scfmDataPrep", "scfmIgnition", "scfmEscape", "scfmSpread")
