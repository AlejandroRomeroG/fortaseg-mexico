source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("data.table", "ggplot2"))

# Presentation only: all estimates, intervals and multiplicity adjustments are
# read from script 72. Earlier pilot artifacts are never overwritten.
prefix <- "wooldridge_ihs_fe_"
read_output <- function(name) {
  path <- file.path(processed_dir, "models", paste0(prefix, name, ".csv"))
  if (!file.exists(path)) stop("Missing completed extension output: ", path)
  fread(path)
}
est <- read_output("estimates")
pre <- read_output("pretrend_tests")
diagnostics <- read_output("fit_diagnostics")
zero_audit <- read_output("fiscal_transform_audit")
zero_transitions <- read_output("zero_transitions")
unit_scale <- read_output("unit_scale_diagnostics")
stopifnot(all(c("treated", "year", "observations", "zeros", "zero_share") %in% names(zero_audit)),
          !anyDuplicated(zero_audit[, .(treated, year)]),
          all(zero_audit$observations > 0), all(zero_audit$zeros >= 0),
          all(zero_audit$zeros <= zero_audit$observations),
          max(abs(zero_audit$zero_share - zero_audit$zeros / zero_audit$observations)) < 1e-12)
sample <- fread(file.path(processed_dir, "models", "wooldridge_pilot_sample_summary.csv"))
support <- fread(file.path(processed_dir, "models", "wooldridge_pilot_covariate_support.csv"))
plan_path <- file.path(root, "Datos", "metadata", "wooldridge_ihs_fe_analysis_plan_2026_10_08.md")
if (!file.exists(plan_path)) stop("The dated extension plan is required.")

config_order <- c("security_log1p_state_year", "security_ihs_state_year",
                  "security_log1p_year", "security_ihs_year",
                  "narcomenudeo_state_year", "narcomenudeo_year")
fe_order <- c("municipal_plus_state_year", "municipal_plus_year")
fe_labels <- c(municipal_plus_state_year = "Municipal + state-by-year",
               municipal_plus_year = "Municipal + year")
fe_short <- c(municipal_plus_state_year = "State-by-year", municipal_plus_year = "Year")
scale_labels <- c(log1p = "Security spending: log(1 + Y)",
                  asinh = "Security spending: IHS(Y)",
                  level = "Recorded retail-drug offenses per 100,000")
spec_labels <- c(conditional_intensity = "Conditional intensity",
                 conditional_extensive_intensive = "Extensive + intensive",
                 heterogeneous_slopes = "Heterogeneous slopes (reference)",
                 heterogeneous_cohort_trend = "Heterogeneity + linear trend")
required <- c("config_id", "outcome_id", "transformation", "fe_id", "spec_id",
              "contrast", "event_year", "estimate", "wild_ci_low", "wild_ci_high",
              "wild_p", "municipalities", "recipients", "B", "status")
if (!all(required %in% names(est))) stop("Incomplete extension estimate schema.")
stopifnot(nrow(est) == 192L, nrow(pre) == 42L, nrow(diagnostics) == 24L,
          setequal(est$config_id, config_order), setequal(est$fe_id, fe_order),
          setequal(est$spec_id, names(spec_labels)),
          !anyDuplicated(est[, .(config_id, spec_id, contrast)]),
          !anyDuplicated(pre[, .(config_id, spec_id, test)]),
          all(est$status == "estimated"),
          all(is.finite(est$estimate)), all(is.finite(est$wild_ci_low)),
          all(is.finite(est$wild_ci_high)), all(est$wild_ci_low <= est$wild_ci_high),
          all(is.finite(est$wild_p) & est$wild_p >= 0 & est$wild_p <= 1))
stopifnot(all(est[, .N, by = config_id]$N == 32L), sum(is.na(est$event_year)) == 42L)
holm_cols <- c("holm_outcome_pair_log1p", "holm_outcome_pair_ihs", "holm_two_outcomes", "holm_all_summaries")
if (!all(holm_cols %in% names(est))) stop("The planned Holm adjustment columns are incomplete.")
table_holm <- c("holm_two_outcomes", "holm_all_summaries")
for (v in holm_cols) stopifnot(all(is.na(est[[v]]) | (est[[v]] >= 0 & est[[v]] <= 1)))
config_meta <- unique(est[, .(config_id, outcome_id, transformation, fe_id,
                              municipalities, recipients, B)])
