source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("data.table", "ggplot2", "jsonlite", "digest"))
src <- file.path(processed_dir, "models", "veb_fortaseg_2026_10_26")
dest <- file.path(root, "output/veb_fortaseg_2026_10_26")
dir.create(dest, recursive = TRUE, showWarnings = FALSE)
validation <- jsonlite::read_json(file.path(src, "independent_validation_summary.json"), simplifyVector = TRUE)
stopifnot(validation$checks == validation$passed, !length(validation$failed))
est <- fread(file.path(src, "all_estimates.csv"), na.strings = "NA")
dict <- fread(file.path(src, "outcome_dictionary.csv"))
refs <- merge(est[primary_test == TRUE], dict[, .(outcome, label)], by = "outcome", all.x = TRUE)
stopifnot(nrow(refs) == 12L, all(is.finite(refs$estimate)), all(refs$ci_low <= refs$estimate & refs$estimate <= refs$ci_high))
outcome_order <- dict$outcome
short_labels <- c("Ataques graves a alcaldes\nCategoría principal", "Asesinatos de alcaldes\nCategoría principal",
  "Todos los eventos\npolítico-criminales del registro", "Ataques graves a alcaldes\nCualquier categoría")
refs[, outcome_panel := factor(outcome, levels = outcome_order, labels = short_labels)]
refs[, method := factor(family, levels = c("RD", "CGBS_CCK", "Wooldridge"),
  labels = c("RD local", "CGBS/CCK", "Wooldridge"))]
palette <- c("Wooldridge" = "#245587", "CGBS/CCK" = "#A46A1A", "RD local" = "#626871")
theme_research <- theme_minimal(base_size = 11, base_family = "sans") +
  theme(panel.grid.minor = element_blank(), panel.grid.major.y = element_blank(),
    axis.line.x = element_line(colour = "#707070", linewidth = .3),
    strip.text = element_text(size = 11, face = "bold", margin = margin(8, 0, 8, 0)),
    plot.title = element_text(size = 16, face = "bold"),
    plot.subtitle = element_text(size = 11, margin = margin(b = 10)),
    plot.caption = element_text(size = 9, hjust = 0, lineheight = 1.15, margin = margin(t = 16)),
    plot.margin = margin(18, 20, 14, 16), legend.position = "none", panel.spacing = grid::unit(1.6, "lines"))
forest <- ggplot(refs, aes(x = estimate, y = method, colour = method, shape = method)) +
  geom_vline(xintercept = 0, colour = "#9B9B9B", linewidth = .4) +
  geom_segment(aes(x = ci_low, xend = ci_high, yend = method), linewidth = .8) +
  geom_point(size = 3) +
  facet_wrap(~outcome_panel, ncol = 2, scales = "free_x") +
  scale_colour_manual(values = palette) + scale_shape_manual(values = c(15, 17, 16)) +
  scale_x_continuous(breaks = function(limits) {
    ticks <- pretty(limits, n = 4)
    ticks[ticks >= limits[1] & ticks <= limits[2]]
  }, expand = expansion(mult = c(.08, .08))) +
  labs(title = "Resultados exploratorios con Votar entre Balas",
    subtitle = "Contrastes anuales en eventos registrados por municipio. Intervalos de confianza puntuales al 95%.",
    x = "Diferencia en eventos registrados por municipio-año", y = NULL,
    caption = paste(
      "Wooldridge: pendientes heterogéneas e IC t por estado. CGBS: sin covariables, IC normal con IF municipal. RD: IC RBC/NN.",
      "CGBS/Wooldridge: 2018–2020 frente a 2021–2024, 1,970 municipios y 258 asignados en 2020. RD: 2019–2020 frente a 2021–2022, h=30 mil.",
      "En los tres resultados de alcaldes, el RD local tiene sólo un municipio con evento debajo y ninguno encima del umbral.",
      "Los parámetros y ventanas difieren. Escalas X por panel. Ceros = sin registro coincidente; la captura cambió en 2022. No identifica por sí solo causalidad.", sep = "\n")) + theme_research
