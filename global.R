## LandR forest growth with harvest on a BC Timber Supply Area, through the harvest chain
##   planner (plan) -> disturbanceApply_LandR (apply) -> regenerate_LandR (replant)
## which runs each year before LandR growth (Biomass_core). Fire is optional (`.fire`, R/fire.R and
## docs/fire.md): a fire module's burns become applied wildfire rows of the same chain. No CBM yet. The planner reads
## the shared stand inventory (standInventory_LandR, built each year before the harvest) and the
## shared THLB and harvest constraints (harvestConstraints_BC, built once at init). The planner is
## set by `.planner`: "simple" (simpleHarvestPlanning, a Hanzlik cut each year) or "ws3"
## (biomass_ws3Harvest: the ws3 optimiser, in Python through reticulate, plans every 10 years from
## the yield curves of biomass_yieldTablesWS3, or of the module `.existingCurves` names (yieldCurves_LandR,
## yieldCurves_FEMIC or yieldCurves_RSYC);
## each year's slice of the plan becomes planned rows).
##
## Run from this folder: Rscript global.R. Set `doRun <- FALSE` first to stop after setupProject().
## The first run in a new project installs the packages and may then ask for a fresh R session
## ("Please restart R"): run Rscript global.R once more.
## The settings are the `defaultDots` below. To change one for a run, define it before sourcing
## this file, e.g.  .unit <- "TSA24"; source("global.R"). experiment.R does that for many runs.
## `outputRoot` (default "outputs") is the folder the run's output folder goes under.
## A run records itself in runManifest.dcf in its output folder and stops if that folder already holds
## an earlier run's yearly files, unless .overwrite is TRUE (R/checks.R, prepareRunFolder()).
##
## Do not add LandRCBM_partialDisturbance: it also removes harvested biomass and replants, so the
## harvest would be removed twice.
if (!exists("doRun")) doRun <- TRUE
if (!exists("outputRoot")) outputRoot <- "outputs"

## Project library first, PE r-universe first in repos (see R/launcherSetup.R); the run manifest (R/checks.R)
source("R/curveSettings.R")
source("R/launcherSetup.R")
source("R/checks.R")
source("R/studyArea.R")
source("R/fire.R")

