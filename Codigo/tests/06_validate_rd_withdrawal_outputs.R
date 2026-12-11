source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("data.table", "arrow", "rdrobust"))

# Independent validation: never source estimator 56 or regenerate saved models.
# Raw numerator reconciliation, matrix-based period means, weighted least squares
# and direct rdrobust calls provide separate oracles for the new design.
read_pq <- function(path) data.table::as.data.table(arrow::read_parquet(file.path(root, path)))
same_num <- function(a, b, tolerance = 1e-8) {
  if (length(a) != length(b)) return(FALSE)
  if (!identical(is.na(a), is.na(b))) return(FALSE)
  good <- !is.na(a) & !is.na(b)
  if (!identical(is.finite(a[good]), is.finite(b[good]))) return(FALSE)
  all(abs(a[good] - b[good]) <= tolerance * pmax(1, abs(a[good]), abs(b[good])))
}
checks <- data.table::data.table(check = character(), passed = logical(), detail = character())
record <- function(id, condition, detail) {
  checks <<- data.table::rbindlist(list(checks, data.table::data.table(
    check = id, passed = isTRUE(condition), detail = as.character(detail))))
}
key_string <- function(dt, columns) do.call(paste, c(dt[, ..columns], sep = "|"))
canon <- function(dt, columns) {
  out <- data.table::copy(dt)
  data.table::setorderv(out, columns)
  out
}

p <- read_pq("Datos/model_inputs/rd_withdrawal_2021_panel.parquet")
s <- read_pq("Datos/model_inputs/rd_withdrawal_2021_contrasts.parquet")
e <- read_pq("Datos/processed/models/rd_withdrawal_estimates.parquet")
f <- read_pq("Datos/processed/models/rd_withdrawal_first_stages.parquet")
d <- read_pq("Datos/processed/models/rd_withdrawal_decomposition.parquet")
u <- read_pq("Datos/processed/models/rd_withdrawal_support.parquet")
missing <- read_pq("Datos/processed/models/rd_withdrawal_missingness.parquet")
rule <- read_model_input("fortaseg_population_rd_rule_year_panel.parquet")
source_panel <- read_model_input("fiscal_adjustment_panel.parquet")
monthly <- read_pq("Datos/processed/sesnsp_crime/sesnsp_selected_outcomes_municipality_month.parquet")
manifest <- read_pq("Datos/processed/diagnostics/rd_withdrawal_source_manifest.parquet")
for (z in list(rule, source_panel, monthly)) z[, cvegeo := sprintf("%05d", as.integer(cvegeo))]
ids <- c("security_log", "security_pc", "inegi_homicide", "sesnsp_homicide", "total_crime", "narcomenudeo")

needed_panel <- c("cvegeo", "year", "population_fixed", "running_2019", "running_2020",
                  "receipt_2020", "allocation_2020", "dose_2020_100mxn_pc", ids,
                  "sesnsp_valid_year", "blackout_months", "observed_months")
record("input_schema_calendar_and_unique_keys",
       all(needed_panel %in% names(p)) && nrow(p) == 2457L * 8L &&
         !anyDuplicated(p[, .(cvegeo, year)]) && setequal(p$year, 2017:2024) &&
         all(p[, .N, by = cvegeo]$N == 8L) && all(grepl("^[0-9]{5}$", p$cvegeo)),
       paste("rows", nrow(p), "municipalities", data.table::uniqueN(p$cvegeo)))
record("contrast_schema_and_unique_keys",
       nrow(s) == 2457L * 45L && !anyDuplicated(s[, .(cvegeo, outcome_id, contrast_id, data_variant)]) &&
         setequal(s$outcome_id, ids) && !anyNA(s$complete),
       paste("rows", nrow(s), "outcome/contrast/variant groups", nrow(unique(s[, .(outcome_id, contrast_id, data_variant)]))))

r20 <- rule[rule_year == 2020L, .(cvegeo, expected_population = population,
                                 expected_receipt = received_fortaseg, expected_amount = amount_nominal,
                                 expected_score_2020 = running_population)]
