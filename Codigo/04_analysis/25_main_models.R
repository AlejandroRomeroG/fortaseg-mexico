source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
load_required_packages(c(required_packages, "fixest"))
setup_processed_dirs()

safe_mean <- function(x) {
  x <- as.numeric(x)
  if (all(is.na(x))) return(NA_real_)
  mean(x, na.rm = TRUE)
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

estimate_or_error <- function(expr) {
  tryCatch(
    list(model = force(expr), error = NA_character_),
    error = function(e) list(model = NULL, error = conditionMessage(e))
  )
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

add_ci <- function(dt) {
  dt[, `:=`(
    conf_low = estimate - 1.96 * std_error,
    conf_high = estimate + 1.96 * std_error
  )]
  dt[]
}

finite_sample <- function(dt, y, exposure_vars, extra_vars = character(), sample_id = "all_municipalities") {
  vars <- unique(c(y, exposure_vars, "post_2021", "cvegeo", "cve_ent", "year", "state_year", extra_vars))
  sample <- data.table::copy(dt)
  if (sample_id == "direct_2020_vs_never") {
    sample <- sample[fortaseg_direct_2020_sample == 1]
  }
  sample <- sample[stats::complete.cases(sample[, ..vars])]
  sample <- sample[is.finite(get(y))]
  for (v in exposure_vars) sample <- sample[is.finite(get(v))]
  sample[]
}

extract_event_table <- function(model, outcome_meta, exposure_meta, sample) {
  ev <- extract_coeftable(model)
  ev[, event_year := suppressWarnings(as.integer(stringr::str_extract(term, "(?<=year::)[0-9]{4}")))]
  ev <- ev[!is.na(event_year)]
  ev[, `:=`(
    estimator = "twfe_linear_benchmark",
    estimator_role = "non-primary descriptive benchmark",
    outcome = outcome_meta$outcome,
    outcome_label = outcome_meta$outcome_label,
    outcome_family = outcome_meta$outcome_family,
    outcome_unit = outcome_meta$outcome_unit,
    exposure_id = exposure_meta$exposure_id,
    exposure_var = exposure_meta$exposure_var,
    exposure_label = exposure_meta$exposure_label,
    sample_id = exposure_meta$sample_id,
    nobs = stats::nobs(model),
    municipalities = data.table::uniqueN(sample$cvegeo)
  )]
  add_ci(ev)
}

estimate_continuous_models <- function(dt, outcome_meta, exposure_meta) {
  y <- outcome_meta$outcome
  exposure_var <- exposure_meta$exposure_var
  sample <- finite_sample(
    dt,
    y = y,
    exposure_vars = exposure_var,
    sample_id = exposure_meta$sample_id
  )
  sample_row <- data.table::data.table(
    model_family = "twfe_linear_benchmark",
    outcome = y,
    outcome_label = outcome_meta$outcome_label,
    exposure_id = exposure_meta$exposure_id,
    sample_id = exposure_meta$sample_id,
    nobs_input = nrow(sample),
    municipalities = data.table::uniqueN(sample$cvegeo),
    states = data.table::uniqueN(sample$cve_ent),
    year_min = if (nrow(sample)) min(sample$year, na.rm = TRUE) else NA_integer_,
    year_max = if (nrow(sample)) max(sample$year, na.rm = TRUE) else NA_integer_
  )

  did_formula <- stats::as.formula(paste0(
    y,
    " ~ post_2021:", exposure_var,
    " | cvegeo + state_year"
  ))
  did_fit <- estimate_or_error(fixest::feols(did_formula, data = sample, cluster = ~cvegeo))
  if (is.null(did_fit$model)) {
    return(list(
      did = data.table::data.table(),
      event = data.table::data.table(),
      tests = data.table::data.table(),
      sample = sample_row,
      error = data.table::data.table(
        model_family = "twfe_linear_benchmark",
        outcome = y,
        exposure_id = exposure_meta$exposure_id,
        sample_id = exposure_meta$sample_id,
        model_type = "baseline",
        error = did_fit$error
      )
    ))
  }

  did <- extract_coeftable(did_fit$model)
  did <- did[grepl("post_2021", term) & grepl(exposure_var, term, fixed = TRUE)]
  did[, `:=`(
    estimator = "twfe_linear_benchmark",
    estimator_role = "non-primary descriptive benchmark",
    causal_interpretation = "Not an ATT or ACRT under heterogeneous dose effects",
    outcome = y,
    outcome_label = outcome_meta$outcome_label,
    outcome_family = outcome_meta$outcome_family,
    outcome_unit = outcome_meta$outcome_unit,
    exposure_id = exposure_meta$exposure_id,
    exposure_var = exposure_var,
    exposure_label = exposure_meta$exposure_label,
    sample_id = exposure_meta$sample_id,
    nobs = stats::nobs(did_fit$model),
    municipalities = data.table::uniqueN(sample$cvegeo)
  )]
  did <- add_ci(did)

  event_formula <- stats::as.formula(paste0(
    y,
    " ~ i(year, ", exposure_var, ", ref = 2020) | cvegeo + state_year"
  ))
  event_fit <- estimate_or_error(fixest::feols(event_formula, data = sample, cluster = ~cvegeo))
  if (is.null(event_fit$model)) {
    return(list(
      did = did,
      event = data.table::data.table(),
      tests = data.table::data.table(),
      sample = sample_row,
      error = data.table::data.table(
        model_family = "twfe_linear_event_benchmark",
        outcome = y,
        exposure_id = exposure_meta$exposure_id,
        sample_id = exposure_meta$sample_id,
        model_type = "event_study",
        error = event_fit$error
      )
    ))
  }

  ev <- extract_event_table(event_fit$model, outcome_meta, exposure_meta, sample)
  pre_test <- joint_wald(event_fit$model, ev[event_year < 2020, term])
  pre_test[, `:=`(
    outcome = y,
    outcome_label = outcome_meta$outcome_label,
    outcome_family = outcome_meta$outcome_family,
    exposure_id = exposure_meta$exposure_id,
    exposure_var = exposure_var,
    sample_id = exposure_meta$sample_id,
    test = "pretrend_joint",
    years = paste(sort(ev[event_year < 2020, event_year]), collapse = ", "),
    nobs = stats::nobs(event_fit$model),
    municipalities = data.table::uniqueN(sample$cvegeo)
  )]
  post_test <- joint_wald(event_fit$model, ev[event_year > 2020, term])
  post_test[, `:=`(
    outcome = y,
    outcome_label = outcome_meta$outcome_label,
    outcome_family = outcome_meta$outcome_family,
    exposure_id = exposure_meta$exposure_id,
    exposure_var = exposure_var,
    sample_id = exposure_meta$sample_id,
    test = "post_joint",
    years = paste(sort(ev[event_year > 2020, event_year]), collapse = ", "),
    nobs = stats::nobs(event_fit$model),
    municipalities = data.table::uniqueN(sample$cvegeo)
  )]

  list(
    did = did,
    event = ev,
    tests = data.table::rbindlist(list(pre_test, post_test), fill = TRUE),
    sample = sample_row,
    error = data.table::data.table()
  )
}

estimate_extensive_intensive <- function(dt, outcome_meta) {
  y <- outcome_meta$outcome
  sample <- finite_sample(
    dt,
    y = y,
    exposure_vars = c("fortaseg_received_2020", "fortaseg_2020_loss_centered_positive_pct"),
    sample_id = "direct_2020_vs_never"
  )
  formula <- stats::as.formula(paste0(
    y,
    " ~ post_2021:fortaseg_received_2020 + post_2021:fortaseg_2020_loss_centered_positive_pct",
    " | cvegeo + state_year"
  ))
  fit <- estimate_or_error(fixest::feols(formula, data = sample, cluster = ~cvegeo))
  if (is.null(fit$model)) {
    return(list(
      coefficients = data.table::data.table(),
      error = data.table::data.table(
        model_family = "extensive_intensive_did",
        outcome = y,
        exposure_id = "direct_loss_2020",
        sample_id = "direct_2020_vs_never",
        model_type = "baseline",
        error = fit$error
      )
    ))
  }
  out <- extract_coeftable(fit$model)
  out <- out[grepl("post_2021", term)]
  out[, component := data.table::fcase(
    grepl("fortaseg_received_2020", term, fixed = TRUE), "recipient_2020_at_mean_loss",
    grepl("fortaseg_2020_loss_centered_positive_pct", term, fixed = TRUE), "within_recipient_loss_slope",
    default = "other"
  )]
  out[, component_label := data.table::fcase(
    component == "recipient_2020_at_mean_loss", "2020 recipient at mean positive loss",
    component == "within_recipient_loss_slope", "Additional pp. of loss among 2020 recipients",
    default = component
  )]
  out[, `:=`(
    outcome = y,
    outcome_label = outcome_meta$outcome_label,
    outcome_family = outcome_meta$outcome_family,
    outcome_unit = outcome_meta$outcome_unit,
    exposure_id = "direct_loss_2020",
    sample_id = "direct_2020_vs_never",
    nobs = stats::nobs(fit$model),
    municipalities = data.table::uniqueN(sample$cvegeo)
  )]
  list(coefficients = add_ci(out), error = data.table::data.table())
}

estimate_ppml_narcomenudeo <- function(dt) {
  exposure_var <- "fortaseg_2020_loss_revenue_pre_covid_pct"
  vars <- c("sesnsp_narcomenudeo", exposure_var, "post_2021", "cvegeo", "cve_ent", "year", "state_year", "population")
  sample <- data.table::copy(dt[fortaseg_direct_2020_sample == 1])
  sample <- sample[stats::complete.cases(sample[, ..vars])]
  sample <- sample[
    is.finite(get(exposure_var)) &
      is.finite(population) &
      population > 0 &
      is.finite(sesnsp_narcomenudeo) &
      sesnsp_narcomenudeo >= 0
  ]
  sample[, log_population_offset := log(population)]
  formula <- stats::as.formula(paste0(
    "sesnsp_narcomenudeo ~ post_2021:", exposure_var,
    " + offset(log_population_offset) | cvegeo + state_year"
  ))
  fit <- estimate_or_error(fixest::fepois(formula, data = sample, cluster = ~cvegeo))
  if (is.null(fit$model)) {
    return(list(
      coefficients = data.table::data.table(),
      error = data.table::data.table(
        model_family = "ppml_count_offset",
        outcome = "sesnsp_narcomenudeo",
        exposure_id = "direct_loss_2020",
        sample_id = "direct_2020_vs_never",
        model_type = "baseline",
        error = fit$error
      )
    ))
  }
  out <- extract_coeftable(fit$model)
  out <- out[grepl("post_2021", term) & grepl(exposure_var, term, fixed = TRUE)]
  out[, `:=`(
    outcome = "sesnsp_narcomenudeo",
    outcome_label = "Reported retail-drug offenses",
    outcome_family = "crime_sesnsp",
    outcome_unit = "Count with log population offset",
    exposure_id = "direct_loss_2020",
    exposure_var = exposure_var,
    sample_id = "direct_2020_vs_never",
    nobs = stats::nobs(fit$model),
    municipalities = data.table::uniqueN(sample$cvegeo),
    incidence_rate_ratio = exp(estimate),
    percent_change = 100 * (exp(estimate) - 1)
  )]
  out <- add_ci(out)
  out[, `:=`(
    irr_conf_low = exp(conf_low),
    irr_conf_high = exp(conf_high)
  )]
  list(coefficients = out, error = data.table::data.table())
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
  fortaseg_never_2016_2020 = as.integer(fortaseg_never_2016_2020),
  fortaseg_past_only_2016_2019 = as.integer(fortaseg_past_only_2016_2019)
)]
panel[, fortaseg_direct_2020_sample := as.integer(fortaseg_received_2020 == 1 | fortaseg_never_2016_2020 == 1)]

positive_loss_mean <- unique(
  panel[fortaseg_received_2020 == 1, .(
    cvegeo,
    loss = fortaseg_2020_loss_revenue_pre_covid_pct
  )]
)[, mean(loss, na.rm = TRUE)]
panel[, fortaseg_2020_loss_centered_positive_pct := data.table::fifelse(
  fortaseg_received_2020 == 1,
  fortaseg_2020_loss_revenue_pre_covid_pct - positive_loss_mean,
  0
)]

main_exposure <- unique(panel[, .(
  cvegeo,
  cve_ent,
  state_name,
  municipality_name,
  fortaseg_recipient_history_group,
  fortaseg_received_2020,
  fortaseg_past_only_2016_2019,
  fortaseg_never_2016_2020,
  fortaseg_direct_2020_sample,
  fortaseg_2020_real_2020,
  fortaseg_2020_pc_real_2020,
  fortaseg_2020_coparticipation_required_real_2020,
  fortaseg_2020_coparticipation_required_pc_real_2020,
  fortaseg_2020_plus_required_match_real_2020,
  fortaseg_2020_plus_required_match_pc_real_2020,
  fortaseg_2020_plus_required_match_revenue_pre_covid_pct,
  fortaseg_2020_coparticipation_rule,
  fortaseg_2020_coparticipation_observed_status,
  fortaseg_2020_loss_revenue_pre_covid_pct,
  fortaseg_2020_loss_revenue_pre_covid_w99_pct,
  fortaseg_2020_loss_revenue_pre_covid_trim_p99_pct,
  fortaseg_2020_loss_centered_positive_pct,
  dep_fortaseg_revenue_annual_mean_pct,
  annual_dep_years_observed_2016_2020,
  revenue_2017_2019_ex_fortaseg_avg_real_2020,
  revenue_years_observed_2017_2019,
  direct_loss_denominator_missing
)])

exposure_group_manifest <- main_exposure[, .(
  municipalities = .N,
  mean_direct_loss_pct = mean(fortaseg_2020_loss_revenue_pre_covid_pct, na.rm = TRUE),
  median_direct_loss_pct = stats::median(fortaseg_2020_loss_revenue_pre_covid_pct, na.rm = TRUE),
  p90_direct_loss_pct = as.numeric(stats::quantile(fortaseg_2020_loss_revenue_pre_covid_pct, 0.90, na.rm = TRUE)),
  mean_2020_fortaseg_pc = mean(fortaseg_2020_pc_real_2020, na.rm = TRUE),
  mean_2020_required_match_pc = mean(fortaseg_2020_coparticipation_required_pc_real_2020, na.rm = TRUE),
  mean_2020_fortaseg_plus_required_match_pc = mean(fortaseg_2020_plus_required_match_pc_real_2020, na.rm = TRUE),
  mean_direct_loss_plus_required_match_pct = mean(fortaseg_2020_plus_required_match_revenue_pre_covid_pct, na.rm = TRUE),
  mean_historical_reliance_pct = mean(dep_fortaseg_revenue_annual_mean_pct, na.rm = TRUE),
  missing_direct_denominator = sum(direct_loss_denominator_missing == 1, na.rm = TRUE)
), by = fortaseg_recipient_history_group][order(fortaseg_recipient_history_group)]

model_spec_manifest <- data.table::data.table(
  model_spec = c(
    "direct_loss_twfe_linear_benchmark",
    "direct_loss_twfe_event_benchmark",
    "historical_reliance_twfe_linear_benchmark",
    "historical_reliance_twfe_event_benchmark",
    "extensive_intensive_did",
    "fiscal_pass_through_did",
    "fiscal_pass_through_event_study",
    "ppml_narcomenudeo_count_offset",
    "crime_family_direct_loss_did",
    "crime_family_direct_loss_event_study"
  ),
  exposure_id = c(
    "direct_loss_2020",
    "direct_loss_2020",
    "historical_reliance_2016_2020",
    "historical_reliance_2016_2020",
    "direct_loss_2020",
    "fortaseg_2020_pc",
    "fortaseg_2020_pc",
    "direct_loss_2020",
    "direct_loss_2020",
    "direct_loss_2020"
  ),
  exposure_var = c(
    "fortaseg_2020_loss_revenue_pre_covid_pct",
    "fortaseg_2020_loss_revenue_pre_covid_pct",
    "dep_fortaseg_revenue_annual_mean_pct",
    "dep_fortaseg_revenue_annual_mean_pct",
    "fortaseg_received_2020 + fortaseg_2020_loss_centered_positive_pct",
    "fortaseg_2020_pc_real_2020",
    "fortaseg_2020_pc_real_2020",
    "fortaseg_2020_loss_revenue_pre_covid_pct",
    "fortaseg_2020_loss_revenue_pre_covid_pct",
    "fortaseg_2020_loss_revenue_pre_covid_pct"
  ),
  sample_id = c(
    "direct_2020_vs_never",
    "direct_2020_vs_never",
    "all_municipalities",
    "all_municipalities",
    "direct_2020_vs_never",
    "direct_2020_vs_never",
    "direct_2020_vs_never",
    "direct_2020_vs_never",
    "direct_2020_vs_never",
    "direct_2020_vs_never"
  ),
  omitted_year = c(NA_integer_, 2020L, NA_integer_, 2020L, NA_integer_, NA_integer_, 2020L, NA_integer_, NA_integer_, 2020L),
  fixed_effects = "municipality + state-year",
  notes = c(
    "Non-primary TWFE benchmark: Post-2021 x 2020 FORTASEG allocation divided by average 2017-2019 non-FORTASEG revenue. The CGBS/CCK estimator in 24_cgbs_continuous_did.R is primary.",
    "Non-primary linear TWFE event benchmark for direct-loss exposure, with 2020 omitted.",
    "Non-primary TWFE benchmark using historical average annual reliance over 2016-2020.",
    "Non-primary linear TWFE event benchmark for historical reliance, with 2020 omitted.",
    "Separates the extensive 2020-recipient margin from the within-recipient direct-loss slope.",
    "Pass-through in levels: pesos of fiscal outcome per capita per peso of 2020 FORTASEG per capita; includes security spending, other expenditure, total expenditure, revenue, own-source revenue, broad federal transfers, and FORTAMUN.",
    "Event study version of the pass-through and fiscal-substitution equations.",
    "PPML model for reported retail-drug counts with log population offset.",
    "Family-wide OLS rate models for recorded crime outcomes using the preferred direct 2020 loss.",
    "Event studies for the recorded-crime family, used to report pre-trend diagnostics."
  )
)

main_outcomes <- data.table::data.table(
  outcome = c(
    "log1p_security_public_broad_expenditure_real_2020_pc",
    "sesnsp_narcomenudeo_rate_100k"
  ),
  outcome_label = c(
    "Public security spending per capita",
    "Reported retail-drug offenses"
  ),
  outcome_family = c("fiscal_security_spending", "crime_sesnsp"),
  outcome_unit = c("Log points", "Rate per 100,000 population")
)
main_outcomes <- main_outcomes[outcome %in% names(panel)]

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
    "lethal_violence",
    "lethal_violence",
    "lethal_violence",
    "reported_crime",
    "reported_crime",
    "property_crime",
    "property_crime",
    "enforcement_sensitive",
    "all_recorded_crime"
  ),
  outcome_unit = "Rate per 100,000 population"
)
crime_family_outcomes <- crime_family_outcomes[outcome %in% names(panel)]

