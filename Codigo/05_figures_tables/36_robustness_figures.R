source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
load_required_packages(c(required_packages, "ggplot2", "scales"))
setup_processed_dirs()

fig_dir <- file.path(root, "LaTeX", "figures", "models")
tab_dir <- file.path(root, "LaTeX", "tables")
dir.create(fig_dir, recursive = TRUE, showWarnings = FALSE)
dir.create(tab_dir, recursive = TRUE, showWarnings = FALSE)

read_model_csv <- function(relative_path) {
  path <- file.path(processed_dir, relative_path)
  if (!file.exists(path)) stop("Missing model output: ", relative_path, call. = FALSE)
  data.table::fread(path, encoding = "UTF-8")
}

save_plot <- function(plot, name, width = 11, height = 7) {
  png_path <- file.path(fig_dir, paste0(name, ".png"))
  ggplot2::ggsave(png_path, plot = plot, width = width, height = height, dpi = 320, bg = "white")
  data.table::data.table(figure = name, png_path = png_path, width = width, height = height)
}

write_latex <- function(lines, name) {
  path <- file.path(tab_dir, name)
  writeLines(lines, path, useBytes = TRUE)
  invisible(path)
}

fmt_num <- function(x, digits = 3) {
  ifelse(is.na(x), "", formatC(as.numeric(x), format = "f", digits = digits, big.mark = ","))
}

fmt_int <- function(x) {
  ifelse(is.na(x), "", formatC(as.integer(round(x)), format = "d", big.mark = ","))
}

fmt_p <- function(x) {
  ifelse(is.na(x), "", ifelse(x < 0.001, "$<0.001$", formatC(x, format = "f", digits = 3)))
}

fmt_share <- function(x, digits = 1) {
  ifelse(is.na(x), "", paste0(fmt_num(100 * x, digits), "\\%"))
}

escape_latex <- function(x) {
  x <- as.character(x)
  x <- gsub("&", "\\&", x, fixed = TRUE)
  x <- gsub("%", "\\%", x, fixed = TRUE)
  x
}

theme_robustness <- function(base_size = 10) {
  ggplot2::theme_minimal(base_size = base_size) +
    ggplot2::theme(
      plot.title = ggplot2::element_text(face = "bold", size = base_size + 2, margin = ggplot2::margin(b = 4)),
      plot.subtitle = ggplot2::element_text(color = "#4b5563", margin = ggplot2::margin(b = 10)),
      plot.caption = ggplot2::element_text(color = "#6b7280", size = base_size - 2, hjust = 0),
      axis.title = ggplot2::element_text(color = "#111827"),
      axis.text = ggplot2::element_text(color = "#374151"),
      panel.grid.minor = ggplot2::element_blank(),
      panel.grid.major.y = ggplot2::element_blank(),
      strip.text = ggplot2::element_text(face = "bold", hjust = 0),
      legend.position = "bottom",
      legend.title = ggplot2::element_blank()
    )
}

did <- read_model_csv("models/robustness_did_sensitivity.csv")
ppml <- read_model_csv("models/robustness_ppml_count_offset.csv")
honest <- read_model_csv("models/robustness_honestdid_relative_magnitude.csv")
balance <- read_model_csv("models/robustness_exposure_balance.csv")
exposure_support_summary <- read_model_csv("models/robustness_exposure_support_summary.csv")
exposure_state_support <- read_model_csv("models/robustness_exposure_state_support.csv")
top_exposure_municipalities <- read_model_csv("models/robustness_top_exposure_municipalities.csv")
cluster_inference <- read_model_csv("models/robustness_cluster_inference.csv")
leave_one_state <- read_model_csv("models/robustness_leave_one_state_out.csv")
conditional_trends <- read_model_csv("models/robustness_conditional_baseline_trends.csv")
state_wild_bootstrap <- read_model_csv("models/robustness_state_wild_bootstrap.csv")
pretrend_power <- read_model_csv("models/robustness_pretrend_power.csv")
crime_family_max_t <- read_model_csv("models/robustness_crime_family_max_t.csv")

figures <- list()

if (nrow(did)) {
  did[, spec_label := factor(spec_label, levels = c(
    "Baseline",
    "Truncate at 2024",
    "Trim top 1% exposure",
    "Winsorize top 1% exposure",
    "Population weighted"
  ))]
  p_did <- ggplot2::ggplot(did, ggplot2::aes(x = spec_label, y = estimate, ymin = conf_low, ymax = conf_high)) +
    ggplot2::geom_hline(yintercept = 0, linewidth = 0.35, color = "#111827") +
    ggplot2::geom_pointrange(color = "#2563eb", linewidth = 0.55) +
    ggplot2::coord_flip() +
    ggplot2::facet_wrap(~ outcome_label, scales = "free_x", ncol = 1) +
    ggplot2::labs(
      title = "Direct-loss DID robustness checks",
      subtitle = "Sensitivity to sample horizon, high direct-loss municipalities, and population weights.",
      x = NULL,
      y = "Slope per percentage point of direct 2020 FORTASEG loss",
      caption = "Bars show 95% confidence intervals with municipality-clustered standard errors."
    ) +
    theme_robustness()
  figures[[length(figures) + 1]] <- save_plot(p_did, "robustness_did_sensitivity", width = 10.5, height = 7)
}

