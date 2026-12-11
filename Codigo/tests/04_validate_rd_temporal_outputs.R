source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c(required_packages, "rdrobust"))
setup_processed_dirs()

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

# Source builders and data-quality corrections.
ses_month <- read_pq("sesnsp_crime/sesnsp_selected_outcomes_municipality_month.parquet")
ses_year <- read_pq("sesnsp_crime/sesnsp_selected_outcomes_municipality_year.parquet")
record_check(
  "sesnsp_monthly_key_and_calendar",
  nrow(ses_month) == 312780L &&
    ses_month[, anyDuplicated(paste(cvegeo, year, month))] == 0L &&
    setequal(unique(ses_month$month), 1:12),
  paste0("rows=", nrow(ses_month), "; duplicate keys=", ses_month[, anyDuplicated(paste(cvegeo, year, month))])
)
ses_reconcile <- ses_month[, .(
  homicide_doloso = sum(homicide_doloso),
  narcomenudeo = sum(narcomenudeo),
  total_reported_crimes = sum(total_reported_crimes)
), by = .(cvegeo, year)]
ses_reconcile <- merge(
  ses_reconcile,
  ses_year[, .(
    cvegeo, year,
    homicide_doloso_annual = homicide_doloso,
    narcomenudeo_annual = narcomenudeo,
    total_reported_crimes_annual = total_reported_crimes
  )],
  by = c("cvegeo", "year"),
  all = TRUE,
  sort = FALSE
)
record_check(
  "sesnsp_months_sum_to_annual",
  ses_reconcile[, all(
    homicide_doloso == homicide_doloso_annual &
      narcomenudeo == narcomenudeo_annual &
      total_reported_crimes == total_reported_crimes_annual
  )],
  paste0("mismatches=", ses_reconcile[
    homicide_doloso != homicide_doloso_annual |
      narcomenudeo != narcomenudeo_annual |
      total_reported_crimes != total_reported_crimes_annual,
    .N
  ])
)
record_check(
  "sesnsp_blackout_flag_contract",
  all(ses_month$reporting_blackout == (ses_month$total_reported_crimes == 0)),
  paste0("flagged months=", ses_month[reporting_blackout == TRUE, .N])
)

mort_records <- read_pq("inegi_mortality/homicide_death_records_selected_fields.parquet")
mort_month <- read_pq("inegi_mortality/homicides_by_occurrence_municipality_month.parquet")
codes <- toupper(gsub("[^A-Z0-9]", "", mort_records$causa_def))
valid_homicide_code <- substr(codes, 1, 3) %in% c(
  paste0("X", 85:99), paste0("Y0", 0:9)
) | substr(codes, 1, 4) == "Y871"
record_check(
  "inegi_homicide_icd10_definition_exact",
  all(valid_homicide_code) && !any(substr(codes, 1, 4) %in% c("Y870", "Y872")),
  paste0(
    "records=", nrow(mort_records),
    "; invalid retained=", sum(!valid_homicide_code),
    "; Y870/Y872 retained=", sum(substr(codes, 1, 4) %in% c("Y870", "Y872"))
  )
)
record_check(
  "inegi_monthly_key_and_valid_months",
  mort_month[, anyDuplicated(paste(cvegeo, year, month))] == 0L &&
    all(mort_month$month %in% 1:12) && all(mort_month$homicide_deaths > 0),
  paste0("rows=", nrow(mort_month), "; duplicate keys=", mort_month[, anyDuplicated(paste(cvegeo, year, month))])
)

# Analysis input and frozen-gate integrity.
monthly <- read_pq("rd_temporal_2019_monthly_panel.parquet", model_input = TRUE)
record_check(
  "temporal_monthly_panel_contract",
  nrow(monthly) == 2457L * 5L * 12L &&
    monthly[, anyDuplicated(paste(cvegeo, year, month))] == 0L &&
    identical(sort(unique(monthly$year)), 2015:2019),
  paste0("rows=", nrow(monthly), "; years=", paste(sort(unique(monthly$year)), collapse = ","))
)
record_check(
  "blackout_months_are_missing_not_zero_in_model_input",
  monthly[sesnsp_valid_month == FALSE, all(is.na(sesnsp_homicide))] &&
    monthly[sesnsp_valid_month == TRUE, all(is.finite(sesnsp_homicide))],
  paste0(
    "invalid months=", monthly[sesnsp_valid_month == FALSE, .N],
    "; local 2017-2019 blackouts=",
    monthly[year %in% 2017:2019 & abs(running_population) <= 30000 & reporting_blackout == TRUE, .N]
  )
)
validity <- read_pq("diagnostics/rd_temporal_2019_inegi_month_validity.parquet")
record_check(
  "local_inegi_month_validity_gate",
  nrow(validity) == 3L && setequal(validity$year, 2017:2019) &&
    all(validity$valid_occurrence_month_share >= 0.99),
  paste(validity[, paste0(year, "=", round(valid_occurrence_month_share, 5))], collapse = "; ")
)

