source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
load_required_packages()
setup_processed_dirs()

load_geo_for_matching <- function() {
  geo_path <- file.path(processed_dir, "crosswalks", "municipalities_2020_inegi.parquet")
if (!file.exists(geo_path)) {
    source_script("02_clean/02_crosswalks_conapo_deflators.R")
}
  data.table::as.data.table(arrow::read_parquet(geo_path))
}

match_municipality_codes <- function(dt) {
  geo <- load_geo_for_matching()
  geo[, cvegeo := std_cvegeo_from_any(cvegeo)]
  geo[, `:=`(cve_ent = substr(cvegeo, 1, 2), cve_mun = substr(cvegeo, 3, 5))]
  geo_match <- geo[, .(
    cvegeo, cve_ent, cve_mun,
    geo_state_name = state_name,
    geo_municipality_name = municipality_name,
    state_key, municipality_key
  )]
  geo_match <- geo_match[, if (.N == 1L) .SD[1], by = .(state_key, municipality_key)]
  geo_cve <- geo[, .(
    manual_cvegeo = cvegeo,
    cvegeo, cve_ent, cve_mun,
    geo_state_name = state_name,
    geo_municipality_name = municipality_name
  )]

  dt <- dt[!is.na(state_name) & clean_text(state_name) != "" & !is.na(municipality_name) & clean_text(municipality_name) != ""]
  dt[, state_key := state_key_standard(state_name)]
  dt[, municipality_key := name_key(municipality_name)]
  dt[, `:=`(manual_cvegeo = NA_character_, alias_applied = FALSE)]

  dt[state_key == "guanajuato" & grepl("^dolores hidalgo", municipality_key),
     `:=`(municipality_key = "dolores hidalgo cuna independencia nacional", alias_applied = TRUE)]
  dt[state_key == "guanajuato" & municipality_key == "silao",
     `:=`(municipality_key = "silao victoria", alias_applied = TRUE)]
  dt[state_key == "jalisco" & municipality_key == "tlaquepaque",
     `:=`(municipality_key = "san pedro tlaquepaque", alias_applied = TRUE)]
  dt[state_key == "nuevo leon" & municipality_key %in% c("gral escobedo", "general escobedo"),
     `:=`(municipality_key = "general escobedo", alias_applied = TRUE)]
  dt[state_key == "oaxaca" & municipality_key == "heroica ciudad juchitan dezaragoza",
     `:=`(municipality_key = "heroica ciudad juchitan zaragoza", alias_applied = TRUE)]
  dt[state_key == "oaxaca" & municipality_key == "heroica ciudad huajuapan deleon",
     `:=`(municipality_key = "heroica ciudad huajuapan leon", alias_applied = TRUE)]
  dt[state_key == "quintana roo" & municipality_key == "solidaridad",
     `:=`(municipality_key = "playa carmen", alias_applied = TRUE)]
  dt[state_key == "oaxaca" & grepl("^san pedro mixtepec", municipality_key) & grepl("\\b(dto|distrito)\\s*22\\b", municipality_key),
     `:=`(manual_cvegeo = "20318", municipality_key = "san pedro mixtepec", alias_applied = TRUE)]

  auto <- dt[is.na(manual_cvegeo)]
  manual <- dt[!is.na(manual_cvegeo)]
  auto_out <- merge(auto, geo_match, by = c("state_key", "municipality_key"), all.x = TRUE)
  manual_out <- merge(manual, geo_cve, by = "manual_cvegeo", all.x = TRUE)
  out <- data.table::rbindlist(list(auto_out, manual_out), fill = TRUE)
  out[, match_status := fifelse(
    is.na(cvegeo),
    "unmatched_name",
    fifelse(alias_applied, "matched_alias", "matched_name")
  )]
  out[, c("manual_cvegeo", "alias_applied") := NULL]
  out[]
}