stopifnot(nrow(config_meta) == length(config_order))
setorder(config_meta, config_id)
config_meta <- config_meta[match(config_order, config_id)]
stopifnot(config_meta[grepl("^security_", config_id), uniqueN(municipalities)] == 1L,
          config_meta[grepl("^security_", config_id), uniqueN(recipients)] == 1L)

fig_dir <- file.path(root, "LaTeX", "figures", "models")
table_dir <- file.path(root, "LaTeX", "tables")
metadata_dir <- file.path(root, "Datos", "metadata")
dir.create(fig_dir, recursive = TRUE, showWarnings = FALSE)
dir.create(table_dir, recursive = TRUE, showWarnings = FALSE)
theme_extension <- function() theme_minimal(base_size = 11) +
  theme(panel.grid.minor = element_blank(), legend.position = "bottom",
        strip.text = element_text(face = "bold"), plot.title = element_text(face = "bold"),
        plot.caption = element_text(hjust = 0, size = 9, lineheight = 1.15),
        plot.margin = margin(12, 18, 12, 12), panel.spacing = grid::unit(1.0, "lines"))
colours <- c(municipal_plus_state_year = "#1d4ed8", municipal_plus_year = "#b45309")
shapes <- c(municipal_plus_state_year = 16, municipal_plus_year = 17)
linetypes <- c(municipal_plus_state_year = "solid", municipal_plus_year = "dashed")
fe_scales <- function() list(
  scale_colour_manual(values = colours, breaks = fe_order, labels = fe_labels, name = NULL),
  scale_shape_manual(values = shapes, breaks = fe_order, labels = fe_labels, name = NULL))
with_plot_labels <- function(dt) {
  dt <- copy(dt)
  dt[, `:=`(scale_plot = factor(scale_labels[transformation], levels = scale_labels),
            fe_plot = factor(fe_id, levels = fe_order),
            spec_plot = factor(spec_labels[spec_id], levels = rev(spec_labels)))]
  dt
}
fmt <- function(x, digits = 3) ifelse(is.na(x), "NA", formatC(x, format = "f", digits = digits))
fmt_measure <- function(x, digits = 4L) {
  out <- fmt(x, digits)
  tiny <- is.finite(x) & x != 0 & abs(x) < 10^(-digits)
  out[tiny] <- formatC(x[tiny], format = "e", digits = 3)
  out
}
fmt_p <- function(x) ifelse(is.na(x), "NA", ifelse(x < .0001, "<0.0001", fmt(x, 4)))
fmt_p_tex <- function(x) ifelse(is.na(x), "NA", ifelse(x < .0001, "$<0.0001$", fmt(x, 4)))
draws_text <- paste(format(unique(est$B), big.mark = ",", trim = TRUE), collapse = "/")
interval_note <- paste0("Pointwise 95% state WCR Webb intervals; ", draws_text, " draws; equal municipal weights.")
units_note <- "Fiscal Y is real 2020 pesos per capita. Log1p and IHS contrasts are transformed units, not percentage effects."
causal_note <- "Conditional contrasts require counterfactual continuation, no anticipation and limited selection on gains."
manifest <- list()
save_figure <- function(plot, stem, width, height, description) {
  for (ext in c("png", "pdf")) {
    path <- file.path(fig_dir, paste0(prefix, stem, ".", ext))
    ggsave(path, plot, width = width, height = height, dpi = 180, bg = "white")
    manifest[[length(manifest) + 1L]] <<- data.table(
      artifact = stem, format = ext,
      path = file.path("LaTeX", "figures", "models", paste0(prefix, stem, ".", ext)),
      description = description)
  }
}

