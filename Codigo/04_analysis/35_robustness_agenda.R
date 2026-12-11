source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c(required_packages, "fixest"))
setup_processed_dirs()

if (!requireNamespace("HonestDiD", quietly = TRUE)) {
  stop(
    "HonestDiD is required for the Rambachan-Roth sensitivity exercise. ",
    "Install it into R_libs before running this script.",
    call. = FALSE
  )
}

safe_mean <- function(x) {
  x <- as.numeric(x)
  if (all(is.na(x))) return(NA_real_)
  mean(x, na.rm = TRUE)
}

safe_median <- function(x) {
  x <- as.numeric(x)
  if (all(is.na(x))) return(NA_real_)
  stats::median(x, na.rm = TRUE)
}

first_nonmissing <- function(x) {
  idx <- which(!is.na(x))
  if (!length(idx)) return(x[NA_integer_][1])
  x[idx[1]]
}

safe_quantile <- function(x, probs) {
  x <- as.numeric(x)
  x <- x[is.finite(x)]
  if (!length(x)) return(rep(NA_real_, length(probs)))
  as.numeric(stats::quantile(x, probs = probs, na.rm = TRUE, names = FALSE))
}

extract_coeftable <- function(model) {
  ct <- data.table::as.data.table(fixest::coeftable(model), keep.rownames = "term")
  data.table::setnames(
    ct,
    old = intersect(c("Estimate", "Std. Error", "t value", "z value", "Pr(>|t|)", "Pr(>|z|)"), names(ct)),
    new = c(
      "estimate", "std_error",
      rep("statistic", length(intersect(c("t value", "z value"), names(ct)))),
      rep("p_value", length(intersect(c("Pr(>|t|)", "Pr(>|z|)"), names(ct))))
    ),
    skip_absent = TRUE
  )
  ct[]
}

joint_wald <- function(model, terms) {
  terms <- terms[terms %in% names(stats::coef(model))]
  if (!length(terms)) {
    return(data.table::data.table(statistic = NA_real_, df = 0L, p_value = NA_real_))
  }
  b <- stats::coef(model)[terms]
  v <- stats::vcov(model)[terms, terms, drop = FALSE]
  tryCatch(
    {
      statistic <- as.numeric(t(b) %*% qr.solve(v, b))
      data.table::data.table(
        statistic = statistic,
        df = length(terms),
        p_value = stats::pchisq(statistic, df = length(terms), lower.tail = FALSE)
      )
    },
    error = function(e) data.table::data.table(statistic = NA_real_, df = length(terms), p_value = NA_real_)
  )
}

noncentrality_for_power <- function(df, alpha = 0.05, target_power = 0.80) {
  critical_value <- stats::qchisq(1 - alpha, df = df)
  objective <- function(ncp) {
    1 - stats::pchisq(critical_value, df = df, ncp = ncp) - target_power
  }
  upper <- 1
  while (objective(upper) < 0 && upper < 1e6) upper <- upper * 2
  if (upper >= 1e6) return(NA_real_)
  stats::uniroot(objective, lower = 0, upper = upper)$root
}

fit_feols_weighted <- function(formula, sample, weight_var = NULL) {
  if (is.null(weight_var)) {
    return(fixest::feols(formula, data = sample, cluster = ~cvegeo))
  }
  fixest::feols(formula, data = sample, weights = stats::as.formula(paste0("~", weight_var)), cluster = ~cvegeo)
}

fit_feols_cluster <- function(formula, sample, cluster_var = "cvegeo") {
  cluster_formula <- stats::as.formula(paste0("~", cluster_var))
  fixest::feols(formula, data = sample, cluster = cluster_formula)
}

drop_fe_singletons <- function(sample, fe_vars = c("cvegeo", "state_year")) {
  sample <- data.table::copy(sample)
  repeat {
    n_before <- nrow(sample)
    for (fe_var in fe_vars) {
      counts <- sample[, .N, by = fe_var]
      keep <- counts[N > 1, get(fe_var)]
      sample <- sample[get(fe_var) %in% keep]
    }
    if (nrow(sample) == n_before) break
  }
  sample
}

finite_sample <- function(dt, y, exposure_var, extra_vars = character(), weight_var = NULL) {
  vars <- unique(c(y, exposure_var, "post_2021", "cvegeo", "year", "state_year", extra_vars, weight_var))
  out <- dt[stats::complete.cases(dt[, ..vars])]
  out <- out[is.finite(get(y)) & is.finite(get(exposure_var))]
  if (!is.null(weight_var)) out <- out[is.finite(get(weight_var)) & get(weight_var) > 0]
  out
}

standardize_in_sample <- function(sample, vars) {
  sample <- data.table::copy(sample)
  z_vars <- character()
  municipal_values <- unique(sample[, c("cvegeo", vars), with = FALSE], by = "cvegeo")
  for (var in vars) {
    z_var <- paste0(var, "_z")
    values <- as.numeric(municipal_values[[var]])
    mu <- mean(values, na.rm = TRUE)
    sig <- stats::sd(values, na.rm = TRUE)
    if (!is.finite(sig) || sig <= 0) {
      sample[, (z_var) := NA_real_]
    } else {
      sample[, (z_var) := (as.numeric(get(var)) - mu) / sig]
    }
    z_vars <- c(z_vars, z_var)
  }
  list(sample = sample, z_vars = z_vars)
}

add_baseline_covariates <- function(dt, outcome) {
  pre <- dt[year %in% 2017:2019, .(
    baseline_log_pop_2020 = log(safe_median(pop_2020)),
    baseline_marginalization_2020 = safe_median(marginalization_index_normalized_2020),
    baseline_log_total_revenue_pc = log1p(pmax(safe_mean(total_revenue_real_2020_pc), 0)),
    baseline_log_own_source_revenue_pc = log1p(pmax(safe_mean(own_source_revenue_real_2020_pc), 0)),
    baseline_homicide_rate = safe_mean(homicide_occurrence_deaths_rate_100k),
    baseline_outcome_mean = safe_mean(get(outcome))
  ), by = cvegeo]
  merge(dt, pre, by = "cvegeo", all.x = TRUE)
}

estimate_did_spec <- function(dt, outcome, outcome_label, outcome_unit,
                              spec_id, spec_label, exposure_var,
                              weight_var = NULL, filter_expr = NULL) {
  sample <- data.table::copy(dt)
  if (!is.null(filter_expr)) sample <- sample[eval(filter_expr)]
  sample <- finite_sample(sample, outcome, exposure_var, weight_var = weight_var)
  if (!nrow(sample)) stop("Empty sample for ", spec_id, " / ", outcome, call. = FALSE)

  did_formula <- stats::as.formula(paste0(outcome, " ~ post_2021:", exposure_var, " | cvegeo + state_year"))
  did_fit <- fit_feols_weighted(did_formula, sample, weight_var)
  did <- extract_coeftable(did_fit)
  did <- did[grepl("post_2021", term) & grepl(exposure_var, term, fixed = TRUE)]
  if (nrow(did) != 1L) stop("Could not extract DID term for ", spec_id, " / ", outcome, call. = FALSE)

  event_formula <- stats::as.formula(paste0(outcome, " ~ i(year, ", exposure_var, ", ref = 2020) | cvegeo + state_year"))
  event_fit <- fit_feols_weighted(event_formula, sample, weight_var)
  ev <- extract_coeftable(event_fit)
  ev[, event_year := suppressWarnings(as.integer(stringr::str_extract(term, "(?<=year::)[0-9]{4}")))]
  ev <- ev[!is.na(event_year)]
  pre_test <- joint_wald(event_fit, ev[event_year < 2020, term])
  post_test <- joint_wald(event_fit, ev[event_year > 2020, term])
  weight_value <- if (is.null(weight_var)) NA_character_ else weight_var

  did[, `:=`(
    outcome = outcome,
    outcome_label = outcome_label,
    outcome_unit = outcome_unit,
    robustness_family = "continuous_did",
    spec_id = spec_id,
    spec_label = spec_label,
    exposure_var = exposure_var,
    weight_var = weight_value,
    nobs = stats::nobs(did_fit),
    municipalities = data.table::uniqueN(sample$cvegeo),
    year_min = min(sample$year, na.rm = TRUE),
    year_max = max(sample$year, na.rm = TRUE),
    pretrend_p_value = pre_test$p_value,
    post_p_value = post_test$p_value,
    conf_low = estimate - 1.96 * std_error,
    conf_high = estimate + 1.96 * std_error
  )]
  did[]
}

