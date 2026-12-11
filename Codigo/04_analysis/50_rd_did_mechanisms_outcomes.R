source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c(required_packages, "rdrobust", "fixest"))
setup_processed_dirs()

# Population-threshold RD / difference-in-discontinuities outcomes.
#
# Reporting hierarchy:
#   1. Reduced form (ITT of crossing the 100,000-person policy threshold).
#   2. Fuzzy Wald normalized by FORTASEG receipt.
#   3. Fuzzy Wald normalized by each 100 real-2020 MXN per capita of FORTASEG.
#
# The Wald estimates are secondary while co-treatments at the same population
# threshold remain unresolved. CNGMD results are evidence on intermediate
# outcomes, not formal causal-mediation estimates.

fixed_bandwidths <- c(20000, 30000, 50000)
common_confirmatory_bandwidth <- 30000
donut_radii <- c(500, 1000, 2500, 5000)
reference_security_year <- 2018L

read_processed_parquet <- function(relative_path) {
  path <- file.path(processed_dir, relative_path)
  if (!file.exists(path)) stop("Missing processed input: ", path, call. = FALSE)
  data.table::as.data.table(arrow::read_parquet(path))
}

gate <- read_processed_parquet("models/rd_population_gate_status.parquet")
if (nrow(gate) != 1L || gate$status != "pass") {
  stop("The outcome-blind population-RD gate did not pass.", call. = FALSE)
}

exclusion_audit <- read_processed_parquet(
  "policy_confounders/population_100k_exclusion_audit_status.parquet"
)
exclusion_cleared <- nrow(exclusion_audit) == 1L && exclusion_audit$status == "cleared"

rule <- read_model_input("fortaseg_population_rd_rule_year_panel.parquet")
rule[, `:=`(
  cvegeo = std_cvegeo_from_any(cvegeo),
  cve_ent = substr(std_cvegeo_from_any(cvegeo), 1L, 2L),
  rule_year = as.integer(rule_year),
  running_population = as.numeric(running_population),
  received_fortaseg = as.numeric(received_fortaseg),
  amount_nominal = as.numeric(amount_nominal),
  population = as.numeric(population)
)]
deflators <- read_processed_parquet("deflators/inpc_annual_deflator_2020.parquet")
deflators <- deflators[, .(
  rule_year = as.integer(year),
  deflator_to_2020 = as.numeric(deflator_to_2020)
)]
rule <- merge(rule, deflators, by = "rule_year", all.x = TRUE, sort = FALSE)
if (rule[rule_year %in% c(2019L, 2020L), any(!is.finite(deflator_to_2020))]) {
  stop("Missing INPC deflator for a population-rule year.", call. = FALSE)
}
rule[, fortaseg_dose_real_2020_per_100_mxn_pc :=
       (amount_nominal * deflator_to_2020 / population) / 100]
rule[, design_id := paste0("rule_", rule_year)]
rule[, design_role := data.table::fifelse(
  rule_year == 2019L,
  "primary_2019",
  "corroboration_2020_change_scores_only"
)]
data.table::setorder(rule, rule_year, running_population, cvegeo)

finite_num <- function(x) is.finite(as.numeric(x))

rdrobust_tidy <- function(
  dt,
  outcome_col,
  estimand_id,
  spec_id,
  treatment_col = NULL,
  bwselect = NULL,
  h = NULL,
  b = NULL,
  donut = 0,
  cluster_col = NULL
) {
  keep <- finite_num(dt$running_population) & finite_num(dt[[outcome_col]]) &
    abs(as.numeric(dt$running_population)) >= donut
  if (!is.null(treatment_col)) keep <- keep & finite_num(dt[[treatment_col]])
  if (!is.null(cluster_col)) keep <- keep & !is.na(dt[[cluster_col]])
  z <- dt[keep]
  if (nrow(z) < 20L || z[, uniqueN(running_population >= 0)] < 2L) {
    return(data.table::data.table(
      estimand_id = estimand_id,
      spec_id = spec_id,
      treatment_col = if (is.null(treatment_col)) NA_character_ else treatment_col,
      status = "insufficient_support",
      observations = nrow(z)
    ))
  }
  if (data.table::uniqueN(as.numeric(z[[outcome_col]])) == 1L) {
    constant_value <- unique(as.numeric(z[[outcome_col]]))
    effective_band <- if (is.null(h)) {
      rep(TRUE, nrow(z))
    } else {
      abs(z$running_population) <= h
    }
    return(data.table::data.table(
      estimand_id = estimand_id,
      spec_id = spec_id,
      treatment_col = if (is.null(treatment_col)) NA_character_ else treatment_col,
      status = "constant_outcome",
      observations = nrow(z),
      observations_left = z[running_population < 0, .N],
      observations_right = z[running_population >= 0, .N],
      effective_left = sum(z$running_population < 0 & effective_band),
      effective_right = sum(z$running_population >= 0 & effective_band),
      bandwidth_left = if (is.null(h)) NA_real_ else h,
      bandwidth_right = if (is.null(h)) NA_real_ else h,
      estimate_conventional = 0,
      estimate_bias_corrected = 0,
      std_error_robust = 0,
      p_value_robust = 1,
      conf_low_robust = 0,
      conf_high_robust = 0,
      donut = donut,
      clusters = if (is.null(cluster_col)) NA_integer_ else data.table::uniqueN(z[[cluster_col]]),
      constant_value = constant_value,
      error_message = NA_character_
    ))
  }
  args <- list(
    y = as.numeric(z[[outcome_col]]),
    x = as.numeric(z$running_population),
    c = 0,
    p = 1,
    q = 2,
    kernel = "triangular",
    vce = "nn",
    masspoints = "adjust"
  )
  if (!is.null(treatment_col)) args$fuzzy <- as.numeric(z[[treatment_col]])
  if (!is.null(cluster_col)) {
    args$cluster <- as.integer(factor(z[[cluster_col]]))
  }
  if (!is.null(bwselect)) args$bwselect <- bwselect
  if (!is.null(h)) args$h <- c(h, h)
  if (!is.null(b)) args$b <- c(b, b)
  fit <- tryCatch(do.call(rdrobust::rdrobust, args), error = function(e) e)
  if (inherits(fit, "error")) {
    return(data.table::data.table(
      estimand_id = estimand_id,
      spec_id = spec_id,
      treatment_col = if (is.null(treatment_col)) NA_character_ else treatment_col,
      status = "error",
      observations = nrow(z),
      error_message = conditionMessage(fit)
    ))
  }
  data.table::data.table(
    estimand_id = estimand_id,
    spec_id = spec_id,
    treatment_col = if (is.null(treatment_col)) NA_character_ else treatment_col,
    status = "ok",
    observations = nrow(z),
    observations_left = as.integer(fit$N[1]),
    observations_right = as.integer(fit$N[2]),
    effective_left = as.integer(fit$N_h[1]),
    effective_right = as.integer(fit$N_h[2]),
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
    kernel = fit$kernel,
    vce = fit$vce,
    donut = donut,
    clusters = if (is.null(cluster_col)) NA_integer_ else data.table::uniqueN(z[[cluster_col]]),
    constant_value = NA_real_,
    error_message = NA_character_
  )
}

