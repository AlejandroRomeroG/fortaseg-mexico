source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("data.table", "arrow", "fixest", "fwildclusterboot", "dqrng", "jsonlite"))
source(file.path("Codigo", "utils", "wooldridge_wild_pretrend.R"), encoding = "UTF-8")
setup_processed_dirs()
fixest::setFixest_nthreads(1)

# Exploratory single-cohort withdrawal pilot, specified before these estimates.
# W=0 means continuation of the defined 2020 package, conditional on history.
# Allocation is neither cash receipt nor execution. See the dated analysis plan.
years <- 2017:2024
pre_years <- 2017:2020
post_years <- 2021:2024
reference_year <- 2020L
B <- 9999L
seed_base <- 20261008L
base_vars <- c("log_population_2015", "marginalization_2015", "log_revenue_pc_2015")
z_vars <- c("z_population", "z_marginalization", "z_revenue")
specs <- c("conditional_intensity", "conditional_extensive_intensive",
           "heterogeneous_slopes", "heterogeneous_cohort_trend")
outcomes <- data.table(
  outcome_id = c("security_spending", "narcomenudeo"),
  outcome = c("log1p_security_public_broad_expenditure_real_2020_pc", "sesnsp_narcomenudeo_rate_100k"),
  outcome_label = c("Public security spending", "Recorded retail-drug offenses"),
  outcome_unit = c("Log points", "Records per 100,000 population")
)
fit_dir <- file.path(processed_dir, "models", "wooldridge_pilot_fits")
dir.create(fit_dir, recursive = TRUE, showWarnings = FALSE)
warning_log <- data.table(outcome_id = character(), spec_id = character(), operation = character(), warning = character())
capture_warnings <- function(expr, outcome_id, spec_id, operation) {
  withCallingHandlers(expr, warning = function(w) {
    warning_log <<- rbindlist(list(warning_log, data.table(
      outcome_id = outcome_id, spec_id = spec_id, operation = operation,
      warning = conditionMessage(w)
    )))
    # Warnings remain visible; recording is not suppression.
  })
}

input_path <- file.path(model_inputs_dir, "fiscal_adjustment_panel.parquet")
panel <- as.data.table(arrow::read_parquet(input_path))
panel[, `:=`(cvegeo = std_cvegeo_from_any(cvegeo), cve_ent = std_cve_ent(cve_ent),
             year = as.integer(year), dose = as.numeric(fortaseg_2020_loss_revenue_pre_covid_pct),
             treated = as.integer(fortaseg_received_2020))]
stopifnot(!anyNA(panel$cvegeo), !anyNA(panel$year), !anyNA(panel$cve_ent),
          !anyDuplicated(panel[, .(cvegeo, year)]))
baseline <- panel[year == 2015, .(
  cvegeo, population_2015 = as.numeric(population),
  population_source_2015 = population_source,
  marginalization_2015 = as.numeric(marginalization_index_normalized),
  revenue_2015_real_2020 = as.numeric(total_revenue_real_2020)
)]
stopifnot(!anyDuplicated(baseline$cvegeo))
baseline[, log_population_2015 := fifelse(is.finite(population_2015) & population_2015 > 0,
                                         log(population_2015), NA_real_)]
baseline[, log_revenue_pc_2015 := fifelse(
  is.finite(revenue_2015_real_2020) & revenue_2015_real_2020 >= 0 &
    is.finite(population_2015) & population_2015 > 0,
  log1p(revenue_2015_real_2020 / population_2015), NA_real_)]
baseline[, complete_x := Reduce(`&`, lapply(.SD, is.finite)), .SDcols = base_vars]
candidate <- panel[year %in% years & (treated == 1L | fortaseg_never_2016_2020 == 1L)]
meta <- unique(candidate[, .(cvegeo, cve_ent, dose, treated, fortaseg_never_2016_2020,
                            fortaseg_past_only_2016_2019)])