r19 <- rule[rule_year == 2019L, .(cvegeo, expected_score_2019 = running_population)]
a <- merge(unique(p[, .(cvegeo, population_fixed, receipt_2020, allocation_2020,
                        dose_2020_100mxn_pc, running_2019, running_2020)]), r20, by = "cvegeo", all = TRUE)
a <- merge(a, r19, by = "cvegeo", all = TRUE)
record("assignment_and_denominator_match_historical_sources",
       nrow(a) == 2457L && !anyDuplicated(a$cvegeo) &&
         same_num(a$population_fixed, a$expected_population) && all(a$population_fixed > 0) &&
         same_num(a$receipt_2020, a$expected_receipt) && same_num(a$allocation_2020, a$expected_amount) &&
         same_num(a$running_2020, a$expected_score_2020) && same_num(a$running_2019, a$expected_score_2019) &&
         same_num(a$running_2020, a$population_fixed - 100000) &&
         same_num(a$dose_2020_100mxn_pc, a$expected_amount / a$expected_population / 100),
       "Both score choices use the same 2020 receipt, allocation and fixed denominator.")
const_cols <- c("population_fixed", "running_2019", "running_2020", "receipt_2020", "allocation_2020", "dose_2020_100mxn_pc")
constant_by_id <- p[, lapply(.SD, data.table::uniqueN), by = cvegeo, .SDcols = const_cols]
record("assignment_is_constant_across_all_eight_years", all(as.matrix(constant_by_id[, ..const_cols]) == 1L),
       "No annual denominator or treatment drift.")
contrast_assignment <- unique(s[, .(cvegeo, population_fixed, receipt_2020, dose_2020_100mxn_pc, running_2019, running_2020)])
ca <- merge(contrast_assignment, a[, .(cvegeo, population_fixed, receipt_2020, dose_2020_100mxn_pc, running_2019, running_2020)],
            by = "cvegeo", suffixes = c("_contrast", "_source"), all = TRUE)
record("contrasts_keep_2020_treatment_for_both_scores",
       nrow(ca) == 2457L && all(vapply(setdiff(names(contrast_assignment), "cvegeo"), function(v)
         same_num(ca[[paste0(v, "_contrast")]], ca[[paste0(v, "_source")]]), logical(1))),
       "No accidental substitution of 2019 treatment in corroboration.")
record("reception_is_fuzzy_not_sharp",
       a[running_2020 < 0 & receipt_2020 == 1, .N] == 48L &&
         a[running_2020 >= 0 & receipt_2020 == 0, .N] == 0L &&
         a[abs(running_2020) < 30000 & running_2020 < 0 & receipt_2020 == 1, .N] > 0L &&
         !any(grepl("sharp", e$estimand, ignore.case = TRUE)),
       paste("Recipients below score2020 cutoff:", a[running_2020 < 0 & receipt_2020 == 1, .N]))

raw <- source_panel[year %in% 2017:2024, .(cvegeo, year,
  raw_security = security_public_broad_expenditure_real_2020,
  raw_inegi = homicide_occurrence_deaths,
  raw_sesnsp_homicide = sesnsp_homicide_doloso,
  raw_total = sesnsp_total_reported_crimes, raw_narco = sesnsp_narcomenudeo)]
r <- merge(p, raw, by = c("cvegeo", "year"), all.x = TRUE)
record("fixed_population_rates_and_annual_log_use_original_numerators",
       same_num(r$security_pc, r$raw_security / r$population_fixed) &&
         same_num(r$security_log, log1p(r$raw_security / r$population_fixed)) &&
         same_num(r$inegi_homicide, r$raw_inegi / r$population_fixed * 1e5),
       "Real-2020 fiscal numerator, INEGI counts, fixed reference residents; log before averaging.")

