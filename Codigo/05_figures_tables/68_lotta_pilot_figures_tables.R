source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs_lotta"), file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("data.table", "ggplot2"))

# Scientific artifacts for all predeclared models. Failed convergence never
# becomes a plotted inferential interval, and no outcome selects a model.
read_csv <- function(path) fread(file.path(root, path))
est <- read_csv("Datos/processed/models/lotta_withdrawal_estimates.csv")
dg <- read_csv("Datos/processed/models/lotta_withdrawal_diagnostics.csv")
support <- read_csv("Datos/processed/models/lotta_withdrawal_support.csv")
state_support <- read_csv("Datos/processed/models/lotta_withdrawal_state_support.csv")
drift <- read_csv("Datos/processed/models/lotta_withdrawal_drift_scenarios.csv")
ppc <- read_csv("Datos/processed/models/lotta_withdrawal_ppc.csv")
attempts <- read_csv("Datos/processed/models/lotta_assignment_attempts.csv")
assignment <- read_csv("Datos/processed/models/lotta_assignment_posterior_summary.csv")
assignment_bins <- read_csv("Datos/processed/diagnostics/lotta_assignment_ppc_bins.csv")
outcomes <- c("security_log", "security_pc", "inegi_homicide", "sesnsp_homicide",
              "total_crime", "narcomenudeo")
model_ids <- c("state_re_1", "state_re_0_5", "state_re_2", "iid_matched", "iid_author")
stopifnot(nrow(est) == 30L, !anyDuplicated(est[, .(outcome_id, model_id)]),
          setequal(est$outcome_id, outcomes), setequal(est$model_id, model_ids))
setorder(attempts, fit_id, attempt)
last_attempts <- attempts[, .SD[.N], by = fit_id]
stopifnot(nrow(last_attempts) == 10L)
assignment <- assignment[last_attempts[, .(fit_id, attempt)], on = .(fit_id, attempt), nomatch = 0]
assignment_bins <- assignment_bins[last_attempts[, .(fit_id, attempt)], on = .(fit_id, attempt), nomatch = 0]

fig_dir <- file.path(root, "LaTeX", "figures", "models")
table_dir <- file.path(root, "LaTeX", "tables")
dir.create(fig_dir, recursive = TRUE, showWarnings = FALSE)
dir.create(table_dir, recursive = TRUE, showWarnings = FALSE)
figure_theme <- function() theme_minimal(base_size = 11) +
  theme(panel.grid.minor = element_blank(), panel.grid.major.y = element_blank(),
        axis.line.x = element_line(colour = "#64748b", linewidth = .3),
        strip.text = element_text(face = "bold"),
        plot.title = element_text(face = "bold", size = 14),
        plot.subtitle = element_text(colour = "#475569"),
        plot.caption = element_text(hjust = 0, size = 9, colour = "#475569"),
        plot.margin = margin(14, 18, 14, 14), legend.position = "bottom")
status_en <- function(x) ifelse(x == "not_converged", "Did not converge",
  ifelse(x == "execution_failed", "Execution failed", paste0("Status: ", x)))
status_es <- function(x) ifelse(x == "not_converged", "Sin convergencia",
  ifelse(x == "execution_failed", "Falló la ejecución", paste0("Estado: ", x)))
