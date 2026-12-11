source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
load_required_packages()
setup_processed_dirs()

read_processed_parquet <- function(relative_path) {
  data.table::as.data.table(arrow::read_parquet(file.path(processed_dir, relative_path)))
}

as_int_key <- function(x) suppressWarnings(as.integer(x))

deflate_cols <- function(dt, cols, deflators) {
  dt <- merge(dt, deflators[, .(year, deflator_to_2020)], by = "year", all.x = TRUE)
  for (col in cols) {
    if (col %in% names(dt)) {
      dt[, paste0(col, "_real_2020") := as.numeric(get(col)) * deflator_to_2020]
    }
  }
  dt[, deflator_to_2020 := NULL]
  dt
}

add_per_capita <- function(dt, cols, population_col = "population") {
  for (col in cols) {
    if (col %in% names(dt)) {
      pc_col <- paste0(col, "_pc")
      log_col <- paste0("log1p_", col, "_pc")
      dt[, (pc_col) := data.table::fifelse(
        !is.na(get(population_col)) & get(population_col) > 0,
        as.numeric(get(col)) / as.numeric(get(population_col)),
        NA_real_
      )]
      dt[, (log_col) := log1p(get(pc_col))]
    }
  }
  dt
}

add_rate <- function(dt, cols, population_col = "population") {
  for (col in cols) {
    if (col %in% names(dt)) {
      dt[, paste0(col, "_rate_100k") := data.table::fifelse(
        !is.na(get(population_col)) & get(population_col) > 0,
        as.numeric(get(col)) / as.numeric(get(population_col)) * 100000,
        NA_real_
      )]
    }
  }
  dt
}

safe_pct <- function(num, den) {
  num <- as.numeric(num)
  den <- as.numeric(den)
  data.table::fifelse(!is.na(den) & den > 0, 100 * num / den, NA_real_)
}

safe_rate_mean <- function(x) {
  x <- as.numeric(x)
  if (all(is.na(x))) return(NA_real_)
  mean(x, na.rm = TRUE)
}

summarize_sesnsp_measurement <- function(dt, sample_id, sample_label) {
  audit <- data.table::copy(dt)
  audit[, audit_period := data.table::fcase(
    year >= 2015 & year <= 2020, "2015--2020",
    year >= 2021 & year <= 2025, "2021--2025",
    default = NA_character_
  )]
  audit <- audit[!is.na(audit_period) & !is.na(sesnsp_total_reported_crimes)]
  audit[, .(
    sample_id = sample_id,
    sample_label = sample_label,
    crime_observed_municipality_years = .N,
    municipalities = data.table::uniqueN(cvegeo),
    zero_retail_drug_share_pp = safe_pct(sum(sesnsp_narcomenudeo == 0, na.rm = TRUE), .N),
    mean_retail_drug_rate_100k = safe_rate_mean(sesnsp_narcomenudeo_rate_100k),
    positive_retail_drug_median_rate_100k = {
      positive <- sesnsp_narcomenudeo_rate_100k[sesnsp_narcomenudeo > 0]
      if (length(positive)) stats::median(positive, na.rm = TRUE) else NA_real_
    },
    retail_drug_records = sum(sesnsp_narcomenudeo, na.rm = TRUE),
    total_reported_records = sum(sesnsp_total_reported_crimes, na.rm = TRUE)
  ), by = audit_period][order(sample_id, audit_period)]
}

deflators <- read_processed_parquet("deflators/inpc_annual_deflator_2020.parquet")

crosswalk <- read_processed_parquet("crosswalks/municipalities_2020_inegi.parquet")
crosswalk[, `:=`(
  cvegeo = as_int_key(cvegeo),
  cve_ent = as_int_key(cve_ent),
  cve_mun = as_int_key(cve_mun)
)]
crosswalk <- crosswalk[, .(
  cvegeo, cve_ent, cve_mun, state_name, state_abbrev, municipality_name,
  municipality_key, state_key, pop_2020
)]

years <- data.table::data.table(year = 2015:2025)
crosswalk[, cross_join_key := 1L]
years[, cross_join_key := 1L]
panel <- merge(crosswalk, years, by = "cross_join_key", allow.cartesian = TRUE)
panel[, cross_join_key := NULL]
crosswalk[, cross_join_key := NULL]
data.table::setorder(panel, cvegeo, year)

population <- read_processed_parquet("conapo/population_municipality_year_2015_2025.parquet")
population[, `:=`(cvegeo = as_int_key(cvegeo), year = as_int_key(year))]
population <- population[, .(cvegeo, year, pob_total)]
panel <- merge(panel, population, by = c("cvegeo", "year"), all.x = TRUE)
panel[, population := data.table::fifelse(!is.na(pob_total), as.numeric(pob_total), as.numeric(pop_2020))]
panel[, population_source := data.table::fifelse(!is.na(pob_total), "conapo_projection", "inegi_2020_fallback")]

marginalization <- read_processed_parquet("conapo/marginalization_municipality_year.parquet")
marginalization[, `:=`(cvegeo = as_int_key(cvegeo), year = as_int_key(year))]
panel <- merge(
  panel,
  marginalization[, .(cvegeo, year, marginalization_index, marginalization_grade, marginalization_index_normalized)],
  by = c("cvegeo", "year"),
  all.x = TRUE
)
marginalization_2020 <- marginalization[year == 2020, .(
  cvegeo,
  marginalization_index_2020 = marginalization_index,
  marginalization_grade_2020 = marginalization_grade,
  marginalization_index_normalized_2020 = marginalization_index_normalized
)]
panel <- merge(panel, marginalization_2020, by = "cvegeo", all.x = TRUE)

