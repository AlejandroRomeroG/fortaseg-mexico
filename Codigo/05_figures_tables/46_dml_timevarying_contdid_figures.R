source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
load_required_packages(c(required_packages, "ggplot2", "scales", "stringr"))
setup_processed_dirs()

fig_dir <- file.path(root, "LaTeX", "figures", "models")
table_dir <- file.path(root, "LaTeX", "tables")
dir.create(fig_dir, recursive = TRUE, showWarnings = FALSE)
dir.create(table_dir, recursive = TRUE, showWarnings = FALSE)

read_model_csv <- function(relative_path) {
  path <- file.path(processed_dir, relative_path)
  if (!file.exists(path)) stop("Missing model output: ", relative_path, call. = FALSE)
  data.table::fread(path, encoding = "UTF-8", showProgress = FALSE)
}

assert_columns <- function(dt, required, object_name) {
  missing <- setdiff(required, names(dt))
  if (length(missing)) {
    stop(
      object_name, " is missing required columns: ", paste(missing, collapse = ", "),
      call. = FALSE
    )
  }
}

assert_true <- function(condition, message) {
  if (!isTRUE(condition)) stop(message, call. = FALSE)
}

palette <- list(
  ink = "#172033",
  muted = "#667085",
  grid = "#E4E7EC",
  neutral = "#8A94A6",
  neutral_light = "#E8EBF0",
  neutral_xlight = "#F5F6F8",
  blue = "#2F5D8A",
  blue_dark = "#244865",
  blue_light = "#DCE8F3",
  blue_xlight = "#F2F7FB",
  amber = "#B66A1E"
)

theme_dml <- function(base_size = 10.5) {
  ggplot2::theme_minimal(base_size = base_size, base_family = "sans") +
    ggplot2::theme(
      plot.title.position = "plot",
      plot.caption.position = "plot",
      plot.title = ggplot2::element_text(
        face = "bold", color = palette$ink, size = base_size + 2.2,
        margin = ggplot2::margin(b = 4)
      ),
      plot.subtitle = ggplot2::element_text(
        color = palette$muted, size = base_size,
        lineheight = 1.08, margin = ggplot2::margin(b = 10)
      ),
      plot.caption = ggplot2::element_text(
        color = palette$muted, size = base_size - 1.7,
        lineheight = 1.08, hjust = 0, margin = ggplot2::margin(t = 8)
      ),
      axis.title = ggplot2::element_text(color = palette$ink),
      axis.text = ggplot2::element_text(color = "#344054"),
      axis.ticks = ggplot2::element_line(color = "#98A2B3", linewidth = 0.25),
      panel.grid.major = ggplot2::element_line(color = palette$grid, linewidth = 0.35),
      panel.grid.minor = ggplot2::element_blank(),
      strip.text = ggplot2::element_text(
        face = "bold", color = palette$ink, size = base_size,
        hjust = 0, margin = ggplot2::margin(b = 4)
      ),
      strip.background = ggplot2::element_blank(),
      legend.position = "bottom",
      legend.justification = "left",
      legend.box.just = "left",
      legend.title = ggplot2::element_blank(),
      legend.text = ggplot2::element_text(color = "#344054"),
      plot.margin = ggplot2::margin(12, 14, 10, 12)
    )
}

wrap_text <- function(x, width = 118) stringr::str_wrap(x, width = width)

save_plot <- function(plot, name, description, width = 10.5, height = 6.5) {
  png_path <- file.path(fig_dir, paste0(name, ".png"))
  pdf_path <- file.path(fig_dir, paste0(name, ".pdf"))
  ggplot2::ggsave(
    png_path, plot = plot, width = width, height = height,
    dpi = 320, bg = "white"
  )
  pdf_device <- if (capabilities("cairo")) grDevices::cairo_pdf else grDevices::pdf
  ggplot2::ggsave(
    pdf_path, plot = plot, width = width, height = height,
    device = pdf_device, bg = "white"
  )
  data.table::data.table(
    figure = name,
    description = description,
    png_path = normalizePath(png_path, winslash = "/", mustWork = FALSE),
    pdf_path = normalizePath(pdf_path, winslash = "/", mustWork = FALSE),
    width_in = width,
    height_in = height
  )
}

fmt_num <- function(x, digits = 3) {
  ifelse(
    is.na(x), "--",
    formatC(as.numeric(x), format = "f", digits = digits, big.mark = ",")
  )
}

