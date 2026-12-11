source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
load_required_packages(c("data.table", "arrow"))

# Additive extension. Import only the audited pure decoding functions of 48;
# never source its top-level pipeline or overwrite its historical outputs.
helper_names <- c("stop_missing", "read_cngmd_raw_member", "normalize_token",
                  "numeric_token", "token_status", "decode_numeric",
                  "decode_conditioned_count", "aggregate_decoded",
                  "aggregate_token_column", "row_sum_tokens", "assert_unique")
parsed <- parse("Codigo/02_clean/48_cngmd_security_mechanisms.R", encoding = "UTF-8")
loaded <- character()
for (node in parsed) {
  if (is.call(node) && identical(node[[1]], as.name("<-")) &&
      is.symbol(node[[2]]) && as.character(node[[2]]) %in% helper_names) {
    eval(node)
    loaded <- c(loaded, as.character(node[[2]]))
  }
}
stopifnot(setequal(loaded, helper_names))
valid_component_status <- c("observed", "structural_zero_no",
                            "structural_zero_not_applicable", "structural_zero_null")

old_path <- file.path(processed_dir, "cngmd/cngmd_security_mechanisms_long.parquet")
old <- as.data.table(arrow::read_parquet(old_path))
variables <- c("cngmd_security_budget_exercised_nominal",
               "cngmd_security_payroll_spending_nominal",
               "cngmd_security_personnel_total", "cngmd_cup_current",
               "cngmd_training_personnel_trained")
old <- old[variable %in% variables, .(cvegeo, year, variable, value, status, source_table)]
old[, cvegeo := std_cvegeo_from_any(cvegeo)]
stopifnot(setequal(old$year, 2019:2022), all(old$value >= 0, na.rm = TRUE))

raw25 <- file.path(raw_dir, "fortaseg/new_mechanisms_2026_09_09")
zip_budget <- file.path(raw25, "conjunto_de_datos_rec_presu_sp_cngmd2025_csv.zip")
zip_personnel <- file.path(raw25, "conjunto_de_datos_rec_huma_sp_cngmd2025_csv.zip")
zip_strength <- file.path(raw25, "conjunto_de_datos_fortalec_polic_cngmd2025_csv.zip")
zip_applicability <- file.path(raw25, "conjunto_de_datos_aplicabilidad_m3s1_cngmd2025_csv.zip")
read25 <- function(zip, question) {
  x <- read_cngmd_raw_member(zip, paste0("conjunto_de_datos/", question, "_cngmd2025.csv"))
  x[, cvegeo := std_cvegeo_from_any(cvegeo)]
  stopifnot(!anyNA(x$cvegeo))
  x
}
period25 <- function(x) {
  stopifnot(all(x$aniorefe_d %in% c("1", "2")))
  x[, year := fifelse(aniorefe_d == "1", 2023L, 2024L)]
  assert_unique(x, c("cvegeo", "year"), "CNGMD 2025 budget")
  x
}
parts <- list(old)
add <- function(id, year, variable, decoded, source) {
  stopifnot(length(id) == nrow(decoded))
  parts[[length(parts) + 1L]] <<- data.table(
    cvegeo = id, year = year, variable = variable, value = decoded$value,
    status = decoded$status, source_table = source)
}
budget <- period25(read25(zip_budget, "m3s1p124"))
add(budget$cvegeo, budget$year, variables[1], decode_numeric(budget$presup3),
    "CNGMD 2025 m3s1p124")
chapters <- period25(read25(zip_budget, "m3s1p125"))
add(chapters$cvegeo, chapters$year, variables[2],
    decode_numeric(chapters$capobg1, not_applicable_zero = TRUE), "CNGMD 2025 m3s1p125")
personnel <- read25(zip_personnel, "m3s1p31")
assert_unique(personnel, c("cvegeo", "orgapoli_i"), "2024 personnel categories")
staff <- aggregate_token_column(personnel, "cvegeo", "graojtt", not_applicable_zero = TRUE)
add(staff$cvegeo, 2024L, variables[3], staff, "CNGMD 2025 m3s1p31")
cup <- read25(zip_strength, "m3s1p40")
assert_unique(cup, "cvegeo", "2024 CUP")
add(cup$cvegeo, 2024L, variables[4],
    decode_numeric(cup$sexostt, not_applicable_zero = TRUE), "CNGMD 2025 m3s1p40")
