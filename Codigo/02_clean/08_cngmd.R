source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
load_required_packages()
setup_processed_dirs()

extract_year <- function(x) {
  y <- stringr::str_extract(x, "20[0-9]{2}")
  suppressWarnings(as.integer(y))
}

extract_module <- function(x) {
  m <- stringr::str_match(x, "/m([0-9]+)/")[, 2]
  ifelse(is.na(m), NA_character_, paste0("m", m))
}

canonical_member <- function(x) {
  x <- to_utf8(x)
  gsub("\\\\", "/", x, useBytes = TRUE)
}

safe_stem <- function(x) {
  x <- tools::file_path_sans_ext(basename(x))
  vapply(x, function(x_i) clean_names(x_i)[1], character(1), USE.NAMES = FALSE)
}

read_cngmd_member <- function(zip_path, member) {
  dt <- read_zip_member(zip_path, member)
  data.table::setnames(dt, clean_names(names(dt)))
  cve_candidates <- intersect(c("ubicageo_c", "cvegeo", "cve_geo", "id_municipio", "cve_mun"), names(dt))
  if (length(cve_candidates) > 0) {
    dt[, cvegeo := std_cvegeo_from_any(get(cve_candidates[1]))]
    dt[, cve_ent := substr(cvegeo, 1, 2)]
    dt[, cve_mun := substr(cvegeo, 3, 5)]
  }
  dt
}

process_cngmd_zips <- function() {
  zip_files <- list.files(file.path(raw_dir, "cngmd"), pattern = "\\.zip$", recursive = TRUE, full.names = TRUE)
  zip_files <- zip_files[!grepl("candidate_probe|alternative_sources|official_round6", zip_files)]
  mode <- Sys.getenv("CNGMD_MODE", unset = "all")
  if (identical(mode, "security")) {
    cngmd_root <- normalizePath(file.path(raw_dir, "cngmd"), winslash = "/", mustWork = TRUE)
    rel_paths <- sub(paste0("^", cngmd_root, "/?"), "", normalizePath(zip_files, winslash = "/", mustWork = FALSE))
    zip_files <- zip_files[grepl("(^|/)m[34]/|seg|pol|just", rel_paths, ignore.case = TRUE)]
  }
  if (identical(mode, "threshold_cotreatments")) {
    # Minimal reproducible extraction required by the population-threshold
    # co-treatment audit. Keeping this list explicit avoids rebuilding every
    # CNGMD table when only five source ZIPs are needed.
    required_zip_basenames <- c(
      "integrantes_ayuntami_cngmd2019_csv.zip",
      "inst_juri_territorial_cngmd2019_csv.zip",
      "ayuntamientos_cngmd2021_csv.zip",
      "ins_jur_plan_cngmd2021_csv.zip",
      "estruc_org_imple_mhjc_cngmd2021_csv.zip"
    )
    zip_files <- zip_files[basename(zip_files) %in% required_zip_basenames]
    missing_zips <- setdiff(required_zip_basenames, basename(zip_files))
    if (length(missing_zips)) {
      stop(
        "Missing CNGMD ZIPs required for the threshold co-treatment audit: ",
        paste(missing_zips, collapse = ", "),
        call. = FALSE
      )
    }
    # Archived/download mirrors can contain the same named ZIP more than once,
    # including broken HTML downloads. Prefer a valid ZIP deterministically.
    zip_candidates <- data.table::data.table(
      path = zip_files,
      source_name = basename(zip_files),
      valid_zip = vapply(
        zip_files,
        function(z) identical(file_signature(z), "zip_xlsx"),
        logical(1)
      )
    )
    data.table::setorder(zip_candidates, source_name, -valid_zip, path)
    zip_candidates <- zip_candidates[, .SD[1], by = source_name]
    zip_files <- zip_candidates[
      match(required_zip_basenames, source_name),
      path
    ]
  }
  max_zips <- suppressWarnings(as.integer(Sys.getenv("CNGMD_MAX_ZIPS", unset = NA_character_)))
  if (!is.na(max_zips)) zip_files <- head(zip_files, max_zips)

  manifest <- list()
  for (zip_path in zip_files) {
    year <- extract_year(zip_path)
    module <- extract_module(zip_path)
    if (!identical(file_signature(zip_path), "zip_xlsx")) {
      manifest[[length(manifest) + 1]] <- data.table::data.table(
        year = year, module = module,
        source_zip = normalizePath(zip_path, winslash = "/", mustWork = FALSE),
        source_member = NA_character_, output = NA_character_,
        rows = NA_integer_, cols = NA_integer_, status = "skipped_not_zip"
      )
      next
    }
    zinfo <- tryCatch(zip_members(zip_path), error = function(e) {
      manifest[[length(manifest) + 1]] <<- data.table::data.table(
        year = year, module = module,
        source_zip = normalizePath(zip_path, winslash = "/", mustWork = FALSE),
        source_member = NA_character_, output = NA_character_,
        rows = NA_integer_, cols = NA_integer_, status = paste("zip_error", conditionMessage(e))
      )
      NULL
    })
    if (is.null(zinfo)) next
    zinfo[, canonical_name := canonical_member(Name)]
    members <- zinfo[grepl("^conjunto[ _]de[ _]datos/.*\\.csv$", canonical_name, ignore.case = TRUE), Name]
    if (!length(members)) next
    zip_stem <- safe_stem(zip_path)
    for (member in members) {
      member_stem <- safe_stem(member)
      message("CNGMD ", year, " ", module, " ", basename(zip_path), " :: ", basename(member))
      dt <- tryCatch(read_cngmd_member(zip_path, member), error = function(e) {
        manifest[[length(manifest) + 1]] <<- data.table::data.table(
          year = year, module = module, source_zip = normalizePath(zip_path, winslash = "/", mustWork = FALSE),
          source_member = member, output = NA_character_, rows = NA_integer_, cols = NA_integer_,
          status = paste("error", conditionMessage(e))
        )
        NULL
      })
      if (is.null(dt)) next
      dt[, `:=`(
        cngmd_year = year,
        cngmd_module = module,
        source_zip = normalizePath(zip_path, winslash = "/", mustWork = FALSE),
        source_member = canonical_member(member)
      )]
      rel_base <- file.path("cngmd", paste0("year_", year), ifelse(is.na(module), "module_unknown", module), paste0(zip_stem, "__", member_stem))
      out <- write_tabular(dt, rel_base, csv = FALSE, parquet = TRUE)
      manifest[[length(manifest) + 1]] <- data.table::data.table(
        year = year, module = module, source_zip = normalizePath(zip_path, winslash = "/", mustWork = FALSE),
        source_member = canonical_member(member), output = out[1], rows = nrow(dt), cols = ncol(dt), status = "ok"
      )
    }
  }
  data.table::rbindlist(manifest, fill = TRUE)
}