if (nrow(honest)) {
  honest[, Mbar := as.numeric(Mbar)]
  robust_intervals <- honest[, .(
    outcome_label,
    Mbar,
    lower = lb,
    upper = ub,
    midpoint = (lb + ub) / 2,
    interval_type = "Rambachan-Roth robust CI"
  )]
  original_intervals <- unique(honest[, .(
    outcome_label,
    Mbar = 0,
    lower = original_lower,
    upper = original_upper,
    midpoint = original_estimate,
    interval_type = "Original event-study CI"
  )])
  honest_plot <- data.table::rbindlist(list(robust_intervals, original_intervals), fill = TRUE)
  honest_plot[, interval_type := factor(
    interval_type,
    levels = c("Original event-study CI", "Rambachan-Roth robust CI")
  )]
  pd <- ggplot2::position_dodge(width = 0.12)
  p_honest <- ggplot2::ggplot(honest_plot, ggplot2::aes(
    x = Mbar,
    ymin = lower,
    ymax = upper,
    color = interval_type
  )) +
    ggplot2::geom_hline(yintercept = 0, linewidth = 0.35, color = "#111827") +
    ggplot2::geom_linerange(linewidth = 0.85, position = pd) +
    ggplot2::geom_point(ggplot2::aes(y = midpoint), size = 1.8, position = pd) +
    ggplot2::facet_wrap(~ outcome_label, scales = "free_y", ncol = 1) +
    ggplot2::scale_x_continuous(breaks = sort(unique(honest$Mbar))) +
    ggplot2::scale_color_manual(values = c(
      "Original event-study CI" = "#2563eb",
      "Rambachan-Roth robust CI" = "#be123c"
    )) +
    ggplot2::labs(
      title = "Rambachan-Roth relative-magnitude sensitivity",
      subtitle = "Original event-study interval at Mbar = 0, compared with robust intervals that allow larger deviations from parallel trends.",
      x = "Allowed post-period violation relative to pre-period violations (Mbar)",
      y = "Average post-2021 event-study slope",
      caption = "Mbar = 0 imposes parallel trends; larger values allow post-period deviations from parallel trends."
    ) +
    theme_robustness()
  figures[[length(figures) + 1]] <- save_plot(p_honest, "robustness_honestdid_relative_magnitude", width = 10.5, height = 7)
}

if (nrow(balance)) {
  balance_plot <- data.table::melt(
    balance,
    id.vars = "exposure_group",
    measure.vars = c("mean_security_spending_pc", "mean_recorded_drug_retail_rate", "mean_homicide_rate"),
    variable.name = "metric",
    value.name = "value"
  )
  balance_plot[, metric := data.table::fcase(
    metric == "mean_security_spending_pc", "Pre-2021 security spending per capita (2020 pesos)",
    metric == "mean_recorded_drug_retail_rate", "Pre-2021 reported drug-retail offenses per 100,000",
    metric == "mean_homicide_rate", "Pre-2021 homicides per 100,000",
    default = metric
  )]
  balance_plot[, exposure_group := factor(exposure_group, levels = balance$exposure_group)]
  p_balance <- ggplot2::ggplot(balance_plot, ggplot2::aes(x = exposure_group, y = value, group = 1)) +
    ggplot2::geom_line(color = "#2563eb", linewidth = 0.65) +
    ggplot2::geom_point(color = "#1d4ed8", size = 1.8) +
    ggplot2::facet_wrap(~ metric, scales = "free_y", ncol = 1) +
    ggplot2::coord_flip() +
    ggplot2::labs(
      title = "Pre-elimination balance by FORTASEG exposure",
      subtitle = "Recipient-history groups differ before the 2021 abolition.",
      x = NULL,
      y = "Pre-elimination mean",
      caption = "Groups distinguish 2020 recipients, past-only recipients, and municipalities that never received FORTASEG during 2016-2020."
    ) +
    theme_robustness()
  figures[[length(figures) + 1]] <- save_plot(p_balance, "robustness_exposure_balance", width = 10.5, height = 7)
}

