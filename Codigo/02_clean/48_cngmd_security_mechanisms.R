source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
load_required_packages(required_packages)
setup_processed_dirs()

# Reproducible CNGMD mechanism panel for the FORTASEG eligibility/RD design.
#
# Important: the generic CNGMD extractor treats the literal token "NA" as an R
# missing value.  In the CNGMD dictionaries, however, NA means "No aplica" and
# is distinct from NSS (no elements to answer), ND (unavailable), and NP
# (confidential).  This constructor therefore reads the official ZIP members
# directly as character data and preserves the published response status.

years_keep <- 2019:2022

stop_missing <- function(path, label = basename(path)) {
  if (!file.exists(path)) {
    stop("Missing ", label, ": ", path, call. = FALSE)
  }
  invisible(path)
}

read_cngmd_raw_member <- function(zip_path, member) {
  stop_missing(zip_path, "CNGMD ZIP")
  zinfo <- utils::unzip(zip_path, list = TRUE)
  if (!member %in% zinfo$Name) {
    stop("Missing ZIP member ", member, " in ", zip_path, call. = FALSE)
  }
  td <- tempfile("cngmd_mechanism_")
  dir.create(td)
  on.exit(unlink(td, recursive = TRUE), add = TRUE)
  utils::unzip(zip_path, files = member, exdir = td)
  out <- data.table::fread(
    file.path(td, member),
    colClasses = "character",
    na.strings = character(),
    encoding = "UTF-8",
    showProgress = FALSE
  )
  data.table::setnames(out, clean_names(names(out)))
  out
}

normalize_token <- function(x) {
  x <- trimws(as.character(x))
  toupper(x)
}

numeric_token <- function(x) {
  tok <- normalize_token(x)
  z <- gsub(",", "", tok, fixed = TRUE)
  ok <- grepl(
    "^[-+]?(?:[0-9]+\\.?[0-9]*|\\.[0-9]+)(?:[Ee][-+]?[0-9]+)?$",
    z,
    perl = TRUE
  )
  out <- rep(NA_real_, length(z))
  out[ok] <- suppressWarnings(as.numeric(z[ok]))
  out
}

token_status <- function(x) {
  tok <- normalize_token(x)
  val <- numeric_token(tok)
  out <- rep("invalid_token", length(tok))
  out[!is.na(val)] <- "observed"
  out[tok %in% c("NA", "N/A")] <- "not_applicable"
  out[tok == "NSS"] <- "no_elements_to_answer"
  out[tok == "ND"] <- "information_unavailable"
  out[tok == "NP"] <- "confidential"
  out[tok %in% c("", "NULL")] <- "null"
  out
}

decode_numeric <- function(x, not_applicable_zero = FALSE, null_zero = FALSE) {
  value <- numeric_token(x)
  status <- token_status(x)
  if (isTRUE(not_applicable_zero)) {
    idx <- status == "not_applicable"
    value[idx] <- 0
    status[idx] <- "structural_zero_not_applicable"
  }
  if (isTRUE(null_zero)) {
    idx <- status == "null"
    value[idx] <- 0
    status[idx] <- "structural_zero_null"
  }
  data.table::data.table(value = value, status = status)
}

decode_binary <- function(filter_code, no_apply_zero = TRUE) {
  code <- suppressWarnings(as.integer(normalize_token(filter_code)))
  value <- rep(NA_real_, length(code))
  status <- rep("invalid_filter", length(code))
  value[code == 1L] <- 1
  status[code == 1L] <- "observed_yes"
  value[code == 2L] <- 0
  status[code == 2L] <- "observed_no"
  if (isTRUE(no_apply_zero)) {
    value[code == 0L] <- 0
    status[code == 0L] <- "structural_zero_not_applicable"
  } else {
    status[code == 0L] <- "not_applicable"
  }
  status[code == 9L] <- "not_identified"
  status[code == 96L] <- "confidential"
  status[code == 97L] <- "no_elements_to_answer"
  status[code == 98L] <- "information_unavailable"
  missing_code <- is.na(code)
  raw_status <- token_status(filter_code)
  status[missing_code] <- paste0("filter_", raw_status[missing_code])
  data.table::data.table(value = value, status = status)
}

decode_conditioned_count <- function(filter_code, count_token, no_apply_zero = TRUE) {
  code <- suppressWarnings(as.integer(normalize_token(filter_code)))
  count <- decode_numeric(count_token, not_applicable_zero = FALSE)
  value <- rep(NA_real_, length(code))
  status <- rep("invalid_filter", length(code))

  yes <- code == 1L
  value[yes] <- count$value[yes]
  status[yes] <- count$status[yes]
  # A literal NA after an affirmative filter is not a structural zero.
  status[yes & count$status == "not_applicable"] <- "conditioned_not_applicable"

  no <- code == 2L
  value[no] <- 0
  status[no] <- "structural_zero_no"

  no_apply <- code == 0L
  if (isTRUE(no_apply_zero)) {
    value[no_apply] <- 0
    status[no_apply] <- "structural_zero_not_applicable"
  } else {
    status[no_apply] <- "not_applicable"
  }

  status[code == 9L] <- "not_identified"
  status[code == 96L] <- "confidential"
  status[code == 97L] <- "no_elements_to_answer"
  status[code == 98L] <- "information_unavailable"

  missing_code <- is.na(code)
  raw_status <- token_status(filter_code)
  status[missing_code] <- paste0("filter_", raw_status[missing_code])
  data.table::data.table(value = value, status = status)
}

valid_component_status <- c(
  "observed",
  "structural_zero_no",
  "structural_zero_not_applicable",
  "structural_zero_null"
)

aggregate_decoded <- function(dt, id_cols, value_col = "value", status_col = "status") {
  data.table::setDT(dt)
  dt[, {
    bad <- !(get(status_col) %in% valid_component_status)
    if (any(bad)) {
      list(
        value = NA_real_,
        status = paste0(
          "aggregate_incomplete:",
          paste(sort(unique(get(status_col)[bad])), collapse = "+")
        ),
        unknown_components = sum(bad)
      )
    } else {
      structural <- any(grepl("^structural_zero", get(status_col)))
      list(
        value = sum(get(value_col)),
        status = if (structural) "observed_with_structural_zero" else "observed",
        unknown_components = 0L
      )
    }
  }, by = id_cols]
}

aggregate_token_column <- function(dt, id_col, token_col, not_applicable_zero = TRUE) {
  x <- data.table::copy(dt)
  x[, cvegeo := std_cvegeo_from_any(get(id_col))]
  # Official category tables commonly leave the residual/not-specified row
  # blank when it contributes zero. This is safe only inside a complete sum;
  # direct measures continue to treat blank/NULL as missing.
  decoded <- decode_numeric(
    x[[token_col]],
    not_applicable_zero = not_applicable_zero,
    null_zero = TRUE
  )
  x[, `:=`(value = decoded$value, status = decoded$status)]
  aggregate_decoded(x, "cvegeo")
}

