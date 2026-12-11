source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c(required_packages, "rdrobust"))
setup_processed_dirs()

# Temporal difference-in-discontinuities around the 2019 population score.
# The analysis plan was frozen before these post-2018 contrasts were built:
# Datos/metadata/rd_temporal_2019_preanalysis_plan.md
#
# This is a reduced-form diagnostic for the bundle of policies that changed at
# 100,000 inhabitants. It is not a municipality-level event study of actual
# transfers: the first FORTASEG tranche was staggered across April--June and no
# complete public transfer-date roster exists.

plan_path <- file.path(root, "Datos", "metadata", "rd_temporal_2019_preanalysis_plan.md")
if (!file.exists(plan_path)) stop("Missing frozen temporal pre-analysis plan.", call. = FALSE)

fixed_bandwidths <- c(20000, 30000, 50000)
confirmatory_bandwidth <- 30000
donut_radii <- c(500, 1000, 2500, 5000)
primary_analysis_years <- 2017:2019
# 2015--2016 are retained only to support explicitly post-hoc historical
# falsifications in script 54. They do not enter the frozen primary contrast.
analysis_years <- 2015:2019

read_processed_parquet <- function(relative_path) {
  path <- file.path(processed_dir, relative_path)
  if (!file.exists(path)) stop("Missing processed input: ", path, call. = FALSE)
  data.table::as.data.table(arrow::read_parquet(path))
}

finite_num <- function(x) is.finite(as.numeric(x))

rule <- read_model_input("fortaseg_population_rd_rule_year_panel.parquet")
rule <- rule[rule_year == 2019L, .(
  cvegeo = std_cvegeo_from_any(cvegeo),
  cve_ent = substr(std_cvegeo_from_any(cvegeo), 1L, 2L),
  rule_year = as.integer(rule_year),
  population_rule_2018 = as.numeric(population),
  running_population = as.numeric(running_population),
  above_100k = as.integer(above_100k),
  received_fortaseg_2019 = as.integer(received_fortaseg),
  fortaseg_amount_nominal_2019 = as.numeric(amount_nominal),
  population_source_id = as.character(population_source_id)
)]
data.table::setorder(rule, running_population, cvegeo)
if (nrow(rule) != 2457L || rule[, anyDuplicated(cvegeo)] > 0L ||
    rule[, any(!finite_num(population_rule_2018) | population_rule_2018 <= 0)]) {
  stop("Invalid 2019 population-rule universe.", call. = FALSE)
}

sesnsp <- read_processed_parquet(
  "sesnsp_crime/sesnsp_selected_outcomes_municipality_month.parquet"
)
sesnsp[, `:=`(
  cvegeo = std_cvegeo_from_any(cvegeo),
  year = as.integer(year),
  month = as.integer(month),
  reporting_blackout = as.logical(reporting_blackout)
)]
sesnsp <- sesnsp[year %in% analysis_years, .(
  cvegeo, year, month,
  sesnsp_homicide_raw = as.numeric(homicide_doloso),
  sesnsp_narcomenudeo_raw = as.numeric(narcomenudeo),
  sesnsp_total_crime_raw = as.numeric(total_reported_crimes),
  reporting_blackout
)]
if (sesnsp[, anyDuplicated(paste(cvegeo, year, month))] > 0L) {
  stop("SESNSP monthly selected outcomes are not unique.", call. = FALSE)
}

mortality <- read_processed_parquet(
  "inegi_mortality/homicides_by_occurrence_municipality_month.parquet"
)
mortality[, `:=`(
  cvegeo = std_cvegeo_from_any(cvegeo),
  year = as.integer(year),
  month = as.integer(month),
  inegi_homicide_raw = as.numeric(homicide_deaths)
)]
mortality <- mortality[year %in% analysis_years, .(
  cvegeo, year, month, inegi_homicide_raw
)]
if (mortality[, anyDuplicated(paste(cvegeo, year, month))] > 0L) {
  stop("INEGI monthly homicide outcomes are not unique.", call. = FALSE)
}

