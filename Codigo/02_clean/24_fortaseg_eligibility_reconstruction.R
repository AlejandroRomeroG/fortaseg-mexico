source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
load_required_packages()
setup_processed_dirs()

read_processed <- function(relative_path) {
  path <- file.path(processed_dir, relative_path)
  if (!file.exists(path)) stop("Missing processed input: ", path, call. = FALSE)
  data.table::as.data.table(arrow::read_parquet(path))
}

lineamientos_path <- function(year) {
  file.path(raw_dir, "fortaseg", sprintf("dof_fortaseg_%d_lineamientos_print.html", year))
}

official_urls <- c(
  `2016` = "https://sidof.segob.gob.mx/notas/docFuente/5423083",
  `2017` = "https://sidof.segob.gob.mx/notas/docFuente/5469803",
  `2018` = "https://sidof.segob.gob.mx/notas/docFuente/5511476",
  `2019` = "https://sidof.segob.gob.mx/notas/docFuente/5550497",
  `2020` = "https://sidof.segob.gob.mx/notas/docFuente/5584605"
)

presentation_2019 <- first_existing(c(
  file.path(
    raw_dir, "fortaseg", "round4_exhaustive_search", "downloads",
    "fortaseg_2019_dir__Y73RWKAPO6HDCZH7UXAQK4UFZWAJXHIC__PRESENTACION_FASP_FORTASEG_2019.pdf"
  ),
  file.path(
    raw_dir, "fortaseg", "round2_web_search_gobmx",
    "454676__PRESENTACION_FASP-FORTASEG_2019.pdf"
  )
))
if (is.na(presentation_2019)) {
  stop("Missing the official 2019 FASP-FORTASEG presentation.", call. = FALSE)
}

allocations <- read_processed("fortaseg/fortaseg_allocations_municipality_year.parquet")
allocations[, `:=`(
  year = as.integer(year),
  cvegeo = std_cvegeo_from_any(cvegeo),
  amount_nominal = as.numeric(amount_nominal)
)]
observed <- allocations[, .(
  amount_nominal = sum(amount_nominal, na.rm = TRUE),
  allocation_records = .N,
  observed_recipient = as.integer(sum(amount_nominal, na.rm = TRUE) > 0)
), by = .(year, cvegeo)]

geo <- read_processed("crosswalks/municipalities_2020_inegi.parquet")
geo[, cvegeo := std_cvegeo_from_any(cvegeo)]
geo <- unique(geo[, .(cvegeo, cve_ent, cve_mun, state_name, municipality_name)], by = "cvegeo")

build_population_panel <- function(rule_year, population_year, relative_path, source_id) {
  pop <- read_processed(relative_path)
  pop[, `:=`(
    cvegeo = std_cvegeo_from_any(cvegeo),
    year = as.integer(year),
    population = as.numeric(population)
  )]
  pop <- pop[year == population_year, .(cvegeo, population)]
  if (pop[, anyDuplicated(cvegeo)] > 0L) {
    stop("Population is not unique for FORTASEG rule year ", rule_year, ".", call. = FALSE)
  }
  out <- merge(pop, geo, by = "cvegeo", all.x = TRUE, sort = FALSE)
  out[, `:=`(
    rule_year = as.integer(rule_year),
    population_reference_year = as.integer(population_year),
    population_source_id = source_id
  )]
  out[]
}

panel <- data.table::rbindlist(list(
  build_population_panel(
    2019L, 2018L,
    "conapo/population_municipality_year_rule_vintage_2010_2030.parquet",
    "CONAPO_municipal_2010_2030_archived_2013"
  ),
  build_population_panel(
    2020L, 2019L,
    "conapo/population_municipality_year_rule_vintage_2015_2030.parquet",
    "CONAPO_municipal_2015_2030_files_2019_08_23"
  )
), use.names = TRUE, fill = TRUE)

