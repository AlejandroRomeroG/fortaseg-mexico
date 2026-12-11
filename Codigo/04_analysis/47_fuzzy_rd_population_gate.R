source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c(required_packages, "rdrobust", "rddensity", "fixest"))
setup_processed_dirs()

# Outcome-blind feasibility gate for the statutory 100,000-inhabitant rule.
# This script uses treatment assignment and pre-FORTASEG outcomes only. Post-2018
# mechanism and security outcomes are intentionally estimated in a later script.

cutoff_population <- 100000
fixed_bandwidths <- c(10000, 15000, 20000, 30000, 50000)
primary_balance_bandwidth <- 20000

read_processed <- function(relative_path) {
  path <- file.path(processed_dir, relative_path)
  if (!file.exists(path)) stop("Missing processed input: ", path, call. = FALSE)
  data.table::as.data.table(arrow::read_parquet(path))
}

finite_num <- function(x) is.finite(as.numeric(x))

aggregate_allocations <- function() {
  x <- read_processed("fortaseg/fortaseg_allocations_municipality_year.parquet")
  x[, `:=`(
    cvegeo = std_cvegeo_from_any(cvegeo),
    year = as.integer(year),
    amount_nominal = as.numeric(amount_nominal)
  )]
  x[, .(
    amount_nominal = sum(amount_nominal, na.rm = TRUE),
    allocation_records = .N,
    amount_types = paste(sort(unique(amount_type)), collapse = "; ")
  ), by = .(year, cvegeo)]
}

build_rule_year <- function(
  rule_year,
  population_year,
  population_path,
  population_source_id
) {
  pop <- read_processed(population_path)
  pop[, `:=`(
    cvegeo = std_cvegeo_from_any(cvegeo),
    year = as.integer(year),
    population = as.numeric(population)
  )]
  pop <- pop[year == population_year]
  if (pop[, anyDuplicated(cvegeo)] > 0L) {
    stop("Population vintage is not unique for rule year ", rule_year, ".", call. = FALSE)
  }

  allocations <- aggregate_allocations()[year == rule_year]
  out <- merge(pop, allocations, by = "cvegeo", all.x = TRUE, sort = FALSE)
  out[, `:=`(
    rule_year = as.integer(rule_year),
    population_reference_year = as.integer(population_year),
    population_source_id = population_source_id,
    amount_nominal = data.table::fcoalesce(amount_nominal, 0),
    allocation_records = data.table::fcoalesce(allocation_records, 0L),
    received_fortaseg = as.integer(data.table::fcoalesce(amount_nominal, 0) > 0),
    above_100k = as.integer(population >= cutoff_population),
    running_population = population - cutoff_population,
    amount_nominal_millions = amount_nominal / 1e6
  )]
  out[, selection_route_observed := data.table::fcase(
    received_fortaseg == 1L & above_100k == 1L, "population_threshold_or_union",
    received_fortaseg == 1L & above_100k == 0L, "special_criterion_below_100k",
    default = "not_selected"
  )]
  out[]
}

rule_2019 <- build_rule_year(
  rule_year = 2019,
  population_year = 2018,
  population_path = "conapo/population_municipality_year_rule_vintage_2010_2030.parquet",
  population_source_id = "CONAPO_municipal_2010_2030_archived_2013"
)
rule_2020 <- build_rule_year(
  rule_year = 2020,
  population_year = 2019,
  population_path = "conapo/population_municipality_year_rule_vintage_2015_2030.parquet",
  population_source_id = "CONAPO_municipal_2015_2030_files_2019_08_23"
)
rule_panel <- data.table::rbindlist(list(rule_2019, rule_2020), fill = TRUE)
data.table::setorder(rule_panel, rule_year, running_population, cvegeo)

if (rule_panel[, anyDuplicated(paste(rule_year, cvegeo))] > 0L) {
  stop("Rule-year RD input is not unique by rule year and municipality.", call. = FALSE)
}
if (rule_panel[, any(population <= 0 | is.na(population))]) {
  stop("Rule-year RD input has missing or non-positive population.", call. = FALSE)
}