estimate_cluster_comparison <- function(dt, outcome, outcome_label, outcome_unit,
                                        model_group, exposure_var, exposure_label,
                                        filter_expr = quote(fortaseg_direct_2020_sample == 1)) {
  sample <- data.table::copy(dt)
  sample <- sample[eval(filter_expr)]
  sample <- finite_sample(sample, outcome, exposure_var)
  formula <- stats::as.formula(paste0(outcome, " ~ post_2021:", exposure_var, " | cvegeo + state_year"))
  out <- list()
  for (cluster_var in c("cvegeo", "cve_ent")) {
    fit <- fit_feols_cluster(formula, sample, cluster_var)
    ct <- extract_coeftable(fit)
    ct <- ct[grepl("post_2021", term) & grepl(exposure_var, term, fixed = TRUE)]
    ct[, `:=`(
      outcome = outcome,
      outcome_label = outcome_label,
      outcome_unit = outcome_unit,
      model_group = model_group,
      exposure_var = exposure_var,
      exposure_label = exposure_label,
      cluster_level = data.table::fifelse(cluster_var == "cvegeo", "Municipality", "State"),
      nobs = stats::nobs(fit),
      municipalities = data.table::uniqueN(sample$cvegeo),
      states = data.table::uniqueN(sample$cve_ent),
      conf_low = estimate - 1.96 * std_error,
      conf_high = estimate + 1.96 * std_error
    )]
    out[[length(out) + 1]] <- ct
  }
  data.table::rbindlist(out, fill = TRUE)
}

estimate_leave_one_state <- function(dt, outcome, outcome_label, outcome_unit,
                                     exposure_var, exposure_label,
                                     filter_expr = quote(fortaseg_direct_2020_sample == 1)) {
  base_sample <- data.table::copy(dt)
  base_sample <- base_sample[eval(filter_expr)]
  base_sample <- finite_sample(base_sample, outcome, exposure_var)
  formula <- stats::as.formula(paste0(outcome, " ~ post_2021:", exposure_var, " | cvegeo + state_year"))
  full_fit <- fit_feols_cluster(formula, base_sample, "cvegeo")
  full_ct <- extract_coeftable(full_fit)
  full_ct <- full_ct[grepl("post_2021", term) & grepl(exposure_var, term, fixed = TRUE)]
  states <- unique(base_sample[, .(cve_ent, state_name)])
  states <- states[order(cve_ent)]
  out <- list()
  for (i in seq_len(nrow(states))) {
    state_i <- states$cve_ent[i]
    sample_i <- base_sample[cve_ent != state_i]
    fit <- tryCatch(fit_feols_cluster(formula, sample_i, "cvegeo"), error = function(e) e)
    if (inherits(fit, "error")) {
      out[[length(out) + 1]] <- data.table::data.table(
        outcome = outcome,
        outcome_label = outcome_label,
        outcome_unit = outcome_unit,
        exposure_var = exposure_var,
        exposure_label = exposure_label,
        dropped_state = state_i,
        dropped_state_name = states$state_name[i],
        error = conditionMessage(fit)
      )
      next
    }
    ct <- extract_coeftable(fit)
    ct <- ct[grepl("post_2021", term) & grepl(exposure_var, term, fixed = TRUE)]
    ct[, `:=`(
      outcome = outcome,
      outcome_label = outcome_label,
      outcome_unit = outcome_unit,
      exposure_var = exposure_var,
      exposure_label = exposure_label,
      dropped_state = state_i,
      dropped_state_name = states$state_name[i],
      full_estimate = full_ct$estimate[1],
      full_std_error = full_ct$std_error[1],
      estimate_change = estimate - full_ct$estimate[1],
      abs_estimate_change = abs(estimate - full_ct$estimate[1]),
      nobs = stats::nobs(fit),
      municipalities = data.table::uniqueN(sample_i$cvegeo),
      states = data.table::uniqueN(sample_i$cve_ent),
      conf_low = estimate - 1.96 * std_error,
      conf_high = estimate + 1.96 * std_error,
      error = NA_character_
    )]
    out[[length(out) + 1]] <- ct
  }
  result <- data.table::rbindlist(out, fill = TRUE)
  result[, influence_rank := frank(-abs_estimate_change, ties.method = "first"), by = outcome]
  result[]
}

estimate_conditional_trends <- function(dt, outcome, outcome_label, outcome_unit,
                                        exposure_var,
                                        filter_expr = quote(fortaseg_direct_2020_sample == 1)) {
  sample <- add_baseline_covariates(data.table::copy(dt), outcome)
  sample <- sample[eval(filter_expr)]
  baseline_vars <- c(
    "baseline_log_pop_2020",
    "baseline_marginalization_2020",
    "baseline_log_total_revenue_pc",
    "baseline_log_own_source_revenue_pc",
    "baseline_homicide_rate",
    "baseline_outcome_mean"
  )
  standardized <- standardize_in_sample(sample, baseline_vars)
  sample <- standardized$sample
  z_vars <- standardized$z_vars
  sample <- finite_sample(sample, outcome, exposure_var, extra_vars = z_vars)
  if (!nrow(sample)) stop("Empty conditional-trends sample for ", outcome, call. = FALSE)

  controls <- paste0("i(year, ", z_vars, ", ref = 2020)", collapse = " + ")
  did_formula <- stats::as.formula(paste0(
    outcome,
    " ~ post_2021:", exposure_var,
    " + ", controls,
    " | cvegeo + state_year"
  ))
  did_fit <- fit_feols_cluster(did_formula, sample, "cvegeo")
  did <- extract_coeftable(did_fit)
  did <- did[grepl("post_2021", term) & grepl(exposure_var, term, fixed = TRUE)]
  if (nrow(did) != 1L) stop("Could not extract conditional DID term for ", outcome, call. = FALSE)

  event_formula <- stats::as.formula(paste0(
    outcome,
    " ~ i(year, ", exposure_var, ", ref = 2020)",
    " + ", controls,
    " | cvegeo + state_year"
  ))
  event_fit <- fit_feols_cluster(event_formula, sample, "cvegeo")
  ev <- extract_coeftable(event_fit)
  ev[, event_year := suppressWarnings(as.integer(stringr::str_extract(term, "(?<=year::)[0-9]{4}")))]
  ev <- ev[!is.na(event_year) & grepl(exposure_var, term, fixed = TRUE)]
  pre_test <- joint_wald(event_fit, ev[event_year < 2020, term])
  post_test <- joint_wald(event_fit, ev[event_year > 2020, term])

  did[, `:=`(
    outcome = outcome,
    outcome_label = outcome_label,
    outcome_unit = outcome_unit,
    robustness_family = "conditional_baseline_trends",
    spec_id = "baseline_covariates_by_year",
    spec_label = "Baseline covariates x year",
    exposure_var = exposure_var,
    baseline_covariates = paste(baseline_vars, collapse = ", "),
    nobs = stats::nobs(did_fit),
    municipalities = data.table::uniqueN(sample$cvegeo),
    year_min = min(sample$year, na.rm = TRUE),
    year_max = max(sample$year, na.rm = TRUE),
    pretrend_p_value = pre_test$p_value,
    post_p_value = post_test$p_value,
    conf_low = estimate - 1.96 * std_error,
    conf_high = estimate + 1.96 * std_error
  )]
  did[]
}