extract_fortaseg_2016_pdf <- function() {
  pdf <- first_existing(c(
    file.path(raw_dir, "fortaseg", "round3_wayback", "downloads", "FORTASEG_2016.pdf"),
    file.path(raw_dir, "fortaseg", "round4_exhaustive_search", "downloads", "general_fortaseg_doc__F6Q53JZINPDQOR3DK3PSEJ6MTSTTZFNR__FORTASEG_2016.pdf")
  ))
  if (is.na(pdf)) return(data.table::data.table())

  txt <- system2("pdftotext", args = c("-raw", pdf, "-"), stdout = TRUE)
  txt <- gsub("\f", "\n", txt, fixed = TRUE)
  lines <- clean_text(unlist(strsplit(txt, "\n", fixed = TRUE)))
  lines <- lines[nzchar(lines)]
  lines <- lines[!grepl("^(ENTIDAD|Tabla de Distribucion|Tabla de Distribución)", lines)]

  states <- c(
    "Aguascalientes", "Baja California Sur", "Baja California", "Campeche",
    "Chiapas", "Chihuahua", "Coahuila", "Colima", "Distrito Federal",
    "Durango", "Guanajuato", "Guerrero", "Hidalgo", "Jalisco", "México",
    "Michoacán", "Morelos", "Nayarit", "Nuevo León", "Oaxaca", "Puebla",
    "Querétaro", "Quintana Roo", "San Luis Potosí", "Sinaloa", "Sonora",
    "Tabasco", "Tamaulipas", "Tlaxcala", "Veracruz", "Yucatán", "Zacatecas"
  )
  states <- states[order(nchar(states), decreasing = TRUE)]

  parse_state <- function(x) {
    for (s in states) {
      if (startsWith(name_key(x), name_key(s))) return(s)
    }
    NA_character_
  }

  rows <- list()
  buffer <- character()
  for (line in lines) {
    buffer <- c(buffer, line)
    if (grepl("\\$\\s*[0-9,]+", line)) {
      rec <- clean_text(paste(buffer, collapse = " "))
      amount <- parse_number(sub(".*\\$\\s*([0-9,]+(?:\\.[0-9]+)?).*", "\\1", rec))
      left <- clean_text(sub("\\$\\s*[0-9,]+(?:\\.[0-9]+)?.*$", "", rec))
      st <- parse_state(left)
      mun <- if (!is.na(st)) clean_text(sub(paste0("^", st), "", left)) else NA_character_
      if (!is.na(st) && !is.na(mun) && nzchar(mun)) {
        rows[[length(rows) + 1]] <- data.table::data.table(
          year = 2016L,
          row_number = length(rows) + 1L,
          state_name = st,
          municipality_name = mun,
          amount_nominal = amount,
          amount_type = "distribution_pdf_amount",
          source_document = normalizePath(pdf, winslash = "/", mustWork = FALSE)
        )
      }
      buffer <- character()
    }
  }
  data.table::rbindlist(rows, fill = TRUE)
}

