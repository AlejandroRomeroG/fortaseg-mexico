source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
load_required_packages(required_packages)
setup_processed_dirs()

eligibility_dir <- file.path(raw_dir, "fortaseg", "eligibility_2020")
historical_response_dir <- file.path(raw_dir, "fortaseg", "official_response_2016_2020")
successor_response_dir <- file.path(raw_dir, "fortaseg", "official_response_successors_2021")
dir.create(eligibility_dir, recursive = TRUE, showWarnings = FALSE)
dir.create(historical_response_dir, recursive = TRUE, showWarnings = FALSE)
dir.create(successor_response_dir, recursive = TRUE, showWarnings = FALSE)

candidate_paths <- unique(c(
  Sys.getenv("FORTASEG_2020_ELIGIBILITY_FILE", unset = NA_character_),
  file.path(eligibility_dir, "fortaseg_2020_eligibility_universe.csv"),
  file.path(eligibility_dir, "fortaseg_2020_eligibility_universe.xlsx"),
  file.path(eligibility_dir, "fortaseg_2020_eligibility_universe.xls"),
  file.path(eligibility_dir, "universo_elegibilidad_fortaseg_2020.csv"),
  file.path(eligibility_dir, "universo_elegibilidad_fortaseg_2020.xlsx"),
  file.path(raw_dir, "fortaseg", "fortaseg_2020_eligibility_universe.csv"),
  file.path(raw_dir, "fortaseg", "fortaseg_2020_eligibility_universe.xlsx"),
  file.path(raw_dir, "fortaseg", "fortaseg_2020_eligibility_universe.xls")
))
candidate_paths <- candidate_paths[!is.na(candidate_paths) & nzchar(candidate_paths)]
existing_paths <- candidate_paths[file.exists(candidate_paths)]

expected_fields <- data.table::data.table(
  field = c(
    "cvegeo",
    "state_name",
    "municipality_name",
    "evaluated_2020",
    "selected_2020",
    "eligibility_index_2020",
    "eligibility_rank_2020",
    "eligibility_cutoff_2020",
    "above_cutoff_2020",
    "selection_reason_2020",
    "allocation_initial_2020",
    "allocation_convened_2020",
    "allocation_modified_2020",
    "amount_paid_2020",
    "amount_executed_2020",
    "coparticipation_required_2020",
    "coparticipation_paid_2020",
    "mpidc_flag",
    "mp_flag",
    "mptid_flag",
    "mpfid_flag",
    "mpcpg_flag",
    "mcap_flag",
    "population_component_2020",
    "crime_incidence_component_2020",
    "police_force_component_2020",
    "institutional_capacity_component_2020",
    "cup_component_2020",
    "control_confidence_component_2020",
    "source_file",
    "source_cut_date"
  ),
  priority = c(
    "required",
    "required",
    "required",
    "required",
    "required",
    "required_if_existed",
    "required_if_existed",
    "required_if_existed",
    "required_if_existed",
    "required",
    "required",
    "strongly_preferred",
    "strongly_preferred",
    "strongly_preferred",
    "strongly_preferred",
    "required_for_fiscal_incidence",
    "strongly_preferred",
    "strongly_preferred",
    "strongly_preferred",
    "strongly_preferred",
    "strongly_preferred",
    "strongly_preferred",
    "strongly_preferred",
    "strongly_preferred",
    "strongly_preferred",
    "strongly_preferred",
    "strongly_preferred",
    "strongly_preferred",
    "strongly_preferred",
    "required",
    "strongly_preferred"
  ),
  purpose = c(
    "Harmonize to INEGI municipality identifiers.",
    "Identify state.",
    "Identify municipality or demarcation.",
    "Confirm the complete evaluated universe.",
    "Audit final beneficiary status.",
    "Running variable for eligibility cutoff design.",
    "Alternative running variable and audit of selection order.",
    "Threshold used for beneficiary selection.",
    "Assignment indicator for fuzzy/local designs.",
    "Classify ordinary selection, exceptions, cancellation, or state-policing cases.",
    "Intent-to-treat amount for direct fiscal loss.",
    "Grant-agreement amount.",
    "Modified amount after adjustments.",
    "Cash ministrations.",
    "Executed amount.",
    "Official municipal matching obligation; public 2020 rule indicates 20 percent of the assigned amount.",
    "Actual matching contribution.",
    "Criterion flag: incentive/high performance group.",
    "Criterion flag: population group.",
    "Criterion flag: tourist municipality with high crime incidence.",
    "Criterion flag: border municipality with high crime incidence.",
    "Criterion flag: conurbated/proximity/containment group.",
    "Criterion flag: state capital.",
    "Formula component and balance variable.",
    "Formula component and balance variable.",
    "Formula component and balance variable.",
    "Formula component and balance variable.",
    "Certificado Unico Policial or professionalization component.",
    "Police certification/control-confidence component.",
    "Trace source file or administrative extract.",
    "Date of the administrative extract."
  )
)

