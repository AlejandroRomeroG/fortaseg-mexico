options(stringsAsFactors = FALSE)

if (!requireNamespace("data.table", quietly = TRUE)) {
  stop("This validation script requires the data.table package.", call. = FALSE)
}

find_script_path <- function() {
  args <- commandArgs(trailingOnly = FALSE)
  file_arg <- grep("^--file=", args, value = TRUE)
  if (!length(file_arg)) return(NA_character_)
  normalizePath(sub("^--file=", "", file_arg[[1L]]), mustWork = FALSE)
}

path_and_parents <- function(path) {
  path <- normalizePath(path, mustWork = FALSE)
  out <- character()
  repeat {
    out <- c(out, path)
    parent <- dirname(path)
    if (identical(parent, path)) break
    path <- parent
  }
  out
}

find_project_root <- function() {
  script_path <- find_script_path()
  starts <- c(
    getwd(),
    if (is.na(script_path)) character() else dirname(script_path)
  )
  candidates <- unique(unlist(lapply(starts, path_and_parents), use.names = FALSE))
  is_root <- vapply(candidates, function(candidate) {
    file.exists(file.path(candidate, "Codigo", "04_analysis", "24_cgbs_continuous_did.R")) &&
      dir.exists(file.path(candidate, "Datos", "processed", "models"))
  }, logical(1))
  hits <- candidates[is_root]
  if (!length(hits)) {
    stop(
      "Could not locate the project root containing Codigo/04_analysis/24_cgbs_continuous_did.R.",
      call. = FALSE
    )
  }
  normalizePath(hits[[1L]], mustWork = TRUE)
}

root <- find_project_root()
models_dir <- file.path(root, "Datos", "processed", "models")

output_files <- c(
  overall = "main_cgbs_overall_att.csv",
  collapsed = "main_cgbs_collapsed_panel.csv",
  sample_audit = "main_cgbs_sample_audit.csv",
  curve = "main_cgbs_att_curve.csv",
  curve_quantiles = "main_cgbs_att_curve_quantiles.csv",
  event = "main_cgbs_event_study.csv",
  event_tests = "main_cgbs_event_tests.csv",
  config = "main_cgbs_estimation_config.csv"
)
output_paths <- stats::setNames(
  file.path(models_dir, unname(output_files)),
  names(output_files)
)
missing_files <- output_paths[!file.exists(output_paths)]
if (length(missing_files)) {
  stop(
    "Missing required CGBS output files: ",
    paste(basename(missing_files), collapse = ", "),
    call. = FALSE
  )
}

tables <- lapply(output_paths, function(path) {
  data.table::fread(path, encoding = "UTF-8", showProgress = FALSE)
})
overall <- tables$overall
collapsed <- tables$collapsed
sample_audit <- tables$sample_audit
curve <- tables$curve
curve_quantiles <- tables$curve_quantiles
event <- tables$event
event_tests <- tables$event_tests
config <- tables$config

required_columns <- list(
  overall = c(
    "outcome", "estimate", "binary_did_oracle", "oracle_discrepancy",
    "municipalities", "treated_municipalities", "control_municipalities",
    "pre_window", "post_window"
  ),
  collapsed = c(
    "outcome", "cvegeo", "treated", "dose", "pre_years_observed",
    "post_years_observed", "pre_outcome", "post_outcome", "delta_outcome"
  ),
  sample_audit = c(
    "outcome", "complete_window_municipalities", "complete_window_treated",
    "complete_window_controls", "positive_dose_p05", "positive_dose_p95",
    "pre_window", "post_window", "complete_years_required"
  ),
  curve = c(
    "outcome", "dose", "att_d_given_d", "att_std_error",
    "att_pointwise_low", "att_pointwise_high", "att_uniform_low",
    "att_uniform_high", "support_p05", "support_p95", "interior_support"
  ),
  curve_quantiles = c(
    "outcome", "dose", "dose_quantile", "target_dose", "interior_support",
    "support_p05", "support_p95"
  ),
  event = c(
    "outcome", "event_year", "estimate", "std_error", "pointwise_low",
    "pointwise_high", "uniform_low", "uniform_high", "reference_year"
  ),
  event_tests = c(
    "outcome", "test", "statistic", "df", "p_value", "years",
    "reference_year", "bootstrap_iterations"
  ),
  config = c("setting", "value")
)

