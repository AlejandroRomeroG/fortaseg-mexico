source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
load_required_packages()
setup_processed_dirs()

is_homicide_cause <- function(causa) {
  code <- toupper(gsub("[^A-Z0-9]", "", as.character(causa)))
  c3 <- substr(code, 1, 3)
  c4 <- substr(code, 1, 4)
  # ICD-10 intentional homicide/assault: X85--Y09 plus sequelae of
  # assault Y87.1. Y87.0 (self-harm sequelae) and Y87.2 (undetermined
  # intent sequelae) are not homicide and must not enter this outcome.
  c3 %in% c(paste0("X", 85:99), paste0("Y0", 0:9)) | c4 == "Y871"
}

read_mortality_year_zip <- function(zip_path) {
  members <- zip_members(zip_path)
  member <- members[grepl("^conjunto_de_datos/.*\\.csv$", Name, ignore.case = TRUE), Name][1]
  if (is.na(member)) {
    member <- members[grepl("\\.csv$", Name, ignore.case = TRUE)][order(-Length), Name][1]
  }
  if (is.na(member)) stop("No CSV data member found in ", zip_path, call. = FALSE)
  needed <- c(
    "ent_regis", "mun_regis", "ent_resid", "mun_resid",
    "ent_ocurr", "mun_ocurr", "causa_def", "sexo", "edad",
    "anio_ocur", "anio_regis", "mes_ocurr", "mes_regis"
  )
  dt <- read_zip_member(zip_path, member)
  data.table::setnames(dt, clean_names(names(dt)))
  keep <- intersect(needed, names(dt))
  dt <- dt[, ..keep]
  dt[, source_zip := normalizePath(zip_path, winslash = "/", mustWork = FALSE)]
  dt
}

zip_files <- list.files(file.path(raw_dir, "inegi_mortality", "edr_by_year"), pattern = "\\.zip$", recursive = TRUE, full.names = TRUE)
zip_files <- zip_files[order(zip_files)]

homicides <- data.table::rbindlist(lapply(zip_files, function(z) {
  message("Reading mortality zip: ", basename(z))
  dt <- read_mortality_year_zip(z)
  dt[is_homicide_cause(causa_def)]
}), fill = TRUE)

homicides[, `:=`(
  cvegeo_occur = std_cvegeo(ent_ocurr, mun_ocurr),
  cvegeo_resid = std_cvegeo(ent_resid, mun_resid),
  cve_ent_occur = std_cve_ent(ent_ocurr),
  cve_mun_occur = std_cve_mun(mun_ocurr),
  cve_ent_resid = std_cve_ent(ent_resid),
  cve_mun_resid = std_cve_mun(mun_resid)
)]
homicides[cvegeo_occur %in% c("88888", "99999") | grepl("888|999", cvegeo_occur), cvegeo_occur := NA_character_]
homicides[cvegeo_resid %in% c("88888", "99999") | grepl("888|999", cvegeo_resid), cvegeo_resid := NA_character_]
homicides[, `:=`(
  anio_ocur_int = suppressWarnings(as.integer(anio_ocur)),
  anio_regis_int = suppressWarnings(as.integer(anio_regis)),
  mes_ocurr_int = suppressWarnings(as.integer(mes_ocurr)),
  mes_regis_int = suppressWarnings(as.integer(mes_regis))
)]

mortality_analysis_years <- 2012:2024

occur_outside_window <- homicides[
  !is.na(cvegeo_occur) & !is.na(anio_ocur_int) & !(anio_ocur_int %in% mortality_analysis_years)
]
resid_outside_window <- homicides[
  !is.na(cvegeo_resid) & !is.na(anio_ocur_int) & !(anio_ocur_int %in% mortality_analysis_years)
]

occur_year <- homicides[
  !is.na(cvegeo_occur) & !is.na(anio_ocur_int) & anio_ocur_int %in% mortality_analysis_years,
  .(homicide_deaths = .N),
  by = .(
    year = anio_ocur_int,
    cvegeo = cvegeo_occur,
    cve_ent = cve_ent_occur,
    cve_mun = cve_mun_occur
  )
][order(year, cvegeo)]

resid_year <- homicides[
  !is.na(cvegeo_resid) & !is.na(anio_ocur_int) & anio_ocur_int %in% mortality_analysis_years,
  .(homicide_deaths = .N),
  by = .(
    year = anio_ocur_int,
    cvegeo = cvegeo_resid,
    cve_ent = cve_ent_resid,
    cve_mun = cve_mun_resid
  )
][order(year, cvegeo)]

registration_year <- homicides[
  !is.na(cvegeo_occur) & !is.na(anio_regis_int),
  .(homicide_deaths = .N),
  by = .(
    registration_year = anio_regis_int,
    cvegeo = cvegeo_occur,
    cve_ent = cve_ent_occur,
    cve_mun = cve_mun_occur
  )
][order(registration_year, cvegeo)]

occur_month <- homicides[
  !is.na(cvegeo_occur) & !is.na(anio_ocur_int) &
    anio_ocur_int %in% mortality_analysis_years & mes_ocurr_int %in% 1:12,
  .(homicide_deaths = .N),
  by = .(
    year = anio_ocur_int,
    month = mes_ocurr_int,
    cvegeo = cvegeo_occur,
    cve_ent = cve_ent_occur,
    cve_mun = cve_mun_occur
  )
][order(year, month, cvegeo)]

month_validity <- homicides[
  !is.na(anio_ocur_int) & anio_ocur_int %in% mortality_analysis_years,
  .(
    homicide_records = .N,
    valid_occurrence_month_records = sum(mes_ocurr_int %in% 1:12),
    invalid_occurrence_month_records = sum(!(mes_ocurr_int %in% 1:12)),
    valid_occurrence_month_share = mean(mes_ocurr_int %in% 1:12)
  ),
  by = .(year = anio_ocur_int)
][order(year)]

diag <- occur_year[, .(
  municipalities = data.table::uniqueN(cvegeo),
  homicide_deaths = sum(homicide_deaths, na.rm = TRUE)
), by = year][order(year)]

write_tabular(homicides, "inegi_mortality/homicide_death_records_selected_fields", csv = FALSE, parquet = TRUE)
write_tabular(occur_year, "inegi_mortality/homicides_by_occurrence_municipality_year", csv = TRUE, parquet = TRUE)
write_tabular(resid_year, "inegi_mortality/homicides_by_residence_municipality_year", csv = TRUE, parquet = TRUE)
write_tabular(registration_year, "inegi_mortality/homicides_by_registration_municipality_year", csv = TRUE, parquet = TRUE)
write_tabular(occur_month, "inegi_mortality/homicides_by_occurrence_municipality_month", csv = FALSE, parquet = TRUE)
write_tabular(month_validity, "inegi_mortality/homicide_occurrence_month_validity", csv = TRUE, parquet = TRUE)
write_tabular(diag, "inegi_mortality/homicides_occurrence_diagnostics", csv = TRUE, parquet = TRUE)
write_tabular(occur_outside_window, "inegi_mortality/homicide_occurrence_year_outside_window_excluded", csv = FALSE, parquet = TRUE)
write_tabular(resid_outside_window, "inegi_mortality/homicide_residence_year_outside_window_excluded", csv = FALSE, parquet = TRUE)

write_build_manifest()
