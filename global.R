## LandR forest growth with harvest on a BC Timber Supply Area, through the harvest chain
##   simpleHarvestPlanning (plan) -> disturbanceApply_LandR (apply) -> regenerate_LandR (replant)
## which runs each year before LandR growth (Biomass_core). No fire, no CBM yet.
##
## Run from this folder: Rscript global.R. Set `doRun <- FALSE` first to stop after setupProject().
## The first run in a new project installs the packages and may then ask for a fresh R session
## ("Please restart R"): run Rscript global.R once more.
## The settings are the `defaultDots` below. To change one for a run, define it before sourcing
## this file, e.g.  .unit <- "TSA24"; source("global.R"). experiment.R does that for many runs.
## `outputRoot` (default "outputs") is the folder the run's output folder goes under.
##
## Do not add LandRCBM_partialDisturbance: it also removes harvested biomass and replants, so the
## harvest would be removed twice.
if (!exists("doRun")) doRun <- TRUE
if (!exists("outputRoot")) outputRoot <- "outputs"

## Project library first, PE r-universe first in repos (see R/launcherSetup.R)
source("R/launcherSetup.R")
launcherProjectLibrary()
launcherRepos()

## Bootstrap (SpaDES.project vignette pattern): the only manual install is SpaDES.project itself,
## from r-universe; setupProject() below installs everything else.
minSpaDESproject <- "1.2.0.9048"
installedSP <- tryCatch(as.character(utils::packageDescription("SpaDES.project", fields = "Version")),
                        warning = function(w) NA_character_, error = function(e) NA_character_)
if (is.na(installedSP) || package_version(installedSP) < minSpaDESproject)
  install.packages("SpaDES.project")

## .gitignore holds the generic entries; setupProject() would add run-specific folders to it
options(SpaDES.project.gitignore = FALSE)