stopifnot(!anyDuplicated(meta$cvegeo),
          !any(meta$fortaseg_past_only_2016_2019 == 1L),
          !any(meta[treated == 0L & is.finite(dose), dose] != 0),
          !any(meta[treated == 1L & is.finite(dose), dose] <= 0))
candidate <- candidate[cvegeo %in% meta[is.finite(dose), cvegeo]]
old_collapsed <- fread(file.path(processed_dir, "models", "main_cgbs_collapsed_panel.csv"),
                       colClasses = c(cvegeo = "character", cve_ent = "character"))

build_sample <- function(info) {
  ycol <- info$outcome
  coverage <- candidate[, .(complete_y = .N == 8L && uniqueN(year) == 8L &&
                              all(years %in% year) && all(is.finite(get(ycol)))), by = cvegeo]
  ids <- coverage[complete_y == TRUE, cvegeo]
  old <- old_collapsed[outcome == ycol]
  if (!setequal(ids, old$cvegeo)) stop("CGBS IDs differ for ", ycol)
  audit <- merge(meta[is.finite(dose)], coverage, by = "cvegeo", all.x = TRUE)
  audit <- merge(audit, baseline, by = "cvegeo", all.x = TRUE)
  audit[is.na(complete_x), complete_x := FALSE]
  audit[, `:=`(outcome_id = info$outcome_id, retained = complete_y & complete_x)]
  dt <- merge(candidate[cvegeo %in% audit[retained == TRUE, cvegeo]], baseline,
              by = "cvegeo", all.x = TRUE, sort = FALSE)
  setorder(dt, cvegeo, year)
  municipal <- unique(dt[, c("cvegeo", "cve_ent", "treated", "dose", base_vars), with = FALSE])
  centers <- municipal[treated == 1L, lapply(.SD, mean), .SDcols = base_vars]
  scales <- municipal[, lapply(.SD, sd), .SDcols = base_vars]
  stopifnot(all(is.finite(unlist(scales))), all(unlist(scales) > 0))
  mean_dose <- municipal[treated == 1L, mean(dose)]
  for (j in seq_along(base_vars)) dt[, (z_vars[j]) := (get(base_vars[j]) - centers[[j]]) / scales[[j]]]
  dt[, `:=`(intensity = treated * (dose - mean_dose), state_year = paste(cve_ent, year, sep = "_"))]
  reconstructed <- candidate[cvegeo %in% ids, .(
    pre_outcome = mean(get(ycol)[year %in% pre_years]),
    post_outcome = mean(get(ycol)[year %in% post_years])
  ), by = cvegeo]
  comp <- merge(reconstructed, old[, .(cvegeo, pre_old = pre_outcome, post_old = post_outcome)], by = "cvegeo")
  stopifnot(nrow(comp) == nrow(old), max(abs(comp$pre_outcome - comp$pre_old)) < 1e-9,
            max(abs(comp$post_outcome - comp$post_old)) < 1e-9)
  list(data = dt, audit = audit, centers = centers, scales = scales,
       mean_dose = mean_dose, cgbs_n = length(ids), cgbs_treated = sum(old$treated))
}

support_audit <- function(dt, info) {
  units <- unique(dt[, c("cvegeo", "cve_ent", "treated", "dose", base_vars, z_vars), with = FALSE])
  state_rows <- units[, .(municipalities = .N, recipients = sum(treated), controls = sum(1L - treated)), by = cve_ent]
  state_rows[, outcome_id := info$outcome_id]
  out <- list()
  for (v in base_vars) {
    control <- units[treated == 0L, get(v)]
    recipients <- units[treated == 1L, get(v)]
    bounds <- quantile(control, c(0, .05, .95, 1), names = FALSE)
    ranges <- units[treated == 0L, .(low = min(get(v)), high = max(get(v))), by = cve_ent]
    local <- merge(units[treated == 1L, .(cvegeo, cve_ent, value = get(v))], ranges,
                   by = "cve_ent", all.x = TRUE)
    out[[v]] <- data.table(outcome_id = info$outcome_id, covariate = v,
      control_min = bounds[1], control_p05 = bounds[2], control_p95 = bounds[3], control_max = bounds[4],
      treated_min = min(recipients), treated_max = max(recipients),
      treated_median = median(recipients), control_median = median(control),
      treated_outside_control_range = sum(recipients < bounds[1] | recipients > bounds[4]),
      treated_outside_control_p05_p95 = sum(recipients < bounds[2] | recipients > bounds[3]),
      treated_without_state_controls = sum(is.na(local$low)),
      treated_outside_state_control_range = sum(local$value < local$low | local$value > local$high, na.rm = TRUE),
      dose_covariate_correlation_treated = cor(units[treated == 1L, dose], recipients))
  }
  list(covariates = rbindlist(out), states = state_rows)
}