continuous_exposures <- data.table::data.table(
  exposure_id = c("direct_loss_2020", "historical_reliance_2016_2020"),
  exposure_var = c("fortaseg_2020_loss_revenue_pre_covid_pct", "dep_fortaseg_revenue_annual_mean_pct"),
  exposure_label = c(
    "2020 FORTASEG allocation as percent of average 2017-2019 non-FORTASEG revenue",
    "Average annual FORTASEG-to-revenue ratio, 2016-2020"
  ),
  sample_id = c("direct_2020_vs_never", "all_municipalities")
)

continuous_results <- list()
for (i in seq_len(nrow(main_outcomes))) {
  outcome_meta <- as.list(main_outcomes[i])
  for (j in seq_len(nrow(continuous_exposures))) {
    exposure_meta <- as.list(continuous_exposures[j])
    continuous_results[[length(continuous_results) + 1]] <- estimate_continuous_models(
      panel,
      outcome_meta = outcome_meta,
      exposure_meta = exposure_meta
    )
  }
}

did_table <- data.table::rbindlist(lapply(continuous_results, `[[`, "did"), fill = TRUE)
event_table <- data.table::rbindlist(lapply(continuous_results, `[[`, "event"), fill = TRUE)
event_test_table <- data.table::rbindlist(lapply(continuous_results, `[[`, "tests"), fill = TRUE)
sample_table <- data.table::rbindlist(lapply(continuous_results, `[[`, "sample"), fill = TRUE)
model_errors <- data.table::rbindlist(lapply(continuous_results, `[[`, "error"), fill = TRUE)

