# Audit of registry composition and capture regimes, not an estimate of capture bias.
# Run from the project root; --membership=CSV may supply several fixed samples.
source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("data.table", "arrow", "jsonlite", "digest", "ggplot2"))
args <- commandArgs(trailingOnly = TRUE)
arg <- function(key, default) {
  value <- args[startsWith(args, paste0("--", key, "="))]
  if (length(value) > 1L) stop("Repeated argument: ", key)
  if (length(value)) sub(paste0("^--", key, "="), "", value) else default
}
out <- arg("out", file.path(processed_dir, "diagnostics", "veb_comparability_2026_10_26", "capture"))
membership_path <- arg("membership", "")
dir.create(out, recursive = TRUE, showWarnings = FALSE)
source_dir <- file.path(raw_dir, "coauthor_2026_10_26/data/Datos votar entre balas")
sources <- c(registry = file.path(source_dir, "political_violence.csv"),
  original_sample = file.path(processed_dir, "models/veb_fortaseg_2026_10_26/municipality_sample_audit.csv"),
  old_panel = file.path(model_inputs_dir, "veb_fortaseg_exploratory_panel.parquet"),
  methodology_text = file.path(root, "tmp/coauthor_2026_10_26/veb_methodology.txt"),
  dictionary_text = file.path(root, "tmp/coauthor_2026_10_26/veb_dictionary.txt"))
sources <- c(sources, setNames(list.files(source_dir, pattern = "[.]pdf$", full.names = TRUE),
  paste0("documentation_pdf_", seq_along(list.files(source_dir, pattern = "[.]pdf$")))))
if (nzchar(membership_path)) sources <- c(sources, selected_samples = membership_path)
stopifnot(all(file.exists(sources)))
before <- vapply(sources, function(p) digest::digest(file = p, algo = "sha256"), character(1))
checks <- data.table(check = character(), passed = logical(), detail = character())
check <- function(name, ok, detail) {
  checks <<- rbind(checks, data.table(check = name, passed = isTRUE(ok), detail = detail))
  if (!isTRUE(ok)) stop(name, ": ", detail, call. = FALSE)
}

raw <- fread(sources[["registry"]], colClasses = "character", na.strings = c("", "NA", "#N/A"), encoding = "UTF-8")
for (v in names(raw)) raw[get(v) %in% c("", "NA", "#N/A"), (v) := NA_character_]
fields <- setdiff(names(raw), grep("^(Unnamed:|V1$)", names(raw), value = TRUE))
blank <- raw[, rowSums(!is.na(.SD)) == 0L, .SDcols = fields]
check("index_only_export_rows", nrow(raw) == 3379L && sum(blank) == 374L, "3,379 export rows; exclude 374 index-only rows.")
ev <- raw[!blank, ..fields]
check("unique_event_victim_pairs", nrow(ev) == 3005L && !anyDuplicated(ev[, .(id_evento, id_victima)]),
  "3,005 unique event-victim pairs; they are not 3,005 independent events.")
schema <- data.table(field = fields, missing_rows = vapply(ev[, ..fields], function(x) sum(is.na(x)), integer(1)),
  rows = nrow(ev))
schema[, missing_share := missing_rows / rows]
fwrite(schema, file.path(out, "schema_audit.csv"))
ev[, date := as.IDate(fecha, format = "%Y-%m-%d")]
check("occurrence_dates_valid", !anyNA(ev$date), "fecha is occurrence date; no capture/publication date is available.")
ev[, `:=`(year = as.integer(format(date, "%Y")), month = as.IDate(format(date, "%Y-%m-01")),
  cvegeo = fifelse(is.na(cve_edoINEGI) | is.na(cve_munINEGI), NA_character_,
    sprintf("%02d%03d", as.integer(cve_edoINEGI), as.integer(cve_munINEGI))))]