build_design <- function(dt, spec) {
  dt <- copy(dt)
  basis <- if (spec == "conditional_intensity") "dose" else c("treated", "intensity")
  if (spec %in% c("heterogeneous_slopes", "heterogeneous_cohort_trend")) {
    for (b in c("treated", "intensity")) for (z in z_vars) {
      name <- paste(b, z, sep = "_")
      dt[, (name) := get(b) * get(z)]
      basis <- c(basis, name)
    }
  }
  term_meta <- list()
  add_terms <- function(vars, use_years, role) {
    for (v in vars) for (yr in use_years) {
      name <- paste0(role, "_", v, "_y", yr)
      dt[, (name) := get(v) * as.integer(year == yr)]
      term_meta[[length(term_meta) + 1L]] <<- data.table(term = name, basis = v, year = yr, role = role)
    }
  }
  effect_years <- if (spec == "heterogeneous_cohort_trend") post_years else setdiff(years, reference_year)
  add_terms(basis, effect_years, "effect")
  add_terms(z_vars, setdiff(years, reference_year), "control")
  if (spec == "heterogeneous_cohort_trend") {
    dt[, cohort_trend := treated * (year - reference_year)]
    term_meta[[length(term_meta) + 1L]] <- data.table(term = "cohort_trend", basis = "treated", year = NA_integer_, role = "trend")
  }
  terms <- rbindlist(term_meta)
  units <- unique(dt[, unique(c("cvegeo", "treated", basis)), with = FALSE])
  weights <- units[treated == 1L, lapply(.SD, mean), .SDcols = basis]
  C <- matrix(0, length(effect_years), nrow(terms), dimnames = list(as.character(effect_years), terms$term))
  for (yr in effect_years) for (b in basis) {
    C[as.character(yr), paste0("effect_", b, "_y", yr)] <- weights[[b]]
  }
  C <- rbind(C, post_average_vs_2020 = colSums(C[as.character(post_years), , drop = FALSE]) / 4)
  if (spec != "heterogeneous_cohort_trend") {
    C <- rbind(C, post_minus_pre = C["post_average_vs_2020", ] -
                 colSums(C[as.character(2017:2019), , drop = FALSE]) / 4)
  }
  list(data = dt, terms = terms, basis = basis, weights = weights, contrasts = C)
}