ggsave(file.path(dest, "comparacion_modelos_veb.png"), forest, width = 13.4, height = 7.8, dpi = 180, bg = "white")

dynamic <- est[family == "Wooldridge" & spec_id == "heterogeneous_slopes" & is.finite(event_year)]
base <- copy(dynamic[event_year == min(event_year)])
base[, `:=`(event_year = 2020L, estimate = 0, ci_low = 0, ci_high = 0, p_value = NA_real_)]
dynamic <- rbindlist(list(dynamic, base), fill = TRUE)
dynamic[, outcome_panel := factor(outcome, levels = outcome_order, labels = short_labels)]
event_plot <- ggplot(dynamic, aes(event_year, estimate)) +
  geom_hline(yintercept = 0, colour = "#9B9B9B", linewidth = .4) +
  geom_vline(xintercept = 2020.5, colour = "#777777", linewidth = .4, linetype = 2) +
  geom_errorbar(aes(ymin = ci_low, ymax = ci_high), colour = "#245587", linewidth = .5, width = .12) +
  geom_line(colour = "#245587", linewidth = .5) + geom_point(colour = "#245587", size = 2) +
  facet_wrap(~outcome_panel, ncol = 2, scales = "free_y") +
  scale_x_continuous(breaks = 2018:2024) +
  labs(title = "Trayectorias relativas a 2020",
    subtitle = "Wooldridge con pendientes heterogéneas. Municipio y estado-año como efectos fijos.",
    x = "Año", y = "Diferencia anual en eventos registrados",
    caption = paste("IC 95% puntuales, t por estado. 2020 se normaliza a cero; la línea vertical marca el inicio de 2021.",
      "Muestra fija: 1,970 municipios, 258 asignados en 2020; igual ponderación municipal. Escalas Y por panel.",
      "Tres años previos y cambio de captura en 2022. No rechazar las tendencias previas no certifica tendencias paralelas.", sep = "\n")) +
  theme_research + theme(panel.grid.major.y = element_line(colour = "#E5E5E5", linewidth = .3))
ggsave(file.path(dest, "estudio_evento_veb.png"), event_plot, width = 13.4, height = 8, dpi = 180, bg = "white")

table <- refs[, .(resultado = label, modelo = as.character(method), estimacion = estimate,
  ic95_inferior = ci_low, ic95_superior = ci_high, p_sin_ajuste = p_value, p_bootstrap_estado = wild_p,
  p_holm_4_resultados = p_holm_outcomes, p_holm_12_referencias = p_holm_primary_12,
  municipios = municipalities, asignados_2020 = recipients, estados = states,
  observaciones_modelo = nobs, estado_estimacion = status)]
fwrite(table, file.path(dest, "resultados_referencia_veb.csv"), na = "NA")
panel <- as.data.table(arrow::read_parquet(file.path(model_inputs_dir, "veb_fortaseg_exploratory_panel.parquet")))
attrition <- panel[primary_window == TRUE, c(list(municipalities = uniqueN(cvegeo)), lapply(.SD, sum)),
  by = .(recipient_history, cdmx = cve_ent == "09", included_fe), .SDcols = outcome_order]