panel <- merge(
  panel,
  observed[year %in% c(2019L, 2020L)],
  by.x = c("rule_year", "cvegeo"),
  by.y = c("year", "cvegeo"),
  all.x = TRUE,
  sort = FALSE
)
panel[, `:=`(
  amount_nominal = data.table::fcoalesce(amount_nominal, 0),
  allocation_records = data.table::fcoalesce(allocation_records, 0L),
  observed_recipient = data.table::fcoalesce(observed_recipient, 0L),
  criterion_population_100k = as.integer(population >= 100000),
  criterion_population_50k = as.integer(population >= 50000)
)]

missing_observed <- observed[
  year %in% c(2019L, 2020L) & observed_recipient == 1L &
    !paste(year, cvegeo) %in% paste(panel$rule_year, panel$cvegeo)
]
if (nrow(missing_observed)) {
  stop("Observed 2019/2020 recipients are missing from the historical population universe.", call. = FALSE)
}

roster_path <- file.path(root, "Datos", "metadata", "fortaseg_2019_special_criterion_roster.csv")
special_2019 <- data.table::fread(
  roster_path,
  encoding = "UTF-8",
  colClasses = list(character = "cvegeo")
)
special_2019[, `:=`(
  cvegeo = std_cvegeo_from_any(cvegeo),
  population_2018_official = as.numeric(population_2018_official),
  border_flag = as.integer(border_flag),
  port_flag = as.integer(port_flag),
  tourism_specialization_index = as.numeric(tourism_specialization_index),
  antisocial_pct = as.numeric(antisocial_pct),
  source_pdf_page = as.integer(source_pdf_page)
)]

expected_special_counts <- c(MF = 2L, MPto = 3L, MET = 13L)
actual_special_counts <- special_2019[, .N, by = criterion_code]
actual_special_counts[, expected := expected_special_counts[criterion_code]]
if (
  special_2019[, anyDuplicated(cvegeo)] > 0L ||
    nrow(special_2019) != 18L ||
    actual_special_counts[, any(is.na(expected) | N != expected)]
) {
  stop("The transcribed 2019 special-criterion roster does not match the official 2/3/13 sets.", call. = FALSE)
}

special_2019[, criterion_rule_pass := data.table::fcase(
  criterion_code == "MF",
  population_2018_official >= 50000 & border_flag == 1L & antisocial_pct > 89.15,
  criterion_code == "MPto",
  population_2018_official >= 50000 & port_flag == 1L & antisocial_pct > 89.15,
  criterion_code == "MET",
  population_2018_official >= 50000 & tourism_specialization_index > 1.1 & antisocial_pct > 89.15,
  default = FALSE
)]
if (special_2019[, any(!criterion_rule_pass)]) {
  stop("At least one transcribed 2019 special-criterion row fails its published threshold.", call. = FALSE)
}

special_2019_audit <- merge(
  special_2019,
  panel[rule_year == 2019L, .(
    cvegeo,
    population_2018_reconstructed = population,
    observed_recipient
  )],
  by = "cvegeo",
  all.x = TRUE,
  sort = FALSE
)
special_2019_audit[, `:=`(
  population_rounding_match = round(population_2018_reconstructed) == population_2018_official,
  source_document = normalizePath(presentation_2019, winslash = "/", mustWork = TRUE),
  source_official_url = "https://www.secretariadoejecutivo.gob.mx/fasp-fortaseg-2019/PRESENTACION_FASP_FORTASEG_2019.pdf",
  evidence_tier = "official_complete_component_roster_with_selected_input_values",
  independent_full_universe_recalculation = FALSE
)]
if (special_2019_audit[, any(!population_rounding_match | observed_recipient != 1L)]) {
  stop("The 2019 component roster does not align with population or observed receipt.", call. = FALSE)
}

