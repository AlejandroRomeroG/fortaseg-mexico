# Comparaciones descriptivas de Paper tigers. Ejecutar desde la raíz del proyecto.
library(data.table)
setDTthreads(1L)
out <- file.path("output", "paper_tigers")
dir.create(out, recursive = TRUE, showWarnings = FALSE)
ids <- c(cvegeo = "character", cve_ent = "character")
history <- fread("output/lp_did_2026_11_30/entry_history.csv", colClasses = ids)
coverage <- fread("output/high_coverage_sdid_2026_11_27/coverage.csv", colClasses = c(cve_ent = "character"))
stopifnot(setequal(history$cve_ent, coverage[census_share > 0.35, cve_ent]),
          !anyDuplicated(history, by = c("cvegeo", "year")), !anyNA(history$assigned),
          all(history[, identical(sort(year), 2016:2020), by = cvegeo]$V1))
roster <- history[assigned == TRUE, .(first_year = min(year), assigned_2020 = any(year == 2020L)),
                  by = .(cvegeo, cve_ent)]
cols <- c("cvegeo", "year", "population", "population_source", "homicide_occurrence_deaths",
          "sesnsp_homicide_doloso", "security_public_broad_expenditure_real_2020",
          "fortaseg_2020_loss_revenue_pre_covid_pct", "fortaseg_amount_nominal_real_2020",
          "total_revenue_real_2020")
fiscal <- fread("Datos/model_inputs/fiscal_adjustment_panel.csv", select = cols,
                colClasses = c(cvegeo = "character"))[cvegeo %chin% roster$cvegeo & year %between% c(2015L, 2024L)]
stopifnot(!anyDuplicated(fiscal, by = c("cvegeo", "year")), !anyDuplicated(roster$cvegeo),
          nrow(fiscal) == nrow(roster) * 10L, all(fiscal$fortaseg_amount_nominal_real_2020 >= 0, na.rm = TRUE))
# La mediana se fija entre receptores de 2020 con ingresos observados, antes de mirar los desenlaces.
base <- fiscal[year %in% 2017:2019, .(years_revenue = sum(is.finite(total_revenue_real_2020)),
  prior_net = mean(pmax(total_revenue_real_2020 - fcoalesce(fortaseg_amount_nominal_real_2020, 0), 0), na.rm = TRUE)), by = cvegeo]
exposure <- merge(fiscal[year == 2020L, .(cvegeo, allocation = fortaseg_amount_nominal_real_2020,
                  reliance_pct = fortaseg_2020_loss_revenue_pre_covid_pct)], base, by = "cvegeo")
roster <- merge(roster, exposure, by = "cvegeo")
active <- roster[assigned_2020 == TRUE]
stopifnot(all(active$allocation > 0), all(is.finite(active$prior_net) == is.finite(active$reliance_pct)),
          active[is.finite(reliance_pct), all(years_revenue == 3L & prior_net > 0 &
                   abs(100 * allocation / prior_net - reliance_pct) < 1e-8)])
cutoff <- median(active$reliance_pct, na.rm = TRUE)
active[, group := fcase(!is.finite(reliance_pct), "missing_revenue", reliance_pct <= cutoff, "lower", default = "higher")]

# Control mensual de reporte del SESNSP usado en el proyecto. No imputar años incompletos.
monthly <- as.data.table(arrow::read_parquet("Datos/processed/sesnsp_crime/sesnsp_selected_outcomes_municipality_month.parquet",
  col_select = c("cvegeo", "year", "month", "homicide_doloso", "reporting_blackout")))
monthly[, cvegeo := sprintf("%05d", as.integer(cvegeo))]
monthly <- monthly[cvegeo %chin% roster$cvegeo & year %between% c(2015L, 2024L)]
stopifnot(!anyDuplicated(monthly, by = c("cvegeo", "year", "month")), all(monthly$month %in% 1:12))
quality <- monthly[, .(valid = .N == 12L && all(reporting_blackout %in% FALSE) && all(is.finite(homicide_doloso)),
                        cases = sum(homicide_doloso)), by = .(cvegeo, year)]
panel <- merge(fiscal, quality, by = c("cvegeo", "year"), all.x = TRUE)
stopifnot(nrow(panel) == nrow(fiscal), panel[valid == TRUE, all(cases == sesnsp_homicide_doloso)],
          all(panel$population > 0 & is.finite(panel$population)), all(panel$population_source == "conapo_projection"))
panel[, `:=`(inegi = 1e5 * homicide_occurrence_deaths / population,
             sesnsp = fifelse(valid %in% TRUE, 1e5 * cases / population, NA_real_),
             spending = security_public_broad_expenditure_real_2020 / population)]

# Paneles balanceados por desenlace. El tamaño para ambas series de homicidio es idéntico.
entry <- merge(roster[, .(cvegeo, cve_ent, first_year)], panel, by = "cvegeo")
entry[, `:=`(phase = "entry", group = "first_assignment", period = year - first_year)]
entry <- entry[period %in% -1:1 & year <= 2020L]
withdrawal <- merge(active[, .(cvegeo, cve_ent, group)], panel[year %in% 2017:2024], by = "cvegeo")
withdrawal[, `:=`(phase = "withdrawal", period = year)]
study <- rbindlist(list(entry, withdrawal), use.names = TRUE, fill = TRUE)
study[, `:=`(homicide_sample = all(is.finite(inegi) & is.finite(sesnsp)),
             spending_sample = all(is.finite(spending))), by = .(phase, cvegeo)]
stopifnot(!anyDuplicated(study, by = c("phase", "cvegeo", "period")),
          all(study[phase == "entry", .N, by = cvegeo]$N == 3L),
          all(study[phase == "withdrawal", .N, by = cvegeo]$N == 8L))