schema_errors <- character()
for (table_name in names(required_columns)) {
  missing_columns <- setdiff(required_columns[[table_name]], names(tables[[table_name]]))
  if (length(missing_columns)) {
    schema_errors <- c(
      schema_errors,
      paste0(table_name, ": ", paste(missing_columns, collapse = ", "))
    )
  }
}
if (length(schema_errors)) {
  stop(
    "CGBS output schema is incomplete: ",
    paste(schema_errors, collapse = "; "),
    call. = FALSE
  )
}

expected_outcomes <- c(
  "log1p_security_public_broad_expenditure_real_2020_pc",
  "sesnsp_narcomenudeo_rate_100k"
)
expected_oracles <- c(
  # Snapshots updated after integrating the complete 2016 complementary
  # allocation: Calakmul (04010) is no longer a never-treated control.
  log1p_security_public_broad_expenditure_real_2020_pc = -0.53226572632379,
  sesnsp_narcomenudeo_rate_100k = 16.1614571076336
)
expected_municipalities <- c(
  log1p_security_public_broad_expenditure_real_2020_pc = 1777L,
  sesnsp_narcomenudeo_rate_100k = 2350L
)
expected_treated <- c(
  log1p_security_public_broad_expenditure_real_2020_pc = 250L,
  sesnsp_narcomenudeo_rate_100k = 262L
)

oracle_tolerance <- 1e-8
snapshot_tolerance <- 1e-6
numeric_tolerance <- 1e-10

check_results <- data.table::data.table(
  check = character(),
  passed = logical(),
  detail = character()
)

record_check <- function(name, condition, detail) {
  passed <- isTRUE(condition)
  check_results <<- data.table::rbindlist(list(
    check_results,
    data.table::data.table(
      check = as.character(name),
      passed = passed,
      detail = as.character(detail)
    )
  ))
  invisible(passed)
}

has_exact_outcomes <- function(dt) {
  observed <- unique(as.character(dt$outcome))
  length(observed) == length(expected_outcomes) &&
    setequal(observed, expected_outcomes)
}

outcome_tables <- c(
  "overall", "collapsed", "sample_audit", "curve", "curve_quantiles",
  "event", "event_tests"
)
outcome_contract <- vapply(outcome_tables, function(table_name) {
  has_exact_outcomes(tables[[table_name]])
}, logical(1))
record_check(
  "exactly_two_required_outcomes",
  all(outcome_contract),
  paste(
    paste0(outcome_tables, "=", ifelse(outcome_contract, "ok", "invalid")),
    collapse = "; "
  )
)

record_check(
  "one_overall_and_audit_row_per_outcome",
  nrow(overall) == 2L &&
    nrow(sample_audit) == 2L &&
    !anyDuplicated(overall$outcome) &&
    !anyDuplicated(sample_audit$outcome),
  paste0("overall_rows=", nrow(overall), "; audit_rows=", nrow(sample_audit))
)

collapsed_summary <- collapsed[, .(
  municipalities = .N,
  treated_municipalities = sum(treated == 1L),
  control_municipalities = sum(treated == 0L),
  oracle = mean(delta_outcome[treated == 1L]) - mean(delta_outcome[treated == 0L])
), by = outcome]
collapsed_summary <- collapsed_summary[match(expected_outcomes, outcome)]

overall_check <- merge(
  overall[, .(
    outcome,
    estimate,
    stored_oracle = binary_did_oracle,
    oracle_discrepancy,
    overall_municipalities = municipalities,
    overall_treated = treated_municipalities,
    overall_controls = control_municipalities
  )],
  collapsed_summary,
  by = "outcome",
  all = TRUE
)

oracle_matches <- with(
  overall_check,
  is.finite(estimate) &
    is.finite(stored_oracle) &
    is.finite(oracle) &
    abs(estimate - oracle) <= oracle_tolerance &
    abs(stored_oracle - oracle) <= oracle_tolerance &
    abs(oracle_discrepancy) <= oracle_tolerance
)
record_check(
  "overall_att_equals_binary_oracle_1e_8",
  nrow(overall_check) == 2L && all(oracle_matches),
  paste(
    overall_check[, paste0(
      outcome, ": estimate=", format(estimate, digits = 12),
      ", recomputed=", format(oracle, digits = 12),
      ", abs_diff=", format(abs(estimate - oracle), scientific = TRUE)
    )],
    collapse = "; "
  )
)

snapshot_values <- overall_check$estimate[match(names(expected_oracles), overall_check$outcome)]
snapshot_differences <- abs(snapshot_values - unname(expected_oracles))
record_check(
  "current_oracle_snapshots",
  all(is.finite(snapshot_values)) && all(snapshot_differences <= snapshot_tolerance),
  paste0(
    "tolerance=", format(snapshot_tolerance, scientific = TRUE), "; ",
    paste(
      paste0(
        names(expected_oracles), " diff=",
        format(snapshot_differences, scientific = TRUE)
      ),
      collapse = "; "
    )
  )
)