if (nrow(exposure_state_support)) {
  state_plot <- data.table::copy(exposure_state_support[
    is.finite(within_state_variance_share) & within_state_variance_share > 0
  ][order(-within_state_variance_share)])
  state_plot <- state_plot[seq_len(min(nrow(state_plot), 12L))]
  state_plot[, state_name_plot := stats::reorder(state_name, within_state_variance_share)]
  p_state_support <- ggplot2::ggplot(
    state_plot,
    ggplot2::aes(x = state_name_plot, y = within_state_variance_share)
  ) +
    ggplot2::geom_col(fill = "#2563eb", width = 0.72) +
    ggplot2::coord_flip() +
    ggplot2::scale_y_continuous(labels = scales::label_percent(accuracy = 0.1)) +
    ggplot2::labs(
      title = "State contribution to within-state exposure variation",
      subtitle = "The preferred state-year fixed-effect design is identified by direct-loss differences among municipalities in the same state.",
      x = NULL,
      y = "Share of state-centered exposure variance",
      caption = "Shares use cross-sectional 2020 direct-loss exposure among municipalities with valid pre-COVID revenue denominators."
    ) +
    theme_robustness()
  figures[[length(figures) + 1]] <- save_plot(p_state_support, "robustness_exposure_state_support", width = 10.5, height = 6.8)
}

if (nrow(leave_one_state)) {
  leave_plot <- data.table::copy(leave_one_state[is.na(error) | error == ""])
  leave_plot[, state_label := paste0(dropped_state, " ", dropped_state_name)]
  leave_plot[, state_label_plot := reorder(paste(state_label, outcome_label, sep = "___"), estimate)]
  p_leave <- ggplot2::ggplot(leave_plot, ggplot2::aes(x = estimate, y = state_label_plot)) +
    ggplot2::geom_vline(ggplot2::aes(xintercept = full_estimate), color = "#111827", linewidth = 0.35) +
    ggplot2::geom_segment(
      ggplot2::aes(x = conf_low, xend = conf_high, yend = state_label_plot),
      color = "#93c5fd",
      linewidth = 0.45
    ) +
    ggplot2::geom_point(color = "#1d4ed8", size = 1.3) +
    ggplot2::facet_wrap(~ outcome_label, scales = "free", ncol = 2) +
    ggplot2::scale_y_discrete(labels = function(x) sub("___.*$", "", x)) +
    ggplot2::labs(
      title = "Leave-one-state-out diagnostics",
      subtitle = "Each point re-estimates the preferred direct-loss DID after dropping one state.",
      x = "DID slope after dropping state",
      y = NULL,
      caption = "Vertical lines mark the full-sample estimate for each outcome. Bars show 95% confidence intervals with municipality-clustered standard errors."
    ) +
    theme_robustness(base_size = 8) +
    ggplot2::theme(axis.text.y = ggplot2::element_text(size = 6.5))
  figures[[length(figures) + 1]] <- save_plot(p_leave, "robustness_leave_one_state_out", width = 11, height = 8.5)
}

if (nrow(did)) {
  did_table <- data.table::dcast(
    did[, .(
      spec_label,
      outcome_label,
      cell = paste0(fmt_num(estimate), " (", fmt_num(std_error), ")")
    )],
    spec_label ~ outcome_label,
    value.var = "cell"
  )
  lines <- c(
    "\\begin{table}[H]",
    "\\centering",
    "\\caption{Direct-loss DID robustness checks}",
    "\\label{tab:robustness-did}",
    "\\small",
    "\\begin{tabular}{lcc}",
    "\\toprule",
    "Specification & Public security spending & Reported drug-retail offenses \\\\",
    "\\midrule",
    paste0(
      escape_latex(did_table$spec_label), " & ",
      did_table[["Public security spending per capita"]], " & ",
      did_table[["Reported/registered drug-retail offenses"]], " \\\\"
    ),
    "\\bottomrule",
    "\\end{tabular}",
    "\\vspace{0.35em}",
    "\\begin{minipage}{0.95\\textwidth}",
    "\\footnotesize",
    "Notes: Cells report slopes with municipality-clustered standard errors in parentheses. Each slope is the coefficient on Post-2021 multiplied by direct 2020 FORTASEG-loss exposure, scaled in percentage points of average 2017--2019 non-FORTASEG municipal revenue. The preferred sample compares 2020 recipients with never-recipient municipalities. Public security spending is log one plus per-capita spending in 2020 pesos; recorded retail-drug offenses are rates per 100,000 population.",
    "\\end{minipage}",
    "\\end{table}"
  )
  write_latex(lines, "robustness_did_sensitivity.tex")
}