save_plot <- function(p, name, width, height, failure_panels = character(),
                      failure_notice = "Reference did not converge") {
  # A failed model has no inferential x range. Replace its empty panel with
  # a status notice and remove dummy numeric axes introduced by ggplot.
  draw <- p
  if (length(failure_panels)) {
    layout <- ggplot_build(p)$layout$layout
    draw <- ggplotGrob(p)
    empty <- layout[as.character(layout$panel) %in% failure_panels, , drop = FALSE]
    stopifnot(nrow(empty) == length(failure_panels),
              length(failure_notice) %in% c(1L, length(failure_panels)))
    notices <- rep_len(failure_notice, length(failure_panels))
    for (i in seq_len(nrow(empty))) {
      row <- empty$ROW[i]
      col <- empty$COL[i]
      panel_name <- sprintf("panel-%d-%d", col, row)
      panel_index <- which(draw$layout$name == panel_name)
      stopifnot(length(panel_index) == 1L)
      notice <- notices[match(as.character(empty$panel[i]), failure_panels)]
      draw$grobs[[panel_index]] <- grid::textGrob(notice,
        gp = grid::gpar(col = "#64748b", fontsize = 11))
      axis_names <- c(sprintf("axis-%s-%d-%d", c("t", "b"), col, row),
                      sprintf("axis-%s-%d-%d", c("l", "r"), row, col))
      for (j in which(draw$layout$name %in% axis_names)) draw$grobs[[j]] <- grid::nullGrob()
    }
  }
  ggsave(file.path(fig_dir, paste0(name, ".png")), draw, width = width, height = height,
         dpi = 300, bg = "white")
  ggsave(file.path(fig_dir, paste0(name, ".pdf")), draw, width = width, height = height,
         device = grDevices::cairo_pdf, bg = "white")
}
english_labels <- c(
  security_log = "Security spending\nlog(1 + real 2020 MXN per capita)",
  security_pc = "Security spending\nreal 2020 MXN per capita",
  inegi_homicide = "INEGI homicide deaths\nper 100,000 residents",
  sesnsp_homicide = "SESNSP intentional homicide\nper 100,000 residents",
  total_crime = "Total recorded crime\nper 100,000 residents",
  narcomenudeo = "Recorded retail-drug offenses\nper 100,000 residents")
spanish_labels <- c(security_log = "Gasto de seguridad, log(1 + pesos reales de 2020 por habitante)",
  security_pc = "Gasto de seguridad, pesos reales de 2020 por habitante",
  inegi_homicide = "Homicidios INEGI por 100 mil",
  sesnsp_homicide = "Homicidios SESNSP por 100 mil",
  total_crime = "Delitos registrados por 100 mil",
  narcomenudeo = "Narcomenudeo registrado por 100 mil")
model_labels <- c(state_re_1 = "State RE: scale 1", state_re_0_5 = "State RE: scale 0.5",
  state_re_2 = "State RE: scale 2", iid_matched = "IID: matched priors", iid_author = "IID: author priors")
est[, `:=`(panel = factor(english_labels[outcome_id], levels = english_labels[outcomes]),
           model = factor(model_labels[model_id], levels = rev(model_labels[model_ids])),
           model_group = ifelse(grepl("^state", model_id), "State random effects", "Independent errors"))]
valid <- est[status == "converged"]
p <- ggplot(valid, aes(x = median, y = model, colour = model_group, shape = model_group)) +
  geom_vline(xintercept = 0, linetype = 2, colour = "#475569", linewidth = .45) +
  geom_errorbar(aes(xmin = cri95_low, xmax = cri95_high), orientation = "y", width = .12) +
  geom_point(size = 2.3) + facet_wrap(~panel, ncol = 2, scales = "free_x", drop = FALSE) +
  geom_text(data = est[status != "converged"],
    aes(x = -Inf, y = model, label = status_en(status)), inherit.aes = FALSE,
    hjust = -.05, colour = "#64748b", size = 2.7) +
  scale_y_discrete(drop = FALSE) +
  scale_colour_manual(values = c("State random effects" = "#0f4c81", "Independent errors" = "#946515")) +
  scale_shape_manual(values = c("State random effects" = 16, "Independent errors" = 1)) +
  labs(title = "LoTTA estimates of changes at the population threshold",
    subtitle = "Mean 2021-2022 minus mean 2019-2020; fixed 100,000 cutoff; population domain 55,000-145,000",
    x = "Change in the discontinuity (panel-specific units and scales)", y = NULL, colour = NULL, shape = NULL,
    caption = paste0("Medians and conditional 95% marginal credible intervals. ", nrow(valid), "/30 models passed the declared MCMC criteria.\n",
      "Nonconverged models omitted from inferential marks, retained in tables. State RE is parametric, not cluster-robust inference.\n",
      "A causal decomposition requires an explicit programme-continuation regime and its unobserved counterfactual drift.")) + figure_theme()
save_plot(p, "lotta_withdrawal_model_intervals", 11.5, 10.2,
  failure_panels = setdiff(as.character(unique(est$panel)), as.character(unique(valid$panel))),
  failure_notice = "No model met MCMC criteria")