row_sum_tokens <- function(dt, fields, not_applicable_zero = TRUE) {
  values <- matrix(NA_real_, nrow = nrow(dt), ncol = length(fields))
  statuses <- matrix(NA_character_, nrow = nrow(dt), ncol = length(fields))
  for (j in seq_along(fields)) {
    decoded <- decode_numeric(dt[[fields[j]]], not_applicable_zero = not_applicable_zero)
    values[, j] <- decoded$value
    statuses[, j] <- decoded$status
  }
  valid_matrix <- matrix(
    statuses %in% valid_component_status,
    nrow = nrow(statuses), ncol = ncol(statuses)
  )
  structural_matrix <- matrix(
    grepl("^structural_zero", statuses),
    nrow = nrow(statuses), ncol = ncol(statuses)
  )
  bad <- apply(!valid_matrix, 1, any)
  structural <- apply(structural_matrix, 1, any)
  value <- rowSums(values)
  value[bad] <- NA_real_
  status <- ifelse(structural, "observed_with_structural_zero", "observed")
  if (any(bad)) {
    status[bad] <- vapply(which(bad), function(i) {
      paste0(
        "aggregate_incomplete:",
        paste(sort(unique(statuses[i, !valid_matrix[i, ]])), collapse = "+")
      )
    }, character(1))
  }
  data.table::data.table(
    value = value,
    status = status,
    unknown_components = rowSums(!valid_matrix)
  )
}

make_measure <- function(cvegeo, year, variable, value, status, source_table,
                         unknown_components = 0L) {
  data.table::data.table(
    cvegeo = std_cvegeo_from_any(cvegeo),
    year = as.integer(year),
    variable = variable,
    value = as.numeric(value),
    status = as.character(status),
    unknown_components = as.integer(unknown_components),
    source_table = source_table
  )
}

assert_unique <- function(dt, keys, label) {
  dup <- dt[, .N, by = keys][N > 1L]
  if (nrow(dup)) {
    stop(label, " has duplicate keys: ", paste(keys, collapse = ", "), call. = FALSE)
  }
  invisible(TRUE)
}

cngmd_raw <- file.path(raw_dir, "cngmd")
zip21_rec <- file.path(cngmd_raw, "cngmd_2021_by_module", "m3", "rec_presup_cngmd2021_csv.zip")
zip23_rec <- file.path(cngmd_raw, "cngmd_2023_by_module", "m3", "rec_presup_cngmd2023_csv.zip")
zip21_personnel <- file.path(cngmd_raw, "cngmd_2021_by_module", "m3", "pers_func_segpub_cngmd2021_csv.zip")
zip23_personnel <- file.path(cngmd_raw, "cngmd_2023_by_module", "m3", "pers_func_segpub_cngmd2023_csv.zip")
zip21_strength <- file.path(cngmd_raw, "cngmd_2021_by_module", "m3", "fort_polic_cngmd2021_csv.zip")
zip23_strength <- file.path(cngmd_raw, "cngmd_2023_by_module", "m3", "fortalec_polic_cngmd2023_csv.zip")
zip21_academy <- file.path(cngmd_raw, "cngmd_2021_by_module", "m3", "acade_insti_forma_poli_cngmd2021_csv.zip")
zip23_academy <- file.path(cngmd_raw, "cngmd_2023_by_module", "m3", "acade_insti_forma_poli_cngmd2023_csv.zip")
zip21_infra <- file.path(cngmd_raw, "cngmd_2021_by_module", "m3", "infra_segu_publ_cngmd2021_csv.zip")
zip23_infra <- file.path(cngmd_raw, "cngmd_2023_by_module", "m3", "infraestruc_segpub_cngmd2023_csv.zip")
zip21_puts <- file.path(cngmd_raw, "cngmd_2021_by_module", "m3", "puest_disposi_cngmd2021_csv.zip")
zip23_puts <- file.path(cngmd_raw, "cngmd_2023_by_module", "m3", "puesta_disposi_cngmd2023_csv.zip")
zip21_ops <- file.path(cngmd_raw, "cngmd_2021_by_module", "m3", "operati_pol_patr_inse_remi_cust_cngmd2021_csv.zip")
zip23_ops <- file.path(cngmd_raw, "cngmd_2023_by_module", "m3", "operat_polic_patru_remi_cngmd2023_csv.zip")

parts <- list()
add_part <- function(x) {
  parts[[length(parts) + 1L]] <<- x
  invisible(x)
}

# -----------------------------------------------------------------------------
# 1. Security budget, 2019--2022
# -----------------------------------------------------------------------------

budget_19_20 <- read_cngmd_raw_member(
  zip21_rec, "conjunto_de_datos/m3s1p73_cngmd2021.csv"
)
budget_19_20[, year := data.table::fcase(
  aniorefe_a == "1", 2019L,
  aniorefe_a == "2", 2020L,
  default = NA_integer_
)]
assert_unique(budget_19_20[!is.na(year)], c("ubicageo_c", "year"), "CNGMD budget 2019/2020")
decoded <- decode_numeric(budget_19_20$presup3, not_applicable_zero = FALSE)
add_part(make_measure(
  budget_19_20$ubicageo_c, budget_19_20$year,
  "cngmd_security_budget_exercised_nominal",
  decoded$value, decoded$status, "CNGMD 2021 m3s1p73"
))

budget_21_22 <- read_cngmd_raw_member(
  zip23_rec, "conjunto_de_datos/m3s1p99_cngmd2023.csv"
)
budget_21_22[, year := data.table::fcase(
  aniorefe_b == "1", 2021L,
  aniorefe_b == "2", 2022L,
  default = NA_integer_
)]
assert_unique(budget_21_22[!is.na(year)], c("ubicageo_f", "year"), "CNGMD budget 2021/2022")
decoded <- decode_numeric(budget_21_22$presup3, not_applicable_zero = FALSE)
add_part(make_measure(
  budget_21_22$ubicageo_f, budget_21_22$year,
  "cngmd_security_budget_exercised_nominal",
  decoded$value, decoded$status, "CNGMD 2023 m3s1p99"
))