sample_counts_ok <- vapply(expected_outcomes, function(outcome_id) {
  row <- collapsed_summary[outcome == outcome_id]
  nrow(row) == 1L &&
    row$municipalities == expected_municipalities[[outcome_id]] &&
    row$treated_municipalities == expected_treated[[outcome_id]]
}, logical(1))
record_check(
  "expected_complete_window_sample_sizes",
  all(sample_counts_ok),
  paste(
    collapsed_summary[, paste0(
      outcome, ": N=", municipalities,
      ", treated=", treated_municipalities,
      ", controls=", control_municipalities
    )],
    collapse = "; "
  )
)

audit_counts <- merge(
  sample_audit[, .(
    outcome,
    audit_municipalities = complete_window_municipalities,
    audit_treated = complete_window_treated,
    audit_controls = complete_window_controls
  )],
  overall_check,
  by = "outcome",
  all = TRUE
)
record_check(
  "sample_counts_agree_across_outputs",
  nrow(audit_counts) == 2L && with(
    audit_counts,
    all(audit_municipalities == municipalities) &&
      all(audit_treated == treated_municipalities) &&
      all(audit_controls == control_municipalities) &&
      all(overall_municipalities == municipalities) &&
      all(overall_treated == treated_municipalities) &&
      all(overall_controls == control_municipalities)
  ),
  "collapsed panel, overall ATT, and sample audit report identical counts"
)

valid_treatment_indicator <- all(collapsed$treated %in% c(0L, 1L))
controls_zero <- collapsed[treated == 0L, all(is.finite(dose) & dose == 0)]
treated_positive <- collapsed[treated == 1L, all(is.finite(dose) & dose > 0)]
record_check(
  "collapsed_panel_dose_contract",
  valid_treatment_indicator && controls_zero && treated_positive,
  paste0(
    "valid_indicator=", valid_treatment_indicator,
    "; controls_zero=", controls_zero,
    "; treated_positive=", treated_positive
  )
)

unique_collapsed_keys <- !anyDuplicated(paste(collapsed$outcome, collapsed$cvegeo))
finite_collapsed_values <- all(is.finite(collapsed$pre_outcome)) &&
  all(is.finite(collapsed$post_outcome)) &&
  all(is.finite(collapsed$delta_outcome))
complete_windows <- all(collapsed$pre_years_observed == 4L) &&
  all(collapsed$post_years_observed == 4L)
window_labels_ok <- all(overall$pre_window == "2017-2020") &&
  all(overall$post_window == "2021-2024") &&
  all(sample_audit$pre_window == "2017-2020") &&
  all(sample_audit$post_window == "2021-2024") &&
  all(sample_audit$complete_years_required == 8L)
record_check(
  "balanced_complete_2017_2020_and_2021_2024_windows",
  unique_collapsed_keys && finite_collapsed_values && complete_windows && window_labels_ok,
  paste0(
    "unique_keys=", unique_collapsed_keys,
    "; finite_outcomes=", finite_collapsed_values,
    "; four_pre_and_four_post=", complete_windows,
    "; labels=", window_labels_ok
  )
)

curve_numeric_columns <- c(
  "dose", "att_d_given_d", "att_std_error", "att_pointwise_low",
  "att_pointwise_high", "att_uniform_low", "att_uniform_high",
  "support_p05", "support_p95"
)
finite_curve <- all(vapply(curve[, ..curve_numeric_columns], function(x) {
  all(is.finite(x))
}, logical(1))) && all(curve$att_std_error >= 0)
record_check(
  "finite_cgbs_curves",
  nrow(curve) > 0L && finite_curve,
  paste0("curve_rows=", nrow(curve), "; finite_nonnegative_se=", finite_curve)
)

curve_runs <- rle(as.character(curve$outcome))$values
curve_ordered <- identical(curve_runs, expected_outcomes) &&
  curve[, all(diff(dose) >= 0), by = outcome][, all(V1)]
record_check(
  "curves_grouped_by_outcome_and_sorted_by_dose",
  curve_ordered,
  paste0("outcome_runs=", paste(curve_runs, collapse = " -> "))
)