# Primary temporal contrast: deliberately negative result.
confirm <- read_pq("models/rd_temporal_2019_confirmatory.parquet")
record_check(
  "confirmatory_q2_family_exact",
  nrow(confirm) == 2L &&
    setequal(confirm$outcome_id, c("inegi_homicide_occurrence", "sesnsp_intentional_homicide")) &&
    all(confirm$contrast_id == "q2_minus_q1_net_2018") &&
    all(confirm$spec_id == "fixed_h30000"),
  paste(confirm[, paste0(outcome_id, ": ", contrast_id, "/", spec_id)], collapse = "; ")
)
expected_confirm <- c(
  inegi_homicide_occurrence = -2.64669996,
  sesnsp_intentional_homicide = 0.08106931
)
confirm[, expected := expected_confirm[outcome_id]]
record_check(
  "confirmatory_q2_estimates_reproducible",
  all(abs(confirm$estimate_bias_corrected - confirm$expected) < 1e-6) &&
    all(confirm$p_value_holm_confirmatory == 1) &&
    all(confirm$effective_left >= 20L) && all(confirm$effective_right >= 20L),
  paste(confirm[, paste0(
    outcome_id, "=", round(estimate_bias_corrected, 6),
    "; Holm=", p_value_holm_confirmatory,
    "; support=", effective_left, "/", effective_right
  )], collapse = "; ")
)
pretransfer <- read_pq("models/rd_temporal_2019_pretransfer_negative_control.parquet")
placebo <- read_pq("models/rd_temporal_2019_placebo.parquet")
record_check(
  "pretransfer_and_pre2019_falsifications_pass",
  nrow(pretransfer) == 2L && nrow(placebo) == 2L &&
    all(pretransfer$p_value_holm_falsification >= 0.05) &&
    all(placebo$p_value_holm_falsification >= 0.05),
  paste0(
    "pretransfer min Holm=", min(pretransfer$p_value_holm_falsification),
    "; placebo min Holm=", min(placebo$p_value_holm_falsification)
  )
)
status <- read_pq("models/rd_temporal_2019_status.parquet")
record_check(
  "primary_temporal_status_is_negative_and_cautious",
  nrow(status) == 1L && status$status == "no_confirmatory_q2_signal" &&
    status$fortaseg_specific_identification == "not_cleared" &&
    !status$common_transfer_onset_available,
  paste0("status=", status$status, "; causal scope=", status$fortaseg_specific_identification)
)
quality <- read_pq("diagnostics/rd_temporal_2019_quality_checks.parquet")
record_check(
  "temporal_quality_gates_complete",
  nrow(quality) == 14L && quality[severity == "critical", all(passed)] &&
    quality[check_id == "confirmatory_holm_signal", passed] == FALSE &&
    quality[check_id == "common_municipal_transfer_onset_available", passed] == FALSE,
  paste0(
    "checks=", nrow(quality),
    "; critical failures=", quality[severity == "critical" & passed == FALSE, .N]
  )
)