## The harvest planner: "simple" (simpleHarvestPlanning) or "ws3" (biomass_ws3Harvest with
## biomass_yieldTablesWS3). Set here rather than in `defaultDots` because the module list, packages,
## parameters and outputs below depend on it, and not all of setupProject()'s arguments see the dots.
if (!exists(".planner")) .planner <- "simple"
checkPlanner(.planner)
## The ws3 planner's yield curves (R/curveSettings.R, R/launcherSetup.R, plannerModules()), chosen by
## two settings, set here as .planner is and recorded in the run manifest, not in the output folder name.
## .existingCurves: the curves of the stands that exist. "landrSingleSpecies" (default: the module
## biomass_yieldTablesWS3, LandR's curves by species, site quality and ecoregion, with LandR's stand
## classes), "landrMixFromBareGround" (yieldCurves_LandR: Biomass_yieldTables' tables, every species set
## grown together from bare ground, with a stand class per species set and ecoregion; ws3 planner only),
## "landrFromCohorts" (yieldCurves_LandR: curves grown on from the stands' own cohorts at each plan; ws3
## planner only, with .regenCurves "landrMixFromBareGround" or "landrMixHeadstart"), "femic" (yieldCurves_FEMIC: the BC planners' FEMIC
## curves of the unit, VDYP7 natural stands, with FEMIC's analysis units as stand classes; ws3 planner
## and units listed in its data/femicUnits.csv only) or "rsyc" (yieldCurves_RSYC: RSYC's national
## remote-sensing curves by ecodistrict and leading species, with those as stand classes; ws3 planner
## only, any unit).
## .regenCurves: the curves of regenerating stands. NA (default): clear-cut stands keep their own
## curve, as before. "landrMixFromBareGround" or "landrMixHeadstart" (curves where serotinous and
## resprouting species grow alone for the first years): with the bare-ground curves or the from-cohorts
## ones (which need one of them); the pairs that need planting stop the run. With "landrFromCohorts",
## yieldCurves_LandR hands biomass_ws3Harvest a regenCurveMap (also with landrMixFromBareGround + landrMixHeadstart,
## whose next plan puts a cut stand back on its plain curve), so clear-cut stands regenerate on these curves.
## .yieldSource ("landr", "femic", "rsyc") is the old name of .existingCurves ("landr" is
## "landrSingleSpecies"); setting both stops the run.
if (!exists(".yieldSource")) .yieldSource <- NULL
if (!exists(".existingCurves")) .existingCurves <- NULL
if (!exists(".regenCurves")) .regenCurves <- NULL
.curves <- curveSettings(.yieldSource, .existingCurves, .regenCurves)  # list(existing, regen)
checkCurveSettings(.curves$existing, .curves$regen, .planner)
## The biomass-to-merchantable-volume conversion of LandR's yield curves (the volumeConversion of
## biomass_yieldTablesWS3 and yieldCurves_LandR; R/launcherSetup.R, checkVolumeConversion()): a
## biomassVolumeConversion method, "boudewynSplit" by default ("boudewynInverse" gives the curves of
## module versions 0.2 to 0.3). .volumeConversionCompare: further methods biomass_yieldTablesWS3 also
## converts every curve with, into its output yieldCurvesCompare (the plan does not use them); empty
## (default): none. .volumeConversion applies to .planner "ws3" with .existingCurves "landrSingleSpecies"
## or a bare-ground value, .volumeConversionCompare to "landrSingleSpecies" only. Set here, as
## .existingCurves is; recorded in the run manifest, not in the output folder name.
if (!exists(".volumeConversion")) .volumeConversion <- volumeConversionDefault
if (!exists(".volumeConversionCompare")) .volumeConversionCompare <- character(0)
checkVolumeConversion(.volumeConversion, .volumeConversionCompare, .planner, .curves$existing)
## How yieldCurves_LandR turns a mixed stand's biomass into volume (its volumeRule): "leadFixed"
## (default: the whole stand's biomass converted with the Boudewyn keys of one leading species per
## curve), "leadEachAge" or "perSpecies" (see the module). Bare-ground curves only; recorded in the run
## manifest.
if (!exists(".volumeRule")) .volumeRule <- volumeRuleDefault
checkVolumeRule(.volumeRule, .planner, .curves$existing)
## .existingCurves "landrFromCohorts": the number of curves yieldCurves_LandR groups the grown pixel
## groups into (its nCurveGroups), a target raised to the strata count when a plan has more, with a
## warning; the ws3 model also holds the regenerated-stand curves. Recorded in the run manifest as set;
## NA for other curves.
if (!exists(".nCurveGroups")) .nCurveGroups <- nCurveGroupsDefault
checkNCurveGroups(.nCurveGroups, .planner, .curves$existing)
## Fire (R/fire.R): "none" (no fire, as before), "scfm" or "fireSense" (predict only, from the stored
## fits in the fireSense ledgers; needs its own package library and other vegetation pins, docs/fire.md). Burned cells become applied wildfire rows
## and lose their cohorts (disturbanceApply_LandR), then regenerate by LandR's serotiny and
## resprouting (regenerate_LandR), in the fire year. Set here, as .planner is.
if (!exists(".fire")) .fire <- "none"
checkFire(.fire)
checkFireLibrary(.fire)  # fireSense: its own package library (R/fire.R)
## Climate of a fireSense run (R/fire.R, climateParams()): "projected" (default: each year its own year
## of canClimateData's projection, CNRM-ESM2-1 SSP3-7.0) or "historical" (each year an observed year
## drawn from the years 1986-2024, seeded by .seed) or "projected-endOfCentury" (as "projected" to
## 2100, then seeded draws from 2071-2100). fireSense only.
if (!exists(".climate")) .climate <- "projected"
checkClimate(.climate, .fire)
## scfm's fire multiplier (R/fire.R): scales the burn rate estimated from the fire history (1.5 = half
## as much again). 1 (default) changes nothing. scfm only.
if (!exists(".fireMultiplier")) .fireMultiplier <- 1
checkFireMultiplier(.fireMultiplier, .fire)
## fireSense: climate variables added to the ignition covariates (R/fire.R), e.g. "Tmax_sm" on TSA 40,
## whose zone 9.1.1 ignition fit uses it. Empty (default): fireSense's own list, as before.
if (!exists(".fireSenseIgnitionClimate")) .fireSenseIgnitionClimate <- character(0)
checkFireSenseIgnitionClimate(.fireSenseIgnitionClimate, .fire)
## fireSense: the stored fits to predict from (R/fire.R, fireSenseFitFiles()): "latest" (default: each zone's
## newest fit, so a run can mix files) or the name of one set, e.g. "Baseline_20261210".
if (!exists(".fireSenseFits")) .fireSenseFits <- "latest"
checkFireSenseFits(.fireSenseFits, .fire)
## Whether the fire model's burns change the forest (R/fire.R, checkFireApply()): TRUE (default), as
## before; FALSE runs the fire model's set-up and calculations without applying its burns.
if (!exists(".fireApply")) .fireApply <- TRUE
checkFireApply(.fireApply, .fire)
startYear <- 2025      # the first simulated year; also ws3's period 0
ws3PeriodLength <- 10L # years per ws3 planning period, and between its plans (ws3 planner only)
## Site-quality bins (a cohort's maxANPP as a share of its species' largest: low / med / high), set once
## for standInventory_LandR (the stands' curveID) and biomass_yieldTablesWS3 (the curves' keys), so a
## stand's curveID names a curve built with the same bins. biomass_ws3Harvest's legacy path
## (curveSource = "ws3YieldCurves") bins with c(0.33, 0.67) internally: the three must agree.
siteQualityBins <- c(0.33, 0.67)
launcherProjectLibrary()
launcherRepos()

