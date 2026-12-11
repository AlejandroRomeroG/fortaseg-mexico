source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
load_required_packages(c(required_packages, "ggplot2", "forcats", "scales"))
setup_processed_dirs()

fig_dir <- file.path(root, "LaTeX", "figures", "rd_temporal")
dir.create(fig_dir, recursive = TRUE, showWarnings = FALSE)

read_model_csv <- function(name) {
  path <- file.path(processed_dir, "models", paste0(name, ".csv"))
  if (!file.exists(path)) stop("Missing model output: ", path, call. = FALSE)
  data.table::fread(path, encoding = "UTF-8", showProgress = FALSE)
}

save_plot <- function(plot, name, width, height) {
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

theme_temporal <- function(base_size = 10) {
  ggplot2::theme_minimal(base_size = base_size) +
    ggplot2::theme(
      plot.title = ggplot2::element_text(face = "bold", size = base_size + 2),
      plot.subtitle = ggplot2::element_text(color = "#475569", margin = ggplot2::margin(b = 9)),
      plot.caption = ggplot2::element_text(color = "#64748b", size = base_size - 1, hjust = 0),
      panel.grid.minor = ggplot2::element_blank(),
      panel.grid.major.x = ggplot2::element_blank(),
      strip.text = ggplot2::element_text(face = "bold", hjust = 0),
      legend.position = "bottom",
      legend.title = ggplot2::element_blank()
    )
}

source_labels <- c(
  inegi_homicide_occurrence = "INEGI: muertes por homicidio",
  sesnsp_intentional_homicide = "SESNSP: homicidio doloso"
)
source_colors <- c(
  "INEGI: muertes por homicidio" = "#0f4c81",
  "SESNSP: homicidio doloso" = "#b45309"
)

figures <- list()

# 1. Quarterly year-over-year local discontinuities.
quarter <- read_model_csv("rd_temporal_2019_quarter_yoy")
quarter <- quarter[priority == "primary" & status == "ok"]
quarter[, source := factor(source_labels[outcome_id], levels = unname(source_labels))]
quarter[, quarter_label := factor(
  period_value,
  levels = 1:4,
  labels = c(
    "T1\npre-ministración",
    "T2\nprimera ministración",
    "T3\nsegunda + MNPJC",
    "T4\nexposición acumulada"
  )
)]

p_quarter <- ggplot2::ggplot(
  quarter,
  ggplot2::aes(x = quarter_label, y = estimate_bias_corrected)
) +
  ggplot2::geom_hline(yintercept = 0, color = "#334155", linewidth = 0.5, linetype = 2) +
  ggplot2::geom_errorbar(
    ggplot2::aes(ymin = conf_low_robust, ymax = conf_high_robust),
    width = 0.12,
    linewidth = 0.6,
    color = "#64748b"
  ) +
  ggplot2::geom_line(ggplot2::aes(group = 1), color = "#94a3b8", linewidth = 0.65) +
  ggplot2::geom_point(ggplot2::aes(color = source), size = 2.6) +
  ggplot2::facet_wrap(~source, ncol = 1) +
  ggplot2::scale_color_manual(values = source_colors, guide = "none") +
  ggplot2::labs(
    title = "Discontinuidad trimestral en el cambio interanual de homicidios",
    subtitle = "Regla 2019, población fija de 2018 y h = ±30 mil; puntos con IC robustos de 95%",
    x = NULL,
    y = "Cambio en el trimestre por 100 mil habitantes",
    caption = stringr::str_wrap(paste(
      "T1 funciona como control pretransferencia. T2 es la ventana confirmatoria fijada antes de estimar.",
      "La caída de T4 apareció en el escaneo descriptivo: p crudos .045 (INEGI) y .005 (SESNSP),",
      "pero Holm sobre los 16 coeficientes trimestrales da .677 y .076, respectivamente."
    ), width = 145)
  ) +
  theme_temporal(10)
figures[[length(figures) + 1L]] <- save_plot(
  p_quarter, "rd_temporal_quarter_yoy", 10.5, 7.4
)

# 2. Predeclared and post-hoc contrasts shown together, with their status clear.
pretransfer <- read_model_csv("rd_temporal_2019_pretransfer_negative_control")
confirmatory <- read_model_csv("rd_temporal_2019_confirmatory")
halfyear <- read_model_csv("rd_temporal_2019_halfyear_timing")
q4_main <- read_model_csv("rd_temporal_q4_main_exploratory")
premean <- read_model_csv("rd_temporal_q4_premean_contrasts")

comparison <- data.table::rbindlist(list(
  pretransfer[, .(
    outcome_id, estimate = estimate_bias_corrected,
    low = conf_low_robust, high = conf_high_robust,
    contrast = "T1 2019−2018\n(control negativo)"
  )],
  confirmatory[, .(
    outcome_id, estimate = estimate_bias_corrected,
    low = conf_low_robust, high = conf_high_robust,
    contrast = "(T2−T1) 2019 neto 2018\n(confirmatorio)"
  )],
  halfyear[priority == "primary", .(
    outcome_id, estimate = estimate_bias_corrected,
    low = conf_low_robust, high = conf_high_robust,
    contrast = "(S2−S1) 2019 neto 2018\n(secundario)"
  )],
  q4_main[, .(
    outcome_id, estimate = estimate_bias_corrected,
    low = conf_low_robust, high = conf_high_robust,
    contrast = "T4 2019−2018\n(post hoc)"
  )],
  premean[
    spec_id == "fixed_h30000" &
      contrast_id == "q4_2019_minus_mean_q4_2016_2018",
    .(
      outcome_id, estimate = estimate_bias_corrected,
      low = conf_low_robust, high = conf_high_robust,
      contrast = "T4 2019−promedio 2016–2018\n(post hoc)"
    )
  ]
), fill = TRUE)
comparison[, source := factor(source_labels[outcome_id], levels = unname(source_labels))]
comparison[, contrast := factor(
  contrast,
  levels = rev(c(
    "T1 2019−2018\n(control negativo)",
    "(T2−T1) 2019 neto 2018\n(confirmatorio)",
    "(S2−S1) 2019 neto 2018\n(secundario)",
    "T4 2019−2018\n(post hoc)",
    "T4 2019−promedio 2016–2018\n(post hoc)"
  ))
)]

p_comparison <- ggplot2::ggplot(
  comparison,
  ggplot2::aes(x = estimate, y = contrast, color = source)
) +
  ggplot2::geom_vline(xintercept = 0, color = "#334155", linewidth = 0.5, linetype = 2) +
  ggplot2::geom_errorbarh(
    ggplot2::aes(xmin = low, xmax = high),
    position = ggplot2::position_dodge(width = 0.55),
    height = 0.18,
    linewidth = 0.65
  ) +
  ggplot2::geom_point(position = ggplot2::position_dodge(width = 0.55), size = 2.5) +
  ggplot2::scale_color_manual(values = source_colors) +
  ggplot2::labs(
    title = "La ventana confirmatoria es nula; la señal aparece sólo al final de 2019",
    subtitle = "Estimaciones reducidas del paquete de políticas en el umbral; IC robustos de 95%",
    x = "Cambio por 100 mil habitantes",
    y = NULL,
    caption = stringr::str_wrap(paste(
      "El contraste T2 fue fijado antes de observar resultados y no replica entre fuentes.",
      "Los contrastes de T4 fueron seleccionados después de ver la trayectoria y no sustituyen el test confirmatorio."
    ), width = 145)
  ) +
  theme_temporal(10)
figures[[length(figures) + 1L]] <- save_plot(
  p_comparison, "rd_temporal_contrast_hierarchy", 11, 6.6
)

# 3. Q4 robustness audit. The wild-bootstrap row uses a conventional weighted
# local-linear estimate and its Webb state-bootstrap interval; all other rows
# use rdrobust RBC intervals.
q4_sensitivity <- read_model_csv("rd_temporal_2019_q4_exploratory_sensitivity")
wild <- read_model_csv("rd_temporal_q4_wild_cluster")
spec_labels <- c(
  fixed_h20000 = "h = ±20 mil",
  fixed_h30000 = "h = ±30 mil",
  fixed_h50000 = "h = ±50 mil",
  fixed_h30000_cluster_state = "h = ±30 mil, clúster estatal",
  fixed_h30000_donut500 = "donut 500",
  fixed_h30000_donut1000 = "donut 1,000",
  fixed_h30000_donut2500 = "donut 2,500",
  fixed_h30000_donut5000 = "donut 5,000",
  fixed_h30000_exclude_sesnsp_blackout_municipalities = "excluir municipios con apagón",
  local_linear_h30000_state_wild_bootstrap = "lineal local + bootstrap estatal"
)
robust_plot <- q4_sensitivity[, .(
  outcome_id,
  spec_id,
  estimate = estimate_bias_corrected,
  low = conf_low_robust,
  high = conf_high_robust
)]
robust_plot <- data.table::rbindlist(list(
  robust_plot,
  wild[, .(
    outcome_id,
    spec_id,
    estimate = estimate_local_linear,
    low = wild_bootstrap_ci_low,
    high = wild_bootstrap_ci_high
  )]
), fill = TRUE)
robust_plot[, source := factor(source_labels[outcome_id], levels = unname(source_labels))]
robust_plot[, spec := factor(
  spec_labels[spec_id],
  levels = rev(unname(spec_labels))
)]

p_robust <- ggplot2::ggplot(
  robust_plot,
  ggplot2::aes(x = estimate, y = spec)
) +
  ggplot2::geom_vline(xintercept = 0, color = "#334155", linewidth = 0.5, linetype = 2) +
  ggplot2::geom_errorbarh(
    ggplot2::aes(xmin = low, xmax = high),
    height = 0.15,
    linewidth = 0.58,
    color = "#64748b"
  ) +
  ggplot2::geom_point(ggplot2::aes(color = source), size = 2.2) +
  ggplot2::facet_wrap(~source, ncol = 2) +
  ggplot2::scale_color_manual(values = source_colors, guide = "none") +
  ggplot2::labs(
    title = "Sensibilidad de la señal exploratoria del cuarto trimestre",
    subtitle = "T4 2019 menos T4 2018; la estabilidad de signo no corrige la selección post hoc",
    x = "Cambio por 100 mil habitantes",
    y = NULL,
    caption = stringr::str_wrap(paste(
      "Las 29 exclusiones leave-one-state-out preservan signo negativo en ambas fuentes.",
      "Los intervalos de la última fila provienen de 9,999 réplicas wild-cluster con pesos Webb;",
      "los demás son IC RBC de rdrobust."
    ), width = 145)
  ) +
  theme_temporal(9.5)
figures[[length(figures) + 1L]] <- save_plot(
  p_robust, "rd_temporal_q4_robustness", 12, 7.3
)

# 4. Monthly path retained as a diagnostic, not a family of primary tests.
monthly <- read_model_csv("rd_temporal_2019_monthly_yoy")
monthly[, source := factor(source_labels[outcome_id], levels = unname(source_labels))]

p_monthly <- ggplot2::ggplot(
  monthly,
  ggplot2::aes(x = period_value, y = estimate_bias_corrected)
) +
  ggplot2::geom_vline(xintercept = c(3.5, 6.5, 10.5), color = "#cbd5e1", linewidth = 0.55) +
  ggplot2::geom_hline(yintercept = 0, color = "#334155", linewidth = 0.5, linetype = 2) +
  ggplot2::geom_ribbon(
    ggplot2::aes(ymin = conf_low_robust, ymax = conf_high_robust),
    fill = "#dbeafe",
    alpha = 0.55
  ) +
  ggplot2::geom_line(color = "#0f4c81", linewidth = 0.7) +
  ggplot2::geom_point(ggplot2::aes(color = source), size = 2) +
  ggplot2::facet_wrap(~source, ncol = 1) +
  ggplot2::scale_color_manual(values = source_colors, guide = "none") +
  ggplot2::scale_x_continuous(
    breaks = 1:12,
    labels = c("E", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D")
  ) +
  ggplot2::labs(
    title = "Trayectoria mensual de la discontinuidad interanual",
    subtitle = "Líneas verticales: abril, julio y noviembre; h = ±30 mil",
    x = "Mes de 2019",
    y = "Cambio mensual por 100 mil habitantes",
    caption = stringr::str_wrap(paste(
      "Los meses son diagnósticos y no pruebas independientes. Ningún coeficiente mensual sobrevive",
      "Holm dentro del escaneo de 24 estimaciones. La dirección negativa se concentra en octubre–diciembre."
    ), width = 145)
  ) +
  theme_temporal(10)
figures[[length(figures) + 1L]] <- save_plot(
  p_monthly, "rd_temporal_monthly_yoy", 10.5, 7.2
)

manifest <- data.table::rbindlist(figures, fill = TRUE)
write_tabular(manifest, "models/rd_temporal_figure_manifest")
message("Temporal RD figures complete: ", nrow(manifest), " figures written to ", fig_dir)