main <- est[spec_id == "heterogeneous_slopes" & contrast == "post_minus_pre"]
stopifnot(nrow(main) == 6L)
main <- main[match(config_order, config_id)]
main_plot <- with_plot_labels(main)
p1 <- ggplot(main_plot, aes(estimate, fe_plot, colour = fe_id, shape = fe_id)) +
  geom_vline(xintercept = 0, colour = "#64748b", linewidth = .35) +
  geom_errorbar(aes(xmin = wild_ci_low, xmax = wild_ci_high),
                orientation = "y", width = .15, linewidth = .7) +
  geom_point(size = 2.7) +
  facet_wrap(~scale_plot, ncol = 1, scales = "free_x") +
  scale_y_discrete(labels = fe_labels, limits = rev(fe_order)) + fe_scales() +
  guides(colour = "none", shape = "none") +
  labs(title = "Transformation and fixed-effects sensitivity",
       subtitle = "Heterogeneous slopes: mean 2021-2024 minus mean 2017-2020",
       x = "Recipient-average adjusted contrast (units differ across panels)", y = NULL,
       caption = paste(interval_note, units_note, causal_note, sep = "\n")) + theme_extension()
save_figure(p1, "main_comparison", 10.2, 7.8,
            "Reference post-minus-pre contrasts across transformations and fixed effects.")

profile <- est[spec_id == "heterogeneous_slopes" & !is.na(event_year)]
base_profile <- config_meta[, .(config_id, outcome_id, transformation, fe_id,
  spec_id = "heterogeneous_slopes", event_year = 2020L, estimate = 0,
  wild_ci_low = NA_real_, wild_ci_high = NA_real_)]
profile <- with_plot_labels(rbindlist(list(profile, base_profile), fill = TRUE))
setorder(profile, config_id, event_year)
dodge <- position_dodge(width = .18)
p2 <- ggplot(profile, aes(event_year, estimate, colour = fe_id, shape = fe_id, group = fe_id)) +
  geom_hline(yintercept = 0, colour = "#64748b", linewidth = .35) +
  geom_vline(xintercept = 2020.5, linetype = "dashed", colour = "#64748b") +
  geom_line(aes(linetype = fe_id), linewidth = .6, position = dodge) +
  geom_linerange(data = profile[event_year != 2020L],
    aes(ymin = wild_ci_low, ymax = wild_ci_high), linewidth = .65, position = dodge) +
  geom_point(size = 2, position = dodge) +
  facet_wrap(~scale_plot, ncol = 1, scales = "free_y") + fe_scales() +
  scale_linetype_manual(values = linetypes, breaks = fe_order, labels = fe_labels, name = NULL) +
  scale_x_continuous(breaks = 2017:2024) +
  labs(title = "Heterogeneous slopes: annual recipient-average contrasts",
       subtitle = "Fixed sample and 2015 covariates within outcome; separate vertical scales",
       x = "Year", y = "Adjusted contrast relative to 2020",
       caption = paste(interval_note,
         "2020 is normalized to zero; pre-2021 contrasts are diagnostics, not withdrawal effects.",
         units_note, sep = "\n")) + theme_extension()
save_figure(p2, "event_study", 10.2, 10.2,
            "Annual heterogeneous-slopes contrasts, preserving transformed outcome units.")

comparison <- with_plot_labels(est[is.na(event_year)])
comparison[, window_plot := factor(ifelse(contrast == "post_minus_pre",
  "Post mean minus 2017-2020 mean", "Post mean relative to 2020*"),
  levels = c("Post mean minus 2017-2020 mean", "Post mean relative to 2020*"))]
p3 <- ggplot(comparison, aes(estimate, spec_plot, colour = fe_id, shape = fe_id, group = fe_id)) +
  geom_vline(xintercept = 0, colour = "#64748b", linewidth = .35) +
  geom_errorbar(aes(xmin = wild_ci_low, xmax = wild_ci_high),
                orientation = "y", width = .12, linewidth = .65,
                position = position_dodge(width = .35)) +
  geom_point(size = 2, position = position_dodge(width = .35)) +
  facet_wrap(vars(scale_plot, window_plot), ncol = 2, scales = "free_x") + fe_scales() +
  labs(title = "Sensitivity across the four prespecified specifications",
       x = "Recipient-average adjusted contrast (panel-specific units)", y = NULL,
       caption = paste(interval_note,
         "*The linear-trend row contrasts with an extrapolated untreated cohort trajectory, not a raw change from 2020.",
         "It has no post-minus-pre cell and no saturated lead test. Same sample and covariates within outcome.",
         units_note, sep = "\n")) + theme_extension()