estimate_bundle <- function(dt, outcome_col = "outcome_value") {
  data.table::rbindlist(c(
    list(
      rdrobust_tidy(dt, outcome_col, "reduced_form_threshold", "mserd", bwselect = "mserd"),
      rdrobust_tidy(dt, outcome_col, "reduced_form_threshold", "cerrd", bwselect = "cerrd")
    ),
    lapply(fixed_bandwidths, function(h) {
      rdrobust_tidy(
        dt, outcome_col, "reduced_form_threshold", paste0("fixed_h", h),
        h = h, b = 1.5 * h
      )
    }),
    list(
      rdrobust_tidy(
        dt, outcome_col, "wald_normalized_rule_year_receipt", "mserd",
        treatment_col = "received_fortaseg", bwselect = "mserd"
      ),
      rdrobust_tidy(
        dt, outcome_col, "wald_normalized_rule_year_dose_100mxn_pc", "mserd",
        treatment_col = "fortaseg_dose_real_2020_per_100_mxn_pc",
        bwselect = "mserd"
      )
    )
  ), fill = TRUE)
}

add_reporting_labels <- function(x) {
  x[, causal_reporting_label := data.table::fifelse(
    estimand_id == "reduced_form_threshold",
    "Primary reduced form: effect of crossing the 100,000-person policy threshold",
    paste(
      "Secondary descriptive Wald normalization: not a marginal dose effect or annual receipt LATE;",
      "treatment trajectories and same-threshold co-treatments remain unresolved"
    )
  )]
  x[, treatment_unit := data.table::fcase(
    estimand_id == "reduced_form_threshold", "threshold crossing",
    estimand_id == "wald_normalized_rule_year_receipt", "normalizing jump in rule-year receipt",
    estimand_id == "wald_normalized_rule_year_dose_100mxn_pc", "normalizing jump in 100 real-2020 MXN per capita",
    default = NA_character_
  )]
  x[]
}

# First stages for the binary and continuous treatment definitions.
first_stage_results <- data.table::rbindlist(lapply(c(2019L, 2020L), function(y) {
  z <- rule[rule_year == y]
  data.table::rbindlist(lapply(c(
    "received_fortaseg",
    "fortaseg_dose_real_2020_per_100_mxn_pc"
  ), function(v) {
    out <- data.table::rbindlist(c(
      list(
        rdrobust_tidy(z, v, "first_stage", "mserd", bwselect = "mserd"),
        rdrobust_tidy(z, v, "first_stage", "cerrd", bwselect = "cerrd")
      ),
      lapply(fixed_bandwidths, function(h) {
        rdrobust_tidy(
          z, v, "first_stage", paste0("fixed_h", h),
          h = h, b = 1.5 * h
        )
      })
    ), fill = TRUE)
    out[, `:=`(
      design_id = paste0("rule_", y),
      rule_year = y,
      design_role = unique(z$design_role),
      treatment_variable = v,
      treatment_unit = data.table::fifelse(
        v == "received_fortaseg",
        "recipient probability",
        "100 real-2020 MXN per capita"
      )
    )]
    out
  }), fill = TRUE)
}), fill = TRUE)

# Dynamic first stages document that the score is associated with a treatment
# trajectory, not an isolated one-year receipt. These rows are diagnostic and
# are why the outcome Wald ratios below are labeled descriptive normalizations.
allocations_dynamic <- read_processed_parquet(
  "fortaseg/fortaseg_allocations_municipality_year.parquet"
)
allocations_dynamic[, `:=`(
  cvegeo = std_cvegeo_from_any(cvegeo),
  year = as.integer(year),
  amount_nominal = as.numeric(amount_nominal)
)]
allocations_dynamic <- allocations_dynamic[
  year %in% 2016:2020,
  .(amount_nominal = sum(amount_nominal, na.rm = TRUE)),
  by = .(cvegeo, year)
]
allocation_deflators <- deflators[, .(
  year = rule_year,
  allocation_deflator = deflator_to_2020
)]
allocations_dynamic <- merge(
  allocations_dynamic,
  allocation_deflators,
  by = "year",
  all.x = TRUE,
  sort = FALSE
)
allocations_dynamic[, amount_real_2020 := amount_nominal * allocation_deflator]

