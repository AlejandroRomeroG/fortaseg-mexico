source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("data.table", "arrow", "jsonlite", "digest"))

out <- file.path(processed_dir, "models", "veb_fortaseg_2026_10_26")
dir.create(out, recursive = TRUE, showWarnings = FALSE)
sources <- c(
  veb = file.path(raw_dir, "coauthor_2026_10_26/data/Datos votar entre balas/political_violence.csv"),
  history = file.path(root, "output/coauthor_2026_10_26/fortaseg_municipality_history.csv"),
  fiscal = file.path(model_inputs_dir, "fiscal_adjustment_panel.parquet"),
  rd = file.path(model_inputs_dir, "rd_withdrawal_2021_panel.parquet"),
  plan = file.path(root, "Datos/metadata/veb_fortaseg_model_extension_plan_2026_10_26.md")
)
stopifnot(all(file.exists(sources)))
legacy <- list.files(file.path(processed_dir, "models"),
  pattern = "^(main_cgbs|wooldridge|rd_withdrawal).*\\.(csv|parquet)$", full.names = TRUE)
protected_paths <- unique(c(unname(sources), legacy,
  list.files(file.path(root, "LaTeX/sections"), pattern = "\\.tex$", full.names = TRUE),
  file.path(root, "LaTeX/main.tex"), file.path(root, "LaTeX/references.bib")))
before <- setNames(vapply(protected_paths, function(p) digest::digest(file = p, algo = "sha256"), character(1)),
  substring(protected_paths, nchar(root) + 2L))
jsonlite::write_json(as.list(before), file.path(out, "protected_files_sha256.json"), auto_unbox = TRUE, pretty = TRUE)
checks <- data.table(check = character(), passed = logical(), detail = character())
check <- function(name, ok, detail) {
  checks <<- rbind(checks, data.table(check = name, passed = isTRUE(ok), detail = detail))
  if (!isTRUE(ok)) stop(name, ": ", detail, call. = FALSE)
}

raw <- fread(sources[["veb"]], colClasses = "character", na.strings = c("", "NA", "#N/A"), encoding = "UTF-8")
# fread retains quoted empty strings and quoted #N/A. Match the documented
# missing-token handling of the independent Python source audit.
for (v in names(raw)) raw[get(v) %in% c("", "NA", "#N/A"), (v) := NA_character_]
fields <- setdiff(names(raw), grep("^(Unnamed:|V1$)", names(raw), value = TRUE))
blank <- raw[, rowSums(!is.na(.SD)) == 0L, .SDcols = fields]
check("source_index_only_rows", sum(blank) == 374L, "Only the 374 structurally blank export rows are removed.")
ev <- raw[blank == FALSE, ..fields]
check("victim_event_grain", nrow(ev) == 3005L && !anyDuplicated(ev[, .(id_evento, id_victima)]),
  "3,005 unique victim-event records before aggregation.")
ev[, date := as.IDate(fecha, format = "%Y-%m-%d")]
check("valid_dates", !anyNA(ev$date), "All dates parse; endpoint years are excluded from the analysis.")
ev[, year := as.integer(format(date, "%Y"))]
ev[, cvegeo := fifelse(is.na(cve_edoINEGI) | is.na(cve_munINEGI), NA_character_,
  sprintf("%02d%03d", as.integer(cve_edoINEGI), as.integer(cve_munINEGI)))]
conflicts <- ev[, .(municipalities = uniqueN(cvegeo, na.rm = FALSE)), by = id_evento][municipalities > 1L, id_evento]
check("source_geography_conflict", length(conflicts) == 1L, "One known ID has conflicting municipalities and is excluded from all municipal counts.")
ev[, `:=`(geography_valid = !is.na(cvegeo) & !id_evento %in% conflicts,
  primary_mayor = !is.na(cat_puesto1) & cat_puesto1 == "Alcalde(sa)",
  any_mayor = rowSums(cbind(cat_puesto1 %in% "Alcalde(sa)", cat_puesto2 %in% "Alcalde(sa)", cat_puesto3 %in% "Alcalde(sa)")) > 0L,
  severe = tipo_evento %in% c("Asesinato", "Atentado"), murder = tipo_evento %in% "Asesinato")]
