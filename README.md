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

## Prerequisites

- R >= 4.3
- git, and libgit2 (`libgit2-dev` on Debian/Ubuntu), for the module submodules
- Internet access, for the BC Data Catalogue (management units, THLB and harvest constraints) and for
  the NFIS / SCANFI data (land cover, forest attributes)

Packages need no manual install: `global.R` puts the project's own library first on the library
path, installs `SpaDES.project` there if it is missing, and `setupProject()` installs everything
else. Before that, `global.R` puts PredictiveEcology's r-universe first in `repos` (so the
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
| `.harvestType` | `"clearcut"` | or `"partial"` (dominant species only) |
| `.rotationAge` | `100` | Hanzlik rotation age |
| `.endYear` | `2035` | last simulated year (start is 2025) |
| `.bcLevel` | `"ZONE"` | BEC level for ecoregions: `"ZONE"` or `"SUBZONE"` |
| `.thlbAge` | `160L` | age at which a stand must reach 6000 g/m2 to be loggable |
| `.prescription` | `NA` | regeneration prescription of harvested pixels (`NA` = `"natural"`) |
| `.rep` | `1L` | replicate number (output folder only) |

To change one for a single run, define it before sourcing, e.g. `.unit <- "TSA24"; source("global.R")`.
Set `doRun <- FALSE` first to stop after `setupProject()`.

Each run writes to its own folder,
`outputs/<unit>/<harvestType>_R<rotationAge>/<prescription>/rep<rep>/` (`natural` when
`.prescription` is `NA`); the yearly planned, applied and mass-balance tables are in its
`disturbanceTable/` folder. Settings not in the folder name (`.endYear`, `.bcLevel`, `.thlbAge`) do
not change it, so runs that differ only in those need different `.rep` values.

`experiment.R` needs the five settings that name the output folder in its `runs` table and stops
before running anything if two rows would write to the same folder. It runs the first row alone (it
installs the packages), then the others `nAtOnce` at a time (default 1), writes one log per run in
`logs/`, and does not start the other rows if the first does not finish. A run counts as finished
when its log has `global.R`'s completion line (`harvestIntegration: simulation finished`), not by
its exit status alone.

### Regeneration prescriptions

`global.R` passes `regenPrescriptions` to the simulation: `natural` (plants nothing) and an example
planting prescription `pl70sx30` (lodgepole pine `Pinu_con` 0.7 and white spruce `Pice_gla` 0.3,
one year after the harvest). Set `.prescription <- "pl70sx30"` to plant the harvested pixels. Species
codes are LandR's as the data prep produces them; both are in TSA 40's species list (which also has
`Pice_eng_gla`, Engelmann x white spruce). Check them before using the prescription in another unit.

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
| `thlbBC` | PredictiveEcology | timber harvesting land base |
| `harvestConstraintsBC` | PredictiveEcology | parks, habitat, scenic areas, watersheds |
| `Biomass_core` | PredictiveEcology | growth |
| `simpleHarvestPlanning` | AllenLarocque | plan |
| `disturbanceApply_LandR` | AllenLarocque | apply |
| `regenerate_LandR` | AllenLarocque | replant |

Package: `AllenLarocque/disturbanceTable` (the shared disturbance table format).

`global.R` sets the module init order (`loadOrder`): the apply and replant modules both expect and
create `cohortData` and `pixelGroupMap`, and with those cycles the automatic order would run
`Biomass_yieldTables`' init before `Biomass_borealDataPrep` has made `cohortData`.

**Do not add `LandRCBM_partialDisturbance`.** It removes harvested biomass and replants too, so with
it the harvest would be removed twice.

## Data limits

- The timber harvesting land base (`thlbBC`) and the harvest constraints (`harvestConstraintsBC`) are
  BC data, so the project runs in BC only. The study area enters only through `global.R`.
- The first study area is TSA 40.

## Tests

`tests/testthat/test-eventOrder.R` runs the project with `.endYear = 2026`, so with harvest and
growth in 2025 and 2026. It checks that in each of those years harvest, apply, replant and growth all
run, in that order, that replant's priority is below 5 (`Biomass_core`'s `Dispersal`), and that
`LandRCBM_partialDisturbance` is not in the run. Its outputs and log go to a temporary folder, not
`outputs/`. It is long (the first run installs packages and downloads data). It needs testthat,
which is not in the project library; `--no-init-file` keeps the project's `.Rprofile` from replacing
the library path that has it (the run itself still uses the project library):

```sh
Rscript --no-init-file -e 'testthat::test_file("tests/testthat/test-eventOrder.R")'
```

## Licence

GPL-3; see `LICENSE`.
