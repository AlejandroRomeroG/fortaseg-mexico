# Independent audit of extension 72. Never source either estimator or helper.
# Source reconstruction, direct projections, sandwich algebra, and cross-section
# contrasts provide separate numerical oracles. No old analysis is regenerated.
root <- normalizePath(getwd(), winslash = "/", mustWork = TRUE)
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
library(data.table)
library(arrow)
library(digest)
library(jsonlite)
argv <- commandArgs(trailingOnly = TRUE)
stage_arg <- argv[startsWith(argv, "--stage=")]
stage <- if (length(stage_arg)) sub("^--stage=", "", stage_arg) else "all"
stopifnot(length(stage) == 1L, stage %in% c("prepare", "all"))
models_dir <- file.path(root, "Datos", "processed", "models")
diagnostic_dir <- file.path(root, "Datos", "processed", "diagnostics")
checks <- data.table(check = character(), passed = logical(), detail = character())
record <- function(id, value, detail) {
  checks <<- rbindlist(list(checks, data.table(
    check = id, passed = isTRUE(value), detail = as.character(detail))))
}
same_num <- function(a, b, tol = 1e-8) {
  if (length(a) != length(b)) return(FALSE)
  a <- as.numeric(a); b <- as.numeric(b)
  if (!identical(is.na(a), is.na(b)) || !identical(is.finite(a), is.finite(b))) return(FALSE)
  good <- is.finite(a) & is.finite(b)
  all(abs(a[good] - b[good]) <= tol * pmax(1, abs(a[good]), abs(b[good])))
}
# Separate readRDS calls reconstruct formula/call environments at different
# memory addresses. Ignore only environment identity while retaining every
# non-environment value, type, name and attribute for an exact comparison.
# Source-file SHA256, bootstrap draws, and all numerical oracles remain separate.
without_runtime_environments <- function(x) {
  if (is.environment(x)) {
    return(structure("runtime_environment", class = "audit_environment_marker"))
  }
  if (is.list(x)) y <- lapply(x, without_runtime_environments)
  else if (is.pairlist(x)) y <- as.pairlist(lapply(x, without_runtime_environments))
  else if (is.call(x)) y <- as.call(lapply(as.list(x), without_runtime_environments))
  else if (is.expression(x)) y <- as.expression(lapply(as.list(x), without_runtime_environments))
  else y <- x
  attributes(y) <- lapply(attributes(x), without_runtime_environments)
  y
}
read_p <- function(path) as.data.table(read_parquet(file.path(root, path)))
standard_id <- function(x, width) sprintf(paste0("%0", width, "d"), as.integer(x))

# In a balanced municipality panel with municipalities nested in states,
# projection on municipality and state-year effects has this closed form.
# This is independent of fixest::demean and of the estimator's bootstrap code.
balanced_projection <- function(A, municipality, state, year) {
  A <- as.matrix(A)
  mm <- function(group) {
    sums <- rowsum(A, group, reorder = TRUE)
    levels <- rownames(sums)
    counts <- tabulate(match(as.character(group), levels), nbins = length(levels))
    means <- sweep(sums, 1L, counts, "/")
    means[match(as.character(group), levels), , drop = FALSE]
  }
  A - mm(municipality) - mm(paste(state, year, sep = "_")) + mm(state)
}
municipality_projection <- function(A, municipality) {
  A <- as.matrix(A)
  sums <- rowsum(A, municipality, reorder = TRUE)
  levels <- rownames(sums)
  counts <- tabulate(match(as.character(municipality), levels), nbins = length(levels))
  A - sweep(sums, 1L, counts, "/")[match(as.character(municipality), levels), , drop = FALSE]
}
global_year_projection <- function(A, municipality, year) {
  # An OLS identity oracle only: this globally projected matrix MUST NOT be
  # supplied to a state-multiplier bootstrap, because year crosses clusters.
  A <- as.matrix(A)
  sums <- rowsum(A, year, reorder = TRUE)
  levels <- rownames(sums)
  counts <- tabulate(match(as.character(year), levels), nbins = length(levels))
  municipality_projection(A, municipality) -
    sweep(sums, 1L, counts, "/")[match(as.character(year), levels), , drop = FALSE] +
    matrix(colMeans(A), nrow = nrow(A), ncol = ncol(A), byrow = TRUE)
}
direct_ols <- function(X, y, cluster) {
  X <- as.matrix(X); y <- as.numeric(y)
  scale <- sqrt(colSums(X^2))
  stopifnot(all(is.finite(scale)), all(scale > 0))
  Z <- sweep(X, 2L, scale, "/")
  q <- qr(Z, tol = 1e-10, LAPACK = FALSE)
  stopifnot(q$rank == ncol(Z))
  gamma <- as.numeric(qr.coef(q, y))
  beta <- gamma / scale
  residual <- y - as.numeric(Z %*% gamma)
  # Solve in normalized coordinates for numerical stability, then return the
  # covariance in the original units; no generalized inverse or ridge is used.
  H <- solve(crossprod(Z))
  S <- rowsum(Z * residual, as.character(cluster), reorder = TRUE)
  G <- nrow(S)
  Vz <- G / (G - 1) * H %*% crossprod(S) %*% H
  V <- Vz / outer(scale, scale)
  names(beta) <- colnames(X)
  dimnames(V) <- list(colnames(X), colnames(X))
  list(beta = beta, residual = residual, vcov = V, G = G,
       rank = q$rank, crv1_factor = G / (G - 1))
}

p <- read_p("Datos/model_inputs/fiscal_adjustment_panel.parquet")
p[, `:=`(cvegeo = standard_id(cvegeo, 5L), cve_ent = standard_id(cve_ent, 2L))]
record("source_unique_municipality_year", !anyDuplicated(p[, .(cvegeo, year)]),
       "Authoritative fiscal model input must be unique at municipality-year grain.")
record("source_annual_calendar", setequal(p$year, 2015:2025),
       "The wider source exists, but the pilot sample below is restricted to 2017–2024.")
cg <- fread(file.path(models_dir, "main_cgbs_collapsed_panel.csv"),
            colClasses = c(cvegeo = "character", cve_ent = "character"))
outcomes <- c(security_log = "log1p_security_public_broad_expenditure_real_2020_pc",
              narcomenudeo = "sesnsp_narcomenudeo_rate_100k")
