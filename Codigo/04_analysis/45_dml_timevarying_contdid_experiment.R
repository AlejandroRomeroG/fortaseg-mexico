source(
  file.path("Codigo", "04_analysis", "44_timevarying_fortaseg_treatment.R"),
  encoding = "UTF-8"
)
load_required_packages(c(
  required_packages, "causalweight", "SuperLearner", "glmnet",
  "ranger", "np", "sandwich", "data.table"
))
setup_processed_dirs()

# Official implementation used by Haddad, Huber, Medina-Reyes, and Zhang:
# causalweight::didcontDMLpanel(). We call it separately by evaluation year
# and horizon so that every fitted sample contains exactly one row per
# municipality. This avoids the package's row-level cross-fitting leakage in
# stacked municipality-year data.

package_version <- as.character(utils::packageVersion("causalweight"))
if (utils::packageVersion("causalweight") < "1.1.5") {
  stop("causalweight >= 1.1.5 is required.", call. = FALSE)
}

finite_num <- function(x) is.finite(as.numeric(x))

treatment <- read_model_input("fortaseg_timevarying_treatment_panel.parquet")
data.table::setDT(treatment)
data.table::setorder(treatment, cvegeo, year)
targets <- data.table::fread(
  file.path(processed_dir, "models", "experimental_dml_timevarying_target_config.csv"),
  encoding = "UTF-8"
)
primary_target <- targets[role == "primary"]
if (nrow(primary_target) != 1L) stop("Expected exactly one primary treatment target.", call. = FALSE)
dcontrol <- as.numeric(primary_target$dcontrol)
dtreat <- as.numeric(primary_target$dtreat)

outcomes <- data.table::data.table(
  outcome_id = c("security_spending", "narcomenudeo", "homicide_occurrence"),
  outcome_label = c("Security spending", "Recorded retail-drug offenses", "Homicides"),
  outcome_col = c(
    "outcome_security_log",
    "outcome_narcomenudeo_rate",
    "outcome_homicide_rate"
  ),
  baseline_col = c(
    "baseline_security_log_2015",
    "baseline_narcomenudeo_rate_2015",
    "baseline_homicide_rate_2015"
  ),
  outcome_unit = c(
    "log-point change in real public-security spending per capita",
    "change in recorded offenses per 100,000 residents",
    "change in deaths per 100,000 residents"
  )
)

specs <- data.table::data.table(
  spec_id = c(
    "primary_lasso_bw05",
    "lasso_bw07",
    "lasso_bw10",
    "randomforest_bw07",
    "lasso_lognorm_bw05",
    "randomforest_kernelgps_bw07"
  ),
  spec_label = c(
    "Lasso GPS, bandwidth factor 0.5",
    "Lasso GPS, bandwidth factor 0.7",
    "Lasso GPS, bandwidth factor 1.0",
    "Random forest GPS, bandwidth factor 0.7",
    "Log-normal lasso GPS, bandwidth factor 0.5",
    "Random forest kernel-GPS, bandwidth factor 0.7"
  ),
  spec_role = c("primary", rep("sensitivity", 5)),
  MLmethod = c(
    "lasso", "lasso", "lasso", "randomforest", "lasso", "randomforest"
  ),
  psmethod = c(1L, 1L, 1L, 1L, 1L, 2L),
  bwfactor = c(0.5, 0.7, 1.0, 0.7, 0.5, 0.7),
  lognorm = c(FALSE, FALSE, FALSE, FALSE, TRUE, FALSE),
  folds = 2L,
  trim = 0.1
)

baseline_controls <- c(
  "log_population_2015",
  "marginalization_2015",
  "log_revenue_pc_2015"
)

