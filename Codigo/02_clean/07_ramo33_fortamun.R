source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
load_required_packages()
setup_processed_dirs()

standardize_ramo33 <- function(dt, source_file) {
  data.table::setDT(dt)
  raw_names <- to_utf8(names(dt))
  blank_names <- is.na(raw_names) | trimws(raw_names) == ""
  raw_names[blank_names] <- sprintf("unnamed_col_%02d", which(blank_names))
  data.table::setnames(dt, clean_names(raw_names))
  dt[, source_file := normalizePath(source_file, winslash = "/", mustWork = FALSE)]

  rename_if_present <- function(old, new) {
    if (old %in% names(dt) && !(new %in% names(dt))) data.table::setnames(dt, old, new)
  }
  rename_if_present("ano", "ciclo")
  rename_if_present("trim", "trimestre")
  rename_if_present("entidad", "entidad_federativa")
  rename_if_present("clave_programa", "modalidad_pp")
  rename_if_present("descripcion_programa", "desc_pp")
  rename_if_present("recaudado_ministrado", "monto_recaudado")
  rename_if_present("aprobado", "monto_aprobado")
  rename_if_present("modificado", "monto_modificado")
  rename_if_present("comprometido", "monto_comprometido")
  rename_if_present("devengado", "monto_devengado")
  rename_if_present("ejercido", "monto_ejercido")
  rename_if_present("pagado", "monto_pagado")

  money_cols <- intersect(c(
    "monto_aprobado", "monto_modificado", "monto_recaudado",
    "monto_comprometido", "monto_devengado", "monto_ejercido", "monto_pagado"
  ), names(dt))
  for (nm in money_cols) dt[, (nm) := parse_number(get(nm))]

  if (!"id_entidad_federativa" %in% names(dt)) dt[, id_entidad_federativa := NA_integer_]
  if (!"id_municipio" %in% names(dt)) dt[, id_municipio := NA_integer_]
  dt[, cve_ent := std_cve_ent(id_entidad_federativa)]
  dt[, cve_mun := std_cve_mun(id_municipio)]
  dt[is.na(id_entidad_federativa) | is.na(id_municipio), `:=`(cve_ent = NA_character_, cve_mun = NA_character_)]
  dt[, cvegeo := fifelse(!is.na(cve_ent) & !is.na(cve_mun), paste0(cve_ent, cve_mun), NA_character_)]
  dt[]
}

read_ramo33_file <- function(path) {
  if (grepl("\\.zip$", path, ignore.case = TRUE)) {
    members <- zip_members(path)
    member <- members[grepl("ejercicio_del_gasto\\.csv$", Name, ignore.case = TRUE), Name][1]
    if (is.na(member)) member <- members[grepl("\\.csv$", Name, ignore.case = TRUE)][order(-Length), Name][1]
    if (is.na(member)) stop("No CSV data member found in ", path, call. = FALSE)
    standardize_ramo33(read_zip_member(path, member), path)
  } else if (grepl("\\.csv$", path, ignore.case = TRUE)) {
    standardize_ramo33(read_csv_auto(path), path)
  } else if (grepl("\\.xlsx$", path, ignore.case = TRUE)) {
    sh <- readxl::excel_sheets(path)[1]
    standardize_ramo33(data.table::as.data.table(readxl::read_excel(path, sheet = sh, col_types = "text", .name_repair = "minimal")), path)
  } else {
    data.table::data.table()
  }
}

is_state_government_record <- function(x) {
  grepl("gobierno|entidad", clean_text(x), ignore.case = TRUE)
}

first_nonmissing_text <- function(x) {
  x <- clean_text(x)
  x <- x[!is.na(x) & x != ""]
  if (length(x)) x[[1]] else NA_character_
}

