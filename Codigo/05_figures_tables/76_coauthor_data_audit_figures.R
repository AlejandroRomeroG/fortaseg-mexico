# Descriptive figures only. Read outputs of audits 74/75; do not rerun either
# audit, execute downloaded code, or estimate a policy effect.
root <- normalizePath(getwd(), winslash = "/", mustWork = TRUE)
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
library(data.table)
library(ggplot2)
library(patchwork)
library(digest)
library(jsonlite)

political_dir <- file.path(root, "Datos/processed/diagnostics/coauthor_political_2026_10_26")
ucdp_dir <- file.path(root, "Datos/processed/diagnostics/coauthor_ucdp_2026_10_26")
figure_dir <- file.path(root, "output/coauthor_2026_10_26")
diagnostic_dir <- file.path(root, "Datos/processed/diagnostics/coauthor_figures_2026_10_26")
dir.create(diagnostic_dir, recursive = TRUE, showWarnings = FALSE)
dir.create(figure_dir, recursive = TRUE, showWarnings = FALSE)
inputs <- c(
  political_national = file.path(political_dir, "reconstructed_mayor_spreadsheet.csv"),
  political_history = file.path(political_dir, "annual_history_counts.csv"),
  political_scope = file.path(political_dir, "summary.json"),
  political_method_note = file.path(political_dir, "AUDIT_README.md"),
  ucdp_coverage = file.path(ucdp_dir, "coverage_year_type_precision.csv"),
  assignment_history = file.path(figure_dir, "fortaseg_municipality_history.csv")
)
stopifnot(all(file.exists(inputs)))
input_sha <- vapply(inputs, function(x) digest(file = x, algo = "sha256"), character(1))
checks <- data.table(check = character(), passed = logical(), detail = character())
verify <- function(name, predicate, detail) {
  checks <<- rbindlist(list(checks, data.table(check = name, passed = isTRUE(predicate), detail = detail)))
  if (!isTRUE(predicate)) stop(name, ": ", detail, call. = FALSE)
}
national <- fread(inputs[["political_national"]])
histories <- fread(inputs[["political_history"]])
scope <- fromJSON(inputs[["political_scope"]])
coverage <- fread(inputs[["ucdp_coverage"]])
roster <- fread(inputs[["assignment_history"]], colClasses = c(cvegeo = "character"))
method_note <- paste(readLines(inputs[["political_method_note"]], warn = FALSE), collapse = " ")
verify("methodology_note_2022", grepl("retrospective reconstruction in 2022", method_note) &&
         grepl("monthly monitoring from 2022", method_note),
       "The 2022 annotation is a documented collection change, not a treatment-date claim.")
verify("national_scope_unique", nrow(national) == 10L && !anyDuplicated(national$year) &&
         setequal(national$year, 2017:2026), "Exactly ten annual rows; no total row added as a year.")
verify("national_type_reconciliation", all(national$Asesinatos + national$Atentados == national$Total),
       "The two mutually exclusive types reproduce the requested national total.")
verify("national_scope_totals", sum(national$Total) == scope$narrow_mayor_events &&
         sum(national$Asesinatos) == scope$narrow_mayor_assassinations &&
         sum(national$Atentados) == scope$narrow_mayor_attempts,
       "The figure uses the audited cat_puesto1 mayor and Asesinato/Atentado filter only.")
verify("partial_year_endpoints", scope$first_date == "2017-12-29" && scope$last_date == "2026-07-29",
       "Endpoint years are partial in this supplied file; no annualization is applied.")
selected <- histories[scope == "mayor_primary_assassination_attempt"]
group_levels <- c("assigned_2020", "past_only_2016_2019", "never_assigned_2016_2020")
verify("history_scope_unique", !anyDuplicated(selected[, .(year, recipient_history)]) &&
         setequal(unique(selected$recipient_history), group_levels),
       "No unknown group or duplicated group-year is silently dropped.")
verify("narrow_records_equal_events", all(selected$victim_event_records == selected$unique_events),
       "Within this narrow scope victim-event rows equal events. This identity is not assumed for broader scopes.")
histories_full <- merge(CJ(year = 2017:2026, recipient_history = group_levels), selected,
                        by = c("year", "recipient_history"), all.x = TRUE)
histories_full[, group_year_present_in_audit := !is.na(victim_event_records)]
histories_full[is.na(victim_event_records), `:=`(victim_event_records = 0L, unique_events = 0L)]
history_sums <- histories_full[, .(history_total = sum(victim_event_records)), by = year]
joined_totals <- merge(national, history_sums, by = "year")
verify("history_national_reconciliation", all(joined_totals$Total == joined_totals$history_total),
       "The three plotted history groups sum to the national total separately in every year.")
