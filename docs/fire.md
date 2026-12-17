# Fire in harvestIntegration

Fire is set by `.fire` in `global.R` (functions in `R/fire.R`). It is off by default
(`.fire = "none"`), and then a run is exactly as before.

Fire goes through the project's own disturbance framework, the same chain as the harvest:
the shared disturbance table (`disturbanceTable`), the apply step (`disturbanceApply_LandR`),
regeneration (`regenerate_LandR`) and the stand inventory (`standInventory_LandR`). There is no
separate fire-effects layer.

## How a fire reaches the cohorts

All of this happens in the fire year:

```
fire module ── burn event ──► rstCurrentBurn (> 0 = burned this year)
                                   │
disturbanceApply_LandR ── applyFire (burn priority + 0.05)
   1. disturbanceTable::recordBurn(): one applied row per burned cohort
      (type "wildfire", severity 1, removedB = the cohort's B)
   2. disturbanceTable::applyDisturbanceEvents(): every cohort on the burned cells removed
      (one whole-pixel severity-1 row per cell); the cells get pixel group 0
   3. rows appended to appliedDisturbances; appliedFire_<year>.csv, massBalanceFire_<year>.csv
                                   │
regenerate_LandR ── postFireRegen (burn priority + 0.1)
   LandR::doSerotiny(), LandR::doResprouting(), LandR::updateCohortData() on the burned pixels,
   from the species and ages of the rows (the functions LandR::FireDisturbance() calls);
   burned pixels appended to treedFirePixelTableSinceLastDisp (Biomass_core's dispersal reads it)
                                   │
next year ── standInventory_LandR (priority 2): wildfire rows reset yearsSinceDisturbance
             planners: ws3 skips cells another source disturbed since its plan; replans from
             the inventory (regrown cells are young)
```

The three framework steps are parameters with no-op defaults in their modules
(`fireApplyPriority`, `postFireRegenPriority`, `standReplacingTypes`). `fireParams()` sets them
for a fire run.

- **Kill.** Fire removes all of a burned cell's cohorts, through the same code that applies
  harvest rows. LandR's `FireDisturbance()` keeps the old cohorts on burned cells in a year in
  which no cell regenerates. That cannot happen here: the apply step has already removed them.
- **Regeneration** is LandR's. Serotiny and resprouting follow the burned species, age, light
  and establishment probability. Where they succeed, the new cohorts are the same as
  `FireDisturbance()`'s (a test in regenerate_LandR checks this). A cell where nothing
  regenerates stays empty until seeds arrive through Biomass_core's dispersal.
- **Fire is natural regeneration only.** The wildfire rows exist only after that year's replant
  event (3.5), so they are never planted.
- **Years since disturbance.** A wildfire row of severity 1 resets the clock
  (`standReplacingTypes = "wildfire"`). Under scfm the fire comes after the year's growth and
  mortality, so a stand whose biomass fell during the year loses less in the fire than it had at
  the inventory. The ratio rule (removed / inventory biomass ≥ 1) would miss that fire.
- **The ws3 planner.** `biomass_ws3Harvest` reads `appliedDisturbances`. Cells with rows from
  another source since its plan year are skipped when their planned year comes, so a burned and
  regrown cell is not clearcut as if it were old. The next plan reads the inventory, where those
  cells are young.

## Configuration: scfm vs fireSense