estimate_spec <- function(sample, info, spec, seed) {
  design <- build_design(sample$data, spec)
  dt <- design$data
  formula <- as.formula(paste(info$outcome, "~", paste(design$terms$term, collapse = " + "), "| cvegeo + state_year"))
  fit <- capture_warnings(fixest::feols(formula, data = dt, vcov = ~cve_ent,
    ssc = fixest::ssc(adj = FALSE, cluster.adj = TRUE, fixef.K = "none", t.df = "min"),
    fixef.rm = "none", demeaned = TRUE, nthreads = 1), info$outcome_id, spec, "feols")
  if (nobs(fit) != nrow(dt) || length(coef(fit)) != nrow(design$terms)) {
    stop("Model changed the declared sample or dropped regressors: ", info$outcome_id, "/", spec)
  }
  X <- fit$X_demeaned
  y <- fit$y_demeaned
  stopifnot(identical(colnames(X), names(coef(fit))))
  boot_data <- as.data.frame(X)
  boot_data$y <- y
  boot_data$cve_ent <- dt$cve_ent
  fwl <- lm(as.formula(paste("y ~ 0 +", paste(colnames(X), collapse = " + "))), data = boot_data)
  stopifnot(max(abs(coef(fwl) - coef(fit))) < 1e-7,
            max(abs(residuals(fwl) - residuals(fit))) < 1e-7)
  H <- solve(crossprod(X))
  groups <- split(seq_len(nrow(dt)), dt$cve_ent)
  scores <- do.call(rbind, lapply(groups, function(idx) colSums(X[idx, , drop = FALSE] * residuals(fwl)[idx])))
  G <- length(groups)
  V <- G / (G - 1) * H %*% crossprod(scores) %*% H
  stopifnot(max(abs(V - vcov(fit))) / max(abs(V)) < 1e-6)
  results <- list()
  boot_objects <- list()
  C <- design$contrasts
  for (j in seq_len(nrow(C))) {
    name <- rownames(C)[j]
    contrast <- C[j, ]
    nonzero <- abs(contrast) > 1e-14
    set.seed(seed + j)
    dqrng::dqset.seed(seed + j)
    message(info$outcome_id, " / ", spec, " / ", name)
    boot <- capture_warnings(fwildclusterboot::boottest(fwl,
      param = names(contrast)[nonzero], R = contrast[nonzero], r = 0,
      clustid = "cve_ent", B = B, type = "webb", impose_null = TRUE,
      bootstrap_type = "fnw11", engine = "R", conf_int = TRUE,
      maxiter = 30L, tol = 1e-6, nthreads = 1,
      ssc = fwildclusterboot::boot_ssc(adj = FALSE, cluster.adj = TRUE, fixef.K = "none")),
      info$outcome_id, spec, paste0("boottest_", name))
    ci <- as.numeric(confint(boot))
    estimate <- as.numeric(contrast %*% coef(fit))
    se <- sqrt(as.numeric(contrast %*% V %*% contrast))
    if (length(ci) != 2L || any(!is.finite(ci))) stop("Bootstrap interval failed: ", name)
    stopifnot(abs(estimate - boot$point_estimate) < 1e-6, boot$N == nrow(dt))
    results[[j]] <- data.table(outcome_id = info$outcome_id, outcome = info$outcome,
      outcome_label = info$outcome_label, outcome_unit = info$outcome_unit,
      spec_id = spec, primary_spec = spec == "heterogeneous_slopes", contrast = name,
      event_year = if (grepl("^[0-9]{4}$", name)) as.integer(name) else NA_integer_,
      estimate = estimate, state_cluster_se = se,
      state_cluster_p = 2 * pt(-abs(estimate / se), df = G - 1),
      state_cluster_ci_low = estimate - qt(.975, G - 1) * se,
      state_cluster_ci_high = estimate + qt(.975, G - 1) * se,
      wild_p = as.numeric(fwildclusterboot::pval(boot)),
      wild_ci_low = ci[1], wild_ci_high = ci[2], B = B, seed = seed + j,
      municipalities = uniqueN(dt$cvegeo), recipients = uniqueN(dt[treated == 1L, cvegeo]),
      nobs = nrow(dt), states = G, reference_year = reference_year,
      status = "estimated")
    boot_objects[[name]] <- boot
  }
  pretests <- list()
  if (spec != "heterogeneous_cohort_trend") {
    restrictions <- list(mean_recipient_leads = C[as.character(2017:2019), , drop = FALSE])
    pre_names <- design$terms[role == "effect" & year < 2020, term]
    joint <- matrix(0, length(pre_names), ncol(X), dimnames = list(pre_names, colnames(X)))
    joint[cbind(seq_along(pre_names), match(pre_names, colnames(X)))] <- 1
    restrictions$all_exposure_leads <- joint
    for (j in seq_along(restrictions)) {
      # Restricted studentized max-t; full X retained after absorbing nested FE.
      test <- wooldridge_wild_pretrend(X = X, y = y, cluster = dt$cve_ent,
        C = restrictions[[j]], B = B, seed = seed + 100L + j)
      pretests[[j]] <- data.table(outcome_id = info$outcome_id, spec_id = spec,
        test = names(restrictions)[j], statistic = test$max_t, wild_p = test$p_value,
        restrictions = nrow(restrictions[[j]]), B = B, seed = seed + 100L + j,
        status = test$status, detail = if (test$status == "failed") test$failure_message else test$method)
      boot_objects[[paste0("pretrend_", names(restrictions)[j])]] <- test
    }
  } else {
    pretests[[1]] <- data.table(outcome_id = info$outcome_id, spec_id = spec,
      test = "pretrend_not_tested", statistic = NA_real_, wild_p = NA_real_,
      restrictions = 0L, B = B, seed = NA_integer_, status = "not_applicable",
      detail = "Pre-period linear cohort trend imposed; no saturated leads.")
  }
  list(data = dt, fit = fit, lm = fwl, design = design, contrast_matrix = C,
       covariance = V, results = rbindlist(results), pretests = rbindlist(pretests),
       boots = boot_objects, seed = seed, B = B,
       fit_diagnostics = data.table(outcome_id = info$outcome_id, spec_id = spec,
         regressors = ncol(X), rank = qr(X)$rank, condition_number = kappa(X, exact = TRUE),
         fwl_coefficient_max_error = max(abs(coef(fit) - coef(fwl))),
         fwl_residual_max_error = max(abs(residuals(fit) - residuals(fwl))),
         crv1_relative_error = max(abs(V - vcov(fit))) / max(abs(V))))
}