rule_contract <- rule_panel[, .(
  universe_municipalities = .N,
  beneficiaries = sum(received_fortaseg),
  above_100k = sum(above_100k),
  selected_above_100k = sum(received_fortaseg == 1L & above_100k == 1L),
  selected_below_100k = sum(received_fortaseg == 1L & above_100k == 0L),
  selected_below_50k = sum(received_fortaseg == 1L & population < 50000),
  population_exactly_100k = sum(population == cutoff_population),
  population_min = min(population),
  population_max = max(population),
  source_id = population_source_id[1]
), by = .(rule_year, population_reference_year)]

rdrobust_tidy <- function(dt, outcome, spec_id, bwselect = NULL, h = NULL, b = NULL) {
  z <- dt[finite_num(running_population) & finite_num(get(outcome))]
  args <- list(
    y = as.numeric(z[[outcome]]),
    x = as.numeric(z$running_population),
    c = 0,
    p = 1,
    q = 2,
    kernel = "triangular",
    vce = "nn",
    masspoints = "adjust"
  )
  if (!is.null(bwselect)) args$bwselect <- bwselect
  if (!is.null(h)) args$h <- c(h, h)
  if (!is.null(b)) args$b <- c(b, b)
  fit <- tryCatch(do.call(rdrobust::rdrobust, args), error = function(e) e)
  if (inherits(fit, "error")) {
    return(data.table::data.table(
      rule_year = unique(z$rule_year), outcome = outcome, spec_id = spec_id,
      status = "error", error_message = conditionMessage(fit)
    ))
  }
  data.table::data.table(
    rule_year = unique(z$rule_year),
    outcome = outcome,
    spec_id = spec_id,
    status = "ok",
    bwselect = fit$bwselect,
    bandwidth_left = as.numeric(fit$bws[1, 1]),
    bandwidth_right = as.numeric(fit$bws[1, 2]),
    bias_bandwidth_left = as.numeric(fit$bws[2, 1]),
    bias_bandwidth_right = as.numeric(fit$bws[2, 2]),
    estimate_conventional = as.numeric(fit$coef[1, 1]),
    estimate_bias_corrected = as.numeric(fit$coef[2, 1]),
    std_error_robust = as.numeric(fit$se[3, 1]),
    p_value_robust = as.numeric(fit$pv[3, 1]),
    conf_low_robust = as.numeric(fit$ci[3, 1]),
    conf_high_robust = as.numeric(fit$ci[3, 2]),
    observations_left = as.integer(fit$N[1]),
    observations_right = as.integer(fit$N[2]),
    effective_left = as.integer(fit$N_h[1]),
    effective_right = as.integer(fit$N_h[2]),
    unique_left = as.integer(fit$M[1]),
    unique_right = as.integer(fit$M[2]),
    kernel = fit$kernel,
    vce = fit$vce,
    masspoints = fit$masspoints,
    error_message = NA_character_
  )
}

