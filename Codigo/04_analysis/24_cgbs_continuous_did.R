source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c(required_packages, "contdid"))
setup_processed_dirs()

# Callaway, Goodman-Bacon, and Sant'Anna (CGBS) continuous-treatment DiD.
#
# The data-driven CCK estimator in contdid currently requires exactly two
# periods, one treated cohort, no covariates, and a balanced panel. Following
# the authors' recommended implementation for multi-period applications, the
# annual panel is collapsed to an equally long pre/post comparison:
#   pre:  2017-2020
#   post: 2021-2024
# Only municipalities observed in every year of the outcome-specific window
# enter the preferred estimator. The dose remains time-invariant in both rows,
# as required by contdid.

cgbs_pre_years <- 2017:2020
cgbs_post_years <- 2021:2024
cgbs_years <- c(cgbs_pre_years, cgbs_post_years)
cgbs_reference_year <- 2020L
cgbs_alpha <- 0.05
cgbs_cck_seed <- 20260711L
cgbs_event_seed <- 20261711L
cgbs_event_bootstrap_iterations <- 9999L
cgbs_support_probs <- c(0.05, 0.95)

outcomes <- data.table::data.table(
  outcome = c(
    "log1p_security_public_broad_expenditure_real_2020_pc",
    "sesnsp_narcomenudeo_rate_100k"
  ),
  outcome_label = c(
    "Public security spending per capita",
    "Recorded retail-drug offenses"
  ),
  outcome_short = c(
    "Public security spending",
    "Recorded retail-drug offenses"
  ),
  outcome_family = c("fiscal_security_spending", "crime_sesnsp"),
  outcome_unit = c("Log points", "Rate per 100,000 population")
)

panel <- read_model_input("fiscal_adjustment_panel.parquet")
panel[, `:=`(
  cvegeo = std_cvegeo_from_any(cvegeo),
  cve_ent = std_cve_ent(cve_ent),
  year = as.integer(year),
  fortaseg_received_2020 = as.integer(fortaseg_received_2020),
  fortaseg_never_2016_2020 = as.integer(fortaseg_never_2016_2020),
  fortaseg_past_only_2016_2019 = as.integer(fortaseg_past_only_2016_2019),
  dose = as.numeric(fortaseg_2020_loss_revenue_pre_covid_pct)
)]

if (panel[, anyDuplicated(paste(cvegeo, year))] > 0L) {
  stop("The model input has duplicate municipality-year keys.", call. = FALSE)
}
if (anyNA(panel$cvegeo) || anyNA(panel$year)) {
  stop("The model input has missing municipality or year keys.", call. = FALSE)
}

direct_candidate <- panel[
  (fortaseg_received_2020 == 1L | fortaseg_never_2016_2020 == 1L) &
    year %in% cgbs_years
]
candidate_meta <- unique(direct_candidate[, .(
  cvegeo,
  cve_ent,
  state_name,
  municipality_name,
  fortaseg_received_2020,
  fortaseg_never_2016_2020,
  fortaseg_past_only_2016_2019,
  dose
)])

if (candidate_meta[, anyDuplicated(cvegeo)] > 0L) {
  stop("Treatment metadata are not time-invariant within municipality.", call. = FALSE)
}
if (candidate_meta[fortaseg_never_2016_2020 == 1L & is.finite(dose), any(dose != 0)]) {
  stop("Never-recipient controls must have dose exactly equal to zero.", call. = FALSE)
}
if (candidate_meta[fortaseg_received_2020 == 1L & is.finite(dose), any(dose <= 0)]) {
  stop("2020 recipients with an observed dose must have a strictly positive dose.", call. = FALSE)
}
if (candidate_meta[, any(fortaseg_past_only_2016_2019 == 1L, na.rm = TRUE)]) {
  stop("Past-only recipients leaked into the preferred direct-loss sample.", call. = FALSE)
}

finite_ids <- candidate_meta[is.finite(dose), cvegeo]
analysis_panel <- direct_candidate[cvegeo %in% finite_ids]
analysis_meta <- candidate_meta[cvegeo %in% finite_ids]