fill_missing_cvegeo_by_name <- function(dt) {
  geo_path <- file.path(processed_dir, "crosswalks", "municipalities_2020_inegi.parquet")
  if (!file.exists(geo_path)) source_script("02_clean/02_crosswalks_conapo_deflators.R")
  geo <- data.table::as.data.table(arrow::read_parquet(geo_path))
  geo[, cvegeo := std_cvegeo_from_any(cvegeo)]
  geo[, `:=`(cve_ent = substr(cvegeo, 1, 2), cve_mun = substr(cvegeo, 3, 5))]
  geo[, state_key := state_key_standard(state_name)]
  geo[, municipality_key := name_key(municipality_name)]
  geo_match <- geo[, .(
    cvegeo_match = cvegeo,
    cve_ent_match = cve_ent,
    cve_mun_match = cve_mun,
    state_key,
    municipality_key
  )]
  geo_match <- geo_match[, if (.N == 1L) .SD[1], by = .(state_key, municipality_key)]
  geo_cve <- geo[, .(
    manual_cvegeo = cvegeo,
    cvegeo_match = cvegeo,
    cve_ent_match = cve_ent,
    cve_mun_match = cve_mun
  )]

  dt[, row_id_for_match := .I]
  needs <- dt[
    is.na(cvegeo) &
      !is.na(entidad_federativa) & !is.na(municipio) &
      !is_state_government_record(municipio),
    .(
      row_id_for_match,
      state_key = state_key_standard(entidad_federativa),
      municipality_key = name_key(municipio),
      manual_cvegeo = NA_character_
    )
  ]
  needs[state_key == "chiapas" & municipality_key == "cintalapa", municipality_key := "cintalapa figueroa"]
  needs[state_key == "chihuahua" & municipality_key == "rosario", municipality_key := "valle rosario"]
  needs[state_key == "guerrero" & municipality_key == "apaxtla", municipality_key := "apaxtla castrejon"]
  needs[state_key == "morelos" & municipality_key == "jonacatepec", municipality_key := "jonacatepec leandro valle"]
  needs[state_key == "morelos" & municipality_key == "zacualpan", municipality_key := "zacualpan amilpas"]
  needs[state_key == "quintana roo" & municipality_key == "solidaridad", municipality_key := "playa carmen"]
  needs[state_key == "jalisco" & municipality_key == "tlaquepaque", municipality_key := "san pedro tlaquepaque"]
  needs[state_key == "guanajuato" & municipality_key == "silao", municipality_key := "silao victoria"]
  needs[state_key == "nuevo leon" & municipality_key == "gral escobedo", municipality_key := "general escobedo"]
  needs[state_key == "oaxaca" & municipality_key == "san martin cansecos", municipality_key := "heroico san martin cansecos"]
  needs[state_key == "oaxaca" & municipality_key == "san blas atempa", municipality_key := "heroica villa san blas atempa"]
  needs[state_key == "oaxaca" & municipality_key == "villa hidalgo", municipality_key := "villa hidalgo yalalag"]
  needs[state_key == "oaxaca" & municipality_key == "magdalena apasco", municipality_key := "magdalena apazco"]
  needs[state_key == "oaxaca" & municipality_key == "villa tututepec melchor ocampo", municipality_key := "villa tututepec"]
  needs[state_key == "oaxaca" & municipality_key == "santiago chazumba", municipality_key := "villa santiago chazumba"]
  needs[state_key == "oaxaca" & grepl("^san pedro mixtepec", municipality_key) & grepl("\\b(dto|distrito)\\s*26\\b", municipality_key),
        `:=`(manual_cvegeo = "20319", municipality_key = "san pedro mixtepec")]
  needs[state_key == "san luis potosi" & municipality_key == "ahualulco", municipality_key := "ahualulco sonido 13"]
  needs[state_key == "veracruz" & municipality_key == "medellin", municipality_key := "medellin bravo"]

  auto_hits <- merge(needs[is.na(manual_cvegeo)], geo_match, by = c("state_key", "municipality_key"), all.x = TRUE)
  manual_hits <- merge(needs[!is.na(manual_cvegeo)], geo_cve, by = "manual_cvegeo", all.x = TRUE)
  hits <- data.table::rbindlist(list(auto_hits, manual_hits), fill = TRUE)
  hits <- hits[!is.na(cvegeo_match)]
  dt[hits, on = "row_id_for_match", `:=`(
    cvegeo = i.cvegeo_match,
    cve_ent = i.cve_ent_match,
    cve_mun = i.cve_mun_match
  )]
  dt[, row_id_for_match := NULL]
  dt[]
}

paths <- c(
  file.path(raw_dir, "ramo33_fortamun", "avance_financiero_2016.xlsx"),
  file.path(raw_dir, "ramo33_fortamun", "avance_financiero_ID_2017.csv"),
  list.files(file.path(raw_dir, "ramo33_fortamun"), pattern = "^ejercicio_del_gasto_.*\\.zip$", full.names = TRUE)
)
paths <- paths[file.exists(paths)]

ramo <- data.table::rbindlist(lapply(paths, function(p) {
  message("Reading Ramo33/FORTAMUN: ", basename(p))
  read_ramo33_file(p)
}), fill = TRUE)