local_linear_tidy <- function(dt, outcome, bandwidth, cutoff_shift = 0, donut = 0) {
  z <- data.table::copy(dt)
  z[, running_test := running_population - cutoff_shift]
  z <- z[
    finite_num(running_test) & finite_num(get(outcome)) &
      abs(running_test) <= bandwidth & abs(running_test) >= donut
  ]
  z[, `:=`(
    above_test = as.integer(running_test >= 0),
    triangular_weight = pmax(1 - abs(running_test) / bandwidth, 0),
    outcome_value = as.numeric(get(outcome))
  )]
  if (z[, uniqueN(above_test)] < 2L || nrow(z) < 12L) {
    return(data.table::data.table(
      rule_year = unique(dt$rule_year), outcome = outcome,
      bandwidth = bandwidth, cutoff_shift = cutoff_shift, donut = donut,
      status = "insufficient_support"
    ))
  }
  fit <- tryCatch(
    fixest::feols(
      outcome_value ~ above_test * running_test,
      data = z,
      weights = ~triangular_weight,
      vcov = "hetero",
      notes = FALSE,
      warn = FALSE
    ),
    error = function(e) e
  )
  if (inherits(fit, "error")) {
    return(data.table::data.table(
      rule_year = unique(dt$rule_year), outcome = outcome,
      bandwidth = bandwidth, cutoff_shift = cutoff_shift, donut = donut,
      status = "error", error_message = conditionMessage(fit)
    ))
  }
  ct <- fixest::coeftable(fit)
  if (!"above_test" %in% rownames(ct)) {
    return(data.table::data.table(
      rule_year = unique(dt$rule_year), outcome = outcome,
      bandwidth = bandwidth, cutoff_shift = cutoff_shift, donut = donut,
      status = "coefficient_missing"
    ))
  }
  est <- as.numeric(ct["above_test", "Estimate"])
  se <- as.numeric(ct["above_test", "Std. Error"])
  data.table::data.table(
    rule_year = unique(z$rule_year),
    outcome = outcome,
    bandwidth = bandwidth,
    cutoff_shift = cutoff_shift,
    donut = donut,
    status = "ok",
    estimate = est,
    std_error = se,
    p_value = 2 * stats::pnorm(-abs(est / se)),
    conf_low = est - stats::qnorm(0.975) * se,
    conf_high = est + stats::qnorm(0.975) * se,
    observations = nrow(z),
    observations_left = z[running_test < 0, .N],
    observations_right = z[running_test >= 0, .N],
    mean_left = z[running_test < 0, mean(outcome_value)],
    mean_right = z[running_test >= 0, mean(outcome_value)]
  )
}

first_stage_rbc <- data.table::rbindlist(lapply(c(2019L, 2020L), function(y) {
  dt <- rule_panel[rule_year == y]
  data.table::rbindlist(list(
    rdrobust_tidy(dt, "received_fortaseg", "mserd", bwselect = "mserd"),
    rdrobust_tidy(dt, "received_fortaseg", "cerrd", bwselect = "cerrd"),
    data.table::rbindlist(lapply(fixed_bandwidths, function(h) {
      rdrobust_tidy(
        dt, "received_fortaseg", paste0("fixed_h", h),
        h = h, b = 1.5 * h
      )
    }), fill = TRUE)
  ), fill = TRUE)
}), fill = TRUE)

first_stage_fixed <- data.table::rbindlist(lapply(c(2019L, 2020L), function(y) {
  data.table::rbindlist(lapply(fixed_bandwidths, function(h) {
    local_linear_tidy(
      rule_panel[rule_year == y],
      outcome = "received_fortaseg",
      bandwidth = h
    )
  }), fill = TRUE)
}), fill = TRUE)

amount_first_stage_fixed <- data.table::rbindlist(lapply(c(2019L, 2020L), function(y) {
  data.table::rbindlist(lapply(fixed_bandwidths, function(h) {
    local_linear_tidy(
      rule_panel[rule_year == y],
      outcome = "amount_nominal_millions",
      bandwidth = h
    )
  }), fill = TRUE)
}), fill = TRUE)

density_diagnostics <- data.table::rbindlist(lapply(c(2019L, 2020L), function(y) {
  dt <- rule_panel[rule_year == y]
  fit <- rddensity::rddensity(dt$running_population, c = 0)
  data.table::data.table(
    rule_year = y,
    observations = fit$N$full,
    observations_left = fit$N$left,
    observations_right = fit$N$right,
    effective_left = fit$N$eff_left,
    effective_right = fit$N$eff_right,
    bandwidth_left = fit$h$left,
    bandwidth_right = fit$h$right,
    density_difference = fit$hat$diff,
    test_statistic_jackknife = fit$test$t_jk,
    p_value_jackknife = fit$test$p_jk,
    interpretation = paste(
      "Diagnostic only: the running variable is a centrally produced population projection,",
      "not a municipality-chosen score; discrete mass points are adjusted by rddensity."
    )
  )
}), fill = TRUE)

