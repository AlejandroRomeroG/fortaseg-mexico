source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c(required_packages, "rdrobust"))

read_pq <- function(relative_path, model_input = FALSE) {
  path <- if (model_input) {
    file.path(model_inputs_dir, relative_path)
  } else {
    file.path(processed_dir, relative_path)
  }
  if (!file.exists(path)) stop("Missing validation input: ", path, call. = FALSE)
  data.table::as.data.table(arrow::read_parquet(path))
}

checks <- data.table::data.table(
  check = character(),
  passed = logical(),
  detail = character()
)
record_check <- function(check, condition, detail) {
  checks <<- data.table::rbindlist(list(
    checks,
    data.table::data.table(
      check = check,
      passed = isTRUE(condition),
      detail = as.character(detail)
    )
  ))
}

# Complete 2016 treatment repair.
components <- read_pq("fortaseg/fortaseg_2016_allocation_components.parquet")
principal <- components[allocation_component == "principal_300"]
complement <- components[allocation_component == "complement_pending_subsemun_2015"]
record_check(
  "fortaseg_2016_complete_components",
  nrow(principal) == 300L && nrow(complement) == 84L &&
    components[, uniqueN(cvegeo)] == 308L &&
    length(intersect(principal$cvegeo, complement$cvegeo)) == 76L &&
    length(setdiff(complement$cvegeo, principal$cvegeo)) == 8L &&
    abs(sum(principal$amount_nominal) - 5465797849) < 0.5 &&
    abs(sum(complement$amount_nominal) - 408600000) < 0.5,
  paste0(
    "principal=", nrow(principal), "; complement=", nrow(complement),
    "; unique=", components[, uniqueN(cvegeo)],
    "; overlap=", length(intersect(principal$cvegeo, complement$cvegeo)),
    "; new=", length(setdiff(complement$cvegeo, principal$cvegeo))
  )
)

# Population-rule contract and outcome-blind gate.
rule <- read_pq("fortaseg_population_rd_rule_year_panel.parquet", model_input = TRUE)
contract <- read_pq("models/rd_population_rule_contract.parquet")
gate_checks <- read_pq("models/rd_population_gate_checks.parquet")
gate <- read_pq("models/rd_population_gate_status.parquet")
record_check(
  "rd_rule_panel_unique_and_historical_universe",
  rule[, anyDuplicated(paste(rule_year, cvegeo))] == 0L &&
    all(rule[, .N, by = rule_year]$N == 2457L),
  paste0("rows=", nrow(rule), "; duplicate_keys=", rule[, anyDuplicated(paste(rule_year, cvegeo))])
)
record_check(
  "rd_rule_contract_exact",
  contract[rule_year == 2019L,
           beneficiaries == 252L & above_100k == 234L &
             selected_above_100k == 234L & selected_below_100k == 18L &
             selected_below_50k == 0L] &&
    contract[rule_year == 2020L,
             beneficiaries == 286L & above_100k == 238L &
               selected_above_100k == 238L & selected_below_100k == 48L &
               selected_below_50k == 0L],
  paste0(
    "2019 beneficiaries/above/special=",
    paste(contract[rule_year == 2019L, .(beneficiaries, above_100k, selected_below_100k)], collapse = "/"),
    "; 2020=",
    paste(contract[rule_year == 2020L, .(beneficiaries, above_100k, selected_below_100k)], collapse = "/")
  )
)
record_check(
  "outcome_blind_gate_passes_with_visible_warnings",
  gate$status == "pass" &&
    gate_checks[check_id == "primary_density_diagnostic", status] == "warn" &&
    gate_checks[check_id == "secondary_2020_baseline_continuity", status] == "warn" &&
    gate_checks[severity == "critical" & status == "fail", .N] == 0L,
  paste(gate_checks[, paste(check_id, status, sep = "=")], collapse = "; ")
)

# First stages, including the continuous real-per-capita dose.
first_stages <- read_pq("models/rd_threshold_treatment_first_stages.parquet")
primary_fs <- first_stages[
  rule_year == 2019L & spec_id == "mserd" & status == "ok"
]
record_check(
  "binary_and_continuous_first_stages_are_strong",
  nrow(primary_fs) == 2L &&
    all(primary_fs$estimate_bias_corrected > 0.5) &&
    all(primary_fs$conf_low_robust > 0) &&
    all(primary_fs$effective_left >= 20L) &&
    all(primary_fs$effective_right >= 20L),
  paste(
    primary_fs[, paste0(
      treatment_variable, ": ", round(estimate_bias_corrected, 4),
      " [", round(conf_low_robust, 4), ", ", round(conf_high_robust, 4), "]"
    )],
    collapse = "; "
  )
)