m <- monthly[year %in% 2017:2024, .(
  expected_months = .N,
  unique_months = data.table::uniqueN(month),
  expected_blackouts = sum(reporting_blackout %in% TRUE),
  expected_valid = .N == 12L && setequal(month, 1:12) && all(!is.na(reporting_blackout)) &&
    !any(reporting_blackout) && all(is.finite(total_reported_crimes)) &&
    all(is.finite(homicide_doloso)) && all(is.finite(narcomenudeo)),
  sum_homicide = if (.N == 12L && all(is.finite(homicide_doloso))) sum(homicide_doloso) else NA_real_,
  sum_total = if (.N == 12L && all(is.finite(total_reported_crimes))) sum(total_reported_crimes) else NA_real_,
  sum_narco = if (.N == 12L && all(is.finite(narcomenudeo))) sum(narcomenudeo) else NA_real_
), by = .(cvegeo, year)]
r <- merge(r, m, by = c("cvegeo", "year"), all.x = TRUE)
record("monthly_calendar_and_blackout_masks_reconcile",
       !anyDuplicated(monthly[, .(cvegeo, year, month)]) &&
         identical(r$sesnsp_valid_year, r$expected_valid %in% TRUE) &&
         same_num(r$observed_months, r$expected_months) && same_num(r$blackout_months, r$expected_blackouts) &&
         all(r$sesnsp_valid_year == FALSE | r$unique_months == 12L),
       "A year with any blackout or missing month is invalid; true homicide zero is retained when other crime is reported.")
source_pairs <- list(c("raw_sesnsp_homicide", "sum_homicide"), c("raw_total", "sum_total"), c("raw_narco", "sum_narco"))
reconcile_ok <- all(vapply(source_pairs, function(pair) {
  good <- is.finite(r[[pair[1]]]) & is.finite(r[[pair[2]]])
  sum(good) > 0L && same_num(r[[pair[1]]][good], r[[pair[2]]][good])
}, logical(1)))
record("monthly_counts_reconcile_with_existing_annual_source", reconcile_ok,
       "All shared finite municipality-years reconcile for homicide, total and retail-drug counts.")
rate_pairs <- list(sesnsp_homicide = "sum_homicide", total_crime = "sum_total", narcomenudeo = "sum_narco")
rate_ok <- all(vapply(names(rate_pairs), function(v) {
  expected <- r[[rate_pairs[[v]]]] / r$population_fixed * 1e5
  raw_ok <- same_num(r[[paste0(v, "_raw")]], expected)
  expected[!r$sesnsp_valid_year] <- NA_real_
  raw_ok && same_num(r[[v]], expected)
}, logical(1)))
record("audited_and_reporting_zero_sensitivity_rates_match_sources", rate_ok,
       "Only reporting coverage distinguishes audited from retain_reporting_zeros.")

# Matrix oracle is separate from script56's grouped means implementation.
pre_years <- list(withdrawal_short = 2019:2020, withdrawal_long = 2019:2020,
                 withdrawal_short_common_long_sample = 2019:2020,
                 pre_active_change = 2017:2018, pre_covid_change = 2019L)
post_years <- list(withdrawal_short = 2021:2022, withdrawal_long = 2021:2024,
                  withdrawal_short_common_long_sample = 2021:2022,
                  pre_active_change = 2019:2020, pre_covid_change = 2020L)
required_years <- list(withdrawal_short = 2019:2022, withdrawal_long = 2019:2024,
                      withdrawal_short_common_long_sample = 2019:2024,
                      pre_active_change = 2017:2020, pre_covid_change = 2019:2020)
keys <- unique(s[, .(outcome_id, contrast_id, data_variant)])
mean_errors <- character()
for (i in seq_len(nrow(keys))) {
  k <- keys[i]
  value_col <- if (k$data_variant == "audited") k$outcome_id else paste0(k$outcome_id, "_raw")
  wide <- data.table::dcast(p, cvegeo ~ year, value.var = value_col)
  z <- s[outcome_id == k$outcome_id & contrast_id == k$contrast_id & data_variant == k$data_variant]
  wide <- wide[match(z$cvegeo, wide$cvegeo)]
  req <- as.character(required_years[[k$contrast_id]])
  values <- as.matrix(wide[, ..req])
  expected_complete <- rowSums(is.finite(values)) == length(req)
  pre <- rowMeans(as.matrix(wide[, as.character(pre_years[[k$contrast_id]]), with = FALSE]))
  post <- rowMeans(as.matrix(wide[, as.character(post_years[[k$contrast_id]]), with = FALSE]))
  pre[!expected_complete] <- NA_real_
  post[!expected_complete] <- NA_real_
  ok <- identical(z$complete, expected_complete) &&
    all(z$n_required == length(req)) && same_num(z$n_observed, rowSums(is.finite(values))) &&
    same_num(z$pre_value, pre) && same_num(z$post_value, post) && same_num(z$outcome_value, post - pre)
  if (!ok) mean_errors <- c(mean_errors, paste(unlist(k), collapse = "/"))
}
record("all_contrasts_complete_sample_and_mean_identities", length(mean_errors) == 0L,
       if (length(mean_errors)) paste(mean_errors, collapse = "; ") else "45 independent matrix reconstructions; annual log means included.")