grid <- data.table::CJ(
  cvegeo = rule$cvegeo,
  year = as.integer(analysis_years),
  month = 1:12,
  unique = TRUE
)
monthly <- merge(grid, rule, by = "cvegeo", all.x = TRUE, sort = FALSE)
monthly <- merge(monthly, sesnsp, by = c("cvegeo", "year", "month"), all.x = TRUE, sort = FALSE)
monthly[, sesnsp_source_row := !is.na(sesnsp_total_crime_raw)]
monthly[, sesnsp_valid_month := sesnsp_source_row & !data.table::fcoalesce(reporting_blackout, FALSE)]
monthly[sesnsp_valid_month == FALSE, `:=`(
  sesnsp_homicide = NA_real_,
  sesnsp_narcomenudeo = NA_real_,
  sesnsp_total_crime = NA_real_
)]
monthly[sesnsp_valid_month == TRUE, `:=`(
  sesnsp_homicide = sesnsp_homicide_raw,
  sesnsp_narcomenudeo = sesnsp_narcomenudeo_raw,
  sesnsp_total_crime = sesnsp_total_crime_raw
)]
monthly <- merge(monthly, mortality, by = c("cvegeo", "year", "month"), all.x = TRUE, sort = FALSE)
monthly[, inegi_homicide := data.table::fcoalesce(inegi_homicide_raw, 0)]
monthly[, `:=`(
  quarter = as.integer((month - 1L) %/% 3L + 1L),
  halfyear = as.integer(ifelse(month <= 6L, 1L, 2L)),
  date = as.IDate(sprintf("%04d-%02d-01", year, month)),
  any_blackout_2017_2019 = cvegeo %in% unique(
    monthly[
      year %in% primary_analysis_years & sesnsp_source_row &
        data.table::fcoalesce(reporting_blackout, FALSE),
      cvegeo
    ]
  )
)]
monthly[, `:=`(
  inegi_homicide_rate_100k_period = inegi_homicide / population_rule_2018 * 100000,
  sesnsp_homicide_rate_100k_period = sesnsp_homicide / population_rule_2018 * 100000,
  sesnsp_total_crime_rate_100k_period = sesnsp_total_crime / population_rule_2018 * 100000,
  sesnsp_narcomenudeo_rate_100k_period = sesnsp_narcomenudeo / population_rule_2018 * 100000
)]
data.table::setorder(monthly, year, month, running_population, cvegeo)

period_summary <- function(dt, period_col, expected_months) {
  dt[, .(
    inegi_homicide = sum(inegi_homicide, na.rm = TRUE),
    sesnsp_period_valid = sum(sesnsp_valid_month) == expected_months,
    sesnsp_homicide = if (sum(sesnsp_valid_month) == expected_months) sum(sesnsp_homicide) else NA_real_,
    sesnsp_total_crime = if (sum(sesnsp_valid_month) == expected_months) sum(sesnsp_total_crime) else NA_real_,
    sesnsp_narcomenudeo = if (sum(sesnsp_valid_month) == expected_months) sum(sesnsp_narcomenudeo) else NA_real_,
    months_present = .N,
    any_blackout_2017_2019 = first(any_blackout_2017_2019),
    cve_ent = first(cve_ent),
    rule_year = first(rule_year),
    population_rule_2018 = first(population_rule_2018),
    running_population = first(running_population),
    above_100k = first(above_100k),
    received_fortaseg_2019 = first(received_fortaseg_2019),
    fortaseg_amount_nominal_2019 = first(fortaseg_amount_nominal_2019),
    population_source_id = first(population_source_id)
  ), by = c("cvegeo", "year", period_col)]
}

quarterly <- period_summary(monthly, "quarter", 3L)
halfyear <- period_summary(monthly, "halfyear", 6L)
for (dt_name in c("quarterly", "halfyear")) {
  dt <- get(dt_name)
  dt[, `:=`(
    inegi_homicide_rate_100k_period = inegi_homicide / population_rule_2018 * 100000,
    sesnsp_homicide_rate_100k_period = sesnsp_homicide / population_rule_2018 * 100000,
    sesnsp_total_crime_rate_100k_period = sesnsp_total_crime / population_rule_2018 * 100000,
    sesnsp_narcomenudeo_rate_100k_period = sesnsp_narcomenudeo / population_rule_2018 * 100000
  )]
  assign(dt_name, dt)
}

outcome_meta <- data.table::data.table(
  outcome_id = c(
    "inegi_homicide_occurrence",
    "sesnsp_intentional_homicide",
    "sesnsp_total_recorded_crime",
    "sesnsp_narcomenudeo"
  ),
  value_col = c(
    "inegi_homicide_rate_100k_period",
    "sesnsp_homicide_rate_100k_period",
    "sesnsp_total_crime_rate_100k_period",
    "sesnsp_narcomenudeo_rate_100k_period"
  ),
  outcome_label = c(
    "INEGI homicide deaths by municipality of occurrence",
    "SESNSP recorded intentional homicide",
    "SESNSP total recorded crime",
    "SESNSP recorded retail-drug offenses"
  ),
  outcome_family = c("hard_endpoint", "recorded_violence", "recorded_crime", "detection_reporting"),
  priority = c("primary", "primary", "exploratory", "exploratory")
)

to_long <- function(dt, period_col) {
  value_cols <- outcome_meta$value_col
  id_cols <- setdiff(names(dt), value_cols)
  out <- data.table::melt(
    dt,
    id.vars = id_cols,
    measure.vars = value_cols,
    variable.name = "value_col",
    value.name = "outcome_rate_100k_period",
    variable.factor = FALSE
  )
  out[, outcome_id := outcome_meta$outcome_id[match(value_col, outcome_meta$value_col)]]
  out[, outcome_label := outcome_meta$outcome_label[match(outcome_id, outcome_meta$outcome_id)]]
  out[, outcome_family := outcome_meta$outcome_family[match(outcome_id, outcome_meta$outcome_id)]]
  out[, priority := outcome_meta$priority[match(outcome_id, outcome_meta$outcome_id)]]
  data.table::setorderv(
    out,
    c("outcome_id", "year", period_col, "running_population", "cvegeo")
  )
  out[]
}