fortaseg <- read_processed_parquet("fortaseg/fortaseg_allocations_municipality_year.parquet")
fortaseg[, `:=`(cvegeo = as_int_key(cvegeo), year = as_int_key(year))]
for (col in c("coparticipation_required_nominal", "fortaseg_plus_required_match_nominal")) {
  if (!col %in% names(fortaseg)) fortaseg[, (col) := NA_real_]
}
for (col in c("coparticipation_rule", "coparticipation_observed_status")) {
  if (!col %in% names(fortaseg)) fortaseg[, (col) := NA_character_]
}
fortaseg_annual <- fortaseg[, .(
  fortaseg_amount_nominal = sum(as.numeric(amount_nominal), na.rm = TRUE),
  fortaseg_coparticipation_required_nominal = sum(as.numeric(coparticipation_required_nominal), na.rm = TRUE),
  fortaseg_plus_required_match_nominal = sum(as.numeric(fortaseg_plus_required_match_nominal), na.rm = TRUE),
  fortaseg_records = .N,
  fortaseg_amount_types = paste(sort(unique(amount_type)), collapse = "; "),
  fortaseg_coparticipation_rule = paste(sort(unique(na.omit(coparticipation_rule))), collapse = "; "),
  fortaseg_coparticipation_observed_status = paste(sort(unique(na.omit(coparticipation_observed_status))), collapse = "; ")
), by = .(cvegeo, year)]
fortaseg_annual <- deflate_cols(
  fortaseg_annual,
  c(
    "fortaseg_amount_nominal",
    "fortaseg_coparticipation_required_nominal",
    "fortaseg_plus_required_match_nominal"
  ),
  deflators
)
panel <- merge(panel, fortaseg_annual, by = c("cvegeo", "year"), all.x = TRUE)
panel[is.na(fortaseg_amount_nominal), `:=`(
  fortaseg_amount_nominal = 0,
  fortaseg_amount_nominal_real_2020 = 0,
  fortaseg_coparticipation_required_nominal = 0,
  fortaseg_coparticipation_required_nominal_real_2020 = 0,
  fortaseg_plus_required_match_nominal = 0,
  fortaseg_plus_required_match_nominal_real_2020 = 0,
  fortaseg_records = 0L,
  fortaseg_amount_types = NA_character_,
  fortaseg_coparticipation_rule = NA_character_,
  fortaseg_coparticipation_observed_status = NA_character_
)]

efipem <- read_processed_parquet("efipem/efipem_municipal_annual_summary_2015_onward.parquet")
efipem[, `:=`(cvegeo = as_int_key(cvegeo), year = as_int_key(year))]

efipem_long <- read_processed_parquet("efipem/efipem_municipal_annual_long_2015_onward.parquet")
efipem_long[, `:=`(cvegeo = as_int_key(cvegeo), year = as_int_key(year))]
own_source_keys <- c(
  "impuestos", "derechos", "productos", "aprovechamientos",
  "contribuciones mejoras", "cuotas y aportaciones seguridad social"
)
federal_transfer_keys <- c("participaciones federales", "aportaciones federales y estatales")
efipem_revenue_components <- efipem_long[topic == "Ingresos" & category == "Capítulo", .(
  own_source_revenue = sum(as.numeric(value_nominal[description_key %in% own_source_keys]), na.rm = TRUE),
  federal_transfer_chapter_revenue = sum(as.numeric(value_nominal[description_key %in% federal_transfer_keys]), na.rm = TRUE),
  tax_revenue = sum(as.numeric(value_nominal[description_key == "impuestos"]), na.rm = TRUE),
  rights_revenue = sum(as.numeric(value_nominal[description_key == "derechos"]), na.rm = TRUE),
  products_revenue = sum(as.numeric(value_nominal[description_key == "productos"]), na.rm = TRUE),
  aprovechamientos_revenue = sum(as.numeric(value_nominal[description_key == "aprovechamientos"]), na.rm = TRUE)
), by = .(cvegeo, year)]

efipem <- merge(efipem, efipem_revenue_components, by = c("cvegeo", "year"), all.x = TRUE)
efipem_money_cols <- c(
  "total_revenue", "total_expenditure", "security_keyword_expenditure",
  "federal_transfer_keyword_revenue", "own_source_revenue",
  "federal_transfer_chapter_revenue", "tax_revenue", "rights_revenue",
  "products_revenue", "aprovechamientos_revenue"
)
efipem <- deflate_cols(efipem, efipem_money_cols, deflators)
panel <- merge(panel, efipem, by = c("cvegeo", "year"), all.x = TRUE, suffixes = c("", "_efipem"))

