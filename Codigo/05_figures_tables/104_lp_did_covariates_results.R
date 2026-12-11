# Informe sobre tendencias condicionales y soporte. Ejecutar los scripts 102 y 103 primero.
source("Codigo/utils/00_helpers.R", encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("data.table", "ggplot2", "ragg"))
out <- file.path(root, "output", "lp_did_covariates_2026_11_30")
read_result <- function(stem) {
  path <- file.path(out, paste0(stem, ".csv"))
  ids <- intersect(names(fread(path, nrows = 0)), c("cve_ent", "cvegeo"))
  fread(path, colClasses = list(character = ids), na.strings = "NA")
}
number <- function(x, k = 2L) ifelse(is.finite(x),
  sub("^-", "−", formatC(x, format = "f", digits = k, big.mark = if (k == 0L) "," else "")), "—")
signed <- function(x) ifelse(is.finite(x) & x > 0, paste0("+", number(x)), number(x))
md_table <- function(x) {
  row <- function(y) paste0("| ", paste(y, collapse = " | "), " |")
  c(row(names(x)), row(rep("---", ncol(x))), apply(as.data.frame(x), 1L, row), "")
}
w <- read_result("withdrawal_summary")[scope == "complete"]
estimated <- w[is.finite(adjusted)]
base <- read_result("baseline_covariates")
u <- merge(read_result("withdrawal_support"), base[, .(cvegeo, population_2010)], by = "cvegeo")
e <- read_result("entry_summary")
entry <- e[scenario == "all_complete"]
supported <- e[scenario == "inside_hull"]
h0 <- entry[horizon == 0]
support0 <- supported[horizon == 0]
leave <- read_result("entry_omit_state")[horizon == 0L & scenario == "inside_hull"]
stat <- u[complete_x == TRUE, {
  tc <- population_2010[treated]
  cc <- population_2010[!treated]
  .(n_treated = length(tc), n_controls = length(cc),
    in_population_range = if (length(cc)) sum(tc >= min(cc) & tc <= max(cc)) else 0L,
    in_joint_hull = sum(in_hull & treated), smallest_treated = if (length(tc)) as.numeric(min(tc)) else NA_real_,
    largest_control = if (length(cc)) as.numeric(max(cc)) else NA_real_)
}, by = cve_ent]
coverage <- merge(w[, .(cve_ent, state_name, n_treated, n_controls)], stat,
  by = c("cve_ent", "n_treated", "n_controls"), all.x = TRUE)
coverage[is.na(in_joint_hull), `:=`(in_joint_hull = 0L, in_population_range = 0L)]
stopifnot(nrow(coverage) == 8L, all(coverage$in_joint_hull <= coverage$in_population_range),
          !anyDuplicated(coverage$cve_ent))
fwrite(coverage, file.path(out, "withdrawal_population_support.csv"), na = "NA")
pop_table <- coverage[, .(Entidad = state_name, `Asignados / controles con X` = paste(n_treated, n_controls, sep = " / "),
  `Población mínima asignados` = number(smallest_treated, 0), `Población máxima controles` = number(largest_control, 0),
  `Asignados en envolvente` = in_joint_hull)]
fmt_pair <- function(x, y) paste(number(x), number(y), sep = " → ")
w_tab <- estimated[, .(Entidad = state_name, `RMS cambios previos, sin → con X` = fmt_pair(annual_pre_unadjusted_rms, annual_pre_adjusted_rms),
  `RMSE 2019–20, sin → con X` = fmt_pair(holdout_unadjusted_rms, holdout_adjusted_rms),
  `RMSE con pendientes congeladas` = number(holdout_frozen_adjusted_rms),
  `Brecha 2021–24, sin → con X` = paste(signed(unadjusted), signed(adjusted), sep = " → "),
  `Error estándar, sin → con X` = fmt_pair(unadjusted_se, adjusted_se))]