# CNGMD builder integrity and coverage gates.
cngmd <- read_pq("cngmd/cngmd_security_mechanisms_2019_2022.parquet")
cngmd_qa <- read_pq("cngmd/cngmd_security_mechanisms_qa.parquet")
pair_coverage <- read_pq("cngmd/cngmd_security_mechanisms_pair_coverage.parquet")
record_check(
  "cngmd_panel_unique_and_high_level_qa",
  nrow(cngmd) == 9900L &&
    cngmd[, anyDuplicated(paste(cvegeo, year))] == 0L &&
    identical(sort(unique(cngmd$year)), 2019:2022) &&
    cngmd_qa[severity %in% c("critical", "high") & !pass, .N] == 0L,
  paste0(
    "rows=", nrow(cngmd),
    "; critical/high failures=",
    cngmd_qa[severity %in% c("critical", "high") & !pass, .N]
  )
)
required_pairs <- c(
  cngmd_security_personnel_total = 104L,
  cngmd_control_confidence_total = 104L,
  cngmd_cup_current = 103L,
  cngmd_training_personnel_trained = 97L,
  cngmd_vehicles_total = 101L,
  cngmd_computers_total = 103L
)
pair_check <- pair_coverage[
  bandwidth == 20000L & side == "all" & variable %in% names(required_pairs)
]
pair_check[, required := required_pairs[variable]]
record_check(
  "cngmd_primary_mechanisms_have_local_pair_coverage",
  nrow(pair_check) == length(required_pairs) &&
    all(pair_check$rows == 105L) &&
    all(pair_check$paired_nonmissing == pair_check$required),
  paste(
    pair_check[, paste0(variable, "=", paired_nonmissing, "/", rows)],
    collapse = "; "
  )
)

# Common-threshold policies and cautious reporting hierarchy.
pronapred <- read_pq("models/rd_population_pronapred_2018_discontinuity.parquet")
pronapred_main <- pronapred[spec_id == "mserd"]
exclusion <- read_pq("policy_confounders/population_100k_exclusion_audit_status.parquet")
record_check(
  "pronapred_actual_receipt_does_not_jump_at_fortaseg_score",
  nrow(pronapred_main) == 1L &&
    pronapred_main$conf_low_robust <= 0 && pronapred_main$conf_high_robust >= 0,
  paste0(
    "RBC=", round(pronapred_main$estimate_bias_corrected, 4),
    "; CI=[", round(pronapred_main$conf_low_robust, 4), ", ",
    round(pronapred_main$conf_high_robust, 4), "]"
  )
)
record_check(
  "same_threshold_exclusion_status_is_explicit",
  exclusion$status %in% c("cleared", "not_cleared") &&
    nzchar(exclusion$primary_reporting_rule),
  paste0("status=", exclusion$status, "; ", exclusion$primary_reporting_rule)
)