chapter_specs <- list(
  list(year = 2019L, zip = zip21_rec, member = "conjunto_de_datos/m3s1p74a_cngmd2021.csv", id = "ubicageo_c", source = "CNGMD 2021 m3s1p74a"),
  list(year = 2020L, zip = zip21_rec, member = "conjunto_de_datos/m3s1p74b_cngmd2021.csv", id = "ubicageo_c", source = "CNGMD 2021 m3s1p74b"),
  list(year = 2021L, zip = zip23_rec, member = "conjunto_de_datos/m3s1p100a_cngmd2023.csv", id = "ubicageo_f", source = "CNGMD 2023 m3s1p100a"),
  list(year = 2022L, zip = zip23_rec, member = "conjunto_de_datos/m3s1p100b_cngmd2023.csv", id = "ubicageo_f", source = "CNGMD 2023 m3s1p100b")
)

for (spec in chapter_specs) {
  x <- read_cngmd_raw_member(spec$zip, spec$member)
  assert_unique(x, spec$id, paste0("CNGMD budget chapters ", spec$year))
  cvegeo <- x[[spec$id]]

  payroll <- decode_numeric(x$capobg1, not_applicable_zero = TRUE)
  add_part(make_measure(
    cvegeo, spec$year, "cngmd_security_payroll_spending_nominal",
    payroll$value, payroll$status, spec$source
  ))

  operations <- row_sum_tokens(x, c("capobg2", "capobg3"), not_applicable_zero = TRUE)
  add_part(make_measure(
    cvegeo, spec$year, "cngmd_security_operations_spending_nominal",
    operations$value, operations$status, spec$source, operations$unknown_components
  ))

  capital <- row_sum_tokens(x, c("capobg5", "capobg6"), not_applicable_zero = TRUE)
  add_part(make_measure(
    cvegeo, spec$year, "cngmd_security_capital_spending_nominal",
    capital$value, capital$status, spec$source, capital$unknown_components
  ))

  chapter_sum <- row_sum_tokens(
    x, paste0("capobg", 1:9), not_applicable_zero = TRUE
  )
  add_part(make_measure(
    cvegeo, spec$year, "cngmd_security_chapter_sum_nominal",
    chapter_sum$value, chapter_sum$status, spec$source, chapter_sum$unknown_components
  ))
}

# -----------------------------------------------------------------------------
# 2. Personnel, professionalization, certification, and training
# -----------------------------------------------------------------------------

personnel_2020 <- read_cngmd_raw_member(
  zip21_personnel, "conjunto_de_datos/m3s1p3_cngmd2021.csv"
)
p20 <- aggregate_token_column(
  personnel_2020, "ubicageo_c", "opasextt", not_applicable_zero = TRUE
)
add_part(make_measure(
  p20$cvegeo, 2020L, "cngmd_security_personnel_total",
  p20$value, p20$status, "CNGMD 2021 m3s1p3", p20$unknown_components
))

personnel_2022 <- read_cngmd_raw_member(
  zip23_personnel, "conjunto_de_datos/m3s1p4_cngmd2023.csv"
)
p22 <- aggregate_token_column(
  personnel_2022, "ubicageo_f", "graojtt", not_applicable_zero = TRUE
)
add_part(make_measure(
  p22$cvegeo, 2022L, "cngmd_security_personnel_total",
  p22$value, p22$status, "CNGMD 2023 m3s1p4", p22$unknown_components
))

control_specs <- list(
  list(
    year = 2020L, zip = zip21_strength,
    member = "conjunto_de_datos/m3s1p13a_cngmd2021.csv",
    id = "ubicageo_c", total = "evacsxtt", approved = "evacsxs1",
    source = "CNGMD 2021 m3s1p13a"
  ),
  list(
    year = 2022L, zip = zip23_strength,
    member = "conjunto_de_datos/m3s1p17a_cngmd2023.csv",
    id = "ubicageo_f", total = "esevsett", approved = "esevses1",
    source = "CNGMD 2023 m3s1p17a"
  )
)
for (spec in control_specs) {
  x <- read_cngmd_raw_member(spec$zip, spec$member)
  total <- aggregate_token_column(x, spec$id, spec$total, not_applicable_zero = TRUE)
  approved <- aggregate_token_column(x, spec$id, spec$approved, not_applicable_zero = TRUE)
  add_part(make_measure(
    total$cvegeo, spec$year, "cngmd_control_confidence_total",
    total$value, total$status, spec$source, total$unknown_components
  ))
  add_part(make_measure(
    approved$cvegeo, spec$year, "cngmd_control_confidence_approved",
    approved$value, approved$status, spec$source, approved$unknown_components
  ))
}

cup_2020 <- read_cngmd_raw_member(
  zip21_strength, "conjunto_de_datos/m3s1p15_cngmd2021.csv"
)
cup20 <- aggregate_token_column(
  cup_2020, "ubicageo_c", "sexostt", not_applicable_zero = TRUE
)
add_part(make_measure(
  cup20$cvegeo, 2020L, "cngmd_cup_current",
  cup20$value, cup20$status, "CNGMD 2021 m3s1p15", cup20$unknown_components
))

cup_2022 <- read_cngmd_raw_member(
  zip23_strength, "conjunto_de_datos/m3s1p20_cngmd2023.csv"
)
decoded <- decode_numeric(cup_2022$sexostt, not_applicable_zero = TRUE)
add_part(make_measure(
  cup_2022$ubicageo_f, 2022L, "cngmd_cup_current",
  decoded$value, decoded$status, "CNGMD 2023 m3s1p20"
))

training_filter_2020 <- read_cngmd_raw_member(
  zip21_strength, "conjunto_de_datos/m3s1p16_cngmd2021.csv"
)
training_detail_2020 <- read_cngmd_raw_member(
  zip21_strength, "conjunto_de_datos/m3s1p17_cngmd2021.csv"
)
assert_unique(training_filter_2020, "ubicageo_c", "CNGMD 2020 training filter")
assert_unique(training_detail_2020, "ubicageo_c", "CNGMD 2020 training detail")
training_2020 <- merge(
  training_filter_2020[, .(ubicageo_c, training_filter = rensnn1)],
  training_detail_2020[, .(ubicageo_c, accfor1, accfor2, opasextt)],
  by = "ubicageo_c", all = TRUE
)
for (spec in list(
  list(field = "accfor1", variable = "cngmd_training_actions"),
  list(field = "accfor2", variable = "cngmd_training_actions_completed"),
  list(field = "opasextt", variable = "cngmd_training_personnel_trained")
)) {
  decoded <- decode_conditioned_count(
    training_2020$training_filter, training_2020[[spec$field]], no_apply_zero = TRUE
  )
  add_part(make_measure(
    training_2020$ubicageo_c, 2020L, spec$variable,
    decoded$value, decoded$status, "CNGMD 2021 m3s1p16+p17"
  ))
}