build_model_sample <- function(dt, history_cols, baseline_outcome_col) {
  needed <- unique(c(
    "cvegeo", "cve_ent", "dose", "ydiff",
    history_cols, baseline_controls, baseline_outcome_col
  ))
  missing <- setdiff(needed, names(dt))
  if (length(missing)) stop("Missing estimation columns: ", paste(missing, collapse = ", "))
  sample <- data.table::copy(dt)
  sample <- sample[stats::complete.cases(sample[, ..needed])]
  numeric_needed <- setdiff(needed, c("cvegeo", "cve_ent"))
  for (v in numeric_needed) sample <- sample[finite_num(get(v))]
  sample <- sample[dose > 0]
  if (sample[, anyDuplicated(cvegeo)] > 0L) {
    stop("Each official DML fit must contain one row per municipality.", call. = FALSE)
  }

  rhs <- paste(
    c(history_cols, baseline_controls, baseline_outcome_col, "factor(cve_ent)"),
    collapse = " + "
  )
  mm <- stats::model.matrix(
    stats::as.formula(paste0("~ ", rhs)),
    data = as.data.frame(sample)
  )
  mm <- mm[, colnames(mm) != "(Intercept)", drop = FALSE]
  keep <- vapply(seq_len(ncol(mm)), function(j) {
    x <- mm[, j]
    all(finite_num(x)) && stats::sd(x) > 1e-12
  }, logical(1))
  mm <- mm[, keep, drop = FALSE]
  colnames(mm) <- make.names(colnames(mm), unique = TRUE)
  list(sample = sample, controls = as.data.frame(mm), control_names = colnames(mm))
}

kernel_metrics <- function(d, target, bw) {
  kw <- np::npksum(
    bws = bw,
    txdat = d,
    tydat = rep(1, length(d)),
    exdat = target,
    return.kernel.weights = TRUE,
    ckertype = "epanechnikov",
    ckerorder = 2
  )$kw
  kw <- as.numeric(kw)
  if (!length(kw) || !finite_num(sum(kw)) || sum(kw) <= 0) {
    return(list(support_n = 0L, ess = 0, max_share = NA_real_))
  }
  w <- kw / sum(kw)
  list(
    # np standardizes its compact Epanechnikov kernel; its support is not
    # |D-target| <= bw. Count the weights actually used by np instead.
    support_n = sum(finite_num(kw) & abs(kw) > sqrt(.Machine$double.eps)),
    ess = 1 / sum(w^2),
    max_share = max(w)
  )
}

final_score_weight_metrics <- function(d, pscores, bw) {
  empty <- list(
    ess_treated = NA_real_, ess_control = NA_real_,
    max_share_treated = NA_real_, max_share_control = NA_real_
  )
  if (!length(d) || !is.matrix(pscores) || nrow(pscores) != length(d) ||
      ncol(pscores) < 2L || any(!finite_num(pscores)) || any(pscores <= 0)) {
    return(empty)
  }
  kernel_at <- function(target) {
    as.numeric(np::npksum(
      bws = bw,
      txdat = d,
      tydat = rep(1, length(d)),
      exdat = target,
      return.kernel.weights = TRUE,
      ckertype = "epanechnikov",
      ckerorder = 2
    )$kw)
  }
  kw_treated <- kernel_at(dtreat)
  kw_control <- kernel_at(dcontrol)
  raw_treated <- kw_treated
  raw_control <- kw_control * pscores[, 1] / pscores[, 2]
  if (sum(raw_treated) <= 0 || sum(raw_control) <= 0 ||
      any(!finite_num(raw_treated)) || any(!finite_num(raw_control))) {
    return(empty)
  }
  w_treated <- raw_treated / sum(raw_treated)
  w_control <- raw_control / sum(raw_control)
  list(
    ess_treated = 1 / sum(w_treated^2),
    ess_control = 1 / sum(w_control^2),
    max_share_treated = max(w_treated),
    max_share_control = max(w_control)
  )
}