# Q4 remains a stable but explicitly post-hoc pattern.
q4 <- read_pq("models/rd_temporal_q4_main_exploratory.parquet")
expected_q4 <- c(
  inegi_homicide_occurrence = -7.2494498,
  sesnsp_intentional_homicide = -6.8816233
)
q4[, expected := expected_q4[outcome_id]]
record_check(
  "q4_exploratory_estimates_and_multiplicity",
  nrow(q4) == 2L && all(abs(q4$estimate_bias_corrected - q4$expected) < 1e-6) &&
    all(q4$p_value_holm_full_quarter_scan >= 0.05) &&
    any(q4$p_value_holm_q4_pair_posthoc < 0.05),
  paste(q4[, paste0(
    outcome_id, "=", round(estimate_bias_corrected, 4),
    "; full Holm=", round(p_value_holm_full_quarter_scan, 4),
    "; posthoc pair Holm=", round(p_value_holm_q4_pair_posthoc, 4)
  )], collapse = "; ")
)
historical <- read_pq("models/rd_temporal_q4_historical_placebos.parquet")
record_check(
  "q4_historical_placebos_do_not_reject",
  nrow(historical) == 16L &&
    historical[current_year <= 2018L & spec_id == "fixed_h30000",
               all(p_value_holm_preperiod_family >= 0.05)],
  paste0(
    "preperiod main fits=",
    historical[current_year <= 2018L & spec_id == "fixed_h30000", .N],
    "; min Holm=",
    round(historical[current_year <= 2018L & spec_id == "fixed_h30000",
                     min(p_value_holm_preperiod_family)], 4)
  )
)
loo <- read_pq("models/rd_temporal_q4_leave_one_state_out.parquet")
loo_summary <- read_pq("models/rd_temporal_q4_leave_one_state_out_summary.parquet")
record_check(
  "q4_leave_one_state_out_sign_stability",
  nrow(loo) == 58L && all(loo$status == "ok") &&
    all(loo$estimate_bias_corrected < 0) &&
    nrow(loo_summary) == 2L && all(loo_summary$negative_share == 1),
  paste(loo_summary[, paste0(
    outcome_id, ": range=[", round(estimate_min, 3), ", ", round(estimate_max, 3), "]"
  )], collapse = "; ")
)
wild <- read_pq("models/rd_temporal_q4_wild_cluster.parquet")
record_check(
  "q4_state_wild_bootstrap_reproducible",
  nrow(wild) == 2L && all(wild$status == "ok") &&
    all(wild$estimate_local_linear < 0) && all(wild$wild_bootstrap_p_value < 0.05) &&
    all(wild$wild_bootstrap_ci_high < 0) &&
    all(wild$B == 9999L) && all(wild$clusters == 29L),
  paste(wild[, paste0(
    outcome_id, ": est=", round(estimate_local_linear, 3),
    "; pWild=", round(wild_bootstrap_p_value, 4),
    "; CI=[", round(wild_bootstrap_ci_low, 3), ", ", round(wild_bootstrap_ci_high, 3), "]"
  )], collapse = "; ")
)
delayed <- read_pq("models/rd_temporal_q4_delayed_status.parquet")
record_check(
  "q4_status_preserves_posthoc_scope",
  nrow(delayed) == 1L && delayed$status == "exploratory_delayed_pattern_not_confirmatory" &&
    !delayed$q4_full_quarter_scan_holm_pass &&
    delayed$leave_one_state_out_negative_share_gate &&
    delayed$official_iph_movil_pilot_overlap_h30 == 0L &&
    grepl("Post-hoc", delayed$causal_scope, fixed = TRUE),
  paste0("status=", delayed$status, "; decision=", delayed$decision)
)

# Institutional timing and named pilot overlap.
timing <- read_pq("metadata/rd_temporal_2019_timing_audit.parquet")
pilot <- read_pq("policy_confounders/iph_movil_pilot_2019_roster.parquet")
record_check(
  "official_timing_audit_contract",
  nrow(timing) == 8L &&
    any(grepl("April-June", timing$date_or_window, fixed = TRUE)) &&
    any(grepl("July-September", timing$date_or_window, fixed = TRUE)) &&
    all(grepl("^https://", timing$source_url)),
  paste(timing[, paste0(date_or_window, ": ", event)], collapse = "; ")
)
record_check(
  "official_iph_pilot_has_no_local_h30_overlap",
  nrow(pilot) == 15L && pilot[within_h30 == TRUE, .N] == 0L &&
    all(is.finite(pilot$running_population)),
  paste0("roster=", nrow(pilot), "; h30 overlap=", pilot[within_h30 == TRUE, .N])
)

# Figure delivery contract.
figures <- read_pq("models/rd_temporal_figure_manifest.parquet")
figure_files_exist <- function(recorded, extension) {
  # The original build recorded its absolute directory. Verify the same
  # repository-relative file inside this checkout, even on the original host.
  relative <- file.path("LaTeX", "figures", "rd_temporal", paste0(figures$figure, ".", extension))
  all(!is.na(recorded) & (recorded == relative | endsWith(recorded, paste0("/", relative))) &
        file.exists(file.path(root, relative)))
}
record_check(
  "temporal_figure_manifest_complete",
  nrow(figures) == 4L && figure_files_exist(figures$png_path, "png") &&
    figure_files_exist(figures$pdf_path, "pdf"),
  paste(figures$figure, collapse = "; ")
)

write_tabular(checks, "diagnostics/rd_temporal_validation_checks")
if (checks[passed == FALSE, .N] > 0L) {
  print(checks[passed == FALSE])
  stop("Temporal RD validation failed.", call. = FALSE)
}
message("Temporal RD validation complete: ", nrow(checks), "/", nrow(checks), " checks passed.")
