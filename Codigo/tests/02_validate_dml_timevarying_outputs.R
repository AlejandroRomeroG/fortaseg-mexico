options(stringsAsFactors = FALSE)

required_packages <- c("data.table", "causalweight", "np")
missing_packages <- required_packages[!vapply(
  required_packages,
  requireNamespace,
  logical(1),
  quietly = TRUE
)]
if (length(missing_packages)) {
  stop(
    "This validation script requires: ",
    paste(missing_packages, collapse = ", "),
    call. = FALSE
  )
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
  starts <- c(getwd(), if (is.na(script_path)) character() else dirname(script_path))
  candidates <- unique(unlist(lapply(starts, path_and_parents), use.names = FALSE))
  is_root <- vapply(candidates, function(candidate) {
    file.exists(file.path(
      candidate,
      "Codigo", "04_analysis", "45_dml_timevarying_contdid_experiment.R"
    )) && dir.exists(file.path(candidate, "Datos", "processed", "models"))
  }, logical(1))
  hits <- candidates[is_root]
  if (!length(hits)) {
    stop("Could not locate the FORTASEG project root.", call. = FALSE)
  }
  normalizePath(hits[[1L]], mustWork = TRUE)
}

root <- find_project_root()
models_dir <- file.path(root, "Datos", "processed", "models")
inputs_dir <- file.path(root, "Datos", "model_inputs")

paths <- c(
  fiscal_panel = file.path(inputs_dir, "fiscal_adjustment_panel.csv"),
  treatment_panel = file.path(inputs_dir, "fortaseg_timevarying_treatment_panel.csv"),
  targets = file.path(models_dir, "experimental_dml_timevarying_target_config.csv"),
  quality = file.path(models_dir, "experimental_dml_timevarying_treatment_quality.csv"),
  results = file.path(models_dir, "experimental_dml_timevarying_contdid_results.csv"),
  samples = file.path(models_dir, "experimental_dml_timevarying_contdid_samples.csv"),
  warnings = file.path(models_dir, "experimental_dml_timevarying_contdid_warnings.csv"),
  errors = file.path(models_dir, "experimental_dml_timevarying_contdid_errors.csv"),
  rows = file.path(models_dir, "experimental_dml_timevarying_contdid_estimation_rows.csv"),
  support = file.path(models_dir, "experimental_dml_timevarying_contdid_support.csv"),
  simulation = file.path(models_dir, "experimental_dml_timevarying_simulation_validation.csv"),
  event = file.path(models_dir, "experimental_dml_timevarying_contdid_event_series.csv"),
  config = file.path(models_dir, "experimental_dml_timevarying_contdid_config.csv")
)
missing_files <- paths[!file.exists(paths)]
if (length(missing_files)) {
  stop(
    "Missing required DML validation inputs: ",
    paste(basename(missing_files), collapse = ", "),
    call. = FALSE
  )
}

read_project_csv <- function(path, select = NULL) {
  header <- names(data.table::fread(
    path,
    nrows = 0L,
    encoding = "UTF-8",
    showProgress = FALSE
  ))
  character_columns <- if ("cvegeo" %in% header) {
    list(character = "cvegeo")
  } else {
    NULL
  }
  data.table::fread(
    path,
    select = select,
    colClasses = character_columns,
    encoding = "UTF-8",
    showProgress = FALSE
  )
}

fiscal_columns <- c(
  "cvegeo", "year", "population", "marginalization_index_normalized",
  "total_revenue_real_2020", "fortaseg_amount_nominal_real_2020",
  "security_public_broad_expenditure_real_2020_pc",
  "sesnsp_narcomenudeo_rate_100k",
  "homicide_occurrence_deaths_rate_100k"
)
fiscal <- read_project_csv(paths[["fiscal_panel"]], select = fiscal_columns)
treatment <- read_project_csv(paths[["treatment_panel"]])
targets <- read_project_csv(paths[["targets"]])
quality <- read_project_csv(paths[["quality"]])
results <- read_project_csv(paths[["results"]])
samples <- read_project_csv(paths[["samples"]])
warnings <- read_project_csv(paths[["warnings"]])
errors <- read_project_csv(paths[["errors"]])
estimation_rows <- read_project_csv(paths[["rows"]])
support <- read_project_csv(paths[["support"]])
simulation <- read_project_csv(paths[["simulation"]])
event <- read_project_csv(paths[["event"]])
config <- read_project_csv(paths[["config"]])

required_columns <- list(
  fiscal = fiscal_columns,
  treatment = c(
    "cvegeo", "year", "population_2015", "marginalization_2015",
    "revenue_2015_real_2020", "fortaseg_amount_nominal_real_2020",
    "active_fortaseg_pc2015", "active_fortaseg_rev2015_pct",
    "outcome_security_log", "outcome_narcomenudeo_rate",
    "outcome_homicide_rate"
  ),
  targets = c(
    "treatment_id", "role", "window_start", "window_end", "target_rule",
    "dcontrol", "dtreat", "common_support_low", "common_support_high",
    "positive_rows", "municipalities", "target_inside_common_support"
  ),
  quality = c("check_id", "status", "severity", "evidence"),
  results = c(
    "design_id", "treatment_year", "outcome_year", "reference_year", "horizon",
    "outcome_id", "spec_id", "spec_role", "MLmethod", "psmethod", "bwfactor",
    "lognorm", "folds", "trim_threshold", "dcontrol", "dtreat", "nobs",
    "municipalities", "kernel_support_control", "kernel_support_treated",
    "kernel_ess_control", "kernel_ess_treated",
    "kernel_max_share_control", "kernel_max_share_treated",
    "final_weight_ess_treated", "final_weight_ess_control",
    "final_weight_max_share_treated", "final_weight_max_share_control",
    "estimate", "std_error", "statistic", "p_value",
    "conf_low", "conf_high", "ntrimmed", "nobs_after_trim", "nonpositive_gps",
    "weak_support", "status", "inference_family", "p_value_holm"
  ),
  samples = c(
    "design_id", "treatment_year", "outcome_year", "reference_year",
    "outcome_id", "spec_id",
    "controls_used", "nobs", "municipalities",
    "final_weight_ess_treated", "final_weight_ess_control",
    "final_weight_max_share_treated", "final_weight_max_share_control", "status"
  ),
  warnings = c("design_id", "outcome_id", "outcome_year", "spec_id", "warning"),
  errors = c("design_id", "outcome_id", "outcome_year", "spec_id", "error"),
  rows = c(
    "design_id", "treatment_year", "outcome_year", "reference_year", "horizon",
    "outcome_id", "cvegeo", "dose", "ydiff"
  ),
  support = c(
    "design_id", "treatment_year", "outcome_year", "reference_year", "horizon",
    "outcome_id", "nobs", "municipalities", "dcontrol", "dtreat", "bandwidth",
    "kernel_support_control", "kernel_support_treated", "kernel_ess_control",
    "kernel_ess_treated", "kernel_max_share_control", "kernel_max_share_treated",
    "final_weight_ess_control", "final_weight_ess_treated",
    "final_weight_max_share_control", "final_weight_max_share_treated",
    "ntrimmed", "weak_support", "status"
  ),
  simulation = c(
    "dgp", "seed", "n", "controls", "true_atet", "bwfactor", "estimate",
    "std_error", "absolute_error", "ntrimmed"
  ),
  event = c(
    "design_id", "treatment_year", "outcome_year", "reference_year", "horizon",
    "outcome_id", "spec_id", "spec_role", "estimate", "conf_low", "conf_high",
    "status"
  ),
  config = c("setting", "value")
)