pre_tests <- event_test_table[test == "pretrend_joint", .(
  outcome,
  exposure_id,
  sample_id,
  pretrend_statistic = statistic,
  pretrend_df = df,
  pretrend_p_value = p_value
)]
did_summary <- merge(did_table, pre_tests, by = c("outcome", "exposure_id", "sample_id"), all.x = TRUE)
did_summary[, `:=`(
  significant_05 = !is.na(p_value) & p_value < 0.05,
  pretrend_pass_05 = !is.na(pretrend_p_value) & pretrend_p_value >= 0.05
)]

crime_exposure <- data.table::data.table(
  exposure_id = "direct_loss_2020",
  exposure_var = "fortaseg_2020_loss_revenue_pre_covid_pct",
  exposure_label = "2020 FORTASEG allocation as percent of average 2017-2019 non-FORTASEG revenue",
  sample_id = "direct_2020_vs_never"
)
crime_results <- list()
for (i in seq_len(nrow(crime_family_outcomes))) {
  crime_results[[length(crime_results) + 1]] <- estimate_continuous_models(
    panel,
    outcome_meta = as.list(crime_family_outcomes[i]),
    exposure_meta = as.list(crime_exposure[1])
  )
}
crime_did_table <- data.table::rbindlist(lapply(crime_results, `[[`, "did"), fill = TRUE)
crime_event_table <- data.table::rbindlist(lapply(crime_results, `[[`, "event"), fill = TRUE)
crime_event_test_table <- data.table::rbindlist(lapply(crime_results, `[[`, "tests"), fill = TRUE)
crime_sample_table <- data.table::rbindlist(lapply(crime_results, `[[`, "sample"), fill = TRUE)
model_errors <- data.table::rbindlist(
  list(model_errors, data.table::rbindlist(lapply(crime_results, `[[`, "error"), fill = TRUE)),
  fill = TRUE
)