# Direct proxy/equivalence and state-exclusion audit. Failure to reject a zero
# jump is never treated as evidence that a co-treatment is absent.
cotreatment_status <- read_pq(
  "policy_confounders/population_threshold_cotreatment_audit_status.parquet"
)
cotreatment_qa <- read_pq(
  "diagnostics/population_threshold_cotreatment_qa.parquet"
)
cotreatment_gates <- read_pq(
  "models/rd_population_cotreatment_equivalence_gates.parquet"
)
state_exclusion_fs <- read_pq(
  "models/rd_population_state_exclusion_first_stages.parquet"
)
record_check(
  "cotreatment_proxy_audit_qa_is_complete",
  nrow(cotreatment_qa) == 29L &&
    cotreatment_qa[severity %in% c("critical", "high"), all(pass)],
  paste0(
    "checks=", nrow(cotreatment_qa),
    "; critical/high failures=",
    cotreatment_qa[severity %in% c("critical", "high") & !pass, .N]
  )
)
record_check(
  "cotreatment_equivalence_gate_is_conservative_and_complete",
  nrow(cotreatment_gates) == 120L &&
    all(cotreatment_gates$sesoi_lower == -0.10) &&
    all(cotreatment_gates$sesoi_upper == 0.10) &&
    all(cotreatment_gates$decision_uses_p_greater_than_0_05 == FALSE) &&
    all(cotreatment_gates$equivalence_gate_decision ==
          "fail_cannot_rule_out_meaningful_jump"),
  paste0(
    "rows=", nrow(cotreatment_gates),
    "; equivalence passes=",
    cotreatment_gates[equivalence_gate_decision ==
                        "pass_equivalent_within_sesoi", .N]
  )
)
record_check(
  "fortaseg_first_stage_survives_known_state_exclusions",
  nrow(state_exclusion_fs) == 12L &&
    state_exclusion_fs[, uniqueN(sample_id)] == 3L &&
    setequal(unique(state_exclusion_fs$bandwidth), c(20000, 30000)) &&
    all(state_exclusion_fs$status == "ok") &&
    all(state_exclusion_fs$estimate_bias_corrected > 0.5) &&
    all(state_exclusion_fs$conf_low_robust > 0) &&
    all(state_exclusion_fs$legal_matrix_status ==
          "non_exhaustive_known_state_list"),
  paste0(
    "rows=", nrow(state_exclusion_fs),
    "; binary RBC range=[",
    round(state_exclusion_fs[treatment_variable == "received_fortaseg",
                             min(estimate_bias_corrected)], 3),
    ", ",
    round(state_exclusion_fs[treatment_variable == "received_fortaseg",
                             max(estimate_bias_corrected)], 3),
    "]"
  )
)
record_check(
  "cotreatment_audit_does_not_overclear_program_specific_exclusion",
  nrow(cotreatment_status) == 1L &&
    cotreatment_status$status == "not_cleared" &&
    cotreatment_status$full_sample_binary_proxy_gate == "fail" &&
    cotreatment_status$full_sample_missingness_gate == "fail" &&
    !cotreatment_status$actual_mnpjc_implementation_roster_available &&
    !cotreatment_status$actual_pumot_receipt_roster_available &&
    cotreatment_status$state_legal_matrix_status ==
      "non_exhaustive_known_state_list",
  paste0(
    "status=", cotreatment_status$status,
    "; proxy_gate=", cotreatment_status$full_sample_binary_proxy_gate,
    "; missingness_gate=", cotreatment_status$full_sample_missingness_gate
  )
)

# Estimation contracts, multiplicity, timing, and causal labels.
mechanisms <- read_pq("models/rd_cngmd_mechanism_estimates.parquet")
security <- read_pq("models/rd_security_event_estimates.parquet")
dynamic_first_stages <- read_pq("models/rd_threshold_dynamic_first_stages.parquet")
mechanism_confirmatory <- read_pq("models/rd_cngmd_mechanism_confirmatory.parquet")
mechanism_cluster <- read_pq("models/rd_cngmd_mechanism_cluster_state.parquet")
mechanism_donuts <- read_pq("models/rd_cngmd_mechanism_donut_sensitivity.parquet")
security_confirmatory <- read_pq("models/rd_security_confirmatory.parquet")
security_cluster <- read_pq("models/rd_security_confirmatory_cluster_state.parquet")
security_donuts <- read_pq("models/rd_security_donut_sensitivity.parquet")
security_missingness <- read_pq("models/rd_security_event_missingness.parquet")
design_status <- read_pq("models/rd_outcome_design_status.parquet")
finite_ok <- function(x) {
  x <- x[status == "ok"]
  all(is.finite(x$estimate_bias_corrected)) &&
    all(is.finite(x$std_error_robust) & x$std_error_robust >= 0) &&
    all(x$conf_low_robust <= x$estimate_bias_corrected) &&
    all(x$estimate_bias_corrected <= x$conf_high_robust)
}
record_check(
  "all_successful_rd_estimates_are_finite_with_ordered_intervals",
  finite_ok(mechanisms) && finite_ok(security),
  paste0(
    "mechanism_ok=", mechanisms[status == "ok", .N],
    "; security_ok=", security[status == "ok", .N]
  )
)
expected_outcome_estimands <- c(
  "reduced_form_threshold",
  "wald_normalized_rule_year_receipt",
  "wald_normalized_rule_year_dose_100mxn_pc"
)
record_check(
  "outcome_estimand_ids_use_refactored_contract",
  setequal(unique(mechanisms$estimand_id), expected_outcome_estimands) &&
    setequal(unique(security$estimand_id), expected_outcome_estimands) &&
    !any(grepl("^fuzzy_", c(mechanisms$estimand_id, security$estimand_id))),
  paste0(
    "mechanisms=", paste(sort(unique(mechanisms$estimand_id)), collapse = ","),
    "; security=", paste(sort(unique(security$estimand_id)), collapse = ",")
  )
)
record_check(
  "secondary_2020_mechanisms_use_changes_only",
  mechanisms[rule_year == 2020L, all(contrast_type == "change")],
  paste0(
    "2020 rows=", mechanisms[rule_year == 2020L, .N],
    "; contrast_types=", paste(unique(mechanisms[rule_year == 2020L, contrast_type]), collapse = ",")
  )
)

