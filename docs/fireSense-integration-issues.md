# fireSense integration: problems and fixes

Problems met while running fireSense (predict only, from the fit ledgers) inside this project's
harvest chain (`.fire = "fireSense"`, see `docs/fire.md`), with what was done here and what an
upstream fix could be. File and line references are to the commits pinned in `R/fire.R` unless
stated otherwise:

| Repository | Commit |
|---|---|
| fireSense_dataPrepFit | 4fb3a3e |
| Biomass_borealDataPrep (`modsForFireSense`) | 6cec66d |
| Biomass_core (`modsForFireSense`) | 558c5eb |
| LandR (`modsForFireSense`) | ff8b146 (1.2.0.9068) |
| fireSenseUtils | 023801d |
| reproducible (PredictiveEcology `development`) | bba148b9 |

## 1. The NBAC download is cut off at about 1.08 GB

- **Symptom.** `fireSense_dataPrepFit`'s `.inputObjects` fails downloading
  `https://cwfis.cfs.nrcan.gc.ca/downloads/nbac/NBAC_1972to2025_20260513_shp.zip`
  (Content-Length 1,257,052,370), every time, at the same byte count:
  `Stream error in the HTTP/2 framing layer ... INTERNAL_ERROR (err 2)` (curl 92), or over HTTP/1.1
  `transfer closed with outstanding read data remaining` (curl 18).
- **Cause.** The server ends every single-connection transfer at about 1,078.6 MB, from any
  network. It accepts range requests (`Accept-Ranges: bytes`; a `Range: bytes=1078000000-`
  request returns 206 and completes). reproducible's `dlGeneric()` downloads one stream and stops
  when it is cut short (`R/download.R:1513`, `:1531` `.dlCheckSize()`); its ranged path is used
  only for URLs remapped by `reproducible.urlRemap` (`R/download.R:1406`).
