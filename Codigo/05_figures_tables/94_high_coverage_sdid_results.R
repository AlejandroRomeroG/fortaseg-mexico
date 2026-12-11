# Ejecutar desde la raíz después de 93_high_coverage_sdid.R.
source("Codigo/utils/00_helpers.R", encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("data.table", "ggplot2", "ragg"))
out <- file.path(root, "output", "high_coverage_sdid_2026_11_27")
read_result <- function(name) {
  path <- file.path(out, paste0(name, ".csv"))
  ids <- intersect(names(fread(path, nrows = 0)), c("cve_ent", "cvegeo", "top_cvegeo", "excluded_cvegeo"))
  fread(path, colClasses = list(character = ids), na.strings = c("NA", ""))
}
coverage <- read_result("coverage")[selected == TRUE][order(-census_share)]
states <- read_result("state_summary")
fits <- read_result("fits")
annual <- read_result("annual")
inference <- read_result("inference")
units <- read_result("weights_units")
sample <- read_result("sample")
panel <- read_result("panel")
stopifnot(!anyDuplicated(coverage$cve_ent), setequal(coverage$cve_ent, states$cve_ent),
          !anyDuplicated(fits, by = c("cve_ent", "stage", "scenario")),
          !anyDuplicated(annual, by = c("cve_ent", "stage", "scenario", "year")),
          !anyDuplicated(inference, by = c("cve_ent", "scenario")),
          !anyDuplicated(sample$cvegeo), !anyDuplicated(panel, by = c("cvegeo", "year")))

num <- function(x, digits = 2) {
  ifelse(is.finite(x), sub("^-", "−", formatC(x, format = "f", digits = digits)), "—")
}
signed <- function(x) ifelse(x > 0 & is.finite(x), paste0("+", num(x)), num(x))
interval <- function(lo, hi) ifelse(is.finite(lo) & is.finite(hi),
                                     paste0("[", num(lo), ", ", num(hi), "]"), "—")
pct <- function(x) ifelse(is.finite(x), paste0(num(100 * x, 1), "%"), "—")
md_table <- function(d) {
  row <- function(x) paste0("| ", paste(x, collapse = " | "), " |")
  c(row(names(d)), row(rep("---", ncol(d))), apply(as.data.frame(d), 1L, row), "")
}
status_label <- c(sdid = "SDID", single_donor = "Comparador único", no_donors = "Sin donantes",
  no_treated = "Sin asignados elegibles", no_groups = "Sin grupos elegibles", no_full_donor = "Sin donante que omitir")

support <- merge(coverage[, .(cve_ent, state_name, census_share, allocated_municipality_years,
                              census_municipality_years)], states[, .(cve_ent,n_treated,n_donors)],
                 by = "cve_ent")
support <- merge(support, fits[stage == "withdrawal" & scenario == "full", .(cve_ent, status)],
                 by = "cve_ent")
setorder(support, -census_share)
stopifnot(nrow(support) == 8L, !anyNA(status_label[support$status]))
by_state <- function(d) merge(support[, .(cve_ent, state_name, census_share)], d,
                              by = "cve_ent", all.x = TRUE)[order(-census_share)]
support_table <- support[, .(Entidad = state_name, `Municipio-años asignados / posibles` =
    paste0(allocated_municipality_years, "/", census_municipality_years),
  Cobertura = pct(census_share), `Asignados elegibles` = n_treated, Donantes = n_donors,
  Comparación = unname(status_label[status]))]

# También se muestra el gasto observado si el estado carece de donantes.
recipients <- sample[include == TRUE & group == "assigned_2020", cvegeo]
obs <- panel[cvegeo %in% recipients & year %in% 2019:2020,
             .(observed = mean(security_pc)), by = .(cve_ent, year)]
held <- annual[stage == "holdout" & period == "holdout" & is.finite(predicted)]
h <- dcast(held, cve_ent + year ~ scenario, value.var = "predicted")
h <- merge(CJ(cve_ent = support$cve_ent, year = 2019:2020), h, by = c("cve_ent","year"), all.x = TRUE)
h <- merge(h, obs, by = c("cve_ent","year"), all.x = TRUE)
h[, `:=`(err = observed - full, err_omit = observed - omit_top)]
holdout <- by_state(dcast(h, cve_ent ~ year, value.var = c("observed", "full", "err", "err_omit")))
held_summary <- held[scenario == "full", .(rmse = sqrt(mean(gap^2)), equal = sqrt(mean(gap_equal^2))),
                     by = cve_ent]
held_summary <- merge(held_summary, held[scenario == "omit_top", .(omit = sqrt(mean(gap^2))),
                                        by = cve_ent], by = "cve_ent", all.x = TRUE)