samples <- lapply(seq_len(nrow(outcomes)), function(i) build_sample(outcomes[i]))
names(samples) <- outcomes$outcome_id
audits <- rbindlist(lapply(samples, `[[`, "audit"), fill = TRUE)
summaries <- rbindlist(lapply(seq_len(nrow(outcomes)), function(i) {
  info <- outcomes[i]; s <- samples[[i]]; units <- unique(s$data[, .(cvegeo, cve_ent, treated, dose)])
  data.table(outcome_id = info$outcome_id, cgbs_municipalities = s$cgbs_n,
    cgbs_recipients = s$cgbs_treated, retained_municipalities = nrow(units),
    retained_recipients = sum(units$treated), retained_controls = sum(1L - units$treated),
    excluded_missing_x = s$cgbs_n - nrow(units), excluded_recipients_missing_x = s$cgbs_treated - sum(units$treated),
    nobs = nrow(s$data), states = uniqueN(units$cve_ent), mean_positive_dose = s$mean_dose,
    pre_window = "2017-2020", post_window = "2021-2024", covariate_year = 2015L)
}))
support <- lapply(seq_len(nrow(outcomes)), function(i) support_audit(samples[[i]]$data, outcomes[i]))
centering <- rbindlist(lapply(seq_len(nrow(outcomes)), function(i) data.table(
  outcome_id = outcomes$outcome_id[i], variable = base_vars, z_variable = z_vars,
  treated_center = as.numeric(samples[[i]]$centers[1]), sample_sd = as.numeric(samples[[i]]$scales[1]))))
write_tabular(audits, "models/wooldridge_pilot_sample_membership")
write_tabular(summaries, "models/wooldridge_pilot_sample_summary")
write_tabular(centering, "models/wooldridge_pilot_centering")
write_tabular(rbindlist(lapply(support, `[[`, "covariates")), "models/wooldridge_pilot_covariate_support")
write_tabular(rbindlist(lapply(support, `[[`, "states")), "models/wooldridge_pilot_state_support")