entry_table <- entry[, .(Horizonte = horizon, `Asignados originales / completos / dentro` =
  paste(original_n_treated, n_treated, n_treated_in_hull, sep = " / "),
  `LP mismo grupo, sin → con X` = paste(signed(raw), signed(adjusted), sep = " → "),
  `Cambio g−2 a g−1, sin → con X` = paste(signed(raw_pre1), signed(adjusted_pre1), sep = " → "),
  `Cambio g−3 a g−2, sin → con X` = paste(signed(raw_pre2), signed(adjusted_pre2), sep = " → "))]
graph <- merge(u[complete_x == TRUE & cve_ent %chin% estimated$cve_ent],
  estimated[, .(cve_ent, state_name)], by = "cve_ent")
graph[, group_label := factor(treated, c(FALSE, TRUE), c("Sin asignación 2016–2020", "Con asignación en 2020"))]
fig <- ggplot(graph, aes(population_2010, illiteracy_pct_2010, shape = group_label, colour = group_label)) +
  geom_point(size = 2.4, alpha = .9) + facet_wrap(vars(state_name), nrow = 1L) +
  scale_x_log10(breaks = c(1e4, 1e5, 1e6), labels = c("10 mil", "100 mil", "1 millón")) +
  scale_colour_manual(values = c("#225b74", "#ae5429")) + scale_shape_manual(values = c(1, 17)) +
  labs(title = "Tamaño y analfabetismo antes de FORTASEG",
    subtitle = "Municipios elegibles para el ajuste estatal del retiro. Cada punto representa un municipio.",
    x = "Población de 2010 (escala logarítmica)", y = "Analfabetismo, 15 años o más (%)",
    colour = NULL, shape = NULL, caption = "Fuente: CONAPO, indicadores municipales de marginación de 2010.") +
  theme_minimal(base_size = 12) +
  theme(panel.grid.minor = element_blank(), legend.position = "top", legend.justification = "left",
    strip.text = element_text(face = "bold", hjust = 0), plot.title = element_text(face = "bold"),
    plot.title.position = "plot", plot.caption.position = "plot", plot.caption = element_text(hjust = 0))
ggsave(file.path(out, "soporte_retiro.png"), fig, device = ragg::agg_png, width = 10,
       height = 4.6, units = "in", dpi = 175, bg = "white")

