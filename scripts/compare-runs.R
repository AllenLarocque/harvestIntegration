## Compares completed runs (either planner) after scripts/check-run.R has written perYear.csv and
## zoneShares.csv in each: harvested area and removed biomass per year, ws3's planned volume per year
## (first period of each plan / period length), THLB age classes in chosen years (age by
## min(age, yearsSinceDisturbance); cut cells not yet restocked as their own class), zone-share
## compliance, and run time and peak memory from the runMeasured.sh logs.
## Usage, from the project folder:
##   Rscript --no-init-file scripts/compare-runs.R <out.csv prefix> <label>=<run folder>[,<log>] ...
## e.g.
##   Rscript --no-init-file scripts/compare-runs.R outputs/area-compare simple=outputs/a/TSA40/clearcut_R100/natural/rep1,logs/a.log
args <- commandArgs(TRUE)
if (length(args) < 2) stop("Usage: compare-runs.R <out prefix> <label>=<run folder>[,<log>] ...")
prefix <- args[1]
suppressPackageStartupMessages(library(data.table))
source(file.path("R", "checks.R"))
ageYears <- c(2035, 2050)
breaks <- c(-Inf, 20, 40, 60, 80, 100, 140, Inf)
labels <- c("0-20", "21-40", "41-60", "61-80", "81-100", "101-140", ">140")

runs <- rbindlist(lapply(args[-1], function(a) {
  lab <- sub("=.*", "", a); rest <- strsplit(sub("^[^=]*=", "", a), ",")[[1]]
  data.table(label = lab, dir = rest[1], log = if (length(rest) > 1) rest[2] else NA_character_)
}))

perYear <- rbindlist(lapply(seq_len(nrow(runs)), function(i) {
  d <- runs$dir[i]
  py <- fread(file.path(d, "perYear.csv"))[, list(year, area_ha, removed_t)]
  sched <- list.files(d, "^ws3HarvestSchedule_year[0-9]{4}\\.rds$", full.names = TRUE)
  if (length(sched)) {
    man <- readRunManifest(d)
    pl <- 10L
    vol <- rbindlist(lapply(sched, function(f) {
      s <- readRDS(f); y0 <- as.integer(sub(".*_year([0-9]{4})\\.rds$", "\\1", f))
      data.table(year = y0 + seq_len(pl) - 1L, plannedVol_m3 = s$vol_harvested[s$period == 1] / pl)
    }))
    py <- merge(py, vol, by = "year", all.x = TRUE)
  } else py[, plannedVol_m3 := NA_real_]
  py[, label := runs$label[i]]
}))
fwrite(perYear, paste0(prefix, "-perYear.csv"))

ages <- rbindlist(lapply(seq_len(nrow(runs)), function(i) {
  d <- runs$dir[i]
  thlbR <- terra::rast(file.path(d, "post", "thlb.tif"))
  cellHa <- cellArea_ha(thlbR)
  inThlb <- which(terra::values(thlbR, mat = FALSE) %in% 1)
  ap <- rbindlist(lapply(disturbanceTableFiles(d, "applied"), fread, select = c("year", "pixelIndex")))
  rbindlist(lapply(ageYears, function(y) {
    inv <- readRDS(file.path(d, sprintf("standInventory_year%d.rds", y)))
    young <- if ("yearsSinceDisturbance" %in% names(inv)) pmin(inv$age, inv$yearsSinceDisturbance, na.rm = TRUE) else inv$age
    cls <- data.table(pixelIndex = inv$pixelIndex, class = as.character(cut(young, breaks, labels)))
    cls <- cls[pixelIndex %in% inThlb]
    cutCells <- setdiff(unique(ap[year <= y]$pixelIndex), cls$pixelIndex)
    cls <- rbind(cls, data.table(pixelIndex = intersect(cutCells, inThlb), class = "cut, unstocked"))
    cls[, list(area_ha = sum(cellHa[pixelIndex])), by = "class"][, `:=`(year = y, label = runs$label[i])]
  }))
}))
ages[, class := factor(class, c(labels, "cut, unstocked"))]
agesWide <- dcast(ages, label + year ~ class, value.var = "area_ha", fill = 0)
fwrite(agesWide, paste0(prefix, "-ageClasses.csv"))

zs <- rbindlist(lapply(seq_len(nrow(runs)), function(i) {
  z <- fread(file.path(runs$dir[i], "zoneShares.csv"))
  z[, list(rowsOk = sum(ok), rows = .N, overByMoreThanOneCell = sum(!withinOneCell),
           largestShare = round(max(youngShare), 4), maxShare = maxShare[1]), by = "zoneLayer"][
    , label := runs$label[i]]
}))
fwrite(zs, paste0(prefix, "-zoneShares.csv"))

timing <- vapply(runs$log, function(l) {
  if (is.na(l) || !file.exists(l)) return(NA_character_)
  x <- grep("^runMeasured:", readLines(l, warn = FALSE), value = TRUE)
  if (length(x)) tail(x, 1) else NA_character_
}, "")

summ <- perYear[, list(areaMean_ha = round(mean(area_ha)), areaMin_ha = round(min(area_ha)),
                       areaMax_ha = round(max(area_ha)), areaTotal_ha = round(sum(area_ha)),
                       removedTotal_Mt = round(sum(removed_t) / 1e6, 2),
                       removedPerHa_t = round(sum(removed_t) / sum(area_ha), 1),
                       plannedVolTotal_Mm3 = round(sum(plannedVol_m3) / 1e6, 2)), by = "label"]
summ[, timing := timing[match(label, runs$label)]]
fwrite(summ, paste0(prefix, "-summary.csv"))
cat("\n== Summary ==\n"); print(summ)
cat("\n== Per year ==\n"); print(dcast(perYear, year ~ label, value.var = c("area_ha", "removed_t"), fun.aggregate = function(x) round(sum(x))))
cat("\n== THLB age classes (ha) ==\n"); print(agesWide[, lapply(.SD, function(x) if (is.numeric(x)) round(x) else x)])
cat("\n== Zone shares ==\n"); print(zs)