training_2022 <- read_cngmd_raw_member(
  zip23_strength, "conjunto_de_datos/m3s1p22_cngmd2023.csv"
)
assert_unique(training_2022, "ubicageo_f", "CNGMD 2022 training")
for (spec in list(
  list(field = "acfoic1", variable = "cngmd_training_actions"),
  list(field = "acfoic6", variable = "cngmd_training_actions_completed"),
  list(field = "sexostt", variable = "cngmd_training_personnel_trained")
)) {
  decoded <- decode_conditioned_count(
    training_2022$rnsnni1, training_2022[[spec$field]], no_apply_zero = TRUE
  )
  add_part(make_measure(
    training_2022$ubicageo_f, 2022L, spec$variable,
    decoded$value, decoded$status, "CNGMD 2023 m3s1p22"
  ))
}

academy_specs <- list(
  list(
    year = 2020L, zip = zip21_academy,
    member = "conjunto_de_datos/m3s1p111_cngmd2021.csv",
    id = "ubicageo_c", filter = "rensnn1", source = "CNGMD 2021 m3s1p111"
  ),
  list(
    year = 2022L, zip = zip23_academy,
    member = "conjunto_de_datos/m3s1p138_cngmd2023.csv",
    id = "ubicageo_f", filter = "rnsnni1", source = "CNGMD 2023 m3s1p138"
  )
)
for (spec in academy_specs) {
  x <- read_cngmd_raw_member(spec$zip, spec$member)
  decoded <- decode_binary(x[[spec$filter]], no_apply_zero = TRUE)
  add_part(make_measure(
    x[[spec$id]], spec$year, "cngmd_academy_exists",
    decoded$value, decoded$status, spec$source
  ))
}

# -----------------------------------------------------------------------------
# 3. Equipment and operational activity
# -----------------------------------------------------------------------------

equipment_specs <- list(
  list(
    year = 2020L, zip = zip21_infra,
    member = "conjunto_de_datos/m3s1p92_cngmd2021.csv",
    id = "ubicageo_c", field = "vehfuntt", variable = "cngmd_vehicles_total",
    source = "CNGMD 2021 m3s1p92"
  ),
  list(
    year = 2022L, zip = zip23_infra,
    member = "conjunto_de_datos/m3s1p119_cngmd2023.csv",
    id = "ubicageo_f", field = "vehicttt", variable = "cngmd_vehicles_total",
    source = "CNGMD 2023 m3s1p119"
  ),
  list(
    year = 2020L, zip = zip21_infra,
    member = "conjunto_de_datos/m3s1p94_cngmd2021.csv",
    id = "ubicageo_c", field = "eqinfo1", variable = "cngmd_computers_total",
    source = "CNGMD 2021 m3s1p94"
  ),
  list(
    year = 2022L, zip = zip23_infra,
    member = "conjunto_de_datos/m3s1p121_cngmd2023.csv",
    id = "ubicageo_f", field = "eqinfo1", variable = "cngmd_computers_total",
    source = "CNGMD 2023 m3s1p121"
  )
)
for (spec in equipment_specs) {
  x <- read_cngmd_raw_member(spec$zip, spec$member)
  # A published NA is retained as a transparent structural zero for an
  # equipment stock. Analysts can exclude it using the adjacent status column.
  decoded <- decode_numeric(x[[spec$field]], not_applicable_zero = TRUE)
  add_part(make_measure(
    x[[spec$id]], spec$year, spec$variable,
    decoded$value, decoded$status, spec$source
  ))
}

camera_specs <- list(
  list(
    year = 2020L, zip = zip21_infra,
    member = "conjunto_de_datos/m3s1p89_cngmd2021.csv",
    id = "ubicageo_c", filter = "rensnn1", source = "CNGMD 2021 m3s1p89"
  ),
  list(
    year = 2022L, zip = zip23_infra,
    member = "conjunto_de_datos/m3s1p116_cngmd2023.csv",
    id = "ubicageo_f", filter = "rnsnni1", source = "CNGMD 2023 m3s1p116"
  )
)
for (spec in camera_specs) {
  x <- read_cngmd_raw_member(spec$zip, spec$member)
  x[, cvegeo := std_cvegeo_from_any(get(spec$id))]
  decoded <- decode_conditioned_count(
    x[[spec$filter]], x$totalca1, no_apply_zero = TRUE
  )
  x[, `:=`(value = decoded$value, status = decoded$status)]
  agg <- aggregate_decoded(x, "cvegeo")
  add_part(make_measure(
    agg$cvegeo, spec$year, "cngmd_cameras_total",
    agg$value, agg$status, spec$source, agg$unknown_components
  ))
}

puts_2020 <- read_cngmd_raw_member(
  zip21_puts, "conjunto_de_datos/m3s2p1_cngmd2021.csv"
)
for (spec in list(
  list(field = "puedis2", variable = "cngmd_puts_persons_total"),
  list(field = "puedis3", variable = "cngmd_puts_civic"),
  list(field = "puedis4", variable = "cngmd_puts_mp")
)) {
  # This older table does not contain an explicit filter. Published NA remains
  # missing in the primary value rather than being assumed to be zero.
  decoded <- decode_numeric(puts_2020[[spec$field]], not_applicable_zero = FALSE)
  add_part(make_measure(
    puts_2020$ubicageo_c, 2020L, spec$variable,
    decoded$value, decoded$status, "CNGMD 2021 m3s2p1"
  ))
}

puts_21_22 <- read_cngmd_raw_member(
  zip23_puts, "conjunto_de_datos/m3s2p1_cngmd2023.csv"
)
puts_21_22[, year := data.table::fcase(
  aniorefe_b == "1", 2021L,
  aniorefe_b == "2", 2022L,
  default = NA_integer_
)]
assert_unique(puts_21_22[!is.na(year)], c("ubicageo_f", "year"), "CNGMD puts 2021/2022")
for (spec in list(
  list(field = "pudisptt", variable = "cngmd_puts_persons_total"),
  list(field = "pudisp1", variable = "cngmd_puts_civic"),
  list(field = "pudisp2", variable = "cngmd_puts_mp")
)) {
  decoded <- decode_conditioned_count(
    puts_21_22$rnsnni1, puts_21_22[[spec$field]], no_apply_zero = TRUE
  )
  add_part(make_measure(
    puts_21_22$ubicageo_f, puts_21_22$year, spec$variable,
    decoded$value, decoded$status, "CNGMD 2023 m3s2p1"
  ))
}

