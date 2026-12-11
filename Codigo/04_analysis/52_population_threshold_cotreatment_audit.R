source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c(required_packages, "rdrobust"))
setup_processed_dirs()

# Same-threshold co-treatment audit for the primary 2019 FORTASEG population
# rule. This module is intentionally separate from 50_rd_did_mechanisms_outcomes.R.
# It does not relabel the fuzzy Wald as FORTASEG-specific. Instead, it:
#   1. tests already-downloaded CNGMD proxies for the Modelo Homologado de
#      Justicia Civica (MHJC) and PUMOT-related urban-planning footprints;
#   2. re-estimates first stages, security outcomes, and negative controls after
#      joint exclusions of states with currently documented 100,000-person laws;
#   3. uses conservative equivalence gates rather than interpreting p > 0.05 as
#      evidence of no co-treatment.
#
# Important scope limits:
#   - the state-law list below is known to be non-exhaustive;
#   - MHJC and urban-plan outcomes are implementation proxies, not actual
#     municipality-year MNPJC/PUMOT receipt rosters;
#   - post-assignment proxies are outcomes, never covariates or sample filters.

cutoff_population <- 100000
fixed_bandwidths <- c(20000, 30000)
bias_bandwidth_multiplier <- 1.5
binary_sesoi <- 0.10
minimum_side_observations <- 10L

pre2019_known_state_codes <- c("07", "18", "20", "26")
all_currently_known_state_codes <- c(
  "06", "07", "18", "19", "20", "24", "26"
)

state_sample_defs <- list(
  list(
    sample_id = "full_primary_2019",
    sample_label = "Full primary 2019 population-rule cohort",
    excluded_states = character(),
    exclusion_note = "No state exclusion."
  ),
  list(
    sample_id = "exclude_pre2019_known_100k_laws",
    sample_label = "Exclude states with currently documented pre-2019 100k laws",
    excluded_states = pre2019_known_state_codes,
    exclusion_note = paste(
      "Jointly excludes state codes 07, 18, 20, and 26.",
      "The legal inventory is not exhaustive."
    )
  ),
  list(
    sample_id = "exclude_all_currently_known_100k_laws",
    sample_label = "Exclude all states with currently documented 100k laws",
    excluded_states = all_currently_known_state_codes,
    exclusion_note = paste(
      "Jointly excludes state codes 06, 07, 18, 19, 20, 24, and 26.",
      "The legal inventory is not exhaustive."
    )
  )
)

qa <- data.table::data.table(
  check_id = character(),
  severity = character(),
  pass = logical(),
  evidence = character()
)

qa_add <- function(check_id, severity, pass, evidence) {
  qa <<- data.table::rbindlist(list(
    qa,
    data.table::data.table(
      check_id = as.character(check_id),
      severity = as.character(severity),
      pass = isTRUE(pass),
      evidence = as.character(evidence)
    )
  ), fill = TRUE)
  invisible(pass)
}

read_processed_pq <- function(relative_path) {
  path <- file.path(processed_dir, relative_path)
  if (!file.exists(path)) {
    stop("Missing processed input: ", path, call. = FALSE)
  }
  data.table::as.data.table(arrow::read_parquet(path))
}

# The audit uses five exact CNGMD tables from modules 1, 2, and 4. Rebuild only
# those tables from the official ZIPs when starting from a clean processed
# directory; otherwise reuse the already-audited Parquet files.
required_cngmd_inputs <- c(
  file.path(
    "cngmd/year_2021/m4",
    "estruc_org_imple_mhjc_cngmd2021_csv__conjunto_de_datos_m4s1p2_cngmd2021.parquet"
  ),
  file.path(
    "cngmd/year_2021/m4",
    "estruc_org_imple_mhjc_cngmd2021_csv__conjunto_de_datos_m4s1p3_cngmd2021.parquet"
  ),
  file.path(
    "cngmd/year_2021/m4",
    "estruc_org_imple_mhjc_cngmd2021_csv__conjunto_de_datos_m4s1p4_cngmd2021.parquet"
  ),
  file.path(
    "cngmd/year_2019/m2",
    "inst_juri_territorial_cngmd2019_csv__tipo_ins_cngmd2019.parquet"
  ),
  file.path(
    "cngmd/year_2021/m2",
    "ins_jur_plan_cngmd2021_csv__m2s13p11_cngmd2021.parquet"
  ),
  file.path(
    "cngmd/year_2019/m1",
    "integrantes_ayuntami_cngmd2019_csv__sind_reg_cngmd2019.parquet"
  ),
  file.path(
    "cngmd/year_2021/m1",
    "ayuntamientos_cngmd2021_csv__conjunto_de_datos_m1s1p3_cngmd2021.parquet"
  ),
  file.path(
    "cngmd/year_2021/m1",
    "ayuntamientos_cngmd2021_csv__conjunto_de_datos_m1s1p6_cngmd2021.parquet"
  )
)
missing_cngmd_inputs <- required_cngmd_inputs[
  !file.exists(file.path(processed_dir, required_cngmd_inputs))
]
if (length(missing_cngmd_inputs)) {
  previous_mode <- Sys.getenv("CNGMD_MODE", unset = NA_character_)
  tryCatch(
    {
      Sys.setenv(CNGMD_MODE = "threshold_cotreatments")
      extraction_environment <- new.env(parent = globalenv())
      sys.source(
        file.path("Codigo", "02_clean", "08_cngmd.R"),
        envir = extraction_environment
      )
    },
    finally = {
      if (is.na(previous_mode)) {
        Sys.unsetenv("CNGMD_MODE")
      } else {
        Sys.setenv(CNGMD_MODE = previous_mode)
      }
    }
  )
}
still_missing_cngmd_inputs <- required_cngmd_inputs[
  !file.exists(file.path(processed_dir, required_cngmd_inputs))
]
if (length(still_missing_cngmd_inputs)) {
  stop(
    "Targeted CNGMD extraction did not create required co-treatment inputs: ",
    paste(still_missing_cngmd_inputs, collapse = ", "),
    call. = FALSE
  )
}

require_columns <- function(x, required, source_id) {
  missing <- setdiff(required, names(x))
  qa_add(
    paste0("required_columns__", source_id),
    "critical",
    length(missing) == 0L,
    if (length(missing)) {
      paste("Missing:", paste(missing, collapse = ", "))
    } else {
      paste("Required columns present:", paste(required, collapse = ", "))
    }
  )
  if (length(missing)) {
    stop(
      "Missing required columns in ", source_id, ": ",
      paste(missing, collapse = ", "),
      call. = FALSE
    )
  }
  invisible(TRUE)
}

standardize_table_key <- function(x, candidates, source_id) {
  key <- candidates[candidates %in% names(x)][1]
  if (is.na(key)) {
    stop("No municipal key found in ", source_id, call. = FALSE)
  }
  x[, cvegeo := std_cvegeo_from_any(get(key))]
  x
}

numeric_code <- function(x) suppressWarnings(as.numeric(as.character(x)))

unexpected_code_tokens <- function(x, allowed_numeric) {
  raw <- toupper(trimws(as.character(x)))
  parsed <- numeric_code(x)
  allowed_sentinels <- c("", "NA", "N/A", "NSS", "ND", "NP", "NULL")
  bad_text <- raw[is.na(parsed) & !is.na(raw) & !raw %in% allowed_sentinels]
  bad_numeric <- parsed[is.finite(parsed) & !parsed %in% allowed_numeric]
  sort(unique(c(bad_text, as.character(bad_numeric))))
}

decode_yes_no_strict <- function(code) {
  code <- numeric_code(code)
  data.table::fcase(
    code == 1, 1,
    code == 2, 0,
    default = NA_real_
  )
}

decode_complete_vs_not <- function(code) {
  code <- numeric_code(code)
  data.table::fcase(
    code == 1, 1,
    code %in% c(2, 3), 0,
    default = NA_real_
  )
}

decode_complete_or_process <- function(code) {
  code <- numeric_code(code)
  data.table::fcase(
    code %in% c(1, 2), 1,
    code == 3, 0,
    default = NA_real_
  )
}

finite_num <- function(x) is.finite(as.numeric(x))
ok_rd_status <- function(x) x %in% c("ok", "ok_constant_local")