## Bootstrap (SpaDES.project vignette pattern): the only manual install is SpaDES.project itself,
## from r-universe, the one exception to "packages only through setupProject()" (it is what provides
## setupProject()); setupProject() below installs everything else.
minSpaDESproject <- "1.2.0.9048"
installedSP <- tryCatch(as.character(utils::packageDescription("SpaDES.project", fields = "Version")),
                        warning = function(w) NA_character_, error = function(e) NA_character_)
if (is.na(installedSP) || package_version(installedSP) < minSpaDESproject)
  install.packages("SpaDES.project")

## .gitignore holds the generic entries; setupProject() would add run-specific folders to it
options(SpaDES.project.gitignore = FALSE)

## Biomass_core, pinned (fireSense: its modsForFireSense pin). Biomass_yieldTables runs the same commit
## for its yield curves: its default (moduleNameAndBranch "PredictiveEcology/Biomass_core@development
## (>= 1.3.9)") downloads that branch's head into its submodules/ folder whenever its init is not taken
## from the cache, which is code that is not pinned. A NULL would make it use the simulation's module
## paths, which fails with scfm (two module folders, R/runBiomass_core.R digests one Biomass_core in
## each), so it gets the pinned reference instead.
biomassCoreModule <- vegetationModule("Biomass_core", "ea4d586466a9cd92b9904cf9ca7e477885b5ce26", .fire)

