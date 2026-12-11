source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
load_required_packages()
setup_processed_dirs()

build_geo_crosswalk <- function() {
  state_path <- file.path(raw_dir, "marco_geoestadistico", "wscatgeo_v2_mgee_all.json")
  states <- jsonlite::fromJSON(state_path, flatten = TRUE)$datos
  states <- data.table::as.data.table(states)
  data.table::setnames(states, clean_names(names(states)))
  states[, cve_ent := std_cve_ent(cve_ent)]
  states <- states[, .(cve_ent, state_name = nomgeo, state_abbrev = nom_abrev)]

  mun_paths <- list.files(
    file.path(raw_dir, "marco_geoestadistico"),
    pattern = "^wscatgeo_v2_mgem_[0-9]{2}\\.json$",
    full.names = TRUE
  )
  mun <- data.table::rbindlist(lapply(mun_paths, function(path) {
    x <- jsonlite::fromJSON(path, flatten = TRUE)$datos
    dt <- data.table::as.data.table(x)
    data.table::setnames(dt, clean_names(names(dt)))
    dt[, source_file := basename(path)]
    dt
  }), fill = TRUE)

  mun[, cve_ent := std_cve_ent(cve_ent)]
  mun[, cve_mun := std_cve_mun(cve_mun)]
  mun[, cvegeo := paste0(cve_ent, cve_mun)]
  for (nm in c("pob_total", "pob_femenina", "pob_masculina", "total_viviendas_habitadas")) {
    if (nm %in% names(mun)) mun[, (nm) := parse_number(get(nm))]
  }
  mun <- merge(mun, states, by = "cve_ent", all.x = TRUE)
  mun[, `:=`(
    state_key = state_key_standard(state_name),
    municipality_key = name_key(nomgeo)
  )]
  cabecera_name <- if ("nom_cab" %in% names(mun)) mun$nom_cab else rep(NA_character_, nrow(mun))
  mun <- mun[, .(
    cvegeo, cve_ent, cve_mun,
    state_name, state_abbrev,
    municipality_name = nomgeo,
    municipality_key, state_key,
    cabecera_code = cve_cab,
    cabecera_name = cabecera_name,
    pop_2020 = pob_total,
    female_pop_2020 = pob_femenina,
    male_pop_2020 = pob_masculina,
    occupied_dwellings_2020 = total_viviendas_habitadas
  )]
  data.table::setorder(mun, cvegeo)
  mun
}

build_population <- function() {
  path <- file.path(raw_dir, "conapo_population", "pobproy_ggrupos_municipal.csv")
  dt <- read_csv_auto(path)
  data.table::setnames(dt, clean_names(names(dt)))
  dt[, cvegeo := std_cvegeo_from_any(clave)]
  dt[, cve_ent := substr(cvegeo, 1, 2)]
  dt[, cve_mun := substr(cvegeo, 3, 5)]
  num_cols <- grep("^pob_", names(dt), value = TRUE)
  out <- dt[
    ,
    lapply(.SD, sum, na.rm = TRUE),
    by = .(cvegeo, cve_ent, cve_mun, year = ano, state_name = nom_ent, municipality_name = nom_mun),
    .SDcols = num_cols
  ]
  data.table::setorder(out, cvegeo, year)
  out
}