counts <- unique(study[, .(phase, group, cve_ent, cvegeo, homicide_sample, spending_sample)])
counts[group == "missing_revenue", `:=`(homicide_sample = FALSE, spending_sample = FALSE)]
counts <- counts[, .(municipalities = .N, paired_homicide = sum(homicide_sample),
                     spending = sum(spending_sample)), by = .(phase, group, cve_ent)]
setorder(counts, phase, group, cve_ent)
fwrite(counts, file.path(out, "sample_by_state.csv"))
long <- melt(study[group != "missing_revenue"], id.vars = c("phase", "group", "cvegeo", "period", "homicide_sample", "spending_sample"),
             measure.vars = c("inegi", "sesnsp", "spending"), variable.name = "outcome", variable.factor = FALSE)
long <- long[(outcome == "spending" & spending_sample) | (outcome != "spending" & homicide_sample)]
paths <- long[, .(n = .N, mean = mean(value)), by = .(phase, group, outcome, period)]
setorder(paths, phase, group, outcome, period)
fwrite(paths, file.path(out, "annual_paths.csv"))

# Cada municipio tiene el mismo peso. Primero promediar los años de cada ventana dentro de municipio.
comparison <- function(data, name, before, after) {
  unit <- data[, .(before = mean(value[period %in% before]), after = mean(value[period %in% after])),
               by = .(group, outcome, cvegeo)]
  stopifnot(all(is.finite(unit$before) & is.finite(unit$after)))
  result <- unit[, .(n = .N, before = mean(before), after = mean(after), change = mean(after - before)), by = .(group, outcome)]
  result[, contrast := name]
  result
}
summary <- rbindlist(list(comparison(long[phase == "entry"], "entry_year", -1L, 0L),
                          comparison(long[phase == "entry"], "following_year", -1L, 1L),
                          comparison(long[phase == "withdrawal"], "withdrawal", 2019:2020, 2021:2022)))
summary[, cutoff_reliance_pct := fifelse(contrast == "withdrawal", cutoff, NA_real_)]
setcolorder(summary, c("contrast", "group", "outcome", "n", "before", "after", "change", "cutoff_reliance_pct"))
fwrite(summary, file.path(out, "transitions.csv"))

# Tabla del manuscrito, generada a partir de las mismas celdas que el CSV.
wide <- dcast(summary, contrast + group ~ outcome, value.var = c("change", "n"))
rows <- wide[match(c("entry_year first_assignment", "following_year first_assignment", "withdrawal lower", "withdrawal higher"),
                   paste(contrast, group))]
stopifnot(nrow(rows) == 4L, all(rows$n_inegi == rows$n_sesnsp), all(is.finite(rows$change_inegi)))
labels <- c("First assignment year", "Year after first assignment", "Withdrawal, lower reliance", "Withdrawal, higher reliance")
writeLines(c("% Generated by Codigo/05_figures_tables/106_conference_outcomes.R",
  "\\begin{tabular}{lrrrrr}", "\\toprule", " & \\multicolumn{3}{c}{Homicide per 100,000} & \\multicolumn{2}{c}{Security spending} \\\\",
  "\\cmidrule(lr){2-4}\\cmidrule(lr){5-6}", "Comparison & INEGI & SESNSP & $N$ & Pesos p.c. & $N$ \\\\", "\\midrule",
  sprintf("%s & %+.2f & %+.2f & %d & %+.2f & %d \\\\", labels, rows$change_inegi, rows$change_sesnsp,
          rows$n_inegi, rows$change_spending, rows$n_spending), "\\bottomrule", "\\end{tabular}"),
  file.path("LaTeX", "tables", "homicide_transitions.tex"))

# Misma escala vertical en ambas fuentes y marca entre el último año activo y el primero sin subsidio.
library(ggplot2)
plot_data <- paths[phase == "withdrawal" & outcome %chin% c("inegi", "sesnsp")]
plot_data[, source := factor(outcome, levels = c("inegi", "sesnsp"),
                             labels = c("Homicide deaths (INEGI)", "Recorded intentional homicides (SESNSP)"))]
plot_data[, reliance := factor(group, levels = c("lower", "higher"),
                               labels = c("At or below median reliance", "Above median reliance"))]
trend <- ggplot(plot_data, aes(period, mean, colour = reliance, shape = reliance)) +
  geom_hline(yintercept = 0, linewidth = 0.25, colour = "grey65") +
  geom_vline(xintercept = 2020.5, linetype = "dashed", linewidth = 0.45, colour = "grey50") +
  geom_line(linewidth = 0.9) + geom_point(size = 2.25) +
  facet_wrap(~ source, nrow = 1) +
  scale_colour_manual(values = c("#14646A", "#9C4227")) +
  scale_shape_manual(values = c(16, 17)) +
  scale_x_continuous(breaks = 2017:2024, minor_breaks = NULL) +
  scale_y_continuous(limits = c(0, NA), expand = expansion(mult = c(0.01, 0.07))) +
  labs(x = NULL, y = "Mean municipal rate per 100,000 residents", colour = NULL, shape = NULL) +
  theme_minimal(base_size = 10.5) +
  theme(panel.grid.minor = element_blank(), panel.grid.major.x = element_blank(),
        strip.text = element_text(face = "bold"), legend.position = "bottom",
        panel.spacing = grid::unit(1.1, "lines"), axis.text.x = element_text(size = 8.5))
ggsave(file.path(out, "homicide_withdrawal.png"), trend, width = 8.8, height = 3.7, dpi = 180, bg = "white")
ggsave(file.path("LaTeX", "figures", "models", "paper_tigers_withdrawal.pdf"), trend, width = 8.8, height = 3.7,
       device = grDevices::pdf, useDingbats = FALSE, timestamp = FALSE)