fmt_p <- function(x) {
  ifelse(is.na(x), "--", ifelse(x < 0.001, "$<0.001$", sprintf("%.3f", x)))
}

escape_latex <- function(x) {
  x <- as.character(x)
  x <- gsub("&", "\\\\&", x, fixed = TRUE)
  x <- gsub("%", "\\\\%", x, fixed = TRUE)
  x <- gsub("#", "\\\\#", x, fixed = TRUE)
  x <- gsub("_", "\\\\_", x, fixed = TRUE)
  x
}

write_latex <- function(lines, name) {
  path <- file.path(table_dir, name)
  writeLines(lines, con = path, useBytes = TRUE)
  normalizePath(path, winslash = "/", mustWork = FALSE)
}

results <- read_model_csv("models/experimental_dml_timevarying_contdid_results.csv")
event_series <- read_model_csv("models/experimental_dml_timevarying_contdid_event_series.csv")
dose_rows <- read_model_csv("models/experimental_dml_timevarying_contdid_dose_rows.csv")
stability <- read_model_csv("models/experimental_dml_timevarying_contdid_stability.csv")
target_config <- read_model_csv("models/experimental_dml_timevarying_target_config.csv")
errors <- read_model_csv("models/experimental_dml_timevarying_contdid_errors.csv")

assert_columns(
  results,
  c(
    "design_id", "effect_role", "outcome_year", "reference_year", "outcome_id",
    "outcome_label", "spec_id", "spec_label", "spec_role", "dcontrol", "dtreat",
    "estimate", "std_error", "p_value_holm", "conf_low", "conf_high", "nobs",
    "municipalities", "nuisance_degenerate", "status"
  ),
  "results"
)
assert_columns(
  event_series,
  c(
    "design_id", "effect_role", "outcome_year", "reference_year", "outcome_id",
    "outcome_label", "estimate", "conf_low", "conf_high", "status",
    "nuisance_degenerate"
  ),
  "event_series"
)
assert_columns(dose_rows, c("cvegeo", "year", "dose"), "dose_rows")
assert_columns(
  stability,
  c(
    "design_id", "outcome_year", "outcome_id", "outcome_label", "specs_estimated",
    "primary_estimate", "primary_se", "estimate_min", "estimate_max",
    "any_nuisance_degenerate"
  ),
  "stability"
)
assert_columns(
  target_config,
  c(
    "treatment_id", "dcontrol", "dtreat", "window_start", "window_end",
    "positive_rows", "municipalities", "target_inside_common_support"
  ),
  "target_config"
)

primary_target <- target_config[treatment_id == "active_fortaseg_pc2015"]
assert_true(nrow(primary_target) == 1L, "Primary treatment target configuration is not unique.")
dcontrol <- as.numeric(primary_target$dcontrol)
dtreat <- as.numeric(primary_target$dtreat)
assert_true(
  is.finite(dcontrol) && is.finite(dtreat) && dcontrol > 0 && dtreat > dcontrol,
  "Primary dose targets are invalid."
)
assert_true(
  identical(sort(unique(as.integer(dose_rows$year))), 2018:2020),
  "Dose rows must contain exactly 2018-2020."
)
assert_true(all(is.finite(dose_rows$dose) & dose_rows$dose > 0), "Dose rows must be finite and positive.")

primary <- results[spec_role == "primary"]
primary_cells <- primary[, .N, by = .(design_id, outcome_id, outcome_year)]
assert_true(all(primary_cells$N == 1L), "Primary results contain duplicate design-outcome-year cells.")
assert_true(
  all(abs(primary$dcontrol - dcontrol) < 1e-8 & abs(primary$dtreat - dtreat) < 1e-8),
  "Primary result targets do not match the pre-specified target configuration."
)
if (nrow(errors)) {
  message(nrow(errors), " sensitivity estimation errors are retained; primary cells passed figure checks.")
}

outcome_levels <- c("security_spending", "narcomenudeo", "homicide_occurrence")
outcome_labels <- c(
  security_spending = "Security spending\n(log-point change)",
  narcomenudeo = "Recorded retail-drug offenses\n(change per 100,000)",
  homicide_occurrence = "Homicides\n(change per 100,000)"
)