patrol_specs <- list(
  list(
    year = 2020L, zip = zip21_ops,
    member = "conjunto_de_datos/m3s2p30_cngmd2021.csv",
    id = "ubicageo_c", filter = "rensnn1", source = "CNGMD 2021 m3s2p30"
  ),
  list(
    year = 2022L, zip = zip23_ops,
    member = "conjunto_de_datos/m3s2p35_cngmd2023.csv",
    id = "ubicageo_f", filter = "rnsnni1", source = "CNGMD 2023 m3s2p35"
  )
)
for (spec in patrol_specs) {
  x <- read_cngmd_raw_member(spec$zip, spec$member)
  x[, cvegeo := std_cvegeo_from_any(get(spec$id))]
  decoded <- decode_conditioned_count(
    x[[spec$filter]], x$totalca1, no_apply_zero = TRUE
  )
  x[, `:=`(value = decoded$value, status = decoded$status)]
  agg <- aggregate_decoded(x, "cvegeo")
  add_part(make_measure(
    agg$cvegeo, spec$year, "cngmd_patrols_total",
    agg$value, agg$status, spec$source, agg$unknown_components
  ))
}

# -----------------------------------------------------------------------------
# 4. Assemble a unique municipality-year panel and add common denominators
# -----------------------------------------------------------------------------

mechanisms_long <- data.table::rbindlist(parts, use.names = TRUE, fill = TRUE)
mechanisms_long <- mechanisms_long[!is.na(cvegeo) & year %in% years_keep]
assert_unique(
  mechanisms_long, c("cvegeo", "year", "variable"),
  "CNGMD security mechanism long panel"
)

value_wide <- data.table::dcast(
  mechanisms_long, cvegeo + year ~ variable, value.var = "value"
)
status_long <- data.table::copy(mechanisms_long)
status_long[, status_variable := paste0(variable, "_status")]
status_wide <- data.table::dcast(
  status_long, cvegeo + year ~ status_variable, value.var = "status"
)

conapo_paths <- c(
  file.path(raw_dir, "conapo_population", "proyecciones_municipales_2015_2030_archived", "base_municipios_final_datos_01.csv"),
  file.path(raw_dir, "conapo_population", "proyecciones_municipales_2015_2030_archived", "base_municipios_final_datos_02.csv")
)
invisible(lapply(conapo_paths, stop_missing, label = "archived CONAPO municipal projection"))
population_raw <- data.table::rbindlist(lapply(conapo_paths, function(path) {
  x <- data.table::fread(path, encoding = "Latin-1", showProgress = FALSE)
  data.table::setnames(x, clean_names(names(x)))
  x[, .(
    cvegeo = std_cvegeo_from_any(clave),
    year = suppressWarnings(as.integer(ano)),
    population_piece = suppressWarnings(as.numeric(pob))
  )]
}))
population <- population_raw[
  year %in% years_keep & !is.na(cvegeo),
  .(population = sum(population_piece, na.rm = TRUE)),
  by = .(cvegeo, year)
]
assert_unique(population, c("cvegeo", "year"), "CONAPO mechanism population")
# Primary RD score: population reference year 2018 from the archived
# 2010--2030 edition used to reproduce the 2019 FORTASEG rule. The separate
# 2015--2030 edition above remains the contemporaneous denominator for rates.
rule_population_path <- file.path(
  processed_dir,
  "conapo",
  "population_municipality_year_rule_vintage_2010_2030.parquet"
)
stop_missing(rule_population_path, "archived CONAPO 2010-2030 rule population")
population_rule_2019 <- data.table::as.data.table(
  arrow::read_parquet(rule_population_path)
)[year == 2018L, .(
  cvegeo = std_cvegeo_from_any(cvegeo),
  population_rule_2019_reference_2018 = as.numeric(population)
)]
assert_unique(population_rule_2019, "cvegeo", "CONAPO 2019-rule population")

all_ids <- sort(unique(c(value_wide$cvegeo, population$cvegeo)))
spine <- data.table::CJ(cvegeo = all_ids, year = years_keep, unique = TRUE)
panel <- merge(spine, value_wide, by = c("cvegeo", "year"), all.x = TRUE, sort = FALSE)
panel <- merge(panel, status_wide, by = c("cvegeo", "year"), all.x = TRUE, sort = FALSE)
panel <- merge(panel, population, by = c("cvegeo", "year"), all.x = TRUE, sort = FALSE)
panel <- merge(panel, population_rule_2019, by = "cvegeo", all.x = TRUE, sort = FALSE)

deflator_path <- file.path(processed_dir, "deflators", "inpc_annual_deflator_2020.parquet")
if (file.exists(deflator_path)) {
  deflator <- data.table::as.data.table(arrow::read_parquet(deflator_path))
} else {
  deflator_path <- file.path(processed_dir, "deflators", "inpc_annual_deflator_2020.csv")
  stop_missing(deflator_path, "INPC annual deflator")
  deflator <- data.table::fread(deflator_path, encoding = "UTF-8", showProgress = FALSE)
}
data.table::setnames(deflator, clean_names(names(deflator)))
deflator <- deflator[, .(
  year = as.integer(year),
  deflator_to_2020 = as.numeric(deflator_to_2020)
)]
panel <- merge(panel, deflator, by = "year", all.x = TRUE, sort = FALSE)

panel[, `:=`(
  running_population_100k = population_rule_2019_reference_2018 - 100000,
  above_population_100k = data.table::fifelse(
    is.na(population_rule_2019_reference_2018),
    NA_integer_,
    as.integer(population_rule_2019_reference_2018 >= 100000)
  )
)]
for (bw in c(10000L, 20000L, 30000L, 50000L)) {
  nm <- paste0("in_rd_bandwidth_", bw / 1000, "k")
  panel[, (nm) := data.table::fifelse(
    is.na(running_population_100k),
    NA_integer_,
    as.integer(abs(running_population_100k) <= bw)
  )]
}

money_nominal <- c(
  "cngmd_security_budget_exercised_nominal",
  "cngmd_security_payroll_spending_nominal",
  "cngmd_security_operations_spending_nominal",
  "cngmd_security_capital_spending_nominal",
  "cngmd_security_chapter_sum_nominal"
)
for (v in money_nominal) {
  real <- sub("_nominal$", "_real_2020", v)
  pc <- paste0(real, "_pc")
  log_pc <- paste0("log1p_", pc)
  panel[, (real) := get(v) * deflator_to_2020]
  panel[, (pc) := data.table::fifelse(
    !is.na(population) & population > 0,
    get(real) / population,
    NA_real_
  )]
  panel[, (log_pc) := data.table::fifelse(
    !is.na(get(pc)) & get(pc) >= 0,
    log1p(get(pc)),
    NA_real_
  )]
}

count_measures <- c(
  "cngmd_security_personnel_total",
  "cngmd_control_confidence_total",
  "cngmd_control_confidence_approved",
  "cngmd_cup_current",
  "cngmd_training_personnel_trained",
  "cngmd_vehicles_total",
  "cngmd_computers_total",
  "cngmd_cameras_total",
  "cngmd_puts_persons_total",
  "cngmd_puts_civic",
  "cngmd_puts_mp",
  "cngmd_patrols_total"
)
for (v in count_measures) {
  rate <- paste0(v, "_per_100k")
  log_rate <- paste0("log1p_", rate)
  panel[, (rate) := data.table::fifelse(
    !is.na(population) & population > 0,
    get(v) / population * 100000,
    NA_real_
  )]
  panel[, (log_rate) := data.table::fifelse(
    !is.na(get(rate)) & get(rate) >= 0,
    log1p(get(rate)),
    NA_real_
  )]
}