crime_pre_tests <- crime_event_test_table[test == "pretrend_joint", .(
  outcome,
  exposure_id,
  sample_id,
  pretrend_statistic = statistic,
  pretrend_df = df,
  pretrend_p_value = p_value
)]
crime_did_summary <- merge(crime_did_table, crime_pre_tests, by = c("outcome", "exposure_id", "sample_id"), all.x = TRUE)
if (nrow(crime_did_summary)) {
  crime_did_summary[, `:=`(
    p_value_bh = NA_real_,
    p_value_holm = NA_real_,
    significant_05 = !is.na(p_value) & p_value < 0.05,
    pretrend_pass_05 = !is.na(pretrend_p_value) & pretrend_p_value >= 0.05
  )]
  valid_p <- which(!is.na(crime_did_summary$p_value))
  if (length(valid_p)) {
    crime_did_summary[valid_p, `:=`(
      p_value_bh = stats::p.adjust(p_value, method = "BH"),
      p_value_holm = stats::p.adjust(p_value, method = "holm")
    )]
  }
  for (y in crime_did_summary$outcome) {
    pre_sd <- stats::sd(
      panel[
        fortaseg_direct_2020_sample == 1 &
          year <= 2020 &
          is.finite(get(y)),
        get(y)
      ],
      na.rm = TRUE
    )
    if (!is.finite(pre_sd) || pre_sd <= 0) pre_sd <- NA_real_
    crime_did_summary[outcome == y, `:=`(
      pre_period_sd = pre_sd,
      estimate_std = estimate / pre_sd,
      conf_low_std = conf_low / pre_sd,
      conf_high_std = conf_high / pre_sd
    )]
  }
}

