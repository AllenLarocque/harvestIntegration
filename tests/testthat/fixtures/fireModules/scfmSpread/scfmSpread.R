## Test stand-in for the real scfmSpread module (tests/testthat/test-fireSwap.R): the same module name,
## event name (`burn`) and priority (7.5), and the same `rstCurrentBurn` convention (scfm's map: 1 burned, 0 flammable and unburned (every cell of rasterToMatch that is not NA)).
## It burns the cells `burnCells` in the years `burnYears` and nothing in other years.
defineModule(sim, list(
  name = "scfmSpread",
  description = "Test stand-in: writes rstCurrentBurn in a yearly burn event, as the real scfmSpread does",
  keywords = "test",
  authors = person("Allen", "Larocque", role = c("aut", "cre")),
  childModules = character(0),
  version = list(scfmSpread = "0.0.0.9000"),
  timeframe = as.POSIXlt(c(NA, NA)),
  timeunit = "year",
  citation = list(),
  documentation = list(),
  reqdPkgs = list("terra"),
  parameters = bindrows(
    defineParameter("burnYears", "numeric", numeric(0), NA, NA, "years in which burnCells burn"),
    defineParameter("burnCells", "integer", integer(0), NA, NA, "cells that burn in burnYears")
  ),
  inputObjects = bindrows(
    expectsInput("rasterToMatch", "SpatRaster", "template grid")
  ),
  outputObjects = bindrows(
    createsOutput("rstCurrentBurn", "SpatRaster", "scfm's map: 1 burned, 0 flammable and unburned (every cell of rasterToMatch that is not NA)")
  )
))

doEvent.scfmSpread <- function(sim, eventTime, eventType) {
  switch(eventType,
    init = {
      sim <- scheduleEvent(sim, start(sim), "scfmSpread", "burn", eventPriority = 7.5)
    },
    burn = {
      burn <- terra::rast(sim$rasterToMatch, vals = 0)
      burn[is.na(terra::values(sim$rasterToMatch, mat = FALSE))] <- NA
      if (time(sim) %in% P(sim)$burnYears) burn[P(sim)$burnCells] <- 1
      sim$rstCurrentBurn <- burn
      sim <- scheduleEvent(sim, time(sim) + 1, "scfmSpread", "burn", eventPriority = 7.5)
    },
    warning(noEventWarning(sim))
  )
  invisible(sim)
}