# Pre-FORTASEG balance and pretrend diagnostics. The 2019 rule cohort is primary;
# the 2020 cohort is retained but is restricted to difference-in-discontinuities
# because its baseline continuity is weaker.
analysis_panel <- read_model_input("fiscal_adjustment_panel.parquet")
analysis_panel[, `:=`(cvegeo = std_cvegeo_from_any(cvegeo), year = as.integer(year))]

balance_meta <- data.table::data.table(
  variable = c(
    "marginalization_index_normalized",
    "sesnsp_homicide_doloso_rate_100k",
    "sesnsp_total_reported_crimes_rate_100k",
    "homicide_occurrence_deaths_rate_100k",
    "sesnsp_narcomenudeo_rate_100k",
    "total_revenue_real_2020_pc",
    "own_source_revenue_real_2020_pc"
  ),
  label = c(
    "Normalized marginalization index",
    "Recorded intentional homicide rate",
    "Total recorded-crime rate",
    "INEGI occurrence homicide rate",
    "Recorded retail-drug offense rate",
    "Total municipal revenue per capita",
    "Own-source municipal revenue per capita"
  ),
  family = c(rep("primary_preprogram_balance", 4), rep("secondary_preprogram_balance", 3))
)

baseline_2015 <- analysis_panel[year == 2015L, c("cvegeo", balance_meta$variable), with = FALSE]
data.table::setnames(
  baseline_2015,
  balance_meta$variable,
  paste0(balance_meta$variable, "__level_2015")
)

pretrend_variables <- setdiff(balance_meta$variable, "marginalization_index_normalized")
pre_2015 <- analysis_panel[year == 2015L, c("cvegeo", pretrend_variables), with = FALSE]
pre_2018 <- analysis_panel[year == 2018L, c("cvegeo", pretrend_variables), with = FALSE]
data.table::setnames(pre_2015, pretrend_variables, paste0(pretrend_variables, "__2015"))
data.table::setnames(pre_2018, pretrend_variables, paste0(pretrend_variables, "__2018"))
pretrend <- merge(pre_2015, pre_2018, by = "cvegeo", all = TRUE)
for (v in pretrend_variables) {
  pretrend[, paste0(v, "__change_2015_2018") :=
             as.numeric(get(paste0(v, "__2018"))) - as.numeric(get(paste0(v, "__2015")))]
}
pretrend <- pretrend[, c("cvegeo", paste0(pretrend_variables, "__change_2015_2018")), with = FALSE]

balance_data <- merge(baseline_2015, pretrend, by = "cvegeo", all = TRUE)
balance_specs <- data.table::rbindlist(list(
  balance_meta[, .(
    outcome = paste0(variable, "__level_2015"),
    label,
    family,
    diagnostic_type = "level_2015"
  )],
  balance_meta[variable %in% pretrend_variables, .(
    outcome = paste0(variable, "__change_2015_2018"),
    label = paste0("2015-2018 change: ", label),
    family = "preprogram_trend",
    diagnostic_type = "change_2015_2018"
  )]
), fill = TRUE)

balance_results <- data.table::rbindlist(lapply(c(2019L, 2020L), function(y) {
  dt <- merge(
    rule_panel[rule_year == y, .(cvegeo, rule_year, running_population)],
    balance_data,
    by = "cvegeo",
    all.x = TRUE
  )
  data.table::rbindlist(lapply(seq_len(nrow(balance_specs)), function(i) {
    spec <- balance_specs[i]
    out <- local_linear_tidy(
      dt,
      outcome = spec$outcome,
      bandwidth = primary_balance_bandwidth
    )
    out[, `:=`(
      label = spec$label,
      family = spec$family,
      diagnostic_type = spec$diagnostic_type
    )]
    out
  }), fill = TRUE)
}), fill = TRUE)
balance_results[status == "ok", p_value_holm := stats::p.adjust(p_value, method = "holm"),
                by = .(rule_year, family)]

