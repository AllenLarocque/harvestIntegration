# harvestIntegration

A [SpaDES](https://spades.predictiveecology.org) project that runs LandR forest growth with harvest on
a BC Timber Supply Area (first study area: TSA 40), through a chain of three harvest modules that
share one disturbance table:

1. **plan**: [`simpleHarvestPlanning`](https://github.com/AllenLarocque/simpleHarvestPlanning) chooses
   the year's cut (Hanzlik formula on the timber harvesting land base) and writes it as planned rows
   of `disturbanceTable`;
2. **apply**: [`disturbanceApply_LandR`](https://github.com/AllenLarocque/disturbanceApply_LandR)
   removes the planned biomass from the LandR cohorts and records what it applied;
3. **replant**: [`regenerate_LandR`](https://github.com/AllenLarocque/regenerate_LandR) plants the
   harvested pixels as the row's regeneration prescription says (`natural` plants nothing).

All three run each year before LandR growth (`Biomass_core`): event priorities harvest 2.5 < apply 3
< replant 3.5 < `Dispersal` 5 < `mortalityAndGrowth` 6. Fire is optional (`.fire`, see
[docs/fire.md](docs/fire.md)); no carbon model yet.

The planner can be switched with `.planner` (see [The ws3 planner](#the-ws3-planner)):
`"simple"` (the default) is `simpleHarvestPlanning`; `"ws3"` is
[`biomass_ws3Harvest`](https://github.com/AllenLarocque/biomass_ws3Harvest), which plans the harvest
with the ws3 wood-supply optimiser (Python, through reticulate) from the yield curves of
[`biomass_yieldTablesWS3`](https://github.com/AllenLarocque/biomass_yieldTablesWS3), and writes each
year's part of its plan as planned rows of the same `disturbanceTable`. Apply, replant, the shared
objects and the checks are the same for both.

The planner reads two shared objects that any other planner can read too (their formats are those of
[`integrationSchemas`](https://github.com/AllenLarocque/integrationSchemas)):

- `standInventory`, built each year by
  [`standInventory_LandR`](https://github.com/AllenLarocque/standInventory_LandR) (event `build`,
  priority 2, before the harvest): one row per forested pixel with its stand age and leading species;
- `thlb` and `harvestConstraints`, built once at init by
  [`harvestConstraints_BC`](https://github.com/AllenLarocque/harvestConstraints_BC): the timber
  harvesting land base and the harvest-constraint zones (parks, old-growth management areas, wildlife
  habitat, ungulate winter range, visual quality, community watersheds) with one rule per zone.

## Prerequisites

- R >= 4.3
- git, and libgit2 (`libgit2-dev` on Debian/Ubuntu), for the module submodules
- Internet access, for the BC Data Catalogue (management units, THLB and harvest constraints) and for
  the NFIS / SCANFI data (land cover, forest attributes)

Packages need no manual install: `global.R` puts the project's own library first on the library
path, installs `SpaDES.project` there if it is missing (the SpaDES.project bootstrap, the one
package installed outside `setupProject()`), and `setupProject()` installs everything else. Before that, `global.R` puts PredictiveEcology's r-universe first in `repos` (so the
development versions of PredictiveEcology packages that other packages ask for, e.g. `SpaDES.tools`,
can be installed) and replaces an unset CRAN mirror with `https://cloud.r-project.org`.

## How to run

From this folder:

```sh
Rscript global.R       # one run with the default settings
Rscript experiment.R   # one run per row of `runs` in experiment.R, each in its own R session
```

On a fresh checkout the first `Rscript global.R` installs the packages and may then stop and ask
for a fresh R session ("Please restart R"); run it once more. `experiment.R` and the test do that
retry themselves.

The settings are the `defaultDots` in `global.R`:

| Setting | Default | Meaning |
|---|---|---|
| `.unit` | `"TSA40"` | BC Timber Supply Area or Tree Farm Licence (e.g. `"TSA24"`, `"TFL48"`) |
| `.harvestType` | `"clearcut"` | or `"partial"` (dominant species only; simple planner only: ws3 stops on it) |
| `.rotationAge` | `100` | Hanzlik rotation age of the simple planner; ws3 does not use it (it then only names the output folder; the manifest records `rotationAgeUsed = NA`) |
| `.endYear` | `2035` | last simulated year (start is 2025) |
| `.bcLevel` | `"ZONE"` | BEC level for ecoregions: `"ZONE"` or `"SUBZONE"` |
| `.thlbAge` | `160L` | age at which a stand must reach 6000 g/m2 to be loggable (outside the official THLB's coverage) |
| `.thlbMethod` | `"matchArea"` | how the official THLB fraction becomes the THLB: `"matchArea"` marks, per unit, the highest-fraction pixels until the official THLB area is matched; `"threshold"` marks pixels with fraction >= 0.5 (the rule of PredictiveEcology's `thlbBC`) |
| `.standInventory` | `TRUE` | the planner reads stand age and leading species from `standInventory`; `FALSE` computes them from `cohortData` as before |
| `.includeDeferrals` | `FALSE` | `TRUE` adds the old-growth priority deferral areas as no-harvest zones (a scenario; not in the base case) |
| `.prescription` | `NA` | regeneration prescription of harvested pixels (`NA` = `"natural"`) |
| `.planner` | `"simple"` | harvest planner: `"simple"` (`simpleHarvestPlanning`) or `"ws3"` (`biomass_ws3Harvest` with `biomass_yieldTablesWS3`); set near the top of `global.R`, not in `defaultDots`, because the module list depends on it |
| `.existingCurves` | `"landrSingleSpecies"` | the curves the ws3 planner plans existing stands on: `"landrSingleSpecies"` (`biomass_yieldTablesWS3`, LandR's curves, one species per stand class; what `.yieldSource = "landr"` gave), `"landrMixFromBareGround"` (`yieldCurves_LandR`: every species set grown together from bare ground, see [LandR curves from bare ground](#landr-curves-from-bare-ground)), `"landrFromCohorts"` (`yieldCurves_LandR`: curves grown on from the stands' own cohorts at each plan, see [LandR curves from the stands' cohorts](#landr-curves-from-the-stands-cohorts); needs `.regenCurves`), `"femic"` (`yieldCurves_FEMIC`; see [FEMIC yield curves](#femic-yield-curves)) or `"rsyc"` (`yieldCurves_RSYC`; see [RSYC yield curves](#rsyc-yield-curves)). Every value but `"landrSingleSpecies"` needs `.planner = "ws3"`; `"femic"` needs a unit listed in the module's `data/femicUnits.csv` (TSA 40 for now). Recorded in the run manifest (`existingCurves`, `NA` for the simple planner); set near the top of `global.R`, as `.planner` is |
| `.regenCurves` | `NA` | the curves of regenerating stands: `NA` (clear-cut stands keep their own curve, as before), `"landrMixFromBareGround"` or `"landrMixHeadstart"` (curves where serotinous and resprouting species grow alone for the first years). Supported pairs: `"landrSingleSpecies"`, `"femic"` and `"rsyc"` with `NA`; `"landrMixFromBareGround"` with `NA` or `"landrMixHeadstart"`; `"landrFromCohorts"` with `"landrMixFromBareGround"` or `"landrMixHeadstart"` (not `NA`). Any other pair stops the run and names planting, the work that adds them. Recorded in the run manifest (`regenCurves`). What the plan does with them: `yieldCurves_LandR` publishes a `regenCurveMap` and `biomass_ws3Harvest` sends each clear-cut stand to its regeneration curve (head-start with `"landrMixHeadstart"`, bare-ground otherwise). With `"landrMixFromBareGround"` and `"landrMixHeadstart"` a cut stand regrows on the `.hs` curve within the plan, but the next plan's classifier places it back on the plain curve by its cohorts; `"landrFromCohorts"` keeps regrown pixels on the regeneration curve (see the sections below) |
| `.yieldSource` | not set | the old name of `.existingCurves`, still accepted: `"landr"` is `"landrSingleSpecies"`, `"femic"` and `"rsyc"` as themselves; setting both `.yieldSource` and `.existingCurves` stops the run. The manifest's `yieldSource` keeps its old values (`"landr"`, `"femic"`, `"rsyc"`; `NA` for the simple planner and for the bare-ground curves), so scripts that read old runs read new ones |
| `.volumeRule` | `"leadFixed"` | `"landrMixFromBareGround"` and `"landrFromCohorts"` only (`yieldCurves_LandR`'s `volumeRule`): how a mixed stand's biomass becomes volume: `"leadFixed"` (the whole stand's biomass converted with the Boudewyn keys of one leading species per curve), `"leadEachAge"` or `"perSpecies"`; another value than `"leadFixed"` with other curves stops the run. Recorded in the run manifest (`volumeRule`, `NA` for other curves) |
| `.nCurveGroups` | `1000L` | `"landrFromCohorts"` only (`yieldCurves_LandR`'s `nCurveGroups`): the number of curves the grown pixel groups are grouped into, a target: when a plan has more strata (ecoregion × leading species × 10-year age class) the module uses one curve per stratum, with a warning (the ws3 model also holds the regenerated-stand curves); one positive whole number, and another value than 1000 with other curves stops the run. Recorded in the run manifest as set (`nCurveGroups`, `NA` for other curves); the count a plan used is in its warning |
| `.volumeConversion` | `"boudewynSplit"` | biomass-to-merchantable-volume conversion of LandR's yield curves (`biomass_yieldTablesWS3`'s and `yieldCurves_LandR`'s `volumeConversion`): a method of the `biomassVolumeConversion` package (`biomassVolumeConversion::merchVolumeMethods()`). `"boudewynSplit"` (the module's default since 0.4.0): stemwood share keyed by biomass (NFI Tables 6_tb and 7_tb), merchantable share, inverse of Boudewyn's eq. 1; `"boudewynInverse"`: the exact inverse of Boudewyn et al. (2007), the conversion of module versions 0.2 to 0.3 and of the earlier ws3 runs here, which it reproduces to within rounding (TSA 40, 2025–2035, seed 1: one cached curve value differs by 7.9e-7 relative, at a curve jump; planned and applied outputs identical); `"boudewynHybrid"`: Table 6_tb stemwood, inverse of eq. 2–3 and 1; `merchVolumeMethods()` lists them all. The module checks the name at init. Besides the NFI tables (nfi.nfis.org), the default `"boudewynSplit"` reads `merchantabilityParams.csv` (its merchantable share), a public Google Drive file (drive.google.com, no sign-in) that `prepInputs()` downloads on first use, so that host must be reachable. `.planner = "ws3"` with `.existingCurves = "landrSingleSpecies"`, `"landrMixFromBareGround"` or `"landrFromCohorts"` only (another value with another planner or curve source stops the run); recorded in the run manifest (`volumeConversion`, `NA` without LandR's curves); set near the top of `global.R`, as `.existingCurves` is |
| `.volumeConversionCompare` | `character(0)` | further conversion methods for comparison (`biomass_yieldTablesWS3`'s `volumeConversionCompare`), e.g. `c("boudewynInverse", "boudewynHybrid")`: the module converts every curve with each of them too, into its output `yieldCurvesCompare`; the plan uses `.volumeConversion`'s curves only. With any, the run saves `yieldCurvesCompare_year<YYYY>.rds` and `yieldCurves_year<YYYY>.rds` (the plan's curves; `conversion` names the method) in its output folder at each ws3 plan (2025, 2035, ...). Empty: no comparison, and neither file is saved. As `.volumeConversion`: LandR's curves only; recorded in the run manifest (`volumeConversionCompare`, the names joined by ", ", `""` for none) |
| `.harvestAreaTarget` | `NA` | harvested area per year in true ha, for either planner (see [A common harvested area](#a-common-harvested-area)); `NA` keeps each planner's own harvest level |
| `.fire` | `"none"` | fire: `"none"`, `"scfm"` or `"fireSense"` (needs its own package library: see docs/fire.md) (scfm burns; the burned cells become applied wildfire rows, lose their cohorts and regenerate by LandR's serotiny and resprouting, in the fire year; see [docs/fire.md](docs/fire.md)); set near the top of `global.R`, as `.planner` is |
| `.climate` | `"projected"` | climate of a fireSense run: `"projected"` (each year its own year of canClimateData's projection, CNRM-ESM2-1 SSP3-7.0) `"projected-endOfCentury"` (as `"projected"` to 2100, then each year a projected year drawn from 2071–2100, seeded by `.seed`) or `"historical"` (each year an observed year drawn from 1986–2024, seeded by `.seed`; the fire regime of the fitting period, comparable with scfm). The two non-default choices need `.fire = "fireSense"`; see [docs/fire.md](docs/fire.md#climate-climate); set near the top of `global.R` |
| `.fireMultiplier` | `1` | scfm's fire multiplier (scfmDataPrep `fireMultiplier`): scales the burn rate estimated from the fire history, e.g. `1.5` (as cccandies' fm 1.5). `1` changes nothing. `.fire = "scfm"` only; set near the top of `global.R` |
| `.fireSenseIgnitionClimate` | `character(0)` | fireSense: climate variables added to the ignition covariates, e.g. `"Tmax_sm"` on TSA 40, where one zone's stored ignition fit uses it (docs/fireSense-integration-issues.md, entry 8). Empty: fireSense's own list. `.fire = "fireSense"` only |
| `.fireSenseFits` | `"latest"` | fireSense: the stored fits to predict from. `"latest"`: each zone's newest fit, so a run can mix sets and the choice changes when new fits are published. The name of one set fitted on 1986–2025, e.g. `"Baseline_20261210"`: that set only; every zone in the unit needs a fit in it, or the run stops (docs/fire.md, "Fits"). `.fire = "fireSense"` only |
| `.rep` | `1L` | replicate number (output folder only) |
| `.seed` | `1L` | random seed of the simulation years, set with `set.seed()` after the module inits |
| `.overwrite` | `FALSE` | `TRUE` deletes an earlier run's yearly files and run manifest in the output folder first |

To change one for a single run, define it before sourcing, e.g. `.unit <- "TSA24"; source("global.R")`.
Set `doRun <- FALSE` first to stop after `setupProject()`.

Each run writes to its own folder,
`outputs/<unit>/<harvestType>_R<rotationAge>/<prescription>/rep<rep>/` (`natural` when
`.prescription` is `NA`); the yearly planned, applied and mass-balance tables are in its
`disturbanceTable/` folder. Settings not in the folder name (`.endYear`, `.bcLevel`, `.thlbAge`,
`.thlbMethod`, `.standInventory`, `.includeDeferrals`, `.planner`, `.existingCurves`, `.regenCurves`, `.yieldSource`, `.volumeConversion`, `.volumeConversionCompare`, `.volumeRule`, `.nCurveGroups`, `.harvestAreaTarget`, `.fire`, `.seed`) do not change it, so runs that differ
only in those need different `.rep` values or a different `outputRoot`.

`harvestConstraints_BC` also writes, in the run's output folder, `harvestConstraintZones.tif` (one
band per zone, 1 inside the zone, named by zone), `harvestConstraintRules.csv` (one rule per zone:
`noHarvest`, `rotation` with `rotationAge` (conditional-harvest ungulate winter range), or
`maxShareBelowAge` with `maxShare` and `belowAge`) and `thlbReport.csv` (per management unit: the
official THLB area in the study area, the rasterised and binary THLB areas in true hectares, the
cutoff fraction, the target and marked cell counts and the tie overshoot). The planner turns each
zone's rules into a rotation age (`noHarvest`: no harvest; `rotation`: `rotationAge`;
`maxShareBelowAge`: `belowAge / maxShare`; the largest where rules overlap); a `minAge` rule (none
from BC at present) is a per-pixel minimum harvest age instead.

Each run records itself in `runManifest.dcf` in its output folder (a text file, read with
`read.dcf()`): its settings (seed included), start and end years, start and completion times, and
its status, `running` while the simulation runs and `completed` once it has finished. A run stops
before the simulation if its output folder already holds yearly files in `disturbanceTable/` (from
an earlier or interrupted run), so years from two runs are never mixed. Set `.overwrite <- TRUE` to
delete that folder and the manifest first; other outputs in the folder (e.g. the yearly
`cumulativeHarvestMap` files) are overwritten year by year, and files of years after the new run's
`.endYear` stay.

The study area comes from `timberSupply::bcManagementUnit()` through `reproducible::prepInputs()`
(as its `dlFun`): the first run downloads the management unit from the BC Data Catalogue and saves
it as `bcManagementUnit_<unit>_EPSG4326.gpkg` in the inputs folder; later runs read that file.

With the same settings and `.seed`, two runs give the same results (the test `test-seed.R` checks
the planned harvest). `global.R` runs the module inits (the data preparation) first, then sets the
seed with `set.seed(.seed)`, then runs the simulation years from the first harvest on
(`spades(events = list(.stopBefore = ...))`, then `spades()`). Inits taken from the cache draw no
random numbers while the same inits computed afresh may, so a seed set before them would make a run
depend on what happened to be cached.

`experiment.R` needs the five settings that name the output folder in its `runs` table and stops
before running anything if two rows would write to the same folder. It runs the first row alone (it
installs the packages), then the others `nAtOnce` at a time (default 1), writes one log per run in
`logs/`, and does not start the other rows if the first does not finish. A run counts as finished
when its log has `global.R`'s completion line (`harvestIntegration: simulation finished`), not by
its exit status alone.

### The ws3 planner

ws3 takes its stands' development types from `standInventory$curveID` and their curves from the shared `yieldCurves` table (`curveSource = "yieldCurves"`); a stand without a curve gets a recorded fallback (`missingCurveAction = "fallback"`), listed in `missingCurves_year<YYYY>.csv`. `scripts/check-run.R` summarises those reports per year and reports "missing-curve fallbacks (stands; ha)", 0 when there are none.

`global.R` sets `classifyStands = TRUE` for `standInventory_LandR` (whose default, since 0.3.0, leaves `stratum` and `curveID` NA), and the site-quality bins once, `siteQualityBins <- c(0.33, 0.67)`, for both `standInventory_LandR` and `biomass_yieldTablesWS3`, so a stand's curveID names a curve built with the same bins. `biomass_ws3Harvest` uses `c(0.33, 0.67)` internally on its legacy path (`curveSource = "ws3YieldCurves"`): the three must agree. A test (`tests/testthat/test-launcherSetup.R`) checks that every module in `modules/` that pins `integrationSchemas` pins the commit `global.R` pins.

With `.planner <- "ws3"`, `global.R` replaces `simpleHarvestPlanning` by `biomass_yieldTablesWS3`
and `biomass_ws3Harvest` (both pinned; submodules in `modules/`), and declares the Python
requirement `reticulate::py_require(c("ws3==1.0.5", "pulp"))` before Python starts (the version
is the one constant `ws3Version` in `R/launcherSetup.R`). reticulate
does not always honour it: it may bind an existing Python environment (here
`~/.virtualenvs/r-reticulate`) whatever ws3 version that holds, or build one with uv (the first run
then needs pypi.org). So right after `py_require()`, before the data preparation, `global.R`
checks the version ws3 reports (`checkWs3Version()`, `R/launcherSetup.R`) and stops unless it is
1.0.5.

Settings ws3 does not honour stop the run at once (`checkPlannerSettings()`, `R/launcherSetup.R`), so
a run is never labelled with a treatment it did not get: `.harvestType` must be `"clearcut"` (ws3
plans whole-pixel clearcuts) and `.standInventory` must be `TRUE` (ws3 reads its stands from
`standInventory` here). `.rotationAge` is not used by ws3: its harvest level comes from its
objective, the yield curves and the `harvestConstraints` rules. The run manifest records what the
planner used: `rotationAgeUsed` (`NA` for ws3) and a `plannerNote`.

`biomass_ws3Harvest` runs with:

| Parameter | Value | |
|---|---|---|
| `writeDisturbanceTable`, `applyHarvest` | `TRUE`, `FALSE` | the plan becomes planned rows; `disturbanceApply_LandR` applies them |
| `useStandInventory` | `TRUE` | stands, ages and leading species from `standInventory` |
| `useThlb`, `useHarvestConstraints` | `TRUE`, `TRUE` | only THLB cells are operable; the zone rules are ws3 constraints (`noHarvest`, `rotation` and `minAge` as minimum operable ages, `maxShareBelowAge` as an area-share row per zone and period) |
| `harvestPrescription` | `.prescription` | as for `simpleHarvestPlanning` |
| `ws3BaseYear` | `startYear` (2025) | the start year is ws3's period 0 |
| `planPriority`, `harvestPriority` | 2.25, 2.5 | plan after the inventory (2); the year's rows before apply (3) |
| `.globals$ws3PeriodLength` | `ws3PeriodLength` (10) | years per ws3 period; read by both ws3 modules |

The other parameters keep the module defaults: 10 periods of 10 years, minimum harvest age 40, the
HiGHS solver, the objective of maximum harvested volume with an even flow within 5% between periods.
ws3 plans every 10 years (2025 and 2035 in a 2025–2035 run) and allocates the period's cut to its
years; each year's `harvest` event writes that year's cells as whole-pixel clearcut rows. Each year,
priorities are: `updateCurves` 1 (yield curves, every 10 years) < inventory 2 < ws3 plan 2.25 < planned rows 2.5 < apply 3 < replant 3.5 < growth 5/6. `global.R` sets the seed before
the first ws3 plan (after the inits and the first yield-curve update). `harvestSummary` and
`harvestStats` and `cumulativeHarvestMap` (from `simpleHarvestPlanning`) are not saved in a ws3 run;
`ws3HarvestSchedule` (ws3's planned volume per period) is saved at each plan.

Two settings keep ws3 runs reproducible and correct:

- ws3's spatial allocation picks cells with Python's `numpy.random`, which `set.seed()` does not
  reach. `global.R` passes `.seed` to `biomass_ws3Harvest` (`pythonSeed`), which seeds Python's
  `random` and `numpy.random` from (`.seed`, plan year) just before each plan's spatial allocation,
  and sets `PYTHONHASHSEED` before Python starts. Two runs with the same seed then plan the same
  cells in every year, whatever else drew from Python's generators before the plan. The hash seed is
  read only when Python starts, so `global.R` stops (`checkPythonHashSeed()`) if Python is already
  running in the session without it (e.g. a second `source("global.R")`): start a fresh R session.
- The inits of `biomass_ws3Harvest` and `biomass_yieldTablesWS3` are not cached (`.useCache = FALSE`;
  nor are `yieldCurves_FEMIC`'s and `yieldCurves_RSYC`'s, see [FEMIC yield curves](#femic-yield-curves)): `biomass_ws3Harvest`'s init
  makes the ws3 model, a Python object that a cached init cannot restore (the plan then fails with
  `'NoneType' object has no attribute 'dtypes'`), and `biomass_yieldTablesWS3`'s init loads its
  lookup tables into the R session. Both take about a second.

#### LandR curves from bare ground

With `.existingCurves <- "landrMixFromBareGround"` (ws3 planner only), `global.R` replaces `biomass_yieldTablesWS3`
by `yieldCurves_LandR` (pinned; submodule in `modules/`). The module turns `Biomass_yieldTables`' growth tables
(Biomass_core grown from bare ground, one table per ecoregion and species set) into volume curves, one per
leading species, species set and ecoregion, with `biomassVolumeConversion` (`.volumeConversion`,
`.volumeRule`), and classifies each stand into the curve of its species set and ecoregion. Unlike
`"landrSingleSpecies"`, a stand's whole species mix grows together, so the curve follows the stand's
competition. Settings:

- `.regenCurves <- "landrMixHeadstart"` also publishes head-start curves (set suffix `.hs`) for regenerating
  stands, from `Biomass_yieldTables`' head-start tables (its `headstartYears`, 5 by default, which
  `global.R` leaves at the default). With `.existingCurves = "landrMixFromBareGround"`, `yieldCurves_LandR` (0.3.0) also
  publishes a `regenCurveMap` (each plain curve to its `.hs` twin, else the `.hs` curve of its first fallback that
  has one, else none: that stand keeps its own curve), which `biomass_ws3Harvest` reads (`curveSource =
  "yieldCurves"`): a clear-cut stand regrows on the `.hs` curve within the plan. **Known limit:** at the next plan
  the bare-ground classifier places it by its cohorts on the plain curve at its real age; only `"landrFromCohorts"`
  keeps regrown pixels on the `.hs` curve. With `.regenCurves = NA` there is no map and clear-cut stands keep their
  own curve.
- `Biomass_yieldTables` runs its tables to 300 years (`maxAge = 300`) when a `"landrMix*"` value is in use,
  and to `.thlbAge` (160) otherwise, as before. `harvestConstraints_BC` reads the tables only up to
  `.thlbAge`, so the THLB and the green-up rules are the same with either.
- `yieldCurves_LandR`'s init is not cached (`.useCache = FALSE`: it returns functions, as `yieldCurves_FEMIC`'s
  does) and runs after `Biomass_yieldTables` and `harvestConstraints_BC` and before `standInventory_LandR`,
  whose stand classes it supplies.

#### LandR curves from the stands' cohorts

With `.existingCurves <- "landrFromCohorts"` (ws3 planner only, and `.regenCurves` must be `"landrMixFromBareGround"`
or `"landrMixHeadstart"`, not `NA`), `yieldCurves_LandR` grows every pixel group on from its own cohorts at each ws3
plan (a `fromCohorts` event at priority 1, so before `standInventory_LandR`'s build, 2, and `biomass_ws3Harvest`'s
plan, 2.25: `global.R`'s `planPriority = 2.25` satisfies the module's init check, as do the shared
`ws3PeriodLength` of 10 and its default `ageClassWidth` of 10). Biomass_core runs as a sub-simulation for the
module's `horizon` (ws3's horizon x period, by default), using the Biomass_core pin of `global.R`
(`biomassCoreModule`). The grown groups are grouped into `.nCurveGroups` curves (default 1000; more when a plan has more strata, with a warning).
`yieldCurves_LandR` then publishes the curves, the stand classifier and a `regenCurveMap`
(each from-cohorts curve to the bare-ground curve, or head-start curve with `"landrMixHeadstart"`, of its
ecoregion and species set), which `biomass_ws3Harvest` (`curveSource = "yieldCurves"`) reads: a clear-cut stand
regenerates on its map curve. `Biomass_yieldTables` runs to 300 years, as for the bare-ground curves. It costs one
Biomass_core run per plan (module estimate for TSA 40: about 12 minutes).

**Behaviour changes.** At the defaults (no new setting) the plan is byte-identical: `.existingCurves` is
`"landrSingleSpecies"` and `.regenCurves` is `NA`, which load the same modules with the same parameters.
`.yieldSource` is still accepted. Two pins differ at the defaults: `harvestConstraints_BC` (`69b557b`, from
`76fe3b5`), which reads the tables only up to `.thlbAge` (the module's own test shows it gives the same THLB and
green-up as the old pin while the tables end at `.thlbAge`), and `biomass_ws3Harvest` (`61c5f0e`, from `c965f76`,
version 0.4.0), whose new input `regenCurveMap` is NULL unless `yieldCurves_LandR` makes one (its seeded-plan tests
give byte-identical plans without it), and `biomass_yieldTablesWS3` (`894daad`, from `4fc32e6`, version 0.4.1), which
pins `biomassVolumeConversion` 0.1.1 as `yieldCurves_LandR` does (it only adds `boudewynKeys()`; curves unchanged).
`yieldCurves_LandR` moves to 0.3.0 (`31da258`) for the bare-ground curves too. The run manifest gains `existingCurves`, `regenCurves`, `volumeRule` and `nCurveGroups`. A test (`tests/testthat/test-curveSettings.R`) compares the
module lists, init orders and parameters at the defaults with a snapshot of the previous head.

#### FEMIC yield curves

With `.existingCurves <- "femic"` (ws3 planner only), `global.R` replaces `biomass_yieldTablesWS3` by
`yieldCurves_FEMIC` (pinned; submodule in `modules/`), with `femicUnit` from `.unit` (`"TSA40"` →
`"40"`) and `curveSet = "unmanaged"`. Its curves are the ones BC timber-supply analysts use, from
UBC FRESH Lab's FEMIC model-input bundle for the unit (at a pinned commit, downloaded with
`prepInputs()`): one net merchantable volume curve (m³/ha, 12.5 cm+ utilisation) per FEMIC analysis
unit, from VDYP7 (natural stands) for all stands. The module also supplies the stand classifier
that `standInventory_LandR` (`classifyStands = TRUE`) then uses: each stand's analysis unit combines its
BEC zone and site index from BC's Vegetation Resources Inventory (static) with its leading species
(and second species in mixed stands) from the LandR cohorts at each classification, so a stand's
curve follows succession; the site-index level (L, M, H) is recomputed each year over the current
pixels of each stratum. This approximates FEMIC's own assignment, which uses VRI species and
stand-weighted bands. Strata FEMIC has no curve for get a curve by the module's zone-first fallback
rule (`curveFallbacks`; `biomass_ws3Harvest` keeps `missingCurveAction = "fallback"`), listed in
`missingCurves_year<YYYY>.csv`; on TSA 40 about 18 % of the forest needs a fallback curve. Before the run,
`checkCurveSettings()` (`R/launcherSetup.R`) stops on `"femic"` with the simple planner, and, after
`setupProject()`, on a unit not listed in the module's `data/femicUnits.csv`. With `"landrSingleSpecies"` (the
default), the module names, their order and the parameters `global.R` gives them are those of
earlier versions (at refreshed pins). `yieldCurves_FEMIC`'s init is not cached
(`.useCache = FALSE` in `global.R`, overriding the `.globals` value, which SpaDES.core would
otherwise give it): the init returns functions (the stand classifier and the fallbacks) that must
not come back from a cache. The slow part, the VRI site layers, is cached by the module's own
`Cache()` call; the bundle files are reused from the inputs. See the
[yieldCurves_FEMIC README](https://github.com/AllenLarocque/yieldCurves_FEMIC) for the details.

The FEMIC curves are derived datasets by UBC FRESH Lab (FEMIC instance repositories, e.g.
[femic-tsa40-instance](https://github.com/UBC-FRESH/femic-tsa40-instance)), licensed under
[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/); they, and the VRI site layers, contain
information licensed under the
[Open Government Licence – British Columbia](https://www2.gov.bc.ca/gov/content/data/open-data/open-government-licence-bc).

#### RSYC yield curves

With `.existingCurves <- "rsyc"` (ws3 planner only, any unit), `global.R` replaces
`biomass_yieldTablesWS3` by `yieldCurves_RSYC` (pinned; submodule in `modules/`), with
`jurisdiction = "BC"` (the units here are BC management units). Its curves are
[RSYC](https://ptompalski.github.io/RSYC/)'s national remote-sensing yield curves for Canada
(Tompalski et al.; CRAN package RSYC 0.2.0, model release `v20260923`; module yieldCurves_RSYC 0.2.1), installed into the project
library by `setupProject()` from the module's `reqdPkgs`, with CanadaForestAllometry (pinned commit)
for the conversion. The module builds one curve for every RSYC ecodistrict of the study area × every
LandR species: aboveground biomass and total volume from RSYC (the finest national curve RSYC has:
the species at the ecodistrict, ecoregion, ecoprovince or ecozone; else its conifer or broadleaf group
curve; else RSYC's generic curve), converted to merchantable volume with Boudewyn et al. (2007)
Table 14 for BC, the ecodistrict's ecozone and a genus: the species' own genus for species and
generic curves, Boudewyn's generic genera `GENC` (conifer) or `GENH` (broadleaf) for group curves;
ages 0–300, held at the age-150
value beyond RSYC's fitted range. Which RSYC curve each curve came from is written to
`rsycCurveProvenance.csv` in the output folder. The module also supplies the stand classifier that
`standInventory_LandR` (`classifyStands = TRUE`) uses: each pixel's ecodistrict (from RSYC's boundary
file, downloaded once with `prepInputs()`, largest overlap) with the stand's leading species from
the LandR cohorts at each classification, so a stand's curve follows succession (curveID
`RSYC|<ecodistrict>|<species>`). A species without a published curve (e.g. one planted later)
gets the curve of a species of the same group in the same ecodistrict if one is published,
otherwise a curve by ws3's generic fallback rule (`curveFallbacks`, then `resolveCurves()`'s generic
rule; `biomass_ws3Harvest` keeps `missingCurveAction = "fallback"`), listed in
`missingCurves_year<YYYY>.csv`. On TSA 40 (13 ecodistricts, 7 species) all 91 curves are RSYC
species curves (79 % at the ecodistrict, covering 99.6 % of the stand area), and no stand needed a
fallback in 2025–2035. Before the run, `checkCurveSettings()` stops on `"rsyc"` with the
simple planner. Any unit is accepted. Where Boudewyn's Table 14 has no row for the jurisdiction ×
ecozone × genus of a curve, yieldCurves_RSYC converts that curve with the generic genus of the
species' group for the same jurisdiction and ecozone (`GENC` for conifers, `GENH` for broadleaves),
and records it in `rsycCurveProvenance.csv` (column `conversionGenus`) and in the curve's
`conversion`. It stops at init, naming the combinations, only when that generic row is missing too
(e.g. AB ecozone 14 THUJ and TSUG, AB ecozone 6 THUJ, NT and YT ecozone 12 TSUG). In BC no
combination reached by RSYC's national curves lacks a row; none is reached on TSA 40. `yieldCurves_RSYC`'s init is not cached (`.useCache = FALSE` in `global.R`), for the
same reason as `yieldCurves_FEMIC`'s; the module caches the ecodistrict rasterisation and the curves
itself. See the [yieldCurves_RSYC README](https://github.com/AllenLarocque/yieldCurves_RSYC) for the
details.

The yield curves are RSYC's, by Piotr Tompalski and colleagues at Natural Resources Canada, Canadian
Forest Service (R package RSYC, GPL (>= 3)); please cite RSYC and Tompalski et al. when using them.
The total-to-merchantable conversion is Boudewyn et al. (2007), Appendix 6 Table 14, as implemented
in CanadaForestAllometry (LGPL (>= 3)). RSYC's ecological strata are those of the National
Ecological Framework for Canada. Contains information licensed under the
[Open Government Licence – Canada](https://open.canada.ca/en/open-government-licence-canada).

### A common harvested area

`.harvestAreaTarget` (ha per year) sets the planner's parameter `harvestAreaTarget`, so both
planners can be run at the same harvested area:

- `simpleHarvestPlanning`: each year's cut is that area, in true cell areas (`terra::cellSize()`).
  The Hanzlik targets (by rotation age, planning area and species) only share it among strata, in
  proportion to the area each would cut at its own target; each stratum is cut to within half a
  cell of its share.
- `biomass_ws3Harvest`: every period of each plan must harvest the target times the period length
  (an equality constraint of the LP); volume is still maximised, and the even-flow constraint is
  dropped. The LP counts every cell as the mean true cell area, and ws3's spatial allocation cuts
  whole cells (rounding each development type and age's yearly area), so the yearly area cut can
  differ a little from the target.

`NA` (the default) leaves both planners as they were. The manifest's `plannerNote` names the target.
Not in the output folder name: give runs at different targets different `outputRoot` values.

### Regeneration prescriptions

`global.R` passes `regenPrescriptions` to the simulation: `natural` (plants nothing) and an example
planting prescription `pl70sx30` (lodgepole pine `Pinu_con` 0.7 and white spruce `Pice_gla` 0.3,
one year after the harvest). Set `.prescription <- "pl70sx30"` to plant the harvested pixels. Species
codes are LandR's as the data prep produces them; both are in TSA 40's species list (which also has
`Pice_eng_gla`, Engelmann x white spruce). Check them before using the prescription in another unit.

## Checking a run

`R/checks.R` reads a run's yearly files in `<output folder>/disturbanceTable/` and its run
manifest:

```r
source("R/checks.R")
readMassBalance("outputs/TSA40/clearcut_R100/natural/rep1")       # one row per year: removedB_total, deltaB, relDiff
checkPlannedVsApplied("outputs/TSA40/clearcut_R100/natural/rep1") # year, plannedCells, appliedCells
```

```r
checkNoHarvestZones("outputs/TSA40/clearcut_R100/natural/rep1")   # year, plannedCells, cellsInNoHarvestZones
```

```r
checkZoneShares("outputs/TSA40/clearcut_R100/natural/rep1")       # year, zoneLayer, youngShare, maxShare, ok, ...
```

`checkZoneShares()` measures, for every zone with a `maxShareBelowAge` rule and every year, the
zone's young share after that year's harvest, in true cell areas. It reads the yearly
`standInventory_year<year>.rds` (global.R saves the inventory each year, built before the harvest),
the zones and rules files and the `applied_` files. A zone's area is its pixels in the model: the
inventory's pixels plus the pixels cleared by a clearcut in the run that have no cohorts yet (ws3
counts harvested area in its zone, and ages it). A pixel cleared in year y is age 0 in y and
y' - y in a later year y' while it has no cohorts, so it stops being young once the years since its
clearcut reach `belowAge`; once it is back in the inventory (regenerated), its inventory age counts.
Other pixels take their inventory age. When the inventory has the `yearsSinceDisturbance` column
(integrationSchemas 0.4.1, filled by `standInventory_LandR` from the applied disturbances), an
inventory pixel's clock is the shorter one, `min(age, yearsSinceDisturbance)`, with an NA
`yearsSinceDisturbance` (no stand-replacing disturbance recorded in the run) taking the age, and an
NA age (no biomass) taking `yearsSinceDisturbance` (both NA: young, as before): LandR
re-creates regenerated cohorts in batches at one age, so a cut pixel back in the inventory can carry
a cohort age older than the time since its cut. Growth keeps the cohort age; only the share uses
the shorter clock (`biomass_ws3Harvest` counts its young area the same way). `ok` is TRUE when the young area is at most `maxShare` x
zone area; `withinOneCell` when it is at most that plus one cell (the zone's largest true cell
area), a diagnostic: ws3 allocates whole cells, one development type and age at a time, so a year's
cut can go over a binding cap by a fraction of a cell or more. It is not a bound the planner
guarantees. A missing `applied_` file of a run year, or an inventory file holding another year,
stops the check. The other columns give the
rule, the areas, the excess over the cap and the area cut in the zone that year (a zone over its cap
with no cut that year was over before; ws3 plans no harvest in a zone that is over its cap at the
start of a period). It measures only: it does not stop on an exceedance.

```r
reforestation("outputs/TSA40/clearcut_R100/natural/rep1")         # year, zone, newPixels, newArea_ha, events, cum...
```

`reforestation()` measures forest that appears during a run where there was none: a pixel is
reforested in year y when it has a row in that year's inventory, had none in any earlier year of the
run, and had no applied row (any type, from any module) in an earlier year. Regrowth after a harvest
in the run is therefore not counted, nor are the pixels of the first year's inventory; the first
year is the reference, so the table starts at the run's second year. A pixel that enters the
inventory in year y and is disturbed in that same year counts as reforested in y: the inventory is
built before the year's disturbances, so it was new forest when it entered. For each year and zone ("all",
then each layer of `harvestConstraintZones.tif`; zones may overlap) it gives the pixels reforested
that year and their true area (`newPixels`, `newArea_ha`), the reforestation events that year
(`events`), and the cumulative distinct reforested pixels, their area and the events (`cumPixels`,
`cumArea_ha`, `cumEvents`).

Events count entries, pixels count places. An event is an entry of a reforested pixel into the
inventory (present in year y, absent in y - 1) while the pixel has still not been disturbed: its
first entry (the year it is reforested), and again each later year it re-enters after leaving the
inventory (its cohorts died out). A never-disturbed pixel that leaves and comes back twice is one
pixel in `cumPixels` and three events in `cumEvents`; so `cumEvents` >= `cumPixels`. A pixel of the
first inventory that leaves and comes back is not an event (it was never reforested), nor is a pixel
coming back after a disturbance. (This definition may change.)

Areas use the zones file's grid; for a run without one give `grid =` (with a zones file, `grid`
must have its geometry, `terra::compareGeom()`). A zone layer named "all" stops (the name of the
whole grid). It also stops on an incomplete run, a missing inventory or `applied_` file of a run
year, or an inventory holding another year.

`checkNoHarvestZones()` reads the run's `harvestConstraintZones.tif` and `harvestConstraintRules.csv`
and stops if any planned pixel is in a zone with a `noHarvest` rule (naming the years and zones). It
also stops if the rules file has no `zoneLayer` or `type` column, if a `noHarvest` rule has a blank
`zoneLayer`, or if a planned `pixelIndex` is outside the zones' grid; a rules file with the header
only (no zones) is accepted.

`netdownReport(thlb, harvestConstraints, officialGdb, forestedPixels)` measures how the run's THLB
relates to the official THLB geodatabase (passed as a path) and to the constraint zones: the official
THLB area against the run's; the area by official `thlb_fact` class (0, (0, 0.5), [0.5, 1), 1) and
how much of each a 0.5 threshold keeps; and for each zone its area, its forested area (the pixels
given in `forestedPixels`, e.g. `sim$standInventory$pixelIndex`) and the part already outside the
THLB (relaxing the zone there would free nothing); and the run's THLB cells in no official polygon.
Polygons with NA `thlb_fact`, `area_ha` or `thlb_area_ha` are dropped, with a message and a note on the
total row. It stops if the zones are not on the THLB's grid. The run's areas are sums of true cell
areas, `cellArea_ha(r)` (`terra::cellSize()` in ha): the SCANFI grid is Lambert Conformal Conic,
not equal-area, so the nominal 5.76 ha of a 240 m cell would understate them by about 4.6% on
TSA 40. It changes nothing in a run.

`checkThlbReport(sim$thlbReport)` stops if a unit's official THLB was not read (NA
`rasterisedArea_ha`), naming the unit and the error. `global.R` calls it after the module inits,
before the first harvest. `harvestConstraints_BC` itself stops in that case
(`thlbReadFailure = "stop"`, its default); the check guards against a fallback THLB being used, or
cached, without notice.

`relDiff` is `|deltaB - removedB_total| / removedB_total` (or `|deltaB|` in a year with nothing
removed): the change in pixel biomass over the harvested pixels against the biomass the applied rows
say was removed. `plannedCells` and `appliedCells` are the numbers of distinct pixels in the year's
planned and applied rows; for the files of one run, equal counts mean every planned pixel had
cohorts removed (only the counts are compared, not the pixels). A file without the `year` or
`pixelIndex` column stops the check.

The three functions `readMassBalance()`, `checkPlannedVsApplied()` and `checkNoHarvestZones()` read
only completed runs: they stop if the folder has no run manifest, if the run did
not complete (status `running`: interrupted or still running), or if the years of the yearly files
differ from the manifest's start to end years (files of other years, e.g. left from an earlier
longer run, or a missing year). An `applied_` file may be missing for a year of the run
(`appliedCells` is then `NA`).

## Results (TSA 40, 2025–2035)

Two runs with the default settings (clearcut, rotation age 100), one with natural regeneration and
one with `.prescription = "pl70sx30"`. Both reused the cached data preparation of an earlier run, so
the times below exclude the downloads and data preparation of a first run.

| | natural | pl70sx30 |
|---|---|---|
| Wall time | 2.8 min | 3.3 min (with yearly `cohortData` snapshots) |
| Peak memory (resident, R process tree) | 11.1 GB | 11.2 GB |
| Harvested area 2025–2029 | 50 900 ha (about 10 200 ha a year) | 50 800 ha |
| Harvested area 2030–2035 | 55 000 ha (about 9 200 ha a year) | 54 800 ha |
| Mass balance, largest yearly `relDiff` | 0 | 0 |
| Planned = applied cells, every year | yes | yes |
| Planted cohorts survive their first growth year (harvests 2025–2033) | (nothing planted) | yes |

Harvested area is applied cells times the nominal 5.76 ha of a 240 m cell. The grid (SCANFI's
Lambert Conformal Conic) is not equal-area: on TSA 40 a cell covers about 6.04 ha on the ground,
so these two runs' true harvested areas are about 4.9% larger. The tables below use true cell
areas (`terra::cellSize()`). The harvest planner's choice is
random and these runs were made before `global.R` set a seed (`.seed`), so the two runs cut
slightly different pixels from 2025 on.

With `pl70sx30` (planted at age 2 with 10 g/m2, one year after the harvest), checked in the
yearly `cohortData` snapshots taken after each year's growth:

- First growth year: every pixel harvested in 2025–2033 had a lodgepole pine and a white spruce
  cohort of age 3 after the planting year's growth. Their biomass: minimum 14 g/m2 for the 2025–2032
  harvests and 11 g/m2 for the 2033 harvest, median 15 g/m2; all above `Biomass_core`'s
  `minCohortBiomass` (9).
- Second year: for the 2025–2032 harvests, both cohorts were still there one year later, at age 4
  (minimum 19 g/m2, median 22 g/m2).
- 2035 is `Biomass_core`'s 10-year succession step. Its age reclassification merges the young
  cohorts of a species into one age class; natural establishment can add separate age-1 cohorts of
  the same species. So for the 2033 and 2034 harvests the 2035 snapshot shows only that lodgepole
  pine and white spruce are present in every harvested pixel; it cannot single out the planted
  cohorts.

The replant event took 1.4 s over the 11 years (0.1–0.2 s in a planting year), against about 6 s a
year for the harvest planner and 1 s for the apply step.

## Results: shared inventory and constraints (TSA 40, 2025–2035)

Three runs with seed 1, natural regeneration, clearcut, rotation age 100:

- **A**: constraints from `harvestConstraints_BC`, THLB by the old rule (`.thlbMethod = "threshold"`),
  stand age and species from `cohortData` (`.standInventory = FALSE`);
- **B**: the defaults (THLB matched to the official area, planner reads `standInventory`);
- **C**: B plus the old-growth priority deferrals as no-harvest zones (`.includeDeferrals = TRUE`).

Run A is a regression check: it must plan the same harvest as the earlier project (PredictiveEcology's
`thlbBC` and `harvestConstraintsBC`). The results above were made before `.seed` existed, so the
comparison is with a re-run of the earlier project (commit f55dbe7) with seed 1. Run A planned the
same rows as that re-run in every year; its THLB and its rotation-age map are identical to it.
Runs B and C were repeated on the current module pins (cell ownership between management units,
true cell areas, a stop on an unread official THLB); run A was not (its "threshold" THLB and its
constraints are unchanged), and its areas below are recomputed from its saved outputs.

All areas are true cell areas (`terra::cellSize()`; a 240 m cell is about 6.04 ha on TSA 40).

| | A | B | C |
|---|---|---|---|
| Planned cells 2025 / 2030 / 2035 | 1797 / 1699 / 1515 | 1795 / 1613 / 1452 | 1716 / 1569 / 1538 |
| Harvested area 2025–2035 | 109 956 ha | 108 315 ha | 106 077 ha |
| THLB area (raster) | 1 103 797 ha | 1 083 802 ha | 1 083 802 ha |
| THLB area against the official 1 083 782 ha | +1.8% | +0.002% | +0.002% |
| Planned = applied cells, every year | yes | yes | yes |
| Mass balance, largest yearly `relDiff` | 0 | 0 | 0 |
| Planned cells in no-harvest zones (`checkNoHarvestZones()`) | 0 | 0 | 0 |
| Wall time, peak memory | 11 min, 18.2 GB | 10.5 min, 14.3 GB | 11.6 min, 12.1 GB |

- `thlbReport.csv`, TSA 40, run B: official THLB in the study area 1 083 782 ha, rasterised
  1 083 701 ha, binary 1 083 585 ha, cutoff fraction 0.512; `targetCells` 179 406,
  `markedCells` 179 407, `tieOvershootCells` 1 (one cell more than N from ties at the cutoff).
  The THLB raster (1 083 802 ha) adds the cells outside the official coverage that the
  yield-curve rule marks. The neighbouring TSAs 41, 08 and 16 own no cell with a positive
  fraction in the study area, so they mark nothing. Run A's `thlbReport.csv` was written before
  the report used true cell areas (binary 1 052 444 ha there, in nominal 5.76 ha cells).
- Leading species, measured once, on the state at the end of run B (2035), not in each year: of
  the 142 400 THLB pixels aged 50 or more, one pixel has a single largest cohort whose species is
  not the species with the largest summed biomass (the inventory's rule). In another 785 pixels
  (0.6%) the largest cohort is a tie between species, which the planner breaks at random; the
  inventory's species is always one of the tied species, so the two rules may or may not agree
  there depending on the draw.
- Deferrals (run C): the deferral zone covers 60 747 ha, of which 28 192 ha (46%) is in the THLB, which
  is 2.6% of the THLB; 26 693 ha of it is in no other zone. The harvest fell by 2.1% against run B.
- Run B's THLB has 2 cells fewer than before the cell-ownership change (cells that TSAs 41 and 08
  marked inside TSA 40's coverage); that shifts the planner's random draws, so B's planned cells
  differ from the earlier run in every year.
- The wall times of A, B and C include reading the harvest-constraint layers from the BC Data
  Catalogue and rasterising the official THLB: `harvestConstraints_BC`'s init was not in the cache
  for those settings. A run that takes it from the cache skips that and still writes the zones,
  rules and THLB report files (the module writes them in a separate event): run B repeated with
  the init from the cache took 2.6 min (9.9 GB) and gave the same files and planned rows. A temporary outage of
  the catalogue stops a run in that init ("There was an issue sending this WFS request", or the
  official THLB of a unit not read); run it again.

The tables in this section are printed by `scripts/check-2b.R`, which also writes
`outputs/check-2b-full/netdown.csv`. The runs are repeated with `scripts/runMeasured.sh` (wall time,
peak memory) and `scripts/saveRunObjects.R` (saves the objects the checks read, after `global.R`);
the runs above were made with these scripts' working copies:

```sh
scripts/runMeasured.sh logs/run-2b-A.log '.standInventory <- FALSE; .thlbMethod <- "threshold"; outputRoot <- "outputs/check-2b"; source("global.R"); source("scripts/saveRunObjects.R")'
scripts/runMeasured.sh logs/run-final-B.log '.overwrite <- TRUE; outputRoot <- "outputs/check-2b-full"; source("global.R"); source("scripts/saveRunObjects.R")'
scripts/runMeasured.sh logs/run-final-C.log '.overwrite <- TRUE; .includeDeferrals <- TRUE; outputRoot <- "outputs/check-2b-deferrals"; source("global.R"); source("scripts/saveRunObjects.R")'
Rscript --no-init-file scripts/check-2b.R inputs/THLB/tsa40_thlb.gdb   # needs data.table, terra, sf
```

The seeded re-run of the previous project (the reference of run A) was made from commit f55dbe7
with `outputRoot <- "outputs/check-2a-seeded"` and the same two scripts (copied into that checkout).

Netdown (run B, `netdownReport()` with the official TSA 40 geodatabase, whole unit):

| | official area | official THLB | a 0.5 threshold keeps | run THLB |
|---|---|---|---|---|
| All polygons | 2 791 544 ha | 1 086 287 ha | 1 221 449 ha | 1 083 802 ha |
| `thlb_fact` 0 | 1 544 386 ha | 0 | 0 | 37 802 ha |
| (0, 0.5) | 25 710 ha | 7 360 ha | 0 | 5 875 ha |
| [0.5, 1) | 978 408 ha | 835 886 ha | 978 408 ha | 808 925 ha |
| 1 | 243 041 ha | 243 041 ha | 243 041 ha | 213 481 ha |
| no official polygon at the cell centre | | | | 17 719 ha |

The official columns are polygon areas from the geodatabase; the run's columns are sums of true
cell areas (the grid of all polygons covers 2 792 121 ha, against 2 791 544 ha of polygons). A grid
cell takes the class of the polygon at its centre. The 37 802 ha of run THLB in class 0 are
likely cells marked from the fractions of neighbouring polygons within the 240 m cell (not measured
cell by cell); the 17 719 ha in no polygon are THLB cells whose centre is in no official polygon
(the same effect at polygon edges, or the yield-curve rule outside the official coverage). No
polygon of the TSA 40 geodatabase has NA `thlb_fact`, `area_ha` or `thlb_area_ha`.

| Zone (rule) | area | forested | in the THLB | already outside the THLB |
|---|---|---|---|---|
| protected (noHarvest) | 199 803 ha | 125 331 ha | 0 | 199 803 ha |
| oldGrowthMgmtArea (noHarvest) | 18 ha | 18 ha | 0 | 18 ha |
| wildlifeHabitatNoHarvest (noHarvest) | 245 005 ha | 157 675 ha | 550 ha | 244 455 ha |
| ungulateWinterRange_noHarvest (noHarvest) | 276 934 ha | 191 559 ha | 362 ha | 276 571 ha |
| visualQuality_P (noHarvest) | 11 659 ha | 9 522 ha | 1 127 ha | 10 532 ha |
| visualQuality_R (maxShareBelowAge) | 9 407 ha | 7 586 ha | 1 249 ha | 8 159 ha |
| visualQuality_PR (maxShareBelowAge) | 74 313 ha | 62 993 ha | 18 982 ha | 55 331 ha |
| visualQuality_M (maxShareBelowAge) | 155 240 ha | 126 293 ha | 32 398 ha | 122 842 ha |

The official THLB already excludes almost all of the no-harvest zones; relaxing them would free
little THLB. Forested area is the zone's pixels with a `standInventory` row (end of the run).

## Results: the ws3 planner (TSA 40, 2025–2035)

The ws3 results in this section and the sections below were produced before `biomass_yieldTablesWS3`
0.4.0, with LandR's curves converted by the exact inverse of Boudewyn et al. (2007), which is
`.volumeConversion = "boudewynInverse"` now; the default is now `"boudewynSplit"`, which gives other
curves, plans and harvests. The commands below therefore set `.volumeConversion <- "boudewynInverse"`
(other pins have moved since too).

Run W was made with biomass_ws3Harvest at 30f170d, before the module kept its cut cells across plans
(see run W2 below for the current pin). Run W: `.planner <- "ws3"` (with the exact-inverse conversion, as above), seed 1, natural regeneration, the defaults otherwise; compared with run
B above (`simpleHarvestPlanning`, same seed, same THLB, constraints and inventory). Areas are true
cell areas; removed biomass is the applied rows' `removedB` times the true cell area.

| | W (ws3) | B (simpleHarvestPlanning) |
|---|---|---|
| Harvested area 2025–2035 | 214 721 ha | 108 315 ha |
| Removed biomass 2025–2035 | 35.97 Mt | 17.89 Mt |
| ws3's planned volume, period 2025–2034 (plan of 2025) | 35.8 M m3 | (no volume) |
| ws3's planned volume, period 2035–2044 (plan of 2035) | 30.8 M m3 | |
| Planned = applied cells, every year | yes | yes |
| Mass balance, largest yearly `relDiff` | 0 | 0 |
| Planned cells in no-harvest zones (`checkNoHarvestZones()`) | 0 | 0 |
| Planned cells outside the THLB | 0 | |
| Zone shares (`checkZoneShares()`) | 32 of 33 rows `ok` (strict); the exception, visualQuality_R in 2035 (+0.18 ha), is the first year of the second plan, which did not count the earlier cuts (see run W2) | 24 of 33 rows `ok`: visualQuality_R not `ok` from 2027 (3.00%, 0.4 ha over, within one cell) and over by more than one cell from 2028 (8.8% in 2035); the other two zones `ok` every year (measured on the rerun below, which plans the same rows) |
| Development types left out of the plan for lack of a yield curve | none (no warning) | |
| ws3 plan event, 2025 / 2035 | 97 s / 77 s | |
| Wall time, peak memory | 4.9 min, 10.0 GB | 10.5 min, 14.3 GB |

Per year (removed biomass is the measure common to both planners: `simpleHarvestPlanning` gives no
volume, and ws3's volume is known per period only, above):

| Year | W area (ha) | W removed biomass (t) | B area (ha) | B removed biomass (t) |
|---|---|---|---|---|
| 2025 | 21 156 | 3 482 238 | 10 844 | 1 826 896 |
| 2026 | 20 626 | 3 404 210 | 10 685 | 1 740 594 |
| 2027 | 20 365 | 3 391 601 | 10 325 | 1 720 602 |
| 2028 | 20 255 | 3 378 333 | 10 076 | 1 645 238 |
| 2029 | 20 141 | 3 371 785 | 9 810 | 1 606 566 |
| 2030 | 20 081 | 3 346 989 | 9 741 | 1 629 175 |
| 2031 | 20 008 | 3 353 021 | 9 301 | 1 562 114 |
| 2032 | 19 924 | 3 360 969 | 9 895 | 1 649 909 |
| 2033 | 19 725 | 3 311 576 | 9 343 | 1 519 168 |
| 2034 | 18 782 | 3 166 849 | 9 525 | 1 543 029 |
| 2035 | 13 659 | 2 398 039 | 8 770 | 1 449 607 |
| 2025–2035 | 214 721 | 35 965 609 | 108 315 | 17 892 898 |

| Zone (`maxShareBelowAge`) | cap | zone area | largest young share (year) | area cut 2025–2035 |
|---|---|---|---|---|
| visualQuality_R | 3% below 19 | 8 232 ha | 3.002% (2035), 0.18 ha over the cap (not `ok`; first year of the second plan) | 241 ha |
| visualQuality_PR | 10% below 19 | 65 427 ha | 6.4% (2035) | 3 139 ha |
| visualQuality_M | 20% below 20 | 129 504 ha | 9.0% (2035) | 10 885 ha |

- ws3 cuts about twice the area of `simpleHarvestPlanning`. The two planners have different
  targets: `simpleHarvestPlanning` cuts the Hanzlik volume for a 100-year rotation each year; ws3
  maximises the volume harvested over 10 periods of 10 years, with an even flow within 5% between
  periods and a minimum harvest age of 40 (the module defaults). Neither is an allowable annual cut.
- The harvest falls in 2034 and 2035: the end of the first plan's period, and the second plan
  (made in 2035 from the inventory then, after 21 000 ha a year cut since 2025) plans less. At
  30f170d the cut cells, which have no cohorts yet, were left out of the second plan, so it did not
  count them in the zone shares; the module now keeps them (run W2).
- visualQuality_R, as measured by `checkZoneShares()`: 84, 48, 36 and 24 ha cut in 2025–2028 and
  none in 2029–2034; young share 1.39% (2025), 2.49% (2028–2030), 2.42% (2031–2034), and 3.002% in 2035 after 48 ha cut by the second
  plan. The run's log has no message of a zone over its cap at the start of a period (the case where
  ws3 plans no harvest in the zone).
- The 0.18 ha in 2035 is not whole-cell rounding: the second plan did not see the zone's earlier
  cuts, and its plan, had it run on, would have taken visualQuality_R above 4% (fixed in the module;
  run W2 below).
- The run reused the cached data preparation; its wall time excludes downloads and the data
  preparation of a first run.
- Regression of the default planner: run B's settings rerun on this version of the project
  (`outputRoot <- "outputs/check-2c-simple"`, seed 1) planned the same rows as run B in every year
  (`planned_<year>.csv` identical byte for byte, 2025–2035). `simpleHarvestPlanning` turns a
  `maxShareBelowAge` rule into a rotation age (`belowAge / maxShare`; its rotation-age map is 633
  years on every visualQuality_R pixel), yet it plans pixels in that zone every year (10 in 2030, for
  example). `checkZoneShares()` on the rerun finds visualQuality_R's young share at 1.3% in 2025,
  3.00% in 2027 (0.4 ha over the 3% cap: not `ok`, within one cell), over the cap by more than one
  cell from 2028 (4.3%) and 8.8% in 2035, with 18 to 103 ha cut in the zone each year. Why the planner
  cuts there was not investigated here.

The tables are printed by `scripts/check-2c.R`, which also writes `perYear.csv` and
`zoneShares.csv` in `outputs/check-2c-ws3/`, and `zoneShares.csv` of the rerun in
`outputs/check-2c-simple/` (made with
`scripts/runMeasured.sh logs/run-2c-simple.log 'outputRoot <- "outputs/check-2c-simple"; source("global.R")'`):

```sh
scripts/runMeasured.sh logs/run-2c-W.log '.planner <- "ws3"; .volumeConversion <- "boudewynInverse"; outputRoot <- "outputs/check-2c-ws3"; source("global.R"); source("scripts/saveRunObjects.R")'
Rscript --no-init-file scripts/check-2c.R   # needs data.table and terra
```

## Results: the ws3 planner over two plans (TSA 40, 2025–2044, run W2)

Run W2: as run W, with biomass_ws3Harvest at ef77410, which keeps its cut cells across plans (a cut
cell with no cohorts at a later plan enters it in its zones as a young, never-harvested stand aged
since its cut), to 2044, so that it covers two full plans (2025 and 2035):
`scripts/runMeasured.sh logs/run-2c-W2.log '.planner <- "ws3"; .volumeConversion <- "boudewynInverse"; .endYear <- 2044; outputRoot <- "outputs/check-2c-ws3-2044"; source("global.R"); source("scripts/saveRunObjects.R")'`,
then `Rscript --no-init-file scripts/check-2c.R outputs check-2c-ws3-2044`.

| | W2 (ws3, 2025–2044) |
|---|---|
| Harvested area | 329 638 ha (201 062 ha in 2025–2034, 128 576 ha in 2035–2044) |
| Removed biomass | 56.34 Mt |
| ws3's planned volume, first period of each plan | 35.8 M m3 (2025), 30.8 M m3 (2035) |
| Planned = applied cells, every year | yes |
| Mass balance, largest yearly `relDiff` | 0 |
| Planned cells in no-harvest zones | 0 |
| ws3 plan event, 2025 / 2035 | 90 s / 71 s |
| Wall time, peak memory | 5.3 min, 10.4 GB |

Zone shares (`checkZoneShares()`, 20 years per zone):

| Zone | cap | rows `ok` 2025–2035 | rows `ok` 2025–2044 | largest young share | largest excess | area cut 2025–2044 | on the pixels the 2035 plan could see: rows `ok` 2035–2044, largest share |
|---|---|---|---|---|---|---|---|
| visualQuality_R | 3% below 19 | 11 of 11 | 12 of 20 (not `ok` 2036–2043) | 5.15% (2039–2043) | 181 ha | 241 ha | 10 of 10, 2.93% |
| visualQuality_PR | 10% below 19 | 11 of 11 | 15 of 20 (not `ok` 2037, 2039, 2041–2043) | 10.65% (2043) | 439 ha | 5 325 ha | 10 of 10, 7.93% |
| visualQuality_M | 20% below 20 | 11 of 11 | 20 of 20 | 14.1% (2044) | (under) | 13 940 ha | 10 of 10, 10.8% |

- Within the first plan and at the second plan's start the caps hold: 33 of 33 rows `ok` for
  2025–2035 (visualQuality_R 2.56% in 2035, where run W had 3.002%). The second plan counts the earlier
  cuts: it cuts 48 ha in visualQuality_R, spread over 2035–2039 (12, 12, 12, 6 and 6 ha) instead of
  in 2035 alone, and none in 2040–2044 (run W's second plan, at the old pin, would have taken the
  zone above 4%).
- The caps do not hold in 2036–2043, and the cause is not the plan's cuts: in 2036, pixels the 2035
  plan did not hold (no inventory row then) and that were never cut enter the inventory with young
  cohorts (age 11 in 2036): 32 such pixels (193 ha) in visualQuality_R, about 2 000 ha in
  visualQuality_PR, 25 580 pixels in the 2044 inventory over the whole unit. `checkZoneShares()`
  counts them in the zone and as young; no plan can foresee them. On the pixels the 2035 plan could
  see (its inventory, the cut cells, and later cuts) every zone stays under its cap in every year
  (`zoneSharesPlanPopulation.csv`, last column above).
- The 2044 drop (visualQuality_R 0.5%) is mainly an artefact of the inventory ages: every cut cell
  that has regenerated re-enters the inventory in 2036 at age 11, whatever its cut year, and from
  then on `checkZoneShares()` takes its inventory age, so in 2044 all of them count as 19 (no longer
  young) although those cut after 2025 are younger since their cut. The 2044 young shares are
  therefore understated. The 2035–2043 rows are unaffected (all those cells count as young there
  either way); the new cohorts above reaching 19 add to the drop.
- So, across plans, ws3 holds the caps on the area it plans; area that becomes young forest after a
  plan without being cut by it (here regeneration on unstocked pixels) can push a zone over its cap
  until the next plan, which then sees it (and closes the zone if it is over). Holding the caps
  strictly would need headroom for such ingrowth, or yearly replanning; not done here.
- `withinOneCell` is a diagnostic only: ws3 allocates each development type and age separately, so a
  year's cut can exceed a binding cap by a fraction of a cell or more; no general bound is claimed.

## Results: years since disturbance and reforestation (TSA 40, runs W3 and B2)

Both runs with standInventory_LandR at 3de072f, which fills `yearsSinceDisturbance`, and
biomass_ws3Harvest at b01f64a, which builds its ws3 model at the first plan and counts young area by
`min(age, yearsSinceDisturbance)`; seed 1, natural regeneration. They simulated with
integrationSchemas 0.2.0, not 0.3.0 (see the last point below):
- W3: `scripts/runMeasured.sh logs/run-ysd-W2.log '.planner <- "ws3"; .volumeConversion <- "boudewynInverse"; .endYear <- 2044; outputRoot <- "outputs/check-2c-ws3-2044-ysd"; source("global.R"); source("scripts/saveRunObjects.R")'`
  (run W2's settings, 2025–2044).
- B2: `scripts/runMeasured.sh logs/run-ysd-B.log 'outputRoot <- "outputs/check-2c-simple-ysd"; source("global.R"); source("scripts/saveRunObjects.R")'`
  (the defaults: `simpleHarvestPlanning`, 2025–2035).

Then `Rscript --no-init-file scripts/check-2c.R outputs check-2c-ws3-2044-ysd check-2c-simple-ysd check-2c-ws3-2044 check-2c-simple`,
which writes `perYear.csv`, `zoneShares.csv`, `zoneSharesAgeOnly.csv`, `zoneSharesPlanPopulation.csv`
and `reforestation.csv` in `outputs/check-2c-ws3-2044-ysd/`, and `zoneShares.csv`,
`zoneSharesAgeOnly.csv` and `reforestation.csv` in `outputs/check-2c-simple-ysd/`, and compares each
run's planned rows with the earlier run of its settings (the last two arguments).

| | W3 (ws3, 2025–2044) | B2 (simpleHarvestPlanning, 2025–2035) |
|---|---|---|
| Planned rows against the earlier run (W2; the check-2c-simple rerun of B) | identical, every year | identical, every year |
| Harvested area | 329 638 ha | 108 315 ha |
| Removed biomass | 56.34 Mt | 17.89 Mt |
| Planned = applied cells; largest `relDiff`; planned cells in no-harvest zones | yes; 0; 0 | yes; 0; (not checked) |
| ws3 plan event, 2025 (now includes building the model) / 2035 | 88 s / 70 s | |
| Development types with yield curves (`biomass_yieldTablesWS3`) | 56 | |
| Wall time, peak memory | 6.7 min, 10.5 GB | 4.2 min, 11.6 GB |
| Inventory rows with `yearsSinceDisturbance`, last year | 33 968 of 667 662 (30 603 younger by it than by cohort age) | 0 of 644 155 |
| Reforestation, cumulative (pixels, true ha, events) | 25 572 pixels, 154 504 ha, 25 572 events | 0 |

Zone shares (`checkZoneShares()`; "age only" is the same run's inventories without the
`yearsSinceDisturbance` column, i.e. the earlier rule):

| Run, zone | cap | rows `ok`, young clock min(age, ysd) | rows `ok`, age only | largest young share | young share in the last year, min(age, ysd) / age only |
|---|---|---|---|---|---|
| W3, visualQuality_R | 3% below 19 | 12 of 20 (not `ok` 2036–2043) | 12 of 20 | 5.15% | 1.86% / 0.50% (2044) |
| W3, visualQuality_PR | 10% below 19 | 15 of 20 (not `ok` 2037, 2039, 2041–2043) | 15 of 20 | 10.65% | 7.30% / 3.55% (2044) |
| W3, visualQuality_M | 20% below 20 | 20 of 20 | 20 of 20 | 14.1% | 14.1% / 14.1% (2044) |
| B2, visualQuality_R | 3% below 19 | 2 of 11 (not `ok` 2027–2035; 2027 within one cell) | 2 of 11 | 8.8% | same (2035) |
| B2, visualQuality_PR | 10% below 19 | 11 of 11 | 11 of 11 | 5.7% | same |
| B2, visualQuality_M | 20% below 20 | 11 of 11 | 11 of 11 | 3.3% | same |

On the pixels the 2035 plan could see (`zoneSharesPlanPopulation.csv`), W3 is `ok` in every zone
in every year 2035–2044 (largest shares 2.93%, 7.93% and 10.8%).

Reforestation (`reforestation()`), W3, by zone (cumulative to 2044; all of it in 2036):

| Zone | pixels | true ha |
|---|---|---|
| all | 25 572 | 154 504 |
| ungulateWinterRange_noHarvest | 6 426 | 38 810 |
| wildlifeHabitatNoHarvest | 5 036 | 30 418 |
| visualQuality_M | 836 | 5 047 |
| protected | 688 | 4 158 |
| visualQuality_PR | 330 | 1 995 |
| visualQuality_R | 32 | 193 |
| visualQuality_P | 32 | 193 |
| oldGrowthMgmtArea | 0 | 0 |

- The new young clock changes no yearly `ok` here. It changes only the shares of years in which
  cut pixels are back in the inventory with cohort ages older than the time since their cut: in W3,
  2044 (2036–2043 are unchanged: all those pixels count as young under either clock). The 2044
  understatement noted for run W2 is gone: visualQuality_R 1.86% instead of 0.50%,
  visualQuality_PR 7.30% instead of 3.55%. In B2 no cut pixel is back in the inventory by 2035 (cut
  pixels leave it until LandR's regeneration of 2036), so no inventory row carries the column's value
  and the shares are those of the earlier rule.
- The ws3 plans are unchanged (same planned rows as run W2): building the model at the first plan
  instead of at init changes no result, and the young-clock offset in `biomass_ws3Harvest` applies to
  no pixel at the 2025 and 2035 plans (no regenerated cut pixel is in the inventory before 2036).
- Reforestation happens once, in 2036: LandR's regeneration step (every 10 years) establishes cohorts
  on 25 572 pixels that had none and were never disturbed; they enter the inventory together, each
  as one event (none left and re-entered by 2044). It is the ingrowth that pushes visualQuality_R and
  visualQuality_PR over their caps in 2036–2043 (run W2 above). B2 ends in 2035, before it.
- No reforested pixel is counted before 2036 in either run; a run's first year is the reference
  and has no row.
- Package versions: W3 and B2 ran with `harvestConstraints_BC` at acadf9c, which required
  integrationSchemas at 36550ef (0.2.0). The modules' packages are installed after the project's, so
  that pin replaced 0.3.0 and both runs simulated with integrationSchemas 0.2.0. The
  `yearsSinceDisturbance` column is computed by `standInventory_LandR`, not by integrationSchemas,
  and its content was verified to be the same; with 0.2.0 it sits after the schema's columns and
  0.3.0's checks on it did not run. The project now pins `harvestConstraints_BC` at 801e4db, which
  requires 0.3.0; setup now keeps integrationSchemas 0.3.0 (ade0c04) installed, with no reinstall.

## Results: the ws3 planner over three plans at the final pins (TSA 40, 2025–2050, run W4)

Run W3's settings to 2050, so that a third plan (2045) reads an inventory in which regrown cut pixels
carry `yearsSinceDisturbance`, at the project's current pins (biomass_ws3Harvest b01f64a,
standInventory_LandR 3de072f, harvestConstraints_BC 801e4db, integrationSchemas 0.3.0 at ade0c04,
checked after setup); seed 1, natural regeneration:
`scripts/runMeasured.sh logs/run-2c-W4.log '.planner <- "ws3"; .volumeConversion <- "boudewynInverse"; .endYear <- 2050; outputRoot <- "outputs/check-2c-ws3-2050"; source("global.R"); source("scripts/saveRunObjects.R")'`,
then `Rscript --no-init-file scripts/check-2c.R outputs check-2c-ws3-2050 none check-2c-ws3-2044-ysd`
(log: `logs/check-2c-W4.log`).

| | W4 (ws3, 2025–2050) |
|---|---|
| integrationSchemas in the run | 0.3.0 (ade0c04) |
| Planned rows 2025–2044 against W3 (integrationSchemas 0.2.0) | identical, every year (20 of 20 files, compared with `cmp`; `samePlannedRows()` says FALSE because the runs cover different years) |
| Harvested area; removed biomass | 405 139 ha; 69.51 Mt |
| Harvested area per year, 2045–2050 | 12 388–12 872 ha |
| Planned = applied cells; largest `relDiff` | yes; 0 |
| ws3 plan events 2025 / 2035 / 2045 | 90 s / 71 s / 72 s; each solved |
| Wall time, peak memory | 7.2 min, 10.7 GB |
| Inventory rows with `yearsSinceDisturbance`: 2045 plan; 2050 | 33 968 of 665 638; 56 262 of 686 558 |
| Reforestation, cumulative (pixels, true ha) | 34 639 pixels, 209 258 ha (25 572 in 2036, 9 067 in 2046) |

The young clock in the 2045 plan's inventory (`youngClockAtPlans.csv`; the 2025 and 2035 plans had no
row with a value):

| Share rule | cap | inventory rows in the zone | with `yearsSinceDisturbance` | young by min(age, ysd) | of them young by that clock only (not by age) |
|---|---|---|---|---|---|
| visualQuality_R | 3% below 19 | 1 390 | 33 | 11 | 11 |
| visualQuality_PR | 10% below 19 | 10 756 | 480 | 367 | 367 |
| visualQuality_M | 20% below 20 | 21 606 | 1 630 | 1 418 | 1 418 |

Zone shares (`checkZoneShares()`), with the young clock min(age, ysd) and by age only:

| Zone | rows `ok`, min(age, ysd) | rows `ok`, age only | not `ok` (both) | young share 2045 / 2050, min(age, ysd) | age only |
|---|---|---|---|---|---|
| visualQuality_R | 18 of 26 | 18 of 26 | 2036–2043 | 1.65% / 2.07% | 0.86% / 1.93% |
| visualQuality_PR | 21 of 26 | 21 of 26 | 2037, 2039, 2041–2043 | 7.17% / 7.39% | 3.89% / 5.76% |
| visualQuality_M | 26 of 26 | 26 of 26 | | 9.74% / 8.62% | 3.38% / 5.89% |

None of the rows over its cap is within one cell. On the pixels the 2045 plan could see
(`zoneSharesPlanPopulation.csv`), every zone is `ok` in every year 2045–2050 (largest shares 1.79%,
7.21% and 11.35%).

- The third plan is the first in which the planner's young clock acts: 1 796 inventory rows in the
  share zones count young only by their time since the cut, and the planner splits their stands by
  the young-clock offset. That plan solves, and every zone holds its cap in every year after it
  (2045–2050), by min(age, ysd), which the check now uses. By age only the young shares would be
  about half as large (visualQuality_M 3.38% instead of 9.74% in 2045).
- This run has no age-only planner to compare with, so it shows that the plan holds the caps with the
  young clock, not how much the clock changed the plan.
- The caps are broken only in 2036–2043, by the 2036 ingrowth after the 2035 plan (as in runs W2
  and W3); 2025–2044 is the same simulation as W3. TSA 40's `belowAge` values (19, 19, 20) are not
  all multiples of the 10-year period: this is the production case for the planner's rounding of the
  young clock to whole periods, which counts a pixel young up to one period longer, never shorter.
- Reforestation has a second step in 2046 (LandR's regeneration every 10 years): 9 067 more pixels.
  It does not push a zone over its cap here.

## Results: a second study area, Kamloops TSA (TSA 11)

The same project on the Kamloops Timber Supply Area (`TSA_NUMBER` 11 in the BC Data Catalogue,
2.77 Mha), with no change to the modules other than two species rows in biomass_yieldTablesWS3's
Boudewyn lookup (western redcedar `Thuj_pli`, CANFI 702, and western hemlock `Tsug_het`, CANFI 402;
TSA 40 has neither). Seed 1, natural regeneration, otherwise the defaults:

```sh
scripts/runMeasured.sh logs/run-tsa11-ws3-2050.log '.unit <- "TSA11"; .planner <- "ws3"; .volumeConversion <- "boudewynInverse"; .endYear <- 2050; outputRoot <- "outputs/tsa11-ws3-2050"; source("global.R"); source("scripts/saveRunObjects.R")'
scripts/runMeasured.sh logs/run-tsa11-simple-2035.log '.unit <- "TSA11"; .planner <- "simple"; .endYear <- 2035; outputRoot <- "outputs/tsa11-simple-2035"; source("global.R"); source("scripts/saveRunObjects.R")'
Rscript --no-init-file scripts/check-run.R outputs/tsa11-ws3-2050/TSA11/clearcut_R100/natural/rep1 logs/run-tsa11-ws3-2050.log
Rscript --no-init-file scripts/check-run.R outputs/tsa11-simple-2035/TSA11/clearcut_R100/natural/rep1 logs/run-tsa11-simple-2035.log
```

`scripts/check-run.R` runs the standard checks of `R/checks.R` on one run folder of any unit and
planner, including the ws3 planner's missing-curve fallbacks.

Kamloops' LandR species are `Pseu_men`, `Abie_las`, `Pinu_con`, `Thuj_pli`, `Pice_eng_gla`,
`Pice_eng`, `Popu_tre`, `Tsug_het` and `Betu_pap` (by leading-species pixels in 2025; 338 427
inventory rows). The THLB is the official THLB of TSA 11 (923 898 ha rasterised, 157 873 cells);
other units' official THLB inside the study area is less than 1 400 ha in total and not on the grid.

| | ws3, 2025–2050 | simple, 2025–2035 |
|---|---|---|
| Planned = applied cells, every year | yes | yes |
| Mass balance, largest yearly `relDiff` | 0 | 0 |
| Planned cells in no-harvest zones | 0 | 0 |
| Zone shares (`checkZoneShares()`), rows `ok` | 92 of 104 (12 over by more than one cell, below) | 38 of 44 (visualQuality_R over from 2030, 6.1% in 2035) |
| Zone shares on the pixels each plan could see | 104 of 104 | |
| Reforestation, cumulative | 21 160 pixels, 124 148 ha (16 974 pixels in 2036, 4 186 in 2046) | 0 (LandR's first regeneration step is in 2036) |
| Harvested area; per year | 286 740 ha; 8 041–15 308 ha | 92 792 ha; 8 251–9 025 ha |
| Removed biomass | 51.0 Mt | 15.0 Mt |
| ws3 plan events 2025 / 2035 / 2045 | 626 s / 763 s / 974 s; each solved | |
| Wall time, peak memory | 65 min, 18.9 GB (inits partly cached) | 36 min, 24.2 GB (inits recomputed) |

- The ws3 rows over a cap are visualQuality_R in 2036–2038 and 2046–2048 (up to 6.6% against 3%)
  and visualQuality_PR in 2036–2039 (up to 12.1% against 10%), the years after a plan. They come
  from cohorts LandR establishes after the plan (pixels that enter the inventory then, young), not
  from the cut: on the pixels each plan could see, every zone holds its cap in every year (largest
  shares 2.2%, 7.3%, 16.6% and 14.4%). This is the ingrowth effect of TSA 40's runs W2–W4.
- The simple planner turns share caps into a rotation age and does not enforce them, as on TSA 40.
- 50 cells of the 2025 plan (2–11 a year in 2026–2034) were not harvested because their cohorts had
  all died by their year (biomass_ws3Harvest's "no cohorts" skip); TSA 40 had none.
- The first attempt, with nothing cached, took 54 min to the end of the inits and peaked at 39.4 GB (the data preparation and
  the official THLB downloads of 12 units, 21 min); each ws3 plan takes 10 to 16 minutes here
  against about 80 s on TSA 40.

## Results: both planners at a common harvested area (TSA 40, 2025–2050, seed 1)

Both planners run with `.harvestAreaTarget <- 9847` (ha per year), the mean yearly area of the
simple planner's Hanzlik run on TSA 40 in 2025–2035 (run B above: 108,315 ha in 11 years,
recomputed from its applied rows). Everything else is at the defaults of the time (ws3's curves: the
exact-inverse conversion, `.volumeConversion = "boudewynInverse"` now), `.endYear <- 2050`, seed 1.
Measured with `scripts/check-run.R` and `scripts/compare-runs.R` (new: harvested area, removed
biomass and ws3's planned volume per year, THLB age classes, zone shares, time and memory).

| Measure | simple | ws3 |
|---|---|---|
| Harvested area per year, mean (min–max) | 9,842 ha (9,828–9,850) | 9,814 ha (8,988–10,412) |
| Harvested area, total 2025–2050 | 255,897 ha | 255,155 ha |
| Removed biomass, total | 42.13 Mt | 45.52 Mt |
| Removed biomass per harvested ha | 164.6 t | 178.4 t |
| Planned volume (ws3 plan, first period of each plan) | — | 61.8 M m³ (about 2.4 M m³ a year) |
| THLB older than 140 years, 2035 / 2050 | 70,336 / 220,183 ha | 17,256 / 98,708 ha |
| THLB 0–20 years or cut and not restocked, 2035 / 2050 | 141,002 / 201,590 ha | 140,198 / 200,697 ha |
| Zone-share rows within cap (of 78) | 70 | 62 |
| Run time / peak memory | 41 min / 22 GB (empty cache) | 19 min / 20 GB |

- Both hold the area. The simple planner is within 20 ha of the target every year. ws3's plan
  meets it exactly per 10-year period (98,470 ha), and the cut is close: 97,609 ha in 2025–2034
  (−0.9 %). Its spatial allocation front-loads each period, though: about 10,400 ha in the first
  year down to about 9,000 ha in the last. It rounds each development type and age to whole cells
  a year, so the cut differs a little from the plan.
- At the same area, ws3 removes 8 % more biomass, because it picks the stands with the most volume:
  it cuts the oldest forest first. Its THLB older than 140 years is a quarter of the simple
  planner's in 2035 and less than half in 2050. Young area (0–20 years, plus cut and not yet
  restocked) is nearly the same for both, as the area cut is.
- Zone shares: both breach the caps only in 2036–2043 (ws3 also in 2044). Those are the years when
  25,000-odd cells that were unstocked in 2025 enter the inventory (see the W3 and B2 results). The
  simple planner breaches the retention zone (3 % cap; peak 3.65 %). ws3 breaches the retention
  zone (peak 5.15 %) and the partial-retention zone (10 % cap; peak 10.97 %), because its 2035 plan
  does not see that ingrowth.
- THLB age classes use `min(age, yearsSinceDisturbance)`. Cut cells with no cohorts yet are a class
  of their own.

Seeds 2 and 3 were not run (the machine's memory was taken by other runs).

## Modules

Modules are git submodules in `modules/`, each pinned to a commit (`useGit = "sub"` in
`setupProject()`). The pins are in `global.R` (`modules =`, and `packages =` for
`disturbanceTable`); the submodule commits are the same.

| Module | Repository | Role |
|---|---|---|
| `Biomass_speciesData` | PredictiveEcology | species cover |
| `localEcozones` | PredictiveEcology | ecoregions (BEC zones) |
| `Biomass_borealDataPrep` | PredictiveEcology | LandR data prep |
| `Biomass_speciesFactorial` | PredictiveEcology | factorial growth table |
| `Biomass_speciesParameters` | PredictiveEcology | growth curves from sample plots |
| `Biomass_yieldTables` | PredictiveEcology | yield curves |
| `harvestConstraints_BC` | AllenLarocque | timber harvesting land base and harvest-constraint zones and rules |
| `Biomass_core` | PredictiveEcology | growth |
| `standInventory_LandR` | AllenLarocque | stand inventory, each year before the harvest |
| `simpleHarvestPlanning` | AllenLarocque | plan (`.planner = "simple"`) |
| `biomass_yieldTablesWS3` | AllenLarocque | ws3 yield curves (`.planner = "ws3"`, `.existingCurves = "landrSingleSpecies"`) |
| `yieldCurves_FEMIC` | AllenLarocque | ws3 yield curves and stand classifier from FEMIC (`.planner = "ws3"`, `.existingCurves = "femic"`) |
| `yieldCurves_RSYC` | AllenLarocque | ws3 yield curves and stand classifier from RSYC (`.planner = "ws3"`, `.existingCurves = "rsyc"`) |
| `yieldCurves_LandR` | AllenLarocque | ws3 yield curves and stand classifier from `Biomass_yieldTables`' bare-ground tables (`.planner = "ws3"`, `.existingCurves = "landrMixFromBareGround"`) |
| `biomass_ws3Harvest` | AllenLarocque | plan with ws3 (`.planner = "ws3"`) |
| `disturbanceApply_LandR` | AllenLarocque | apply |
| `regenerate_LandR` | AllenLarocque | replant |

Packages: `AllenLarocque/disturbanceTable` (the shared disturbance table format) and
`AllenLarocque/integrationSchemas` (the stand inventory, THLB and harvest-constraint formats).

Two module names differ only by an underscore: PredictiveEcology's `harvestConstraintsBC` (with its
`thlbBC`) gives the planner rotation-age layers (`spatialConstraints`) and is no longer used here;
`harvestConstraints_BC` replaces both, with the same data layers and filters, and gives zones with
rules plus the THLB. With `.thlbMethod = "threshold"` its THLB is the one `thlbBC` gave.

`global.R` sets the module init order (`loadOrder`). The apply and replant modules both expect and
create `cohortData` and `pixelGroupMap`, and the planner reads `cohortData` and writes
`disturbanceTable`, which the apply module reads. These make dependency cycles that run through
`Biomass_yieldTables` and `harvestConstraints_BC`; SpaDES removes the edges on such cycles,
and the automatic order then runs `Biomass_yieldTables`' init (and the planner's) before
`Biomass_borealDataPrep` has made `cohortData`. The two modules' own `loadOrder` metadata (init after
`Biomass_borealDataPrep` and `Biomass_core`) places them correctly but cannot order the other modules,
so the explicit order stays.

**Do not add `LandRCBM_partialDisturbance`.** It removes harvested biomass and replants too, so with
it the harvest would be removed twice.

## Data limits

- The timber harvesting land base and the harvest constraints (`harvestConstraints_BC`) are BC data,
  so the project runs in BC only. The study area enters only through `global.R`.
- The first study area is TSA 40; the second is TSA 11 (Kamloops), see its results above.
- The example prescription `pl70sx30` plants `Pice_gla`, which is not in TSA 11's species list.

## Tests

`tests/testthat/test-eventOrder.R` runs the project with `.endYear = 2026`, so with harvest and
growth in 2025 and 2026. It checks that in each of those years harvest, apply, replant and growth all
run, in that order, after the stand inventory's `build`, which is for the harvest's year, that
replant's priority is below 5 (`Biomass_core`'s `Dispersal`), that
`LandRCBM_partialDisturbance` is not in the run, and that the run manifest records a completed run.
A second test runs it with `.planner = "ws3"` and checks that the inventory's `build` (2), the
ws3 plan (2.25, in 2025 only), the planned rows (2.5), apply (3), replant (3.5) and growth run in
that order each year, after the yield-curve update, and that the planned cells were all applied; it
is skipped when Python's ws3 1.0.5 cannot be imported through reticulate.
Its outputs and log go to a temporary folder, not
`outputs/`. It is long (the first run installs packages and downloads data). It needs testthat,
which is not in the project library; `--no-init-file` keeps the project's `.Rprofile` from replacing
the library path that has it (the run itself still uses the project library):

```sh
Rscript --no-init-file -e 'testthat::test_file("tests/testthat/test-eventOrder.R")'
```

`tests/testthat/test-checks.R` tests `R/checks.R` on a fixture: the yearly files of a 4 x 4
simulation of `disturbanceApply_LandR` for 2025 and 2026 (`tests/testthat/fixtures/`, written by
`fixtures/make-disturbanceTable.R`), `checkNoHarvestZones()` and `netdownReport()` on 4 x 4
constraint, THLB and official-THLB fixtures (`fixtures/make-constraints.R`), `netdownReport()`
and `cellArea_ha()` on a small Lambert Conformal Conic grid, `checkThlbReport()`, and
`checkZoneShares()` on a run it writes to a temporary folder (also on a longitude/latitude grid, for
true areas; and with `yearsSinceDisturbance`: a pixel aged 30, disturbed 5 years before, counts
young; a pixel without biomass takes its `yearsSinceDisturbance`), and `reforestation()` on a
2025–2028 run (new pixels, a disturbed pixel left out, a pixel entering and cut in the same year
counted, a reforested pixel re-entering as a new event, true areas, a grid of another geometry and a
zone named "all" refused). It is quick and needs
testthat, data.table and terra:

```sh
Rscript --no-init-file -e 'testthat::test_file("tests/testthat/test-checks.R")'
```

`tests/testthat/test-checks.R` also tests the run manifest functions (`prepareRunFolder()`,
`writeRunManifest()`, `completeRunManifest()`) and the refusal of a shorter rerun's leftover years
and of an interrupted run. `tests/testthat/test-launcherSetup.R` (quick) checks the project library
path and the planner's modules (pins matching the submodule commits). `tests/testthat/test-seed.R` (long: two runs of the project with `.endYear = 2025`) checks that
two runs with the same seed plan the same harvest:

```sh
Rscript --no-init-file -e 'testthat::test_file("tests/testthat/test-seed.R")'
```

## Licence

GPL-3; see `LICENSE`.