ramo[, program_key := name_key(paste(modalidad_pp, desc_pp, programa_fondo_convenio_especifico, sep = " "))]
fortamun <- ramo[grepl("\\bi005\\b|fortamun|fortalecimiento municipios|demarcaciones territoriales", program_key)]
fortamun <- fill_missing_cvegeo_by_name(fortamun)
fortamun[, cvegeo := std_cvegeo_from_any(cvegeo)]
fortamun[!is.na(cvegeo), `:=`(cve_ent = substr(cvegeo, 1, 2), cve_mun = substr(cvegeo, 3, 5))]
fortamun[, state_government_record := is_state_government_record(municipio) | (!is.na(cve_mun) & cve_mun == "000")]
fortamun_state_government <- fortamun[
  state_government_record == TRUE
]
fortamun_unmatched_municipality <- fortamun[
  is.na(cvegeo) & state_government_record == FALSE
]
fortamun <- fortamun[!is.na(cvegeo) & state_government_record == FALSE]
fortamun[, state_government_record := NULL]
fortamun_state_government[, state_government_record := NULL]
fortamun_unmatched_municipality[, state_government_record := NULL]

geo_names <- data.table::as.data.table(
  arrow::read_parquet(file.path(processed_dir, "crosswalks", "municipalities_2020_inegi.parquet"))
)
geo_names[, cvegeo := std_cvegeo_from_any(cvegeo)]
geo_names <- geo_names[, .(
  cvegeo,
  state_name_ref = state_name,
  municipality_name_ref = municipality_name
)]

raw_names <- fortamun[, .(
  state_name_raw = first_nonmissing_text(entidad_federativa),
  municipality_name_raw = first_nonmissing_text(municipio)
), by = .(year = as.integer(ciclo), cvegeo)]

agg <- fortamun[, .(
  monto_aprobado = sum(monto_aprobado, na.rm = TRUE),
  monto_modificado = sum(monto_modificado, na.rm = TRUE),
  monto_recaudado = sum(monto_recaudado, na.rm = TRUE),
  monto_comprometido = sum(monto_comprometido, na.rm = TRUE),
  monto_devengado = sum(monto_devengado, na.rm = TRUE),
  monto_ejercido = sum(monto_ejercido, na.rm = TRUE),
  monto_pagado = sum(monto_pagado, na.rm = TRUE),
  records = .N
), by = .(year = as.integer(ciclo), cvegeo)][order(year, cvegeo)]
agg[, `:=`(cve_ent = substr(cvegeo, 1, 2), cve_mun = substr(cvegeo, 3, 5))]
agg[raw_names, on = .(year, cvegeo), `:=`(
  state_name_raw = i.state_name_raw,
  municipality_name_raw = i.municipality_name_raw
)]
agg[geo_names, on = "cvegeo", `:=`(
  state_name_ref = i.state_name_ref,
  municipality_name_ref = i.municipality_name_ref
)]
agg[, `:=`(
  state_name = data.table::fifelse(!is.na(state_name_ref), state_name_ref, state_name_raw),
  municipality_name = data.table::fifelse(!is.na(municipality_name_ref), municipality_name_ref, municipality_name_raw),
  state_name_ref = NULL,
  municipality_name_ref = NULL,
  state_name_raw = NULL,
  municipality_name_raw = NULL
)]
data.table::setcolorder(agg, c("year", "cvegeo", "cve_ent", "cve_mun", "state_name", "municipality_name"))
data.table::setorder(agg, year, cvegeo)

write_tabular(fortamun, "ramo33_fortamun/fortamun_records_long", csv = FALSE, parquet = TRUE)
write_tabular(fortamun_state_government, "ramo33_fortamun/fortamun_state_government_records_excluded", csv = TRUE, parquet = TRUE)
write_tabular(fortamun_unmatched_municipality, "ramo33_fortamun/fortamun_unmatched_municipality_records", csv = TRUE, parquet = TRUE)
write_tabular(agg, "ramo33_fortamun/fortamun_municipality_year", csv = TRUE, parquet = TRUE)

diag <- agg[, .(
  municipalities = data.table::uniqueN(cvegeo, na.rm = TRUE),
  monto_aprobado = sum(monto_aprobado, na.rm = TRUE),
  monto_pagado = sum(monto_pagado, na.rm = TRUE)
), by = year][order(year)]
write_tabular(diag, "ramo33_fortamun/fortamun_diagnostics", csv = TRUE, parquet = TRUE)

excluded_diag <- fortamun_state_government[, .(
  excluded_records = .N,
  monto_aprobado = sum(monto_aprobado, na.rm = TRUE),
  monto_pagado = sum(monto_pagado, na.rm = TRUE)
), by = .(year = as.integer(ciclo))][order(year)]
write_tabular(excluded_diag, "ramo33_fortamun/fortamun_state_government_excluded_diagnostics", csv = TRUE, parquet = TRUE)

write_build_manifest()
