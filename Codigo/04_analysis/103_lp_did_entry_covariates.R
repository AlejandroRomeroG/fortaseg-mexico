# Primera asignación sostenida de FORTASEG, con regresión de los cambios en controles.
source("Codigo/utils/00_helpers.R", encoding = "UTF-8")
source("Codigo/utils/lp_did_overlap.R", encoding = "UTF-8")
load_required_packages(c("data.table", "digest"))
setDTthreads(1L)

out <- file.path(root, "output", "lp_did_covariates_2026_11_30")
lp <- file.path(root, "output", "lp_did_2026_11_30")
sdid <- file.path(root, "output", "high_coverage_sdid_2026_11_27")
read_tab <- function(path) {
  ids <- intersect(names(fread(path, nrows = 0)), c("cvegeo", "cve_ent"))
  fread(path, colClasses = list(character = ids), na.strings = c("NA", ""))
}
vars <- c("log_population", "illiteracy_pct_2010")
source_paths <- c(file.path(out, "baseline_covariates.csv"), file.path(lp, "entry_members.csv"),
  file.path(lp, "entry_cells.csv"), file.path(lp, "entry_pre2014.csv"), file.path(sdid, "panel.csv"),
  file.path(lp, "entry_summary.csv"))
covars <- read_tab(source_paths[1])[, c("cvegeo", vars, "security_pc_2013"), with = FALSE]
roster <- read_tab(source_paths[2])
original_cells <- read_tab(source_paths[3])
earlier <- rbindlist(list(
  covars[, .(cvegeo, year = 2013L, security_pc = security_pc_2013)],
  read_tab(source_paths[4])[, .(cvegeo, year, security_pc)],
  read_tab(source_paths[5])[year %between% c(2015L, 2017L), .(cvegeo, year, security_pc)]))
original <- read_tab(source_paths[6])[scope == "all_cohorts",
                                     .(horizon, original_n_treated = n_treated, original_raw = estimate)]
key_cell <- c("cve_ent", "cohort", "horizon")
stopifnot(!anyDuplicated(covars$cvegeo), !anyDuplicated(roster, by = c("cvegeo", "cohort", "horizon")),
          !anyDuplicated(original_cells, by = key_cell), !anyDuplicated(earlier, by = c("cvegeo", "year")),
          setequal(roster$cvegeo, intersect(roster$cvegeo, covars$cvegeo)))
m <- merge(roster, covars[, c("cvegeo", vars), with = FALSE], by = "cvegeo", all.x = TRUE)
m[, pre3_year := cohort - 3L]
m[earlier, on = .(cvegeo, pre3_year = year), outcome_pre3 := i.security_pc]
m[, `:=`(treated = role == "treated", pre2 = outcome_pre - outcome_pre3)]
m[, complete := is.finite(change) & is.finite(prechange) & is.finite(pre2) &
                is.finite(log_population) & is.finite(illiteracy_pct_2010)]

# Verificación de solapamiento conjunto dentro de la celda en la escala del modelo.
# Un punto puede pasar los dos rangos marginales y quedar fuera de la envolvente.
m[, c("in_hull", "in_ranges") := {
  control <- !treated & complete
  target <- treated & complete
  hull <- ranges <- rep(NA, .N)
  if (any(control) && any(target)) {
    x <- as.matrix(.SD)
    hull[target] <- lp_in_hull(x[control, , drop = FALSE], x[target, , drop = FALSE])
    support_low <- apply(x[control, , drop = FALSE], 2L, min)
    support_high <- apply(x[control, , drop = FALSE], 2L, max)
    ranges[target] <- apply(x[target, , drop = FALSE], 1L, function(z)
      all(z >= support_low - 1e-9 & z <= support_high + 1e-9))
  }
  list(hull, ranges)
}, by = key_cell, .SDcols = vars]
m[, all_cell := any(treated & complete) && any(!treated & complete), by = key_cell]
m[, hull_cell := any(in_hull %in% TRUE), by = key_cell]
m[, `:=`(all_complete = all_cell & complete,
         inside_hull = hull_cell & complete & (!treated | in_hull %in% TRUE))]