# The running score predicts a multi-year treatment trajectory. This contract is
# deliberately descriptive: it rules out interpreting the rule-year Wald ratio
# as an isolated one-year LATE or a marginal dose-response derivative.
dynamic_annual <- dynamic_first_stages[
  estimand_id == "dynamic_first_stage" & !is.na(treatment_year)
]
dynamic_trajectory <- dynamic_first_stages[
  estimand_id == "trajectory_first_stage" & is.na(treatment_year)
]
record_check(
  "dynamic_first_stage_grid_is_complete",
  nrow(dynamic_first_stages) == 48L &&
    dynamic_first_stages[, anyDuplicated(paste(
      rule_year, estimand_id, treatment_year, treatment_variable, spec_id
    ))] == 0L &&
    identical(sort(unique(dynamic_annual$treatment_year)), 2016:2020) &&
    setequal(unique(dynamic_annual$treatment_variable), c(
      "received_fortaseg", "dose_real_2020_per_100_mxn_pc"
    )) &&
    setequal(unique(dynamic_trajectory$treatment_variable), c(
      "years_received_2019_2020",
      "dose_2019_2020_real_2020_per_100_mxn_pc"
    )) &&
    all(dynamic_first_stages$status == "ok"),
  paste0(
    "rows=", nrow(dynamic_first_stages),
    "; annual=", nrow(dynamic_annual),
    "; trajectory=", nrow(dynamic_trajectory)
  )
)
dynamic_fixed <- dynamic_first_stages[spec_id == "fixed_h30000"]
record_check(
  "dynamic_first_stages_use_common_h30_sensitivity",
  nrow(dynamic_fixed) == 24L &&
    all(dynamic_fixed$bandwidth_left == 30000) &&
    all(dynamic_fixed$bandwidth_right == 30000) &&
    all(dynamic_fixed$effective_left >= 20L) &&
    all(dynamic_fixed$effective_right >= 20L),
  paste0(
    "rows=", nrow(dynamic_fixed),
    "; h_left=", paste(unique(dynamic_fixed$bandwidth_left), collapse = ","),
    "; h_right=", paste(unique(dynamic_fixed$bandwidth_right), collapse = ",")
  )
)

reference_rows <- security[outcome_year == 2018L]
record_check(
  "security_event_reference_is_exact_zero",
  nrow(reference_rows) == 24L &&
    all(reference_rows$status == "reference") &&
    all(reference_rows$estimate_bias_corrected == 0) &&
    all(reference_rows$conf_low_robust == 0) &&
    all(reference_rows$conf_high_robust == 0),
  paste0("reference_rows=", nrow(reference_rows))
)

mechanism_primary <- mechanisms[status == "ok" & spec_id == "mserd"]
mechanism_primary[, p_expected := stats::p.adjust(p_value_robust, method = "holm"),
                  by = .(rule_year, estimand_id)]
security_primary <- security[status == "ok" & spec_id == "mserd"]
security_primary[, p_expected := stats::p.adjust(p_value_robust, method = "holm"),
                 by = .(rule_year, estimand_id)]
max_holm_diff <- max(c(
  abs(mechanism_primary$p_value_holm_global_scan - mechanism_primary$p_expected),
  abs(security_primary$p_value_holm_global_scan - security_primary$p_expected)
), na.rm = TRUE)
record_check(
  "global_scan_holm_adjustment_recomputes_exactly",
  is.finite(max_holm_diff) && max_holm_diff < 1e-12,
  paste0("max_abs_difference=", format(max_holm_diff, scientific = TRUE))
)