holdout <- merge(holdout, held_summary, by = "cve_ent", all.x = TRUE)[order(-census_share)]
holdout_table <- holdout[, .(Entidad = state_name, `Observado 2019` = num(observed_2019),
  `Predicción 2019` = num(full_2019), `Error 2019` = signed(err_2019),
  `Observado 2020` = num(observed_2020), `Predicción 2020` = num(full_2020),
  `Error 2020` = signed(err_2020))]
sensitivity_table <- holdout[is.finite(rmse), .(Entidad = state_name, `RMSE completo` = num(rmse),
  `RMSE equiponderado` = num(equal), `Error 2019 sin mayor donante` = signed(err_omit_2019),
  `Error 2020 sin mayor donante` = signed(err_omit_2020), `RMSE sin mayor donante` = num(omit))]

post <- fits[stage == "withdrawal", .(cve_ent, scenario, att, status)]
post <- merge(post, inference[, .(cve_ent, scenario, ci_low, ci_high)],
              by = c("cve_ent", "scenario"), all.x = TRUE)
post <- by_state(dcast(post, cve_ent ~ scenario, value.var = c("att", "status", "ci_low", "ci_high")))
post[, delta := att_omit_top - att_full]
tests <- inference[scenario == "full" & inference_status == "bootstrap" & is.finite(se) & se > 0,
                   .(cve_ent, p_full_normal = 2 * pnorm(-abs(att / se)))]
tests[, p_full_holm_four := p.adjust(p_full_normal, method = "holm")]
post <- merge(post, tests, by = "cve_ent", all.x = TRUE)[order(-census_share)]
post_table <- post[, .(Entidad = state_name, `Brecha media` = signed(att_full),
  `IC 95% completo` = interval(ci_low_full, ci_high_full),
  `Sin mayor donante` = signed(att_omit_top), `IC 95% tras omitir` = interval(ci_low_omit_top, ci_high_omit_top),
  Cambio = signed(delta))]
trajectory <- by_state(dcast(annual[period == "post" & scenario == "full" & is.finite(gap)],
                             cve_ent ~ year, value.var = "gap"))
yearly_table <- trajectory[is.finite(`2021`), .(Entidad = state_name, `2021` = signed(`2021`),
  `2022` = signed(`2022`), `2023` = signed(`2023`), `2024` = signed(`2024`))]

top <- merge(fits[scenario == "full" & is.finite(top_weight),
                  .(cve_ent, stage, top_cvegeo, top_weight, donor_ess)],
             sample[, .(top_cvegeo = cvegeo, top = municipality)], by = "top_cvegeo", all.x = TRUE)
stopifnot(!anyNA(top$top), !anyDuplicated(top, by = c("cve_ent", "stage")))
top[, donor := paste0(top, " (", pct(top_weight), ")")]
donors <- by_state(dcast(top, cve_ent ~ stage, value.var = c("donor","donor_ess")))
donor_table <- donors[!is.na(donor_holdout), .(Entidad = state_name,
  `Mayor peso en validación` = donor_holdout, `N efectivo, validación` = num(donor_ess_holdout),
  `Mayor peso en retiro` = donor_withdrawal, `N efectivo, retiro` = num(donor_ess_withdrawal))]
ties <- units[scenario == "full", .(tied = sum(weight == max(weight)) > 1L), by = .(cve_ent,stage)]
tie_note <- if (any(ties$tied)) {
  paste("En caso de empate exacto del peso máximo, se excluyó la primera clave municipal en orden ascendente.")
} else "Cada máximo fue único en estas comparaciones."

comparison <- merge(support, holdout[, !c("state_name","census_share")], by = "cve_ent", all.x = TRUE)
comparison <- merge(comparison, post[, !c("state_name","census_share")], by = "cve_ent", all.x = TRUE)
donor_ids <- dcast(top, cve_ent ~ stage, value.var = c("top_cvegeo","top","top_weight","donor_ess"))
comparison <- merge(comparison, donor_ids, by = "cve_ent", all.x = TRUE)
inference_status <- dcast(inference, cve_ent ~ scenario, value.var = "inference_status")
setnames(inference_status, c("full","omit_top"), c("inference_full","inference_omit_top"))
comparison <- merge(comparison, inference_status, by = "cve_ent", all.x = TRUE)
setnames(comparison, c("full_2019","full_2020","err_2019","err_2020","err_omit_2019","err_omit_2020",
                      "rmse","equal","omit","delta"),
         c("predicted_2019","predicted_2020","error_2019","error_2020","error_omit_top_2019","error_omit_top_2020",
           "rmse_holdout","rmse_equal","rmse_omit_top","att_change_after_omission"))