public_file_audit <- data.table::data.table(
  source = c(
    "Formulas_2020-CNSP.pdf",
    "Metodologia_FORTASEG_2020_VF.pdf",
    "IAEDFORTASEG2020.pdf",
    "AnexoACifrasdetalladasFORTASEG2020.xlsx",
    "DOF lineamientos 2020"
  ),
  local_path = c(
    file.path(raw_dir, "fortaseg", "round2_gobmx_attachments", "517545__Formulas_2020-CNSP.pdf"),
    file.path(raw_dir, "fortaseg", "round2_main_page_attachments", "554890__Metodologi_a_FORTASEG_2020_VF.pdf"),
    file.path(raw_dir, "fortaseg", "round2_main_page_attachments", "665397__IAEDFORTASEG2020.pdf"),
    file.path(raw_dir, "fortaseg", "round2_main_page_attachments", "665396__AnexoACifrasdetalladasFORTASEG2020.xlsx"),
    file.path(raw_dir, "fortaseg", "dof_fortaseg_2020_lineamientos_print.html")
  ),
  official_url = c(
    "https://www.gob.mx/cms/uploads/attachment/file/517545/Formulas_2020-CNSP.pdf",
    "https://www.gob.mx/cms/uploads/attachment/file/554890/Metodologi_a_FORTASEG_2020_VF.pdf",
    "https://www.gob.mx/cms/uploads/attachment/file/665397/IAEDFORTASEG2020.pdf",
    "https://www.gob.mx/cms/uploads/attachment/file/665396/AnexoACifrasdetalladasFORTASEG2020.xlsx",
    "https://www.dof.gob.mx/nota_detalle.php?codigo=5584605&fecha=23/01/2020"
  ),
  contains_eligibility_rules = c(TRUE, FALSE, FALSE, FALSE, TRUE),
  contains_distribution_rules = c(TRUE, FALSE, FALSE, FALSE, TRUE),
  contains_final_beneficiary_list = c(FALSE, FALSE, FALSE, FALSE, TRUE),
  contains_beneficiary_detail = c(FALSE, FALSE, TRUE, TRUE, FALSE),
  contains_execution_detail = c(FALSE, FALSE, TRUE, TRUE, FALSE),
  contains_required_coparticipation_rule = c(FALSE, FALSE, FALSE, FALSE, TRUE),
  contains_full_evaluated_universe = FALSE,
  contains_nonbeneficiaries = FALSE,
  contains_final_score_or_rank = FALSE,
  contains_cutoff_or_threshold = FALSE,
  contains_exception_flags = FALSE,
  note = c(
    "Documents formulas and eligibility criteria, not the evaluated universe or nonbeneficiaries.",
    "Documents second-ministracion progress methodology, not a municipality-level universe with nonbeneficiaries.",
    "Evaluation report over the 286 beneficiaries; useful for implementation but not the cutoff file.",
    "Beneficiary financial and execution detail; does not include nonbeneficiaries or a cutoff running variable.",
    "Legal rules, formula annexes, final beneficiary list, allocation amounts, and the 20 percent coparticipation rule; does not provide the full evaluated universe, rank, cutoff, or exceptions."
  )
)