dynamic_first_stage_list <- list()
for (design_year in c(2019L, 2020L)) {
  design <- rule[rule_year == design_year]
  for (treatment_year in 2016:2020) {
    a <- allocations_dynamic[year == treatment_year, .(
      cvegeo,
      treatment_amount_real_2020 = amount_real_2020
    )]
    z <- merge(design, a, by = "cvegeo", all.x = TRUE, sort = FALSE)
    z[, `:=`(
      treatment_received = as.numeric(data.table::fcoalesce(treatment_amount_real_2020, 0) > 0),
      treatment_dose_100mxn_pc =
        data.table::fcoalesce(treatment_amount_real_2020, 0) / population / 100
    )]
    for (v in c("treatment_received", "treatment_dose_100mxn_pc")) {
      out <- data.table::rbindlist(list(
        rdrobust_tidy(z, v, "dynamic_first_stage", "mserd", bwselect = "mserd"),
        rdrobust_tidy(
          z, v, "dynamic_first_stage", "fixed_h30000",
          h = common_confirmatory_bandwidth,
          b = 1.5 * common_confirmatory_bandwidth
        )
      ), fill = TRUE)
      out[, `:=`(
        design_id = paste0("rule_", design_year),
        rule_year = design_year,
        treatment_year = treatment_year,
        treatment_variable = data.table::fifelse(
          v == "treatment_received",
          "received_fortaseg",
          "dose_real_2020_per_100_mxn_pc"
        ),
        treatment_unit = data.table::fifelse(
          v == "treatment_received",
          "recipient probability",
          "100 real-2020 MXN per capita"
        )
      )]
      dynamic_first_stage_list[[length(dynamic_first_stage_list) + 1L]] <- out
    }
  }

  cumulative <- allocations_dynamic[year %in% 2019:2020, .(
    dose_2019_2020_real_2020 = sum(amount_real_2020, na.rm = TRUE),
    years_received_2019_2020 = sum(amount_real_2020 > 0)
  ), by = cvegeo]
  z <- merge(design, cumulative, by = "cvegeo", all.x = TRUE, sort = FALSE)
  z[, `:=`(
    dose_2019_2020_real_2020_per_100_mxn_pc =
      data.table::fcoalesce(dose_2019_2020_real_2020, 0) / population / 100,
    years_received_2019_2020 = data.table::fcoalesce(years_received_2019_2020, 0L)
  )]
  for (v in c(
    "years_received_2019_2020",
    "dose_2019_2020_real_2020_per_100_mxn_pc"
  )) {
    out <- data.table::rbindlist(list(
      rdrobust_tidy(z, v, "trajectory_first_stage", "mserd", bwselect = "mserd"),
      rdrobust_tidy(
        z, v, "trajectory_first_stage", "fixed_h30000",
        h = common_confirmatory_bandwidth,
        b = 1.5 * common_confirmatory_bandwidth
      )
    ), fill = TRUE)
    out[, `:=`(
      design_id = paste0("rule_", design_year),
      rule_year = design_year,
      treatment_year = NA_integer_,
      treatment_variable = v,
      treatment_unit = data.table::fifelse(
        v == "years_received_2019_2020",
        "years received in 2019-2020",
        "cumulative 100 real-2020 MXN per capita in 2019-2020"
      )
    )]
    dynamic_first_stage_list[[length(dynamic_first_stage_list) + 1L]] <- out
  }
}
dynamic_first_stage_results <- data.table::rbindlist(
  dynamic_first_stage_list,
  fill = TRUE
)

# -----------------------------------------------------------------------------
# CNGMD intermediate outcomes: fiscal inputs, installed capacity,
# professionalization/certification, and police activity.
# -----------------------------------------------------------------------------

cngmd <- read_processed_parquet(
  "cngmd/cngmd_security_mechanisms_2019_2022.parquet"
)
cngmd[, `:=`(cvegeo = std_cvegeo_from_any(cvegeo), year = as.integer(year))]

mechanism_meta <- data.table::data.table(
  outcome_id = c(
    "security_budget",
    "security_capital",
    "security_personnel",
    "vehicles",
    "computers",
    "control_confidence_approved",
    "cup_current",
    "training_personnel",
    "puts_to_authority",
    "patrols"
  ),
  source_variable = c(
    "log1p_cngmd_security_budget_exercised_real_2020_pc",
    "log1p_cngmd_security_capital_spending_real_2020_pc",
    "log1p_cngmd_security_personnel_total_per_100k",
    "log1p_cngmd_vehicles_total_per_100k",
    "log1p_cngmd_computers_total_per_100k",
    "log1p_cngmd_control_confidence_approved_per_100k",
    "log1p_cngmd_cup_current_per_100k",
    "log1p_cngmd_training_personnel_trained_per_100k",
    "log1p_cngmd_puts_persons_total_per_100k",
    "log1p_cngmd_patrols_total_per_100k"
  ),
  outcome_label = c(
    "Security budget per capita",
    "Security capital spending per capita",
    "Security personnel per 100,000",
    "Operational police vehicles per 100,000",
    "Operational computers per 100,000",
    "Personnel with current passing control evaluations per 100,000",
    "Personnel with a current CUP per 100,000",
    "Personnel trained per 100,000",
    "Persons put at the disposal of an authority per 100,000",
    "Police patrols per 100,000"
  ),
  outcome_family = c(
    "fiscal_input", "fiscal_input",
    "installed_capacity", "installed_capacity", "installed_capacity",
    "professionalization", "professionalization", "professionalization",
    "police_activity", "police_activity"
  ),
  priority = c(
    "primary", "secondary_low_pair_coverage",
    "primary", "primary", "primary",
    "primary_intermediate_but_policy_confounded",
    "primary_intermediate_but_policy_confounded",
    "primary_intermediate_but_policy_confounded",
    "secondary_reporting_sensitive", "exploratory_low_pair_coverage"
  ),
  outcome_unit = c(
    rep("log(1 + real-2020 MXN per capita)", 2),
    rep("log(1 + count per 100,000)", 8)
  ),
  all_year_levels = c(TRUE, TRUE, rep(FALSE, 8))
)