estimate_pretrend_power <- function(dt, outcome, outcome_label, outcome_unit,
                                    exposure_var, exposure_label,
                                    alpha = 0.05, target_power = 0.80,
                                    filter_expr = quote(fortaseg_direct_2020_sample == 1)) {
  sample <- data.table::copy(dt)
  sample <- sample[eval(filter_expr)]
  sample <- finite_sample(sample, outcome, exposure_var)
  if (!nrow(sample)) stop("Empty pretrend-power sample for ", outcome, call. = FALSE)

  event_formula <- stats::as.formula(paste0(
    outcome,
    " ~ i(year, ", exposure_var, ", ref = 2020) | cvegeo + state_year"
  ))
  fit <- fit_feols_cluster(event_formula, sample, "cvegeo")
  coef_names <- names(stats::coef(fit))
  event_years <- suppressWarnings(as.integer(stringr::str_extract(coef_names, "(?<=year::)[0-9]{4}")))
  keep <- !is.na(event_years)
  coef_names <- coef_names[keep]
  event_years <- event_years[keep]
  pre_keep <- event_years < 2020
  post_keep <- event_years > 2020
  pre_terms <- coef_names[pre_keep]
  pre_years <- event_years[pre_keep]
  post_terms <- coef_names[post_keep]
  post_years <- event_years[post_keep]
  if (!length(pre_terms)) stop("No pre-period event coefficients for ", outcome, call. = FALSE)

  beta_pre <- stats::coef(fit)[pre_terms]
  vcov_pre <- stats::vcov(fit)[pre_terms, pre_terms, drop = FALSE]
  shape <- pre_years - 2020
  shape <- shape / max(abs(shape))
  q_shape <- as.numeric(t(shape) %*% qr.solve(vcov_pre, shape))
  df <- length(pre_terms)
  ncp_target <- noncentrality_for_power(df, alpha = alpha, target_power = target_power)
  mde_earliest_pre <- if (is.finite(q_shape) && q_shape > 0 && is.finite(ncp_target)) {
    sqrt(ncp_target / q_shape)
  } else {
    NA_real_
  }
  mde_per_year <- mde_earliest_pre / max(abs(pre_years - 2020))
  observed_linear_earliest_pre <- as.numeric(t(shape) %*% qr.solve(vcov_pre, beta_pre) / q_shape)
  observed_linear_per_year <- observed_linear_earliest_pre / max(abs(pre_years - 2020))
  pre_test <- joint_wald(fit, pre_terms)

  avg_post <- if (length(post_terms)) mean(stats::coef(fit)[post_terms], na.rm = TRUE) else NA_real_
  data.table::data.table(
    outcome = outcome,
    outcome_label = outcome_label,
    outcome_unit = outcome_unit,
    exposure_var = exposure_var,
    exposure_label = exposure_label,
    diagnostic = "linear_pretrend_minimum_detectable_effect",
    alpha = alpha,
    target_power = target_power,
    pre_years = paste(pre_years, collapse = ", "),
    post_years = paste(post_years, collapse = ", "),
    df = df,
    critical_value = stats::qchisq(1 - alpha, df = df),
    ncp_target = ncp_target,
    mde_earliest_pre_to_2020 = mde_earliest_pre,
    mde_per_year = mde_per_year,
    observed_linear_earliest_pre_to_2020 = observed_linear_earliest_pre,
    observed_linear_per_year = observed_linear_per_year,
    avg_post_event_slope = avg_post,
    mde_earliest_pre_abs_share_avg_post = abs(mde_earliest_pre) / abs(avg_post),
    pretrend_statistic = pre_test$statistic,
    pretrend_p_value = pre_test$p_value,
    nobs = stats::nobs(fit),
    municipalities = data.table::uniqueN(sample$cvegeo)
  )
}

estimate_state_wild_bootstrap <- function(dt, outcome, outcome_label, outcome_unit,
                                          exposure_var, exposure_label,
                                          filter_expr = quote(fortaseg_direct_2020_sample == 1),
                                          B = 9999L) {
  if (!requireNamespace("fwildclusterboot", quietly = TRUE)) {
    stop("Package fwildclusterboot is not installed.", call. = FALSE)
  }
  sample <- data.table::copy(dt)
  sample <- sample[eval(filter_expr)]
  sample[, did_x := post_2021 * get(exposure_var)]
  sample <- sample[stats::complete.cases(sample[, .(y = get(outcome), did_x, cvegeo, cve_ent, state_year)])]
  sample <- sample[is.finite(get(outcome)) & is.finite(did_x)]
  sample <- drop_fe_singletons(sample, c("cvegeo", "state_year"))
  if (!nrow(sample)) stop("Empty wild-bootstrap sample for ", outcome, call. = FALSE)

  formula <- stats::as.formula(paste0(outcome, " ~ did_x | cvegeo + state_year"))
  fit <- fixest::feols(formula, data = sample, cluster = ~cve_ent)
  ct <- extract_coeftable(fit)
  ct <- ct[term == "did_x"]
  if (nrow(ct) != 1L) stop("Could not extract DID term for wild bootstrap / ", outcome, call. = FALSE)

  demeaned <- fixest::demean(
    X = sample[, .(y = get(outcome), x = did_x)],
    f = sample[, .(cvegeo, state_year)],
    as.matrix = FALSE
  )
  boot_sample <- data.table::as.data.table(demeaned)
  boot_sample[, cve_ent := sample$cve_ent]
  fwl_fit <- stats::lm(y ~ x, data = boot_sample)
  if (!isTRUE(all.equal(unname(stats::coef(fwl_fit)[["x"]]), unname(ct$estimate), tolerance = 1e-7))) {
    stop("FWL residualized coefficient does not match fixed-effect estimate for ", outcome, call. = FALSE)
  }

  set.seed(20260624)
  if (requireNamespace("dqrng", quietly = TRUE)) dqrng::dqset.seed(20260624)
  boot <- fwildclusterboot::boottest(
    fwl_fit,
    param = "x",
    B = as.integer(B),
    clustid = "cve_ent",
    type = "webb",
    engine = "R",
    conf_int = TRUE,
    nthreads = 1
  )
  ci <- tryCatch(as.numeric(stats::confint(boot)), error = function(e) c(NA_real_, NA_real_))
  ct[, `:=`(
    outcome = outcome,
    outcome_label = outcome_label,
    outcome_unit = outcome_unit,
    exposure_var = exposure_var,
    exposure_label = exposure_label,
    bootstrap_family = "state_wild_cluster_bootstrap",
    method = "FWL residualized OLS, Webb weights",
    B = as.integer(B),
    clusters = data.table::uniqueN(sample$cve_ent),
    nobs = stats::nobs(fit),
    municipalities = data.table::uniqueN(sample$cvegeo),
    state_cluster_p_value = p_value,
    wild_bootstrap_p_value = as.numeric(fwildclusterboot::pval(boot)),
    wild_bootstrap_ci_low = ci[1],
    wild_bootstrap_ci_high = ci[2],
    wild_bootstrap_t_stat = as.numeric(fwildclusterboot::teststat(boot))
  )]
  ct[]
}