rdrobust_fixed_tidy <- function(dt, outcome_col, bandwidth) {
  z <- dt[
    finite_num(running_population) & finite_num(get(outcome_col)),
    .(
      running_population = as.numeric(running_population),
      outcome_value = as.numeric(get(outcome_col))
    )
  ]
  h <- as.numeric(bandwidth)
  b <- bias_bandwidth_multiplier * h
  n_left_h <- z[running_population < 0 & abs(running_population) <= h, .N]
  n_right_h <- z[running_population >= 0 & abs(running_population) <= h, .N]
  base <- data.table::data.table(
    status = "insufficient_support",
    observations_total_sample = nrow(dt),
    observations_finite = nrow(z),
    observations_left = z[running_population < 0, .N],
    observations_right = z[running_population >= 0, .N],
    effective_left = n_left_h,
    effective_right = n_right_h,
    bandwidth = h,
    bias_bandwidth = b,
    bandwidth_left_actual = h,
    bandwidth_right_actual = h,
    bias_bandwidth_left_actual = b,
    bias_bandwidth_right_actual = b,
    estimate_conventional = NA_real_,
    estimate_bias_corrected = NA_real_,
    std_error_robust = NA_real_,
    p_value_robust = NA_real_,
    conf_low_robust = NA_real_,
    conf_high_robust = NA_real_,
    mean_below_bandwidth = z[
      running_population < 0 & abs(running_population) <= h,
      mean(outcome_value)
    ],
    mean_above_bandwidth = z[
      running_population >= 0 & abs(running_population) <= h,
      mean(outcome_value)
    ],
    kernel = "Triangular",
    vce = "NN",
    masspoints = "adjust",
    error_message = NA_character_
  )
  if (
    n_left_h < minimum_side_observations ||
      n_right_h < minimum_side_observations
  ) {
    base[, error_message := paste0(
      "Need at least ", minimum_side_observations,
      " finite observations on each side within h."
    )]
    return(base)
  }

  local_bias_sample <- z[abs(running_population) <= b]
  if (local_bias_sample[, uniqueN(outcome_value)] == 1L) {
    constant_value <- local_bias_sample$outcome_value[1]
    base[, `:=`(
      status = "ok_constant_local",
      estimate_conventional = 0,
      estimate_bias_corrected = 0,
      std_error_robust = 0,
      p_value_robust = 1,
      conf_low_robust = 0,
      conf_high_robust = 0,
      error_message = paste0(
        "Outcome is constant at ", constant_value,
        " inside the common bias bandwidth."
      )
    )]
    return(base)
  }

  fit <- tryCatch(
    rdrobust::rdrobust(
      y = z$outcome_value,
      x = z$running_population,
      c = 0,
      p = 1,
      q = 2,
      h = c(h, h),
      b = c(b, b),
      kernel = "triangular",
      vce = "nn",
      masspoints = "adjust"
    ),
    error = function(e) e
  )
  if (inherits(fit, "error")) {
    base[, `:=`(
      status = "error",
      error_message = conditionMessage(fit)
    )]
    return(base)
  }

  base[, `:=`(
    status = "ok",
    observations_left = as.integer(fit$N[1]),
    observations_right = as.integer(fit$N[2]),
    effective_left = as.integer(fit$N_h[1]),
    effective_right = as.integer(fit$N_h[2]),
    bandwidth_left_actual = as.numeric(fit$bws[1, 1]),
    bandwidth_right_actual = as.numeric(fit$bws[1, 2]),
    bias_bandwidth_left_actual = as.numeric(fit$bws[2, 1]),
    bias_bandwidth_right_actual = as.numeric(fit$bws[2, 2]),
    estimate_conventional = as.numeric(fit$coef[1, 1]),
    estimate_bias_corrected = as.numeric(fit$coef[2, 1]),
    std_error_robust = as.numeric(fit$se[3, 1]),
    p_value_robust = as.numeric(fit$pv[3, 1]),
    conf_low_robust = as.numeric(fit$ci[3, 1]),
    conf_high_robust = as.numeric(fit$ci[3, 2]),
    kernel = as.character(fit$kernel),
    vce = as.character(fit$vce),
    error_message = NA_character_
  )]
  base
}

# -----------------------------------------------------------------------------
# Exact 2019 FORTASEG score and state-exclusion samples.
# -----------------------------------------------------------------------------

rule <- read_model_input("fortaseg_population_rd_rule_year_panel.parquet")
rule <- rule[rule_year == 2019L]
require_columns(
  rule,
  c(
    "cvegeo", "rule_year", "population", "population_source_id",
    "running_population", "above_100k", "received_fortaseg",
    "amount_nominal"
  ),
  "fortaseg_2019_rule"
)
rule[, `:=`(
  cvegeo = std_cvegeo_from_any(cvegeo),
  state_code = substr(std_cvegeo_from_any(cvegeo), 1, 2),
  population = as.numeric(population),
  running_population = as.numeric(running_population),
  above_100k = as.integer(above_100k),
  received_fortaseg = as.numeric(received_fortaseg),
  amount_nominal = as.numeric(amount_nominal)
)]
data.table::setorder(rule, running_population, cvegeo)

qa_add(
  "exact_2019_score_contract",
  "critical",
  nrow(rule) == 2457L &&
    rule[, anyDuplicated(cvegeo)] == 0L &&
    all(abs(
      rule$running_population - (rule$population - cutoff_population)
    ) < 1e-8) &&
    all(rule$above_100k == as.integer(rule$running_population >= 0)) &&
    uniqueN(rule$population_source_id) == 1L &&
    identical(
      unique(rule$population_source_id),
      "CONAPO_municipal_2010_2030_archived_2013"
    ),
  paste0(
    "rows=", nrow(rule),
    "; duplicate municipalities=", rule[, anyDuplicated(cvegeo)],
    "; source=", paste(unique(rule$population_source_id), collapse = ";")
  )
)

deflators <- read_processed_pq("deflators/inpc_annual_deflator_2020.parquet")
require_columns(deflators, c("year", "deflator_to_2020"), "inpc_deflator")
deflator_2019 <- deflators[as.integer(year) == 2019L, as.numeric(deflator_to_2020)]
if (length(deflator_2019) != 1L || !is.finite(deflator_2019)) {
  stop("Expected one finite 2019 INPC deflator.", call. = FALSE)
}
rule[, fortaseg_dose_real_2020_per_100_mxn_pc :=
       (amount_nominal * deflator_2019 / population) / 100]

sample_contract <- data.table::rbindlist(lapply(state_sample_defs, function(s) {
  z <- if (length(s$excluded_states)) {
    rule[!state_code %in% s$excluded_states]
  } else {
    data.table::copy(rule)
  }
  data.table::rbindlist(lapply(fixed_bandwidths, function(h) {
    data.table::data.table(
      sample_id = s$sample_id,
      sample_label = s$sample_label,
      excluded_state_codes = if (length(s$excluded_states)) {
        paste(s$excluded_states, collapse = ";")
      } else {
        "none"
      },
      excluded_state_count = length(s$excluded_states),
      legal_matrix_status = "non_exhaustive_known_state_list",
      exclusion_note = s$exclusion_note,
      bandwidth = h,
      municipalities_total = nrow(z),
      states_remaining = z[, uniqueN(state_code)],
      municipalities_left = z[
        running_population < 0 & abs(running_population) <= h, .N
      ],
      municipalities_right = z[
        running_population >= 0 & abs(running_population) <= h, .N
      ],
      fortaseg_recipients_within_bandwidth = z[
        abs(running_population) <= h,
        sum(received_fortaseg)
      ]
    )
  }), fill = TRUE)
}), fill = TRUE)

qa_add(
  "state_exclusion_sample_support",
  "critical",
  nrow(sample_contract) == length(state_sample_defs) * length(fixed_bandwidths) &&
    all(sample_contract$municipalities_left >= minimum_side_observations) &&
    all(sample_contract$municipalities_right >= minimum_side_observations) &&
    all(sample_contract$legal_matrix_status == "non_exhaustive_known_state_list"),
  paste(
    sample_contract[, paste0(
      sample_id, "@h", bandwidth, "=",
      municipalities_left, "/", municipalities_right
    )],
    collapse = "; "
  )
)

# -----------------------------------------------------------------------------
# Outcome-row builder. Every construct remains one row per municipality before
# sample exclusions; post-assignment constructs are never used as controls.
# -----------------------------------------------------------------------------

base_rows <- rule[, .(
  cvegeo,
  state_code,
  running_population,
  above_100k,
  received_fortaseg,
  fortaseg_dose_real_2020_per_100_mxn_pc
)]
outcome_rows_list <- list()