extract_fortaseg_2016_dof_components <- function() {
  path <- file.path(raw_dir, "fortaseg", "dof_fortaseg_2016_lineamientos_print.html")
  if (!file.exists(path)) return(data.table::data.table())

  doc <- xml2::read_html(path, encoding = "UTF-8")
  tables <- xml2::xml_find_all(doc, ".//table")
  if (!length(tables)) return(data.table::data.table())

  parse_table <- function(tab) {
    trs <- xml2::xml_find_all(tab, ".//tr")
    rows <- lapply(trs, function(tr) {
      vals <- clean_text(xml2::xml_text(xml2::xml_find_all(tr, "./th|./td")))
      vals <- vals[nzchar(vals)]
      if (
        length(vals) < 4L ||
          !grepl("^[0-9]{1,4}$", vals[1]) ||
          !grepl("[0-9],[0-9]", vals[length(vals)])
      ) return(NULL)
      data.table::data.table(
        row_number = as.integer(vals[1]),
        state_name = vals[2],
        municipality_name = paste(vals[3:(length(vals) - 1L)], collapse = " "),
        amount_nominal = parse_number(vals[length(vals)])
      )
    })
    data.table::rbindlist(rows, fill = TRUE)
  }

  candidates <- lapply(tables, parse_table)
  candidate_sizes <- vapply(candidates, nrow, integer(1))
  exact <- which(candidate_sizes == 384L)
  if (!length(exact)) {
    stop(
      "Could not identify the 384-row 2016 principal-plus-complement allocation table in the DOF source.",
      call. = FALSE
    )
  }
  out <- data.table::copy(candidates[[exact[1]]])

  principal_rows <- out$row_number[seq_len(300L)]
  complement_rows <- out$row_number[301:384]
  if (!identical(principal_rows, seq_len(300L)) || !identical(complement_rows, seq_len(84L))) {
    stop("The 2016 DOF allocation component sequences do not match 1:300 and 1:84.", call. = FALSE)
  }

  out[, `:=`(
    year = 2016L,
    allocation_component = data.table::fifelse(
      seq_len(.N) <= 300L,
      "principal_300",
      "complement_pending_subsemun_2015"
    ),
    amount_type = data.table::fifelse(
      seq_len(.N) <= 300L,
      "dof_2016_principal_allocation",
      "dof_2016_complement_pending_subsemun_2015"
    ),
    source_document = normalizePath(path, winslash = "/", mustWork = FALSE)
  )]

  component_audit <- out[, .(
    records = .N,
    amount_nominal = sum(amount_nominal)
  ), by = allocation_component]
  expected <- data.table::data.table(
    allocation_component = c("principal_300", "complement_pending_subsemun_2015"),
    records_expected = c(300L, 84L),
    amount_expected = c(5465797849, 408600000)
  )
  component_audit <- merge(component_audit, expected, by = "allocation_component", all = TRUE)
  if (component_audit[, any(records != records_expected | amount_nominal != amount_expected)]) {
    stop("The reconstructed 2016 FORTASEG components do not match official record or amount totals.", call. = FALSE)
  }
  out[]
}

extract_fortaseg_dof_allocations <- function(year, path) {
  doc <- xml2::read_html(path, encoding = "UTF-8")
  trs <- xml2::xml_find_all(doc, ".//tr")
  rows <- list()
  for (tr in trs) {
    cells <- xml2::xml_find_all(tr, "./th|./td")
    vals <- clean_text(xml2::xml_text(cells))
    vals <- vals[nzchar(vals)]
    if (length(vals) >= 4 &&
        grepl("^[0-9]{1,4}$", vals[1]) &&
        grepl("[0-9],[0-9]", vals[length(vals)])) {
      rows[[length(rows) + 1]] <- data.table::data.table(
        year = as.integer(year),
        row_number = as.integer(vals[1]),
        state_name = vals[2],
        municipality_name = paste(vals[3:(length(vals) - 1)], collapse = " "),
        amount_nominal = parse_number(vals[length(vals)]),
        amount_type = "dof_lineamientos_amount",
        source_document = normalizePath(path, winslash = "/", mustWork = FALSE)
      )
    }
  }
  data.table::rbindlist(rows, fill = TRUE)
}