estimate_crime_family_max_t <- function(dt, crime_outcomes, exposure_var,
                                        filter_expr = quote(fortaseg_direct_2020_sample == 1),
                                        B = 9999L, seed = 20260624L) {
  base <- data.table::copy(dt)
  base <- base[eval(filter_expr)]
  base[, did_x := post_2021 * get(exposure_var)]
  state_levels <- sort(unique(base$cve_ent[!is.na(base$cve_ent)]))
  if (!length(state_levels)) stop("No state clusters available for crime-family max-t.", call. = FALSE)

  set.seed(seed)
  weight_matrix <- matrix(
    sample(c(-1, 1), size = as.integer(B) * length(state_levels), replace = TRUE),
    nrow = as.integer(B),
    ncol = length(state_levels)
  )
  colnames(weight_matrix) <- state_levels

  observed <- list()
  score_vectors <- list()
  errors <- list()

  for (i in seq_len(nrow(crime_outcomes))) {
    outcome_i <- crime_outcomes$outcome[i]
    sample_i <- data.table::copy(base)
    vars_i <- c(outcome_i, "did_x", "cvegeo", "cve_ent", "state_year")
    sample_i <- sample_i[stats::complete.cases(sample_i[, ..vars_i])]
    sample_i <- sample_i[is.finite(get(outcome_i)) & is.finite(did_x)]
    sample_i <- drop_fe_singletons(sample_i, c("cvegeo", "state_year"))
    if (!nrow(sample_i) || stats::sd(sample_i[[outcome_i]], na.rm = TRUE) <= 0) {
      errors[[length(errors) + 1]] <- data.table::data.table(
        outcome = outcome_i,
        outcome_label = crime_outcomes$outcome_label[i],
        error = "Empty sample or constant dependent variable after filtering."
      )
      next
    }

    formula_i <- stats::as.formula(paste0(outcome_i, " ~ did_x | cvegeo + state_year"))
    fit_i <- tryCatch(
      fixest::feols(formula_i, data = sample_i, cluster = ~cve_ent),
      error = function(e) e
    )
    if (inherits(fit_i, "error")) {
      errors[[length(errors) + 1]] <- data.table::data.table(
        outcome = outcome_i,
        outcome_label = crime_outcomes$outcome_label[i],
        error = conditionMessage(fit_i)
      )
      next
    }

    ct <- extract_coeftable(fit_i)
    ct <- ct[term == "did_x"]
    if (nrow(ct) != 1L || !is.finite(ct$std_error) || ct$std_error <= 0) {
      errors[[length(errors) + 1]] <- data.table::data.table(
        outcome = outcome_i,
        outcome_label = crime_outcomes$outcome_label[i],
        error = "Could not extract a finite state-clustered DID coefficient."
      )
      next
    }

    demeaned <- fixest::demean(
      X = sample_i[, .(y = get(outcome_i), x = did_x)],
      f = sample_i[, .(cvegeo, state_year)],
      as.matrix = FALSE
    )
    demeaned <- data.table::as.data.table(demeaned)
    denom <- sum(demeaned$x^2, na.rm = TRUE)
    if (!is.finite(denom) || denom <= 0) {
      errors[[length(errors) + 1]] <- data.table::data.table(
        outcome = outcome_i,
        outcome_label = crime_outcomes$outcome_label[i],
        error = "Residualized treatment has no variation."
      )
      next
    }
    fwl_beta <- sum(demeaned$x * demeaned$y, na.rm = TRUE) / denom
    if (!isTRUE(all.equal(unname(fwl_beta), unname(ct$estimate), tolerance = 1e-7))) {
      errors[[length(errors) + 1]] <- data.table::data.table(
        outcome = outcome_i,
        outcome_label = crime_outcomes$outcome_label[i],
        error = "FWL residualized coefficient does not match fixed-effect estimate."
      )
      next
    }

    score_dt <- data.table::data.table(
      cve_ent = sample_i$cve_ent,
      score = demeaned$x * demeaned$y
    )
    score_by_state <- score_dt[, .(score_sum = sum(score, na.rm = TRUE)), by = cve_ent]
    score_vec <- setNames(rep(0, length(state_levels)), state_levels)
    score_vec[score_by_state$cve_ent] <- score_by_state$score_sum
    score_vectors[[length(score_vectors) + 1]] <- score_vec

    observed[[length(observed) + 1]] <- data.table::data.table(
      outcome = outcome_i,
      outcome_label = crime_outcomes$outcome_label[i],
      outcome_family = crime_outcomes$outcome_family[i],
      outcome_unit = crime_outcomes$outcome_unit[i],
      exposure_var = exposure_var,
      estimate = ct$estimate,
      std_error_state = ct$std_error,
      t_state = ct$estimate / ct$std_error,
      p_value_state = ct$p_value,
      nobs = stats::nobs(fit_i),
      municipalities = data.table::uniqueN(sample_i$cvegeo),
      states = data.table::uniqueN(sample_i$cve_ent),
      denominator = denom
    )
  }

  observed_dt <- data.table::rbindlist(observed, fill = TRUE)
  errors_dt <- data.table::rbindlist(errors, fill = TRUE)
  if (!nrow(observed_dt)) {
    return(list(
      adjusted = data.table::data.table(),
      errors = errors_dt
    ))
  }

  boot_t <- matrix(NA_real_, nrow = as.integer(B), ncol = nrow(observed_dt))
  for (j in seq_len(nrow(observed_dt))) {
    beta_boot <- as.numeric(weight_matrix %*% score_vectors[[j]]) / observed_dt$denominator[j]
    boot_t[, j] <- beta_boot / observed_dt$std_error_state[j]
  }
  abs_boot_t <- abs(boot_t)
  obs_abs_t <- abs(observed_dt$t_state)
  max_t_all <- apply(abs_boot_t, 1L, max, na.rm = TRUE)
  observed_dt[, p_value_max_t_single_step := vapply(obs_abs_t, function(x) {
    (sum(max_t_all >= x, na.rm = TRUE) + 1) / (length(max_t_all) + 1)
  }, numeric(1))]

  order_idx <- order(observed_dt$p_value_state, -obs_abs_t, na.last = TRUE)
  step_raw <- numeric(length(order_idx))
  step_adj <- numeric(length(order_idx))
  for (k in seq_along(order_idx)) {
    remaining <- order_idx[k:length(order_idx)]
    max_remaining <- apply(abs_boot_t[, remaining, drop = FALSE], 1L, max, na.rm = TRUE)
    step_raw[k] <- (sum(max_remaining >= obs_abs_t[order_idx[k]], na.rm = TRUE) + 1) / (length(max_remaining) + 1)
    step_adj[k] <- if (k == 1L) step_raw[k] else max(step_adj[k - 1L], step_raw[k])
  }
  observed_dt[, `:=`(
    p_value_romano_wolf_stepdown = NA_real_,
    romano_wolf_rank = NA_integer_
  )]
  observed_dt[order_idx, `:=`(
    p_value_romano_wolf_stepdown = pmin(step_adj, 1),
    romano_wolf_rank = seq_along(order_idx)
  )]
  observed_dt[, `:=`(
    bootstrap_family = "state_wild_cluster_max_t",
    method = "FWL residualized OLS with state Rademacher wild bootstrap",
    B = as.integer(B),
    seed = as.integer(seed),
    clusters = length(state_levels),
    conf_low_state = estimate - 1.96 * std_error_state,
    conf_high_state = estimate + 1.96 * std_error_state
  )]
  data.table::setorder(observed_dt, romano_wolf_rank)

  list(
    adjusted = observed_dt,
    errors = errors_dt
  )
}

estimate_ppml_spec <- function(dt, spec_id, spec_label, exposure_var, filter_expr = NULL) {
  sample <- data.table::copy(dt)
  if (!is.null(filter_expr)) sample <- sample[eval(filter_expr)]
  vars <- c("sesnsp_narcomenudeo", exposure_var, "post_2021", "cvegeo", "state_year", "population")
  sample <- sample[stats::complete.cases(sample[, ..vars])]
  sample <- sample[
    is.finite(get(exposure_var)) &
      is.finite(population) &
      population > 0 &
      is.finite(sesnsp_narcomenudeo) &
      sesnsp_narcomenudeo >= 0
  ]
  sample[, log_population_offset := log(population)]
  ppml_formula <- stats::as.formula(paste0(
    "sesnsp_narcomenudeo ~ post_2021:", exposure_var,
    " + offset(log_population_offset) | cvegeo + state_year"
  ))
  fit <- fixest::fepois(ppml_formula, data = sample, cluster = ~cvegeo)
  out <- extract_coeftable(fit)
  out <- out[grepl("post_2021", term) & grepl(exposure_var, term, fixed = TRUE)]
  out[, `:=`(
    outcome = "sesnsp_narcomenudeo",
    outcome_label = "Reported/registered drug-retail offenses",
    outcome_unit = "Count with log population offset",
    robustness_family = "ppml_count_offset",
    spec_id = spec_id,
    spec_label = spec_label,
    exposure_var = exposure_var,
    nobs = stats::nobs(fit),
    municipalities = data.table::uniqueN(sample$cvegeo),
    year_min = min(sample$year, na.rm = TRUE),
    year_max = max(sample$year, na.rm = TRUE),
    incidence_rate_ratio = exp(estimate),
    percent_change = 100 * (exp(estimate) - 1),
    conf_low = estimate - 1.96 * std_error,
    conf_high = estimate + 1.96 * std_error
  )]
  out[, `:=`(
    irr_conf_low = exp(conf_low),
    irr_conf_high = exp(conf_high)
  )]
  out[]
}

