source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
load_required_packages(c(required_packages, "ggplot2", "forcats", "scales"))
setup_processed_dirs()

fig_dir <- file.path(root, "LaTeX", "figures", "rd")
dir.create(fig_dir, recursive = TRUE, showWarnings = FALSE)

read_model_csv <- function(name) {
  path <- file.path(processed_dir, "models", paste0(name, ".csv"))
  if (!file.exists(path)) stop("Missing model output: ", path, call. = FALSE)
  data.table::fread(path, encoding = "UTF-8", showProgress = FALSE)
}

save_rd_plot <- function(plot, name, width, height) {
  png <- file.path(fig_dir, paste0(name, ".png"))
  pdf <- file.path(fig_dir, paste0(name, ".pdf"))
  ggplot2::ggsave(png, plot = plot, width = width, height = height, dpi = 320, bg = "white")
  ggplot2::ggsave(pdf, plot = plot, width = width, height = height, device = cairo_pdf, bg = "white")
  data.table::data.table(
    figure = name,
    png_path = png,
    pdf_path = pdf,
    width = width,
    height = height
  )
}

theme_rd <- function(base_size = 10) {
  ggplot2::theme_minimal(base_size = base_size) +
    ggplot2::theme(
      plot.title = ggplot2::element_text(face = "bold", size = base_size + 2),
      plot.subtitle = ggplot2::element_text(color = "#475569", margin = ggplot2::margin(b = 10)),
      plot.caption = ggplot2::element_text(color = "#64748b", size = base_size - 1, hjust = 0),
      panel.grid.minor = ggplot2::element_blank(),
      panel.grid.major.y = ggplot2::element_blank(),
      strip.text = ggplot2::element_text(face = "bold", hjust = 0),
      legend.position = "bottom",
      legend.title = ggplot2::element_blank()
    )
}

figures <- list()

# First-stage discontinuity, using the outcome-blind bins produced by the gate.
bins <- read_model_csv("rd_population_binned_first_stage")
bins <- bins[abs(bin) <= 50000]
bins[, bin_midpoint_thousands := (bin + 2500) / 1000]
bins[, cohort := factor(
  rule_year,
  levels = c(2019, 2020),
  labels = c("Regla 2019 (principal)", "Regla 2020 (corroboración)")
)]

p_first_stage <- ggplot2::ggplot(
  bins,
  ggplot2::aes(x = bin_midpoint_thousands, y = receipt_rate)
) +
  ggplot2::geom_vline(xintercept = 0, color = "#b91c1c", linewidth = 0.55, linetype = 2) +
  ggplot2::geom_line(color = "#64748b", linewidth = 0.55) +
  ggplot2::geom_point(
    ggplot2::aes(size = municipalities),
    color = "#0f4c81",
    alpha = 0.9
  ) +
  ggplot2::facet_wrap(~cohort, ncol = 2) +
  ggplot2::scale_size_continuous(range = c(2.2, 6), breaks = c(5, 10, 20, 30)) +
  ggplot2::scale_y_continuous(
    limits = c(0, 1.02),
    breaks = seq(0, 1, 0.2),
    labels = scales::label_percent(accuracy = 1)
  ) +
  ggplot2::scale_x_continuous(breaks = seq(-50, 50, 10)) +
  ggplot2::labs(
    title = "Primera etapa en el umbral de 100 mil habitantes",
    subtitle = "Tasa de recepción FORTASEG por intervalos de 5 mil habitantes del vintage administrativo",
    x = "Población proyectada menos 100 mil (miles)",
    y = "Proporción que recibió FORTASEG",
    size = "Municipios",
    caption = stringr::str_wrap(paste(
      "La línea roja marca el umbral. Los puntos son medias por bin, no valores ajustados.",
      "La inferencia principal usa rdrobust local-lineal con corrección robusta de sesgo."
    ), width = 145)
  ) +
  theme_rd(10)
figures[[length(figures) + 1L]] <- save_rd_plot(
  p_first_stage, "rd_population_first_stage", 11, 5.8
)

# Dynamic first stages: the score predicts a treatment history, not just one
# isolated rule-year receipt. This motivates treating the Wald ratios as
# descriptive normalizations while treatment trajectories remain unresolved.
dynamic_first_stages <- read_model_csv("rd_threshold_dynamic_first_stages")
dynamic_plot <- dynamic_first_stages[
  estimand_id == "dynamic_first_stage" &
    treatment_variable == "received_fortaseg" &
    spec_id == "fixed_h30000" & status == "ok" &
    !is.na(treatment_year)
]
dynamic_plot[, cohort := factor(
  rule_year,
  levels = c(2019, 2020),
  labels = c("Score de la regla 2019", "Score de la regla 2020")
)]

