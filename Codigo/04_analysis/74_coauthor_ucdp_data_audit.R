# Read-only reconstruction of the coauthor's UCDP extracts and public FORTASEG
# assignment join. Never source downloaded code or change existing model inputs.
root <- normalizePath(getwd(), winslash = "/", mustWork = TRUE)
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
library(data.table)
library(arrow)
library(stringi)
library(digest)
library(jsonlite)

raw_dir <- file.path(root, "Datos/raw/coauthor_2026_10_26/data")
out_dir <- file.path(root, "Datos/processed/diagnostics/coauthor_ucdp_2026_10_26")
export_dir <- file.path(root, "output/coauthor_2026_10_26")
note_dir <- file.path(root, "tmp/coauthor_2026_10_26")
for (d in c(out_dir, export_dir, note_dir)) dir.create(d, recursive = TRUE, showWarnings = FALSE)
paths <- c(
  complete_events = file.path(raw_dir, "ucdp_mexico_eventos.csv"),
  municipal_events = file.path(raw_dir, "ucdp_mexico_eventos_municipales.csv"),
  supplied_annual = file.path(raw_dir, "ucdp_mexico_municipio_anio.csv"),
  allocations = file.path(root, "Datos/processed/fortaseg/fortaseg_allocations_municipality_year.parquet"),
  geography = file.path(root, "Datos/processed/crosswalks/municipalities_2020_inegi.parquet"),
  model_panel = file.path(root, "Datos/model_inputs/municipality_year_analysis_panel.parquet")
)
stopifnot(all(file.exists(paths)))
sha_before <- vapply(paths, function(x) digest(file = x, algo = "sha256"), character(1))
checks <- data.table(check = character(), passed = logical(), detail = character())
check <- function(id, passed, detail) {
  checks <<- rbindlist(list(checks, data.table(check = id, passed = isTRUE(passed), detail = detail)))
}
write_audit <- function(x, name) {
  fwrite(x, file.path(out_dir, paste0(name, ".csv")), na = "NA")
  write_parquet(x, file.path(out_dir, paste0(name, ".parquet")))
}
write_public <- function(x, name) {
  fwrite(x, file.path(export_dir, paste0(name, ".csv")), na = "NA")
  write_parquet(x, file.path(export_dir, paste0(name, ".parquet")))
}
key <- function(x) {
  x <- tolower(stri_trans_general(x, "Latin-ASCII"))
  x <- gsub(" (municipality|muncipality|municpality|municiplaity|muicipality|state|borough)$", "", x)
  x <- gsub("[^a-z0-9 ]", " ", x)
  x <- gsub("\\b(de|del|la|las|los|el)\\b", " ", x)
  trimws(gsub(" +", " ", x))
}
state_key <- function(x) {
  x <- key(x)
  replacement <- c("distrito federal" = "ciudad mexico", "mexico city" = "ciudad mexico",
                   "coahuila" = "coahuila zaragoza", "michoacan" = "michoacan ocampo",
                   "veracruz" = "veracruz ignacio llave")
  wh <- x %in% names(replacement)
  x[wh] <- unname(replacement[x[wh]])
  x
}
safe_sum <- function(x) if (all(is.na(x))) NA_real_ else sum(x, na.rm = TRUE)
period_of <- function(y) fcase(y %in% 2007:2010, "2007-2010", y %in% 2011:2015, "2011-2015",
                             y %in% 2016:2020, "2016-2020", y %in% 2021:2025, "2021-2025",
                             default = "before_2007")

all_events <- fread(paths[["complete_events"]], na.strings = c("NA", ""))
municipal <- fread(paths[["municipal_events"]], na.strings = c("NA", ""))
supplied <- fread(paths[["supplied_annual"]], na.strings = c("NA", ""))
alloc <- as.data.table(read_parquet(paths[["allocations"]]))
geo <- as.data.table(read_parquet(paths[["geography"]]))
panel <- as.data.table(read_parquet(paths[["model_panel"]]))
panel[, cvegeo := sprintf("%05d", as.integer(cvegeo))]

# Public assignment files deliberately retain the two 2016 legal components.
check("allocation_keys_present", all(grepl("^[0-9]{5}$", alloc$cvegeo)) && !anyNA(alloc$year),
      "Allocation keys are five-character INEGI municipality IDs and integer years.")
check("geography_unique", !anyDuplicated(geo$cvegeo), "One row per current catalogue identifier.")
check("allocation_component_key_unique", !anyDuplicated(alloc[, .(cvegeo, year, amount_type)]),
      "The 2016 principal/complement components are distinct source records.")
check("allocation_positive", all(is.finite(alloc$amount_nominal) & alloc$amount_nominal > 0),
      "All listed source allocation amounts are observed and positive.")