monthly_long <- to_long(monthly, "month")
quarterly_long <- to_long(quarterly, "quarter")
halfyear_long <- to_long(halfyear, "halfyear")

period_slice <- function(dt, year_value, period_col, period_value, value_name) {
  y <- as.integer(year_value)
  p <- as.integer(period_value)
  out <- dt[year == y & get(period_col) == p, .(
    cvegeo,
    value = as.numeric(outcome_rate_100k_period)
  )]
  data.table::setnames(out, "value", value_name)
  out
}

build_yoy_contrast <- function(dt, current_year, reference_year, period_col, period_value, contrast_id) {
  design <- unique(dt[, .(
    cvegeo, cve_ent, rule_year, population_rule_2018, running_population,
    above_100k, received_fortaseg_2019, fortaseg_amount_nominal_2019,
    population_source_id, any_blackout_2017_2019, outcome_id,
    outcome_label, outcome_family, priority
  )])
  current <- period_slice(dt, current_year, period_col, period_value, "value_current")
  reference <- period_slice(dt, reference_year, period_col, period_value, "value_reference")
  out <- merge(design, current, by = "cvegeo", all.x = TRUE, sort = FALSE)
  out <- merge(out, reference, by = "cvegeo", all.x = TRUE, sort = FALSE)
  out[, `:=`(
    outcome_value = value_current - value_reference,
    outcome_observed = as.integer(finite_num(value_current) & finite_num(value_reference)),
    contrast_id = contrast_id,
    contrast_type = "same_period_year_over_year_change",
    current_year = as.integer(current_year),
    reference_year = as.integer(reference_year),
    period_col = period_col,
    period_value = as.integer(period_value),
    baseline_period_value = NA_integer_,
    outcome_unit = "period count per 100,000 fixed rule-population residents"
  )]
  out[]
}

build_seasonal_contrast <- function(
  dt, current_year, reference_year, period_col, period_value,
  baseline_period_value, contrast_id
) {
  design <- unique(dt[, .(
    cvegeo, cve_ent, rule_year, population_rule_2018, running_population,
    above_100k, received_fortaseg_2019, fortaseg_amount_nominal_2019,
    population_source_id, any_blackout_2017_2019, outcome_id,
    outcome_label, outcome_family, priority
  )])
  current <- period_slice(dt, current_year, period_col, period_value, "value_current")
  current_base <- period_slice(dt, current_year, period_col, baseline_period_value, "value_current_base")
  reference <- period_slice(dt, reference_year, period_col, period_value, "value_reference")
  reference_base <- period_slice(dt, reference_year, period_col, baseline_period_value, "value_reference_base")
  out <- Reduce(
    function(x, y) merge(x, y, by = "cvegeo", all.x = TRUE, sort = FALSE),
    list(design, current, current_base, reference, reference_base)
  )
  out[, `:=`(
    outcome_value = (value_current - value_current_base) -
      (value_reference - value_reference_base),
    outcome_observed = as.integer(
      finite_num(value_current) & finite_num(value_current_base) &
        finite_num(value_reference) & finite_num(value_reference_base)
    ),
    contrast_id = contrast_id,
    contrast_type = "seasonal_change_difference_in_discontinuities",
    current_year = as.integer(current_year),
    reference_year = as.integer(reference_year),
    period_col = period_col,
    period_value = as.integer(period_value),
    baseline_period_value = as.integer(baseline_period_value),
    outcome_unit = "change in period count per 100,000 fixed rule-population residents"
  )]
  out[]
}