add_outcome_facet <- function(dt) {
  out <- data.table::copy(dt)
  out[, outcome_facet := factor(
    outcome_labels[outcome_id],
    levels = unname(outcome_labels[outcome_levels])
  )]
  out[]
}

figures <- list()

# Figure 1: positive-dose support and fixed targets.
plot_limit <- 250
dose_stats <- dose_rows[, .(
  n = .N,
  above_plot_limit = sum(dose > plot_limit)
), by = year]
dose_stats[, annotation := data.table::fifelse(
  above_plot_limit > 0,
  paste0("N = ", n, "\n", above_plot_limit, " above ", plot_limit),
  paste0("N = ", n)
)]
target_lines <- data.table::data.table(
  target = c(dcontrol, dtreat),
  target_label = factor(
    c(
      sprintf("Lower target (q33): %.1f", dcontrol),
      sprintf("Higher target (q67): %.1f", dtreat)
    ),
    levels = c(
      sprintf("Lower target (q33): %.1f", dcontrol),
      sprintf("Higher target (q67): %.1f", dtreat)
    )
  )
)

p_support <- ggplot2::ggplot(dose_rows, ggplot2::aes(x = dose)) +
  ggplot2::geom_histogram(
    binwidth = 10, boundary = 0,
    fill = palette$blue_light, color = "white", linewidth = 0.3
  ) +
  ggplot2::geom_vline(
    data = target_lines,
    ggplot2::aes(xintercept = target, color = target_label, linetype = target_label),
    linewidth = 0.85
  ) +
  ggplot2::geom_text(
    data = dose_stats,
    ggplot2::aes(x = plot_limit - 4, y = Inf, label = annotation),
    inherit.aes = FALSE, hjust = 1, vjust = 1.25,
    color = palette$muted, size = 3.0, lineheight = 1.02
  ) +
  ggplot2::facet_wrap(~year, nrow = 1) +
  ggplot2::coord_cartesian(xlim = c(0, plot_limit), clip = "on") +
  ggplot2::scale_x_continuous(
    breaks = seq(0, plot_limit - 50, by = 50),
    labels = scales::label_number(accuracy = 1),
    expand = ggplot2::expansion(mult = c(0, 0.01))
  ) +
  ggplot2::scale_y_continuous(
    expand = ggplot2::expansion(mult = c(0, 0.12)),
    labels = scales::label_number(accuracy = 1)
  ) +
  ggplot2::scale_color_manual(
    values = stats::setNames(
      c(palette$blue_dark, palette$amber),
      c(
        sprintf("Lower target (q33): %.1f", dcontrol),
        sprintf("Higher target (q67): %.1f", dtreat)
      )
    )
  ) +
  ggplot2::scale_linetype_manual(
    values = stats::setNames(
      c("dashed", "solid"),
      c(
        sprintf("Lower target (q33): %.1f", dcontrol),
        sprintf("Higher target (q67): %.1f", dtreat)
      )
    )
  ) +
  ggplot2::labs(
    title = "Positive annual FORTASEG dose distributions, 2018-2020",
    subtitle = wrap_text(sprintf(
      paste0(
        "The fixed comparison targets were chosen from the pooled positive-dose support before outcome estimation: ",
        "q33 = %.1f and q67 = %.1f pesos per resident."
      ),
      dcontrol, dtreat
    )),
    x = "Annual real allocation (2020 pesos per 2015 resident)",
    y = "Municipality-years",
    caption = wrap_text(
      "The plotting window ends at 250 pesos per resident so the interior support and targets remain legible. Eleven of 838 positive doses lie above this limit, all in 2018; they remain in target selection and estimation."
    )
  ) +
  theme_dml() +
  ggplot2::theme(panel.grid.major.x = ggplot2::element_blank()) +
  ggplot2::guides(
    color = ggplot2::guide_legend(order = 1),
    linetype = ggplot2::guide_legend(order = 1)
  )

figures[[length(figures) + 1L]] <- save_plot(
  p_support,
  "experimental_dml_timevarying_dose_support",
  "Positive-dose distributions in 2018-2020 with pre-specified pooled q33/q67 targets.",
  width = 10.8,
  height = 4.8
)