table_lookup <- list(
  fiscal = fiscal,
  treatment = treatment,
  targets = targets,
  quality = quality,
  results = results,
  samples = samples,
  warnings = warnings,
  errors = errors,
  rows = estimation_rows,
  support = support,
  simulation = simulation,
  event = event,
  config = config
)
schema_errors <- character()
for (table_name in names(required_columns)) {
  missing <- setdiff(required_columns[[table_name]], names(table_lookup[[table_name]]))
  if (length(missing)) {
    schema_errors <- c(
      schema_errors,
      paste0(table_name, ": ", paste(missing, collapse = ", "))
    )
  }
}
if (length(schema_errors)) {
  stop(
    "DML validation schemas are incomplete: ",
    paste(schema_errors, collapse = "; "),
    call. = FALSE
  )
}

checks <- data.table::data.table(
  check = character(),
  passed = logical(),
  detail = character()
)
record_check <- function(name, condition, detail) {
  checks <<- data.table::rbindlist(list(
    checks,
    data.table::data.table(
      check = as.character(name),
      passed = isTRUE(condition),
      detail = as.character(detail)
    )
  ))
  invisible(isTRUE(condition))
}

numeric_tolerance <- 1e-10
snapshot_tolerance <- 1e-10

as_bool <- function(x) {
  if (is.logical(x)) return(x)
  normalized <- toupper(trimws(as.character(x)))
  out <- rep(NA, length(normalized))
  out[normalized %in% c("TRUE", "T", "1")] <- TRUE
  out[normalized %in% c("FALSE", "F", "0")] <- FALSE
  out
}

all_equal_with_na <- function(x, y, tolerance = numeric_tolerance) {
  x <- as.numeric(x)
  y <- as.numeric(y)
  if (length(x) != length(y)) return(FALSE)
  same_missing <- is.na(x) == is.na(y)
  comparable <- is.na(x) | (is.finite(x) & is.finite(y) & abs(x - y) <= tolerance)
  all(same_missing & comparable)
}

max_abs_difference <- function(x, y) {
  ok <- is.finite(x) & is.finite(y)
  if (!any(ok)) return(NA_real_)
  max(abs(x[ok] - y[ok]))
}

# -----------------------------------------------------------------------------
# Treatment construction and fixed 2015 denominator
# -----------------------------------------------------------------------------

unique_fiscal <- !anyDuplicated(paste(fiscal$cvegeo, fiscal$year))
unique_treatment <- !anyDuplicated(paste(treatment$cvegeo, treatment$year))
record_check(
  "unique_municipality_year_inputs",
  unique_fiscal && unique_treatment && nrow(fiscal) == nrow(treatment),
  paste0(
    "fiscal_rows=", nrow(fiscal), "; treatment_rows=", nrow(treatment),
    "; fiscal_unique=", unique_fiscal, "; treatment_unique=", unique_treatment
  )
)

baseline <- fiscal[year == 2015L, .(
  cvegeo,
  expected_population_2015 = as.numeric(population),
  expected_marginalization_2015 = as.numeric(marginalization_index_normalized),
  expected_revenue_2015 = as.numeric(total_revenue_real_2020)
)]
construction <- merge(
  treatment[, .(
    cvegeo, year, population_2015, marginalization_2015,
    revenue_2015_real_2020, fortaseg_amount_nominal_real_2020,
    active_fortaseg_pc2015, active_fortaseg_rev2015_pct
  )],
  baseline,
  by = "cvegeo",
  all.x = TRUE,
  sort = FALSE
)
construction[, expected_pc2015 := data.table::fifelse(
  is.finite(expected_population_2015) & expected_population_2015 > 0,
  as.numeric(fortaseg_amount_nominal_real_2020) / expected_population_2015,
  NA_real_
)]
construction[, expected_rev2015_pct := data.table::fifelse(
  is.finite(expected_revenue_2015) & expected_revenue_2015 > 0,
  100 * as.numeric(fortaseg_amount_nominal_real_2020) / expected_revenue_2015,
  NA_real_
)]

baseline_fields_ok <-
  all_equal_with_na(construction$population_2015, construction$expected_population_2015) &&
  all_equal_with_na(
    construction$marginalization_2015,
    construction$expected_marginalization_2015
  ) &&
  all_equal_with_na(construction$revenue_2015_real_2020, construction$expected_revenue_2015)
doses_ok <-
  all_equal_with_na(construction$active_fortaseg_pc2015, construction$expected_pc2015) &&
  all_equal_with_na(
    construction$active_fortaseg_rev2015_pct,
    construction$expected_rev2015_pct
  )