rdrobust_tidy <- function(
  dt, spec_id, h = confirmatory_bandwidth, donut = 0,
  cluster_state = FALSE, exclude_blackout_municipalities = FALSE
) {
  z <- data.table::copy(dt)
  if (exclude_blackout_municipalities) {
    z <- z[any_blackout_2017_2019 == FALSE]
  }
  z <- z[
    finite_num(running_population) & finite_num(outcome_value) &
      abs(running_population) >= donut
  ]
  if (nrow(z) < 20L || z[, uniqueN(running_population >= 0)] < 2L) {
    return(data.table::data.table(
      spec_id = spec_id, status = "insufficient_support", observations = nrow(z)
    ))
  }
  args <- list(
    y = as.numeric(z$outcome_value),
    x = as.numeric(z$running_population),
    c = 0,
    p = 1,
    q = 2,
    kernel = "triangular",
    vce = "nn",
    masspoints = "adjust",
    h = c(h, h),
    b = c(1.5 * h, 1.5 * h)
  )
  if (cluster_state) args$cluster <- as.integer(factor(z$cve_ent))
  fit <- tryCatch(do.call(rdrobust::rdrobust, args), error = function(e) e)
  if (inherits(fit, "error")) {
    return(data.table::data.table(
      spec_id = spec_id, status = "error", observations = nrow(z),
      error_message = conditionMessage(fit)
    ))
  }
  se <- as.numeric(fit$se[3, 1])
  data.table::data.table(
    spec_id = spec_id,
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
    std_error_robust = se,
    p_value_robust = as.numeric(fit$pv[3, 1]),
    conf_low_robust = as.numeric(fit$ci[3, 1]),
    conf_high_robust = as.numeric(fit$ci[3, 2]),
    mde_80pct_two_sided = (stats::qnorm(0.975) + stats::qnorm(0.80)) * se,
    donut = as.numeric(donut),
    clustered_by_state = cluster_state,
    clusters = if (cluster_state) {
      data.table::uniqueN(z[abs(running_population) <= h, cve_ent])
    } else {
      NA_integer_
    },
    exclude_blackout_municipalities = exclude_blackout_municipalities,
    kernel = as.character(fit$kernel),
    vce = as.character(fit$vce),
    masspoints = as.character(fit$masspoints),
    error_message = NA_character_
  )
}

estimate_contrast_rows <- function(rows, specs) {
  keys <- unique(rows[, .(
    outcome_id, outcome_label, outcome_family, priority,
    contrast_id, contrast_type, current_year, reference_year,
    period_col, period_value, baseline_period_value, outcome_unit
  )])
  out <- list()
  k <- 0L
  for (i in seq_len(nrow(keys))) {
    meta <- keys[i]
    z <- rows[
      outcome_id == meta$outcome_id & contrast_id == meta$contrast_id &
        current_year == meta$current_year & reference_year == meta$reference_year
    ]
    for (j in seq_len(nrow(specs))) {
      sp <- specs[j]
      fit <- rdrobust_tidy(
        z,
        spec_id = sp$spec_id,
        h = sp$bandwidth,
        donut = sp$donut,
        cluster_state = sp$cluster_state,
        exclude_blackout_municipalities = sp$exclude_blackout_municipalities
      )
      fit[, `:=`(
        outcome_id = meta$outcome_id,
        outcome_label = meta$outcome_label,
        outcome_family = meta$outcome_family,
        priority = meta$priority,
        contrast_id = meta$contrast_id,
        contrast_type = meta$contrast_type,
        current_year = meta$current_year,
        reference_year = meta$reference_year,
        period_col = meta$period_col,
        period_value = meta$period_value,
        baseline_period_value = meta$baseline_period_value,
        outcome_unit = meta$outcome_unit,
        causal_scope = paste(
          "Local reduced form for crossing the 100,000-person policy threshold;",
          "not a FORTASEG-specific LATE or marginal dose effect"
        )
      )]
      k <- k + 1L
      out[[k]] <- fit
    }
  }
  data.table::rbindlist(out, fill = TRUE)
}

main_spec <- data.table::data.table(
  spec_id = "fixed_h30000",
  bandwidth = confirmatory_bandwidth,
  donut = 0,
  cluster_state = FALSE,
  exclude_blackout_municipalities = FALSE
)

quarter_yoy_rows <- data.table::rbindlist(lapply(outcome_meta$outcome_id, function(oid) {
  data.table::rbindlist(lapply(1:4, function(q) {
    build_yoy_contrast(
      quarterly_long[outcome_id == oid], 2019L, 2018L,
      "quarter", q, paste0("q", q, "_2019_minus_2018")
    )
  }), fill = TRUE)
}), fill = TRUE)
quarter_yoy <- estimate_contrast_rows(quarter_yoy_rows, main_spec)
quarter_yoy[, p_value_holm_descriptive_scan := stats::p.adjust(p_value_robust, method = "holm")]

quarter_timing_rows <- data.table::rbindlist(lapply(outcome_meta$outcome_id, function(oid) {
  data.table::rbindlist(lapply(2:4, function(q) {
    build_seasonal_contrast(
      quarterly_long[outcome_id == oid], 2019L, 2018L,
      "quarter", q, 1L, paste0("q", q, "_minus_q1_net_2018")
    )
  }), fill = TRUE)
}), fill = TRUE)
quarter_timing <- estimate_contrast_rows(quarter_timing_rows, main_spec)
quarter_timing[, p_value_holm_descriptive_scan := stats::p.adjust(p_value_robust, method = "holm")]

confirmatory <- data.table::copy(quarter_timing[
  priority == "primary" & period_value == 2L & status == "ok"
])
confirmatory[, `:=`(
  confirmatory_family = "two_homicide_sources_q2_minus_q1_net_2018_h30",
  p_value_holm_confirmatory = stats::p.adjust(p_value_robust, method = "holm")
)]