# Figure 2: primary contemporaneous positive-dose ATETs.
contemporaneous <- add_outcome_facet(primary[design_id == "contemporaneous_active_dose"])
assert_true(
  nrow(contemporaneous) == 9L && identical(sort(unique(contemporaneous$outcome_year)), 2018:2020),
  "Expected nine primary contemporaneous cells for 2018-2020."
)
contemporaneous[, year_factor := factor(
  as.character(outcome_year),
  levels = as.character(rev(sort(unique(outcome_year))))
)]
contemporaneous[, warning_flag := factor(
  data.table::fifelse(status == "estimated", "No recorded warning", "Recorded warning"),
  levels = c("No recorded warning", "Recorded warning")
)]

p_contemporaneous <- ggplot2::ggplot(
  contemporaneous,
  ggplot2::aes(x = estimate, y = year_factor)
) +
  ggplot2::geom_vline(xintercept = 0, color = palette$ink, linewidth = 0.4) +
  ggplot2::geom_errorbar(
    ggplot2::aes(xmin = conf_low, xmax = conf_high),
    orientation = "y", width = 0.16,
    color = palette$blue, linewidth = 0.8
  ) +
  ggplot2::geom_point(
    ggplot2::aes(shape = warning_flag),
    color = palette$blue_dark, size = 2.7, stroke = 0.9
  ) +
  ggplot2::facet_wrap(~outcome_facet, scales = "free_x", ncol = 1) +
  ggplot2::scale_shape_manual(values = c("No recorded warning" = 16, "Recorded warning" = 1)) +
  ggplot2::scale_x_continuous(labels = scales::label_number(accuracy = 0.1)) +
  ggplot2::labs(
    title = "Contemporaneous positive-dose ATETs while FORTASEG operated",
    subtitle = wrap_text(sprintf(
      paste0(
        "Primary DML estimates compare %.1f with %.1f real pesos per 2015 resident ",
        "among positive-dose municipalities, separately in each program year."
      ),
      dtreat, dcontrol
    )),
    x = "Estimated ATET: higher versus lower positive dose",
    y = "Outcome year",
    caption = wrap_text(
      "Horizontal bars are package-reported 95% confidence intervals. Open markers identify primary cells with recorded nuisance-model or final-weight support warnings. Exact estimates, Holm-adjusted p-values, sample sizes, and warning markers are reported in the companion table."
    )
  ) +
  theme_dml() +
  ggplot2::theme(
    panel.grid.major.y = ggplot2::element_blank(),
    legend.position = "bottom"
  )

figures[[length(figures) + 1L]] <- save_plot(
  p_contemporaneous,
  "experimental_dml_timevarying_annual_atet",
  "Primary contemporaneous positive-dose ATETs by outcome and year with 95% confidence intervals.",
  width = 10.5,
  height = 7.5
)

# Figure 3: clearly separated nonformal pre-period diagnostics and lagged effects.
event <- add_outcome_facet(event_series)
assert_true(
  nrow(event) == 27L && identical(sort(unique(event$outcome_year)), 2016:2024),
  "Expected a complete 2016-2024 event series for three outcomes."
)
event[, phase := data.table::fcase(
  outcome_year <= 2018L, "Nonformal pre-period diagnostic",
  outcome_year == 2019L, "2019 reference",
  outcome_year >= 2020L, "Lagged positive-dose ATET"
)]
nonreference <- event[outcome_year != 2019L]
nonreference[, phase := factor(
  phase,
  levels = c("Nonformal pre-period diagnostic", "Lagged positive-dose ATET")
)]
nonreference[, warning_flag := factor(
  data.table::fifelse(status == "estimated", "No recorded warning", "Recorded warning"),
  levels = c("No recorded warning", "Recorded warning")
)]
reference <- event[outcome_year == 2019L]

facet_values <- levels(event$outcome_facet)
pre_bands <- data.table::data.table(
  outcome_facet = factor(facet_values, levels = facet_values),
  xmin = 2015.5,
  xmax = 2018.5
)
post_bands <- data.table::data.table(
  outcome_facet = factor(facet_values, levels = facet_values),
  xmin = 2019.5,
  xmax = 2024.5
)
phase_headers <- data.table::rbindlist(list(
  data.table::data.table(
    outcome_facet = factor(facet_values, levels = facet_values),
    x = 2017,
    phase = factor(
      "Nonformal pre-period diagnostic",
      levels = c("Nonformal pre-period diagnostic", "Lagged positive-dose ATET")
    ),
    label = "NONFORMAL DIAGNOSTICS"
  ),
  data.table::data.table(
    outcome_facet = factor(facet_values, levels = facet_values),
    x = 2022,
    phase = factor(
      "Lagged positive-dose ATET",
      levels = c("Nonformal pre-period diagnostic", "Lagged positive-dose ATET")
    ),
    label = "LAGGED POSITIVE-DOSE ATETs"
  )
))