group_sizes <- roster[, .(municipalities = .N), by = recipient_history]
verify("roster_history_groups", !anyDuplicated(roster$cvegeo) && setequal(group_sizes$recipient_history, group_levels),
       "Group denominators are catalogue sizes, not inferred from event-bearing municipalities.")
group_totals <- histories_full[, .(events = sum(victim_event_records)), by = recipient_history]
group_totals <- merge(group_totals, group_sizes, by = "recipient_history")
group_totals <- group_totals[match(group_levels, recipient_history)]
national_long <- melt(national, id.vars = "year", measure.vars = c("Asesinatos", "Atentados"),
                      variable.name = "event_type", value.name = "recorded_attacks")

coverage_year <- coverage[year %in% 2007:2025,
  .(all_best_deaths = sum(deaths_best),
    municipal_best_deaths = sum(deaths_best[included_municipal == TRUE])), by = year][order(year)]
coverage_year[, `:=`(unallocated_best_deaths = all_best_deaths - municipal_best_deaths,
                     retained_fraction = municipal_best_deaths / all_best_deaths)]
verify("ucdp_year_coverage", nrow(coverage_year) == 19L && !anyDuplicated(coverage_year$year) &&
         setequal(coverage_year$year, 2007:2025), "Every requested year is present; no omitted year is filled as zero.")
verify("ucdp_fraction_denominator", all(coverage_year$all_best_deaths > 0) &&
         all(coverage_year$retained_fraction >= 0 & coverage_year$retained_fraction <= 1) &&
         all(coverage_year$unallocated_best_deaths >= 0),
       "Retained fractions use the same supplied Mexico extract's best-death denominator.")
ucdp_long <- melt(coverage_year, id.vars = "year", measure.vars = c("all_best_deaths", "municipal_best_deaths"),
                  variable.name = "coverage_series", value.name = "best_deaths")

theme_audit <- function() {
  theme_minimal(base_size = 12, base_family = "sans") +
    theme(panel.grid.minor = element_blank(), panel.grid.major.x = element_blank(),
          panel.grid.major.y = element_line(colour = "#e4e7eb", linewidth = .35),
          axis.title = element_text(colour = "#283440"), axis.text = element_text(colour = "#34414e"),
          plot.title = element_text(face = "bold", size = 13, colour = "#172635"),
          plot.subtitle = element_text(size = 10.5, colour = "#4b5968", margin = margin(b = 9)),
          plot.caption = element_text(hjust = 0, size = 10, colour = "#495564", lineheight = 1.15),
          legend.position = "bottom", legend.title = element_blank(),
          legend.text = element_text(size = 10.3), legend.key.width = grid::unit(1.6, "lines"),
          plot.margin = margin(10, 14, 8, 10))
}
partial <- data.frame(xmin = c(2016.65, 2025.65), xmax = c(2017.35, 2026.35))
political_base <- function() list(
  geom_rect(data = partial, aes(xmin = xmin, xmax = xmax, ymin = -Inf, ymax = Inf),
            inherit.aes = FALSE, fill = "#eceff2", colour = NA),
  geom_vline(xintercept = 2022, colour = "#697582", linetype = "dashed", linewidth = .5),
  scale_x_continuous(breaks = 2017:2026, limits = c(2016.6, 2026.4), expand = c(0, 0)),
  scale_y_continuous(breaks = seq(0, 10, 2), limits = c(0, 11.7), expand = expansion(mult = c(.025, 0))),
  annotate("text", x = 2022.12, y = 11.1, label = "Monthly collection from 2022", hjust = 0,
           size = 3.3, colour = "#53606e"))
type_colours <- c(Asesinatos = "#9f2838", Atentados = "#24618c")
type_shapes <- c(Asesinatos = 16, Atentados = 17)
type_lines <- c(Asesinatos = "solid", Atentados = "dashed")
type_labels <- c(Asesinatos = "Assassinations", Atentados = "Attempts (Atentado)")
p_national <- ggplot(national_long, aes(year, recorded_attacks, colour = event_type,
                                      shape = event_type, linetype = event_type)) +
  political_base() + geom_line(linewidth = .8) + geom_point(size = 2.7) +
  scale_colour_manual(values = type_colours, breaks = names(type_labels), labels = type_labels) +
  scale_shape_manual(values = type_shapes, breaks = names(type_labels), labels = type_labels) +
  scale_linetype_manual(values = type_lines, breaks = names(type_labels), labels = type_labels) +
  labs(title = "A. National records by attack type", x = NULL, y = "Recorded attacks") + theme_audit()