fortamun <- read_processed_parquet("ramo33_fortamun/fortamun_municipality_year.parquet")
fortamun[, `:=`(cvegeo = as_int_key(cvegeo), year = as_int_key(year))]
fortamun <- deflate_cols(
  fortamun,
  c("monto_aprobado", "monto_modificado", "monto_recaudado", "monto_comprometido", "monto_devengado", "monto_ejercido", "monto_pagado"),
  deflators
)
fortamun <- fortamun[, .(
  cvegeo, year,
  fortamun_monto_aprobado = monto_aprobado,
  fortamun_monto_pagado = monto_pagado,
  fortamun_monto_aprobado_real_2020 = monto_aprobado_real_2020,
  fortamun_monto_pagado_real_2020 = monto_pagado_real_2020,
  fortamun_records = records
)]
panel <- merge(panel, fortamun, by = c("cvegeo", "year"), all.x = TRUE)

sesnsp <- read_processed_parquet("sesnsp_crime/sesnsp_selected_outcomes_municipality_year.parquet")
sesnsp[, `:=`(cvegeo = as_int_key(cvegeo), year = as_int_key(year))]
sesnsp <- sesnsp[, .(
  cvegeo, year,
  sesnsp_homicide_doloso = homicide_doloso,
  sesnsp_homicide_culposo = homicide_culposo,
  sesnsp_femicide = femicide,
  sesnsp_narcomenudeo = narcomenudeo,
  sesnsp_extortion = extortion,
  sesnsp_kidnapping = kidnapping,
  sesnsp_vehicle_theft = vehicle_theft,
  sesnsp_business_robbery = business_robbery,
  sesnsp_total_reported_crimes = total_reported_crimes
)]
panel <- merge(panel, sesnsp, by = c("cvegeo", "year"), all.x = TRUE)

sesnsp_excluded <- read_processed_parquet("sesnsp_crime/sesnsp_nonmunicipal_selected_outcomes_excluded.parquet")
sesnsp_excluded[, year := as_int_key(year)]

homicides_occurrence <- read_processed_parquet("inegi_mortality/homicides_by_occurrence_municipality_year.parquet")
homicides_occurrence[, `:=`(cvegeo = as_int_key(cvegeo), year = as_int_key(year))]
homicides_occurrence <- homicides_occurrence[, .(
  homicide_occurrence_deaths = sum(homicide_deaths, na.rm = TRUE)
), by = .(cvegeo, year)]
panel <- merge(panel, homicides_occurrence, by = c("cvegeo", "year"), all.x = TRUE)

homicides_residence <- read_processed_parquet("inegi_mortality/homicides_by_residence_municipality_year.parquet")
homicides_residence[, `:=`(cvegeo = as_int_key(cvegeo), year = as_int_key(year))]
homicides_residence <- homicides_residence[, .(
  homicide_residence_deaths = sum(homicide_deaths, na.rm = TRUE)
), by = .(cvegeo, year)]
panel <- merge(panel, homicides_residence, by = c("cvegeo", "year"), all.x = TRUE)

homicides_registration <- read_processed_parquet("inegi_mortality/homicides_by_registration_municipality_year.parquet")
homicides_registration[, `:=`(cvegeo = as_int_key(cvegeo), year = as_int_key(registration_year))]
homicides_registration <- homicides_registration[, .(
  homicide_registration_deaths = sum(homicide_deaths, na.rm = TRUE)
), by = .(cvegeo, year)]
panel <- merge(panel, homicides_registration, by = c("cvegeo", "year"), all.x = TRUE)

death_cols <- c("homicide_occurrence_deaths", "homicide_residence_deaths", "homicide_registration_deaths")
for (col in death_cols) {
  panel[year >= 2015 & year <= 2024 & is.na(get(col)), (col) := 0L]
}

pre_years <- 2016:2020
fortaseg_pre <- fortaseg_annual[year %in% pre_years, .(
  fortaseg_2016_2020_nominal = sum(fortaseg_amount_nominal, na.rm = TRUE),
  fortaseg_2016_2020_real_2020 = sum(fortaseg_amount_nominal_real_2020, na.rm = TRUE),
  fortaseg_years_received_2016_2020 = sum(fortaseg_amount_nominal > 0, na.rm = TRUE),
  fortaseg_first_year = suppressWarnings(min(year[fortaseg_amount_nominal > 0], na.rm = TRUE)),
  fortaseg_last_year = suppressWarnings(max(year[fortaseg_amount_nominal > 0], na.rm = TRUE))
), by = cvegeo]
fortaseg_pre[!is.finite(fortaseg_first_year), fortaseg_first_year := NA_integer_]
fortaseg_pre[!is.finite(fortaseg_last_year), fortaseg_last_year := NA_integer_]

revenue_pre <- efipem[year %in% pre_years, .(
  revenue_2016_2020_nominal = sum(as.numeric(total_revenue), na.rm = TRUE),
  revenue_2016_2020_real_2020 = sum(as.numeric(total_revenue_real_2020), na.rm = TRUE),
  revenue_years_observed_2016_2020 = sum(!is.na(total_revenue_real_2020)),
  security_expenditure_2016_2020_real_2020 = sum(as.numeric(security_keyword_expenditure_real_2020), na.rm = TRUE)
), by = cvegeo]

population_pre <- population[year %in% pre_years, .(
  population_mean_2016_2020 = mean(as.numeric(pob_total), na.rm = TRUE),
  population_years_observed_2016_2020 = sum(!is.na(pob_total))
), by = cvegeo]
population_pre[!is.finite(population_mean_2016_2020), population_mean_2016_2020 := NA_real_]