pretransfer <- data.table::copy(quarter_yoy[
  priority == "primary" & period_value == 1L & status == "ok"
])
pretransfer[, `:=`(
  falsification_family = "two_homicide_sources_q1_2019_minus_q1_2018_h30",
  p_value_holm_falsification = stats::p.adjust(p_value_robust, method = "holm")
)]

placebo_rows <- data.table::rbindlist(lapply(
  outcome_meta[priority == "primary", outcome_id],
  function(oid) build_seasonal_contrast(
    quarterly_long[outcome_id == oid], 2018L, 2017L,
    "quarter", 2L, 1L, "placebo_q2_minus_q1_2018_net_2017"
  )
), fill = TRUE)
placebo <- estimate_contrast_rows(placebo_rows, main_spec)
placebo[, `:=`(
  falsification_family = "two_homicide_sources_pre_2019_q2_minus_q1_h30",
  p_value_holm_falsification = stats::p.adjust(p_value_robust, method = "holm")
)]

monthly_yoy_rows <- data.table::rbindlist(lapply(
  outcome_meta[priority == "primary", outcome_id],
  function(oid) data.table::rbindlist(lapply(1:12, function(m) {
    build_yoy_contrast(
      monthly_long[outcome_id == oid], 2019L, 2018L,
      "month", m, paste0("month_", sprintf("%02d", m), "_2019_minus_2018")
    )
  }), fill = TRUE)
), fill = TRUE)
monthly_yoy <- estimate_contrast_rows(monthly_yoy_rows, main_spec)
monthly_yoy[, p_value_holm_descriptive_scan := stats::p.adjust(p_value_robust, method = "holm")]

halfyear_rows <- data.table::rbindlist(lapply(outcome_meta$outcome_id, function(oid) {
  build_seasonal_contrast(
    halfyear_long[outcome_id == oid], 2019L, 2018L,
    "halfyear", 2L, 1L, "h2_minus_h1_2019_net_2018"
  )
}), fill = TRUE)
halfyear_estimates <- estimate_contrast_rows(halfyear_rows, main_spec)
halfyear_estimates[priority == "primary" & status == "ok",
                   p_value_holm_primary := stats::p.adjust(p_value_robust, method = "holm")]
halfyear_estimates[priority != "primary" & status == "ok",
                   p_value_holm_primary := p_value_robust]

sensitivity_specs <- data.table::rbindlist(list(
  data.table::data.table(
    spec_id = paste0("fixed_h", fixed_bandwidths),
    bandwidth = fixed_bandwidths,
    donut = 0,
    cluster_state = FALSE,
    exclude_blackout_municipalities = FALSE
  ),
  data.table::data.table(
    spec_id = "fixed_h30000_cluster_state",
    bandwidth = 30000,
    donut = 0,
    cluster_state = TRUE,
    exclude_blackout_municipalities = FALSE
  ),
  data.table::data.table(
    spec_id = paste0("fixed_h30000_donut", donut_radii),
    bandwidth = 30000,
    donut = donut_radii,
    cluster_state = FALSE,
    exclude_blackout_municipalities = FALSE
  ),
  data.table::data.table(
    spec_id = "fixed_h30000_exclude_sesnsp_blackout_municipalities",
    bandwidth = 30000,
    donut = 0,
    cluster_state = FALSE,
    exclude_blackout_municipalities = TRUE
  )
), fill = TRUE)
confirmatory_rows <- quarter_timing_rows[priority == "primary" & period_value == 2L]
sensitivity <- estimate_contrast_rows(confirmatory_rows, sensitivity_specs)

# Q4 is exploratory: both homicide series display a negative raw year-over-year
# discontinuity there, but Q4 combines both FORTASEG tranches, MNPJC
# instrumenting, and the November IPH-Movil launch. Preserve a complete
# sensitivity audit without promoting it to the confirmatory family.
q4_exploratory_rows <- quarter_yoy_rows[priority == "primary" & period_value == 4L]
q4_exploratory_sensitivity <- estimate_contrast_rows(
  q4_exploratory_rows,
  sensitivity_specs
)

mortality_records <- read_processed_parquet(
  "inegi_mortality/homicide_death_records_selected_fields.parquet"
)
mortality_records[, `:=`(
  cvegeo_occur = std_cvegeo_from_any(cvegeo_occur),
  anio_ocur_int = as.integer(anio_ocur_int),
  mes_ocurr_int = as.integer(mes_ocurr_int)
)]
local_ids_h30 <- rule[abs(running_population) <= 30000, cvegeo]
month_validity_local <- mortality_records[
  anio_ocur_int %in% primary_analysis_years & cvegeo_occur %in% local_ids_h30,
  .(
    homicide_records = .N,
    valid_occurrence_month_records = sum(mes_ocurr_int %in% 1:12),
    invalid_occurrence_month_records = sum(!(mes_ocurr_int %in% 1:12)),
    valid_occurrence_month_share = mean(mes_ocurr_int %in% 1:12)
  ),
  by = .(year = anio_ocur_int)
][order(year)]

