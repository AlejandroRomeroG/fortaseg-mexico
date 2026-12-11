source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("data.table", "ggplot2"))
read_output <- function(name) fread(file.path(processed_dir, "models", paste0("wooldridge_pilot_", name, ".csv")))
est <- read_output("estimates")
pre <- read_output("pretrend_tests")
sample <- read_output("sample_summary")
support <- read_output("covariate_support")
diagnostics <- read_output("fit_diagnostics")
warnings <- read_output("warnings")
stopifnot(nrow(est) == 64L, nrow(pre) == 14L, nrow(sample) == 2L,
          !anyDuplicated(est[, .(outcome_id, spec_id, contrast)]), all(est$status == "estimated"))
fig_dir <- file.path(root, "LaTeX", "figures", "models")
table_dir <- file.path(root, "LaTeX", "tables")
dir.create(fig_dir, recursive = TRUE, showWarnings = FALSE)
dir.create(table_dir, recursive = TRUE, showWarnings = FALSE)
theme_pilot <- function() theme_minimal(base_size = 11) +
  theme(panel.grid.minor = element_blank(), legend.position = "bottom",
        strip.text = element_text(face = "bold"), plot.title = element_text(face = "bold"),
        plot.caption = element_text(hjust = 0, size = 9), plot.margin = margin(12, 16, 12, 12))
labels <- c(security_spending = "Security spending: log(1 + real spending per capita)",
            narcomenudeo = "Recorded retail-drug offenses per 100,000")
lead_p <- pre[spec_id == "heterogeneous_slopes" & test == "mean_recipient_leads"]
profile_caption <- paste0("State WCR pretrend p: spending ",
  formatC(lead_p[outcome_id == "security_spending", wild_p], format = "f", digits = 4),
  "; offenses ", formatC(lead_p[outcome_id == "narcomenudeo", wild_p], format = "f", digits = 4), ".")
profile <- est[spec_id == "heterogeneous_slopes" & !is.na(event_year)]
profile <- rbindlist(list(profile, data.table(outcome_id = sample$outcome_id,
  event_year = 2020L, estimate = 0, wild_ci_low = NA_real_, wild_ci_high = NA_real_)), fill = TRUE)
profile[, outcome_label_plot := factor(labels[outcome_id], levels = labels)]
setorder(profile, outcome_id, event_year)
p1 <- ggplot(profile, aes(event_year, estimate)) +
  geom_hline(yintercept = 0, colour = "#64748b", linewidth = .35) +
  geom_vline(xintercept = 2020.5, linetype = "dashed", colour = "#64748b") +
  geom_line(colour = "#1d4ed8", linewidth = .6) +
  geom_linerange(data = profile[event_year != 2020L],
                 aes(ymin = wild_ci_low, ymax = wild_ci_high), colour = "#1d4ed8", linewidth = .7) +
  geom_point(colour = "#1d4ed8", size = 2) +
  facet_wrap(~outcome_label_plot, ncol = 1, scales = "free_y") +
  scale_x_continuous(breaks = 2017:2024) +
  labs(title = "Heterogeneous slopes: annual recipient-average contrasts",
    subtitle = "Same complete sample within outcome; municipal and state-by-year fixed effects",
    x = "Year", y = "Adjusted contrast relative to 2020",
    caption = paste("Bars: pointwise 95% state wild-cluster intervals (Webb; 9,999 draws). 2020 is normalized to zero.",
      "\nPre-2021 differences are diagnostics.", profile_caption,
      "\nConditional model contrasts require continuation, no-anticipation and selection assumptions for causal interpretation.")) + theme_pilot()
ggsave(file.path(fig_dir, "wooldridge_pilot_event_study.png"), p1, width = 9, height = 7.5, dpi = 180)
ggsave(file.path(fig_dir, "wooldridge_pilot_event_study.pdf"), p1, width = 9, height = 7.5)

spec_labels <- c(conditional_intensity = "Conditional intensity",
  conditional_extensive_intensive = "Extensive + intensive",
  heterogeneous_slopes = "Heterogeneous slopes (reference)",
  heterogeneous_cohort_trend = "Heterogeneity + linear trend")
comparison <- est[is.na(event_year)]
comparison[, `:=`(outcome_plot = factor(c("Security spending (log points)", "Drug offenses (per 100,000)")[
  match(outcome_id, c("security_spending", "narcomenudeo"))]),
  spec_plot = factor(spec_labels[spec_id], levels = rev(spec_labels)),
  contrast_plot = factor(ifelse(contrast == "post_minus_pre", "Post mean minus 2017-2020 mean", "Post mean relative to 2020"),
                        levels = c("Post mean minus 2017-2020 mean", "Post mean relative to 2020")))]