expected_n <- c(security_log = 1777L, narcomenudeo = 2350L)
expected_treated <- c(security_log = 250L, narcomenudeo = 262L)
expected_core_n <- c(security_log = 1673L, narcomenudeo = 1970L)
expected_core_treated <- c(security_log = 247L, narcomenudeo = 258L)
baseline <- p[year == 2015L, .(
  cvegeo, population_source, population_2015 = as.numeric(population),
  x_population = fifelse(is.finite(population) & population > 0, log(population), NA_real_),
  x_marginalization = as.numeric(marginalization_index_normalized),
  x_revenue = fifelse(is.finite(total_revenue_real_2020) & total_revenue_real_2020 >= 0 &
                     is.finite(population) & population > 0,
                     log1p(total_revenue_real_2020 / population), NA_real_)
)]
x_raw <- c("x_population", "x_marginalization", "x_revenue")
record("baseline_unique_reference_2015", !anyDuplicated(baseline$cvegeo) &&
       nrow(baseline) == uniqueN(p$cvegeo),
       "One explicit 2015 row per municipality, with no 2020 baseline substitution.")
reconstructed <- list()
sample_summaries <- list()
for (oid in names(outcomes)) {
  y <- outcomes[[oid]]
  d <- copy(p[(fortaseg_received_2020 == 1L | fortaseg_never_2016_2020 == 1L) &
                year %in% 2017:2024 & is.finite(fortaseg_2020_loss_revenue_pre_covid_pct)])
  contract <- d[, .(n = .N, years = uniqueN(year), finite = all(is.finite(get(y))),
                   metadata_dose = uniqueN(fortaseg_2020_loss_revenue_pre_covid_pct),
                   metadata_group = uniqueN(fortaseg_received_2020)), by = cvegeo]
  record(paste0(oid, "_constant_exposure_metadata"),
         all(contract$metadata_dose == 1L & contract$metadata_group == 1L),
         "Dose and 2020-recipient status are fixed within municipality.")
  ids <- contract[n == 8L & years == 8L & finite, cvegeo]
  old <- cg[outcome == y]
  record(paste0(oid, "_original_cgbs_ids"), setequal(ids, old$cvegeo) &&
         length(ids) == expected_n[[oid]] && sum(old$treated) == expected_treated[[oid]],
         paste("exact CGBS municipality count", length(ids), "recipients", sum(old$treated)))
  d <- d[cvegeo %in% ids]
  reproduced <- d[, .(pre_new = mean(get(y)[year <= 2020]),
                     post_new = mean(get(y)[year >= 2021]),
                     dose_new = first(fortaseg_2020_loss_revenue_pre_covid_pct)), by = cvegeo]
  q <- merge(old, reproduced, by = "cvegeo", all = TRUE)
  record(paste0(oid, "_original_cgbs_values"), same_num(q$dose, q$dose_new, 1e-10) &&
         same_num(q$pre_outcome, q$pre_new, 1e-10) && same_num(q$post_outcome, q$post_new, 1e-10),
         "Dose and both four-year means match old outputs to CSV precision.")
  meta <- merge(old[, .(cvegeo, cve_ent, treated, dose)], baseline, by = "cvegeo", all.x = TRUE)
  record(paste0(oid, "_population_has_no_future_fallback"),
         all(meta$population_source == "conapo_projection"),
         "Every 2015 population in the CGBS sample uses CONAPO, not the source's INEGI-2020 fallback.")
  complete <- Reduce(`&`, lapply(x_raw, function(v) is.finite(meta[[v]])))
  kept <- meta[complete]
  record(paste0(oid, "_common_covariate_sample"),
         nrow(kept) == expected_core_n[[oid]] && sum(kept$treated) == expected_core_treated[[oid]] &&
           uniqueN(kept$cve_ent) == 31L,
         paste("N", nrow(kept), "recipients", sum(kept$treated), "states", uniqueN(kept$cve_ent)))
  record(paste0(oid, "_recipient_control_dose_and_history"),
         all(kept[treated == 1L, dose] > 0) && all(kept[treated == 0L, dose] == 0) &&
           all(d[fortaseg_past_only_2016_2019 == 1L, .N] == 0L),
         "Positive final allocations versus never recipients; no past-only recipients.")
  means <- vapply(x_raw, function(v) mean(kept[treated == 1L, get(v)]), numeric(1))
  scales <- vapply(x_raw, function(v) sd(kept[[v]]), numeric(1))
  dose_mean <- mean(kept[treated == 1L, dose])
  for (j in seq_along(x_raw)) kept[, (paste0("z", j)) := (get(x_raw[j]) - means[j]) / scales[j]]
  kept[, intensive := treated * (dose - dose_mean)]
  annual <- merge(d[, .(cvegeo, year, y = get(y))], kept, by = "cvegeo", all = FALSE)
  setorder(annual, cvegeo, year)
  record(paste0(oid, "_common_annual_balance"),
         nrow(annual) == 8L * nrow(kept) && all(annual[, .N, by = cvegeo]$N == 8L) &&
           setequal(annual$year, 2017:2024) && all(is.finite(annual$y)),
         "Every model must use this same balanced annual sample.")
  reconstructed[[oid]] <- list(meta = kept, annual = annual, original = old,
                               centers = means, scales = scales, dose_mean = dose_mean)
  sample_summaries[[oid]] <- data.table(outcome_id = oid, original_n = nrow(old),
    original_recipients = sum(old$treated), common_n = nrow(kept),
    common_recipients = sum(kept$treated), common_controls = sum(1L - kept$treated))
}

# The IHS outcome is derived from the same observed real-peso-per-capita level,
# without dropping zeros, changing monetary units, or touching baseline X.
fiscal <- merge(reconstructed$security_log$annual,
  p[, .(cvegeo, year, level = security_public_broad_expenditure_real_2020_pc,
        numerator = security_public_broad_expenditure_real_2020, population)],
  by = c("cvegeo", "year"), all.x = TRUE, sort = FALSE)
setorder(fiscal, cvegeo, year)
fiscal[, ihs := asinh(level)]
record("fiscal_level_complete_and_nonnegative", nrow(fiscal) == 13384L &&
       uniqueN(fiscal$cvegeo) == 1673L && uniqueN(fiscal[treated == 1L, cvegeo]) == 247L &&
         all(is.finite(fiscal$level)) && all(fiscal$level >= 0),
       "The exact common fiscal sample has 13,384 finite levels, no negatives and no new exclusion.")
record("fiscal_level_definition_and_log1p", same_num(fiscal$level, fiscal$numerator / fiscal$population, 0) &&
       same_num(fiscal$y, log1p(fiscal$level), 0),
       "Old log outcome and real-peso-per-capita construction match levels exactly.")