build_population_rule_vintage <- function() {
  vintage_dir <- file.path(
    raw_dir,
    "conapo_population",
    "proyecciones_municipales_2015_2030_archived"
  )
  files <- file.path(
    vintage_dir,
    c("base_municipios_final_datos_01.csv", "base_municipios_final_datos_02.csv")
  )
  if (!all(file.exists(files))) {
    stop(
      "Missing the archived CONAPO municipal projection files used for the FORTASEG rule-vintage audit: ",
      paste(basename(files[!file.exists(files)]), collapse = ", "),
      call. = FALSE
    )
  }

  original_urls <- c(
    "http://www.conapo.gob.mx/work/models/CONAPO/Datos_Abiertos/Proyecciones2018/base_municipios_final_datos_01.rar",
    "http://www.conapo.gob.mx/work/models/CONAPO/Datos_Abiertos/Proyecciones2018/base_municipios_final_datos_02.rar"
  )
  archive_urls <- c(
    "https://web.archive.org/web/20220621144457id_/http://www.conapo.gob.mx/work/models/CONAPO/Datos_Abiertos/Proyecciones2018/base_municipios_final_datos_01.rar",
    "https://web.archive.org/web/20220306151221id_/http://www.conapo.gob.mx/work/models/CONAPO/Datos_Abiertos/Proyecciones2018/base_municipios_final_datos_02.rar"
  )

  parts <- lapply(seq_along(files), function(i) {
    dt <- data.table::fread(
      files[i],
      encoding = "Latin-1",
      showProgress = FALSE
    )
    if (ncol(dt) != 9L) {
      stop(
        "Unexpected schema in archived CONAPO file ", basename(files[i]),
        ": expected 9 columns and found ", ncol(dt), ".",
        call. = FALSE
      )
    }
    data.table::setnames(
      dt,
      c(
        "source_row", "raw_cvegeo", "raw_cve_ent", "state_name",
        "municipality_name", "sex", "year", "age_group", "population_component"
      )
    )
    dt[, `:=`(
      cvegeo = std_cvegeo_from_any(raw_cvegeo),
      cve_ent = std_cve_ent(raw_cve_ent),
      year = as.integer(year),
      population_component = as.numeric(population_component),
      source_part = i,
      source_file = basename(files[i]),
      source_original_url = original_urls[i],
      source_archive_url = archive_urls[i]
    )]
    dt
  })

  components <- data.table::rbindlist(parts, use.names = TRUE, fill = TRUE)
  if (components[, any(is.na(cvegeo) | is.na(year) | is.na(population_component))]) {
    stop("Archived CONAPO population contains missing keys or values.", call. = FALSE)
  }

  out <- components[, .(
    population = sum(population_component),
    component_rows = .N,
    sexes = data.table::uniqueN(sex),
    age_groups = data.table::uniqueN(age_group),
    state_name = state_name[1],
    municipality_name = municipality_name[1],
    source_part = source_part[1],
    source_file = source_file[1],
    source_original_url = source_original_url[1],
    source_archive_url = source_archive_url[1]
  ), by = .(cvegeo, cve_ent, year)]
  out[, `:=`(
    projection_vintage = "CONAPO municipal projections 2015-2030, files modified 2019-08-23",
    source_retrieved_date = as.IDate("2026-07-11"),
    analysis_role = paste(
      "Rule-era municipal population vintage for the FORTASEG 2019/2020",
      "100,000-inhabitant eligibility threshold; preserved separately from revised projections"
    )
  )]
  data.table::setorder(out, cvegeo, year)

  if (out[, anyDuplicated(paste(cvegeo, year))] > 0L) {
    stop("Archived CONAPO population is not unique by municipality-year.", call. = FALSE)
  }
  if (out[, any(population <= 0)]) {
    stop("Archived CONAPO population contains non-positive totals.", call. = FALSE)
  }
  out
}

