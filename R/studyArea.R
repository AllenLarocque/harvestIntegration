## The study area of global.R. Sourced from the project folder.

## A BC management unit (TSA or TFL, e.g. "TSA40") as a SpatVector in longitude/latitude: the unit
## from the BC Data Catalogue (timberSupply::bcManagementUnit(), which also removes active TFLs from a
## TSA), downloaded once through reproducible::prepInputs() (as its dlFun) and saved as
## bcManagementUnit_<unit>_EPSG4326.gpkg in `destinationPath`; later calls read that file.
bcManagementUnitArea <- function(unit, destinationPath) {
  targetFile <- paste0("bcManagementUnit_", unit, "_EPSG4326.gpkg")
  ## The download call, with the unit written into it. It is passed to prepInputs() as a variable:
  ## prepInputs() takes dlFun unevaluated and evaluates it with destinationPath and targetFile defined.
  dlCall <- bquote({
    terra::writeVector(timberSupply::bcManagementUnit(.(unit), crs = "EPSG:4326"),
                       file.path(destinationPath, targetFile), overwrite = TRUE)
    NULL
  })
  reproducible::prepInputs(targetFile = targetFile, destinationPath = destinationPath,
                           fun = "terra::vect", dlFun = dlCall)
}