extensive_results <- list()
for (i in seq_len(nrow(main_outcomes))) {
  extensive_results[[length(extensive_results) + 1]] <- estimate_extensive_intensive(
    panel,
    outcome_meta = as.list(main_outcomes[i])
  )
}
extensive_table <- data.table::rbindlist(lapply(extensive_results, `[[`, "coefficients"), fill = TRUE)
model_errors <- data.table::rbindlist(
  list(model_errors, data.table::rbindlist(lapply(extensive_results, `[[`, "error"), fill = TRUE)),
  fill = TRUE
)

pass_through_outcomes <- data.table::data.table(
  outcome = c(
    "security_public_broad_expenditure_real_2020_pc",
    "security_public_broad_expenditure_net_fortaseg_alloc_real_2020_pc",
    "other_expenditure_ex_security_public_broad_real_2020_pc",
    "total_expenditure_real_2020_pc",
    "own_source_revenue_real_2020_pc",
    "federal_transfer_chapter_revenue_real_2020_pc",
    "fortamun_monto_pagado_real_2020_pc"
  ),
  outcome_label = c(
    "Gross public security spending per capita",
    "Security spending net of annual FORTASEG allocation per capita",
    "Other municipal expenditure per capita",
    "Total municipal budget per capita",
    "Own-source revenue per capita",
    "Federal transfers per capita",
    "FORTAMUN paid per capita"
  ),
  outcome_family = c(
    "fiscal_security_spending",
    "fiscal_security_spending_net_allocation",
    "fiscal_other_spending",
    "fiscal_total_budget",
    "fiscal_own_source_revenue",
    "fiscal_federal_transfers",
    "fiscal_fortamun"
  ),
  outcome_unit = "2020 pesos per capita"
)
pass_through_outcomes <- pass_through_outcomes[outcome %in% names(panel)]
pass_through_exposure <- data.table::data.table(
  exposure_id = "fortaseg_2020_pc",
  exposure_var = "fortaseg_2020_pc_real_2020",
  exposure_label = "2020 FORTASEG allocation per capita",
  sample_id = "direct_2020_vs_never"
)
pass_through_results <- list()
for (i in seq_len(nrow(pass_through_outcomes))) {
  pass_through_results[[length(pass_through_results) + 1]] <- estimate_continuous_models(
    panel,
    outcome_meta = as.list(pass_through_outcomes[i]),
    exposure_meta = as.list(pass_through_exposure[1])
  )
}
pass_through_did <- data.table::rbindlist(lapply(pass_through_results, `[[`, "did"), fill = TRUE)
pass_through_event <- data.table::rbindlist(lapply(pass_through_results, `[[`, "event"), fill = TRUE)
pass_through_tests <- data.table::rbindlist(lapply(pass_through_results, `[[`, "tests"), fill = TRUE)
pass_through_sample <- data.table::rbindlist(lapply(pass_through_results, `[[`, "sample"), fill = TRUE)
model_errors <- data.table::rbindlist(
  list(model_errors, data.table::rbindlist(lapply(pass_through_results, `[[`, "error"), fill = TRUE)),
  fill = TRUE
)