| | scfm (`.fire = "scfm"`, runs) | fireSense (`.fire = "fireSense"`, runs; see below) |
|---|---|---|
| Fire modules | `scfmDataPrep`, `scfmIgnition`, `scfmEscape`, `scfmSpread` (AllenLarocque/scfm at d0fb5e8, release v2.1.0.9001, submodule `modules/scfm`), with scfmutils (AllenLarocque, 2ba92c4, release v2.0.9.9012) | `fireSense_ELFs`, the fit modules with `doFit = FALSE` (`fireSense_dataPrepFit`, `fireSense_ignitionFit`, `fireSense_spreadFit`: they read the ledger), `fireSense_dataPrepPredict`, `fireSense_ignitionPredict`, `fireSense_spreadPredict`, `fireSense_burn`; climate (`canClimateData`, `climateYear`) |
| Producer (`fireProducer()`) | `scfmSpread` | `fireSense_burn` |
| Burn priority (`fireBurnPriority()`) | 7.5 | 5.13 |
| `fireApplyPriority` / `postFireRegenPriority` | 7.55 / 7.6 | 5.18 / 5.23 |
| `fireSource` of the rows | `"scfmSpread"` | `"fireSense_burn"` |
| `standReplacingTypes`, `postFireTypes` | `"wildfire"` | same |
| `rstCurrentBurn` | 1 burned, 0 flammable and unburned, `NA` not flammable | 1 burned, `NA` elsewhere; all `NA` in a year without fire |
| Inputs | study area, fire history (NFDB), land cover (flammability); calibrates itself at init. Reads no vegetation or climate | LandR `cohortData`/`pixelGroupMap` (fuels), yearly climate, a **fit** for the study area's fire zones (ELFs) |

`fireFrameworkParams()` gives the framework part for either model. A swap changes only the module
list, the burn priority that the other priorities follow, and `fireSource`.
`tests/testthat/test-fireSwap.R` shows this without a fireSense fit. Two stand-in modules have the
real names (`scfmSpread`, `fireSense_burn`), each with its real event, priority and
`rstCurrentBurn` convention. They run through the pinned disturbanceApply_LandR and
regenerate_LandR with the project's parameters, and give identical cohorts and fire rows. A year
without fire (an all-`NA` map for fireSense) changes nothing.

## Climate (`.climate`)

fireSense's ignition and spread respond to yearly climate (fire-season drought and temperature
variables of the fits). `canClimateData` prepares a historical stack (observed, to 2025) and a
projected one (CNRM-ESM2-1, SSP3-7.0, at its defaults), and `climateYear` picks one year of one of
them for each simulation year (`climateYearsUsed.csv` in the output folder records the climate year
and its source for every year).