conflicts <- ev[, .(n_geo = uniqueN(cvegeo, na.rm = FALSE)), by = id_evento][n_geo > 1L, id_evento]
check("known_geography_exclusions", length(conflicts) == 1L && sum(is.na(ev$cvegeo)) == 1L &&
  ev[id_evento %in% conflicts, .N] == 4L, "Exclude all four rows of one geographically conflicting event and one row without municipality.")
ev[, geography_valid := !is.na(cvegeo) & !id_evento %in% conflicts]
coverage <- ev[, .(victim_event_rows = .N, events = uniqueN(id_evento),
  first_occurrence = min(date), last_occurrence = max(date),
  rows_with_invalid_geography = sum(!geography_valid)), by = year]
coverage[, primary_window := year %in% 2018:2024]
setorder(coverage, year)
fwrite(coverage, file.path(out, "source_temporal_coverage.csv"))
consistency_fields <- c("fecha", "tipo_evento", "tipo_vic", "nivel_gob", "area_gob")
consistency <- rbindlist(lapply(consistency_fields, function(v) {
  a <- ev[, .(values = uniqueN(get(v), na.rm = TRUE)), by = id_evento]
  data.table(field = v, events = nrow(a), events_with_multiple_values = sum(a$values > 1L),
    events_with_no_value = sum(a$values == 0L))
}))
check("event_date_consistency", consistency[field == "fecha", events_with_multiple_values] == 0L,
  "All victim rows within each event have the same occurrence date.")
check("source_event_multilabel", consistency[field == "tipo_evento", events_with_multiple_values] == 64L,
  "64 events have several event-type labels across victim rows; use unions, never sum type counts.")
fwrite(consistency, file.path(out, "event_field_consistency.csv"))

types <- c("Amenaza", "Asesinato", "Ataque armado", "Atentado", "Desaparición", "Secuestro")
check("event_type_vocabulary", all(is.na(ev$tipo_evento) | ev$tipo_evento %in% types) && sum(is.na(ev$tipo_evento)) == 1L,
  "All nonmissing event types match the six documented categories; one record lacks event type and remains in the all-events count.")
type_flags <- paste0("type_", c("threat", "murder", "armed_attack", "attempt", "disappearance", "kidnapping"))
for (i in seq_along(types)) ev[, (type_flags[[i]]) := tipo_evento %in% types[[i]]]
category_fields <- c("cat_puesto1", "cat_puesto2", "cat_puesto3")
any_category <- function(values) rowSums(as.matrix(ev[, lapply(.SD, function(x) x %in% values), .SDcols = category_fields])) > 0L
ev[, `:=`(all_political_events = TRUE,
  all_severe_legacy = tipo_evento %in% c("Asesinato", "Atentado"),
  all_murders = tipo_evento %in% "Asesinato",
  registry_lethal = tipo_evento %in% c("Asesinato", "Ataque armado"),
  registry_severe = tipo_evento %in% c("Asesinato", "Atentado", "Ataque armado"),
  role_current_mayor = any_category("Alcalde(sa)"),
  role_candidate = any_category(c("Candidato(a)", "Pre-candidato(a)")),
  role_official = any_category(c("Funcionario(a)", "Funcionario")),
  role_security = area_gob %in% "Seguridad (e.g. policías; fuerzas del orden)",
  role_authority = tipo_vic %in% "Autoridad", role_party = tipo_vic %in% "Partido",
  role_installation = tipo_vic %in% "Instalación",
  primary_mayor = cat_puesto1 %in% "Alcalde(sa)")]
ev[, `:=`(mayor_attacks = primary_mayor & all_severe_legacy, mayor_murders = primary_mayor & all_murders,
  mayor_attacks_any_category = role_current_mayor & all_severe_legacy)]
outcomes <- c("all_political_events", "all_severe_legacy", "all_murders", "registry_lethal", "registry_severe",
  "mayor_attacks", "mayor_murders", "mayor_attacks_any_category")
