source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
load_required_packages(c("data.table", "ggplot2"))
read_result <- function(suffix) data.table::fread(file.path(processed_dir, "models",
  paste0("rd_event_sensitivity_", suffix, ".csv")))
events <- read_result("events")
cs <- read_result("confidence_sets")
original <- read_result("original_intervals")
support <- read_result("support")
attempts <- read_result("grid_attempts")
audit <- data.table::fread(file.path(processed_dir, "diagnostics",
  "rd_event_sensitivity_validation_checks.csv"))
stopifnot(nrow(events) == 42L, nrow(cs) == 48L, all(cs$status == "ok"), all(audit$passed))
ids <- c("security_log", "security_pc", "inegi_homicide", "sesnsp_homicide",
         "total_crime", "narcomenudeo")
labels <- c("Security spending\nlog(1 + real MXN per capita)",
            "Security spending\nreal-2020 MXN per capita",
            "INEGI homicide deaths\nper 100,000 residents",
            "SESNSP intentional homicide\nper 100,000 residents",
            "Total recorded crime\nper 100,000 residents",
            "Recorded retail-drug offenses\nper 100,000 residents")
names(labels) <- ids
spanish <- c("Gasto en seguridad: log(1 + pesos por habitante)",
             "Gasto en seguridad: pesos de 2020 por habitante", "Homicidios INEGI",
             "Homicidio doloso SESNSP", "Delitos totales registrados", "Narcomenudeo registrado")
events[, panel_label := factor(labels[outcome_id], levels = labels)]
cs[, panel_label := factor(labels[outcome_id], levels = labels)]
fig_dir <- file.path(root, "LaTeX", "figures", "models")
dir.create(fig_dir, recursive = TRUE, showWarnings = FALSE)
theme_rd <- function() ggplot2::theme_minimal(base_size = 10) +
  ggplot2::theme(panel.grid.minor = ggplot2::element_blank(),
    strip.text = ggplot2::element_text(face = "bold"),
    plot.title = ggplot2::element_text(face = "bold", size = 14),
    plot.subtitle = ggplot2::element_text(color = "#475569", margin = ggplot2::margin(b = 10)),
    plot.caption = ggplot2::element_text(hjust = 0, size = 8.5, color = "#475569"),
    plot.margin = ggplot2::margin(14, 16, 14, 14))
ref <- unique(events[, .(outcome_id, panel_label)])
ref[, `:=`(year = 2020L, estimate_bc = 0)]
trajectory <- data.table::rbindlist(list(events[, .(outcome_id, panel_label, year, estimate_bc)], ref))
data.table::setorder(trajectory, outcome_id, year)
p_event <- ggplot2::ggplot(events, ggplot2::aes(year, estimate_bc)) +
  ggplot2::geom_hline(yintercept = 0, linetype = 2, color = "#64748b", linewidth = .4) +
  ggplot2::geom_vline(xintercept = 2020.5, color = "#94a3b8", linewidth = .5) +
  ggplot2::geom_line(data = trajectory, color = "#0f4c81", linewidth = .55) +
  ggplot2::geom_errorbar(ggplot2::aes(ymin = estimate_bc - qnorm(.975) * se_robust,
                                    ymax = estimate_bc + qnorm(.975) * se_robust),
                       width = .12, color = "#0f4c81", linewidth = .55) +
  ggplot2::geom_point(color = "#0f4c81", size = 1.9) +
  ggplot2::geom_point(data = ref, shape = 1, color = "#64748b", size = 2.2) +
  ggplot2::facet_wrap(~panel_label, scales = "free_y", ncol = 2) +
  ggplot2::scale_x_continuous(breaks = 2017:2024) +
  ggplot2::labs(title = "Evolution of population-threshold discontinuities",
    subtitle = "Annual change relative to 2020; fixed 2020 rule score and outcome-specific balanced 2017-2024 samples",
    x = "Outcome reference year", y = "Change in the discontinuity (panel-specific units)",
    caption = "Bias-corrected local linear RD; triangular kernel, h = 30,000, b = 45,000. Pointwise 95% RBC intervals with state clusters.\nThe open 2020 point is a normalization. The vertical line marks withdrawal; pre-years still had the subsidy. Fixed population denominator.") +
  theme_rd()
ggplot2::ggsave(file.path(fig_dir, "rd_event_discontinuity_trajectory.png"), p_event,
               width = 11.5, height = 8.2, dpi = 300, bg = "white")