estimate_honestdid <- function(dt, outcome, outcome_label, exposure_var) {
  sample <- finite_sample(
    dt[fortaseg_direct_2020_sample == 1],
    outcome,
    exposure_var
  )
  event_formula <- stats::as.formula(paste0(
    outcome,
    " ~ i(year, ", exposure_var, ", ref = 2020) | cvegeo + state_year"
  ))
  fit <- fixest::feols(event_formula, data = sample, cluster = ~cvegeo)
  coef_names <- names(stats::coef(fit))
  event_years <- suppressWarnings(as.integer(stringr::str_extract(coef_names, "(?<=year::)[0-9]{4}")))
  keep <- !is.na(event_years)
  coef_names <- coef_names[keep]
  event_years <- event_years[keep]
  order_idx <- order(event_years)
  coef_names <- coef_names[order_idx]
  event_years <- event_years[order_idx]
  betahat <- stats::coef(fit)[coef_names]
  sigma <- stats::vcov(fit)[coef_names, coef_names, drop = FALSE]
  pre_years <- event_years[event_years < 2020]
  post_years <- event_years[event_years > 2020]
  num_pre <- length(pre_years)
  num_post <- length(post_years)
  l_vec <- rep(1 / num_post, num_post)
  mbar <- c(0, 0.5, 1, 1.5, 2)

  original <- HonestDiD::constructOriginalCS(
    betahat = betahat,
    sigma = sigma,
    numPrePeriods = num_pre,
    numPostPeriods = num_post,
    l_vec = l_vec,
    alpha = 0.05
  )
  robust <- HonestDiD::createSensitivityResults_relativeMagnitudes(
    betahat = betahat,
    sigma = sigma,
    numPrePeriods = num_pre,
    numPostPeriods = num_post,
    bound = "deviation from parallel trends",
    method = "C-LF",
    Mbarvec = mbar,
    l_vec = l_vec,
    alpha = 0.05,
    gridPoints = 500,
    seed = 20260617
  )
  robust <- data.table::as.data.table(robust)
  if ("M" %in% names(robust) && !"Mbar" %in% names(robust)) data.table::setnames(robust, "M", "Mbar")
  robust[, `:=`(
    outcome = outcome,
    outcome_label = outcome_label,
    target_parameter = "average_post_2021_event_coefficient",
    pre_years = paste(pre_years, collapse = ", "),
    post_years = paste(post_years, collapse = ", "),
    original_lower = as.numeric(original$lb),
    original_upper = as.numeric(original$ub),
    original_estimate = mean(betahat[event_years > 2020])
  )]
  robust[]
}

make_exposure_balance <- function(dt, exposure_var) {
  pre <- dt[year %in% 2016:2020, .(
    exposure_pct = safe_mean(get(exposure_var)),
    group = fortaseg_recipient_history_group[which.max(!is.na(fortaseg_recipient_history_group))],
    population_2020 = safe_median(pop_2020),
    total_revenue_pc = safe_mean(total_revenue_real_2020_pc),
    security_spending_pc = safe_mean(security_public_broad_expenditure_real_2020_pc),
    recorded_drug_retail_rate = safe_mean(sesnsp_narcomenudeo_rate_100k),
    homicide_rate = safe_mean(homicide_occurrence_deaths_rate_100k),
    fortamun_share_revenue = safe_mean(fortamun_paid_share_total_revenue_pp),
    marginalization_2020 = safe_median(marginalization_index_normalized_2020)
  ), by = cvegeo]
  pre <- pre[group %in% c("received_2020", "past_only_2016_2019", "never_2016_2020")]
  pre[, exposure_group := data.table::fcase(
    group == "received_2020", "2020 recipients",
    group == "past_only_2016_2019", "Past recipients only",
    group == "never_2016_2020", "Never recipients",
    default = group
  )]
  pre[, .(
    municipalities = .N,
    mean_exposure_pct = mean(exposure_pct, na.rm = TRUE),
    median_population_2020 = stats::median(population_2020, na.rm = TRUE),
    mean_total_revenue_pc = mean(total_revenue_pc, na.rm = TRUE),
    mean_security_spending_pc = mean(security_spending_pc, na.rm = TRUE),
    mean_recorded_drug_retail_rate = mean(recorded_drug_retail_rate, na.rm = TRUE),
    mean_homicide_rate = mean(homicide_rate, na.rm = TRUE),
    mean_fortamun_share_revenue = mean(fortamun_share_revenue, na.rm = TRUE),
    median_marginalization_2020 = stats::median(marginalization_2020, na.rm = TRUE)
  ), by = exposure_group][order(factor(
    exposure_group,
    levels = c("Never recipients", "Past recipients only", "2020 recipients")
  ))]
}