role_flags <- grep("^role_", names(ev), value = TRUE)
flags <- c(outcomes, type_flags, role_flags)
located <- ev[geography_valid == TRUE & year %in% 2018:2024]
events <- located[, lapply(.SD, any), by = .(id_evento, cvegeo, date, month, year), .SDcols = flags]
check("one_event_row_after_union", !anyDuplicated(events$id_evento), "Each located event appears once; indicators use any qualifying victim row.")
check("nested_count_definitions", all(events$all_murders <= events$registry_lethal) &&
  all(events$registry_lethal <= events$registry_severe) && all(events$all_severe_legacy <= events$registry_severe),
  "The lethal union and legacy severe subset are nested within the full severe union.")

meta <- fread(sources[["original_sample"]], colClasses = c(cvegeo = "character", cve_ent = "character"))
check("fixed_project_catalogue", nrow(meta) == 2478L && !anyDuplicated(meta$cvegeo) && all(events$cvegeo %in% meta$cvegeo),
  "All located events join to the fixed 2,478-municipality project catalogue.")
original <- meta[included_fe == TRUE, .(sample_id = "original", cvegeo, treated = as.integer(treated), pair_id = NA_character_, weight = 1)]
membership <- if (nzchar(membership_path)) fread(membership_path, colClasses = c(cvegeo = "character", pair_id = "character")) else original
check("membership_schema", all(c("sample_id", "cvegeo", "treated", "weight") %in% names(membership)), "Membership explicitly supplies fixed samples and treatment groups.")
check("membership_unique", !anyDuplicated(membership[, .(sample_id, cvegeo)]) && all(membership$treated %in% 0:1) &&
  all(membership$weight == 1) && !anyNA(membership$cvegeo), "One included row per municipality-sample; these diagnostics require unit municipality weights.")
check("membership_predefined", all(membership$cvegeo %in% original$cvegeo) &&
  all(merge(membership, original[, .(cvegeo, original_treated = treated)], by = "cvegeo")$treated ==
    merge(membership, original[, .(cvegeo, original_treated = treated)], by = "cvegeo")$original_treated),
  "All requested samples are subsets of the original baseline-defined sample, with identical treatment labels.")
if (!"original" %in% membership$sample_id) membership <- rbindlist(list(membership, original), fill = TRUE)
denom <- membership[, .(municipalities = .N), by = .(sample_id, treated)]
check("two_groups_per_sample", all(denom[, .N, by = sample_id]$N == 2L), "Every sample has treated and comparison municipalities.")
fwrite(denom, file.path(out, "sample_denominators.csv"))

annual_mun <- merge(CJ(cvegeo = meta$cvegeo, year = 2018:2024),
  events[, lapply(.SD, sum), by = .(cvegeo, year), .SDcols = outcomes], by = c("cvegeo", "year"), all.x = TRUE)
annual_mun[, registry_no_matching_event := is.na(all_political_events)]
for (v in outcomes) annual_mun[is.na(get(v)), (v) := 0L]
annual_mun[, outcome_unit := "recorded_events_per_municipality_year"]
check("balanced_annual_grid", nrow(annual_mun) == 2478L * 7L && !anyDuplicated(annual_mun[, .(cvegeo, year)]),
  "Full fixed catalogue, 2018–2024; zero means no matching record under the coverage assumption.")
old <- as.data.table(arrow::read_parquet(sources[["old_panel"]]))[year %in% 2018:2024]
old[, cvegeo := std_cvegeo_from_any(cvegeo)]
old_outcomes <- c("all_political_events", "mayor_attacks", "mayor_murders", "mayor_attacks_any_category")
reconcile <- merge(annual_mun[, c("cvegeo", "year", old_outcomes), with = FALSE],
  old[, c("cvegeo", "year", old_outcomes), with = FALSE], by = c("cvegeo", "year"), suffixes = c("_new", "_old"))
check("legacy_panel_exact_reconciliation", nrow(reconcile) == nrow(annual_mun) && all(vapply(old_outcomes,
  function(v) all(reconcile[[paste0(v, "_new")]] == reconcile[[paste0(v, "_old")]]), logical(1))),
  "Every municipality-year matches the four existing outcomes exactly; existing panel is not changed.")