add_outcome <- function(
  values,
  outcome_id,
  outcome_label,
  domain,
  outcome_family,
  outcome_unit,
  outcome_year = NA_integer_,
  reference_year = NA_integer_,
  period = NA_character_,
  binary_outcome = FALSE,
  gate_role = "diagnostic",
  source_path,
  coding_rule,
  harmonization_status = "not_applicable"
) {
  if (length(values) != nrow(base_rows)) {
    stop("Outcome length mismatch for ", outcome_id, call. = FALSE)
  }
  values <- as.numeric(values)
  if (binary_outcome) {
    bad <- unique(values[is.finite(values) & !values %in% c(0, 1)])
    if (length(bad)) {
      stop(
        "Binary outcome ", outcome_id, " has non-binary values: ",
        paste(bad, collapse = ", "),
        call. = FALSE
      )
    }
  }
  outcome_rows_list[[length(outcome_rows_list) + 1L]] <<-
    data.table::copy(base_rows)[, `:=`(
      outcome_id = outcome_id,
      outcome_label = outcome_label,
      domain = domain,
      outcome_family = outcome_family,
      outcome_unit = outcome_unit,
      outcome_year = as.integer(outcome_year),
      reference_year = as.integer(reference_year),
      period = as.character(period),
      binary_outcome = isTRUE(binary_outcome),
      gate_role = gate_role,
      source_path = source_path,
      coding_rule = coding_rule,
      harmonization_status = harmonization_status,
      outcome_value = values,
      outcome_observed = as.integer(is.finite(values))
    )]
  invisible(TRUE)
}

align_column_to_rule <- function(x, value_col) {
  x[[value_col]][match(base_rows$cvegeo, x$cvegeo)]
}

# -----------------------------------------------------------------------------
# 1. Modelo Homologado de Justicia Civica implementation proxies.
# -----------------------------------------------------------------------------

mhjc_paths <- c(
  diagnosis = paste0(
    "cngmd/year_2021/m4/",
    "estruc_org_imple_mhjc_cngmd2021_csv__conjunto_de_datos_",
    "m4s1p2_cngmd2021.parquet"
  ),
  plan = paste0(
    "cngmd/year_2021/m4/",
    "estruc_org_imple_mhjc_cngmd2021_csv__conjunto_de_datos_",
    "m4s1p3_cngmd2021.parquet"
  ),
  actions = paste0(
    "cngmd/year_2021/m4/",
    "estruc_org_imple_mhjc_cngmd2021_csv__conjunto_de_datos_",
    "m4s1p4_cngmd2021.parquet"
  )
)

mhjc_diagnosis <- standardize_table_key(
  read_processed_pq(mhjc_paths[["diagnosis"]]),
  c("cvegeo", "ubicageo_c"),
  "mhjc_diagnosis"
)
mhjc_plan <- standardize_table_key(
  read_processed_pq(mhjc_paths[["plan"]]),
  c("cvegeo", "ubicageo_c"),
  "mhjc_plan"
)
mhjc_actions <- standardize_table_key(
  read_processed_pq(mhjc_paths[["actions"]]),
  c("cvegeo", "ubicageo_c"),
  "mhjc_actions"
)
require_columns(mhjc_diagnosis, c("cvegeo", "respnn1"), "mhjc_diagnosis")
require_columns(mhjc_plan, c("cvegeo", "respnn1"), "mhjc_plan")
require_columns(
  mhjc_actions,
  c("cvegeo", "rensnn1", paste0("acimun", 1:8)),
  "mhjc_actions"
)

mhjc_unique <- all(c(
  mhjc_diagnosis[, anyDuplicated(cvegeo)] == 0L,
  mhjc_plan[, anyDuplicated(cvegeo)] == 0L,
  mhjc_actions[, anyDuplicated(cvegeo)] == 0L
))
qa_add(
  "mhjc_source_grain_unique_municipality",
  "critical",
  mhjc_unique,
  paste0(
    "rows diagnosis/plan/actions=",
    nrow(mhjc_diagnosis), "/", nrow(mhjc_plan), "/", nrow(mhjc_actions),
    "; duplicate keys=",
    mhjc_diagnosis[, anyDuplicated(cvegeo)], "/",
    mhjc_plan[, anyDuplicated(cvegeo)], "/",
    mhjc_actions[, anyDuplicated(cvegeo)]
  )
)

mhjc_bad_codes <- unique(c(
  unexpected_code_tokens(mhjc_diagnosis$respnn1, c(0, 1, 2, 3, 9, 97, 98)),
  unexpected_code_tokens(mhjc_plan$respnn1, c(0, 1, 2, 3, 9, 97, 98)),
  unexpected_code_tokens(mhjc_actions$rensnn1, c(0, 1, 2, 3, 9, 97, 98))
))
qa_add(
  "mhjc_response_codes_valid",
  "high",
  length(mhjc_bad_codes) == 0L,
  if (length(mhjc_bad_codes)) {
    paste("Unexpected code tokens:", paste(mhjc_bad_codes, collapse = ", "))
  } else {
    "Only documented response codes and missing-value sentinels are present."
  }
)

diagnosis_code <- numeric_code(align_column_to_rule(mhjc_diagnosis, "respnn1"))
plan_code <- numeric_code(align_column_to_rule(mhjc_plan, "respnn1"))
action_code <- numeric_code(align_column_to_rule(mhjc_actions, "rensnn1"))

mhjc_actions[, action_count_raw := rowSums(
  vapply(
    .SD,
    function(v) as.character(v) == "1",
    logical(nrow(mhjc_actions))
  ),
  na.rm = TRUE
), .SDcols = paste0("acimun", 1:8)]
mhjc_actions[, action_count_harmonized := data.table::fcase(
  numeric_code(rensnn1) == 1, as.numeric(action_count_raw),
  numeric_code(rensnn1) == 2, 0,
  default = NA_real_
)]
action_count <- as.numeric(align_column_to_rule(
  mhjc_actions,
  "action_count_harmonized"
))

mhjc_source_note <- paste(
  file.path("Datos", "processed", mhjc_paths),
  collapse = ";"
)
add_outcome(
  decode_complete_vs_not(diagnosis_code),
  "mhjc_diagnosis_complete",
  "Completed integral civic-justice diagnosis",
  "mhjc_implementation_proxy",
  "mhjc_diagnosis",
  "binary indicator",
  outcome_year = 2021L,
  period = "at_2021_census_application",
  binary_outcome = TRUE,
  gate_role = "cotreatment_proxy",
  source_path = file.path("Datos", "processed", mhjc_paths[["diagnosis"]]),
  coding_rule = paste(
    "Code 1=complete; codes 2=in process and 3=no are zero;",
    "0/9/97/98 and sentinels are missing."
  )
)
add_outcome(
  decode_complete_or_process(diagnosis_code),
  "mhjc_diagnosis_complete_or_in_process",
  "Completed or in-process integral civic-justice diagnosis",
  "mhjc_implementation_proxy",
  "mhjc_diagnosis",
  "binary indicator",
  outcome_year = 2021L,
  period = "at_2021_census_application",
  binary_outcome = TRUE,
  gate_role = "cotreatment_proxy",
  source_path = file.path("Datos", "processed", mhjc_paths[["diagnosis"]]),
  coding_rule = paste(
    "Codes 1=complete and 2=in process are one; code 3=no is zero;",
    "0/9/97/98 and sentinels are missing."
  )
)
add_outcome(
  decode_complete_vs_not(plan_code),
  "mhjc_plan_complete",
  "Completed civic-justice implementation plan",
  "mhjc_implementation_proxy",
  "mhjc_plan",
  "binary indicator",
  outcome_year = 2021L,
  period = "at_2021_census_application",
  binary_outcome = TRUE,
  gate_role = "cotreatment_proxy",
  source_path = file.path("Datos", "processed", mhjc_paths[["plan"]]),
  coding_rule = paste(
    "Code 1=complete; codes 2=in process and 3=no are zero;",
    "0/9/97/98 and sentinels are missing."
  )
)
add_outcome(
  decode_complete_or_process(plan_code),
  "mhjc_plan_complete_or_in_process",
  "Completed or in-process civic-justice implementation plan",
  "mhjc_implementation_proxy",
  "mhjc_plan",
  "binary indicator",
  outcome_year = 2021L,
  period = "at_2021_census_application",
  binary_outcome = TRUE,
  gate_role = "cotreatment_proxy",
  source_path = file.path("Datos", "processed", mhjc_paths[["plan"]]),
  coding_rule = paste(
    "Codes 1=complete and 2=in process are one; code 3=no is zero;",
    "0/9/97/98 and sentinels are missing."
  )
)
add_outcome(
  decode_yes_no_strict(action_code),
  "mhjc_actions_implemented_2020",
  "Actions implemented under the Homologated Civic Justice Model",
  "mhjc_implementation_proxy",
  "mhjc_actions",
  "binary indicator",
  outcome_year = 2020L,
  period = "end_2020",
  binary_outcome = TRUE,
  gate_role = "cotreatment_proxy",
  source_path = file.path("Datos", "processed", mhjc_paths[["actions"]]),
  coding_rule = paste(
    "Code 1=yes and 2=no; 0/9/97/98 and sentinels are missing.",
    "No-aplica is not silently recoded to zero."
  )
)
add_outcome(
  action_count,
  "mhjc_action_count_2020",
  "Number of listed Homologated Civic Justice Model actions implemented",
  "mhjc_implementation_proxy",
  "mhjc_actions",
  "count from 0 to 8",
  outcome_year = 2020L,
  period = "end_2020",
  binary_outcome = FALSE,
  gate_role = "cotreatment_proxy_continuous",
  source_path = mhjc_source_note,
  coding_rule = paste(
    "Counts acimun1-acimun8 equal to 1 when rensnn1=yes;",
    "zero when rensnn1=no; other response statuses are missing."
  )
)