blackout_audit <- monthly[
  year %in% primary_analysis_years & abs(running_population) <= 30000 & sesnsp_source_row &
    data.table::fcoalesce(reporting_blackout, FALSE),
  .(
    blackout_municipality_months = .N,
    municipalities = uniqueN(cvegeo),
    below_cutoff = sum(running_population < 0),
    above_cutoff = sum(running_population >= 0),
    inegi_homicides_during_blackouts = sum(inegi_homicide, na.rm = TRUE)
  ),
  by = year
]

timing_audit <- data.table::data.table(
  sequence = 1:8,
  date_or_window = c(
    "15 February 2019", "15 March 2019", "April-June 2019",
    "28 June 2019", "1-12 July 2019", "July-September 2019",
    "8/17 July 2019", "12 November 2019"
  ),
  event = c(
    "FORTASEG rules, beneficiary list, and allocations published",
    "Deadline for agreements and technical annexes",
    "Staggered first FORTASEG transfers (70 percent)",
    "Performance/spending cutoff for access to second tranche",
    "Application window for second FORTASEG tranche",
    "Staggered second FORTASEG transfers (up to 30 percent)",
    "MNPJC approved by CNSP / agreement published in DOF",
    "IPH-Movil public launch in 15 pilot municipalities"
  ),
  identification_role = c(
    "assignment announced", "pre-transfer administration", "Q2 exposure window; no common onset",
    "post-treatment compliance condition", "endogenous application timing",
    "Q3 exposure mixed with MNPJC instrumenting", "normative milestone, not common implementation onset",
    "Q4 reporting pilot; exclude pilot municipalities when roster can be linked"
  ),
  source_url = c(
    "https://sidof.segob.gob.mx/notas/docFuente/5550497",
    "https://sidof.segob.gob.mx/notas/docFuente/5550497",
    "https://www.asf.gob.mx/Trans/Informes/IR2019c/Documentos/Auditorias/2019_0089_a.pdf",
    "https://secretariadoejecutivo.gob.mx/fasp-fortaseg-2019/fortaseg/Metodologia_2da_Ministracion_FORTASEG_2019.pdf",
    "https://secretariadoejecutivo.gob.mx/fasp-fortaseg-2019/fortaseg/Metodologia_2da_Ministracion_FORTASEG_2019.pdf",
    "https://www.asf.gob.mx/Trans/Informes/IR2019c/Documentos/Auditorias/2019_0089_a.pdf",
    "https://sidof.segob.gob.mx/notas/docFuente/5565946",
    "https://www.gob.mx/sspc/prensa/el-informe-policial-homologado-movil-permitira-contar-con-estadisticas-confiables-sobre-incidencia-criminal-alfonso-durazo"
  )
)

iph_movil_pilot_2019 <- data.table::data.table(
  cvegeo = c(
    "08019", "08021", "08037", "26030", "03008",
    "25006", "14067", "20413", "07078", "23005",
    "21114", "15058", "11003", "11020", "19021"
  ),
  pilot_place = c(
    "Chihuahua", "Delicias", "Juarez", "Hermosillo", "Los Cabos",
    "Culiacan", "Puerto Vallarta", "Santa Maria Huatulco",
    "San Cristobal de las Casas", "Benito Juarez", "Puebla",
    "Nezahualcoyotl", "San Miguel de Allende", "Leon", "General Escobedo"
  ),
  launch_date = as.IDate("2019-11-12"),
  source_url = paste0(
    "https://www.gob.mx/sspc/prensa/",
    "el-informe-policial-homologado-movil-permitira-contar-con-estadisticas-confiables-sobre-incidencia-criminal-alfonso-durazo"
  )
)
iph_movil_pilot_2019 <- merge(
  iph_movil_pilot_2019,
  rule[, .(cvegeo, population_rule_2018, running_population, above_100k)],
  by = "cvegeo",
  all.x = TRUE,
  sort = FALSE
)
iph_movil_pilot_2019[, within_h30 := abs(running_population) <= 30000]

sign_same <- function(a, b) {
  finite_num(a) && finite_num(b) && sign(a) == sign(b) && sign(a) != 0
}
quality_checks <- data.table::data.table(
  check_id = character(), severity = character(), passed = logical(), detail = character()
)
add_check <- function(check_id, severity, passed, detail) {
  quality_checks <<- data.table::rbindlist(list(
    quality_checks,
    data.table::data.table(
      check_id = check_id,
      severity = severity,
      passed = isTRUE(passed),
      detail = as.character(detail)
    )
  ))
}