fwrite(annual_mun, file.path(out, "municipality_year_capture_outcomes.csv"))

joined <- merge(events, membership[, .(sample_id, cvegeo, treated)], by = "cvegeo", allow.cartesian = TRUE)
check("no_join_multiplication_within_sample", !anyDuplicated(joined[, .(sample_id, id_evento)]),
  "Joining several predefined samples repeats events only across samples, never within a sample.")
months <- as.IDate(seq(as.Date("2018-01-01"), as.Date("2024-12-01"), by = "month"))
monthly <- merge(denom[, .(month = months), by = .(sample_id, treated, municipalities)],
  joined[, lapply(.SD, sum), by = .(sample_id, treated, month), .SDcols = flags],
  by = c("sample_id", "treated", "month"), all.x = TRUE)
for (v in flags) monthly[is.na(get(v)), (v) := 0L]
monthly[, year := as.integer(format(month, "%Y"))]
annual <- monthly[, lapply(.SD, sum), by = .(sample_id, treated, municipalities, year), .SDcols = flags]
monthly_long <- melt(monthly, id.vars = c("sample_id", "treated", "municipalities", "month", "year"),
  measure.vars = outcomes, variable.name = "outcome", value.name = "events", variable.factor = FALSE)
annual_long <- melt(annual, id.vars = c("sample_id", "treated", "municipalities", "year"),
  measure.vars = outcomes, variable.name = "outcome", value.name = "events", variable.factor = FALSE)
monthly_long[, events_per_100_municipalities := events / municipalities * 100]
annual_long[, events_per_100_municipalities := events / municipalities * 100]
fwrite(monthly_long, file.path(out, "monthly_counts.csv"))
fwrite(annual_long, file.path(out, "annual_counts.csv"))
check("fixed_monthly_denominators", nrow(monthly) == nrow(denom) * 84L &&
  all(monthly[, uniqueN(municipalities), by = .(sample_id, treated)]$V1 == 1L), "Each group has 84 months with a fixed municipal denominator.")

composition <- melt(annual, id.vars = c("sample_id", "treated", "municipalities", "year", "all_political_events"),
  measure.vars = c(type_flags, role_flags), variable.name = "indicator", value.name = "events", variable.factor = FALSE)
composition[, `:=`(share_recorded_events = fifelse(all_political_events > 0, events / all_political_events, NA_real_),
  nonexclusive = TRUE)]
check("composition_valid_shares", all(is.na(composition$share_recorded_events) |
  (composition$share_recorded_events >= 0 & composition$share_recorded_events <= 1)), "Each nonexclusive event share lies in [0,1]; shares need not sum to one.")
fwrite(composition[startsWith(indicator, "type_")], file.path(out, "event_type_composition.csv"), na = "NA")
fwrite(composition[startsWith(indicator, "role_")], file.path(out, "role_composition.csv"), na = "NA")
composition_month <- melt(monthly,
  id.vars = c("sample_id", "treated", "municipalities", "month", "year", "all_political_events"),
  measure.vars = c(type_flags, role_flags), variable.name = "indicator", value.name = "events", variable.factor = FALSE)
composition_month[, `:=`(share_recorded_events = fifelse(all_political_events > 0, events / all_political_events, NA_real_),
  nonexclusive = TRUE)]
fwrite(composition_month[startsWith(indicator, "type_")], file.path(out, "monthly_event_type_composition.csv"), na = "NA")
fwrite(composition_month[startsWith(indicator, "role_")], file.path(out, "monthly_role_composition.csv"), na = "NA")
role_dictionary <- data.table(indicator = role_flags, definition = c(
  "Any cat_puesto1/2/3 equals Alcalde(sa).",
  "Any cat_puesto1/2/3 equals Candidato(a) or Pre-candidato(a); excludes ex-candidates.",
  "Any cat_puesto1/2/3 equals Funcionario(a) or Funcionario.",
  "area_gob equals the source label Seguridad (e.g. policías; fuerzas del orden).",
  "tipo_vic equals Autoridad.", "tipo_vic equals Partido.", "tipo_vic equals Instalación."),
  grain = "Event with at least one qualifying victim row; nonexclusive")