assignment <- alloc[, .(
  assigned_nominal_mxn = sum(amount_nominal), allocation_component_rows = .N,
  amount_type = paste(sort(unique(amount_type)), collapse = "; "),
  source_filename = paste(sort(unique(basename(source_document))), collapse = "; ")
), by = .(cvegeo, year)]
check("assignment_unique_after_sum", !anyDuplicated(assignment[, .(cvegeo, year)]),
      "Aggregate components before any outcome join; never remove the complement as a duplicate.")
reconciliation <- merge(assignment, panel[, .(cvegeo, year, fortaseg_amount_nominal, fortaseg_records)],
                        by = c("cvegeo", "year"), all.x = TRUE)
check("allocation_model_panel_identity", !anyNA(reconciliation$fortaseg_amount_nominal) &&
        all(abs(reconciliation$assigned_nominal_mxn - reconciliation$fortaseg_amount_nominal) < 1e-7) &&
        all(reconciliation$allocation_component_rows == reconciliation$fortaseg_records),
      "Independent component sums exactly reproduce existing panel amounts and record counts.")
history <- assignment[, .(
  ever_assigned_2016_2020 = TRUE, assigned_2020 = any(year == 2020L),
  any_assigned_2016_2019 = any(year %in% 2016:2019),
  assignment_years_2016_2020 = .N, first_assignment_year = min(year), last_assignment_year = max(year),
  assigned_2020_nominal_mxn = sum(assigned_nominal_mxn[year == 2020L])
), by = cvegeo]
history <- merge(geo[, .(cvegeo, cve_ent, cve_mun, state_name, municipality_name)], history, by = "cvegeo", all.x = TRUE)
for (v in c("ever_assigned_2016_2020", "assigned_2020", "any_assigned_2016_2019")) set(history, which(is.na(history[[v]])), v, FALSE)
for (v in c("assignment_years_2016_2020", "assigned_2020_nominal_mxn")) set(history, which(is.na(history[[v]])), v, 0)
history[, `:=`(past_only_2016_2019 = ever_assigned_2016_2020 & !assigned_2020,
              never_assigned_2016_2020 = !ever_assigned_2016_2020, is_cdmx = cve_ent == "09")]
history[, recipient_history := fcase(assigned_2020, "assigned_2020", past_only_2016_2019,
                                     "past_only_2016_2019", default = "never_assigned_2016_2020")]
check("history_disjoint_partition", all(history$assigned_2020 + history$past_only_2016_2019 +
                                          history$never_assigned_2016_2020 == 1), "Three mutually exclusive historical groups.")
history_counts <- history[, .(municipalities = .N), by = .(is_cdmx, recipient_history)]
assignment_counts <- alloc[, .(component_rows = .N, municipalities = uniqueN(cvegeo),
                               outside_cdmx = uniqueN(cvegeo[cve_ent != "09"]),
                               nominal_mxn = sum(amount_nominal)), by = year]
annual_export <- merge(CJ(cvegeo = history$cvegeo, year = 2016:2020), assignment,
                       by = c("cvegeo", "year"), all.x = TRUE)
annual_export[, allocation_listed := !is.na(assigned_nominal_mxn)]
annual_export[allocation_listed == FALSE, `:=`(assigned_nominal_mxn = 0, allocation_component_rows = 0L)]
annual_export <- merge(annual_export, history, by = "cvegeo", all.x = TRUE)
annual_export[, annual_assignment_indicator := as.integer(allocation_listed)]
setorder(annual_export, cvegeo, year)
execution <- alloc[year == 2020L, .(
  cvegeo, year, amount_convened_nominal_mxn = amount_nominal,
  amount_modified_nominal_mxn = amount_modified, amount_committed_nominal_mxn = amount_committed,
  amount_accrued_nominal_mxn = amount_accrued, amount_paid_nominal_mxn = amount_paid,
  required_coparticipation_nominal_mxn = coparticipation_required_nominal,
  required_coparticipation_is_observed_execution = FALSE,
  source_filename = basename(source_document)
)]
write_public(annual_export, "fortaseg_assignments_2016_2020")
write_public(history, "fortaseg_municipality_history")
write_public(execution, "fortaseg_execution_2020")
write_audit(assignment_counts, "assignment_year_counts")
write_audit(history_counts, "recipient_history_counts")

