source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("data.table", "arrow", "fixest", "fwildclusterboot", "dqrng", "contdid", "rdrobust", "jsonlite", "digest"))
source(file.path("Codigo", "utils", "wooldridge_wild_pretrend.R"), encoding = "UTF-8")
fixest::setFixest_nthreads(1)
out <- file.path(processed_dir, "models", "veb_fortaseg_2026_10_26")
fit_dir <- file.path(out, "fits")
dir.create(fit_dir, recursive = TRUE, showWarnings = FALSE)
input <- file.path(model_inputs_dir, "veb_fortaseg_exploratory_panel.parquet")
plan <- file.path(root, "Datos/metadata/veb_fortaseg_model_extension_plan_2026_10_26.md")
script <- file.path(root, "Codigo/04_analysis/81_veb_fortaseg_exploratory_models.R")
paths <- c(input, plan, script, file.path(root, "Codigo/utils/wooldridge_wild_pretrend.R"))
B <- 9999L
seed_base <- 20261026L
years <- 2018:2024
pre_years <- 2018:2020
post_years <- 2021:2024
reference_year <- 2020L
outcomes <- c("mayor_attacks", "mayor_murders", "all_political_events", "mayor_attacks_any_category")
specs <- c("conditional_intensity", "conditional_extensive_intensive", "heterogeneous_slopes", "heterogeneous_cohort_trend")
base_vars <- c("log_population_2015", "marginalization_2015", "log_revenue_pc_2015")
z_vars <- c("z_population", "z_marginalization", "z_revenue")
signature <- list(sha256 = setNames(vapply(paths, function(p) digest::digest(file = p, algo = "sha256"), character(1)), paths),
  B = B, seed_base = seed_base, versions = setNames(vapply(c("fixest", "contdid", "rdrobust", "fwildclusterboot"),
    function(p) as.character(packageVersion(p)), character(1)), c("fixest", "contdid", "rdrobust", "fwildclusterboot")))
args <- commandArgs(trailingOnly = TRUE)
requested <- sub("^--outcome=", "", grep("^--outcome=", args, value = TRUE))
stopifnot(length(requested) <= 1L, !length(requested) || requested %in% outcomes)

protected <- jsonlite::read_json(file.path(out, "protected_files_sha256.json"), simplifyVector = TRUE)
check_protected <- function() stopifnot(all(vapply(names(protected), function(p)
  identical(digest::digest(file = file.path(root, p), algo = "sha256"), unname(protected[[p]])), logical(1))))
check_protected()

if ("--summarize" %in% args) {
  files <- file.path(fit_dir, paste0(outcomes, ".rds"))
  stopifnot(all(file.exists(files)))
  bundles <- lapply(files, readRDS)
  stopifnot(all(vapply(bundles, function(b) identical(b$signature, signature), logical(1))))
  estimates <- rbindlist(lapply(bundles, `[[`, "results"), fill = TRUE)
  estimates[, p_for_adjustment := p_value]
  # A failed wild test stays unavailable; do not silently substitute another
  # inference method for a predeclared OLS summary test.
  estimates[family %in% c("Wooldridge", "binary_DiD") & is.na(event_year), p_for_adjustment := wild_p]
  estimates[!status %in% c("estimated", "estimated_sparse_event_support"), p_for_adjustment := NA_real_]
  estimates[, p_holm_outcomes := p.adjust(p_for_adjustment, "holm", n = length(outcomes)),
    by = .(family, spec_id, contrast)]
  estimates[, primary_test := (family == "Wooldridge" & spec_id == "heterogeneous_slopes" & contrast == "post_minus_pre") |
    (family == "CGBS_CCK" & contrast == "post_minus_pre") |
    (family == "RD" & spec_id == "h30000" & contrast == "withdrawal_short")]
  estimates[, p_holm_primary_12 := NA_real_]
  estimates[primary_test == TRUE, p_holm_primary_12 := p.adjust(p_for_adjustment, "holm", n = 12L)]
  estimates[, p_holm_all_summaries := NA_real_]
  estimates[is.na(event_year) & is.finite(p_for_adjustment),
    p_holm_all_summaries := p.adjust(p_for_adjustment, "holm")]
  fwrite(estimates, file.path(out, "all_estimates.csv"), na = "NA")
  fwrite(estimates[primary_test == TRUE], file.path(out, "reference_estimates.csv"), na = "NA")
  for (name in c("pretests", "warnings", "failures", "support", "curves")) {
    tab <- rbindlist(lapply(bundles, `[[`, name), fill = TRUE)
    if (ncol(tab)) fwrite(tab, file.path(out, paste0(name, ".csv")), na = "NA")
  }
  jsonlite::write_json(list(signature = signature, outcomes = outcomes, fits = length(bundles),
    estimates = nrow(estimates), reference_estimates = nrow(estimates[primary_test == TRUE]),
    failure_records = sum(vapply(bundles, function(b) nrow(b$failures), integer(1))),
    protected_files_unchanged = TRUE), file.path(out, "model_summary.json"), auto_unbox = TRUE, pretty = TRUE)
  writeLines(capture.output(sessionInfo()), file.path(out, "sessionInfo.txt"))
  check_protected()
  print(estimates[primary_test == TRUE, .(outcome, family, estimate, ci_low, ci_high, p_value, wild_p, p_holm_primary_12)])
  quit(save = "no")
}
stopifnot(length(requested) == 1L)
outcome <- requested[[1]]
target <- file.path(fit_dir, paste0(outcome, ".rds"))
if (file.exists(target)) {
  cached <- readRDS(target)
  if (identical(cached$signature, signature)) { message("Reuse ", outcome); quit(save = "no") }
}
seed <- seed_base + match(outcome, outcomes) * 10000L
panel <- as.data.table(arrow::read_parquet(input))
dt <- copy(panel[included_fe == TRUE & primary_window == TRUE])
stopifnot(uniqueN(dt$cvegeo) == 1970L, nrow(dt) == 1970L * length(years),
  !anyDuplicated(dt[, .(cvegeo, year)]), all(dt$year %in% years),
  all(dt$past_only == 0L), all(dt$cve_ent != "09"))