annual_exposure_source <- panel[year %in% pre_years, .(
  cvegeo,
  year,
  fortaseg_amount_nominal_real_2020 = as.numeric(fortaseg_amount_nominal_real_2020),
  total_revenue_real_2020 = as.numeric(total_revenue_real_2020)
)]
annual_exposure_source[is.na(fortaseg_amount_nominal_real_2020), fortaseg_amount_nominal_real_2020 := 0]
annual_exposure_source[, total_revenue_ex_fortaseg_real_2020 := data.table::fifelse(
  !is.na(total_revenue_real_2020),
  pmax(total_revenue_real_2020 - fortaseg_amount_nominal_real_2020, 0),
  NA_real_
)]
annual_exposure_source[, dep_fortaseg_revenue_annual := data.table::fcase(
  fortaseg_amount_nominal_real_2020 <= 0, 0,
  fortaseg_amount_nominal_real_2020 > 0 &
    !is.na(total_revenue_real_2020) &
    total_revenue_real_2020 > 0,
  fortaseg_amount_nominal_real_2020 / total_revenue_real_2020,
  default = NA_real_
)]
annual_mean_exposure <- annual_exposure_source[, .(
  dep_fortaseg_revenue_annual_mean = mean(dep_fortaseg_revenue_annual, na.rm = TRUE),
  annual_dep_years_observed_2016_2020 = sum(!is.na(dep_fortaseg_revenue_annual))
), by = cvegeo]
annual_mean_exposure[!is.finite(dep_fortaseg_revenue_annual_mean), dep_fortaseg_revenue_annual_mean := NA_real_]

revenue_pre_covid <- annual_exposure_source[year %in% 2017:2019, .(
  revenue_2017_2019_real_2020 = sum(total_revenue_real_2020, na.rm = TRUE),
  revenue_2017_2019_ex_fortaseg_real_2020 = sum(total_revenue_ex_fortaseg_real_2020, na.rm = TRUE),
  revenue_years_observed_2017_2019 = sum(!is.na(total_revenue_real_2020))
), by = cvegeo]
revenue_pre_covid[, `:=`(
  revenue_2017_2019_avg_real_2020 = data.table::fifelse(
    revenue_years_observed_2017_2019 > 0,
    revenue_2017_2019_real_2020 / revenue_years_observed_2017_2019,
    NA_real_
  ),
  revenue_2017_2019_ex_fortaseg_avg_real_2020 = data.table::fifelse(
    revenue_years_observed_2017_2019 > 0,
    revenue_2017_2019_ex_fortaseg_real_2020 / revenue_years_observed_2017_2019,
    NA_real_
  )
)]

fortaseg_2020 <- panel[year == 2020, .(
  cvegeo,
  fortaseg_2020_nominal = as.numeric(fortaseg_amount_nominal),
  fortaseg_2020_real_2020 = as.numeric(fortaseg_amount_nominal_real_2020),
  fortaseg_2020_coparticipation_required_nominal = as.numeric(fortaseg_coparticipation_required_nominal),
  fortaseg_2020_coparticipation_required_real_2020 = as.numeric(fortaseg_coparticipation_required_nominal_real_2020),
  fortaseg_2020_plus_required_match_nominal = as.numeric(fortaseg_plus_required_match_nominal),
  fortaseg_2020_plus_required_match_real_2020 = as.numeric(fortaseg_plus_required_match_nominal_real_2020),
  fortaseg_2020_coparticipation_rule = fortaseg_coparticipation_rule,
  fortaseg_2020_coparticipation_observed_status = fortaseg_coparticipation_observed_status,
  fortaseg_2020_records = as.integer(fortaseg_records),
  fortaseg_2020_amount_types = fortaseg_amount_types,
  population_2020_for_loss = as.numeric(pop_2020)
)]
fortaseg_2020[is.na(fortaseg_2020_nominal), fortaseg_2020_nominal := 0]
fortaseg_2020[is.na(fortaseg_2020_real_2020), fortaseg_2020_real_2020 := 0]
fortaseg_2020[is.na(fortaseg_2020_coparticipation_required_nominal), fortaseg_2020_coparticipation_required_nominal := 0]
fortaseg_2020[is.na(fortaseg_2020_coparticipation_required_real_2020), fortaseg_2020_coparticipation_required_real_2020 := 0]
fortaseg_2020[is.na(fortaseg_2020_plus_required_match_nominal), fortaseg_2020_plus_required_match_nominal := 0]
fortaseg_2020[is.na(fortaseg_2020_plus_required_match_real_2020), fortaseg_2020_plus_required_match_real_2020 := 0]