build_cgbs_sample <- function(dt, meta, outcome_meta) {
  y <- outcome_meta$outcome
  if (!y %in% names(dt)) {
    stop("Missing CGBS outcome in model input: ", y, call. = FALSE)
  }

  coverage <- dt[, .(
    annual_rows = .N,
    distinct_years = data.table::uniqueN(year),
    complete_outcome_window = all(cgbs_years %in% year) &&
      all(is.finite(get(y)[match(cgbs_years, year)]))
  ), by = cvegeo]
  keep_ids <- coverage[
    annual_rows == length(cgbs_years) &
      distinct_years == length(cgbs_years) &
      complete_outcome_window,
    cvegeo
  ]

  annual <- data.table::copy(dt[cvegeo %in% keep_ids])
  annual <- merge(
    annual,
    meta[, .(
      cvegeo,
      treatment_group = data.table::fifelse(
        fortaseg_received_2020 == 1L,
        "2020 recipient",
        "never recipient"
      )
    )],
    by = "cvegeo",
    all.x = TRUE,
    sort = FALSE
  )
  data.table::setorder(annual, cvegeo, year)

  collapsed <- annual[, .(
    cve_ent = data.table::first(cve_ent),
    state_name = data.table::first(state_name),
    municipality_name = data.table::first(municipality_name),
    treated = data.table::first(fortaseg_received_2020),
    treatment_group = data.table::first(treatment_group),
    dose = data.table::first(dose),
    pre_years_observed = sum(year %in% cgbs_pre_years & is.finite(get(y))),
    post_years_observed = sum(year %in% cgbs_post_years & is.finite(get(y))),
    pre_outcome = mean(get(y)[year %in% cgbs_pre_years]),
    post_outcome = mean(get(y)[year %in% cgbs_post_years])
  ), by = cvegeo]
  collapsed[, `:=`(
    outcome = y,
    outcome_label = outcome_meta$outcome_label,
    outcome_short = outcome_meta$outcome_short,
    outcome_family = outcome_meta$outcome_family,
    outcome_unit = outcome_meta$outcome_unit,
    delta_outcome = post_outcome - pre_outcome
  )]
  data.table::setorder(collapsed, cvegeo)
  collapsed[, id := .I]

  if (collapsed[, any(pre_years_observed != length(cgbs_pre_years))] ||
      collapsed[, any(post_years_observed != length(cgbs_post_years))]) {
    stop("The collapsed CGBS sample is not complete in both windows.", call. = FALSE)
  }
  if (collapsed[, anyDuplicated(cvegeo)] > 0L ||
      collapsed[, any(!is.finite(pre_outcome) | !is.finite(post_outcome))]) {
    stop("The collapsed CGBS sample failed its balance checks.", call. = FALSE)
  }

  pre_rows <- collapsed[, .(
    id,
    period = 1L,
    G = data.table::fifelse(treated == 1L, 2L, 0L),
    D = dose,
    Y = pre_outcome
  )]
  post_rows <- collapsed[, .(
    id,
    period = 2L,
    G = data.table::fifelse(treated == 1L, 2L, 0L),
    D = dose,
    Y = post_outcome
  )]
  two_period <- data.table::rbindlist(list(pre_rows, post_rows))
  data.table::setorder(two_period, id, period)

  invalid_row_count <- two_period[, .N, by = id][N != 2L, .N] > 0L
  if (two_period[, anyDuplicated(paste(id, period))] > 0L || invalid_row_count) {
    stop("contdid input must contain exactly two rows per municipality.", call. = FALSE)
  }
  invalid_dose_count <- two_period[, data.table::uniqueN(D), by = id][V1 != 1L, .N] > 0L
  if (invalid_dose_count) {
    stop("The dose must remain time-invariant in the two-period panel.", call. = FALSE)
  }

  state_attrition <- merge(
    meta[, .(
      finite_dose_candidates = .N,
      finite_dose_treated = sum(fortaseg_received_2020 == 1L),
      finite_dose_controls = sum(fortaseg_never_2016_2020 == 1L)
    ), by = .(cve_ent, state_name)],
    collapsed[, .(
      included_municipalities = .N,
      included_treated = sum(treated == 1L),
      included_controls = sum(treated == 0L)
    ), by = .(cve_ent, state_name)],
    by = c("cve_ent", "state_name"),
    all = TRUE
  )
  state_attrition[, `:=`(
    outcome = y,
    outcome_label = outcome_meta$outcome_label,
    excluded_incomplete_outcome = finite_dose_candidates - included_municipalities,
    inclusion_rate = included_municipalities / finite_dose_candidates
  )]

  list(
    annual = annual,
    collapsed = collapsed,
    two_period = two_period,
    coverage = coverage,
    state_attrition = state_attrition
  )
}