bonf <- cs[family == "bonferroni_six"]
p_sensitivity <- ggplot2::ggplot(bonf, ggplot2::aes(Mbar)) +
  ggplot2::geom_ribbon(ggplot2::aes(ymin = ci_low, ymax = ci_high), fill = "#dbeafe") +
  ggplot2::geom_line(ggplot2::aes(y = ci_low), color = "#0f4c81", linewidth = .7) +
  ggplot2::geom_line(ggplot2::aes(y = ci_high), color = "#0f4c81", linewidth = .7) +
  ggplot2::geom_point(ggplot2::aes(y = ci_low), color = "#0f4c81", size = 1.8) +
  ggplot2::geom_point(ggplot2::aes(y = ci_high), color = "#0f4c81", size = 1.8) +
  ggplot2::geom_hline(yintercept = 0, linetype = 2, color = "#475569", linewidth = .45) +
  ggplot2::facet_wrap(~panel_label, scales = "free_y", ncol = 2) +
  ggplot2::scale_x_continuous(breaks = c(0, .5, 1, 2)) +
  ggplot2::labs(title = "Sensitivity to changes in the counterfactual discontinuity",
    subtitle = "Mean 2021-2022 relative to 2020; C-LF confidence sets with Bonferroni adjustment over six outcomes",
    x = "Relative-magnitude bound (Mbar)", y = "Confidence-set limits (panel-specific units)",
    caption = "HonestDiD 0.2.8, DeltaRM, alpha = 0.05/6. All sets include zero. Points show evaluated bounds; lines interpolate for display.\nGrid endpoints approximate the confidence sets. Sensitivity does not validate RD continuity or isolate FORTASEG from concurrent policies.") +
  theme_rd()
ggplot2::ggsave(file.path(fig_dir, "rd_event_honestdid_bonferroni.png"), p_sensitivity,
               width = 11.5, height = 8.2, dpi = 300, bg = "white")

memo <- c("# Sensibilidad temporal del salto poblacional: retirada de FORTASEG en 2021", "",
  "Fecha: 9 de septiembre de 2026. Nota generada por `Codigo/05_figures_tables/60_rd_event_sensitivity_figures.R` a partir de las salidas del estimador 60 y la prueba independiente 08.", "",
  "Ningún resultado excluye cero con ajuste Bonferroni sobre los seis resultados en los valores de sensibilidad examinados. Con Mbar = 0.5, tampoco lo excluye ningún conjunto marginal del 95%. El indicio negativo de homicidio SESNSP bajo estabilidad exacta del contrafactual es limítrofe y no resiste esta relajación. Los intervalos amplios no establecen un efecto nulo: cuantifican lo poco que permite concluir el diseño sin restricciones temporales fuertes.", "",
  "## Contraste y alcance", "",
  "Se estiman siete cambios anuales en el salto poblacional respecto de 2020, usando la regla histórica de 2020 y una muestra balanceada 2017–2024 por resultado. El parámetro resumido es el promedio de 2021–2022 menos 2020. Difiere del contraste principal anterior, que promedia 2019–2020 como referencia, y exige más años completos. No debe compararse su precisión con la anterior como si sólo cambiara el estimador.", "",
  "Los denominadores son la población fija de la regla 2020. Se conservan las definiciones del panel 19 y sus faltantes/apagones SESNSP. Los modelos son formas reducidas locales lineales, kernel triangular, h = 30,000, b = 45,000, corrección cuadrática del sesgo e inferencia RBC por vecinos con clusters por estado. No se estiman cocientes fuzzy ni efectos por peso retirado en esta extensión.", "",
  "## Resultados y sensibilidad", "",
  "Intervalos originales con referencia 2020 y conjuntos C-LF de HonestDiD. El ajuste Bonferroni usa alpha = 0.05/6 para cada Mbar fijado; no es una banda simultánea sobre toda la rejilla de supuestos. Las tasas son por 100,000 habitantes fijos.", "",
  "| Resultado | Estimación | IC original Bonferroni | C-LF Mbar = 0.5 Bonferroni | C-LF Mbar = 1 Bonferroni | N debajo / arriba |",
  "|---|---:|---:|---:|---:|---:|")