fixed_denominators <- construction[, .(
  population_values = data.table::uniqueN(population_2015[is.finite(population_2015)]),
  revenue_values = data.table::uniqueN(
    revenue_2015_real_2020[is.finite(revenue_2015_real_2020)]
  )
), by = cvegeo]
record_check(
  "treatment_uses_fixed_2015_denominators_exactly",
  baseline_fields_ok && doses_ok &&
    all(fixed_denominators$population_values <= 1L) &&
    all(fixed_denominators$revenue_values <= 1L),
  paste0(
    "baseline_fields=", baseline_fields_ok, "; dose_formulas=", doses_ok,
    "; max_population_values_per_municipality=",
    max(fixed_denominators$population_values),
    "; max_revenue_values_per_municipality=",
    max(fixed_denominators$revenue_values)
  )
)

post <- treatment[year >= 2021L]
post_amount_zero <- nrow(post) > 0L &&
  all(is.finite(post$fortaseg_amount_nominal_real_2020)) &&
  all(post$fortaseg_amount_nominal_real_2020 == 0)
post_finite_doses_zero <-
  all(post$active_fortaseg_pc2015[is.finite(post$active_fortaseg_pc2015)] == 0) &&
  all(post$active_fortaseg_rev2015_pct[
    is.finite(post$active_fortaseg_rev2015_pct)
  ] == 0)
record_check(
  "fortaseg_is_zero_after_2020",
  post_amount_zero && post_finite_doses_zero,
  paste0(
    "post_rows=", nrow(post), "; amount_zero=", post_amount_zero,
    "; finite_doses_zero=", post_finite_doses_zero,
    "; missing_pc_doses=", sum(!is.finite(post$active_fortaseg_pc2015)),
    "; missing_revenue_doses=", sum(!is.finite(post$active_fortaseg_rev2015_pct))
  )
)

primary_target <- targets[role == "primary"]
positive_primary <- treatment[
  year %in% 2018:2020 & is.finite(active_fortaseg_pc2015) &
    active_fortaseg_pc2015 > 0
]
yearly_support <- positive_primary[, .(
  p10 = as.numeric(stats::quantile(active_fortaseg_pc2015, 0.10, type = 7)),
  p90 = as.numeric(stats::quantile(active_fortaseg_pc2015, 0.90, type = 7))
), by = year]
recomputed_dcontrol <- as.numeric(stats::quantile(
  positive_primary$active_fortaseg_pc2015,
  0.33,
  type = 7
))
recomputed_dtreat <- as.numeric(stats::quantile(
  positive_primary$active_fortaseg_pc2015,
  0.67,
  type = 7
))
recomputed_support_low <- max(yearly_support$p10)
recomputed_support_high <- min(yearly_support$p90)
targets_ok <- nrow(primary_target) == 1L &&
  primary_target$treatment_id == "active_fortaseg_pc2015" &&
  primary_target$window_start == 2018L && primary_target$window_end == 2020L &&
  grepl("q33 versus q67", primary_target$target_rule, fixed = TRUE) &&
  abs(primary_target$dcontrol - recomputed_dcontrol) <= numeric_tolerance &&
  abs(primary_target$dtreat - recomputed_dtreat) <= numeric_tolerance &&
  abs(primary_target$common_support_low - recomputed_support_low) <= numeric_tolerance &&
  abs(primary_target$common_support_high - recomputed_support_high) <= numeric_tolerance &&
  primary_target$positive_rows == nrow(positive_primary) &&
  primary_target$municipalities == data.table::uniqueN(positive_primary$cvegeo) &&
  isTRUE(as_bool(primary_target$target_inside_common_support)) &&
  recomputed_dcontrol >= recomputed_support_low &&
  recomputed_dtreat <= recomputed_support_high
record_check(
  "fixed_q33_q67_targets_inside_yearly_common_support",
  targets_ok,
  paste0(
    "q33=", format(recomputed_dcontrol, digits = 12),
    "; q67=", format(recomputed_dtreat, digits = 12),
    "; common=[", format(recomputed_support_low, digits = 12), ", ",
    format(recomputed_support_high, digits = 12), "]",
    "; positive_rows=", nrow(positive_primary)
  )
)

required_quality_passes <- c(
  "unique_municipality_year", "post2020_fortaseg_is_zero",
  "primary_denominator_complete_positive_rows",
  "primary_targets_in_common_support", "within_municipality_time_variation"
)
quality_passes <- quality[
  check_id %in% required_quality_passes,
  .(all_pass = .N == length(required_quality_passes) && all(status == "pass"))
]$all_pass
record_check(
  "treatment_quality_gates_have_no_failures",
  isTRUE(quality_passes) && !any(quality$status == "fail"),
  paste(
    quality[, paste0(check_id, "=", status)],
    collapse = "; "
  )
)

# -----------------------------------------------------------------------------
# Official-fit grain, outcome differences, and exact model coverage
# -----------------------------------------------------------------------------

record_check(
  "one_municipality_per_official_fit",
  nrow(results) > 0L && all(results$nobs == results$municipalities) &&
    nrow(samples) == nrow(results) && all(samples$nobs == samples$municipalities),
  paste0(
    "result_rows=", nrow(results), "; sample_rows=", nrow(samples),
    "; max_nobs_minus_municipalities=",
    max(abs(results$nobs - results$municipalities))
  )
)

row_keys <- c("design_id", "treatment_year", "outcome_year", "outcome_id")
row_groups <- estimation_rows[, .(
  rows = .N,
  municipalities = data.table::uniqueN(cvegeo),
  duplicated_municipalities = anyDuplicated(cvegeo) > 0L
), by = row_keys]
primary_results <- results[spec_role == "primary"]
primary_grain <- merge(
  primary_results[, c(row_keys, "nobs"), with = FALSE],
  row_groups,
  by = row_keys,
  all = TRUE
)
record_check(
  "saved_primary_rows_match_each_official_fit",
  nrow(row_groups) == 30L && nrow(primary_grain) == 30L &&
    all(!primary_grain$duplicated_municipalities) &&
    all(primary_grain$rows == primary_grain$municipalities) &&
    all(primary_grain$rows == primary_grain$nobs),
  paste0(
    "fit_groups=", nrow(row_groups),
    "; total_rows=", nrow(estimation_rows),
    "; duplicate_groups=", sum(row_groups$duplicated_municipalities)
  )
)