long_keys <- s[contrast_id == "withdrawal_long", .(cvegeo, outcome_id, data_variant, complete)]
short_common <- s[contrast_id == "withdrawal_short_common_long_sample", .(cvegeo, outcome_id, data_variant, complete)]
common <- merge(long_keys, short_common, by = c("cvegeo", "outcome_id", "data_variant"))
record("short_and_long_common_sample_is_identical", all(common$complete.x == common$complete.y),
       "The common-sample sensitivity isolates horizon changes from attrition.")

est_keys <- c("outcome_id", "contrast_id", "data_variant", "score_year", "spec_id", "estimand")
record("estimate_grid_is_unique_complete_and_labeled",
       nrow(e) == 189L && !anyDuplicated(e[, ..est_keys]) && nrow(f) == 84L &&
         nrow(e[primary_specification == TRUE]) == 6L &&
         setequal(e[primary_specification == TRUE, outcome_id], ids) &&
         all(e[estimand != "reduced_form", causal_status] == "descriptive_Wald_not_validated_LATE") &&
         all(e[estimand == "reduced_form", causal_status] == "exploratory_difference_in_population_discontinuities"),
       paste("estimates", nrow(e), "first stages", nrow(f), "primary", nrow(e[primary_specification == TRUE])))
record("successful_and_failed_estimates_are_not_maquillaged",
       all(e$status %in% c("ok", "error")) &&
         e[status == "ok", all(is.finite(estimate) & is.finite(estimate_bc) & is.finite(se_robust) &
                               se_robust > 0 & p_value >= 0 & p_value <= 1 &
                               ci_low <= estimate_bc & estimate_bc <= ci_high)] &&
         e[status == "error", all(!is.na(error_message) & nzchar(error_message) & is.na(estimate) & is.na(p_value))] &&
         all(c("warnings", "error_message") %in% names(e)),
       paste("Statuses:", paste(names(table(e$status)), as.integer(table(e$status)), collapse = "; ")))

get_sample <- function(row) {
  out <- s[outcome_id == row$outcome_id & contrast_id == row$contrast_id & data_variant == row$data_variant & complete == TRUE]
  running <- out[[paste0("running_", row$score_year)]]
  out[is.finite(running) & abs(running) >= row$donut]
}
weighted_jump <- function(y, x, h_left, h_right) {
  h <- ifelse(x < 0, h_left, h_right)
  use <- is.finite(y) & is.finite(x) & abs(x) < h
  xx <- x[use] / max(h_left, h_right)
  side <- as.numeric(xx >= 0)
  X <- cbind(intercept = 1, above = side, running = xx, interaction = side * xx)
  as.numeric(stats::lm.wfit(X, y[use], w = 1 - abs(x[use]) / h[use])$coefficients[2])
}
support_bad <- character()
conventional_bad <- character()
for (i in seq_len(nrow(e[status == "ok"]))) {
  row <- e[status == "ok"][i]
  z <- get_sample(row)
  x <- z[[paste0("running_", row$score_year)]]
  h <- ifelse(x < 0, row$h_left, row$h_right)
  b <- ifelse(x < 0, row$b_left, row$b_right)
  sid <- paste(unlist(row[, ..est_keys]), collapse = "/")
  ok <- nrow(z) == row$observations &&
    sum(x < 0 & abs(x) < h) == row$n_left && sum(x >= 0 & abs(x) < h) == row$n_right &&
    data.table::uniqueN(z$cve_ent[abs(x) < h]) == row$clusters_h &&
    data.table::uniqueN(z$cve_ent[abs(x) < b]) == row$clusters_b
  if (!ok) support_bad <- c(support_bad, sid)
  numerator <- weighted_jump(z$outcome_value, x, row$h_left, row$h_right)
  expected <- if (row$estimand == "reduced_form") numerator else
    numerator / weighted_jump(z[[row$estimand]], x, row$h_left, row$h_right)
  if (!same_num(row$estimate, expected, tolerance = 1e-7)) conventional_bad <- c(conventional_bad, sid)
}
record("all_estimate_samples_bandwidth_support_and_effective_clusters_match", length(support_bad) == 0L,
       if (length(support_bad)) paste(support_bad, collapse = "; ") else "189 sample/support reconstructions, including selected MSE bandwidths and donuts.")