setorder(comparison, -census_share)
comparison[cve_ent == "27", donor_audit := paste(
  "Réplica histórica. El convenio federal documenta una asignación a Jonuta en 2018.",
  "La columna sin el mayor donante conserva al único comparador elegible, Tacotalpa.")]
stopifnot(nrow(comparison) == nrow(support))
fwrite(comparison, file.path(out, "comparacion_estatal.csv"), na = "NA")

# Cada tramo representa pesos y ajuste de nivel distintos. La separación entre
# 2020 y 2021 indica el cambio de ejercicio y evita sugerir una trayectoria única.
plot_data <- merge(annual[period %in% c("holdout","post") & is.finite(gap)],
                   support[status == "sdid", .(cve_ent, entity = state_name)], by = "cve_ent")
plot_data[, scenario_name := factor(scenario, c("full","omit_top"), c("Todos los donantes", "Sin el mayor donante"))]
fig <- ggplot(plot_data, aes(year, gap, colour = scenario_name, shape = scenario_name,
                             linetype = scenario_name, group = interaction(scenario, stage))) +
  geom_vline(xintercept = 2020.5, colour = "#9ca8a8", linewidth = .35, linetype = "dotted") +
  geom_hline(yintercept = 0, colour = "#879799", linewidth = .45) +
  geom_line(linewidth = .8) + geom_point(size = 2.35) +
  facet_wrap(vars(entity), ncol = 2, scales = "free_y") +
  scale_colour_manual(values = c("#174957", "#b55623")) +
  scale_shape_manual(values = c(16, 1)) + scale_linetype_manual(values = c("solid", "dashed")) +
  scale_x_continuous(breaks = 2019:2024, minor_breaks = NULL) +
  labs(title = "Gasto observado menos gasto sintético",
       subtitle = "Agrupación original del 27 de noviembre. La escala vertical cambia por entidad.",
       x = NULL, y = "Pesos de 2020 por habitante", colour = NULL, shape = NULL, linetype = NULL,
       caption = paste("2019 y 2020 muestran errores de predicción. Las brechas de 2021–2024 usan el ajuste con seis años previos.",
                       "La revisión documental de Tabasco identifica a Jonuta como asignado en 2018. La línea discontinua usa sólo Tacotalpa.", sep = "\n")) +
  theme_minimal(base_size = 12) +
  theme(legend.position = "top", legend.justification = "left", legend.key.width = grid::unit(1.25, "cm"),
        panel.grid.minor = element_blank(), panel.grid.major.x = element_blank(),
        strip.text = element_text(face = "bold", hjust = 0), strip.background = element_rect(fill = "#edf2f2", colour = NA),
        panel.spacing = grid::unit(.7, "cm"), plot.title = element_text(face = "bold", size = 17),
        plot.title.position = "plot", plot.caption.position = "plot",
        plot.caption = element_text(hjust = 0, size = 9), plot.margin = margin(12, 15, 10, 12))
ggsave(file.path(out, "brechas_estatales.png"), fig, device = ragg::agg_png, dpi = 180,
       width = 11.5, height = 7.1, units = "in", bg = "white")

# Apoyar la lectura sustantiva con las mismas tablas que construyen el informe.
sin <- holdout[cve_ent == "25"]
sin_post <- post[cve_ent == "25"]
tab <- trajectory[cve_ent == "27"]
tab_post <- post[cve_ent == "27"]
col <- trajectory[cve_ent == "06"]
col_post <- post[cve_ent == "06"]
gto <- post[cve_ent == "11"]
others <- annual[period == "post" & scenario == "full" & year != 2022L,
                 .(average = mean(gap)), by = cve_ent]
tab_remaining <- units[cve_ent == "27" & stage == "withdrawal" & scenario == "omit_top", municipality]
n_boot <- unique(inference[is.finite(se) & se > 0, replicates])
stopifnot(length(n_boot) == 1L)
takeaway <- sprintf(paste("El padrón utilizado originalmente clasificaba al menos dos donantes en Colima, Sinaloa y Tabasco,",
  "además de Guanajuato, la referencia. En Sinaloa los errores previos fueron %s y %s,",
  "frente a una brecha media posterior de %s. En Tabasco y Colima, la brecha negativa más grande",
  "aparece en 2022. Todas las cifras monetarias son pesos de 2020 por habitante."),
  signed(sin$err_2019), signed(sin$err_2020), signed(sin_post$att_full))