donut_sensitivity <- data.table::rbindlist(lapply(c(2019L, 2020L), function(y) {
  data.table::rbindlist(lapply(c(0, 1000, 2500), function(donut) {
    local_linear_tidy(
      rule_panel[rule_year == y],
      outcome = "received_fortaseg",
      bandwidth = 20000,
      donut = donut
    )
  }), fill = TRUE)
}), fill = TRUE)

placebo_cutoffs <- data.table::rbindlist(lapply(c(2019L, 2020L), function(y) {
  data.table::rbindlist(lapply(c(-20000, 20000), function(shift) {
    local_linear_tidy(
      rule_panel[rule_year == y],
      outcome = "received_fortaseg",
      bandwidth = 20000,
      cutoff_shift = shift
    )
  }), fill = TRUE)
}), fill = TRUE)
placebo_cutoffs[, placebo_population_cutoff := cutoff_population + cutoff_shift]

bin_width <- 5000
rd_bins <- rule_panel[
  abs(running_population) <= 50000,
  .(
    municipalities = .N,
    mean_running_population = mean(running_population),
    receipt_rate = mean(received_fortaseg),
    mean_amount_nominal_millions = mean(amount_nominal_millions)
  ),
  by = .(
    rule_year,
    bin = floor(running_population / bin_width) * bin_width
  )
][order(rule_year, bin)]

primary_rbc <- first_stage_rbc[rule_year == 2019L & spec_id == "mserd" & status == "ok"]
primary_fixed <- first_stage_fixed[
  rule_year == 2019L & bandwidth %in% c(20000, 30000, 50000) & status == "ok"
]
primary_balance <- balance_results[
  rule_year == 2019L & family == "primary_preprogram_balance" & status == "ok"
]
secondary_balance <- balance_results[
  rule_year == 2020L & family == "primary_preprogram_balance" & status == "ok"
]