missing_mechanism_columns <- setdiff(mechanism_meta$source_variable, names(cngmd))
if (length(missing_mechanism_columns)) {
  stop(
    "CNGMD mechanism panel is missing required columns: ",
    paste(missing_mechanism_columns, collapse = ", "),
    call. = FALSE
  )
}

mechanism_estimates_list <- list()
mechanism_missingness_list <- list()
mechanism_rows_list <- list()

for (design_year in c(2019L, 2020L)) {
  design <- rule[rule_year == design_year, .(
    cvegeo,
    cve_ent,
    rule_year,
    design_id,
    design_role,
    running_population,
    above_100k,
    received_fortaseg,
    fortaseg_dose_real_2020_per_100_mxn_pc
  )]
  for (i in seq_len(nrow(mechanism_meta))) {
    meta <- mechanism_meta[i]
    wide <- data.table::dcast(
      cngmd[, .(
        cvegeo,
        year,
        source_value = as.numeric(get(meta$source_variable))
      )],
      cvegeo ~ year,
      value.var = "source_value"
    )
    contrast_specs <- if (design_year == 2019L) {
      level_years <- if (isTRUE(meta$all_year_levels)) 2019:2022 else c(2020L, 2022L)
      data.table::rbindlist(list(
        data.table::data.table(
          contrast_type = "level",
          outcome_year = as.integer(level_years),
          reference_year = NA_integer_,
          contrast_id = paste0("level_", level_years)
        ),
        data.table::data.table(
          contrast_type = "change",
          outcome_year = 2022L,
          reference_year = 2020L,
          contrast_id = "change_2020_2022"
        )
      ))
    } else {
      data.table::data.table(
        contrast_type = "change",
        outcome_year = 2022L,
        reference_year = 2020L,
        contrast_id = "change_2020_2022"
      )
    }

    for (j in seq_len(nrow(contrast_specs))) {
      cs <- contrast_specs[j]
      z <- merge(design, wide, by = "cvegeo", all.x = TRUE, sort = FALSE)
      if (cs$contrast_type == "level") {
        z[, outcome_value := as.numeric(get(as.character(cs$outcome_year)))]
      } else {
        z[, outcome_value :=
            as.numeric(get(as.character(cs$outcome_year))) -
            as.numeric(get(as.character(cs$reference_year)))]
      }
      z[, outcome_observed := as.numeric(is.finite(outcome_value))]
      z[, `:=`(
        domain = "cngmd_intermediate_outcome",
        outcome_id = meta$outcome_id,
        outcome_label = meta$outcome_label,
        outcome_family = meta$outcome_family,
        priority = meta$priority,
        outcome_unit = meta$outcome_unit,
        contrast_id = cs$contrast_id,
        contrast_type = cs$contrast_type,
        outcome_year = cs$outcome_year,
        reference_year = cs$reference_year
      )]

      mechanism_rows_list[[length(mechanism_rows_list) + 1L]] <- z[, .(
        cvegeo, cve_ent, rule_year, design_id, design_role, running_population,
        above_100k, received_fortaseg,
        fortaseg_dose_real_2020_per_100_mxn_pc,
        domain, outcome_id, outcome_label, outcome_family, priority,
        outcome_unit, contrast_id, contrast_type, outcome_year,
        reference_year, outcome_value, outcome_observed
      )]

      est <- estimate_bundle(z)
      est[, `:=`(
        rule_year = design_year,
        design_id = unique(z$design_id),
        design_role = unique(z$design_role),
        domain = "cngmd_intermediate_outcome",
        outcome_id = meta$outcome_id,
        outcome_label = meta$outcome_label,
        outcome_family = meta$outcome_family,
        priority = meta$priority,
        outcome_unit = meta$outcome_unit,
        contrast_id = cs$contrast_id,
        contrast_type = cs$contrast_type,
        outcome_year = cs$outcome_year,
        reference_year = cs$reference_year
      )]
      mechanism_estimates_list[[length(mechanism_estimates_list) + 1L]] <- est

      miss <- data.table::rbindlist(list(
        rdrobust_tidy(
          z, "outcome_observed", "observation_probability", "mserd",
          bwselect = "mserd"
        ),
        rdrobust_tidy(
          z, "outcome_observed", "observation_probability", "fixed_h20000",
          h = 20000, b = 30000
        )
      ), fill = TRUE)
      miss[, `:=`(
        rule_year = design_year,
        design_id = unique(z$design_id),
        design_role = unique(z$design_role),
        outcome_id = meta$outcome_id,
        outcome_family = meta$outcome_family,
        priority = meta$priority,
        contrast_id = cs$contrast_id,
        contrast_type = cs$contrast_type,
        outcome_year = cs$outcome_year,
        reference_year = cs$reference_year,
        overall_observed_share = mean(z$outcome_observed),
        observed_below_20k = z[
          abs(running_population) <= 20000 & running_population < 0,
          mean(outcome_observed)
        ],
        observed_above_20k = z[
          abs(running_population) <= 20000 & running_population >= 0,
          mean(outcome_observed)
        ]
      )]
      mechanism_missingness_list[[length(mechanism_missingness_list) + 1L]] <- miss
    }
  }
}

mechanism_rows <- data.table::rbindlist(mechanism_rows_list, fill = TRUE)
mechanism_estimates <- add_reporting_labels(
  data.table::rbindlist(mechanism_estimates_list, fill = TRUE)
)
mechanism_missingness <- data.table::rbindlist(
  mechanism_missingness_list,
  fill = TRUE
)

# -----------------------------------------------------------------------------
# Security event study in local changes relative to 2018.
# This is a difference-in-discontinuities style normalization: every annual
# estimate is the discontinuity in Y_t - Y_2018, with cohorts kept separate.
# -----------------------------------------------------------------------------