units <- unique(dt[, c("cvegeo", "cve_ent", "treated", "dose", base_vars), with = FALSE])
centers <- units[treated == 1L, lapply(.SD, mean), .SDcols = base_vars]
scales <- units[, lapply(.SD, sd), .SDcols = base_vars]
mean_dose <- units[treated == 1L, mean(dose)]
for (j in seq_along(base_vars)) dt[, (z_vars[j]) := (get(base_vars[j]) - centers[[j]]) / scales[[j]]]
dt[, `:=`(intensity = treated * (dose - mean_dose), y = as.numeric(get(outcome)))]
warnings_seen <- data.table(outcome = character(), operation = character(), warning = character())
failures <- data.table(outcome = character(), operation = character(), error = character())
operation <- ""
attempt <- function(label, expression) {
  operation <<- label
  tryCatch(withCallingHandlers(expression, warning = function(w) {
    warnings_seen <<- rbind(warnings_seen, data.table(outcome = outcome, operation = label, warning = conditionMessage(w)))
  }), error = function(e) {
    failures <<- rbind(failures, data.table(outcome = outcome, operation = label, error = conditionMessage(e)))
    message("FAILED ", outcome, "/", label, ": ", conditionMessage(e))
    NULL
  })
}
results <- list(); fit_objects <- list(); pretests <- list(); curves <- list()
support <- dt[, .(municipalities = uniqueN(cvegeo), events = sum(y),
  municipalities_with_event = uniqueN(cvegeo[y > 0]), states_with_event = uniqueN(cve_ent[y > 0])), by = .(treated, year)]
support[, outcome := outcome]
ssc <- fixest::ssc(adj = FALSE, cluster.adj = TRUE, fixef.K = "none", t.df = "min")

