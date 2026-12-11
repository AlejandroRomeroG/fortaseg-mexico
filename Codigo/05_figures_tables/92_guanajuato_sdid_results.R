# Ejecutar desde la raíz después del análisis de Guanajuato.
source("Codigo/utils/00_helpers.R", encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("data.table", "ggplot2", "ragg"))

out <- file.path(root, "output", "guanajuato_sdid_2026_11_27")
read_output <- function(name) {
  fread(file.path(out, paste0(name, ".csv")), na.strings = c("NA", ""))
}
annual <- read_output("annual")
fits <- read_output("fits")
units <- read_output("weights_units")
times <- read_output("weights_time")
uncertainty <- read_output("inference")
sample <- read_output("sample")
panel <- read_output("panel")
frozen <- read_output("frozen_post")

stopifnot(!anyDuplicated(annual, by = c("stage","scenario","year")),
          !anyDuplicated(fits, by = c("stage","scenario")), nrow(fits) == 4L,
          !anyDuplicated(uncertainty$scenario), nrow(uncertainty) == 2L,
          !anyDuplicated(sample$cvegeo), !anyDuplicated(panel, by = c("cvegeo","year")))
scenarios <- c(full = "Todos los donantes", omit_top = "Sin el mayor donante")
stages <- c(holdout = "Validación 2019–2020", withdrawal = "Retiro 2021–2024")
number <- function(x) formatC(x, digits = 2, format = "f")
signed <- function(x) {
  out <- number(abs(x))
  ifelse(x < 0, paste0("−", out), ifelse(x > 0, paste0("+", out), out))
}
percent <- function(x) sprintf("%.1f%%", 100 * x)
md_table <- function(d) {
  row <- function(x) paste0("| ", paste(x, collapse = " | "), " |")
  c(row(names(d)), row(rep("---", ncol(d))), apply(as.data.frame(d), 1L, row), "")
}
fits <- merge(fits, unique(units[, .(top_cvegeo = cvegeo, top = municipality)]),
              by = "top_cvegeo", all.x = TRUE)
stopifnot(nrow(fits) == 4L, !anyNA(fits$top), all(is.finite(annual$gap)),
          all(abs(annual$gap - annual$observed + annual$predicted) < 1e-7))
baseline <- fits[stage == "holdout" & scenario == "full"]
refit <- fits[stage == "holdout" & scenario == "omit_top"]
post <- fits[stage == "withdrawal" & scenario == "full"]
post_refit <- fits[stage == "withdrawal" & scenario == "omit_top"]
delta_att <- post_refit$att - post$att
donor_post <- annual[stage == "withdrawal" & period == "post",
                     .(average = mean(donor_weighted)), by = scenario]
donor_full <- donor_post[scenario == "full", average]
donor_refit <- donor_post[scenario == "omit_top", average]
baseline_change <- post_refit$baseline_gap - post$baseline_gap
stopifnot(abs(delta_att + (donor_refit - donor_full) + baseline_change) < 1e-7)

# La línea observada es común a las dos especificaciones de cada etapa.
paths <- rbind(annual[scenario == "full", .(stage, year, series = "observed", value = observed)],
               annual[, .(stage, year, series = scenario, value = predicted)])
series_labels <- c(observed = "Asignados en 2020", full = "Sintético completo",
            omit_top = "Sintético sin el mayor donante")
paths[, `:=`(series = factor(series, names(series_labels), unname(series_labels)),
            stage = factor(stage, names(stages), unname(stages)))]
boundary <- data.table(stage = factor(names(stages), names(stages), unname(stages)),
                       boundary = c(2018.5, 2020.5), right = c(2020.25, 2024.25))