estimate_cgbs_cck <- function(sample, outcome_meta, seed) {
  warnings_seen <- character()
  set.seed(seed)
  fit <- withCallingHandlers(
    contdid::cont_did(
      yname = "Y",
      tname = "period",
      idname = "id",
      dname = "D",
      data = as.data.frame(sample$two_period),
      gname = "G",
      target_parameter = "level",
      aggregation = "dose",
      treatment_type = "continuous",
      dose_est_method = "cck",
      control_group = "nevertreated",
      alp = cgbs_alpha,
      biters = 999L,
      cband = TRUE
    ),
    warning = function(w) {
      warnings_seen <<- c(warnings_seen, conditionMessage(w))
      invokeRestart("muffleWarning")
    }
  )
  sm <- summary(fit)

  binary_oracle <- sample$collapsed[
    treated == 1L,
    mean(delta_outcome)
  ] - sample$collapsed[
    treated == 0L,
    mean(delta_outcome)
  ]
  discrepancy <- as.numeric(sm$overall_att - binary_oracle)
  if (!is.finite(discrepancy) || abs(discrepancy) > 1e-8) {
    stop(
      "CGBS overall ATT does not match the binary-DiD oracle for ",
      outcome_meta$outcome,
      ". Discrepancy: ",
      format(discrepancy, scientific = TRUE),
      call. = FALSE
    )
  }

  overall <- data.table::data.table(
    estimator = "CGBS/CCK data-adaptive cubic B-spline",
    estimand = "ATT_local = E[ATT(D|D) | D > 0]",
    identifying_assumption = "Standard parallel trends in untreated potential outcomes",
    outcome = outcome_meta$outcome,
    outcome_label = outcome_meta$outcome_label,
    outcome_short = outcome_meta$outcome_short,
    outcome_family = outcome_meta$outcome_family,
    outcome_unit = outcome_meta$outcome_unit,
    estimate = as.numeric(sm$overall_att),
    std_error = as.numeric(sm$overall_att_se),
    conf_low = as.numeric(sm$overall_att - stats::qnorm(1 - cgbs_alpha / 2) * sm$overall_att_se),
    conf_high = as.numeric(sm$overall_att + stats::qnorm(1 - cgbs_alpha / 2) * sm$overall_att_se),
    p_value = 2 * stats::pnorm(-abs(as.numeric(sm$overall_att / sm$overall_att_se))),
    binary_did_oracle = binary_oracle,
    oracle_discrepancy = discrepancy,
    overall_acrt_exploratory = as.numeric(sm$overall_acrt),
    overall_acrt_std_error = as.numeric(sm$overall_acrt_se),
    acrt_interpretation = "Causal only under strong parallel trends; not a primary estimand",
    municipalities = nrow(sample$collapsed),
    treated_municipalities = sample$collapsed[, sum(treated == 1L)],
    control_municipalities = sample$collapsed[, sum(treated == 0L)],
    pre_window = paste0(min(cgbs_pre_years), "-", max(cgbs_pre_years)),
    post_window = paste0(min(cgbs_post_years), "-", max(cgbs_post_years))
  )

  curve_lengths <- c(
    length(sm$dose),
    length(sm$att.d),
    length(sm$att.d_se),
    length(sm$acrt.d),
    length(sm$acrt.d_se)
  )
  if (data.table::uniqueN(curve_lengths) != 1L) {
    stop("contdid returned incompatible curve vectors.", call. = FALSE)
  }

  curve <- data.table::data.table(
    outcome = outcome_meta$outcome,
    outcome_label = outcome_meta$outcome_label,
    outcome_short = outcome_meta$outcome_short,
    outcome_family = outcome_meta$outcome_family,
    outcome_unit = outcome_meta$outcome_unit,
    dose = as.numeric(sm$dose),
    att_d_given_d = as.numeric(sm$att.d),
    att_std_error = as.numeric(sm$att.d_se),
    att_uniform_critical_value = as.numeric(sm$att.d_crit.val),
    acrt_exploratory = as.numeric(sm$acrt.d),
    acrt_std_error = as.numeric(sm$acrt.d_se),
    acrt_uniform_critical_value = as.numeric(sm$acrt.d_crit.val)
  )
  curve <- curve[
    is.finite(dose) &
      is.finite(att_d_given_d) &
      is.finite(att_std_error)
  ]
  data.table::setorder(curve, dose)
  curve[, `:=`(
    att_pointwise_low = att_d_given_d - stats::qnorm(1 - cgbs_alpha / 2) * att_std_error,
    att_pointwise_high = att_d_given_d + stats::qnorm(1 - cgbs_alpha / 2) * att_std_error,
    att_uniform_low = att_d_given_d - att_uniform_critical_value * att_std_error,
    att_uniform_high = att_d_given_d + att_uniform_critical_value * att_std_error,
    acrt_uniform_low = acrt_exploratory - acrt_uniform_critical_value * acrt_std_error,
    acrt_uniform_high = acrt_exploratory + acrt_uniform_critical_value * acrt_std_error,
    att_estimand = "ATT(d|d): level effect of dose d versus zero for municipalities observed at d",
    att_assumption = "Standard parallel trends",
    acrt_interpretation = "Derivative of fitted curve; causal ACRT(d) only under strong parallel trends"
  )]
  support <- stats::quantile(
    sample$collapsed[treated == 1L, dose],
    probs = cgbs_support_probs,
    names = FALSE,
    type = 7
  )
  curve[, `:=`(
    support_p05 = support[1],
    support_p95 = support[2],
    interior_support = dose >= support[1] & dose <= support[2]
  )]

  requested_quantiles <- c(0.10, 0.25, 0.50, 0.75, 0.90)
  dose_quantiles <- stats::quantile(
    sample$collapsed[treated == 1L, dose],
    probs = requested_quantiles,
    names = FALSE,
    type = 7
  )
  curve_quantiles <- data.table::rbindlist(lapply(seq_along(requested_quantiles), function(i) {
    row <- curve[which.min(abs(dose - dose_quantiles[i]))]
    row[, `:=`(
      dose_quantile = requested_quantiles[i],
      target_dose = dose_quantiles[i]
    )]
    row
  }), fill = TRUE)

  warnings_table <- if (length(warnings_seen)) {
    data.table::data.table(
      outcome = outcome_meta$outcome,
      warning = unique(warnings_seen)
    )
  } else {
    data.table::data.table(outcome = character(), warning = character())
  }

  list(
    overall = overall,
    curve = curve,
    curve_quantiles = curve_quantiles,
    warnings = warnings_table
  )
}