pri <- copy(est[model_id == "state_re_1"])
pri[, sample_label := sprintf("N = %d (%d below / %d above)", n, n_left, n_right)]
p <- ggplot(pri[status == "converged"], aes(x = median, y = sample_label)) +
  geom_vline(xintercept = 0, linetype = 2, colour = "#475569") +
  geom_errorbar(aes(xmin = cri_family_low, xmax = cri_family_high), orientation = "y",
                width = .16, colour = "#94a3b8", linewidth = .65) +
  geom_errorbar(aes(xmin = cri95_low, xmax = cri95_high), orientation = "y",
                width = .1, colour = "#0f4c81", linewidth = 1) +
  geom_point(colour = "#0f4c81", size = 2.4) +
  geom_text(data = pri[status != "converged"],
    aes(x = 0, y = sample_label, label = status_en(status)), inherit.aes = FALSE,
    colour = "#64748b", size = 3) +
  facet_wrap(~panel, ncol = 2, scales = "free", drop = FALSE) +
  labs(title = "Reference LoTTA reduced forms", subtitle = "State random intercepts; prior scale 1; same four-year contrast and fixed cutoff",
    x = "Change in the discontinuity (panel-specific units and scales)", y = NULL,
    caption = "Blue: 95% marginal credible interval. Grey: 99.1667% widened marginal interval for six-outcome reporting.\nNo joint-posterior or frequentist coverage guarantee is claimed. Parametric state dependence and a counterfactual continuation restriction remain assumptions.") + figure_theme()
save_plot(p, "lotta_withdrawal_reference_intervals", 11, 7.4,
  failure_panels = as.character(pri[status != "converged", panel]),
  failure_notice = paste("Reference:", status_en(pri[status != "converged", status])))

# Fixed counterfactual-drift scenarios shift the same posterior; these are
# not draws from a posterior distribution for the unobserved drift B.
dd <- copy(drift[model_id == "state_re_1" & status == "converged" &
                  anchor == "pre_max_point" & K %in% c(0, .5, 1)])
dd[, `:=`(panel = factor(english_labels[outcome_id], levels = english_labels[outcomes]),
           relative_B = B / G)]
dd[, scenario := factor(sprintf("B = %+.1f G", relative_B),
                          levels = sprintf("B = %+.1f G", c(1, .5, 0, -.5, -1)))]
p <- ggplot(dd, aes(x = median, y = scenario)) +
  geom_vline(xintercept = 0, linetype = 2, colour = "#475569") +
  geom_errorbar(aes(xmin = cri95_low, xmax = cri95_high), orientation = "y",
                width = .15, colour = "#0f4c81") +
  geom_point(colour = "#0f4c81", size = 2.3) +
  geom_text(data = pri[status != "converged"],
    aes(x = 0, y = "B = +0.0 G", label = status_en(status)), inherit.aes = FALSE,
    colour = "#64748b", size = 3) +
  facet_wrap(~panel, ncol = 2, scales = "free_x", drop = FALSE) +
  labs(title = "Sensitivity to counterfactual changes in the threshold jump",
    subtitle = "Reference state-RE model; fixed scenarios for psi = delta - B relative to a continuation regime",
    x = "Scenario effect (panel-specific units and scales)", y = NULL,
    caption = "G: largest absolute annual change in the pre-withdrawal (2017-2020) jump, from the earlier balanced RD sample.\nMedians and conditional 95% marginal credible intervals. G is an external scale, not an identified bound; B has no estimated posterior.\nAll declared scenarios, including the uncertainty-based G and K = 2, remain in the data tables.") + figure_theme()
if (nrow(dd)) save_plot(p, "lotta_withdrawal_drift_scenarios", 11, 8.8,
  failure_panels = as.character(pri[status != "converged", panel]),
  failure_notice = paste("Reference:", status_en(pri[status != "converged", status])))

pc <- copy(ppc[model_id == "state_re_1" & status == "converged" & group == "all"])
pc[, `:=`(panel = factor(english_labels[outcome_id], levels = english_labels[outcomes]),
           check = factor(statistic, levels = c("min", "mean", "sd", "q99", "max")))]
