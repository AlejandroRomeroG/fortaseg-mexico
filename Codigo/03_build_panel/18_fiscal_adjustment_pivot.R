source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
load_required_packages(required_packages)
setup_processed_dirs()

read_processed_parquet <- function(relative_path) {
  data.table::as.data.table(arrow::read_parquet(file.path(processed_dir, relative_path)))
}

slug_key <- function(x) {
  x <- as.character(x)
  x <- stringi::stri_trans_general(x, "Latin-ASCII")
  x <- tolower(x)
  x <- gsub("[^a-z0-9]+", "_", x)
  x <- gsub("^_|_$", "", x)
  x[x == ""] <- "x"
  x
}

safe_ratio <- function(num, denom) {
  data.table::fifelse(
    !is.na(num) & !is.na(denom) & denom > 0,
    as.numeric(num) / as.numeric(denom),
    NA_real_
  )
}

add_pc_log_share <- function(dt, amount_cols, total_col = "total_expenditure_real_2020", population_col = "population") {
  for (col in amount_cols) {
    if (!col %in% names(dt)) next
    pc_col <- paste0(col, "_pc")
    log_col <- paste0("log1p_", col, "_pc")
    share_col <- paste0(col, "_share_total_expenditure_pp")
    dt[, (pc_col) := safe_ratio(get(col), get(population_col))]
    dt[, (log_col) := log1p(get(pc_col))]
    dt[, (share_col) := 100 * safe_ratio(get(col), get(total_col))]
  }
  dt
}

summarize_security_measurement <- function(dt, by_vars) {
  out <- dt[, {
    fiscal_observed <- !is.na(total_expenditure_real_2020)
    fortaseg_positive <- fiscal_observed & fortaseg_allocation_real_2020_for_net_security > 0
    net_negative <- fiscal_observed & security_public_broad_expenditure_net_fortaseg_alloc_negative == 1
    .(
      municipality_years = .N,
      fiscal_observed_municipality_years = sum(fiscal_observed),
      municipalities = data.table::uniqueN(cvegeo[fiscal_observed]),
      missing_total_expenditure_records = sum(!fiscal_observed),
      gross_security_zero_records = sum(fiscal_observed & security_public_broad_expenditure_real_2020 == 0, na.rm = TRUE),
      gross_security_positive_records = sum(fiscal_observed & security_public_broad_expenditure_real_2020 > 0, na.rm = TRUE),
      gross_security_zero_share_pp = 100 * sum(fiscal_observed & security_public_broad_expenditure_real_2020 == 0, na.rm = TRUE) / sum(fiscal_observed),
      gross_security_mean_pc = mean(security_public_broad_expenditure_real_2020_pc[fiscal_observed], na.rm = TRUE),
      gross_security_median_pc = stats::median(security_public_broad_expenditure_real_2020_pc[fiscal_observed], na.rm = TRUE),
      gross_security_positive_median_pc = stats::median(
        security_public_broad_expenditure_real_2020_pc[fiscal_observed & security_public_broad_expenditure_real_2020 > 0],
        na.rm = TRUE
      ),
      gross_security_total_millions_real_2020 = sum(security_public_broad_expenditure_real_2020[fiscal_observed], na.rm = TRUE) / 1e6,
      fortaseg_positive_records = sum(fortaseg_positive, na.rm = TRUE),
      fortaseg_allocation_total_millions_real_2020 = sum(fortaseg_allocation_real_2020_for_net_security[fiscal_observed], na.rm = TRUE) / 1e6,
      net_security_negative_records = sum(net_negative, na.rm = TRUE),
      net_security_negative_share_fiscal_pp = 100 * sum(net_negative, na.rm = TRUE) / sum(fiscal_observed),
      net_security_negative_share_fortaseg_positive_pp = data.table::fifelse(
        sum(fortaseg_positive, na.rm = TRUE) > 0,
        100 * sum(net_negative, na.rm = TRUE) / sum(fortaseg_positive, na.rm = TRUE),
        NA_real_
      )
    )
  }, by = by_vars]
  out[]
}

panel <- read_processed_parquet("analysis/municipality_year_analysis_panel.parquet")
panel[, `:=`(
  cvegeo = std_cvegeo_from_any(cvegeo),
  cve_ent = std_cve_ent(cve_ent),
  year = as.integer(year),
  post_2021 = as.integer(year >= 2021),
  state_year = paste0(std_cve_ent(cve_ent), "_", year)
)]