# Confirmatory mechanisms use one outcome horizon and one common bandwidth.
confirmatory_mechanism_ids <- c(
  "security_budget", "security_personnel", "vehicles", "computers",
  "control_confidence_approved", "cup_current", "training_personnel"
)
mechanism_confirmatory[, p_expected := stats::p.adjust(
  p_value_robust, method = "holm"
)]
mechanism_confirmatory_holm_diff <- max(abs(
  mechanism_confirmatory$p_value_holm_confirmatory -
    mechanism_confirmatory$p_expected
), na.rm = TRUE)
record_check(
  "confirmatory_mechanism_family_is_exact_common_h30",
  nrow(mechanism_confirmatory) == length(confirmatory_mechanism_ids) &&
    setequal(mechanism_confirmatory$outcome_id, confirmatory_mechanism_ids) &&
    all(mechanism_confirmatory$rule_year == 2019L) &&
    all(mechanism_confirmatory$estimand_id == "reduced_form_threshold") &&
    all(mechanism_confirmatory$spec_id == "fixed_h30000") &&
    all(mechanism_confirmatory$contrast_id == "level_2020") &&
    all(mechanism_confirmatory$bandwidth_left == 30000) &&
    all(mechanism_confirmatory$bandwidth_right == 30000) &&
    is.finite(mechanism_confirmatory_holm_diff) &&
    mechanism_confirmatory_holm_diff < 1e-12,
  paste0(
    "rows=", nrow(mechanism_confirmatory),
    "; max_holm_diff=", format(mechanism_confirmatory_holm_diff, scientific = TRUE)
  )
)

security_confirmatory_primary <- security_confirmatory[
  priority == "primary" & status == "ok"
]
security_confirmatory_primary[, p_expected := stats::p.adjust(
  p_value_robust, method = "holm"
)]
security_confirmatory_holm_diff <- max(abs(
  security_confirmatory_primary$p_value_holm_confirmatory -
    security_confirmatory_primary$p_expected
), na.rm = TRUE)
record_check(
  "confirmatory_security_families_are_exact_common_h30",
  nrow(security_confirmatory) == 8L &&
    nrow(security_confirmatory_primary) == 6L &&
    setequal(unique(security_confirmatory$contrast_id), c(
      "active_2019_2020", "post_2021_2024"
    )) &&
    all(security_confirmatory$rule_year == 2019L) &&
    all(security_confirmatory$estimand_id == "reduced_form_threshold") &&
    all(security_confirmatory$spec_id == "fixed_h30000") &&
    all(security_confirmatory$bandwidth_left == 30000) &&
    all(security_confirmatory$bandwidth_right == 30000) &&
    all(security_confirmatory_primary$confirmatory_family ==
          "security_primary_two_horizons_common_h30") &&
    is.finite(security_confirmatory_holm_diff) &&
    security_confirmatory_holm_diff < 1e-12,
  paste0(
    "rows=", nrow(security_confirmatory),
    "; primary=", nrow(security_confirmatory_primary),
    "; max_holm_diff=", format(security_confirmatory_holm_diff, scientific = TRUE)
  )
)

# State-clustered inference and donut exclusions are mandatory sensitivities for
# every confirmatory family. Fixed h keeps the local target population stable.
sensitivity_ok <- function(x, expected_rows, expected_specs = NULL) {
  ok <- nrow(x) == expected_rows && all(x$status == "ok") &&
    all(x$bandwidth_left == 30000) && all(x$bandwidth_right == 30000) &&
    all(is.finite(x$estimate_bias_corrected)) &&
    all(is.finite(x$std_error_robust) & x$std_error_robust >= 0)
  if (!is.null(expected_specs)) ok <- ok && setequal(unique(x$spec_id), expected_specs)
  ok
}
record_check(
  "confirmatory_state_cluster_sensitivities_are_complete",
  sensitivity_ok(mechanism_cluster, 7L, "fixed_h30000_cluster_state") &&
    sensitivity_ok(security_cluster, 8L, "fixed_h30000_cluster_state") &&
    all(mechanism_cluster$clusters >= 20L) &&
    all(security_cluster$clusters >= 20L),
  paste0(
    "mechanisms=", nrow(mechanism_cluster),
    "; security=", nrow(security_cluster),
    "; cluster_ranges=",
    paste(range(c(mechanism_cluster$clusters, security_cluster$clusters)), collapse = "-")
  )
)
expected_donut_specs <- paste0("fixed_h30000_donut", c(500, 1000, 2500, 5000))
record_check(
  "confirmatory_donut_sensitivities_are_complete",
  sensitivity_ok(mechanism_donuts, 28L, expected_donut_specs) &&
    sensitivity_ok(security_donuts, 24L, expected_donut_specs) &&
    setequal(unique(mechanism_donuts$donut), c(500, 1000, 2500, 5000)) &&
    setequal(unique(security_donuts$donut), c(500, 1000, 2500, 5000)),
  paste0(
    "mechanisms=", nrow(mechanism_donuts),
    "; security=", nrow(security_donuts),
    "; radii=", paste(sort(unique(mechanism_donuts$donut)), collapse = ",")
  )
)