clean_fortaseg_2020_workbook <- function() {
  path <- first_existing(c(
    file.path(raw_dir, "fortaseg", "AnexoACifrasdetalladasFORTASEG2020.xlsx"),
    file.path(raw_dir, "fortaseg", "round2_main_page_attachments", "665396__AnexoACifrasdetalladasFORTASEG2020.xlsx")
  ))
  if (is.na(path)) return(list(detail = data.table::data.table(), aggregate = data.table::data.table()))

  sheet <- "1.- AvanceFinanGralyEspecífico"
  dt <- data.table::as.data.table(readxl::read_excel(path, sheet = sheet))
  data.table::setnames(dt, clean_names(names(dt)))
  id_cols <- intersect(c("n", "clave", "entidad_federativa", "municipio_demarcacion_territorial", "programa"), names(dt))
  for (nm in id_cols) data.table::set(dt, j = nm, value = fill_down(dt[[nm]]))
  dt <- dt[!is.na(subprograma) & clean_text(subprograma) != ""]
  money_cols <- grep("^monto_", names(dt), value = TRUE)
  for (nm in money_cols) dt[, (nm) := parse_number(get(nm))]

  dt[, clave_compacta := gsub("[^0-9]", "", as.character(clave))]
  dt[, cvegeo := sprintf("%05d", as.integer(clave_compacta))]
  dt[, cve_ent := substr(cvegeo, 1, 2)]
  dt[, cve_mun := substr(cvegeo, 3, 5)]
  dt[, `:=`(
    year = 2020L,
    state_name = entidad_federativa,
    municipality_name = municipio_demarcacion_territorial,
    source_document = normalizePath(path, winslash = "/", mustWork = FALSE)
  )]

  detail <- dt[, .(
    year, cvegeo, cve_ent, cve_mun, state_name, municipality_name,
    program = programa, subprogram = subprograma,
    amount_convened = monto_convenido_a,
    amount_modified = monto_modificado_b,
    amount_committed = monto_comprometido_c,
    amount_accrued = monto_devengado_d,
    amount_paid = monto_pagado_e,
    indicator_1 = indicador_1_d_e_a_o_d_e_b,
    indicator_2 = indicador_2_c_a_o_c_b,
    source_document
  )]

  aggregate <- detail[, .(
    amount_nominal = sum(amount_convened, na.rm = TRUE),
    amount_modified = sum(amount_modified, na.rm = TRUE),
    amount_committed = sum(amount_committed, na.rm = TRUE),
    amount_accrued = sum(amount_accrued, na.rm = TRUE),
    amount_paid = sum(amount_paid, na.rm = TRUE),
    amount_type = "anexo_a_amount_convened",
    source_document = source_document[1]
  ), by = .(year, cvegeo, cve_ent, cve_mun, state_name, municipality_name)]
  aggregate[, `:=`(
    coparticipation_required_nominal = 0.20 * amount_nominal,
    fortaseg_plus_required_match_nominal = 1.20 * amount_nominal,
    coparticipation_rule = "Article 12: required coparticipation equals 20 percent of the Anexo 02 assigned amount",
    coparticipation_source_document = normalizePath(
      file.path(raw_dir, "fortaseg", "dof_fortaseg_2020_lineamientos_print.html"),
      winslash = "/",
      mustWork = FALSE
    ),
    coparticipation_observed_status = "required_obligation_derived_from_rule_not_paid_or_executed"
  )]
  list(detail = detail, aggregate = aggregate)
}

clean_fortaseg_2017_workbook_metadata <- function() {
  path <- first_existing(c(
    file.path(raw_dir, "fortaseg", "round4_exhaustive_search", "downloads", "excel__Q7HWK6JA3UZIUNGYMNRRKVQ7K3UP5FCK__Base_de_datos_informe_FORTASEG_2017.xls"),
    file.path(raw_dir, "fortaseg", "round3_wayback", "downloads", "Base_de_datos_informe_FORTASEG_2017.xls")
  ))
  if (is.na(path)) return(list(sheets = data.table::data.table(), catalog = data.table::data.table(), concentrado = data.table::data.table()))
  sheets <- readxl::excel_sheets(path)
  sheet_meta <- data.table::rbindlist(lapply(sheets, function(sh) {
    x <- data.table::as.data.table(readxl::read_excel(path, sheet = sh, col_names = FALSE))
    data.table::data.table(
      source_document = normalizePath(path, winslash = "/", mustWork = FALSE),
      sheet = sh,
      rows = nrow(x),
      cols = ncol(x),
      nonempty_cells = sum(!is.na(as.matrix(x)))
    )
  }), fill = TRUE)
  catalog <- data.table::as.data.table(readxl::read_excel(path, sheet = "Catalogo", col_names = FALSE))
  data.table::setnames(catalog, clean_names(c("raw_col1", "id", "variable_code", "description", "columns")[seq_len(ncol(catalog))]))
  catalog[, source_document := normalizePath(path, winslash = "/", mustWork = FALSE)]
  concentrado <- data.table::as.data.table(readxl::read_excel(path, sheet = "Concentrado"))
  data.table::setnames(concentrado, clean_names(names(concentrado)))
  concentrado[, source_document := normalizePath(path, winslash = "/", mustWork = FALSE)]
  list(sheets = sheet_meta, catalog = catalog, concentrado = concentrado)
}

safe_sum_observed <- function(x) {
  x <- as.numeric(x)
  if (all(is.na(x))) return(NA_real_)
  sum(x, na.rm = TRUE)
}

