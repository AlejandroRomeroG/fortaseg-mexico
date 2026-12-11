source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
load_required_packages()
setup_processed_dirs()

read_processed <- function(relative_base) {
  parquet_path <- file.path(processed_dir, paste0(relative_base, ".parquet"))
  csv_path <- file.path(processed_dir, paste0(relative_base, ".csv"))
  if (file.exists(parquet_path)) {
    return(list(
      data = data.table::as.data.table(arrow::read_parquet(parquet_path)),
      path = normalizePath(parquet_path, winslash = "/", mustWork = FALSE)
    ))
  }
  if (file.exists(csv_path)) {
    return(list(
      data = data.table::fread(csv_path, showProgress = FALSE),
      path = normalizePath(csv_path, winslash = "/", mustWork = FALSE)
    ))
  }
  stop("Missing processed table: ", relative_base, call. = FALSE)
}

audit_cvegeo <- function(x) {
  out <- std_cvegeo_from_any(x)
  out[is.na(x)] <- NA_character_
  out
}

empty_findings <- function() {
  data.table::data.table(
    severity = character(),
    dataset = character(),
    check = character(),
    detail = character()
  )
}

add_finding <- function(findings, severity, dataset, check, detail) {
  data.table::rbindlist(list(
    findings,
    data.table::data.table(
      severity = severity,
      dataset = dataset,
      check = check,
      detail = as.character(detail)
    )
  ), fill = TRUE)
}

check_key_missing <- function(dt, key_cols) {
  if (!length(key_cols) || any(!key_cols %in% names(dt))) return(NA_integer_)
  miss <- rep(FALSE, nrow(dt))
  for (col in key_cols) {
    val <- dt[[col]]
    if (is.character(val)) {
      miss <- miss | is.na(val) | clean_text(val) == ""
    } else {
      miss <- miss | is.na(val)
    }
  }
  sum(miss)
}

get_duplicate_groups <- function(dt, key_cols) {
  if (!length(key_cols) || any(!key_cols %in% names(dt))) return(data.table::data.table())
  dup <- dt[, .N, by = key_cols][N > 1L][order(-N)]
  dup
}

numeric_profile <- function(dt, spec_name, numeric_cols) {
  cols <- intersect(numeric_cols, names(dt))
  if (!length(cols)) return(data.table::data.table())
  data.table::rbindlist(lapply(cols, function(col) {
    val <- suppressWarnings(as.numeric(dt[[col]]))
    data.table::data.table(
      dataset = spec_name,
      variable = col,
      n = length(val),
      n_missing = sum(is.na(val)),
      n_negative = sum(val < 0, na.rm = TRUE),
      min = suppressWarnings(min(val, na.rm = TRUE)),
      p01 = suppressWarnings(as.numeric(stats::quantile(val, 0.01, na.rm = TRUE, names = FALSE))),
      median = suppressWarnings(stats::median(val, na.rm = TRUE)),
      mean = suppressWarnings(mean(val, na.rm = TRUE)),
      p99 = suppressWarnings(as.numeric(stats::quantile(val, 0.99, na.rm = TRUE, names = FALSE))),
      max = suppressWarnings(max(val, na.rm = TRUE)),
      total = suppressWarnings(sum(val, na.rm = TRUE))
    )
  }), fill = TRUE)
}

year_profile <- function(dt, spec_name, year_col, cvegeo_col = "cvegeo") {
  if (is.null(year_col) || !year_col %in% names(dt)) return(data.table::data.table())
  dt[, .audit_year := suppressWarnings(as.integer(get(year_col)))]
  if (!is.null(cvegeo_col) && length(cvegeo_col) == 1L && cvegeo_col %in% names(dt)) {
    dt[, .audit_cvegeo := audit_cvegeo(get(cvegeo_col))]
    out <- dt[, .(
      rows = .N,
      unique_cvegeo = data.table::uniqueN(.audit_cvegeo, na.rm = TRUE),
      missing_cvegeo = sum(is.na(.audit_cvegeo)),
      invalid_cvegeo = sum(!is.na(.audit_cvegeo) & (!grepl("^[0-9]{5}$", .audit_cvegeo) | .audit_cvegeo == "00000" | substr(.audit_cvegeo, 3, 5) == "000"))
    ), by = .(year = .audit_year)][order(year)]
    out[, dataset := spec_name]
    data.table::setcolorder(out, "dataset")
    dt[, .audit_cvegeo := NULL]
  } else {
    out <- dt[, .(rows = .N), by = .(year = .audit_year)][order(year)]
    out[, dataset := spec_name]
    data.table::setcolorder(out, "dataset")
  }
  dt[, .audit_year := NULL]
  out
}