make_exposure_support <- function(dt, exposure_var) {
  muni <- dt[fortaseg_direct_2020_sample == 1, .(
    cve_ent = first_nonmissing(cve_ent),
    state_name = first_nonmissing(state_name),
    municipality_name = first_nonmissing(municipality_name),
    fortaseg_received_2020 = first_nonmissing(fortaseg_received_2020),
    fortaseg_never_2016_2020 = first_nonmissing(fortaseg_never_2016_2020),
    fortaseg_recipient_history_group = first_nonmissing(fortaseg_recipient_history_group),
    exposure_pct = first_nonmissing(get(exposure_var)),
    fortaseg_2020_pc_real_2020 = first_nonmissing(fortaseg_2020_pc_real_2020),
    fortaseg_2020_real_2020 = first_nonmissing(fortaseg_2020_real_2020),
    revenue_2017_2019_ex_fortaseg_avg_real_2020 = first_nonmissing(revenue_2017_2019_ex_fortaseg_avg_real_2020),
    pop_2020 = first_nonmissing(pop_2020),
    direct_loss_denominator_missing = first_nonmissing(direct_loss_denominator_missing)
  ), by = cvegeo]
  muni[, `:=`(
    exposure_pct = as.numeric(exposure_pct),
    fortaseg_2020_pc_real_2020 = as.numeric(fortaseg_2020_pc_real_2020),
    fortaseg_2020_real_2020 = as.numeric(fortaseg_2020_real_2020),
    revenue_2017_2019_ex_fortaseg_avg_real_2020 = as.numeric(revenue_2017_2019_ex_fortaseg_avg_real_2020),
    pop_2020 = as.numeric(pop_2020),
    fortaseg_received_2020 = as.integer(fortaseg_received_2020),
    fortaseg_never_2016_2020 = as.integer(fortaseg_never_2016_2020),
    direct_loss_denominator_missing = as.integer(direct_loss_denominator_missing)
  )]
  muni[, valid_exposure := as.integer(is.finite(exposure_pct))]
  muni[, positive_exposure := as.integer(valid_exposure == 1 & exposure_pct > 0)]
  muni[, zero_exposure := as.integer(valid_exposure == 1 & exposure_pct == 0)]
  muni[, missing_exposure := as.integer(valid_exposure == 0)]

  q_positive <- safe_quantile(muni[positive_exposure == 1, exposure_pct], c(0.50, 0.75, 0.90, 0.95, 0.99))
  q_valid <- safe_quantile(muni[valid_exposure == 1, exposure_pct], c(0.50, 0.75, 0.90, 0.95, 0.99))
  support_summary <- data.table::data.table(
    direct_sample_municipalities = nrow(muni),
    direct_sample_states = data.table::uniqueN(muni$cve_ent),
    valid_exposure_municipalities = sum(muni$valid_exposure == 1, na.rm = TRUE),
    valid_exposure_states = data.table::uniqueN(muni[valid_exposure == 1, cve_ent]),
    missing_exposure_municipalities = sum(muni$missing_exposure == 1, na.rm = TRUE),
    recipient_2020_municipalities = sum(muni$fortaseg_received_2020 == 1, na.rm = TRUE),
    never_recipient_municipalities = sum(muni$fortaseg_never_2016_2020 == 1, na.rm = TRUE),
    recipient_2020_missing_exposure = sum(muni$fortaseg_received_2020 == 1 & muni$missing_exposure == 1, na.rm = TRUE),
    zero_exposure_municipalities = sum(muni$zero_exposure == 1, na.rm = TRUE),
    positive_exposure_municipalities = sum(muni$positive_exposure == 1, na.rm = TRUE),
    positive_exposure_states = data.table::uniqueN(muni[positive_exposure == 1, cve_ent]),
    positive_exposure_mean_pct = safe_mean(muni[positive_exposure == 1, exposure_pct]),
    positive_exposure_sd_pct = stats::sd(muni[positive_exposure == 1, exposure_pct], na.rm = TRUE),
    positive_exposure_p50_pct = q_positive[1],
    positive_exposure_p75_pct = q_positive[2],
    positive_exposure_p90_pct = q_positive[3],
    positive_exposure_p95_pct = q_positive[4],
    positive_exposure_p99_pct = q_positive[5],
    positive_exposure_max_pct = max(muni[positive_exposure == 1, exposure_pct], na.rm = TRUE),
    valid_exposure_p50_pct = q_valid[1],
    valid_exposure_p75_pct = q_valid[2],
    valid_exposure_p90_pct = q_valid[3],
    valid_exposure_p95_pct = q_valid[4],
    valid_exposure_p99_pct = q_valid[5],
    valid_exposure_max_pct = max(muni[valid_exposure == 1, exposure_pct], na.rm = TRUE)
  )

  state_support <- muni[, {
    x <- exposure_pct[is.finite(exposure_pct)]
    xpos <- exposure_pct[is.finite(exposure_pct) & exposure_pct > 0]
    resid <- if (length(x)) x - mean(x) else numeric()
    .(
      direct_sample_municipalities = .N,
      recipient_2020_municipalities = sum(fortaseg_received_2020 == 1, na.rm = TRUE),
      never_recipient_municipalities = sum(fortaseg_never_2016_2020 == 1, na.rm = TRUE),
      valid_exposure_municipalities = sum(is.finite(exposure_pct), na.rm = TRUE),
      missing_exposure_municipalities = sum(!is.finite(exposure_pct), na.rm = TRUE),
      positive_exposure_municipalities = sum(is.finite(exposure_pct) & exposure_pct > 0, na.rm = TRUE),
      zero_exposure_municipalities = sum(is.finite(exposure_pct) & exposure_pct == 0, na.rm = TRUE),
      mean_exposure_pct = if (length(x)) mean(x) else NA_real_,
      median_exposure_pct = if (length(x)) stats::median(x) else NA_real_,
      sd_exposure_pct = if (length(x) > 1) stats::sd(x) else NA_real_,
      max_exposure_pct = if (length(x)) max(x) else NA_real_,
      positive_mean_exposure_pct = if (length(xpos)) mean(xpos) else NA_real_,
      positive_max_exposure_pct = if (length(xpos)) max(xpos) else NA_real_,
      state_centered_exposure_sumsq = sum(resid^2),
      no_never_recipient_support = as.integer(sum(fortaseg_never_2016_2020 == 1, na.rm = TRUE) == 0),
      all_exposure_missing = as.integer(!length(x))
    )
  }, by = .(cve_ent, state_name)]
  total_sumsq <- sum(state_support$state_centered_exposure_sumsq, na.rm = TRUE)
  state_support[, `:=`(
    recipient_2020_share = recipient_2020_municipalities / direct_sample_municipalities,
    valid_exposure_share = valid_exposure_municipalities / direct_sample_municipalities,
    within_state_variance_share = if (is.finite(total_sumsq) && total_sumsq > 0) state_centered_exposure_sumsq / total_sumsq else NA_real_
  )]
  data.table::setorder(state_support, -within_state_variance_share, cve_ent)

  state_means <- muni[valid_exposure == 1, .(
    state_exposure_mean_pct = mean(exposure_pct),
    state_exposure_sd_pct = if (.N > 1) stats::sd(exposure_pct) else NA_real_
  ), by = cve_ent]
  top_municipalities <- merge(muni[positive_exposure == 1], state_means, by = "cve_ent", all.x = TRUE)
  top_municipalities[, `:=`(
    state_centered_exposure_pct = exposure_pct - state_exposure_mean_pct,
    abs_state_centered_exposure_pct = abs(exposure_pct - state_exposure_mean_pct)
  )]
  top_municipalities <- top_municipalities[order(-exposure_pct)]
  top_municipalities <- top_municipalities[seq_len(min(nrow(top_municipalities), 25L))]
  top_municipalities[, exposure_rank := seq_len(.N)]
  data.table::setcolorder(top_municipalities, c(
    "exposure_rank", "cvegeo", "state_name", "municipality_name", "exposure_pct",
    "state_centered_exposure_pct", "fortaseg_2020_pc_real_2020",
    "fortaseg_2020_real_2020", "revenue_2017_2019_ex_fortaseg_avg_real_2020",
    "pop_2020"
  ))

  list(
    summary = support_summary,
    state_support = state_support,
    top_municipalities = top_municipalities
  )
}

panel <- read_model_input("fiscal_adjustment_panel.parquet")
panel[, `:=`(
  cvegeo = std_cvegeo_from_any(cvegeo),
  cve_ent = std_cve_ent(cve_ent),
  year = as.integer(year),
  post_2021 = as.integer(year >= 2021),
  state_year = paste0(std_cve_ent(cve_ent), "_", as.integer(year)),
  population = as.numeric(population),
  fortaseg_received_2020 = as.integer(fortaseg_received_2020),
  fortaseg_never_2016_2020 = as.integer(fortaseg_never_2016_2020)
)]
panel[, fortaseg_direct_2020_sample := as.integer(fortaseg_received_2020 == 1 | fortaseg_never_2016_2020 == 1)]

exposure_var <- "fortaseg_2020_loss_revenue_pre_covid_pct"
dep_unique <- unique(panel[fortaseg_direct_2020_sample == 1, .(cvegeo, dep = get(exposure_var))])
exposure_p99 <- as.numeric(stats::quantile(dep_unique$dep, 0.99, na.rm = TRUE))
panel[, fortaseg_2020_loss_revenue_pre_covid_w99_pct := pmin(get(exposure_var), exposure_p99)]

outcomes <- data.table::data.table(
  outcome = c(
    "log1p_security_public_broad_expenditure_real_2020_pc",
    "sesnsp_narcomenudeo_rate_100k"
  ),
  outcome_label = c(
    "Public security spending per capita",
    "Reported/registered drug-retail offenses"
  ),
  outcome_unit = c("Log points", "Rate per 100,000 population")
)

crime_family_outcomes <- data.table::data.table(
  outcome = c(
    "sesnsp_homicide_doloso_rate_100k",
    "homicide_occurrence_deaths_rate_100k",
    "sesnsp_femicide_rate_100k",
    "sesnsp_extortion_rate_100k",
    "sesnsp_kidnapping_rate_100k",
    "sesnsp_vehicle_theft_rate_100k",
    "sesnsp_business_robbery_rate_100k",
    "sesnsp_narcomenudeo_rate_100k",
    "sesnsp_total_reported_crimes_rate_100k"
  ),
  outcome_label = c(
    "Intentional homicide records",
    "Homicide deaths by occurrence",
    "Femicide records",
    "Extortion records",
    "Kidnapping records",
    "Vehicle theft records",
    "Business robbery records",
    "Recorded retail-drug offenses",
    "Total recorded offenses"
  ),
  outcome_family = c(
    "Lethal violence",
    "Lethal violence",
    "Lethal violence",
    "Reported crime",
    "Reported crime",
    "Property crime",
    "Property crime",
    "Enforcement-sensitive",
    "All recorded crime"
  ),
  outcome_unit = "Rate per 100,000 population"
)
crime_family_outcomes <- crime_family_outcomes[outcome %in% names(panel)]

