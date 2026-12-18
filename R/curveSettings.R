## The growth curves the ws3 planner plans on, chosen by two settings of global.R (docs: README.md,
## "Curves for existing and regenerated stands"). Sourced by global.R before R/launcherSetup.R, whose
## plannerModules() and checks use these functions.
##
## `.existingCurves`: how the curves of the stands that exist are made.
##   "landrSingleSpecies"     biomass_yieldTablesWS3: LandR's curves by species, site quality and
##                            ecoregion, one species per stand class (the default; what `.yieldSource`
##                            "landr" gave)
##   "landrMixFromBareGround" yieldCurves_LandR: Biomass_yieldTables' tables, every species set grown
##                            together from bare ground
##   "landrFromCohorts"       yieldCurves_LandR, curves grown from the stands' own cohorts (not built yet)
##   "femic"                  yieldCurves_FEMIC (what `.yieldSource` "femic" gave)
##   "rsyc"                   yieldCurves_RSYC (what `.yieldSource` "rsyc" gave)
## `.regenCurves`: how the curves of regenerating (clear-cut) stands are made.
##   NA (default)             clear-cut stands keep their own curve, as before
##   "landrMixFromBareGround" curves grown from bare ground
##   "landrMixHeadstart"      curves where the species that come back first (serotinous, resprouting)
##                            grow alone for the first years
## `.yieldSource` ("landr", "femic", "rsyc") is still accepted as the old name of `.existingCurves`.

existingCurvesValues <- c("landrSingleSpecies", "landrMixFromBareGround", "landrFromCohorts", "femic", "rsyc")
regenCurvesValues <- c("landrMixFromBareGround", "landrMixHeadstart")

## The pairs that are supported: one row per `.existingCurves` value, the `.regenCurves` values it takes
## (NA_character_ for none). The others wait for planting, which adds regeneration curves for a stand
## that is replanted with another species set.
supportedCurvePairs <- list(landrSingleSpecies = NA_character_,
                            femic = NA_character_,
                            rsyc = NA_character_,
                            landrMixFromBareGround = c(NA_character_, "landrMixHeadstart"),
                            landrFromCohorts = c("landrMixFromBareGround", "landrMixHeadstart"))

## The old `.yieldSource` value of an `.existingCurves` value ("landrSingleSpecies" was "landr"); the
## bare-ground and cohort curves had no `.yieldSource` value
yieldSourceAliases <- c(landr = "landrSingleSpecies", femic = "femic", rsyc = "rsyc")

checkExistingCurvesValue <- function(existingCurves) {
  if (length(existingCurves) != 1L || is.na(existingCurves) || !existingCurves %in% existingCurvesValues)
    stop(".existingCurves must be one of ", paste0('"', existingCurvesValues, '"', collapse = ", "),
         ", got ", deparse(existingCurves), call. = FALSE)
  existingCurves
}

## The settings as one resolved pair, list(existing, regen). `yieldSource` is the old setting and
## `existingCurves` the new one: at most one of them is set (NULL is unset). `regenCurves` NULL or NA is
## "no regeneration curves". Stops on an unknown value, on both old and new, and on a pair that is not
## supported (naming planting, the work that adds the others). Resolved values pass through unchanged.
curveSettings <- function(yieldSource = NULL, existingCurves = NULL, regenCurves = NULL) {
  if (!is.null(yieldSource) && !is.null(existingCurves))
    stop("Set either .yieldSource or .existingCurves, not both (.yieldSource ", deparse(yieldSource),
         " is the old name of .existingCurves; \"landr\" is \"landrSingleSpecies\")", call. = FALSE)
  existing <- if (!is.null(yieldSource)) {
    unname(yieldSourceAliases[checkYieldSourceValue(yieldSource)])
  } else if (is.null(existingCurves)) {
    "landrSingleSpecies"
  } else {
    checkExistingCurvesValue(existingCurves)
  }
  regen <- NA_character_
  if (!is.null(regenCurves)) {
    if (length(regenCurves) != 1L || !(is.na(regenCurves) || regenCurves %in% regenCurvesValues))
      stop(".regenCurves must be NA or one of ", paste0('"', regenCurvesValues, '"', collapse = ", "),
           ", got ", deparse(regenCurves), call. = FALSE)
    regen <- as.character(regenCurves)
  }
  if (existing == "landrFromCohorts" && is.na(regen))
    stop('.existingCurves "landrFromCohorts" needs .regenCurves to be "landrMixFromBareGround" or ',
         '"landrMixHeadstart" (got NA): its curves cover the stands that exist, and regenerating ',
         "stands need curves of their own", call. = FALSE)
  allowed <- supportedCurvePairs[[existing]]
  if (!(if (is.na(regen)) anyNA(allowed) else regen %in% allowed))
    stop(".existingCurves ", deparse(existing), " with .regenCurves ", deparse(regen), " is not supported yet: ",
         "that pair needs planting, the work that adds regeneration curves for replanted stands. ",
         ".existingCurves ", deparse(existing), " takes .regenCurves ",
         paste(ifelse(is.na(allowed), "NA", paste0('"', allowed, '"')), collapse = " or "), call. = FALSE)
  list(existing = existing, regen = regen)
}

## The curve module of `.existingCurves`, pinned by commit. "landrFromCohorts" is not built yet and stops.
existingCurvesModule <- function(existing) {
  switch(checkExistingCurvesValue(existing),
         landrSingleSpecies = "AllenLarocque/biomass_yieldTablesWS3@4fc32e6f9f2088f6bbe67400093542af0d4b3e2c",
         landrMixFromBareGround = "AllenLarocque/yieldCurves_LandR@b6eebaffe5d359de1fb505666c84643304e2ad08",
         landrFromCohorts = stop('.existingCurves "landrFromCohorts" is not built yet (yieldCurves_LandR ',
                                 "stops on it at init); use \"landrMixFromBareGround\"", call. = FALSE),
         femic = "AllenLarocque/yieldCurves_FEMIC@3f14f6f3eb45812555fce3d1d42f3f741cda91ce",
         rsyc = "AllenLarocque/yieldCurves_RSYC@3ba17d3e2a152938fc572d89cbd5760605a70e41")
}

## TRUE when yieldCurves_LandR makes the curves (existing, or regenerating): then Biomass_yieldTables
## runs its tables to 300 years instead of the THLB age, as the bare-ground curves are used past it
usesLandrMix <- function(existing, regen) {
  existing %in% c("landrMixFromBareGround", "landrFromCohorts") ||
    (!is.na(regen) && startsWith(regen, "landrMix"))
}

## The age Biomass_yieldTables' tables run to: the THLB age (as before) unless yieldCurves_LandR makes
## curves, which want the stands' whole life; the THLB and green-up rules read the tables only up to
## the THLB age, so a longer table leaves them unchanged
yieldTablesMaxAge <- function(existing, regen, thlbAge) {
  if (usesLandrMix(existing, regen)) max(300L, as.integer(thlbAge)) else thlbAge
}