# Rebuild the supplied municipal extract and annual aggregation independently.
check("complete_event_id_unique", !anyDuplicated(all_events$id) && !anyNA(all_events$id), "No repeated event IDs.")
check("municipal_event_id_unique", !anyDuplicated(municipal$id) && !anyNA(municipal$id), "No repeated municipal event IDs.")
check("supplied_annual_key_unique", !anyDuplicated(supplied[, .(adm_1, adm_2, year)]), "Textual ADM1-ADM2-year grain is unique.")
check("same_event_schema", identical(names(all_events), names(municipal)), "Both event extracts have the same columns.")
expected_ids <- all_events[!is.na(adm_2) & where_prec %in% 1:3, id]
check("municipal_filter_exact_ids", setequal(expected_ids, municipal$id), "Municipal selection is nonmissing ADM2 and spatial precision 1, 2 or 3.")
matched_original <- all_events[match(municipal$id, id)]
same_fields <- vapply(names(municipal), function(v) identical(municipal[[v]], matched_original[[v]]), logical(1))
check("municipal_rows_unchanged", all(same_fields), paste("Every field compared by event ID; differing:", paste(names(same_fields)[!same_fields], collapse = ", ")))
check("death_components_identity", all(all_events$best == all_events$deaths_a + all_events$deaths_b +
                                          all_events$deaths_civilians + all_events$deaths_unknown), "Best equals the four reported death components.")
check("death_counts_nonnegative", all(all_events$low >= 0 & all_events$best >= 0 & all_events$high >= 0),
      "Counts stay nonnegative. Do not impose ordered low/best/high: GED codebook26.1 pp21,25 documents separate spatial splitting and deductions from aggregate events.")
write_audit(all_events[low > best | best > high, .(id, year, event_clarity, date_prec, where_prec,
  adm_1, adm_2, best, low, high)], "nonordered_death_estimates_preserved")
check("violence_types_valid", all(all_events$type_of_violence %in% 1:3), "UCDP types 1, 2, 3 retained separately.")
check("country_mexico", all(all_events$country == "Mexico" & all_events$country_id == 70), "All event rows identify Mexico.")
rebuilt <- municipal[, .(eventos = .N, muertes = sum(best), muertes_min = sum(low),
                         muertes_max = sum(high), eventos_precision_2 = sum(where_prec == 2L)),
                     by = .(adm_1, adm_2, year)]
setkey(rebuilt, adm_1, adm_2, year); setkey(supplied, adm_1, adm_2, year)
check("annual_aggregation_exact", identical(names(rebuilt), names(supplied)) &&
        isTRUE(all.equal(as.data.frame(rebuilt), as.data.frame(supplied), tolerance = 0, check.attributes = FALSE)),
      "All five annual event/death/precision counts reconstructed from the municipal events.")
all_events[, `:=`(included_municipal = id %in% municipal$id, period = period_of(year),
                 state_key = state_key(adm_1), municipality_key = key(adm_2))]
municipal[, `:=`(state_key = state_key(adm_1), municipality_key = key(adm_2))]
coverage <- all_events[, .(events = .N, deaths_best = sum(best), deaths_low = sum(low), deaths_high = sum(high)),
                      by = .(year, period, included_municipal, type_of_violence, where_prec)]
write_audit(coverage, "coverage_year_type_precision")
write_audit(all_events[, .(events = .N, deaths_best = sum(best)),
                       by = .(period, included_municipal, where_prec)], "coverage_period")
write_audit(all_events[, .(events = .N, deaths_best = sum(best)),
                       by = .(year, active_year, code_status, event_clarity, date_prec)], "event_coding_year")
write_audit(all_events[, .(events = .N, deaths_best = sum(best), dates_in_year = all(
  as.integer(format(date_start, "%Y")) == year & as.integer(format(date_end, "%Y")) == year)),
  by = .(year, start_month = format(date_start, "%m"))], "date_coverage")
write_audit(rebuilt, "supplied_annual_reconstructed")

# Catalogue matching never uses events, deaths, beneficiary status, or a fuzzy
# nearest-name score. Ambiguous state/name pairs and cross-state conflicts remain
# unresolved. Extra historical/typographic aliases are explicitly provisional.
geo[, `:=`(state_key = state_key(state_name), municipality_key = key(municipality_name))]
geo_candidates <- geo[, .(n_candidates = .N, candidates = paste(sort(cvegeo), collapse = ";"),
                         exact_cvegeo = if (.N == 1L) cvegeo else NA_character_),
                     by = .(state_key, municipality_key)]
dictionary <- municipal[, .(events = .N, deaths_best = sum(best)),
                        by = .(adm_1, adm_2, state_key, municipality_key)]
dictionary <- merge(dictionary, geo_candidates, by = c("state_key", "municipality_key"), all.x = TRUE)
dictionary[, `:=`(cvegeo_strict = exact_cvegeo, cvegeo_candidate = exact_cvegeo,
                 mapping_status = fifelse(!is.na(exact_cvegeo), "normalized_exact_unique",
                                           fifelse(!is.na(n_candidates) & n_candidates > 1, "ambiguous_catalogue_name", "unmatched")))]