run_official_fit <- function(dt, history_cols, outcome_row, spec_row, design_meta) {
  built <- build_model_sample(dt, history_cols, outcome_row$baseline_col)
  sample <- built$sample
  controls <- built$controls
  n <- nrow(sample)

  base_audit <- data.table::data.table(
    design_id = design_meta$design_id,
    design_label = design_meta$design_label,
    effect_role = design_meta$effect_role,
    treatment_year = design_meta$treatment_year,
    outcome_year = design_meta$outcome_year,
    reference_year = design_meta$reference_year,
    horizon = design_meta$horizon,
    outcome_id = outcome_row$outcome_id,
    outcome_label = outcome_row$outcome_label,
    outcome_unit = outcome_row$outcome_unit,
    spec_id = spec_row$spec_id,
    spec_label = spec_row$spec_label,
    spec_role = spec_row$spec_role,
    MLmethod = spec_row$MLmethod,
    psmethod = spec_row$psmethod,
    bwfactor = spec_row$bwfactor,
    lognorm = spec_row$lognorm,
    folds = spec_row$folds,
    trim_threshold = spec_row$trim,
    dcontrol = dcontrol,
    dtreat = dtreat,
    dose_gap = dtreat - dcontrol,
    nobs = n,
    municipalities = data.table::uniqueN(sample$cvegeo),
    states = data.table::uniqueN(sample$cve_ent),
    controls_n = ncol(controls),
    controls_used = paste(built$control_names, collapse = " | ")
  )

  if (n < 100L || ncol(controls) == 0L) {
    base_audit[, status := "skipped_small_or_empty_model"]
    return(list(
      result = data.table::data.table(),
      audit = base_audit,
      warnings = data.table::data.table(),
      errors = data.table::data.table(
        design_id = design_meta$design_id,
        outcome_id = outcome_row$outcome_id,
        outcome_year = design_meta$outcome_year,
        spec_id = spec_row$spec_id,
        error = "Fewer than 100 observations or no varying controls."
      ),
      rows = data.table::data.table()
    ))
  }

  dose <- as.numeric(sample$dose)
  ydiff <- as.numeric(sample$ydiff)
  bw <- stats::sd(dose) * 2.34 / (n^0.25) * spec_row$bwfactor
  km_control <- kernel_metrics(dose, dcontrol, bw)
  km_treat <- kernel_metrics(dose, dtreat, bw)

  warning_messages <- character()
  fit <- withCallingHandlers(
    tryCatch(
      causalweight::didcontDMLpanel(
        ydiff = ydiff,
        d = dose,
        t = rep(1, n),
        dtreat = dtreat,
        dcontrol = dcontrol,
        t1 = 1,
        controls = controls,
        MLmethod = spec_row$MLmethod,
        psmethod = spec_row$psmethod,
        trim = spec_row$trim,
        lognorm = spec_row$lognorm,
        bw = NULL,
        bwfactor = spec_row$bwfactor,
        cluster = NULL,
        k = spec_row$folds
      ),
      error = function(e) e
    ),
    warning = function(w) {
      warning_messages <<- c(warning_messages, conditionMessage(w))
      invokeRestart("muffleWarning")
    }
  )

  base_audit[, c(
    "bandwidth", "kernel_support_control", "kernel_support_treated",
    "kernel_ess_control", "kernel_ess_treated",
    "kernel_max_share_control", "kernel_max_share_treated"
  ) := list(
    bw, km_control$support_n, km_treat$support_n,
    km_control$ess, km_treat$ess,
    km_control$max_share, km_treat$max_share
  )]

  warning_table <- if (length(warning_messages)) {
    data.table::data.table(
      design_id = design_meta$design_id,
      outcome_id = outcome_row$outcome_id,
      outcome_year = design_meta$outcome_year,
      spec_id = spec_row$spec_id,
      warning = unique(warning_messages)
    )
  } else {
    data.table::data.table()
  }

  if (inherits(fit, "error")) {
    base_audit[, status := "error"]
    return(list(
      result = data.table::data.table(),
      audit = base_audit,
      warnings = warning_table,
      errors = data.table::data.table(
        design_id = design_meta$design_id,
        outcome_id = outcome_row$outcome_id,
        outcome_year = design_meta$outcome_year,
        spec_id = spec_row$spec_id,
        error = conditionMessage(fit)
      ),
      rows = data.table::data.table()
    ))
  }

  estimate <- as.numeric(fit$ATET)
  se <- as.numeric(fit$se)
  pscores <- as.matrix(fit$pscores)
  outpred <- as.numeric(fit$outcomepred)
  ntrimmed <- as.integer(fit$ntrimmed)
  final_weights <- final_score_weight_metrics(as.numeric(fit$treat), pscores, bw)
  nonpositive_gps <- if (length(pscores)) sum(!finite_num(pscores) | pscores <= 0) else NA_integer_
  nuisance_degenerate <- any(grepl(
    "all.*coefficients.*zero|degenerate|failed",
    warning_messages,
    ignore.case = TRUE
  )) || (length(outpred) > 1L && stats::sd(outpred) < 1e-10)
  weak_support <- min(km_control$support_n, km_treat$support_n) < 30L ||
    min(km_control$ess, km_treat$ess) < 20 ||
    (!is.na(final_weights$ess_control) && final_weights$ess_control < 20) ||
    (!is.na(final_weights$ess_treated) && final_weights$ess_treated < 20) ||
    (!is.na(final_weights$max_share_control) && final_weights$max_share_control > 0.1) ||
    (!is.na(final_weights$max_share_treated) && final_weights$max_share_treated > 0.1)
  status <- if (
    !finite_num(estimate) || !finite_num(se) || se <= 0 ||
      (!is.na(nonpositive_gps) && nonpositive_gps > 0)
  ) {
    "invalid_output"
  } else if (length(warning_messages) || nuisance_degenerate || weak_support) {
    "estimated_with_warning"
  } else {
    "estimated"
  }

  result <- data.table::copy(base_audit)
  result[, c(
    "estimate", "std_error", "statistic", "p_value",
    "conf_low", "conf_high", "ntrimmed", "nobs_after_trim",
    "gps_min", "gps_max", "nonpositive_gps",
    "final_weight_ess_treated", "final_weight_ess_control",
    "final_weight_max_share_treated", "final_weight_max_share_control",
    "outcome_prediction_sd", "nuisance_degenerate", "weak_support",
    "status"
  ) := list(
    estimate,
    se,
    estimate / se,
    as.numeric(fit$pval),
    estimate - 1.96 * se,
    estimate + 1.96 * se,
    ntrimmed,
    nrow(pscores),
    if (length(pscores)) min(pscores, na.rm = TRUE) else NA_real_,
    if (length(pscores)) max(pscores, na.rm = TRUE) else NA_real_,
    nonpositive_gps,
    final_weights$ess_treated,
    final_weights$ess_control,
    final_weights$max_share_treated,
    final_weights$max_share_control,
    if (length(outpred) > 1L) stats::sd(outpred) else NA_real_,
    nuisance_degenerate,
    weak_support,
    status
  )]

  base_audit[, c(
    "ntrimmed", "nobs_after_trim", "gps_min", "gps_max",
    "nonpositive_gps",
    "final_weight_ess_treated", "final_weight_ess_control",
    "final_weight_max_share_treated", "final_weight_max_share_control",
    "outcome_prediction_sd",
    "nuisance_degenerate", "weak_support", "status"
  ) := list(
    ntrimmed,
    nrow(pscores),
    if (length(pscores)) min(pscores, na.rm = TRUE) else NA_real_,
    if (length(pscores)) max(pscores, na.rm = TRUE) else NA_real_,
    nonpositive_gps,
    final_weights$ess_treated,
    final_weights$ess_control,
    final_weights$max_share_treated,
    final_weights$max_share_control,
    if (length(outpred) > 1L) stats::sd(outpred) else NA_real_,
    nuisance_degenerate,
    weak_support,
    status
  )]

  row_output <- if (spec_row$spec_role == "primary") {
    sample[, .(
      design_id = design_meta$design_id,
      effect_role = design_meta$effect_role,
      treatment_year = design_meta$treatment_year,
      outcome_year = design_meta$outcome_year,
      reference_year = design_meta$reference_year,
      horizon = design_meta$horizon,
      outcome_id = outcome_row$outcome_id,
      cvegeo,
      cve_ent,
      dose,
      ydiff
    )]
  } else {
    data.table::data.table()
  }

  list(
    result = result,
    audit = base_audit,
    warnings = warning_table,
    errors = data.table::data.table(),
    rows = row_output
  )
}