| `.climate` | Each simulation year's climate | Parameters added |
|---|---|---|
| `"projected"` (default) | its own year: observed while the historical stack has it (2025), then the projection. The projection ends in 2100: later years are drawn at random from all available years (climateYear's default) | none |
| `"projected-endOfCentury"` | as `"projected"` to 2100; each later year a projected year drawn from 2071–2100 (`endOfCenturyClimateYears`), the projection's last 30 years: the climate held at the end of the century. A year before 2071 without its own layer in every climate variable is drawn from 2071–2100 too (climateYear names such years once); a year of 2071–2100 missing from the data stops the run. Needs climateYear's `keepAvailableYears` (AllenLarocque/climateYear#3) | `climateYear`: `samplingRange = 2071:2100`, `yearSeed = .seed`, `keepAvailableYears = TRUE` |
| `"historical"` | an observed year drawn from 1986–2024 (`historicalClimateYears`, `R/fire.R`); the fire regime of the fitting period, the basis scfm is calibrated on | `climateYear`: `samplingRange = 1986:2024`, `yearSeed = .seed` |

With `yearSeed`, the sequence of drawn years depends only on `.seed`, not on the run's other random
numbers. `.climate` applies to `.fire = "fireSense"` only; with `"none"` or `"scfm"`, `"historical"`
and `"projected-endOfCentury"` stop with an error.

climateYear comes from Allen's fork (AllenLarocque/climateYear, branch `allen-dev`), which adds `keepAvailableYears`. A checkout
made before the switch still fetches from PredictiveEcology and may stay at the old commit, which
ignores `keepAvailableYears`; a fireSense run then stops after setupProject() (`checkClimateYearCheckout()`).
Move it once, in the project folder:

```sh
git submodule sync -- modules/climateYear
git submodule update --init -- modules/climateYear
```

canClimateData's `projectedType = "hindcast"` is not used for this: in this project
`fireSense_dataPrepFit` supplies `climateVariables`, and hindcast mode then resamples the projected
stack, so the drawn years are projected ones (a test on 2025–2027 drew 2033, 2089 and 2076).

## Running a fire model without applying its burns (`.fireApply`)

`.fireApply = FALSE` (with `.fire` "scfm" or "fireSense") runs the fire model with the same set-up as
usual: the same modules, pins, package library, species table, climate and fire calculations, and its yearly
burn maps (`rstCurrentBurn_year<y>.tif`) are saved. Only the framework's fire events are left out
(disturbanceApply_LandR's `applyFire`, regenerate_LandR's `postFireRegen`, wildfire rows resetting
years since disturbance), so no cohort is removed and nothing regenerates after fire. The fire models
never change cohorts themselves. Compared with a `.fire = "none"` run of the same seed, it shows what a
fire model's set-up does to the forest apart from fire itself (for fireSense: its other vegetation
pins, LandR version and species table). The default, TRUE, adds nothing: runs are as before.
The burn sequence over time is not that of a burning run: the fire model's own state (fireSense's
non-forest time since burn, scfm's time since fire) still records its burns while the forest does not,
and the model still draws random numbers, so after the first year a `.fire = "none"` run of the same
seed also differs in its random draws (for example in where harvest falls). The comparison therefore
measures the whole set-up without burn application, not vegetation growth alone; judge it against the
spread between seeds. `scripts/check-run.R` then reports the burn maps' cells and stops with an error
unless there is a burn map for every year, some cell burned, and no applied fire file was written.

## Event order within a year

| Priority | Event |
|---|---|
| 2 | standInventory_LandR: record last year's applied rows (harvest and fire); build the inventory |
| 2.25 | ws3 plan (every 10 years, ws3 planner) |
| 2.5 | harvest: planned rows |
| 3 | disturbanceApply_LandR apply: planned rows (`appliedDisturbances` replaced) |
| 3.5 | regenerate_LandR replant (prescriptions) |
| 5 | Biomass_core dispersal (every 10 years) |
| **5.13** | **fireSense burn**; then **5.18** applyFire, **5.23** postFireRegen |
| 6 | Biomass_core growth and mortality |
| 7 | Biomass_core ageing (every 10 years) |
| **7.5** | **scfm ignite, escape, burn**; then **7.55** applyFire, **7.6** postFireRegen |

Under fireSense the fire lands before that year's growth: burned cells don't grow that year, and
the new cohorts grow the same year. Under scfm the fire lands after growth and ageing: burned
cohorts grow first, the new cohorts start growing the next year. The same year's harvest (2.5–3.5)
comes before the fire either way, so a cell can be cut and then burn in one year (its fire rows
then record what was left). Keep this in mind when comparing the two models.

## Outputs of a fire run

- `disturbanceTable/appliedFire_<year>.csv`: the year's wildfire rows (one per burned cohort; a
  burned cell with no cohorts gives one row with `removedB` 0). Burned cells off the landscape
  (pixel group `NA`, e.g. non-forest) give no row.
- `disturbanceTable/massBalanceFire_<year>.csv`: removed biomass per the rows vs the change in
  pixel biomass. Should be 0 apart from rounding.
- `rstCurrentBurn_year<year>.tif` (each year), `pixelGroupMap_year<end>.tif`.
- `planned_`/`applied_<year>.csv` hold the harvest only, as without fire.
- `scripts/check-run.R` adds fire per year (`fireByYear()`): burned cells on the landscape vs the
  cells of the fire rows, burned area, biomass removed, and the fire mass balance.

## Interchangeable, and not

| Interchangeable | Not interchangeable |
|---|---|
| `rstCurrentBurn` as "> 0 = burned this year" | The 0 class (scfm only); nothing here reads it |
| Everything after the burn: rows, kill, regeneration, inventory, planner | The burn's place in the year (before or after growth, above) |
| `burnMap` (cumulative count) | `burnSummary` columns (scfm `areaBurned`, `PolyID`; fireSense `areaBurnedHa`); `timeSinceFire` (scfm only) |
| | Fire regime definitions: escape is > 1 cell in scfm, ≥ 50 ha in fireSense; causes N/L vs natural+unknown |
| | The lever for "more fire": scfm `fireMultiplier` at calibration; fireSense climate scenario |