ev[, `:=`(mayor_attacks = primary_mayor & severe, mayor_murders = primary_mayor & murder,
  mayor_attacks_any_category = any_mayor & severe)]
check("coauthor_scope", ev[mayor_attacks == TRUE, uniqueN(id_evento)] == 59L &&
  ev[mayor_murders == TRUE, uniqueN(id_evento)] == 41L, "The two narrow outcomes preserve the coauthor's filter.")
exclusions <- ev[geography_valid == FALSE, .(year, id_evento, cvegeo, reason =
  fifelse(is.na(cvegeo), "missing_municipality", "conflicting_municipalities"))]
fwrite(exclusions, file.path(out, "event_geography_exclusions.csv"))
located <- ev[geography_valid == TRUE]
counts <- located[, .(all_political_events = uniqueN(id_evento),
  mayor_attacks = uniqueN(id_evento[mayor_attacks]), mayor_murders = uniqueN(id_evento[mayor_murders]),
  mayor_attacks_any_category = uniqueN(id_evento[mayor_attacks_any_category]),
  source_victim_event_rows = .N), by = .(cvegeo, year)]
check("aggregation_unique", !anyDuplicated(counts[, .(cvegeo, year)]), "One aggregation per municipality and year; victims are not counted as independent events.")

hist <- fread(sources[["history"]], colClasses = c(cvegeo = "character", cve_ent = "character"))
check("history_unique", nrow(hist) == 2478L && !anyDuplicated(hist$cvegeo), "Fixed project catalogue of 2,478 identifiers.")
check("observed_geography_matches", all(located$cvegeo %in% hist$cvegeo), "Every retained published geographic code matches the catalogue.")
fiscal <- as.data.table(arrow::read_parquet(sources[["fiscal"]]))
fiscal[, `:=`(cvegeo = std_cvegeo_from_any(cvegeo), year = as.integer(year))]
meta <- fiscal[year == 2020L, .(cvegeo, dose = as.numeric(fortaseg_2020_loss_revenue_pre_covid_pct))]
base <- fiscal[year == 2015L, .(cvegeo, population_2015 = as.numeric(population),
  marginalization_2015 = as.numeric(marginalization_index_normalized),
  revenue_2015_real_2020 = as.numeric(total_revenue_real_2020))]
base[, log_population_2015 := log(fifelse(is.finite(population_2015) & population_2015 > 0, population_2015, NA_real_))]
base[, log_revenue_pc_2015 := log1p(fifelse(is.finite(revenue_2015_real_2020) & revenue_2015_real_2020 >= 0 &
  is.finite(population_2015) & population_2015 > 0, revenue_2015_real_2020 / population_2015, NA_real_))]
base_vars <- c("log_population_2015", "marginalization_2015", "log_revenue_pc_2015")
base[, complete_covariates_2015 := Reduce(`&`, lapply(.SD, is.finite)), .SDcols = base_vars]
check("metadata_unique", !anyDuplicated(meta$cvegeo) && !anyDuplicated(base$cvegeo), "Baseline and exposure joins are many-to-one.")
meta <- merge(hist[, .(cvegeo, cve_ent, state_name, municipality_name, recipient_history,
  treated = as.integer(assigned_2020), never = as.integer(!ever_assigned_2016_2020),
  past_only = as.integer(past_only_2016_2019))], meta, by = "cvegeo", all.x = TRUE)
meta <- merge(meta, base, by = "cvegeo", all.x = TRUE)
meta[, included_fe := cve_ent != "09" & (treated == 1L | never == 1L) & is.finite(dose) &
  !is.na(complete_covariates_2015) & complete_covariates_2015]
check("treatment_groups", all(meta$treated + meta$never + meta$past_only == 1L), "Active, past-only and never groups are disjoint.")
check("dose_definition", all(meta[included_fe == TRUE & treated == 0L, dose] == 0) &&
  all(meta[included_fe == TRUE & treated == 1L, dose] > 0), "Finite positive loss is confined to active recipients.")
fwrite(meta, file.path(out, "municipality_sample_audit.csv"), na = "NA")