out <- SpaDES.project::setupProject(
  name = "harvestIntegration",
  useGit = "sub",   # modules are git submodules of this repository, checked out at the pins below
  .unit = .unit,
  .harvestType = .harvestType,
  .rotationAge = .rotationAge,
  .endYear = .endYear,
  .bcLevel = .bcLevel,
  .thlbAge = .thlbAge,
  .thlbMethod = .thlbMethod,
  .standInventory = .standInventory,
  .includeDeferrals = .includeDeferrals,
  .prescription = .prescription,
  .planner = .planner,
  .harvestAreaTarget = .harvestAreaTarget,
  .fire = .fire,
  .climate = .climate,
  .fireMultiplier = .fireMultiplier,
  .fireSenseIgnitionClimate = .fireSenseIgnitionClimate,
  .fireSenseFits = .fireSenseFits,
  .fireApply = .fireApply,
  .rep = .rep,
  .seed = .seed,
  .overwrite = .overwrite,
  defaultDots = list(.unit = "TSA40",               # a BC Timber Supply Area or Tree Farm Licence, e.g. "TSA24", "TFL48"
                     .harvestType = "clearcut",     # or "partial" (dominant species only; simple planner only)
                     .rotationAge = 100,            # Hanzlik R of the simple planner; NA uses minAgesToHarvest.
                                                    # ws3 does not use it (output folder name only)
                     .endYear = 2035,
                     .bcLevel = "ZONE",             # BEC level for ecoregions: "ZONE" or "SUBZONE"
                     .thlbAge = 160L,               # age at which a stand must reach 6000 g/m2 to be loggable
                     .thlbMethod = "matchArea",     # official THLB fraction -> THLB: "matchArea" (official area
                                                    # per unit) or "threshold" (fraction >= 0.5)
                     .standInventory = TRUE,        # planner reads stand age and leading species from standInventory
                     .includeDeferrals = FALSE,     # TRUE: old-growth priority deferral areas are no harvest
                     .prescription = NA_character_, # regenPrescriptions row for harvested pixels; NA = "natural"
                     .harvestAreaTarget = NA_real_, # harvested area per year (true ha), for either planner;
                                                    # NA: each planner's own level (simple: Hanzlik; ws3: max
                                                    # volume under even flow). Not in the output folder name
                     .rep = 1L,                     # replicate number (output folder only)
                     .seed = 1L,                    # random seed of the simulation years (see the end of this file)
                     .overwrite = FALSE),           # TRUE: delete an earlier run's yearly files and manifest first
  ## Each run has its own output folder: <outputRoot>/<unit>/<harvestType>_R<rotationAge>/<prescription
  ## or "natural">/rep<rep>; each unit its own scratch folder, so units can run at once
  paths = list(outputPath = runOutputPath(.unit, .harvestType, .rotationAge, .prescription, .rep,
                                          root = outputRoot),
               scratchPath = file.path("scratch", .unit)),
  ## Every module pinned by commit; the submodule gitlinks in modules/ match these. The planner's
  ## modules (the last ones) follow .planner.
  modules = c("PredictiveEcology/Biomass_speciesData@03bd92d317400e37f64a048430539fcff3746452"
              , "PredictiveEcology/localEcozones@0e6afb366b927d7ba558e6adf19659fe445c1cda"        # ecoregions: BEC zones in BC
              , fireDataPrepModules(.fire)                                                        # fireSense: its data prep, before Biomass_borealDataPrep (R/fire.R)
              , vegetationModule("Biomass_borealDataPrep", "b8e4540016f81d05c9d3abfefedeeb988d257de6", .fire) # fireSense: modsForFireSense (R/fire.R)
              , "PredictiveEcology/Biomass_speciesFactorial@683d0e666aa4c77764fbf6fe2d47bebfeedb3d0c" # the factorial table speciesParameters fits to
              , "PredictiveEcology/Biomass_speciesParameters@35cc136d4d8ab7c51485888737c5392da6c79437" # growth curves from permanent sample plots
              , "PredictiveEcology/Biomass_yieldTables@6fc7679b2d0c7529a2bcf194f32013639dc0e69e"  # yield curves (init only)
              , "AllenLarocque/harvestConstraints_BC@69b557b131d17c4662cb5350a410a04c1514dc3a"    # THLB and harvest-constraint zones and rules
              , biomassCoreModule                                                                  # growth; fireSense: modsForFireSense
              , "AllenLarocque/standInventory_LandR@c2ec3ca88b786921a2e8785b003a4718e9d37132"     # stand inventory, each year before the harvest
              , "AllenLarocque/disturbanceApply_LandR@f8c4c12f83d77f5d5b1761c3d6c5a1e790cdc883"   # apply: removes the planned biomass (and burned cohorts)
              , "AllenLarocque/regenerate_LandR@3784e134adb106e3ec1ff14dee6cc0906c295287"         # replant: regenPrescriptions (and post-fire regeneration)
              , plannerModules(.planner, existingCurves = .curves$existing, regenCurves = .curves$regen) # plan and its curves (R/launcherSetup.R)
              , fireModules(.fire)),                                                              # fire (R/fire.R)
  times = list(start = startYear, end = .endYear),
  ## the project's own library; module reqdPkgs are added by setupProject. GitHub packages are
  ## pinned by commit, not by branch, so a run installs the same code whenever it is set up
  ## (the fire slot's packages come first: scfm's modules ask for PredictiveEcology/scfmutils, and the
  ## fork's commit, which has the fire multiplier, must be the one installed)
  packages = c(firePackages(.fire)                                                       # R/fire.R
               , "AllenLarocque/disturbanceTable@1c7e598250e005df4d21762e9a79dccfc18b04e6" # the disturbance table the chain shares
               , "AllenLarocque/integrationSchemas@10e542c34c326820d4dd20d374f117730c82744a (>= 0.5.0)" # inventory, THLB, constraints schemas
               , "PredictiveEcology/SpaDES.core@8112c1cd37c1cf314b42f8fe9e9315ff0dea8105 (>= 3.2.1.9082)" # development, 2026-11-27
               , "PredictiveEcology/reproducible@5f9a985e6006b0adc095599dab9d9770fac441c2 (>= 3.3.0.9003)" # development, 2026-12-16, for every setting:
                                                                                         # it has the resume of a cut-short download (PE #692) that fireSense's
                                                                                         # NBAC download needs, and meets forestInputs' floor (>= 3.3.0.9001)
               , "PredictiveEcology/forestInputs@291608777ce27d7b45442a0d606c5533d6bbfdcf (>= 0.0.1.9006)" # development, 2026-12-14. Not used by the pinned LandR, but the
                                                                                         # modules ask for LandR@development, whose head needs it, so Require
                                                                                         # installs it: pinned, so that it does not move reproducible
               , "ianmseddy/PSPclean@584a3bb8168fd19b91d9439fe4e5ef304e18cfc3 (>= 1.0.0.9009)" # development, 2026-11-26: the sample plots behind the growth curves.
                                                                                         # Biomass_speciesParameters asks for the development head, which since
                                                                                         # 2026-12-08 (1.0.0.9011) reads other BC plots, from www.for.gov.bc.ca
               , "PredictiveEcology/timberSupply@4659232d9ef63e1c8ef81885ab8a8be200686b21 (>= 0.0.0.9005)" # development, 2026-11-24; bcManagementUnit(), as harvestConstraints_BC needs
               , landrPackage(.fire)                                           # the SCANFI grid below (R/fire.R)
               , "terra", "sf", "data.table"
               , if (.planner == "ws3") "reticulate (>= 1.41)"),                 # py_require(), below
  ## spades.recoveryMode off: SpaDES.core's default (1) copies each event's file-backed rasters into
  ## scratch/<unit>/._rmo before the event, for restartSpades(), and does not remove the copies: a
  ## 200-year fireSense run on TSA 40 left 701 GB and filled the disk. Runs here are not restarted,
  ## and results do not depend on it (docs/fireSense-integration-issues.md, entry 9)
  options = list(reproducible.shapefileRead = "terra::vect", spades.recoveryMode = FALSE),
  params = list(
    .globals = c(list(.studyAreaName = .unit, .plots = NA,
                      .useCache = c(".inputObjects", "init")),
                 ## the ws3 planning period, read by biomass_yieldTablesWS3 and biomass_ws3Harvest
                 if (.planner == "ws3") list(ws3PeriodLength = ws3PeriodLength)),
    Biomass_speciesParameters = list(.plots = "png", standAgesForFitting = c(0, 100),
                                     balanceGrowth = TRUE), # lets spruce, fir and pine grow side by side
    localEcozones = list(bcLevel = .bcLevel),
    ## the tables run to .thlbAge, or to 300 years when yieldCurves_LandR makes the curves (a landrMix*
    ## value): harvestConstraints_BC reads them only up to .thlbAge, so the THLB and green-up are the same
    Biomass_yieldTables = list(maxAge = yieldTablesMaxAge(.curves$existing, .curves$regen, .thlbAge),
                               moduleNameAndBranch = biomassCoreModule),
    harvestConstraints_BC = list(thlbAge = .thlbAge, thlbMethod = .thlbMethod,
                                 includeDeferrals = .includeDeferrals),
    ## stratum and curveID in the stand inventory (the module's default since 0.3.0 leaves them NA);
    ## biomass_ws3Harvest's curveSource = "yieldCurves" reads curveID. With .existingCurves "femic", the
    ## standClassifier of yieldCurves_FEMIC classifies them (FEMIC analysis units; siteQualityBins unused);
    ## with "rsyc", that of yieldCurves_RSYC (ecodistrict x leading species; siteQualityBins unused);
    ## with "landrMixFromBareGround", that of yieldCurves_LandR (species set x ecoregion; siteQualityBins unused)
    standInventory_LandR = list(classifyStands = TRUE, siteQualityBins = siteQualityBins),
    simpleHarvestPlanning = list(hanzlik = TRUE, harvestType = .harvestType, rotationAge = .rotationAge,
                                 harvestPriority = 2.5,        # before apply (3) and replant (3.5), before growth (5, 6)
                                 writeDisturbanceTable = TRUE, # the cut becomes planned rows of disturbanceTable
                                 harvestPrescription = .prescription,
                                 useHarvestConstraints = TRUE,  # rotation ages and no-harvest zones from harvestConstraints
                                 useStandInventory = .standInventory,
                                 harvestAreaTarget = .harvestAreaTarget), # NA: the Hanzlik cut
    ## not cached: they leave state a cached event cannot restore (the ws3 model, a Python object
    ## biomass_ws3Harvest builds at its first plan; the yield-curve lookup tables loaded into the session)
    ## volumeConversion, volumeConversionCompare: .volumeConversion and .volumeConversionCompare
    biomass_yieldTablesWS3 = list(.useCache = FALSE, siteQualityBins = siteQualityBins,
                                  volumeConversion = .volumeConversion,
                                  volumeConversionCompare = .volumeConversionCompare),
    ## .existingCurves "femic": the unit's FEMIC curves (TSA40 -> "40"), VDYP7 natural-stand curves for all
    ## stands; with its curveFallbacks for strata FEMIC has no curve for
    ## not cached: its init returns functions (the stand classifier, the fallbacks) that must not come
    ## back from a cache; the slow VRI site layers have their own Cache() inside the module
    yieldCurves_FEMIC = list(.useCache = FALSE, femicUnit = femicUnitOf(.unit), curveSet = "unmanaged"),
    ## .existingCurves "rsyc": RSYC's national curves for every ecodistrict of the study area x LandR
    ## species, total volume converted to merchantable with Boudewyn's Table 14 rows of the
    ## jurisdiction (the units here are BC management units); with its curveFallbacks for species
    ## without a published curve (e.g. planted later). Not cached, as yieldCurves_FEMIC (its init
    ## returns functions); it caches the ecodistrict rasterisation and the curves inside
    yieldCurves_RSYC = list(.useCache = FALSE, jurisdiction = "BC"),
    ## .existingCurves "landrMixFromBareGround": curves of Biomass_yieldTables' bare-ground tables, one per
    ## leading species, species set and ecoregion (and, with .regenCurves "landrMixHeadstart", head-start
    ## curves for regenerating stands; Biomass_yieldTables' headstartYears, 5 by default, makes the tables).
    ## Not cached, as yieldCurves_FEMIC (its init returns functions: the classifier and fallbacks)
    ## .existingCurves "landrFromCohorts": (ws3Horizon is left at 10 in both yieldCurves_LandR and
    ## biomass_ws3Harvest, so the curves are grown as far as the plan looks; set it for both together.)
    ## the pinned Biomass_core it grows the pixel groups with, and
    ## the most curves it groups them into. Given to that value only: the bare-ground curves read neither
    yieldCurves_LandR = c(list(.useCache = FALSE, existingCurves = .curves$existing, regenCurves = .curves$regen,
                               volumeRule = .volumeRule, volumeConversion = .volumeConversion),
                          if (identical(.curves$existing, "landrFromCohorts"))
                            list(biomassCoreModule = biomassCoreModule, nCurveGroups = as.integer(.nCurveGroups))),
    biomass_ws3Harvest = list(.useCache = FALSE,
                              ws3BaseYear = as.integer(startYear), # ws3's period 0
                              curveSource = "yieldCurves",         # development types from standInventory$curveID, curves from the shared yieldCurves table
                              missingCurveAction = "fallback",    # a stand without a curve gets a recorded fallback (missingCurves_year<YYYY>.csv)
                              writeDisturbanceTable = TRUE, # each year's slice of the plan becomes planned rows
                              applyHarvest = FALSE,         # disturbanceApply_LandR applies them
                              harvestPrescription = .prescription,
                              useStandInventory = TRUE,     # stands, ages and leading species from standInventory
                              useThlb = TRUE,               # only THLB cells are operable
                              useHarvestConstraints = TRUE, # the zone rules as native ws3 constraints
                              planPriority = 2.25,          # after the inventory (2)
                              harvestPriority = 2.5,        # before apply (3) and replant (3.5), before growth (5, 6)
                              harvestAreaTarget = .harvestAreaTarget, # NA: even flow of volume
                              ## ws3's spatial allocation draws cells with Python's numpy.random, which
                              ## set.seed() does not reach: seeded from (.seed, plan year) before each
                              ## plan's allocation, so runs with the same .seed place the same cells
                              pythonSeed = as.integer(.seed)),
    disturbanceApply_LandR = list(checkMassBalance = TRUE)    # massBalance_<year>.csv next to planned/applied
  ) |> utils::modifyList(fireParams(.fire, climate = .climate, seed = .seed, fireMultiplier = .fireMultiplier, apply = .fireApply, fits = .fireSenseFits)),  # the fire slot's parameters (R/fire.R); none for "none"
  ## objects; each may use the ones above it. The area, in longitude/latitude: the management unit from
  ## the BC Data Catalogue, downloaded once through prepInputs() (R/studyArea.R)
  .area = bcManagementUnitArea(.unit, destinationPath = paths$inputPath),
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
  ## standInventory each year (built at priority 2, before the harvest, and saved at the end of the
  ## year unchanged): checkZoneShares() (R/checks.R) reads it. harvestSummary, harvestStats and
  ## cumulativeHarvestMap are simpleHarvestPlanning's.
  outputs = rbind(
    data.frame(objectName = c(if (.planner == "simple") c("harvestSummary", "harvestStats"),
                              "thlb", "yieldTablesCumulative", "yieldTablesId"),
               saveTime = .endYear, fun = "saveRDS", package = "base"),
    data.frame(objectName = "standInventory", saveTime = times$start:.endYear,
               fun = "saveRDS", package = "base"),
    if (.planner == "ws3")  # ws3's plan of each period (its planned volume per period)
      data.frame(objectName = "ws3HarvestSchedule", saveTime = seq(times$start, .endYear, by = ws3PeriodLength),
                 fun = "saveRDS", package = "base"),
    ## with comparison methods only (then ws3 with LandR's curves; checkVolumeConversion()): the curves
    ## the plan used (yieldCurves, its conversion column names the method) and the same curves converted
    ## with every method (yieldCurvesCompare), at each plan, as the curves are updated before it
    if (length(.volumeConversionCompare))
      data.frame(objectName = c("yieldCurves", "yieldCurvesCompare"),
                 saveTime = rep(seq(times$start, .endYear, by = ws3PeriodLength), each = 2),
                 fun = "saveRDS", package = "base"),
    if (.planner == "simple")  # simpleHarvestPlanning's
      data.frame(objectName = "cumulativeHarvestMap", saveTime = times$start:.endYear,
                 fun = "writeRaster", package = "terra"),
    if (.fire != "none")  # each year's burn map (saved at the end of the year, after the burn), and
      ## the last pixel groups (NA = off the landscape, where burns are not recorded; scripts/check-run.R)
      data.frame(objectName = c(rep("rstCurrentBurn", .endYear - times$start + 1), "pixelGroupMap"),
                 saveTime = c(times$start:.endYear, .endYear), fun = "writeRaster", package = "terra"))
)
## parameters of the modules in this run only (the other planner's are dropped)
out$params <- out$params[names(out$params) %in% c(".globals", unlist(out$modules))]