if (nrow(cluster_inference)) {
  cluster_table <- data.table::copy(cluster_inference)
  cluster_table[, outcome_short := data.table::fcase(
    outcome == "log1p_security_public_broad_expenditure_real_2020_pc", "Log security spending",
    outcome == "sesnsp_narcomenudeo_rate_100k", "Recorded retail-drug rate",
    outcome == "security_public_broad_expenditure_real_2020_pc", "Gross security spending pc",
    outcome == "security_public_broad_expenditure_net_fortaseg_alloc_real_2020_pc", "Security net of FORTASEG pc",
    outcome == "other_expenditure_ex_security_public_broad_real_2020_pc", "Other expenditure pc",
    default = outcome_label
  )]
  cluster_table[, cell := paste0(fmt_num(estimate), " (", fmt_num(std_error), "), p=", fmt_p(p_value))]
  cluster_wide <- data.table::dcast(
    cluster_table[, .(model_group, outcome_short, cluster_level, cell)],
    model_group + outcome_short ~ cluster_level,
    value.var = "cell"
  )
  cluster_wide[, model_order := match(model_group, c("Main direct-loss DID", "Fiscal pass-through"))]
  cluster_wide[, row_order := match(outcome_short, c(
    "Log security spending",
    "Recorded retail-drug rate",
    "Gross security spending pc",
    "Security net of FORTASEG pc",
    "Other expenditure pc"
  ))]
  data.table::setorder(cluster_wide, model_order, row_order)
  lines <- c(
    "\\begin{table}[H]",
    "\\centering",
    "\\caption{Municipality- and state-clustered inference}",
    "\\label{tab:robustness-cluster-inference}",
    "\\scriptsize",
    "\\setlength{\\tabcolsep}{2.5pt}",
    "\\begin{tabular}{>{\\raggedright\\arraybackslash}p{1.25in}>{\\raggedright\\arraybackslash}p{1.75in}>{\\raggedright\\arraybackslash}p{1.35in}>{\\raggedright\\arraybackslash}p{1.35in}}",
    "\\toprule",
    "Model & Outcome & Municipality cluster & State cluster \\\\",
    "\\midrule",
    paste0(
      escape_latex(cluster_wide$model_group), " & ",
      escape_latex(cluster_wide$outcome_short), " & ",
      cluster_wide$Municipality, " & ",
      cluster_wide$State, " \\\\"
    ),
    "\\bottomrule",
    "\\end{tabular}",
    "\\vspace{0.35em}",
    "\\begin{minipage}{0.95\\textwidth}",
    "\\footnotesize",
    "Notes: Cells report point estimates with clustered standard errors in parentheses and nominal p-values. State clustering uses 31 state clusters in the current direct-loss sample. The point estimates are unchanged across columns; only the variance estimator changes.",
    "\\end{minipage}",
    "\\end{table}"
  )
  write_latex(lines, "robustness_cluster_inference.tex")
}

if (nrow(state_wild_bootstrap)) {
  wild_table <- data.table::copy(state_wild_bootstrap)
  wild_table[, outcome_short := data.table::fcase(
    outcome == "log1p_security_public_broad_expenditure_real_2020_pc", "Log security spending",
    outcome == "sesnsp_narcomenudeo_rate_100k", "Recorded retail-drug rate",
    default = outcome_label
  )]
  wild_table[, ci := paste0("[", fmt_num(wild_bootstrap_ci_low), ", ", fmt_num(wild_bootstrap_ci_high), "]")]
  lines <- c(
    "\\begin{table}[H]",
    "\\centering",
    "\\caption{State wild-cluster bootstrap inference}",
    "\\label{tab:robustness-state-wild-bootstrap}",
    "\\small",
    "\\begin{tabular}{>{\\raggedright\\arraybackslash}p{2.1in}rrrr}",
    "\\toprule",
    "Outcome & Estimate & State-cluster $p$ & Wild $p$ & Wild 95\\% CI \\\\",
    "\\midrule",
    paste0(
      escape_latex(wild_table$outcome_short), " & ",
      fmt_num(wild_table$estimate), " & ",
      fmt_p(wild_table$state_cluster_p_value), " & ",
      fmt_p(wild_table$wild_bootstrap_p_value), " & ",
      wild_table$ci, " \\\\"
    ),
    "\\bottomrule",
    "\\end{tabular}",
    "\\vspace{0.35em}",
    "\\begin{minipage}{0.95\\textwidth}",
    "\\footnotesize",
    paste0(
      "Notes: Wild bootstrap inference clusters by state using Webb weights and ",
      fmt_int(unique(wild_table$B)[1]),
      " bootstrap draws. The regression is residualized with respect to municipality and state-year fixed effects using the Frisch-Waugh-Lovell theorem before applying the bootstrap. Wild p-values equal to zero are displayed as $<0.001$."
    ),
    "\\end{minipage}",
    "\\end{table}"
  )
  write_latex(lines, "robustness_state_wild_bootstrap.tex")
}