p <- ggplot(pc, aes(x = predicted_median, y = check)) +
  geom_errorbar(aes(xmin = predicted_low, xmax = predicted_high), orientation = "y",
                width = .12, colour = "#0f4c81") +
  geom_point(aes(shape = "Posterior predictive"), colour = "#0f4c81", size = 2.2) +
  geom_point(aes(x = observed, shape = "Observed"), colour = "#9f1239", size = 2.6) +
  geom_text(data = pri[status != "converged"],
    aes(x = 0, y = "mean", label = status_en(status)), inherit.aes = FALSE,
    colour = "#64748b", size = 3) +
  facet_wrap(~panel, ncol = 2, scales = "free_x", drop = FALSE) +
  scale_shape_manual(values = c("Posterior predictive" = 16, "Observed" = 4)) +
  labs(title = "Posterior predictive checks of the outcome-change distribution",
    subtitle = "Reference state-RE model; global summaries for the exact estimation sample",
    x = "Distribution statistic (panel-specific units and scales)", y = NULL, shape = NULL,
    caption = "Blue: median and central 95% interval across 1,000 replicated datasets. Red crosses: observed statistics.\nConditional checks use the states already observed. Side and population-bin checks remain in the full diagnostic tables.") + figure_theme()
if (nrow(pc)) save_plot(p, "lotta_withdrawal_reference_ppc", 11, 8.2,
  failure_panels = as.character(pri[status != "converged", panel]),
  failure_notice = paste("Reference:", status_en(pri[status != "converged", status])))

aa <- assignment[variable == "c" & status == "completed"]
aa[, specification := factor(fit_id)]
p <- ggplot(aa, aes(x = median, y = specification)) +
  geom_vline(xintercept = 100000, linetype = 2, colour = "#475569") +
  geom_errorbar(aes(xmin = q025, xmax = q975), orientation = "y", width = .15, colour = "#0f4c81") +
  geom_point(colour = "#0f4c81", size = 2.5) +
  facet_wrap(~rule_year, ncol = 1, scales = "free_y") +
  labs(title = "Assignment-only cutoff diagnostics", subtitle = "Historical population; retained special-route beneficiaries; all fixed prior sensitivities",
       x = "Cutoff population (inhabitants)", y = NULL,
       caption = "Medians and 95% marginal credible intervals only for models meeting the declared c/j convergence criteria.\nThe legal cutoff is 100,000. A positive jump is imposed by the prior and does not itself validate an RD design.") + figure_theme()
if (nrow(aa)) save_plot(p, "lotta_assignment_cutoff_intervals", 11, 6.6)

bb <- assignment_bins[grepl("unknown_eta10|fixed_eta10", fit_id) & status == "completed"]
if (nrow(bb)) {
  bb[, `:=`(population = (lower + upper) / 2,
            specification = ifelse(grepl("_fixed_", fit_id), "Fixed cutoff", "Unknown cutoff"))]
  p <- ggplot(bb, aes(x = population, y = predicted_rate_mean, colour = specification)) +
    geom_vline(xintercept = 100000, linetype = 2, colour = "#475569") +
    geom_errorbar(aes(ymin = predicted_rate_q025, ymax = predicted_rate_q975), width = 1800,
                  position = position_dodge(width = 2000)) +
    geom_point(position = position_dodge(width = 2000)) +
    geom_point(data = unique(bb[, .(rule_year, population, observed_rate)]),
               aes(x = population, y = observed_rate), inherit.aes = FALSE, shape = 4,
               size = 2.7, colour = "#1f2937") +
    facet_wrap(~rule_year, ncol = 1) + coord_cartesian(ylim = c(0, 1)) +
    scale_colour_manual(values = c("Fixed cutoff" = "#0f4c81", "Unknown cutoff" = "#946515")) +
    scale_y_continuous(labels = scales::label_percent()) +
    labs(title = "Assignment model calibration", subtitle = "Eta = 0.10; the same bins and municipalities for each model",
         x = "Historical population (inhabitants)", y = "Positive allocation / probability", colour = NULL,
         caption = "Crosses: observed assignment shares. Points and bars: posterior mean probability and 95% credible interval for each bin.\nThese are in-sample descriptive checks, not tests of causal identification or receipt of actual funds.") + figure_theme()
  save_plot(p, "lotta_assignment_calibration", 10.5, 7.4)
}