audit_dataset <- function(spec, crosswalk_cvegeo) {
  findings <- empty_findings()
  duplicate_examples <- data.table::data.table()
  missing_key_examples <- data.table::data.table()
  cvegeo_not_in_crosswalk_examples <- data.table::data.table()

  loaded <- tryCatch(read_processed(spec$relative_base), error = function(e) e)
  if (inherits(loaded, "error")) {
    findings <- add_finding(findings, "error", spec$name, "read_table", conditionMessage(loaded))
    return(list(
      summary = data.table::data.table(dataset = spec$name, path = NA_character_, rows = NA_integer_, cols = NA_integer_),
      findings = findings,
      year_coverage = data.table::data.table(),
      duplicates = duplicate_examples,
      missing_keys = missing_key_examples,
      cvegeo_not_in_crosswalk = cvegeo_not_in_crosswalk_examples,
      numeric_ranges = data.table::data.table()
    ))
  }

  dt <- loaded$data
  missing_cols <- setdiff(spec$required_cols, names(dt))
  if (length(missing_cols)) {
    findings <- add_finding(
      findings, "error", spec$name, "required_columns",
      paste("Missing columns:", paste(missing_cols, collapse = ", "))
    )
  }

  key_missing <- check_key_missing(dt, spec$key_cols)
  if (!is.na(key_missing) && key_missing > 0) {
    severity <- if (isTRUE(spec$allow_missing_key)) "warning" else "error"
    findings <- add_finding(findings, severity, spec$name, "missing_key", paste(key_missing, "rows have missing key values"))
    key_cols <- spec$key_cols[spec$key_cols %in% names(dt)]
    if (length(key_cols)) {
      miss <- rep(FALSE, nrow(dt))
      for (col in key_cols) miss <- miss | is.na(dt[[col]]) | (is.character(dt[[col]]) & clean_text(dt[[col]]) == "")
      missing_key_examples <- data.table::copy(dt[miss, head(.SD, 50), .SDcols = key_cols])
      missing_key_examples[, dataset := spec$name]
      data.table::setcolorder(missing_key_examples, "dataset")
    }
  }

  duplicate_groups <- get_duplicate_groups(dt, spec$key_cols)
  duplicate_key_rows <- if (nrow(duplicate_groups)) sum(duplicate_groups$N) else 0L
  if (duplicate_key_rows > 0 && !isTRUE(spec$allow_duplicate_keys)) {
    findings <- add_finding(findings, "error", spec$name, "duplicate_key", paste(duplicate_key_rows, "rows belong to duplicate key groups"))
  }
  if (nrow(duplicate_groups)) {
    duplicate_examples <- head(duplicate_groups, 50)
    duplicate_examples[, dataset := spec$name]
    data.table::setcolorder(duplicate_examples, "dataset")
  }

  year_min <- NA_integer_
  year_max <- NA_integer_
  outside_years <- integer()
  missing_years <- integer()
  if (!is.null(spec$year_col) && spec$year_col %in% names(dt)) {
    years <- suppressWarnings(as.integer(dt[[spec$year_col]]))
    year_min <- suppressWarnings(min(years, na.rm = TRUE))
    year_max <- suppressWarnings(max(years, na.rm = TRUE))
    present_years <- sort(unique(years[!is.na(years)]))
    if (length(spec$expected_years)) {
      missing_years <- setdiff(spec$expected_years, present_years)
      outside_years <- setdiff(present_years, spec$expected_years)
      if (length(missing_years)) {
        findings <- add_finding(findings, "warning", spec$name, "missing_expected_years", paste(missing_years, collapse = ", "))
      }
      if (length(outside_years)) {
        findings <- add_finding(findings, "warning", spec$name, "outside_expected_years", paste(outside_years, collapse = ", "))
      }
    }
  }

  missing_cvegeo <- NA_integer_
  invalid_cvegeo <- NA_integer_
  not_in_crosswalk <- NA_integer_
  if (!is.null(spec$cvegeo_col) && spec$cvegeo_col %in% names(dt)) {
    cve <- audit_cvegeo(dt[[spec$cvegeo_col]])
    invalid <- !is.na(cve) & (!grepl("^[0-9]{5}$", cve) | cve == "00000" | substr(cve, 3, 5) == "000")
    missing_cvegeo <- sum(is.na(cve))
    invalid_cvegeo <- sum(invalid)
    not_in_crosswalk <- sum(!is.na(cve) & !(cve %in% crosswalk_cvegeo))
    if (missing_cvegeo > 0 && !isTRUE(spec$allow_missing_cvegeo)) {
      findings <- add_finding(findings, "error", spec$name, "missing_cvegeo", paste(missing_cvegeo, "rows missing cvegeo"))
    }
    if (invalid_cvegeo > 0) {
      findings <- add_finding(findings, "error", spec$name, "invalid_cvegeo", paste(invalid_cvegeo, "rows have invalid cvegeo format or state total codes"))
    }
    if (not_in_crosswalk > 0) {
      findings <- add_finding(findings, "warning", spec$name, "cvegeo_not_in_2020_crosswalk", paste(not_in_crosswalk, "rows have cvegeo outside the 2020 INEGI crosswalk"))
      bad <- data.table::data.table(
        cvegeo = cve,
        year = if (!is.null(spec$year_col) && spec$year_col %in% names(dt)) {
          suppressWarnings(as.integer(dt[[spec$year_col]]))
        } else {
          NA_integer_
        }
      )
      cvegeo_not_in_crosswalk_examples <- bad[
        !is.na(cvegeo) & !(cvegeo %in% crosswalk_cvegeo),
        .(rows = .N),
        by = .(year, cvegeo)
      ][order(year, cvegeo)]
      cvegeo_not_in_crosswalk_examples[, dataset := spec$name]
      data.table::setcolorder(cvegeo_not_in_crosswalk_examples, "dataset")
    }
  }

  numeric_ranges <- numeric_profile(dt, spec$name, spec$numeric_nonnegative)
  if (nrow(numeric_ranges)) {
    bad <- numeric_ranges[n_negative > 0]
    if (nrow(bad)) {
      findings <- add_finding(
        findings, "error", spec$name, "negative_values",
        paste(paste0(bad$variable, "=", bad$n_negative), collapse = "; ")
      )
    }
  }

  summary <- data.table::data.table(
    dataset = spec$name,
    path = loaded$path,
    rows = nrow(dt),
    cols = ncol(dt),
    key_cols = paste(spec$key_cols, collapse = "|"),
    key_missing_rows = key_missing,
    duplicate_key_rows = duplicate_key_rows,
    year_col = ifelse(is.null(spec$year_col), NA_character_, spec$year_col),
    year_min = year_min,
    year_max = year_max,
    missing_cvegeo = missing_cvegeo,
    invalid_cvegeo = invalid_cvegeo,
    cvegeo_not_in_2020_crosswalk = not_in_crosswalk
  )

  list(
    summary = summary,
    findings = findings,
    year_coverage = year_profile(dt, spec$name, spec$year_col, spec$cvegeo_col),
    duplicates = duplicate_examples,
    missing_keys = missing_key_examples,
    cvegeo_not_in_crosswalk = cvegeo_not_in_crosswalk_examples,
    numeric_ranges = numeric_ranges
  )
}