signature_files <- c(input_path, file.path(root, "Codigo/04_analysis/69_wooldridge_heterogeneous_slopes_pilot.R"),
  file.path(root, "Codigo/utils/wooldridge_wild_pretrend.R"),
  file.path(root, "Datos/metadata/wooldridge_pilot_analysis_plan_2026_10_08.md"))
versions <- vapply(c("data.table", "arrow", "fixest", "fwildclusterboot", "dqrng"),
                   function(p) as.character(packageVersion(p)), character(1))
signature <- list(md5 = tools::md5sum(signature_files), versions = versions, B = B, seed = seed_base)
args <- commandArgs(trailingOnly = TRUE)
requested <- sub("^--outcome=", "", args[grepl("^--outcome=", args)])
if (length(requested) && !all(requested %in% outcomes$outcome_id)) stop("Unknown requested outcome")
run_ids <- if (length(requested)) requested else outcomes$outcome_id
for (i in seq_len(nrow(outcomes))) {
  info <- outcomes[i]
  if (!info$outcome_id %in% run_ids) next
  for (j in seq_along(specs)) {
    path <- file.path(fit_dir, paste0(info$outcome_id, "_", specs[j], ".rds"))
    cached <- if (file.exists(path)) readRDS(path) else NULL
    if (!is.null(cached) && identical(cached$signature, signature)) {
      message("Reuse ", basename(path))
      next
    }
    bundle <- estimate_spec(samples[[i]], info, specs[j], seed_base + i * 1000L + j * 100L)
    bundle$signature <- signature
    bundle$warnings <- copy(warning_log[outcome_id == info$outcome_id & spec_id == specs[j]])
    saveRDS(bundle, path)
  }
}
paths <- unlist(lapply(outcomes$outcome_id, function(id) file.path(fit_dir, paste0(id, "_", specs, ".rds"))))
if (!all(file.exists(paths))) {
  message("Outcome subset completed; run the remaining outcome before aggregation.")
} else {
  bundles <- lapply(paths, readRDS)
  if (!all(vapply(bundles, function(b) identical(b$signature, signature), logical(1)))) {
    stop("Mixed checkpoint signatures; rerun all requested outcomes.")
  }
  estimates <- rbindlist(lapply(bundles, `[[`, "results"))
  estimates[, holm_two_outcomes := p.adjust(wild_p, "holm"), by = .(spec_id, contrast)]
  estimates[, holm_all_summaries := NA_real_]
  estimates[is.na(event_year), holm_all_summaries := p.adjust(wild_p, "holm")]
  tests <- rbindlist(lapply(bundles, `[[`, "pretests"))
  write_tabular(estimates, "models/wooldridge_pilot_estimates")
  write_tabular(tests, "models/wooldridge_pilot_pretrend_tests")
  write_tabular(rbindlist(lapply(bundles, `[[`, "fit_diagnostics")), "models/wooldridge_pilot_fit_diagnostics")
  coefficients <- rbindlist(lapply(bundles, function(b) {
    dt <- copy(b$design$terms)
    dt[, `:=`(outcome_id = b$results$outcome_id[1], spec_id = b$results$spec_id[1],
              estimate = unname(coef(b$fit)), state_cluster_se = sqrt(diag(b$covariance)))]
    dt
  }))
  write_tabular(coefficients, "models/wooldridge_pilot_coefficients")
  write_tabular(rbindlist(lapply(bundles, `[[`, "warnings")), "models/wooldridge_pilot_warnings")
  jsonlite::write_json(list(signature = signature, R = R.version.string,
    session = capture.output(sessionInfo()), years = years, reference = reference_year,
    covariates = base_vars, covariate_year = 2015L, specs = specs,
    inference = "State WCR Webb, 9999, inverted CI; CRV1 G/(G-1), no N/K adjustment",
    plan = "Datos/metadata/wooldridge_pilot_analysis_plan_2026_10_08.md"),
    file.path(root, "Datos/metadata/wooldridge_pilot_runtime_2026_10_08.json"), pretty = TRUE, auto_unbox = TRUE)
}