exposure <- merge(crosswalk, fortaseg_pre, by = "cvegeo", all.x = TRUE)
exposure <- merge(exposure, revenue_pre, by = "cvegeo", all.x = TRUE)
exposure <- merge(exposure, population_pre, by = "cvegeo", all.x = TRUE)
exposure <- merge(exposure, annual_mean_exposure, by = "cvegeo", all.x = TRUE)
exposure <- merge(exposure, revenue_pre_covid, by = "cvegeo", all.x = TRUE)
exposure <- merge(exposure, fortaseg_2020, by = "cvegeo", all.x = TRUE)
exposure[is.na(fortaseg_2016_2020_nominal), `:=`(
  fortaseg_2016_2020_nominal = 0,
  fortaseg_2016_2020_real_2020 = 0,
  fortaseg_years_received_2016_2020 = 0L
)]
exposure[, fortaseg_ever_2016_2020 := as.integer(fortaseg_2016_2020_real_2020 > 0)]
exposure[, fortaseg_received_2020 := as.integer(fortaseg_2020_real_2020 > 0)]
exposure[, fortaseg_received_2016_2019 := as.integer(
  fortaseg_ever_2016_2020 == 1 & (is.na(fortaseg_last_year) | fortaseg_last_year < 2020)
)]
exposure[, fortaseg_past_only_2016_2019 := as.integer(
  fortaseg_received_2016_2019 == 1 & fortaseg_received_2020 == 0
)]
exposure[, fortaseg_never_2016_2020 := as.integer(fortaseg_ever_2016_2020 == 0)]
exposure[, fortaseg_recipient_history_group := data.table::fcase(
  fortaseg_received_2020 == 1, "received_2020",
  fortaseg_past_only_2016_2019 == 1, "past_only_2016_2019",
  fortaseg_never_2016_2020 == 1, "never_2016_2020",
  default = "unclassified"
)]
exposure[, dep_fortaseg_revenue := data.table::fifelse(
  fortaseg_2016_2020_real_2020 == 0,
  0,
  fortaseg_2016_2020_real_2020 / revenue_2016_2020_real_2020
)]
exposure[, dep_fortaseg_revenue_nominal := data.table::fifelse(
  fortaseg_2016_2020_nominal == 0,
  0,
  fortaseg_2016_2020_nominal / revenue_2016_2020_nominal
)]
exposure[, dep_fortaseg_security_spending := data.table::fifelse(
  fortaseg_2016_2020_real_2020 == 0,
  0,
  fortaseg_2016_2020_real_2020 / security_expenditure_2016_2020_real_2020
)]
exposure[, fortaseg_cumulative_pc_real_2020 := fortaseg_2016_2020_real_2020 / population_mean_2016_2020]
exposure[, fortaseg_average_annual_pc_real_2020 := fortaseg_2016_2020_real_2020 / (5 * population_mean_2016_2020)]
exposure[, dep_fortaseg_revenue_pct := 100 * dep_fortaseg_revenue]
exposure[, dep_fortaseg_revenue_annual_mean_pct := 100 * dep_fortaseg_revenue_annual_mean]
exposure[fortaseg_ever_2016_2020 == 0 & is.na(dep_fortaseg_revenue_annual_mean_pct), dep_fortaseg_revenue_annual_mean_pct := 0]
exposure[, fortaseg_2020_pc_real_2020 := data.table::fifelse(
  !is.na(population_2020_for_loss) & population_2020_for_loss > 0,
  fortaseg_2020_real_2020 / population_2020_for_loss,
  NA_real_
)]
exposure[fortaseg_2020_real_2020 == 0, fortaseg_2020_pc_real_2020 := 0]
exposure[, fortaseg_2020_coparticipation_required_pc_real_2020 := data.table::fifelse(
  !is.na(population_2020_for_loss) & population_2020_for_loss > 0,
  fortaseg_2020_coparticipation_required_real_2020 / population_2020_for_loss,
  NA_real_
)]
exposure[fortaseg_2020_real_2020 == 0, fortaseg_2020_coparticipation_required_pc_real_2020 := 0]
exposure[, fortaseg_2020_plus_required_match_pc_real_2020 := data.table::fifelse(
  !is.na(population_2020_for_loss) & population_2020_for_loss > 0,
  fortaseg_2020_plus_required_match_real_2020 / population_2020_for_loss,
  NA_real_
)]
exposure[fortaseg_2020_real_2020 == 0, fortaseg_2020_plus_required_match_pc_real_2020 := 0]
exposure[, fortaseg_2020_loss_revenue_pre_covid := data.table::fcase(
  fortaseg_2020_real_2020 <= 0, 0,
  fortaseg_2020_real_2020 > 0 &
    !is.na(revenue_2017_2019_ex_fortaseg_avg_real_2020) &
    revenue_2017_2019_ex_fortaseg_avg_real_2020 > 0,
  fortaseg_2020_real_2020 / revenue_2017_2019_ex_fortaseg_avg_real_2020,
  default = NA_real_
)]
exposure[, fortaseg_2020_loss_revenue_pre_covid_pct := 100 * fortaseg_2020_loss_revenue_pre_covid]
exposure[, fortaseg_2020_plus_required_match_revenue_pre_covid := data.table::fcase(
  fortaseg_2020_plus_required_match_real_2020 <= 0, 0,
  fortaseg_2020_plus_required_match_real_2020 > 0 &
    !is.na(revenue_2017_2019_ex_fortaseg_avg_real_2020) &
    revenue_2017_2019_ex_fortaseg_avg_real_2020 > 0,
  fortaseg_2020_plus_required_match_real_2020 / revenue_2017_2019_ex_fortaseg_avg_real_2020,
  default = NA_real_
)]
exposure[, fortaseg_2020_plus_required_match_revenue_pre_covid_pct := 100 * fortaseg_2020_plus_required_match_revenue_pre_covid]
dep_p99 <- as.numeric(stats::quantile(exposure$dep_fortaseg_revenue, 0.99, na.rm = TRUE))
exposure[, dep_fortaseg_revenue_w99 := pmin(dep_fortaseg_revenue, dep_p99)]
exposure[, dep_fortaseg_revenue_trim_p99 := data.table::fifelse(dep_fortaseg_revenue <= dep_p99, dep_fortaseg_revenue, NA_real_)]
dep_mean <- mean(exposure$dep_fortaseg_revenue, na.rm = TRUE)
dep_sd <- stats::sd(exposure$dep_fortaseg_revenue, na.rm = TRUE)
exposure[, dep_fortaseg_revenue_z := (dep_fortaseg_revenue - dep_mean) / dep_sd]
exposure[, exposure_denominator_missing := as.integer(fortaseg_2016_2020_real_2020 > 0 & (is.na(revenue_2016_2020_real_2020) | revenue_2016_2020_real_2020 <= 0))]
direct_loss_p99 <- as.numeric(stats::quantile(exposure$fortaseg_2020_loss_revenue_pre_covid_pct, 0.99, na.rm = TRUE))
exposure[, fortaseg_2020_loss_revenue_pre_covid_w99_pct := pmin(
  fortaseg_2020_loss_revenue_pre_covid_pct,
  direct_loss_p99
)]
exposure[, fortaseg_2020_loss_revenue_pre_covid_trim_p99_pct := data.table::fifelse(
  fortaseg_2020_loss_revenue_pre_covid_pct <= direct_loss_p99,
  fortaseg_2020_loss_revenue_pre_covid_pct,
  NA_real_
)]
direct_loss_mean <- mean(exposure$fortaseg_2020_loss_revenue_pre_covid_pct, na.rm = TRUE)
direct_loss_sd <- stats::sd(exposure$fortaseg_2020_loss_revenue_pre_covid_pct, na.rm = TRUE)
exposure[, fortaseg_2020_loss_revenue_pre_covid_z := (
  fortaseg_2020_loss_revenue_pre_covid_pct - direct_loss_mean
) / direct_loss_sd]
exposure[, direct_loss_denominator_missing := as.integer(
  fortaseg_2020_real_2020 > 0 &
    (is.na(revenue_2017_2019_ex_fortaseg_avg_real_2020) |
      revenue_2017_2019_ex_fortaseg_avg_real_2020 <= 0)
)]