# -----------------------------------------------------------------------------
# 2. PUMOT-related urban-plan footprints, harmonized only where the question and
# response coding are reproducibly comparable across CNGMD 2019 and 2021.
# -----------------------------------------------------------------------------

pumot_pre_path <- paste0(
  "cngmd/year_2019/m2/",
  "inst_juri_territorial_cngmd2019_csv__tipo_ins_cngmd2019.parquet"
)
pumot_post_path <- paste0(
  "cngmd/year_2021/m2/",
  "ins_jur_plan_cngmd2021_csv__m2s13p11_cngmd2021.parquet"
)
pumot_pre_all <- standardize_table_key(
  read_processed_pq(pumot_pre_path),
  c("cvegeo", "ubic_geo"),
  "pumot_urban_plans_2018"
)
pumot_post_all <- standardize_table_key(
  read_processed_pq(pumot_post_path),
  c("cvegeo", "ubicageo_c"),
  "pumot_urban_plans_2020"
)
require_columns(
  pumot_pre_all,
  c("cvegeo", "ins_plan", "re_snn1", "re_nsnn1"),
  "pumot_urban_plans_2018"
)
require_columns(
  pumot_post_all,
  c("cvegeo", "instmun_a", "rensnn1", "rensnn2", "rensnn3"),
  "pumot_urban_plans_2020"
)

# Code 1 is "Plan or municipal urban-development program" in both waves.
pumot_pre <- pumot_pre_all[numeric_code(ins_plan) == 1]
pumot_post <- pumot_post_all[numeric_code(instmun_a) == 1]
pumot_unique <-
  pumot_pre[, anyDuplicated(cvegeo)] == 0L &&
  pumot_post[, anyDuplicated(cvegeo)] == 0L
pumot_bad_codes <- unique(c(
  unexpected_code_tokens(pumot_pre$re_snn1, c(0, 1, 2, 9, 97, 98)),
  unexpected_code_tokens(pumot_pre$re_nsnn1, c(0, 1, 2, 9, 97, 98)),
  unexpected_code_tokens(pumot_post$rensnn1, c(0, 1, 2, 9, 97, 98)),
  unexpected_code_tokens(pumot_post$rensnn2, c(0, 1, 2, 9, 97, 98)),
  unexpected_code_tokens(pumot_post$rensnn3, c(0, 1, 2, 9, 97, 98))
))
pumot_harmonized <- pumot_unique && length(pumot_bad_codes) == 0L

qa_add(
  "pumot_plan_question_harmonization",
  "critical",
  pumot_harmonized,
  paste0(
    "Filtered code-1 rows 2018/2020=", nrow(pumot_pre), "/", nrow(pumot_post),
    "; duplicate keys=", pumot_pre[, anyDuplicated(cvegeo)], "/",
    pumot_post[, anyDuplicated(cvegeo)],
    "; unexpected codes=",
    if (length(pumot_bad_codes)) paste(pumot_bad_codes, collapse = ";") else "none"
  )
)

pumot_harmonization <- data.table::data.table(
  construct_id = c(
    "municipal_urban_plan_exists",
    "municipal_urban_plan_published",
    "municipal_urban_plan_modified_2020",
    "municipal_urban_plan_change_2018_2020"
  ),
  source_2018 = file.path("Datos", "processed", pumot_pre_path),
  source_2020 = file.path("Datos", "processed", pumot_post_path),
  instrument_code_2018 = 1L,
  instrument_code_2020 = 1L,
  crosswave_comparable = c(TRUE, TRUE, FALSE, TRUE),
  status = if (pumot_harmonized) "harmonized" else "not_harmonized",
  coding_rule = c(
    paste(
      "Strict yes/no mapping only: 1=yes, 2=no;",
      "0=no aplica and 9/97/98 are missing."
    ),
    paste(
      "If plan existence is no, publication is logically zero;",
      "otherwise publication uses 1=yes and 2=no."
    ),
    paste(
      "2020 footprint only. If plan existence is no, modification is logically zero;",
      "otherwise 1=yes and 2=no."
    ),
    "Post-2020 strict existence minus pre-2018 strict existence.",
    ""
  )[1:4],
  limitation = c(
    rep(
      paste(
        "These are plan footprints, not PUMOT receipt.",
        "The 2020 wave has substantial no-aplica/nonresponse that remains missing."
      ),
      4
    )
  )
)

