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
< replant 3.5 < `Dispersal` 5 < `mortalityAndGrowth` 6. No fire and no carbon model yet.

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
| `.rep` | `1L` | replicate number (output folder only) |
| `.seed` | `1L` | random seed of the simulation years, set with `set.seed()` after the module inits |
| `.overwrite` | `FALSE` | `TRUE` deletes an earlier run's yearly files and run manifest in the output folder first |

To change one for a single run, define it before sourcing, e.g. `.unit <- "TSA24"; source("global.R")`.
Set `doRun <- FALSE` first to stop after `setupProject()`.

Each run writes to its own folder,
`outputs/<unit>/<harvestType>_R<rotationAge>/<prescription>/rep<rep>/` (`natural` when
`.prescription` is `NA`); the yearly planned, applied and mass-balance tables are in its
`disturbanceTable/` folder. Settings not in the folder name (`.endYear`, `.bcLevel`, `.thlbAge`,
`.thlbMethod`, `.standInventory`, `.includeDeferrals`, `.planner`, `.seed`) do not change it, so runs that differ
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
  reach. `global.R` also seeds Python's `random` and `numpy.random` with `.seed`
  (`reticulate::py_set_seed()`) and sets `PYTHONHASHSEED` before Python starts. Two runs with the
  same seed then plan the same cells in every year (checked on TSA 40, 2025–2035). The hash seed is
  read only when Python starts, so `global.R` stops (`checkPythonHashSeed()`) if Python is already
  running in the session without it (e.g. a second `source("global.R")`): start a fresh R session.
- The inits of the two ws3 modules are not cached (`.useCache = FALSE`): `biomass_ws3Harvest`'s init
  makes the ws3 model, a Python object that a cached init cannot restore (the plan then fails with
  `'NoneType' object has no attribute 'dtypes'`), and `biomass_yieldTablesWS3`'s init loads its
  lookup tables into the R session. Both take about a second.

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
Other pixels take their inventory age. `ok` is TRUE when the young area is at most `maxShare` x
zone area; `withinOneCell` when it is at most that plus one cell (the zone's largest true cell
area), a diagnostic: ws3 allocates whole cells, one development type and age at a time, so a year's
cut can go over a binding cap by a fraction of a cell or more. It is not a bound the planner
guarantees. A missing `applied_` file of a run year, or an inventory file holding another year,
stops the check. The other columns give the
rule, the areas, the excess over the cap and the area cut in the zone that year (a zone over its cap
with no cut that year was over before; ws3 plans no harvest in a zone that is over its cap at the
start of a period). It measures only: it does not stop on an exceedance.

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

Run W was made with biomass_ws3Harvest at 30f170d, before the module kept its cut cells across plans
(see run W2 below for the current pin). Run W: `.planner <- "ws3"`, seed 1, natural regeneration, the defaults otherwise; compared with run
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
scripts/runMeasured.sh logs/run-2c-W.log '.planner <- "ws3"; outputRoot <- "outputs/check-2c-ws3"; source("global.R"); source("scripts/saveRunObjects.R")'
Rscript --no-init-file scripts/check-2c.R   # needs data.table and terra
```

## Results: the ws3 planner over two plans (TSA 40, 2025–2044, run W2)

Run W2: as run W, with biomass_ws3Harvest at ef77410, which keeps its cut cells across plans (a cut
cell with no cohorts at a later plan enters it in its zones as a young, never-harvested stand aged
since its cut), to 2044, so that it covers two full plans (2025 and 2035):
`scripts/runMeasured.sh logs/run-2c-W2.log '.planner <- "ws3"; .endYear <- 2044; outputRoot <- "outputs/check-2c-ws3-2044"; source("global.R"); source("scripts/saveRunObjects.R")'`,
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
| `biomass_yieldTablesWS3` | AllenLarocque | ws3 yield curves (`.planner = "ws3"`) |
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
- The first study area is TSA 40.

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
true areas). It is quick and needs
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