cluster_inference_specs <- data.table::data.table(
  outcome = c(
    "log1p_security_public_broad_expenditure_real_2020_pc",
    "sesnsp_narcomenudeo_rate_100k",
    "security_public_broad_expenditure_real_2020_pc",
    "security_public_broad_expenditure_net_fortaseg_alloc_real_2020_pc",
    "other_expenditure_ex_security_public_broad_real_2020_pc"
  ),
  outcome_label = c(
    "Public security spending per capita",
    "Reported/registered drug-retail offenses",
    "Gross public security spending per capita",
    "Security spending net of annual FORTASEG allocation per capita",
    "Other municipal expenditure per capita"
  ),
  outcome_unit = c(
    "Log points",
    "Rate per 100,000 population",
    "2020 pesos per capita",
    "2020 pesos per capita",
    "2020 pesos per capita"
  ),
  model_group = c(
    "Main direct-loss DID",
    "Main direct-loss DID",
    "Fiscal pass-through",
    "Fiscal pass-through",
    "Fiscal pass-through"
  ),
  exposure_var = c(
    exposure_var,
    exposure_var,
    "fortaseg_2020_pc_real_2020",
    "fortaseg_2020_pc_real_2020",
    "fortaseg_2020_pc_real_2020"
  ),
  exposure_label = c(
    "Direct 2020 FORTASEG loss, pp. of revenue",
    "Direct 2020 FORTASEG loss, pp. of revenue",
    "2020 FORTASEG allocation per capita",
    "2020 FORTASEG allocation per capita",
    "2020 FORTASEG allocation per capita"
  )
)
cluster_inference_specs <- cluster_inference_specs[outcome %in% names(panel) & exposure_var %in% names(panel)]

did_specs <- data.table::data.table(
  spec_id = c("baseline", "horizon_2015_2024", "trim_top1_exposure", "winsor_top1_exposure", "population_weighted"),
  spec_label = c("Baseline", "Truncate at 2024", "Trim top 1% exposure", "Winsorize top 1% exposure", "Population weighted"),
  exposure_var = c(
    exposure_var,
    exposure_var,
    exposure_var,
    "fortaseg_2020_loss_revenue_pre_covid_w99_pct",
    exposure_var
  ),
  weight_var = c(NA_character_, NA_character_, NA_character_, NA_character_, "population")
)

did_results <- list()
did_errors <- list()
for (i in seq_len(nrow(outcomes))) {
  for (j in seq_len(nrow(did_specs))) {
    filter_expr <- quote(fortaseg_direct_2020_sample == 1)
    if (did_specs$spec_id[j] == "horizon_2015_2024") filter_expr <- quote(fortaseg_direct_2020_sample == 1 & year <= 2024)
    if (did_specs$spec_id[j] == "trim_top1_exposure") filter_expr <- substitute(
      fortaseg_direct_2020_sample == 1 & get(exposure_var) <= cutoff,
      list(exposure_var = exposure_var, cutoff = exposure_p99)
    )
    weight_var_j <- did_specs$weight_var[j]
    if (is.na(weight_var_j)) weight_var_j <- NULL
    fit <- tryCatch(
      estimate_did_spec(
        dt = panel,
        outcome = outcomes$outcome[i],
        outcome_label = outcomes$outcome_label[i],
        outcome_unit = outcomes$outcome_unit[i],
        spec_id = did_specs$spec_id[j],
        spec_label = did_specs$spec_label[j],
        exposure_var = did_specs$exposure_var[j],
        weight_var = weight_var_j,
        filter_expr = filter_expr
      ),
      error = function(e) e
    )
    if (inherits(fit, "error")) {
      did_errors[[length(did_errors) + 1]] <- data.table::data.table(
        robustness_family = "continuous_did",
        outcome = outcomes$outcome[i],
        spec_id = did_specs$spec_id[j],
        error = conditionMessage(fit)
      )
    } else {
      did_results[[length(did_results) + 1]] <- fit
    }
  }
}
did_results <- data.table::rbindlist(did_results, fill = TRUE)

ppml_specs <- data.table::data.table(
  spec_id = c("ppml_baseline", "ppml_horizon_2015_2024", "ppml_trim_top1_exposure", "ppml_winsor_top1_exposure"),
  spec_label = c("PPML baseline", "PPML truncate at 2024", "PPML trim top 1% exposure", "PPML winsorize top 1% exposure"),
  exposure_var = c(exposure_var, exposure_var, exposure_var, "fortaseg_2020_loss_revenue_pre_covid_w99_pct")
)
ppml_results <- list()
for (j in seq_len(nrow(ppml_specs))) {
  filter_expr <- quote(fortaseg_direct_2020_sample == 1)
  if (ppml_specs$spec_id[j] == "ppml_horizon_2015_2024") filter_expr <- quote(fortaseg_direct_2020_sample == 1 & year <= 2024)
  if (ppml_specs$spec_id[j] == "ppml_trim_top1_exposure") filter_expr <- substitute(
    fortaseg_direct_2020_sample == 1 & get(exposure_var) <= cutoff,
    list(exposure_var = exposure_var, cutoff = exposure_p99)
  )
  fit <- tryCatch(
    estimate_ppml_spec(
      dt = panel,
      spec_id = ppml_specs$spec_id[j],
      spec_label = ppml_specs$spec_label[j],
      exposure_var = ppml_specs$exposure_var[j],
      filter_expr = filter_expr
    ),
    error = function(e) e
  )
  if (inherits(fit, "error")) {
    did_errors[[length(did_errors) + 1]] <- data.table::data.table(
      robustness_family = "ppml_count_offset",
      outcome = "sesnsp_narcomenudeo",
      spec_id = ppml_specs$spec_id[j],
      error = conditionMessage(fit)
    )
  } else {
    ppml_results[[length(ppml_results) + 1]] <- fit
  }
}
ppml_results <- data.table::rbindlist(ppml_results, fill = TRUE)

honest_results <- list()
for (i in seq_len(nrow(outcomes))) {
  fit <- tryCatch(
    estimate_honestdid(panel, outcomes$outcome[i], outcomes$outcome_label[i], exposure_var),
    error = function(e) e
  )
  if (inherits(fit, "error")) {
    did_errors[[length(did_errors) + 1]] <- data.table::data.table(
      robustness_family = "honestdid_relative_magnitude",
      outcome = outcomes$outcome[i],
      spec_id = "honestdid",
      error = conditionMessage(fit)
    )
  } else {
    honest_results[[length(honest_results) + 1]] <- fit
  }
}
honest_results <- data.table::rbindlist(honest_results, fill = TRUE)

exposure_balance <- make_exposure_balance(panel, exposure_var)
exposure_support <- make_exposure_support(panel, exposure_var)

cluster_inference <- list()
for (i in seq_len(nrow(cluster_inference_specs))) {
  fit <- tryCatch(
    estimate_cluster_comparison(
      panel,
      outcome = cluster_inference_specs$outcome[i],
      outcome_label = cluster_inference_specs$outcome_label[i],
      outcome_unit = cluster_inference_specs$outcome_unit[i],
      model_group = cluster_inference_specs$model_group[i],
      exposure_var = cluster_inference_specs$exposure_var[i],
      exposure_label = cluster_inference_specs$exposure_label[i]
    ),
    error = function(e) e
  )
  if (inherits(fit, "error")) {
    did_errors[[length(did_errors) + 1]] <- data.table::data.table(
      robustness_family = "cluster_inference",
      outcome = cluster_inference_specs$outcome[i],
      spec_id = "cluster_comparison",
      error = conditionMessage(fit)
    )
  } else {
    cluster_inference[[length(cluster_inference) + 1]] <- fit
  }
}
cluster_inference <- data.table::rbindlist(cluster_inference, fill = TRUE)

leave_one_state <- list()
for (i in seq_len(nrow(outcomes))) {
  fit <- tryCatch(
    estimate_leave_one_state(
      panel,
      outcome = outcomes$outcome[i],
      outcome_label = outcomes$outcome_label[i],
      outcome_unit = outcomes$outcome_unit[i],
      exposure_var = exposure_var,
      exposure_label = "Direct 2020 FORTASEG loss, pp. of revenue"
    ),
    error = function(e) e
  )
  if (inherits(fit, "error")) {
    did_errors[[length(did_errors) + 1]] <- data.table::data.table(
      robustness_family = "leave_one_state_out",
      outcome = outcomes$outcome[i],
      spec_id = "leave_one_state_out",
      error = conditionMessage(fit)
    )
  } else {
    leave_one_state[[length(leave_one_state) + 1]] <- fit
  }
}
leave_one_state <- data.table::rbindlist(leave_one_state, fill = TRUE)