discussion <- c(
  sprintf(paste("**Sinaloa.** El RMSE fue de %s pesos. Las medias observadas de 2019 y 2020 fueron %s y %s.",
                "La exclusión de %s cambia el",
                "promedio posterior en %s pesos. La estabilidad ante esa exclusión coexiste con errores previos de una magnitud semejante al contraste posterior."),
          num(sin$rmse), num(sin$observed_2019), num(sin$observed_2020),
          top[cve_ent == "25" & stage == "withdrawal", top], signed(sin_post$delta)),
  sprintf(paste("**Tabasco.** Con el padrón corregido, %s es el único comparador elegible y la brecha media",
                "de 2021–2024 es %s pesos. En 2022 alcanza %s. La comparación es descriptiva y carece de intervalo",
                "de remuestreo estatal. La especificación histórica que incluía a %s promediaba %s pesos, con %s en",
                "2022 y %s al promediar los otros tres años. El intervalo de esa especificación se retiró al",
                "verificar la asignación federal de 2018."),
          tab_remaining, signed(tab_post$att_omit_top),
          signed(annual[cve_ent == "27" & scenario == "omit_top" & period == "post" & year == 2022L, gap]),
          top[cve_ent == "27" & stage == "withdrawal", top], signed(tab_post$att_full),
          signed(tab$`2022`), signed(others[cve_ent == "27", average])),
  sprintf(paste("**Colima.** La brecha de %s en 2022 también concentra la diferencia posterior. En el cuatrienio",
                "son %s pesos, frente a %s al promediar los otros tres años con los pesos fijos.",
                "Al retirar al mayor donante y volver a estimar el modelo, la brecha del cuatrienio pasa a %s.",
                "En 2024 la predicción de gasto del ajuste completo cae a %s, por debajo de su límite presupuestario de cero."),
          signed(col$`2022`), signed(col_post$att_full), signed(others[cve_ent == "06", average]), signed(col_post$att_omit_top),
          num(annual[cve_ent == "06" & scenario == "full" & period == "post" & year == 2024L, predicted])),
  sprintf(paste("**Guanajuato.** Se reproduce el promedio de %s y el cambio de %s pesos al retirar al mayor donante",
                "del [experimento anterior](../guanajuato_sdid_2026_11_27/RESULTADOS.md)."),
          signed(gto$att_full), signed(gto$delta)),
  sprintf(paste("**Baja California Sur.** Con el único donante disponible, la corrección aditiva predice %s y %s",
                "pesos en 2019 y 2020, y gasto negativo en los cuatro años posteriores. Un contrafactual de gasto",
                "negativo carece de interpretación presupuestaria. La gran brecha positiva refleja este problema de predicción."),
          num(holdout[cve_ent == "03", full_2019]), num(holdout[cve_ent == "03", full_2020])))