phase_colors <- c(
  "Nonformal pre-period diagnostic" = palette$neutral,
  "Lagged positive-dose ATET" = palette$blue
)
phase_linetypes <- c(
  "Nonformal pre-period diagnostic" = "dashed",
  "Lagged positive-dose ATET" = "solid"
)

p_event <- ggplot2::ggplot() +
  ggplot2::geom_rect(
    data = pre_bands,
    ggplot2::aes(xmin = xmin, xmax = xmax, ymin = -Inf, ymax = Inf),
    inherit.aes = FALSE, fill = palette$neutral_xlight, color = NA
  ) +
  ggplot2::geom_rect(
    data = post_bands,
    ggplot2::aes(xmin = xmin, xmax = xmax, ymin = -Inf, ymax = Inf),
    inherit.aes = FALSE, fill = palette$blue_xlight, color = NA
  ) +
  ggplot2::geom_hline(yintercept = 0, color = palette$ink, linewidth = 0.38) +
  ggplot2::geom_vline(
    xintercept = 2019.5,
    color = palette$muted, linewidth = 0.4, linetype = "dotted"
  ) +
  ggplot2::geom_errorbar(
    data = nonreference,
    ggplot2::aes(
      x = outcome_year, ymin = conf_low, ymax = conf_high,
      color = phase
    ),
    width = 0.16, linewidth = 0.72
  ) +
  ggplot2::geom_line(
    data = nonreference,
    ggplot2::aes(
      x = outcome_year, y = estimate,
      color = phase, linetype = phase,
      group = interaction(outcome_id, phase)
    ),
    linewidth = 0.8
  ) +
  ggplot2::geom_point(
    data = nonreference,
    ggplot2::aes(
      x = outcome_year, y = estimate,
      color = phase, shape = warning_flag
    ),
    size = 2.45, stroke = 0.9
  ) +
  ggplot2::geom_point(
    data = reference,
    ggplot2::aes(x = outcome_year, y = estimate),
    color = palette$ink, shape = 18, size = 2.8
  ) +
  ggplot2::geom_text(
    data = phase_headers,
    ggplot2::aes(x = x, y = Inf, label = label, color = phase),
    inherit.aes = FALSE, vjust = 1.25,
    fontface = "bold", size = 2.8, show.legend = FALSE
  ) +
  ggplot2::facet_wrap(~outcome_facet, scales = "free_y", ncol = 1) +
  ggplot2::scale_x_continuous(
    breaks = 2016:2024,
    limits = c(2015.5, 2024.5),
    minor_breaks = NULL,
    expand = ggplot2::expansion(mult = c(0, 0))
  ) +
  ggplot2::scale_y_continuous(
    labels = scales::label_number(accuracy = 0.1),
    expand = ggplot2::expansion(mult = c(0.08, 0.24))
  ) +
  ggplot2::scale_color_manual(values = phase_colors) +
  ggplot2::scale_linetype_manual(values = phase_linetypes) +
  ggplot2::scale_shape_manual(values = c("No recorded warning" = 16, "Recorded warning" = 1)) +
  ggplot2::labs(
    title = "Dynamic estimates associated with the 2020 positive FORTASEG dose",
    subtitle = wrap_text(sprintf(
      paste0(
        "The left block reports adjacent pre-period changes; the right block reports outcomes relative to 2019. ",
        "Both compare the fixed positive-dose targets %.1f versus %.1f real pesos per 2015 resident."
      ),
      dtreat, dcontrol
    )),
    x = "Outcome year",
    y = "Estimated contrast",
    caption = wrap_text(
      paste0(
        "The 2016-2018 points are adjacent pre-period changes estimated using only treatment history available before each diagnostic year; ",
        "they are nonformal diagnostics, not identified placebo or causal effects. The 2020-2024 series reports lagged positive-dose ATETs ",
        "relative to 2019 among 2020 recipients; it is not an abolition-versus-zero comparison. ",
        "The diamond normalizes 2019 to zero. Open markers identify nuisance-model or final-weight support warnings."
      )
    )
  ) +
  theme_dml() +
  ggplot2::theme(panel.grid.major.x = ggplot2::element_blank()) +
  ggplot2::guides(
    color = ggplot2::guide_legend(order = 1),
    linetype = ggplot2::guide_legend(order = 1),
    shape = ggplot2::guide_legend(order = 2)
  )