aliases <- data.table(
  adm_1 = c("Guanajuato", "Guanajuato", "Quintana Roo", "Sonora", "Chihuahua", "Tamaulipas",
            "Chiapas", "Chihuahua", "Oaxaca", "Veracruz", "Guerrero", "México", "Oaxaca",
            "Puebla", "Sonora", "Chiapas", "Chihuahua", "Guerrero", "Michoacán", "Michoacán", "Tlaxcala", "Veracruz"),
  adm_2 = c("Silao", "Dolores Hidalgo", "Solidaridad", "Magdalena de Kino", "Temósachi", "Abasalo",
            "Cintalapa", "Batopilas", "Villa de Tututepec de Melchor Ocampo", "Medellín", "Apaxtla",
            "San Francisco Coacalco", "Miahuatlán de Porfirio Díaz", "Santa María Coronango",
            "Rosario de Tesopaco", "Metapa de Dominguez", "Villa Lopez", "Florencio Villareal",
            "Ecuanuredo", "Villa Madero", "Papalotla", "Hidalgotitlánal"),
  target = c("11037", "11014", "23008", "26036", "08063", "28001", "07017", "08008", "20334",
             "30105", "12006", "15020", "20059", "21034", "26051", "07055", "08039", "12030", "16030", "16049", "29041", "30070")
)
aliases[, `:=`(state_key = state_key(adm_1), municipality_key = key(adm_2),
              evidence = c(rep("Existing FORTASEG cleaner 03 explicit alias", 3),
                           rep("Candidate historical/typographic alias; external-source review pending", .N - 3)),
              eligible_strict = seq_len(.N) <= 3)]
check("alias_targets_exist", all(aliases$target %in% geo$cvegeo), "Every candidate target is an existing INEGI key.")
for (j in seq_len(nrow(aliases))) {
  w <- which(dictionary$state_key == aliases$state_key[j] & dictionary$municipality_key == aliases$municipality_key[j])
  stopifnot(length(w) == 1L, is.na(dictionary$cvegeo_candidate[w]))
  dictionary[w, `:=`(cvegeo_candidate = aliases$target[j],
                     mapping_status = if (aliases$eligible_strict[j]) "documented_pipeline_alias" else "provisional_alias")]
  if (aliases$eligible_strict[j]) dictionary[w, cvegeo_strict := aliases$target[j]]
}
check("map_dictionary_unique", !anyDuplicated(dictionary[, .(adm_1, adm_2)]), "No event can expand through the map.")
events_joined <- merge(municipal, dictionary[, .(adm_1, adm_2, cvegeo_strict, cvegeo_candidate, mapping_status)],
                       by = c("adm_1", "adm_2"), all.x = TRUE, sort = FALSE)
check("event_join_cardinality", nrow(events_joined) == nrow(municipal) && !anyDuplicated(events_joined$id),
      "Event-to-catalogue map preserves exactly one row per event.")
write_audit(dictionary, "municipality_name_map")
write_audit(aliases, "explicit_alias_registry")
write_audit(events_joined[is.na(cvegeo_strict), .(id, year, adm_1, adm_2, where_prec, where_coordinates,
  latitude, longitude, best, low, high, cvegeo_candidate, mapping_status)], "unresolved_event_locations")
write_audit(events_joined[, .(events = .N, deaths_best = sum(best)), by = .(year, mapping_status)], "mapping_coverage_year")