- **What we did.** AllenLarocque/reproducible#3 (1aa5b6f): when a single-stream download ends
  early and the server takes Range requests, `dlGeneric()` requests the rest from the last byte
  received and appends it (only a `206` starting at that byte), one connection at a time, up to
  `reproducible.download.resumeTries` (default 5). Until 2026-12-10 fireSense runs
  installed that commit (harvestIntegration#21). Merged upstream as PE reproducible #692 (2026-12-07); since 2026-12-10 every setting pins PE reproducible instead (the fork pin conflicted with forestInputs' version floor): 1a2db64, then 5f9a985 (2026-12-16), as forestInputs moved its floor to 3.3.0.9001.
- **Upstream.** The same change, proposed to PredictiveEcology/reproducible (branch
  `AllenLarocque:upstream/resume-truncated-download`).

## 2. fireSense needs LandR functions that are on two diverged branches

- **Symptom.** No single LandR serves the modules fireSense runs with: the `modsForFireSense`
  Biomass_borealDataPrep calls `makeAndCleanInitialCohortData(rasterToMatch = )`, which only LandR
  `modsForFireSense` has, and fireSense_dataPrepFit commits after 4fb3a3e call
  `prepInputsDisturbanceYear(sources = )`, which only LandR `development` >= 1.2.0.9069 has.
- **Cause.** Biomass_borealDataPrep 6cec66d requires `PredictiveEcology/LandR@modsForFireSense
  (>= 1.2.0.9067)` (`Biomass_borealDataPrep.R:26`, call at `:849`). fireSense_dataPrepFit's later
  commits need LandR `development` >= 1.2.0.9069. The two LandR branches have diverged (53 and 6
  commits); neither has both functions. With the project's `development` pins of
  Biomass_borealDataPrep/Biomass_core, fireSense_dataPrepFit's nested vegetation build fails.
- **What we did.** fireSense runs only: Biomass_borealDataPrep 6cec66d and Biomass_core 558c5eb
  (`modsForFireSense` heads on 2026-12-02), LandR ff8b146, fireSense_dataPrepFit pinned at 4fb3a3e
  (`R/fire.R`), in their own package library (`checkFireLibrary()`).
- **Upstream.** Merge LandR `modsForFireSense` into `development` (or the reverse) so one LandR
  serves both; pin or tag the `modsForFireSense` module branches that fireSense runs depend on.

## 3. LandR assertion code 235 in the nested vegetation build

- **Symptom.** `lcc classes were mismanaged and some classes were not replaced correctly;
  contact developers: code 235` from `LandR::assert2()`, in fireSense_dataPrepFit's nested
  Biomass_borealDataPrep build.
- **Cause.** fireSense's land-cover map (`fireSenseUtils::makeFireSenseLCC()`) has codes outside
  Biomass_borealDataPrep's list of land-cover codes, so the module skips its class-240 replacement
  and ecoregion groups such as `3_240` remain; `assert2()` (called at
  `Biomass_borealDataPrep.R:1051`, `:1088`, `:1089`) then stops. Same with the `development` and the
  `modsForFireSense` branches.
- **What we did.** `options(LandR.assertions = FALSE)` for fireSense runs (`fireSetup()`,
  `R/fire.R`), as the fireSense team's launchers do. The class-240 groups remain in those runs.
- **Upstream.** Biomass_borealDataPrep could accept (or map) fireSense's land-cover codes, so the
  class-240 replacement runs and the assertion can stay on.

## 4. A predict-only run still builds the fit inputs

- **Symptom.** With `doFit = FALSE` in all fit modules (predict from the ledger), simInit still
  downloads and processes the national NBAC polygons (1.26 GB, entry 1), per-year stand-age and
  land-cover maps for 1985–2020, and nested vegetation builds per data year (tens of minutes on a
  first run).
- **Cause.** fireSense_dataPrepFit's `.inputObjects` builds `firePolys`/`firePolysForAge` from the
  latest NBAC release whenever they are not supplied and `useRasterizedFireForSpread` is `FALSE`
  (`fireSense_dataPrepFit.R:2109`–`:2150`, `fireSenseUtils::latestNBACUrl()`), and the per-year
  stand ages and land cover (`:2020`–`:2078`), without checking whether a fit will run
  (`fireSenseUtils::fitDataNeeded()`, used for the fit-prep events at `:1740`–`:1750`).
- **What we did.** Nothing in the project; the downloads are cached after the first run.
- **Upstream.** Skip the fit-only inputs in `.inputObjects` when `fitDataNeeded()` is `FALSE`
  (keep what prediction and the vegetation build need), or make them lazy.

## 5. Biomass_borealDataPrep's init finds no `standAgeMap`

- **Symptom.** `Error in .compareRas(sim$standAgeMap, sim$rasterToMatch_biomassParam, ...):
  .compareCRS fail: sim$rasterToMatch_biomassParam is not same as sim$standAgeMap`, in
  `createBiomass_coreInputs()`.
- **Cause.** fireSense_dataPrepFit declares `standAgeMap` as an output
  (`fireSense_dataPrepFit.R:544`), so Biomass_borealDataPrep's `.inputObjects` does not build one
  (`suppliedElsewhere("standAgeMap")`, `Biomass_borealDataPrep.R:1870`). fireSense_dataPrepFit sets
  it only in `dataPrepBuild` (`:799`), which its init schedules at priority 0 so it runs before the
  other modules' inits (`:583`–`:586`). It does that only if fireSense_dataPrepFit inits first: with
  the fire modules after the vegetation in the init order, `sim$standAgeMap` was `NULL` at
  `Biomass_borealDataPrep.R:567`. There `LandR::.compareRas()` stops by default
  (`stopOnError = TRUE`), so the realignment branch below it (`:570`) never runs, and the error
  names a CRS mismatch rather than a missing object.
- **What we did.** For fireSense runs, `initOrder` (`global.R`, given to `simInit()` as
  `loadOrder`) puts canClimateData, climateYear, fireSense_ELFs and fireSense_dataPrepFit after
  Biomass_speciesData and before Biomass_borealDataPrep (harvestIntegration#23; the module list
  follows the same order, #22). The module list alone does not set the order: SpaDES sorts by
  inputs and outputs, and this project passes `loadOrder`.
- **Upstream.** fireSense_dataPrepFit could declare its init-order need in its metadata
  (`loadOrder = list(before = "Biomass_borealDataPrep")`), or Biomass_borealDataPrep could build
  `standAgeMap` when it is still `NULL` at init. `.compareRas(..., stopOnError = FALSE)` at
  `Biomass_borealDataPrep.R:567` would make the realignment branch work as written.

## 6. The spread fit's species table replaces the project's and lacks `Pice_eng_gla`

- **Symptom.** `Error in createBiomass_coreInputs(sim): No trait values were found for
  Pice_eng_gla.` (`Biomass_borealDataPrep.R:672`–`:675`, after entry 5's fix).
- **Cause.** In a predict-only run with a ledger fit, fireSense_dataPrepFit's init replaces
  `sim$sppEquiv` with the `sppEquiv` stored with the spread fit (`fireSense_dataPrepFit.R:690`–`:694`),
  in which the hybrid white x Engelmann spruce is merged into Engelmann spruce
  (`LandR::speciesInStudyArea(mergeHybridSpruce = "engelmann")`). The species layers were built
  earlier by Biomass_speciesData with the project's default table, where `PICE_ENG_GLA` is its own
  species `Pice_eng_gla`. Biomass_borealDataPrep then builds species traits from the fit's table and
  finds none for `Pice_eng_gla`.
- **What we did.** For fireSense runs, `fireSetup()` supplies `sppEquiv` from
  `LandR::speciesInStudyArea(studyArea, mergeHybridSpruce = "engelmann")$sppEquiv`
  (`fireSenseSppEquiv()`, `R/fire.R`), so Biomass_speciesData merges the hybrid's layer into
  `Pice_eng` and the vegetation and the fit have the same species. The other `.fire` settings keep
  the default table (the hybrid its own species).
- **Upstream.** fireSense_dataPrepFit could check that the fit's species cover the species layers
  (and say which differ) before replacing `sim$sppEquiv`, or Biomass_speciesData could take the
  hybrid merge as a parameter so that both sides use one setting.

## 7. A package installed during setup is not the one the run uses

- **Symptom.** After harvestIntegration#21 pinned another reproducible, the first fireSense run
  printed `Package 'reproducible' version 3.2.1.9090 cannot be unloaded: ... namespace
  'reproducible' is imported by 'PSPclean', 'SpaDES.tools', 'LandR', ... so cannot be unloaded` and
  `Please restart R; reproducible was already loaded and AllenLarocque/reproducible@1aa5b6f... was
  installed`, then carried on: the NBAC download in that run used the old reproducible and was cut
  off as in entry 1.
- **Cause.** `SpaDES.project::setupProject()` loads reproducible (through its own dependencies)
  before it installs the project's packages; Require installs the pinned version but cannot
  replace the loaded namespace, and the run does not stop.
- **What we did.** Stopped the run and started a fresh R session, which loads the installed
  version (`docs/fire.md`, "NBAC download").
- **Upstream.** setupProject could stop (or restart the session) when a package it had to
  update is already loaded, instead of continuing with the old version.

## 8. A zone's stored ignition fit uses a climate variable that is not built

- **Symptom.** On TSA 40 (zones 12.3, 14.1, 4.3, 9.1.1, 9.2.1), the first prediction stops:
  `fireSense_ignitionPredict: the stored ignition fit of ELF 9.1.1 cannot predict these covariates: it
  uses features absent from the current covariates (Tmaxsm)`. TSA 11 (zones 14.2 to 14.4) is not
  affected.
- **Cause.** fireSense_dataPrepFit builds the ignition climate variables from
  `fireSenseUtils::defaultClimateVariablesForFire$ignition` (CMD, cumMDC, CMD_sm, CMD_sp) plus the
  variables of the zones' spread fits (`addFitClimateVariablesForFire(…, spreadFitClimateVariables(…))`,
  fireSense_dataPrepFit.R, around line 742). The variables of the stored *ignition* fits are not added.
  Zone 9.1.1's ignition fit was made in a run where Tmax_sm was among the ignition variables; none of
  the five zones' current spread fits uses Tmax_sm, so it is not built.
- **What we did.** `.fireSenseIgnitionClimate = "Tmax_sm"` (harvestIntegration): `fireSetup()` supplies
  `climateVariablesForFire` as fireSense's default with Tmax_sm added to `ignition` (spread stays
  `"auto"`). The Tmax_sm layers were already prepared (a spread candidate). TSA 40, simple planner,
  historical climate, 2025–2027 then runs: all five zones predict, checks pass.
- **Upstream.** fireSense_dataPrepFit could add the features of the reused ignition and escape fits
  to `climateVariablesForFire$ignition` (and their layers to `climateVariables`), as it does for the
  spread fits, so that every stored fit can predict.

## 9. Recovery copies fill the disk on long runs

- **Symptom.** A 200-year TSA 40 run of the TSA 40 matrix stopped in 2050 with `could not copy
  inputs/rstLCC2020_TSA40.tif to scratch/TSA40/._rmo/rmo…/fireSense_dataPrepPredict_ageNonForest_…:
  write error during file append`: the 2 TB disk was full.
- **Cause.** SpaDES.core's `spades.recoveryMode` (default 1) copies the file-backed objects of each
  event into `scratch/<unit>/._rmo/rmo<id>/<module>_<event>_<time>/` before the event, so that
  `restartSpades()` can restart from it. The copies of finished events are not removed. fireSense's
  data preparation has several file-backed rasters per yearly event: the 200-year simple planner,
  historical climate run left 1,300 event folders, 701 GB. Runs without fireSense leave much less
  (25 GB for two 200-year runs), and short runs do not notice.
- **What we did.** `spades.recoveryMode = FALSE` in `setupProject(options = )` (global.R). Results do
  not depend on it; only `restartSpades()` after a crash is lost. Deleted the `._rmo` folders.
- **Upstream.** SpaDES.core could keep only the copies of the last `recoveryMode` events (and remove
  older ones), or skip file-backed rasters whose files the event does not change.