panel[, `:=`(
  criterion_2019_mf = data.table::fifelse(
    rule_year == 2019L,
    as.integer(cvegeo %in% special_2019[criterion_code == "MF", cvegeo]),
    NA_integer_
  ),
  criterion_2019_mpto = data.table::fifelse(
    rule_year == 2019L,
    as.integer(cvegeo %in% special_2019[criterion_code == "MPto", cvegeo]),
    NA_integer_
  ),
  criterion_2019_met = data.table::fifelse(
    rule_year == 2019L,
    as.integer(cvegeo %in% special_2019[criterion_code == "MET", cvegeo]),
    NA_integer_
  )
)]
panel[, criterion_2019_union := data.table::fifelse(
  rule_year == 2019L,
  as.integer(
    criterion_population_100k == 1L |
      criterion_2019_mf == 1L |
      criterion_2019_mpto == 1L |
      criterion_2019_met == 1L
  ),
  NA_integer_
)]
panel[, `:=`(
  reconstructed_population_lower_bound = criterion_population_100k,
  reconstructed_full_selection = data.table::fifelse(
    rule_year == 2019L,
    criterion_2019_union,
    NA_integer_
  ),
  reconstruction_status = data.table::fcase(
    rule_year == 2019L, "full_union_reconstructed_from_official_component_rosters",
    rule_year == 2020L & criterion_population_100k == 1L, "selected_by_independently_reconstructed_population_rule",
    rule_year == 2020L & observed_recipient == 1L, "observed_special_selection_component_not_yet_identified",
    default = "full_2020_rule_unresolved_below_population_threshold"
  ),
  reconstruction_evidence_tier = data.table::fcase(
    rule_year == 2019L, "historical_population_plus_official_complete_component_rosters",
    default = "historical_population_only_lower_bound"
  )
)]
data.table::setorder(panel, rule_year, cvegeo)

formula_row <- function(
  year, selection_stage, criterion_code, criterion_name,
  parent_weight_pct = NA_real_, effective_weight_pct = NA_real_,
  rule_expression, population_reference_year = NA_integer_,
  measurement_period = NA_character_, source_input,
  source_cut_date = NA_character_, availability, blocker = NA_character_
) {
  data.table::data.table(
    year = as.integer(year),
    selection_stage,
    criterion_code,
    criterion_name,
    parent_weight_pct = as.numeric(parent_weight_pct),
    effective_weight_pct = as.numeric(effective_weight_pct),
    rule_expression,
    population_reference_year = as.integer(population_reference_year),
    measurement_period,
    source_input,
    source_cut_date,
    availability,
    blocker,
    lineamientos_document = normalizePath(
      lineamientos_path(year), winslash = "/", mustWork = TRUE
    ),
    official_url = unname(official_urls[as.character(year)])
  )
}