multiplier_critical_value <- function(influence_function, iterations, alpha, seed) {
  influence_function <- as.matrix(influence_function)
  denominators <- sqrt(colSums(influence_function^2))
  if (any(!is.finite(denominators) | denominators <= 0)) {
    stop("Invalid event-study influence-function scale.", call. = FALSE)
  }
  n <- nrow(influence_function)
  max_statistics <- numeric(iterations)
  set.seed(seed)
  chunk_size <- 250L
  starts <- seq.int(1L, iterations, by = chunk_size)
  for (start in starts) {
    end <- min(iterations, start + chunk_size - 1L)
    draws <- matrix(stats::rnorm((end - start + 1L) * n), nrow = end - start + 1L)
    standardized <- draws %*% influence_function
    standardized <- sweep(standardized, 2L, denominators, "/")
    max_statistics[start:end] <- apply(abs(standardized), 1L, max)
  }
  list(
    critical_value = as.numeric(stats::quantile(max_statistics, 1 - alpha, names = FALSE, type = 8)),
    max_statistics = max_statistics
  )
}

estimate_cgbs_event_study <- function(sample, outcome_meta, seed) {
  annual <- sample$annual[, .(
    cvegeo,
    year,
    treated = fortaseg_received_2020,
    outcome_value = get(outcome_meta$outcome)
  )]
  wide <- data.table::dcast(
    annual,
    cvegeo + treated ~ year,
    value.var = "outcome_value"
  )
  data.table::setorder(wide, cvegeo)
  event_years <- setdiff(cgbs_years, cgbs_reference_year)
  delta <- vapply(event_years, function(y) {
    wide[[as.character(y)]] - wide[[as.character(cgbs_reference_year)]]
  }, numeric(nrow(wide)))
  colnames(delta) <- as.character(event_years)
  treated <- as.integer(wide$treated)
  p_treated <- mean(treated)
  if (!is.finite(p_treated) || p_treated <= 0 || p_treated >= 1) {
    stop("The event study requires both treated and untreated municipalities.", call. = FALSE)
  }

  treated_means <- colMeans(delta[treated == 1L, , drop = FALSE])
  control_means <- colMeans(delta[treated == 0L, , drop = FALSE])
  estimate <- treated_means - control_means
  influence_function <-
    (treated / p_treated) * sweep(delta, 2L, treated_means, "-") -
    ((1L - treated) / (1 - p_treated)) * sweep(delta, 2L, control_means, "-")
  n <- nrow(delta)
  std_error <- sqrt(colSums(influence_function^2)) / n
  covariance <- crossprod(influence_function) / n^2

  bootstrap <- multiplier_critical_value(
    influence_function,
    iterations = cgbs_event_bootstrap_iterations,
    alpha = cgbs_alpha,
    seed = seed
  )

  event <- data.table::data.table(
    outcome = outcome_meta$outcome,
    outcome_label = outcome_meta$outcome_label,
    outcome_short = outcome_meta$outcome_short,
    outcome_family = outcome_meta$outcome_family,
    outcome_unit = outcome_meta$outcome_unit,
    event_year = event_years,
    event_time = event_years - 2021L,
    estimate = as.numeric(estimate),
    std_error = as.numeric(std_error),
    pointwise_low = as.numeric(estimate - stats::qnorm(1 - cgbs_alpha / 2) * std_error),
    pointwise_high = as.numeric(estimate + stats::qnorm(1 - cgbs_alpha / 2) * std_error),
    uniform_critical_value = bootstrap$critical_value,
    uniform_low = as.numeric(estimate - bootstrap$critical_value * std_error),
    uniform_high = as.numeric(estimate + bootstrap$critical_value * std_error),
    reference_year = cgbs_reference_year,
    estimator = "CGBS aggregate level-effect event study (binary positive-dose aggregation)",
    estimand = "ATT_local,event(year)",
    municipalities = n,
    treated_municipalities = sum(treated == 1L),
    control_municipalities = sum(treated == 0L)
  )
  reference_row <- event[1L]
  reference_row[, `:=`(
    event_year = cgbs_reference_year,
    event_time = -1L,
    estimate = 0,
    std_error = NA_real_,
    pointwise_low = 0,
    pointwise_high = 0,
    uniform_low = 0,
    uniform_high = 0
  )]
  event <- data.table::rbindlist(list(event, reference_row), fill = TRUE)
  data.table::setorder(event, event_year)

  pre_positions <- which(event_years < cgbs_reference_year)
  pre_estimate <- estimate[pre_positions]
  pre_covariance <- covariance[pre_positions, pre_positions, drop = FALSE]
  wald_statistic <- tryCatch(
    as.numeric(t(pre_estimate) %*% qr.solve(pre_covariance, pre_estimate)),
    error = function(e) NA_real_
  )
  wald_df <- length(pre_positions)
  wald_p <- if (is.finite(wald_statistic)) {
    stats::pchisq(wald_statistic, df = wald_df, lower.tail = FALSE)
  } else {
    NA_real_
  }
  observed_max_t <- max(abs(pre_estimate / std_error[pre_positions]))

  pre_if <- influence_function[, pre_positions, drop = FALSE]
  pre_bootstrap <- multiplier_critical_value(
    pre_if,
    iterations = cgbs_event_bootstrap_iterations,
    alpha = cgbs_alpha,
    seed = seed + 1L
  )
  max_t_p <- mean(pre_bootstrap$max_statistics >= observed_max_t)

  tests <- data.table::data.table(
    outcome = outcome_meta$outcome,
    outcome_label = outcome_meta$outcome_label,
    test = c("joint_pretrend_wald", "joint_pretrend_multiplier_max_t"),
    statistic = c(wald_statistic, observed_max_t),
    df = c(wald_df, NA_integer_),
    p_value = c(wald_p, max_t_p),
    years = paste(event_years[pre_positions], collapse = ", "),
    reference_year = cgbs_reference_year,
    bootstrap_iterations = c(NA_integer_, cgbs_event_bootstrap_iterations),
    municipalities = n,
    treated_municipalities = sum(treated == 1L),
    control_municipalities = sum(treated == 0L)
  )

  list(event = event, tests = tests)
}

