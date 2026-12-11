source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
load_required_packages(c(required_packages, "ggplot2", "forcats", "scales"))
setup_processed_dirs()

fig_dir <- file.path(root, "LaTeX", "figures", "models")
table_dir <- file.path(root, "LaTeX", "tables")
dir.create(fig_dir, recursive = TRUE, showWarnings = FALSE)
dir.create(table_dir, recursive = TRUE, showWarnings = FALSE)

read_model_csv <- function(relative_path) {
  path <- file.path(processed_dir, relative_path)
  if (!file.exists(path)) stop("Missing model output: ", relative_path, call. = FALSE)
  data.table::fread(path, encoding = "UTF-8")
}

save_plot <- function(plot, name, width = 11, height = 7) {
  png_path <- file.path(fig_dir, paste0(name, ".png"))
  ggplot2::ggsave(png_path, plot = plot, width = width, height = height, dpi = 320, bg = "white")
  data.table::data.table(
    figure = name,
    png_path = png_path,
    width = width,
    height = height
  )
}

wrap_text <- function(x, width = 105) stringr::str_wrap(x, width = width)

fmt_p_plain <- function(x) {
  data.table::fifelse(is.na(x), "NA", data.table::fifelse(x < 0.001, "<0.001", sprintf("%.3f", x)))
}

fmt_num <- function(x, digits = 3) {
  ifelse(is.na(x), "NA", formatC(as.numeric(x), format = "f", digits = digits, big.mark = ","))
}

fmt_num_dash <- function(x, digits = 1) {
  ifelse(is.na(x), "--", formatC(as.numeric(x), format = "f", digits = digits, big.mark = ","))
}

fmt_int <- function(x) {
  ifelse(is.na(x), "NA", formatC(as.integer(round(x)), format = "d", big.mark = ","))
}

fmt_latex_p <- function(x) {
  ifelse(is.na(x), "NA", ifelse(x < 0.001, "$<0.001$", sprintf("%.3f", x)))
}

escape_latex <- function(x) {
  x <- as.character(x)
  x <- gsub("\\\\", "\\\\textbackslash{}", x)
  x <- gsub("([%$#&_{}])", "\\\\\\1", x, perl = TRUE)
  x
}

write_latex <- function(lines, name) {
  path <- file.path(table_dir, name)
  writeLines(lines, con = path, useBytes = TRUE)
  invisible(path)
}

