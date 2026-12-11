source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
load_required_packages(c(required_packages, "data.table"))
setup_processed_dirs()

# Treatment selection is based on timing, coverage, and construct validity
# before any outcome model is estimated.

finite_num <- function(x) is.finite(as.numeric(x))
safe_log1p <- function(x) {
  x <- as.numeric(x)
  data.table::fifelse(finite_num(x) & x >= 0, log1p(x), NA_real_)
}

panel <- read_model_input("fiscal_adjustment_panel.parquet")
data.table::setDT(panel)
data.table::setorder(panel, cvegeo, year)

required <- c(
  "cvegeo", "cve_ent", "state_name", "municipality_name", "year",
  "population", "marginalization_index_normalized",
  "fortaseg_amount_nominal_real_2020",
  "fortaseg_plus_required_match_nominal_real_2020",
  "total_revenue_real_2020",
  "security_public_broad_expenditure_real_2020_pc",
  "sesnsp_narcomenudeo_rate_100k",
  "homicide_occurrence_deaths_rate_100k"
)
missing_required <- setdiff(required, names(panel))
if (length(missing_required)) {
  stop("Missing treatment-design columns: ", paste(missing_required, collapse = ", "), call. = FALSE)
}
if (panel[, anyDuplicated(paste(cvegeo, year))] > 0L) {
  stop("The fiscal panel is not unique at municipality-year grain.", call. = FALSE)
}

baseline <- panel[year == 2015L, .(
  cvegeo,
  population_2015 = as.numeric(population),
  marginalization_2015 = as.numeric(marginalization_index_normalized),
  revenue_2015_real_2020 = as.numeric(total_revenue_real_2020),
  log_population_2015 = data.table::fifelse(
    finite_num(population) & population > 0,
    log(as.numeric(population)),
    NA_real_
  ),
  log_revenue_pc_2015 = data.table::fifelse(
    finite_num(total_revenue_real_2020) & total_revenue_real_2020 >= 0 &
      finite_num(population) & population > 0,
    log1p(as.numeric(total_revenue_real_2020) / as.numeric(population)),
    NA_real_
  ),
  baseline_security_log_2015 = safe_log1p(
    security_public_broad_expenditure_real_2020_pc
  ),
  baseline_narcomenudeo_rate_2015 = as.numeric(sesnsp_narcomenudeo_rate_100k),
  baseline_homicide_rate_2015 = as.numeric(homicide_occurrence_deaths_rate_100k)
)]
if (baseline[, anyDuplicated(cvegeo)] > 0L) {
  stop("The 2015 baseline is not unique by municipality.", call. = FALSE)
}

treatment <- merge(panel, baseline, by = "cvegeo", all.x = TRUE, sort = FALSE)
data.table::setorder(treatment, cvegeo, year)

treatment[, c(
  "outcome_security_log",
  "outcome_narcomenudeo_rate",
  "outcome_homicide_rate",
  "active_fortaseg_pc2015",
  "active_fortaseg_rev2015_pct",
  "active_fortaseg_plus_match_pc2015"
) := list(
  safe_log1p(security_public_broad_expenditure_real_2020_pc),
  as.numeric(sesnsp_narcomenudeo_rate_100k),
  as.numeric(homicide_occurrence_deaths_rate_100k),
  data.table::fifelse(
    finite_num(population_2015) & population_2015 > 0,
    as.numeric(fortaseg_amount_nominal_real_2020) / population_2015,
    NA_real_
  ),
  data.table::fifelse(
    finite_num(revenue_2015_real_2020) & revenue_2015_real_2020 > 0,
    100 * as.numeric(fortaseg_amount_nominal_real_2020) / revenue_2015_real_2020,
    NA_real_
  ),
  data.table::fifelse(
    finite_num(population_2015) & population_2015 > 0,
    as.numeric(fortaseg_plus_required_match_nominal_real_2020) / population_2015,
    NA_real_
  )
)]

for (lag_n in 1:4) {
  treatment[, paste0("active_fortaseg_pc2015_lag", lag_n) :=
              data.table::shift(active_fortaseg_pc2015, lag_n), by = cvegeo]
  treatment[, paste0("active_fortaseg_rev2015_pct_lag", lag_n) :=
              data.table::shift(active_fortaseg_rev2015_pct, lag_n), by = cvegeo]
}