record("ihs_transformation_and_inverse", all(is.finite(fiscal$ihs)) &&
       same_num(sinh(fiscal$ihs), fiscal$level, 1e-12) && all(fiscal[level == 0, ihs] == 0),
       "asinh acts on unrescaled 2020 pesos per capita and preserves observed zeros.")
level_audit <- fiscal[, .(rows = .N, zeros = sum(level == 0), positives = sum(level > 0),
                          minimum = min(level), median = median(level),
                          p95 = unname(quantile(level, .95)), maximum = max(level)), by = treated]
setorder(level_audit, treated)
record("fiscal_zero_counts", identical(level_audit$zeros, c(6639L, 513L)) &&
       identical(level_audit$rows, c(11408L, 1976L)) && sum(level_audit$zeros) == 7152L,
       "Zeros: 6,639 of 11,408 control rows and 513 of 1,976 recipient rows.")
level_year <- fiscal[, .(municipalities = .N, zeros = sum(level == 0),
                         zero_share = mean(level == 0)), by = .(treated, year)]
unit_zero <- fiscal[, .(treated = first(treated), zero_years = sum(level == 0)), by = cvegeo]
unit_zero_summary <- unit_zero[, .(municipalities = .N, all_zero = sum(zero_years == 8L),
                                  never_zero = sum(zero_years == 0L),
                                  mixed = sum(zero_years > 0L & zero_years < 8L)), by = treated]
setorder(unit_zero_summary, treated)
record("fiscal_municipality_zero_patterns", identical(unit_zero_summary$all_zero, c(190L, 6L)) &&
       identical(unit_zero_summary$mixed, c(1173L, 174L)),
       "All-zero municipalities are retained; mixed positive/zero reporting is common.")
fiscal[, `:=`(lag_zero = shift(level == 0), lag_year = shift(year)), by = cvegeo]
transitions <- fiscal[!is.na(lag_zero), .(treated, year, from_zero = lag_zero, to_zero = level == 0,
                                       consecutive = year == lag_year + 1L)]
record("fiscal_transition_calendar", nrow(transitions) == 1673L * 7L && all(transitions$consecutive),
       "Zero transitions use adjacent calendar years only, with no missing-year bridge.")
transition_counts <- transitions[, .N, by = .(treated, from_zero, to_zero)]
transition_2021 <- transitions[year == 2021L, .N, by = .(treated, from_zero, to_zero)]
record("fiscal_2020_2021_transitions", transition_2021[treated == 1L & !from_zero & to_zero, N] == 59L &&
       transition_2021[treated == 1L & from_zero & !to_zero, N] == 20L &&
       transition_2021[treated == 0L & !from_zero & to_zero, N] == 256L &&
       transition_2021[treated == 0L & from_zero & !to_zero, N] == 185L,
       "2020–21 positive-to-zero / zero-to-positive counts are 59/20 for recipients and 256/185 for controls.")

protected_path <- file.path(root, "Datos/metadata/wooldridge_ihs_fe_protected_files_2026_10_08.json")
protected <- fromJSON(protected_path)
record("protected_file_manifest_unique", length(protected) == 329L &&
       !anyDuplicated(names(protected)), "The fixed extension manifest protects 329 preceding artifacts, including pilot 69/70.")
# Identify the build directory from a unique project file in the frozen manifest.
anchor <- names(protected)[endsWith(names(protected), "/Codigo/README.md")]
stopifnot(length(anchor) == 1L)
old_prefix <- paste0(dirname(dirname(anchor)), "/")
moves <- fromJSON(file.path(root, "Datos/metadata/organizacion_2026_10_27/rutas.json"))
old_paths <- names(moves)[order(nchar(names(moves)), decreasing = TRUE)]
for (path in names(protected)) {
  if (!startsWith(path, old_prefix)) stop("Unrecognized protected path: ", path, call. = FALSE)
  relative <- substring(path, nchar(old_prefix) + 1L)
  # The reorganization manifest specifies the longest matching old path.
  moved <- old_paths[relative == old_paths | startsWith(relative, paste0(old_paths, "/"))]
  current <- relative
  if (length(moved)) {
    key <- moved[[1L]]
    current <- paste0(moves[[key]], substring(relative, nchar(key) + 1L))
  }
  candidates <- file.path(root, current)
  if (relative == "README.md") candidates <- c(candidates, file.path(root, "HISTORIAL.md"))
  available <- candidates[file.exists(candidates)]
  matches <- any(vapply(available, function(candidate) {
    identical(digest(file = candidate, algo = "sha256"), unname(protected[[path]]))
  }, logical(1)))
  detail <- if (!length(available)) "Historical file unavailable." else if (!matches) {
    "File present; SHA-256 differs from the historical manifest."
  } else "Preceding artifact SHA-256 remains unchanged."
  record(paste0("protected_", relative), matches, detail)
}