training <- read25(zip_strength, "m3s1p42")
assert_unique(training, "cvegeo", "2024 training")
add(training$cvegeo, 2024L, variables[5],
    decode_conditioned_count(training$rnsnni1, training$sexostt, no_apply_zero = TRUE),
    "CNGMD 2025 m3s1p42")
applicability <- read25(zip_applicability, "m3s1pap1")
assert_unique(applicability, "cvegeo", "2024 applicability")

long <- rbindlist(parts)
assert_unique(long, c("cvegeo", "year", "variable"), "Extended CNGMD long")
stopifnot(all(long$value >= 0, na.rm = TRUE))
# An unidentified institution is not evidence of zero institutional resources.
# Correct only the contemporaneous 2024 derived values; do not back-project
# 2024 institutional status to 2023 or overwrite the earlier-edition constructor.
unknown_ids <- applicability[normalize_token(sitopemu_b) %in%
  c("9", "96", "97", "98", "ND", "NSS", "NP", "", "NULL"), cvegeo]
staff_unknown <- personnel[cvegeo %in% unknown_ids, .(
  unverifiable = any(normalize_token(graojtt) %in% c("NA", "N/A")) ||
    any(normalize_token(graojtt) %in% c("", "NULL") & orgapoli_i != "99") ||
    !any(is.finite(numeric_token(graojtt)))), by = cvegeo][unverifiable == TRUE, cvegeo]
bad_keys <- rbindlist(list(
  data.table(cvegeo = staff_unknown, variable = variables[3]),
  cup[cvegeo %in% unknown_ids & !is.finite(numeric_token(sexostt)),
      .(cvegeo, variable = variables[4])],
  training[cvegeo %in% unknown_ids & rnsnni1 == "0",
           .(cvegeo, variable = variables[5])],
  chapters[year == 2024L & cvegeo %in% unknown_ids & !is.finite(numeric_token(capobg1)),
           .(cvegeo, variable = variables[2])]))
bad_keys[, year := 2024L]
app_fix <- merge(long, bad_keys, by = c("cvegeo", "year", "variable"))
app_fix <- app_fix[is.finite(value)]
app_fix[, `:=`(previous_value = value, previous_status = status,
               reason = "Institution status unknown; structural completion not justified")]
long[app_fix, on = .(cvegeo, year, variable),
     `:=`(value = NA_real_, status = paste0("institution_status_unknown:", i.previous_status))]
write_tabular(app_fix, "diagnostics/rd_cngmd2024_applicability_corrections")
long[, not_applicable_component := grepl("structural_zero|not_applicable", status)]
write_tabular(long, "cngmd/rd_cngmd2024_long")

assignment <- unique(read_model_input("rd_withdrawal_2021_panel.parquet")[,
  .(cvegeo, cve_ent, population_fixed, running_2020, receipt_2020, allocation_2020)])
stopifnot(nrow(assignment) == 2457L, !anyDuplicated(assignment$cvegeo))
unmatched <- long[!cvegeo %in% assignment$cvegeo,
                  .(variables = .N, observed = sum(is.finite(value))), by = .(cvegeo, year)]
write_tabular(unmatched, "diagnostics/rd_cngmd2024_unmatched")
wide <- dcast(long, cvegeo + year ~ variable, value.var = "value")
panel <- merge(CJ(cvegeo = assignment$cvegeo, year = 2019:2024), wide,
               by = c("cvegeo", "year"), all.x = TRUE, sort = TRUE)