fig <- ggplot(paths, aes(year, value, colour = series, linetype = series)) +
  geom_rect(data = boundary, aes(xmin = boundary, xmax = right, ymin = -Inf, ymax = Inf),
            inherit.aes = FALSE, fill = "#eff3f3") +
  geom_vline(data = boundary, aes(xintercept = boundary), colour = "#86999f",
             linewidth = .45, linetype = "dashed") +
  geom_line(linewidth = .9) + geom_point(size = 1.6) +
  facet_wrap(vars(stage), nrow = 1L, scales = "free_x") +
  scale_colour_manual(values = setNames(c("#213c50", "#ae5225", "#257e78"), series_labels)) +
  scale_linetype_manual(values = setNames(c("solid", "longdash", "dotted"), series_labels)) +
  scale_x_continuous(breaks = 2015:2024, minor_breaks = NULL,
                     expand = expansion(add = .28)) +
  labs(title = "Gasto municipal en seguridad en Guanajuato",
       x = NULL, y = "Pesos de 2020 por habitante", colour = NULL, linetype = NULL,
       caption = paste("Las zonas sombreadas marcan los años de validación y los años posteriores al retiro.",
                       "Cada panel usa sus propios pesos. La segunda línea sintética se reestima después de excluir al mayor donante de ese panel.",
                       sep = "\n")) +
  theme_minimal(base_size = 13) +
  theme(panel.grid.minor = element_blank(), panel.grid.major.x = element_blank(),
        panel.grid.major.y = element_line(colour = "#dce3e4", linewidth = .35),
        legend.position = "top", legend.justification = "left", legend.box.just = "left",
        legend.margin = margin(2,0,4,0), legend.key.width = grid::unit(1.2, "cm"),
        strip.text = element_text(face = "bold", hjust = 0, size = 13),
        strip.background = element_rect(fill = "#f7f8f8", colour = NA),
        panel.spacing.x = grid::unit(.65, "cm"),
        axis.text = element_text(colour = "#223744", size = 11),
        axis.title.y = element_text(size = 11, margin = margin(r = 6)),
        plot.title = element_text(size = 20, face = "bold", margin = margin(b = 6)),
        plot.caption = element_text(hjust = 0, lineheight = 1.2, size = 10, margin = margin(t = 12)),
        plot.title.position = "plot", plot.caption.position = "plot",
        plot.margin = margin(14, 16, 12, 14))
ggsave(file.path(out, "trayectorias.png"), fig, device = ragg::agg_png, dpi = 180,
       width = 13, height = 5.9, units = "in", bg = "white")

gaps <- dcast(annual[period %in% c("holdout","post")], stage + year + observed ~ scenario,
              value.var = c("predicted", "gap"))
show_gaps <- function(d) {
  md_table(d[, .(Año = year, Observado = number(observed),
    `Sintético completo` = number(predicted_full), `Brecha` = signed(gap_full),
    `Sintético sin el mayor donante` = number(predicted_omit_top), `Brecha sin él` = signed(gap_omit_top))])
}
holdout <- gaps[stage == "holdout"][order(year)]
results <- merge(fits[stage == "withdrawal"], uncertainty, by = "scenario",
                 suffixes = c("", "_inference"))
stopifnot(isTRUE(all.equal(results$att, results$att_inference, tolerance = 1e-7)))
post_summary <- results[match(names(scenarios), scenario), .(
  Especificación = unname(scenarios[scenario]), Donantes = n_donors,
  SDID = signed(att), `Error estándar` = number(se),
  `IC 95% aproximado` = paste0("[", signed(ci_low), ", ", signed(ci_high), "]"))]
weights_summary <- fits[scenario == "full", .(Etapa = unname(stages[stage]), Municipio = top,
  `Peso del mayor donante` = percent(top_weight), `N efectivo de donantes` = number(donor_ess))]
gto <- sample[include == TRUE]
treated_ids <- gto[group == "assigned_2020", .(cvegeo, municipality)]
last_years <- merge(panel[year %in% 2023:2024], treated_ids, by = "cvegeo")
increments <- last_years[order(year), .(change = diff(security_pc)),
                         by = .(cvegeo, municipality)][order(-change)]
stopifnot(nrow(increments) == post$n_treated, all(is.finite(increments$change)))
observed_jump <- sprintf(
  "Entre 2023 y 2024 el gasto medio registrado en los municipios asignados pasó de %s a %s pesos. %s y %s aportaron %s del aumento neto de ese promedio.",
  number(gaps[stage == "withdrawal" & year == 2023L, observed]),
  number(gaps[stage == "withdrawal" & year == 2024L, observed]),
  increments$municipality[1], increments$municipality[2],
  percent(sum(increments$change[1:2]) / sum(increments$change)))