## .existingCurves "femic": the unit must be one yieldCurves_FEMIC has curves for (its data/femicUnits.csv,
## in the module folder setupProject() has checked out; the module path can hold several folders)
checkCurveSettings(.curves$existing, .curves$regen, out$.planner, out$.unit, modulePath = out$paths$modulePath)

## fireSense: climateYear must be checked out at its pin, Allen's fork (R/fire.R); an older checkout
## would ignore the "projected-endOfCentury" parameters
checkClimateYearCheckout(.fire, out$paths$modulePath)

## the integrationSchemas the pin above installs; a module pinning an older commit can downgrade it
checkPackageVersion("integrationSchemas", integrationSchemasVersion)  # R/launcherSetup.R

## ws3 runs in Python, through reticulate: declare its pinned version before Python starts (the
## module inits import it). reticulate may still bind an existing environment that holds another
## version, so a run checks it at once, before the data preparation (checkWs3Version(); this starts
## Python, which py_require() must precede). Setup only (doRun FALSE) does not start Python.
## PYTHONHASHSEED fixes Python's string hashing (and so the iteration order of its sets) for the
## session; it is read when Python starts. ws3's random generators are seeded by biomass_ws3Harvest
## (its pythonSeed parameter, set to .seed above), from (.seed, plan year) before each plan's spatial
## allocation.
## Settings ws3 does not honour stop here (checkPlannerSettings(), R/launcherSetup.R), as does a
## Python already started without the hash seed (checkPythonHashSeed()).
if (out$.planner == "ws3") {
  checkPlannerSettings(out$.planner, out$.harvestType, out$.standInventory)
  checkPythonHashSeed()
  Sys.setenv(PYTHONHASHSEED = "0")
  reticulate::py_require(c(paste0("ws3==", ws3Version), "pulp"))  # ws3Version: R/launcherSetup.R
  if (isTRUE(doRun)) checkWs3Version()  # not in setup-only mode (doRun FALSE): Python stays unstarted
}