treatment[, c(
  "signed_change_fortaseg_pc2015",
  "loss_fortaseg_pc2015",
  "signed_change_fortaseg_rev2015_pct",
  "loss_fortaseg_rev2015_pct"
) := list(
  active_fortaseg_pc2015 - active_fortaseg_pc2015_lag1,
  pmax(active_fortaseg_pc2015_lag1 - active_fortaseg_pc2015, 0),
  active_fortaseg_rev2015_pct - active_fortaseg_rev2015_pct_lag1,
  pmax(active_fortaseg_rev2015_pct_lag1 - active_fortaseg_rev2015_pct, 0)
)]

keep <- c(
  "cvegeo", "cve_ent", "state_name", "municipality_name", "year",
  "population_2015", "marginalization_2015", "revenue_2015_real_2020",
  "log_population_2015", "log_revenue_pc_2015",
  "baseline_security_log_2015", "baseline_narcomenudeo_rate_2015",
  "baseline_homicide_rate_2015",
  "fortaseg_amount_nominal_real_2020",
  "active_fortaseg_pc2015", "active_fortaseg_rev2015_pct",
  "active_fortaseg_plus_match_pc2015",
  paste0("active_fortaseg_pc2015_lag", 1:4),
  paste0("active_fortaseg_rev2015_pct_lag", 1:4),
  "signed_change_fortaseg_pc2015", "loss_fortaseg_pc2015",
  "signed_change_fortaseg_rev2015_pct", "loss_fortaseg_rev2015_pct",
  "outcome_security_log", "outcome_narcomenudeo_rate",
  "outcome_homicide_rate"
)
treatment <- treatment[, ..keep]

primary_window <- 2018:2020
positive_pc <- treatment[
  year %in% primary_window &
    finite_num(active_fortaseg_pc2015) &
    active_fortaseg_pc2015 > 0,
  active_fortaseg_pc2015
]
positive_rev <- treatment[
  year %in% primary_window &
    finite_num(active_fortaseg_rev2015_pct) &
    active_fortaseg_rev2015_pct > 0,
  active_fortaseg_rev2015_pct
]
if (length(positive_pc) < 100L) stop("Insufficient positive per-capita dose support.", call. = FALSE)

yearly_pc_support <- treatment[
  year %in% primary_window &
    finite_num(active_fortaseg_pc2015) &
    active_fortaseg_pc2015 > 0,
  .(
    n_positive = .N,
    municipalities = data.table::uniqueN(cvegeo),
    p10 = as.numeric(stats::quantile(active_fortaseg_pc2015, 0.10)),
    p33 = as.numeric(stats::quantile(active_fortaseg_pc2015, 0.33)),
    p50 = as.numeric(stats::quantile(active_fortaseg_pc2015, 0.50)),
    p67 = as.numeric(stats::quantile(active_fortaseg_pc2015, 0.67)),
    p90 = as.numeric(stats::quantile(active_fortaseg_pc2015, 0.90))
  ),
  by = year
]

