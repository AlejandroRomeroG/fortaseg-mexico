# Tablas y figura de las aplicaciones fiscales de LP-DiD.
source("Codigo/utils/00_helpers.R", encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("data.table", "ggplot2", "ragg"))
out <- file.path(root, "output", "lp_did_2026_11_30")
results <- function(name) {
  path <- file.path(out, paste0(name, ".csv"))
  cols <- intersect(names(fread(path, nrows = 0)), "cve_ent")
  fread(path, colClasses = list(character = cols), na.strings = "NA")
}
num <- function(x) ifelse(is.finite(x), sub("^-", "−", formatC(x, format = "f", digits = 2)), "—")
signed <- function(x) ifelse(is.finite(x) & x > 0, paste0("+", num(x)), num(x))
table_md <- function(tab) {
  line <- function(x) paste0("| ", paste(x, collapse = " | "), " |")
  c(line(names(tab)), line(rep("---", ncol(tab))), apply(as.data.frame(tab), 1L, line), "")
}
s <- results("withdrawal_summary")
p <- results("withdrawal_paths")
e <- results("entry_summary")[scope == "all_cohorts"]
late <- results("entry_summary")[scope == "post_2016_cohorts"]
fixed <- results("entry_fixed_cohort")
items <- results("withdrawal_tabasco_items")[year == 2022L]
hold <- results("withdrawal_holdout")
valid <- s[is.finite(estimate)]
multi <- valid[n_controls > 1]
stopifnot(nrow(s) == 8L, nrow(p) == 80L, identical(e$horizon, 0:4), identical(fixed$horizon, 0:4),
          all(fixed$estimate == fixed$estimate_on_placebo_sample | abs(fixed$estimate - fixed$estimate_on_placebo_sample) < 1e-8))
s_tab <- s[, .(Entidad = state_name, `Asignados / controles` = paste(n_treated, n_controls, sep = " / "),
  `RMSE LP` = num(rmse_lp), `RMSE con base 2015–18` = num(rmse_premean), `RMSE SDID¹` = num(rmse_sdid), `Media LP` = signed(estimate),
  `Media con base 2015–20` = signed(premean_estimate), `Media SDID¹` = signed(sdid_estimate))]
it <- multi[, .(Entidad = state_name, `LP 2021–24` = signed(estimate),
  `IC puntual 95%` = paste(num(low), num(high), sep = " a "),
  `Mínimo al omitir un control` = signed(omit_min), `Máximo al omitir un control` = signed(omit_max),
  `Máx. diferencia previa absoluta vs. 2020` = num(max_abs_prior))]
gt <- s[state_name == "Guanajuato"]
tab_gap <- p[state_name == "Tabasco" & year == 2022L, estimate]
pay <- items[category_description == "Seguridad pública y tránsito", estimate]
et <- merge(e, fixed[, .(horizon, fixed_est = estimate)], by = "horizon")
entry_table <- et[, .(Horizonte = horizon, Asignados = n_treated, `Controles únicos` = n_unique_controls,
  `Asignados de 2016` = n_treated_2016, `LP observado` = signed(estimate),
  `Asignados con placebo` = n_treated_pre, `Placebo previo` = signed(placebo),
  `LP en muestra del placebo` = signed(estimate_on_placebo_sample), `LP con composición fija` = signed(fixed_est))]

graph <- melt(p[year >= 2021 & is.finite(estimate)],
  id.vars = c("state_name", "year"), measure.vars = c("estimate", "sdid_gap"),
  variable.name = "design", value.name = "gap")
graph[, design := factor(design, levels = c("estimate", "sdid_gap"),
                         labels = c("LP-DiD, base 2020", "Referencia del ejercicio sintético"))]