crosswalk <- read_processed("crosswalks/municipalities_2020_inegi")$data
crosswalk_cvegeo <- unique(audit_cvegeo(crosswalk$cvegeo))

specs <- list(
  list(
    name = "crosswalk_municipalities_2020",
    relative_base = "crosswalks/municipalities_2020_inegi",
    key_cols = c("cvegeo"),
    year_col = NULL,
    expected_years = integer(),
    cvegeo_col = "cvegeo",
    required_cols = c("cvegeo", "cve_ent", "cve_mun", "state_name", "municipality_name"),
    numeric_nonnegative = c("pop_2020", "female_pop_2020", "male_pop_2020", "occupied_dwellings_2020")
  ),
  list(
    name = "conapo_population_2015_2025",
    relative_base = "conapo/population_municipality_year_2015_2025",
    key_cols = c("year", "cvegeo"),
    year_col = "year",
    expected_years = 2015:2025,
    cvegeo_col = "cvegeo",
    required_cols = c("year", "cvegeo", "pob_total"),
    numeric_nonnegative = c("pob_00_011", "pob_012_29", "pob_30_59", "pob_60_mm", "pob_total")
  ),
  list(
    name = "conapo_marginalization",
    relative_base = "conapo/marginalization_municipality_year",
    key_cols = c("year", "cvegeo"),
    year_col = "year",
    expected_years = c(2010L, 2015L, 2020L),
    cvegeo_col = "cvegeo",
    required_cols = c("year", "cvegeo", "population", "marginalization_index"),
    numeric_nonnegative = c("population")
  ),
  list(
    name = "inpc_annual_deflator_2020",
    relative_base = "deflators/inpc_annual_deflator_2020",
    key_cols = c("year"),
    year_col = "year",
    expected_years = integer(),
    cvegeo_col = NULL,
    required_cols = c("year", "inpc_annual", "deflator_to_2020"),
    numeric_nonnegative = c("inpc_annual", "deflator_to_2020", "inpc_base_2020")
  ),
  list(
    name = "fortaseg_allocations",
    relative_base = "fortaseg/fortaseg_allocations_municipality_year",
    key_cols = c("year", "cvegeo"),
    year_col = "year",
    expected_years = 2016:2020,
    cvegeo_col = "cvegeo",
    required_cols = c("year", "cvegeo", "amount_nominal", "match_status"),
    numeric_nonnegative = c("amount_nominal", "amount_modified", "amount_committed", "amount_accrued", "amount_paid")
  ),
  list(
    name = "fortaseg_2020_subprogram_detail",
    relative_base = "fortaseg/fortaseg_2020_subprogram_detail",
    key_cols = c("year", "cvegeo", "program", "subprogram"),
    year_col = "year",
    expected_years = 2020L,
    cvegeo_col = "cvegeo",
    required_cols = c("year", "cvegeo", "program", "subprogram", "amount_convened"),
    numeric_nonnegative = c("amount_convened", "amount_modified", "amount_committed", "amount_accrued", "amount_paid"),
    allow_duplicate_keys = TRUE
  ),
  list(
    name = "sesnsp_selected_outcomes",
    relative_base = "sesnsp_crime/sesnsp_selected_outcomes_municipality_year",
    key_cols = c("year", "cvegeo"),
    year_col = "year",
    expected_years = 2015:2025,
    cvegeo_col = "cvegeo",
    required_cols = c("year", "cvegeo", "homicide_doloso", "narcomenudeo", "total_reported_crimes"),
    numeric_nonnegative = c("homicide_doloso", "homicide_culposo", "femicide", "narcomenudeo", "extortion", "kidnapping", "vehicle_theft", "business_robbery", "total_reported_crimes")
  ),
  list(
    name = "sesnsp_nonmunicipal_selected_excluded",
    relative_base = "sesnsp_crime/sesnsp_nonmunicipal_selected_outcomes_excluded",
    key_cols = c("year", "cvegeo"),
    year_col = "year",
    expected_years = 2015:2025,
    cvegeo_col = NULL,
    required_cols = c("year", "cvegeo", "municipality_name", "exclusion_reason", "total_reported_crimes"),
    numeric_nonnegative = c("homicide_doloso", "homicide_culposo", "femicide", "narcomenudeo", "extortion", "kidnapping", "vehicle_theft", "business_robbery", "total_reported_crimes")
  ),
  list(
    name = "sesnsp_annual_offense",
    relative_base = "sesnsp_crime/sesnsp_crime_municipality_year_offense",
    key_cols = c("year", "cvegeo", "legal_good", "crime_type", "crime_subtype", "modality"),
    year_col = "year",
    expected_years = 2015:2025,
    cvegeo_col = "cvegeo",
    required_cols = c("year", "cvegeo", "crime_type", "crime_subtype", "modality", "count"),
    numeric_nonnegative = c("count")
  ),
  list(
    name = "sesnsp_nonmunicipal_annual_excluded",
    relative_base = "sesnsp_crime/sesnsp_nonmunicipal_year_offense_excluded",
    key_cols = c("year", "cvegeo", "legal_good", "crime_type", "crime_subtype", "modality"),
    year_col = "year",
    expected_years = 2015:2025,
    cvegeo_col = NULL,
    required_cols = c("year", "cvegeo", "crime_type", "crime_subtype", "modality", "count", "exclusion_reason"),
    numeric_nonnegative = c("count")
  ),
  list(
    name = "inegi_homicides_occurrence",
    relative_base = "inegi_mortality/homicides_by_occurrence_municipality_year",
    key_cols = c("year", "cvegeo"),
    year_col = "year",
    expected_years = 2012:2024,
    cvegeo_col = "cvegeo",
    required_cols = c("year", "cvegeo", "homicide_deaths"),
    numeric_nonnegative = c("homicide_deaths")
  ),
  list(
    name = "inegi_homicides_residence",
    relative_base = "inegi_mortality/homicides_by_residence_municipality_year",
    key_cols = c("year", "cvegeo"),
    year_col = "year",
    expected_years = 2012:2024,
    cvegeo_col = "cvegeo",
    required_cols = c("year", "cvegeo", "homicide_deaths"),
    numeric_nonnegative = c("homicide_deaths")
  ),
  list(
    name = "inegi_homicides_registration",
    relative_base = "inegi_mortality/homicides_by_registration_municipality_year",
    key_cols = c("registration_year", "cvegeo"),
    year_col = "registration_year",
    expected_years = 2012:2024,
    cvegeo_col = "cvegeo",
    required_cols = c("registration_year", "cvegeo", "homicide_deaths"),
    numeric_nonnegative = c("homicide_deaths")
  ),
  list(
    name = "inegi_homicides_occurrence_outside_window_excluded",
    relative_base = "inegi_mortality/homicide_occurrence_year_outside_window_excluded",
    key_cols = character(),
    year_col = "anio_ocur_int",
    expected_years = integer(),
    cvegeo_col = NULL,
    required_cols = c("anio_ocur_int", "cvegeo_occur", "source_zip"),
    numeric_nonnegative = integer(),
    allow_missing_key = TRUE,
    allow_duplicate_keys = TRUE
  ),
  list(
    name = "inegi_homicides_residence_outside_window_excluded",
    relative_base = "inegi_mortality/homicide_residence_year_outside_window_excluded",
    key_cols = character(),
    year_col = "anio_ocur_int",
    expected_years = integer(),
    cvegeo_col = NULL,
    required_cols = c("anio_ocur_int", "cvegeo_resid", "source_zip"),
    numeric_nonnegative = integer(),
    allow_missing_key = TRUE,
    allow_duplicate_keys = TRUE
  ),
  list(
    name = "efipem_summary",
    relative_base = "efipem/efipem_municipal_annual_summary_2015_onward",
    key_cols = c("year", "cvegeo"),
    year_col = "year",
    expected_years = 2015:2024,
    cvegeo_col = "cvegeo",
    required_cols = c("year", "cvegeo", "total_revenue", "total_expenditure"),
    numeric_nonnegative = c("total_revenue", "total_expenditure", "security_keyword_expenditure", "federal_transfer_keyword_revenue")
  ),
  list(
    name = "fortamun_municipality_year",
    relative_base = "ramo33_fortamun/fortamun_municipality_year",
    key_cols = c("year", "cvegeo"),
    year_col = "year",
    expected_years = 2016:2025,
    cvegeo_col = "cvegeo",
    required_cols = c("year", "cvegeo", "monto_aprobado", "monto_pagado"),
    numeric_nonnegative = c("monto_aprobado", "monto_modificado", "monto_recaudado", "monto_comprometido", "monto_devengado", "monto_ejercido", "monto_pagado", "records")
  ),
  list(
    name = "fortamun_state_government_excluded",
    relative_base = "ramo33_fortamun/fortamun_state_government_records_excluded",
    key_cols = character(),
    year_col = "ciclo",
    expected_years = 2016:2025,
    cvegeo_col = NULL,
    required_cols = c("ciclo", "entidad_federativa", "municipio"),
    numeric_nonnegative = c("monto_aprobado", "monto_pagado"),
    allow_missing_key = TRUE,
    allow_duplicate_keys = TRUE
  ),
  list(
    name = "cngmd_manifest",
    relative_base = "cngmd/cngmd_processed_table_manifest",
    key_cols = character(),
    year_col = "year",
    expected_years = integer(),
    cvegeo_col = NULL,
    required_cols = c("year", "status", "source_zip", "source_member"),
    numeric_nonnegative = c("rows", "cols"),
    allow_missing_key = TRUE,
    allow_duplicate_keys = TRUE
  )
)