group_outputs <- list(); period_outputs <- list(); cells_outputs <- list(); unallocated_outputs <- list()
for (mapping in c("strict", "candidate")) {
  field <- paste0("cvegeo_", mapping)
  mapped <- events_joined[!is.na(get(field)), .(cvegeo = get(field), year, type_of_violence, where_prec, best, low, high)]
  assigned_ids <- events_joined[!is.na(get(field)), id]
  lost <- all_events[!id %in% assigned_ids,
    .(events_not_allocated_municipally = .N, deaths_not_allocated_municipally = sum(best)),
    by = .(year, state_key)]
  lost <- merge(lost, unique(geo[, .(state_key, cve_ent)]), by = "state_key", all.x = TRUE)
  lost[, mapping_definition := mapping]
  unallocated_outputs[[mapping]] <- lost
  cell <- mapped[, .(events_recorded = .N, deaths_best_recorded = sum(best), deaths_low_recorded = sum(low),
                    deaths_high_recorded = sum(high), events_precision_1 = sum(where_prec == 1L),
                    events_precision_2 = sum(where_prec == 2L), events_precision_3 = sum(where_prec == 3L),
                    events_type_1 = sum(type_of_violence == 1L), events_type_2 = sum(type_of_violence == 2L),
                    events_type_3 = sum(type_of_violence == 3L),
                    deaths_type_1 = sum(best[type_of_violence == 1L]), deaths_type_2 = sum(best[type_of_violence == 2L]),
                    deaths_type_3 = sum(best[type_of_violence == 3L])), by = .(cvegeo, year)]
  check(paste0(mapping, "_mapped_totals"), sum(cell$events_recorded) == nrow(mapped) &&
          sum(cell$deaths_best_recorded) == sum(mapped$best), "Collapse preserves events and deaths after name harmonization.")
  grid <- merge(CJ(cvegeo = history$cvegeo, year = 2007:2025), cell, by = c("cvegeo", "year"), all.x = TRUE)
  grid[, has_matched_event_row := !is.na(events_recorded)]
  count_fields <- setdiff(names(cell), c("cvegeo", "year"))
  for (v in count_fields) set(grid, which(is.na(grid[[v]])), v, 0)
  grid <- merge(grid, history, by = "cvegeo", all.x = TRUE)
  grid <- merge(grid, lost[!is.na(cve_ent), .(year, cve_ent,
    state_year_events_not_allocated_municipally = events_not_allocated_municipally,
    state_year_deaths_not_allocated_municipally = deaths_not_allocated_municipally)],
    by = c("year", "cve_ent"), all.x = TRUE)
  for (v in c("state_year_events_not_allocated_municipally", "state_year_deaths_not_allocated_municipally")) {
    set(grid, which(is.na(grid[[v]])), v, 0)
  }
  grid[, `:=`(mapping_definition = mapping, period = period_of(year),
              zero_interpretation = "no_matched_UCDP_event_in_supplied_extract_not_verified_zero_violence")]
  check(paste0(mapping, "_grid_balance"), nrow(grid) == nrow(history) * 19L &&
          !anyDuplicated(grid[, .(cvegeo, year)]), "Fixed current-catalogue grid 2007-2025; not a reconstructed historical boundary panel.")
  cells_outputs[[mapping]] <- grid
  for (exclude_cdmx in c(TRUE, FALSE)) {
    chosen <- grid[!exclude_cdmx | !is_cdmx]
    for (grouping in c("ever_vs_never", "history_three_groups")) {
      chosen[, comparison_group := if (grouping == "ever_vs_never")
        fifelse(ever_assigned_2016_2020, "ever_assigned_2016_2020", "never_assigned_2016_2020") else recipient_history]
      common_fields <- c("events_recorded", "deaths_best_recorded", "deaths_low_recorded", "deaths_high_recorded",
                         "events_type_1", "events_type_2", "events_type_3", "deaths_type_1", "deaths_type_2", "deaths_type_3")
      annual <- chosen[, c(list(municipalities = .N, municipalities_with_event_row = sum(has_matched_event_row),
                               municipalities_with_positive_deaths = sum(deaths_best_recorded > 0)),
                          lapply(.SD, sum)), by = .(year, comparison_group), .SDcols = common_fields]
      annual[, `:=`(mapping_definition = mapping, grouping = grouping, excludes_cdmx = exclude_cdmx,
                    mean_events_fixed_catalogue = events_recorded / municipalities,
                    mean_deaths_fixed_catalogue = deaths_best_recorded / municipalities,
                    mean_deaths_observed_event_cells = fifelse(municipalities_with_event_row > 0,
                      deaths_best_recorded / municipalities_with_event_row, NA_real_))]
      group_outputs[[length(group_outputs) + 1L]] <- annual
      periods <- chosen[year >= 2011L, c(list(municipalities = uniqueN(cvegeo), years = uniqueN(year),
                                             municipality_years = .N, observed_event_cells = sum(has_matched_event_row)),
                                        lapply(.SD, sum)), by = .(period, comparison_group), .SDcols = common_fields]
      periods[, `:=`(mapping_definition = mapping, grouping = grouping, excludes_cdmx = exclude_cdmx,
                     mean_events_per_municipality_year = events_recorded / municipality_years,
                     mean_deaths_per_municipality_year = deaths_best_recorded / municipality_years,
                     mean_deaths_observed_event_cells = deaths_best_recorded / observed_event_cells)]
      period_outputs[[length(period_outputs) + 1L]] <- periods
    }
  }
}
write_audit(rbindlist(cells_outputs), "municipality_year_grid_2007_2025")
write_audit(rbindlist(unallocated_outputs), "unallocated_state_year")
write_audit(rbindlist(group_outputs), "descriptive_group_year")
write_audit(rbindlist(period_outputs), "descriptive_five_year_periods")