rd_blockers <- data.table::data.table(
  requirement = c(
    "Full evaluated 2020 universe",
    "Nonbeneficiary municipalities",
    "Final eligibility score or index",
    "Eligibility rank or order of precedence",
    "Cutoff or threshold indicator",
    "Exception/cancellation/reassignment flags",
    "Official allocation stages",
    "Observed coparticipation deposits/execution"
  ),
  current_status = c(
    "missing",
    "missing",
    "missing",
    "missing",
    "missing",
    "missing",
    "partially_observed",
    "missing"
  ),
  current_public_evidence = c(
    "Public 2020 materials list the 286 beneficiaries but do not include all municipalities evaluated for eligibility.",
    "No local public source reviewed includes municipalities that failed the eligibility screen or were below the final selection margin.",
    "The DOF and formulas document criteria and formulas, but no final scalar score/index is available locally.",
    "No reviewed public source provides a final rank or order of precedence for all evaluated municipalities.",
    "No reviewed public source identifies the last selected municipality, first nonselected municipality, or threshold value.",
    "Public files do not flag ordinary selections, exceptions, cancellations, reassignments, or state-policing cases in a way usable for a local design.",
    "The project observes the 2020 convened allocation, modified amount, and paid amount for beneficiaries through Anexo A.",
    "The 2020 DOF rule implies a 20 percent required match, but the reviewed public files do not observe municipality-level deposits, payments, or execution of coparticipation."
  ),
  why_it_matters = c(
    "Needed to define treated and local-control units around the eligibility margin.",
    "Without nonbeneficiaries, a cutoff/RD-style design has no observed control side.",
    "Needed as a running variable if the selection rule was score based.",
    "Needed as a running variable if the rule was implemented through ordering rather than a scalar score.",
    "Needed to define local bandwidths and validate discontinuity/fuzzy assignment.",
    "Needed to distinguish rule-based assignment from discretionary or administrative deviations.",
    "Useful for intent-to-treat and treatment-on-the-treated diagnostics.",
    "Needed to separate required matching obligations from actual municipal own-source fiscal effort."
  ),
  requested_field = c(
    "evaluated_2020",
    "selected_2020",
    "eligibility_index_2020",
    "eligibility_rank_2020",
    "eligibility_cutoff_2020; above_cutoff_2020",
    "selection_reason_2020",
    "allocation_initial_2020; allocation_convened_2020; allocation_modified_2020; amount_paid_2020; amount_executed_2020",
    "coparticipation_paid_2020; amount_executed_2020"
  )
)

historical_expected_fields <- data.table::data.table(
  field = c(
    "year",
    "cvegeo",
    "state_name",
    "municipality_name",
    "evaluated",
    "selected",
    "selection_group",
    "selection_reason",
    "rule_document",
    "raw_selection_variable",
    "raw_selection_variable_source",
    "formula_component",
    "eligibility_index",
    "eligibility_rank",
    "eligibility_cutoff",
    "tie_break_rule",
    "exception_flag",
    "allocation_initial",
    "allocation_convened",
    "allocation_modified",
    "amount_committed",
    "amount_accrued",
    "amount_paid",
    "amount_executed",
    "reimbursements",
    "payment_date",
    "coparticipation_required",
    "coparticipation_paid",
    "coparticipation_executed",
    "subprogram",
    "physical_target",
    "source_cut_date",
    "source_file"
  ),
  priority = c(
    "required",
    "required",
    "required",
    "required",
    "required_if_available",
    "required",
    "strongly_preferred",
    "strongly_preferred",
    "required",
    "strongly_preferred",
    "strongly_preferred",
    "strongly_preferred",
    "required_if_existed",
    "required_if_existed",
    "required_if_existed",
    "required_if_existed",
    "strongly_preferred",
    "required",
    "strongly_preferred",
    "strongly_preferred",
    "strongly_preferred",
    "strongly_preferred",
    "strongly_preferred",
    "strongly_preferred",
    "strongly_preferred",
    "strongly_preferred",
    "strongly_preferred",
    "strongly_preferred",
    "strongly_preferred",
    "strongly_preferred",
    "strongly_preferred",
    "strongly_preferred",
    "required"
  ),
  purpose = c(
    "Identify FORTASEG fiscal year.",
    "Harmonize to INEGI municipality identifiers.",
    "Identify state.",
    "Identify municipality or demarcation.",
    "Audit annual evaluated universe when available.",
    "Annual beneficiary indicator.",
    "Distinguish ordinary, complementary, exception, cancellation, reassignment, or state-policing cases.",
    "Explain inclusion or exclusion under the annual rule.",
    "Trace annual lineamientos, formula, methodology, workbook, script, or internal rule file.",
    "Preserve raw variables used for eligibility, priority, ranking, or amount calculation.",
    "Identify source and cut date for each raw selection variable.",
    "Store transformed or weighted components used by the annual formula.",
    "Validate selection rules and historical exposure when a scalar index existed.",
    "Validate annual ranking or order of precedence when it existed.",
    "Validate annual threshold or local selection margin when it existed.",
    "Audit final order when scores or ranks were tied.",
    "Separate rule-based selection from administrative exceptions.",
    "Intent-to-treat annual grant amount.",
    "Grant-agreement amount.",
    "Modified amount after adjustments.",
    "Committed amount when tracked.",
    "Accrued amount when tracked.",
    "Cash ministrations.",
    "Execution amount.",
    "Returned resources.",
    "Date of ministrations or payments.",
    "Required municipal match.",
    "Actual matching contribution.",
    "Executed municipal match.",
    "Programmatic destination of resources.",
    "Physical goals when available.",
    "Date of the administrative extract.",
    "Trace source file or administrative extract."
  )
)