fwrite(role_dictionary, file.path(out, "role_indicator_dictionary.csv"))

missing_fields <- c("genero_vic", "tipo_vic", "cat_puesto1", "cat_puesto2", "cat_puesto3", "nivel_gob", "area_gob", "agresor")
joined_rows <- merge(located[, c("cvegeo", "year", "month", missing_fields), with = FALSE],
  membership[, .(sample_id, cvegeo, treated)], by = "cvegeo", allow.cartesian = TRUE)
missingness <- joined_rows[, c(list(victim_event_rows = .N), lapply(.SD, function(x) sum(is.na(x)))),
  by = .(sample_id, treated, year), .SDcols = missing_fields]
missingness <- melt(missingness, id.vars = c("sample_id", "treated", "year", "victim_event_rows"),
  measure.vars = missing_fields, variable.name = "field", value.name = "missing_rows", variable.factor = FALSE)
missingness[, `:=`(missing_share = missing_rows / victim_event_rows,
  optional_additional_role = field %in% c("cat_puesto2", "cat_puesto3"))]
fwrite(missingness, file.path(out, "missingness_by_year.csv"))
missing_month <- joined_rows[, c(list(victim_event_rows = .N), lapply(.SD, function(x) sum(is.na(x)))),
  by = .(sample_id, treated, year, month), .SDcols = missing_fields]
missing_month <- melt(missing_month, id.vars = c("sample_id", "treated", "year", "month", "victim_event_rows"),
  measure.vars = missing_fields, variable.name = "field", value.name = "missing_rows", variable.factor = FALSE)
missing_month[, `:=`(missing_share = missing_rows / victim_event_rows,
  optional_additional_role = field %in% c("cat_puesto2", "cat_puesto3"))]
fwrite(missing_month, file.path(out, "missingness_by_month.csv"))

contrasts <- list(pre_vs_2021 = list(2018:2020, 2021L), pre_vs_monthly = list(2018:2020, 2022:2024),
  year2021_vs_monthly = list(2021L, 2022:2024), monitoring_boundary = list(2021L, 2022L),
  search_boundary = list(2022L, 2023:2024))
periods <- rbindlist(lapply(names(contrasts), function(nm) {
  z <- contrasts[[nm]]
  before_group <- annual_long[year %in% z[[1]], .(before_events = sum(events), before_years = uniqueN(year),
    before_rate = sum(events) / uniqueN(year) / unique(municipalities) * 100), by = .(sample_id, treated, outcome, municipalities)]
  after_group <- annual_long[year %in% z[[2]], .(after_events = sum(events), after_years = uniqueN(year),
    after_rate = sum(events) / uniqueN(year) / unique(municipalities) * 100), by = .(sample_id, treated, outcome, municipalities)]
  a <- merge(before_group, after_group, by = c("sample_id", "treated", "outcome", "municipalities"))
  a[, `:=`(contrast = nm, before_year_list = paste(z[[1]], collapse = ","), after_year_list = paste(z[[2]], collapse = ","),
    change_rate = after_rate - before_rate, rate_ratio = fifelse(before_rate > 0, after_rate / before_rate, NA_real_))]
  a
}))
fwrite(periods, file.path(out, "period_comparisons.csv"), na = "NA")
differential <- dcast(periods, sample_id + contrast + outcome ~ treated, value.var = "change_rate")
setnames(differential, c("0", "1"), c("control_change", "treated_change"))
differential[, `:=`(difference_recorded_rate_changes = treated_change - control_change,
  unit = "recorded_events_per_100_municipalities_per_year", causal_capture_effect = FALSE)]
fwrite(differential, file.path(out, "descriptive_differential_changes.csv"))
transition <- merge(annual[year == 2021L, .(sample_id, treated, municipalities, events_2021 = all_political_events,
  security_events_2021 = role_security)], annual[year == 2022L, .(sample_id, treated,
  events_2022 = all_political_events, security_events_2022 = role_security)], by = c("sample_id", "treated"))
