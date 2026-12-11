source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("data.table", "arrow", "rdrobust"))

# Diagnostic added after the first CNGMD fit, prompted by source-quality flags.
# Delete every complete municipality inside b in turn, not just a selected case.
# These are influence diagnostics, not a new menu of preferred estimates.
samples <- as.data.table(arrow::read_parquet(file.path(processed_dir, "models/rd_cngmd2024_samples.parquet")))
reference <- as.data.table(arrow::read_parquet(file.path(processed_dir, "models/rd_cngmd2024_estimates.parquet")))[spec == "reference"]
out <- list()
for (v in c("budget_log", "budget_pc", "payroll_pc")) {
  z <- samples[outcome_id == v & complete == TRUE]
  ids <- z[abs(running_2020) < 45000, cvegeo]
  ref <- reference[outcome_id == v]
  for (id in ids) {
    d <- z[cvegeo != id]
    fit <- rdrobust::rdrobust(y = d$delta_full, x = d$running_2020,
      h = 30000, b = 45000, p = 1, q = 2, kernel = "triangular", vce = "nn",
      masspoints = "adjust", cluster = as.integer(factor(d$cve_ent)))
    out[[length(out) + 1L]] <- data.table(
      outcome_id = v, excluded_cvegeo = id, excluded_running = z[cvegeo == id, running_2020],
      reference_estimate_bc = ref$estimate_bc,
      estimate = unname(fit$coef[1, 1]), estimate_bc = unname(fit$coef[2, 1]),
      ci_low = unname(fit$ci[3, 1]), ci_high = unname(fit$ci[3, 2]),
      se_robust = unname(fit$se[3, 1]), p_value = unname(fit$pv[3, 1]),
      n_left = unname(fit$N_h[1]), n_right = unname(fit$N_h[2]))
  }
}
out <- rbindlist(out)
out[, change_in_estimate := estimate_bc - reference_estimate_bc]
out[, omitted_from_h := abs(excluded_running) < 30000]
write_tabular(out, "diagnostics/rd_cngmd2024_budget_leave_one_out")
summary <- out[, .(omissions = .N, min_estimate = min(estimate_bc),
                   max_estimate = max(estimate_bc), min_p = min(p_value),
                   max_abs_change = max(abs(change_in_estimate)),
                   max_influence_cvegeo = excluded_cvegeo[which.max(abs(change_in_estimate))]),
               by = outcome_id]
write_tabular(summary, "diagnostics/rd_cngmd2024_budget_influence_summary")
print(summary)
print(out[excluded_cvegeo == "25009"])