outcome_map <- c(
  security_spending = "outcome_security_log",
  narcomenudeo = "outcome_narcomenudeo_rate",
  homicide_occurrence = "outcome_homicide_rate"
)
outcome_long <- data.table::rbindlist(lapply(names(outcome_map), function(outcome_id) {
  treatment[, .(
    cvegeo,
    year,
    outcome_id = outcome_id,
    outcome_value = as.numeric(get(outcome_map[[outcome_id]]))
  )]
}))
evaluation_values <- data.table::copy(outcome_long)
data.table::setnames(
  evaluation_values,
  c("year", "outcome_value"),
  c("outcome_year", "outcome_evaluation")
)
reference_values <- data.table::copy(outcome_long)
data.table::setnames(
  reference_values,
  c("year", "outcome_value"),
  c("reference_year", "outcome_reference")
)
dose_values <- treatment[, .(
  cvegeo,
  treatment_year = year,
  expected_dose = active_fortaseg_pc2015
)]
difference_audit <- merge(
  estimation_rows,
  evaluation_values,
  by = c("cvegeo", "outcome_id", "outcome_year"),
  all.x = TRUE,
  sort = FALSE
)
difference_audit <- merge(
  difference_audit,
  reference_values,
  by = c("cvegeo", "outcome_id", "reference_year"),
  all.x = TRUE,
  sort = FALSE
)
difference_audit <- merge(
  difference_audit,
  dose_values,
  by = c("cvegeo", "treatment_year"),
  all.x = TRUE,
  sort = FALSE
)
difference_audit[, expected_ydiff := outcome_evaluation - outcome_reference]

contemporary_rows <- difference_audit[design_id == "contemporaneous_active_dose"]
placebo_rows <- difference_audit[design_id == "placebo_future_2020_dose"]
dynamic_rows <- difference_audit[design_id == "dynamic_2020_dose"]
contemporary_ok <- nrow(contemporary_rows) > 0L &&
  all(contemporary_rows$treatment_year == contemporary_rows$outcome_year) &&
  all(contemporary_rows$reference_year == contemporary_rows$outcome_year - 1L) &&
  all(contemporary_rows$horizon == 0L) &&
  max_abs_difference(contemporary_rows$ydiff, contemporary_rows$expected_ydiff) <=
    numeric_tolerance
dynamic_ok <- nrow(dynamic_rows) > 0L &&
  all(dynamic_rows$treatment_year == 2020L) &&
  all(dynamic_rows$reference_year == 2019L) &&
  all(dynamic_rows$horizon == dynamic_rows$outcome_year - 2020L) &&
  max_abs_difference(dynamic_rows$ydiff, dynamic_rows$expected_ydiff) <=
    numeric_tolerance
placebo_ok <- nrow(placebo_rows) > 0L &&
  all(placebo_rows$treatment_year == 2020L) &&
  all(placebo_rows$reference_year == placebo_rows$outcome_year - 1L) &&
  all(placebo_rows$horizon == placebo_rows$outcome_year - 2020L) &&
  max_abs_difference(placebo_rows$ydiff, placebo_rows$expected_ydiff) <=
    numeric_tolerance
dose_rows_ok <- all(is.finite(difference_audit$dose)) &&
  all(difference_audit$dose > 0) &&
  max_abs_difference(difference_audit$dose, difference_audit$expected_dose) <=
    numeric_tolerance
record_check(
  "correct_contemporaneous_placebo_and_dynamic_outcome_differences",
  nrow(difference_audit) == nrow(estimation_rows) &&
    contemporary_ok && placebo_ok && dynamic_ok && dose_rows_ok,
  paste0(
    "contemporary_max_diff=",
    format(max_abs_difference(
      contemporary_rows$ydiff,
      contemporary_rows$expected_ydiff
    ), scientific = TRUE),
    "; placebo_max_diff=",
    format(max_abs_difference(placebo_rows$ydiff, placebo_rows$expected_ydiff), scientific = TRUE),
    "; dynamic_max_diff=",
    format(max_abs_difference(dynamic_rows$ydiff, dynamic_rows$expected_ydiff), scientific = TRUE),
    "; dose_max_diff=",
    format(max_abs_difference(difference_audit$dose, difference_audit$expected_dose), scientific = TRUE)
  )
)

extract_history_controls <- function(x) {
  tokens <- trimws(strsplit(as.character(x), "|", fixed = TRUE)[[1L]])
  sort(tokens[grepl("^active_fortaseg_pc2015_lag[1-4]$", tokens)])
}
placebo_history <- samples[design_id == "placebo_future_2020_dose", .(
  reference_years_ok = all(reference_year == outcome_year - 1L),
  histories = list(unique(lapply(controls_used, extract_history_controls)))
), by = outcome_year]
expected_placebo_histories <- list(
  `2016` = character(),
  `2017` = "active_fortaseg_pc2015_lag4",
  `2018` = c("active_fortaseg_pc2015_lag3", "active_fortaseg_pc2015_lag4")
)
placebo_history_ok <- nrow(placebo_history) == 3L && all(vapply(
  seq_len(nrow(placebo_history)),
  function(i) {
    year <- as.character(placebo_history$outcome_year[i])
    observed <- placebo_history$histories[[i]]
    length(observed) == 1L &&
      identical(observed[[1L]], expected_placebo_histories[[year]]) &&
      isTRUE(placebo_history$reference_years_ok[i])
  },
  logical(1)
))
record_check(
  "placebos_use_only_histories_observed_before_each_year",
  placebo_history_ok,
  paste(vapply(seq_len(nrow(placebo_history)), function(i) {
    observed <- placebo_history$histories[[i]]
    paste0(
      placebo_history$outcome_year[i], "=",
      if (length(observed) && length(observed[[1L]])) {
        paste(observed[[1L]], collapse = "+")
      } else {
        "none"
      }
    )
  }, character(1)), collapse = "; ")
)

