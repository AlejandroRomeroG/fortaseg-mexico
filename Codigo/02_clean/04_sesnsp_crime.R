source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
load_required_packages()
setup_processed_dirs()

path <- file.path(raw_dir, "sesnsp_crime", "IDM_NM_dic25_incidencia_delictiva_municipal.csv")
crime <- read_csv_auto(path)
data.table::setnames(crime, clean_names(names(crime)))

month_cols <- c("enero", "febrero", "marzo", "abril", "mayo", "junio",
                "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre")
text_cols <- intersect(c(
  "entidad", "municipio", "bien_juridico_afectado",
  "tipo_de_delito", "subtipo_de_delito", "modalidad"
), names(crime))
for (nm in text_cols) data.table::set(crime, j = nm, value = clean_text(crime[[nm]]))
for (nm in month_cols) data.table::set(crime, j = nm, value = fifelse(is.na(crime[[nm]]), 0, as.numeric(crime[[nm]])))

crime[, cvegeo := std_cvegeo_from_any(cve_municipio)]
crime[, cve_ent := substr(cvegeo, 1, 2)]
crime[, cve_mun := substr(cvegeo, 3, 5)]
crime[, annual_count := rowSums(.SD, na.rm = TRUE), .SDcols = month_cols]
crime[, municipality_key_audit := name_key(municipio)]
crime[, nonmunicipal_record := is.na(cvegeo) |
  cve_mun %in% c("000", "998", "999") |
  municipality_key_audit %in% c("no especificado", "otros municipios")]
crime[, exclusion_reason := data.table::fifelse(
  nonmunicipal_record,
  "nonmunicipal_sesnsp_aggregate_or_unspecified",
  NA_character_
)]

offense_cols <- c("bien_juridico_afectado", "tipo_de_delito", "subtipo_de_delito", "modalidad")
offense_lookup <- unique(crime[, offense_cols, with = FALSE])
offense_lookup[, offense_key := name_key(paste(tipo_de_delito, subtipo_de_delito, modalidad, sep = " | "))]
offense_lookup[, tipo_key := name_key(tipo_de_delito)]
offense_lookup[, subtipo_key := name_key(subtipo_de_delito)]
crime <- merge(crime, offense_lookup, by = offense_cols, all.x = TRUE, sort = FALSE)
crime_municipal <- crime[nonmunicipal_record == FALSE]
crime_nonmunicipal <- crime[nonmunicipal_record == TRUE]

annual_offense <- crime_municipal[, .(
  year = ano,
  cvegeo, cve_ent, cve_mun,
  state_name = entidad,
  municipality_name = municipio,
  legal_good = bien_juridico_afectado,
  crime_type = tipo_de_delito,
  crime_subtype = subtipo_de_delito,
  modality = modalidad,
  offense_key,
  count = annual_count
)]
annual_offense_excluded <- crime_nonmunicipal[, .(
  year = ano,
  cvegeo, cve_ent, cve_mun,
  state_name = entidad,
  municipality_name = municipio,
  legal_good = bien_juridico_afectado,
  crime_type = tipo_de_delito,
  crime_subtype = subtipo_de_delito,
  modality = modalidad,
  offense_key,
  count = annual_count,
  exclusion_reason
)]

selected <- crime_municipal[, .(
  homicide_doloso = sum(annual_count[tipo_key == "homicidio" & subtipo_key == "homicidio doloso"], na.rm = TRUE),
  homicide_culposo = sum(annual_count[tipo_key == "homicidio" & subtipo_key == "homicidio culposo"], na.rm = TRUE),
  femicide = sum(annual_count[tipo_key == "feminicidio"], na.rm = TRUE),
  narcomenudeo = sum(annual_count[tipo_key == "narcomenudeo"], na.rm = TRUE),
  extortion = sum(annual_count[tipo_key == "extorsion"], na.rm = TRUE),
  kidnapping = sum(annual_count[tipo_key == "secuestro"], na.rm = TRUE),
  vehicle_theft = sum(annual_count[tipo_key == "robo" & subtipo_key == "robo vehiculo automotor"], na.rm = TRUE),
  business_robbery = sum(annual_count[tipo_key == "robo" & subtipo_key == "robo negocio"], na.rm = TRUE),
  total_reported_crimes = sum(annual_count, na.rm = TRUE)
), by = .(year = ano, cvegeo, cve_ent, cve_mun, state_name = entidad, municipality_name = municipio)]
selected_excluded <- crime_nonmunicipal[, .(
  homicide_doloso = sum(annual_count[tipo_key == "homicidio" & subtipo_key == "homicidio doloso"], na.rm = TRUE),
  homicide_culposo = sum(annual_count[tipo_key == "homicidio" & subtipo_key == "homicidio culposo"], na.rm = TRUE),
  femicide = sum(annual_count[tipo_key == "feminicidio"], na.rm = TRUE),
  narcomenudeo = sum(annual_count[tipo_key == "narcomenudeo"], na.rm = TRUE),
  extortion = sum(annual_count[tipo_key == "extorsion"], na.rm = TRUE),
  kidnapping = sum(annual_count[tipo_key == "secuestro"], na.rm = TRUE),
  vehicle_theft = sum(annual_count[tipo_key == "robo" & subtipo_key == "robo vehiculo automotor"], na.rm = TRUE),
  business_robbery = sum(annual_count[tipo_key == "robo" & subtipo_key == "robo negocio"], na.rm = TRUE),
  total_reported_crimes = sum(annual_count, na.rm = TRUE),
  exclusion_reason = first(exclusion_reason)
), by = .(year = ano, cvegeo, cve_ent, cve_mun, state_name = entidad, municipality_name = municipio)]