panel <- merge(
  panel,
  exposure[, .(
    cvegeo,
    fortaseg_2016_2020_nominal,
    fortaseg_2016_2020_real_2020,
    fortaseg_years_received_2016_2020,
    fortaseg_first_year,
    fortaseg_last_year,
    fortaseg_ever_2016_2020,
    revenue_2016_2020_nominal,
    revenue_2016_2020_real_2020,
    revenue_years_observed_2016_2020,
    revenue_2017_2019_real_2020,
    revenue_2017_2019_ex_fortaseg_real_2020,
    revenue_years_observed_2017_2019,
    revenue_2017_2019_avg_real_2020,
    revenue_2017_2019_ex_fortaseg_avg_real_2020,
    security_expenditure_2016_2020_real_2020,
    dep_fortaseg_revenue_annual_mean,
    dep_fortaseg_revenue_annual_mean_pct,
    annual_dep_years_observed_2016_2020,
    dep_fortaseg_revenue,
    dep_fortaseg_revenue_pct,
    dep_fortaseg_revenue_nominal,
    dep_fortaseg_security_spending,
    dep_fortaseg_revenue_w99,
    dep_fortaseg_revenue_trim_p99,
    dep_fortaseg_revenue_z,
    fortaseg_cumulative_pc_real_2020,
    fortaseg_average_annual_pc_real_2020,
    fortaseg_2020_nominal,
    fortaseg_2020_real_2020,
    fortaseg_2020_coparticipation_required_nominal,
    fortaseg_2020_coparticipation_required_real_2020,
    fortaseg_2020_plus_required_match_nominal,
    fortaseg_2020_plus_required_match_real_2020,
    fortaseg_2020_coparticipation_required_pc_real_2020,
    fortaseg_2020_plus_required_match_pc_real_2020,
    fortaseg_2020_plus_required_match_revenue_pre_covid,
    fortaseg_2020_plus_required_match_revenue_pre_covid_pct,
    fortaseg_2020_coparticipation_rule,
    fortaseg_2020_coparticipation_observed_status,
    fortaseg_2020_records,
    fortaseg_2020_amount_types,
    fortaseg_2020_pc_real_2020,
    fortaseg_2020_loss_revenue_pre_covid,
    fortaseg_2020_loss_revenue_pre_covid_pct,
    fortaseg_2020_loss_revenue_pre_covid_w99_pct,
    fortaseg_2020_loss_revenue_pre_covid_trim_p99_pct,
    fortaseg_2020_loss_revenue_pre_covid_z,
    fortaseg_received_2020,
    fortaseg_received_2016_2019,
    fortaseg_past_only_2016_2019,
    fortaseg_never_2016_2020,
    fortaseg_recipient_history_group,
    exposure_denominator_missing,
    direct_loss_denominator_missing
  )],
  by = "cvegeo",
  all.x = TRUE
)

panel[, `:=`(
  post_2021 = as.integer(year >= 2021),
  event_time = year - 2020L,
  state_year = paste0(sprintf("%02d", cve_ent), "_", year),
  log_population = log(population),
  fortaseg_direct_2020_sample = as.integer(fortaseg_received_2020 == 1 | fortaseg_never_2016_2020 == 1),
  fortaseg_direct_2020_finite_exposure_sample = as.integer(
    (fortaseg_received_2020 == 1 | fortaseg_never_2016_2020 == 1) &
      is.finite(fortaseg_2020_loss_revenue_pre_covid_pct)
  )
)]