fwrite(attrition, file.path(dest, "event_sample_attrition.csv"))
count_scale <- rbindlist(lapply(outcome_order, function(v) {
  treated <- panel[included_fe == TRUE & treated == 1L & primary_window == TRUE]
  z <- copy(refs[outcome == v & family %in% c("Wooldridge", "CGBS_CCK")])
  z[, `:=`(observed_treated_pre_mean = mean(treated[year <= 2020L, get(v)]),
    observed_treated_post_mean = mean(treated[year >= 2021L, get(v)]),
    observed_treated_events = sum(treated[[v]]))]
  z[, implied_untreated_post_mean := observed_treated_post_mean - estimate]
  z[, negative_counterfactual_point := implied_untreated_post_mean < 0]
  z[, .(outcome, family, estimate, observed_treated_pre_mean, observed_treated_post_mean,
    observed_treated_events, implied_untreated_post_mean, negative_counterfactual_point)]
}))
fwrite(count_scale, file.path(dest, "count_scale_diagnostics.csv"))
for (name in c("all_estimates.csv", "pretests.csv", "warnings.csv", "failures.csv", "support.csv",
  "sample_counts.csv", "annual_registry_counts.csv", "outcome_dictionary.csv", "independent_validation_summary.json")) {
  stopifnot(file.copy(file.path(src, name), file.path(dest, name), overwrite = TRUE))
}
fwrite(refs, file.path(src, "reference_figure_data.csv"), na = "NA")
fwrite(dynamic, file.path(src, "event_figure_data.csv"), na = "NA")
format_p <- function(p) if (!is.finite(p)) "NA" else if (p < .001) format(p, digits = 3, scientific = TRUE) else sprintf("%.4f", p)
lines <- c(
  "FORTASEG y Votar entre Balas: resultados exploratorios", "Fecha local: 26 de octubre de 2026.", "",
  "Ventana principal: 2018–2024. Previo: 2018–2020. Posterior: 2021–2024. 2017 y 2026 excluidos.",
  "Se cuenta cada evento una vez dentro de cada resultado, según el municipio de ocurrencia del ataque.",
  "Un cero es ausencia de registro coincidente bajo un supuesto de cobertura, no ausencia verificada de violencia.",
  "La metodología recibida documenta reconstrucción retrospectiva para los primeros años y captura mensual desde 2022.", "",
  "Muestra común de CGBS, Wooldridge y DiD binario: 1,970 municipios; 258 asignados en 2020 y 1,712 nunca asignados.",
  "Se excluyen CDMX, los 84 beneficiarios anteriores sin asignación 2020 y los casos sin exposición/covariables 2015 completas.",
  "Los modelos condicionales usan log población, marginación normalizada y log(1 + ingreso real por habitante) de 2015, interactuados con año.",
  "No se controla por gasto, ingreso o capacidades posteriores a 2021. No se cambia la muestra según el resultado.",
  "RD: 2,441 municipios con score 2020 observado fuera de CDMX; sin seleccionar por asignación ni por ocurrencia de eventos.", "",
  "RESULTADOS DE REFERENCIA (eventos registrados por municipio-año)")