fig <- ggplot(graph, aes(year, gap, colour = design, linetype = design, shape = design)) +
  geom_hline(yintercept = 0, colour = "#a1aaaa", linewidth = .35) +
  geom_line(linewidth = .75) + geom_point(size = 2.2) +
  facet_wrap(vars(state_name), ncol = 3, scales = "free_y") +
  scale_x_continuous(breaks = 2021:2024, minor_breaks = NULL) +
  scale_colour_manual(values = c("#176158", "#ad552e")) +
  scale_shape_manual(values = c(16, 1)) +
  labs(title = "Brecha de gasto después del retiro de FORTASEG",
    subtitle = "Pesos de 2020 por habitante. La escala vertical varía por estado.",
    x = NULL, y = NULL, colour = NULL, linetype = NULL, shape = NULL,
    caption = "Tabasco, Quintana Roo y Baja California Sur tienen un solo municipio de comparación.\nEn esos estados la referencia del ejercicio sintético usa el promedio de 2015–2020 como base.") +
  theme_minimal(base_size = 12) +
  theme(panel.grid.minor = element_blank(), panel.grid.major.x = element_blank(),
        legend.position = "top", legend.justification = "left", strip.text = element_text(face = "bold", hjust = 0),
        plot.title = element_text(face = "bold"), plot.title.position = "plot", plot.caption.position = "plot",
        plot.caption = element_text(hjust = 0))
ggsave(file.path(out, "retiro_por_estado.png"), fig, device = ragg::agg_png, width = 10.5,
       height = 6.1, units = "in", dpi = 170, bg = "white")