money_real_cols <- c(
  "fortaseg_amount_nominal_real_2020",
  "total_revenue_real_2020",
  "total_expenditure_real_2020",
  "security_keyword_expenditure_real_2020",
  "federal_transfer_keyword_revenue_real_2020",
  "own_source_revenue_real_2020",
  "federal_transfer_chapter_revenue_real_2020",
  "tax_revenue_real_2020",
  "fortamun_monto_aprobado_real_2020",
  "fortamun_monto_pagado_real_2020"
)
panel <- add_per_capita(panel, money_real_cols)

count_cols <- c(
  "sesnsp_homicide_doloso", "sesnsp_homicide_culposo", "sesnsp_femicide",
  "sesnsp_narcomenudeo", "sesnsp_extortion", "sesnsp_kidnapping",
  "sesnsp_vehicle_theft", "sesnsp_business_robbery", "sesnsp_total_reported_crimes",
  "homicide_occurrence_deaths", "homicide_residence_deaths", "homicide_registration_deaths"
)
panel <- add_rate(panel, count_cols)

sesnsp_audit_all <- summarize_sesnsp_measurement(
  panel,
  sample_id = "all_municipal_panel",
  sample_label = "All municipal panel"
)
sesnsp_audit_direct <- summarize_sesnsp_measurement(
  panel[fortaseg_direct_2020_finite_exposure_sample == 1],
  sample_id = "preferred_direct_loss_sample",
  sample_label = "Direct-loss finite-exposure sample"
)
sesnsp_audit_period <- data.table::rbindlist(
  list(sesnsp_audit_all, sesnsp_audit_direct),
  fill = TRUE
)

sesnsp_source_municipal_period <- sesnsp_audit_all[, .(
  audit_period,
  source_municipal_retail_drug_records = retail_drug_records,
  source_municipal_total_reported_records = total_reported_records
)]
sesnsp_source_excluded_period <- data.table::copy(sesnsp_excluded)
sesnsp_source_excluded_period[, audit_period := data.table::fcase(
  year >= 2015 & year <= 2020, "2015--2020",
  year >= 2021 & year <= 2025, "2021--2025",
  default = NA_character_
)]
sesnsp_source_excluded_period <- sesnsp_source_excluded_period[!is.na(audit_period), .(
  source_nonmunicipal_rows = .N,
  source_nonmunicipal_retail_drug_records = sum(narcomenudeo, na.rm = TRUE),
  source_nonmunicipal_total_reported_records = sum(total_reported_crimes, na.rm = TRUE)
), by = audit_period]
sesnsp_source_period <- merge(
  sesnsp_source_municipal_period,
  sesnsp_source_excluded_period,
  by = "audit_period",
  all.x = TRUE
)
sesnsp_source_period[is.na(source_nonmunicipal_rows), `:=`(
  source_nonmunicipal_rows = 0L,
  source_nonmunicipal_retail_drug_records = 0,
  source_nonmunicipal_total_reported_records = 0
)]
sesnsp_source_period[, `:=`(
  source_nonmunicipal_retail_drug_share_pp = safe_pct(
    source_nonmunicipal_retail_drug_records,
    source_municipal_retail_drug_records + source_nonmunicipal_retail_drug_records
  ),
  source_nonmunicipal_total_reported_share_pp = safe_pct(
    source_nonmunicipal_total_reported_records,
    source_municipal_total_reported_records + source_nonmunicipal_total_reported_records
  )
)]
sesnsp_audit_period <- merge(
  sesnsp_audit_period,
  sesnsp_source_period[, .(
    audit_period,
    source_nonmunicipal_rows,
    source_nonmunicipal_retail_drug_records,
    source_nonmunicipal_total_reported_records,
    source_nonmunicipal_retail_drug_share_pp,
    source_nonmunicipal_total_reported_share_pp
  )],
  by = "audit_period",
  all.x = TRUE
)
sesnsp_audit_period[, row_order := data.table::fcase(
  sample_id == "all_municipal_panel" & audit_period == "2015--2020", 1,
  sample_id == "all_municipal_panel" & audit_period == "2021--2025", 2,
  sample_id == "preferred_direct_loss_sample" & audit_period == "2015--2020", 3,
  sample_id == "preferred_direct_loss_sample" & audit_period == "2021--2025", 4,
  default = 99
)]
data.table::setorder(sesnsp_audit_period, row_order)