target_config <- data.table::rbindlist(list(
  data.table::data.table(
    treatment_id = "active_fortaseg_pc2015",
    role = "primary",
    definition = "Annual real FORTASEG allocation divided by fixed 2015 population",
    unit = "2020 pesos per 2015 resident",
    window_start = min(primary_window),
    window_end = max(primary_window),
    target_rule = "pooled positive-dose q33 versus q67, chosen before outcome estimation",
    dcontrol = as.numeric(stats::quantile(positive_pc, 0.33)),
    dtreat = as.numeric(stats::quantile(positive_pc, 0.67)),
    common_support_low = max(yearly_pc_support$p10),
    common_support_high = min(yearly_pc_support$p90),
    positive_rows = length(positive_pc),
    municipalities = treatment[
      year %in% primary_window & active_fortaseg_pc2015 > 0,
      data.table::uniqueN(cvegeo)
    ]
  ),
  data.table::data.table(
    treatment_id = "active_fortaseg_rev2015_pct",
    role = "fiscal-scaling sensitivity",
    definition = "Annual real FORTASEG allocation divided by fixed real 2015 municipal revenue",
    unit = "percentage points of 2015 real municipal revenue",
    window_start = min(primary_window),
    window_end = max(primary_window),
    target_rule = "pooled positive-dose q33 versus q67, chosen before outcome estimation",
    dcontrol = as.numeric(stats::quantile(positive_rev, 0.33)),
    dtreat = as.numeric(stats::quantile(positive_rev, 0.67)),
    common_support_low = NA_real_,
    common_support_high = NA_real_,
    positive_rows = length(positive_rev),
    municipalities = treatment[
      year %in% primary_window & active_fortaseg_rev2015_pct > 0,
      data.table::uniqueN(cvegeo)
    ]
  )
), fill = TRUE)
target_config[, target_inside_common_support :=
                dcontrol >= common_support_low & dtreat <= common_support_high]

support_year <- data.table::rbindlist(lapply(
  c("active_fortaseg_pc2015", "active_fortaseg_rev2015_pct",
    "loss_fortaseg_pc2015", "loss_fortaseg_rev2015_pct"),
  function(v) {
    treatment[year %in% 2016:2021, {
      x <- as.numeric(get(v))
      xp <- x[finite_num(x) & x > 0]
      list(
        treatment_variable = v,
        rows = .N,
        finite_rows = sum(finite_num(x)),
        zero_rows = sum(finite_num(x) & x == 0),
        positive_rows = length(xp),
        municipalities_positive = data.table::uniqueN(cvegeo[finite_num(x) & x > 0]),
        p10 = if (length(xp)) as.numeric(stats::quantile(xp, 0.10)) else NA_real_,
        p25 = if (length(xp)) as.numeric(stats::quantile(xp, 0.25)) else NA_real_,
        p50 = if (length(xp)) as.numeric(stats::quantile(xp, 0.50)) else NA_real_,
        p75 = if (length(xp)) as.numeric(stats::quantile(xp, 0.75)) else NA_real_,
        p90 = if (length(xp)) as.numeric(stats::quantile(xp, 0.90)) else NA_real_,
        minimum = if (length(xp)) min(xp) else NA_real_,
        maximum = if (length(xp)) max(xp) else NA_real_
      )
    }, by = year]
  }
), fill = TRUE)

state_support <- treatment[
  year %in% primary_window &
    finite_num(active_fortaseg_pc2015) &
    active_fortaseg_pc2015 > 0,
  .(
    positive_rows = .N,
    municipalities = data.table::uniqueN(cvegeo),
    dose_min = min(active_fortaseg_pc2015),
    dose_median = stats::median(active_fortaseg_pc2015),
    dose_max = max(active_fortaseg_pc2015)
  ),
  by = .(year, cve_ent, state_name)
]

positive_history <- treatment[
  year %in% 2016:2020 & active_fortaseg_pc2015 > 0,
  .(
    years_positive = .N,
    within_sd = stats::sd(active_fortaseg_pc2015)
  ),
  by = cvegeo
]
history_multi <- positive_history[years_positive >= 2]

candidate_scorecard <- data.table::data.table(
  rank = 1:6,
  candidate_id = c(
    "annual_allocation_pc_population2015",
    "annual_allocation_pct_revenue2015",
    "lagged_2020_positive_dose",
    "annual_positive_cut_pc_population2015",
    "same_year_revenue_scaled_dose",
    "fortamun_or_successor_transfer"
  ),
  definition = c(
    "Real annual allocation / fixed 2015 population",
    "Real annual allocation / fixed real 2015 revenue",
    "2020 positive dose carried to later outcome horizons",
    "max(previous annual dose - current annual dose, 0)",
    "Real annual allocation / same-year non-FORTASEG revenue",
    "FORTAMUN or a post-2020 replacement transfer"
  ),
  time_varying = c(TRUE, TRUE, FALSE, TRUE, TRUE, TRUE),
  denominator_predetermined = c(TRUE, TRUE, TRUE, TRUE, FALSE, FALSE),
  observed_without_material_gap = c(TRUE, FALSE, TRUE, TRUE, FALSE, FALSE),
  treatment_or_mediator_risk = c(
    "low measurement risk; selection into dose remains",
    "single-year fiscal denominator is noisy and missing for some recipients",
    "small positive-recipient sample; dynamic parallel trends are strong",
    "mixes endogenous administrative cuts with the 2021 national abolition",
    "denominator may react to treatment and common fiscal shocks",
    "not a measured FORTASEG successor; current FORTAMUN panel double-counts dimensions"
  ),
  decision = c(
    "primary exploratory time-varying dose",
    "scaling sensitivity only",
    "dynamic complement, not an abolition estimand",
    "descriptive treatment audit only",
    "rejected",
    "rejected until source and cleaner are repaired"
  )
)

