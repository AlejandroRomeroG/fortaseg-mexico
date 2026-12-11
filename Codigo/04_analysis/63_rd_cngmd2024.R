source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("data.table", "arrow", "rdrobust"))

p <- read_model_input("rd_cngmd2024_panel.parquet")
outcomes <- c("budget_log", "budget_pc", "payroll_pc", "personnel", "cup", "training")
money <- outcomes[1:3]
fixed <- unique(p[, .(cvegeo, cve_ent, running_2020, population_fixed, receipt_2020)])
stopifnot(nrow(fixed) == 2457L, !anyDuplicated(fixed$cvegeo))
samples <- list()
for (v in outcomes) {
  years <- if (v %in% money) 2019:2024 else c(2020L, 2022L, 2024L)
  pre <- if (v %in% money) 2019:2020 else 2020L
  early <- if (v %in% money) 2021:2022 else 2022L
  late <- if (v %in% money) 2023:2024 else 2024L
  z <- dcast(p[year %in% years], cvegeo ~ year, value.var = v)
  z <- merge(fixed, z, by = "cvegeo", all.x = TRUE, sort = TRUE)
  z[, complete := rowSums(is.finite(as.matrix(.SD))) == length(years), .SDcols = as.character(years)]
  z[, pre := rowMeans(.SD), .SDcols = as.character(pre)]
  z[, early := rowMeans(.SD), .SDcols = as.character(early)]
  z[, late := rowMeans(.SD), .SDcols = as.character(late)]
  z[, `:=`(delta_early = early - pre, delta_late = late - pre,
           delta_full = (early + late) / 2 - pre,
           delta_pre = if (v %in% money) get("2020") - get("2019") else NA_real_,
           outcome_id = v, calendar = if (v %in% money) "mean2021:2024_minus_mean2019:2020" else "mean2022_2024_minus2020")]
  samples[[v]] <- z[, .(cvegeo, cve_ent, running_2020, population_fixed, receipt_2020,
                        outcome_id, calendar, complete, pre, early, late,
                        delta_full, delta_early, delta_late, delta_pre)]
}
samples <- rbindlist(samples)
write_tabular(samples, "models/rd_cngmd2024_samples")
specs <- data.table(
  spec = c("reference", "h20", "h50", "unclustered", "early", "late"),
  h = c(30000, 20000, 50000, 30000, 30000, 30000),
  b = c(45000, 30000, 75000, 45000, 45000, 45000),
  cluster_state = c(TRUE, TRUE, TRUE, FALSE, TRUE, TRUE),
  outcome_column = c(rep("delta_full", 4), "delta_early", "delta_late"))
fit_rd <- function(z, y, h = 30000, b = 45000, cluster_state = TRUE) {
  stopifnot(all(is.finite(z[[y]])), all(is.finite(z$running_2020)))
  messages <- character()
  fit <- withCallingHandlers(rdrobust::rdrobust(
    y = z[[y]], x = z$running_2020, c = 0, p = 1, q = 2,
    h = h, b = b, kernel = "triangular", masspoints = "adjust", vce = "nn",
    cluster = if (cluster_state) as.integer(factor(z$cve_ent)) else NULL),
    warning = function(w) messages <<- c(messages, conditionMessage(w)))
  data.table(estimate = unname(fit$coef[1, 1]), estimate_bc = unname(fit$coef[2, 1]),
             se_robust = unname(fit$se[3, 1]), ci_low = unname(fit$ci[3, 1]),
             ci_high = unname(fit$ci[3, 2]), p_value = unname(fit$pv[3, 1]),
             n_left = unname(fit$N_h[1]), n_right = unname(fit$N_h[2]), n_complete = nrow(z),
             clusters_h = uniqueN(z$cve_ent[abs(z$running_2020) < h]),
             clusters_b = uniqueN(z$cve_ent[abs(z$running_2020) < b]),
             h = h, b = b, cluster_state = cluster_state,
             warnings = paste(unique(messages), collapse = " | "))
}
estimates <- first <- availability <- pretests <- list()
for (v in outcomes) {
  all <- samples[outcome_id == v]
  z <- all[complete == TRUE]
  for (i in seq_len(nrow(specs))) {
    s <- specs[i]
    f <- fit_rd(z, s$outcome_column, s$h, s$b, s$cluster_state)
    f[, `:=`(outcome_id = v, spec = s$spec, calendar = unique(z$calendar))]
    estimates[[length(estimates) + 1L]] <- f
    fs <- fit_rd(z, "receipt_2020", s$h, s$b, s$cluster_state)
    fs[, `:=`(outcome_id = v, spec = s$spec, treatment = "positive_2020_allocation")]
    first[[length(first) + 1L]] <- fs
  }
  all[, available := as.numeric(complete)]
  a <- fit_rd(all, "available")
  a[, outcome_id := v]
  availability[[v]] <- a
  if (v %in% money) {
    a <- fit_rd(z, "delta_pre")
    a[, `:=`(outcome_id = v, calendar = "2020_minus2019_same_complete_sample")]
    pretests[[v]] <- a
  }
}
estimates <- rbindlist(estimates)
stopifnot(nrow(estimates) == 36L, all(is.finite(estimates$p_value)))
estimates[, p_holm_six := p.adjust(p_value, method = "holm"), by = spec]
estimates[, p_holm_all36 := p.adjust(p_value, method = "holm")]
estimates[, primary_specification := spec == "reference"]
write_tabular(estimates, "models/rd_cngmd2024_estimates")
write_tabular(rbindlist(first), "models/rd_cngmd2024_first_stages")
write_tabular(rbindlist(availability), "models/rd_cngmd2024_availability")
write_tabular(rbindlist(pretests), "models/rd_cngmd2024_preperiod")
write_tabular(samples[, .(universe = .N, complete = sum(complete),
                         in_h = sum(abs(running_2020) < 30000),
                         complete_h = sum(complete & abs(running_2020) < 30000)),
                     by = .(outcome_id, side = fifelse(running_2020 >= 0, "above", "below"))],
              "models/rd_cngmd2024_support")
capture.output(sessionInfo(), file = file.path(processed_dir, "models/rd_cngmd2024_sessionInfo.txt"))
print(estimates[spec == "reference", .(outcome_id, estimate_bc, ci_low, ci_high,
                                        p_value, p_holm_six, n_left, n_right)])