# Compact municipality-month outcomes used by the temporal RD design. Building
# one month at a time avoids materializing the full offense-by-month long file.
selected_monthly <- data.table::rbindlist(lapply(seq_along(month_cols), function(m) {
  value_col <- month_cols[[m]]
  out <- crime_municipal[, .(
    homicide_doloso = sum(get(value_col)[tipo_key == "homicidio" & subtipo_key == "homicidio doloso"], na.rm = TRUE),
    homicide_culposo = sum(get(value_col)[tipo_key == "homicidio" & subtipo_key == "homicidio culposo"], na.rm = TRUE),
    femicide = sum(get(value_col)[tipo_key == "feminicidio"], na.rm = TRUE),
    narcomenudeo = sum(get(value_col)[tipo_key == "narcomenudeo"], na.rm = TRUE),
    extortion = sum(get(value_col)[tipo_key == "extorsion"], na.rm = TRUE),
    kidnapping = sum(get(value_col)[tipo_key == "secuestro"], na.rm = TRUE),
    vehicle_theft = sum(get(value_col)[tipo_key == "robo" & subtipo_key == "robo vehiculo automotor"], na.rm = TRUE),
    business_robbery = sum(get(value_col)[tipo_key == "robo" & subtipo_key == "robo negocio"], na.rm = TRUE),
    total_reported_crimes = sum(get(value_col), na.rm = TRUE)
  ), by = .(
    year = ano, cvegeo, cve_ent, cve_mun,
    state_name = entidad, municipality_name = municipio
  )]
  out[, `:=`(
    month = as.integer(m),
    date = as.IDate(sprintf("%04d-%02d-01", year, m))
  )]
  out
}), fill = TRUE)
data.table::setcolorder(selected_monthly, c(
  "year", "month", "date", "cvegeo", "cve_ent", "cve_mun",
  "state_name", "municipality_name", "homicide_doloso",
  "homicide_culposo", "femicide", "narcomenudeo", "extortion",
  "kidnapping", "vehicle_theft", "business_robbery",
  "total_reported_crimes"
))
selected_monthly[, reporting_blackout := total_reported_crimes == 0]
data.table::setorder(selected_monthly, year, month, cvegeo)

write_monthly <- tolower(Sys.getenv("WRITE_SESNSP_MONTHLY", "false")) %in% c("true", "1", "yes", "si")
if (write_monthly) {
  monthly <- data.table::melt(
    crime_municipal[, c(
      "ano", "cvegeo", "cve_ent", "cve_mun", "entidad", "municipio",
      "bien_juridico_afectado", "tipo_de_delito", "subtipo_de_delito",
      "modalidad", "offense_key", month_cols
    ), with = FALSE],
    id.vars = c(
      "ano", "cvegeo", "cve_ent", "cve_mun", "entidad", "municipio",
      "bien_juridico_afectado", "tipo_de_delito", "subtipo_de_delito",
      "modalidad", "offense_key"
    ),
    measure.vars = month_cols,
    variable.name = "month_name",
    value.name = "count"
  )
  monthly[, month := match(month_name, month_cols)]
  monthly[, date := as.IDate(sprintf("%04d-%02d-01", ano, month))]
  data.table::setnames(monthly, c("ano", "entidad", "municipio"), c("year", "state_name", "municipality_name"))
  data.table::setcolorder(monthly, intersect(c(
    "year", "month", "date", "cvegeo", "cve_ent", "cve_mun", "state_name",
    "municipality_name", "bien_juridico_afectado", "tipo_de_delito",
    "subtipo_de_delito", "modalidad", "offense_key", "count"
  ), names(monthly)))
  write_tabular(monthly, "sesnsp_crime/sesnsp_crime_municipality_month_offense", csv = FALSE, parquet = TRUE)
}
write_tabular(annual_offense, "sesnsp_crime/sesnsp_crime_municipality_year_offense", csv = FALSE, parquet = TRUE)
write_tabular(annual_offense_excluded, "sesnsp_crime/sesnsp_nonmunicipal_year_offense_excluded", csv = TRUE, parquet = TRUE)
write_tabular(selected, "sesnsp_crime/sesnsp_selected_outcomes_municipality_year", csv = TRUE, parquet = TRUE)
write_tabular(selected_excluded, "sesnsp_crime/sesnsp_nonmunicipal_selected_outcomes_excluded", csv = TRUE, parquet = TRUE)
write_tabular(selected_monthly, "sesnsp_crime/sesnsp_selected_outcomes_municipality_month", csv = FALSE, parquet = TRUE)

diag <- selected[, .(
  municipalities = data.table::uniqueN(cvegeo),
  homicide_doloso = sum(homicide_doloso, na.rm = TRUE),
  narcomenudeo = sum(narcomenudeo, na.rm = TRUE),
  total_reported_crimes = sum(total_reported_crimes, na.rm = TRUE)
), by = year][order(year)]
write_tabular(diag, "sesnsp_crime/sesnsp_selected_outcomes_diagnostics", csv = TRUE, parquet = TRUE)

write_build_manifest()