msg <- c("# LP-DiD y el gasto municipal en seguridad", "",
  sprintf(paste("**Para el retiro, LP-DiD no ofrece una mejora sistemática.** Al reservar 2019 y 2020, reduce la raíz del error cuadrático medio (RMSE) en %d de %d estados comparables y en %d de los %d con varios controles.",
    "La coincidencia de fechas de retiro hace que cada proyección local sea el DiD convencional de dos grupos para ese año.",
    "Para la primera asignación, LP-DiD permite construir un grupo de comparación válido respecto del historial de FORTASEG en cada horizonte. Persisten diferencias fiscales previas importantes."), valid[, sum(rmse_lp < rmse_sdid)], nrow(valid), multi[, sum(rmse_lp < rmse_sdid)], nrow(multi)), "",
  "El desenlace es el gasto amplio identificado en las nueve partidas de seguridad de EFIPEM, en pesos de 2020 por habitante de la población municipal histórica fija. La exposición es la asignación documentada. Se conserva el umbral previo de más de 35% de cobertura municipio-año y la corrección del padrón de Tabasco. Los resultados describen gasto registrado. [Diseño fiscal estatal](../../Datos/metadata/high_coverage_sdid_2026_11_27.md) · [Auditoría de Tabasco](../tabasco_2022_2026_11_28/RESULTADOS.md)", "",
  "## Retiro nacional de 2021", "",
  "Para cada año y estado se estima el coeficiente de asignación 2020 en una regresión del cambio municipal de gasto respecto de 2020 sobre una constante y el indicador de grupo. Se comparan los asignados con los municipios de su mismo estado sin asignación documentada en 2016–2020. Ambos grupos usan pesos iguales por municipio y mantienen la muestra fiscal elegible del ejercicio sintético. Los beneficiarios exclusivamente anteriores a 2020 quedan fuera. La base de 2020 tiene coeficiente cero por construcción. Los contrastes 2015–2019 respecto de 2020 se produjeron antes del retiro, con el programa vigente desde 2016.", "",
  "En la validación, el LP usa la última brecha de nivel disponible en 2018 y el gasto contemporáneo de los controles para predecir la media de los asignados en 2019 y 2020. El SDID aprende sus pesos y su ajuste de nivel en 2015–2018. Ambos ven el mismo periodo disponible y ninguno usa los resultados de los asignados en los dos años reservados para ajustar su predicción. Estos errores evalúan la estabilidad previa de la comparación. [Errores anuales](withdrawal_holdout.csv)", "",
  table_md(s_tab),
  "¹ Con varios controles, la referencia es el SDID ya estimado. Con un solo control es un DiD bilateral con base previa promedio. En Tabasco se usa exclusivamente a Tacotalpa, según el convenio revisado para Jonuta. En Baja California hay asignados pero ningún control elegible. En Ciudad de México faltan registros fiscales elegibles para este diseño. Las medias posteriores cubren 2021–2024. La columna intermedia conserva pesos municipales iguales y sustituye la base 2020 por la media de 2015–2020. Permite distinguir el cambio de base del cambio de pesos.", "",
  "![Brecha anual por estado en las dos especificaciones](retiro_por_estado.png)", "",
  sprintf(paste("**Guanajuato.** El RMSE baja de %s a %s. Aun así, la brecha posterior pasa de %s con SDID a %s con LP.",
    "En Colima la predicción empeora; en Sinaloa ambos errores son de magnitud parecida. En Baja California Sur y Tabasco, donde LP reduce el error con un único comparador, el cambio entre métodos proviene exclusivamente del año base."),
    num(gt$rmse_sdid), num(gt$rmse_lp), signed(gt$sdid_estimate), signed(gt$estimate)), "",
  sprintf(paste("**Tabasco.** En 2022 la brecha LP es %s frente a 2020. La nómina «Seguridad pública y tránsito» explica %s y las ocho partidas restantes suman %s.",
    "La auditoría municipal documentó gasto de personal de seguridad en Tacotalpa en años en que EFIPEM no lo desglosó. La discontinuidad de medición persiste al cambiar de estimador. [Partidas del LP](withdrawal_tabasco_items.csv) · [Fuentes contables](../tabasco_2022_2026_11_28/FUENTES_CONTABLES.md)"),
    signed(tab_gap), signed(pay), signed(tab_gap - pay)), "",
  table_md(it),
  "Los intervalos de Welch para las medias son puntuales. Primero se promedian los cuatro cambios dentro de cada municipio y luego se calcula la varianza entre municipios de cada brazo. Esto conserva la dependencia temporal de la trayectoria individual. Condicionan en las entidades observadas, suponen independencia entre municipios y no cubren perturbaciones correlacionadas, selección o cambios de registro. Se omiten con un único control. La exclusión sucesiva de cada control mide influencia. Con un solo comparador la exclusión deja el contraste sin identificar. [Trayectorias y errores estándar](withdrawal_paths.csv) · [Exclusiones municipales](withdrawal_omissions.csv)", "",
  "El contraste identifica un efecto diferencial del retiro sólo si, de haber continuado FORTASEG, ambos grupos habrían tenido cambios paralelos. También exige ausencia de anticipación, derrames y cambios diferenciales de medición. Ningún municipio siguió teniendo FORTASEG después de 2020. El año de pandemia entra en todas las diferencias con base 2020. El gasto de los controles y la corrección de nivel pueden producir predicciones fiscalmente imposibles, como las negativas de Quintana Roo en 2023 y 2024.", "",
  "## Primera asignación entre 2016 y 2020", "",
  "Se aplicó la ecuación 16 del documento enlazado. Para una cohorte que ingresa en el año g y un horizonte h, se compara el cambio de g−1 a g+h de quienes entran por primera vez y mantienen asignación hasta g+h con el cambio de municipios de su estado sin asignación hasta g+h. Un futuro beneficiario puede ser control antes de entrar. Se excluyen salidas y reingresos durante la ventana, y se detiene el seguimiento en 2020. Se ponderan los contrastes estado–cohorte por sus ingresantes observados, dando el mismo peso a cada tratado. Una regresión ponderada con efectos fijos de estado por cohorte reproduce el resultado. [Dube, Girardi, Jordà y Taylor, ecuación 16](https://www.frbsf.org/wp-content/uploads/wp2023-12.pdf#page=25) · [Versión publicada](https://doi.org/10.1002/jae.70000)", "",
  table_md(entry_table),
  sprintf(paste("El placebo compara el cambio de g−2 a g−1 en los mismos municipios que aportan información a ambos contrastes. Para la cohorte inaugural se reconstruyó 2014 desde el archivo municipal crudo con el mismo diccionario y el deflactor del proyecto. La extracción de 2015 reproduce el panel existente.",
    "En el año de entrada, %d de %d tratados permiten medir ese cambio anterior. La diferencia previa fue %s, frente a %s en el año de entrada para esas mismas unidades.",
    "La comparación agrupa entidades con distintas escalas de gasto. Estos contrastes previos son diagnósticos descriptivos, no una prueba de significación."),
    e[horizon == 0L, n_treated_pre], e[horizon == 0L, n_treated], signed(e[horizon == 0L, placebo]), signed(e[horizon == 0L, estimate_on_placebo_sample])), "",
  sprintf(paste("La última columna conserva los mismos %d tratados y %d controles de la cohorte de 2016, con historial de gasto completo en 2014–2020 y sin cambios de asignación durante el seguimiento. Su placebo es %s en todas las columnas.",
    "Permite ver la trayectoria sin confundirla con la pérdida de municipios al exigir más años de asignación. Sigue describiendo a quienes permanecieron asignados. [Muestra de composición fija](entry_fixed_cohort.csv)"),
    fixed$n_treated[1], fixed$n_unique_controls[1], signed(fixed$placebo[1])), "",
  sprintf(paste("De los %d primeros asignados comparables, %d pertenecen a 2016. El complemento de ese año alcanzó a %d de los tratados de la muestra, de los cuales %d sólo figuran en ese componente.",
    "El complemento cubría compromisos pendientes de SUBSEMUN 2015. La primera asignación FORTASEG puede tener antecedentes de otro subsidio.",
    "Al restringir a las entradas posteriores a 2016 quedan %d tratados en el año inicial y %d a un año. Las celdas con soporte corresponden a las cohortes de 2017 y 2018. [Lineamientos de 2016, anexo 2](https://dof.gob.mx/nota_detalle_popup.php?codigo=5423083) · [Resultados por cohorte y horizonte](entry_summary.csv)"),
    e$n_treated[1], e$n_treated_2016[1], e$n_supplement_2016[1], e$n_supplement_only_2016[1],
    late$n_treated[1], late$n_treated[2]), "",
  "La interpretación causal requiere tendencias paralelas entre ingresantes y controles dentro de cada estado y cohorte, ausencia de anticipación y derrames, y medición comparable. La permanencia podría depender de los resultados, y el perfil de asignados cambia con el horizonte. Sólo seis entidades aportan comparaciones y un municipio puede reaparecer como control. Por eso se presentan estimaciones descriptivas y el rango al excluir cada estado en el archivo de resultados. Ese rango mide sensibilidad y carece de cobertura probabilística. El ejercicio fiscal no estima efectos en homicidio ni sustituye el diseño local de umbral.", "",
  "## Reproducción", "",
  "Desde la raíz del proyecto, usando el panel de la réplica sintética y la auditoría de Tabasco ya generados.", "",
  "```sh", "Rscript Codigo/03_build_panel/99_lp_did_pre2014.R", "Rscript Codigo/04_analysis/99_lp_did_withdrawal.R",
  "Rscript Codigo/04_analysis/100_lp_did_first_assignment.R", "Rscript Codigo/tests/19_validate_lp_did.R",
  "Rscript Codigo/tests/20_validate_lp_did_entry.R", "Rscript Codigo/05_figures_tables/101_lp_did_results.R", "```", "",
  "Se conservan la [muestra del retiro](withdrawal_sample.csv), el [historial de asignación](entry_history.csv), los [municipios que califican en cada ventana](entry_members.csv) y los [conteos de las 120 celdas estado–cohorte–horizonte](entry_cells.csv). Las huellas de los insumos están en los manifiestos de [retiro](withdrawal_inputs.csv), [entrada](entry_inputs.csv) y [extensión de 2014](entry_pre2014_inputs.csv).")
writeLines(msg, file.path(out, "RESULTADOS.md"), useBytes = TRUE)