save_figure(p3, "specification_comparison", 13.5, 10.6,
            "All prespecified summary contrasts; trend counterfactual is explicitly distinguished.")

# The compact table reports the planned reference pair and full summary family;
# the memo preserves both outcome-pair alternatives exactly as stored.
mean_pre <- pre[spec_id == "heterogeneous_slopes" & test == "mean_recipient_leads",
                .(config_id, mean_pre_p = wild_p)]
all_pre <- pre[spec_id == "heterogeneous_slopes" & test == "all_exposure_leads",
               .(config_id, all_pre_p = wild_p)]
main <- merge(merge(main, mean_pre, by = "config_id", all.x = TRUE), all_pre,
              by = "config_id", all.x = TRUE)
main <- main[match(config_order, config_id)]
stopifnot(nrow(mean_pre) == 6L, nrow(all_pre) == 6L,
          !anyDuplicated(mean_pre$config_id), !anyDuplicated(all_pre$config_id))
tex_scale <- c(log1p = "Security: $\\log(1+Y)$", asinh = "Security: IHS$(Y)$",
               level = "Drug records / 100,000")
holm_headers <- c("Holm pair $p$", "Holm 42 $p$")
rows <- vapply(seq_len(nrow(main)), function(i) {
  r <- main[i]
  vals <- c(tex_scale[r$transformation], fe_short[r$fe_id], fmt(r$estimate),
            paste0("[", fmt(r$wild_ci_low), ", ", fmt(r$wild_ci_high), "]"),
            fmt_p_tex(r$wild_p), vapply(table_holm, function(v) fmt_p_tex(r[[v]]), character(1)),
            fmt_p_tex(r$mean_pre_p), fmt_p_tex(r$all_pre_p))
  paste0(paste(vals, collapse = " & "), " \\\\")
}, character(1))
table_path <- file.path(table_dir, paste0(prefix, "results.tex"))
sample_note <- paste(vapply(unique(main$outcome_id), function(o) {
  rr <- main[outcome_id == o][1]
  paste0(if (o == "security_spending") "Spending" else "Drug records", ": ",
         rr$municipalities, " municipalities, ", rr$recipients, " recipients")
}, character(1)), collapse = "; ")
writeLines(c("\\begin{table}[htbp]", "\\centering", "\\small",
  "\\caption{Transformation and fixed-effects sensitivity: recipient-average contrasts}",
  "\\label{tab:wooldridge-ihs-fe}", "\\resizebox{\\textwidth}{!}{%",
  paste0("\\begin{tabular}{ll", paste(rep("r", 5L + length(table_holm)), collapse = ""), "}"),
  "\\toprule", paste0(paste(c("Outcome scale", "Additional FE", "Contrast", "WCR 95\\% CI",
    "WCR $p$", holm_headers, "Pre mean $p$", "Pre all $p$"), collapse = " & "), " \\\\") ,
  "\\midrule", rows, "\\bottomrule", "\\end{tabular}}",
  "\\begin{minipage}{0.98\\textwidth}\\footnotesize",
  paste0("Heterogeneous-slopes specification. Contrast: mean 2021--2024 minus mean 2017--2020, averaged over retained recipients. ",
    sample_note, ". All models include municipal effects and the same three 2015 covariates with annual coefficients and treatment moderation. ",
    "Additional effects are state-by-year or common year effects. Fiscal $Y$ is real 2020 pesos per capita; log1p and IHS units are not percentage effects. ",
    "Intervals are pointwise 95\\% state WCR Webb intervals by test inversion. Pre mean tests the three average leads; Pre all tests all exposure leads. ",
    "Holm pair adjusts spending and drug records within each FE/specification/contrast; fiscal rows use their own transformation and drug records use the IHS pair. Holm 42 covers all prespecified summaries. Values are copied from the estimator; both pair variants are retained in the memo. ",
    "Support is limited; causal interpretation requires counterfactual continuation, no anticipation and limited selection on gains."),
  "\\end{minipage}", "\\end{table}"), table_path)