record("all_conventional_estimates_match_independent_weighted_ols_or_wald", length(conventional_bad) == 0L,
       if (length(conventional_bad)) paste(conventional_bad, collapse = "; ") else "RF and fuzzy use the same outcome sample; Wald oracle evaluates its first stage at the fuzzy model's actual h.")

# Direct independent rdrobust oracle for every primary outcome and state sensitivity.
oracle_rows <- e[score_year == 2020L & contrast_id == "withdrawal_short" & data_variant == "audited" &
                   estimand == "reduced_form" & spec_id %in% c("h30000", "h30000_state_cluster")]
oracle_bad <- character()
for (i in seq_len(nrow(oracle_rows))) {
  row <- oracle_rows[i]
  z <- get_sample(row)
  args <- list(y = z$outcome_value, x = z$running_2020, c = 0, p = 1, q = 2,
               h = 30000, b = 45000, kernel = "triangular", vce = "nn", masspoints = "adjust")
  if (row$cluster_state) args$cluster <- as.integer(factor(z$cve_ent))
  fit <- do.call(rdrobust::rdrobust, args)
  got <- c(row$estimate, row$estimate_bc, row$se_robust, row$p_value, row$ci_low, row$ci_high)
  want <- c(fit$coef[1, 1], fit$coef[2, 1], fit$se[3, 1], fit$pv[3, 1], fit$ci[3, 1], fit$ci[3, 2])
  if (!same_num(got, want, tolerance = 1e-9)) oracle_bad <- c(oracle_bad, paste(row$outcome_id, row$spec_id))
}
record("primary_six_and_cluster_six_match_direct_rdrobust_RBC_oracle", length(oracle_bad) == 0L && nrow(oracle_rows) == 12L,
       if (length(oracle_bad)) paste(oracle_bad, collapse = "; ") else "12 direct oracle calls; conventional, bias-corrected, robust SE, p and CI all agree.")

fixed_fuzzy <- e[estimand != "reduced_form" & spec_id != "mserd"]
fixed_fs <- merge(fixed_fuzzy, f, by.x = c("outcome_id", "contrast_id", "data_variant", "score_year", "spec_id", "estimand"),
                  by.y = c("outcome_id", "contrast_id", "data_variant", "score_year", "spec_id", "treatment"),
                  suffixes = c("_fuzzy", "_fs"), all.x = TRUE)
rf <- e[estimand == "reduced_form", .(outcome_id, contrast_id, data_variant, score_year, spec_id, rf = estimate)]
fixed_fs <- merge(fixed_fs, rf, by = c("outcome_id", "contrast_id", "data_variant", "score_year", "spec_id"), all.x = TRUE)
record("saved_fixed_bandwidth_first_stages_match_fuzzy_ratio_and_sample",
       nrow(fixed_fs) == nrow(fixed_fuzzy) &&
         same_num(fixed_fs$h_left_fuzzy, fixed_fs$h_left_fs) && same_num(fixed_fs$b_left_fuzzy, fixed_fs$b_left_fs) &&
         same_num(fixed_fs$observations_fuzzy, fixed_fs$observations_fs) &&
         same_num(fixed_fs$n_left_fuzzy, fixed_fs$n_left_fs) && same_num(fixed_fs$n_right_fuzzy, fixed_fs$n_right_fs) &&
         same_num(fixed_fs$estimate_fuzzy, fixed_fs$rf / fixed_fs$estimate_fs, tolerance = 1e-7),
       paste("Fixed-bandwidth ratios checked:", nrow(fixed_fs), "; MSE models have separately selected bandwidths and use the direct OLS oracle above."))