pointwise_contains <- with(
  curve,
  att_pointwise_low <= att_d_given_d + numeric_tolerance &
    att_pointwise_high >= att_d_given_d - numeric_tolerance
)
uniform_contains <- with(
  curve,
  att_uniform_low <= att_d_given_d + numeric_tolerance &
    att_uniform_high >= att_d_given_d - numeric_tolerance
)
pointwise_width <- curve$att_pointwise_high - curve$att_pointwise_low
uniform_width <- curve$att_uniform_high - curve$att_uniform_low
uniform_not_narrower <- uniform_width + numeric_tolerance >= pointwise_width
record_check(
  "uniform_bands_contain_estimate_and_dominate_pointwise_bands",
  all(pointwise_contains) && all(uniform_contains) && all(uniform_not_narrower),
  paste0(
    "pointwise_contains=", all(pointwise_contains),
    "; uniform_contains=", all(uniform_contains),
    "; uniform_not_narrower=", all(uniform_not_narrower)
  )
)

as_logical_flag <- function(x) {
  if (is.logical(x)) return(x)
  normalized <- toupper(trimws(as.character(x)))
  out <- rep(NA, length(normalized))
  out[normalized %in% c("TRUE", "T", "1")] <- TRUE
  out[normalized %in% c("FALSE", "F", "0")] <- FALSE
  out
}

curve[, interior_flag := as_logical_flag(interior_support)]
support_summary <- collapsed[treated == 1L, .(
  empirical_p05 = as.numeric(stats::quantile(dose, 0.05, names = FALSE, type = 7)),
  empirical_p95 = as.numeric(stats::quantile(dose, 0.95, names = FALSE, type = 7))
), by = outcome]
curve_support <- curve[, .(
  support_p05_values = data.table::uniqueN(support_p05),
  support_p95_values = data.table::uniqueN(support_p95),
  stored_p05 = data.table::first(support_p05),
  stored_p95 = data.table::first(support_p95),
  flags_complete = !anyNA(interior_flag),
  has_interior = any(interior_flag %in% TRUE),
  has_exterior = any(interior_flag %in% FALSE),
  flags_exact = all(
    interior_flag == (dose >= support_p05 & dose <= support_p95)
  )
), by = outcome]
curve_support <- merge(curve_support, support_summary, by = "outcome", all = TRUE)
support_ok <- with(
  curve_support,
  support_p05_values == 1L &
    support_p95_values == 1L &
    abs(stored_p05 - empirical_p05) <= numeric_tolerance &
    abs(stored_p95 - empirical_p95) <= numeric_tolerance &
    flags_complete & has_interior & has_exterior & flags_exact
)
record_check(
  "interior_support_is_exact_empirical_p5_p95",
  nrow(curve_support) == 2L && all(support_ok),
  paste(
    curve_support[, paste0(
      outcome, ": stored=[", format(stored_p05, digits = 8), ", ",
      format(stored_p95, digits = 8), "], empirical=[",
      format(empirical_p05, digits = 8), ", ",
      format(empirical_p95, digits = 8), "], flags_exact=", flags_exact
    )],
    collapse = "; "
  )
)

curve_quantiles[, interior_flag := as_logical_flag(interior_support)]
expected_quantiles <- c(0.10, 0.25, 0.50, 0.75, 0.90)
quantiles_ok <- curve_quantiles[, .(
  rows = .N,
  exact_quantiles = length(dose_quantile) == length(expected_quantiles) &&
    all(abs(sort(dose_quantile) - expected_quantiles) <= numeric_tolerance),
  all_interior = all(interior_flag %in% TRUE),
  target_inside_support = all(
    target_dose >= support_p05 & target_dose <= support_p95
  )
), by = outcome]
record_check(
  "reported_curve_quantiles_are_interior_only",
  nrow(quantiles_ok) == 2L && with(
    quantiles_ok,
    all(rows == 5L) && all(exact_quantiles) &&
      all(all_interior) && all(target_inside_support)
  ),
  paste(
    quantiles_ok[, paste0(
      outcome, ": rows=", rows,
      ", exact_quantiles=", exact_quantiles,
      ", all_interior=", all_interior
    )],
    collapse = "; "
  )
)