stopifnot(!any(m$inside_hull & !m$all_complete), !any(m$in_hull %in% TRUE & !m$in_ranges))

# Una fila de control recibe peso uno en el ajuste por horizonte. Un mismo municipio
# puede servir en más de una cohorte. Cada intercepto representa una celda estado–cohorte.
# La descomposición dentro de celdas equivale a MCO con efectos fijos de celda.
responses <- c("change", "prechange", "pre2")
fit_cells <- function(units) {
  if (!nrow(units)) return(NULL)
  controls <- copy(units[treated == FALSE])
  stopifnot(controls[, .N, by = key_cell][, .N] == uniqueN(units[, ..key_cell]))
  center <- c(vars, responses)
  centered <- controls[, lapply(.SD, function(z) z - mean(z)), by = key_cell, .SDcols = center]
  design <- as.matrix(centered[, ..vars])
  fit <- lm.fit(design, as.matrix(centered[, ..responses]))
  slopes <- fit$coefficients
  estimable <- fit$rank == length(vars)
  if (!estimable) slopes[,] <- NA_real_

  means <- controls[, lapply(.SD, mean), by = key_cell, .SDcols = center]
  setnames(means, center, paste0("control_", center))
  targets <- merge(units[treated == TRUE], means, by = key_cell)
  deltas <- as.matrix(targets[, ..vars]) - as.matrix(targets[, paste0("control_", vars), with = FALSE])
  predicted <- as.matrix(targets[, paste0("control_", responses), with = FALSE]) + deltas %*% slopes
  targets[, c("fitted_post", "fitted_pre1", "fitted_pre2") := as.data.table(predicted)]
  targets[, `:=`(raw = change - control_change, adjusted = change - fitted_post,
    raw_pre1 = prechange - control_prechange, adjusted_pre1 = prechange - fitted_pre1,
    raw_pre2 = pre2 - control_pre2, adjusted_pre2 = pre2 - fitted_pre2,
    negative_counterfactual = outcome_base + fitted_post < 0)]
  coefs <- as.data.table(as.table(slopes))
  setnames(coefs, c("covariate", "response", "slope"))
  coefs[, `:=`(rank = fit$rank, controls_residual_df = nrow(controls) - nrow(means) - fit$rank)]
  list(targets = targets, coefs = coefs)
}
stats <- c("raw", "adjusted", "raw_pre1", "adjusted_pre1", "raw_pre2", "adjusted_pre2")
units_used <- list()
cells <- list()
slopes <- list()
omissions <- list()
index <- 0L
for (h in 0:4) {
  for (scenario_name in c("all_complete", "inside_hull")) {
    index <- index + 1L
    z <- m[horizon == h & get(scenario_name) == TRUE]
    fit <- fit_cells(z)
    if (is.null(fit)) next
    targets <- fit$targets
    targets[, scenario := scenario_name]
    units_used[[index]] <- targets[, c("cve_ent", "cohort", "horizon", "scenario", "cvegeo", "in_hull",
      "in_ranges", "fitted_post", "fitted_pre1", "fitted_pre2", "negative_counterfactual", stats), with = FALSE]
    control_counts <- z[treated == FALSE, .(n_controls = .N), by = key_cell]
    cs <- targets[, c(list(n_treated = .N, n_hull = sum(in_hull), n_ranges = sum(in_ranges),
      n_negative_counterfactual = sum(negative_counterfactual)), lapply(.SD, mean)),
      by = c(key_cell, "scenario"), .SDcols = stats]
    cells[[index]] <- merge(cs, control_counts, by = key_cell)
    slopes[[index]] <- fit$coefs[, `:=`(horizon = h, scenario = scenario_name)]
    states <- unique(z$cve_ent)
    omissions[[index]] <- rbindlist(lapply(states, function(omitted) {
      refit <- fit_cells(z[cve_ent != omitted])
      value <- if (is.null(refit)) rep(NA_real_, length(stats)) else colMeans(refit$targets[, ..stats])
      cbind(data.table(horizon = h, scenario = scenario_name, omitted_state = omitted),
            as.data.table(as.list(setNames(value, stats))))
    }))
  }
}
targets <- rbindlist(units_used)
cell_fit <- rbindlist(cells)
coefficients <- rbindlist(slopes)
omit <- rbindlist(omissions)
summaries <- cell_fit[, c(list(n_treated = sum(n_treated), n_control_uses = sum(n_controls),
   n_cells = .N, n_states = uniqueN(cve_ent), n_treated_in_hull = sum(n_hull),
   n_treated_in_ranges = sum(n_ranges), n_treated_with_single_control = sum(n_treated[n_controls == 1L]),
   n_negative_counterfactual = sum(n_negative_counterfactual),
   rms_pre1_raw = sqrt(weighted.mean(raw_pre1^2, n_treated)),
   rms_pre1_adjusted = sqrt(weighted.mean(adjusted_pre1^2, n_treated)),
   rms_pre2_raw = sqrt(weighted.mean(raw_pre2^2, n_treated)),
   rms_pre2_adjusted = sqrt(weighted.mean(adjusted_pre2^2, n_treated))),
   lapply(.SD, weighted.mean, w = n_treated)), by = .(horizon, scenario), .SDcols = stats]