write_official_response_inventory <- function() {
  inventory_one_dir <- function(dir_path, response_type) {
    paths <- list.files(
      dir_path,
      pattern = "\\.(csv|txt|tsv|xlsx|xls|dbf|dta|rds)$",
      full.names = TRUE,
      recursive = TRUE,
      ignore.case = TRUE
    )
    if (!length(paths)) {
      return(data.table::data.table(
        response_type = response_type,
        file_path = character(),
        file_name = character(),
        extension = character(),
        size_bytes = numeric(),
        modified_time = as.POSIXct(character()),
        sheet = character(),
        rows_preview = integer(),
        cols_preview = integer(),
        cleaned_names_preview = character(),
        read_status = character()
      ))
    }
    data.table::rbindlist(lapply(paths, function(path) {
      ext <- tolower(tools::file_ext(path))
      info <- file.info(path)
      inspect_sheet <- function(sheet = NA_character_) {
        out <- tryCatch({
          if (ext %in% c("xlsx", "xls")) {
            preview <- data.table::as.data.table(readxl::read_excel(path, sheet = sheet, n_max = 50))
          } else if (ext %in% c("csv", "txt", "tsv")) {
            sep <- if (ext == "tsv") "\t" else "auto"
            preview <- data.table::fread(path, nrows = 50, sep = sep, encoding = "UTF-8", showProgress = FALSE)
          } else {
            preview <- data.table::data.table()
          }
          data.table::data.table(
            response_type = response_type,
            file_path = normalizePath(path, winslash = "/", mustWork = FALSE),
            file_name = basename(path),
            extension = ext,
            size_bytes = as.numeric(info$size),
            modified_time = as.POSIXct(info$mtime),
            sheet = ifelse(is.na(sheet), NA_character_, sheet),
            rows_preview = nrow(preview),
            cols_preview = ncol(preview),
            cleaned_names_preview = paste(clean_names(names(preview)), collapse = "; "),
            read_status = if (ext %in% c("csv", "txt", "tsv", "xlsx", "xls")) "preview_read" else "not_previewed_unsupported_extension"
          )
        }, error = function(e) {
          data.table::data.table(
            response_type = response_type,
            file_path = normalizePath(path, winslash = "/", mustWork = FALSE),
            file_name = basename(path),
            extension = ext,
            size_bytes = as.numeric(info$size),
            modified_time = as.POSIXct(info$mtime),
            sheet = ifelse(is.na(sheet), NA_character_, sheet),
            rows_preview = NA_integer_,
            cols_preview = NA_integer_,
            cleaned_names_preview = NA_character_,
            read_status = paste("preview_error:", conditionMessage(e))
          )
        })
        out
      }
      if (ext %in% c("xlsx", "xls")) {
        sheets <- tryCatch(readxl::excel_sheets(path), error = function(e) character())
        if (!length(sheets)) return(inspect_sheet(NA_character_))
        return(data.table::rbindlist(lapply(sheets, inspect_sheet), fill = TRUE))
      }
      inspect_sheet(NA_character_)
    }), fill = TRUE)
  }

  historical_inventory <- inventory_one_dir(historical_response_dir, "fortaseg_2016_2020_history")
  successor_inventory <- inventory_one_dir(successor_response_dir, "post_2021_successor_or_compensation")
  official_inventory <- data.table::rbindlist(list(historical_inventory, successor_inventory), fill = TRUE)

  official_status <- data.table::data.table(
    response_type = c("fortaseg_2016_2020_history", "post_2021_successor_or_compensation"),
    expected_drop_location = c(historical_response_dir, successor_response_dir),
    files_found = c(nrow(historical_inventory), nrow(successor_inventory)),
    status = c(
      if (nrow(historical_inventory)) "files_found_needs_manual_harmonization" else "missing_source",
      if (nrow(successor_inventory)) "files_found_needs_manual_harmonization" else "missing_source"
    ),
    note = c(
      "Historical files validate recipient histories, 2016 complementary records, 2019 base data, allocation stages, execution, and coparticipation. They do not automatically replace the current direct-2020-loss exposure.",
      "Successor or compensation files identify whether federal/state replacement mechanisms followed FORTASEG after 2021. They are diagnostic until cleaned into the panel."
    )
  )

  write_tabular(historical_expected_fields, "fortaseg/fortaseg_2016_2020_official_response_required_fields", csv = TRUE, parquet = TRUE)
  write_tabular(official_inventory, "fortaseg/fortaseg_official_response_file_inventory", csv = TRUE, parquet = TRUE)
  write_tabular(official_status, "fortaseg/fortaseg_official_response_status", csv = TRUE, parquet = TRUE)
  invisible(list(inventory = official_inventory, status = official_status))
}

