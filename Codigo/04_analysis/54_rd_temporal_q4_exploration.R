source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c(required_packages, "rdrobust", "fixest"))
if (!requireNamespace("fwildclusterboot", quietly = TRUE)) {
  stop("Package fwildclusterboot is required for the Q4 state bootstrap.", call. = FALSE)
}
setup_processed_dirs()

# Post-hoc follow-up to the frozen script-53 design. Q4 was not the primary
# window and these results must remain exploratory. The purpose is to decide
# whether the late negative pattern is an isolated data-mined coefficient or a
# stable candidate mechanism signal worth preregistering in new data.

monthly <- read_model_input("rd_temporal_2019_monthly_panel.parquet")
monthly[, `:=`(
  cvegeo = std_cvegeo_from_any(cvegeo),
  cve_ent = as.character(cve_ent),
  year = as.integer(year),
  month = as.integer(month),
  quarter = as.integer(quarter),
  population_rule_2018 = as.numeric(population_rule_2018),
  running_population = as.numeric(running_population),
  above_100k = as.integer(above_100k),
  inegi_homicide = as.numeric(inegi_homicide),
  sesnsp_homicide = as.numeric(sesnsp_homicide)
)]

quarterly <- monthly[, .(
  inegi_homicide = sum(inegi_homicide, na.rm = TRUE),
  sesnsp_homicide = if (sum(is.finite(sesnsp_homicide)) == 3L) {
    sum(sesnsp_homicide)
  } else {
    NA_real_
  },
  population_rule_2018 = first(population_rule_2018),
  running_population = first(running_population),
  above_100k = first(above_100k),
  cve_ent = first(cve_ent)
), by = .(cvegeo, year, quarter)]
quarterly[, `:=`(
  inegi_homicide_rate = inegi_homicide / population_rule_2018 * 100000,
  sesnsp_homicide_rate = sesnsp_homicide / population_rule_2018 * 100000
)]

outcome_meta <- data.table::data.table(
  outcome_id = c("inegi_homicide_occurrence", "sesnsp_intentional_homicide"),
  value_col = c("inegi_homicide_rate", "sesnsp_homicide_rate"),
  outcome_label = c(
    "INEGI homicide deaths by municipality of occurrence",
    "SESNSP recorded intentional homicide"
  )
)

finite_num <- function(x) is.finite(as.numeric(x))

base_design <- unique(quarterly[, .(
  cvegeo, cve_ent, population_rule_2018, running_population, above_100k
)])

get_quarter_value <- function(value_col, year_value, quarter_value, value_name) {
  y <- as.integer(year_value)
  q <- as.integer(quarter_value)
  out <- quarterly[year == y & quarter == q, .(
    cvegeo,
    value = as.numeric(get(value_col))
  )]
  data.table::setnames(out, "value", value_name)
  out
}

build_yoy <- function(meta, current_year, reference_year, quarter_value = 4L) {
  current <- get_quarter_value(meta$value_col, current_year, quarter_value, "value_current")
  reference <- get_quarter_value(meta$value_col, reference_year, quarter_value, "value_reference")
  out <- merge(base_design, current, by = "cvegeo", all.x = TRUE, sort = FALSE)
  out <- merge(out, reference, by = "cvegeo", all.x = TRUE, sort = FALSE)
  out[, `:=`(
    outcome_value = value_current - value_reference,
    outcome_id = meta$outcome_id,
    outcome_label = meta$outcome_label,
    contrast_id = paste0("q", quarter_value, "_", current_year, "_minus_", reference_year),
    contrast_type = "same_quarter_year_over_year_change",
    current_year = as.integer(current_year),
    reference_year = as.integer(reference_year),
    quarter = as.integer(quarter_value)
  )]
  out[]
}

