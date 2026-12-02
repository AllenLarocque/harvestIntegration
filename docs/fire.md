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

| | scfm (`.fire = "scfm"`, runs) | fireSense (not yet an option, see below) |
|---|---|---|
| Fire modules | `scfmDataPrep`, `scfmIgnition`, `scfmEscape`, `scfmSpread` (AllenLarocque/scfm at 9213cb4, submodule `modules/scfm`), with scfmutils (AllenLarocque, 3521c8e) | `fireSense_ELFs`, the fit modules with `doFit = FALSE` (`fireSense_dataPrepFit`, `fireSense_ignitionFit`, `fireSense_spreadFit`: they read the ledger), `fireSense_dataPrepPredict`, `fireSense_ignitionPredict`, `fireSense_spreadPredict`, `fireSense_burn`; climate (`canClimateData`, `climateYear`) |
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

## fireSense: status and remaining blockers (2026-12-02)

What was checked, read-only:

| Item | Result |
|---|---|
| Fit ledgers (spread, ignition, ELF cache folders on Google Drive) | Public: they list and download with `googledrive::drive_deauth()` (googledrive's public API key). No sign-in or token is needed |
| fireSense zones (ELFs) over TSA 11 | 14.2, 14.3 and 14.4 (the ledger polygons overlap: about 12 %, 61 % and 64 % of the unit), plus 13.2.2 on 0.3 % |
| Newest fits for those zones | spread: written 2026-11-23, in every ledger file of 2026-11-30/12-01; ignition: written 2026-12-01 (the `natAgeIgn`/`natAgeISF` ledgers). The `natNowIgn_20261201` ignition ledger has no zone-14 rows |
| Climate | ClimateNA tile 16 covers TSA 11; its CanESM5 SSP2-4.5 yearly 2020s archive downloads with `reproducible::preProcess()` (reproducible 3.2.1.9090), no sign-in |

A short run was then tried, on a branch only (`feature/fire-sense`: `.fire = "fireSense"`, predict only):
- **Modules.** `fireSense_ELFs`, `fireSense_dataPrepFit`, `fireSense_ignitionFit`, `fireSense_spreadFit` (all three with `doFit = FALSE`, reading the newest ledger fits), `fireSense_dataPrepPredict`, `fireSense_ignitionPredict`, `fireSense_spreadPredict`, `fireSense_burn`, and `canClimateData`/`climateYear` (`modsForFireSense`). All are pinned at their heads of 2026-12-02, with fireSenseUtils at 023801d.
- **Why the fit modules are there.** The predict modules take the fitted models from them (`fireSense_IgnitionFitted`, `fireSense_EscapeFitted`, ...). With `doFit = FALSE` they only read the ledger.
- **Study area.** `studyArea_fireSense` is the management unit itself, because fireSense's modules need `studyArea` to cover it. So fires spreading in from outside the unit are not simulated.

The run stops before the first year, in `fireSense_dataPrepFit`'s `.inputObjects`:

```
Error in assert2(cohortDataOnlyForestLCC, classesToReplace = classesToReplace) :
  lcc classes were mismanaged and some classes were not replaced correctly;
           contact developers: code 235
Calls: source ... eval -> modCall -> createBiomass_coreInputs -> assert2
```

`fireSense_dataPrepFit` builds the vegetation of past years in nested simulations, even with `doFit = FALSE`. Those simulations use this project's `Biomass_borealDataPrep` (b8e4540, PredictiveEcology `development`). The fireSense team runs fireSense with the `modsForFireSense` branches of `Biomass_borealDataPrep` and `Biomass_core`, which differ from `development` by tens of commits each.

So the remaining blockers are:

1. **Vegetation module branches.** Either this project moves `Biomass_borealDataPrep` (and probably `Biomass_core`) to `modsForFireSense` for fireSense runs, or `fireSense_dataPrepFit` must work with the `development` branches. Moving changes the vegetation, so the harvest results and the `"none"` reproduction change, at least for fireSense runs.
2. **Code–ledger pairing.** Ledger rows carry a model tag and readers drop rows the code can't use, so the modules and fireSenseUtils must be pinned at the commits that wrote the ledger read. Not yet tested: the run stopped before the ledgers were read.
3. **Buffer.** A buffered study area for fireSense, so fires can spread in, needs `studyArea` itself to be buffered (fireSense's modules work over `studyArea`). That changes the harvest study area, unless the two areas are separated.
4. **Separate library.** fireSense's packages update LandR (1.2.0.9066 to 9069). The branch was run with its own package library (`R_USER_DATA_DIR`), so the project library, and with it the `"none"` reproduction, stays unchanged.

Once these are settled, `.fire = "fireSense"` needs:
- `fireSense` added to `fireOptions`;
- its modules added to `fireModules()`;
- its parameters (`dataYear` must agree across the LandR and fireSense modules);
- `fireSetup()` (`drive_deauth()`, `studyArea_fireSense`), as on the branch.