theme_main_models <- function(base_size = 10) {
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

add_reference_rows <- function(event_plot) {
  ref_rows <- unique(event_plot[, .(
    outcome,
    outcome_label,
    outcome_family,
    outcome_unit,
    exposure_id,
    exposure_var,
    exposure_label,
    sample_id,
    nobs,
    municipalities,
    pretrend_p_value,
    facet_label
  )])
  ref_rows[, `:=`(
    term = "ref_2020",
    estimate = 0,
    std_error = NA_real_,
    statistic = NA_real_,
    p_value = NA_real_,
    conf_low = 0,
    conf_high = 0,
    event_year = 2020L
  )]
  data.table::rbindlist(list(event_plot, ref_rows), fill = TRUE)
}

twfe_benchmark_summary <- read_model_csv("models/main_did_summary.csv")
cgbs_overall <- read_model_csv("models/main_cgbs_overall_att.csv")
cgbs_curve <- read_model_csv("models/main_cgbs_att_curve.csv")
cgbs_curve_quantiles <- read_model_csv("models/main_cgbs_att_curve_quantiles.csv")
cgbs_event <- read_model_csv("models/main_cgbs_event_study.csv")
cgbs_event_tests <- read_model_csv("models/main_cgbs_event_tests.csv")
cgbs_sample_audit <- read_model_csv("models/main_cgbs_sample_audit.csv")
# The former TWFE rendering blocks are retained below as dormant benchmark code.
# Primary tables and figures are now generated from the CGBS outputs.
did_summary <- data.table::data.table()
event_table <- data.table::data.table()
event_test_table <- data.table::data.table()
extensive <- read_model_csv("models/main_extensive_intensive_coefficients.csv")
pass_through <- read_model_csv("models/main_pass_through_did_coefficients.csv")
pass_through_event <- read_model_csv("models/main_pass_through_event_coefficients.csv")
pass_through_tests <- read_model_csv("models/main_pass_through_event_tests.csv")
ppml <- read_model_csv("models/main_ppml_narcomenudeo.csv")
crime_family <- read_model_csv("models/main_crime_family_did_summary.csv")
exposure_manifest <- read_model_csv("analysis/fortaseg_recipient_history_manifest.csv")
exposure_municipality <- read_model_csv("analysis/fortaseg_main_exposure_municipality.csv")
panel <- read_model_input("fiscal_adjustment_panel.parquet")
fortaseg_treatment_audit <- read_model_csv("fortaseg/fortaseg_treatment_audit_year.csv")
fortaseg_rd_blockers <- read_model_csv("fortaseg/fortaseg_2020_eligibility_rd_blockers.csv")
security_measurement_audit <- read_model_csv("efipem/efipem_security_measurement_audit_period.csv")
sesnsp_measurement_audit <- read_model_csv("sesnsp_crime/sesnsp_measurement_audit_period.csv")

figures <- list()

group_labels <- c(
  received_2020 = "2020 recipients",
  past_only_2016_2019 = "Past recipients only",
  never_2016_2020 = "Never recipients"
)

pass_outcome_order <- c(
  "security_public_broad_expenditure_real_2020_pc",
  "security_public_broad_expenditure_net_fortaseg_alloc_real_2020_pc",
  "other_expenditure_ex_security_public_broad_real_2020_pc",
  "total_expenditure_real_2020_pc",
  "own_source_revenue_real_2020_pc",
  "federal_transfer_chapter_revenue_real_2020_pc",
  "fortamun_monto_pagado_real_2020_pc"
)

pass_outcome_short <- c(
  security_public_broad_expenditure_real_2020_pc = "Gross security spending",
  security_public_broad_expenditure_net_fortaseg_alloc_real_2020_pc = "Security spending net of FORTASEG allocation",
  other_expenditure_ex_security_public_broad_real_2020_pc = "Other municipal expenditure",
  total_expenditure_real_2020_pc = "Total municipal budget",
  own_source_revenue_real_2020_pc = "Own-source revenue",
  federal_transfer_chapter_revenue_real_2020_pc = "Federal transfers",
  fortamun_monto_pagado_real_2020_pc = "FORTAMUN paid"
)

if (nrow(fortaseg_treatment_audit)) {
  treatment_table <- data.table::copy(fortaseg_treatment_audit)
  treatment_table[, source_measure := data.table::fcase(
    grepl("dof_2016_principal_allocation", amount_type, fixed = TRUE) &
      grepl("dof_2016_complement_pending_subsemun_2015", amount_type, fixed = TRUE),
      "DOF principal + complement",
    amount_type == "distribution_pdf_amount", "Distribution PDF",
    amount_type == "dof_lineamientos_amount", "DOF allocation",
    amount_type == "anexo_a_amount_convened", "Anexo A convened",
    default = amount_type
  )]
  lines <- c(
    "\\begin{table}[H]",
    "\\centering",
    "\\caption{FORTASEG treatment audit by year}",
    "\\label{tab:fortaseg-treatment-audit}",
    "\\scriptsize",
    "\\setlength{\\tabcolsep}{2.7pt}",
    "\\begin{tabular}{rrrrrrr>{\\raggedright\\arraybackslash}p{1.1in}}",
    "\\toprule",
    "Year & Recipients & Matched & Allocation & Required match & Modified & Paid & Source measure \\\\",
    "\\midrule",
    paste0(
      treatment_table$year, " & ",
      fmt_int(treatment_table$beneficiary_municipalities), " & ",
      fmt_int(treatment_table$matched_municipalities), " & ",
      fmt_num_dash(treatment_table$amount_used_millions_nominal, 1), " & ",
      fmt_num_dash(treatment_table$coparticipation_required_millions_nominal, 1), " & ",
      fmt_num_dash(treatment_table$amount_modified_millions_nominal, 1), " & ",
      fmt_num_dash(treatment_table$amount_paid_millions_nominal, 1), " & ",
      escape_latex(treatment_table$source_measure), " \\\\"
    ),
    "\\bottomrule",
    "\\end{tabular}",
    "\\vspace{0.35em}",
    "\\begin{minipage}{0.96\\textwidth}",
    "\\footnotesize",
    "Notes: Monetary columns are nominal pesos in millions. The allocation column is the cleaned amount used to construct FORTASEG exposure. Required match is shown only for 2020 and is derived from Article 12 of the 2020 DOF lineamientos, which set coparticipation at 20 percent of the assigned amount. It is not an observed municipal deposit or executed own-source expenditure. For 2016, the cleaned source integrates the principal 300-municipality distribution and all 84 complementary awards (76 added to principal recipients and 8 new recipients). For 2017--2019, the cleaned source is the annual DOF allocation. For 2020, the source is Anexo A, which reports convened, modified, committed, accrued, and paid amounts; the table shows the convened amount as the allocation measure and the paid amount for audit.",
    "\\end{minipage}",
    "\\end{table}"
  )
  write_latex(lines, "fortaseg_treatment_audit.tex")

  timeline <- data.table::rbindlist(list(
    treatment_table[, .(
      year,
      series = "Federal allocation",
      panel = "Program funding",
      value = amount_used_millions_nominal
    )],
    treatment_table[year == 2020, .(
      year,
      series = "Required municipal match",
      panel = "Program funding",
      value = coparticipation_required_millions_nominal
    )],
    treatment_table[, .(
      year,
      series = "Beneficiary municipalities",
      panel = "Beneficiaries",
      value = as.numeric(beneficiary_municipalities)
    )]
  ), fill = TRUE)
  timeline <- data.table::rbindlist(list(
    timeline,
    data.table::data.table(
      year = c(2021L, 2021L),
      series = c("Federal allocation", "Beneficiary municipalities"),
      panel = c("Program funding", "Beneficiaries"),
      value = c(0, 0)
    )
  ), fill = TRUE)
  timeline[, panel := factor(panel, levels = c("Program funding", "Beneficiaries"))]
  timeline[, series := factor(series, levels = c(
    "Federal allocation",
    "Required municipal match",
    "Beneficiary municipalities"
  ))]
  p_timeline <- ggplot2::ggplot(
    timeline,
    ggplot2::aes(x = year, y = value, fill = series)
  ) +
    ggplot2::annotate(
      "rect",
      xmin = 2020.5,
      xmax = 2021.5,
      ymin = -Inf,
      ymax = Inf,
      fill = "#f3f4f6",
      alpha = 0.9
    ) +
    ggplot2::geom_col(width = 0.72, color = "white", linewidth = 0.2) +
    ggplot2::facet_wrap(~ panel, scales = "free_y", ncol = 1) +
    ggplot2::scale_x_continuous(breaks = 2016:2021) +
    ggplot2::scale_fill_manual(values = c(
      "Federal allocation" = "#2563eb",
      "Required municipal match" = "#f59e0b",
      "Beneficiary municipalities" = "#0f766e"
    )) +
    ggplot2::labs(
      title = "FORTASEG funding and beneficiaries before abolition",
      subtitle = wrap_text("The program operated from 2016 to 2020 and was not funded from 2021 onward. The 2020 matching obligation is derived from the official 20 percent coparticipation rule, not observed deposits."),
      x = NULL,
      y = NULL,
      caption = wrap_text("Program funding is shown in nominal million pesos. The 2016 source integrates the principal allocation and all complementary awards: 308 unique recipients and 408.6 million pesos in complementary resources.")
    ) +
    theme_main_models(base_size = 10)
  figures[[length(figures) + 1]] <- save_plot(p_timeline, "main_fortaseg_timeline", width = 10.5, height = 6.6)
}

if (nrow(fortaseg_rd_blockers)) {
  rd_table <- data.table::copy(fortaseg_rd_blockers)
  rd_table[, status_label := data.table::fcase(
    requirement %in% c("Final eligibility score or index", "Eligibility rank or order of precedence"), "Not used",
    requirement == "Cutoff or threshold indicator", "Observed",
    current_status == "missing", "Missing",
    current_status == "partially_observed", "Partial",
    default = current_status
  )]
  rd_table[, requirement_label := data.table::fcase(
    requirement == "Full evaluated 2020 universe", "Evaluated 2020 universe",
    requirement == "Nonbeneficiary municipalities", "Nonbeneficiaries",
    requirement == "Final eligibility score or index", "Final score/index",
    requirement == "Eligibility rank or order of precedence", "Eligibility rank/order",
    requirement == "Cutoff or threshold indicator", "Population thresholds",
    requirement == "Exception/cancellation/reassignment flags", "Exception/reassignment flags",
    requirement == "Official allocation stages", "Allocation stages",
    requirement == "Observed coparticipation deposits/execution", "Observed matching deposits/execution",
    default = requirement
  )]
  rd_table[, needed_label := data.table::fcase(
    requirement == "Full evaluated 2020 universe", "All evaluated municipalities and demarcations.",
    requirement == "Nonbeneficiary municipalities", "Selected and nonselected units in one file.",
    requirement == "Final eligibility score or index", "The 2020 rule joins component sets; it defines no overall scalar score.",
    requirement == "Eligibility rank or order of precedence", "No overall rank is defined by the 2020 selection rule.",
    requirement == "Cutoff or threshold indicator", "Published population screens: 100,000 and 50,000; special-route inputs remain incomplete.",
    requirement == "Exception/cancellation/reassignment flags", "Reason for selection/exclusion and exception flags.",
    requirement == "Official allocation stages", "Initial, convened, modified, paid, and executed amounts.",
    requirement == "Observed coparticipation deposits/execution", "Municipal matching deposits, payments, and execution.",
    default = requested_field
  )]
  lines <- c(
    "\\begin{table}[H]",
    "\\centering",
    "\\caption{FORTASEG 2020 rules and remaining administrative records}",
    "\\label{tab:fortaseg-rd-blockers}",
    "\\scriptsize",
    "\\setlength{\\tabcolsep}{3pt}",
    "\\begin{tabular}{>{\\raggedright\\arraybackslash}p{1.85in}>{\\raggedright\\arraybackslash}p{0.68in}>{\\raggedright\\arraybackslash}p{3.15in}}",
    "\\toprule",
    "Requirement & Status & Needed from official records \\\\",
    "\\midrule",
    paste0(
      escape_latex(rd_table$requirement_label), " & ",
      escape_latex(rd_table$status_label), " & ",
      escape_latex(rd_table$needed_label), " \\\\"
    ),
    "\\bottomrule",
    "\\end{tabular}",
    "\\vspace{0.35em}",
    "\\begin{minipage}{0.96\\textwidth}",
    "\\footnotesize",
    "Notes: The published 2020 rule selects a union of component sets, not an overall score ranking. Historical CONAPO population and the beneficiary roster support a population-threshold RD without a complete administrative calculation file. The missing records concern detailed special-selection inputs, administrative nonbeneficiary records, exceptions, allocation stages, and observed matching. Public sources identify 286 beneficiaries and the required 20 percent coparticipation rule; required matching is not observed payment. These gaps constrain attribution and fiscal interpretation, but do not make the published population cutoff unobservable.",
    "\\end{minipage}",
    "\\end{table}"
  )
  write_latex(lines, "fortaseg_2020_eligibility_rd_blockers.tex")
}

if (nrow(security_measurement_audit)) {
  security_audit <- data.table::copy(security_measurement_audit)
  security_audit[, sample_label_short := data.table::fcase(
    sample_id == "all_fiscal_panel", "All fiscal panel",
    sample_id == "preferred_direct_loss_sample", "Direct-loss sample",
    default = sample_label
  )]
  security_audit[, period_short := data.table::fcase(
    period == "2015--2020", "2015--2020",
    period == "2021--2024", "2021--2024",
    default = period
  )]
  security_audit[, row_order := data.table::fcase(
    sample_id == "all_fiscal_panel" & period == "2015--2020", 1,
    sample_id == "all_fiscal_panel" & period == "2021--2024", 2,
    sample_id == "preferred_direct_loss_sample" & period == "2015--2020", 3,
    sample_id == "preferred_direct_loss_sample" & period == "2021--2024", 4,
    default = 99
  )]
  data.table::setorder(security_audit, row_order)
  security_audit[, negative_net_cell := data.table::fifelse(
    is.na(net_security_negative_share_fortaseg_positive_pp),
    "--",
    paste0(fmt_num_dash(net_security_negative_share_fortaseg_positive_pp, 1), "\\%")
  )]
  lines <- c(
    "\\begin{table}[H]",
    "\\centering",
    "\\caption{Fiscal-security outcome measurement audit}",
    "\\label{tab:security-measurement-audit}",
    "\\scriptsize",
    "\\setlength{\\tabcolsep}{2.8pt}",
    "\\begin{tabular}{>{\\raggedright\\arraybackslash}p{1.15in}rrrrrr}",
    "\\toprule",
    "Sample/period & Fiscal obs. & Zero gross & Mean gross pc & Positive median pc & FORTASEG obs. & Negative net \\\\",
    "\\midrule",
    paste0(
      escape_latex(security_audit$sample_label_short), ", ",
      security_audit$period_short, " & ",
      fmt_int(security_audit$fiscal_observed_municipality_years), " & ",
      fmt_num_dash(security_audit$gross_security_zero_share_pp, 1), "\\% & ",
      fmt_num_dash(security_audit$gross_security_mean_pc, 1), " & ",
      fmt_num_dash(security_audit$gross_security_positive_median_pc, 1), " & ",
      fmt_int(security_audit$fortaseg_positive_records), " & ",
      security_audit$negative_net_cell, " \\\\"
    ),
    "\\bottomrule",
    "\\end{tabular}",
    "\\vspace{0.35em}",
    "\\begin{minipage}{0.96\\textwidth}",
    "\\footnotesize",
    "Notes: Fiscal obs. are municipality-year observations with non-missing total expenditure. Zero gross is the share of those observations with zero conservative broad public-security spending. Mean gross pc and positive median pc are in 2020 pesos per resident; the median is computed only among positive gross-spending observations. FORTASEG obs. counts municipality-years with a positive annual FORTASEG allocation. Negative net is the share of FORTASEG-positive observations where gross broad security spending is smaller than the contemporaneous FORTASEG allocation, so the allocation-net diagnostic is negative.",
    "\\end{minipage}",
    "\\end{table}"
  )
  write_latex(lines, "efipem_security_measurement_audit.tex")
}

if (nrow(sesnsp_measurement_audit)) {
  sesnsp_audit <- data.table::copy(sesnsp_measurement_audit)
  sesnsp_audit[, sample_label_short := data.table::fcase(
    sample_id == "all_municipal_panel", "All municipal panel",
    sample_id == "preferred_direct_loss_sample", "Direct-loss sample",
    default = sample_label
  )]
  if ("row_order" %in% names(sesnsp_audit)) data.table::setorder(sesnsp_audit, row_order)
  lines <- c(
    "\\begin{table}[H]",
    "\\centering",
    "\\caption{SESNSP recorded-crime measurement audit}",
    "\\label{tab:sesnsp-measurement-audit}",
    "\\scriptsize",
    "\\setlength{\\tabcolsep}{2.2pt}",
    "\\begin{tabular}{>{\\raggedright\\arraybackslash}p{1.12in}>{\\raggedleft\\arraybackslash}p{0.56in}>{\\raggedleft\\arraybackslash}p{0.62in}>{\\raggedleft\\arraybackslash}p{0.62in}>{\\raggedleft\\arraybackslash}p{0.72in}>{\\raggedleft\\arraybackslash}p{0.72in}>{\\raggedleft\\arraybackslash}p{0.82in}}",
    "\\toprule",
    "Sample/period & Crime obs. & Munis. & Zero retail-drug & Mean retail-drug rate & Nonmunicipal total & Nonmunicipal retail-drug \\\\",
    "\\midrule",
    paste0(
      escape_latex(sesnsp_audit$sample_label_short), ", ",
      sesnsp_audit$audit_period, " & ",
      fmt_int(sesnsp_audit$crime_observed_municipality_years), " & ",
      fmt_int(sesnsp_audit$municipalities), " & ",
      fmt_num_dash(sesnsp_audit$zero_retail_drug_share_pp, 1), "\\% & ",
      fmt_num_dash(sesnsp_audit$mean_retail_drug_rate_100k, 1), " & ",
      fmt_num_dash(sesnsp_audit$source_nonmunicipal_total_reported_share_pp, 2), "\\% & ",
      fmt_num_dash(sesnsp_audit$source_nonmunicipal_retail_drug_share_pp, 2), "\\% \\\\"
    ),
    "\\bottomrule",
    "\\end{tabular}",
    "\\vspace{0.35em}",
    "\\begin{minipage}{0.96\\textwidth}",
    "\\footnotesize",
    "Notes: Crime obs. are municipality-year observations with non-missing SESNSP total recorded offenses. Zero retail-drug is the share of those observations with zero recorded retail-drug offenses; mean retail-drug rate is per 100,000 residents. The direct-loss sample is restricted to 2020 FORTASEG recipients and never recipients with finite direct-loss exposure. Nonmunicipal shares are source-file shares in the same period represented by aggregate or unspecified SESNSP rows, such as \\emph{No especificado} or \\emph{Otros municipios}; these rows are excluded from the municipality-year estimating panel.",
    "\\end{minipage}",
    "\\end{table}"
  )
  write_latex(lines, "sesnsp_measurement_audit.tex")
}

if (nrow(exposure_municipality)) {
  support <- exposure_municipality[
    fortaseg_direct_2020_sample == 1 &
      is.finite(fortaseg_2020_loss_revenue_pre_covid_pct)
  ]
  support[, group_label := group_labels[fortaseg_recipient_history_group]]
  support[is.na(group_label), group_label := fortaseg_recipient_history_group]
  support[, positive_loss := fortaseg_2020_loss_revenue_pre_covid_pct > 0]
  positive_n <- support[positive_loss == TRUE, .N]
  never_n <- support[positive_loss == FALSE, .N]
  p_support <- ggplot2::ggplot(
    support,
    ggplot2::aes(x = fortaseg_2020_loss_revenue_pre_covid_pct)
  ) +
    ggplot2::geom_histogram(
      data = support[positive_loss == TRUE],
      bins = 35,
      fill = "#2563eb",
      color = "white",
      linewidth = 0.2
    ) +
    ggplot2::geom_vline(xintercept = 0, color = "#111827", linewidth = 0.35) +
    ggplot2::labs(
      title = "Direct 2020 FORTASEG-loss exposure",
      subtitle = wrap_text(sprintf(
        "Preferred exposure is the 2020 FORTASEG allocation divided by average 2017-2019 non-FORTASEG municipal revenue. The direct sample has %s 2020 recipients and %s never recipients.",
        scales::comma(positive_n),
        scales::comma(never_n)
      )),
      x = "2020 FORTASEG allocation as percent of pre-COVID non-FORTASEG revenue",
      y = "Municipalities",
      caption = wrap_text("The mass at zero corresponds to municipalities that never received FORTASEG during 2016-2020. Past-only recipients are excluded from the preferred direct-loss sample.")
    ) +
    theme_main_models(base_size = 10)
  figures[[length(figures) + 1]] <- save_plot(p_support, "main_direct_loss_exposure_support", width = 10, height = 5.8)
}

if (nrow(panel)) {
  trajectory_panel <- data.table::copy(panel[
    fortaseg_direct_2020_sample == 1 &
      is.finite(fortaseg_2020_loss_revenue_pre_covid_pct)
  ])
  group_map <- unique(trajectory_panel[, .(
    cvegeo,
    fortaseg_received_2020,
    fortaseg_never_2016_2020,
    fortaseg_2020_loss_revenue_pre_covid_pct
  )])
  group_map[, trajectory_group := data.table::fifelse(
    fortaseg_never_2016_2020 == 1,
    "Never recipients",
    NA_character_
  )]
  recipient_groups <- group_map[
    fortaseg_received_2020 == 1 &
      is.finite(fortaseg_2020_loss_revenue_pre_covid_pct)
  ]
  data.table::setorder(recipient_groups, fortaseg_2020_loss_revenue_pre_covid_pct, cvegeo)
  if (nrow(recipient_groups)) {
    recipient_groups[, loss_tertile := pmin(3L, ceiling(seq_len(.N) / .N * 3))]
    recipient_groups[, trajectory_group := data.table::fcase(
      loss_tertile == 1L, "Recipients: lower loss tercile",
      loss_tertile == 2L, "Recipients: middle loss tercile",
      loss_tertile == 3L, "Recipients: higher loss tercile"
    )]
    group_map <- merge(
      group_map,
      recipient_groups[, .(cvegeo, recipient_trajectory_group = trajectory_group)],
      by = "cvegeo",
      all.x = TRUE
    )
    group_map[is.na(trajectory_group), trajectory_group := recipient_trajectory_group]
    group_map[, recipient_trajectory_group := NULL]
  }
  trajectory_panel <- merge(
    trajectory_panel,
    group_map[, .(cvegeo, trajectory_group)],
    by = "cvegeo",
    all.x = TRUE
  )
  trajectory_panel <- trajectory_panel[!is.na(trajectory_group)]
  trajectory_panel[, trajectory_group := factor(
    trajectory_group,
    levels = c(
      "Never recipients",
      "Recipients: lower loss tercile",
      "Recipients: middle loss tercile",
      "Recipients: higher loss tercile"
    )
  )]
  trajectory <- data.table::rbindlist(list(
    trajectory_panel[
      year <= 2024 &
        is.finite(security_public_broad_expenditure_real_2020_pc),
      .(
        mean_value = mean(security_public_broad_expenditure_real_2020_pc, na.rm = TRUE),
        municipalities = data.table::uniqueN(cvegeo)
      ),
      by = .(year, trajectory_group)
    ][, `:=`(
      outcome_label = "Public security spending per capita",
      y_unit = "2020 pesos per resident"
    )],
    trajectory_panel[
      is.finite(sesnsp_narcomenudeo_rate_100k),
      .(
        mean_value = mean(sesnsp_narcomenudeo_rate_100k, na.rm = TRUE),
        municipalities = data.table::uniqueN(cvegeo)
      ),
      by = .(year, trajectory_group)
    ][, `:=`(
      outcome_label = "Recorded retail-drug offenses",
      y_unit = "Rate per 100,000 residents"
    )]
  ), fill = TRUE)
  trajectory[, facet_label := paste0(outcome_label, "\n", y_unit)]
  trajectory[, facet_label := factor(facet_label, levels = unique(facet_label))]
  p_trajectory <- ggplot2::ggplot(
    trajectory,
    ggplot2::aes(x = year, y = mean_value, color = trajectory_group)
  ) +
    ggplot2::annotate("rect", xmin = 2020.5, xmax = Inf, ymin = -Inf, ymax = Inf, fill = "#f3f4f6", alpha = 0.75) +
    ggplot2::geom_line(linewidth = 0.75) +
    ggplot2::geom_point(size = 1.7) +
    ggplot2::geom_vline(xintercept = 2020, color = "#6b7280", linewidth = 0.35, linetype = "dashed") +
    ggplot2::facet_wrap(~ facet_label, scales = "free_y", ncol = 1) +
    ggplot2::scale_x_continuous(breaks = 2015:2025) +
    ggplot2::scale_color_manual(values = c(
      "Never recipients" = "#111827",
      "Recipients: lower loss tercile" = "#60a5fa",
      "Recipients: middle loss tercile" = "#2563eb",
      "Recipients: higher loss tercile" = "#1e3a8a"
    )) +
    ggplot2::labs(
      title = "Unadjusted outcome trajectories by direct-loss group",
      subtitle = wrap_text("Recipient municipalities are split into terciles of 2020 FORTASEG loss as a share of pre-COVID non-FORTASEG revenue. These are raw municipality means, not regression-adjusted estimates."),
      x = NULL,
      y = "Group mean",
      caption = wrap_text("The shaded region marks years after the final FORTASEG allocation. Past-only recipients and 2020 recipients without a valid pre-COVID revenue denominator are excluded from the preferred direct-loss sample.")
    ) +
    theme_main_models(base_size = 10) +
    ggplot2::theme(legend.box = "vertical")
  figures[[length(figures) + 1]] <- save_plot(p_trajectory, "main_unadjusted_trajectories", width = 10.5, height = 7.2)
}

# Preferred CGBS continuous-treatment DID outputs.
if (nrow(cgbs_overall) && nrow(cgbs_curve)) {
  curve_plot <- data.table::copy(cgbs_curve[interior_support == TRUE])
  curve_plot[, facet_label := paste0(outcome_label, "\n", outcome_unit)]
  curve_plot[, facet_label := factor(facet_label, levels = unique(facet_label))]
  p_cgbs <- ggplot2::ggplot(
    curve_plot,
    ggplot2::aes(x = dose, y = att_d_given_d)
  ) +
    ggplot2::geom_hline(yintercept = 0, color = "#111827", linewidth = 0.35) +
    ggplot2::geom_ribbon(
      ggplot2::aes(ymin = att_uniform_low, ymax = att_uniform_high),
      fill = "#bfdbfe",
      alpha = 0.65
    ) +
    ggplot2::geom_line(color = "#1d4ed8", linewidth = 0.85) +
    ggplot2::facet_wrap(~ facet_label, scales = "free_y", ncol = 1) +
    ggplot2::labs(
      title = "CGBS level effects across the observed FORTASEG-loss dose",
      subtitle = wrap_text("The data-adaptive cubic B-spline estimates ATT(d|d): the level effect of dose d relative to zero for municipalities observed at dose d."),
      x = "2020 FORTASEG loss as percent of pre-COVID non-FORTASEG revenue",
      y = "ATT(d|d)",
      caption = wrap_text("Shading is a 95% uniform confidence band. The figure reports the interior p5-p95 positive-dose support; the fit uses the full positive support. A derivative of this curve is not interpreted causally without strong parallel trends.")
    ) +
    theme_main_models(base_size = 10)
  figures[[length(figures) + 1]] <- save_plot(
    p_cgbs,
    "main_cgbs_att_curve",
    width = 10.5,
    height = 7.4
  )

  pretrend_table <- cgbs_event_tests[
    test == "joint_pretrend_multiplier_max_t",
    .(outcome, pretrend_p_value = p_value)
  ]
  direct_table <- merge(cgbs_overall, pretrend_table, by = "outcome", all.x = TRUE)
  lines <- c(
    "\\begin{table}[H]",
    "\\centering",
    "\\caption{CGBS continuous-treatment DID: average level effects}",
    "\\label{tab:did-results}",
    "\\small",
    "\\setlength{\\tabcolsep}{3.5pt}",
    "\\begin{tabular}{>{\\raggedright\\arraybackslash}p{2.0in}rrrrrr}",
    "\\toprule",
    "Outcome & ATT$^{loc}$ & SE & \\(p\\)-value & Pre-trend \\(p\\) & Munis. & Treated \\\\",
    "\\midrule",
    paste0(
      escape_latex(direct_table$outcome_short), " & ",
      fmt_num(direct_table$estimate), " & ",
      fmt_num(direct_table$std_error), " & ",
      fmt_latex_p(direct_table$p_value), " & ",
      fmt_latex_p(direct_table$pretrend_p_value), " & ",
      fmt_int(direct_table$municipalities), " & ",
      fmt_int(direct_table$treated_municipalities), " \\\\"
    ),
    "\\bottomrule",
    "\\end{tabular}",
    "\\vspace{0.35em}",
    "\\begin{minipage}{0.96\\textwidth}",
    "\\footnotesize",
    "Notes: ATT$^{loc}$ is the average level effect of the observed positive FORTASEG-loss dose relative to zero dose. The estimator compares the mean 2017--2020 to the mean 2021--2024, requires all eight annual outcomes, and uses never recipients as controls. It equals the positive-dose versus zero-dose DID on the same balanced sample. The pre-trend column reports a 9,999-draw Gaussian multiplier max-$t$ test for 2017--2019 relative to 2020. The official \\texttt{contdid} 0.1.0 CCK estimator does not support covariates or state-year fixed effects; the earlier fixed-effects slope is retained only as a benchmark.",
    "\\end{minipage}",
    "\\end{table}"
  )
  write_latex(lines, "baseline_did_results.tex")

  if (nrow(cgbs_curve_quantiles)) {
    substantive <- data.table::copy(cgbs_curve_quantiles)
    substantive[, percentile_label := paste0(
      "p",
      sprintf("%02d", round(100 * dose_quantile))
    )]
    substantive[, outcome_short := factor(
      outcome_short,
      levels = c("Public security spending", "Recorded retail-drug offenses")
    )]
    substantive <- substantive[order(outcome_short, dose_quantile)]
    write_tabular(
      substantive,
      "models/main_substantive_effects",
      csv = TRUE,
      parquet = TRUE
    )

    lines <- c(
      "\\begin{table}[H]",
      "\\centering",
      "\\caption{CGBS dose-specific level effects within the direct-loss support}",
      "\\label{tab:substantive-effects}",
      "\\scriptsize",
      "\\setlength{\\tabcolsep}{2.8pt}",
      "\\begin{tabular}{>{\\raggedright\\arraybackslash}p{1.7in}rrrrr}",
      "\\toprule",
      "Outcome & Dose pct. & Dose & ATT\\((d\\mid d)\\) & Uniform low & Uniform high \\\\",
      "\\midrule",
      paste0(
        escape_latex(as.character(substantive$outcome_short)), " & ",
        escape_latex(substantive$percentile_label), " & ",
        fmt_num(substantive$target_dose, 2), " & ",
        fmt_num(substantive$att_d_given_d, 2), " & ",
        fmt_num(substantive$att_uniform_low, 2), " & ",
        fmt_num(substantive$att_uniform_high, 2), " \\\\"
      ),
      "\\bottomrule",
      "\\end{tabular}",
      "\\vspace{0.35em}",
      "\\begin{minipage}{0.96\\textwidth}",
      "\\footnotesize",
      "Notes: Dose is the 2020 FORTASEG allocation divided by mean 2017--2019 non-FORTASEG revenue, in percentage points. Rows evaluate the data-adaptive CCK curve near selected quantiles of the positive-dose distribution. ATT\\((d\\mid d)\\) is a level effect of dose \\(d\\) relative to zero for municipalities observed at \\(d\\), identified under standard parallel trends. The confidence limits are simultaneous over the curve. Unlike the previous table, no linear TWFE slope is multiplied by an exposure contrast.",
      "\\end{minipage}",
      "\\end{table}"
    )
    write_latex(lines, "substantive_effects.tex")
  }
}

if (nrow(cgbs_event)) {
  pre_dt <- cgbs_event_tests[
    test == "joint_pretrend_multiplier_max_t",
    .(outcome, pretrend_p_value = p_value)
  ]
  event_plot <- merge(cgbs_event, pre_dt, by = "outcome", all.x = TRUE)
  event_plot[, pretrend_text := data.table::fifelse(
    pretrend_p_value < 0.001,
    "pre p < 0.001",
    paste0("pre p = ", fmt_p_plain(pretrend_p_value))
  )]
  event_plot[, facet_label := paste0(
    outcome_label,
    "\n",
    pretrend_text
  )]
  event_plot[, facet_label := factor(facet_label, levels = unique(facet_label))]

  p_event <- ggplot2::ggplot(event_plot, ggplot2::aes(x = event_year, y = estimate)) +
    ggplot2::annotate(
      "rect",
      xmin = 2020.5,
      xmax = Inf,
      ymin = -Inf,
      ymax = Inf,
      fill = "#f3f4f6",
      alpha = 0.8
    ) +
    ggplot2::geom_hline(yintercept = 0, color = "#111827", linewidth = 0.35) +
    ggplot2::geom_vline(
      xintercept = 2020,
      color = "#6b7280",
      linewidth = 0.35,
      linetype = "dashed"
    ) +
    ggplot2::geom_linerange(
      ggplot2::aes(ymin = uniform_low, ymax = uniform_high),
      color = "#60a5fa",
      linewidth = 0.5,
      na.rm = TRUE
    ) +
    ggplot2::geom_line(color = "#2563eb", linewidth = 0.7) +
    ggplot2::geom_point(color = "#1d4ed8", size = 1.8) +
    ggplot2::facet_wrap(~ facet_label, scales = "free_y", ncol = 1) +
    ggplot2::scale_x_continuous(breaks = sort(unique(event_plot$event_year))) +
    ggplot2::labs(
      title = "CGBS aggregate level-effect event study",
      subtitle = wrap_text("Each coefficient compares 2020 recipients with never recipients, using 2020 as the reference year and averaging over the observed positive-dose distribution."),
      x = "Year",
      y = "ATT local relative to 2020",
      caption = wrap_text("Bars are 95% uniform confidence intervals from a 9,999-draw Gaussian multiplier bootstrap. The shaded region marks the period after FORTASEG disappeared. Leads diagnose aggregate parallel trends; they cannot validate strong parallel trends.")
    ) +
    theme_main_models(base_size = 10)
  figures[[length(figures) + 1]] <- save_plot(
    p_event,
    "main_cgbs_event_study",
    width = 10.5,
    height = 8
  )
}

# Legacy TWFE figures/tables below are intentionally skipped. The underlying
# estimates remain available as explicitly non-primary benchmarks.
if (nrow(did_summary)) {
  did_plot <- data.table::copy(did_summary)
  did_plot[, exposure_label_plot := data.table::fcase(
    exposure_id == "direct_loss_2020", "Direct 2020 loss",
    exposure_id == "historical_reliance_2016_2020", "Historical reliance",
    default = exposure_id
  )]
  did_plot[, pretrend_label := data.table::fifelse(
    pretrend_pass_05,
    "Pre-trends not rejected",
    "Pre-trends rejected"
  )]
  did_plot[, outcome_plot := factor(outcome_label, levels = unique(outcome_label))]
  did_plot[, exposure_label_plot := factor(
    exposure_label_plot,
    levels = c("Direct 2020 loss", "Historical reliance")
  )]
  p_did <- ggplot2::ggplot(
    did_plot,
    ggplot2::aes(x = exposure_label_plot, y = estimate, color = pretrend_label)
  ) +
    ggplot2::geom_hline(yintercept = 0, color = "#111827", linewidth = 0.35) +
    ggplot2::geom_pointrange(ggplot2::aes(ymin = conf_low, ymax = conf_high), linewidth = 0.55) +
    ggplot2::coord_flip() +
    ggplot2::facet_wrap(~ outcome_plot, scales = "free_x", ncol = 1) +
    ggplot2::scale_color_manual(values = c(
      "Pre-trends not rejected" = "#166534",
      "Pre-trends rejected" = "#b91c1c"
    )) +
    ggplot2::labs(
      title = "Continuous difference-in-differences exposure gradients",
      subtitle = wrap_text("The preferred specification uses direct 2020 fiscal loss. Historical reliance remains as a secondary comparison."),
      x = NULL,
      y = "Coefficient per percentage point of exposure",
      caption = wrap_text("Models include municipality and state-year fixed effects. Bars show 95% confidence intervals with municipality-clustered standard errors.")
    ) +
    theme_main_models(base_size = 10)
  figures[[length(figures) + 1]] <- save_plot(p_did, "main_continuous_did_coefficients", width = 10.5, height = 6.8)

  direct_table <- did_summary[exposure_id == "direct_loss_2020"]
  direct_table[, outcome_short := data.table::fcase(
    outcome_label == "Public security spending per capita", "Public security spending",
    outcome_label == "Reported retail-drug offenses", "Recorded retail-drug offenses",
    default = outcome_label
  )]
  lines <- c(
    "\\begin{table}[H]",
    "\\centering",
    "\\caption{Preferred continuous DID using direct 2020 FORTASEG loss}",
    "\\label{tab:did-results}",
    "\\small",
    "\\setlength{\\tabcolsep}{3.5pt}",
    "\\begin{tabular}{>{\\raggedright\\arraybackslash}p{2.2in}rrrrr}",
    "\\toprule",
    "Outcome & Est. & SE & \\(p\\)-value & Pre-trend \\(p\\) & Obs. \\\\",
    "\\midrule",
    paste0(
      escape_latex(direct_table$outcome_short), " & ",
      fmt_num(direct_table$estimate), " & ",
      fmt_num(direct_table$std_error), " & ",
      fmt_latex_p(direct_table$p_value), " & ",
      fmt_latex_p(direct_table$pretrend_p_value), " & ",
      fmt_int(direct_table$nobs), " \\\\"
    ),
    "\\bottomrule",
    "\\end{tabular}",
    "\\vspace{0.35em}",
    "\\begin{minipage}{0.96\\textwidth}",
    "\\footnotesize",
    "Notes: The treatment variable is Post-2021 multiplied by the municipality's 2020 FORTASEG allocation divided by average 2017--2019 non-FORTASEG municipal revenue, scaled in percentage points. The preferred sample compares 2020 recipients with municipalities that never received FORTASEG during 2016--2020; past-only recipients are excluded. All models include municipality and state-year fixed effects. Standard errors are clustered by municipality.",
    "\\end{minipage}",
    "\\end{table}"
  )
  write_latex(lines, "baseline_did_results.tex")

  positive_exposure <- exposure_municipality[
    fortaseg_direct_2020_sample == 1 &
      is.finite(fortaseg_2020_loss_revenue_pre_covid_pct) &
      fortaseg_2020_loss_revenue_pre_covid_pct > 0,
    fortaseg_2020_loss_revenue_pre_covid_pct
  ]
  if (length(positive_exposure)) {
    q <- stats::quantile(
      positive_exposure,
      probs = c(0.10, 0.25, 0.50, 0.75, 0.90),
      na.rm = TRUE,
      names = TRUE
    )
    exposure_contrasts <- data.table::data.table(
      contrast_id = c("median_positive_vs_never", "positive_iqr", "positive_p90_p10"),
      contrast_label = c(
        "Median positive recipient vs. never recipient",
        "75th vs. 25th percentile among positive recipients",
        "90th vs. 10th percentile among positive recipients"
      ),
      exposure_change_pp = c(
        unname(q[["50%"]]),
        unname(q[["75%"]] - q[["25%"]]),
        unname(q[["90%"]] - q[["10%"]])
      )
    )
    direct_effects <- data.table::copy(direct_table)
    direct_effects[, tmp_merge_id := 1L]
    exposure_contrasts[, tmp_merge_id := 1L]
    substantive <- merge(direct_effects, exposure_contrasts, by = "tmp_merge_id", allow.cartesian = TRUE)
    substantive[, tmp_merge_id := NULL]
    substantive[, `:=`(
      implied_effect = estimate * exposure_change_pp,
      implied_conf_low = conf_low * exposure_change_pp,
      implied_conf_high = conf_high * exposure_change_pp
    )]
    substantive[, scale_reading := data.table::fcase(
      outcome == "log1p_security_public_broad_expenditure_real_2020_pc",
      paste0("Approx. ", fmt_num(100 * (exp(implied_effect) - 1), 1), "%"),
      outcome == "sesnsp_narcomenudeo_rate_100k",
      "Rate per 100,000 residents",
      default = outcome_unit
    )]
    substantive[, effect_text := data.table::fcase(
      outcome == "log1p_security_public_broad_expenditure_real_2020_pc",
      paste0(fmt_num(implied_effect, 3), " log pts"),
      default = fmt_num(implied_effect, 2)
    )]
    substantive[, ci_text := data.table::fcase(
      outcome == "log1p_security_public_broad_expenditure_real_2020_pc",
      paste0("[", fmt_num(implied_conf_low, 3), ", ", fmt_num(implied_conf_high, 3), "]"),
      default = paste0("[", fmt_num(implied_conf_low, 2), ", ", fmt_num(implied_conf_high, 2), "]")
    )]
    substantive[, outcome_short := factor(
      outcome_short,
      levels = c("Public security spending", "Recorded retail-drug offenses")
    )]
    substantive[, contrast_id := factor(
      contrast_id,
      levels = c("median_positive_vs_never", "positive_iqr", "positive_p90_p10")
    )]
    substantive <- substantive[order(outcome_short, contrast_id)]
    write_tabular(substantive, "models/main_substantive_effects", csv = TRUE, parquet = TRUE)

    lines <- c(
      "\\begin{table}[H]",
      "\\centering",
      "\\caption{Substantive magnitudes within the direct-loss support}",
      "\\label{tab:substantive-effects}",
      "\\scriptsize",
      "\\setlength{\\tabcolsep}{2.8pt}",
      "\\begin{tabular}{>{\\raggedright\\arraybackslash}p{1.45in}>{\\raggedright\\arraybackslash}p{2.15in}rr>{\\raggedright\\arraybackslash}p{1.05in}}",
      "\\toprule",
      "Outcome & Exposure contrast & \\(\\Delta D\\) pp & Effect & 95\\% CI / scale \\\\",
      "\\midrule",
      paste0(
        escape_latex(as.character(substantive$outcome_short)), " & ",
        escape_latex(substantive$contrast_label), " & ",
        fmt_num(substantive$exposure_change_pp, 2), " & ",
        escape_latex(substantive$effect_text), " & ",
        escape_latex(paste0(substantive$ci_text, "; ", substantive$scale_reading)), " \\\\"
      ),
      "\\bottomrule",
      "\\end{tabular}",
      "\\vspace{0.35em}",
      "\\begin{minipage}{0.96\\textwidth}",
      "\\footnotesize",
      "Notes: The table multiplies the preferred direct-loss DID slope by exposure changes observed among 2020 recipients with valid pre-COVID revenue denominators. The median-positive contrast compares a recipient at the median positive loss to a never-recipient municipality with zero direct loss. The interquartile and p90--p10 contrasts compare recipients within the positive-exposure support. For the spending outcome, the percent figure is \\(100\\times[\\exp(\\Delta)-1]\\) and should be read as an approximate log-scale translation, not as a separate model.",
      "\\end{minipage}",
      "\\end{table}"
    )
    write_latex(lines, "substantive_effects.tex")
  }
}

if (nrow(event_table)) {
  pre_dt <- event_test_table[
    test == "pretrend_joint",
    .(outcome, exposure_id, sample_id, pretrend_p_value = p_value)
  ]
  event_plot <- merge(event_table, pre_dt, by = c("outcome", "exposure_id", "sample_id"), all.x = TRUE)
  event_plot <- event_plot[exposure_id == "direct_loss_2020"]
  event_plot[, facet_label := paste0(outcome_label, "\npre p = ", fmt_p_plain(pretrend_p_value))]
  event_plot <- add_reference_rows(event_plot)
  event_plot[, facet_label := factor(facet_label, levels = unique(facet_label))]

  p_event <- ggplot2::ggplot(event_plot, ggplot2::aes(x = event_year, y = estimate)) +
    ggplot2::annotate("rect", xmin = 2020.5, xmax = Inf, ymin = -Inf, ymax = Inf, fill = "#f3f4f6", alpha = 0.8) +
    ggplot2::geom_hline(yintercept = 0, color = "#111827", linewidth = 0.35) +
    ggplot2::geom_vline(xintercept = 2020, color = "#6b7280", linewidth = 0.35, linetype = "dashed") +
    ggplot2::geom_linerange(ggplot2::aes(ymin = conf_low, ymax = conf_high), color = "#60a5fa", linewidth = 0.5, na.rm = TRUE) +
    ggplot2::geom_line(color = "#2563eb", linewidth = 0.7) +
    ggplot2::geom_point(color = "#1d4ed8", size = 1.8) +
    ggplot2::facet_wrap(~ facet_label, scales = "free_y", ncol = 1) +
    ggplot2::scale_x_continuous(breaks = sort(unique(event_plot$event_year))) +
    ggplot2::labs(
      title = "Event study with direct 2020 FORTASEG-loss exposure",
      subtitle = wrap_text("The omitted year is 2020, the last year in which FORTASEG was funded."),
      x = "Year",
      y = "Year x direct-loss exposure coefficient",
      caption = wrap_text("Bars show 95% confidence intervals. The shaded region marks the period after FORTASEG disappeared. Leads are pre-abolition, not pre-program.")
    ) +
    theme_main_models(base_size = 10)
  figures[[length(figures) + 1]] <- save_plot(p_event, "main_event_study", width = 10.5, height = 8)
}

if (nrow(extensive)) {
  extensive_plot <- data.table::copy(extensive)
  extensive_plot[, component_label := factor(
    component_label,
    levels = c("2020 recipient at mean positive loss", "Additional pp. of loss among 2020 recipients")
  )]
  p_extensive <- ggplot2::ggplot(
    extensive_plot,
    ggplot2::aes(x = component_label, y = estimate, ymin = conf_low, ymax = conf_high)
  ) +
    ggplot2::geom_hline(yintercept = 0, color = "#111827", linewidth = 0.35) +
    ggplot2::geom_pointrange(color = "#7c3aed", linewidth = 0.55) +
    ggplot2::coord_flip() +
    ggplot2::facet_wrap(~ outcome_label, scales = "free_x", ncol = 1) +
    ggplot2::labs(
      title = "Extensive and intensive exposure margins",
      subtitle = wrap_text("This decomposition separates losing any active 2020 FORTASEG allocation from larger losses among 2020 recipients."),
      x = NULL,
      y = "Post-2021 coefficient",
      caption = wrap_text("The intensive exposure is centered among 2020 recipients, so the recipient coefficient is evaluated at the mean positive direct loss.")
    ) +
    theme_main_models(base_size = 10)
  figures[[length(figures) + 1]] <- save_plot(p_extensive, "main_extensive_intensive_coefficients", width = 10.5, height = 6.8)

  lines <- c(
    "\\begin{table}[H]",
    "\\centering",
    "\\caption{Extensive and intensive margins of direct 2020 FORTASEG loss}",
    "\\label{tab:extensive-intensive-results}",
    "\\small",
    "\\begin{tabular}{>{\\raggedright\\arraybackslash}p{1.95in}>{\\raggedright\\arraybackslash}p{1.95in}rrrr}",
    "\\toprule",
    "Outcome & Component & Est. & SE & \\(p\\)-value & Obs. \\\\",
    "\\midrule",
    paste0(
      escape_latex(extensive$outcome_label), " & ",
      escape_latex(extensive$component_label), " & ",
      fmt_num(extensive$estimate), " & ",
      fmt_num(extensive$std_error), " & ",
      fmt_latex_p(extensive$p_value), " & ",
      fmt_int(extensive$nobs), " \\\\"
    ),
    "\\bottomrule",
    "\\end{tabular}",
    "\\vspace{0.35em}",
    "\\begin{minipage}{0.96\\textwidth}",
    "\\footnotesize",
    "Notes: Models include Post-2021 interacted with an indicator for being a 2020 FORTASEG recipient and Post-2021 interacted with direct-loss exposure centered among 2020 recipients. The omitted group is never-recipient municipalities. Municipality and state-year fixed effects are included; standard errors are clustered by municipality.",
    "\\end{minipage}",
    "\\end{table}"
  )
  write_latex(lines, "extensive_intensive_results.tex")
}

if (nrow(pass_through)) {
  pass_plot <- data.table::copy(pass_through)
  pass_plot[, outcome_short := pass_outcome_short[outcome]]
  pass_plot[is.na(outcome_short), outcome_short := outcome_label]
  pass_plot[, outcome_label_plot := factor(
    outcome_short,
    levels = rev(unname(pass_outcome_short[pass_outcome_order[pass_outcome_order %in% outcome]]))
  )]
  p_pass <- ggplot2::ggplot(
    pass_plot,
    ggplot2::aes(y = outcome_label_plot, x = estimate)
  ) +
    ggplot2::geom_vline(xintercept = 0, color = "#111827", linewidth = 0.35) +
    ggplot2::geom_segment(
      ggplot2::aes(x = conf_low, xend = conf_high, yend = outcome_label_plot),
      color = "#0f766e",
      linewidth = 0.6
    ) +
    ggplot2::geom_point(color = "#115e59", size = 2.3) +
    ggplot2::labs(
      title = "Fiscal pass-through and substitution margins",
      subtitle = wrap_text("Coefficients are pesos of post-2021 fiscal outcome per capita per peso of 2020 FORTASEG allocation per capita."),
      x = "Pesos per peso of 2020 FORTASEG",
      y = NULL,
      caption = wrap_text("FORTAMUN and other revenue categories are outcomes, not controls. The allocation-net security measure is diagnostic and is not a complete measure of own-source municipal effort.")
    ) +
    theme_main_models(base_size = 10)
  figures[[length(figures) + 1]] <- save_plot(p_pass, "main_pass_through_did_coefficients", width = 10.2, height = 6.8)

  pass_pre <- pass_through_tests[test == "pretrend_joint", .(outcome, exposure_id, sample_id, pretrend_p_value = p_value)]
  pass_table <- merge(pass_through, pass_pre, by = c("outcome", "exposure_id", "sample_id"), all.x = TRUE)
  pass_table[, outcome_short := pass_outcome_short[outcome]]
  pass_table[is.na(outcome_short), outcome_short := outcome_label]
  pass_table[, outcome_order := match(outcome, pass_outcome_order)]
  data.table::setorder(pass_table, outcome_order)
  lines <- c(
    "\\begin{table}[H]",
    "\\centering",
    "\\caption{Fiscal pass-through and substitution margins}",
    "\\label{tab:pass-through-results}",
    "\\scriptsize",
    "\\setlength{\\tabcolsep}{3pt}",
    "\\begin{tabular}{>{\\raggedright\\arraybackslash}p{2.25in}rrrrr}",
    "\\toprule",
    "Outcome & Est. & SE & \\(p\\)-value & Pre-trend \\(p\\) & Obs. \\\\",
    "\\midrule",
    paste0(
      escape_latex(pass_table$outcome_short), " & ",
      fmt_num(pass_table$estimate), " & ",
      fmt_num(pass_table$std_error), " & ",
      fmt_latex_p(pass_table$p_value), " & ",
      fmt_latex_p(pass_table$pretrend_p_value), " & ",
      fmt_int(pass_table$nobs), " \\\\"
    ),
    "\\bottomrule",
    "\\end{tabular}",
    "\\vspace{0.35em}",
    "\\begin{minipage}{0.96\\textwidth}",
    "\\footnotesize",
    "Notes: The exposure is the 2020 FORTASEG allocation per capita in 2020 pesos. Outcomes are per-capita fiscal variables in 2020 pesos. FORTAMUN, revenues, and federal transfers are treated as outcomes to diagnose possible substitution or broader fiscal adjustment, not as controls. The allocation-net security outcome subtracts the annual FORTASEG allocation from gross public-security spending; it is diagnostic because the current data do not trace all financing sources, matching contributions, or expenditure execution. Municipality and state-year fixed effects are included; standard errors are clustered by municipality.",
    "\\end{minipage}",
    "\\end{table}"
  )
  write_latex(lines, "pass_through_results.tex")
}

if (nrow(pass_through_event)) {
  pass_pre <- pass_through_tests[test == "pretrend_joint", .(outcome, exposure_id, sample_id, pretrend_p_value = p_value)]
  pass_event_plot <- merge(pass_through_event, pass_pre, by = c("outcome", "exposure_id", "sample_id"), all.x = TRUE)
  pass_event_plot[, outcome_short := pass_outcome_short[outcome]]
  pass_event_plot[is.na(outcome_short), outcome_short := outcome_label]
  pass_event_plot[, facet_label := paste0(outcome_short, "\npre p = ", fmt_p_plain(pretrend_p_value))]
  pass_event_order <- paste0(
    unname(pass_outcome_short[pass_outcome_order[pass_outcome_order %in% pass_event_plot$outcome]]),
    "\npre p = ",
    fmt_p_plain(pass_pre[match(pass_outcome_order[pass_outcome_order %in% pass_event_plot$outcome], outcome), pretrend_p_value])
  )
  pass_event_plot[, facet_label := factor(facet_label, levels = pass_event_order)]
  pass_event_plot <- add_reference_rows(pass_event_plot)
  p_pass_event <- ggplot2::ggplot(pass_event_plot, ggplot2::aes(x = event_year, y = estimate)) +
    ggplot2::annotate("rect", xmin = 2020.5, xmax = Inf, ymin = -Inf, ymax = Inf, fill = "#f3f4f6", alpha = 0.8) +
    ggplot2::geom_hline(yintercept = 0, color = "#111827", linewidth = 0.35) +
    ggplot2::geom_vline(xintercept = 2020, color = "#6b7280", linewidth = 0.35, linetype = "dashed") +
    ggplot2::geom_linerange(ggplot2::aes(ymin = conf_low, ymax = conf_high), color = "#5eead4", linewidth = 0.5, na.rm = TRUE) +
    ggplot2::geom_line(color = "#0f766e", linewidth = 0.7) +
    ggplot2::geom_point(color = "#115e59", size = 1.8) +
    ggplot2::facet_wrap(~ facet_label, scales = "free_y", ncol = 1) +
    ggplot2::scale_x_continuous(breaks = sort(unique(pass_event_plot$event_year))) +
    ggplot2::labs(
      title = "Fiscal pass-through event study",
      subtitle = wrap_text("Coefficients are pesos of fiscal outcome per capita per peso of 2020 FORTASEG per capita."),
      x = "Year",
      y = "Year x 2020 FORTASEG per capita coefficient",
      caption = wrap_text("Bars show 95% confidence intervals. The shaded region marks the period after FORTASEG disappeared.")
    ) +
    theme_main_models(base_size = 10)
  figures[[length(figures) + 1]] <- save_plot(p_pass_event, "main_pass_through_event_study", width = 10.5, height = 12)
}

if (nrow(ppml)) {
  lines <- c(
    "\\begin{table}[H]",
    "\\centering",
    "\\caption{PPML model for recorded retail-drug offenses}",
    "\\label{tab:main-ppml-narcomenudeo}",
    "\\small",
    "\\begin{tabular}{lrrrrr}",
    "\\toprule",
    "Outcome & Log slope & SE & IRR & \\(p\\)-value & Obs. \\\\",
    "\\midrule",
    paste0(
      "Recorded retail-drug counts & ",
      fmt_num(ppml$estimate), " & ",
      fmt_num(ppml$std_error), " & ",
      fmt_num(ppml$incidence_rate_ratio), " & ",
      fmt_latex_p(ppml$p_value), " & ",
      fmt_int(ppml$nobs), " \\\\"
    ),
    "\\bottomrule",
    "\\end{tabular}",
    "\\vspace{0.35em}",
    "\\begin{minipage}{0.96\\textwidth}",
    "\\footnotesize",
    "Notes: The PPML model uses the count of recorded retail-drug offenses and includes log population as an offset, municipality fixed effects, and state-year fixed effects. The coefficient is the log change associated with a one percentage point increase in direct 2020 FORTASEG-loss exposure after 2021.",
    "\\end{minipage}",
    "\\end{table}"
  )
  write_latex(lines, "main_ppml_narcomenudeo.tex")
}

if (nrow(crime_family)) {
  crime_plot <- data.table::copy(crime_family)
  crime_plot <- crime_plot[is.finite(estimate_std) & is.finite(conf_low_std) & is.finite(conf_high_std)]
  family_labels <- c(
    lethal_violence = "Lethal violence",
    reported_crime = "Reported crime",
    property_crime = "Property crime",
    enforcement_sensitive = "Enforcement-sensitive",
    all_recorded_crime = "All recorded crime"
  )
  family_colors <- c(
    "Lethal violence" = "#7f1d1d",
    "Reported crime" = "#92400e",
    "Property crime" = "#1d4ed8",
    "Enforcement-sensitive" = "#166534",
    "All recorded crime" = "#4b5563"
  )
  crime_plot[, family_label := family_labels[outcome_family]]
  crime_plot[is.na(family_label), family_label := outcome_family]
  crime_plot[, outcome_label_plot := factor(outcome_label, levels = rev(outcome_label[order(estimate_std)]))]
  crime_plot[, adjusted_label := data.table::fifelse(
    !is.na(p_value_bh) & p_value_bh < 0.05,
    "BH q < 0.05",
    "BH q >= 0.05"
  )]
  p_crime_family <- ggplot2::ggplot(
    crime_plot,
    ggplot2::aes(y = outcome_label_plot, x = estimate_std, color = family_label, shape = adjusted_label)
  ) +
    ggplot2::geom_vline(xintercept = 0, color = "#111827", linewidth = 0.35) +
    ggplot2::geom_segment(
      ggplot2::aes(x = conf_low_std, xend = conf_high_std, yend = outcome_label_plot),
      linewidth = 0.6
    ) +
    ggplot2::geom_point(size = 2.4) +
    ggplot2::scale_color_manual(values = family_colors) +
    ggplot2::scale_shape_manual(values = c("BH q < 0.05" = 16, "BH q >= 0.05" = 1)) +
    ggplot2::guides(
      color = ggplot2::guide_legend(nrow = 2, byrow = TRUE),
      shape = ggplot2::guide_legend(nrow = 1, byrow = TRUE)
    ) +
    ggplot2::labs(
      title = "Recorded-crime outcome family",
      subtitle = wrap_text("Standardized DID coefficients use the preferred direct 2020 FORTASEG-loss exposure and the direct-loss sample."),
      x = "Coefficient per percentage point of direct loss, scaled by pre-2021 outcome SD",
      y = NULL,
      caption = wrap_text("Bars show conventional 95% confidence intervals with municipality-clustered standard errors. Shape indicates whether the coefficient survives Benjamini-Hochberg adjustment within this displayed outcome family.")
    ) +
    theme_main_models(base_size = 10) +
    ggplot2::theme(legend.box = "vertical")
  figures[[length(figures) + 1]] <- save_plot(p_crime_family, "main_crime_family_forest", width = 11, height = 7.1)

  crime_table <- data.table::copy(crime_family)
  family_order <- c("lethal_violence", "property_crime", "reported_crime", "enforcement_sensitive", "all_recorded_crime")
  crime_table[, family_order := match(outcome_family, family_order)]
  crime_table <- crime_table[order(family_order, outcome_label)]
  crime_table[, family_label := family_labels[outcome_family]]
  crime_table[is.na(family_label), family_label := outcome_family]
  lines <- c(
    "\\begin{table}[H]",
    "\\centering",
    "\\caption{Recorded-crime outcome family using direct 2020 FORTASEG loss}",
    "\\label{tab:crime-family-results}",
    "\\small",
    "\\setlength{\\tabcolsep}{3.2pt}",
    "\\begin{tabular}{>{\\raggedright\\arraybackslash}p{1.55in}>{\\raggedright\\arraybackslash}p{1.15in}rrrrr}",
    "\\toprule",
    "Outcome & Family & Est. & Std. est. & \\(p\\) & BH \\(q\\) & Pre-trend \\(p\\) \\\\",
    "\\midrule",
    paste0(
      escape_latex(crime_table$outcome_label), " & ",
      escape_latex(crime_table$family_label), " & ",
      fmt_num(crime_table$estimate), " & ",
      fmt_num(crime_table$estimate_std), " & ",
      fmt_latex_p(crime_table$p_value), " & ",
      fmt_latex_p(crime_table$p_value_bh), " & ",
      fmt_latex_p(crime_table$pretrend_p_value), " \\\\"
    ),
    "\\bottomrule",
    "\\end{tabular}",
    "\\vspace{0.35em}",
    "\\begin{minipage}{0.96\\textwidth}",
    "\\footnotesize",
    "Notes: Each row estimates the preferred direct-loss DID for one recorded-crime outcome rate per 100,000 residents. The standardized estimate divides the raw coefficient by the pre-2021 standard deviation of the outcome in the direct-loss sample. BH \\(q\\)-values apply the Benjamini-Hochberg adjustment across the displayed crime-family outcomes. Business robbery records were attempted but are not displayed because the current panel variable is constant and cannot be estimated with fixed effects. All models include municipality and state-year fixed effects with municipality-clustered standard errors.",
    "\\end{minipage}",
    "\\end{table}"
  )
  write_latex(lines, "main_crime_family_results.tex")
}

if (nrow(exposure_manifest)) {
  exposure_manifest[, group_label := group_labels[fortaseg_recipient_history_group]]
  exposure_manifest[is.na(group_label), group_label := fortaseg_recipient_history_group]
  lines <- c(
    "\\begin{table}[H]",
    "\\centering",
    "\\caption{Recipient-history groups and exposure support}",
    "\\label{tab:recipient-history}",
    "\\scriptsize",
    "\\setlength{\\tabcolsep}{2.8pt}",
    "\\begin{tabular}{lrrrrrr}",
    "\\toprule",
    "Group & Munis. & Mean loss & Median loss & Fed. pc & Fed.+match pc & Hist. reliance \\\\",
    "\\midrule",
    paste0(
      escape_latex(exposure_manifest$group_label), " & ",
      fmt_int(exposure_manifest$municipalities), " & ",
      fmt_num(exposure_manifest$mean_direct_loss_pct, 2), " & ",
      fmt_num(exposure_manifest$median_direct_loss_pct, 2), " & ",
      fmt_num(exposure_manifest$mean_2020_fortaseg_pc, 1), " & ",
      fmt_num(exposure_manifest$mean_2020_fortaseg_plus_required_match_pc, 1), " & ",
      fmt_num(exposure_manifest$mean_historical_reliance_pct, 2), " \\\\"
    ),
    "\\bottomrule",
    "\\end{tabular}",
    "\\vspace{0.35em}",
    "\\begin{minipage}{0.96\\textwidth}",
    "\\footnotesize",
    "Notes: Direct loss is the 2020 FORTASEG allocation divided by average 2017--2019 non-FORTASEG revenue, in percentage points. FORTASEG pc is the 2020 federal allocation per resident in 2020 pesos. FORTASEG+match pc adds the required 2020 coparticipation obligation derived from the 20 percent DOF rule; it is not observed paid or executed coparticipation. Historical reliance is the average annual FORTASEG-to-revenue ratio during 2016--2020.",
    "\\end{minipage}",
    "\\end{table}"
  )
  write_latex(lines, "recipient_history_exposure.tex")
}

figure_manifest <- if (length(figures)) {
  data.table::rbindlist(figures, fill = TRUE)
} else {
  data.table::data.table(figure = character(), png_path = character(), width = numeric(), height = numeric())
}

write_tabular(figure_manifest, "models/main_figure_manifest", csv = TRUE, parquet = TRUE)
write_build_manifest()
message("Main model figures complete.")