fmt <- function(x, digits = 2L) ifelse(is.finite(x), sprintf(paste0("%.", digits, "f"), x), "NA")
int <- function(a, b) paste0("[", fmt(a), ", ", fmt(b), "]")
md <- function(x) paste0("| ", paste(x, collapse = " | "), " |")
primary_rows <- lapply(outcomes, function(v) {
  r <- pri[outcome_id == v]
  if (r$status != "converged") return(md(c(spanish_labels[v], status_es(r$status), "--", "--", "--", r$n)))
  md(c(spanish_labels[v], fmt(r$median), int(r$cri95_low, r$cri95_high),
       int(r$cri_family_low, r$cri_family_high), fmt(r$probability_negative, 3), r$n))
})
state_rows <- lapply(outcomes, function(v) {
  s <- state_support[outcome_id == v]
  both <- s$n_left > 0 & s$n_right > 0
  md(c(spanish_labels[v], nrow(s), sum(both), sum(!both), sum(s$n[!both])))
})
main_negative <- pri[status == "converged" & cri95_high < 0, outcome_id]
main_positive <- pri[status == "converged" & cri95_low > 0, outcome_id]
wide_sign <- pri[status == "converged" & (cri_family_high < 0 | cri_family_low > 0), outcome_id]
ppc_flag <- ppc[model_id == "state_re_1" & status == "converged" &
  (probability_replicate_ge_observed < .025 | probability_replicate_ge_observed > .975)]
reference_aux <- dg[model_id == "state_re_1" & grepl("^a[0-3][lr]$", variable)]
reference_aux <- reference_aux[pri[, .(outcome_id, attempt = final_attempt, status)],
  on = .(outcome_id, attempt), nomatch = 0]
aux_summary <- reference_aux[, .(status = unique(status),
  coefficient_count = .N, below_criterion = sum(!pass),
  max_rhat = max(rhat), min_ess_bulk = min(ess_bulk), min_ess_tail = min(ess_tail)),
  by = outcome_id]
stopifnot(nrow(aux_summary) == 6L, all(aux_summary$coefficient_count == 8L))
aux_rows <- lapply(outcomes, function(v) {
  a <- aux_summary[outcome_id == v]
  md(c(spanish_labels[v], a$below_criterion, fmt(a$max_rhat, 4),
       fmt(a$min_ess_bulk, 0), fmt(a$min_ess_tail, 0)))
})