p_dynamic_first_stage <- ggplot2::ggplot(
  dynamic_plot,
  ggplot2::aes(x = treatment_year, y = estimate_bias_corrected)
) +
  ggplot2::geom_hline(yintercept = 0, color = "#334155", linewidth = 0.5, linetype = 2) +
  ggplot2::geom_errorbar(
    ggplot2::aes(ymin = conf_low_robust, ymax = conf_high_robust),
    width = 0.14,
    linewidth = 0.6,
    color = "#64748b"
  ) +
  ggplot2::geom_line(color = "#7c3aed", linewidth = 0.7) +
  ggplot2::geom_point(color = "#7c3aed", size = 2.3) +
  ggplot2::facet_wrap(~cohort, ncol = 2) +
  ggplot2::scale_x_continuous(breaks = 2016:2020) +
  ggplot2::labs(
    title = "La primera etapa describe una trayectoria multianual",
    subtitle = "Salto en la probabilidad de recibir FORTASEG por año; RF local con h = ±30 mil",
    x = "Año de recepción",
    y = "Discontinuidad en la probabilidad de recepción",
    caption = stringr::str_wrap(paste(
      "Los dos scores están asociados con historias de recepción que abarcan varios años.",
      "Por ello, los cocientes Wald por recepción o dosis del año-regla se reportan sólo como",
      "normalizaciones descriptivas, no como LATE anual ni efecto marginal de la dosis."
    ), width = 140)
  ) +
  theme_rd(10)
figures[[length(figures) + 1L]] <- save_rd_plot(
  p_dynamic_first_stage, "rd_dynamic_first_stages", 11, 5.8
)

# Coverage of the paired 2020-2022 CNGMD mechanism outcomes.
pair <- data.table::fread(
  file.path(processed_dir, "cngmd", "cngmd_security_mechanisms_pair_coverage.csv"),
  encoding = "UTF-8",
  showProgress = FALSE
)
coverage_labels <- c(
  cngmd_security_budget_exercised_nominal = "Presupuesto total",
  cngmd_security_capital_spending_nominal = "Gasto de capital",
  cngmd_security_personnel_total = "Personal",
  cngmd_control_confidence_approved = "Control aprobado",
  cngmd_cup_current = "CUP vigente",
  cngmd_training_personnel_trained = "Personal capacitado",
  cngmd_vehicles_total = "Vehículos",
  cngmd_computers_total = "Computadoras",
  cngmd_puts_persons_total = "Puestas a disposición",
  cngmd_patrols_total = "Patrullajes"
)
pair_plot <- pair[
  bandwidth == 20000L & side == "all" & variable %in% names(coverage_labels)
]
coverage_denominator <- unique(pair_plot$rows)
if (length(coverage_denominator) != 1L || coverage_denominator != 105L) {
  stop(
    "Unexpected 2019 CNGMD local-cohort denominator: ",
    paste(coverage_denominator, collapse = ", "),
    call. = FALSE
  )
}
pair_plot[, label := coverage_labels[variable]]
pair_plot[, label := forcats::fct_reorder(label, paired_share)]

p_coverage <- ggplot2::ggplot(
  pair_plot,
  ggplot2::aes(x = paired_share, y = label)
) +
  ggplot2::geom_col(fill = "#0f766e", width = 0.68) +
  ggplot2::geom_text(
    ggplot2::aes(label = paste0(paired_nonmissing, "/", rows)),
    hjust = -0.15,
    size = 3.1,
    color = "#134e4a"
  ) +
  ggplot2::scale_x_continuous(
    limits = c(0, 1.08),
    breaks = seq(0, 1, 0.2),
    labels = scales::label_percent(accuracy = 1),
    expand = ggplot2::expansion(mult = c(0, 0.01))
  ) +
  ggplot2::labs(
    title = "Cobertura pareada de mecanismos CNGMD, 2020–2022",
    subtitle = "Municipios dentro de ±20 mil habitantes del corte 2019",
    x = "Proporción con ambas mediciones",
    y = NULL,
    caption = stringr::str_wrap(paste0(
      "Las etiquetas indican municipios con par observado sobre los ",
      coverage_denominator,
      " municipios de la cohorte local definida con el vintage administrativo 2019."
    ), width = 112)
  ) +
  theme_rd(10)
figures[[length(figures) + 1L]] <- save_rd_plot(
  p_coverage, "rd_cngmd_pair_coverage", 9.2, 6.4
)