rd <- as.data.table(arrow::read_parquet(sources[["rd"]]))
rd <- unique(rd[, .(cvegeo = std_cvegeo_from_any(cvegeo), running_2020, running_2019, population_fixed, receipt_2020)])
check("rd_metadata_unique", !anyDuplicated(rd$cvegeo), "Historical policy scores are time-invariant.")
meta <- merge(meta, rd, by = "cvegeo", all.x = TRUE)
meta[, included_rd := cve_ent != "09" & is.finite(running_2020)]
panel <- merge(CJ(cvegeo = hist$cvegeo, year = 2018:2025), counts[year %in% 2018:2025],
  by = c("cvegeo", "year"), all.x = TRUE)
panel[, registry_no_matching_event := is.na(source_victim_event_rows)]
outcomes <- c("mayor_attacks", "mayor_murders", "all_political_events", "mayor_attacks_any_category")
for (v in c(outcomes, "source_victim_event_rows")) panel[is.na(get(v)), (v) := 0L]
panel <- merge(panel, meta, by = "cvegeo", all.x = TRUE)
panel[, `:=`(post = as.integer(year >= 2021L), state_year = paste(cve_ent, year, sep = "_"),
  capture_regime = fifelse(year < 2022L, "retrospective_reconstruction", "monthly_monitoring"),
  primary_window = year <= 2024L, outcome_unit = "recorded_events_per_municipality_year")]
setorder(panel, cvegeo, year)
check("balanced_catalogue", nrow(panel) == 2478L * 8L && !anyDuplicated(panel[, .(cvegeo, year)]),
  "Balanced registry-count grid, 2018–2025. 2017 and 2026 never enter.")
check("event_count_reconciliation", all(vapply(outcomes, function(v)
  sum(panel[[v]]) == sum(counts[year %in% 2018:2025, get(v)]), logical(1))), "Every aggregate reconciles to the source-defined event subsets.")
check("primary_counts_integer", all(vapply(panel[, ..outcomes], function(x) all(is.finite(x) & x >= 0 & x == floor(x)), logical(1))),
  "Counts are nonnegative integers; no monthly gaps or pre-2018 years are filled.")
target <- file.path(model_inputs_dir, "veb_fortaseg_exploratory_panel.parquet")
arrow::write_parquet(panel, target)
dictionary <- data.table(outcome = outcomes,
  label = c("Ataques graves a alcaldes: categoría principal", "Asesinatos de alcaldes: categoría principal",
    "Todos los eventos político-criminales", "Ataques graves a alcaldes: cualquier categoría"),
  primary_definition = c(TRUE, TRUE, FALSE, FALSE),
  unit = "Eventos registrados por municipio-año")
fwrite(dictionary, file.path(out, "outcome_dictionary.csv"))
annual <- panel[, lapply(.SD, sum), by = .(year, recipient_history), .SDcols = outcomes]
fwrite(annual, file.path(out, "annual_registry_counts.csv"))
sample_counts <- meta[, .(municipalities = .N, fe_retained = sum(included_fe),
  rd_retained = sum(included_rd)), by = .(recipient_history, cdmx = cve_ent == "09")]
fwrite(sample_counts, file.path(out, "sample_counts.csv"))
after <- setNames(vapply(protected_paths, function(p) digest::digest(file = p, algo = "sha256"), character(1)), names(before))
check("protected_files_unchanged", identical(before, after), "All inspected sources, legacy estimates and manuscript files retain their SHA256.")
fwrite(checks, file.path(out, "input_validation_checks.csv"))
jsonlite::write_json(list(primary_years = 2018:2024, sensitivity_years = 2018:2025,
  source_victim_event_records = nrow(ev), event_geography_exclusions = nrow(exclusions),
  fe_municipalities = sum(meta$included_fe), fe_active = meta[included_fe == TRUE, sum(treated)],
  rd_municipalities = sum(meta$included_rd), zero_definition = "No matched event record, conditional on registry coverage; not verified absence of violence",
  panel_sha256 = digest::digest(file = target, algo = "sha256"), checks = nrow(checks), passed = sum(checks$passed)),
  file.path(out, "input_summary.json"), auto_unbox = TRUE, pretty = TRUE)
print(sample_counts)
print(annual[year <= 2024L])
message("VEB extension inputs complete. Legacy data and results remain unchanged.")