fiscal_panel <- read_model_input("fiscal_adjustment_panel.parquet")
fiscal_panel[, `:=`(cvegeo = std_cvegeo_from_any(cvegeo), year = as.integer(year))]

security_meta <- data.table::data.table(
  outcome_id = c(
    "inegi_homicide_occurrence",
    "sesnsp_intentional_homicide",
    "sesnsp_total_recorded_crime",
    "sesnsp_narcomenudeo"
  ),
  source_variable = c(
    "homicide_occurrence_deaths_rate_100k",
    "sesnsp_homicide_doloso_rate_100k",
    "sesnsp_total_reported_crimes_rate_100k",
    "sesnsp_narcomenudeo_rate_100k"
  ),
  outcome_label = c(
    "INEGI homicide deaths by municipality of occurrence",
    "SESNSP recorded intentional homicide",
    "SESNSP total recorded crime",
    "SESNSP recorded retail-drug offenses"
  ),
  outcome_family = c(
    "hard_endpoint", "recorded_violence", "recorded_crime", "detection_reporting"
  ),
  priority = c(
    "primary", "primary", "primary", "secondary_reporting_sensitive"
  ),
  outcome_unit = "change in annual rate per 100,000 from 2018"
)

missing_security_columns <- setdiff(security_meta$source_variable, names(fiscal_panel))
if (length(missing_security_columns)) {
  stop(
    "Fiscal panel is missing security outcomes: ",
    paste(missing_security_columns, collapse = ", "),
    call. = FALSE
  )
}

security_estimates_list <- list()
security_missingness_list <- list()
security_rows_list <- list()

for (design_year in c(2019L, 2020L)) {
  design <- rule[rule_year == design_year, .(
    cvegeo,
    cve_ent,
    rule_year,
    design_id,
    design_role,
    running_population,
    above_100k,
    received_fortaseg,
    fortaseg_dose_real_2020_per_100_mxn_pc
  )]
  for (i in seq_len(nrow(security_meta))) {
    meta <- security_meta[i]
    wide <- data.table::dcast(
      fiscal_panel[, .(
        cvegeo,
        year,
        source_value = as.numeric(get(meta$source_variable))
      )],
      cvegeo ~ year,
      value.var = "source_value"
    )
    candidate_years <- intersect(2015:2025, suppressWarnings(as.integer(names(wide))))
    candidate_years <- candidate_years[vapply(candidate_years, function(y) {
      any(is.finite(wide[[as.character(y)]]))
    }, logical(1))]
    if (!reference_security_year %in% candidate_years) {
      stop("Security outcome lacks the common 2018 reference: ", meta$outcome_id, call. = FALSE)
    }

    for (outcome_year in candidate_years) {
      z <- merge(design, wide, by = "cvegeo", all.x = TRUE, sort = FALSE)
      z[, outcome_value :=
          as.numeric(get(as.character(outcome_year))) -
          as.numeric(get(as.character(reference_security_year)))]
      z[, outcome_observed := as.numeric(is.finite(outcome_value))]
      period <- data.table::fcase(
        outcome_year == reference_security_year, "reference_2018",
        outcome_year == 2015L, "pre_fortaseg_program",
        outcome_year < design_year, "prior_fortaseg_exposure",
        outcome_year == design_year, "active_assignment_year",
        outcome_year <= 2020L, "active_program_followup",
        default = "post_abolition"
      )
      contrast_id <- paste0("change_", reference_security_year, "_", outcome_year)
      z[, `:=`(
        domain = "security_outcome",
        outcome_id = meta$outcome_id,
        outcome_label = meta$outcome_label,
        outcome_family = meta$outcome_family,
        priority = meta$priority,
        outcome_unit = meta$outcome_unit,
        contrast_id = contrast_id,
        contrast_type = "change_from_2018",
        outcome_year = as.integer(outcome_year),
        reference_year = reference_security_year,
        period = period
      )]
      security_rows_list[[length(security_rows_list) + 1L]] <- z[, .(
        cvegeo, cve_ent, rule_year, design_id, design_role, running_population,
        above_100k, received_fortaseg,
        fortaseg_dose_real_2020_per_100_mxn_pc,
        domain, outcome_id, outcome_label, outcome_family, priority,
        outcome_unit, contrast_id, contrast_type, outcome_year,
        reference_year, period, outcome_value, outcome_observed
      )]

      if (outcome_year == reference_security_year) {
        est <- data.table::data.table(
          estimand_id = c(
            "reduced_form_threshold",
            "wald_normalized_rule_year_receipt",
            "wald_normalized_rule_year_dose_100mxn_pc"
          ),
          spec_id = "mserd",
          treatment_col = c(
            NA_character_,
            "received_fortaseg",
            "fortaseg_dose_real_2020_per_100_mxn_pc"
          ),
          status = "reference",
          estimate_conventional = 0,
          estimate_bias_corrected = 0,
          std_error_robust = NA_real_,
          p_value_robust = NA_real_,
          conf_low_robust = 0,
          conf_high_robust = 0
        )
      } else {
        est <- estimate_bundle(z)
      }
      est[, `:=`(
        rule_year = design_year,
        design_id = unique(z$design_id),
        design_role = unique(z$design_role),
        domain = "security_outcome",
        outcome_id = meta$outcome_id,
        outcome_label = meta$outcome_label,
        outcome_family = meta$outcome_family,
        priority = meta$priority,
        outcome_unit = meta$outcome_unit,
        contrast_id = contrast_id,
        contrast_type = "change_from_2018",
        outcome_year = as.integer(outcome_year),
        reference_year = reference_security_year,
        period = period
      )]
      security_estimates_list[[length(security_estimates_list) + 1L]] <- est

      if (outcome_year != reference_security_year) {
        miss <- rdrobust_tidy(
          z, "outcome_observed", "observation_probability", "mserd",
          bwselect = "mserd"
        )
        miss[, `:=`(
          rule_year = design_year,
          design_id = unique(z$design_id),
          design_role = unique(z$design_role),
          outcome_id = meta$outcome_id,
          outcome_family = meta$outcome_family,
          priority = meta$priority,
          contrast_id = contrast_id,
          outcome_year = as.integer(outcome_year),
          reference_year = reference_security_year,
          period = period,
          overall_observed_share = mean(z$outcome_observed)
        )]
        security_missingness_list[[length(security_missingness_list) + 1L]] <- miss
      }
    }
  }
}