for (j in seq_len(nrow(outcomes))) {
  col <- outcomes$outcome_col[j]
  treatment[, paste0(col, "_lag1") := data.table::shift(get(col), 1), by = cvegeo]
}

runs <- list()

# Contemporaneous positive-dose contrasts while FORTASEG operated.
for (eval_year in 2018:2020) {
  history_n <- eval_year - 2016L
  history_cols <- paste0("active_fortaseg_pc2015_lag", seq_len(history_n))
  for (oi in seq_len(nrow(outcomes))) {
    outcome_row <- outcomes[oi]
    outcome_col <- outcome_row$outcome_col
    sample <- data.table::copy(treatment[year == eval_year])
    sample[, c("dose", "ydiff") := list(
      active_fortaseg_pc2015,
      get(outcome_col) - get(paste0(outcome_col, "_lag1"))
    )]
    meta <- list(
      design_id = "contemporaneous_active_dose",
      design_label = "Contemporaneous annual FORTASEG dose",
      effect_role = "positive-dose ATET while program operated",
      treatment_year = eval_year,
      outcome_year = eval_year,
      reference_year = eval_year - 1L,
      horizon = 0L
    )
    for (si in seq_len(nrow(specs))) {
      message(
        "DML contemporaneous ", eval_year, " / ",
        outcome_row$outcome_id, " / ", specs$spec_id[si]
      )
      runs[[length(runs) + 1L]] <- run_official_fit(
        sample, history_cols, outcome_row, specs[si], meta
      )
    }
  }
}