write_official_response_inventory()

write_tabular(expected_fields, "fortaseg/fortaseg_2020_eligibility_required_fields", csv = TRUE, parquet = TRUE)
write_tabular(public_file_audit, "fortaseg/fortaseg_2020_eligibility_public_file_audit", csv = TRUE, parquet = TRUE)
write_tabular(rd_blockers, "fortaseg/fortaseg_2020_eligibility_rd_blockers", csv = TRUE, parquet = TRUE)

write_status <- function(status, source_path = NA_character_, rows = NA_integer_, cols = NA_integer_, note = NA_character_) {
  status_dt <- data.table::data.table(
    status = status,
    checked_at = as.character(Sys.time()),
    source_path = source_path,
    rows = rows,
    cols = cols,
    checked_paths = paste(candidate_paths, collapse = "; "),
    expected_drop_location = eligibility_dir,
    note = note
  )
  write_tabular(status_dt, "fortaseg/fortaseg_2020_eligibility_status", csv = TRUE, parquet = TRUE)
  invisible(status_dt)
}

read_eligibility_source <- function(path) {
  ext <- tolower(tools::file_ext(path))
  if (ext == "csv") {
    return(data.table::fread(path, encoding = "UTF-8", showProgress = FALSE))
  }
  if (ext %in% c("xlsx", "xls")) {
    sheets <- readxl::excel_sheets(path)
    requested_sheet <- Sys.getenv("FORTASEG_2020_ELIGIBILITY_SHEET", unset = "")
    sheet <- if (nzchar(requested_sheet) && requested_sheet %in% sheets) requested_sheet else sheets[[1]]
    return(data.table::as.data.table(readxl::read_excel(path, sheet = sheet)))
  }
  stop("Unsupported FORTASEG 2020 eligibility source extension: ", ext, call. = FALSE)
}

rename_first_alias <- function(dt, standard_name, aliases) {
  if (standard_name %in% names(dt)) return(invisible(dt))
  hit <- aliases[aliases %in% names(dt)][1]
  if (!is.na(hit)) data.table::setnames(dt, hit, standard_name)
  invisible(dt)
}

normalize_binary <- function(x) {
  if (is.numeric(x) || is.integer(x)) {
    return(data.table::fifelse(is.na(x), NA_integer_, as.integer(as.numeric(x) != 0)))
  }
  key <- name_key(x)
  out <- rep(NA_integer_, length(key))
  out[key %in% c("1", "si", "s", "yes", "y", "true", "verdadero", "beneficiario", "seleccionado", "aplica")] <- 1L
  out[key %in% c("0", "no", "n", "false", "falso", "no beneficiario", "no seleccionado", "no aplica")] <- 0L
  suppressWarnings({
    num <- as.numeric(key)
    out[is.na(out) & !is.na(num)] <- as.integer(num[is.na(out) & !is.na(num)] != 0)
  })
  out
}

normalize_numeric_field <- function(dt, field) {
  if (field %in% names(dt)) data.table::set(dt, j = field, value = parse_number(dt[[field]]))
  invisible(dt)
}