security_rows <- data.table::rbindlist(security_rows_list, fill = TRUE)
security_estimates <- add_reporting_labels(
  data.table::rbindlist(security_estimates_list, fill = TRUE)
)
security_missingness <- data.table::rbindlist(
  security_missingness_list,
  fill = TRUE
)

# Annual/event estimates are descriptive scans. Their Holm adjustment covers
# the full MSE/RBC scan within each design and estimand, rather than restarting
# for every outcome/period. Confirmatory tests below use a common h=30k and a
# small predeclared outcome/horizon set.
mechanism_estimates[, p_value_holm_global_scan := NA_real_]
mechanism_estimates[
  status == "ok" & spec_id == "mserd",
  p_value_holm_global_scan := stats::p.adjust(p_value_robust, method = "holm"),
  by = .(rule_year, estimand_id)
]
mechanism_estimates[, inference_family := paste(
  design_id, estimand_id, "all_cngmd_mse_scan", sep = "__"
)]

security_estimates[, p_value_holm_global_scan := NA_real_]
security_estimates[
  status == "ok" & spec_id == "mserd",
  p_value_holm_global_scan := stats::p.adjust(p_value_robust, method = "holm"),
  by = .(rule_year, estimand_id)
]
security_estimates[, inference_family := paste(
  design_id, estimand_id, "all_annual_security_mse_scan", sep = "__"
)]

mechanism_missingness[, p_value_holm_global_scan := NA_real_]
mechanism_missingness[
  status == "ok" & spec_id == "mserd",
  p_value_holm_global_scan := stats::p.adjust(p_value_robust, method = "holm"),
  by = rule_year
]
security_missingness[, p_value_holm_global_scan := NA_real_]
security_missingness[
  status == "ok" & spec_id == "mserd",
  p_value_holm_global_scan := stats::p.adjust(p_value_robust, method = "holm"),
  by = rule_year
]

# Confirmatory mechanism family: 2020 level, primary 2019 rule, common h=30k.
# Capital and activity outcomes are excluded from this family because pair
# coverage or instrument comparability is materially weaker.
confirmatory_mechanism_ids <- c(
  "security_budget",
  "security_personnel",
  "vehicles",
  "computers",
  "control_confidence_approved",
  "cup_current",
  "training_personnel"
)
mechanism_confirmatory <- data.table::copy(mechanism_estimates[
  rule_year == 2019L & estimand_id == "reduced_form_threshold" &
    spec_id == "fixed_h30000" & status == "ok" &
    contrast_id == "level_2020" & outcome_id %in% confirmatory_mechanism_ids
])
mechanism_confirmatory[, `:=`(
  confirmatory_family = "cngmd_level_2020_common_h30",
  p_value_holm_confirmatory = stats::p.adjust(p_value_robust, method = "holm")
)]

mechanism_confirmatory_rows <- mechanism_rows[
  rule_year == 2019L & contrast_id == "level_2020" &
    outcome_id %in% confirmatory_mechanism_ids
]
mechanism_cluster_list <- list()
mechanism_donut_list <- list()
for (oid in confirmatory_mechanism_ids) {
  z <- mechanism_confirmatory_rows[outcome_id == oid]
  if (!nrow(z)) next
  cluster_fit <- rdrobust_tidy(
    z,
    "outcome_value",
    "reduced_form_threshold",
    "fixed_h30000_cluster_state",
    h = common_confirmatory_bandwidth,
    b = 1.5 * common_confirmatory_bandwidth,
    cluster_col = "cve_ent"
  )
  cluster_fit[, `:=`(
    outcome_id = oid,
    outcome_label = unique(z$outcome_label),
    outcome_family = unique(z$outcome_family),
    contrast_id = "level_2020",
    rule_year = 2019L
  )]
  mechanism_cluster_list[[length(mechanism_cluster_list) + 1L]] <- cluster_fit
  for (d in donut_radii) {
    donut_fit <- rdrobust_tidy(
      z,
      "outcome_value",
      "reduced_form_threshold",
      paste0("fixed_h30000_donut", d),
      h = common_confirmatory_bandwidth,
      b = 1.5 * common_confirmatory_bandwidth,
      donut = d
    )
    donut_fit[, `:=`(
      outcome_id = oid,
      outcome_label = unique(z$outcome_label),
      outcome_family = unique(z$outcome_family),
      contrast_id = "level_2020",
      rule_year = 2019L
    )]
    mechanism_donut_list[[length(mechanism_donut_list) + 1L]] <- donut_fit
  }
}
mechanism_cluster_sensitivity <- data.table::rbindlist(
  mechanism_cluster_list,
  fill = TRUE
)
mechanism_donut_sensitivity <- data.table::rbindlist(
  mechanism_donut_list,
  fill = TRUE
)