formula_inventory <- data.table::rbindlist(list(
  formula_row(2016, "principal_top_300", "P", "Poblacion", 20, 20,
              "(P_m / P_nacional) * 0.20", 2015, NA,
              "CONAPO projection by municipality", NA, "public_population_available"),
  formula_row(2016, "principal_top_300", "ID_actual", "Incidencia actual de alto impacto", 40, 12,
              "Nationally normalized municipal high-impact crime rate; internal weight 0.30", 2015,
              "2014-12-01 to 2015-11-30", "SESNSP/CNI municipal crime", "2015-11-30",
              "historical_input_vintage_missing", "Need the rule-date municipal crime extract and offense mapping."),
  formula_row(2016, "principal_top_300", "ID_disminucion", "Disminucion de incidencia", 40, 28,
              "Positive-transformed and nationally normalized year-on-year decline; internal weight 0.70", 2015,
              "2013-12-01 to 2014-11-30 versus 2014-12-01 to 2015-11-30", "SESNSP/CNI municipal crime", "2015-11-30",
              "historical_input_vintage_missing", "Need the rule-date extract and the exact transformed decline work file."),
  formula_row(2016, "principal_top_300", "CM_DT", "Destino turistico", 20, 5,
              "Binary destination flag * 0.25 within municipal characteristics", NA, "2014 roster",
              "SECTUR tourist-destination roster", NA, "historical_roster_missing", "Need the 2014 municipal roster."),
  formula_row(2016, "principal_top_300", "CM_ZF", "Zona fronteriza", 20, 6,
              "Binary border or 20-km border-strip flag * 0.30", NA, NA,
              "INAFED", NA, "historical_roster_missing", "Need the annual INAFED roster or geometry work file."),
  formula_row(2016, "principal_top_300", "CM_Cb", "Conurbado", 20, 3,
              "Binary conurbation flag * 0.15", NA, NA,
              "CONAPO", NA, "historical_roster_missing", "Need the annual conurbation roster."),
  formula_row(2016, "principal_top_300", "CM_PG", "Proximidad a alta incidencia", 20, 6,
              "Binary adjacency-to-high-incidence flag * 0.30", NA, "2014-12-01 to 2015-11-30",
              "SESNSP/CNI crime plus municipal adjacency", "2015-11-30", "work_file_missing",
              "Need the high-incidence cutoff, adjacency matrix, and resulting roster."),
  formula_row(2016, "principal_top_300", "EF", "Estado de fuerza", 20, 20,
              "Normalized (municipal police + state police allocated 30% by population and 70% by crime) * 0.20", 2015, NA,
              "RNPSP/CNI and state-deployed police", "2015-11-30", "administrative_input_missing",
              "Municipal and state-deployed police counts are not in the public files."),
  formula_row(2016, "complement_84", "COMP_SUBSEMUN", "Complemento SUBSEMUN 2015", NA, NA,
              "84 records that qualified for the 2015 SUBSEMUN second transfer but did not receive it", NA, "SUBSEMUN 2015 close",
              "Administrative second-transfer compliance roster", NA, "official_result_roster_available",
              "The underlying compliance work file is still missing."),

  formula_row(2017, "top_300", "P", "Poblacion", 20, 20,
              "(P_m / P_nacional) * 0.20", 2016, NA,
              "CONAPO projection by municipality", NA, "public_population_available"),
  formula_row(2017, "top_300", "ID_actual", "Incidencia actual de alto impacto", 40, 12,
              "Nationally normalized municipal high-impact crime rate; internal weight 0.30", 2016,
              "2015-12-01 to 2016-11-30", "SESNSP/CNI municipal crime", "2016-11-30",
              "historical_input_vintage_missing", "Need the rule-date municipal crime extract and offense mapping."),
  formula_row(2017, "top_300", "ID_disminucion", "Disminucion de incidencia", 40, 28,
              "Positive-transformed and nationally normalized year-on-year decline; internal weight 0.70", 2016,
              "2014-12-01 to 2015-11-30 versus 2015-12-01 to 2016-11-30", "SESNSP/CNI municipal crime", "2016-11-30",
              "historical_input_vintage_missing", "Need the exact transformed decline work file."),
  formula_row(2017, "top_300", "CM_DT", "Destino turistico", 20, 2.5,
              "Binary destination flag * 0.125", NA, "2015 roster", "SECTUR", NA,
              "historical_roster_missing", "Need the 2015 destination roster."),
  formula_row(2017, "top_300", "CM_ZF", "Zona fronteriza", 20, 3,
              "Binary border or 20-km border-strip flag * 0.15", NA, NA, "INAFED/INEGI", NA,
              "historical_roster_missing", "Need the annual border roster."),
  formula_row(2017, "top_300", "CM_Cb", "Conurbado", 20, 1.5,
              "Binary conurbation flag * 0.075", NA, "2015 roster", "CONAPO", NA,
              "historical_roster_missing", "Need the annual conurbation roster."),
  formula_row(2017, "top_300", "CM_PG", "Proximidad a alta incidencia", 20, 3,
              "Binary adjacency-to-high-incidence flag * 0.15", NA, "2015-12-01 to 2016-11-30",
              "SESNSP/CNI crime plus adjacency", "2016-11-30", "work_file_missing",
              "Need the high-incidence cutoff, adjacency matrix, and resulting roster."),
  formula_row(2017, "top_300", "CM_CE", "Crecimiento economico", 20, 10,
              "Municipal GDP share * 0.50", NA, "2015 estimate", "UNAM municipal GDP research project", NA,
              "historical_input_missing", "Need the municipal GDP file used by SESNSP."),
  formula_row(2017, "top_300", "EF", "Estado de fuerza", 20, 20,
              "Normalized (municipal police + state police allocated 30% by population and 70% by crime) * 0.20", 2016, NA,
              "RNPSP/CNI and state-deployed police", "2016-11-30", "administrative_input_missing",
              "Municipal and state-deployed police counts are not public."),

  formula_row(2018, "top_300_after_exclusions", "P", "Poblacion", 30, 30,
              "(P_m / P_nacional) * 0.30", 2017, NA, "CONAPO", NA, "public_population_available"),
  formula_row(2018, "top_300_after_exclusions", "ID_actual", "Incidencia actual de alto impacto", 20, 10,
              "Nationally normalized municipal high-impact crime rate; internal weight 0.50", 2017,
              "2016-12-01 to 2017-11-30", "SESNSP/CNI municipal crime", "2017-11-30",
              "historical_input_vintage_missing", "Need the rule-date crime extract."),
  formula_row(2018, "top_300_after_exclusions", "ID_disminucion", "Disminucion de incidencia", 20, 10,
              "Positive-transformed and nationally normalized year-on-year decline; internal weight 0.50", 2017,
              "2015-12-01 to 2016-11-30 versus 2016-12-01 to 2017-11-30", "SESNSP/CNI municipal crime", "2017-11-30",
              "historical_input_vintage_missing", "Need the exact transformed decline work file."),
  formula_row(2018, "top_300_after_exclusions", "COP_confiabilidad", "Confiabilidad policial", 30, 15,
              "Approved active municipal/state-deployed police share * 0.50", 2017, NA,
              "RNPSP/CNI/CNCA and state-deployed police", "2017-11-30", "administrative_input_missing",
              "Control-confidence and deployed-police counts are missing."),
  formula_row(2018, "top_300_after_exclusions", "COP_capacidad", "Capacidad policial", 30, 15,
              "Approved active police relative to the 1.3-per-1,000 minimum standard * 0.50", 2017, NA,
              "RNPSP/CNI/CNCA and CONAPO", "2017-11-30", "administrative_input_missing",
              "Approved active police counts are missing."),
  formula_row(2018, "top_300_after_exclusions", "CMET_PIB", "PIB municipal", 15, 5.25,
              "Municipal GDP share * 0.35 within economic-tourism", NA, "2016 estimate",
              "UNAM municipal GDP research project", NA, "historical_input_missing", "Need the exact municipal GDP file."),
  formula_row(2018, "top_300_after_exclusions", "CMET_DT", "Destino turistico o pueblo magico", 15, 5.25,
              "Population-weighted destination/pueblo-magico indicator * 0.35", 2017, "2016 rosters",
              "SECTUR and CONAPO", NA, "historical_roster_missing", "Need both 2016 rosters."),
  formula_row(2018, "top_300_after_exclusions", "CMET_IH", "Infraestructura hotelera", 15, 4.5,
              "Municipal hotel-supply share * 0.30", NA, "2017 yearbooks",
              "INEGI state statistical yearbooks", NA, "historical_input_missing", "Need the municipal hotel-supply table."),
  formula_row(2018, "top_300_after_exclusions", "CMGEO_ZF", "Zona fronteriza", 5, 1.75,
              "Population-weighted border flag * 0.35", 2017, NA, "INAFED/INEGI and CONAPO", NA,
              "historical_roster_missing", "Need the annual border roster."),
  formula_row(2018, "top_300_after_exclusions", "CMGEO_Cb", "Conurbado", 5, 1.5,
              "Population-weighted conurbation flag * 0.30", 2017, "SUN 2015 / MGN 2017",
              "CONAPO/INEGI", NA, "historical_roster_missing", "Need the annual conurbation roster."),
  formula_row(2018, "top_300_after_exclusions", "CMGEO_PG", "Proximidad a alta incidencia", 5, 1.75,
              "Population-weighted adjacency-to-high-incidence flag * 0.35", 2017, "2016-12-01 to 2017-11-30",
              "SESNSP/CNI crime plus adjacency", "2017-11-30", "work_file_missing",
              "Need the high-incidence cutoff and adjacency work file."),

  formula_row(2019, "set_union", "MP", "Poblacion", NA, NA,
              "Population in 2018 >= 100,000", 2018, NA, "CONAPO", NA,
              "independently_reconstructed", NA),
  formula_row(2019, "set_union", "MF", "Fronterizo", NA, NA,
              "Population >= 50,000; border/20-km strip; antisocial conduct > 89.15%", 2018, "ENVIPE 2018",
              "CONAPO, INAFED, ENVIPE", NA, "official_complete_component_roster_available",
              "Full-universe raw INAFED/ENVIPE recomputation remains unavailable."),
  formula_row(2019, "set_union", "MPto", "Puerto", NA, NA,
              "Population >= 50,000; port; antisocial conduct > 89.15%", 2018, "RNC 2017 / ENVIPE 2018",
              "CONAPO, INEGI RNC, ENVIPE", NA, "official_complete_component_roster_available",
              "Full-universe raw port/ENVIPE recomputation remains unavailable."),
  formula_row(2019, "set_union", "MET", "Especializacion turistica", NA, NA,
              "Population >= 50,000; tourism specialization index > 1.1; antisocial conduct > 89.15%", 2018, "DENUE / ENVIPE 2018",
              "CONAPO, DENUE, ENVIPE", NA, "official_complete_component_roster_available",
              "Full-universe raw DENUE/ENVIPE recomputation remains unavailable."),

  formula_row(2020, "set_union", "MP", "Poblacion", NA, NA,
              "Population in 2019 >= 100,000", 2019, NA, "CONAPO", NA,
              "independently_reconstructed", NA),
  formula_row(2020, "set_union", "MPIDC", "Premio por desempeno", NA, NA,
              "Population >= 50,000 and police rate, crime decline, CUP progress, and control-confidence progress all above their national averages", 2019,
              "Crime: 2017-10 to 2018-09 versus 2018-10 to 2019-09",
              "CNI/RNPSP, CNCA, state-deployed police, SESNSP crime", "2019-09-30",
              "administrative_input_missing", "Police, CUP, and control-confidence municipal work files are missing."),
  formula_row(2020, "set_union", "MPTID", "Turistico con alta incidencia", NA, NA,
              "Population >= 50,000; tourist; high-impact crime >= national average in both 12-month periods", 2019,
              "2017-10 to 2018-09 and 2018-10 to 2019-09", "SECTUR and SESNSP/CNI", "2019-09-30",
              "historical_roster_and_input_vintage_missing", "Need the SECTUR roster and rule-date crime extract."),
  formula_row(2020, "set_union", "MPFID", "Fronterizo con alta incidencia", NA, NA,
              "Population >= 50,000; border/20-km strip; high-impact crime >= national average", 2019,
              "2017-10 to 2018-09 and 2018-10 to 2019-09", "INAFED and SESNSP/CNI", "2019-09-30",
              "historical_roster_and_input_vintage_missing", "Need the INAFED roster and rule-date crime extract."),
  formula_row(2020, "set_union", "MPCPG", "Conurbado y proximidad geografica", NA, NA,
              "Population >= 50,000; conurbated; adjacent to a municipality above the national crime SD; own crime >= national average", 2019,
              "2018-10 to 2019-09", "SUN 2018, SESNSP/CNI crime, municipal adjacency", "2019-09-30",
              "work_file_missing", "Need the conurbation roster, adjacency matrix, crime vintage, and component result."),
  formula_row(2020, "set_union", "MCAP", "Capital estatal", NA, NA,
              "Municipal seat is the state capital", NA, NA, "INEGI", NA,
              "historical_roster_missing", "Need the exact capital roster used by SESNSP, including treatment of Mexico City.")
), use.names = TRUE, fill = TRUE)
data.table::setorder(formula_inventory, year, selection_stage, criterion_code)