## Module init order, as in a run without the apply and replant modules. Both of them expect and
## create cohortData and pixelGroupMap, and the planner reads cohortData and writes disturbanceTable;
## SpaDES removes the dependency edges on the resulting cycles (through Biomass_yieldTables and
## harvestConstraints_BC), and the automatic order ran Biomass_yieldTables' init before
## Biomass_borealDataPrep had made cohortData. The two modules' loadOrder metadata places them after
## Biomass_borealDataPrep and Biomass_core but cannot order the other modules, so this stays. Modules
## not listed here (if any are added) init after these. standInventory_LandR inits before the planner
## (its yearly build, priority 2, runs before the planning, 2.25 for ws3, and the harvest, 2.5, either
## way). Only the modules of the run are kept, so one order serves both planners. fireSense's data
## preparation inits before Biomass_borealDataPrep (fireSenseDataPrepModules, R/fire.R); in the other
## settings these modules are absent, so their order is as before. yieldCurves_FEMIC (.existingCurves
## "femic") inits after Biomass_core (it reads pixelGroupMap and checks cohortData's species) and before
## standInventory_LandR, which uses the standClassifier it creates; absent with "landrSingleSpecies".
## yieldCurves_RSYC (.existingCurves "rsyc") takes the same place, for the same reasons (it reads
## pixelGroupMap and species). yieldCurves_LandR (.existingCurves "landrMixFromBareGround" or
## "landrFromCohorts"; its fromCohorts event, priority 1, runs before standInventory_LandR's build, 2, and
## biomass_ws3Harvest's plan, 2.25) takes it too, after
## Biomass_yieldTables (its tables) and harvestConstraints_BC, and for the same reasons: it reads
## cohortData and pixelGroupMap, and creates the standClassifier standInventory_LandR uses.
initOrder <- c("localEcozones", "Biomass_speciesFactorial", "Biomass_speciesData", fireSenseDataPrepModules,
               "Biomass_borealDataPrep",
               "Biomass_speciesParameters", "Biomass_core", "Biomass_yieldTables", "harvestConstraints_BC",
               "yieldCurves_LandR", "yieldCurves_FEMIC", "yieldCurves_RSYC", "standInventory_LandR", "simpleHarvestPlanning",
               "biomass_yieldTablesWS3", "biomass_ws3Harvest",
               "disturbanceApply_LandR", "regenerate_LandR", fireInitOrder)