build_2019_vs_premean <- function(meta, seasonal = FALSE) {
  years_pre <- 2016:2018
  values <- list(base_design)
  if (!seasonal) {
    for (y in c(years_pre, 2019L)) {
      values[[length(values) + 1L]] <- get_quarter_value(
        meta$value_col, y, 4L, paste0("y", y)
      )
    }
    out <- Reduce(
      function(x, y) merge(x, y, by = "cvegeo", all.x = TRUE, sort = FALSE),
      values
    )
    pre_cols <- paste0("y", years_pre)
    out[, outcome_value := y2019 - rowMeans(.SD), .SDcols = pre_cols]
    contrast_id <- "q4_2019_minus_mean_q4_2016_2018"
    contrast_type <- "same_quarter_change_from_three_year_premean"
  } else {
    for (y in c(years_pre, 2019L)) {
      q4 <- get_quarter_value(meta$value_col, y, 4L, paste0("q4_", y))
      q1 <- get_quarter_value(meta$value_col, y, 1L, paste0("q1_", y))
      season <- merge(q4, q1, by = "cvegeo", all = TRUE, sort = FALSE)
      season[, value := get(paste0("q4_", y)) - get(paste0("q1_", y))]
      season <- season[, .(cvegeo, value)]
      data.table::setnames(season, "value", paste0("season_", y))
      values[[length(values) + 1L]] <- season
    }
    out <- Reduce(
      function(x, y) merge(x, y, by = "cvegeo", all.x = TRUE, sort = FALSE),
      values
    )
    pre_cols <- paste0("season_", years_pre)
    out[, outcome_value := season_2019 - rowMeans(.SD), .SDcols = pre_cols]
    contrast_id <- "q4_minus_q1_2019_net_mean_2016_2018"
    contrast_type <- "seasonal_change_from_three_year_premean"
  }
  out[, `:=`(
    outcome_id = meta$outcome_id,
    outcome_label = meta$outcome_label,
    contrast_id = contrast_id,
    contrast_type = contrast_type,
    current_year = 2019L,
    reference_year = NA_integer_,
    quarter = 4L
  )]
  out[]
}

rd_fit <- function(dt, h = 30000, cluster_state = FALSE) {
  z <- dt[finite_num(outcome_value) & finite_num(running_population)]
  args <- list(
    y = as.numeric(z$outcome_value),
    x = as.numeric(z$running_population),
    c = 0,
    p = 1,
    q = 2,
    kernel = "triangular",
    vce = "nn",
    masspoints = "adjust",
    h = c(h, h),
    b = c(1.5 * h, 1.5 * h)
  )
  if (cluster_state) args$cluster <- as.integer(factor(z$cve_ent))
  fit <- tryCatch(do.call(rdrobust::rdrobust, args), error = function(e) e)
  if (inherits(fit, "error")) {
    return(data.table::data.table(
      status = "error", error_message = conditionMessage(fit)
    ))
  }
  data.table::data.table(
    status = "ok",
    estimate_bias_corrected = as.numeric(fit$coef[2, 1]),
    std_error_robust = as.numeric(fit$se[3, 1]),
    p_value_robust = as.numeric(fit$pv[3, 1]),
    conf_low_robust = as.numeric(fit$ci[3, 1]),
    conf_high_robust = as.numeric(fit$ci[3, 2]),
    effective_left = as.integer(fit$N_h[1]),
    effective_right = as.integer(fit$N_h[2]),
    bandwidth = h,
    cluster_state = cluster_state,
    clusters_effective = if (cluster_state) {
      z[abs(running_population) <= h, uniqueN(cve_ent)]
    } else {
      NA_integer_
    },
    error_message = NA_character_
  )
}