eligibility_audit <- function(dt, expected_fields, source_path) {
  present <- expected_fields[, .(
    field,
    priority,
    present = field %in% names(dt)
  )]
  present[, missing := !present]
  required_missing <- present[
    priority %in% c("required", "required_for_fiscal_incidence") & missing == TRUE,
    field
  ]
  required_if_existed_missing <- present[priority == "required_if_existed" & missing == TRUE, field]
  strongly_preferred_missing <- present[priority == "strongly_preferred" & missing == TRUE, field]

  has_selected <- "selected_2020" %in% names(dt)
  has_evaluated <- "evaluated_2020" %in% names(dt)
  selected <- if (has_selected) normalize_binary(dt$selected_2020) else rep(NA_integer_, nrow(dt))
  evaluated <- if (has_evaluated) normalize_binary(dt$evaluated_2020) else rep(NA_integer_, nrow(dt))
  if (!has_evaluated && nrow(dt)) evaluated <- rep(1L, nrow(dt))
  has_index <- "eligibility_index_2020" %in% names(dt) && any(is.finite(parse_number(dt$eligibility_index_2020)))
  has_rank <- "eligibility_rank_2020" %in% names(dt) && any(is.finite(parse_number(dt$eligibility_rank_2020)))
  has_cutoff <- "eligibility_cutoff_2020" %in% names(dt) && any(is.finite(parse_number(dt$eligibility_cutoff_2020)))
  has_above_cutoff <- "above_cutoff_2020" %in% names(dt) && any(!is.na(normalize_binary(dt$above_cutoff_2020)))
  selected_n <- sum(selected == 1L, na.rm = TRUE)
  nonselected_n <- sum(selected == 0L, na.rm = TRUE)
  evaluated_n <- sum(evaluated == 1L, na.rm = TRUE)
  cvegeo_nonmissing <- if ("cvegeo" %in% names(dt)) sum(!is.na(dt$cvegeo) & nzchar(as.character(dt$cvegeo))) else 0L
  cvegeo_unique <- if ("cvegeo" %in% names(dt)) data.table::uniqueN(dt$cvegeo[!is.na(dt$cvegeo)]) else 0L

  rd_ready <- length(required_missing) == 0 &&
    selected_n > 0 &&
    nonselected_n > 0 &&
    (has_index || has_rank) &&
    (has_cutoff || has_above_cutoff)

  local_design_status <- data.table::fcase(
    rd_ready, "rd_candidate_ready_for_manual_validation",
    selected_n > 0 & nonselected_n > 0 & (has_index || has_rank), "ranking_available_cutoff_missing",
    selected_n > 0 & nonselected_n > 0, "universe_available_running_variable_missing",
    selected_n > 0 & nonselected_n == 0, "beneficiaries_only_not_rd_ready",
    default = "not_rd_ready"
  )

  summary <- data.table::data.table(
    source_path = source_path,
    rows = nrow(dt),
    cols = ncol(dt),
    cvegeo_nonmissing = cvegeo_nonmissing,
    cvegeo_unique = cvegeo_unique,
    evaluated_2020_count = evaluated_n,
    selected_2020_count = selected_n,
    nonselected_2020_count = nonselected_n,
    selected_count_matches_public_286 = selected_n == 286L,
    has_eligibility_index = has_index,
    has_eligibility_rank = has_rank,
    has_cutoff = has_cutoff,
    has_above_cutoff = has_above_cutoff,
    required_missing = paste(required_missing, collapse = "; "),
    required_if_existed_missing = paste(required_if_existed_missing, collapse = "; "),
    strongly_preferred_missing = paste(strongly_preferred_missing, collapse = "; "),
    local_design_status = local_design_status,
    rd_candidate_ready_for_manual_validation = rd_ready
  )
  list(field_presence = present, summary = summary)
}