pre_support <- gto[, .(minimum = min(population_2015), maximum = max(population_2015)), by = group]
zeros <- panel[year == 2020L & cvegeo %in% gto$cvegeo, .(zero = sum(security_pc == 0), total = .N), by = group]
t_weights <- times[scenario == "full" & weight > .0001][order(year)]
time_text <- paste(sprintf("%d (%.1f%%)", t_weights$year, t_weights$weight * 100), collapse = ", ")
summary_fit <- sprintf(
  "Para los %d municipios asignados en 2020, el DiD sintético estima una diferencia media de %s pesos por habitante en 2021–2024. Al excluir a %s, el mayor donante del ajuste posterior, la estimación queda en %s. El cambio entre especificaciones es de %s pesos.",
  post$n_treated, signed(post$att), post$top, signed(post_refit$att), signed(delta_att))
donor_shift <- sprintf(paste(
  "La sensibilidad se explica principalmente por el reajuste de la brecha previa. Al excluir a %s, el promedio ponderado del gasto de los donantes en 2021–2024 pasa de %s a %s (%s).",
  "La corrección por la brecha previa ponderada en el tiempo pasa de %s a %s (%s). En conjunto elevan la trayectoria de comparación en %s pesos y reducen el SDID en la misma cantidad."),
  post$top, number(donor_full), number(donor_refit), signed(donor_refit - donor_full),
  number(post$baseline_gap), number(post_refit$baseline_gap), signed(baseline_change), number(-delta_att))
validation_fit <- sprintf(
  "El error se calcula como gasto observado menos gasto sintético. La raíz del error cuadrático medio (RMSE) del ajuste completo fue %s pesos durante 2015–2018 y %s en los dos años reservados. Al excluir a %s y estimar de nuevo los pesos, el RMSE de validación fue %s.",
  number(baseline$train_rmse), number(baseline$eval_rmse), baseline$top, number(refit$eval_rmse))
equal_rmse <- annual[stage == "holdout" & scenario == "full" & period == "holdout",
                     sqrt(mean(gap_equal^2))]
equal_text <- sprintf(
  "El promedio de los mismos donantes con pesos iguales y corrección de nivel aprendida en 2015–2018 arroja un RMSE de %s pesos en 2019–2020.", number(equal_rmse))
frozen_summary <- frozen[, .(average = mean(gap), n_years = uniqueN(year)), by = scenario]
stopifnot(all(frozen_summary$n_years == 4L), setequal(frozen$year, 2021:2024))
frozen_text <- sprintf(
  "Si se conservan los pesos municipales y la diferencia de nivel aprendidos exclusivamente en 2015–2018, la brecha media de 2021–2024 es %s pesos y pasa a %s al omitir a %s. Esta prolongación de la predicción mantiene los parámetros del ejercicio de validación. El SDID del cuadro anterior aprovecha también 2019 y 2020 y pondera los años previos.",
  signed(frozen_summary[scenario == "full", average]), signed(frozen_summary[scenario == "omit_top", average]), baseline$top)
signal <- sprintf(
  "Los errores previos de %2$s en 2019 y %3$s en 2020 superan en valor absoluto la diferencia media posterior de %1$s pesos. La predicción sobrestima el gasto observado en los dos años reservados. Ese desempeño, la variación al omitir un donante y la amplitud de los intervalos dejan abierta la magnitud del efecto del retiro.",
  number(abs(post$att)), signed(holdout$gap_full[1]), signed(holdout$gap_full[2]))
n_t <- post$n_treated
n_c <- post$n_donors
n_past <- sample[group == "past_only", .N]
n_other <- sample[group %in% c("assigned_2020","never_assigned") & include == FALSE, .N]
base_sample <- sprintf(paste(
  "Se comparan %d municipios de Guanajuato con asignación FORTASEG en 2020 frente a %d sin asignación durante 2016–2020.",
  "Se excluyen %d municipios con asignación sólo en años anteriores y %d de los grupos candidatos sin panel elegible.",
  "El promedio da la misma importancia a cada municipio asignado. El resultado divide el gasto municipal de seguridad de definición amplia en pesos de 2020 entre la población histórica fija que usó la regla de 2020."), n_t, n_c, n_past, n_other)