out <- SpaDES.project::setupProject(
  name = "harvestIntegration",
  useGit = "sub",   # modules are git submodules of this repository, checked out at the pins below
  .unit = .unit,
  .harvestType = .harvestType,
  .rotationAge = .rotationAge,
  .endYear = .endYear,
  .bcLevel = .bcLevel,
  .thlbAge = .thlbAge,
  .prescription = .prescription,
  .rep = .rep,
  defaultDots = list(.unit = "TSA40",               # a BC Timber Supply Area or Tree Farm Licence, e.g. "TSA24", "TFL48"
                     .harvestType = "clearcut",     # or "partial" (dominant species only)
                     .rotationAge = 100,            # Hanzlik R; NA uses minAgesToHarvest
                     .endYear = 2035,
                     .bcLevel = "ZONE",             # BEC level for ecoregions: "ZONE" or "SUBZONE"
                     .thlbAge = 160L,               # age at which a stand must reach 6000 g/m2 to be loggable
                     .prescription = NA_character_, # regenPrescriptions row for harvested pixels; NA = "natural"
                     .rep = 1L),                    # replicate number (output folder only)
  ## Each run has its own output folder: <outputRoot>/<unit>/<harvestType>_R<rotationAge>/<prescription
  ## or "natural">/rep<rep>; each unit its own scratch folder, so units can run at once
  paths = list(outputPath = runOutputPath(.unit, .harvestType, .rotationAge, .prescription, .rep,
                                          root = outputRoot),
               scratchPath = file.path("scratch", .unit)),
  ## Every module pinned by commit; the submodule gitlinks in modules/ match these.
  modules = c("PredictiveEcology/Biomass_speciesData@03bd92d317400e37f64a048430539fcff3746452"
              , "PredictiveEcology/localEcozones@0e6afb366b927d7ba558e6adf19659fe445c1cda"        # ecoregions: BEC zones in BC
              , "PredictiveEcology/Biomass_borealDataPrep@b8e4540016f81d05c9d3abfefedeeb988d257de6"
              , "PredictiveEcology/Biomass_speciesFactorial@683d0e666aa4c77764fbf6fe2d47bebfeedb3d0c" # the factorial table speciesParameters fits to
              , "PredictiveEcology/Biomass_speciesParameters@35cc136d4d8ab7c51485888737c5392da6c79437" # growth curves from permanent sample plots
              , "PredictiveEcology/Biomass_yieldTables@6fc7679b2d0c7529a2bcf194f32013639dc0e69e"  # yield curves (init only)
              , "PredictiveEcology/thlbBC@7ddefcc409b38d6791587b31815660a6272c46d9"               # where logging is allowed (THLB)
              , "PredictiveEcology/harvestConstraintsBC@7bc226ce78b58db44b2a273d6149990c7d3214d2" # parks, habitat, scenic areas, watersheds
              , "PredictiveEcology/Biomass_core@ea4d586466a9cd92b9904cf9ca7e477885b5ce26"         # growth
              , "AllenLarocque/simpleHarvestPlanning@af932e669fb5dc39229ecc57d741e2f43b0addf3"    # plan: Hanzlik cut, written as planned rows
              , "AllenLarocque/disturbanceApply_LandR@3fa0ba21cab9f3af55314c21282214490be26297"   # apply: removes the planned biomass
              , "AllenLarocque/regenerate_LandR@d1de7046ef6efe86384381c33166431a03c4ac0c"),       # replant: regenPrescriptions
  times = list(start = 2025, end = .endYear),
  ## the project's own library; module reqdPkgs are added by setupProject
  packages = c("AllenLarocque/disturbanceTable@a38702bde0351b4797d037264fa85957de2a4647" # the disturbance table the chain shares
               , "PredictiveEcology/SpaDES.core@development (>= 3.2.1.9053)"
               , "PredictiveEcology/timberSupply@development (>= 0.0.0.9004)" # bcManagementUnit(), for the study area
               , "PredictiveEcology/LandR@development (>= 1.2.0.9064)"        # the SCANFI grid below
               , "terra", "sf", "data.table"),
  options = list(reproducible.shapefileRead = "terra::vect"),
  params = list(
    .globals = list(.studyAreaName = .unit, .plots = NA,
                    .useCache = c(".inputObjects", "init")),
    Biomass_speciesParameters = list(.plots = "png", standAgesForFitting = c(0, 100),
                                     balanceGrowth = TRUE), # lets spruce, fir and pine grow side by side
    localEcozones = list(bcLevel = .bcLevel),
    Biomass_yieldTables = list(maxAge = .thlbAge),
    thlbBC = list(age = .thlbAge),
    simpleHarvestPlanning = list(hanzlik = TRUE, harvestType = .harvestType, rotationAge = .rotationAge,
                                 harvestPriority = 2.5,        # before apply (3) and replant (3.5), before growth (5, 6)
                                 writeDisturbanceTable = TRUE, # the cut becomes planned rows of disturbanceTable
                                 harvestPrescription = .prescription),
    disturbanceApply_LandR = list(checkMassBalance = TRUE)    # massBalance_<year>.csv next to planned/applied
  ),
  ## objects; each may use the ones above it. The area, in longitude/latitude:
  .area = timberSupply::bcManagementUnit(.unit, crs = "EPSG:4326"),
  ## the model grid: SCANFI 2020 land cover, kept in SCANFI's projection, aggregated 30 m -> 240 m
  rasterToMatch = reproducible::Cache(LandR::prepInputs_SCANFI_LCC_FAO(year = 2020, destinationPath = paths$inputPath,
                                                                       cropTo = .area, maskTo = .area, projectTo = NA)) |>
    terra::aggregate(fact = 240 / 30),
  studyArea = sf::st_as_sf(terra::project(.area, terra::crs(rasterToMatch))),
  ## Regeneration prescriptions (format: disturbanceTable::validateRegenPrescriptions()).
  ## "natural" plants nothing; pl70sx30 plants lodgepole pine and white spruce one year after the
  ## harvest. Species codes are LandR's; both are in TSA 40's species list (another unit may lack them).
  regenPrescriptions = data.table::data.table(
    prescription = c("natural", "pl70sx30"),
    speciesMix = list(numeric(0), c(Pinu_con = 0.7, Pice_gla = 0.3)),
    regenDelay = c(0L, 1L)),
  outputs = rbind(
    data.frame(objectName = c("harvestSummary", "harvestStats", "thlb", "yieldTablesCumulative", "yieldTablesId"),
               saveTime = .endYear, fun = "saveRDS", package = "base"),
    data.frame(objectName = "cumulativeHarvestMap", saveTime = times$start:.endYear,
               fun = "writeRaster", package = "terra"))
)

## Module init order, as in a run without the apply and replant modules. Both of them expect and
## create cohortData and pixelGroupMap; with those dependency cycles the automatic order ran
## Biomass_yieldTables' init before Biomass_borealDataPrep had made cohortData. Modules not listed
## here (if any are added) init after these.
initOrder <- c("localEcozones", "Biomass_speciesFactorial", "Biomass_speciesData", "Biomass_borealDataPrep",
               "Biomass_speciesParameters", "Biomass_core", "Biomass_yieldTables", "thlbBC",
               "harvestConstraintsBC", "simpleHarvestPlanning", "disturbanceApply_LandR", "regenerate_LandR")
out$loadOrder <- union(intersect(initOrder, unlist(out$modules)), unlist(out$modules))

if (isTRUE(doRun)) {
  sim <- SpaDES.core::simInitAndSpades2(out)
  message(runFinishedMarker)
}