period_contract <- security[
  rule_year == 2019L & estimand_id == "reduced_form_threshold" & spec_id == "mserd",
  unique(.SD),
  .SDcols = c("outcome_year", "period")
]
record_check(
  "security_event_period_labels_distinguish_prior_exposure",
  period_contract[outcome_year == 2015L, all(period == "pre_fortaseg_program")] &&
    period_contract[outcome_year %in% 2016:2017, all(period == "prior_fortaseg_exposure")] &&
    period_contract[outcome_year == 2018L, all(period == "reference_2018")] &&
    period_contract[outcome_year == 2019L, all(period == "active_assignment_year")] &&
    period_contract[outcome_year == 2020L, all(period == "active_program_followup")] &&
    period_contract[outcome_year >= 2021L, all(period == "post_abolition")],
  paste(period_contract[, paste(outcome_year, period, sep = "=")], collapse = "; ")
)
record_check(
  "security_missingness_is_complete_in_confirmatory_periods",
  security_missingness[outcome_year >= 2018L,
                       all(status == "constant_outcome" & overall_observed_share == 1)] &&
    security_missingness[status == "error",
                         all(outcome_year %in% 2015:2016) &&
                           all(period %in% c(
                             "pre_fortaseg_program", "prior_fortaseg_exposure"
                           ))] &&
    security_missingness[
      period %in% c("active_assignment_year", "active_program_followup", "post_abolition"),
      all(status != "error")
    ],
  paste(security_missingness[, .N, by = status][, paste(status, N, sep = "=")], collapse = "; ")
)

if (exclusion$status == "not_cleared") {
  wald_labels_secondary <- mechanisms[
    grepl("^wald_normalized_rule_year_", estimand_id),
    all(grepl("Secondary descriptive Wald normalization", causal_reporting_label)) &&
      all(grepl("not a marginal dose effect or annual receipt LATE", causal_reporting_label))
  ] && security[
    grepl("^wald_normalized_rule_year_", estimand_id),
    all(grepl("Secondary descriptive Wald normalization", causal_reporting_label)) &&
      all(grepl("not a marginal dose effect or annual receipt LATE", causal_reporting_label))
  ]
} else {
  wald_labels_secondary <- TRUE
}
record_check(
  "wald_normalizations_are_not_mislabeled_when_exclusion_is_unresolved",
  wald_labels_secondary &&
    mechanisms[estimand_id == "reduced_form_threshold",
               all(grepl("Primary reduced form", causal_reporting_label))],
  paste0("exclusion_status=", exclusion$status)
)
record_check(
  "outcome_design_status_preserves_exclusion_and_missingness_warnings",
  design_status[check_id == "same_threshold_policy_exclusion", status] == exclusion$status &&
    design_status[check_id == "primary_mechanism_observation_probability", status] %in% c("pass", "warn") &&
    design_status[check_id == "dynamic_treatment_trajectory", status] == "warn" &&
    design_status[check_id %in% c(
      "outcome_blind_rd_gate", "cngmd_reproducible_builder_qa", "causal_reporting_hierarchy"
    ), all(status == "pass")],
  paste(design_status[, paste(check_id, status, sep = "=")], collapse = "; ")
)

for (i in seq_len(nrow(checks))) {
  cat(sprintf(
    "[%s] %s -- %s\n",
    if (checks$passed[i]) "PASS" else "FAIL",
    checks$check[i],
    checks$detail[i]
  ))
}
failures <- checks[passed == FALSE]
if (nrow(failures)) {
  stop(
    nrow(failures), " of ", nrow(checks), " RD validation checks failed: ",
    paste(failures$check, collapse = ", "),
    call. = FALSE
  )
}
cat("All ", nrow(checks), " RD validation checks passed.\n", sep = "")