if (!length(existing_paths)) {
  missing_field_presence <- data.table::copy(expected_fields)
  missing_field_presence[, `:=`(present = FALSE, missing = TRUE)]
  missing_readiness <- data.table::data.table(
    source_path = NA_character_,
    rows = 0L,
    cols = 0L,
    cvegeo_nonmissing = 0L,
    cvegeo_unique = 0L,
    evaluated_2020_count = 0L,
    selected_2020_count = 0L,
    nonselected_2020_count = 0L,
    selected_count_matches_public_286 = FALSE,
    has_eligibility_index = FALSE,
    has_eligibility_rank = FALSE,
    has_cutoff = FALSE,
    has_above_cutoff = FALSE,
    required_missing = paste(
      expected_fields[priority %in% c("required", "required_for_fiscal_incidence"), field],
      collapse = "; "
    ),
    required_if_existed_missing = paste(expected_fields[priority == "required_if_existed", field], collapse = "; "),
    strongly_preferred_missing = paste(expected_fields[priority == "strongly_preferred", field], collapse = "; "),
    local_design_status = "missing_source",
    rd_candidate_ready_for_manual_validation = FALSE
  )
  write_tabular(missing_field_presence, "fortaseg/fortaseg_2020_eligibility_field_presence", csv = TRUE, parquet = TRUE)
  write_tabular(missing_readiness, "fortaseg/fortaseg_2020_eligibility_rd_readiness", csv = TRUE, parquet = TRUE)
  write_status(
    "missing_required_source",
    note = paste(
      "No local source file contains the full FORTASEG 2020 evaluated universe, score/rank, cutoff, and exceptions.",
      "Use the official request draft before attempting RD or fuzzy-RD designs."
    )
  )
  write_build_manifest()
  message("FORTASEG 2020 eligibility universe source is still missing. Wrote status and required-field outputs.")
  quit(save = "no")
}

source_path <- existing_paths[[1]]
eligibility <- read_eligibility_source(source_path)
original_names <- names(eligibility)
data.table::setnames(eligibility, clean_names(names(eligibility)))

rename_first_alias(eligibility, "cvegeo", c("cvegeo", "clave_inegi", "clave_municipio", "clave_mun", "clave", "id_municipio"))
rename_first_alias(eligibility, "cve_ent", c("cve_ent", "clave_entidad", "id_entidad", "entidad_id"))
rename_first_alias(eligibility, "cve_mun", c("cve_mun", "clave_municipal", "id_mun", "municipio_id"))
rename_first_alias(eligibility, "state_name", c("entidad_federativa", "entidad", "estado", "nombre_entidad"))
rename_first_alias(eligibility, "municipality_name", c("municipio_demarcacion_territorial", "municipio", "demarcacion", "demarcacion_territorial", "nombre_municipio"))
rename_first_alias(eligibility, "selected_2020", c("beneficiario_2020", "beneficiario", "seleccionado", "recibe_fortaseg_2020", "recibio_fortaseg_2020"))
rename_first_alias(eligibility, "evaluated_2020", c("evaluado_2020", "evaluado", "universo_evaluado", "universo", "considerado", "incluido_universo"))
rename_first_alias(eligibility, "eligibility_index_2020", c("indice_elegibilidad_2020", "indice_elegibilidad", "puntaje_elegibilidad", "puntaje", "score"))
rename_first_alias(eligibility, "eligibility_rank_2020", c("ranking_2020", "ranking", "rank", "orden_prelacion", "prelacion", "posicion"))
rename_first_alias(eligibility, "eligibility_cutoff_2020", c("corte_2020", "punto_corte", "umbral", "cutoff", "threshold"))
rename_first_alias(eligibility, "above_cutoff_2020", c("arriba_corte_2020", "arriba_corte", "sobre_umbral", "above_cutoff", "cumple_corte"))
rename_first_alias(eligibility, "selection_reason_2020", c("motivo_seleccion_2020", "motivo_seleccion", "criterio_seleccion", "razon_seleccion", "tipo_seleccion", "grupo_seleccion"))
rename_first_alias(eligibility, "mpidc_flag", c("mpidc", "criterio_mpidc", "flag_mpidc"))
rename_first_alias(eligibility, "mp_flag", c("mp", "criterio_mp", "flag_mp"))
rename_first_alias(eligibility, "mptid_flag", c("mptid", "criterio_mptid", "flag_mptid"))
rename_first_alias(eligibility, "mpfid_flag", c("mpfid", "criterio_mpfid", "flag_mpfid"))
rename_first_alias(eligibility, "mpcpg_flag", c("mpcpg", "criterio_mpcpg", "flag_mpcpg"))
rename_first_alias(eligibility, "mcap_flag", c("mcap", "criterio_mcap", "flag_mcap", "capital"))
rename_first_alias(eligibility, "population_component_2020", c("componente_poblacion_2020", "poblacion_componente", "poblacion", "population"))
rename_first_alias(eligibility, "crime_incidence_component_2020", c("componente_incidencia_delictiva_2020", "incidencia_delictiva_componente", "incidencia_delictiva", "crime_incidence"))
rename_first_alias(eligibility, "police_force_component_2020", c("componente_estado_fuerza_2020", "estado_fuerza_componente", "estado_fuerza", "fuerza_policial", "police_force"))
rename_first_alias(eligibility, "institutional_capacity_component_2020", c("componente_capacidad_institucional_2020", "capacidad_institucional_componente", "capacidad_institucional", "institutional_capacity"))
rename_first_alias(eligibility, "cup_component_2020", c("componente_cup_2020", "cup_componente", "certificado_unico_policial", "cup"))
rename_first_alias(eligibility, "control_confidence_component_2020", c("componente_control_confianza_2020", "control_confianza_componente", "control_confianza"))
rename_first_alias(eligibility, "allocation_initial_2020", c("monto_asignado_2020", "monto_asignado", "asignacion_inicial", "monto_autorizado", "monto_aprobado"))
rename_first_alias(eligibility, "allocation_convened_2020", c("monto_convenido_2020", "monto_convenido"))
rename_first_alias(eligibility, "allocation_modified_2020", c("monto_modificado_2020", "monto_modificado"))
rename_first_alias(eligibility, "amount_paid_2020", c("monto_ministrado_2020", "monto_ministrado", "monto_pagado_2020", "monto_pagado"))
rename_first_alias(eligibility, "amount_executed_2020", c("monto_ejercido_2020", "monto_ejercido"))
rename_first_alias(eligibility, "coparticipation_required_2020", c("coparticipacion_requerida_2020", "coparticipacion_requerida", "aportacion_municipal_requerida"))
rename_first_alias(eligibility, "coparticipation_paid_2020", c("coparticipacion_pagada_2020", "coparticipacion_pagada", "aportacion_municipal_pagada"))
rename_first_alias(eligibility, "source_file", c("archivo_fuente", "fuente", "source", "origen"))
rename_first_alias(eligibility, "source_cut_date", c("fecha_corte", "fecha_extracto", "fecha_actualizacion", "cut_date"))