sample_results <- vector("list", nrow(outcomes))
model_results <- vector("list", nrow(outcomes))
event_results <- vector("list", nrow(outcomes))

for (i in seq_len(nrow(outcomes))) {
  outcome_meta <- as.list(outcomes[i])
  sample_results[[i]] <- build_cgbs_sample(
    analysis_panel,
    analysis_meta,
    outcome_meta
  )
  model_results[[i]] <- estimate_cgbs_cck(
    sample_results[[i]],
    outcome_meta,
    seed = cgbs_cck_seed + i - 1L
  )
  event_results[[i]] <- estimate_cgbs_event_study(
    sample_results[[i]],
    outcome_meta,
    seed = cgbs_event_seed + i - 1L
  )
}

overall_att <- data.table::rbindlist(lapply(model_results, `[[`, "overall"), fill = TRUE)
att_curve <- data.table::rbindlist(lapply(model_results, `[[`, "curve"), fill = TRUE)
att_curve_quantiles <- data.table::rbindlist(lapply(model_results, `[[`, "curve_quantiles"), fill = TRUE)
event_study <- data.table::rbindlist(lapply(event_results, `[[`, "event"), fill = TRUE)
event_tests <- data.table::rbindlist(lapply(event_results, `[[`, "tests"), fill = TRUE)
collapsed_panel <- data.table::rbindlist(lapply(sample_results, `[[`, "collapsed"), fill = TRUE)
state_attrition <- data.table::rbindlist(lapply(sample_results, `[[`, "state_attrition"), fill = TRUE)
warnings_table <- data.table::rbindlist(lapply(model_results, `[[`, "warnings"), fill = TRUE)

