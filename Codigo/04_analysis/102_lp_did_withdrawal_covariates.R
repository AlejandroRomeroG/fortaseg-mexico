# Ajuste por regresión de los cambios del gasto, estimado sólo entre controles.
source("Codigo/utils/00_helpers.R", encoding = "UTF-8")
source("Codigo/utils/lp_did_overlap.R", encoding = "UTF-8")
load_required_packages(c("data.table", "digest"))
setDTthreads(1L)
out <- file.path(root, "output", "lp_did_covariates_2026_11_30")
prior <- file.path(root, "output", "lp_did_2026_11_30")
panel_path <- file.path(root, "output", "high_coverage_sdid_2026_11_27", "panel.csv")
inputs <- c(file.path(prior, "withdrawal_sample.csv"), panel_path, file.path(out, "baseline_covariates.csv"),
            file.path(prior, "withdrawal_paths.csv"))
get <- function(path) {
  ids <- intersect(c("cve_ent", "cvegeo"), names(fread(path, nrows = 0)))
  fread(path, colClasses = list(character = ids), na.strings = "NA")
}
sample <- get(inputs[1])[eligible == TRUE, .(cve_ent, cvegeo, municipality, treated = group == "assigned_2020")]
panel <- get(panel_path)
states <- unique(panel[, .(cve_ent, state_name)])
covars <- get(inputs[3])
xcols <- c("log_population", "illiteracy_pct_2010")
stopifnot(!anyDuplicated(sample$cvegeo), !anyDuplicated(covars$cvegeo),
          all(sample$cvegeo %chin% covars$cvegeo), !anyDuplicated(panel, by = c("cvegeo", "year")))
units <- merge(sample, covars[, c("cvegeo", xcols), with = FALSE], by = "cvegeo", all.x = TRUE)
units[, complete_x := is.finite(log_population) & is.finite(illiteracy_pct_2010)]
units[, in_hull := NA]
units[complete_x == TRUE, in_hull := lp_in_hull(.SD[!treated], .SD),
      by = cve_ent, .SDcols = xcols]
wide <- dcast(panel[cvegeo %chin% units$cvegeo], cvegeo ~ year, value.var = "security_pc")
x <- merge(units[complete_x == TRUE], wide, by = "cvegeo")
stopifnot(all(is.finite(as.matrix(x[, as.character(2015:2024), with = FALSE]))))

# Pronóstico para el municipio asignado promedio. Los pesos de los controles
# equivalen a OLS con intercepto e interpolan el centroide de las X de los tratados.
fit_state <- function(d, y, stage, year) {
  treated <- which(d$treated)
  controls <- which(!d$treated)
  nt <- length(treated)
  nc <- length(controls)
  z <- data.table(stage = stage, year = year, n_treated = nt, n_controls = nc,
    unadjusted = NA_real_, unadjusted_se = NA_real_, adjusted = NA_real_, adjusted_se = NA_real_,
    low = NA_real_, high = NA_real_, frozen_adjusted = NA_real_, negative_donor_weight = NA_real_,
    max_abs_donor_weight = NA_real_, max_leverage = NA_real_, status = "no_comparison")
  if (!nt || !nc) return(z)
  yc <- y[controls]
  yt <- y[treated]
  crude <- mean(yt) - mean(yc)
  z[, unadjusted := crude]
  if (nt > 1L && nc > 1L && var(yt) + var(yc) > 0)
    z[, unadjusted_se := sqrt(var(yt) / nt + var(yc) / nc)]
  X <- cbind(intercept = 1, as.matrix(d[, ..xcols]))
  C <- X[controls, , drop = FALSE]
  T <- X[treated, , drop = FALSE]
  fit <- lm.fit(C, yc)
  if (fit$rank < ncol(C) || nc <= ncol(C)) {
    z[, status := "insufficient_control_support"]
    return(z)
  }
  delta <- yt - as.vector(T %*% fit$coefficients)
  w <- as.vector(C %*% solve(crossprod(C), colMeans(T)))
  h <- rowSums(qr.Q(fit$qr)^2)
  stopifnot(abs(sum(w) - 1) < 1e-8, max(abs(crossprod(w, C) - colMeans(T))) < 1e-7,
            abs(mean(delta) - (mean(yt) - sum(w * yc))) < 1e-7)
  z[, `:=`(adjusted = mean(delta), negative_donor_weight = -sum(w[w < 0]),
           max_abs_donor_weight = max(abs(w)), max_leverage = max(h), status = "estimated")]
  if (nt > 1L && all(1 - h > 1e-8) && (var(yt) + var(yc) > 0)) {
    se <- sqrt(var(delta) / nt + sum((w * fit$residuals / (1 - h))^2))
    if (se > 0) {
      margin <- qt(.975, min(nt - 1L, nc - ncol(C))) * se
      z[, `:=`(adjusted_se = se, low = adjusted - margin, high = adjusted + margin)]
    }
  }
  if (stage == "holdout") {
    # Congelar las pendientes usando exclusivamente 2015–2018. En el año
    # reservado sólo se observa el cambio medio de los controles (choque común).
    drift <- (d[["2018"]][controls] - d[["2015"]][controls]) / 3
    z[, frozen_adjusted := crude - (year - 2018L) * sum((w - 1 / nc) * drift)]
  }
  z
}
windows <- rbind(data.table(stage = "event", year = 2015:2024),
                 data.table(stage = "annual_pre", year = 2016:2020),
                 data.table(stage = "holdout", year = 2019:2020),
                 data.table(stage = "post_mean", year = 2024L))