efipem_long <- read_processed_parquet("efipem/efipem_municipal_annual_long_2015_onward.parquet")
efipem_long[, `:=`(
  cvegeo = std_cvegeo_from_any(cvegeo),
  year = as.integer(year),
  value_nominal = as.numeric(value_nominal)
)]

deflators <- read_processed_parquet("deflators/inpc_annual_deflator_2020.parquet")
deflators[, year := as.integer(year)]
efipem_long <- merge(efipem_long, deflators[, .(year, deflator_to_2020)], by = "year", all.x = TRUE)
efipem_long[, value_real_2020 := value_nominal * deflator_to_2020]
efipem_long[, deflator_to_2020 := NULL]

security_manual_dictionary <- read_processed_parquet("efipem/efipem_security_manual_dictionary.parquet")
security_core_keys <- security_manual_dictionary[included_security_core == TRUE, unique(description_key)]
security_broad_keys <- security_manual_dictionary[included_security_broad_conservative == TRUE, unique(description_key)]
security_extended_keys <- security_manual_dictionary[included_security_extended_sensitivity == TRUE, unique(description_key)]

security_level_categories <- c("Partida Genérica", "Subpartida Genérica")

security_definition_lines <- efipem_long[
  topic == "Egresos" &
    category %in% security_level_categories &
    description_key %in% security_extended_keys,
  .(
    year, cvegeo, cve_ent, cve_mun, category, category_description,
    description_key, value_nominal, value_real_2020, status, source_member
  )
]
security_definition_lines <- merge(
  security_definition_lines,
  security_manual_dictionary[, .(
    category, category_description, description_key,
    security_manual_class,
    included_security_core,
    included_security_broad_conservative,
    included_security_extended_sensitivity,
    classification_note
  )],
  by = c("category", "category_description", "description_key"),
  all.x = TRUE
)
security_definition_lines[, `:=`(
  security_definition = security_manual_class,
  included_in_core = included_security_core,
  included_in_broad = included_security_broad_conservative,
  included_in_extended = included_security_extended_sensitivity
)]

security_clean_panel <- efipem_long[
  topic == "Egresos" & category %in% security_level_categories,
  .(
    security_public_core_expenditure_real_2020 = sum(value_real_2020[description_key %in% security_core_keys], na.rm = TRUE),
    security_public_broad_expenditure_real_2020 = sum(value_real_2020[description_key %in% security_broad_keys], na.rm = TRUE),
    security_public_extended_expenditure_real_2020 = sum(value_real_2020[description_key %in% security_extended_keys], na.rm = TRUE)
  ),
  by = .(cvegeo, year)
]

chapter_lines <- efipem_long[
  topic == "Egresos" & category == "Capítulo" & !is.na(description_key),
  .(
    amount_real_2020 = sum(value_real_2020, na.rm = TRUE),
    chapter_label = category_description[which.max(!is.na(category_description))]
  ),
  by = .(cvegeo, year, description_key)
]
chapter_lines[, chapter_var := paste0("chapter_", slug_key(description_key), "_real_2020")]

chapter_lookup <- unique(chapter_lines[, .(
  chapter_var,
  chapter_description_key = description_key,
  chapter_label
)])
data.table::setorder(chapter_lookup, chapter_var)

chapter_panel <- data.table::dcast(
  chapter_lines,
  cvegeo + year ~ chapter_var,
  value.var = "amount_real_2020",
  fun.aggregate = sum,
  fill = NA_real_
)
chapter_cols <- setdiff(names(chapter_panel), c("cvegeo", "year"))

fiscal_panel <- merge(panel, security_clean_panel, by = c("cvegeo", "year"), all.x = TRUE)
fiscal_panel <- merge(fiscal_panel, chapter_panel, by = c("cvegeo", "year"), all.x = TRUE)

security_clean_cols <- c(
  "security_public_core_expenditure_real_2020",
  "security_public_broad_expenditure_real_2020",
  "security_public_extended_expenditure_real_2020"
)
for (col in c(security_clean_cols, chapter_cols)) {
  fiscal_panel[!is.na(total_expenditure_real_2020) & is.na(get(col)), (col) := 0]
}