# Diagnostics based on the future 2020 dose and dynamic effects of that dose.
# Pre-period diagnostics use adjacent changes and only the treatment history
# observed before each diagnostic outcome. They are not formal causal ATETs or
# a test of no anticipation. Equation (20) requires every post-2020 dynamic
# outcome to be differenced against 2019.
base_2020 <- data.table::copy(treatment[
  year == 2020L & active_fortaseg_pc2015 > 0
])
base_2020[, dose := active_fortaseg_pc2015]
history_2020 <- paste0("active_fortaseg_pc2015_lag", 1:4)

placebo_histories <- list(
  `2016` = character(),
  `2017` = "active_fortaseg_pc2015_lag4",
  `2018` = c("active_fortaseg_pc2015_lag4", "active_fortaseg_pc2015_lag3")
)
for (outcome_year in 2016:2018) {
  for (oi in seq_len(nrow(outcomes))) {
    outcome_row <- outcomes[oi]
    outcome_col <- outcome_row$outcome_col
    y_ref <- treatment[
      year == outcome_year - 1L,
      .(cvegeo, y_reference = get(outcome_col))
    ]
    y_eval <- treatment[year == outcome_year, .(cvegeo, y_evaluation = get(outcome_col))]
    sample <- merge(base_2020, y_ref, by = "cvegeo", all = FALSE)
    sample <- merge(sample, y_eval, by = "cvegeo", all = FALSE)
    sample[, ydiff := y_evaluation - y_reference]
    meta <- list(
      design_id = "placebo_future_2020_dose",
      design_label = "Adjacent pre-period diagnostic using the future 2020 dose",
      effect_role = paste0(
        "dose-selection diagnostic with treatment history observed before ",
        outcome_year, "; not a formal causal estimand or no-anticipation test"
      ),
      treatment_year = 2020L,
      outcome_year = outcome_year,
      reference_year = outcome_year - 1L,
      horizon = outcome_year - 2020L
    )
    for (si in seq_len(nrow(specs))) {
      message(
        "DML future-2020-dose diagnostic year ", outcome_year, " / ",
        outcome_row$outcome_id, " / ", specs$spec_id[si]
      )
      runs[[length(runs) + 1L]] <- run_official_fit(
        sample, placebo_histories[[as.character(outcome_year)]],
        outcome_row, specs[si], meta
      )
    }
  }
}