unique_controls <- melt(m[treated == FALSE, .(cvegeo, horizon, all_complete, inside_hull)],
  id.vars = c("cvegeo", "horizon"), variable.name = "scenario", value.name = "used")[
  used == TRUE, .(n_unique_controls = uniqueN(cvegeo)), by = .(horizon, scenario)]
scenarios <- c("all_complete", "inside_hull")
summary <- merge(CJ(horizon = 0:4, scenario = scenarios), summaries, by = c("horizon", "scenario"), all.x = TRUE)
summary <- merge(summary, unique_controls, by = c("horizon", "scenario"), all.x = TRUE)
summary <- merge(summary, original, by = "horizon")
count_cols <- grep("^n_", names(summary), value = TRUE)
no_cells <- which(is.na(summary$n_cells))
for (v in count_cols) set(summary, no_cells, v, 0L)

# Todas las celdas originales, incluidas las que carecen de unidades aptas para el ajuste.
cell_grid <- original_cells[, .(cve_ent, state_name, cohort, horizon,
   original_n_treated = n_treated, original_n_controls = n_control, original_support = support)]
cell_grid <- rbindlist(lapply(scenarios, function(sc) copy(cell_grid)[, scenario := sc]))
cell_output <- merge(cell_grid, cell_fit, by = c(key_cell, "scenario"), all.x = TRUE)
cell_output[, fit_available := is.finite(adjusted)]
stopifnot(nrow(summary) == 10L, nrow(cell_output) == 240L, all(is.finite(summary[scenario == "all_complete", raw])),
          all(summary$original_n_treated >= summary$n_treated), !anyNA(targets$in_hull),
          all(summary[scenario == "inside_hull", n_treated == n_treated_in_hull]))
member_output <- m[, .(cve_ent, cohort, horizon, cvegeo, role, observed, observed_pre, complete,
  all_complete, inside_hull, in_ranges, in_hull, log_population, illiteracy_pct_2010, change, prechange, pre2)]
files <- list(summary = summary, cells = cell_output, coefficients = coefficients, predictions = targets,
  members = member_output, omit_state = omit, inputs = data.table(path = substring(source_paths, nchar(root) + 2L),
  sha256 = vapply(source_paths, function(path) digest::digest(file = path, algo = "sha256"), character(1))))
for (name in names(files)) fwrite(files[[name]], file.path(out, paste0("entry_", name, ".csv")), na = "NA")
print(summary[, .(horizon, scenario, n_treated, n_unique_controls, n_treated_in_hull, raw, adjusted,
                  raw_pre1, adjusted_pre1, raw_pre2, adjusted_pre2)])