safe_share <- function(num, den) {
  data.table::fifelse(
    !is.na(num) & !is.na(den) & den > 0 & num >= 0 & num <= den,
    num / den,
    NA_real_
  )
}
panel[, cngmd_control_confidence_approved_share := safe_share(
  cngmd_control_confidence_approved, cngmd_control_confidence_total
)]
panel[, cngmd_cup_share := safe_share(
  cngmd_cup_current, cngmd_control_confidence_total
)]
panel[, cngmd_training_personnel_share := safe_share(
  cngmd_training_personnel_trained, cngmd_security_personnel_total
)]

data.table::setorder(panel, cvegeo, year)
assert_unique(panel, c("cvegeo", "year"), "CNGMD security mechanism panel")

# -----------------------------------------------------------------------------
# 5. Coverage, RD readiness, and QA outputs
# -----------------------------------------------------------------------------

raw_measures <- sort(unique(mechanisms_long$variable))
coverage <- data.table::rbindlist(lapply(raw_measures, function(v) {
  status_col <- paste0(v, "_status")
  panel[, .(
    rows = .N,
    nonmissing = sum(!is.na(get(v))),
    missing = sum(is.na(get(v))),
    zero = sum(get(v) == 0, na.rm = TRUE),
    positive = sum(get(v) > 0, na.rm = TRUE),
    structural_zero = if (status_col %in% names(panel)) {
      sum(get(v) == 0 & grepl("structural_zero", get(status_col)), na.rm = TRUE)
    } else 0L,
    nonmissing_share = mean(!is.na(get(v)))
  ), by = year][, variable := v]
}), use.names = TRUE, fill = TRUE)
data.table::setcolorder(coverage, c(
  "variable", "year", "rows", "nonmissing", "missing", "zero",
  "positive", "structural_zero", "nonmissing_share"
))

rd_coverage <- data.table::rbindlist(lapply(raw_measures, function(v) {
  status_col <- paste0(v, "_status")
  data.table::rbindlist(lapply(c(10000L, 20000L, 30000L, 50000L), function(bw) {
    base <- panel[!is.na(running_population_100k) & abs(running_population_100k) <= bw]
    data.table::rbindlist(lapply(c("all", "below", "above"), function(side) {
      x <- switch(
        side,
        all = base,
        below = base[running_population_100k < 0],
        above = base[running_population_100k >= 0]
      )
      x[, .(
        variable = v,
        bandwidth = bw,
        side = side,
        year = unique(year),
        rows = .N,
        nonmissing = sum(!is.na(get(v))),
        nonmissing_share = mean(!is.na(get(v))),
        structural_zero = if (status_col %in% names(x)) {
          sum(get(v) == 0 & grepl("structural_zero", get(status_col)), na.rm = TRUE)
        } else 0L
      ), by = year]
    }), use.names = TRUE)
  }), use.names = TRUE)
}), use.names = TRUE, fill = TRUE)

pair_variables <- intersect(c(
  "cngmd_security_budget_exercised_nominal",
  "cngmd_security_payroll_spending_nominal",
  "cngmd_security_operations_spending_nominal",
  "cngmd_security_capital_spending_nominal",
  "cngmd_security_personnel_total",
  "cngmd_control_confidence_total",
  "cngmd_control_confidence_approved",
  "cngmd_cup_current",
  "cngmd_training_personnel_trained",
  "cngmd_vehicles_total",
  "cngmd_computers_total",
  "cngmd_cameras_total",
  "cngmd_puts_persons_total",
  "cngmd_patrols_total"
), names(panel))

pair_coverage <- data.table::rbindlist(lapply(pair_variables, function(v) {
  x <- data.table::dcast(
    panel[year %in% c(2020L, 2022L), .(
      cvegeo, year, running_population_100k, above_population_100k,
      value = get(v)
    )],
    cvegeo + running_population_100k + above_population_100k ~ year,
    value.var = "value"
  )
  data.table::rbindlist(lapply(c(10000L, 20000L, 30000L, 50000L), function(bw) {
    z <- x[!is.na(running_population_100k) & abs(running_population_100k) <= bw]
    z[, paired := !is.na(`2020`) & !is.na(`2022`)]
    data.table::rbindlist(lapply(c("all", "below", "above"), function(side) {
      q <- switch(
        side,
        all = z,
        below = z[above_population_100k == 0L],
        above = z[above_population_100k == 1L]
      )
      data.table::data.table(
        variable = v,
        bandwidth = bw,
        side = side,
        rows = nrow(q),
        nonmissing_2020 = sum(!is.na(q$`2020`)),
        nonmissing_2022 = sum(!is.na(q$`2022`)),
        paired_nonmissing = sum(q$paired),
        paired_share = if (nrow(q)) mean(q$paired) else NA_real_
      )
    }))
  }))
}), use.names = TRUE, fill = TRUE)

status_coverage <- mechanisms_long[, .(rows = .N), by = .(variable, year, status)]
status_coverage[, share_within_variable_year := rows / sum(rows), by = .(variable, year)]

qa_rows <- list()
qa_add <- function(check, value, expected, pass, severity, note) {
  qa_rows[[length(qa_rows) + 1L]] <<- data.table::data.table(
    check = check,
    value = as.character(value),
    expected = as.character(expected),
    pass = as.logical(pass),
    severity = severity,
    note = note
  )
}

panel_duplicates <- panel[, .N, by = .(cvegeo, year)][N > 1L, .N]
long_duplicates <- mechanisms_long[, .N, by = .(cvegeo, year, variable)][N > 1L, .N]
qa_add(
  "panel_unique_cvegeo_year", panel_duplicates, "0", panel_duplicates == 0L,
  "critical", "The analysis panel must have exactly one row per municipality-year."
)
qa_add(
  "long_unique_cvegeo_year_variable", long_duplicates, "0", long_duplicates == 0L,
  "critical", "Each source-backed mechanism must be unique at municipality-year-variable grain."
)
qa_add(
  "panel_years", paste(sort(unique(panel$year)), collapse = ","), "2019,2020,2021,2022",
  identical(sort(unique(panel$year)), years_keep), "critical",
  "Reference year, not census publication year, controls the panel year."
)
negative_values <- mechanisms_long[!is.na(value) & value < 0, .N]
qa_add(
  "nonnegative_source_measures", negative_values, "0", negative_values == 0L,
  "critical", "Budgets, stocks, certification counts, and activities cannot be negative."
)