markdown_table <- function(dt, digits = 4L) {
  if (!nrow(dt)) return("No rows recorded.")
  d <- copy(dt)
  for (v in names(d)) {
    if (is.numeric(d[[v]])) {
      d[, (v) := if (grepl("(^|_)p$|^holm", v)) fmt_p(get(v)) else
        if (all(is.na(get(v)) | get(v) == floor(get(v)))) as.character(get(v)) else fmt_measure(get(v), digits)]
    }
    d[, (v) := gsub("|", "/", fifelse(is.na(get(v)), "NA", as.character(get(v))), fixed = TRUE)]
  }
  c(paste0("| ", paste(names(d), collapse = " | "), " |"),
    paste0("|", paste(rep("---", ncol(d)), collapse = "|"), "|"),
    apply(d, 1L, function(r) paste0("| ", paste(r, collapse = " | "), " |")))
}
summary_rows <- est[is.na(event_year)]
summary_rows[, config_sort := match(config_id, config_order)]
summary_rows[, spec_sort := match(spec_id, names(spec_labels))]
setorder(summary_rows, config_sort, spec_sort, contrast)
summary_columns <- c("config_id", "spec_id", "contrast", "estimate", "wild_ci_low", "wild_ci_high", "wild_p", holm_cols)
diagnostic_columns <- intersect(c("config_id", "spec_id", "regressors", "rank", "condition_number",
  "fwl_coefficient_max_error", "fwl_residual_max_error", "crv1_relative_error"), names(diagnostics))
pre_columns <- intersect(c("config_id", "spec_id", "test", "restrictions", "wild_p", "status"), names(pre))
validation_path <- file.path(processed_dir, "diagnostics", "wooldridge_ihs_fe_validation12_all.csv")
validation <- if (file.exists(validation_path)) fread(validation_path) else NULL
source_paths <- c(file.path(processed_dir, "models", paste0(prefix,
  c("estimates", "pretrend_tests", "fit_diagnostics", "fiscal_transform_audit",
    "zero_transitions", "unit_scale_diagnostics"), ".csv")),
  file.path(processed_dir, "models", paste0("wooldridge_pilot_",
    c("sample_summary", "covariate_support"), ".csv")), plan_path,
  file.path(root, "Codigo", "05_figures_tables", "73_wooldridge_ihs_fe_figures_tables.R"))
hashes <- data.table(file = basename(source_paths), md5 = unname(tools::md5sum(source_paths)))
headline_ids <- c("security_ihs_state_year", "security_ihs_year", "narcomenudeo_state_year", "narcomenudeo_year")
headline_labels <- c("Gasto IHS con FE municipio y estado×año", "Gasto IHS con FE municipio y año",
                     "Narcomenudeo con FE municipio y estado×año", "Narcomenudeo con FE municipio y año")