expected_outcomes <- names(outcome_map)
expected_specs <- c(
  "primary_lasso_bw05", "lasso_bw07", "lasso_bw10",
  "randomforest_bw07", "lasso_lognorm_bw05",
  "randomforest_kernelgps_bw07"
)
expected_grid <- data.table::rbindlist(list(
  data.table::CJ(
    design_id = "contemporaneous_active_dose",
    treatment_year = 2018:2020,
    outcome_id = expected_outcomes,
    spec_id = expected_specs,
    unique = TRUE
  )[, outcome_year := treatment_year],
  data.table::CJ(
    design_id = "placebo_future_2020_dose",
    treatment_year = 2020L,
    outcome_year = 2016:2018,
    outcome_id = expected_outcomes,
    spec_id = expected_specs,
    unique = TRUE
  ),
  data.table::CJ(
    design_id = "dynamic_2020_dose",
    treatment_year = 2020L,
    outcome_year = 2021:2024,
    outcome_id = expected_outcomes,
    spec_id = expected_specs,
    unique = TRUE
  )
), use.names = TRUE, fill = TRUE)
coverage_keys <- c(
  "design_id", "treatment_year", "outcome_year", "outcome_id", "spec_id"
)
observed_key <- do.call(paste, c(results[, ..coverage_keys], sep = "|"))
expected_key <- do.call(paste, c(expected_grid[, ..coverage_keys], sep = "|"))
record_check(
  "exact_design_spec_outcome_coverage",
  nrow(results) == 180L && !anyDuplicated(observed_key) &&
    setequal(observed_key, expected_key),
  paste0(
    "observed_rows=", nrow(results), "; expected_rows=", nrow(expected_grid),
    "; designs=", paste(sort(unique(results$design_id)), collapse = ","),
    "; specs=", paste(sort(unique(results$spec_id)), collapse = ",")
  )
)

event_contract <- event[, .(
  rows = .N,
  exact_years = identical(sort(as.integer(outcome_year)), 2016:2024),
  unique_years = !anyDuplicated(outcome_year),
  reference_years_exact = all(reference_year == data.table::fifelse(
    outcome_year %in% 2016:2018,
    outcome_year - 1L,
    2019L
  )),
  horizons_exact = all(horizon == outcome_year - 2020L),
  placebo_exact = all(
    design_id[outcome_year %in% 2016:2018] == "placebo_future_2020_dose"
  ),
  reference_exact = all(
    design_id[outcome_year == 2019L] == "reference_2019" &
      estimate[outcome_year == 2019L] == 0 &
      conf_low[outcome_year == 2019L] == 0 &
      conf_high[outcome_year == 2019L] == 0 &
      status[outcome_year == 2019L] == "reference"
  ),
  bridge_exact = all(
    design_id[outcome_year == 2020L] == "contemporaneous_2020_bridge"
  ),
  dynamic_exact = all(
    design_id[outcome_year %in% 2021:2024] == "dynamic_2020_dose"
  )
), by = outcome_id]
record_check(
  "event_series_has_one_2019_reference_and_one_2020_bridge",
  nrow(event) == 27L && setequal(event$outcome_id, expected_outcomes) &&
    all(event$spec_role == "primary") &&
    nrow(event_contract) == 3L && with(event_contract, all(
      rows == 9L & exact_years & unique_years & reference_years_exact & horizons_exact &
        placebo_exact & reference_exact & bridge_exact & dynamic_exact
    )),
  paste(
    event_contract[, paste0(
      outcome_id, ": rows=", rows, ", years=", exact_years,
      ", bridge=", bridge_exact, ", dynamic=", dynamic_exact
    )],
    collapse = "; "
  )
)

expected_spec_metadata <- data.table::data.table(
  spec_id = expected_specs,
  spec_role_expected = c("primary", rep("sensitivity", 5)),
  MLmethod_expected = c(
    "lasso", "lasso", "lasso", "randomforest", "lasso", "randomforest"
  ),
  psmethod_expected = c(1L, 1L, 1L, 1L, 1L, 2L),
  bwfactor_expected = c(0.5, 0.7, 1.0, 0.7, 0.5, 0.7),
  lognorm_expected = c(FALSE, FALSE, FALSE, FALSE, TRUE, FALSE),
  folds_expected = 2L,
  trim_expected = 0.1
)
observed_spec_metadata <- unique(results[, .(
  spec_id, spec_role, MLmethod, psmethod, bwfactor,
  lognorm = as_bool(lognorm), folds, trim_threshold
)])
spec_metadata <- merge(
  expected_spec_metadata,
  observed_spec_metadata,
  by = "spec_id",
  all = TRUE
)
spec_metadata_ok <- nrow(observed_spec_metadata) == 6L &&
  nrow(spec_metadata) == 6L &&
  with(spec_metadata, all(
    spec_role == spec_role_expected &
      MLmethod == MLmethod_expected &
      psmethod == psmethod_expected &
      abs(bwfactor - bwfactor_expected) <= numeric_tolerance &
      lognorm == lognorm_expected &
      folds == folds_expected &
      abs(trim_threshold - trim_expected) <= numeric_tolerance
  ))
record_check(
  "exact_specification_metadata",
  spec_metadata_ok,
  paste(
    observed_spec_metadata[, paste0(
      spec_id, ": learner=", MLmethod, ", gps=", psmethod,
      ", bw=", bwfactor, ", lognorm=", lognorm
    )],
    collapse = "; "
  )
)

# -----------------------------------------------------------------------------
# Numerical outputs, family-wise Holm correction, and support diagnostics
# -----------------------------------------------------------------------------

numeric_result_columns <- c(
  "dcontrol", "dtreat", "estimate", "std_error", "statistic", "p_value",
  "conf_low", "conf_high", "p_value_holm",
  "final_weight_ess_treated", "final_weight_ess_control",
  "final_weight_max_share_treated", "final_weight_max_share_control"
)
finite_results <- all(vapply(results[, ..numeric_result_columns], function(x) {
  all(is.finite(as.numeric(x)))
}, logical(1))) && all(results$std_error > 0)
ci_ok <- all(abs(results$conf_low - (results$estimate - 1.96 * results$std_error)) <= 1e-9) &&
  all(abs(results$conf_high - (results$estimate + 1.96 * results$std_error)) <= 1e-9) &&
  all(results$conf_low <= results$estimate & results$conf_high >= results$estimate)