# Lock in the published-response semantics.  These small parser checks guard
# against a future refactor silently turning survey nonresponse into a zero.
direct_null_test <- decode_numeric(c("", "NULL"), null_zero = FALSE)
qa_add(
  "status_direct_null_remains_missing",
  sum(!is.na(direct_null_test$value)), "0",
  all(is.na(direct_null_test$value)) && all(direct_null_test$status == "null"),
  "critical", "Blank direct fields are missing, not zero."
)
category_null_test <- decode_numeric("", null_zero = TRUE)
qa_add(
  "status_category_null_is_structural_zero",
  paste(category_null_test$value, category_null_test$status, sep = ":"),
  "0:structural_zero_null",
  identical(category_null_test$value, 0) &&
    identical(category_null_test$status, "structural_zero_null"),
  "critical", "A blank residual category contributes zero only inside a complete category sum."
)
explicit_no_test <- decode_conditioned_count("2", "ND")
qa_add(
  "status_explicit_no_is_structural_zero",
  paste(explicit_no_test$value, explicit_no_test$status, sep = ":"),
  "0:structural_zero_no",
  identical(explicit_no_test$value, 0) &&
    identical(explicit_no_test$status, "structural_zero_no"),
  "critical", "An explicit No response identifies a structural zero even if the conditioned field is blank or unavailable."
)
unknown_filter_test <- decode_conditioned_count("98", "0")
qa_add(
  "status_unknown_filter_remains_missing",
  paste(unknown_filter_test$value, unknown_filter_test$status, sep = ":"),
  "NA:information_unavailable",
  is.na(unknown_filter_test$value) &&
    identical(unknown_filter_test$status, "information_unavailable"),
  "critical", "Unknown response codes NSS/ND/NP and filters 97/98/96 are never recoded as zero."
)
qa_add(
  "conapo_rule_2019_reference_2018_universe",
  population_rule_2019[!is.na(population_rule_2019_reference_2018), .N],
  "2457",
  population_rule_2019[!is.na(population_rule_2019_reference_2018), .N] == 2457L,
  "high",
  "The primary eligibility score is 2018 population from the archived 2010-2030 edition."
)
for (spec in list(
  list(bw = 10000L, expected = 54L),
  list(bw = 20000L, expected = 105L),
  list(bw = 30000L, expected = 148L)
)) {
  observed <- population_rule_2019[
    abs(population_rule_2019_reference_2018 - 100000) <= spec$bw,
    .N
  ]
  qa_add(
    paste0("conapo_rule_2019_rd_units_within_", spec$bw / 1000, "k"),
    observed, spec$expected, observed == spec$expected,
    "high", "Count is based on the exact archived 2019-rule population edition."
  )
}

# Coverage gates make a missing or mis-aggregated mechanism a pipeline failure,
# rather than allowing an all-NA column to pass key/shape checks silently.
coverage_requirements <- data.table::rbindlist(list(
  data.table::CJ(
    variable = "cngmd_security_budget_exercised_nominal",
    year = 2019:2022
  )[, `:=`(minimum_nonmissing_h20 = 80L, severity = "critical")],
  data.table::CJ(
    variable = c(
      "cngmd_security_payroll_spending_nominal",
      "cngmd_security_operations_spending_nominal",
      "cngmd_security_capital_spending_nominal"
    ),
    year = 2019:2022
  )[, `:=`(minimum_nonmissing_h20 = 65L, severity = "high")],
  data.table::CJ(
    variable = c(
      "cngmd_security_personnel_total",
      "cngmd_control_confidence_total",
      "cngmd_control_confidence_approved",
      "cngmd_cup_current",
      "cngmd_training_personnel_trained",
      "cngmd_vehicles_total",
      "cngmd_computers_total"
    ),
    year = c(2020L, 2022L)
  )[, `:=`(minimum_nonmissing_h20 = 90L, severity = "critical")],
  data.table::CJ(
    variable = c(
      "cngmd_cameras_total",
      "cngmd_puts_persons_total",
      "cngmd_patrols_total"
    ),
    year = c(2020L, 2022L)
  )[, `:=`(minimum_nonmissing_h20 = 70L, severity = "high")]
), use.names = TRUE)

for (i in seq_len(nrow(coverage_requirements))) {
  req <- coverage_requirements[i]
  observed <- panel[
    year == req$year &
      !is.na(running_population_100k) &
      abs(running_population_100k) <= 20000 &
      !is.na(get(req$variable)),
    .N
  ]
  qa_add(
    paste0("coverage_h20_", req$variable, "_", req$year),
    observed,
    paste0(">=", req$minimum_nonmissing_h20),
    observed >= req$minimum_nonmissing_h20,
    req$severity,
    "Minimum nonmissing coverage in the archived-CONAPO +/-20k RD window."
  )
}

for (y in years_keep) {
  z <- panel[
    year == y &
      !is.na(cngmd_security_budget_exercised_nominal) &
      cngmd_security_budget_exercised_nominal > 0 &
      !is.na(cngmd_security_chapter_sum_nominal)
  ]
  ratio <- z$cngmd_security_chapter_sum_nominal / z$cngmd_security_budget_exercised_nominal
  within <- if (length(ratio)) mean(abs(ratio - 1) <= 0.01) else NA_real_
  qa_add(
    paste0("budget_chapter_identity_", y),
    sprintf("n=%d; median=%.6f; within_1pct=%.4f", length(ratio), stats::median(ratio), within),
    "at least 80 percent within 1 percent",
    !is.na(within) && within >= 0.80,
    "high", "Sum of expenditure chapters should reconcile to total exercised security budget."
  )
}

control_violations <- panel[
  !is.na(cngmd_control_confidence_approved) &
    !is.na(cngmd_control_confidence_total) &
    cngmd_control_confidence_approved > cngmd_control_confidence_total,
  .N
]
qa_add(
  "control_approved_not_above_total", control_violations, "0",
  control_violations == 0L, "medium",
  "Violations indicate inconsistent numerator/denominator reporting."
)
cup_violations <- panel[
  !is.na(cngmd_cup_current) & !is.na(cngmd_control_confidence_total) &
    cngmd_cup_current > cngmd_control_confidence_total,
  .N
]
qa_add(
  "cup_not_above_control_denominator", cup_violations, "0",
  cup_violations == 0L, "medium",
  "The CUP and control-confidence universes are close but not perfectly identical."
)
training_violations <- panel[
  !is.na(cngmd_training_personnel_trained) & !is.na(cngmd_security_personnel_total) &
    cngmd_training_personnel_trained > cngmd_security_personnel_total,
  .N
]
qa_add(
  "trained_personnel_not_above_personnel_stock", training_violations, "0",
  training_violations == 0L, "medium",
  "A violation may reflect repeated trainees or reporting-scope differences; retain counts but flag shares."
)
population_missing <- panel[is.na(population), .N]
qa_add(
  "population_join_missing_rows", population_missing, "documented boundary changes only",
  population_missing <= 100L, "medium",
  "New municipalities absent from the archived 2019 geography remain missing rather than being imputed."
)