headline <- vapply(seq_along(headline_ids), function(j) {
  r <- main[config_id == headline_ids[j]]
  stopifnot(nrow(r) == 1L)
  paste0("- ", headline_labels[j], ": contraste ", fmt(r$estimate), " [IC95% ",
    fmt(r$wild_ci_low), ", ", fmt(r$wild_ci_high), "]; p WCR = ", fmt_p(r$wild_p),
    ", Holm pareja = ", fmt_p(r$holm_two_outcomes), ", Holm42 = ", fmt_p(r$holm_all_summaries),
    ". Diagnósticos previos: p del promedio = ", fmt_p(r$mean_pre_p),
    "; p de todos los coeficientes de exposición = ", fmt_p(r$all_pre_p), ".")
}, character(1))
memo <- c("# Extensión Wooldridge: IHS y efectos fijos", "", "Fecha: 2026-10-08.", "",
  "Esta robustez exploratoria fue solicitada después de conocer el primer piloto. La cuadrícula se fijó antes de los nuevos ajustes; no es un prerregistro externo.", "",
  paste0("Se presentan ", nrow(diagnostics), " ajustes, ", nrow(est), " contrastes escalares y ",
    nrow(pre), " registros de pruebas previas/no aplicabilidad en seis configuraciones. ",
    "Los resultados proceden de los CSV del estimador 72; este generador no estima modelos ni recalcula ajustes de multiplicidad."), "",
  "## Lectura de referencia", "",
  paste0("El contraste fiscal es negativo en ", main[outcome_id == "security_spending", sum(estimate < 0)],
    " de las ", main[outcome_id == "security_spending", .N],
    " configuraciones de transformación y efectos fijos. Esto describe una regularidad de signo dentro de la cuadrícula; las magnitudes de log1p e IHS pertenecen a escalas distintas y no se comparan como porcentajes."), "",
  "Resultados del modelo de pendientes heterogéneas y del contraste post menos pre, condicionados a su especificación. El gasto se expresa en unidades IHS y narcomenudeo en registros por 100 mil:", "",
  headline, "",
  "Estas cifras describen sensibilidad a la estructura de efectos fijos. No constituyen una prueba formal de diferencia entre configuraciones ni resuelven las amenazas de identificación descritas a continuación.", "",
  "## Diseño e interpretación", "",
  "La exposición sigue siendo la asignación FORTASEG 2020 relativa al ingreso no FORTASEG medio 2017–2019. Se conserva el panel balanceado 2017–2024 y la muestra de covariables 2015 de cada resultado. El retiro es común en 2021: la variación identifica contrastes diferenciales por exposición bajo los supuestos del modelo, no el efecto nacional común de la abolición.", "",
  "La estructura municipal + estado×año permite shocks anuales distintos por estado. La estructura municipal + año sólo elimina shocks comunes anuales; sus resultados pueden reflejar shocks estatales omitidos asociados a la exposición. El cambio entre estructuras no se interpreta como una mejora de identificación por producir un p menor.", "",
  "El bootstrap por estado absorbe los efectos municipales. Cuando los efectos de año son comunes se conservan sus siete indicadores explícitos, y todos los controles se reestiman en cada réplica. Los indicadores comunes de año no se proyectan una sola vez como si estuvieran anidados dentro del estado.", "",
  "El efecto promedio se calcula mediante contrastes de predicciones por receptor, incluyendo los productos dosis×covariable. El promedio post menos pre usa las mismas ventanas CGBS: 2021–2024 y 2017–2020. En `heterogeneous_cohort_trend`, `post_average_vs_2020` conserva la tendencia receptora dentro del contrafactual extrapolado; no equivale a un cambio bruto respecto de 2020 y no tiene anticipos saturados para probar.", "",
  "## Transformación fiscal, unidades y ceros", "",
  "El resultado fiscal parte de gasto real en pesos de 2020 por habitante. Se comparan `log1p(Y)` e `asinh(Y) = log(Y + sqrt(1 + Y^2))` sobre exactamente las mismas observaciones. Ambas transformaciones conservan los ceros y modifican la ponderación implícita de los márgenes extensivo e intensivo; no convierten los contrastes automáticamente en porcentajes. La transformación IHS no se aplica a la exposición ni al resultado de narcomenudeo.", "",
  paste0("En la muestra fiscal retenida se registran ", sum(zero_audit$zeros), " ceros entre ",
    sum(zero_audit$observations), " observaciones municipio-año (",
    fmt(100 * sum(zero_audit$zeros) / sum(zero_audit$observations), 2), "%). ",
    "La transformación se aplica a cada observación anual antes de promediar ventanas."), "",
  "Chen y Roth (2024), [Logs with Zeros? Some Problems and Solutions](https://doi.org/10.1093/qje/qjad054), QJE 139(2): 891–936, muestran que los efectos promedio de transformaciones de este tipo dependen de las unidades del resultado, especialmente con cambios en el margen extensivo. [Versión de los autores consultada](https://arxiv.org/abs/2212.06080). Se mantiene la unidad monetaria declarada; no se transforma un contraste IHS mediante exponenciación para llamarlo cambio porcentual.", "",
  "Auditoría fiscal copiada del output del estimador. Los ceros observados no distinguen ausencia efectiva de gasto y problemas de registro:", "", markdown_table(zero_audit), "",
  "Transiciones observadas entre 2020 y 2021:", "", markdown_table(zero_transitions), "",
  "Diagnóstico de unidades IHS (puntos sin nueva inferencia): el multiplicador se aplica al gasto en niveles antes de transformar. Comparar esos puntos documenta sensibilidad del estimando a la unidad; no permite escoger una unidad por significancia.", "", markdown_table(unit_scale), "",
  "## Configuraciones y muestra", "", markdown_table(config_meta), "",
  "Muestras originales del piloto y exclusiones por covariables:", "", markdown_table(sample), "",
  "El soporte poblacional sigue siendo limitado. El cambio de transformación o de efectos fijos no crea municipios de comparación en regiones sin soporte. Diagnósticos ya documentados, mantenidos en la misma muestra:", "",
  markdown_table(support[covariate == "log_population_2015"]), "",
  "## Comparación de referencia", "",
  "Las filas siguientes pertenecen a `heterogeneous_slopes` y al contraste entre ventanas. Cada intervalo es puntual; ni su exclusión de cero ni la comparación visual de intervalos constituye una prueba de diferencia entre configuraciones.", "",
  markdown_table(main[, c("config_id", "estimate", "wild_ci_low", "wild_ci_high", "wild_p", holm_cols,
                         "mean_pre_p", "all_pre_p"), with = FALSE]), "",
  "## Todos los resúmenes prefijados", "",
  paste0("Se preservan las familias Holm del estimador: ", paste(paste0("`", holm_cols, "`"), collapse = ", "),
    ". Las parejas usan gasto log1p o gasto IHS por separado, junto con narcomenudeo, dentro de cada combinación FE/modelo/contraste. `holm_two_outcomes` usa la transformación propia del gasto y la pareja IHS para narcomenudeo. `holm_all_summaries` ajusta los 42 resúmenes de la extensión. ",
    "No se combinan valores ajustados de familias diferentes ni se selecciona la familia que produce el menor p. Los p reportados como cero se muestran como <0.0001, según la resolución Monte Carlo."), "",
  markdown_table(summary_rows[, ..summary_columns]), "",
  "## Diagnósticos previos", "", markdown_table(pre[, ..pre_columns]), "",
  "La prueba del promedio de anticipos y la prueba de todos los coeficientes de exposición son hipótesis distintas. No rechazar no acredita exogeneidad estricta ni ausencia de selección sobre ganancias. La tendencia lineal tiene una restricción contrafactual impuesta y no una prueba saturada equivalente.", "",
  "## Diagnósticos numéricos y verificación", "", markdown_table(diagnostics[, ..diagnostic_columns], 8L), "",
  if (is.null(validation)) "La validación independiente 12 todavía no figura en su ruta de salida; no se afirma que haya pasado." else
    if (all(validation$passed)) paste0("Validación independiente 12: ", sum(validation$passed), "/", nrow(validation),
      " comprobaciones aprobadas.") else paste0("La validación independiente 12 no ha concluido satisfactoriamente: ",
      sum(validation$passed), "/", nrow(validation), " comprobaciones aprobadas y ", sum(!validation$passed),
      " fallidas. No se declara la validación aprobada."), "",
  "Los CSV, gráficos y tablas constituyen resultados condicionales y exploratorios. Persisten las restricciones de continuidad contrafactual, no anticipación, selección de pendientes y soporte. Los registros de narcomenudeo pueden responder a actividad policial y a cambios de reporte.", "",
  "## Trazabilidad y reproducción", "", markdown_table(hashes), "",
  "```sh", "Rscript Codigo/04_analysis/72_wooldridge_ihs_fe_robustness.R",
  "Rscript Codigo/tests/12_validate_wooldridge_ihs_fe.R",
  "Rscript Codigo/05_figures_tables/73_wooldridge_ihs_fe_figures_tables.R", "```", "",
  "Este generador sólo escribe figuras `wooldridge_ihs_fe_*`, la tabla nueva, el manifest de figuras y este memo. Los resultados anteriores y las fuentes del manuscrito se conservan.")
memo_path <- file.path(metadata_dir, "wooldridge_ihs_fe_results_2026_10_08.md")
writeLines(memo, memo_path, useBytes = TRUE)
fwrite(rbindlist(manifest), file.path(metadata_dir, "wooldridge_ihs_fe_figure_manifest_2026_10_08.csv"))
message("Generated extension figures, table and source-backed results memo.")