for (v in outcome_order) {
  lines <- c(lines, "", dict[outcome == v, label])
  for (i in seq_len(nrow(refs[outcome == v]))) {
    r <- refs[outcome == v][i]
    inferential_p <- if (r$family == "Wooldridge") r$wild_p else r$p_value
    lines <- c(lines, sprintf("%s: %.6f; IC95%% [%.6f, %.6f]; p declarado=%s; Holm entre 12 referencias=%s.",
      as.character(r$method), r$estimate, r$ci_low, r$ci_high, format_p(inferential_p), format_p(r$p_holm_primary_12)))
  }
}
broad_wooldridge <- refs[outcome == "all_political_events" & family == "Wooldridge"]
stopifnot(nrow(broad_wooldridge) == 1L)
retained_support <- fread(file.path(src, "support.csv"))
mayor_events <- retained_support[treated == 1L & outcome == "mayor_attacks", sum(events)]
mayor_murders <- retained_support[treated == 1L & outcome == "mayor_murders", sum(events)]
lines <- c(lines, "", "INTERPRETACIÓN Y LÍMITES", 
  "Los resultados estrechos de alcaldes no ofrecen evidencia concluyente de un cambio asociado con la retirada. Su escasez limita fuertemente la información.",
  sprintf("Entre los 258 asignados retenidos hay sólo %d eventos graves contra alcaldes y %d asesinatos de alcaldes en toda la ventana 2018–2024, bajo el filtro principal del coautor.", mayor_events, mayor_murders),
  "El único asesinato registrado en un asignado fuera de CDMX que queda fuera de esta muestra corresponde a Tepeaca en 2018, sin intensidad fiscal observada. La pérdida de eventos por exclusiones se documenta en event_sample_attrition.csv.",
  "Al interpretar literalmente algunos puntos de los modelos lineales para eventos raros como efectos medios, la media contrafactual implícita sería negativa. Es una advertencia de escala y extrapolación, no una prueba formal que rechace tendencias paralelas; véase count_scale_diagnostics.csv.",
  "El agregado amplio del registro presenta un aumento diferencial en CGBS y en el contraste condicional de Wooldridge. No debe confundirse con ataques a alcaldes.",
  sprintf("En Wooldridge, el p bootstrap del agregado amplio es %s, Holm entre cuatro resultados es %s y Holm entre las doce referencias es %s.",
    format_p(broad_wooldridge$wild_p), format_p(broad_wooldridge$p_holm_outcomes), format_p(broad_wooldridge$p_holm_primary_12)),
  "CGBS es incondicional y usa incertidumbre basada en IF municipal; no incorpora estado-año. No transforma la focalización o el cambio de captura en asignación exógena.",
  "El RD de referencia para el agregado amplio tiene un intervalo que incluye cero. Los resultados de alcaldes en h=30 mil tienen sólo un municipio con evento debajo y ninguno encima.",
  "Los diagnósticos de tendencias medias previas y los perfiles completos se guardan para cada especificación aplicable. Su no rechazo no demuestra validez causal, especialmente con tres años previos y eventos raros.",
  "PPML: el agregado amplio converge, pero pierde municipios y observaciones sin eventos. Los ajustes estrechos de alcaldes no convergen o están separados; sus coeficientes numéricos no se entregan como estimaciones inferenciales.",
  "Los ciclos electorales, la captura diferencial, la focalización y las políticas concurrentes impiden atribuir automáticamente estas diferencias a FORTASEG.", "",
  "INFERENCIA Y REPRODUCCIÓN",
  "OLS: clustering estatal CRV1, t con G−1 grados de libertad y p bootstrap restringido Webb con 9,999 réplicas para contrastes resumen.",
  "Los IC de OLS son t por estado, no intervalos invertidos del bootstrap. CGBS y RD conservan sus propios IC. Todos los IC de las figuras son puntuales, sin ajuste simultáneo.",
  "Holm se entrega por bloques de cuatro resultados, para doce referencias y para toda la familia de contrastes resumen. No se selecciona una especificación por p.",
  "2025 figura sólo en la sensibilidad binaria 2018–2025 y en las cuentas descriptivas separadas. Su presencia en el CSV no certifica una captura homogénea con todos los años anteriores.",
  "Plan: Datos/metadata/veb_fortaseg_model_extension_plan_2026_10_26.md. Es una extensión exploratoria fijada antes de estas estimaciones, no un prerregistro.",
  "1. Rscript Codigo/03_build_panel/80_veb_fortaseg_exploratory_inputs.R",
  "2. Rscript Codigo/04_analysis/81_veb_fortaseg_exploratory_models.R --outcome=mayor_attacks",
  "   Repetir con mayor_murders, all_political_events y mayor_attacks_any_category.",
  "3. Rscript Codigo/04_analysis/81_veb_fortaseg_exploratory_models.R --summarize",
  "4. Ejecutar Codigo/tests/13_validate_veb_fortaseg_extension.py con el Python del entorno de trabajo.",
  "5. Rscript Codigo/05_figures_tables/82_veb_fortaseg_exploratory_results.R",
  sprintf("Comprobaciones independientes: %d/%d. Se concilian la agregación desde registros crudos, QR/CRV1, contrastes, draw accounting y Holm.", validation$passed, validation$checks),
  "Los SHA256 de las fuentes, insumos originales, salidas previas y manuscrito permanecen iguales. Validar cálculos no valida supuestos causales.", "")
writeLines(lines, file.path(dest, "LEEME_resultados_VEB.txt"), useBytes = TRUE)
jsonlite::write_json(list(reference_rows = nrow(refs), event_rows = nrow(dynamic),
  figure_data_sha256 = digest::digest(file = file.path(src, "reference_figure_data.csv"), algo = "sha256"),
  protected_sources_unchanged = TRUE, validation_checks = validation$checks),
  file.path(dest, "delivery_validation.json"), auto_unbox = TRUE, pretty = TRUE)
message("VEB figures and reference tables written to ", dest)