statistic_ok <- all(abs(results$statistic - results$estimate / results$std_error) <= 1e-9)
pvalues_ok <- all(results$p_value >= 0 & results$p_value <= 1) &&
  all(results$p_value_holm >= 0 & results$p_value_holm <= 1) &&
  all(results$p_value_holm + numeric_tolerance >= results$p_value)
weight_diagnostics_ok <- with(results,
  all(final_weight_ess_treated > 0 &
        final_weight_ess_treated <= nobs_after_trim + numeric_tolerance) &&
    all(final_weight_ess_control > 0 &
          final_weight_ess_control <= nobs_after_trim + numeric_tolerance) &&
    all(final_weight_max_share_treated > 0 & final_weight_max_share_treated <= 1) &&
    all(final_weight_max_share_control > 0 & final_weight_max_share_control <= 1) &&
    all(final_weight_ess_treated + numeric_tolerance >=
          1 / final_weight_max_share_treated) &&
    all(final_weight_ess_control + numeric_tolerance >=
          1 / final_weight_max_share_control)
)
expected_weak_support <- with(results,
  kernel_support_control < 30L | kernel_support_treated < 30L |
    kernel_ess_control < 20 | kernel_ess_treated < 20 |
    final_weight_ess_control < 20 | final_weight_ess_treated < 20 |
    final_weight_max_share_control > 0.1 |
    final_weight_max_share_treated > 0.1
)
weak_support_flags_ok <- identical(
  as.logical(as_bool(results$weak_support)),
  as.logical(expected_weak_support)
)
output_status_ok <- all(results$status %in% c("estimated", "estimated_with_warning")) &&
  all(results$nonpositive_gps == 0L) &&
  all(results$ntrimmed >= 0L) && all(results$ntrimmed <= results$nobs) &&
  all(results$nobs_after_trim == results$nobs - results$ntrimmed) &&
  nrow(errors) == 0L
record_check(
  "finite_estimates_intervals_final_weights_and_valid_status",
  finite_results && ci_ok && statistic_ok && pvalues_ok &&
    weight_diagnostics_ok && weak_support_flags_ok && output_status_ok,
  paste0(
    "finite=", finite_results, "; ci=", ci_ok, "; statistic=", statistic_ok,
    "; pvalues=", pvalues_ok,
    "; final_weights=", weight_diagnostics_ok,
    "; weak_flags=", weak_support_flags_ok,
    "; min_final_ess=", format(min(
      results$final_weight_ess_treated,
      results$final_weight_ess_control
    ), digits = 8),
    "; max_final_share=", format(max(
      results$final_weight_max_share_treated,
      results$final_weight_max_share_control
    ), digits = 8),
    "; status=", output_status_ok,
    "; warnings=", nrow(warnings), "; errors=", nrow(errors)
  )
)

holm_audit <- data.table::copy(results)
holm_audit[, row_id := .I]
holm_audit[, recomputed_holm := stats::p.adjust(p_value, method = "holm"),
           by = .(spec_id, inference_family)]
holm_difference <- max(abs(holm_audit$p_value_holm - holm_audit$recomputed_holm))
family_sizes <- unique(holm_audit[, .(family_rows = .N),
                                  by = .(spec_id, inference_family)])
family_size_contract <- family_sizes[, all(
  family_rows == data.table::fcase(
    inference_family == "contemporaneous_2018_2020", 9L,
    inference_family == "preperiod_diagnostic_2016_2018", 9L,
    inference_family == "dynamic_2020_2024", 12L,
    default = NA_integer_
  )
)]
record_check(
  "holm_adjustment_joint_across_outcomes_and_years",
  holm_difference <= numeric_tolerance && family_size_contract &&
    nrow(family_sizes) == 18L,
  paste0(
    "max_abs_difference=", format(holm_difference, scientific = TRUE),
    "; family_sizes=", paste(sort(unique(family_sizes$family_rows)), collapse = ","),
    "; families=", nrow(family_sizes)
  )
)

primary_support_keys <- c("design_id", "treatment_year", "outcome_year", "outcome_id")
support_key <- do.call(paste, c(support[, ..primary_support_keys], sep = "|"))
primary_key <- do.call(paste, c(primary_results[, ..primary_support_keys], sep = "|"))
support_numeric <- c(
  "bandwidth", "kernel_support_control", "kernel_support_treated",
  "kernel_ess_control", "kernel_ess_treated",
  "kernel_max_share_control", "kernel_max_share_treated",
  "final_weight_ess_control", "final_weight_ess_treated",
  "final_weight_max_share_control", "final_weight_max_share_treated"
)
support_finite <- all(vapply(support[, ..support_numeric], function(x) {
  all(is.finite(as.numeric(x)))
}, logical(1)))
support_thresholds <- with(support,
  all(bandwidth > 0) &&
    all(kernel_support_control >= 30L) && all(kernel_support_treated >= 30L) &&
    all(kernel_ess_control >= 20) && all(kernel_ess_treated >= 20) &&
    all(kernel_max_share_control > 0 & kernel_max_share_control <= 0.1) &&
    all(kernel_max_share_treated > 0 & kernel_max_share_treated <= 0.1) &&
    all(final_weight_ess_control >= 20 & final_weight_ess_treated >= 20) &&
    all(final_weight_ess_control <= nobs + numeric_tolerance) &&
    all(final_weight_ess_treated <= nobs + numeric_tolerance) &&
    all(final_weight_max_share_control > 0 & final_weight_max_share_control <= 1) &&
    all(final_weight_max_share_treated > 0 & final_weight_max_share_treated <= 1) &&
    all(nobs == municipalities) && all(ntrimmed >= 0 & ntrimmed <= nobs)
)
support_expected_weak <- with(support,
  kernel_support_control < 30L | kernel_support_treated < 30L |
    kernel_ess_control < 20 | kernel_ess_treated < 20 |
    final_weight_ess_control < 20 | final_weight_ess_treated < 20 |
    final_weight_max_share_control > 0.1 |
    final_weight_max_share_treated > 0.1
)
support_weak_flags_ok <- identical(
  as.logical(as_bool(support$weak_support)),
  as.logical(support_expected_weak)
) && all(support$status[support_expected_weak] == "estimated_with_warning")
support_targets <- all(abs(support$dcontrol - primary_target$dcontrol) <= numeric_tolerance) &&
  all(abs(support$dtreat - primary_target$dtreat) <= numeric_tolerance)