gate_checks <- data.table::rbindlist(list(
  data.table::data.table(
    check_id = "rule_contract_2019",
    severity = "critical",
    status = if (
      rule_contract[rule_year == 2019L,
                    beneficiaries == 252L & above_100k == 234L &
                      selected_above_100k == 234L & selected_below_50k == 0L]
    ) "pass" else "fail",
    evidence = paste0(
      "beneficiaries=", rule_contract[rule_year == 2019L, beneficiaries],
      "; above=", rule_contract[rule_year == 2019L, above_100k],
      "; selected_above=", rule_contract[rule_year == 2019L, selected_above_100k]
    )
  ),
  data.table::data.table(
    check_id = "rule_contract_2020",
    severity = "critical",
    status = if (
      rule_contract[rule_year == 2020L,
                    beneficiaries == 286L & above_100k == 238L &
                      selected_above_100k == 238L & selected_below_50k == 0L]
    ) "pass" else "fail",
    evidence = paste0(
      "beneficiaries=", rule_contract[rule_year == 2020L, beneficiaries],
      "; above=", rule_contract[rule_year == 2020L, above_100k],
      "; selected_above=", rule_contract[rule_year == 2020L, selected_above_100k]
    )
  ),
  data.table::data.table(
    check_id = "primary_first_stage_rbc",
    severity = "critical",
    status = if (
      nrow(primary_rbc) == 1L && primary_rbc$estimate_bias_corrected > 0.20 &&
        primary_rbc$conf_low_robust > 0 && primary_rbc$effective_left >= 20L &&
        primary_rbc$effective_right >= 20L
    ) "pass" else "fail",
    evidence = if (nrow(primary_rbc)) paste0(
      "RBC estimate=", round(primary_rbc$estimate_bias_corrected, 3),
      "; robust CI=[", round(primary_rbc$conf_low_robust, 3), ", ",
      round(primary_rbc$conf_high_robust, 3), "]",
      "; effective N L/R=", primary_rbc$effective_left, "/", primary_rbc$effective_right
    ) else "Primary rdrobust fit unavailable"
  ),
  data.table::data.table(
    check_id = "primary_first_stage_fixed_bandwidth_stability",
    severity = "critical",
    status = if (
      nrow(primary_fixed) == 3L && all(primary_fixed$estimate > 0.20) &&
        all(primary_fixed$conf_low > 0)
    ) "pass" else "fail",
    evidence = paste0(
      "fixed estimates h20/30/50k=",
      paste(round(primary_fixed$estimate, 3), collapse = "/")
    )
  ),
  data.table::data.table(
    check_id = "primary_preprogram_balance",
    severity = "critical",
    status = if (
      nrow(primary_balance) == 4L && !any(primary_balance$p_value_holm < 0.05, na.rm = TRUE)
    ) "pass" else "fail",
    evidence = paste0(
      "Holm-adjusted p-values=",
      paste(round(primary_balance$p_value_holm, 3), collapse = "/")
    )
  ),
  data.table::data.table(
    check_id = "primary_density_diagnostic",
    severity = "warning",
    status = if (density_diagnostics[rule_year == 2019L, p_value_jackknife] >= 0.05) "pass" else "warn",
    evidence = paste0(
      "rddensity jackknife p=",
      round(density_diagnostics[rule_year == 2019L, p_value_jackknife], 4),
      "; centrally projected score"
    )
  ),
  data.table::data.table(
    check_id = "secondary_2020_baseline_continuity",
    severity = "warning",
    status = if (!any(secondary_balance$p_value_holm < 0.05, na.rm = TRUE)) "pass" else "warn",
    evidence = paste0(
      "Holm-adjusted p-values=",
      paste(round(secondary_balance$p_value_holm, 3), collapse = "/"),
      "; 2020 estimates must use changes/difference-in-discontinuities"
    )
  )
), fill = TRUE)

critical_failures <- gate_checks[severity == "critical" & status == "fail", .N]
overall_gate <- data.table::data.table(
  gate = "FORTASEG population fuzzy RD",
  primary_rule_year = 2019L,
  status = if (critical_failures == 0L) "pass" else "fail",
  decision = if (critical_failures == 0L) {
    paste(
      "Proceed with the 2019 cohort as the primary fuzzy RD / difference-in-discontinuities design;",
      "retain 2020 as a change-score/event-study corroboration because baseline continuity is weaker."
    )
  } else {
    "Do not estimate post-treatment outcomes until critical first-stage or balance failures are resolved."
  },
  generated_at = as.character(Sys.time())
)

write_model_input(rule_panel, "fortaseg_population_rd_rule_year_panel")
write_tabular(rule_panel, "analysis/fortaseg_population_rd_rule_year_panel")
write_tabular(rule_contract, "models/rd_population_rule_contract")
write_tabular(first_stage_rbc, "models/rd_population_first_stage_rdrobust")
write_tabular(first_stage_fixed, "models/rd_population_first_stage_fixed")
write_tabular(amount_first_stage_fixed, "models/rd_population_amount_first_stage_fixed")
write_tabular(density_diagnostics, "models/rd_population_density")
write_tabular(balance_results, "models/rd_population_preprogram_balance")
write_tabular(donut_sensitivity, "models/rd_population_donut_sensitivity")
write_tabular(placebo_cutoffs, "models/rd_population_placebo_cutoffs")
write_tabular(rd_bins, "models/rd_population_binned_first_stage")
write_tabular(gate_checks, "models/rd_population_gate_checks")
write_tabular(overall_gate, "models/rd_population_gate_status")
write_build_manifest()

message("FORTASEG population RD gate status: ", overall_gate$status)
message(overall_gate$decision)