results <- lapply(specs, audit_dataset, crosswalk_cvegeo = crosswalk_cvegeo)

summary <- data.table::rbindlist(lapply(results, `[[`, "summary"), fill = TRUE)
findings <- data.table::rbindlist(lapply(results, `[[`, "findings"), fill = TRUE)
year_coverage <- data.table::rbindlist(lapply(results, `[[`, "year_coverage"), fill = TRUE)
duplicates <- data.table::rbindlist(lapply(results, `[[`, "duplicates"), fill = TRUE)
missing_keys <- data.table::rbindlist(lapply(results, `[[`, "missing_keys"), fill = TRUE)
cvegeo_not_in_crosswalk <- data.table::rbindlist(lapply(results, `[[`, "cvegeo_not_in_crosswalk"), fill = TRUE)
numeric_ranges <- data.table::rbindlist(lapply(results, `[[`, "numeric_ranges"), fill = TRUE)
if (!ncol(duplicates)) duplicates <- data.table::data.table(dataset = character(), N = integer())
if (!ncol(missing_keys)) missing_keys <- data.table::data.table(dataset = character())
if (!ncol(cvegeo_not_in_crosswalk)) cvegeo_not_in_crosswalk <- data.table::data.table(dataset = character(), year = integer(), cvegeo = character(), rows = integer())