fiscal_panel[, security_keyword_share_total_expenditure_pp := 100 * safe_ratio(
  security_keyword_expenditure_real_2020,
  total_expenditure_real_2020
)]
fiscal_panel[, fortamun_paid_share_total_revenue_pp := 100 * safe_ratio(
  fortamun_monto_pagado_real_2020,
  total_revenue_real_2020
)]
fiscal_panel[, own_source_share_total_revenue_pp := 100 * safe_ratio(
  own_source_revenue_real_2020,
  total_revenue_real_2020
)]
fiscal_panel[, federal_transfer_chapter_share_total_revenue_pp := 100 * safe_ratio(
  federal_transfer_chapter_revenue_real_2020,
  total_revenue_real_2020
)]
fiscal_panel[, other_expenditure_ex_security_public_broad_real_2020 := data.table::fifelse(
  !is.na(total_expenditure_real_2020) & !is.na(security_public_broad_expenditure_real_2020),
  pmax(total_expenditure_real_2020 - security_public_broad_expenditure_real_2020, 0),
  NA_real_
)]
fiscal_panel[, fortaseg_allocation_real_2020_for_net_security := data.table::fifelse(
  !is.na(fortaseg_amount_nominal_real_2020),
  as.numeric(fortaseg_amount_nominal_real_2020),
  0
)]
fiscal_panel[, security_public_broad_expenditure_net_fortaseg_alloc_real_2020 := data.table::fifelse(
  !is.na(security_public_broad_expenditure_real_2020),
  security_public_broad_expenditure_real_2020 - fortaseg_allocation_real_2020_for_net_security,
  NA_real_
)]
fiscal_panel[, security_public_broad_expenditure_net_fortaseg_alloc_negative := as.integer(
  !is.na(security_public_broad_expenditure_net_fortaseg_alloc_real_2020) &
    security_public_broad_expenditure_net_fortaseg_alloc_real_2020 < 0
)]
fiscal_panel[, security_public_broad_expenditure_net_fortaseg_alloc_real_2020_pc := safe_ratio(
  security_public_broad_expenditure_net_fortaseg_alloc_real_2020,
  population
)]
fiscal_panel[, security_public_broad_expenditure_net_fortaseg_alloc_real_2020_share_total_expenditure_pp := 100 * safe_ratio(
  security_public_broad_expenditure_net_fortaseg_alloc_real_2020,
  total_expenditure_real_2020
)]
fiscal_panel[, security_public_broad_expenditure_net_fortaseg_alloc_truncated_real_2020 := data.table::fifelse(
  !is.na(security_public_broad_expenditure_net_fortaseg_alloc_real_2020),
  pmax(security_public_broad_expenditure_net_fortaseg_alloc_real_2020, 0),
  NA_real_
)]
fiscal_panel[, fortaseg_direct_2020_sample := as.integer(fortaseg_received_2020 == 1 | fortaseg_never_2016_2020 == 1)]

fiscal_panel <- add_pc_log_share(
  fiscal_panel,
  c(
    security_clean_cols,
    "security_public_broad_expenditure_net_fortaseg_alloc_truncated_real_2020",
    "other_expenditure_ex_security_public_broad_real_2020",
    chapter_cols
  )
)

security_coverage <- fiscal_panel[!is.na(total_expenditure_real_2020), .(
  municipality_years = .N,
  municipalities = data.table::uniqueN(cvegeo),
  security_public_core_nonzero = sum(security_public_core_expenditure_real_2020 > 0, na.rm = TRUE),
  security_public_broad_nonzero = sum(security_public_broad_expenditure_real_2020 > 0, na.rm = TRUE),
  security_public_extended_nonzero = sum(security_public_extended_expenditure_real_2020 > 0, na.rm = TRUE),
  security_legacy_keyword_nonzero = sum(security_keyword_expenditure_real_2020 > 0, na.rm = TRUE),
  security_public_core_total_real_2020 = sum(security_public_core_expenditure_real_2020, na.rm = TRUE),
  security_public_broad_total_real_2020 = sum(security_public_broad_expenditure_real_2020, na.rm = TRUE),
  security_public_extended_total_real_2020 = sum(security_public_extended_expenditure_real_2020, na.rm = TRUE),
  security_legacy_keyword_total_real_2020 = sum(security_keyword_expenditure_real_2020, na.rm = TRUE),
  total_expenditure_real_2020 = sum(total_expenditure_real_2020, na.rm = TRUE)
), by = year][order(year)]
security_coverage[, `:=`(
  security_public_core_share_total_pp = 100 * security_public_core_total_real_2020 / total_expenditure_real_2020,
  security_public_broad_share_total_pp = 100 * security_public_broad_total_real_2020 / total_expenditure_real_2020,
  security_public_extended_share_total_pp = 100 * security_public_extended_total_real_2020 / total_expenditure_real_2020,
  security_legacy_keyword_share_total_pp = 100 * security_legacy_keyword_total_real_2020 / total_expenditure_real_2020
)]