design <- function(spec) {
  d <- copy(dt)
  basis <- if (spec == "conditional_intensity") "dose" else c("treated", "intensity")
  if (spec %in% c("heterogeneous_slopes", "heterogeneous_cohort_trend")) for (b in c("treated", "intensity")) for (z in z_vars) {
    name <- paste(b, z, sep = "_")
    d[, (name) := get(b) * get(z)]
    basis <- c(basis, name)
  }
  terms <- list()
  add <- function(vars, yrs, role) for (v in vars) for (yr in yrs) {
    name <- paste0(role, "_", v, "_y", yr)
    d[, (name) := get(v) * as.integer(year == yr)]
    terms[[length(terms) + 1L]] <<- data.table(term = name, basis = v, year = yr, role = role)
  }
  effect_years <- if (spec == "heterogeneous_cohort_trend") post_years else setdiff(years, reference_year)
  add(basis, effect_years, "effect")
  add(z_vars, setdiff(years, reference_year), "control")
  if (spec == "heterogeneous_cohort_trend") {
    d[, cohort_trend := treated * (year - reference_year)]
    terms[[length(terms) + 1L]] <- data.table(term = "cohort_trend", basis = "treated", year = NA_integer_, role = "trend")
  }
  terms <- rbindlist(terms)
  u <- unique(d[, unique(c("cvegeo", "treated", basis)), with = FALSE])
  weights <- u[treated == 1L, lapply(.SD, mean), .SDcols = basis]
  C <- matrix(0, length(effect_years), nrow(terms), dimnames = list(as.character(effect_years), terms$term))
  for (yr in effect_years) for (b in basis) C[as.character(yr), paste0("effect_", b, "_y", yr)] <- weights[[b]]
  C <- rbind(C, post_average_vs_2020 = colMeans(C[as.character(post_years), , drop = FALSE]))
  if (spec != "heterogeneous_cohort_trend") C <- rbind(C,
    post_minus_pre = C["post_average_vs_2020", ] - colSums(C[as.character(setdiff(pre_years, reference_year)), , drop = FALSE]) / length(pre_years))
  list(data = d, terms = terms, contrasts = C)
}
wild_test <- function(fwl, contrast, boot_seed) {
  active <- abs(contrast) > 1e-14
  set.seed(boot_seed); dqrng::dqset.seed(boot_seed)
  fwildclusterboot::boottest(fwl, param = names(contrast)[active], R = contrast[active], r = 0,
    clustid = "cve_ent", B = B, type = "webb", impose_null = TRUE, bootstrap_type = "fnw11",
    engine = "R", conf_int = FALSE, nthreads = 1,
    ssc = fwildclusterboot::boot_ssc(adj = FALSE, cluster.adj = TRUE, fixef.K = "none"))
}
contrast_row <- function(fit, C, contrast, family, spec_id, boot = NULL, n = nrow(dt), ids = uniqueN(dt$cvegeo)) {
  beta <- coef(fit); V <- vcov(fit)
  estimate <- as.numeric(C %*% beta)
  se <- sqrt(as.numeric(C %*% V %*% C))
  G <- uniqueN(dt$cve_ent)
  data.table(outcome = outcome, family = family, spec_id = spec_id, contrast = contrast,
    event_year = if (grepl("^[0-9]{4}$", contrast)) as.integer(contrast) else NA_integer_,
    estimate = estimate, std_error = se, ci_low = estimate - qt(.975, G - 1L) * se,
    ci_high = estimate + qt(.975, G - 1L) * se, p_value = 2 * pt(-abs(estimate / se), G - 1L),
    wild_p = if (is.null(boot)) NA_real_ else as.numeric(fwildclusterboot::pval(boot)),
    bootstrap_status = if (is.null(boot)) "not_available_or_not_requested" else "estimated",
    nobs = n, municipalities = ids, recipients = sum(units$treated), states = G,
    unit = "recorded_events_per_municipality_year", status = "estimated")
}