sample_audit <- data.table::rbindlist(lapply(seq_len(nrow(outcomes)), function(i) {
  sample <- sample_results[[i]]
  outcome_meta <- as.list(outcomes[i])
  data.table::data.table(
    outcome = outcome_meta$outcome,
    outcome_label = outcome_meta$outcome_label,
    direct_sample_candidates = candidate_meta[, .N],
    candidate_treated = candidate_meta[, sum(fortaseg_received_2020 == 1L)],
    candidate_controls = candidate_meta[, sum(fortaseg_never_2016_2020 == 1L)],
    missing_or_invalid_dose = candidate_meta[, sum(!is.finite(dose))],
    finite_dose_candidates = analysis_meta[, .N],
    complete_window_municipalities = nrow(sample$collapsed),
    complete_window_treated = sample$collapsed[, sum(treated == 1L)],
    complete_window_controls = sample$collapsed[, sum(treated == 0L)],
    excluded_incomplete_outcome = analysis_meta[, .N] - nrow(sample$collapsed),
    complete_window_rate = nrow(sample$collapsed) / analysis_meta[, .N],
    positive_dose_min = sample$collapsed[treated == 1L, min(dose)],
    positive_dose_p05 = sample$collapsed[treated == 1L, stats::quantile(dose, 0.05, names = FALSE)],
    positive_dose_median = sample$collapsed[treated == 1L, stats::median(dose)],
    positive_dose_p95 = sample$collapsed[treated == 1L, stats::quantile(dose, 0.95, names = FALSE)],
    positive_dose_max = sample$collapsed[treated == 1L, max(dose)],
    pre_window = paste0(min(cgbs_pre_years), "-", max(cgbs_pre_years)),
    post_window = paste0(min(cgbs_post_years), "-", max(cgbs_post_years)),
    complete_years_required = length(cgbs_years)
  )
}), fill = TRUE)