process_cngmd_2025_tabulados <- function() {
  mode <- Sys.getenv("CNGMD_MODE", unset = "all")
  if (mode %in% c("security", "threshold_cotreatments")) {
    return(data.table::data.table())
  }
  xlsx_files <- list.files(file.path(raw_dir, "cngmd", "cngmd_2025_tabulados"), pattern = "\\.xlsx$", full.names = TRUE)
  manifest <- list()
  for (path in xlsx_files) {
    sheets <- readxl::excel_sheets(path)
    for (sh in sheets) {
      message("CNGMD 2025 tabulado ", basename(path), " :: ", sh)
      dt <- tryCatch(data.table::as.data.table(readxl::read_excel(path, sheet = sh)), error = function(e) NULL)
      if (is.null(dt)) next
      data.table::setnames(dt, clean_names(names(dt)))
      dt[, `:=`(
        cngmd_year = 2025L,
        source_workbook = normalizePath(path, winslash = "/", mustWork = FALSE),
        source_sheet = sh
      )]
      rel_base <- file.path("cngmd", "year_2025_tabulados", paste0(safe_stem(path), "__", clean_names(sh)))
      out <- write_tabular(dt, rel_base, csv = FALSE, parquet = TRUE)
      manifest[[length(manifest) + 1]] <- data.table::data.table(
        year = 2025L, module = NA_character_, source_zip = NA_character_,
        source_member = paste(basename(path), sh, sep = "::"), output = out[1],
        rows = nrow(dt), cols = ncol(dt), status = "ok_tabulado"
      )
    }
  }
  data.table::rbindlist(manifest, fill = TRUE)
}

zip_manifest <- process_cngmd_zips()
tab_manifest <- process_cngmd_2025_tabulados()
manifest <- data.table::rbindlist(list(zip_manifest, tab_manifest), fill = TRUE)

if (nrow(manifest)) {
  manifest[, manifest_row := .I]
  manifest[, source_zip_stem := fifelse(!is.na(source_zip), safe_stem(source_zip), NA_character_)]
  manifest[, member_key := fifelse(!is.na(source_member), paste(year, source_member, sep = "||"), NA_character_)]
  ok_member_keys <- unique(manifest[grepl("^ok", status), member_key])
  manifest[
    !grepl("^ok", status) & !is.na(member_key) & member_key %in% ok_member_keys,
    status := paste("ok_redundant_member_processed_elsewhere", status)
  ]

  ok_stems <- unique(manifest[grepl("^ok", status) & !is.na(source_zip_stem), .(year, source_zip_stem)])
  redundant_broken_downloads <- manifest[
    !grepl("^ok", status) & status == "skipped_not_zip" & !is.na(source_zip_stem),
    .(manifest_row, year, source_zip_stem)
  ][ok_stems, on = .(year, source_zip_stem), nomatch = 0L]
  if (nrow(redundant_broken_downloads)) {
    manifest[redundant_broken_downloads$manifest_row, status := "ok_redundant_broken_download_valid_copy_processed"]
  }
  manifest[, c("manifest_row", "source_zip_stem", "member_key") := NULL]
}

write_tabular(manifest, "cngmd/cngmd_processed_table_manifest", csv = TRUE, parquet = TRUE)

diag <- manifest[, .(
  tables = .N,
  rows = sum(rows, na.rm = TRUE),
  errors = sum(!grepl("^ok", status), na.rm = TRUE)
), by = .(year, module)][order(year, module)]
write_tabular(diag, "cngmd/cngmd_processed_table_diagnostics", csv = TRUE, parquet = TRUE)

write_build_manifest()