for (outcome_year in 2021:2024) {
  for (oi in seq_len(nrow(outcomes))) {
    outcome_row <- outcomes[oi]
    outcome_col <- outcome_row$outcome_col
    y_ref <- treatment[year == 2019L, .(cvegeo, y_reference = get(outcome_col))]
    y_eval <- treatment[year == outcome_year, .(cvegeo, y_evaluation = get(outcome_col))]
    sample <- merge(base_2020, y_ref, by = "cvegeo", all = FALSE)
    sample <- merge(sample, y_eval, by = "cvegeo", all = FALSE)
    sample[, ydiff := y_evaluation - y_reference]
    meta <- list(
      design_id = "dynamic_2020_dose",
      design_label = "Dynamic effect of the 2020 FORTASEG dose",
      effect_role = "lagged positive-dose ATET; not an abolition-versus-zero effect",
      treatment_year = 2020L,
      outcome_year = outcome_year,
      reference_year = 2019L,
      horizon = outcome_year - 2020L
    )
    for (si in seq_len(nrow(specs))) {
      message(
        "DML 2020-dose year ", outcome_year, " / ",
        outcome_row$outcome_id, " / ", specs$spec_id[si]
      )
      runs[[length(runs) + 1L]] <- run_official_fit(
        sample, history_2020, outcome_row, specs[si], meta
      )
    }
  }
}

results <- data.table::rbindlist(lapply(runs, function(x) x$result), fill = TRUE)
samples <- data.table::rbindlist(lapply(runs, function(x) x$audit), fill = TRUE)
warnings <- data.table::rbindlist(lapply(runs, function(x) x$warnings), fill = TRUE)
errors <- data.table::rbindlist(lapply(runs, function(x) x$errors), fill = TRUE)

# Keep output schemas stable even when every fit is warning/error free.  Arrow
# cannot serialize a data.table with zero columns.
if (ncol(warnings) == 0L) {
  warnings <- data.table::data.table(
    design_id = character(), outcome_id = character(), outcome_year = integer(),
    spec_id = character(), warning = character()
  )
}
if (ncol(errors) == 0L) {
  errors <- data.table::data.table(
    design_id = character(), outcome_id = character(), outcome_year = integer(),
    spec_id = character(), error = character()
  )
}
estimation_rows <- data.table::rbindlist(lapply(runs, function(x) x$rows), fill = TRUE)

if (nrow(results)) {
  results[, inference_family := data.table::fcase(
    design_id == "contemporaneous_active_dose",
    "contemporaneous_2018_2020",
    design_id == "placebo_future_2020_dose",
    "preperiod_diagnostic_2016_2018",
    design_id == "dynamic_2020_dose",
    "dynamic_2020_2024",
    default = "other"
  )]
  # The inferential family spans every reported outcome-year cell.  Splitting
  # by outcome would under-correct after inspecting three outcome families.
  results[, p_value_holm := stats::p.adjust(p_value, method = "holm"),
          by = .(spec_id, inference_family)]
}

