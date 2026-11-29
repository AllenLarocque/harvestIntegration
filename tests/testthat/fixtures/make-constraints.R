## Writes the harvest-constraint and netdown fixtures used by test-checks.R, on a 4 x 4 grid of 1 ha
## (100 m) cells in BC Albers, pixel 1 top left, numbered by row:
##   fixtures/harvestConstraintZones.tif and fixtures/harvestConstraintRules.csv, as
##   harvestConstraints_BC writes them: zone "protected" (noHarvest) on the bottom row (pixels 13-16),
##   zone "uwr" (minAge 120) on pixels 1, 2, 5 and 9;
##   fixtures/netdown/thlb.tif: THLB (1/NA) on pixels 1-6;
##   fixtures/netdown/official.gpkg: four official THLB polygons, one per row, with thlb_fact 1, 0.5,
##   0.3 and 0 (top to bottom), area_ha 4 and thlb_area_ha = 4 x thlb_fact.
## The planned rows of fixtures/disturbanceTable/ (pixels 1, 3, 9 in 2025; 2, 10 in 2026) are in no
## noHarvest zone. Needs terra and data.table. From the project folder:
##   Rscript --no-init-file tests/testthat/fixtures/make-constraints.R "$PWD"
args <- commandArgs(TRUE); proj <- args[1]
dest <- file.path(proj, "tests", "testthat", "fixtures")
dir.create(file.path(dest, "netdown"), recursive = TRUE, showWarnings = FALSE)

grid <- terra::rast(nrows = 4, ncols = 4, xmin = 1200000, xmax = 1200400, ymin = 1300000,
                    ymax = 1300400, crs = "EPSG:3005")
layer <- function(pixels, name) {
  r <- terra::rast(grid, vals = NA_real_)
  r[pixels] <- 1
  names(r) <- name
  r
}
zones <- c(layer(13:16, "protected"), layer(c(1, 2, 5, 9), "uwr"))
terra::writeRaster(zones, file.path(dest, "harvestConstraintZones.tif"), overwrite = TRUE)
rules <- data.table::data.table(ruleID = c("protected:noHarvest", "uwr:minAge"),
                                zoneLayer = c("protected", "uwr"), type = c("noHarvest", "minAge"),
                                category = c("protected", "wildlife"), minAge = c(NA, 120),
                                maxShare = NA_real_, belowAge = NA_real_, source = "fixture")
data.table::fwrite(rules, file.path(dest, "harvestConstraintRules.csv"))

terra::writeRaster(layer(1:6, "thlb"), file.path(dest, "netdown", "thlb.tif"), overwrite = TRUE)
rowPoly <- function(i) { # row i (1 = top) as a polygon
  y1 <- 1300400 - 100 * i
  sprintf("POLYGON ((1200000 %d, 1200400 %d, 1200400 %d, 1200000 %d, 1200000 %d))",
          y1, y1, y1 + 100, y1 + 100, y1)
}
fact <- c(1, 0.5, 0.3, 0)
official <- terra::vect(vapply(1:4, rowPoly, ""), crs = "EPSG:3005")
official$thlb_fact <- fact
official$area_ha <- 4
official$thlb_area_ha <- 4 * fact
terra::writeVector(official, file.path(dest, "netdown", "official.gpkg"), overwrite = TRUE)
print(list.files(dest, recursive = TRUE))