add_check("frozen_preanalysis_plan", "critical", file.exists(plan_path), plan_path)
add_check(
  "monthly_panel_unique_complete_grid", "critical",
  nrow(monthly) == nrow(rule) * length(analysis_years) * 12L &&
    monthly[, anyDuplicated(paste(cvegeo, year, month))] == 0L,
  paste0("rows=", nrow(monthly), "; expected=", nrow(rule) * length(analysis_years) * 12L)
)
add_check(
  "sesnsp_source_rows_present_2017_2019", "critical",
  monthly[year %in% primary_analysis_years, all(sesnsp_source_row)],
  paste0(
    "missing source rows 2017-2019=",
    monthly[year %in% primary_analysis_years & sesnsp_source_row == FALSE, .N]
  )
)
add_check(
  "inegi_local_valid_month_share_at_least_99pct", "critical",
  nrow(month_validity_local) == length(primary_analysis_years) &&
    all(month_validity_local$valid_occurrence_month_share >= 0.99),
  paste(
    month_validity_local[, paste0(year, "=", round(valid_occurrence_month_share, 5))],
    collapse = "; "
  )
)
add_check(
  "confirmatory_effective_support", "critical",
  nrow(confirmatory) == 2L &&
    all(confirmatory$effective_left >= 20L) && all(confirmatory$effective_right >= 20L),
  paste(
    confirmatory[, paste0(outcome_id, "=", effective_left, "/", effective_right)],
    collapse = "; "
  )
)
add_check(
  "sesnsp_blackouts_not_coded_as_zero", "critical",
  monthly[sesnsp_valid_month == FALSE, all(is.na(sesnsp_homicide))],
  paste0(
    "blackout months in h30/2017-2019=",
    monthly[abs(running_population) <= 30000 & data.table::fcoalesce(reporting_blackout, FALSE), .N]
  )
)
add_check(
  "pretransfer_negative_control", "interpretive_gate",
  !any(pretransfer$p_value_holm_falsification < 0.05, na.rm = TRUE),
  paste(
    pretransfer[, paste0(outcome_id, ": pHolm=", round(p_value_holm_falsification, 4))],
    collapse = "; "
  )
)
add_check(
  "pre_2019_seasonal_placebo", "interpretive_gate",
  !any(placebo$p_value_holm_falsification < 0.05, na.rm = TRUE),
  paste(
    placebo[, paste0(outcome_id, ": pHolm=", round(p_value_holm_falsification, 4))],
    collapse = "; "
  )
)

confirmatory_signal <- nrow(confirmatory) == 2L &&
  any(confirmatory$p_value_holm_confirmatory < 0.05, na.rm = TRUE)
same_homicide_sign <- nrow(confirmatory) == 2L &&
  sign_same(confirmatory$estimate_bias_corrected[1], confirmatory$estimate_bias_corrected[2])
signal_ids <- confirmatory[p_value_holm_confirmatory < 0.05, outcome_id]
robustness_gate <- if (!length(signal_ids)) {
  FALSE
} else {
  all(vapply(signal_ids, function(oid) {
    main_est <- confirmatory[outcome_id == oid, estimate_bias_corrected][1]
    cluster_est <- sensitivity[
      outcome_id == oid & spec_id == "fixed_h30000_cluster_state" & status == "ok",
      estimate_bias_corrected
    ][1]
    donut_est <- sensitivity[
      outcome_id == oid & grepl("donut", spec_id) & status == "ok",
      estimate_bias_corrected
    ]
    sign_same(main_est, cluster_est) && sum(sign(donut_est) == sign(main_est)) >= 3L
  }, logical(1)))
}
add_check(
  "confirmatory_holm_signal", "signal_gate", confirmatory_signal,
  paste(
    confirmatory[, paste0(
      outcome_id, ": est=", round(estimate_bias_corrected, 3),
      ", p=", round(p_value_robust, 4),
      ", pHolm=", round(p_value_holm_confirmatory, 4)
    )],
    collapse = "; "
  )
)
add_check(
  "same_sign_across_homicide_sources", "signal_gate", same_homicide_sign,
  paste(confirmatory[, paste0(outcome_id, "=", round(estimate_bias_corrected, 3))], collapse = "; ")
)
add_check(
  "signal_direction_robust_to_cluster_and_donuts", "signal_gate", robustness_gate,
  if (length(signal_ids)) paste(signal_ids, collapse = "; ") else "No Holm-significant confirmatory outcome"
)
add_check(
  "common_municipal_transfer_onset_available", "causal_scope_gate", FALSE,
  "ASF reports first transfers across April-June and second transfers across July-September; no public exact-date roster for all 252 beneficiaries"
)
add_check(
  "same_threshold_cotreatments_excluded", "causal_scope_gate", FALSE,
  "MNPJC/PUMOT and other population-threshold policies remain unresolved; July is a normative milestone, not a common implementation date"
)
add_check(
  "federal_iph_movil_pilot_overlap_h30", "scope_diagnostic",
  iph_movil_pilot_2019[within_h30 == TRUE, .N] == 0L,
  paste0(
    "Official 12 November pilot roster overlap within h30=",
    iph_movil_pilot_2019[within_h30 == TRUE, .N], "/", nrow(iph_movil_pilot_2019),
    "; this rules out that named pilot, not unobserved MNPJC implementation"
  )
)