# MSE first stages must use the corresponding fuzzy model's actual bandwidth,
# not the first-stage outcome's independently selected MSE bandwidth.
all_fuzzy <- e[estimand != "reduced_form"]
matched <- merge(all_fuzzy, f, by.x = c("outcome_id", "contrast_id", "data_variant", "score_year", "spec_id", "estimand"),
                 by.y = c("outcome_id", "contrast_id", "data_variant", "score_year", "spec_id", "treatment"),
                 suffixes = c("_fuzzy", "_fs"), all.x = TRUE)
matched_ok <- nrow(matched) == nrow(all_fuzzy) &&
  all(matched$bandwidth_matched_to == "corresponding_fuzzy_fit") &&
  all(vapply(c("h_left", "h_right", "b_left", "b_right", "observations", "n_left", "n_right", "clusters_h", "clusters_b"),
             function(v) same_num(matched[[paste0(v, "_fuzzy")]], matched[[paste0(v, "_fs")]]), logical(1)))
mse_bad <- character()
for (i in seq_len(nrow(e[estimand != "reduced_form" & spec_id == "mserd"]))) {
  row <- e[estimand != "reduced_form" & spec_id == "mserd"][i]
  z <- get_sample(row)
  x <- z[[paste0("running_", row$score_year)]]
  fs_row <- f[outcome_id == row$outcome_id & contrast_id == row$contrast_id &
                data_variant == row$data_variant & score_year == row$score_year &
                spec_id == row$spec_id & treatment == row$estimand]
  fs_expected <- weighted_jump(z[[row$estimand]], x, row$h_left, row$h_right)
  rf_expected <- weighted_jump(z$outcome_value, x, row$h_left, row$h_right)
  if (nrow(fs_row) != 1L || !same_num(fs_row$estimate, fs_expected, tolerance = 1e-7) ||
      !same_num(row$estimate, rf_expected / fs_row$estimate, tolerance = 1e-7)) {
    mse_bad <- c(mse_bad, paste(row$outcome_id, row$estimand))
  }
}
record("saved_MSE_and_fixed_first_stages_match_their_fuzzy_bandwidths",
       matched_ok && length(mse_bad) == 0L,
       if (length(mse_bad)) paste(mse_bad, collapse = "; ") else
         paste(nrow(matched), "saved first stages have matching h/b, sample and clusters; all 12 MSE ratios reconcile."))

expected_support <- s[, .(
  universe = .N, complete = sum(complete),
  complete_below_h30 = sum(complete & running_2020 < 0 & abs(running_2020) < 30000),
  complete_above_h30 = sum(complete & running_2020 >= 0 & abs(running_2020) < 30000),
  recipients_below_h30 = sum(complete & receipt_2020 == 1 & running_2020 < 0 & abs(running_2020) < 30000),
  nonrecipients_above_h30 = sum(complete & receipt_2020 == 0 & running_2020 >= 0 & abs(running_2020) < 30000)
), by = .(outcome_id, contrast_id, data_variant)]
support_keys <- c("outcome_id", "contrast_id", "data_variant")
support_cols <- setdiff(names(expected_support), support_keys)
us <- merge(u, expected_support, by = support_keys, suffixes = c("_saved", "_expected"), all = TRUE)
record("support_manifest_reconciles_universe_attrition_and_exceptions",
       nrow(us) == 45L && all(vapply(support_cols, function(v)
         same_num(us[[paste0(v, "_saved")]], us[[paste0(v, "_expected")]]), logical(1))),
       "45 support summaries preserve eligible exceptions below the threshold and the full assignment universe.")