quality_checks <- data.table::data.table(
  check_id = c(
    "unique_municipality_year",
    "post2020_fortaseg_is_zero",
    "primary_denominator_complete_positive_rows",
    "primary_targets_in_common_support",
    "within_municipality_time_variation",
    "no_observed_successor_dose",
    "complete_2016_principal_and_complementary_components"
  ),
  status = c(
    if (treatment[, anyDuplicated(paste(cvegeo, year))] == 0L) "pass" else "fail",
    if (treatment[year >= 2021, all(fortaseg_amount_nominal_real_2020 == 0)]) "pass" else "fail",
    if (treatment[
      year %in% primary_window & fortaseg_amount_nominal_real_2020 > 0,
      all(finite_num(active_fortaseg_pc2015))
    ]) "pass" else "fail",
    if (target_config[role == "primary", isTRUE(target_inside_common_support)]) "pass" else "fail",
    if (nrow(history_multi) > 0 && history_multi[, all(within_sd > 0)]) "pass" else "warn",
    "warn",
    if (
      treatment[year == 2016L & fortaseg_amount_nominal_real_2020 > 0, uniqueN(cvegeo)] == 308L
    ) "pass" else "fail"
  ),
  severity = c("critical", "high", "critical", "high", "medium", "high", "high"),
  evidence = c(
    paste0(nrow(treatment), " rows at municipality-year grain"),
    paste0(treatment[year >= 2021, .N], " post-2020 rows with zero FORTASEG allocation"),
    paste0(length(positive_pc), " positive municipality-years in 2018-2020; zero missing primary doses"),
    paste0(
      "targets ", round(target_config[role == "primary", dcontrol], 3), " and ",
      round(target_config[role == "primary", dtreat], 3),
      "; common p10-p90 intersection [",
      round(target_config[role == "primary", common_support_low], 3), ", ",
      round(target_config[role == "primary", common_support_high], 3), "]"
    ),
    paste0(
      nrow(history_multi), " municipalities have at least two positive years; ",
      sum(history_multi$within_sd > 0), " vary over time"
    ),
    "No harmonized municipal successor/compensation file is present for 2021-2024.",
    paste0(
      treatment[year == 2016L & fortaseg_amount_nominal_real_2020 > 0, uniqueN(cvegeo)],
      " unique 2016 recipients after integrating the 300-recipient principal allocation and the 84 complementary awards (76 overlaps plus 8 new recipients)."
    )
  )
)

write_model_input(treatment, "fortaseg_timevarying_treatment_panel")
write_tabular(treatment, "analysis/fortaseg_timevarying_treatment_panel")
write_tabular(target_config, "models/experimental_dml_timevarying_target_config")
write_tabular(yearly_pc_support, "models/experimental_dml_timevarying_yearly_pc_support")
write_tabular(support_year, "models/experimental_dml_timevarying_treatment_support")
write_tabular(state_support, "models/experimental_dml_timevarying_state_support")
write_tabular(candidate_scorecard, "models/experimental_dml_timevarying_candidate_scorecard")
write_tabular(quality_checks, "models/experimental_dml_timevarying_treatment_quality")

if (quality_checks[status == "fail", .N] > 0L) {
  stop("One or more critical treatment construction checks failed.", call. = FALSE)
}

message("Finished time-varying FORTASEG treatment construction.")