panel <- merge(panel, assignment, by = "cvegeo", all.x = TRUE, sort = FALSE)
deflator_path <- file.path(processed_dir, "deflators/inpc_annual_deflator_2020.parquet")
deflator <- as.data.table(arrow::read_parquet(deflator_path))[, .(year, deflator_to_2020)]
assert_unique(deflator, "year", "INPC")
panel <- merge(panel, deflator, by = "year", all.x = TRUE, sort = FALSE)
panel[, `:=`(
  budget_pc = cngmd_security_budget_exercised_nominal * deflator_to_2020 / population_fixed,
  payroll_pc = cngmd_security_payroll_spending_nominal * deflator_to_2020 / population_fixed,
  personnel = cngmd_security_personnel_total / population_fixed * 1e5,
  cup = cngmd_cup_current / population_fixed * 1e5,
  training = cngmd_training_personnel_trained / population_fixed * 1e5)]
panel[, budget_log := log1p(budget_pc)]
stopifnot(nrow(panel) == 2457L * 6L, all(is.finite(panel$deflator_to_2020)),
          all(panel$running_2020 == panel$population_fixed - 1e5))
assert_unique(panel, c("cvegeo", "year"), "Extended CNGMD model input")
setorder(panel, cvegeo, year)
write_model_input(panel, "rd_cngmd2024_panel")
input_files <- list.files(model_inputs_dir, pattern = "\\.parquet$", full.names = TRUE)
input_manifest <- rbindlist(lapply(input_files, function(path) {
  tab <- arrow::read_parquet(path, as_data_frame = FALSE)
  data.table(file = basename(path), rows = nrow(tab), cols = ncol(tab),
             size_mb = round(file.info(path)$size / 1024^2, 2))
}))
fwrite(input_manifest, file.path(model_inputs_dir, "model_input_manifest.csv"), bom = TRUE)

# Accounting checks flag published values, without changing the estimation sample.
sum_chapters <- row_sum_tokens(chapters, paste0("capobg", 1:9), not_applicable_zero = TRUE)
residual <- decode_numeric(chapters$capobgne, not_applicable_zero = TRUE, null_zero = TRUE)
accounting <- merge(budget[, .(cvegeo, year, published_budget = presup3)],
  data.table(cvegeo = chapters$cvegeo, year = chapters$year,
             chapter_total = sum_chapters$value + residual$value), by = c("cvegeo", "year"))
accounting[, budget := numeric_token(published_budget)]
accounting[, difference := chapter_total - budget]
accounting <- merge(accounting, assignment[, .(cvegeo, running_2020)], by = "cvegeo", all.x = TRUE)
accounting[, `:=`(in_reference_h = abs(running_2020) < 30000,
                  in_reference_b = abs(running_2020) < 45000,
                  discrepancy_over_one_peso = abs(difference) > 1)]
write_tabular(accounting, "diagnostics/rd_cngmd2024_accounting")
app_qa <- merge(applicability[, .(cvegeo, applicability_2024 = sitopemu_b)],
                panel[year == 2024], by = "cvegeo", all.x = TRUE)
write_tabular(app_qa[, .(municipalities = .N, personnel_observed = sum(is.finite(personnel)),
                        personnel_zero = sum(personnel == 0, na.rm = TRUE),
                        budget_observed = sum(is.finite(budget_pc))), by = applicability_2024],
              "diagnostics/rd_cngmd2024_applicability")
status_qa <- merge(long, assignment[, .(cvegeo, running_2020)], by = "cvegeo", all.x = TRUE)
write_tabular(status_qa[, .(municipalities = .N,
                           in_h = sum(abs(running_2020) < 30000, na.rm = TRUE)),
                       by = .(year, variable, status)], "diagnostics/rd_cngmd2024_status")
sources <- c(old_path, zip_budget, zip_personnel, zip_strength, zip_applicability,
             deflator_path, file.path(model_inputs_dir, "rd_withdrawal_2021_panel.parquet"),
             file.path(root, "Codigo/02_clean/48_cngmd_security_mechanisms.R"))
write_tabular(data.table(path = sub(paste0(root, "/"), "", sources, fixed = TRUE),
                        md5 = unname(tools::md5sum(sources)), bytes = file.info(sources)$size),
              "diagnostics/rd_cngmd2024_sources")
message("CNGMD extension: ", nrow(panel), " municipality-years; ", nrow(long), " raw measures.")