cngmd <- read_processed("cngmd/cngmd_processed_table_manifest")$data
if ("status" %in% names(cngmd)) {
  bad_cngmd <- cngmd[!grepl("^ok", status)]
  if (nrow(bad_cngmd)) {
    findings <- add_finding(
      findings,
      "warning",
      "cngmd_manifest",
      "non_ok_status",
      paste(nrow(bad_cngmd), "CNGMD manifest rows are not ok; see audit_cngmd_non_ok_status")
    )
  }
  write_tabular(bad_cngmd, "diagnostics/audit_cngmd_non_ok_status", csv = TRUE, parquet = TRUE)
}

summary[, audit_status := fifelse(
  dataset %in% findings[severity == "error", dataset],
  "error",
  fifelse(dataset %in% findings[severity == "warning", dataset], "warning", "ok")
)]
data.table::setorder(summary, dataset)
if (nrow(findings)) {
  findings[, severity_order := match(severity, c("error", "warning", "info"))]
  data.table::setorder(findings, severity_order, dataset, check)
  findings[, severity_order := NULL]
}
data.table::setorder(year_coverage, dataset, year)
data.table::setorder(cvegeo_not_in_crosswalk, dataset, year, cvegeo)
data.table::setorder(numeric_ranges, dataset, variable)

write_tabular(summary, "diagnostics/audit_dataset_summary", csv = TRUE, parquet = TRUE)
write_tabular(findings, "diagnostics/audit_findings", csv = TRUE, parquet = TRUE)
write_tabular(year_coverage, "diagnostics/audit_year_coverage", csv = TRUE, parquet = TRUE)
write_tabular(duplicates, "diagnostics/audit_duplicate_key_examples", csv = TRUE, parquet = TRUE)
write_tabular(missing_keys, "diagnostics/audit_missing_key_examples", csv = TRUE, parquet = TRUE)
write_tabular(cvegeo_not_in_crosswalk, "diagnostics/audit_cvegeo_not_in_crosswalk_examples", csv = TRUE, parquet = TRUE)
write_tabular(numeric_ranges, "diagnostics/audit_numeric_ranges", csv = TRUE, parquet = TRUE)

write_build_manifest()

message("Audit complete. Findings by severity:")
print(findings[, .N, by = severity][order(severity)])