if (pumot_harmonized) {
  pre_exist_code <- numeric_code(align_column_to_rule(pumot_pre, "re_snn1"))
  pre_publish_code <- numeric_code(align_column_to_rule(pumot_pre, "re_nsnn1"))
  post_exist_code <- numeric_code(align_column_to_rule(pumot_post, "rensnn1"))
  post_modify_code <- numeric_code(align_column_to_rule(pumot_post, "rensnn2"))
  post_publish_code <- numeric_code(align_column_to_rule(pumot_post, "rensnn3"))

  pre_exists <- decode_yes_no_strict(pre_exist_code)
  post_exists <- decode_yes_no_strict(post_exist_code)
  pre_published <- data.table::fcase(
    pre_exists == 0, 0,
    pre_exists == 1 & pre_publish_code == 1, 1,
    pre_exists == 1 & pre_publish_code == 2, 0,
    default = NA_real_
  )
  post_modified <- data.table::fcase(
    post_exists == 0, 0,
    post_exists == 1 & post_modify_code == 1, 1,
    post_exists == 1 & post_modify_code == 2, 0,
    default = NA_real_
  )
  post_published <- data.table::fcase(
    post_exists == 0, 0,
    post_exists == 1 & post_publish_code == 1, 1,
    post_exists == 1 & post_publish_code == 2, 0,
    default = NA_real_
  )
  newly_exists <- data.table::fifelse(
    finite_num(pre_exists) & finite_num(post_exists),
    as.numeric(pre_exists == 0 & post_exists == 1),
    NA_real_
  )
  new_or_modified <- data.table::fcase(
    finite_num(pre_exists) & post_exists == 0, 0,
    pre_exists == 0 & post_exists == 1, 1,
    pre_exists == 1 & post_exists == 1 & post_modified == 1, 1,
    pre_exists == 1 & post_exists == 1 & post_modified == 0, 0,
    default = NA_real_
  )
  exists_change <- data.table::fifelse(
    finite_num(pre_exists) & finite_num(post_exists),
    post_exists - pre_exists,
    NA_real_
  )

  pumot_sources <- paste(
    file.path("Datos", "processed", c(pumot_pre_path, pumot_post_path)),
    collapse = ";"
  )
  add_outcome(
    pre_exists,
    "urban_plan_exists_2018",
    "Municipal urban-development plan existed in 2018",
    "pumot_plan_footprint",
    "urban_plan_instrument",
    "binary indicator",
    outcome_year = 2018L,
    period = "pre_rule_baseline",
    binary_outcome = TRUE,
    gate_role = "baseline_balance",
    source_path = file.path("Datos", "processed", pumot_pre_path),
    coding_rule = "Strict 1=yes and 2=no; all other statuses are missing.",
    harmonization_status = "harmonized_strict_yes_no"
  )
  add_outcome(
    post_exists,
    "urban_plan_exists_2020",
    "Municipal urban-development plan existed in 2020",
    "pumot_plan_footprint",
    "urban_plan_instrument",
    "binary indicator",
    outcome_year = 2020L,
    period = "post_rule_footprint",
    binary_outcome = TRUE,
    gate_role = "cotreatment_proxy",
    source_path = file.path("Datos", "processed", pumot_post_path),
    coding_rule = "Strict 1=yes and 2=no; all other statuses are missing.",
    harmonization_status = "harmonized_strict_yes_no"
  )
  add_outcome(
    newly_exists,
    "urban_plan_newly_exists_2018_2020",
    "Municipal urban-development plan newly existed between 2018 and 2020",
    "pumot_plan_footprint",
    "urban_plan_instrument",
    "binary indicator",
    outcome_year = 2020L,
    reference_year = 2018L,
    period = "change_2018_2020",
    binary_outcome = TRUE,
    gate_role = "cotreatment_proxy",
    source_path = pumot_sources,
    coding_rule = "One only when strict existence changes from no in 2018 to yes in 2020.",
    harmonization_status = "harmonized_strict_yes_no"
  )
  add_outcome(
    post_modified,
    "urban_plan_modified_2020",
    "Municipal urban-development plan was modified by 2020",
    "pumot_plan_footprint",
    "urban_plan_instrument",
    "binary indicator",
    outcome_year = 2020L,
    period = "post_rule_footprint",
    binary_outcome = TRUE,
    gate_role = "cotreatment_proxy",
    source_path = file.path("Datos", "processed", pumot_post_path),
    coding_rule = paste(
      "No plan implies no modification; among existing plans,",
      "1=yes and 2=no; other statuses are missing."
    ),
    harmonization_status = "2020_footprint_only"
  )
  add_outcome(
    post_published,
    "urban_plan_published_2020",
    "Municipal urban-development plan was officially published by 2020",
    "pumot_plan_footprint",
    "urban_plan_instrument",
    "binary indicator",
    outcome_year = 2020L,
    period = "post_rule_footprint",
    binary_outcome = TRUE,
    gate_role = "cotreatment_proxy",
    source_path = file.path("Datos", "processed", pumot_post_path),
    coding_rule = paste(
      "No plan implies not published; among existing plans,",
      "1=yes and 2=no; other statuses are missing."
    ),
    harmonization_status = "harmonized_logical_zero"
  )
  add_outcome(
    new_or_modified,
    "urban_plan_new_or_modified_2018_2020",
    "Municipal urban-development plan was new or modified between 2018 and 2020",
    "pumot_plan_footprint",
    "urban_plan_instrument",
    "binary indicator",
    outcome_year = 2020L,
    reference_year = 2018L,
    period = "change_2018_2020",
    binary_outcome = TRUE,
    gate_role = "cotreatment_proxy",
    source_path = pumot_sources,
    coding_rule = paste(
      "One for a newly existing plan or a reported modification of a plan",
      "that existed in both waves; strict existence responses required."
    ),
    harmonization_status = "harmonized_strict_yes_no"
  )
  add_outcome(
    exists_change,
    "urban_plan_exists_change_2018_2020",
    "Change in municipal urban-development plan existence, 2018 to 2020",
    "pumot_plan_footprint",
    "urban_plan_instrument",
    "change in binary indicator",
    outcome_year = 2020L,
    reference_year = 2018L,
    period = "change_2018_2020",
    binary_outcome = FALSE,
    gate_role = "cotreatment_proxy_continuous",
    source_path = pumot_sources,
    coding_rule = "Strict post-2020 existence minus strict pre-2018 existence.",
    harmonization_status = "harmonized_strict_yes_no"
  )

  strict_pair_h20 <- data.table::data.table(
    running_population = base_rows$running_population,
    value = exists_change
  )
  qa_add(
    "pumot_strict_pair_local_coverage",
    "high",
    strict_pair_h20[
      running_population < 0 & abs(running_population) <= 20000 & finite_num(value),
      .N
    ] >= 20L && strict_pair_h20[
      running_population >= 0 & abs(running_population) <= 20000 & finite_num(value),
      .N
    ] >= 20L,
    paste0(
      "Strict paired finite L/R within 20k=",
      strict_pair_h20[
        running_population < 0 & abs(running_population) <= 20000 & finite_num(value),
        .N
      ],
      "/",
      strict_pair_h20[
        running_population >= 0 & abs(running_population) <= 20000 & finite_num(value),
        .N
      ]
    )
  )
}

# -----------------------------------------------------------------------------
# 3a. Direct state-governance outcomes: syndics and councilors in 2018/2020.
# -----------------------------------------------------------------------------

governance_pre_path <- paste0(
  "cngmd/year_2019/m1/",
  "integrantes_ayuntami_cngmd2019_csv__sind_reg_cngmd2019.parquet"
)
governance_syndics_post_path <- paste0(
  "cngmd/year_2021/m1/",
  "ayuntamientos_cngmd2021_csv__conjunto_de_datos_",
  "m1s1p3_cngmd2021.parquet"
)
governance_councilors_post_path <- paste0(
  "cngmd/year_2021/m1/",
  "ayuntamientos_cngmd2021_csv__conjunto_de_datos_",
  "m1s1p6_cngmd2021.parquet"
)

governance_pre_all <- standardize_table_key(
  read_processed_pq(governance_pre_path),
  c("cvegeo", "ubic_geo"),
  "governance_2018"
)
governance_syndics_post <- standardize_table_key(
  read_processed_pq(governance_syndics_post_path),
  c("cvegeo", "ubicageo_c"),
  "governance_syndics_2020"
)
governance_councilors_post <- standardize_table_key(
  read_processed_pq(governance_councilors_post_path),
  c("cvegeo", "ubicageo_c"),
  "governance_councilors_2020"
)
require_columns(
  governance_pre_all,
  c("cvegeo", "carg_pub", "totalca1"),
  "governance_2018"
)
require_columns(
  governance_syndics_post,
  c("cvegeo", "sexostt"),
  "governance_syndics_2020"
)
require_columns(
  governance_councilors_post,
  c("cvegeo", "sexostt"),
  "governance_councilors_2020"
)

governance_syndics_pre <- governance_pre_all[numeric_code(carg_pub) == 1]
governance_councilors_pre <- governance_pre_all[numeric_code(carg_pub) == 2]
governance_unique <- all(c(
  governance_syndics_pre[, anyDuplicated(cvegeo)] == 0L,
  governance_councilors_pre[, anyDuplicated(cvegeo)] == 0L,
  governance_syndics_post[, anyDuplicated(cvegeo)] == 0L,
  governance_councilors_post[, anyDuplicated(cvegeo)] == 0L
))
qa_add(
  "state_governance_source_grain_unique",
  "critical",
  governance_unique,
  paste0(
    "Duplicate municipal keys pre-syndics/pre-councilors/post-syndics/post-councilors=",
    governance_syndics_pre[, anyDuplicated(cvegeo)], "/",
    governance_councilors_pre[, anyDuplicated(cvegeo)], "/",
    governance_syndics_post[, anyDuplicated(cvegeo)], "/",
    governance_councilors_post[, anyDuplicated(cvegeo)]
  )
)

syndics_2018 <- numeric_code(align_column_to_rule(governance_syndics_pre, "totalca1"))
councilors_2018 <- numeric_code(align_column_to_rule(governance_councilors_pre, "totalca1"))
syndics_2020 <- numeric_code(align_column_to_rule(governance_syndics_post, "sexostt"))
councilors_2020 <- numeric_code(align_column_to_rule(governance_councilors_post, "sexostt"))
for (v in c("syndics_2018", "councilors_2018", "syndics_2020", "councilors_2020")) {
  value <- get(v)
  value[value < 0] <- NA_real_
  assign(v, value)
}

governance_sources <- paste(
  file.path(
    "Datos", "processed",
    c(
      governance_pre_path,
      governance_syndics_post_path,
      governance_councilors_post_path
    )
  ),
  collapse = ";"
)
add_outcome(
  syndics_2018,
  "state_law_syndics_level_2018",
  "Syndics serving on the municipal council in 2018",
  "state_governance_threshold_diagnostic",
  "municipal_council_structure",
  "count",
  outcome_year = 2018L,
  period = "pre_rule_baseline",
  source_path = file.path("Datos", "processed", governance_pre_path),
  coding_rule = "CNGMD charge code 1; nonnegative reported total only."
)
add_outcome(
  councilors_2018,
  "state_law_councilors_level_2018",
  "Councilors serving on the municipal council in 2018",
  "state_governance_threshold_diagnostic",
  "municipal_council_structure",
  "count",
  outcome_year = 2018L,
  period = "pre_rule_baseline",
  source_path = file.path("Datos", "processed", governance_pre_path),
  coding_rule = "CNGMD charge code 2; nonnegative reported total only."
)
add_outcome(
  syndics_2020 - syndics_2018,
  "state_law_syndics_change_2018_2020",
  "Change in syndics serving on the municipal council, 2018 to 2020",
  "state_governance_threshold_diagnostic",
  "municipal_council_structure",
  "change in count",
  outcome_year = 2020L,
  reference_year = 2018L,
  period = "change_2018_2020",
  source_path = governance_sources,
  coding_rule = "Reported 2020 total minus reported 2018 total; both required."
)
add_outcome(
  councilors_2020 - councilors_2018,
  "state_law_councilors_change_2018_2020",
  "Change in councilors serving on the municipal council, 2018 to 2020",
  "state_governance_threshold_diagnostic",
  "municipal_council_structure",
  "change in count",
  outcome_year = 2020L,
  reference_year = 2018L,
  period = "change_2018_2020",
  source_path = governance_sources,
  coding_rule = "Reported 2020 total minus reported 2018 total; both required."
)