memo <- c("# Resultados del piloto LoTTA para FORTASEG", "",
  "5 de octubre de 2026. Extensión exploratoria de asignación y diferencias en discontinuidades. El plan se fijó antes de estas cadenas, después de conocer los análisis anteriores: no es un prerregistro ni evidencia confirmatoria independiente. Todos los modelos, intentos y diagnósticos fijados en el plan se conservan; la tabla muestra sólo ajustes que cumplieron los criterios MCMC declarados para los parámetros objetivo.", "",
  sprintf("Cumplieron los criterios MCMC declarados %d de 30 modelos de resultados y %d de 10 modelos de asignación.",
          nrow(valid), sum(last_attempts$status == "completed")), "",
  "## Resultado principal y alcance", "",
  "El parámetro es el cambio del salto en el promedio 2021–2022 menos el promedio 2019–2020, en la población histórica de la regla 2020. La referencia añade interceptos aleatorios estatales de escala prior 1. Su posterior está condicionada a la media LoTTA, priors, error paramétrico y exogeneidad de los efectos estatales; no equivale a inferencia robusta agrupada. Estima un salto común condicionado a los interceptos estatales. Igualarlo al salto marginal requiere E[u_estado|X] = 0 y la composición geográfica supuesta. Los efectos estatales modifican la media y su regularización, de modo que la comparación con independencia es sensibilidad de modelización, no sólo de errores estándar.", "",
  md(c("Resultado y unidades", "Mediana", "CrI 95%", "CrI 99.1667%", "P(delta < 0)", "N")),
  md(rep("---", 6)), unlist(primary_rows), "",
  sprintf("En la referencia, %d intervalos marginales de 95%% excluyen cero y %d intervalos ampliados de 99.1667%% lo excluyen. Estas cuentas describen posteriors condicionadas; no validan el contrafactual de continuación ni convierten esta extensión en confirmatoria.",
    length(main_negative) + length(main_positive), length(wide_sign)), "",
  "Un intervalo que incluye cero expresa incertidumbre y no demuestra ausencia de efecto.", "",
  "### Soporte estatal", "",
  md(c("Resultado", "Estados", "Con ambos lados", "Con un solo lado", "Municipios en estados con un lado")),
  md(rep("---", 5)), unlist(state_rows), "",
  "Los estados con un solo lado del umbral no aportan una comparación interna de ambos lados. El modelo los incorpora mediante intercambiabilidad y exogeneidad paramétricas; el número total de estados no equivale al número de comparaciones dentro del estado.", "",
  "El contraste de log(1 + gasto real por habitante) no se convierte directamente en un cambio porcentual mediante exp(delta) - 1. Los resultados SESNSP describen delitos registrados y pueden cambiar con la actividad delictiva, la detección o el registro; narcomenudeo registrado tampoco mide consumo. Las tasas INEGI utilizan defunciones por lugar de ocurrencia.", "",
  "Cada resultado exige cuatro valores anuales finitos, de 2019 a 2022, en el dominio fijo; no se pondera por población. Las sensibilidades mantienen la misma muestra dentro de cada resultado, pero las muestras difieren entre resultados. Los faltantes no se convierten en cero. El alcance corresponde a los municipios con datos completos; extenderlo a todos los municipios del dominio requiere justificar la cobertura y su relación con el tratamiento y los resultados.", "",
  "Los seis resultados y cinco especificaciones están en `Datos/processed/models/lotta_withdrawal_estimates.csv`. Los modelos sin convergencia conservan sus draws y diagnósticos, pero no suministran una conclusión inferencial acreditada. No se escoge una especificación por su signo o intervalo.", "",
  "La nota técnica y los fallos por parámetro se reproducen con `Codigo/05_figures_tables/67_lotta_withdrawal_diagnostics.R` y se guardan en `Datos/metadata/lotta_withdrawal_results_2026_10_05.md`.", "",
  "### Diagnósticos auxiliares de las referencias", "",
  "El gate declarado exige Rhat <= 1.01 y ESS bulk/tail >= 1000 para el salto, nudos, escalas y vector de efectos estatales. Los ocho coeficientes a0–a3 de ambos lados se diagnostican, pero no forman parte de ese gate. Sus mínimos de ESS y máximo Rhat se reportan aquí para el último intento de cada referencia, incluidas las que no cumplen el gate objetivo.", "",
  md(c("Resultado", "Coeficientes bajo criterio (de 8)", "Rhat máximo", "ESS bulk mínimo", "ESS tail mínimo")),
  md(rep("---", 5)), unlist(aux_rows), "",
  "Cumplir el gate del objetivo no acredita exploración suficiente de toda la posterior. En particular, la baja ESS de pendientes y términos de cola limita la precisión de sus resúmenes y chequeos predictivos. Los diagnósticos por coeficiente están en `lotta_withdrawal_diagnostics.csv`; el cumplimiento del gate y el ajuste predictivo se evalúan por separado.", "",
  "## Asignación y corte", "",
  "El piloto usa población histórica y asignación/convenio positivo por separado en 2019 y 2020. Conserva beneficiarios debajo de 100 mil. El dominio es 55–145 mil y se comparan el corte legal fijo, un prior uniforme 90–110 mil, tres cotas mínimas del salto y un prior 95–105 mil. El salto positivo está impuesto por el modelo, de modo que su positividad posterior no prueba una discontinuidad.", "",
  "Las cadenas y auxiliares de asignación se documentan en `lotta_assignment_attempts.csv`, `lotta_assignment_posterior_summary.csv` y los diagnósticos; un corte con buen diagnóstico y un salto mal mezclado no acredita el ajuste completo. Una falla de mezcla tampoco demuestra ausencia de discontinuidad de asignación. Los problemas de redondeo de CODA se separan de los problemas reales de convergencia y se conservan sus archivos originales y adenda. El informe específico está en `Datos/processed/diagnostics/lotta_assignment_execution_note_2026_10_05.md`; sus figuras muestran asignación observada, referencias continuas y diagnósticos de todos los intentos, sin atribuir inferencia a cadenas fallidas.", "",
  "## Ajuste predictivo y sensibilidad", "",
  sprintf("En la referencia hubo %d discrepancias predictivas con cola menor a .025 o mayor a .975 entre los chequeos fijados. Es un diagnóstico descriptivo de especificación, sin ajuste de multiplicidad; no una prueba de identificación.", nrow(ppc_flag)), "",
  "El modelo gaussiano de cambios y su tratamiento de colas deben contrastarse con la distribución observada, incluidos ceros fiscales, asimetrías y extremos. Ver `lotta_withdrawal_ppc.csv` y `LaTeX/figures/models/lotta_withdrawal_reference_ppc.png`; los chequeos se condicionan a los estados ya observados y no son validación fuera de muestra.", "",
  "La deriva se conserva mediante delta = psi(r) + B(r), para un régimen de continuación r explícito. psi(r) es el salto local en el efecto de abolición frente a esa continuación, y B(r) es el cambio que habría tenido el salto bajo r respecto del periodo previo. El referente institucional hipotético prolonga la regla de asignación y el paquete de 2020 durante 2021–2022; sus montos, requisitos y ejecución deben precisarse para sostener una afirmación causal. psi(r) no es el efecto promedio en beneficiarios ni un LATE. Los modelos estiman delta, sin identificar r o B(r).", "",
  "Se reportan escenarios B = +/-K G, con K = 0, .5, 1 y 2, utilizando como escalas G las variaciones previas del salto y su incertidumbre conjunta. Además de utilizar otra muestra, G procede de saltos marginales previos, mientras el delta de RE es un salto común condicionado al estado. El puente entre ambos depende de las restricciones de composición y exogeneidad; G sigue siendo una escala externa, no una medida identificada de B. Los escenarios no son cotas identificadas, una posterior de B ni HonestDiD. Los resultados completos están en `lotta_withdrawal_drift_scenarios.csv`.", "",
  "## Interpretación causal", "",
  "LoTTA estima la relación local observada bajo sus supuestos paramétricos. Atribuir el cambio del salto a la desaparición requiere además un régimen explícito de continuación y restricciones sobre su deriva, historia de asignación, composición municipal y políticas concurrentes. La estimación no recupera el índice administrativo faltante de 2016–2018, ni transforma asignación en ministración, ejercicio o pago. Los registros SESNSP y fiscales retienen las reglas de medición originales.", "",
  "## Diagnóstico computacional adicional", "",
  "Diez pruebas con datos exclusivamente sintéticos compararon el backend por defecto y el módulo GLM de JAGS en los cinco modelos. Ambos completaron adaptación y produjeron valores finitos. GLM agrupa los coeficientes gaussianos; los nudos y escalas permanecen en actualizaciones escalares. Esta compatibilidad no demuestra mejora de mezcla en la muestra municipal. LoTTA/runjags no carga GLM por defecto, de modo que la tanda real no omitió una autoconfiguración oficial. La opción queda pendiente de validar con datos reales, sin cambiar el target posterior ni elegir modelos por su signo. Fuente y evidencia: `tmp/lotta_glm_sampler_probe_2026_10_05/README.md`.", "",
  "## Reproducción", "", "```sh",
  "Rscript Codigo/04_analysis/66_lotta_assignment_pilot.R",
  "Rscript Codigo/05_figures_tables/66_lotta_assignment_diagnostics.R",
  "Rscript Codigo/04_analysis/67_lotta_withdrawal_pilot.R --stage=all --workers=2",
  "Rscript Codigo/05_figures_tables/67_lotta_withdrawal_diagnostics.R",
  "Rscript Codigo/tests/09_validate_lotta_pilot.R",
  "Rscript Codigo/05_figures_tables/68_lotta_pilot_figures_tables.R", "```", "",
  "El entorno aislado y sus versiones están en `Datos/metadata/lotta_runtime_2026_10_05.json`; los instaladores son `Codigo/00_setup/02_build_lotta_jags.sh` y `02_install_lotta_runtime.R`. Los checkpoints evitan repetir una cadena con la misma firma y preservan los intentos fallidos. El plan previo y sus límites están en `lotta_pilot_analysis_plan_2026_10_05.md`.", "",
  "El manifiesto `Datos/metadata/lotta_pilot_figures_tables_manifest_2026_10_05.csv` registra las huellas de los insumos, el generador y los productos de esta síntesis. Fuentes primarias: [artículo LoTTA v3](https://arxiv.org/abs/2406.11585v3), [implementación fijada](https://github.com/JuliaMKowalska/LoTTA/tree/1fc3a9204828502e0f6ceb3aa03d412d2b1bdbc3). Las tablas y figuras se generan con el script 68, y no se editan a mano.")