# User-supplied image 2 (also image 3) reports these nine rounded labels. The
# image omits the pre-period endpoints, so compare both requested 2011-2015 and
# the alternative implied by its annual series, 2007-2015. Do not change maps to
# fit the labels, and do not recompute Wilcoxon tests or select the top-20 cases.
graph_labels <- data.table(
  metric = rep(c("events", "deaths", "any_event_percent"), each = 3L),
  graph_period = rep(c("pre", "during", "post"), 3L),
  reported_value = c(1.74, 1.94, 7.13, 5.65, 6.65, 10.42, 16.6, 26.3, 30.5),
  reported_decimal_places = c(rep(2L, 6L), rep(1L, 3L)),
  source_artifact = "User-provided 2-Photo-2.jpg; duplicate 3-Photo-3.jpg",
  transcription_method = "Manual visual transcription of printed labels, not fitted targets"
)
graph_comparisons <- list()
for (mapping in names(cells_outputs)) {
  for (pre_start in c(2007L, 2011L)) {
    selected <- cells_outputs[[mapping]][year >= pre_start & !is_cdmx & ever_assigned_2016_2020]
    selected[, graph_period := fcase(year <= 2015L, "pre", year <= 2020L, "during", default = "post")]
    values <- selected[, .(events = mean(events_recorded), deaths = mean(deaths_best_recorded),
                          any_event_percent = 100 * mean(events_recorded > 0),
                          municipalities = uniqueN(cvegeo), years = uniqueN(year)), by = graph_period]
    values <- melt(values, id.vars = c("graph_period", "municipalities", "years"),
                   variable.name = "metric", value.name = "reconstructed_value")
    values <- merge(values, graph_labels, by = c("metric", "graph_period"), all.x = TRUE)
    values[, `:=`(mapping_definition = mapping, pre_period_start = pre_start,
                   difference_from_printed = reconstructed_value - reported_value,
                   matches_reported_rounding = abs(reconstructed_value - reported_value) <
                     .5 * 10^(-reported_decimal_places))]
    graph_comparisons[[length(graph_comparisons) + 1L]] <- values
  }
}
write_audit(rbindlist(graph_comparisons), "graph_mean_comparison")