figures[[length(figures) + 1L]] <- save_plot(
  p_event,
  "experimental_dml_timevarying_post2020_dynamic_atet",
  "Primary 2016-2024 event series with nonformal pre-period diagnostics separated from lagged positive-dose ATETs.",
  width = 10.8,
  height = 8.6
)

# Figure 4: specification stability for contemporaneous cells.
stability_contemporaneous <- add_outcome_facet(
  stability[design_id == "contemporaneous_active_dose"]
)
assert_true(nrow(stability_contemporaneous) == 9L, "Expected nine contemporaneous stability cells.")
stability_contemporaneous[, year_factor := factor(
  as.character(outcome_year),
  levels = as.character(rev(sort(unique(outcome_year))))
)]
stability_contemporaneous[, warning_flag := factor(
  data.table::fifelse(
    any_nuisance_degenerate %in% TRUE,
    "At least one nuisance warning",
    "No nuisance warning"
  ),
  levels = c("No nuisance warning", "At least one nuisance warning")
)]
stability_contemporaneous[, `:=`(
  primary_conf_low = primary_estimate - 1.96 * primary_se,
  primary_conf_high = primary_estimate + 1.96 * primary_se
)]
n_specs <- max(stability_contemporaneous$specs_estimated, na.rm = TRUE)

p_stability <- ggplot2::ggplot(
  stability_contemporaneous,
  ggplot2::aes(y = year_factor)
) +
  ggplot2::geom_vline(xintercept = 0, color = palette$ink, linewidth = 0.4) +
  ggplot2::geom_segment(
    ggplot2::aes(x = estimate_min, xend = estimate_max, yend = year_factor),
    color = palette$neutral_light, linewidth = 3.0, lineend = "round"
  ) +
  ggplot2::geom_errorbar(
    ggplot2::aes(xmin = primary_conf_low, xmax = primary_conf_high),
    orientation = "y", width = 0.17,
    color = palette$blue, linewidth = 0.72
  ) +
  ggplot2::geom_point(
    ggplot2::aes(x = primary_estimate, shape = warning_flag),
    color = palette$blue_dark, size = 2.55, stroke = 0.9
  ) +
  ggplot2::facet_wrap(~outcome_facet, scales = "free_x", ncol = 1) +
  ggplot2::scale_shape_manual(values = c(
    "No nuisance warning" = 16,
    "At least one nuisance warning" = 1
  )) +
  ggplot2::scale_x_continuous(labels = scales::label_number(accuracy = 0.1)) +
  ggplot2::labs(
    title = "Specification stability of contemporaneous estimates",
    subtitle = wrap_text(sprintf(
      "Primary estimates and confidence intervals are shown against the range of point estimates across up to %d estimated nuisance-model and bandwidth specifications.",
      n_specs
    )),
    x = "Estimated ATET: higher versus lower positive dose",
    y = "Outcome year",
    caption = wrap_text(
      "Thick gray bars span the minimum and maximum point estimates across estimated specifications; they are not confidence intervals. Blue horizontal bars are primary 95% confidence intervals. Open markers indicate that at least one specification recorded a nuisance-model warning."
    )
  ) +
  theme_dml() +
  ggplot2::theme(panel.grid.major.y = ggplot2::element_blank())

figures[[length(figures) + 1L]] <- save_plot(
  p_stability,
  "experimental_dml_timevarying_specification_stability",
  "Range of contemporaneous estimates across specifications with primary 95% confidence intervals.",
  width = 10.5,
  height = 7.5
)

# Publication table: formal primary estimands only. The event series uses the
# 2020 contemporaneous estimate as its horizon-zero bridge; that estimate is
# reported once in Panel A. Pre-period diagnostics remain outside this table.
table_a <- data.table::copy(contemporaneous)
table_a[, effect_year := paste0(outcome_year, " vs ", reference_year)]
table_a[, table_panel := "A"]

