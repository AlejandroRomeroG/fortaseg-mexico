source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
load_required_packages()
setup_processed_dirs()

zip_path <- file.path(raw_dir, "efipem", "conjunto_de_datos_efipem_municipal_csv.zip")
members <- zip_members(zip_path)
data_members <- members[grepl("^conjunto_de_datos/efipem_municipal_anual_tr_cifra_[0-9]{4}\\.csv$", Name), Name]
years <- as.integer(sub(".*_([0-9]{4})\\.csv$", "\\1", data_members))
keep <- years >= 2015
data_members <- data_members[keep]
years <- years[keep]

efipem <- data.table::rbindlist(lapply(seq_along(data_members), function(i) {
  message("Reading EFIPEM ", years[i])
  dt <- read_zip_member(zip_path, data_members[i])
  data.table::setnames(dt, clean_names(names(dt)))
  dt[, source_member := data_members[i]]
  dt
}), fill = TRUE)

efipem[, `:=`(
  year = as.integer(anio),
  cvegeo = std_cvegeo_from_any(cvegeo),
  cve_ent = std_cve_ent(cve_ent),
  cve_mun = std_cve_mun(cve_mun),
  value_nominal = parse_number(valor),
  description_key = name_key(descripcion_categoria)
)]
efipem <- efipem[, .(
  year, cvegeo, cve_ent, cve_mun,
  topic = tema,
  category = categoria,
  category_description = descripcion_categoria,
  description_key,
  value_nominal,
  status = estatus,
  source_member
)]

summary <- efipem[, .(
  total_revenue = sum(value_nominal[topic == "Ingresos" & category == "Tema" & grepl("total.*ingres", description_key)], na.rm = TRUE),
  total_expenditure = sum(value_nominal[topic == "Egresos" & category == "Tema" & grepl("total.*egres", description_key)], na.rm = TRUE),
  security_keyword_expenditure = sum(value_nominal[
    topic == "Egresos" &
      grepl("seguridad|polic|proteccion seguridad|defensa seguridad", description_key)
  ], na.rm = TRUE),
  federal_transfer_keyword_revenue = sum(value_nominal[
    topic == "Ingresos" &
      grepl("participaciones|aportaciones|convenios|federal", description_key)
  ], na.rm = TRUE)
), by = .(year, cvegeo, cve_ent, cve_mun)]

security_lines <- efipem[
  topic == "Egresos" & grepl("seguridad|polic|proteccion seguridad|defensa seguridad", description_key)
]

write_tabular(efipem, "efipem/efipem_municipal_annual_long_2015_onward", csv = FALSE, parquet = TRUE)
write_tabular(summary, "efipem/efipem_municipal_annual_summary_2015_onward", csv = TRUE, parquet = TRUE)
write_tabular(security_lines, "efipem/efipem_security_keyword_lines_2015_onward", csv = FALSE, parquet = TRUE)

diag <- summary[, .(
  municipalities = data.table::uniqueN(cvegeo),
  total_revenue = sum(total_revenue, na.rm = TRUE),
  total_expenditure = sum(total_expenditure, na.rm = TRUE),
  security_keyword_expenditure = sum(security_keyword_expenditure, na.rm = TRUE)
), by = year][order(year)]
write_tabular(diag, "efipem/efipem_summary_diagnostics", csv = TRUE, parquet = TRUE)

write_build_manifest()