# Mechanism forest: predeclared 2019 reduced-form family, 2020 levels and one
# common h=30k. This is the confirmatory family used for Holm adjustment.
mechanism_plot <- read_model_csv("rd_cngmd_mechanism_confirmatory")
mechanism_plot <- mechanism_plot[
  rule_year == 2019L & estimand_id == "reduced_form_threshold" &
    spec_id == "fixed_h30000" & status == "ok" & contrast_id == "level_2020"
]
mechanism_order <- rev(c(
  "security_budget", "security_personnel", "vehicles",
  "computers", "control_confidence_approved", "cup_current",
  "training_personnel"
))
mechanism_plot[, outcome_label_short := data.table::fcase(
  outcome_id == "security_budget", "Presupuesto total",
  outcome_id == "security_personnel", "Personal de seguridad",
  outcome_id == "vehicles", "Vehículos operativos",
  outcome_id == "computers", "Computadoras operativas",
  outcome_id == "control_confidence_approved", "Control aprobado",
  outcome_id == "cup_current", "CUP vigente",
  outcome_id == "training_personnel", "Personal capacitado"
)]
mechanism_plot[, outcome_label_short := factor(
  outcome_label_short,
  levels = mechanism_plot[match(mechanism_order, outcome_id), outcome_label_short]
)]
mechanism_plot[, holm_significant := p_value_holm_confirmatory < 0.05]
mechanism_significant_n <- mechanism_plot[holm_significant == TRUE, .N]

p_mechanisms <- ggplot2::ggplot(
  mechanism_plot,
  ggplot2::aes(
    x = estimate_bias_corrected,
    y = outcome_label_short,
    color = outcome_family
  )
) +
  ggplot2::geom_vline(xintercept = 0, linewidth = 0.5, color = "#334155", linetype = 2) +
  ggplot2::geom_segment(
    ggplot2::aes(
      x = conf_low_robust,
      xend = conf_high_robust,
      yend = outcome_label_short
    ),
    linewidth = 0.7
  ) +
  ggplot2::geom_point(size = 2.4) +
  ggplot2::scale_color_manual(values = c(
    fiscal_input = "#7c3aed",
    installed_capacity = "#0369a1",
    professionalization = "#15803d",
    police_activity = "#b45309"
  ), labels = c(
    fiscal_input = "Insumo fiscal",
    installed_capacity = "Capacidad instalada",
    professionalization = "Profesionalización",
    police_activity = "Actividad policial"
  )) +
  ggplot2::labs(
    title = "Familia confirmatoria de mecanismos institucionales",
    subtitle = "Nivel en 2020, cohorte 2019; forma reducida RBC con h = ±30 mil común",
    x = "Salto en log(1 + resultado)",
    y = NULL,
    caption = stringr::str_wrap(paste0(
      mechanism_significant_n, " de ", nrow(mechanism_plot),
      " resultados supera Holm al 5% dentro de la familia confirmatoria. ",
      "Los intervalos son robustos de 95%; el agrupamiento estatal y donuts se auditan como ",
      "sensibilidades. Son efectos del umbral de política, no mediación causal formal."
    ), width = 135)
  ) +
  theme_rd(9.5)
figures[[length(figures) + 1L]] <- save_rd_plot(
  p_mechanisms, "rd_cngmd_mechanism_forest", 9.5, 6.2
)

# Compact sensitivity view for the confirmatory mechanism family. The gold
# segment is the range of point estimates across four donut exclusions; the
# blue segment is the state-clustered 95% interval at the same h=30k.
mechanism_cluster <- read_model_csv("rd_cngmd_mechanism_cluster_state")
mechanism_donuts <- read_model_csv("rd_cngmd_mechanism_donut_sensitivity")
donut_range <- mechanism_donuts[
  status == "ok",
  .(
    donut_estimate_min = min(estimate_bias_corrected),
    donut_estimate_max = max(estimate_bias_corrected)
  ),
  by = outcome_id
]
sensitivity_plot <- merge(
  mechanism_plot[, .(
    outcome_id,
    outcome_label_short,
    baseline_estimate = estimate_bias_corrected
  )],
  mechanism_cluster[status == "ok", .(
    outcome_id,
    cluster_low = conf_low_robust,
    cluster_high = conf_high_robust
  )],
  by = "outcome_id",
  all = FALSE
)
sensitivity_plot <- merge(sensitivity_plot, donut_range, by = "outcome_id", all = FALSE)
sensitivity_plot[, outcome_label_short := factor(
  outcome_label_short,
  levels = mechanism_plot[match(mechanism_order, outcome_id), outcome_label_short]
)]