transition[, `:=`(event_increment = events_2022 - events_2021,
  security_increment = security_events_2022 - security_events_2021,
  security_share_2021 = fifelse(events_2021 > 0, security_events_2021 / events_2021, NA_real_),
  security_share_2022 = fifelse(events_2022 > 0, security_events_2022 / events_2022, NA_real_))]
transition[, security_share_of_recorded_increment := fifelse(event_increment > 0, security_increment / event_increment, NA_real_)]
fwrite(transition, file.path(out, "capture_transition_summary.csv"), na = "NA")

dictionary <- data.table(outcome = outcomes, definition = c(
  "Any of the six recorded political-criminal event types.",
  "Any victim row labelled Asesinato or Atentado; legacy filter, excludes armed-attack-only events.",
  "Any victim row labelled Asesinato.",
  "Any victim row labelled Asesinato or Ataque armado. Methodology defines Ataque armado as aggression resulting in deaths.",
  "Any victim row labelled Asesinato, Atentado or Ataque armado.",
  "Same row has primary category Alcalde(sa) and type Asesinato or Atentado.",
  "Same row has primary category Alcalde(sa) and type Asesinato.",
  "Same row has any category Alcalde(sa) and type Asesinato or Atentado."),
  grain = "Unique id_evento per municipality-year; unions across victim rows",
  zero_meaning = "No matching record under the coverage assumption; not proof of no violence")
fwrite(dictionary, file.path(out, "outcome_dictionary.csv"))
evidence <- data.table(topic = c("retrospective", "monthly", "search_transition", "news_bias", "two_sources", "fatal_taxonomy", "event_location"),
  local_source = c(rep("tmp/coauthor_2026_10_26/veb_methodology.txt", 6L), "tmp/coauthor_2026_10_26/veb_dictionary.txt"),
  evidence = c("In 2022, information since 2018 was collected retrospectively.",
    "From 2022, information was collected monthly; supplied methodology describes coverage through 2024.",
    "Twitter searches January 2018 to February 2023; Google News examples start March 2023, with unchanged keywords and human verification claimed by authors.",
    "Methodology acknowledges news-source bias, high-impact-event selection and reporting constraints from violence.",
    "Events verified against at least two consistent information sources; those sources are absent from CSV.",
    "Atentado is aggression without deaths; Ataque armado results in deaths; Asesinato is deprivation of life. Labels can overlap within event across victims.",
    "Geographic code identifies event occurrence municipality, not necessarily municipality governed by victim."))
evidence[, extraction_lines := c("45-50", "45-50", "127-131;159-167", "109-125", "154-157", "85-106", "187-191")]
evidence <- rbind(evidence, data.table(topic = "scope_expansion", local_source = "tmp/coauthor_2026_10_26/veb_methodology.txt",
  evidence = "Original focus on electoral violence around 2022 and retrospective election comparisons for 2018–2021 expanded to continuous political-criminal violence across the political cycle. Exact event-specific scope/version flags are unavailable.",
  extraction_lines = "13-32"))
fwrite(evidence, file.path(out, "documentary_evidence.csv"))
jsonlite::write_json(list(primary_years = 2018:2024, raw_rows = nrow(raw), index_only_rows = sum(blank),
  unique_event_victim_pairs = nrow(ev), unique_events_all_years = uniqueN(ev$id_evento),
  conflicting_event_ids = length(conflicts), missing_geography_rows = sum(is.na(ev$cvegeo)),
  excluded_geography_rows = sum(!ev$geography_valid), multi_type_events = 64L,
  available_date = "Occurrence date only", unavailable_capture_metadata = c("registration date", "publication date", "source URL", "news outlet", "capture method per event", "revision/version history"),
  event_type_shares_are_nonexclusive = TRUE, effects_of_capture_not_identified = TRUE,
  annual_panel_path = file.path(out, "municipality_year_capture_outcomes.csv"), sample_file = membership_path),
  file.path(out, "source_structure.json"), pretty = TRUE, auto_unbox = TRUE)