estimate_rows <- function(rows, cluster_state = FALSE) {
  keys <- unique(rows[, .(
    outcome_id, outcome_label, contrast_id, contrast_type,
    current_year, reference_year, quarter
  )])
  data.table::rbindlist(lapply(seq_len(nrow(keys)), function(i) {
    m <- keys[i]
    z <- rows[outcome_id == m$outcome_id & contrast_id == m$contrast_id]
    fit <- rd_fit(z, cluster_state = cluster_state)
    fit[, `:=`(
      outcome_id = m$outcome_id,
      outcome_label = m$outcome_label,
      contrast_id = m$contrast_id,
      contrast_type = m$contrast_type,
      current_year = m$current_year,
      reference_year = m$reference_year,
      quarter = m$quarter,
      spec_id = if (cluster_state) "fixed_h30000_cluster_state" else "fixed_h30000"
    )]
    fit
  }), fill = TRUE)
}

yoy_rows <- data.table::rbindlist(lapply(seq_len(nrow(outcome_meta)), function(i) {
  meta <- outcome_meta[i]
  data.table::rbindlist(lapply(2016:2019, function(y) {
    build_yoy(meta, y, y - 1L, 4L)
  }), fill = TRUE)
}), fill = TRUE)
yoy_estimates <- estimate_rows(yoy_rows)
yoy_estimates_cluster <- estimate_rows(yoy_rows, cluster_state = TRUE)
yoy_estimates <- data.table::rbindlist(
  list(yoy_estimates, yoy_estimates_cluster),
  fill = TRUE
)
yoy_estimates[
  current_year <= 2018L & spec_id == "fixed_h30000" & status == "ok",
  p_value_holm_preperiod_family := stats::p.adjust(p_value_robust, method = "holm")
]
yoy_estimates[
  current_year == 2019L & spec_id == "fixed_h30000" & status == "ok",
  p_value_holm_q4_pair_posthoc := stats::p.adjust(p_value_robust, method = "holm")
]

premean_rows <- data.table::rbindlist(lapply(seq_len(nrow(outcome_meta)), function(i) {
  data.table::rbindlist(list(
    build_2019_vs_premean(outcome_meta[i], seasonal = FALSE),
    build_2019_vs_premean(outcome_meta[i], seasonal = TRUE)
  ), fill = TRUE)
}), fill = TRUE)
premean_estimates <- data.table::rbindlist(list(
  estimate_rows(premean_rows),
  estimate_rows(premean_rows, cluster_state = TRUE)
), fill = TRUE)
premean_estimates[
  spec_id == "fixed_h30000" & status == "ok",
  p_value_holm_posthoc_family := stats::p.adjust(p_value_robust, method = "holm")
]

q4_2019_rows <- yoy_rows[current_year == 2019L]
local_states <- sort(unique(q4_2019_rows[abs(running_population) <= 30000, cve_ent]))
leave_one_state_out <- data.table::rbindlist(lapply(
  outcome_meta$outcome_id,
  function(oid) data.table::rbindlist(lapply(local_states, function(st) {
    z <- q4_2019_rows[outcome_id == oid & cve_ent != st]
    fit <- rd_fit(z)
    fit[, `:=`(
      outcome_id = oid,
      outcome_label = outcome_meta[outcome_id == oid, outcome_label],
      contrast_id = "q4_2019_minus_2018",
      omitted_state = st,
      spec_id = "fixed_h30000_leave_one_state_out"
    )]
    fit
  }), fill = TRUE)
), fill = TRUE)