msg <- c("# FORTASEG · DiD sintético municipal en estados con más de 35% de cobertura", "",
  "**Corrección documental del 28 de noviembre.** El convenio federal de 2018 asignó 10 millones de pesos a Jonuta. En Tabasco sólo Tacotalpa cumple el criterio de comparación con el historial revisado. Las tablas de esta réplica conservan el resultado original con Jonuta para su trazabilidad. El resultado aplicable es la comparación con Tacotalpa de la columna sin el mayor donante, sin intervalo de remuestreo estatal. El intervalo y la prueba de Holm del ajuste de dos donantes corresponden al historial que se corrigió. [Auditoría de Tabasco](../tabasco_2022_2026_11_28/RESULTADOS.md) · [Convenio federal de 2018](https://dof.gob.mx/nota_detalle_popup.php?codigo=5519085)", "", takeaway, "",
  "Los conteos, errores de predicción, contrastes, intervalos y pesos principales de las ocho entidades se pueden consultar en una [tabla comparativa descargable](comparacion_estatal.csv).", "",
  "## Cobertura y grupos de comparación", "",
  "La cobertura suma los municipio-años con asignación en 2016–2020, incluido el complemento de 2016, y los divide entre cinco veces el número de municipios con población censal positiva en 2020 en cada entidad. En Sinaloa el suplemento de 2016 eleva el numerador de 31 a 33 de 90 y determina su inclusión. Dentro de cada entidad, se comparan municipios con asignación en 2020 y municipios nunca asignados en 2016–2020. Cada municipio asignado tiene el mismo peso. Los que sólo tuvieron asignación antes de 2020 quedan fuera. [Cobertura y denominadores](coverage.csv).", "",
  md_table(support_table),
  "La elegibilidad requiere población histórica válida y observación del gasto fiscal en los años de entrenamiento. En Baja California los municipios con historia y datos comparables fueron asignados. En Ciudad de México las 16 alcaldías tuvieron asignación en 2020 y carecen de una serie fiscal elegible. Baja California Sur y Quintana Roo cuentan con un único donante cada uno. En esos dos casos se reporta una comparación descriptiva que corrige la diferencia media de nivel anterior con años equiponderados. Al retirar a ese municipio se pierde toda referencia.", "",
  "## Predicción de los dos años reservados", "",
  "Los pesos y el ajuste de nivel se aprenden de 2015–2018. Con esos parámetros fijos, el gasto observado de los donantes en 2019 y 2020 predice el promedio de los asignados. El error es gasto observado menos predicho. Un signo negativo indica sobreestimación. Los dos años reservados tuvieron FORTASEG vigente.", "", md_table(holdout_table),
  "El RMSE es la raíz del promedio de los dos errores al cuadrado. El referente equiponderado aplica el mismo ajuste de nivel a la media simple de los donantes. Para la exclusión se vuelve a entrenar con el mayor donante de esa fase fuera del grupo.", "", md_table(sensitivity_table),
  "## Gasto posterior al retiro", "",
  "El SDID ajusta nuevamente los pesos municipales con 2015–2020. Los pesos temporales permiten que la combinación de años previos reproduzca, para los donantes, su gasto medio posterior. Se resta la brecha previa ponderada al diferencial medio observado en 2021–2024. El resultado corresponde al municipio expuesto promedio de cada panel estatal.", "", md_table(post_table),
  sprintf(paste("Los intervalos puntuales del 95%% emplean un bootstrap estratificado con %d réplicas municipales",
    "y reajuste de pesos. El error estándar resume la dispersión condicionada al diseño y, después de la exclusión,",
    "a la identidad del donante retirado. Con dos donantes las combinaciones disponibles para el remuestreo son",
    "muy pocas. Las celdas sin intervalo identifican comparaciones que carecen de inferencia disponible."), n_boot),
  "", sprintf(paste("La comparación histórica de %d estados incluyó un contraste de Tabasco que trataba a Jonuta",
    "como donante elegible. La auditoría retiró el intervalo de Tabasco, su valor p bilateral y el ajuste de Holm de",
    "esa familia de cuatro contrastes. Con el padrón corregido, Tacotalpa es el único comparador y el remuestreo",
    "municipal del diseño original no permite calcular un intervalo ni un valor p para Tabasco."), nrow(tests)),
  "", "### Trayectoria anual de la brecha", "",
  "Cada columna utiliza los pesos del ajuste posterior completo. La media simple de las cuatro columnas reproduce el contraste del cuatrienio.", "",
  md_table(yearly_table), "![Brechas estatales en validación y después del retiro](brechas_estatales.png)", "",
  "## Peso del mayor donante", "", md_table(donor_table), paste("El tamaño efectivo de los donantes es el inverso de la suma de sus pesos al cuadrado. Cada etapa vuelve a identificar su propio mayor donante.", tie_note), "",
  "## Interpretación", "", paste0("- ", discussion), "",
  "Una lectura causal requiere que la relación entre los municipios asignados y su comparación se hubiera mantenido si el programa hubiera continuado. El retiro fue nacional y las estimaciones reproducen gasto registrado. Un cero puede corresponder a un ejercicio con egresos totales pero sin una partida identificada de seguridad. El tamaño de un error en pesos depende también de la escala de gasto de cada entidad. Los estados elegidos tienen alta cobertura histórica y estas comparaciones no estiman un promedio nacional.", "",
  "## Reproducción", "", "Desde la raíz del proyecto con las dependencias de R instaladas.", "", "```sh",
  "Rscript Codigo/04_analysis/93_high_coverage_sdid.R", "Rscript Codigo/tests/17_validate_high_coverage_sdid.R",
  "Rscript Codigo/05_figures_tables/94_high_coverage_sdid_results.R", "```", "",
  "El [plan del análisis](../../Datos/metadata/high_coverage_sdid_2026_11_27.md) describe el estimando, la definición fiscal y las decisiones de elegibilidad. [sample.csv](sample.csv) y [panel.csv](panel.csv) contienen la muestra y el gasto. Las predicciones, estados y ponderaciones están en [annual.csv](annual.csv), [fits.csv](fits.csv), [weights_units.csv](weights_units.csv) y [weights_time.csv](weights_time.csv). [inference.csv](inference.csv) reúne los intervalos y su disponibilidad. [frozen_post.csv](frozen_post.csv) prolonga a 2021–2024 el ajuste entrenado para la validación. [Arkhangelsky et al. (2021)](https://doi.org/10.1257/aer.20190159)")
writeLines(msg, file.path(out, "RESULTADOS.md"), useBytes = TRUE)