sesnsp_audit_year <- panel[!is.na(sesnsp_total_reported_crimes), .(
  crime_observed_municipality_years = .N,
  municipalities = data.table::uniqueN(cvegeo),
  zero_retail_drug_share_pp = safe_pct(sum(sesnsp_narcomenudeo == 0, na.rm = TRUE), .N),
  mean_retail_drug_rate_100k = safe_rate_mean(sesnsp_narcomenudeo_rate_100k),
  retail_drug_records = sum(sesnsp_narcomenudeo, na.rm = TRUE),
  total_reported_records = sum(sesnsp_total_reported_crimes, na.rm = TRUE)
), by = year][order(year)]
sesnsp_excluded_year <- sesnsp_excluded[, .(
  source_nonmunicipal_rows = .N,
  source_nonmunicipal_retail_drug_records = sum(narcomenudeo, na.rm = TRUE),
  source_nonmunicipal_total_reported_records = sum(total_reported_crimes, na.rm = TRUE)
), by = year]
sesnsp_audit_year <- merge(sesnsp_audit_year, sesnsp_excluded_year, by = "year", all.x = TRUE)
sesnsp_audit_year[is.na(source_nonmunicipal_rows), `:=`(
  source_nonmunicipal_rows = 0L,
  source_nonmunicipal_retail_drug_records = 0,
  source_nonmunicipal_total_reported_records = 0
)]
sesnsp_audit_year[, `:=`(
  source_nonmunicipal_retail_drug_share_pp = safe_pct(
    source_nonmunicipal_retail_drug_records,
    retail_drug_records + source_nonmunicipal_retail_drug_records
  ),
  source_nonmunicipal_total_reported_share_pp = safe_pct(
    source_nonmunicipal_total_reported_records,
    total_reported_records + source_nonmunicipal_total_reported_records
  )
)]

exposure_diagnostics <- data.table::data.table(
  metric = c(
    "municipalities",
    "ever_fortaseg_2016_2020",
    "never_fortaseg_2016_2020",
    "received_fortaseg_2020",
    "past_only_fortaseg_2016_2019",
    "recipient_municipalities_missing_revenue_denominator",
    "dep_fortaseg_revenue_mean",
    "annual_mean_dep_fortaseg_revenue_pct_mean",
    "direct_loss_2020_pct_mean",
    "direct_loss_2020_pct_p90",
    "direct_loss_2020_pct_p99",
    "direct_loss_2020_denominator_missing",
    "dep_fortaseg_revenue_p50",
    "dep_fortaseg_revenue_p90",
    "dep_fortaseg_revenue_p95",
    "dep_fortaseg_revenue_p99",
    "dep_fortaseg_revenue_max"
  ),
  value = c(
    nrow(exposure),
    sum(exposure$fortaseg_ever_2016_2020 == 1, na.rm = TRUE),
    sum(exposure$fortaseg_ever_2016_2020 == 0, na.rm = TRUE),
    sum(exposure$fortaseg_received_2020 == 1, na.rm = TRUE),
    sum(exposure$fortaseg_past_only_2016_2019 == 1, na.rm = TRUE),
    sum(exposure$exposure_denominator_missing == 1, na.rm = TRUE),
    mean(exposure$dep_fortaseg_revenue, na.rm = TRUE),
    mean(exposure$dep_fortaseg_revenue_annual_mean_pct, na.rm = TRUE),
    mean(exposure$fortaseg_2020_loss_revenue_pre_covid_pct, na.rm = TRUE),
    as.numeric(stats::quantile(exposure$fortaseg_2020_loss_revenue_pre_covid_pct, 0.90, na.rm = TRUE)),
    direct_loss_p99,
    sum(exposure$direct_loss_denominator_missing == 1, na.rm = TRUE),
    as.numeric(stats::quantile(exposure$dep_fortaseg_revenue, 0.50, na.rm = TRUE)),
    as.numeric(stats::quantile(exposure$dep_fortaseg_revenue, 0.90, na.rm = TRUE)),
    as.numeric(stats::quantile(exposure$dep_fortaseg_revenue, 0.95, na.rm = TRUE)),
    dep_p99,
    max(exposure$dep_fortaseg_revenue, na.rm = TRUE)
  )
)

panel_coverage <- panel[, .(
  rows = .N,
  municipalities = data.table::uniqueN(cvegeo),
  population_nonmissing = sum(!is.na(population)),
  exposure_nonmissing = sum(!is.na(fortaseg_2020_loss_revenue_pre_covid_pct)),
  efipem_total_revenue_nonmissing = sum(!is.na(total_revenue)),
  fortamun_paid_nonmissing = sum(!is.na(fortamun_monto_pagado)),
  sesnsp_selected_nonmissing = sum(!is.na(sesnsp_total_reported_crimes)),
  homicide_occurrence_nonmissing = sum(!is.na(homicide_occurrence_deaths))
), by = year][order(year)]

exposure_top <- exposure[order(-fortaseg_2020_loss_revenue_pre_covid_pct)][1:50]

write_tabular(exposure, "analysis/fortaseg_exposure_municipality", csv = TRUE, parquet = TRUE)
write_tabular(exposure_diagnostics, "analysis/fortaseg_exposure_diagnostics", csv = TRUE, parquet = TRUE)
write_tabular(exposure_top, "analysis/fortaseg_exposure_top50", csv = TRUE, parquet = TRUE)
write_tabular(panel, "analysis/municipality_year_analysis_panel", csv = TRUE, parquet = TRUE)
write_model_input(panel, "municipality_year_analysis_panel", csv = TRUE, parquet = TRUE)
write_tabular(panel_coverage, "analysis/municipality_year_analysis_panel_coverage", csv = TRUE, parquet = TRUE)
write_tabular(sesnsp_audit_period, "sesnsp_crime/sesnsp_measurement_audit_period", csv = TRUE, parquet = TRUE)
write_tabular(sesnsp_audit_year, "sesnsp_crime/sesnsp_measurement_audit_year", csv = TRUE, parquet = TRUE)

write_build_manifest()