weight_audit <- formula_inventory[
  year %in% 2016:2018 & !is.na(effective_weight_pct),
  .(effective_weight_sum = sum(effective_weight_pct)),
  by = year
]
if (weight_audit[, any(abs(effective_weight_sum - 100) > 1e-10)]) {
  stop("Eligibility leaf weights do not sum to 100 for 2016-2018.", call. = FALSE)
}

metric_row <- function(year_value, spec_id, prediction = NULL, status, evidence_tier,
                       independent_full_universe_recalculation, blocker = NA_character_) {
  dt <- panel[rule_year == year_value]
  observed_n <- if (year_value %in% c(2019L, 2020L)) {
    dt[, sum(observed_recipient)]
  } else {
    observed[year == year_value, uniqueN(cvegeo[observed_recipient == 1L])]
  }
  if (is.null(prediction)) {
    return(data.table::data.table(
      year = as.integer(year_value), spec_id, status, evidence_tier,
      independent_full_universe_recalculation,
      universe_municipalities = if (nrow(dt)) nrow(dt) else NA_integer_,
      observed_beneficiaries = as.integer(observed_n),
      predicted_beneficiaries = NA_integer_, true_positive = NA_integer_,
      false_positive = NA_integer_, false_negative = NA_integer_, true_negative = NA_integer_,
      precision = NA_real_, recall = NA_real_, specificity = NA_real_, jaccard = NA_real_,
      exact_match = NA, blocker
    ))
  }
  prediction <- as.integer(prediction)
  truth <- as.integer(dt$observed_recipient)
  tp <- sum(prediction == 1L & truth == 1L)
  fp <- sum(prediction == 1L & truth == 0L)
  fn <- sum(prediction == 0L & truth == 1L)
  tn <- sum(prediction == 0L & truth == 0L)
  data.table::data.table(
    year = as.integer(year_value), spec_id, status, evidence_tier,
    independent_full_universe_recalculation,
    universe_municipalities = nrow(dt),
    observed_beneficiaries = sum(truth),
    predicted_beneficiaries = sum(prediction),
    true_positive = tp, false_positive = fp, false_negative = fn, true_negative = tn,
    precision = if ((tp + fp) > 0) tp / (tp + fp) else NA_real_,
    recall = if ((tp + fn) > 0) tp / (tp + fn) else NA_real_,
    specificity = if ((tn + fp) > 0) tn / (tn + fp) else NA_real_,
    jaccard = if ((tp + fp + fn) > 0) tp / (tp + fp + fn) else NA_real_,
    exact_match = fp == 0L && fn == 0L,
    blocker
  )
}