# -----------------------------------------------------------------------------
# 3b. Main security outcomes and fiscal negative-control footprints under the
# same joint state exclusions. All are changes from the common 2018 reference.
# -----------------------------------------------------------------------------

panel <- read_model_input("fiscal_adjustment_panel.parquet")
panel[, `:=`(
  cvegeo = std_cvegeo_from_any(cvegeo),
  year = as.integer(year)
)]
panel_outcome_meta <- data.table::data.table(
  source_variable = c(
    "homicide_occurrence_deaths_rate_100k",
    "sesnsp_homicide_doloso_rate_100k",
    "sesnsp_total_reported_crimes_rate_100k",
    "sesnsp_narcomenudeo_rate_100k",
    "log1p_chapter_inversion_publica_real_2020_pc",
    "log1p_other_expenditure_ex_security_public_broad_real_2020_pc",
    "log1p_security_public_broad_expenditure_net_fortaseg_alloc_truncated_real_2020_pc",
    "log1p_own_source_revenue_real_2020_pc",
    "log1p_fortamun_monto_pagado_real_2020_pc"
  ),
  outcome_stub = c(
    "inegi_homicide_occurrence",
    "sesnsp_intentional_homicide",
    "sesnsp_total_recorded_crime",
    "sesnsp_narcomenudeo",
    "public_investment",
    "nonsecurity_expenditure",
    "security_spending_net_fortaseg_allocation",
    "own_source_revenue",
    "fortamun_paid"
  ),
  outcome_label = c(
    "INEGI homicide deaths by municipality of occurrence",
    "SESNSP recorded intentional homicide",
    "SESNSP total recorded crime",
    "SESNSP recorded retail-drug offenses",
    "Public-investment expenditure per capita",
    "Expenditure other than broad public-security expenditure per capita",
    "Broad public-security expenditure net of FORTASEG allocation per capita",
    "Own-source municipal revenue per capita",
    "FORTAMUN paid per capita"
  ),
  domain = c(
    rep("security_outcome", 4),
    "pumot_fiscal_footprint",
    "fiscal_negative_control",
    "security_fiscal_cotreatment_diagnostic",
    "fiscal_negative_control",
    "fiscal_negative_control"
  ),
  outcome_family = c(
    "hard_endpoint",
    "recorded_violence",
    "recorded_crime",
    "detection_reporting",
    "urban_planning_fiscal_footprint",
    "general_municipal_spending",
    "non_fortaseg_security_spending",
    "own_source_revenue",
    "formula_transfer_placebo"
  ),
  outcome_unit = c(
    rep("change in annual rate per 100,000 from 2018", 4),
    rep("change in log(1 + real-2020 MXN per capita) from 2018", 5)
  ),
  gate_role = c(
    rep("main_security_outcome", 4),
    "pumot_fiscal_footprint",
    "negative_control",
    "security_cotreatment_diagnostic",
    "negative_control",
    "negative_control"
  )
)
require_columns(
  panel,
  c("cvegeo", "year", panel_outcome_meta$source_variable),
  "fiscal_adjustment_panel"
)
qa_add(
  "fiscal_panel_unique_municipality_year",
  "critical",
  panel[, anyDuplicated(paste(cvegeo, year))] == 0L,
  paste0(
    "rows=", nrow(panel),
    "; duplicate municipality-years=", panel[, anyDuplicated(paste(cvegeo, year))]
  )
)

analysis_years <- 2019:2022
for (i in seq_len(nrow(panel_outcome_meta))) {
  meta <- panel_outcome_meta[i]
  pre <- panel[year == 2018L, .(
    cvegeo,
    pre_value = as.numeric(get(meta$source_variable))
  )]
  for (y in analysis_years) {
    post <- panel[year == y, .(
      cvegeo,
      post_value = as.numeric(get(meta$source_variable))
    )]
    pair <- merge(pre, post, by = "cvegeo", all = TRUE, sort = FALSE)
    pair[, outcome_value := post_value - pre_value]
    values <- pair$outcome_value[match(base_rows$cvegeo, pair$cvegeo)]
    period <- data.table::fcase(
      y == 2019L, "active_assignment_year",
      y == 2020L, "active_program_followup",
      default = "post_abolition"
    )
    add_outcome(
      values,
      paste0(meta$outcome_stub, "__change_2018_", y),
      paste0(meta$outcome_label, ": change 2018 to ", y),
      meta$domain,
      meta$outcome_family,
      meta$outcome_unit,
      outcome_year = y,
      reference_year = 2018L,
      period = period,
      binary_outcome = FALSE,
      gate_role = meta$gate_role,
      source_path = file.path(
        "Datos", "model_inputs", "fiscal_adjustment_panel.parquet"
      ),
      coding_rule = paste0(
        "Municipality-level value in ", y,
        " minus the same source variable in 2018; both observations required."
      )
    )
  }
}

outcome_rows <- data.table::rbindlist(outcome_rows_list, fill = TRUE)
data.table::setorder(outcome_rows, outcome_id, running_population, cvegeo)

qa_add(
  "outcome_rows_unique_grain",
  "critical",
  outcome_rows[, anyDuplicated(paste(outcome_id, cvegeo))] == 0L &&
    outcome_rows[, uniqueN(cvegeo), by = outcome_id][, all(V1 == nrow(rule))],
  paste0(
    "outcomes=", outcome_rows[, uniqueN(outcome_id)],
    "; duplicate outcome-municipality keys=",
    outcome_rows[, anyDuplicated(paste(outcome_id, cvegeo))]
  )
)
qa_add(
  "binary_outcomes_are_binary",
  "critical",
  outcome_rows[
    binary_outcome & finite_num(outcome_value),
    all(outcome_value %in% c(0, 1))
  ],
  paste0(
    "finite binary rows=",
    outcome_rows[binary_outcome & finite_num(outcome_value), .N]
  )
)

outcome_manifest <- unique(outcome_rows[, .(
  outcome_id,
  outcome_label,
  domain,
  outcome_family,
  outcome_unit,
  outcome_year,
  reference_year,
  period,
  binary_outcome,
  gate_role,
  source_path,
  coding_rule,
  harmonization_status
)])
coverage <- outcome_rows[, .(
  municipalities_total = .N,
  observed_total = sum(outcome_observed),
  observed_share = mean(outcome_observed),
  observed_left_h20 = sum(
    outcome_observed == 1L & running_population < 0 &
      abs(running_population) <= 20000
  ),
  observed_right_h20 = sum(
    outcome_observed == 1L & running_population >= 0 &
      abs(running_population) <= 20000
  )
), by = outcome_id]
outcome_manifest <- merge(
  outcome_manifest,
  coverage,
  by = "outcome_id",
  all.x = TRUE,
  sort = FALSE
)

# -----------------------------------------------------------------------------
# Common fixed-bandwidth RBC estimates, missingness audits, and state exclusions.
# -----------------------------------------------------------------------------

outcome_estimate_list <- list()
missingness_estimate_list <- list()
outcome_groups <- split(outcome_rows, outcome_rows$outcome_id)

