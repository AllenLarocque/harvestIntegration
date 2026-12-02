## Test stand-in for the real fireSense_burn module (tests/testthat/test-fireSwap.R): the same module name,
## event name (`burn`) and priority (5.13), and the same `rstCurrentBurn` convention (fireSense's map: 1 burned, NA elsewhere (all NA in a year without fire)).
## It burns the cells `burnCells` in the years `burnYears` and nothing in other years.
defineModule(sim, list(
  name = "fireSense_burn",
  description = "Test stand-in: writes rstCurrentBurn in a yearly burn event, as the real fireSense_burn does",
  keywords = "test",
  authors = person("Allen", "Larocque", role = c("aut", "cre")),
  childModules = character(0),
  version = list(fireSense_burn = "0.0.0.9000"),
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
    createsOutput("rstCurrentBurn", "SpatRaster", "fireSense's map: 1 burned, NA elsewhere (all NA in a year without fire)")
  )
))

doEvent.fireSense_burn <- function(sim, eventTime, eventType) {
  switch(eventType,
    init = {
      sim <- scheduleEvent(sim, start(sim), "fireSense_burn", "burn", eventPriority = 5.13)
    },
    burn = {
      burn <- terra::rast(sim$rasterToMatch, vals = NA)
      burn[is.na(terra::values(sim$rasterToMatch, mat = FALSE))] <- NA
      if (time(sim) %in% P(sim)$burnYears) burn[P(sim)$burnCells] <- 1
      sim$rstCurrentBurn <- burn
      sim <- scheduleEvent(sim, time(sim) + 1, "fireSense_burn", "burn", eventPriority = 5.13)
    },
    warning(noEventWarning(sim))
  )
  invisible(sim)
}