for (j in seq_along(specs)) {
  spec <- specs[j]
  bundle <- attempt(paste0("Wooldridge/", spec), {
    de <- design(spec); d <- de$data
    fit <- fixest::feols(as.formula(paste("y ~", paste(de$terms$term, collapse = " + "), "| cvegeo + state_year")),
      data = d, vcov = ~cve_ent, ssc = ssc, fixef.rm = "none", demeaned = TRUE, nthreads = 1)
    stopifnot(nobs(fit) == nrow(d), identical(names(coef(fit)), de$terms$term))
    X <- fit$X_demeaned; y <- fit$y_demeaned
    bd <- as.data.frame(X); bd$y <- y; bd$cve_ent <- d$cve_ent
    fwl <- lm(as.formula(paste("y ~ 0 +", paste(colnames(X), collapse = " + "))), data = bd)
    stopifnot(max(abs(coef(fwl) - coef(fit))) < 1e-7, max(abs(residuals(fwl) - residuals(fit))) < 1e-7)
    boot_objects <- list()
    for (k in seq_len(nrow(de$contrasts))) {
      name <- rownames(de$contrasts)[k]
      C <- de$contrasts[k, ]
      boot <- if (grepl("^post_", name)) attempt(paste(spec, name, "wild", sep = "/"),
        wild_test(fwl, C, seed + j * 100L + k)) else NULL
      results[[length(results) + 1L]] <- contrast_row(fit, C, name, "Wooldridge", spec, boot)
      if (!is.null(boot)) boot_objects[[name]] <- boot
    }
    if (spec != "heterogeneous_cohort_trend") {
      leads <- as.character(setdiff(pre_years, reference_year))
      effect_terms <- de$terms[role == "effect" & year < reference_year, term]
      all_leads <- matrix(0, length(effect_terms), ncol(X), dimnames = list(effect_terms, colnames(X)))
      all_leads[cbind(seq_along(effect_terms), match(effect_terms, colnames(X)))] <- 1
      restrictions <- list(mean_recipient_leads = de$contrasts[leads, , drop = FALSE], all_exposure_leads = all_leads)
      for (k in seq_along(restrictions)) {
        b <- wooldridge_wild_pretrend(X, y, d$cve_ent, restrictions[[k]], B = B, seed = seed + j * 100L + 50L + k)
        pretests[[length(pretests) + 1L]] <- data.table(outcome = outcome, family = "Wooldridge", spec_id = spec,
          test = names(restrictions)[k], restrictions = nrow(restrictions[[k]]), wild_p = b$p_value,
          statistic = b$max_t, status = b$status, detail = b$failure_message, B = B, seed = b$seed)
        boot_objects[[paste0("pre_", names(restrictions)[k])]] <- b
      }
    }
    list(fit = fit, fwl = fwl, contrasts = de$contrasts, terms = de$terms,
      X = X, y = y, municipality = d$cvegeo, year = d$year, state = d$cve_ent, boots = boot_objects)
  })
  fit_objects[[paste0("Wooldridge_", spec)]] <- bundle
  message("Finished ", outcome, " / ", spec)
}

# Same pre/post population as the conditional models; CGBS itself is unconditional.
cgbs <- attempt("CGBS_CCK", {
  collapsed <- dt[, .(pre = mean(y[year %in% pre_years]), post = mean(y[year %in% post_years])),
    by = .(cvegeo, cve_ent, dose, treated)]
  collapsed[, `:=`(id = .I, delta = post - pre)]
  two <- rbind(collapsed[, .(id, period = 1L, G = fifelse(treated == 1L, 2L, 0L), D = dose, Y = pre)],
    collapsed[, .(id, period = 2L, G = fifelse(treated == 1L, 2L, 0L), D = dose, Y = post)])
  setorder(two, id, period)
  set.seed(seed + 1000L)
  fit <- contdid::cont_did(yname = "Y", tname = "period", idname = "id", dname = "D", gname = "G",
    data = as.data.frame(two), target_parameter = "level", aggregation = "dose", treatment_type = "continuous",
    dose_est_method = "cck", control_group = "nevertreated", alp = .05, biters = 999L, cband = TRUE)
  sm <- summary(fit)
  oracle <- collapsed[treated == 1L, mean(delta)] - collapsed[treated == 0L, mean(delta)]
  stopifnot(is.finite(sm$overall_att), abs(sm$overall_att - oracle) < 1e-8)
  se <- as.numeric(sm$overall_att_se)
  results[[length(results) + 1L]] <- data.table(outcome = outcome, family = "CGBS_CCK", spec_id = "unconditional_common_sample",
    contrast = "post_minus_pre", event_year = NA_integer_, estimate = as.numeric(sm$overall_att), std_error = se,
    ci_low = sm$overall_att - qnorm(.975) * se, ci_high = sm$overall_att + qnorm(.975) * se,
    p_value = 2 * pnorm(-abs(sm$overall_att / se)), wild_p = NA_real_,
    bootstrap_status = "package_dose_curve_999_draws_overall_IF_se", nobs = nrow(two), municipalities = nrow(collapsed),
    recipients = sum(collapsed$treated), states = uniqueN(collapsed$cve_ent),
    unit = "recorded_events_per_municipality_year", oracle_discrepancy = sm$overall_att - oracle, status = "estimated")
  curves[[1L]] <- data.table(outcome = outcome, dose = as.numeric(sm$dose), estimate = as.numeric(sm$att.d),
    std_error = as.numeric(sm$att.d_se), uniform_critical_value = as.numeric(sm$att.d_crit.val))
  list(fit = fit, collapsed = collapsed, two_period = two, summary = sm)
})
fit_objects$CGBS <- cgbs