table_b <- add_outcome_facet(primary[
  design_id == "dynamic_2020_dose" & outcome_year >= 2021L
])
table_b[, effect_year := paste0(outcome_year, " vs ", reference_year)]
table_b[, table_panel := "B"]

table_rows <- data.table::rbindlist(list(table_a, table_b), fill = TRUE)
table_rows[, outcome_order := match(outcome_id, outcome_levels)]
data.table::setorder(table_rows, table_panel, outcome_order, outcome_year)
table_rows[, estimate_cell := paste0(
  fmt_num(estimate, 3),
  data.table::fifelse(status == "estimated", "", "\\textsuperscript{$\\dagger$}")
)]

make_table_rows <- function(dt) {
  paste0(
    escape_latex(dt$outcome_label), " & ",
    escape_latex(dt$effect_year), " & ",
    dt$estimate_cell, " & ",
    fmt_num(dt$std_error, 3), " & ",
    fmt_num(dt$conf_low, 3), " & ",
    fmt_num(dt$conf_high, 3), " & ",
    fmt_p(dt$p_value_holm), " & ",
    formatC(as.integer(dt$municipalities), format = "d", big.mark = ","),
    " \\\\"
  )
}

primary_spec_label <- unique(primary$spec_label)
assert_true(length(primary_spec_label) == 1L, "Primary specification label is not unique.")
formal_table_lines <- c(
  "\\begin{table}[H]",
  "\\centering",
  "\\caption{Experimental DML estimates for higher versus lower positive FORTASEG doses}",
  "\\label{tab:experimental-dml-timevarying}",
  "\\scriptsize",
  "\\resizebox{\\textwidth}{!}{%",
  "\\begin{tabular}{llrrrrrr}",
  "\\toprule",
  "Outcome & Comparison & Estimate & SE & CI low & CI high & Holm p-value & Municipalities \\\\",
  "\\midrule",
  "\\multicolumn{8}{l}{\\textit{Panel A: Contemporaneous positive-dose ATETs while FORTASEG operated}} \\\\",
  make_table_rows(table_rows[table_panel == "A"]),
  "\\midrule",
  "\\multicolumn{8}{l}{\\textit{Panel B: Lagged ATETs of the positive 2020 dose}} \\\\",
  make_table_rows(table_rows[table_panel == "B"]),
  "\\bottomrule",
  "\\end{tabular}%",
  "}",
  "\\vspace{0.35em}",
  "\\begin{minipage}{0.97\\textwidth}",
  "\\footnotesize",
  paste0(
    "Notes: The primary specification is ", escape_latex(primary_spec_label), ". ",
    "All rows compare the pre-specified q67 and q33 targets (",
    fmt_num(dtreat, 2), " versus ", fmt_num(dcontrol, 2),
    " real 2020 pesos per 2015 resident) among positive-dose municipalities. ",
    "Panel A reports annual contemporaneous effects. Panel B carries the 2020 positive dose to later outcomes measured relative to 2019; ",
    "the event figure uses the 2020 contemporaneous estimate as its horizon-zero bridge, reported once in Panel A. Confidence intervals are unadjusted package-reported 95 percent intervals; ",
    "Holm p-values jointly adjust all outcome-year cells within the corresponding specification/design family. ",
    "\\textsuperscript{$\\dagger$} indicates a recorded nuisance-model or final-weight support warning in the primary cell. ",
    "The lagged contrasts are not abolition-versus-zero effects. Nonformal 2016--2018 diagnostics are intentionally excluded from this formal-estimand table."
  ),
  "\\end{minipage}",
  "\\end{table}"
)
table_path <- write_latex(formal_table_lines, "experimental_dml_timevarying_results.tex")

manifest <- data.table::rbindlist(figures, fill = TRUE)
manifest[, `:=`(
  source_results = normalizePath(
    file.path(processed_dir, "models", "experimental_dml_timevarying_contdid_results.csv"),
    winslash = "/", mustWork = FALSE
  ),
  source_event_series = normalizePath(
    file.path(processed_dir, "models", "experimental_dml_timevarying_contdid_event_series.csv"),
    winslash = "/", mustWork = FALSE
  ),
  latex_table = table_path
)]
write_tabular(manifest, "models/experimental_dml_timevarying_contdid_figure_manifest")

message("Experimental DML figures and LaTeX table written.")
message("Figures: ", paste(basename(manifest$png_path), collapse = ", "))
message("Table: ", basename(table_path))