group_colours <- c(assigned_2020 = "#1d4ed8", past_only_2016_2019 = "#b45309", never_assigned_2016_2020 = "#536575")
group_shapes <- c(assigned_2020 = 16, past_only_2016_2019 = 17, never_assigned_2016_2020 = 15)
group_lines <- c(assigned_2020 = "solid", past_only_2016_2019 = "dashed", never_assigned_2016_2020 = "dotdash")
group_labels <- c(assigned_2020 = "Assigned in 2020", past_only_2016_2019 = "Past only (2016–2019)",
                  never_assigned_2016_2020 = "Never assigned (2016–2020)")
p_history <- ggplot(histories_full, aes(year, victim_event_records, colour = recipient_history,
                                      shape = recipient_history, linetype = recipient_history)) +
  political_base() + geom_line(linewidth = .8) + geom_point(size = 2.7) +
  scale_colour_manual(values = group_colours, breaks = group_levels, labels = group_labels) +
  scale_shape_manual(values = group_shapes, breaks = group_levels, labels = group_labels) +
  scale_linetype_manual(values = group_lines, breaks = group_levels, labels = group_labels) +
  labs(title = "B. The same national total, grouped by assignment history",
       subtitle = sprintf("Total records: %s assigned in 2020; %s past only; %s never assigned",
                          group_totals$events[1], group_totals$events[2], group_totals$events[3]),
       x = "Year", y = "Assassinations + attempts") + theme_audit()
political_caption <- paste(
  "Source: supplied Votar entre Balas file, reconstructed by audit 75. Scope: first coded role Alcalde(sa), types Asesinato/Atentado.",
  "Grey bands mark partial years: 2017 starts 29 December; 2026 ends 29 July. Earlier years were reconstructed retrospectively in 2022.",
  "Location is the recorded attack municipality, not necessarily the municipality governed. Catalogue group sizes: 286 / 84 / 2,108.",
  "These are recorded-event counts, not comparable population rates or estimates of FORTASEG's effect. No annualization is applied.", sep = "\n")
p_political <- (p_national / p_history) + plot_layout(heights = c(1, 1.06)) +
  plot_annotation(title = "Recorded violence against mayors: scope and assignment history",
                  subtitle = "Votar entre Balas · 2017–2026 · 59 records in the specified scope",
                  caption = political_caption,
                  theme = theme(plot.title = element_text(face = "bold", size = 17, colour = "#172635"),
                                plot.subtitle = element_text(size = 11.5, colour = "#4b5968"),
                                plot.caption = element_text(size = 9.3, hjust = 0, lineheight = 1.2, colour = "#495564"),
                                plot.margin = margin(14, 18, 14, 16)))

coverage_colours <- c(all_best_deaths = "#536575", municipal_best_deaths = "#1d4ed8")
coverage_shapes <- c(all_best_deaths = 15, municipal_best_deaths = 16)
coverage_lines <- c(all_best_deaths = "solid", municipal_best_deaths = "dashed")
coverage_labels <- c(all_best_deaths = "All supplied Mexico events", municipal_best_deaths = "Retained municipal events")
p_deaths <- ggplot(ucdp_long, aes(year, best_deaths, colour = coverage_series,
                                 shape = coverage_series, linetype = coverage_series)) +
  geom_line(linewidth = .8) + geom_point(size = 2.2) +
  scale_colour_manual(values = coverage_colours, breaks = names(coverage_labels), labels = coverage_labels) +
  scale_shape_manual(values = coverage_shapes, breaks = names(coverage_labels), labels = coverage_labels) +
  scale_linetype_manual(values = coverage_lines, breaks = names(coverage_labels), labels = coverage_labels) +
  scale_x_continuous(breaks = seq(2007, 2025, 2), limits = c(2006.7, 2025.3)) +
  scale_y_continuous(labels = scales::label_comma(), limits = c(0, NA), expand = expansion(mult = c(0, .06))) +
  labs(title = "A. Best-estimate deaths before and after the municipal filter", x = NULL, y = "Best-estimate deaths") +
  theme_audit()
p_fraction <- ggplot(coverage_year, aes(year, retained_fraction)) +
  geom_line(colour = "#1d4ed8", linewidth = .8) + geom_point(colour = "#1d4ed8", size = 2.2) +
  scale_x_continuous(breaks = seq(2007, 2025, 2), limits = c(2006.7, 2025.3)) +
  scale_y_continuous(labels = scales::label_percent(accuracy = 1), breaks = seq(0, 1, .2), limits = c(0, 1),
                     expand = c(0, 0)) +
  labs(title = "B. Share of the same extract's deaths retained at municipal level",
       subtitle = "Numerator: retained municipal deaths. Denominator: all supplied Mexico deaths in the same year.",
       x = "Year", y = "Deaths retained (%)") + theme_audit()