p2 <- ggplot(comparison, aes(estimate, spec_plot, colour = primary_spec)) +
  geom_vline(xintercept = 0, colour = "#64748b", linewidth = .35) +
  geom_errorbar(aes(xmin = wild_ci_low, xmax = wild_ci_high), orientation = "y", width = .15, linewidth = .7) +
  geom_point(size = 2) + facet_wrap(vars(outcome_plot, contrast_plot), ncol = 2, scales = "free_x") +
  scale_colour_manual(values = c("FALSE" = "#64748b", "TRUE" = "#1d4ed8"), guide = "none") +
  labs(title = "Sensitivity to specification and reference window",
    x = "Recipient-average adjusted contrast", y = NULL,
    caption = paste("Pointwise 95% state WCR Webb intervals; equal municipal weights; post = 2021-2024.",
      "\nThe linear-trend row uses an extrapolated pre-period cohort trend and has no saturated lead test.",
      "\nIts left-panel cell is intentionally absent. All models use the same outcome-specific sample and three 2015 covariates.")) + theme_pilot()
ggsave(file.path(fig_dir, "wooldridge_pilot_specification_comparison.png"), p2, width = 11, height = 7.3, dpi = 180)
ggsave(file.path(fig_dir, "wooldridge_pilot_specification_comparison.pdf"), p2, width = 11, height = 7.3)

fmt <- function(x, digits = 3) formatC(x, format = "f", digits = digits)
fmt_p <- function(x) ifelse(is.na(x), "NA", ifelse(x < .0001, "<0.0001", fmt(x, 4)))
main <- est[spec_id == "heterogeneous_slopes" & contrast == "post_minus_pre"]
main <- merge(main, pre[spec_id == "heterogeneous_slopes" & test == "mean_recipient_leads",
                       .(outcome_id, pretrend_p = wild_p)], by = "outcome_id")
setorder(main, outcome_id)
latex_rows <- vapply(seq_len(nrow(main)), function(i) {
  r <- main[i]
  paste0(r$outcome_label, " & ", r$municipalities, " & ", r$recipients, " & ", fmt(r$estimate),
    " & [", fmt(r$wild_ci_low), ", ", fmt(r$wild_ci_high), "] & ", fmt_p(r$wild_p),
    " & ", fmt_p(r$holm_two_outcomes), " & ", fmt_p(r$pretrend_p), " \\\\")
}, character(1))
writeLines(c("\\begin{table}[htbp]", "\\centering", "\\small",
  "\\caption{Exploratory heterogeneous-slopes withdrawal pilot}", "\\label{tab:wooldridge-pilot}",
  "\\resizebox{\\textwidth}{!}{%", "\\begin{tabular}{lrrrrrrr}", "\\toprule",
  "Outcome & Municipalities & Recipients & Contrast & WCR 95\\% CI & WCR $p$ & Holm $p$ & Pretrend $p$ \\\\",
  "\\midrule", latex_rows, "\\bottomrule", "\\end{tabular}}",
  "\\begin{minipage}{0.98\\textwidth}\\footnotesize",
  "Contrast: mean 2021--2024 minus mean 2017--2020, averaged over retained recipients. Spending is in log points; drug-offense records are rates per 100,000. All models retain the same outcome-specific balanced panel and complete 2015 covariates. Inference: state WCR Webb, 9,999 draws; intervals by test inversion. Holm adjusts across the two outcomes for this contrast. Pretrend is the restricted joint max-$|t|$ test of the three recipient-average leads. Population overlap is severely limited. These conditional contrasts require assumptions on counterfactual continuation and selection on gains for causal interpretation.",
  "\\end{minipage}", "\\end{table}"), file.path(table_dir, "wooldridge_pilot_results.tex"))