if (stage == "all") {
  published_id <- c(security_log = "security_spending", narcomenudeo = "narcomenudeo")
  specs <- c("conditional_intensity", "conditional_extensive_intensive",
             "heterogeneous_slopes", "heterogeneous_cohort_trend")
  old_x_names <- c("log_population_2015", "marginalization_2015", "log_revenue_pc_2015")
  old_z_names <- c("z_population", "z_marginalization", "z_revenue")
  # fread ignores column-class names absent from a table with a warning, so
  # use a schema-aware reader rather than suppressing those warnings.
  read_output <- function(name) {
    path <- file.path(models_dir, paste0("wooldridge_pilot_", name, ".csv"))
    columns <- names(fread(path, nrows = 0L))
    ids <- intersect(c("cvegeo", "cve_ent"), columns)
    classes <- if (length(ids)) setNames(rep("character", length(ids)), ids) else NULL
    fread(path, colClasses = classes)
  }
  read_new <- function(name) {
    path <- file.path(models_dir, paste0("wooldridge_ihs_fe_", name, ".csv"))
    columns <- names(fread(path, nrows = 0L))
    ids <- intersect(c("cvegeo", "cve_ent"), columns)
    fread(path, colClasses = if(length(ids)) setNames(rep("character", length(ids)), ids) else NULL)
  }
  configs <- data.table(
    config_id = c("security_log1p_state_year", "security_ihs_state_year", "security_log1p_year", "security_ihs_year", "narcomenudeo_state_year", "narcomenudeo_year"),
    outcome_id = c(rep("security_spending", 4L), rep("narcomenudeo", 2L)),
    transformation = c("log1p", "asinh", "log1p", "asinh", "level", "level"),
    fe_id = c("municipal_plus_state_year", "municipal_plus_state_year", "municipal_plus_year", "municipal_plus_year", "municipal_plus_state_year", "municipal_plus_year"))
  actual_config <- read_new("config")
  record("declared_six_configurations", identical(as.data.frame(configs), as.data.frame(actual_config)),
         "Exactly four fiscal and two unduplicated crime configurations were declared before fitting.")
  estimates <- read_new("estimates")
  pretests <- read_new("pretrend_tests")
  members <- read_output("sample_membership")
  summary_table <- read_output("sample_summary")
  centering <- read_output("centering")
  support <- read_output("covariate_support")
  states <- read_output("state_support")
  coefficients <- read_output("coefficients")
  fit_diagnostics <- read_new("fit_diagnostics")
  record("complete_estimate_grid", nrow(estimates) == 192L &&
         !anyDuplicated(estimates[, .(config_id, spec_id, contrast)]) &&
           setequal(estimates$outcome_id, unname(published_id)) && setequal(estimates$spec_id, specs),
         "Twenty-four declared fits yield 192 annual/summary contrasts; crime is not duplicated across fiscal transformations.")
  record("complete_pretest_grid", nrow(pretests) == 42L &&
         !anyDuplicated(pretests[, .(config_id, spec_id, test)]),
         "Thirty-six declared joint tests and six explicit trend-model non-tests.")
  record("complete_fit_diagnostics", nrow(fit_diagnostics) == 24L &&
         !anyDuplicated(fit_diagnostics[, .(config_id, spec_id)]),
         "Every declared fit retains its rank and numerical diagnostics.")
  record("all_estimates_finite_and_declared", all(estimates$status == "estimated") &&
         all(estimates$B == 9999L & estimates$states == 31L & estimates$reference_year == 2020L) &&
           all(is.finite(estimates$estimate)) && all(estimates$wild_p >= 0 & estimates$wild_p <= 1) &&
           all(is.finite(estimates$wild_ci_low) & is.finite(estimates$wild_ci_high) &
               estimates$wild_ci_low < estimates$wild_ci_high) &&
           identical(estimates$primary_spec, estimates$spec_id == "heterogeneous_slopes"),
         "No omitted fit, non-finite inversion interval, or undeclared primary specification.")
  hh <- copy(estimates)
  hh[, `:=`(expected_log = NA_real_, expected_ihs = NA_real_, expected_all = NA_real_)]
  for (tr in c("log1p", "asinh")) {
    ix <- which(hh$outcome_id == "narcomenudeo" | hh$transformation == tr)
    pair <- hh[ix]
    pair[, adjusted := p.adjust(wild_p, "holm"), by = .(fe_id, spec_id, contrast)]
    hh[ix, (if(tr == "log1p") "expected_log" else "expected_ihs") := pair$adjusted]
  }
  hh[is.na(event_year), expected_all := p.adjust(wild_p, "holm")]
  default_pair <- ifelse(hh$transformation == "log1p", hh$expected_log, hh$expected_ihs)
  record("holm_paired_families_and_fortytwo_summaries",
         same_num(hh$holm_outcome_pair_log1p, hh$expected_log, 1e-12) &&
           same_num(hh$holm_outcome_pair_ihs, hh$expected_ihs, 1e-12) &&
           same_num(hh$holm_two_outcomes, default_pair, 1e-12) &&
           same_num(hh$holm_all_summaries, hh$expected_all, 1e-12) && sum(is.na(hh$event_year)) == 42L,
         "Independent paired Holm by FE/specification/contrast and simultaneous adjustment over 42 unique summaries.")
  record("eight_reused_sixteen_new_fits", nrow(unique(hh[reused_original == TRUE, .(config_id, spec_id)])) == 8L &&
         nrow(unique(hh[reused_original == FALSE, .(config_id, spec_id)])) == 16L,
         "The original eight fits are reused; sixteen additional fits complete the grid.")
  transform_table <- read_new("fiscal_transform_audit")
  transition_table <- read_new("zero_transitions")
  expected_transform <- fiscal[, .(observations = .N, municipalities = uniqueN(cvegeo),
    zeros = sum(level == 0), zero_share = mean(level == 0), negatives = sum(level < 0),
    missing_level = sum(!is.finite(level)), positive_min = min(level[level > 0]),
    positive_median = median(level[level > 0]), maximum = max(level),
    log1p_reconstruction_error = max(abs(log1p(level) - y))), by = .(treated, year)]
  ta <- merge(expected_transform, transform_table, by = c("treated", "year"), all = TRUE,
              suffixes = c("_expected", "_published"))
  tc <- setdiff(names(expected_transform), c("treated", "year"))
  record("published_fiscal_transform_audit", nrow(ta) == 16L &&
         all(ta$transform_before_averaging) && all(vapply(tc, function(v)
           same_num(ta[[paste0(v, "_expected")]], ta[[paste0(v, "_published")]], 1e-12), logical(1))),
         "Group-year zero shares and positive-level summaries reproduce the untransformed source levels.")
  expected_transitions <- transitions[year == 2021L, .(municipalities = .N,
    positive_to_zero = sum(!from_zero & to_zero), zero_to_positive = sum(from_zero & !to_zero),
    zero_both = sum(from_zero & to_zero), positive_both = sum(!from_zero & !to_zero)), by = treated]
  tz <- merge(expected_transitions, transition_table, by = "treated", all = TRUE,
              suffixes = c("_expected", "_published"))
  tzcols <- setdiff(names(expected_transitions), "treated")
  record("published_zero_transitions", nrow(tz) == 2L && all(vapply(tzcols, function(v)
    same_num(tz[[paste0(v, "_expected")]], tz[[paste0(v, "_published")]], 0), logical(1))),
    "The published 2020-to-2021 transition counts preserve the exact municipality pairing.")
  unit_oracles <- list()

  for (oid in names(outcomes)) {
    pid <- published_id[[oid]]
    source <- reconstructed[[oid]]
    annual <- source$annual
    units <- source$meta[order(cvegeo)]
    actual_members <- members[outcome_id == pid]
    record(paste0(oid, "_published_membership"),
           !anyDuplicated(actual_members$cvegeo) &&
             setequal(actual_members[retained == TRUE, cvegeo], units$cvegeo) &&
             setequal(actual_members[complete_y == TRUE, cvegeo], source$original$cvegeo) &&
             all(actual_members$retained == (actual_members$complete_y & actual_members$complete_x)),
           "Published municipality inclusion reproduces the independent common sample.")
    baseline_cmp <- merge(actual_members[, .(cvegeo, complete_x)], baseline, by = "cvegeo", all.x = TRUE)
    x_available <- Reduce(`&`, lapply(x_raw, function(v) is.finite(baseline_cmp[[v]])))
    record(paste0(oid, "_published_baseline_missingness"), identical(baseline_cmp$complete_x, x_available),
           "Missingness derives from the three 2015 variables, not from fitted outcomes.")
    su <- summary_table[outcome_id == pid]
    record(paste0(oid, "_published_sample_summary"), nrow(su) == 1L &&
           su$cgbs_municipalities == nrow(source$original) && su$cgbs_recipients == sum(source$original$treated) &&
             su$retained_municipalities == nrow(units) && su$retained_recipients == sum(units$treated) &&
             su$retained_controls == sum(1L - units$treated) && su$states == 31L &&
             su$nobs == nrow(annual) && su$covariate_year == 2015L &&
             su$pre_window == "2017-2020" && su$post_window == "2021-2024" &&
             same_num(su$mean_positive_dose, source$dose_mean, 1e-12),
           "Published counts, periods, and dose center match independent reconstruction.")
    cc <- centering[outcome_id == pid][match(old_x_names, variable)]
    record(paste0(oid, "_published_centering"),
           identical(cc$variable, old_x_names) && identical(cc$z_variable, old_z_names) &&
             same_num(cc$treated_center, source$centers, 1e-12) &&
             same_num(cc$sample_sd, source$scales, 1e-12),
           "Centers use recipient means; scales use municipality-level sample SD, not annual-row SD.")
    st <- units[, .(municipalities = .N, recipients = sum(treated), controls = sum(1L - treated)), by = cve_ent]
    actual_states <- states[outcome_id == pid]
    st <- merge(st, actual_states, by = "cve_ent", all = TRUE, suffixes = c("_expected", "_actual"))
    record(paste0(oid, "_state_support_counts"), nrow(st) == 31L &&
           all(vapply(c("municipalities", "recipients", "controls"), function(v)
             same_num(st[[paste0(v, "_expected")]], st[[paste0(v, "_actual")]], 0), logical(1))),
           "State counts include states without controls; no selective state deletion.")
    for (k in seq_along(x_raw)) {
      v <- x_raw[k]
      tr <- units[treated == 1L, get(v)]
      co <- units[treated == 0L, get(v)]
      qco <- unname(quantile(co, c(0, .05, .95, 1), type = 7))
      bounds <- units[treated == 0L, .(lo = min(get(v)), hi = max(get(v))), by = cve_ent]
      ur <- merge(units[treated == 1L, .(cve_ent, value = get(v))], bounds, by = "cve_ent", all.x = TRUE)
      expected <- c(control_min = qco[1], control_p05 = qco[2], control_p95 = qco[3], control_max = qco[4],
                    treated_min = min(tr), treated_max = max(tr), treated_median = median(tr), control_median = median(co),
                    treated_outside_control_range = sum(tr < qco[1] | tr > qco[4]),
                    treated_outside_control_p05_p95 = sum(tr < qco[2] | tr > qco[3]),
                    treated_without_state_controls = sum(is.na(ur$lo)),
                    treated_outside_state_control_range = sum(ur$value < ur$lo | ur$value > ur$hi, na.rm = TRUE),
                    dose_covariate_correlation_treated = cor(units[treated == 1L, dose], tr))
      row <- support[outcome_id == pid & covariate == old_x_names[k]]
      record(paste0(oid, "_covariate_support_", k), nrow(row) == 1L &&
             same_num(unlist(row[, names(expected), with = FALSE]), expected, 1e-10),
             "Independent support bounds, extrapolation counts, and dose-covariate correlation.")
    }

    for (ci in which(configs$outcome_id == pid)) {
      config <- configs[ci]
      cfgid <- config$config_id
      global_fe <- config$fe_id == "municipal_plus_year"
      reused <- !global_fe && config$transformation != "asinh"
      annual <- copy(source$annual)
      if (oid == "security_log") {
        stopifnot(identical(annual$cvegeo, fiscal$cvegeo), identical(annual$year, fiscal$year))
        annual[, y := if (config$transformation == "asinh") asinh(fiscal$level) else log1p(fiscal$level)]
      }
      for (spec in specs) {
      key <- paste(cfgid, spec, sep = "_")
      path <- file.path(models_dir, "wooldridge_ihs_fe_fits", paste0(cfgid, "_", spec, ".rds"))
      b <- readRDS(path)
      record(paste0(key, "_signature"),
             identical(unname(tools::md5sum(names(b$signature$md5))), unname(b$signature$md5)) &&
               b$signature$B == 9999L && b$signature$seed == 20261018L,
             "Checkpoint signatures match the current input, frozen estimator, helper and plan.")
      bd <- as.data.table(b$data)
      record(paste0(key, "_sample_order_outcome"),
             identical(bd$cvegeo, annual$cvegeo) && identical(as.integer(bd$year), as.integer(annual$year)) &&
               identical(bd$cve_ent, annual$cve_ent) && same_num(bd$pilot_y, annual$y, 1e-12) &&
               same_num(bd$dose, annual$dose, 1e-12) && same_num(bd$treated, annual$treated, 0),
             "Each fit uses exactly the ordered independent annual sample and unchanged outcome/dose.")
      if (oid == "security_log") record(paste0(key, "_raw_level_and_annual_transform"),
        same_num(bd$raw_security_pc, fiscal$level, 0) &&
          same_num(bd$pilot_y, if(config$transformation == "asinh") asinh(fiscal$level) else log1p(fiscal$level), 1e-12),
        "Fiscal transformation occurs on every annual unrescaled level, never on the old log or on a period mean.")
      record(paste0(key, "_covariate_values"),
             same_num(as.matrix(bd[, ..old_x_names]), as.matrix(annual[, ..x_raw]), 1e-12) &&
               same_num(as.matrix(bd[, ..old_z_names]), as.matrix(annual[, .(z1, z2, z3)]), 1e-12) &&
               same_num(bd$intensity, annual$intensive, 1e-12),
             "Raw covariates, centered/scaled covariates and centered intensity match source reconstruction.")

      # Build treatment and nuisance columns from the mathematical specification,
      # not from the saved design columns or source-estimator functions.
      unit_basis <- cbind(treated = annual$treated, intensity = annual$intensive)
      if (spec == "conditional_intensity") unit_basis <- cbind(dose = annual$dose)
      if (spec %in% c("heterogeneous_slopes", "heterogeneous_cohort_trend")) {
        interactions <- do.call(cbind, lapply(seq_len(3L), function(k)
          cbind(annual$treated * annual[[paste0("z", k)]], annual$intensive * annual[[paste0("z", k)]])))
        colnames(interactions) <- unlist(lapply(old_z_names, function(z) paste(c("treated", "intensity"), z, sep = "_")))
        unit_basis <- cbind(unit_basis, interactions)
      }
      effect_years <- if (spec == "heterogeneous_cohort_trend") 2021:2024 else c(2017:2019, 2021:2024)
      parts <- list()
      for (yr in effect_years) {
        a <- unit_basis * as.numeric(annual$year == yr)
        colnames(a) <- paste0("effect_", colnames(unit_basis), "_y", yr)
        parts[[length(parts) + 1L]] <- a
      }
      for (yr in c(2017:2019, 2021:2024)) {
        a <- as.matrix(annual[, .(z1, z2, z3)]) * as.numeric(annual$year == yr)
        colnames(a) <- paste0("control_", old_z_names, "_y", yr)
        parts[[length(parts) + 1L]] <- a
      }
      if (spec == "heterogeneous_cohort_trend")
        parts[[length(parts) + 1L]] <- cbind(cohort_trend = annual$treated * (annual$year - 2020L))
      Xraw <- do.call(cbind, parts)
      if (global_fe) {
        time_matrix <- outer(annual$year, c(2017:2019, 2021:2024), `==`) * 1
        colnames(time_matrix) <- paste0("nuisance_year_", c(2017:2019, 2021:2024))
        Xraw <- cbind(Xraw, time_matrix)
      }
      design_names <- names(b$fit$coefficients)
      coefficient_names <- b$bootstrap_terms
      expected_rank <- c(conditional_intensity = 28L, conditional_extensive_intensive = 35L,
                         heterogeneous_slopes = 77L, heterogeneous_cohort_trend = 54L)[spec] + if(global_fe) 7L else 0L
      record(paste0(key, "_bootstrap_nuisance_contract"),
             length(coefficient_names) == expected_rank &&
               identical(b$time_terms, if(global_fe) paste0("nuisance_year_", c(2017:2019, 2021:2024)) else character()) &&
               setequal(setdiff(coefficient_names, design_names), b$time_terms),
             "Global year FE retain seven explicit nuisance regressors in the bootstrap; state-year FE add none.")
      record(paste0(key, "_complete_design_columns"),
             setequal(colnames(Xraw), coefficient_names) && !anyDuplicated(coefficient_names) &&
               ncol(Xraw) == length(coefficient_names),
             "Every planned exposure, moderation and nuisance term is retained without hidden dropping.")
      Xraw <- Xraw[, coefficient_names, drop = FALSE]
      record(paste0(key, "_design_values"),
             same_num(Xraw, as.matrix(bd[, ..coefficient_names]), 1e-12),
             "Independent interactions reproduce every saved raw design value.")
      projected <- if (global_fe) municipality_projection(cbind(y = annual$y, Xraw), annual$cvegeo) else
        balanced_projection(cbind(y = annual$y, Xraw), annual$cvegeo, annual$cve_ent, annual$year)
      ystar <- projected[, 1L]; Xstar <- projected[, -1L, drop = FALSE]
      oracle <- direct_ols(Xstar, ystar, annual$cve_ent)
      record(paste0(key, "_fwl_projection"),
             same_num(Xstar, b$bootstrap_X, 2e-8) && same_num(ystar, b$bootstrap_y, 2e-8),
             "Independent projection matches the actual bootstrap input: municipal-only globally, nested FE otherwise.")
      record(paste0(key, "_fwl_coefficients_residuals"),
             same_num(oracle$beta[design_names], b$fit$coefficients, 2e-7) && same_num(oracle$beta, coef(b$lm), 2e-7) &&
               same_num(oracle$residual, b$fit$residuals, 2e-7) && same_num(oracle$residual, residuals(b$lm), 2e-7),
             "QR OLS on independently projected data reproduces both saved regressions and residuals.")
      record(paste0(key, "_crv1_sandwich"), same_num(oracle$vcov, b$covariance, 2e-7) &&
             same_num(oracle$vcov[design_names, design_names, drop = FALSE], b$fit$cov.scaled, 2e-7) && oracle$G == 31L,
             "Independent cluster score sandwich uses G/(G-1), no N/K or absorbed-FE correction.")
      fd <- fit_diagnostics[config_id == cfgid & spec_id == spec]
      record(paste0(key, "_matrix_diagnostics"), nrow(fd) == 1L && fd$regressors == ncol(Xstar) &&
             fd$rank == oracle$rank && same_num(fd$condition_number, kappa(Xstar, exact = TRUE), 2e-7) &&
               fd$fwl_coefficient_max_error < 1e-7 && fd$fwl_residual_max_error < 1e-7 &&
               fd$crv1_relative_error < 1e-6,
             "The reported rank, condition number, and FWL/variance errors match the independent design.")

      # Exposure-versus-zero predictions leave covariates and the historical
      # recipient cohort trend unchanged. Averaging products is essential.
      effect_columns <- startsWith(colnames(Xraw), "effect_")
      pred_matrix <- Xraw
      pred_matrix[, !effect_columns] <- 0
      cy <- do.call(rbind, lapply(effect_years, function(yr)
        colMeans(pred_matrix[annual$treated == 1L & annual$year == yr, , drop = FALSE])))
      rownames(cy) <- as.character(effect_years)
      cy <- rbind(cy, post_average_vs_2020 = colMeans(cy[as.character(2021:2024), , drop = FALSE]))
      if (spec != "heterogeneous_cohort_trend")
        cy <- rbind(cy, post_minus_pre = cy["post_average_vs_2020", ] -
                      colSums(cy[as.character(2017:2019), , drop = FALSE]) / 4)
      record(paste0(key, "_standardized_contrast_matrix"),
             identical(dimnames(cy), dimnames(b$contrast_matrix)) && same_num(cy, b$contrast_matrix, 1e-12),
             "Unit-specific counterfactual prediction differences reproduce the saved contrasts, retaining average dose-X products.")
      if (oid == "security_log" && config$transformation == "asinh" && spec == "heterogeneous_slopes") {
        unit_oracles[[cfgid]] <- list(X = Xstar, C = cy, global_fe = global_fe,
          municipality = annual$cvegeo, state = annual$cve_ent, year = annual$year)
      }
      er <- estimates[config_id == cfgid & spec_id == spec]
      er <- er[match(rownames(cy), contrast)]
      point <- as.numeric(cy %*% oracle$beta)
      se <- sqrt(diag(cy %*% oracle$vcov %*% t(cy)))
      record(paste0(key, "_contrasts_and_secondary_inference"),
             same_num(er$estimate, point, 2e-7) && same_num(er$state_cluster_se, se, 2e-7) &&
               same_num(er$state_cluster_p, 2 * pt(-abs(point / se), 30), 2e-7) &&
               same_num(er$state_cluster_ci_low, point - qt(.975, 30) * se, 2e-7) &&
               same_num(er$state_cluster_ci_high, point + qt(.975, 30) * se, 2e-7),
             "Individual-effect averages and secondary t30 inference are independently recovered.")
      fit_relative <- file.path("Datos", "processed", "models", "wooldridge_pilot_fits",
                                paste0(pid, "_", spec, ".rds"))
      original_path <- file.path(root, fit_relative)
      previous <- readRDS(original_path)
      recorded_fit <- identical(b$source_rds, fit_relative) ||
        (is.character(b$source_rds) && length(b$source_rds) == 1L &&
           isTRUE(endsWith(b$source_rds, paste0("/", fit_relative))))
      record(paste0(key, "_source_fit_provenance"), recorded_fit &&
             identical(b$source_rds_sha256, digest(file = original_path, algo = "sha256")),
             "The source RDS is the exact unchanged original fit for this outcome and specification.")
      if (reused) {
        record(paste0(key, "_exact_reused_numerics"), identical(b$boots, previous$boots) &&
               identical(without_runtime_environments(b$fit), without_runtime_environments(previous$fit)) &&
               identical(without_runtime_environments(b$lm), without_runtime_environments(previous$lm)) &&
               identical(b$covariance, previous$covariance) &&
               same_num(b$results$estimate, previous$results$estimate, 0) &&
               same_num(b$results$wild_p, previous$results$wild_p, 0),
               "Original inference is exact; only reconstructed formula/call environment identities are ignored.")
      }
      if (global_fe) {
        double <- global_year_projection(cbind(y = annual$y, Xraw[, design_names, drop = FALSE]), annual$cvegeo, annual$year)
        double_ols <- direct_ols(double[, -1L, drop = FALSE], double[, 1L], annual$cve_ent)
        record(paste0(key, "_global_ols_identity_only"),
               same_num(double_ols$beta, oracle$beta[design_names], 2e-7) &&
                 same_num(double_ols$residual, oracle$residual, 2e-7) &&
                 same_num(double_ols$vcov, oracle$vcov[design_names, design_names], 2e-7) &&
                 same_num(double[, -1L], b$fit$X_demeaned, 2e-8) &&
                 same_num(double[, 1L], b$fit$y_demeaned, 2e-8) &&
                 all(colSums(b$bootstrap_X[, b$time_terms, drop = FALSE]^2) > 0) &&
                 all(cy[, b$time_terms, drop = FALSE] == 0),
               "Double FE reproduce OLS but the bootstrap explicitly retains and re-estimates global-year nuisance columns.")
      }
      expected_seed <- if (reused) previous$seed else 20261018L + ci * 1000L + match(spec, specs) * 100L
      record(paste0(key, "_seed_schedule"), b$seed == expected_seed && b$B == 9999L &&
             identical(as.integer(er$seed), expected_seed + seq_len(nrow(cy))),
             "All four specifications and each contrast follow the fixed seed schedule.")
      for (j in seq_len(nrow(cy))) {
        cn <- rownames(cy)[j]; boot <- b$boots[[cn]]
        calculated_p <- mean(abs(boot$t_boot) >= abs(boot$t_stat))
        active <- abs(cy[j, ]) > 1e-14
        record(paste0(key, "_wild_scalar_", cn),
               length(boot$t_boot) == 9999L && all(is.finite(boot$t_boot)) &&
                 boot$type == "webb" && isTRUE(boot$impose_null) && boot$r == 0 &&
                 boot$N == nrow(annual) && boot$N_G == 31L &&
                 same_num(boot$R, cy[j, active], 1e-12) &&
                 same_num(boot$point_estimate, point[j], 2e-7) &&
                 same_num(boot$t_stat, point[j] / se[j], 2e-7) &&
                 same_num(c(boot$p_val, er$wild_p[j]), rep(calculated_p, 2L), 1e-12) &&
                 same_num(boot$conf_int, c(er$wild_ci_low[j], er$wild_ci_high[j]), 1e-12),
               "Stored 9,999 finite Webb draws reproduce scalar p; inversion bounds and linear restriction match the exported row.")
      }

      if (spec != "heterogeneous_cohort_trend") {
        # A distinct cross-sectional regression of four-year mean changes.
        ii <- which(annual$year == 2020L)
        U <- unit_basis[ii, , drop = FALSE]
        Ux <- cbind(U, as.matrix(annual[ii, .(z1, z2, z3)]))
        delta <- annual[, .(dy = mean(y[year >= 2021L]) - mean(y[year <= 2020L])), by = cvegeo]
        stopifnot(identical(delta$cvegeo, annual$cvegeo[ii]))
        group <- annual$cve_ent[ii]
        demean_state <- function(A) {
          A <- as.matrix(A)
          sums <- rowsum(A, group)
          ns <- tabulate(match(group, rownames(sums)), nbins = nrow(sums))
          A - sweep(sums, 1L, ns, "/")[match(group, rownames(sums)), , drop = FALSE]
        }
        DX <- if(global_fe) cbind(common_intercept = 1, Ux) else demean_state(Ux)
        Dy <- if(global_fe) delta$dy else as.numeric(demean_state(delta$dy))
        cs <- direct_ols(DX, Dy, group)
        ccs <- c(if(global_fe) 0 else numeric(), colMeans(U[annual$treated[ii] == 1L, , drop = FALSE]), rep(0, 3L))
        cs_point <- as.numeric(ccs %*% cs$beta)
        cs_se <- sqrt(as.numeric(ccs %*% cs$vcov %*% ccs))
        pp <- which(rownames(cy) == "post_minus_pre")
        record(paste0(key, "_cross_section_delta_oracle"),
               same_num(cs_point, point[pp], 2e-7) && same_num(cs_se, se[pp], 2e-7),
               "Independent post-minus-pre regression with state FE or a common intercept reproduces the contrast and CRV1 SE.")
        mean_C <- cy[as.character(2017:2019), , drop = FALSE]
        all_terms <- grep("^effect_.*_y201[789]$", coefficient_names, value = TRUE)
        all_C <- diag(ncol(Xstar))[match(all_terms, coefficient_names), , drop = FALSE]
        dimnames(all_C) <- list(all_terms, coefficient_names)
        restrictions <- list(mean_recipient_leads = mean_C, all_exposure_leads = all_C)
        for (tn in names(restrictions)) {
          test <- b$boots[[paste0("pretrend_", tn)]]
          C <- restrictions[[tn]]
          C <- C[match(rownames(test$C), rownames(C)), , drop = FALSE]
          pre_row <- pretests[config_id == cfgid & spec_id == spec & test == tn]
          record(paste0(key, "_pretest_contract_", tn),
                 test$status == "ok" && test$invalid_draws == 0L && test$finite_draws == 9999L &&
                   same_num(C, test$C, 1e-12) && test$N == nrow(annual) && test$G == 31L &&
                   same_num(test$crv1_factor, 31 / 30, 1e-12) && !test$small_sample_adj &&
                   nrow(pre_row) == 1L && pre_row$status == test$status,
                 "Joint restricted test retains all nuisance columns, the declared restrictions, and every draw.")
          expected_contrast <- as.numeric(C %*% oracle$beta)
          expected_se <- sqrt(diag(C %*% oracle$vcov %*% t(C)))
          observed_max <- max(abs(expected_contrast / expected_se))
          maxima <- apply(abs(test$t_boot), 2L, max)
          p_joint <- (1 + sum(maxima >= test$max_t)) / 10000
          record(paste0(key, "_pretest_statistics_", tn),
                 same_num(test$contrast, expected_contrast, 2e-7) && same_num(test$se, expected_se, 2e-7) &&
                   same_num(test$max_t, observed_max, 2e-7) &&
                   same_num(test$max_t_boot, maxima, 1e-12) &&
                   same_num(c(test$p_value, pre_row$wild_p), rep(p_joint, 2), 1e-12),
                 "Direct covariance algebra and all stored maxima recover observed statistic and plus-one joint p-value.")
          # Independent constrained regression through an orthonormal nullspace,
          # rather than the helper's inverse restriction-bread subtraction.
          QC <- qr(t(C), tol = 1e-10)
          stopifnot(QC$rank == nrow(C))
          nullspace <- qr.Q(QC, complete = TRUE)[, (nrow(C) + 1L):ncol(C), drop = FALSE]
          null_design <- Xstar %*% nullspace
          null_coef <- qr.coef(qr(null_design, tol = 1e-10), ystar)
          beta_null <- as.numeric(nullspace %*% null_coef)
          u_null <- ystar - as.numeric(Xstar %*% beta_null)
          record(paste0(key, "_pretest_null_fit_", tn),
                 same_num(beta_null, test$beta_null, 2e-7) && max(abs(C %*% beta_null)) < 1e-7,
                 "Nullspace-constrained QR reproduces the restricted regression without using helper code.")
          set.seed(test$seed, kind = "Mersenne-Twister", normal.kind = "Inversion", sample.kind = "Rejection")
          webbs <- c(-sqrt(1.5), -1, -sqrt(.5), sqrt(.5), 1, sqrt(1.5))
          independent_weights <- matrix(webbs[sample.int(6L, 31L * 9999L, replace = TRUE)], nrow = 31L)
          record(paste0(key, "_pretest_webb_seeds_", tn),
                 same_num(independent_weights, test$weights, 0) &&
                   test$seed == expected_seed + 100L + match(tn, names(restrictions)),
                 "All cluster multipliers independently reproduce the fixed seed and Webb support.")
          group_index <- match(annual$cve_ent, sort(unique(annual$cve_ent)))
          picks <- c(1L, 2L, 3L, 5000L, 9999L)
          recovered_t <- sapply(picks, function(j) {
            yb <- as.numeric(Xstar %*% beta_null) + u_null * independent_weights[group_index, j]
            rb <- direct_ols(Xstar, yb, annual$cve_ent)
            as.numeric(C %*% rb$beta) / sqrt(diag(C %*% rb$vcov %*% t(C)))
          })
          record(paste0(key, "_pretest_bruteforce_draws_", tn),
                 same_num(recovered_t, test$t_boot[, picks, drop = FALSE], 2e-6),
                 "Five prespecified bootstrap draws are independently re-estimated by QR and cluster sandwiches.")
        }
      } else {
        tr <- pretests[config_id == cfgid & spec_id == spec]
        record(paste0(key, "_trend_interpretation"), nrow(tr) == 1L && tr$status == "not_applicable" &&
               is.na(tr$wild_p) && !"post_minus_pre" %in% rownames(cy) &&
               all(cy[, "cohort_trend"] == 0),
               "The imposed historical cohort trend is kept in the counterfactual, not removed as treatment or tested as absent leads.")
      }
      }
    }
  }
  unit_results <- read_new("unit_scale_diagnostics")
  record("unit_diagnostic_grid_no_new_inference", nrow(unit_results) == 12L &&
         !anyDuplicated(unit_results[, .(fe_id, outcome_scale_multiplier, contrast)]) &&
           setequal(unit_results$outcome_scale_multiplier, c(.001, 1, 1000)) &&
           setequal(unit_results$contrast, c("post_average_vs_2020", "post_minus_pre")) &&
           all(unit_results$inference == "point_only_not_computed"),
         "Three declared units by two FE and two summaries, with no inferential search over units.")
  for (k in seq_len(nrow(unit_results))) {
    row <- unit_results[k]
    o <- unit_oracles[[row$config_id]]
    stopifnot(!is.null(o))
    scaled_y <- asinh(row$outcome_scale_multiplier * fiscal$level)
    absorbed_y <- if (o$global_fe) municipality_projection(scaled_y, o$municipality) else
      balanced_projection(scaled_y, o$municipality, o$state, o$year)
    norms <- sqrt(colSums(o$X^2))
    scaled_X <- sweep(o$X, 2L, norms, "/")
    beta <- as.numeric(qr.coef(qr(scaled_X, tol = 1e-10), as.numeric(absorbed_y))) / norms
    point <- as.numeric(o$C[row$contrast, ] %*% beta)
    record(paste0("unit_diagnostic_", k), same_num(row$estimate, point, 2e-7),
           "Independent annual scaling, correct FE projection, QR and standardized contrast reproduce this point-only diagnostic.")
  }
}

checks[, stage := stage]
destination <- file.path(diagnostic_dir, paste0("wooldridge_ihs_fe_validation12_", stage))
fwrite(checks, paste0(destination, ".csv"), bom = TRUE)
write_parquet(checks, paste0(destination, ".parquet"))
print(checks[passed == FALSE])
cat(sprintf("\n%d/%d checks passed; stage=%s.\n", sum(checks$passed), nrow(checks), stage))
if (any(!checks$passed)) stop("Independent IHS/FE audit failed; inspect individual checks.")