if (nrow(conditional_trends)) {
  cond_table <- data.table::copy(conditional_trends)
  baseline_table <- data.table::copy(did[spec_id == "baseline", .(
    outcome,
    baseline_cell = paste0(fmt_num(estimate), " (", fmt_num(std_error), ")"),
    baseline_pretrend_p = pretrend_p_value
  )])
  cond_table <- merge(cond_table, baseline_table, by = "outcome", all.x = TRUE)
  cond_table[, outcome_short := data.table::fcase(
    outcome == "log1p_security_public_broad_expenditure_real_2020_pc", "Log security spending",
    outcome == "sesnsp_narcomenudeo_rate_100k", "Recorded retail-drug rate",
    default = outcome_label
  )]
  cond_table[, conditional_cell := paste0(fmt_num(estimate), " (", fmt_num(std_error), ")")]
  lines <- c(
    "\\begin{table}[H]",
    "\\centering",
    "\\caption{Conditional baseline-covariate trends}",
    "\\label{tab:robustness-conditional-trends}",
    "\\scriptsize",
    "\\setlength{\\tabcolsep}{2.5pt}",
    "\\begin{tabular}{>{\\raggedright\\arraybackslash}p{1.5in}>{\\raggedright\\arraybackslash}p{1.05in}>{\\raggedright\\arraybackslash}p{1.2in}rrr}",
    "\\toprule",
    "Outcome & Baseline & Covariates $\\times$ year & Pre $p$ & Post $p$ & Mun. \\\\",
    "\\midrule",
    paste0(
      escape_latex(cond_table$outcome_short), " & ",
      cond_table$baseline_cell, " & ",
      cond_table$conditional_cell, " & ",
      fmt_p(cond_table$pretrend_p_value), " & ",
      fmt_p(cond_table$post_p_value), " & ",
      fmt_int(cond_table$municipalities), " \\\\"
    ),
    "\\bottomrule",
    "\\end{tabular}",
    "\\vspace{0.35em}",
    "\\begin{minipage}{0.95\\textwidth}",
    "\\footnotesize",
    "Notes: The conditional specification interacts year indicators with predetermined baseline covariates measured before abolition: log 2020 population, 2020 marginalization, average 2017--2019 log total revenue per capita, average 2017--2019 log own-source revenue per capita, average 2017--2019 homicide rate, and the average 2017--2019 value of the outcome. Standard errors are clustered by municipality.",
    "\\end{minipage}",
    "\\end{table}"
  )
  write_latex(lines, "robustness_conditional_trends.tex")
}

if (nrow(pretrend_power)) {
  power_table <- data.table::copy(pretrend_power)
  power_table[, outcome_short := data.table::fcase(
    outcome == "log1p_security_public_broad_expenditure_real_2020_pc", "Log security spending",
    outcome == "sesnsp_narcomenudeo_rate_100k", "Recorded retail-drug rate",
    default = outcome_label
  )]
  power_table[, mde_share := 100 * mde_earliest_pre_abs_share_avg_post]
  lines <- c(
    "\\begin{table}[H]",
    "\\centering",
    "\\caption{Power of the joint pretrend diagnostics}",
    "\\label{tab:robustness-pretrend-power}",
    "\\small",
    "\\setlength{\\tabcolsep}{3.2pt}",
    "\\begin{tabular}{>{\\raggedright\\arraybackslash}p{1.75in}rrrrr}",
    "\\toprule",
    "Outcome & Pretrend $p$ & MDE 2015--2020 & MDE/year & Avg. post & MDE/Post \\\\",
    "\\midrule",
    paste0(
      escape_latex(power_table$outcome_short), " & ",
      fmt_p(power_table$pretrend_p_value), " & ",
      fmt_num(power_table$mde_earliest_pre_to_2020), " & ",
      fmt_num(power_table$mde_per_year), " & ",
      fmt_num(power_table$avg_post_event_slope), " & ",
      fmt_num(power_table$mde_share, 1), "\\% \\\\"
    ),
    "\\bottomrule",
    "\\end{tabular}",
    "\\vspace{0.35em}",
    "\\begin{minipage}{0.95\\textwidth}",
    "\\footnotesize",
    "Notes: MDE is the minimum detectable linear pretrend violation that the joint pretrend test would reject with 80\\% power at a 5\\% significance level. The reported MDE 2015--2020 is the implied difference between the 2015 and 2020 event-study coefficients, per percentage point of direct 2020 FORTASEG-loss exposure. Avg. post is the average post-2021 event-study slope.",
    "\\end{minipage}",
    "\\end{table}"
  )
  write_latex(lines, "robustness_pretrend_power.tex")
}