validation <- data.table::rbindlist(list(
  metric_row(2016L, "full_principal_index_plus_complement", status = "blocked",
             evidence_tier = "formula_documented_result_rosters_observed",
             independent_full_universe_recalculation = FALSE,
             blocker = "RNPSP state-force inputs, historical crime/municipal-characteristic work files, and SUBSEMUN compliance file."),
  metric_row(2017L, "full_top_300_index", status = "blocked",
             evidence_tier = "formula_documented_final_roster_observed",
             independent_full_universe_recalculation = FALSE,
             blocker = "RNPSP state-force inputs, historical crime/characteristic files, municipal GDP, and declined-participation file."),
  metric_row(2018L, "full_top_300_index_after_exclusions", status = "blocked",
             evidence_tier = "formula_documented_final_roster_observed",
             independent_full_universe_recalculation = FALSE,
             blocker = "RNPSP/CNCA police inputs, historical characteristic files, and RISS exclusion work file."),
  metric_row(2019L, "population_only_lower_bound",
             panel[rule_year == 2019L, criterion_population_100k], "complete_lower_bound",
             "independent_historical_population", TRUE),
  metric_row(2019L, "full_union_official_component_rosters",
             panel[rule_year == 2019L, criterion_2019_union], "exact_match",
             "independent_population_plus_official_complete_component_rosters", FALSE,
             "Exact final union is reproduced, but special criteria are not recalculated over the full raw universe."),
  metric_row(2020L, "population_only_lower_bound",
             panel[rule_year == 2020L, criterion_population_100k], "complete_lower_bound",
             "independent_historical_population", TRUE),
  metric_row(2020L, "full_six_criterion_union", status = "blocked",
             evidence_tier = "formula_documented_population_component_reconstructed",
             independent_full_universe_recalculation = FALSE,
             blocker = "MPIDC administrative inputs and historical tourism, border, conurbation, adjacency, capital, and crime work files.")
), use.names = TRUE, fill = TRUE)