wild_cluster_fit <- function(dt, B = 9999L, seed = 20260711L) {
  z <- data.table::copy(dt[
    finite_num(outcome_value) & finite_num(running_population) &
      abs(running_population) <= 30000
  ])
  z[, triangular_weight := pmax(1 - abs(running_population) / 30000, 0)]
  z <- z[triangular_weight > 0]
  lm_fit <- stats::lm(
    outcome_value ~ above_100k * running_population,
    data = z,
    weights = triangular_weight
  )
  fixest_fit <- fixest::feols(
    outcome_value ~ above_100k * running_population,
    data = z,
    weights = ~triangular_weight,
    vcov = ~cve_ent,
    notes = FALSE,
    warn = FALSE
  )
  ct <- data.table::as.data.table(fixest::coeftable(fixest_fit), keep.rownames = "term")
  ct <- ct[term == "above_100k"]
  if (nrow(ct) != 1L) stop("Could not extract local threshold coefficient.", call. = FALSE)
  if (!isTRUE(all.equal(
    unname(stats::coef(lm_fit)[["above_100k"]]),
    as.numeric(ct$Estimate),
    tolerance = 1e-7
  ))) {
    stop("Weighted lm and fixest point estimates do not match.", call. = FALSE)
  }
  set.seed(seed)
  if (requireNamespace("dqrng", quietly = TRUE)) dqrng::dqset.seed(seed)
  boot <- fwildclusterboot::boottest(
    lm_fit,
    param = "above_100k",
    B = as.integer(B),
    clustid = "cve_ent",
    type = "webb",
    engine = "R",
    conf_int = TRUE,
    nthreads = 1
  )
  ci <- tryCatch(as.numeric(stats::confint(boot)), error = function(e) c(NA_real_, NA_real_))
  data.table::data.table(
    status = "ok",
    estimate_local_linear = as.numeric(ct$Estimate),
    state_cluster_std_error = as.numeric(ct$`Std. Error`),
    state_cluster_p_value = as.numeric(ct$`Pr(>|t|)`),
    wild_bootstrap_p_value = as.numeric(fwildclusterboot::pval(boot)),
    wild_bootstrap_ci_low = ci[1],
    wild_bootstrap_ci_high = ci[2],
    wild_bootstrap_t_stat = as.numeric(fwildclusterboot::teststat(boot)),
    B = as.integer(B),
    bootstrap_weights = "Webb",
    municipalities = nrow(z),
    clusters = uniqueN(z$cve_ent),
    bandwidth = 30000
  )
}

wild_cluster <- data.table::rbindlist(lapply(outcome_meta$outcome_id, function(oid) {
  fit <- wild_cluster_fit(q4_2019_rows[outcome_id == oid])
  fit[, `:=`(
    outcome_id = oid,
    outcome_label = outcome_meta[outcome_id == oid, outcome_label],
    contrast_id = "q4_2019_minus_2018",
    spec_id = "local_linear_h30000_state_wild_bootstrap"
  )]
  fit
}), fill = TRUE)

q4_scan <- data.table::fread(
  file.path(processed_dir, "models", "rd_temporal_2019_quarter_yoy.csv"),
  encoding = "UTF-8",
  showProgress = FALSE
)[priority == "primary" & period_value == 4L]
q4_main <- yoy_estimates[current_year == 2019L & spec_id == "fixed_h30000"]
q4_main <- merge(
  q4_main,
  q4_scan[, .(
    outcome_id,
    p_value_holm_full_quarter_scan = p_value_holm_descriptive_scan
  )],
  by = "outcome_id",
  all.x = TRUE,
  sort = FALSE
)

loo_summary <- leave_one_state_out[status == "ok", .(
  leave_one_state_out_fits = .N,
  negative_share = mean(estimate_bias_corrected < 0),
  estimate_min = min(estimate_bias_corrected),
  estimate_max = max(estimate_bias_corrected),
  raw_p_below_05_share = mean(p_value_robust < 0.05)
), by = outcome_id]

preperiod_failure <- yoy_estimates[
  current_year <= 2018L & spec_id == "fixed_h30000" &
    p_value_holm_preperiod_family < 0.05,
  .N
] > 0L
same_sign_q4 <- q4_main[, all(estimate_bias_corrected < 0)]
full_scan_pass <- q4_main[, any(p_value_holm_full_quarter_scan < 0.05)]
posthoc_pair_pass <- q4_main[, any(p_value_holm_q4_pair_posthoc < 0.05)]
loo_sign_pass <- loo_summary[, all(negative_share >= 0.90)]
wild_sign_pass <- wild_cluster[, all(estimate_local_linear < 0)]
wild_any_pass <- wild_cluster[, any(wild_bootstrap_p_value < 0.05)]