make_treatment_audit <- function(alloc_all) {
  audit <- alloc_all[, .(
    records = .N,
    beneficiary_municipalities = data.table::uniqueN(cvegeo, na.rm = TRUE),
    matched_municipalities = data.table::uniqueN(cvegeo[match_status != "unmatched_name"], na.rm = TRUE),
    unmatched_records = sum(match_status == "unmatched_name", na.rm = TRUE),
    amount_used_nominal = safe_sum_observed(amount_nominal),
    amount_modified_nominal = safe_sum_observed(amount_modified),
    amount_committed_nominal = safe_sum_observed(amount_committed),
    amount_accrued_nominal = safe_sum_observed(amount_accrued),
    amount_paid_nominal = safe_sum_observed(amount_paid),
    coparticipation_required_nominal = safe_sum_observed(coparticipation_required_nominal),
    fortaseg_plus_required_match_nominal = safe_sum_observed(fortaseg_plus_required_match_nominal),
    amount_type = paste(sort(unique(na.omit(amount_type))), collapse = "; "),
    source_files = paste(sort(unique(basename(na.omit(source_document)))), collapse = "; ")
  ), by = year][order(year)]
  audit[, `:=`(
    amount_used_millions_nominal = amount_used_nominal / 1e6,
    amount_modified_millions_nominal = amount_modified_nominal / 1e6,
    amount_paid_millions_nominal = amount_paid_nominal / 1e6,
    coparticipation_required_millions_nominal = coparticipation_required_nominal / 1e6,
    fortaseg_plus_required_match_millions_nominal = fortaseg_plus_required_match_nominal / 1e6,
    paid_to_used_pct = 100 * amount_paid_nominal / amount_used_nominal,
    execution_detail_observed = data.table::fifelse(
      is.na(amount_paid_nominal),
      "not_observed_in_cleaned_source",
      "observed_in_2020_anexo_a"
    ),
    coparticipation_observed = data.table::fifelse(
      year == 2020L & !is.na(coparticipation_required_nominal),
      "required_obligation_derived_from_dof_rule",
      "not_observed_in_cleaned_source"
    ),
    audit_note = data.table::fcase(
      year == 2016L,
      "The principal 300-municipality allocation and the 84-record complementary allocation tied to pending SUBSEMUN 2015 commitments are integrated from the 2016 DOF lineamientos; 76 municipalities receive both components and 8 enter only through the complement.",
      year %in% 2017:2018,
      "Cleaned amount is the allocation listed in annual DOF lineamientos.",
      year == 2019L,
      "Cleaned amount is the 252-beneficiary allocation listed in annual DOF lineamientos; the national 2019 base workbook remains unavailable.",
      year == 2020L,
      "Cleaned amount is the convened amount in Anexo A; modified, committed, accrued, and paid amounts are observed in the same workbook.",
      default = ""
    )
  )]
  audit[]
}

make_2020_program_financial_audit <- function(detail) {
  if (!nrow(detail)) return(data.table::data.table())
  detail[, .(
    rows = .N,
    municipalities = data.table::uniqueN(cvegeo, na.rm = TRUE),
    amount_convened = safe_sum_observed(amount_convened),
    amount_modified = safe_sum_observed(amount_modified),
    amount_committed = safe_sum_observed(amount_committed),
    amount_accrued = safe_sum_observed(amount_accrued),
    amount_paid = safe_sum_observed(amount_paid),
    source_document = source_document[1]
  ), by = .(year, program)][order(program)]
}

make_2020_coparticipation_rule_audit <- function(aggregate) {
  if (!nrow(aggregate)) return(data.table::data.table())
  aggregate[, .(
    year = 2020L,
    municipalities = data.table::uniqueN(cvegeo, na.rm = TRUE),
    federal_assigned_nominal = safe_sum_observed(amount_nominal),
    coparticipation_required_nominal = safe_sum_observed(coparticipation_required_nominal),
    fortaseg_plus_required_match_nominal = safe_sum_observed(fortaseg_plus_required_match_nominal),
    required_match_rate = 0.20,
    source_rule = "DOF 2020 FORTASEG lineamientos, Article 12",
    source_document = coparticipation_source_document[1],
    measurement_note = "Derived obligation only. The public files reviewed here do not observe municipal coparticipation deposits, payments, or execution by municipality."
  )]
}