validation_path <- file.path(processed_dir, "diagnostics", "wooldridge_pilot_validation11_all.csv")
validation <- if (file.exists(validation_path)) fread(validation_path) else NULL
synthetic_path <- file.path(root, "tmp", "wooldridge_wild_pretrend_test_2026_10_08", "checks.csv")
synthetic <- if (file.exists(synthetic_path)) fread(synthetic_path) else NULL
summary_rows <- vapply(seq_len(nrow(comparison)), function(i) {
  r <- comparison[i]
  paste0("| ", r$outcome_id, " | ", r$spec_id, " | ", r$contrast, " | ", fmt(r$estimate),
         " | [", fmt(r$wild_ci_low), ", ", fmt(r$wild_ci_high), "] | ", fmt_p(r$wild_p),
         " | ", fmt_p(r$holm_two_outcomes), " | ", fmt_p(r$holm_all_summaries), " |")
}, character(1))
sample_rows <- vapply(seq_len(nrow(sample)), function(i) {
  r <- sample[i]
  paste0("- ", r$outcome_id, ": ", r$retained_municipalities, " municipios (", r$retained_recipients,
    " receptores, ", r$retained_controls, " controles), ", r$nobs, " observaciones, ", r$states,
    " estados. Se excluyen ", r$excluded_missing_x, " municipios de la muestra CGBS por covariables faltantes, incluidos ",
    r$excluded_recipients_missing_x, " receptores.")
}, character(1))
pop <- merge(support[covariate == "log_population_2015"], sample[, .(outcome_id, retained_recipients)], by = "outcome_id")
support_rows <- vapply(seq_len(nrow(pop)), function(i) {
  r <- pop[i]
  paste0("- ", r$outcome_id, ": ", r$treated_outside_control_range, "/", r$retained_recipients,
    " receptores (", fmt(100*r$treated_outside_control_range/r$retained_recipients, 1),
    "%) están fuera del rango poblacional de controles nacionales. Dentro del estado: ",
    r$treated_outside_state_control_range, " fuera de rango y ", r$treated_without_state_controls,
    " sin controles estatales. La correlación dosis–log población entre receptores es ",
    fmt(r$dose_covariate_correlation_treated), ".")
}, character(1))
test_rows <- vapply(seq_len(nrow(pre)), function(i) paste0("| ", pre$outcome_id[i], " | ", pre$spec_id[i], " | ",
  pre$test[i], " | ", pre$restrictions[i], " | ", fmt_p(pre$wild_p[i]), " | ", pre$status[i], " |"), character(1))