event_contract <- event[, .(
  rows = .N,
  exact_years = identical(sort(as.integer(event_year)), 2017:2024),
  unique_years = !anyDuplicated(event_year),
  reference_years = all(reference_year == 2020L),
  reference_rows = sum(event_year == 2020L),
  reference_exact_zero = all(
    estimate[event_year == 2020L] == 0 &
      pointwise_low[event_year == 2020L] == 0 &
      pointwise_high[event_year == 2020L] == 0 &
      uniform_low[event_year == 2020L] == 0 &
      uniform_high[event_year == 2020L] == 0
  ),
  other_years_finite = all(
    is.finite(estimate[event_year != 2020L]) &
      is.finite(std_error[event_year != 2020L])
  )
), by = outcome]
record_check(
  "event_study_2017_2024_with_exact_zero_in_2020",
  nrow(event_contract) == 2L && with(
    event_contract,
    all(rows == 8L) && all(exact_years) && all(unique_years) &&
      all(reference_years) && all(reference_rows == 1L) &&
      all(reference_exact_zero) && all(other_years_finite)
  ),
  paste(
    event_contract[, paste0(
      outcome, ": rows=", rows,
      ", years_ok=", exact_years,
      ", reference_zero=", reference_exact_zero
    )],
    collapse = "; "
  )
)

expected_tests <- c(
  "joint_pretrend_wald",
  "joint_pretrend_multiplier_max_t"
)
pretrend_contract <- event_tests[, .(
  rows = .N,
  exact_tests = length(test) == 2L && setequal(test, expected_tests),
  unique_tests = !anyDuplicated(test),
  valid_statistics = all(is.finite(statistic)),
  valid_p_values = all(is.finite(p_value) & p_value >= 0 & p_value <= 1),
  exact_years = all(gsub("[[:space:]]+", "", years) == "2017,2018,2019"),
  exact_reference = all(reference_year == 2020L),
  wald_df_ok = all(df[test == "joint_pretrend_wald"] == 3L),
  max_t_iterations_ok = all(
    is.finite(bootstrap_iterations[test == "joint_pretrend_multiplier_max_t"]) &
      bootstrap_iterations[test == "joint_pretrend_multiplier_max_t"] > 0
  )
), by = outcome]
record_check(
  "wald_and_multiplier_max_t_pretrend_tests_exist",
  nrow(pretrend_contract) == 2L && with(
    pretrend_contract,
    all(rows == 2L) && all(exact_tests) && all(unique_tests) &&
      all(valid_statistics) && all(valid_p_values) && all(exact_years) &&
      all(exact_reference) && all(wald_df_ok) && all(max_t_iterations_ok)
  ),
  paste(
    pretrend_contract[, paste0(
      outcome, ": tests_ok=", exact_tests,
      ", p_values_ok=", valid_p_values,
      ", years_ok=", exact_years
    )],
    collapse = "; "
  )
)

config_unique <- !anyDuplicated(config$setting)
contdid_config <- config[setting == "contdid_version", value]
window_config <- config[setting %in% c("pre_window", "post_window"), .(setting, value)]
record_check(
  "config_records_contdid_0_1_0",
  config_unique && length(contdid_config) == 1L && identical(contdid_config, "0.1.0"),
  paste0(
    "unique_settings=", config_unique,
    "; contdid_version=",
    if (length(contdid_config)) paste(contdid_config, collapse = ",") else "missing"
  )
)
record_check(
  "config_records_estimation_windows",
  nrow(window_config) == 2L &&
    identical(window_config[setting == "pre_window", value], "2017-2020") &&
    identical(window_config[setting == "post_window", value], "2021-2024"),
  paste(window_config[, paste0(setting, "=", value)], collapse = "; ")
)

cat("\nCGBS output validation\n")
cat("Project root: ", root, "\n", sep = "")
for (i in seq_len(nrow(check_results))) {
  marker <- if (check_results$passed[[i]]) "PASS" else "FAIL"
  cat(
    sprintf(
      "[%s] %s -- %s\n",
      marker,
      check_results$check[[i]],
      check_results$detail[[i]]
    )
  )
}

display_summary <- merge(
  collapsed_summary,
  overall[, .(outcome, estimate, std_error)],
  by = "outcome",
  all.x = TRUE
)
display_summary <- merge(
  display_summary,
  curve[, .(
    curve_rows = .N,
    interior_curve_rows = sum(interior_flag %in% TRUE)
  ), by = outcome],
  by = "outcome",
  all.x = TRUE
)
display_summary <- display_summary[match(expected_outcomes, outcome)]
cat("\nOutcome summary\n")
print(display_summary)

failed <- check_results[passed == FALSE]
if (nrow(failed)) {
  stop(
    nrow(failed),
    " of ",
    nrow(check_results),
    " CGBS output validation checks failed: ",
    paste(failed$check, collapse = ", "),
    call. = FALSE
  )
}

cat(
  "\nAll ",
  nrow(check_results),
  " CGBS output validation checks passed.\n",
  sep = ""
)