wide_d <- data.table::dcast(d, outcome_id ~ period, value.var = "estimate")
record("paired_pre_post_reduced_form_decomposition_is_exact",
       nrow(wide_d) == 6L && same_num(wide_d$post_value - wide_d$pre_value, wide_d$outcome_value, tolerance = 1e-7),
       "Pre and post are estimated on the identical complete municipality sample, preserving covariance by differencing first.")
padj <- e[, .(expected = p.adjust(p_value, method = "holm", n = 6L), reported = p_holm_block),
          by = .(score_year, contrast_id, data_variant, spec_id, estimand)]
post <- e[grepl("^withdrawal_", contrast_id)]
record("holm_six_family_and_full_post_scan_recompute_exactly",
       same_num(padj$expected, padj$reported, tolerance = 1e-12) &&
         same_num(post$p_holm_all_post_scan, p.adjust(post$p_value, "holm"), tolerance = 1e-12) &&
         all(is.na(e[!grepl("^withdrawal_", contrast_id), p_holm_all_post_scan])),
       paste("Block size fixed at 6; full post scan hypotheses:", nrow(post)))
miss_adj <- missing[, .(expected = p.adjust(p_value, "holm", n = 6L), reported = p_holm_block),
                    by = .(score_year, contrast_id, data_variant)]
record("missingness_holm_recomputes", same_num(miss_adj$expected, miss_adj$reported),
       "Missingness diagnostics retain their own six-outcome correction.")
record("approximate_mde_is_only_precision_formula",
       same_num(e[status == "ok", approximate_mde80],
                (stats::qnorm(.975) + stats::qnorm(.8)) * e[status == "ok", se_robust]),
       "MDE is approximate and normal-based; it does not establish equivalence or causal validity.")

paths <- ifelse(grepl("^/", manifest$path), manifest$path, file.path(root, manifest$path))
record("source_manifest_md5_and_sizes_match_current_inputs",
       nrow(manifest) == 3L && all(file.exists(paths)) &&
         identical(as.character(manifest$md5), unname(as.character(tools::md5sum(paths)))) &&
         same_num(manifest$bytes, file.info(paths)$size),
       paste(manifest$path, collapse = "; "))

# Re-run ONLY the input builder into in-memory captures. This never writes any
# prior output and tests determinism independently of serialized file metadata.
captured <- new.env(parent = emptyenv())
builder_env <- new.env(parent = .GlobalEnv)
builder_env$write_model_input <- function(dt, name, ...) assign(paste0("model:", name), data.table::copy(dt), envir = captured)
builder_env$write_tabular <- function(dt, name, ...) assign(paste0("table:", name), data.table::copy(dt), envir = captured)
sys.source(file.path(root, "Codigo/03_build_panel/19_rd_withdrawal_inputs.R"), envir = builder_env)
rebuilt <- get("model:rd_withdrawal_2021_panel", envir = captured)
original <- canon(p, c("cvegeo", "year"))
rebuilt <- canon(rebuilt, c("cvegeo", "year"))
rebuild_ok <- identical(names(original), names(rebuilt)) && nrow(original) == nrow(rebuilt) &&
  all(vapply(names(original), function(v) {
    if (is.numeric(original[[v]])) same_num(original[[v]], rebuilt[[v]], tolerance = 0) else identical(original[[v]], rebuilt[[v]])
  }, logical(1)))
record("input_builder_reproduces_exact_values_without_overwriting_outputs", rebuild_ok,
       "Builder19 re-executed with file writers replaced by in-memory capture; no saved model/input changed.")
record("estimator_session_information_is_present",
       file.exists(file.path(processed_dir, "models/rd_withdrawal_sessionInfo.txt")),
       "R and package versions retained by estimator56.")

for (i in seq_len(nrow(checks))) cat(sprintf("[%s] %s -- %s\n",
  if (checks$passed[i]) "PASS" else "FAIL", checks$check[i], checks$detail[i]))
# The only intended disk mutation is this new validation artifact.
write_tabular(checks, "diagnostics/rd_withdrawal_validation_checks")
if (any(!checks$passed)) stop(sum(!checks$passed), " withdrawal validation checks failed.", call. = FALSE)
cat("All ", nrow(checks), " independent withdrawal RD validation checks passed.\n", sep = "")