ucdp_caption <- paste(
  "Source: supplied Mexico UCDP extract (caption declares GED 26.1), reconstructed by audit 74. Values are best-estimate fatality counts.",
  "Municipal filter: nonmissing ADM2 and spatial precision 1–3. State/country aggregates and other excluded locations remain in the total.",
  "This fraction describes geographic retention within the supplied extract. It is not a homicide rate, reporting probability or causal effect.",
  "No excluded death is assigned to a municipal centroid, and retained observations are not a census of all organized violence.", sep = "\n")
p_ucdp <- (p_deaths / p_fraction) + plot_layout(heights = c(1, 1)) +
  plot_annotation(title = "UCDP geographic coverage at the municipal level",
                  subtitle = "Mexico · 2007–2025 · total and retained deaths from the same supplied extract",
                  caption = ucdp_caption,
                  theme = theme(plot.title = element_text(face = "bold", size = 17, colour = "#172635"),
                                plot.subtitle = element_text(size = 11.5, colour = "#4b5968"),
                                plot.caption = element_text(size = 9.3, hjust = 0, lineheight = 1.2, colour = "#495564"),
                                plot.margin = margin(14, 18, 14, 16)))

figures <- list(political_violence_scope_audit = p_political, ucdp_geographic_coverage_audit = p_ucdp)
for (name in names(figures)) {
  ggsave(file.path(figure_dir, paste0(name, ".png")), figures[[name]],
         device = ragg::agg_png, width = 11.5, height = 10.2, units = "in", dpi = 180, bg = "white")
}
fwrite(national_long, file.path(diagnostic_dir, "political_national_chart_data.csv"))
fwrite(histories_full, file.path(diagnostic_dir, "political_history_chart_data.csv"), na = "NA")
fwrite(group_totals, file.path(diagnostic_dir, "political_history_sizes.csv"))
fwrite(coverage_year, file.path(diagnostic_dir, "ucdp_coverage_chart_data.csv"))
sha_after <- vapply(inputs, function(x) digest(file = x, algo = "sha256"), character(1))
verify("inputs_unchanged", identical(input_sha, sha_after), "Every input retains its pre-render SHA256.")
fwrite(checks, file.path(diagnostic_dir, "validation_checks.csv"))
manifest <- data.table(kind = "input", name = names(inputs), path = unname(inputs), sha256 = unname(input_sha))
figure_paths <- file.path(figure_dir, paste0(names(figures), ".png"))
png_size <- function(path) {
  con <- file(path, open = "rb")
  on.exit(close(con))
  seek(con, where = 16, origin = "start")
  setNames(readBin(con, integer(), n = 2L, size = 4L, endian = "big"), c("width", "height"))
}
manifest <- rbindlist(list(manifest, data.table(kind = "figure", name = names(figures), path = figure_paths,
    sha256 = vapply(figure_paths, function(x) digest(file = x, algo = "sha256"), character(1)))), use.names = TRUE)
manifest <- rbindlist(list(manifest, data.table(kind = "code", name = "figure_generator",
    path = file.path(root, "Codigo/05_figures_tables/76_coauthor_data_audit_figures.R"),
    sha256 = digest(file = file.path(root, "Codigo/05_figures_tables/76_coauthor_data_audit_figures.R"), algo = "sha256"))), use.names = TRUE)
fwrite(manifest, file.path(diagnostic_dir, "manifest.csv"))
write_json(list(checks = nrow(checks), passed = sum(checks$passed),
  png_dimensions = setNames(lapply(figure_paths, png_size), names(figures)),
  political_scope_total = sum(national$Total),
  political_history_totals = as.list(setNames(group_totals$events, group_totals$recipient_history)),
  ucdp_all_best_deaths_2007_2025 = sum(coverage_year$all_best_deaths),
  ucdp_retained_best_deaths_2007_2025 = sum(coverage_year$municipal_best_deaths),
  visual_qa = "Pending explicit inspection of rendered PNGs; not asserted by this script."),
  file.path(diagnostic_dir, "render_summary.json"), pretty = TRUE, auto_unbox = TRUE)
cat(sprintf("%s/%s checks passed; two PNGs written. No PDF or prior artifact modified.\n", sum(checks$passed), nrow(checks)))