run_state <- function(code, target) {
  d <- x[cve_ent == code & (target == "complete" | !treated | in_hull)]
  results <- rbindlist(lapply(seq_len(nrow(windows)), function(i) {
    stage <- windows$stage[i]
    year <- windows$year[i]
    if (stage == "post_mean") {
      y <- rowMeans(d[, as.character(2021:2024), with = FALSE]) - d[["2020"]]
    } else {
      base <- switch(stage, event = 2020L, annual_pre = year - 1L, holdout = 2018L)
      y <- d[[as.character(year)]] - d[[as.character(base)]]
    }
    fit_state(d, y, stage, year)
  }))
  results[, `:=`(cve_ent = code, scope = target)]
}
results <- rbindlist(lapply(states$cve_ent, function(code)
  rbind(run_state(code, "complete"), run_state(code, "overlap"))))
results <- merge(results, states, by = "cve_ent")
setcolorder(results, c("cve_ent", "state_name", "scope", "stage", "year"))
stopifnot(nrow(results) == nrow(states) * nrow(windows) * 2L,
          !anyDuplicated(results, by = c("cve_ent", "scope", "stage", "year")))
original <- get(inputs[4])
check <- merge(results[scope == "complete" & stage == "event"], original, by = c("cve_ent", "year"))
same <- check[n_treated.x == n_treated.y & n_controls.x == n_controls.y]
stopifnot(identical(is.na(same$unadjusted), is.na(same$estimate)),
          max(abs(same$unadjusted - same$estimate), na.rm = TRUE) < 1e-8)
rmse <- function(v) if (all(is.finite(v))) sqrt(mean(v^2)) else NA_real_
summary <- results[stage == "post_mean"]
for (phase in c("annual_pre", "holdout")) {
  cols <- if (phase == "holdout") c("unadjusted", "adjusted", "frozen_adjusted") else c("unadjusted", "adjusted")
  diag <- results[stage == phase, lapply(.SD, rmse), .SDcols = cols, by = .(cve_ent, scope)]
  setnames(diag, cols, paste(phase, cols, "rms", sep = "_"))
  summary <- merge(summary, diag, by = c("cve_ent", "scope"))
}
setorder(units, cve_ent, cvegeo)
setorder(results, cve_ent, scope, stage, year)
fwrite(units, file.path(out, "withdrawal_support.csv"), na = "NA")
fwrite(results, file.path(out, "withdrawal_results.csv"), na = "NA")
fwrite(summary, file.path(out, "withdrawal_summary.csv"), na = "NA")
fwrite(data.table(path = substring(inputs, nchar(root) + 2L),
  sha256 = vapply(inputs, function(p) digest::digest(file = p, algo = "sha256"), character(1))),
  file.path(out, "withdrawal_inputs.csv"))