out$loadOrder <- union(intersect(initOrder, unlist(out$modules)), unlist(out$modules))

if (isTRUE(doRun)) {
  ## Run manifest (R/checks.R): refuse a folder with an earlier run's yearly files (unless .overwrite),
  ## record the run as "running", and as "completed" once it has finished; the checks read only
  ## completed runs, so years of two runs are never mixed.
  ## (the settings as setupProject() resolved them, defaults included, are the dot elements of `out`)
  ## (first, for a fireSense run on a named set of fits: its files must be readable, R/fire.R)
  if (identical(out$.fire, "fireSense")) {
    googledrive::drive_deauth()  # the ledgers are public: no sign-in
    checkFireSenseFitFiles(out$.fireSenseFits, out$paths$inputPath)
  }
  prepareRunFolder(out$paths$outputPath, overwrite = out$.overwrite)
  settingNames <- c(".unit", ".harvestType", ".rotationAge", ".bcLevel", ".thlbAge", ".thlbMethod",
                    ".standInventory", ".includeDeferrals", ".prescription", ".planner", ".harvestAreaTarget",
                    ".fire", ".climate", ".fireMultiplier", ".fireSenseIgnitionClimate", ".fireSenseFits", ".fireApply", ".rep", ".seed")
  runSettings <- stats::setNames(out[settingNames], sub("^\\.", "", settingNames))
  ## the manifest holds one value per setting: the extra ignition variables as one string ("" = none)
  runSettings$fireSenseIgnitionClimate <- ignitionClimateManifestValue(runSettings$fireSenseIgnitionClimate)
  ## set before setupProject(), as .planner's module list is; NA for the simple planner (no curves)
  runSettings$yieldSource <- manifestYieldSource(.curves$existing, out$.planner)  # the old field: "landr", "femic", "rsyc", else NA
  runSettings <- c(runSettings, manifestCurves(.curves$existing, .curves$regen, out$.planner))
  ## set before setupProject(), as .existingCurves is; NA without LandR's curves
  runSettings <- c(runSettings, manifestVolumeConversion(.volumeConversion, .volumeConversionCompare,
                                                         out$.planner, .curves$existing))
  ## NA unless yieldCurves_LandR makes the curves
  runSettings$volumeRule <- manifestVolumeRule(.volumeRule, out$.planner, .curves$existing)
  ## NA unless the curves are grown from the cohorts
  runSettings$nCurveGroups <- manifestNCurveGroups(.nCurveGroups, out$.planner, .curves$existing)
  writeRunManifest(out$paths$outputPath, startYear = out$times$start, endYear = out$times$end,
                   settings = effectivePlannerSettings(runSettings, out$.planner))
  ## The seed is set after the module inits and before the first harvest: inits taken from the cache
  ## draw no random numbers and the same inits computed afresh may, so a seed set earlier would make
  ## a run depend on what was cached. The same settings and seed give the same simulation years.
  out <- fireSetup(out)  # R/fire.R (fireSense: public Drive access, no token; studyArea_fireSense)
  sim <- SpaDES.core::simInit2(out)
  ## (the planner's first simulation-year event: simpleHarvestPlanning's harvest, or ws3's plan)
  sim <- SpaDES.core::spades(sim, events = list(.stopBefore = plannerFirstEvent(out$.planner)))
  ## the THLB must come from the official THLB of every unit (R/checks.R)
  checkThlbReport(sim$thlbReport)
  set.seed(out$.seed)
  ## (ws3's Python random generators: biomass_ws3Harvest's pythonSeed, in the parameters above)
  sim <- SpaDES.core::spades(sim)
  completeRunManifest(out$paths$outputPath)
  message(runFinishedMarker)
}