for (outcome_id_i in names(outcome_groups)) {
  rows_i <- data.table::as.data.table(outcome_groups[[outcome_id_i]])
  meta_i <- rows_i[1]
  for (s in state_sample_defs) {
    sample_i <- if (length(s$excluded_states)) {
      rows_i[!state_code %in% s$excluded_states]
    } else {
      data.table::copy(rows_i)
    }
    for (h in fixed_bandwidths) {
      est <- rdrobust_fixed_tidy(sample_i, "outcome_value", h)
      est[, `:=`(
        sample_id = s$sample_id,
        sample_label = s$sample_label,
        excluded_state_codes = if (length(s$excluded_states)) {
          paste(s$excluded_states, collapse = ";")
        } else {
          "none"
        },
        legal_matrix_status = "non_exhaustive_known_state_list",
        exclusion_note = s$exclusion_note,
        outcome_id = meta_i$outcome_id,
        outcome_label = meta_i$outcome_label,
        domain = meta_i$domain,
        outcome_family = meta_i$outcome_family,
        outcome_unit = meta_i$outcome_unit,
        outcome_year = meta_i$outcome_year,
        reference_year = meta_i$reference_year,
        period = meta_i$period,
        binary_outcome = meta_i$binary_outcome,
        gate_role = meta_i$gate_role,
        source_path = meta_i$source_path,
        coding_rule = meta_i$coding_rule,
        harmonization_status = meta_i$harmonization_status
      )]
      outcome_estimate_list[[length(outcome_estimate_list) + 1L]] <- est

      sample_i[, observed_for_rd := as.numeric(is.finite(outcome_value))]
      miss <- rdrobust_fixed_tidy(sample_i, "observed_for_rd", h)
      miss[, `:=`(
        sample_id = s$sample_id,
        sample_label = s$sample_label,
        excluded_state_codes = if (length(s$excluded_states)) {
          paste(s$excluded_states, collapse = ";")
        } else {
          "none"
        },
        legal_matrix_status = "non_exhaustive_known_state_list",
        exclusion_note = s$exclusion_note,
        outcome_id = meta_i$outcome_id,
        outcome_label = meta_i$outcome_label,
        domain = meta_i$domain,
        outcome_family = meta_i$outcome_family,
        outcome_year = meta_i$outcome_year,
        reference_year = meta_i$reference_year,
        period = meta_i$period,
        gate_role = meta_i$gate_role,
        overall_observed_share = mean(sample_i$observed_for_rd),
        observed_share_below_bandwidth = sample_i[
          running_population < 0 & abs(running_population) <= h,
          mean(observed_for_rd)
        ],
        observed_share_above_bandwidth = sample_i[
          running_population >= 0 & abs(running_population) <= h,
          mean(observed_for_rd)
        ]
      )]
      missingness_estimate_list[[length(missingness_estimate_list) + 1L]] <- miss
    }
  }
}

state_exclusion_outcomes <- data.table::rbindlist(
  outcome_estimate_list,
  fill = TRUE
)
missingness_estimates <- data.table::rbindlist(
  missingness_estimate_list,
  fill = TRUE
)

state_exclusion_outcomes[, p_value_holm := NA_real_]
state_exclusion_outcomes[
  ok_rd_status(status) & is.finite(p_value_robust),
  p_value_holm := stats::p.adjust(p_value_robust, method = "holm"),
  by = .(sample_id, bandwidth, domain, outcome_year)
]
missingness_estimates[, p_value_holm := NA_real_]
missingness_estimates[
  ok_rd_status(status) & is.finite(p_value_robust),
  p_value_holm := stats::p.adjust(p_value_robust, method = "holm"),
  by = .(sample_id, bandwidth, domain, outcome_year)
]

first_stage_list <- list()
first_stage_meta <- data.table::data.table(
  treatment_variable = c(
    "received_fortaseg",
    "fortaseg_dose_real_2020_per_100_mxn_pc"
  ),
  treatment_label = c(
    "FORTASEG recipient indicator",
    "FORTASEG real-2020 dose per 100 MXN per capita"
  ),
  treatment_unit = c(
    "recipient probability",
    "100 real-2020 MXN per capita"
  ),
  binary_treatment = c(TRUE, FALSE)
)
for (s in state_sample_defs) {
  sample_rule <- if (length(s$excluded_states)) {
    rule[!state_code %in% s$excluded_states]
  } else {
    data.table::copy(rule)
  }
  for (i in seq_len(nrow(first_stage_meta))) {
    meta <- first_stage_meta[i]
    for (h in fixed_bandwidths) {
      fs <- rdrobust_fixed_tidy(sample_rule, meta$treatment_variable, h)
      fs[, `:=`(
        sample_id = s$sample_id,
        sample_label = s$sample_label,
        excluded_state_codes = if (length(s$excluded_states)) {
          paste(s$excluded_states, collapse = ";")
        } else {
          "none"
        },
        legal_matrix_status = "non_exhaustive_known_state_list",
        exclusion_note = s$exclusion_note,
        treatment_variable = meta$treatment_variable,
        treatment_label = meta$treatment_label,
        treatment_unit = meta$treatment_unit,
        binary_treatment = meta$binary_treatment,
        score_year = 2019L,
        population_reference_year = 2018L,
        population_source_id = unique(rule$population_source_id)
      )]
      first_stage_list[[length(first_stage_list) + 1L]] <- fs
    }
  }
}
state_exclusion_first_stages <- data.table::rbindlist(first_stage_list, fill = TRUE)

qa_add(
  "state_exclusion_first_stage_rows_complete",
  "critical",
  nrow(state_exclusion_first_stages) ==
    length(state_sample_defs) * nrow(first_stage_meta) * length(fixed_bandwidths) &&
    all(ok_rd_status(state_exclusion_first_stages$status)),
  paste0(
    "rows=", nrow(state_exclusion_first_stages),
    "; non-ok=", state_exclusion_first_stages[!ok_rd_status(status), .N]
  )
)
qa_add(
  "binary_first_stage_positive_under_joint_exclusions",
  "high",
  state_exclusion_first_stages[
    treatment_variable == "received_fortaseg",
    all(ok_rd_status(status) & conf_low_robust > 0)
  ],
  paste(
    state_exclusion_first_stages[
      treatment_variable == "received_fortaseg",
      paste0(
        sample_id, "@h", bandwidth, "=",
        round(estimate_bias_corrected, 4), " [",
        round(conf_low_robust, 4), ", ",
        round(conf_high_robust, 4), "]"
      )
    ],
    collapse = "; "
  )
)

# -----------------------------------------------------------------------------
# 4. Conservative equivalence gates. The decision rule is containment of the
# robust 95% CI in [-0.10, 0.10]. Conventional non-rejection of zero is shown
# but never used to pass a gate. TOST p-values are included as a secondary aid.
# -----------------------------------------------------------------------------

build_equivalence_rows <- function(x, gate_target) {
  y <- data.table::copy(x)
  y[, `:=`(
    gate_target = gate_target,
    sesoi_lower = -binary_sesoi,
    sesoi_upper = binary_sesoi,
    confidence_rule = paste0(
      "Robust 95% CI must be contained in [",
      -binary_sesoi, ", ", binary_sesoi, "]"
    ),
    nonzero_null_rejected = is.finite(p_value_robust) & p_value_robust < 0.05,
    nonzero_null_not_rejected = is.finite(p_value_robust) & p_value_robust >= 0.05
  )]
  y[, tost_lower_p := data.table::fcase(
    std_error_robust > 0 & is.finite(std_error_robust),
    1 - stats::pnorm((estimate_bias_corrected + binary_sesoi) / std_error_robust),
    std_error_robust == 0 & estimate_bias_corrected > -binary_sesoi, 0,
    default = 1
  )]
  y[, tost_upper_p := data.table::fcase(
    std_error_robust > 0 & is.finite(std_error_robust),
    stats::pnorm((estimate_bias_corrected - binary_sesoi) / std_error_robust),
    std_error_robust == 0 & estimate_bias_corrected < binary_sesoi, 0,
    default = 1
  )]
  y[, `:=`(
    tost_p_value = pmax(tost_lower_p, tost_upper_p),
    tost_pass_5pct = pmax(tost_lower_p, tost_upper_p) < 0.05,
    ci95_contained_in_sesoi = ok_rd_status(status) &
      is.finite(conf_low_robust) & is.finite(conf_high_robust) &
      conf_low_robust >= -binary_sesoi &
      conf_high_robust <= binary_sesoi
  )]
  y[, equivalence_gate_decision := data.table::fcase(
    !ok_rd_status(status), "not_estimable",
    ci95_contained_in_sesoi, "pass_equivalent_within_sesoi",
    default = "fail_cannot_rule_out_meaningful_jump"
  )]
  y[, decision_uses_p_greater_than_0_05 := FALSE]
  y[]
}