for (i in seq_along(ids)) {
  id <- ids[i]
  oi <- original[outcome_id == id & family == "bonferroni_six"]
  c_half <- cs[outcome_id == id & family == "bonferroni_six" & Mbar == .5]
  c_one <- cs[outcome_id == id & family == "bonferroni_six" & Mbar == 1]
  s <- support[outcome_id == id]
  memo <- c(memo, sprintf("| %s | %.3f | [%.3f, %.3f] | [%.3f, %.3f] | [%.3f, %.3f] | %d / %d |",
    spanish[i], oi$target_estimate, oi$lb, oi$ub, c_half$ci_low, c_half$ci_high,
    c_one$ci_low, c_one$ci_high, s$n_left_h, s$n_right_h))
}
hom <- original[outcome_id == "sesnsp_homicide" & family == "marginal"]
h0 <- cs[outcome_id == "sesnsp_homicide" & family == "marginal" & Mbar == 0]
memo <- c(memo, "", sprintf(
  "Homicidio SESNSP: estimación %.3f, IC original marginal [%.3f, %.3f]. El conjunto C-LF Mbar = 0 marginal tiene límites de rejilla [%.3f, %.3f], pero su paso numérico es %.3f. Por esta cercanía, no se declara exclusión de cero a partir de esos puntos discretos: se guarda una regla conservadora que extiende cada componente un paso antes de clasificarla. Esta cuestión no afecta la conclusión Bonferroni ni la sensibilidad Mbar = 0.5, cuyos límites abarcan cero claramente.",
  hom$target_estimate, hom$lb, hom$ub, h0$ci_low, h0$ci_high, h0$grid_spacing), "",
  "## Qué se está restringiendo", "",
  "La sensibilidad aplica las restricciones DeltaRM por defecto de [HonestDiD](https://github.com/asheshrambachan/HonestDiD): limita los cambios post de la desviación contrafactual respecto del máximo cambio previo. Mbar = 0 exige que esa desviación no cambie después de la retirada; Mbar = 1 permite cambios hasta la magnitud previa. La incertidumbre de los coeficientes previos se incorpora mediante la matriz conjunta; no se sustituyen por tendencias conocidas. No se imponen signos ni monotonía.", "",
  "Los periodos 2017–2020 corresponden a un programa activo. El contrafactual relevante es cómo habría evolucionado el salto si FORTASEG hubiera continuado. Las restricciones de [Rambachan y Roth (2023)](https://doi.org/10.1093/restud/rdad018) permiten examinar esa sensibilidad, pero no prueban continuidad del RD, ausencia de anticipación, exclusión de instrumentos, ausencia de políticas concurrentes ni validez de trasladar una regla histórica a un efecto exclusivo de la desaparición. Tampoco identifican el efecto de eliminar gasto realmente ejecutado: aquí el insumo de tratamiento previo sigue siendo la asignación/convenio de 2020.", "",
  "## Auditoría de cálculo y resolución", "",
  sprintf("Las seis matrices de covarianza son positivas definidas sin modificaciones de autovalores. Las 18 combinaciones lineales prefijadas coinciden con varianzas y coeficientes RBC directos. La prueba 08 reconstruye además cada matriz por polarización alternativa con sumas y diferencias, verifica los siete eventos y contrasta el wrapper público C-LF para los seis resultados. Pasaron %d/%d comprobaciones independientes.", sum(audit$passed), nrow(audit)), "",
  sprintf("Se guardan %d conjuntos y %d intentos de rejilla; expansiones requeridas: %d. La rejilla inicial contiene 1000 puntos entre ±20 errores estándar del objetivo. La única expansión corresponde a homicidio SESNSP, Mbar = 2, alpha = 0.05/6: se duplicó el alcance y se usaron 1999 puntos para conservar el paso. La advertencia original sobre un extremo abierto se conserva y los conjuntos finales no tocan los extremos. No hubo conjuntos vacíos ni disjuntos en esta ejecución. Tiempo acumulado de sensibilidad: %.1f segundos.",
    nrow(cs), nrow(attempts), sum(cs$expansions), sum(cs$elapsed_seconds)), "",
  "El universo completo balanceado consta de 1851 municipios en gasto, 2457 en INEGI y 957 en SESNSP; dentro de h las muestras son las mostradas en la tabla. Las ventanas h/b contienen respectivamente 29/30 estados en gasto, 29/31 en INEGI y 28/31 en SESNSP. La pérdida de observaciones por balance temporal limita la población a la que se pueden referir los resultados.", "",
  "La inferencia usa la aproximación normal conjunta y supuestos de suavidad del RD con corrección de sesgo; disponer de 28–29 clusters efectivos no convierte esa aproximación en una garantía exacta en muestra finita. HonestDiD no corrige por sí mismo esa limitación de la primera etapa de estimación.", "",
  "## Reproducción y archivos", "",
  "```sh", "Rscript Codigo/04_analysis/60_rd_event_sensitivity.R",
  "Rscript Codigo/tests/08_validate_rd_event_sensitivity.R",
  "Rscript Codigo/05_figures_tables/60_rd_event_sensitivity_figures.R", "```", "",
  "El estimador guarda coeficientes, covarianza, muestras, soporte, oráculos, intervalos originales, puntos y componentes de confianza, intentos y checkpoints bajo `Datos/processed/models/rd_event_sensitivity_*`. Los hashes MD5 cubren el panel, el estimador y el plan; los checkpoints verifican también la matriz conjunta. La semilla es 20260909. Los archivos 19, 56 y 58 y el manuscrito no se modificaron.", "",
  "Figuras: `LaTeX/figures/models/rd_event_discontinuity_trajectory.png` y `rd_event_honestdid_bonferroni.png`. Los intervalos anuales de la primera son puntuales; la segunda muestra Bonferroni por resultado para cada valor de sensibilidad. Las líneas entre puntos de Mbar sólo interpolan visualmente los valores evaluados.")
writeLines(memo, file.path(root, "Datos", "metadata", "rd_event_sensitivity_results_2026_09_09.md"), useBytes = TRUE)
message("Generated two figures and the reproducible event-sensitivity results note.")