delayed_status <- data.table::data.table(
  status = "exploratory_delayed_pattern_not_confirmatory",
  preperiod_placebo_gate = if (preperiod_failure) "fail" else "pass",
  q4_same_sign_both_sources = same_sign_q4,
  q4_full_quarter_scan_holm_pass = full_scan_pass,
  q4_posthoc_pair_holm_any_pass = posthoc_pair_pass,
  leave_one_state_out_negative_share_gate = loo_sign_pass,
  state_wild_bootstrap_same_sign = wild_sign_pass,
  state_wild_bootstrap_any_p_below_05 = wild_any_pass,
  official_iph_movil_pilot_overlap_h30 = 0L,
  causal_scope = paste(
    "Post-hoc local reduced-form timing pattern for the 100,000-person policy bundle;",
    "Q4 mixes cumulative FORTASEG exposure, second-tranche timing, and MNPJC instrumenting."
  ),
  decision = paste(
    "Retain as a hypothesis for preregistered replication with exact transfer dates;",
    "do not present as confirmatory evidence or a FORTASEG-specific mechanism."
  )
)

qa <- data.table::data.table(
  check_id = c(
    "monthly_input_has_2015_2019",
    "q4_local_support",
    "historical_placebos_estimable",
    "leave_one_state_out_complete",
    "wild_cluster_bootstrap_complete",
    "posthoc_label_preserved"
  ),
  passed = c(
    identical(sort(unique(monthly$year)), 2015:2019),
    q4_main[, all(effective_left >= 20L & effective_right >= 20L)],
    yoy_estimates[current_year <= 2018L & spec_id == "fixed_h30000" & status == "ok", .N] == 6L,
    leave_one_state_out[status == "ok", .N] == length(local_states) * 2L,
    wild_cluster[status == "ok", .N] == 2L,
    delayed_status$status == "exploratory_delayed_pattern_not_confirmatory"
  ),
  detail = c(
    paste(sort(unique(monthly$year)), collapse = ","),
    paste(q4_main[, paste0(outcome_id, "=", effective_left, "/", effective_right)], collapse = "; "),
    paste0("preperiod fits=", yoy_estimates[current_year <= 2018L & spec_id == "fixed_h30000" & status == "ok", .N]),
    paste0("fits=", leave_one_state_out[status == "ok", .N], "; states=", length(local_states)),
    paste(wild_cluster[, paste0(outcome_id, ": p=", round(wild_bootstrap_p_value, 4))], collapse = "; "),
    delayed_status$decision
  )
)
if (qa[passed == FALSE, .N] > 0L) {
  stop("A Q4 exploratory QA check failed.", call. = FALSE)
}

write_model_input(
  data.table::rbindlist(list(yoy_rows, premean_rows), fill = TRUE),
  "rd_temporal_q4_exploratory_contrasts",
  csv = FALSE,
  parquet = TRUE
)
write_tabular(yoy_estimates, "models/rd_temporal_q4_historical_placebos")
write_tabular(premean_estimates, "models/rd_temporal_q4_premean_contrasts")
write_tabular(leave_one_state_out, "models/rd_temporal_q4_leave_one_state_out")
write_tabular(loo_summary, "models/rd_temporal_q4_leave_one_state_out_summary")
write_tabular(wild_cluster, "models/rd_temporal_q4_wild_cluster")
write_tabular(q4_main, "models/rd_temporal_q4_main_exploratory")
write_tabular(delayed_status, "models/rd_temporal_q4_delayed_status")
write_tabular(qa, "diagnostics/rd_temporal_q4_quality_checks")
write_build_manifest()

message(
  "Q4 post-hoc audit complete. Full-scan Holm pass: ", full_scan_pass,
  "; wild bootstrap p-values: ",
  paste(wild_cluster[, paste0(outcome_id, "=", round(wild_bootstrap_p_value, 4))], collapse = "; ")
)