gate_outcome_ids <- outcome_manifest[
  binary_outcome & gate_role == "cotreatment_proxy",
  outcome_id
]
equivalence_outcomes <- state_exclusion_outcomes[
  outcome_id %in% gate_outcome_ids
]
equivalence_missingness <- missingness_estimates[
  outcome_id %in% gate_outcome_ids
]
equivalence_gates <- data.table::rbindlist(list(
  build_equivalence_rows(equivalence_outcomes, "cotreatment_binary_outcome"),
  build_equivalence_rows(equivalence_missingness, "observation_probability")
), fill = TRUE)

qa_add(
  "binary_equivalence_gates_complete",
  "critical",
  length(gate_outcome_ids) > 0L &&
    equivalence_gates[
      gate_target == "cotreatment_binary_outcome",
      uniqueN(paste(outcome_id, sample_id, bandwidth))
    ] == length(gate_outcome_ids) *
      length(state_sample_defs) * length(fixed_bandwidths) &&
    all(equivalence_gates$decision_uses_p_greater_than_0_05 == FALSE),
  paste0(
    "binary proxy outcomes=", length(gate_outcome_ids),
    "; gate rows=", nrow(equivalence_gates),
    "; decisions=",
    paste(
      names(table(equivalence_gates$equivalence_gate_decision)),
      as.integer(table(equivalence_gates$equivalence_gate_decision)),
      sep = ":",
      collapse = ";"
    )
  )
)

successful_outcomes <- state_exclusion_outcomes[ok_rd_status(status)]
qa_add(
  "successful_rd_estimates_finite_and_ordered",
  "critical",
  nrow(successful_outcomes) > 0L &&
    all(finite_num(successful_outcomes$estimate_bias_corrected)) &&
    all(finite_num(successful_outcomes$std_error_robust)) &&
    all(successful_outcomes$std_error_robust >= 0) &&
    all(successful_outcomes$conf_low_robust <=
          successful_outcomes$estimate_bias_corrected) &&
    all(successful_outcomes$estimate_bias_corrected <=
          successful_outcomes$conf_high_robust),
  paste0(
    "successful outcome estimates=", nrow(successful_outcomes),
    "; errors=", state_exclusion_outcomes[status == "error", .N],
    "; insufficient support=",
    state_exclusion_outcomes[status == "insufficient_support", .N]
  )
)
qa_add(
  "common_fixed_bandwidth_contract",
  "critical",
  all(state_exclusion_outcomes[
    ok_rd_status(status),
    abs(bandwidth_left_actual - bandwidth) < 1e-8 &
      abs(bandwidth_right_actual - bandwidth) < 1e-8 &
      abs(bias_bandwidth_left_actual - bias_bandwidth_multiplier * bandwidth) < 1e-8 &
      abs(bias_bandwidth_right_actual - bias_bandwidth_multiplier * bandwidth) < 1e-8
  ]) && all(state_exclusion_first_stages[
    ok_rd_status(status),
    abs(bandwidth_left_actual - bandwidth) < 1e-8 &
      abs(bandwidth_right_actual - bandwidth) < 1e-8
  ]),
  "All successful estimates use common h=20/30k and b=1.5h on both sides."
)
qa_add(
  "missingness_audit_complete",
  "critical",
  nrow(missingness_estimates) ==
    outcome_manifest[, uniqueN(outcome_id)] *
      length(state_sample_defs) * length(fixed_bandwidths),
  paste0(
    "rows=", nrow(missingness_estimates),
    "; expected=",
    outcome_manifest[, uniqueN(outcome_id)] *
      length(state_sample_defs) * length(fixed_bandwidths)
  )
)
qa_add(
  "legal_matrix_limitation_explicit",
  "critical",
  all(sample_contract$legal_matrix_status == "non_exhaustive_known_state_list") &&
    all(state_exclusion_outcomes$legal_matrix_status ==
          "non_exhaustive_known_state_list"),
  paste(
    "Every state-exclusion output is labeled non-exhaustive; known codes are",
    paste(all_currently_known_state_codes, collapse = ", "), "."
  )
)

full_proxy_gates <- equivalence_gates[
  sample_id == "full_primary_2019" &
    gate_target == "cotreatment_binary_outcome"
]
full_missingness_gates <- equivalence_gates[
  sample_id == "full_primary_2019" &
    gate_target == "observation_probability"
]
proxy_gate_pass <- nrow(full_proxy_gates) > 0L &&
  all(full_proxy_gates$equivalence_gate_decision ==
        "pass_equivalent_within_sesoi")
missingness_gate_pass <- nrow(full_missingness_gates) > 0L &&
  all(full_missingness_gates$equivalence_gate_decision ==
        "pass_equivalent_within_sesoi")

audit_status <- data.table::data.table(
  audit_id = "population_100k_cotreatment_proxy_audit",
  status = "not_cleared",
  exact_score_rule_year = 2019L,
  exact_score_population_reference_year = 2018L,
  exact_score_source_id = unique(rule$population_source_id),
  common_bandwidths = paste(fixed_bandwidths, collapse = ";"),
  binary_sesoi = binary_sesoi,
  equivalence_rule = paste0(
    "Conservative robust 95% CI containment within +/-", binary_sesoi
  ),
  full_sample_binary_proxy_gate = if (proxy_gate_pass) "pass" else "fail",
  full_sample_missingness_gate = if (missingness_gate_pass) "pass" else "fail",
  pumot_harmonization_status = if (pumot_harmonized) {
    "harmonized_strict_response_subset"
  } else {
    "not_harmonized"
  },
  actual_mnpjc_implementation_roster_available = FALSE,
  actual_pumot_receipt_roster_available = FALSE,
  state_legal_matrix_status = "non_exhaustive_known_state_list",
  interpretation = paste(
    "The proxy audit cannot clear the FORTASEG-specific exclusion restriction.",
    "Failure of equivalence means the available data cannot rule out substantively meaningful co-treatment jumps;",
    "even a proxy-gate pass would not replace actual MNPJC/PUMOT receipt rosters or an exhaustive state-law matrix."
  ),
  primary_reporting_rule = paste(
    "Keep the reduced form as the effect of crossing the 100,000-person policy threshold.",
    "FORTASEG-normalized Wald estimates remain secondary and non-program-specific."
  ),
  generated_at = as.character(Sys.time())
)

qa_add(
  "audit_does_not_overclear_exclusion",
  "critical",
  audit_status$status == "not_cleared" &&
    !audit_status$actual_mnpjc_implementation_roster_available &&
    !audit_status$actual_pumot_receipt_roster_available &&
    audit_status$state_legal_matrix_status == "non_exhaustive_known_state_list",
  audit_status$interpretation
)

# Compact subset for the direct proxy audit; the full state-exclusion output
# additionally contains main security outcomes, fiscal negative controls, and
# state-governance diagnostics.
cotreatment_proxy_estimates <- state_exclusion_outcomes[
  domain %in% c("mhjc_implementation_proxy", "pumot_plan_footprint")
]

write_tabular(
  outcome_rows,
  "policy_confounders/population_threshold_cotreatment_analysis_rows"
)
write_tabular(
  outcome_manifest,
  "policy_confounders/population_threshold_cotreatment_outcome_manifest"
)
write_tabular(
  pumot_harmonization,
  "policy_confounders/population_threshold_pumot_harmonization"
)
write_tabular(
  sample_contract,
  "policy_confounders/population_threshold_state_exclusion_samples"
)
write_tabular(
  cotreatment_proxy_estimates,
  "models/rd_population_cotreatment_proxy_estimates"
)
write_tabular(
  state_exclusion_first_stages,
  "models/rd_population_state_exclusion_first_stages"
)
write_tabular(
  state_exclusion_outcomes,
  "models/rd_population_state_exclusion_outcomes"
)
write_tabular(
  missingness_estimates,
  "models/rd_population_cotreatment_missingness"
)
write_tabular(
  equivalence_gates,
  "models/rd_population_cotreatment_equivalence_gates"
)
write_tabular(
  audit_status,
  "policy_confounders/population_threshold_cotreatment_audit_status"
)
write_tabular(
  qa,
  "diagnostics/population_threshold_cotreatment_qa"
)
write_build_manifest()

critical_failures <- qa[severity == "critical" & !pass]
if (nrow(critical_failures)) {
  stop(
    nrow(critical_failures),
    " critical co-treatment-audit QA checks failed: ",
    paste(critical_failures$check_id, collapse = ", "),
    call. = FALSE
  )
}

message(
  "Population-threshold co-treatment audit complete. Proxy equivalence gate: ",
  audit_status$full_sample_binary_proxy_gate,
  "; missingness equivalence gate: ",
  audit_status$full_sample_missingness_gate,
  "."
)
message(audit_status$primary_reporting_rule)