if (nrow(leave_one_state)) {
  leave_valid <- data.table::copy(leave_one_state[is.na(error) | error == ""])
  leave_summary <- leave_valid[, .(
    full_estimate = full_estimate[1],
    min_estimate = min(estimate, na.rm = TRUE),
    max_estimate = max(estimate, na.rm = TRUE),
    most_influential_state = dropped_state_name[which.max(abs_estimate_change)],
    most_influential_estimate = estimate[which.max(abs_estimate_change)],
    max_abs_change = max(abs_estimate_change, na.rm = TRUE)
  ), by = outcome_label]
  lines <- c(
    "\\begin{table}[H]",
    "\\centering",
    "\\caption{Leave-one-state-out summary}",
    "\\label{tab:robustness-leave-one-state}",
    "\\small",
    "\\begin{tabular}{>{\\raggedright\\arraybackslash}p{1.9in}rrrr>{\\raggedright\\arraybackslash}p{1.3in}}",
    "\\toprule",
    "Outcome & Full & Min & Max & Max change & State \\\\",
    "\\midrule",
    paste0(
      escape_latex(leave_summary$outcome_label), " & ",
      fmt_num(leave_summary$full_estimate), " & ",
      fmt_num(leave_summary$min_estimate), " & ",
      fmt_num(leave_summary$max_estimate), " & ",
      fmt_num(leave_summary$max_abs_change), " & ",
      escape_latex(leave_summary$most_influential_state), " \\\\"
    ),
    "\\bottomrule",
    "\\end{tabular}",
    "\\vspace{0.35em}",
    "\\begin{minipage}{0.95\\textwidth}",
    "\\footnotesize",
    "Notes: Each leave-one-state-out estimate drops one state and re-estimates the preferred direct-loss DID with municipality and state-year fixed effects. The table reports the range of leave-one-state estimates and the state whose exclusion changes the point estimate the most.",
    "\\end{minipage}",
    "\\end{table}"
  )
  write_latex(lines, "robustness_leave_one_state.tex")
}

if (nrow(ppml)) {
  lines <- c(
    "\\begin{table}[H]",
    "\\centering",
    "\\caption{PPML count models for reported drug-retail offenses}",
    "\\label{tab:robustness-ppml}",
    "\\small",
    "\\begin{tabular}{lrrrr}",
    "\\toprule",
    "Specification & Log slope & SE & IRR & $p$-value \\\\",
    "\\midrule",
    paste0(
      escape_latex(ppml$spec_label), " & ",
      fmt_num(ppml$estimate), " & ",
      fmt_num(ppml$std_error), " & ",
      fmt_num(ppml$incidence_rate_ratio), " & ",
      fmt_p(ppml$p_value), " \\\\"
    ),
    "\\bottomrule",
    "\\end{tabular}",
    "\\vspace{0.35em}",
    "\\begin{minipage}{0.95\\textwidth}",
    "\\footnotesize",
    "Notes: PPML models use the count of recorded retail-drug offenses and include log population as an offset, municipality fixed effects, and state-year fixed effects. IRR is the incidence-rate ratio for a one percentage point increase in direct 2020 FORTASEG-loss exposure after 2021.",
    "\\end{minipage}",
    "\\end{table}"
  )
  write_latex(lines, "robustness_ppml.tex")
}

if (nrow(crime_family_max_t)) {
  crime_mt <- data.table::copy(crime_family_max_t)
  if ("romano_wolf_rank" %in% names(crime_mt)) data.table::setorder(crime_mt, romano_wolf_rank)
  lines <- c(
    "\\begin{table}[H]",
    "\\centering",
    "\\caption{Multiple-testing adjustment for the recorded-crime family}",
    "\\label{tab:robustness-crime-family-max-t}",
    "\\scriptsize",
    "\\setlength{\\tabcolsep}{3pt}",
    "\\begin{tabular}{>{\\raggedright\\arraybackslash}p{1.55in}>{\\raggedright\\arraybackslash}p{1.0in}rrrr}",
    "\\toprule",
    "Outcome & Family & Est. & State $p$ & Max-$t$ $p$ & RW $p$ \\\\",
    "\\midrule",
    paste0(
      escape_latex(crime_mt$outcome_label), " & ",
      escape_latex(crime_mt$outcome_family), " & ",
      fmt_num(crime_mt$estimate), " & ",
      fmt_p(crime_mt$p_value_state), " & ",
      fmt_p(crime_mt$p_value_max_t_single_step), " & ",
      fmt_p(crime_mt$p_value_romano_wolf_stepdown), " \\\\"
    ),
    "\\bottomrule",
    "\\end{tabular}",
    "\\vspace{0.35em}",
    "\\begin{minipage}{0.95\\textwidth}",
    "\\footnotesize",
    "Notes: Each row re-estimates the preferred direct-loss DID for one recorded-crime outcome rate per 100,000 residents with municipality and state-year fixed effects. State $p$ uses state-clustered standard errors. Max-$t$ and RW $p$-values use a state-level Rademacher wild bootstrap applied to Frisch-Waugh-Lovell residualized regressions, with the same bootstrap weights across outcomes. RW denotes the Romano-Wolf stepdown adjustment. Business robbery is omitted because the current panel variable is constant and cannot be estimated with fixed effects.",
    "\\end{minipage}",
    "\\end{table}"
  )
  write_latex(lines, "robustness_crime_family_max_t.tex")
}