# Confirmatory security contrasts collapse the annual scan to two horizons:
# mean active-rule years (2019-2020) and mean post-abolition years (2021-2024),
# each relative to 2018. The same h=30k is used for every outcome.
security_confirmatory_rows_list <- list()
security_confirmatory_estimates_list <- list()
security_confirmatory_cluster_list <- list()
security_donut_list <- list()
design_2019 <- rule[rule_year == 2019L, .(
  cvegeo, cve_ent, rule_year, design_id, design_role, running_population,
  above_100k, received_fortaseg,
  fortaseg_dose_real_2020_per_100_mxn_pc
)]
for (i in seq_len(nrow(security_meta))) {
  meta <- security_meta[i]
  wide <- data.table::dcast(
    fiscal_panel[, .(
      cvegeo,
      year,
      source_value = as.numeric(get(meta$source_variable))
    )],
    cvegeo ~ year,
    value.var = "source_value"
  )
  for (horizon in c("active_2019_2020", "post_2021_2024")) {
    years_horizon <- if (horizon == "active_2019_2020") 2019:2020 else 2021:2024
    z <- merge(design_2019, wide, by = "cvegeo", all.x = TRUE, sort = FALSE)
    outcome_matrix <- as.matrix(z[, as.character(years_horizon), with = FALSE])
    z[, outcome_value := rowMeans(outcome_matrix) - as.numeric(get("2018"))]
    z[, outcome_observed := as.numeric(is.finite(outcome_value))]
    z[, `:=`(
      domain = "security_outcome_confirmatory",
      outcome_id = meta$outcome_id,
      outcome_label = meta$outcome_label,
      outcome_family = meta$outcome_family,
      priority = meta$priority,
      outcome_unit = meta$outcome_unit,
      contrast_id = horizon,
      contrast_type = "average_change_from_2018",
      outcome_year = if (horizon == "active_2019_2020") 2020L else 2024L,
      reference_year = reference_security_year,
      period = horizon
    )]
    security_confirmatory_rows_list[[length(security_confirmatory_rows_list) + 1L]] <- z[, .(
      cvegeo, cve_ent, rule_year, design_id, design_role, running_population,
      above_100k, received_fortaseg,
      fortaseg_dose_real_2020_per_100_mxn_pc,
      domain, outcome_id, outcome_label, outcome_family, priority,
      outcome_unit, contrast_id, contrast_type, outcome_year,
      reference_year, period, outcome_value, outcome_observed
    )]
    fit <- rdrobust_tidy(
      z,
      "outcome_value",
      "reduced_form_threshold",
      "fixed_h30000",
      h = common_confirmatory_bandwidth,
      b = 1.5 * common_confirmatory_bandwidth
    )
    fit[, `:=`(
      outcome_id = meta$outcome_id,
      outcome_label = meta$outcome_label,
      outcome_family = meta$outcome_family,
      priority = meta$priority,
      contrast_id = horizon,
      contrast_type = "average_change_from_2018",
      outcome_year = if (horizon == "active_2019_2020") 2020L else 2024L,
      reference_year = reference_security_year,
      rule_year = 2019L
    )]
    security_confirmatory_estimates_list[[length(security_confirmatory_estimates_list) + 1L]] <- fit
    cluster_fit <- rdrobust_tidy(
      z,
      "outcome_value",
      "reduced_form_threshold",
      "fixed_h30000_cluster_state",
      h = common_confirmatory_bandwidth,
      b = 1.5 * common_confirmatory_bandwidth,
      cluster_col = "cve_ent"
    )
    cluster_fit[, `:=`(
      outcome_id = meta$outcome_id,
      outcome_label = meta$outcome_label,
      outcome_family = meta$outcome_family,
      priority = meta$priority,
      contrast_id = horizon,
      rule_year = 2019L
    )]
    security_confirmatory_cluster_list[[length(security_confirmatory_cluster_list) + 1L]] <- cluster_fit
    if (meta$priority == "primary") {
      for (d in donut_radii) {
        donut_fit <- rdrobust_tidy(
          z,
          "outcome_value",
          "reduced_form_threshold",
          paste0("fixed_h30000_donut", d),
          h = common_confirmatory_bandwidth,
          b = 1.5 * common_confirmatory_bandwidth,
          donut = d
        )
        donut_fit[, `:=`(
          outcome_id = meta$outcome_id,
          outcome_label = meta$outcome_label,
          outcome_family = meta$outcome_family,
          contrast_id = horizon,
          rule_year = 2019L
        )]
        security_donut_list[[length(security_donut_list) + 1L]] <- donut_fit
      }
    }
  }
}
security_confirmatory_rows <- data.table::rbindlist(
  security_confirmatory_rows_list,
  fill = TRUE
)
security_confirmatory <- data.table::rbindlist(
  security_confirmatory_estimates_list,
  fill = TRUE
)
security_confirmatory[
  priority == "primary" & status == "ok",
  p_value_holm_confirmatory := stats::p.adjust(p_value_robust, method = "holm")
]
security_confirmatory[
  priority != "primary" & status == "ok",
  p_value_holm_confirmatory := p_value_robust
]
security_confirmatory[, confirmatory_family := data.table::fifelse(
  priority == "primary",
  "security_primary_two_horizons_common_h30",
  paste0("security_secondary_", contrast_id, "_common_h30")
)]
security_confirmatory_cluster <- data.table::rbindlist(
  security_confirmatory_cluster_list,
  fill = TRUE
)
security_donut_sensitivity <- data.table::rbindlist(
  security_donut_list,
  fill = TRUE
)

mechanism_missingness[
  status == "constant_outcome",
  `:=`(p_value_holm_global_scan = 1, missingness_interpretation = "complete_constant_local_support")
]
mechanism_missingness[
  is.na(missingness_interpretation),
  missingness_interpretation := "estimated_observation_probability_discontinuity"
]
security_missingness[
  status == "constant_outcome",
  `:=`(p_value_holm_global_scan = 1, missingness_interpretation = "complete_constant_local_support")
]
security_missingness[
  is.na(missingness_interpretation),
  missingness_interpretation := "estimated_observation_probability_discontinuity"
]