ppml <- estimate_ppml_narcomenudeo(panel)
ppml_table <- ppml$coefficients
model_errors <- data.table::rbindlist(list(model_errors, ppml$error), fill = TRUE)

if (nrow(model_errors) == 0) {
  model_errors <- data.table::data.table(
    model_family = character(),
    outcome = character(),
    exposure_id = character(),
    sample_id = character(),
    model_type = character(),
    error = character()
  )
}

write_tabular(main_exposure, "analysis/fortaseg_main_exposure_municipality", csv = TRUE, parquet = TRUE)
write_tabular(exposure_group_manifest, "analysis/fortaseg_recipient_history_manifest", csv = TRUE, parquet = TRUE)
write_tabular(model_spec_manifest, "models/main_model_spec_manifest", csv = TRUE, parquet = TRUE)
write_tabular(main_outcomes, "models/main_outcome_manifest", csv = TRUE, parquet = TRUE)
write_tabular(crime_family_outcomes, "models/main_crime_family_outcome_manifest", csv = TRUE, parquet = TRUE)
write_tabular(did_table, "models/main_did_coefficients", csv = TRUE, parquet = TRUE)
write_tabular(did_summary, "models/main_did_summary", csv = TRUE, parquet = TRUE)
write_tabular(event_table, "models/main_event_coefficients", csv = TRUE, parquet = TRUE)
write_tabular(event_test_table, "models/main_event_tests", csv = TRUE, parquet = TRUE)
write_tabular(crime_did_table, "models/main_crime_family_did_coefficients", csv = TRUE, parquet = TRUE)
write_tabular(crime_did_summary, "models/main_crime_family_did_summary", csv = TRUE, parquet = TRUE)
write_tabular(crime_event_table, "models/main_crime_family_event_coefficients", csv = TRUE, parquet = TRUE)
write_tabular(crime_event_test_table, "models/main_crime_family_event_tests", csv = TRUE, parquet = TRUE)
write_tabular(crime_sample_table, "models/main_crime_family_model_samples", csv = TRUE, parquet = TRUE)
write_tabular(extensive_table, "models/main_extensive_intensive_coefficients", csv = TRUE, parquet = TRUE)
write_tabular(pass_through_did, "models/main_pass_through_did_coefficients", csv = TRUE, parquet = TRUE)
write_tabular(pass_through_event, "models/main_pass_through_event_coefficients", csv = TRUE, parquet = TRUE)
write_tabular(pass_through_tests, "models/main_pass_through_event_tests", csv = TRUE, parquet = TRUE)
write_tabular(ppml_table, "models/main_ppml_narcomenudeo", csv = TRUE, parquet = TRUE)
write_tabular(data.table::rbindlist(list(sample_table, pass_through_sample), fill = TRUE), "models/main_model_samples", csv = TRUE, parquet = TRUE)
write_tabular(model_errors, "models/main_model_errors", csv = TRUE, parquet = TRUE)

write_build_manifest()
message("Main models complete.")