stability <- if (nrow(results)) {
  results[, .(
    specs_estimated = .N,
    primary_estimate = estimate[spec_role == "primary"][1],
    primary_se = std_error[spec_role == "primary"][1],
    primary_p_value = p_value[spec_role == "primary"][1],
    primary_p_holm = p_value_holm[spec_role == "primary"][1],
    estimate_min = min(estimate),
    estimate_max = max(estimate),
    sign_agreement = data.table::uniqueN(sign(estimate)) == 1L,
    all_ci_include_zero = all(conf_low <= 0 & conf_high >= 0),
    specifications_with_warning = sum(status != "estimated"),
    any_nuisance_degenerate = any(nuisance_degenerate),
    minimum_kernel_ess = min(kernel_ess_control, kernel_ess_treated)
  ), by = .(
    design_id, effect_role, treatment_year, outcome_year,
    reference_year, horizon, outcome_id, outcome_label, outcome_unit
  )]
} else {
  data.table::data.table()
}

event_series <- results[
  spec_role == "primary" &
    design_id %in% c("placebo_future_2020_dose", "dynamic_2020_dose")
]
event_zero <- data.table::copy(results[
  spec_role == "primary" &
    design_id == "contemporaneous_active_dose" &
    outcome_year == 2020L
])
event_zero[, c("design_id", "design_label", "effect_role") := list(
  "contemporaneous_2020_bridge",
  "Contemporaneous 2020 dose effect shown at dynamic horizon zero",
  "contemporaneous positive-dose ATET; not duplicated in the dynamic family"
)]
reference_rows <- data.table::rbindlist(lapply(seq_len(nrow(outcomes)), function(i) {
  data.table::data.table(
    design_id = "reference_2019",
    design_label = "Reference year",
    effect_role = "normalization",
    treatment_year = 2020L,
    outcome_year = 2019L,
    reference_year = 2019L,
    horizon = -1L,
    outcome_id = outcomes$outcome_id[i],
    outcome_label = outcomes$outcome_label[i],
    outcome_unit = outcomes$outcome_unit[i],
    spec_id = "primary_lasso_bw05",
    spec_label = "Reference",
    spec_role = "primary",
    dcontrol = dcontrol,
    dtreat = dtreat,
    dose_gap = dtreat - dcontrol,
    estimate = 0,
    std_error = 0,
    conf_low = 0,
    conf_high = 0,
    p_value = NA_real_,
    p_value_holm = NA_real_,
    status = "reference"
  )
}), fill = TRUE)
event_series <- data.table::rbindlist(
  list(event_series, event_zero, reference_rows),
  fill = TRUE
)
data.table::setorder(event_series, outcome_id, outcome_year)

# Reproduce a seeded panel DGP from the paper's simulation logic.
set.seed(2026)
n_sim <- 2000L
p_sim <- 100L
x_sim <- matrix(stats::runif(n_sim * p_sim, 0, 2), nrow = n_sim, ncol = p_sim)
beta_sim <- 0.4 / (seq_len(p_sim)^2)
u_sim <- stats::runif(n_sim, 0, 2)
v_sim <- stats::runif(n_sim, 0, 2)
d_sim <- drop(x_sim %*% beta_sim + 0.5 * u_sim + v_sim)
y0_sim <- u_sim + stats::runif(n_sim, 0, 2)
y1_sim <- 1 + d_sim^2 + drop(x_sim %*% beta_sim) + u_sim +
  stats::runif(n_sim, 0, 2)
simulation_validation <- data.table::rbindlist(lapply(c(1.0, 0.7, 0.5), function(bf) {
  fit <- causalweight::didcontDMLpanel(
    ydiff = y1_sim - y0_sim,
    d = d_sim,
    t = rep(1, n_sim),
    dtreat = 3,
    dcontrol = 2,
    t1 = 1,
    controls = x_sim,
    MLmethod = "lasso",
    psmethod = 1,
    trim = 0.1,
    lognorm = FALSE,
    bw = NULL,
    bwfactor = bf,
    cluster = NULL,
    k = 2
  )
  data.table::data.table(
    dgp = "paper_style_panel_quadratic_effect",
    seed = 2026L,
    n = n_sim,
    controls = p_sim,
    true_atet = 5,
    bwfactor = bf,
    estimate = as.numeric(fit$ATET),
    std_error = as.numeric(fit$se),
    absolute_error = abs(as.numeric(fit$ATET) - 5),
    ntrimmed = as.integer(fit$ntrimmed)
  )
}))