p_sensitivity <- ggplot2::ggplot(
  sensitivity_plot,
  ggplot2::aes(y = outcome_label_short)
) +
  ggplot2::geom_vline(xintercept = 0, linewidth = 0.5, color = "#334155", linetype = 2) +
  ggplot2::geom_segment(
    ggplot2::aes(x = cluster_low, xend = cluster_high, yend = outcome_label_short),
    color = "#2563eb",
    linewidth = 1.2,
    alpha = 0.75
  ) +
  ggplot2::geom_segment(
    ggplot2::aes(
      x = donut_estimate_min,
      xend = donut_estimate_max,
      yend = outcome_label_short
    ),
    color = "#d97706",
    linewidth = 2.3,
    alpha = 0.9
  ) +
  ggplot2::geom_point(
    ggplot2::aes(x = baseline_estimate),
    shape = 21,
    size = 2.5,
    fill = "white",
    color = "#111827",
    stroke = 0.8
  ) +
  ggplot2::labs(
    title = "Sensibilidad de la familia confirmatoria",
    subtitle = "Mismo h = ±30 mil: agrupamiento estatal y donuts de 0.5, 1, 2.5 y 5 mil habitantes",
    x = "Salto en log(1 + resultado)",
    y = NULL,
    caption = stringr::str_wrap(paste(
      "Azul: intervalo robusto de 95% agrupado por entidad federativa.",
      "Oro: rango de estimaciones puntuales al excluir observaciones próximas al corte.",
      "Círculo: estimación base confirmatoria."
    ), width = 130)
  ) +
  theme_rd(9.5)
figures[[length(figures) + 1L]] <- save_rd_plot(
  p_sensitivity, "rd_cngmd_confirmatory_sensitivity", 10, 6.2
)

# Security event study, normalized to the 2018 discontinuity.
security <- read_model_csv("rd_security_event_estimates")
security_plot <- security[
  rule_year == 2019L & estimand_id == "reduced_form_threshold" &
    ((spec_id == "fixed_h30000" & status == "ok") |
       (outcome_year == 2018L & status == "reference"))
]
security_confirmatory <- read_model_csv("rd_security_confirmatory")
security_confirmatory_significant_n <- security_confirmatory[
  priority == "primary" & status == "ok" & p_value_holm_confirmatory < 0.05,
  .N
]
security_short <- c(
  inegi_homicide_occurrence = "Homicidio INEGI",
  sesnsp_intentional_homicide = "Homicidio doloso SESNSP",
  sesnsp_total_recorded_crime = "Total de delitos SESNSP",
  sesnsp_narcomenudeo = "Narcomenudeo SESNSP"
)
security_plot[, facet := factor(
  security_short[outcome_id],
  levels = unname(security_short)
)]

p_security <- ggplot2::ggplot(
  security_plot,
  ggplot2::aes(x = outcome_year, y = estimate_bias_corrected)
) +
  ggplot2::annotate(
    "rect", xmin = 2018.5, xmax = 2020.5, ymin = -Inf, ymax = Inf,
    fill = "#dbeafe", alpha = 0.42
  ) +
  ggplot2::annotate(
    "rect", xmin = 2020.5, xmax = Inf, ymin = -Inf, ymax = Inf,
    fill = "#f1f5f9", alpha = 0.55
  ) +
  ggplot2::geom_hline(yintercept = 0, color = "#334155", linewidth = 0.5, linetype = 2) +
  ggplot2::geom_errorbar(
    ggplot2::aes(ymin = conf_low_robust, ymax = conf_high_robust),
    width = 0.18,
    linewidth = 0.55,
    color = "#475569"
  ) +
  ggplot2::geom_line(color = "#0f4c81", linewidth = 0.7) +
  ggplot2::geom_point(color = "#0f4c81", size = 2) +
  ggplot2::facet_wrap(~facet, scales = "free_y", ncol = 2) +
  ggplot2::scale_x_continuous(breaks = 2015:2025) +
  ggplot2::labs(
    title = "Event study local de resultados de seguridad",
    subtitle = "Cambio de cada tasa respecto de 2018; cohorte 2019 y h = ±30 mil común",
    x = "Año del resultado",
    y = "Salto en el cambio de la tasa por 100 mil",
    caption = stringr::str_wrap(paste(
      "Azul: FORTASEG activo (2019–2020); gris: periodo posterior a la abolición.",
      "El trazo anual es descriptivo. La inferencia confirmatoria promedia 2019–2020 y 2021–2024",
      paste0("y aplica Holm conjuntamente a tres resultados por dos horizontes: ",
             security_confirmatory_significant_n,
             " resultados primarios al 5%."),
      "No se muestran Wald porque la exclusión por co-tratamientos no está aclarada."
    ), width = 145)
  ) +
  theme_rd(9.5) +
  ggplot2::theme(axis.text.x = ggplot2::element_text(angle = 45, hjust = 1))
figures[[length(figures) + 1L]] <- save_rd_plot(
  p_security, "rd_security_event_study", 12, 7.8
)

figure_manifest <- data.table::rbindlist(figures, fill = TRUE)
write_tabular(figure_manifest, "models/rd_figure_manifest")
message("RD figures complete: ", nrow(figure_manifest), " figures written to ", fig_dir)