recompute_kernel_metrics <- function(d, target, bw) {
  kw <- np::npksum(
    bws = bw,
    txdat = d,
    tydat = rep(1, length(d)),
    exdat = target,
    return.kernel.weights = TRUE,
    ckertype = "epanechnikov",
    ckerorder = 2
  )$kw
  kw <- as.numeric(kw)
  if (!length(kw) || !is.finite(sum(kw)) || sum(kw) <= 0) {
    return(c(support_n = 0, ess = 0, max_share = NA_real_))
  }
  weights <- kw / sum(kw)
  c(
    support_n = sum(is.finite(kw) & abs(kw) > sqrt(.Machine$double.eps)),
    ess = 1 / sum(weights^2),
    max_share = max(weights)
  )
}

kernel_recomputed <- data.table::rbindlist(lapply(seq_len(nrow(support)), function(i) {
  support_row <- support[i]
  doses <- estimation_rows[
    design_id == support_row$design_id &
      treatment_year == support_row$treatment_year &
      outcome_year == support_row$outcome_year &
      outcome_id == support_row$outcome_id,
    dose
  ]
  control_metrics <- recompute_kernel_metrics(
    doses,
    support_row$dcontrol,
    support_row$bandwidth
  )
  treated_metrics <- recompute_kernel_metrics(
    doses,
    support_row$dtreat,
    support_row$bandwidth
  )
  data.table::data.table(
    design_id = support_row$design_id,
    treatment_year = support_row$treatment_year,
    outcome_year = support_row$outcome_year,
    outcome_id = support_row$outcome_id,
    recomputed_support_control = control_metrics[["support_n"]],
    recomputed_support_treated = treated_metrics[["support_n"]],
    recomputed_ess_control = control_metrics[["ess"]],
    recomputed_ess_treated = treated_metrics[["ess"]],
    recomputed_max_share_control = control_metrics[["max_share"]],
    recomputed_max_share_treated = treated_metrics[["max_share"]]
  )
}))
support_audit <- merge(
  support,
  kernel_recomputed,
  by = primary_support_keys,
  all = TRUE
)
kernel_recomputation_ok <- nrow(support_audit) == nrow(support) && with(
  support_audit,
  all(kernel_support_control == recomputed_support_control) &&
    all(kernel_support_treated == recomputed_support_treated) &&
    all(abs(kernel_ess_control - recomputed_ess_control) <= 1e-8) &&
    all(abs(kernel_ess_treated - recomputed_ess_treated) <= 1e-8) &&
    all(abs(kernel_max_share_control - recomputed_max_share_control) <= 1e-10) &&
    all(abs(kernel_max_share_treated - recomputed_max_share_treated) <= 1e-10)
)
record_check(
  "primary_support_diagnostics_and_warning_flags_are_consistent",
  nrow(support) == 30L && !anyDuplicated(support_key) &&
    setequal(support_key, primary_key) && support_finite &&
    support_thresholds && support_weak_flags_ok && support_targets &&
    kernel_recomputation_ok,
  paste0(
    "rows=", nrow(support),
    "; min_raw_support=", min(
      support$kernel_support_control,
      support$kernel_support_treated
    ),
    "; min_ess=", format(min(
      support$kernel_ess_control,
      support$kernel_ess_treated
    ), digits = 8),
    "; max_share=", format(max(
      support$kernel_max_share_control,
      support$kernel_max_share_treated
    ), digits = 8),
    "; min_final_ess=", format(min(
      support$final_weight_ess_control,
      support$final_weight_ess_treated
    ), digits = 8),
    "; max_final_share=", format(max(
      support$final_weight_max_share_control,
      support$final_weight_max_share_treated
    ), digits = 8),
    "; weak_rows=", sum(as_bool(support$weak_support)),
    "; weak_flags_exact=", support_weak_flags_ok,
    "; exact_np_recomputation=", kernel_recomputation_ok
  )
)

# -----------------------------------------------------------------------------
# Config safeguards
# -----------------------------------------------------------------------------

if (anyDuplicated(config$setting)) {
  stop("DML config has duplicate setting keys.", call. = FALSE)
}
config_value <- stats::setNames(as.character(config$value), config$setting)
required_config <- c(
  "paper_version", "paper_url", "official_package", "official_function",
  "causalweight_version", "primary_treatment", "primary_treatment_unit",
  "target_selection", "dcontrol", "dtreat", "primary_years",
  "dynamic_reference_year", "cross_fitting_unit", "folds",
  "primary_learner", "primary_bandwidth_factor", "trim",
  "zero_mass_policy", "multiplicity", "main_design_role"
)
config_keys_ok <- all(required_config %in% names(config_value))
installed_version <- as.character(utils::packageVersion("causalweight"))
config_ok <- config_keys_ok &&
  grepl("arXiv v2", config_value[["paper_version"]], fixed = TRUE) &&
  config_value[["paper_url"]] == "https://arxiv.org/abs/2410.21105" &&
  config_value[["official_package"]] == "causalweight" &&
  config_value[["official_function"]] == "didcontDMLpanel" &&
  config_value[["causalweight_version"]] == installed_version &&
  installed_version == "1.1.5" &&
  grepl("fixed 2015 population", config_value[["primary_treatment"]], fixed = TRUE) &&
  grepl("q33 versus q67", config_value[["target_selection"]], fixed = TRUE) &&
  grepl("before outcome estimation", config_value[["target_selection"]], fixed = TRUE) &&
  abs(as.numeric(config_value[["dcontrol"]]) - primary_target$dcontrol) <= numeric_tolerance &&
  abs(as.numeric(config_value[["dtreat"]]) - primary_target$dtreat) <= numeric_tolerance &&
  config_value[["primary_years"]] == "2018-2020" &&
  as.integer(config_value[["dynamic_reference_year"]]) == 2019L &&
  grepl("municipality", config_value[["cross_fitting_unit"]], ignore.case = TRUE) &&
  grepl("separate official fit", config_value[["cross_fitting_unit"]], fixed = TRUE) &&
  as.integer(config_value[["folds"]]) == 2L &&
  config_value[["primary_learner"]] == "lasso" &&
  abs(as.numeric(config_value[["primary_bandwidth_factor"]]) - 0.5) <= numeric_tolerance &&
  abs(as.numeric(config_value[["trim"]]) - 0.1) <= numeric_tolerance &&
  grepl("positive-dose contrasts only", config_value[["zero_mass_policy"]], fixed = TRUE) &&
  grepl("Holm", config_value[["multiplicity"]], fixed = TRUE) &&
  grepl("exploratory", config_value[["main_design_role"]], ignore.case = TRUE) &&
  grepl("does not replace abolition CGBS", config_value[["main_design_role"]], fixed = TRUE)