qa <- data.table::rbindlist(qa_rows, use.names = TRUE)

dictionary <- data.table::data.table(
  variable = c(
    "cngmd_security_budget_exercised_nominal",
    "cngmd_security_payroll_spending_nominal",
    "cngmd_security_operations_spending_nominal",
    "cngmd_security_capital_spending_nominal",
    "cngmd_security_chapter_sum_nominal",
    "cngmd_security_personnel_total",
    "cngmd_control_confidence_total",
    "cngmd_control_confidence_approved",
    "cngmd_cup_current",
    "cngmd_training_actions",
    "cngmd_training_actions_completed",
    "cngmd_training_personnel_trained",
    "cngmd_academy_exists",
    "cngmd_vehicles_total",
    "cngmd_computers_total",
    "cngmd_cameras_total",
    "cngmd_puts_persons_total",
    "cngmd_puts_civic",
    "cngmd_puts_mp",
    "cngmd_patrols_total"
  ),
  label = c(
    "Security institution exercised budget",
    "Security personnel-services expenditure (chapter 1000)",
    "Security materials plus general-services expenditure (chapters 2000+3000)",
    "Security capital expenditure (chapters 5000+6000)",
    "Sum of security expenditure chapters 1000--9000",
    "Personnel assigned to the municipal security institution",
    "Police personnel in the control-confidence reporting universe",
    "Police personnel with current passing control-confidence evaluations",
    "Police personnel with current Certificado Unico Policial",
    "Training actions delivered",
    "Training actions completed",
    "Security personnel trained",
    "Municipal police academy or training institute exists",
    "Operational vehicles for police deployment",
    "Computers in operation",
    "Public-space surveillance cameras in operation",
    "Persons put at the disposal of an authority",
    "Persons put before Civic Justice",
    "Persons put before the Public Prosecutor",
    "Police patrols conducted"
  ),
  source_fields = c(
    "2021 p73/2023 p99: presup3",
    "2021 p74a-b/2023 p100a-b: capobg1",
    "capobg2 + capobg3",
    "capobg5 + capobg6",
    "sum capobg1:capobg9",
    "2021 p3: opasextt; 2023 p4: graojtt",
    "2021 p13a: evacsxtt; 2023 p17a: esevsett",
    "2021 p13a: evacsxs1; 2023 p17a: esevses1",
    "2021 p15/2023 p20: sexostt",
    "2021 p16+p17: accfor1; 2023 p22: acfoic1",
    "2021 p16+p17: accfor2; 2023 p22: acfoic6",
    "2021 p16+p17: opasextt; 2023 p22: sexostt",
    "2021 p111: rensnn1; 2023 p138: rnsnni1",
    "2021 p92: vehfuntt; 2023 p119: vehicttt",
    "2021 p94/2023 p121: eqinfo1",
    "2021 p89/2023 p116: filter + totalca1 by type",
    "2021 p1: puedis2; 2023 p1: pudisptt",
    "2021 p1: puedis3; 2023 p1: pudisp1",
    "2021 p1: puedis4; 2023 p1: pudisp2",
    "2021 p30/2023 p35: filter + totalca1 by patrol type"
  ),
  reference_years = c(
    "2019-2022", "2019-2022", "2019-2022", "2019-2022", "2019-2022",
    "2020,2022", "2020,2022", "2020,2022", "2020,2022",
    "2020,2022", "2020,2022", "2020,2022", "2020,2022",
    "2020,2022", "2020,2022", "2020,2022", "2020-2022",
    "2020-2022", "2020-2022", "2020,2022"
  ),
  comparability_note = c(
    "Same exercised-budget concept; publication source changes between censuses.",
    "Same expenditure chapter.",
    "Same two expenditure chapters.",
    "Same two expenditure chapters.",
    "Used for accounting QA; total budget has better coverage.",
    "Total institution personnel is more comparable than detailed rank categories.",
    "Aggregated over police-corporation types.",
    "Current passing evaluations; aggregated over police-corporation types.",
    "Current CUP; 2020 is aggregated by corporation and 2022 supplies a direct total.",
    "Explicit No/No aplica is zero; NSS/ND/NP remains missing.",
    "Explicit No/No aplica is zero; NSS/ND/NP remains missing.",
    "May exceed the personnel stock when individuals are counted across actions.",
    "Binary; 1 yes, 2 no, unknown response codes missing.",
    "Vehicle subtypes change slightly; total stock is comparable.",
    "Direct total is comparable.",
    "Summed across camera types after applying each type's filter.",
    "Administrative enforcement activity; use log1p per-capita transformation.",
    "Exact component of total puts.",
    "Exact component of total puts.",
    "Patrol types 1-9 are substantively stable; motorcycle adds quadricycles in 2022."
  )
)

write_tabular(
  panel,
  "cngmd/cngmd_security_mechanisms_2019_2022",
  csv = TRUE, parquet = TRUE
)
write_tabular(
  mechanisms_long,
  "cngmd/cngmd_security_mechanisms_long",
  csv = TRUE, parquet = TRUE
)
write_tabular(
  coverage,
  "cngmd/cngmd_security_mechanisms_coverage",
  csv = TRUE, parquet = TRUE
)
write_tabular(
  rd_coverage,
  "cngmd/cngmd_security_mechanisms_rd_coverage",
  csv = TRUE, parquet = TRUE
)
write_tabular(
  pair_coverage,
  "cngmd/cngmd_security_mechanisms_pair_coverage",
  csv = TRUE, parquet = TRUE
)
write_tabular(
  status_coverage,
  "cngmd/cngmd_security_mechanisms_status_coverage",
  csv = TRUE, parquet = TRUE
)
write_tabular(
  qa,
  "cngmd/cngmd_security_mechanisms_qa",
  csv = TRUE, parquet = TRUE
)
write_tabular(
  dictionary,
  "cngmd/cngmd_security_mechanisms_dictionary",
  csv = TRUE, parquet = TRUE
)

critical_failures <- qa[severity == "critical" & !pass, .N]
if (critical_failures > 0L) {
  stop("CNGMD security mechanism QA has critical failures; inspect cngmd_security_mechanisms_qa.csv", call. = FALSE)
}

message(
  "CNGMD security mechanism panel complete: ", nrow(panel),
  " municipality-year rows; ", length(raw_measures), " source-backed measures."
)