cngmd_qa <- data.table::fread(
  file.path(processed_dir, "cngmd", "cngmd_security_mechanisms_qa.csv"),
  encoding = "UTF-8",
  showProgress = FALSE
)
cngmd_critical_high_failures <- cngmd_qa[
  severity %in% c("critical", "high") & !pass,
  .N
]
primary_mechanism_missingness_warnings <- mechanism_missingness[
  rule_year == 2019L & spec_id == "mserd" &
    status == "ok" & priority == "primary" &
    p_value_holm_global_scan < 0.05,
  .N
]
secondary_mechanism_missingness_warnings <- mechanism_missingness[
  rule_year == 2019L & spec_id == "mserd" &
    status == "ok" & priority != "primary" &
    p_value_holm_global_scan < 0.05,
  .N
]

design_status <- data.table::rbindlist(list(
  data.table::data.table(
    check_id = "outcome_blind_rd_gate",
    severity = "critical",
    status = "pass",
    evidence = gate$decision
  ),
  data.table::data.table(
    check_id = "cngmd_reproducible_builder_qa",
    severity = "critical",
    status = if (cngmd_critical_high_failures == 0L) "pass" else "fail",
    evidence = paste0(cngmd_critical_high_failures, " critical/high CNGMD QA failures")
  ),
  data.table::data.table(
    check_id = "same_threshold_policy_exclusion",
    severity = "critical_for_fortaseg_specific_claim",
    status = if (exclusion_cleared) "pass" else "not_cleared",
    evidence = exclusion_audit$primary_reporting_rule
  ),
  data.table::data.table(
    check_id = "primary_mechanism_observation_probability",
    severity = "warning",
    status = if (primary_mechanism_missingness_warnings == 0L) "pass" else "warn",
    evidence = paste0(
      primary_mechanism_missingness_warnings,
      " primary 2019 mechanism families/contrasts show Holm-adjusted missingness discontinuities"
    )
  ),
  data.table::data.table(
    check_id = "secondary_mechanism_measurement_warning",
    severity = "warning",
    status = if (secondary_mechanism_missingness_warnings == 0L) "pass" else "warn",
    evidence = paste0(
      secondary_mechanism_missingness_warnings,
      " secondary/exploratory CNGMD rows show global-scan Holm missingness discontinuities;",
      " PUES changes are excluded from the confirmatory family because the questionnaire changed."
    )
  ),
  data.table::data.table(
    check_id = "dynamic_treatment_trajectory",
    severity = "critical_for_wald_interpretation",
    status = "warn",
    evidence = paste(
      "The 2019/2020 scores are associated with multi-year FORTASEG histories;",
      "rule-year receipt and dose ratios are descriptive normalizations, not isolated annual LATEs or marginal dose effects."
    )
  ),
  data.table::data.table(
    check_id = "causal_reporting_hierarchy",
    severity = "critical",
    status = "pass",
    evidence = paste(
      "Reduced form is primary and identifies the local effect of crossing the population-policy threshold;",
      "receipt/dose Wald ratios are descriptive normalizations because both the treatment trajectory and",
      "same-threshold policy exclusion remain unresolved."
    )
  )
), fill = TRUE)

if (design_status[check_id %in% c(
  "outcome_blind_rd_gate", "cngmd_reproducible_builder_qa", "causal_reporting_hierarchy"
) & status == "fail", .N] > 0L) {
  stop("A critical RD-outcome construction check failed.", call. = FALSE)
}

significant_primary_results <- data.table::rbindlist(list(
  mechanism_confirmatory[
    status == "ok" & p_value_holm_confirmatory < 0.05,
    .(domain, outcome_id, outcome_label, outcome_family, contrast_id,
      outcome_year, reference_year, estimate_bias_corrected,
      std_error_robust, conf_low_robust, conf_high_robust,
      p_value_robust, p_value_holm = p_value_holm_confirmatory,
      effective_left, effective_right)
  ],
  security_confirmatory[
    priority == "primary" & status == "ok" & p_value_holm_confirmatory < 0.05,
    .(domain = "security_outcome_confirmatory", outcome_id, outcome_label,
      outcome_family, contrast_id,
      outcome_year, reference_year, estimate_bias_corrected,
      std_error_robust, conf_low_robust, conf_high_robust,
      p_value_robust, p_value_holm = p_value_holm_confirmatory,
      effective_left, effective_right)
  ]
), fill = TRUE)

write_model_input(
  data.table::rbindlist(list(
    mechanism_rows,
    security_rows,
    security_confirmatory_rows
  ), fill = TRUE),
  "rd_population_outcome_contrasts",
  csv = FALSE,
  parquet = TRUE
)
write_tabular(first_stage_results, "models/rd_threshold_treatment_first_stages")
write_tabular(dynamic_first_stage_results, "models/rd_threshold_dynamic_first_stages")
write_tabular(mechanism_estimates, "models/rd_cngmd_mechanism_estimates")
write_tabular(mechanism_missingness, "models/rd_cngmd_mechanism_missingness")
write_tabular(mechanism_confirmatory, "models/rd_cngmd_mechanism_confirmatory")
write_tabular(mechanism_cluster_sensitivity, "models/rd_cngmd_mechanism_cluster_state")
write_tabular(mechanism_donut_sensitivity, "models/rd_cngmd_mechanism_donut_sensitivity")
write_tabular(security_estimates, "models/rd_security_event_estimates")
write_tabular(security_missingness, "models/rd_security_event_missingness")
write_tabular(security_confirmatory, "models/rd_security_confirmatory")
write_tabular(security_confirmatory_cluster, "models/rd_security_confirmatory_cluster_state")
write_tabular(security_donut_sensitivity, "models/rd_security_donut_sensitivity")
write_tabular(significant_primary_results, "models/rd_significant_primary_results")
write_tabular(design_status, "models/rd_outcome_design_status")
write_build_manifest()

message(
  "RD/DiDC mechanisms and security outcomes complete. Primary significant reduced-form rows after Holm: ",
  nrow(significant_primary_results), "."
)
if (!exclusion_cleared) message(exclusion_audit$primary_reporting_rule)