# Count-model and binary-DiD checks. Their sample and estimand are recorded.
for (end_year in c(2024L, 2025L)) attempt(paste0("binary_DiD_", end_year), {
  d <- copy(panel[included_fe == TRUE & year <= end_year])
  d[, `:=`(y = as.numeric(get(outcome)), post_treated = post * treated)]
  for (k in seq_along(base_vars)) d[, (z_vars[k]) := (get(base_vars[k]) - centers[[k]]) / scales[[k]]]
  ctrl <- character()
  for (z in z_vars) for (yr in setdiff(2018:end_year, reference_year)) {
    name <- paste0("control_", z, "_y", yr); d[, (name) := get(z) * as.integer(year == yr)]; ctrl <- c(ctrl, name)
  }
  rhs <- c("post_treated", ctrl)
  form <- as.formula(paste("y ~", paste(rhs, collapse = " + "), "| cvegeo + state_year"))
  fit <- fixest::feols(form, data = d, vcov = ~cve_ent, ssc = ssc, fixef.rm = "none", demeaned = TRUE, nthreads = 1)
  X <- fit$X_demeaned; bd <- as.data.frame(X); bd$y <- fit$y_demeaned; bd$cve_ent <- d$cve_ent
  fwl <- lm(as.formula(paste("y ~ 0 +", paste(colnames(X), collapse = " + "))), data = bd)
  C <- setNames(as.numeric(names(coef(fit)) == "post_treated"), names(coef(fit)))
  boot <- attempt(paste0("binary_DiD_wild_", end_year), wild_test(fwl, C, seed + end_year))
  results[[length(results) + 1L]] <- contrast_row(fit, C, "post_minus_pre", "binary_DiD",
    paste0("municipality_state_year_through_", end_year), boot, nrow(d), uniqueN(d$cvegeo))
  fit_objects[[paste0("binary_DiD_", end_year)]] <- list(fit = fit, fwl = fwl, boot = boot,
    X = X, y = fit$y_demeaned, municipality = d$cvegeo, year = d$year, state = d$cve_ent)
  if (end_year == 2024L) {
    d[, post_intensity := post * treated * (dose - mean_dose)]
    separated_treatment <- d[post_treated > 0, sum(y)] == 0L
    if (separated_treatment) {
      failures <<- rbind(failures, data.table(outcome = outcome, operation = "PPML",
        error = "No finite treatment coefficient: every exposed post-treatment observation has zero recorded events (separation)."))
    } else {
      pois <- attempt("PPML", fixest::fepois(as.formula(paste("y ~", paste(c("post_treated", "post_intensity", ctrl), collapse = " + "),
        "| cvegeo + state_year")), data = d, vcov = ~cve_ent, ssc = ssc, nthreads = 1))
      if (!is.null(pois)) {
        fit_objects$PPML <- pois
        converged <- isTRUE(pois$convStatus)
        if (!converged) failures <<- rbind(failures, data.table(outcome = outcome, operation = "PPML_convergence",
          error = "PPML did not converge. Numerical coefficients are retained as raw diagnostics, without inferential estimates."))
        missing_terms <- setdiff(c("post_treated", "post_intensity"), names(coef(pois)))
        if (length(missing_terms)) failures <<- rbind(failures, data.table(outcome = outcome, operation = "PPML_target_collinearity",
          error = paste("Unidentified target regressors removed by the estimator:", paste(missing_terms, collapse = ", "))))
        for (term in intersect(c("post_treated", "post_intensity"), names(coef(pois)))) {
          b <- coef(pois)[[term]]; se <- sqrt(vcov(pois)[term, term])
          results[[length(results) + 1L]] <- data.table(outcome = outcome, family = "PPML", spec_id = "extensive_intensive",
            contrast = term, event_year = NA_integer_, estimate = if (converged) b else NA_real_,
            std_error = if (converged) se else NA_real_, raw_estimate = b, raw_std_error = se,
            ci_low = if (converged) b - qnorm(.975) * se else NA_real_,
            ci_high = if (converged) b + qnorm(.975) * se else NA_real_,
            p_value = if (converged) 2 * pnorm(-abs(b / se)) else NA_real_, wild_p = NA_real_, bootstrap_status = "not_requested",
            nobs = nobs(pois), municipalities = if (!is.null(pois$fixef_id)) uniqueN(pois$fixef_id$cvegeo) else NA_integer_,
            input_observations = nrow(d), observations_removed = nrow(d) - nobs(pois),
            recipients = NA_integer_, states = NA_integer_, unit = "log_conditional_count_ratio",
            nuisance_collinear_terms = paste(pois$collin.var, collapse = "; "),
            converged = converged, status = if (converged) "estimated" else "not_converged")
        }
      }
    }
  }
})