support <- samples[spec_role == "primary", .(
  design_id, effect_role, treatment_year, outcome_year, reference_year,
  horizon, outcome_id, nobs, municipalities, states,
  dcontrol, dtreat, bandwidth,
  kernel_support_control, kernel_support_treated,
  kernel_ess_control, kernel_ess_treated,
  kernel_max_share_control, kernel_max_share_treated,
  final_weight_ess_control, final_weight_ess_treated,
  final_weight_max_share_control, final_weight_max_share_treated,
  ntrimmed, weak_support, status
)]

dose_rows <- treatment[
  year %in% 2018:2020 & active_fortaseg_pc2015 > 0,
  .(
    cvegeo, cve_ent, state_name, year,
    dose = active_fortaseg_pc2015,
    dose_revenue_sensitivity = active_fortaseg_rev2015_pct
  )
]

config <- data.table::data.table(
  setting = c(
    "paper_version", "paper_url", "official_package", "official_function",
    "causalweight_version", "primary_treatment", "primary_treatment_unit",
    "target_selection", "dcontrol", "dtreat", "primary_years",
    "dynamic_reference_year", "cross_fitting_unit", "folds",
    "primary_learner", "primary_bandwidth_factor", "trim",
    "zero_mass_policy", "preperiod_diagnostic", "weight_diagnostics",
    "multiplicity", "main_design_role"
  ),
  value = c(
    "arXiv v2, 2026-01-15",
    "https://arxiv.org/abs/2410.21105",
    "causalweight",
    "didcontDMLpanel",
    package_version,
    "annual real FORTASEG allocation / fixed 2015 population",
    "2020 pesos per 2015 resident",
    "pooled positive-dose q33 versus q67 in 2018-2020, before outcome estimation",
    format(dcontrol, digits = 16),
    format(dtreat, digits = 16),
    "2018-2020",
    "2019",
    "municipality: separate official fit per year/horizon",
    "2",
    "lasso",
    "0.5",
    "0.1",
    "positive-dose contrasts only; no kernel at the zero mass point",
    "adjacent annual outcome changes in 2016-2018 with only treatment history observed before each diagnostic year; not a formal causal estimand or no-anticipation test",
    "ESS and maximum share for raw target kernels and final treated/control score weights after trimming",
    "Holm within specification and contemporaneous/placebo/dynamic family, jointly across outcomes and evaluation years",
    "exploratory intensive-dose complement; does not replace abolition CGBS"
  )
)

write_tabular(results, "models/experimental_dml_timevarying_contdid_results")
write_tabular(samples, "models/experimental_dml_timevarying_contdid_samples")
write_tabular(warnings, "models/experimental_dml_timevarying_contdid_warnings")
write_tabular(errors, "models/experimental_dml_timevarying_contdid_errors")
write_tabular(
  estimation_rows,
  "models/experimental_dml_timevarying_contdid_estimation_rows",
  csv = TRUE,
  parquet = TRUE
)
write_tabular(stability, "models/experimental_dml_timevarying_contdid_stability")
write_tabular(event_series, "models/experimental_dml_timevarying_contdid_event_series")
write_tabular(simulation_validation, "models/experimental_dml_timevarying_simulation_validation")
write_tabular(support, "models/experimental_dml_timevarying_contdid_support")
write_tabular(dose_rows, "models/experimental_dml_timevarying_contdid_dose_rows")
write_tabular(config, "models/experimental_dml_timevarying_contdid_config")

message("Finished official pairwise DML time-varying continuous DiD experiment.")