expected_observed <- c(`2016` = 308L, `2017` = 300L, `2018` = 300L, `2019` = 252L, `2020` = 286L)
if (validation[, any(observed_beneficiaries != expected_observed[as.character(year)])]) {
  stop("Observed annual beneficiary counts differ from the official contract.", call. = FALSE)
}
if (!validation[year == 2019L & spec_id == "full_union_official_component_rosters", exact_match]) {
  stop("The reconstructed 2019 eligibility union does not exactly match the observed roster.", call. = FALSE)
}
if (!validation[year == 2020L & spec_id == "population_only_lower_bound",
                false_positive == 0L & true_positive == 238L & false_negative == 48L]) {
  stop("The 2020 population-rule lower bound does not match its expected contract.", call. = FALSE)
}

unresolved_2020 <- panel[
  rule_year == 2020L & observed_recipient == 1L & criterion_population_100k == 0L,
  .(
    rule_year, cvegeo, cve_ent, cve_mun, state_name, municipality_name,
    population_reference_year, population, population_source_id,
    observed_recipient, criterion_population_50k, criterion_population_100k,
    unresolved_criterion_codes = "MPIDC; MPTID; MPFID; MPCPG; MCAP",
    priority_paper_fields = paste(
      "component flags and selection reason; municipal/state-deployed police;",
      "national means; crime counts and decline; CUP; control confidence;",
      "tourism, border, conurbation, adjacency, capital flags; source and cut date"
    )
  )
]
data.table::setorder(unresolved_2020, cvegeo)
if (nrow(unresolved_2020) != 48L || unresolved_2020[, any(population < 50000 | population >= 100000)]) {
  stop("The unresolved 2020 special-selection roster does not contain the expected 48 municipalities in [50k,100k).", call. = FALSE)
}

write_tabular(
  formula_inventory,
  "fortaseg/fortaseg_eligibility_formula_inventory"
)
write_tabular(
  special_2019_audit,
  "fortaseg/fortaseg_2019_special_criterion_roster"
)
write_tabular(
  panel,
  "fortaseg/fortaseg_eligibility_reconstruction_municipality_year"
)
write_tabular(
  validation,
  "fortaseg/fortaseg_eligibility_reconstruction_validation"
)
write_tabular(
  unresolved_2020,
  "fortaseg/fortaseg_2020_unresolved_special_beneficiaries"
)

message("FORTASEG eligibility reconstruction complete.")