if (nrow(honest)) {
  honest_table <- data.table::dcast(
    honest[, .(
      Mbar,
      outcome_label,
      cell = paste0("[", fmt_num(lb), ", ", fmt_num(ub), "]")
    )],
    Mbar ~ outcome_label,
    value.var = "cell"
  )
  lines <- c(
    "\\begin{table}[H]",
    "\\centering",
    "\\caption{Rambachan-Roth relative-magnitude sensitivity}",
    "\\label{tab:robustness-honestdid}",
    "\\small",
    "\\begin{tabular}{rcc}",
    "\\toprule",
    "$\\bar{M}$ & Public security spending & Reported drug-retail offenses \\\\",
    "\\midrule",
    paste0(
      fmt_num(honest_table$Mbar, 1), " & ",
      honest_table[["Public security spending per capita"]], " & ",
      honest_table[["Reported/registered drug-retail offenses"]], " \\\\"
    ),
    "\\bottomrule",
    "\\end{tabular}",
    "\\vspace{0.35em}",
    "\\begin{minipage}{0.95\\textwidth}",
    "\\footnotesize",
    "Notes: Cells report robust 95\\% confidence intervals for the average post-2021 event-study slope. $\\bar{M}=0$ imposes parallel trends; larger values allow post-period violations proportional to observed pre-period deviations.",
    "\\end{minipage}",
    "\\end{table}"
  )
  write_latex(lines, "robustness_honestdid.tex")
}

if (nrow(balance)) {
  lines <- c(
    "\\begin{table}[H]",
    "\\centering",
    "\\caption{Pre-elimination balance by FORTASEG recipient history}",
    "\\label{tab:robustness-balance}",
    "\\small",
    "\\setlength{\\tabcolsep}{4pt}",
    "\\begin{tabular}{lrrrrr}",
    "\\toprule",
    "Group & Municipalities & Mean exposure & Median pop. & Security pc & Drug-retail rate \\\\",
    "\\midrule",
    paste0(
      escape_latex(balance$exposure_group), " & ",
      fmt_int(balance$municipalities), " & ",
      fmt_num(balance$mean_exposure_pct, 2), " & ",
      fmt_int(balance$median_population_2020), " & ",
      fmt_num(balance$mean_security_spending_pc, 1), " & ",
      fmt_num(balance$mean_recorded_drug_retail_rate, 1), " \\\\"
    ),
    "\\bottomrule",
    "\\end{tabular}",
    "\\vspace{0.35em}",
    "\\begin{minipage}{0.95\\textwidth}",
    "\\footnotesize",
    "Notes: Exposure is direct 2020 FORTASEG loss, in percentage points of average 2017--2019 non-FORTASEG municipal revenue. Fiscal and crime variables are pre-elimination means over 2016--2020. Security pc is public security spending per capita in 2020 pesos. Drug-retail rate is recorded retail-drug offenses per 100,000 population.",
    "\\end{minipage}",
    "\\end{table}"
  )
  write_latex(lines, "robustness_exposure_balance.tex")
}

if (nrow(exposure_support_summary)) {
  ss <- exposure_support_summary[1]
  support_rows <- data.table::data.table(
    metric = c(
      "Direct-loss sample municipalities",
      "2020 recipients",
      "Never recipients",
      "Municipalities with valid direct-loss exposure",
      "Municipalities with missing direct-loss exposure",
      "2020 recipients with missing denominator",
      "Municipalities with positive exposure",
      "States with positive exposure",
      "Positive-exposure median",
      "Positive-exposure p90",
      "Positive-exposure p99",
      "Positive-exposure maximum"
    ),
    value = c(
      fmt_int(ss$direct_sample_municipalities),
      fmt_int(ss$recipient_2020_municipalities),
      fmt_int(ss$never_recipient_municipalities),
      fmt_int(ss$valid_exposure_municipalities),
      fmt_int(ss$missing_exposure_municipalities),
      fmt_int(ss$recipient_2020_missing_exposure),
      fmt_int(ss$positive_exposure_municipalities),
      fmt_int(ss$positive_exposure_states),
      paste0(fmt_num(ss$positive_exposure_p50_pct, 2), " pp"),
      paste0(fmt_num(ss$positive_exposure_p90_pct, 2), " pp"),
      paste0(fmt_num(ss$positive_exposure_p99_pct, 2), " pp"),
      paste0(fmt_num(ss$positive_exposure_max_pct, 2), " pp")
    )
  )
  lines <- c(
    "\\begin{table}[H]",
    "\\centering",
    "\\caption{Support of direct 2020 FORTASEG-loss exposure}",
    "\\label{tab:robustness-exposure-support-summary}",
    "\\small",
    "\\begin{tabular}{lr}",
    "\\toprule",
    "Metric & Value \\\\",
    "\\midrule",
    paste0(
      escape_latex(support_rows$metric), " & ",
      support_rows$value, " \\\\"
    ),
    "\\bottomrule",
    "\\end{tabular}",
    "\\vspace{0.35em}",
    "\\begin{minipage}{0.95\\textwidth}",
    "\\footnotesize",
    "Notes: The direct-loss sample contains municipalities that received FORTASEG in 2020 and municipalities that never received FORTASEG during 2016--2020. Positive-exposure quantiles are computed only among municipalities with positive and valid direct 2020 loss. Exposure is measured in percentage points of average 2017--2019 non-FORTASEG revenue.",
    "\\end{minipage}",
    "\\end{table}"
  )
  write_latex(lines, "robustness_exposure_support_summary.tex")
}