critical_failure <- quality_checks[severity == "critical" & !passed, .N] > 0L
pretrend_failure <- quality_checks[
  check_id %in% c("pretransfer_negative_control", "pre_2019_seasonal_placebo") & !passed,
  .N
] > 0L
status_value <- data.table::fcase(
  critical_failure, "blocked_data_quality",
  pretrend_failure, "falsification_failed",
  !confirmatory_signal, "no_confirmatory_q2_signal",
  !same_homicide_sign, "inconsistent_homicide_sources",
  !robustness_gate, "signal_not_robust",
  default = "temporal_signal_threshold_bundle_only"
)
temporal_status <- data.table::data.table(
  status = status_value,
  data_quality_gate = if (critical_failure) "fail" else "pass",
  pretransfer_and_placebo_gate = if (pretrend_failure) "fail" else "pass",
  confirmatory_signal_gate = if (confirmatory_signal) "pass" else "fail",
  cross_source_sign_gate = if (same_homicide_sign) "pass" else "fail",
  robustness_direction_gate = if (robustness_gate) "pass" else "fail",
  common_transfer_onset_available = FALSE,
  fortaseg_specific_identification = "not_cleared",
  official_iph_movil_pilot_overlap_h30 = iph_movil_pilot_2019[within_h30 == TRUE, .N],
  causal_estimand = "local reduced-form change from crossing the 100,000-person policy threshold",
  primary_contrast = "(Q2 2019 - Q1 2019) - (Q2 2018 - Q1 2018)",
  interpretation = data.table::fcase(
    status_value == "temporal_signal_threshold_bundle_only",
    "Timing is compatible with the policy-threshold bundle after first FORTASEG transfers, but cannot isolate FORTASEG.",
    status_value == "no_confirmatory_q2_signal",
    "Quarterly data do not detect a replicated Q2 timing signal in the two homicide sources.",
    status_value == "falsification_failed",
    "A pretransfer or pre-2019 discontinuity prevents interpreting Q2 as a new 2019 timing break.",
    status_value == "blocked_data_quality",
    "A critical data/support gate failed.",
    default = "A signal appears in the primary contrast but fails cross-source or robustness requirements."
  )
)

write_model_input(
  monthly[, .(
    cvegeo, cve_ent, year, month, quarter, halfyear, date,
    population_rule_2018, running_population, above_100k,
    received_fortaseg_2019, fortaseg_amount_nominal_2019,
    population_source_id, inegi_homicide,
    sesnsp_homicide_raw, sesnsp_homicide,
    sesnsp_total_crime_raw, sesnsp_total_crime,
    sesnsp_narcomenudeo_raw, sesnsp_narcomenudeo,
    sesnsp_source_row, reporting_blackout, sesnsp_valid_month,
    any_blackout_2017_2019
  )],
  "rd_temporal_2019_monthly_panel",
  csv = FALSE,
  parquet = TRUE
)
write_model_input(
  quarter_timing_rows,
  "rd_temporal_2019_quarter_contrasts",
  csv = FALSE,
  parquet = TRUE
)
write_model_input(
  quarter_yoy_rows,
  "rd_temporal_2019_quarter_yoy_contrasts",
  csv = FALSE,
  parquet = TRUE
)
write_tabular(quarter_yoy, "models/rd_temporal_2019_quarter_yoy")
write_tabular(quarter_timing, "models/rd_temporal_2019_quarter_timing")
write_tabular(confirmatory, "models/rd_temporal_2019_confirmatory")
write_tabular(pretransfer, "models/rd_temporal_2019_pretransfer_negative_control")
write_tabular(placebo, "models/rd_temporal_2019_placebo")
write_tabular(monthly_yoy, "models/rd_temporal_2019_monthly_yoy")
write_tabular(halfyear_estimates, "models/rd_temporal_2019_halfyear_timing")
write_tabular(sensitivity, "models/rd_temporal_2019_sensitivity")
write_tabular(
  q4_exploratory_sensitivity,
  "models/rd_temporal_2019_q4_exploratory_sensitivity"
)
write_tabular(month_validity_local, "diagnostics/rd_temporal_2019_inegi_month_validity")
write_tabular(blackout_audit, "diagnostics/rd_temporal_2019_sesnsp_blackouts")
write_tabular(timing_audit, "metadata/rd_temporal_2019_timing_audit")
write_tabular(
  iph_movil_pilot_2019,
  "policy_confounders/iph_movil_pilot_2019_roster"
)
write_tabular(quality_checks, "diagnostics/rd_temporal_2019_quality_checks")
write_tabular(temporal_status, "models/rd_temporal_2019_status")
write_build_manifest()

message(
  "Temporal 2019 RD diagnostics complete. Status: ", temporal_status$status,
  ". Confirmatory estimates: ",
  paste(
    confirmatory[, paste0(
      outcome_id, "=", round(estimate_bias_corrected, 3),
      " (Holm p=", round(p_value_holm_confirmatory, 4), ")"
    )],
    collapse = "; "
  )
)