net_security_diagnostics <- fiscal_panel[!is.na(total_expenditure_real_2020), .(
  municipality_years = .N,
  municipalities = data.table::uniqueN(cvegeo),
  gross_security_broad_total_real_2020 = sum(security_public_broad_expenditure_real_2020, na.rm = TRUE),
  fortaseg_allocation_total_real_2020 = sum(fortaseg_allocation_real_2020_for_net_security, na.rm = TRUE),
  net_security_broad_total_real_2020 = sum(security_public_broad_expenditure_net_fortaseg_alloc_real_2020, na.rm = TRUE),
  net_security_broad_truncated_total_real_2020 = sum(security_public_broad_expenditure_net_fortaseg_alloc_truncated_real_2020, na.rm = TRUE),
  negative_net_security_records = sum(security_public_broad_expenditure_net_fortaseg_alloc_negative == 1, na.rm = TRUE),
  fortaseg_positive_records = sum(fortaseg_allocation_real_2020_for_net_security > 0, na.rm = TRUE)
), by = year][order(year)]
net_security_diagnostics[, negative_net_security_share_pp := 100 * negative_net_security_records / municipality_years]

fiscal_audit_base <- fiscal_panel[year <= 2024]
fiscal_audit_all <- data.table::copy(fiscal_audit_base)
fiscal_audit_all[, sample_id := "all_fiscal_panel"]
fiscal_audit_all[, sample_label := "All fiscal panel"]
fiscal_audit_direct <- data.table::copy(fiscal_audit_base[fortaseg_direct_2020_sample == 1])
fiscal_audit_direct[, sample_id := "preferred_direct_loss_sample"]
fiscal_audit_direct[, sample_label := "Preferred direct-loss sample"]
fiscal_audit <- data.table::rbindlist(list(fiscal_audit_all, fiscal_audit_direct), fill = TRUE)
fiscal_audit[, period := data.table::fifelse(year <= 2020, "2015--2020", "2021--2024")]
fiscal_audit[, period_label := data.table::fifelse(
  year <= 2020,
  "Pre-abolition, 2015--2020",
  "Post-abolition, 2021--2024"
)]
security_measurement_audit_period <- summarize_security_measurement(
  fiscal_audit,
  c("sample_id", "sample_label", "period", "period_label")
)
data.table::setorder(security_measurement_audit_period, sample_id, period)
security_measurement_audit_year <- summarize_security_measurement(
  fiscal_audit,
  c("sample_id", "sample_label", "year")
)
data.table::setorder(security_measurement_audit_year, sample_id, year)

write_tabular(fiscal_panel, "analysis/fiscal_adjustment_panel", csv = TRUE, parquet = TRUE)
write_model_input(fiscal_panel, "fiscal_adjustment_panel", csv = TRUE, parquet = TRUE)
write_tabular(security_definition_lines, "efipem/efipem_security_public_definition_lines", csv = TRUE, parquet = TRUE)
write_tabular(security_coverage, "efipem/efipem_security_public_definition_coverage", csv = TRUE, parquet = TRUE)
write_tabular(net_security_diagnostics, "efipem/efipem_security_public_net_fortaseg_diagnostics", csv = TRUE, parquet = TRUE)
write_tabular(security_measurement_audit_period, "efipem/efipem_security_measurement_audit_period", csv = TRUE, parquet = TRUE)
write_tabular(security_measurement_audit_year, "efipem/efipem_security_measurement_audit_year", csv = TRUE, parquet = TRUE)
write_tabular(chapter_lookup, "efipem/efipem_expenditure_chapter_dictionary", csv = TRUE, parquet = TRUE)

write_build_manifest()
message("Fiscal adjustment panel complete.")
