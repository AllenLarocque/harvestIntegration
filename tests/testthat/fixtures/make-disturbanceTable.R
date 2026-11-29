## Writes the fixture tests/testthat/fixtures/disturbanceTable/ (used by test-checks.R) from a 4 x 4
## simulation of disturbanceApply_LandR (the module in modules/), 2025-2026, checkMassBalance = TRUE.
## Needs SpaDES.core, terra, data.table and disturbanceTable on the library path. From the project folder:
##   Rscript --no-init-file tests/testthat/fixtures/make-disturbanceTable.R "$PWD"
args <- commandArgs(TRUE); proj <- args[1]
suppressPackageStartupMessages({library(SpaDES.core); library(data.table)})
pgm <- terra::rast(nrows = 4, ncols = 4, xmin = 0, xmax = 400, ymin = 0, ymax = 400,
                   vals = rep(1:2, each = 8L), names = "pixelGroup")
cd <- data.table(pixelGroup = c(1L, 1L, 2L), ecoregionGroup = factor(rep("1_01", 3L)),
                 speciesCode = c("Pinu_con", "Pice_gla", "Pinu_con"),
                 age = c(60L, 30L, 100L), B = c(6000L, 2000L, 9000L))
row <- function(year, pixelIndex, speciesCode = NA_character_, severity = 1, type = "clearcut")
  data.table(year = as.integer(year), pixelIndex = as.integer(pixelIndex), speciesCode = speciesCode,
             ageMin = NA_integer_, ageMax = NA_integer_, severity = severity,
             severityBasis = "biomass", type = type, source = "fixture", stage = "planned",
             prescription = NA_character_)
dt <- rbind(row(2025, 1), row(2025, 9),                                  # clearcuts: 2 and 1 cohorts
            row(2025, 3, "Pinu_con"), row(2025, 3, "Pice_gla"),          # one pixel, two rows
            row(2026, 2, "Pinu_con", 0.5, "partial"), row(2026, 10))
out <- tempfile("fixture_"); dir.create(out)
sim <- simInitAndSpades(times = list(start = 2025, end = 2026), modules = "disturbanceApply_LandR",
  params = list(disturbanceApply_LandR = list(checkMassBalance = TRUE), .globals = list(verbose = FALSE)),
  paths = list(modulePath = file.path(proj, "modules"), outputPath = out),
  objects = list(cohortData = cd, pixelGroupMap = pgm, disturbanceTable = dt))
dest <- file.path(proj, "tests", "testthat", "fixtures", "disturbanceTable")
dir.create(dest, recursive = TRUE, showWarnings = FALSE)
file.copy(list.files(file.path(out, "disturbanceTable"), full.names = TRUE), dest, overwrite = TRUE)
print(list.files(dest))