plot_data <- annual_long[outcome %in% c("all_political_events", "registry_lethal", "registry_severe")]
plot_data[, group := factor(treated, levels = 0:1, labels = c("Nunca asignados", "Asignados en 2020"))]
plot_data[, sample_label := factor(sample_id, levels = c("original", "matched_state", "marginal_support"),
  labels = c("Muestra original", "Pares dentro de estado", "Soporte marginal"))]
plot_data[, outcome_label := factor(outcome, levels = c("all_political_events", "registry_lethal", "registry_severe"),
  labels = c("Todos los eventos", "Asesinato o ataque armado", "Asesinato, atentado o ataque armado"))]
p <- ggplot(plot_data, aes(year, events_per_100_municipalities, color = group)) +
  geom_vline(xintercept = c(2020.5, 2021.5, 2023.17), color = "#a9b2bb", linetype = "dotted", linewidth = 0.4) +
  geom_line(linewidth = 0.65) + geom_point(size = 1.6) + facet_grid(outcome_label ~ sample_label, scales = "free_y") +
  scale_color_manual(values = c("#245c78", "#b65a35")) + scale_x_continuous(breaks = 2018:2024) +
  labs(x = NULL, y = "Eventos registrados por 100 municipios", color = NULL,
    title = "Registro de violencia y cambios de captura",
    subtitle = "Grupos y denominadores municipales fijos · categorías definidas antes de estimar",
    caption = "Líneas punteadas: retiro FORTASEG (2021), monitoreo mensual (2022), Google News (marzo 2023).\nDiagnóstico descriptivo: una ruptura no identifica el efecto de la captura ni separa violencia real de cobertura.") +
  theme_minimal(base_size = 10) + theme(legend.position = "bottom", panel.grid.minor = element_blank(),
    axis.text.x = element_text(angle = 45, hjust = 1), plot.caption = element_text(hjust = 0))
ggsave(file.path(out, "capture_rate_by_year.png"), p, width = max(8, 4 * uniqueN(membership$sample_id)), height = 8.6, dpi = 160)
composition_plot <- composition[sample_id == "original" & indicator %in% c("role_security", "role_candidate")]
composition_plot[, `:=`(group = factor(treated, levels = 0:1, labels = c("Nunca asignados", "Asignados en 2020")),
  indicator_label = factor(indicator, levels = c("role_security", "role_candidate"),
    labels = c("Víctima del área de seguridad", "Candidatura o precandidatura")))]
q <- ggplot(composition_plot, aes(year, 100 * share_recorded_events, color = group)) +
  geom_vline(xintercept = c(2021.5, 2023.17), color = "#a9b2bb", linetype = "dotted", linewidth = 0.4) +
  geom_line(linewidth = 0.7) + geom_point(size = 2) + facet_wrap(~ indicator_label) +
  scale_color_manual(values = c("#245c78", "#b65a35")) + scale_x_continuous(breaks = 2018:2024) +
  scale_y_continuous(limits = c(0, 100), breaks = seq(0, 100, 20)) +
  labs(x = NULL, y = "% de eventos registrados", color = NULL,
    title = "La composición del registro cambia entre periodos",
    subtitle = "Muestra original: 258 municipios asignados en 2020 y 1,712 nunca asignados",
    caption = "Un evento cuenta si alguna víctima pertenece a la categoría. Las categorías no son excluyentes.\nLíneas: monitoreo mensual desde 2022 y Google News desde marzo de 2023; no identifican efectos de captura.") +
  theme_minimal(base_size = 11) + theme(legend.position = "bottom", panel.grid.minor = element_blank(),
    axis.text.x = element_text(angle = 45, hjust = 1), plot.caption = element_text(hjust = 0))