build_population_2010_2030_rule_vintage <- function() {
  zip_path <- file.path(
    raw_dir,
    "conapo_population",
    "proyecciones_municipales_2010_2030_archived",
    "Municipales2010_2030.zip"
  )
  if (!file.exists(zip_path)) {
    stop(
      "Missing the archived CONAPO Municipales2010_2030.zip file used for the FORTASEG 2019 population rule.",
      call. = FALSE
    )
  }

  td <- tempfile("conapo_2010_2030_")
  dir.create(td)
  on.exit(unlink(td, recursive = TRUE), add = TRUE)
  utils::unzip(zip_path, exdir = td)
  files <- sort(list.files(td, pattern = "\\.xlsx$", full.names = TRUE))
  if (length(files) != 32L) {
    stop(
      "Expected 32 state workbooks in Municipales2010_2030.zip and found ",
      length(files), ".",
      call. = FALSE
    )
  }

  parts <- lapply(files, function(path) {
    dt <- data.table::as.data.table(readxl::read_excel(path, skip = 2))
    data.table::setnames(dt, clean_names(names(dt)))
    required <- c("clave_municipio", "municipio", "sexo", "grupos_de_edad", as.character(2010:2030))
    missing <- setdiff(required, names(dt))
    if (length(missing)) {
      stop(
        "Missing columns in archived CONAPO workbook ", basename(path), ": ",
        paste(missing, collapse = ", "),
        call. = FALSE
      )
    }

    dt[, `:=`(
      clave_municipio = fill_down(clave_municipio),
      municipio = fill_down(municipio),
      sexo = fill_down(sexo)
    )]
    dt <- dt[
      grepl("^[0-9]+$", clave_municipio) &
        clean_text(sexo) == "Ambos" &
        !is.na(grupos_de_edad) & clean_text(grupos_de_edad) != ""
    ]
    long <- data.table::melt(
      dt,
      id.vars = c("clave_municipio", "municipio", "sexo", "grupos_de_edad"),
      measure.vars = as.character(2010:2030),
      variable.name = "year",
      value.name = "population_component"
    )
    long[, `:=`(
      cvegeo = std_cvegeo_from_any(clave_municipio),
      cve_ent = substr(std_cvegeo_from_any(clave_municipio), 1, 2),
      year = as.integer(as.character(year)),
      population_component = as.numeric(population_component),
      state_source_file = basename(path)
    )]
    long
  })

  components <- data.table::rbindlist(parts, use.names = TRUE, fill = TRUE)
  # The Aguascalientes workbook repeats one all-zero block for municipality
  # 01011. Collapse duplicate age cells with max() so the official non-zero
  # projection is retained without double counting.
  components_age <- components[, .(
    population_component = max(population_component, na.rm = TRUE),
    municipality_name = municipio[1],
    state_source_file = state_source_file[1]
  ), by = .(cvegeo, cve_ent, year, grupos_de_edad)]
  out <- components_age[, .(
    population = sum(population_component),
    component_rows = .N,
    age_groups = data.table::uniqueN(grupos_de_edad),
    municipality_name = municipality_name[1],
    state_source_file = state_source_file[1]
  ), by = .(cvegeo, cve_ent, year)]
  out[, `:=`(
    projection_vintage = "CONAPO municipal projections 2010-2030, archived 2013 release",
    source_original_url = "https://www.conapo.gob.mx/work/models/CONAPO/Resource/1247/1/images/Municipales2010_2030.zip",
    source_archive_url = "https://web.archive.org/web/20131228124208id_/http://www.conapo.gob.mx/work/models/CONAPO/Resource/1247/1/images/Municipales2010_2030.zip",
    source_retrieved_date = as.IDate("2026-07-11"),
    analysis_role = paste(
      "Rule-era municipal population vintage for the FORTASEG 2019",
      "100,000-inhabitant eligibility threshold; preserved separately from later revisions"
    )
  )]
  data.table::setorder(out, cvegeo, year)

  if (out[, anyDuplicated(paste(cvegeo, year))] > 0L) {
    stop("Archived 2010-2030 CONAPO population is not unique by municipality-year.", call. = FALSE)
  }
  if (out[, any(component_rows != 5L | age_groups != 5L)]) {
    stop("Archived 2010-2030 CONAPO municipality-year totals do not contain five age groups.", call. = FALSE)
  }
  if (out[, any(population <= 0)]) {
    stop("Archived 2010-2030 CONAPO population contains non-positive totals.", call. = FALSE)
  }
  out
}