source_urls <- data.table(
  source = c(paste0("DOF_FORTASEG_", 2016:2020), "SESNSP_2020_Anexo_A", "UCDP_GED_codebook_26_1", "INEGI_WSCatGeo"),
  url = c(paste0("https://sidof.segob.gob.mx/notas/docFuente/", c("5423083", "5469803", "5511476", "5550497", "5584605")),
          "https://www.gob.mx/cms/uploads/attachment/file/665396/AnexoACifrasdetalladasFORTASEG2020.xlsx",
          "https://ucdp.uu.se/downloads/ged/ged261.pdf", "https://www.inegi.org.mx/servicios/catalogounico.html"),
  role = c(rep("Annual legal allocation source; local archived copy used", 4),
           "Legal rule and 20% required coparticipation; local archived copy used",
           "Convened and financial-stage amounts; local workbook used",
           "Definitions only; supplied CSV extraction/version not authenticated against official bulk release",
           "Public geographic identifiers; repository WSCatGeo retrieval dated 2026-05-31")
)
write_public(source_urls, "public_sources")
sha_after <- vapply(paths, function(x) digest(file = x, algo = "sha256"), character(1))
check("inputs_unchanged", identical(sha_before, sha_after), "All six input files retain their pre-audit SHA256.")
write_audit(checks, "validation_checks")
manifest <- data.table(input = names(paths), path = unname(paths), sha256_before = unname(sha_before), sha256_after = unname(sha_after))
write_audit(manifest, "input_manifest")
summary <- list(
  complete_events = nrow(all_events), municipal_events = nrow(municipal), supplied_annual_rows = nrow(supplied),
  complete_best_deaths = sum(all_events$best), municipal_best_deaths = sum(municipal$best),
  omitted_events = nrow(all_events) - nrow(municipal), omitted_best_deaths = sum(all_events$best) - sum(municipal$best),
  omitted_best_death_share = 1 - sum(municipal$best) / sum(all_events$best),
  municipal_zero_best_death_events = sum(municipal$best == 0), annual_zero_death_rows = sum(supplied$muertes == 0),
  nonordered_death_estimate_events = all_events[low > best | best > high, .N],
  annual_zero_event_rows = sum(supplied$eventos == 0), years = range(all_events$year),
  catalogue_municipalities = nrow(history), ever_assigned = sum(history$ever_assigned_2016_2020),
  ever_assigned_outside_cdmx = sum(history$ever_assigned_2016_2020 & !history$is_cdmx),
  assigned_2020 = sum(history$assigned_2020), assigned_2020_outside_cdmx = sum(history$assigned_2020 & !history$is_cdmx),
  past_only = sum(history$past_only_2016_2019), checks = nrow(checks), passed = sum(checks$passed),
  code_sha256 = digest(file = file.path(root, "Codigo/04_analysis/74_coauthor_ucdp_data_audit.R"), algo = "sha256"),
  generated_utc = format(Sys.time(), tz = "UTC", usetz = TRUE)
)
write_json(summary, file.path(out_dir, "summary.json"), pretty = TRUE, auto_unbox = TRUE)
readme <- c(
  "# Public FORTASEG join extracts — 2026-10-26", "",
  "Generated by Codigo/04_analysis/74_coauthor_ucdp_data_audit.R. No files have been sent or published.", "",
  "- fortaseg_assignments_2016_2020: 2,478 catalogue identifiers × five years, unique cvegeo/year. Allocation components are summed first; no duplicate join rows.",
  "- fortaseg_municipality_history: one row per catalogue identifier, mutually exclusive assigned_2020/past_only_2016_2019/never_assigned_2016_2020.",
  "- fortaseg_execution_2020: 286 beneficiary rows, separate convened/modified/committed/accrued/paid concepts. These are not interchangeable and are not proof of cash ministracion to the municipality.",
  "- public_sources: public primary-source links. Local analysis uses the archived files, not a claim of fresh availability at those URLs.", "",
  "Read cvegeo as character(5), cve_ent as character(2), cve_mun as character(3), and year as integer. Parquet preserves these types; spreadsheet import of CSV may discard leading zeros.",
  "All monetary columns are nominal Mexican pesos. No denominators, deflation or winsorization is applied. The 2016 amount includes the principal allocation and the legal complement associated with pending SUBSEMUN 2015 commitments.",
  "The 2020 amount is convened federal allocation, not observed cash receipts. Required municipal coparticipation is 20% of allocation by rule; it is not observed municipal execution. Do not add execution-stage columns together.",
  "Zero assigned_nominal_mxn means no entry in the complete annual allocation roster for this catalogue identifier. It does not prove that the municipality existed in every historical year. No spending or violence missingness was converted to zero in this export.",
  "The crosswalk has 2020 census attributes and names/identifiers downloaded from INEGI WSCatGeo in May 2026. It is not a historical-boundary crosswalk. Do not infer a historical split/merge or reassign events to a parent municipality from names alone.",
  "Counts: 370 ever beneficiaries (354 excluding CDMX), 286 active in 2020 (270 excluding CDMX), 84 past-only, 2,108 never in the 2,478-row catalogue. These are public roster counts, not outcome-complete estimation samples.",
  "Join at municipality-year only after asserting uniqueness on the assignment side. For event/month data this is a many-to-one join; retain event IDs and verify the left row count. Do not equate ever-treated with assigned_2020 or classify past-only municipalities as never-treated.",
  "Allocation-history indicators use the entire 2016–2020 window; they are descriptive group definitions, not pre-2016 random assignment or a validated control strategy.",
  "UCDP audit outputs are separate under Datos/processed/diagnostics/coauthor_ucdp_2026_10_26. In particular, a current-catalogue zero-filled UCDP grid means no matched event record, not verified absence of violence."
)
writeLines(readme, file.path(export_dir, "README.md"))
period_cover <- all_events[, .(events = .N, deaths_best = sum(best)), by = .(period, included_municipal)]
period_cover <- dcast(period_cover, period ~ included_municipal, value.var = c("events", "deaths_best"), fill = 0)
period_cover[, retained_death_percent := 100 * deaths_best_TRUE / (deaths_best_TRUE + deaths_best_FALSE)]
pc <- period_cover[period %in% c("2011-2015", "2016-2020", "2021-2025")][order(period)]
map_stats <- dictionary[, .(labels = .N, events = sum(events), deaths_best = sum(deaths_best)), by = mapping_status]
note <- c(
  "# UCDP/FORTASEG reconstruction audit — 2026-10-26", "",
  "This is descriptive data validation. It neither estimates the effect of abolition nor chooses a comparison group based on outcomes. Run `Rscript Codigo/04_analysis/74_coauthor_ucdp_data_audit.R` from the project root.", "",
  sprintf("The supplied complete file contains %s unique events and %s best-estimate deaths (1989–2025). The municipal file contains %s events and %s deaths. The %s-row annual file is exactly reproduced by grouping those events; it is not an initially balanced panel.",
          nrow(all_events), sum(all_events$best), nrow(municipal), sum(municipal$best), nrow(supplied)), "",
  "The municipal filter is exactly: nonmissing ADM2 and where_prec in {1,2,3}. It omits 1,314 events but 93,022 deaths (62.4%). Most omitted deaths occur in state-level aggregates. Do not assign those aggregates to municipalities by their centroid, and do not interpret absent municipal rows as verified zero violence.", "",
  "| Period | Events retained | Deaths retained | Deaths omitted | Deaths retained, % |",
  "|---|---:|---:|---:|---:|",
  sprintf("| %s | %s | %s | %s | %.2f |", pc$period, pc$events_TRUE, pc$deaths_best_TRUE, pc$deaths_best_FALSE, pc$retained_death_percent), "",
  "The 2007–2025 grid fixes the present 2,478-ID INEGI catalogue. It is balanced by construction, not evidence of constant historical boundaries or constant reporting. All count zeroes added in that grid mean no matched UCDP event in the supplied extract; the row flag and unallocated-state/year counts are retained. Original event rows with best=0 remain events, not absent observations.", "",
  "The UCDP codebook defines type 1 as state-based, type 2 as non-state and type 3 as one-sided organized violence. Spatial precision 1 is an exact location, precision 2 an area within 25 km of a known point, and precision 3 an ADM2 representative point. These categories do not measure all homicides or all political violence. In this Mexican extract 2007–2025 has types 2/3, with no type 1 records.", "",
  sprintf("Low/best/high are reported estimates, not statistical confidence limits. The codebook documents independently distributed spatial totals and deductions from aggregate events (pp. 21, 25). The %s nonordered records are preserved and separately listed; %s are aggregate clarity 2 records and %s clarity 1. No fatality figure is replaced, sorted or truncated.",
          all_events[low > best | best > high, .N],
          all_events[(low > best | best > high) & event_clarity == 2L, .N],
          all_events[(low > best | best > high) & event_clarity == 1L, .N]), "",
  "Definitions source: [UCDP GED Codebook 26.1](https://ucdp.uu.se/downloads/ged/ged261.pdf). The coauthor's image caption declares GED 26.1. This audit does not authenticate the supplied CSV against that official release. A live 26.1 API check on 2026-10-26 returned HTTP 401. Extraction code remains a provenance gap; a separate PRIO conflict workbook does not establish the GED event version.", "",
  "Municipal matching is state-qualified, deterministic and preserves one row per event. The strict map uses unique normalized names and the three historical aliases already documented in cleaner 03. Other aliases are candidate-only and separately flagged; no fuzzy distance or beneficiary status is used.", "",
  "| Mapping status | Labels | Events | Best deaths |", "|---|---:|---:|---:|",
  sprintf("| %s | %s | %s | %s |", map_stats$mapping_status, map_stats$labels, map_stats$events, map_stats$deaths_best), "",
  "San Pedro Mixtepec (two Oaxaca catalogue entries), Manzanillo labelled Jalisco, and Rio Bravo labelled Veracruz remain unresolved. Candidate aliases are not a completed historical-geography validation. Neither map reallocates a new municipality to its historical parent.", "",
  "Descriptive summaries show all years and the requested illustrative windows 2011–2015, 2016–2020, 2021–2025. The tables distinguish a fixed catalogue denominator from observed-event-cell averages. They provide both the 354 ever-beneficiaries outside CDMX and the 270 assigned in 2020, with 84 past-only municipalities separate from 2,108 never recipients.", "",
  "Visual comparison with the coauthor's image 2 (duplicated as image 3) reproduces all six printed event/death means under the strict map when the pre-period is 2007–2015, not 2011–2015. The reconstructed percentages with any event are 16.541%, 26.271%, 30.565%, while the image prints 16.6%, 26.3%, 30.5%. The first and last do not exactly reproduce the printed rounding. See graph_mean_comparison.csv for both windows and both maps. The image's code is still needed to resolve those small differences and confirm the inferred pre-window. No mapping was modified to fit the picture; Wilcoxon p-values, Holm adjustments, fitted lines and the post-selected top-20 sample are not re-estimated or certified here.", "",
  "Public allocation exports and a dictionary are in `output/coauthor_2026_10_26/`. The source allocation cache contains 76 legitimate double-component municipality-years in 2016; summing components yields 1,446 unique positive municipality-years and exactly reproduces existing panel totals. The 2020 convened amount is an allocation concept; paid/exercised/ministracion are not interchangeable.", "",
  sprintf("Validation: %s/%s checks passed. All six input SHA256 values are unchanged. See validation_checks.csv, input_manifest.csv and summary.json.", sum(checks$passed), nrow(checks)),
  "No earlier analysis, manuscript, figures or raw files were modified. No files have been sent or published."
)
writeLines(note, file.path(out_dir, "AUDIT_README.md"))
cat(sprintf("%s/%s checks passed. Source events=%s; municipal events=%s; deaths retained=%s/%s.\n",
            sum(checks$passed), nrow(checks), nrow(all_events), nrow(municipal), sum(municipal$best), sum(all_events$best)))
if (any(!checks$passed)) {
  print(checks[passed == FALSE])
  stop("Audit discrepancies found; inspect the new validation output before using the join.", call. = FALSE)
}