if (!"cvegeo" %in% names(eligibility) && all(c("cve_ent", "cve_mun") %in% names(eligibility))) {
  eligibility[, cvegeo := std_cvegeo(cve_ent, cve_mun)]
}
if ("cvegeo" %in% names(eligibility)) {
  eligibility[, cvegeo := std_cvegeo_from_any(cvegeo)]
}
for (field in c("evaluated_2020", "selected_2020", "above_cutoff_2020",
                "mpidc_flag", "mp_flag", "mptid_flag", "mpfid_flag", "mpcpg_flag", "mcap_flag")) {
  if (field %in% names(eligibility)) data.table::set(eligibility, j = field, value = normalize_binary(eligibility[[field]]))
}
for (field in c("eligibility_index_2020", "eligibility_rank_2020", "eligibility_cutoff_2020",
                "population_component_2020", "crime_incidence_component_2020",
                "police_force_component_2020", "institutional_capacity_component_2020",
                "cup_component_2020", "control_confidence_component_2020",
                "allocation_initial_2020", "allocation_convened_2020", "allocation_modified_2020",
                "amount_paid_2020", "amount_executed_2020",
                "coparticipation_required_2020", "coparticipation_paid_2020")) {
  normalize_numeric_field(eligibility, field)
}

eligibility[, source_path := source_path]
if (!"source_file" %in% names(eligibility)) eligibility[, source_file := basename(source_path)]

audit <- eligibility_audit(eligibility, expected_fields, source_path)

name_map <- data.table::data.table(
  original_name = original_names,
  cleaned_name = clean_names(original_names)
)

write_tabular(name_map, "fortaseg/fortaseg_2020_eligibility_source_name_map", csv = TRUE, parquet = TRUE)
write_tabular(eligibility, "fortaseg/fortaseg_2020_eligibility_universe", csv = TRUE, parquet = TRUE)
write_tabular(audit$field_presence, "fortaseg/fortaseg_2020_eligibility_field_presence", csv = TRUE, parquet = TRUE)
write_tabular(audit$summary, "fortaseg/fortaseg_2020_eligibility_rd_readiness", csv = TRUE, parquet = TRUE)
write_status(
  "source_ingested_needs_manual_audit",
  source_path = source_path,
  rows = nrow(eligibility),
  cols = ncol(eligibility),
  note = paste(
    "Source ingested with light name standardization.",
    "See fortaseg_2020_eligibility_rd_readiness before using for RD or local DiD."
  )
)

write_build_manifest()
message("FORTASEG 2020 eligibility source ingested: ", source_path)