build_marginalization <- function() {
  files <- data.table::data.table(
    year = c(2010L, 2015L, 2020L),
    path = file.path(raw_dir, "conapo_marginalization", c("imm_dp2_2010.csv", "imm_dp2_2015.csv", "imm_2020.csv"))
  )
  out <- data.table::rbindlist(lapply(seq_len(nrow(files)), function(i) {
    dt <- read_csv_auto(files$path[i])
    data.table::setnames(dt, clean_names(names(dt)))
    year <- files$year[i]
    dt[, year := year]
    dt[, cvegeo := std_cvegeo_from_any(cve_mun)]
    dt[, cve_ent := substr(cvegeo, 1, 2)]
    dt[, cve_mun := substr(cvegeo, 3, 5)]
    im_col <- paste0("im_", year)
    gm_col <- paste0("gm_", year)
    imn_col <- paste0("imn_", year)
    dt[, .(
      cvegeo, cve_ent, cve_mun, year,
      state_name = nom_ent,
      municipality_name = nom_mun,
      population = pob_tot,
      marginalization_index = get(im_col),
      marginalization_grade = get(gm_col),
      marginalization_index_normalized = get(imn_col),
      illiteracy = analf,
      no_basic_schooling = sbasc,
      no_drainage = ovsde,
      no_electricity = ovsee,
      no_water = ovsae,
      dirt_floor = ovpt,
      overcrowding = vhac,
      small_locality_share = if ("pl_5000" %in% names(dt)) pl_5000 else get("pl.5000"),
      low_income_share = po2sm
    )]
  }), fill = TRUE)
  data.table::setorder(out, cvegeo, year)
  out
}

build_deflators <- function() {
  zip_path <- file.path(raw_dir, "deflators", "inpc_indicador_mensual_csv.zip")
  member <- zip_members(zip_path)[grepl("^conjunto_de_datos/.*\\.csv$", Name), Name][1]
  dt <- read_zip_member(zip_path, member)
  data.table::setnames(dt, clean_names(names(dt)))
  dt <- dt[grepl("Precios al Consumidor \\(INPC\\)", concepto, fixed = FALSE)]
  dt[, date := as.IDate(fecha)]
  dt[, year := as.integer(format(date, "%Y"))]
  monthly <- dt[, .(
    date, year, inpc = as.numeric(valor), status = estatus,
    source_concept = concepto
  )]
  annual <- monthly[, .(inpc_annual = mean(inpc, na.rm = TRUE)), by = year]
  base_2020 <- annual[year == 2020, inpc_annual][1]
  annual[, `:=`(
    base_year = 2020L,
    deflator_to_2020 = base_2020 / inpc_annual,
    inpc_base_2020 = inpc_annual / base_2020 * 100
  )]
  list(monthly = monthly, annual = annual)
}

geo <- build_geo_crosswalk()
population <- build_population()
population_rule_vintage <- build_population_rule_vintage()
population_2010_2030_rule_vintage <- build_population_2010_2030_rule_vintage()
marginalization <- build_marginalization()
deflators <- build_deflators()

write_tabular(geo, "crosswalks/municipalities_2020_inegi", csv = TRUE, parquet = TRUE)
write_tabular(population, "conapo/population_municipality_year", csv = FALSE, parquet = TRUE)
write_tabular(population[year >= 2015 & year <= 2025], "conapo/population_municipality_year_2015_2025", csv = TRUE, parquet = TRUE)
write_tabular(
  population_rule_vintage,
  "conapo/population_municipality_year_rule_vintage_2015_2030",
  csv = TRUE,
  parquet = TRUE
)
write_tabular(
  population_2010_2030_rule_vintage,
  "conapo/population_municipality_year_rule_vintage_2010_2030",
  csv = TRUE,
  parquet = TRUE
)
write_tabular(marginalization, "conapo/marginalization_municipality_year", csv = TRUE, parquet = TRUE)
write_tabular(deflators$monthly, "deflators/inpc_monthly", csv = TRUE, parquet = TRUE)
write_tabular(deflators$annual, "deflators/inpc_annual_deflator_2020", csv = TRUE, parquet = TRUE)

write_build_manifest()
