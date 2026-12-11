source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
load_required_packages(c("data.table", "arrow"))

# Additive model input for the 2021 withdrawal. Raw sources remain unchanged.
rule <- read_model_input("fortaseg_population_rd_rule_year_panel.parquet")
panel <- read_model_input("fiscal_adjustment_panel.parquet")
monthly_path <- file.path(processed_dir, "sesnsp_crime",
                          "sesnsp_selected_outcomes_municipality_month.parquet")
monthly <- data.table::as.data.table(arrow::read_parquet(monthly_path))
for (z in list(rule, panel, monthly)) z[, cvegeo := sprintf("%05d", as.integer(cvegeo))]
stopifnot(!anyDuplicated(rule[, .(cvegeo, rule_year)]),
          !anyDuplicated(panel[, .(cvegeo, year)]),
          !anyDuplicated(monthly[, .(cvegeo, year, month)]))

assignment <- rule[rule_year == 2020L, .(
  cvegeo, cve_ent = substr(cvegeo, 1, 2),
  population_fixed = as.numeric(population),
  running_2020 = as.numeric(running_population),
  receipt_2020 = as.numeric(received_fortaseg),
  allocation_2020 = as.numeric(amount_nominal),
  score_2020_source = population_source_id
)]
assignment <- merge(assignment, rule[rule_year == 2019L, .(
  cvegeo, running_2019 = as.numeric(running_population),
  score_2019_source = population_source_id
)], by = "cvegeo", all.x = TRUE, sort = FALSE)
stopifnot(nrow(assignment) == 2457L, !anyDuplicated(assignment$cvegeo),
          all(is.finite(assignment$population_fixed) & assignment$population_fixed > 0),
          all(is.finite(assignment$running_2019)),
          all(assignment$receipt_2020 == (assignment$allocation_2020 > 0)))
assignment[, dose_2020_100mxn_pc := allocation_2020 / population_fixed / 100]

monthly <- monthly[year %in% 2017:2024]
stopifnot(all(monthly$month %in% 1:12))
coverage <- monthly[, .(
  observed_months = .N,
  blackout_months = sum(reporting_blackout %in% TRUE),
  sesnsp_valid_year = .N == 12L && all(!is.na(reporting_blackout)) &&
    !any(reporting_blackout) && all(is.finite(total_reported_crimes)) &&
    all(is.finite(homicide_doloso)) && all(is.finite(narcomenudeo)),
  homicide_raw = if (.N == 12L && all(is.finite(homicide_doloso))) sum(homicide_doloso) else NA_real_,
  total_crime_raw = if (.N == 12L && all(is.finite(total_reported_crimes))) sum(total_reported_crimes) else NA_real_,
  narcomenudeo_raw = if (.N == 12L && all(is.finite(narcomenudeo))) sum(narcomenudeo) else NA_real_
), by = .(cvegeo, year)]

keep <- c("cvegeo", "year", "security_public_broad_expenditure_real_2020",
          "total_expenditure_real_2020", "homicide_occurrence_deaths",
          "sesnsp_homicide_doloso", "sesnsp_total_reported_crimes", "sesnsp_narcomenudeo")
z <- merge(data.table::CJ(cvegeo = assignment$cvegeo, year = 2017:2024),
           panel[, ..keep], by = c("cvegeo", "year"), all.x = TRUE, sort = FALSE)
z <- merge(z, assignment, by = "cvegeo", all.x = TRUE, sort = FALSE)
z <- merge(z, coverage, by = c("cvegeo", "year"), all.x = TRUE, sort = FALSE)
stopifnot(nrow(z) == 2457L * 8L, !anyDuplicated(z[, .(cvegeo, year)]))
z[, sesnsp_valid_year := sesnsp_valid_year %in% TRUE]

# Independent monthly/annual reconciliation: no silent differences allowed.
for (v in c("homicide", "total_crime", "narcomenudeo")) {
  annual <- c(homicide = "sesnsp_homicide_doloso", total_crime = "sesnsp_total_reported_crimes",
              narcomenudeo = "sesnsp_narcomenudeo")[[v]]
  raw <- paste0(v, "_raw")
  both <- is.finite(z[[annual]]) & is.finite(z[[raw]])
  stopifnot(all(abs(z[[annual]][both] - z[[raw]][both]) < 1e-8))
}
stopifnot(all(z$security_public_broad_expenditure_real_2020 >= 0, na.rm = TRUE),
          all(z$homicide_occurrence_deaths >= 0, na.rm = TRUE))
z[, `:=`(
  security_pc = security_public_broad_expenditure_real_2020 / population_fixed,
  inegi_homicide = homicide_occurrence_deaths / population_fixed * 1e5,
  sesnsp_homicide_raw = homicide_raw / population_fixed * 1e5,
  total_crime_raw = total_crime_raw / population_fixed * 1e5,
  narcomenudeo_raw = narcomenudeo_raw / population_fixed * 1e5
)]
z[, security_log := log1p(security_pc)]
for (v in c("sesnsp_homicide", "total_crime", "narcomenudeo")) {
  z[, (v) := data.table::fifelse(sesnsp_valid_year, get(paste0(v, "_raw")), NA_real_)]
}
z[, security_zero_recorded := as.numeric(security_pc == 0)]
data.table::setorder(z, cvegeo, year)
write_model_input(z, "rd_withdrawal_2021_panel")

qa <- z[abs(running_2020) < 30000, .(
  municipalities = .N,
  security_observed = sum(is.finite(security_pc)),
  security_zero_recorded = sum(security_pc == 0, na.rm = TRUE),
  sesnsp_valid = sum(sesnsp_valid_year),
  sesnsp_blackout_municipalities = sum(blackout_months > 0, na.rm = TRUE),
  inegi_observed = sum(is.finite(inegi_homicide))
), by = .(year, side = ifelse(running_2020 >= 0, "above", "below"))]
write_tabular(qa, "diagnostics/rd_withdrawal_input_quality")
sources <- c(file.path(model_inputs_dir, "fortaseg_population_rd_rule_year_panel.parquet"),
             file.path(model_inputs_dir, "fiscal_adjustment_panel.parquet"), monthly_path)
manifest <- data.table::data.table(path = sub(paste0(root, "/"), "", sources, fixed = TRUE),
                                   md5 = unname(tools::md5sum(sources)),
                                   bytes = file.info(sources)$size)
write_tabular(manifest, "diagnostics/rd_withdrawal_source_manifest")