note <- c("# Piloto Wooldridge: resultados reproducibles", "", "Fecha: 2026-10-08.", "",
  "Se ejecutaron las cuatro especificaciones prefijadas para los dos resultados: ocho ajustes, 64 contrastes escalares, 12 pruebas conjuntas previas y dos registros de no aplicabilidad. No se seleccionó modelo por significancia.", "",
  "## Qué se estima", "",
  "Retiro en 2021 de la asignación FORTASEG2020, normalizada por ingreso no FORTASEG promedio 2017–2019. El estado cero es continuidad del paquete2020, compartiendo la historia hasta2020. La exposición mide asignación, no ministración ni ejecución. El contraste es diferencial por pérdida directa; no identifica el efecto nacional común.", "",
  "La referencia `heterogeneous_slopes` usa FE municipal y estado×año, población, marginación e ingreso per cápita2015×año, y receptor e intensidad centrada×año con moderación por esas covariables. Las características se centran en receptores y se escalan por la SD municipal. Se promedian predicciones de efectos individuales; no se confunde un coeficiente o pendiente con ATT.", "",
  "El resumen que conserva las ventanas CGBS es post(2021–2024) menos pre(2017–2020). El promedio post relativo a2020 también se reporta: es otro contraste cuando los anticipos estimados son diferentes de cero. En la sensibilidad lineal se contrasta con una trayectoria extrapolada; no hay test de anticipos saturados en ese modelo.", "",
  "## Muestras y soporte", "", sample_rows, "", support_rows, "",
  "El modelo tiene rango completo, pero esto no acredita comparabilidad. La población de la mayoría de los receptores excede el máximo de controles: la estimación promedio depende fuertemente de extrapolación funcional. No se recorta la muestra según outcomes ni se convierte esta advertencia en una afirmación de identificación.", "",
  "## Todos los resúmenes prefijados", "",
  "Intervalos95% por inversión WCR estatal, multiplicadores Webb, 9,999 réplicas. Los p=0 de la implementación se muestran como <0.0001 (resolución Monte Carlo). Holm2 ajusta los dos outcomes por especificación/contraste; Holm14 ajusta los14 resúmenes del piloto, incluidos los distintos contrafactuales de sensibilidad.", "",
  "La clave técnica `post_average_vs_2020` en el modelo `heterogeneous_cohort_trend` significa efecto neto respecto de la trayectoria extrapolada, no un cambio bruto frente a2020. Se conserva el nombre para mantener el esquema del archivo; la interpretación difiere explícitamente.", "",
  "| Outcome | Especificación | Contraste | Estimación | IC95% WCR | p WCR | Holm2 | Holm14 |",
  "|---|---|---|---:|---|---:|---:|---:|", summary_rows, "",
  "## Diagnósticos previos", "",
  "| Outcome | Especificación | Prueba | Restricciones | p WCR | Estado |",
  "|---|---|---|---:|---:|---|", test_rows, "",
  "La prueba de los tres contrastes previos promedio y la prueba de todos los coeficientes previos tienen distintas hipótesis, potencia y restricciones conjuntas. No se elige la más favorable. No rechazar ninguna de ellas prueba exogeneidad estricta o ausencia de selección sobre ganancias.", "",
  "## Interpretación", "",
  "La referencia presenta una caída ajustada de gasto en el contraste entre ventanas y un aumento impreciso de registros de narcomenudeo. La significancia nominal de gasto no supera Holm entre los dos resultados; además, su prueba previa promedio rechaza. El mayor resultado de narcomenudeo relativo a2020 tiene un intervalo que excluye cero, pero el contraste entre ventanas incluye cero. La comparación con una tendencia lineal arroja señales más fuertes bajo otro supuesto sobre continuidad; no reemplaza la referencia ni valida ese supuesto.", "",
  "No hay una estimación causal confirmada de la desaparición. El piloto documenta una asociación fiscal persistente y sensibilidad del resultado delictivo al contrafactual temporal, con extrapolación considerable. Quedan por defender continuidad condicional, no anticipación, exogeneidad estricta de la trayectoria y selección limitada de las pendientes. Narcomenudeo es un registro sensible a actividad policial y reporte; no se interpreta automáticamente como delincuencia latente ni bienestar.", "",
  "## Verificación y reproducción", "",
  paste0("Matrices de diseño de rango completo en ocho ajustes; condición máxima ", fmt(max(diagnostics$condition_number), 2),
    ". Error máximo FWL de coeficientes ", format(max(diagnostics$fwl_coefficient_max_error), scientific = TRUE),
    "; error relativo máximo CRV1 ", format(max(diagnostics$crv1_relative_error), scientific = TRUE), "."), "",
  if (is.null(validation)) "Validación independiente11 aún pendiente: no se afirma que haya pasado." else
    paste0("Validación independiente11: ", sum(validation$passed), "/", nrow(validation), " comprobaciones aprobadas."),
  if (is.null(synthetic)) "Validación sintética10 aún pendiente." else
    paste0("Validación sintética10 del WCR conjunto: ", sum(synthetic$passed), "/", nrow(synthetic), " comprobaciones aprobadas."), "",
  paste0("Warnings registrados: ", nrow(warnings), ". El aviso registrado concierne al cambio de RNG de fwildclusterboot0.13; la ejecución utiliza semillas de set.seed y dqset.seed y versiones registradas."), "",
  "```sh", "Rscript Codigo/04_analysis/69_wooldridge_heterogeneous_slopes_pilot.R",
  "Rscript Codigo/tests/10_validate_wooldridge_wild_pretrend.R",
  "Rscript Codigo/tests/11_validate_wooldridge_pilot.R --stage=all",
  "Rscript Codigo/05_figures_tables/70_wooldridge_pilot_figures_tables.R", "```", "",
  "Checkpoints se reutilizan sólo con firmas iguales de código, helper, plan, input, B y versiones. No ejecutar dos procesos sobre el mismo ajuste. Las fuentes y resultados previos permanecen protegidos; el manuscrito no incorpora aún este piloto.", "",
  "Fuente metodológica: Wooldridge(2026), SSRN7530698, https://papers.ssrn.com/sol3/papers.cfm?abstract_id=7530698. El borrador incluye erratas de notación; la implementación deriva desde(3.3),(3.6),(4.1) y§5.", "",
  "Outputs: `Datos/processed/models/wooldridge_pilot_*.csv/parquet`, ocho bundles en `wooldridge_pilot_fits/`, manifest/versiones en `Datos/metadata/wooldridge_pilot_runtime_2026_10_08.json`, figuras y tabla generadas en `LaTeX/figures/models/` y `LaTeX/tables/wooldridge_pilot_results.tex`."
)
writeLines(note, file.path(root, "Datos", "metadata", "wooldridge_pilot_results_2026_10_08.md"), useBytes = TRUE)
message("Generated Wooldridge figures, table and results memo.")