writeLines(memo, file.path(root, "Datos", "metadata", "lotta_pilot_results_2026_10_05.md"))
write_tabular(ppc_flag, "diagnostics/lotta_withdrawal_reference_ppc_flags")
write_tabular(aux_summary, "diagnostics/lotta_withdrawal_reference_auxiliary_summary")

tex_rows <- vapply(outcomes, function(v) {
  r <- pri[outcome_id == v]
  label <- gsub("\n", " ", english_labels[v], fixed = TRUE)
  if (r$status != "converged") return(paste0(label, " & ", status_en(r$status), " & -- & -- & ", r$n, " \\\\"))
  paste0(label, " & ", fmt(r$median), " & ", int(r$cri95_low, r$cri95_high),
         " & ", int(r$cri_family_low, r$cri_family_high), " & ", r$n, " \\\\")
}, character(1))
writeLines(c("% Generated by Codigo/05_figures_tables/68_lotta_pilot_figures_tables.R",
  "\\begin{table}[htbp]", "\\centering\\small", "\\caption{Reference LoTTA reduced forms for the withdrawal contrast}",
  "\\label{tab:lotta-withdrawal-reference}", "\\resizebox{\\textwidth}{!}{%", "\\begin{tabular}{>{\\raggedright\\arraybackslash}p{5.0cm}rrrr}", "\\toprule",
  "Outcome & Median & 95\\% CrI & 99.1667\\% CrI & N \\\\", "\\midrule", tex_rows,
  "\\bottomrule", "\\end{tabular}}", "\\par\\vspace{0.3em}",
  "\\begin{minipage}{\\textwidth}\\footnotesize",
  "Notes: medians and conditional credible intervals for mean 2021--2022 minus mean 2019--2020. Historical population domain: 55,000--145,000; fixed cutoff: 100,000. Reported models meet the declared target-parameter MCMC criteria; auxiliary coefficients and predictive fit require separate diagnostics. State random intercepts use prior scale 1 and parametric exogeneity assumptions. The widened marginal interval reports six outcomes without a joint coverage guarantee. The change in the jump also includes unobserved counterfactual drift. State random effects do not provide cluster-robust inference.",
  "\\end{minipage}", "\\end{table}"),
  file.path(table_dir, "lotta_withdrawal_reference.tex"))