alloc_2016 <- extract_fortaseg_2016_dof_components()
if (!nrow(alloc_2016)) {
  warning(
    "Falling back to the incomplete 2016 principal-allocation PDF; the complementary component is unavailable.",
    call. = FALSE
  )
  alloc_2016 <- extract_fortaseg_2016_pdf()
}
dof_files <- data.table::data.table(
  year = c(2017L, 2018L, 2019L),
  path = file.path(raw_dir, "fortaseg", sprintf("dof_fortaseg_%s_lineamientos_print.html", c(2017, 2018, 2019)))
)
alloc_dof <- data.table::rbindlist(lapply(seq_len(nrow(dof_files)), function(i) {
  if (file.exists(dof_files$path[i])) extract_fortaseg_dof_allocations(dof_files$year[i], dof_files$path[i])
}), fill = TRUE)

wb_2020 <- clean_fortaseg_2020_workbook()
wb_2017 <- clean_fortaseg_2017_workbook_metadata()

alloc_pre2020 <- data.table::rbindlist(list(alloc_2016, alloc_dof), fill = TRUE)
alloc_pre2020 <- match_municipality_codes(alloc_pre2020)

alloc_2020 <- copy(wb_2020$aggregate)
if (nrow(alloc_2020)) {
  alloc_2020[, `:=`(
    row_number = seq_len(.N),
    geo_state_name = state_name,
    geo_municipality_name = municipality_name,
    state_key = state_key_standard(state_name),
    municipality_key = name_key(municipality_name),
    match_status = "coded_in_source"
  )]
}

alloc_all <- data.table::rbindlist(list(alloc_pre2020, alloc_2020), fill = TRUE)
data.table::setcolorder(
  alloc_all,
  intersect(c(
    "year", "cvegeo", "cve_ent", "cve_mun", "state_name", "municipality_name",
    "amount_nominal", "amount_modified", "amount_committed", "amount_accrued",
    "amount_paid", "amount_type", "match_status", "source_document"
  ), names(alloc_all))
)
data.table::setorder(alloc_all, year, cvegeo, state_name, municipality_name)

diagnostics <- alloc_all[, .(
  n_rows = .N,
  n_municipalities = data.table::uniqueN(cvegeo, na.rm = TRUE),
  amount_nominal = sum(amount_nominal, na.rm = TRUE),
  unmatched = sum(match_status == "unmatched_name", na.rm = TRUE)
), by = year][order(year)]

treatment_audit <- make_treatment_audit(alloc_all)
program_financial_audit_2020 <- make_2020_program_financial_audit(wb_2020$detail)
coparticipation_rule_audit_2020 <- make_2020_coparticipation_rule_audit(wb_2020$aggregate)

write_tabular(alloc_all, "fortaseg/fortaseg_allocations_municipality_year", csv = TRUE, parquet = TRUE)
write_tabular(
  alloc_all[year == 2016L],
  "fortaseg/fortaseg_2016_allocation_components",
  csv = TRUE,
  parquet = TRUE
)
write_tabular(diagnostics, "fortaseg/fortaseg_allocations_diagnostics", csv = TRUE, parquet = TRUE)
write_tabular(treatment_audit, "fortaseg/fortaseg_treatment_audit_year", csv = TRUE, parquet = TRUE)
write_tabular(program_financial_audit_2020, "fortaseg/fortaseg_2020_program_financial_audit", csv = TRUE, parquet = TRUE)
write_tabular(coparticipation_rule_audit_2020, "fortaseg/fortaseg_2020_coparticipation_rule_audit", csv = TRUE, parquet = TRUE)
write_tabular(wb_2020$detail, "fortaseg/fortaseg_2020_subprogram_detail", csv = TRUE, parquet = TRUE)
write_tabular(wb_2017$sheets, "fortaseg/fortaseg_2017_workbook_sheet_inventory", csv = TRUE, parquet = TRUE)
write_tabular(wb_2017$catalog, "fortaseg/fortaseg_2017_variable_catalog", csv = TRUE, parquet = TRUE)
write_tabular(wb_2017$concentrado, "fortaseg/fortaseg_2017_concentrado_raw", csv = TRUE, parquet = TRUE)

write_build_manifest()
