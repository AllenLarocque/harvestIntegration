## Saves the objects the shared-inventory and constraints checks need (scripts/check-2b.R) in <outputPath>/post/. Source it
## after global.R, in the same R session (it uses `out` and `sim`), e.g. from the project folder:
##   Rscript -e 'outputRoot <- "outputs/check-2b-full"; source("global.R"); source("scripts/saveRunObjects.R")'
post <- file.path(out$paths$outputPath, "post")
dir.create(post, showWarnings = FALSE)
terra::writeRaster(sim$thlb, file.path(post, "thlb.tif"), overwrite = TRUE)
terra::writeRaster(sim$pixelGroupMap, file.path(post, "pixelGroupMap.tif"), overwrite = TRUE)
if (!is.null(sim$standInventory)) saveRDS(sim$standInventory, file.path(post, "standInventory.rds"))
saveRDS(sim$cohortData, file.path(post, "cohortData.rds"))
if (!is.null(sim$harvestConstraints)) saveRDS(sim$harvestConstraints$rules, file.path(post, "rules.rds"))
## the events as they ran, with their clock times (event durations, e.g. ws3's plans)
saveRDS(as.data.frame(SpaDES.core::completed(sim)), file.path(post, "completed.rds"))
## the planner's rotation-age map (as in its harvest event, with the end-of-run pixelGroupMap), from
## whichever constraints the run had: spatialConstraints (PredictiveEcology's harvestConstraintsBC)
## or harvestConstraints (harvestConstraints_BC)
## (simpleHarvestPlanning's: not for a ws3 run)
sc <- sim$spatialConstraints
if (is.null(sc) && !is.null(sim$harvestConstraints) && !identical(out$.planner, "ws3")) {
  source(file.path("modules", "simpleHarvestPlanning", "R", "harvestConstraints.R"), local = TRUE)
  sc <- rotationLayersFromConstraints(sim$harvestConstraints, sim$pixelGroupMap)
}
if (!is.null(sc)) {
  terra::writeRaster(sc, file.path(post, "rotationLayers.tif"), overwrite = TRUE)
  terra::writeRaster(timberSupply::rotationAgeMap(sc, sim$pixelGroupMap, out$.rotationAge),
                     file.path(post, "rotationMap.tif"), overwrite = TRUE)
}
message("saveRunObjects: saved in ", post)