validation_checks <- overall_att[, .(
  outcome,
  check = "overall_att_equals_binary_did_oracle",
  observed = estimate,
  expected = binary_did_oracle,
  tolerance = 1e-8,
  absolute_discrepancy = abs(oracle_discrepancy),
  passed = abs(oracle_discrepancy) <= 1e-8
)]

estimation_config <- data.table::data.table(
  setting = c(
    "paper_version",
    "primary_estimator",
    "primary_curve_estimand",
    "primary_summary_estimand",
    "pre_window",
    "post_window",
    "annual_balance_rule",
    "comparison_group",
    "dose_definition",
    "curve_reporting_support",
    "cck_seed",
    "cck_internal_bootstrap_iterations",
    "event_multiplier_bootstrap_iterations",
    "event_seed",
    "covariates",
    "state_year_fixed_effects",
    "acrt_status",
    "contdid_version",
    "npiv_version",
    "R_version"
  ),
  value = c(
    "Callaway, Goodman-Bacon, and Sant'Anna, draft 2025-12-31",
    "contdid::cont_did with dose_est_method='cck'",
    "ATT(d|d)",
    "ATT_local = E[ATT(D|D) | D > 0]",
    paste0(min(cgbs_pre_years), "-", max(cgbs_pre_years)),
    paste0(min(cgbs_post_years), "-", max(cgbs_post_years)),
    "All annual outcomes observed in all eight years",
    "Municipalities that never received FORTASEG in 2016-2020",
    "2020 FORTASEG allocation / mean 2017-2019 non-FORTASEG revenue, percentage points",
    "Interior p5-p95 of positive dose (fit uses full positive support)",
    as.character(cgbs_cck_seed),
    "999 (hard-coded by contdid 0.1.0 CCK branch)",
    as.character(cgbs_event_bootstrap_iterations),
    as.character(cgbs_event_seed),
    "None; contdid 0.1.0 does not support covariates",
    "Not included; retained only in the separate TWFE benchmark",
    "Exploratory only; causal interpretation requires strong parallel trends",
    as.character(utils::packageVersion("contdid")),
    as.character(utils::packageVersion("npiv")),
    R.version.string
  )
)

if (!all(validation_checks$passed)) {
  stop("At least one CGBS validation check failed.", call. = FALSE)
}

write_tabular(overall_att, "models/main_cgbs_overall_att", csv = TRUE, parquet = TRUE)
write_tabular(att_curve, "models/main_cgbs_att_curve", csv = TRUE, parquet = TRUE)
write_tabular(att_curve_quantiles, "models/main_cgbs_att_curve_quantiles", csv = TRUE, parquet = TRUE)
write_tabular(event_study, "models/main_cgbs_event_study", csv = TRUE, parquet = TRUE)
write_tabular(event_tests, "models/main_cgbs_event_tests", csv = TRUE, parquet = TRUE)
write_tabular(collapsed_panel, "models/main_cgbs_collapsed_panel", csv = TRUE, parquet = TRUE)
write_tabular(sample_audit, "models/main_cgbs_sample_audit", csv = TRUE, parquet = TRUE)
write_tabular(state_attrition, "models/main_cgbs_sample_attrition_state", csv = TRUE, parquet = TRUE)
write_tabular(validation_checks, "models/main_cgbs_validation_checks", csv = TRUE, parquet = TRUE)
write_tabular(estimation_config, "models/main_cgbs_estimation_config", csv = TRUE, parquet = TRUE)
write_tabular(warnings_table, "models/main_cgbs_warnings", csv = TRUE, parquet = TRUE)

write_build_manifest()
message("CGBS continuous-treatment DID complete.")