ggsave(file.path(out, "capture_role_composition.png"), q, width = 10, height = 5, dpi = 160)
after <- vapply(sources, function(p) digest::digest(file = p, algo = "sha256"), character(1))
check("sources_unchanged", identical(before, after), "Source data, documentation, old panel and membership retain their SHA256 checksums.")
fwrite(checks, file.path(out, "validation_checks.csv"))
jsonlite::write_json(list(script = "Codigo/04_analysis/84_veb_capture_audit.R",
  script_sha256 = digest::digest(file = file.path(root, "Codigo/04_analysis/84_veb_capture_audit.R"), algo = "sha256"),
  sources = as.list(sources),
  sha256 = as.list(before), created_utc = format(Sys.time(), tz = "UTC", usetz = TRUE),
  arguments = args, session = capture.output(sessionInfo())), file.path(out, "manifest.json"), pretty = TRUE, auto_unbox = TRUE)
writeLines(c("AUDITORÍA DE CAPTURA VOTAR ENTRE BALAS", "",
  "Unidad: evento único por municipio de ocurrencia y año/mes, unión de las filas por víctima. Ventana principal: 2018–2024.",
  "Las muestras y sus ponderadores municipales unitarios son externos a este diagnóstico; no se eligen usando resultados VEB.",
  "Los conteos de tipos y roles son multietiqueta. No deben sumarse; sus participaciones no forman una partición.",
  "registry_lethal = Asesinato o Ataque armado. registry_severe = Asesinato, Atentado o Ataque armado.",
  "all_severe_legacy conserva Asesinato/Atentado; no confundirlo con una categoría exhaustiva de eventos letales/graves.",
  "Ceros: ausencia de registro coincidente bajo el supuesto de cobertura; no prueban ausencia de violencia.",
  "La metodología documenta reconstrucción retrospectiva desde 2018 hecha en 2022, monitoreo mensual desde 2022 y cambio Twitter→Google News desde marzo de 2023.",
  "También describe una expansión del foco electoral original a violencia política-criminal continua; no permite fechar cambios de alcance para cada evento.",
  "La selección y verificación de fuentes se describe en documentación, pero la exportación no tiene medio, URL, fecha de publicación, fecha de ingreso o versiones.",
  "No se puede estimar directamente la probabilidad de captura, el rezago ni la captura diferencial por FORTASEG con esta exportación.",
  "2018–2020 frente a 2021 evita el salto explícito a monitoreo mensual; no prueba que la reconstrucción retrospectiva sea homogénea.",
  "2022–2024 se analiza separado para exponer esa amenaza. Marzo de 2023 marca otra transición de búsqueda.",
  "Cambios observados de volumen, composición o faltantes pueden reflejar violencia real, búsqueda, selección informativa o cambios de población en riesgo; no identifican un efecto causal de captura.",
  "Incluso un aumento proporcional común de captura puede sesgar un contraste aditivo: si el registro esperado es p_t * violencia_g,t, un cambio común de p_t multiplica diferencias iniciales de niveles entre grupos. Comparar tasas de crecimiento parecidas no valida por sí solo un DiD en niveles.",
  "La ausencia de ruptura tampoco validaría la igualdad de captura. Se requieren registros de fuentes/ingreso/versiones o una validación externa homogénea.",
  "cat_puesto2/3 son categorías adicionales opcionales; sus faltantes no son automáticamente errores.",
  "Las tasas de faltantes usan blancos y tokens NA/#N/A; un campo rellenado con una categoría desconocida no equivale a información completa.",
  "2017 y 2026 se reportan sólo como cobertura del extracto; no se rellenan ni entran a las comparaciones. 2025 también queda fuera de la ventana documentada principal.",
  "Los archivos sólo contienen agregados o conteos municipio-año, no nombres ni microdatos de víctimas.",
  "", paste("Reproducir:", "Rscript Codigo/04_analysis/84_veb_capture_audit.R", paste(args, collapse = " "))),
  file.path(out, "README_capture_audit.txt"), useBytes = TRUE)
cat("Capture audit completed:", out, "\n")
print(denom)
cat("Validation checks:", nrow(checks), "passed.\n")