record_check(
  "config_safeguards_are_pinned",
  config_ok,
  paste0(
    "installed_causalweight=", installed_version,
    "; official_function=", config_value[["official_function"]],
    "; folds=", config_value[["folds"]],
    "; reference_year=", config_value[["dynamic_reference_year"]],
    "; multiplicity=", config_value[["multiplicity"]]
  )
)

# -----------------------------------------------------------------------------
# Re-run the seeded paper-style simulation oracle
# -----------------------------------------------------------------------------

expected_simulation <- data.table::data.table(
  bwfactor = c(1.0, 0.7, 0.5),
  expected_estimate = c(
    4.415065560278090,
    4.710524976373041,
    4.876164457944706
  ),
  expected_se = c(
    0.07498939341206737,
    0.07940640970875984,
    0.08745660252534140
  )
)
stored_simulation <- merge(
  expected_simulation,
  simulation,
  by = "bwfactor",
  all = TRUE,
  sort = FALSE
)
stored_simulation_ok <- nrow(simulation) == 3L &&
  nrow(stored_simulation) == 3L &&
  all(simulation$seed == 2026L) && all(simulation$n == 2000L) &&
  all(simulation$controls == 100L) && all(simulation$true_atet == 5) &&
  all(simulation$ntrimmed == 0L) &&
  all(abs(stored_simulation$estimate - stored_simulation$expected_estimate) <=
        snapshot_tolerance) &&
  all(abs(stored_simulation$std_error - stored_simulation$expected_se) <=
        snapshot_tolerance) &&
  all(abs(simulation$absolute_error - abs(simulation$estimate - 5)) <=
        numeric_tolerance)
record_check(
  "stored_seeded_simulation_snapshot",
  stored_simulation_ok,
  paste(
    simulation[, paste0(
      "bw=", bwfactor, ": estimate=", format(estimate, digits = 16),
      ", se=", format(std_error, digits = 16)
    )],
    collapse = "; "
  )
)

set.seed(2026)
n_sim <- 2000L
p_sim <- 100L
x_sim <- matrix(stats::runif(n_sim * p_sim, 0, 2), nrow = n_sim, ncol = p_sim)
beta_sim <- 0.4 / (seq_len(p_sim)^2)
u_sim <- stats::runif(n_sim, 0, 2)
v_sim <- stats::runif(n_sim, 0, 2)
d_sim <- drop(x_sim %*% beta_sim + 0.5 * u_sim + v_sim)
y0_sim <- u_sim + stats::runif(n_sim, 0, 2)
y1_sim <- 1 + d_sim^2 + drop(x_sim %*% beta_sim) + u_sim +
  stats::runif(n_sim, 0, 2)

recomputed_simulation <- data.table::rbindlist(lapply(c(1.0, 0.7, 0.5), function(bf) {
  fit <- causalweight::didcontDMLpanel(
    ydiff = y1_sim - y0_sim,
    d = d_sim,
    t = rep(1, n_sim),
    dtreat = 3,
    dcontrol = 2,
    t1 = 1,
    controls = x_sim,
    MLmethod = "lasso",
    psmethod = 1,
    trim = 0.1,
    lognorm = FALSE,
    bw = NULL,
    bwfactor = bf,
    cluster = NULL,
    k = 2
  )
  data.table::data.table(
    bwfactor = bf,
    estimate_recomputed = as.numeric(fit$ATET),
    se_recomputed = as.numeric(fit$se),
    ntrimmed_recomputed = as.integer(fit$ntrimmed)
  )
}))
simulation_oracle <- merge(
  expected_simulation,
  recomputed_simulation,
  by = "bwfactor",
  all = TRUE,
  sort = FALSE
)
simulation_oracle[, absolute_error := abs(estimate_recomputed - 5)]
ordered_oracle <- simulation_oracle[order(-bwfactor)]
oracle_ok <- nrow(simulation_oracle) == 3L &&
  all(abs(simulation_oracle$estimate_recomputed - simulation_oracle$expected_estimate) <=
        snapshot_tolerance) &&
  all(abs(simulation_oracle$se_recomputed - simulation_oracle$expected_se) <=
        snapshot_tolerance) &&
  all(simulation_oracle$ntrimmed_recomputed == 0L) &&
  all(simulation_oracle$absolute_error < 0.75) &&
  all(diff(ordered_oracle$absolute_error) < 0)
record_check(
  "rerun_seeded_true_atet_5_simulation_oracle",
  oracle_ok,
  paste(
    simulation_oracle[, paste0(
      "bw=", bwfactor, ": estimate=", format(estimate_recomputed, digits = 16),
      ", abs_error=", format(absolute_error, digits = 8)
    )],
    collapse = "; "
  )
)

print(checks)
failed <- checks[passed == FALSE]
if (nrow(failed)) {
  stop(
    nrow(failed), " of ", nrow(checks),
    " DML time-varying validation checks failed: ",
    paste(failed$check, collapse = ", "),
    call. = FALSE
  )
}

cat(
  "All ", nrow(checks),
  " DML time-varying output validation checks passed.\n",
  sep = ""
)