if (nrow(exposure_state_support)) {
  top_states <- exposure_state_support[order(-within_state_variance_share)]
  top_states <- top_states[seq_len(min(nrow(top_states), 10L))]
  missing_states <- exposure_state_support[missing_exposure_municipalities > 0]
  state_table <- unique(data.table::rbindlist(list(top_states, missing_states), fill = TRUE), by = "cve_ent")
  state_table <- state_table[order(-within_state_variance_share, -missing_exposure_municipalities, state_name)]
  state_table[, variance_share_cell := fmt_share(within_state_variance_share, 1)]
  lines <- c(
    "\\begin{table}[H]",
    "\\centering",
    "\\caption{State-level support for direct-loss exposure}",
    "\\label{tab:robustness-exposure-state-support}",
    "\\scriptsize",
    "\\setlength{\\tabcolsep}{3pt}",
    "\\begin{tabular}{>{\\raggedright\\arraybackslash}p{1.25in}rrrrrrr}",
    "\\toprule",
    "State & Direct & Recip. & Never & Valid & Missing & Max loss & Var. share \\\\",
    "\\midrule",
    paste0(
      escape_latex(state_table$state_name), " & ",
      fmt_int(state_table$direct_sample_municipalities), " & ",
      fmt_int(state_table$recipient_2020_municipalities), " & ",
      fmt_int(state_table$never_recipient_municipalities), " & ",
      fmt_int(state_table$valid_exposure_municipalities), " & ",
      fmt_int(state_table$missing_exposure_municipalities), " & ",
      fmt_num(state_table$max_exposure_pct, 2), " & ",
      state_table$variance_share_cell, " \\\\"
    ),
    "\\bottomrule",
    "\\end{tabular}",
    "\\vspace{0.35em}",
    "\\begin{minipage}{0.95\\textwidth}",
    "\\footnotesize",
    "Notes: The table reports the ten largest contributors to within-state exposure variance and any state with missing direct-loss exposure. Variance shares are computed from cross-sectional 2020 direct-loss exposure after subtracting each state's mean exposure. States with missing denominators but no valid exposure contribute no identifying exposure variation.",
    "\\end{minipage}",
    "\\end{table}"
  )
  write_latex(lines, "robustness_exposure_state_support.tex")
}

if (nrow(top_exposure_municipalities)) {
  top_muni <- top_exposure_municipalities[order(exposure_rank)]
  top_muni <- top_muni[seq_len(min(nrow(top_muni), 10L))]
  lines <- c(
    "\\begin{table}[H]",
    "\\centering",
    "\\caption{Highest direct-loss municipalities}",
    "\\label{tab:robustness-top-exposure-municipalities}",
    "\\scriptsize",
    "\\setlength{\\tabcolsep}{3pt}",
    "\\begin{tabular}{r>{\\raggedright\\arraybackslash}p{1.2in}>{\\raggedright\\arraybackslash}p{1.55in}rrr}",
    "\\toprule",
    "Rank & State & Municipality & Loss & State-centered & FORTASEG pc \\\\",
    "\\midrule",
    paste0(
      fmt_int(top_muni$exposure_rank), " & ",
      escape_latex(top_muni$state_name), " & ",
      escape_latex(top_muni$municipality_name), " & ",
      fmt_num(top_muni$exposure_pct, 2), " & ",
      fmt_num(top_muni$state_centered_exposure_pct, 2), " & ",
      fmt_num(top_muni$fortaseg_2020_pc_real_2020, 1), " \\\\"
    ),
    "\\bottomrule",
    "\\end{tabular}",
    "\\vspace{0.35em}",
    "\\begin{minipage}{0.95\\textwidth}",
    "\\footnotesize",
    "Notes: Loss is the direct 2020 FORTASEG allocation as a percentage of average 2017--2019 non-FORTASEG revenue. State-centered loss subtracts the mean valid exposure within the state. FORTASEG pc is the 2020 allocation per 2020 resident, in 2020 pesos.",
    "\\end{minipage}",
    "\\end{table}"
  )
  write_latex(lines, "robustness_top_exposure_municipalities.tex")
}

figure_manifest <- if (length(figures)) {
  data.table::rbindlist(figures, fill = TRUE)
} else {
  data.table::data.table(figure = character(), png_path = character(), width = numeric(), height = numeric())
}

write_tabular(figure_manifest, "models/robustness_figure_manifest", csv = TRUE, parquet = TRUE)
write_build_manifest()
message("Robustness figures and tables complete.")