## fireSense (`.fire = "fireSense"`): configuration and status (2026-12-03)

`.fire = "fireSense"` runs with both planners on TSA 11 (first runs, 2026-12-03; see "First runs" below). Every problem met on the way (the NBAC download, the LandR branches, assertion code 235, fit inputs built for a predict-only run, the init order, the species table), with its cause, our fix and a possible upstream fix, is in `docs/fireSense-integration-issues.md`.

### How it is configured (R/fire.R)

| Item | Setting |
|---|---|
| Fire modules | `fireSense_ELFs` 6917c4c, `fireSense_dataPrepFit` 512199c, `fireSense_ignitionFit` 95afcd5, `fireSense_spreadFit` c8a33c0, `fireSense_dataPrepPredict` a8adec1, `fireSense_ignitionPredict` dbc29a6, `fireSense_spreadPredict` d4bc669, `fireSense_burn` 44d11d9; `canClimateData` 71a50a1, `climateYear` 9f6e6b6 (Allen's fork, `allen-dev`: adds `keepAvailableYears`). These are the heads of 2026-12-16, as FireSenseTesting runs them. Full SHAs in `R/fire.R` |
| Fits | Predict only: the three fit modules have `doFit = FALSE` and read the stored fits named by `.fireSenseFits` (default `"latest"`; see "Fits" below); the predict modules take the fitted models from them |
| Packages | fireSenseUtils 03f8c34 (0.2.3.9206); climateData 63f7716 (3.0.0.9000); LandR `modsForFireSense` 93bcbc0 (1.2.0.9074); reproducible PredictiveEcology 5f9a985 (3.3.0.9003, development 2026-12-16, pinned for every setting; has the resume of a download cut short, see "NBAC download") |
| Module order | fireSense's data preparation (`canClimateData`, `climateYear`, `fireSense_ELFs`, `fireSense_dataPrepFit`) inits after `Biomass_speciesData` and before `Biomass_borealDataPrep` (`initOrder` in `global.R`, `fireSenseDataPrepModules`), and is listed there too (`fireDataPrepModules()`); the other fireSense modules come last (`fireModules()`). See "Module order" below. The other `.fire` settings' module lists are unchanged |
| Vegetation (fireSense only) | `Biomass_borealDataPrep` b21a465 and `Biomass_core` 8280baf, the heads of their `modsForFireSense` branches on 2026-12-16. The fireSense team's runs name these branches without pinning them, so these are the commits they use as of today. The other `.fire` settings keep the project's pins (b8e4540, ea4d586); the submodule gitlinks stay at those, and a fireSense run checks out the `modsForFireSense` commits in the working tree |
| Package library | fireSense runs must use their own library: `R_USER_DATA_DIR=<folder> Rscript global.R`, else `global.R` stops (`checkFireLibrary()`). They install other versions (LandR from `modsForFireSense`), and the shared library must not change, or the other settings would no longer reproduce |
| Google Drive | The ledgers are public: `fireSetup()` calls `googledrive::drive_deauth()`. No sign-in, no token |
| Species | `sppEquiv` from `LandR::speciesInStudyArea(mergeHybridSpruce = "engelmann")`: the hybrid white x Engelmann spruce merged into Engelmann spruce, as in the spread fit (`fireSenseSppEquiv()`; issues doc entry 6). The other `.fire` settings keep the default table, the hybrid its own species |
| Study area | `studyArea_fireSense` = the management unit, unbuffered: fireSense's modules work over `studyArea`, which must cover it. Fires spreading in from outside the unit are not simulated |
| LandR assertions | Off for fireSense runs, as in the fireSense team's runs (see "Pin choices" below) |
| Framework | As for scfm: `fireApplyPriority` 5.18, `postFireRegenPriority` 5.23 (fireSense burns at 5.13, before growth) |

### Pin choices and why

- **Everything moves together.** The fits published since 2026-12-10 need the modules of that time: with the pins of 2026-12-02, "latest" picked up a new ignition fit that the older code could not predict from, and TSA 40 stopped. Newer modules in turn need the newer `modsForFireSense` commits of LandR, `Biomass_borealDataPrep` and `Biomass_core`, fireSenseUtils, and climateData 3.
- **Each package pin states its own version as the minimum**, or a fresh library can get the development head instead.
- **LandR assertions off.** With them on, `fireSense_dataPrepFit`'s nested vegetation build stops in `LandR::assert2` (code 235). The cause: fireSense's land-cover map has codes outside `Biomass_borealDataPrep`'s list of land-cover codes, so the module skips its class-240 replacement, and ecoregion groups such as `3_240` remain. This happens with the `development` and the `modsForFireSense` branches alike. The fireSense team's launchers all set `LandR.assertions = FALSE`, so their runs carry the same groups. Worth raising with them.

### Fits (`.fireSenseFits`)

| Value | What a run reads |
|---|---|
| `"latest"` (default) | For each zone, its newest usable fit, whichever file holds it. A run can mix sets, and the choice changes when new fits are published |
| The name of a set, e.g. `"Baseline_20261210"` | That set's two files (spread; ignition and escape). Every zone in the unit needs a fit in both, or the run stops before the first year. Only sets fitted on 1986–2025 can be named. A name whose files cannot be read, or are empty, also stops (`checkFireSenseFitFiles()`); fireSense alone would read the latest fits instead |

State on 2026-12-16 of `Baseline_20261210` (fire years 1986–2025): ignition fits for 46 zones, spread fits for 36. The 11 zones missing from its spread file have one in the set before it, `crpsCauseAnnNat_20261118` (1986–2024), which is what `"latest"` uses for them:

| Unit | Zones (share of the unit's cells) | Without a Baseline spread fit |
|---|---|---|
| TSA 40 | 9.1.1 (70 %), 4.3 (44 %), 9.2.1 (19 %), 12.3 (18 %), 14.1 (17 %) | 4.3 |
| TSA 11 | 14.4 (63 %), 14.3 (63 %), 14.2 (13 %) | 14.4 |

(Zone polygons overlap, so shares add to more than 100 %.) So neither unit can run on `Baseline_20261210` by name until zones 4.3 and 14.4 are added. The set is still being added to (spread file last changed 2026-12-16), so its name fixes which set is read, not its exact content.

A set whose fits use a climate variable outside fireSense's default list needs it named in `.fireSenseIgnitionClimate`: canClimateData builds its layers before the fits are read.

With `"latest"` and `.fireSenseIgnitionClimate = "Tmax_sm"`, two TSA 40 runs to 2027 finished on 2026-12-16 at these pins (ws3 planner, FEMIC curves, historical climate; simple planner, LandR curves, projected-endOfCentury).

### Climate

ClimateNA tile 16 covers TSA 11. Its CanESM5 SSP2-4.5 yearly archive for the 2020s downloads with `reproducible::preProcess()`, with no sign-in.

### NBAC download

`fireSense_dataPrepFit`'s `.inputObjects` needs the national NBAC fire polygons (`https://cwfis.cfs.nrcan.gc.ca/downloads/nbac/NBAC_1972to2025_20260513_shp.zip`, 1,257,052,370 bytes), even with `doFit = FALSE`. NRCan's server ends every single-connection download of it at about 1,078.6 MB (curl error 18 over HTTP/1.1, 92 over HTTP/2), from any network; it accepts range requests. reproducible's single-stream download then failed on every attempt. AllenLarocque/reproducible 1aa5b6f (`dlGeneric()`) asks for the rest with a Range request and appends it, one connection at a time (option `reproducible.download.resumeTries`, default 5). The change was merged into PredictiveEcology/reproducible's development branch (PE #692, 2026-12-07). Since 2026-12-10 global.R pins PredictiveEcology/reproducible (first 1a2db64, now 5f9a985) for every setting: the fork pin for fireSense alone conflicted with forestInputs' floor (>= 3.2.1.9103), so each fireSense run reinstalled reproducible twice and changed the shared library. In a fireSense run the file downloads, is resumed once, and extracts.

The first run in a library that has another reproducible than the pin installs the pinned one, then carries on with the version already loaded: stop that run and start a fresh R session (with the fork pin this happened on every fireSense run; with the one pin, once per library).

### Module order

`fireSense_dataPrepFit` expects its init (and its `dataPrepBuild` event, at priority 0) to run before the other modules' inits. It declares `standAgeMap` as an output, so `Biomass_borealDataPrep` does not build one, and sets it only in that init. With the fire modules listed last, `Biomass_borealDataPrep`'s init ran first, found no `standAgeMap` and stopped (`.compareCRS fail: sim$rasterToMatch_biomassParam is not same as sim$standAgeMap`). For fireSense runs, `global.R` therefore puts fireSense's data preparation (with the climate modules and `fireSense_ELFs`, its inputs) ahead of `Biomass_borealDataPrep`, and after `Biomass_speciesData`, whose `rasterToMatch_biomassParam` it uses, in its `initOrder`, which it gives `simInit()` as `loadOrder` (the module list alone does not set the order: SpaDES sorts modules by their inputs and outputs unless `loadOrder` is given). The module list follows the same order. No module code changes. `tests/testthat/test-fireSwap.R` checks both orders, and that the `none` and `scfm` module lists and init orders are as before (`fixtures/moduleLists-none-scfm.txt`, `fixtures/loadOrders-none-scfm.txt`).

### First runs (TSA 11, 2026-12-03)

Both completed (exit 0) with harvestIntegration at #24. `scripts/check-run.R`: harvest planned = applied cells every year, harvest and fire mass balance 0 every year, no harvest in no-harvest zones, applied fire cells = burned cells every year.

| Run | Years | Wall time | Peak memory | Harvested (ha) | Burned (ha) | Output folder |
|---|---|---|---|---|---|---|
| simple | 2025–2030 | 52 min | 37.4 GB | 50,913 | 27,024 | `outputs/tsa11-fireSense-simple-2030/TSA11/clearcut_R100/natural/rep1` |
| ws3 | 2025–2035 | 72 min | 35.1 GB | 132,720 (2025–2034) | 39,519 (2025–2034) | `outputs/tsa11-fireSense-ws3-2035/TSA11/clearcut_R100/natural/rep1` |

Burned area per year (true ha):

| Year | 2025 | 2026 | 2027 | 2028 | 2029 | 2030 | 2031 | 2032 | 2033 | 2034 | 2035 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| simple | 11,012 | 2,151 | 2,870 | 240 | 10,570 | 181 | | | | | |
| ws3 | 252 | 2,558 | 1,509 | 3,299 | 370 | 76 | 666 | 15,435 | 117 | 15,236 | (≈11,300) |

The ws3 run's year-2035 files (fire table, inventory, pixel-group map and the other end-of-run files) were lost to a disk failure on the machine right after the run: the checks cover 2025–2034, with the simple run's pixel-group map as the landscape mask (same unit and grid), and the 2035 burned area is from 1,932 burned cells read before the failure. The first run after a change of `sppEquiv` rebuilds fireSense_dataPrepFit's nested per-year vegetation (about 12 minutes).

Notes:
- **simple, 2030: `visualQuality_R` young-forest share 3.28 % (cap 3 %, 212 ha over).** Not caused by fire: 405 of the 422 young cells in the zone that year were clearcut in 2025–2030 and not burned, 2 were burned and cut, and 15 were young from before; fire touched 17 cells of the zone over the run. The simple planner overshoots this zone in 2030 without fire too (`tsa11-simple-2035`: 3.40 %; scfm: 3.46 %). The ws3 run keeps all zone shares within their caps to 2034.
- **The zone check (`checkZoneShares()`, `R/checks.R`) leaves out burned cells that do not regenerate.** Such a cell has no cohorts, so it is not in the stand inventory, and the check counts it neither in the zone's area nor in its young area (13 such cells in `visualQuality_R` in 2030 in the simple run, about 76 ha). Cleared cells are handled this way for clearcuts but not for fire. A cell burned in year y counts from year y + 1 (the inventory is built before the fire, at priority 2 against 5.13). Not changed yet.