size_text <- sprintf(paste(
  "En 2015, el menor de los municipios asignados tenía %s habitantes y el mayor de los donantes %s.",
  "En 2020 hubo gasto de seguridad registrado en cero en %d de %d donantes y en %d de %d municipios asignados. La clasificación contable afecta la interpretación de esos ceros."),
  format(pre_support[group == "assigned_2020", minimum], big.mark = ",", scientific = FALSE, trim = TRUE),
  format(pre_support[group == "never_assigned", maximum], big.mark = ",", scientific = FALSE, trim = TRUE),
  zeros[group == "never_assigned", zero], n_c, zeros[group == "assigned_2020", zero], n_t)
reps <- unique(uncertainty$replicates)
stopifnot(length(reps) == 1L)
msg <- c("# Guanajuato · DiD sintético del retiro de FORTASEG", "",
  summary_fit, "", "## Validación con 2019 y 2020 reservados", "",
  "En 2015–2018 se estiman los pesos municipales y una diferencia constante de nivel. Con ambos fijos, el gasto observado de los donantes en 2019 y 2020 permite predecir el gasto medio de los municipios asignados en esos años. FORTASEG seguía operando. Las predicciones son condicionales al gasto contemporáneo de los donantes.", "",
  show_gaps(holdout), paste(validation_fit, equal_text), "", "## Gasto después del retiro", "",
  "Para estimar el contraste de 2021–2024 se vuelven a ajustar los pesos municipales con 2015–2020. El método pondera también los años anteriores para aproximar el período posterior en el grupo donante. Se añade al gasto ponderado de los donantes la brecha previa con esos pesos temporales. El promedio de las cuatro brechas anuales resultantes es el DiD sintético.", "",
  show_gaps(gaps[stage == "withdrawal"][order(year)]), observed_jump, "", md_table(post_summary),
  sprintf("Intervalos normales del 95%% con %d réplicas bootstrap estratificadas por grupo municipal. Cada réplica vuelve a ajustar el modelo. En la sensibilidad se mantiene fija la identidad del municipio excluido. Los intervalos describen la variabilidad municipal condicional a este diseño en un solo estado.", reps), "",
  paste0("En el ajuste completo de 2021–2024, los años con peso temporal superior a 0.01% fueron ", time_text, "."), "",
  frozen_text, "",
  "![Trayectorias observadas y sintéticas en Guanajuato](trayectorias.png)", "",
  "## Dependencia de los donantes e interpretación", "", md_table(weights_summary),
  "El tamaño efectivo es el inverso de la suma de los pesos municipales al cuadrado. En cada etapa se excluye al municipio que tuvo mayor peso en su propio ajuste completo y se recalculan los pesos disponibles.", "",
  donor_shift, "", signal, "", base_sample, "", size_text, "",
  "Una interpretación causal requiere que, bajo la continuación del programa, los municipios asignados hubieran conservado su relación previa con el grupo sintético. Los años de ajuste incluyen distintos historiales de asignación y el retiro ocurrió en todo el país. Cambios simultáneos en el gasto o en su registro que difieran por exposición también pueden producir una brecha. El promedio municipal estatal y el salto local alrededor de 100 mil habitantes corresponden a poblaciones y preguntas distintas.", "",
  "## Reproducción", "",
  "Desde la raíz del proyecto, ejecutar en orden las tres instrucciones. Las definiciones y las decisiones del diseño constan en el [plan de análisis](../../Datos/metadata/guanajuato_sdid_2026_11_27.md).", "",
  "```sh", "Rscript Codigo/04_analysis/91_guanajuato_sdid.R", "Rscript Codigo/tests/16_validate_guanajuato_sdid.R",
  "Rscript Codigo/05_figures_tables/92_guanajuato_sdid_results.R", "```", "",
  "Los pesos por municipio y año están en [weights_units.csv](weights_units.csv) y [weights_time.csv](weights_time.csv). Las brechas y los ajustes se pueden reconstruir desde [annual.csv](annual.csv), [fits.csv](fits.csv), [sample.csv](sample.csv) y [panel.csv](panel.csv). Las proyecciones con el ajuste de 2015–2018 y el resumen de incertidumbre están en [frozen_post.csv](frozen_post.csv) e [inference.csv](inference.csv). La implementación sigue el planteamiento de Arkhangelsky et al. (2021). [Artículo metodológico](https://doi.org/10.1257/aer.20190159)")
writeLines(msg, file.path(out, "RESULTADOS.md"), useBytes = TRUE)