report <- c("# ¿Mejora LP-DiD al condicionar en características municipales?", "",
  "**Las dos covariables basales no dan mayor credibilidad causal al contraste fiscal.** Para el retiro hay una separación por tamaño municipal en los estados con controles y datos completos. En la primera asignación se pueden hacer unas pocas comparaciones sin extrapolar, pero en la muestra amplia el ajuste aumenta las dos divergencias anteriores al ingreso.", "",
  "## Qué se condiciona y cómo se evalúa", "",
  "Antes de evaluar resultados se eligieron dos características del municipio medidas en 2010: logaritmo natural de la población censal y porcentaje de residentes de 15 años o más analfabetos. El tamaño es pertinente para la selección municipal a FORTASEG y el analfabetismo capta rezago educativo inicial. Ninguna depende de los resultados usados como placebos. En la base hay datos conjuntos para 126 de 132 municipios de las ocho entidades, incluidas unidades sin serie de gasto elegible. Una clave municipal ausente en 2010 queda sin dato. [Base municipal](baseline_covariates.csv) · [Fuente y definiciones de CONAPO](https://www.conapo.gob.mx/work/models/CONAPO/indices_margina/2010/anexoc/AnexoC.pdf)", "",
  "Para cada horizonte se estima el cambio esperado de gasto en los municipios de comparación a partir de las dos covariables. Se predice ese cambio para cada municipio asignado y se promedia la diferencia entre su cambio observado y su predicción. El resultado sin ajuste usa exactamente las mismas unidades. El supuesto causal es que, en ausencia del cambio de política y a iguales características basales, los dos grupos habrían tenido el mismo cambio medio. Hace falta además especificar bien la relación en los controles, contar con soporte para los tratados, ausencia de anticipación y derrames, y una medición comparable del gasto. Los placebos evalúan implicaciones observables de ese supuesto. [Dube, Girardi, Jordà y Taylor, sección 4.1.1](https://doi.org/10.1002/jae.70000)", "",
  "En cada comparación local se comprueba si las dos características de cada tratado caen en la envolvente convexa de los controles, es decir, si alguna combinación con pesos no negativos de esos controles reproduce el par de características. También se estima un contraste restringido a los tratados que cumplen esa condición. Se trata de soporte empírico en estas muestras. Incluso dentro de la envolvente, las pendientes lineales y la escasez de vecinos pueden afectar el resultado.", "",
  "## Retiro en 2021", "",
  "Se conserva el LP de fecha común con base 2020. El gasto son pesos de 2020 por habitante. Se ajustan pendientes distintas por estado y horizonte usando exclusivamente municipios sin asignación en 2016–2020. Los conteos siguientes corresponden a datos fiscales elegibles y ambas covariables observadas.", "", md_table(pop_table),
  "Bacalar era el único comparador fiscal de Quintana Roo y carece de covariables censales de 2010. Baja California Sur y Tabasco conservan sólo un comparador cada uno, insuficiente para estimar dos pendientes estatales. Tabasco mantiene la corrección documental que excluyó a Jonuta, y sigue expuesto al desglose intermitente de la nómina de Tacotalpa. Baja California y Ciudad de México carecían de una comparación elegible en el ejercicio original. [Muestra y soporte](withdrawal_support.csv) · [Auditoría de Tacotalpa y Jonuta](../tabasco_2022_2026_11_28/RESULTADOS.md)", "",
  "![Población y analfabetismo basales en tres estados](soporte_retiro.png)", "",
  "En los tres estados con pendientes estimables, todos los asignados superan en población al control más grande de su estado. Así, cada brecha ajustada de esta tabla depende de proyectar la relación de los controles fuera de los tamaños observados. No hay estimación de retiro en una muestra de tratados dentro de la envolvente.", "", md_table(w_tab),
  "El primer diagnóstico resume en raíz cuadrática media las diferencias de cambios anuales 2015→2016 a 2019→2020. El segundo reserva los resultados de los asignados en 2019 y 2020, usa base 2018 y aprende la pendiente del cambio observado en los controles de cada año reservado. En la tercera columna las pendientes quedan congeladas: se estiman con el cambio anual medio de los controles de 2015 a 2018 y sólo se actualiza el cambio medio contemporáneo de los controles. Las últimas dos columnas resumen el gasto posterior al retiro. Todas las columnas de magnitud monetaria están en pesos de 2020 por habitante. Durante buena parte de la etapa previa al retiro FORTASEG estaba vigente.", "",
  "Guanajuato muestra una mejora pequeña del ajuste previo al permitir pendientes contemporáneas. Con pendientes congeladas aumenta su error frente al modelo sin covariables. Colima muestra el patrón inverso entre las dos versiones de predicción y Sinaloa empeora con ambas. En los tres estados aumenta el error estándar del contraste posterior. La divergencia de los resultados según la versión de predicción desaconseja elegir el ajuste después de mirar el error.", "",
  "En el promedio posterior se usa un cambio cuatrienal por municipio. El error estándar ajustado combina la varianza entre tratados de la diferencia observada menos predicha y la incertidumbre de la predicción de los controles, con HC3. Los intervalos puntuales usan una t con el menor de los grados de libertad de los dos grupos (asignados menos uno y controles menos tres). La aproximación supone independencia entre municipios y no cubre el error funcional por extrapolación ni shocks locales correlacionados. [Trayectorias, errores estándar y pesos de extrapolación](withdrawal_results.csv)", "",
  "## Primera asignación y permanencia hasta cada horizonte", "",
  "Se conserva la regla de historia del LP original. En cada celda de estado y año de ingreso g, los tratados entran por primera vez y permanecen asignados hasta g+h. Los controles permanecen sin asignación hasta ese año. Los datos requeridos son las dos covariables, el cambio posterior y dos cambios anuales previos adyacentes. Para 2016 se reconstruyó EFIPEM 2013 con las nueve partidas y el denominador del proyecto. Los dos placebos usan 2013→2014 y 2014→2015 para esa cohorte. Comparten el nivel de gasto de 2014.", "",
  "Por horizonte se ajusta un intercepto para cada celda estado–cohorte y dos pendientes comunes entre celdas. Cada uso de un control cuenta una vez en el ajuste. Cada tratado tiene igual peso en la brecha final. Las celdas con un solo control toman prestadas pendientes de otras celdas y carecen de información propia para estimarlas. Para cada placebo se vuelve a estimar la relación sólo con los cambios previos de los controles.", "", md_table(entry_table),
  sprintf(paste("En el año de entrada, el LP anterior incluía %d tratados (brecha %s). En los %d con controles, covariables y ambos cambios previos, el LP sin ajustar es %s y el ajustado %s.",
    "La magnitud de ambos placebos empeora. También crece la raíz de la media ponderada de los placebos al cuadrado por celda, de %s a %s en el año inmediatamente anterior y de %s a %s un año antes. Esto evita atribuir la conclusión a cancelaciones entre estados y cohortes."),
    h0$original_n_treated, signed(h0$original_raw), h0$n_treated, signed(h0$raw), signed(h0$adjusted),
    number(h0$rms_pre1_raw), number(h0$rms_pre1_adjusted), number(h0$rms_pre2_raw), number(h0$rms_pre2_adjusted)), "",
  sprintf(paste("Dentro de la envolvente quedan %d tratados al entrar (seis de Guanajuato y uno de Sinaloa, cohorte 2016), %d a un año y ninguno a los horizontes dos a cuatro.",
    "En los siete iniciales la brecha pasa de %s a %s. El placebo inmediato pasa de %s a %s y el anterior de %s a %s. Al quitar y volver a ajustar por separado cada uno de los dos estados, la brecha ajustada se mueve entre %s y %s.",
    "El rango mide sensibilidad geográfica. La escasez de estados y la reutilización de controles entre cohortes limitan la inferencia de la entrada. [Resultados por horizonte y soporte](entry_summary.csv) · [Exclusiones estatales](entry_omit_state.csv)"),
    support0$n_treated, supported[horizon == 1L, n_treated], signed(support0$raw), signed(support0$adjusted),
    signed(support0$raw_pre1), signed(support0$adjusted_pre1), signed(support0$raw_pre2), signed(support0$adjusted_pre2),
    signed(min(leave$adjusted)), signed(max(leave$adjusted))), "",
  "La diferencia de soporte entre entrada y retiro se debe en parte a quién puede actuar como control. En la entrada un futuro beneficiario puede servir de comparación antes de su primera asignación. En el retiro se exige que nunca haya tenido asignación en 2016–2020. La asignación identifica un derecho presupuestario y la medida fiscal capta el gasto registrado en partidas identificables. Los resultados son específicos de estas definiciones, del ajuste lineal y de los estados de alta cobertura.", "",
  "## Reproducción", "",
  "Desde la raíz del proyecto, con las salidas del [LP-DiD anterior](../lp_did_2026_11_30/RESULTADOS.md) disponibles.", "",
  "```sh", "Rscript Codigo/03_build_panel/102_lp_did_baseline_covariates.R",
  "Rscript Codigo/04_analysis/102_lp_did_withdrawal_covariates.R", "Rscript Codigo/04_analysis/103_lp_did_entry_covariates.R",
  "Rscript Codigo/tests/21_validate_lp_covariates.R", "Rscript Codigo/05_figures_tables/104_lp_did_covariates_results.R", "```", "",
  "Las fuentes y sus huellas constan en los manifiestos de [covariables](baseline_inputs.csv), [retiro](withdrawal_inputs.csv) y [primera asignación](entry_inputs.csv). Los [municipios por cohorte](entry_members.csv), los [coeficientes](entry_coefficients.csv) y las [predicciones por municipio asignado](entry_predictions.csv) permiten reconstruir las comparaciones.")
writeLines(report, file.path(out, "RESULTADOS.md"), useBytes = TRUE)