conditional_trends <- list()
for (i in seq_len(nrow(outcomes))) {
  fit <- tryCatch(
    estimate_conditional_trends(
      panel,
      outcome = outcomes$outcome[i],
      outcome_label = outcomes$outcome_label[i],
      outcome_unit = outcomes$outcome_unit[i],
      exposure_var = exposure_var
    ),
    error = function(e) e
  )
  if (inherits(fit, "error")) {
    did_errors[[length(did_errors) + 1]] <- data.table::data.table(
      robustness_family = "conditional_baseline_trends",
      outcome = outcomes$outcome[i],
      spec_id = "baseline_covariates_by_year",
      error = conditionMessage(fit)
    )
  } else {
    conditional_trends[[length(conditional_trends) + 1]] <- fit
  }
}
conditional_trends <- data.table::rbindlist(conditional_trends, fill = TRUE)

state_wild_bootstrap <- list()
for (i in seq_len(nrow(outcomes))) {
  fit <- tryCatch(
    estimate_state_wild_bootstrap(
      panel,
      outcome = outcomes$outcome[i],
      outcome_label = outcomes$outcome_label[i],
      outcome_unit = outcomes$outcome_unit[i],
      exposure_var = exposure_var,
      exposure_label = "Direct 2020 FORTASEG loss, pp. of revenue",
      B = 9999L
    ),
    error = function(e) e
  )
  if (inherits(fit, "error")) {
    did_errors[[length(did_errors) + 1]] <- data.table::data.table(
      robustness_family = "state_wild_cluster_bootstrap",
      outcome = outcomes$outcome[i],
      spec_id = "state_wild_bootstrap",
      error = conditionMessage(fit)
    )
  } else {
    state_wild_bootstrap[[length(state_wild_bootstrap) + 1]] <- fit
  }
}
state_wild_bootstrap <- data.table::rbindlist(state_wild_bootstrap, fill = TRUE)

pretrend_power <- list()
for (i in seq_len(nrow(outcomes))) {
  fit <- tryCatch(
    estimate_pretrend_power(
      panel,
      outcome = outcomes$outcome[i],
      outcome_label = outcomes$outcome_label[i],
      outcome_unit = outcomes$outcome_unit[i],
      exposure_var = exposure_var,
      exposure_label = "Direct 2020 FORTASEG loss, pp. of revenue"
    ),
    error = function(e) e
  )
  if (inherits(fit, "error")) {
    did_errors[[length(did_errors) + 1]] <- data.table::data.table(
      robustness_family = "pretrend_power",
      outcome = outcomes$outcome[i],
      spec_id = "linear_pretrend_mde",
      error = conditionMessage(fit)
    )
  } else {
    pretrend_power[[length(pretrend_power) + 1]] <- fit
  }
}
pretrend_power <- data.table::rbindlist(pretrend_power, fill = TRUE)

crime_family_max_t <- tryCatch(
  estimate_crime_family_max_t(
    panel,
    crime_outcomes = crime_family_outcomes,
    exposure_var = exposure_var,
    B = 9999L,
    seed = 20260624L
  ),
  error = function(e) e
)
if (inherits(crime_family_max_t, "error")) {
  crime_family_max_t_results <- data.table::data.table()
  did_errors[[length(did_errors) + 1]] <- data.table::data.table(
    robustness_family = "crime_family_max_t",
    outcome = "crime_family",
    spec_id = "state_wild_cluster_max_t",
    error = conditionMessage(crime_family_max_t)
  )
} else {
  crime_family_max_t_results <- crime_family_max_t$adjusted
  if (nrow(crime_family_max_t$errors)) {
    did_errors[[length(did_errors) + 1]] <- data.table::data.table(
      robustness_family = "crime_family_max_t",
      outcome = crime_family_max_t$errors$outcome,
      spec_id = "state_wild_cluster_max_t",
      error = crime_family_max_t$errors$error
    )
  }
}

robustness_manifest <- data.table::data.table(
  output = c(
    "robustness_did_sensitivity",
    "robustness_ppml_count_offset",
    "robustness_honestdid_relative_magnitude",
    "robustness_exposure_balance",
    "robustness_exposure_support_summary",
    "robustness_exposure_state_support",
    "robustness_top_exposure_municipalities",
    "robustness_cluster_inference",
    "robustness_leave_one_state_out",
    "robustness_conditional_baseline_trends",
    "robustness_state_wild_bootstrap",
    "robustness_pretrend_power",
    "robustness_crime_family_max_t",
    "robustness_errors"
  ),
  description = c(
    "Direct-loss continuous DID sensitivity to horizon, top-exposure trimming/winsorization, and population weights.",
    "PPML count models for reported drug-retail offenses with log population offset and direct 2020 loss.",
    "Rambachan-Roth/HonestDiD relative-magnitude sensitivity intervals for average post event-study slopes using direct 2020 loss.",
    "Pre-elimination balance and exposure descriptives by recipient-history group.",
    "Cross-sectional support summary for direct 2020 FORTASEG-loss exposure.",
    "State-level direct-loss support, missing-denominator counts, and contribution to within-state exposure variance.",
    "Highest-exposure municipalities in the preferred direct-loss sample.",
    "Comparison of municipality-clustered and state-clustered standard errors for the retained main DID and pass-through models.",
    "Leave-one-state-out diagnostics for the two central direct-loss DID outcomes.",
    "Direct-loss DID estimates with predetermined baseline covariates interacted flexibly with year.",
    "State wild-cluster bootstrap p-values for the two central direct-loss DID outcomes, using FWL residualized regressions and Webb weights.",
    "Minimum detectable linear pretrend violations for the joint pretrend tests at 80 percent power.",
    "State wild-cluster max-t and Romano-Wolf stepdown p-values for the recorded-crime outcome family.",
    "Non-fatal errors from robustness models."
  )
)

did_errors <- if (length(did_errors)) data.table::rbindlist(did_errors, fill = TRUE) else {
  data.table::data.table(robustness_family = character(), outcome = character(), spec_id = character(), error = character())
}

write_tabular(did_results, "models/robustness_did_sensitivity", csv = TRUE, parquet = TRUE)
write_tabular(ppml_results, "models/robustness_ppml_count_offset", csv = TRUE, parquet = TRUE)
write_tabular(honest_results, "models/robustness_honestdid_relative_magnitude", csv = TRUE, parquet = TRUE)
write_tabular(exposure_balance, "models/robustness_exposure_balance", csv = TRUE, parquet = TRUE)
write_tabular(exposure_support$summary, "models/robustness_exposure_support_summary", csv = TRUE, parquet = TRUE)
write_tabular(exposure_support$state_support, "models/robustness_exposure_state_support", csv = TRUE, parquet = TRUE)
write_tabular(exposure_support$top_municipalities, "models/robustness_top_exposure_municipalities", csv = TRUE, parquet = TRUE)
write_tabular(cluster_inference, "models/robustness_cluster_inference", csv = TRUE, parquet = TRUE)
write_tabular(leave_one_state, "models/robustness_leave_one_state_out", csv = TRUE, parquet = TRUE)
write_tabular(conditional_trends, "models/robustness_conditional_baseline_trends", csv = TRUE, parquet = TRUE)
write_tabular(state_wild_bootstrap, "models/robustness_state_wild_bootstrap", csv = TRUE, parquet = TRUE)
write_tabular(pretrend_power, "models/robustness_pretrend_power", csv = TRUE, parquet = TRUE)
write_tabular(crime_family_max_t_results, "models/robustness_crime_family_max_t", csv = TRUE, parquet = TRUE)
write_tabular(robustness_manifest, "models/robustness_manifest", csv = TRUE, parquet = TRUE)
write_tabular(did_errors, "models/robustness_errors", csv = TRUE, parquet = TRUE)

write_build_manifest()
message("Robustness agenda complete.")