manifest_inputs <- c(
  "Datos/processed/models/lotta_withdrawal_estimates.csv",
  "Datos/processed/models/lotta_withdrawal_diagnostics.csv",
  "Datos/processed/models/lotta_withdrawal_support.csv",
  "Datos/processed/models/lotta_withdrawal_state_support.csv",
  "Datos/processed/models/lotta_withdrawal_drift_scenarios.csv",
  "Datos/processed/models/lotta_withdrawal_ppc.csv",
  "Datos/processed/models/lotta_assignment_attempts.csv",
  "Datos/processed/models/lotta_assignment_posterior_summary.csv",
  "Datos/processed/diagnostics/lotta_assignment_ppc_bins.csv")
manifest_outputs <- c(
  file.path("LaTeX/figures/models", paste0(rep(c("lotta_withdrawal_model_intervals",
    "lotta_withdrawal_reference_intervals", "lotta_withdrawal_drift_scenarios",
    "lotta_withdrawal_reference_ppc"), each = 2), rep(c(".png", ".pdf"), 4))),
  "LaTeX/tables/lotta_withdrawal_reference.tex",
  "Datos/metadata/lotta_pilot_results_2026_10_05.md",
  paste0("Datos/processed/diagnostics/lotta_withdrawal_reference_",
    rep(c("ppc_flags", "auxiliary_summary"), each = 2), rep(c(".csv", ".parquet"), 2)))
if (nrow(aa)) manifest_outputs <- c(manifest_outputs,
  paste0("LaTeX/figures/models/lotta_assignment_cutoff_intervals", c(".png", ".pdf")))
if (nrow(bb)) manifest_outputs <- c(manifest_outputs,
  paste0("LaTeX/figures/models/lotta_assignment_calibration", c(".png", ".pdf")))
manifest_paths <- c(manifest_inputs, "Codigo/05_figures_tables/68_lotta_pilot_figures_tables.R",
  manifest_outputs)
stopifnot(all(file.exists(file.path(root, manifest_paths))))
manifest <- data.table(path = manifest_paths,
  role = c(rep("input", length(manifest_inputs)), "source", rep("output", length(manifest_outputs))),
  bytes = file.info(file.path(root, manifest_paths))$size,
  md5 = unname(tools::md5sum(file.path(root, manifest_paths))))
fwrite(manifest, file.path(root, "Datos/metadata/lotta_pilot_figures_tables_manifest_2026_10_05.csv"))
message("Generated all-model and reference figures, assignment diagnostics, results memo and LaTeX table.")
