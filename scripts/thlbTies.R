## Ties at the cutoff of a "matchArea" THLB: rebuilds one unit's official THLB fraction on the run's
## grid as harvestConstraints_BC does (timberSupply::thlbOfficialBC(), 0 outside the unit's TSA
## coverage and in TFLs), takes N = round(sum(fraction)) and the N-th highest fraction as the
## cutoff, and counts the cells at the cutoff. Run after global.R with doRun <- FALSE, from the
## project folder (reads the BC Data Catalogue for the TSA and TFL boundaries):
##   Rscript -e 'doRun <- FALSE; source("global.R"); source("scripts/thlbTies.R")'
unit <- tolower(out$.unit)
rtm <- out$rasterToMatch
f <- terra::values(timberSupply::thlbOfficialBC(rtm, unit, file.path(out$paths$inputPath, "THLB")),
                   mat = FALSE)
covered <- terra::rasterize(timberSupply::bcAdminPolys(rtm, "TSA"), rtm)
tfl <- timberSupply::bcAdminPolys(rtm, "TFL")
if (nrow(tfl)) covered <- terra::mask(covered, tfl, inverse = TRUE)
inCover <- !is.na(terra::values(covered, mat = FALSE)) & !is.na(terra::values(rtm, mat = FALSE))
f[!inCover | is.na(f)] <- 0
cellHa <- terra::values(terra::cellSize(rtm, unit = "ha", transform = TRUE), mat = FALSE)  # true areas
S <- sum(f); N <- min(round(S), sum(f > 0)); cutoff <- sort(f[f > 0], decreasing = TRUE)[N]
cat(sprintf(paste0("%s: sum(fraction) = %.4f cells (%.3f ha); N = %d; cutoff = %.7f; cells above ",
                   "the cutoff %d; cells at the cutoff %d; marked %d (%.3f ha); tie overshoot %d ",
                   "cell(s)\n"),
            unit, S, sum(f * cellHa), N, cutoff, sum(f > cutoff), sum(f == cutoff), sum(f >= cutoff),
            sum(cellHa[f >= cutoff]), sum(f >= cutoff) - N))