rd_fit <- function(d, score, h, cluster_state = FALSE, contrast = "withdrawal_short") {
  x <- d[[paste0("running_", score)]]
  a <- list(y = d$change, x = x, c = 0, p = 1L, q = 2L, kernel = "triangular", vce = "nn", masspoints = "adjust", h = c(h, h), b = c(1.5 * h, 1.5 * h))
  if (cluster_state) a$cluster <- as.integer(factor(d$cve_ent))
  fit <- do.call(rdrobust::rdrobust, a)
  left <- x < 0 & abs(x) < h; right <- x >= 0 & abs(x) < h
  list(fit = fit, row = data.table(outcome = outcome, family = "RD",
    spec_id = paste0("h", h, if (cluster_state) "_state_cluster" else "", if (score == 2019L) "_score2019" else ""),
    contrast = contrast, event_year = NA_integer_, estimate = fit$coef[2, 1], std_error = fit$se[3, 1],
    ci_low = fit$ci[3, 1], ci_high = fit$ci[3, 2], p_value = fit$pv[3, 1], wild_p = NA_real_,
    nobs = nrow(d), municipalities = nrow(d), recipients = sum(d$treated), states = uniqueN(d$cve_ent[left | right]),
    n_left = fit$N_h[1], n_right = fit$N_h[2], positive_change_left = sum(d$change[left] != 0),
    positive_change_right = sum(d$change[right] != 0), event_municipalities_left = sum(d$any_event[left]),
    event_municipalities_right = sum(d$any_event[right]), h = h, b = 1.5 * h, score_year = score,
    unit = "change_in_annual_recorded_events", status = if (sum(d$any_event[left]) == 0L || sum(d$any_event[right]) == 0L)
      "estimated_sparse_event_support" else "estimated"))
}
for (contrast in c("withdrawal_short", "pre_placebo")) {
  d <- panel[included_rd == TRUE, .(pre = mean(get(outcome)[year %in% if (contrast == "withdrawal_short") 2019:2020 else 2018:2019]),
    post = mean(get(outcome)[year %in% if (contrast == "withdrawal_short") 2021:2022 else 2020L]),
    any_event = any(get(outcome)[year %in% if (contrast == "withdrawal_short") 2019:2022 else 2018:2020] > 0)),
    by = .(cvegeo, cve_ent, running_2020, running_2019, treated)]
  d[, change := post - pre]
  configs <- if (contrast == "withdrawal_short") data.table(score = c(2020L, 2020L, 2020L, 2020L, 2019L),
    h = c(30000, 20000, 50000, 30000, 30000), cluster_state = c(FALSE, FALSE, FALSE, TRUE, FALSE)) else
    data.table(score = 2020L, h = 30000, cluster_state = FALSE)
  for (j in seq_len(nrow(configs))) {
    config <- configs[j]
    z <- d[is.finite(get(paste0("running_", config$score)))]
    b <- attempt(paste("RD", contrast, config$score, config$h, config$cluster_state, sep = "/"),
      rd_fit(z, config$score, config$h, config$cluster_state, contrast))
    if (!is.null(b)) {
      results[[length(results) + 1L]] <- b$row
      fit_objects[[paste0("RD_", contrast, "_", j)]] <- b$fit
    }
  }
}

check_protected()
bundle <- list(outcome = outcome, signature = signature, results = rbindlist(results, fill = TRUE),
  pretests = rbindlist(pretests, fill = TRUE), warnings = warnings_seen, failures = failures,
  support = support, curves = rbindlist(curves, fill = TRUE), fits = fit_objects,
  sample_units = units, centers = centers, scales = scales, mean_positive_dose = mean_dose,
  seed = seed, B = B, unit = "recorded_events_per_municipality_year")
saveRDS(bundle, target)
message("Saved ", target, "; estimates=", nrow(bundle$results), "; failures=", nrow(failures))
