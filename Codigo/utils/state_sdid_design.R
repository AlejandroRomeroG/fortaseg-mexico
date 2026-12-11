# Preparación y estimación municipal compartidas por los experimentos estatales.
# En los 46 municipios de Guanajuato conserva la escala y el diseño del script 91.
sdid_state_inputs <- function(codes) {
  files <- file.path(model_inputs_dir, c("fiscal_adjustment_panel.parquet",
    "fortaseg_population_rd_rule_year_panel.parquet", "rd_withdrawal_2021_panel.parquet"))
  fiscal <- as.data.table(read_parquet(files[1], col_select = c("cvegeo", "municipality_name",
    "year", "population", "fortaseg_received_2020", "fortaseg_never_2016_2020",
    "fortaseg_years_received_2016_2020", "security_public_broad_expenditure_real_2020")))
  rule <- as.data.table(read_parquet(files[2], col_select = c("cvegeo", "rule_year", "population",
    "received_fortaseg")))
  ref <- as.data.table(read_parquet(files[3], col_select = c("cvegeo", "year", "security_pc")))
  for (d in list(fiscal,rule,ref)) d[, cvegeo := std_cvegeo_from_any(cvegeo)]
  years <- 2015:2024
  fiscal <- fiscal[substr(cvegeo, 1, 2) %in% codes & year %in% years]
  rule <- rule[rule_year == 2020L & substr(cvegeo, 1, 2) %in% codes, .(cvegeo,
    population_fixed = as.numeric(population), assigned_rule = as.integer(received_fortaseg))]
  stopifnot(!anyDuplicated(fiscal, by = c("cvegeo", "year")), !anyDuplicated(rule$cvegeo),
            all(rule$cvegeo %in% fiscal$cvegeo), all(is.finite(rule$population_fixed) & rule$population_fixed > 0))
  # Conservar también las claves actuales sin denominador en la regla histórica.
  panel <- merge(fiscal, rule, by = "cvegeo", all.x = TRUE)
  panel[, security_pc := security_public_broad_expenditure_real_2020 / population_fixed]
  stopifnot(all(panel[!is.na(assigned_rule), assigned_rule == fortaseg_received_2020]),
            all(panel$fortaseg_never_2016_2020 == (panel$fortaseg_years_received_2016_2020 == 0L)),
            all(panel$security_pc >= 0, na.rm = TRUE))
  panel[, group := fcase(fortaseg_received_2020 == 1L, "assigned_2020",
    fortaseg_never_2016_2020 == 1L, "never_assigned", default = "past_only")]
  setorder(panel, cvegeo, year)
  membership <- panel[, .(municipality = municipality_name[year == 2020L],
    group = unique(group), population_fixed = unique(population_fixed), population_2015 = population[year == 2015L],
    years_assigned = unique(fortaseg_years_received_2016_2020),
    train_observed = sum(year <= 2018L & is.finite(security_pc)), years_observed = sum(is.finite(security_pc)),
    balanced = identical(as.integer(year[is.finite(security_pc)]), years)), by = cvegeo]
  stopifnot(!anyDuplicated(membership$cvegeo), all(panel[, .N, by = cvegeo]$N == length(years)))
  membership[, include := group != "past_only" & is.finite(population_fixed) & train_observed == 4L]
  membership[, reason := fcase(!is.finite(population_fixed), "no_historical_population",
    group == "past_only", "past_only", train_observed < 4L, "incomplete_training",
    !balanced, "incomplete_followup", default = "included")]
  ref <- ref[substr(cvegeo, 1, 2) %in% codes & between(year, 2017L, 2024L),
             .(cvegeo, year, rd_value = security_pc)]
  to_check <- panel[is.finite(population_fixed) & year >= 2017L, .(cvegeo, year, security_pc)]
  crosscheck <- merge(to_check, ref, by = c("cvegeo", "year"))
  stopifnot(!anyDuplicated(ref, by = c("cvegeo", "year")), nrow(crosscheck) == nrow(to_check),
            all(is.na(crosscheck$rd_value) == is.na(crosscheck$security_pc)),
            all(abs(crosscheck$rd_value - crosscheck$security_pc) < 1e-9, na.rm = TRUE))
  list(sample = membership, panel = panel[, .(cvegeo, year, group, security_pc,
    security_public_broad_expenditure_real_2020, population_fixed, security_zero = security_pc == 0)],
    inputs = data.table(path = substring(files, nchar(root)+2L), sha256 = vapply(files,
      function(f) digest::digest(file = f, algo = "sha256"), character(1))))
}

sdid_state_stage <- function(stage, donor_panel, treated, membership, excluded = NA_character_) {
  years <- as.integer(colnames(donor_panel))
  validation <- stage == "holdout"
  pre <- if (validation) 2015:2018 else 2015:2020
  eval <- if (validation) 2019:2020 else 2021:2024
  pre_names <- as.character(pre)
  eval_names <- as.character(eval)
  d <- donor_panel
  t <- treated
  fit <- if (validation) {
    gj_sdid_training(d[, pre_names, drop = FALSE], t[, pre_names, drop = FALSE], length(eval))
  } else {
    gj_sdid_fit(d[, pre_names, drop = FALSE], t[, pre_names, drop = FALSE], d[, eval_names, drop = FALSE], t[, eval_names, drop = FALSE])
  }
  shift <- if (validation) fit$intercept else fit$baseline_gap
  track <- data.table(year = years, observed = colMeans(t),
    donor_weighted = as.numeric(crossprod(fit$omega, d)), donor_equal = colMeans(d))
  track[, `:=`(predicted = donor_weighted + shift,
              predicted_equal = donor_equal + mean((observed - donor_equal)[year %in% pre]))]
  track[, `:=`(gap = observed - predicted, gap_equal = observed - predicted_equal)]
  full_track <- copy(track)
  track <- track[year %in% c(pre,eval)]
  track[, period := fifelse(year %in% pre, "train", if (validation) "holdout" else "post")]
  w <- data.table(cvegeo = names(fit$omega), weight = unname(fit$omega))
  w <- merge(w, membership[, .(cvegeo, municipality)], by = "cvegeo")
  top <- w[which.max(weight)]
  stage_id <- stage
  scenario_id <- if (is.na(excluded)) "full" else "omit_top"
  tag <- function(dt) {
    dt[, `:=`(stage = stage_id, scenario = scenario_id, excluded_cvegeo = excluded)]
    setcolorder(dt, c("stage", "scenario", "excluded_cvegeo"))
    dt
  }
  summary <- data.table(n_treated = nrow(t), n_donors = nrow(d), intercept = fit$intercept,
    baseline_gap = if (validation) NA_real_ else fit$baseline_gap, noise_level = fit$noise_level,
    zeta_omega = fit$zeta_omega, zeta_lambda = if (validation) NA_real_ else fit$zeta_lambda,
    top_cvegeo = top$cvegeo, top_weight = top$weight, donor_ess = 1 / sum(w$weight^2),
    train_rmse = track[period == "train", sqrt(mean(gap^2))],
    eval_rmse = track[period != "train", sqrt(mean(gap^2))],
    eval_mean_gap = track[period != "train", mean(gap)], att = if (validation) NA_real_ else fit$att)
  result <- list(fits = tag(summary), annual = tag(track), weights_units = tag(w))
  if (validation) {
    result$frozen_post <- tag(full_track[year >= 2021L, .(year, observed, predicted, gap)])
  } else {
    result$weights_time <- tag(data.table(year = pre, weight = as.numeric(fit$lambda)))
  }
  result
}

# Remuestreo de municipios dentro de cada grupo. Se preservan diez años de
# cada unidad. Reasignar identificadores permite réplicas del mismo municipio.
sdid_state_bootstrap <- function(donors, treated, repetitions, seed) {
  set.seed(seed)
  pre <- as.character(2015:2020)
  post <- as.character(2021:2024)
  resample_panel <- function(m) {
    boot <- m[sample.int(nrow(m), replace = TRUE), , drop = FALSE]
    rownames(boot) <- NULL
    boot
  }
  replicate(repetitions, {
    d <- resample_panel(donors)
    t <- resample_panel(treated)
    gj_sdid_fit(d[, pre, drop = FALSE], t[, pre, drop = FALSE],
                d[, post, drop = FALSE], t[, post, drop = FALSE])$att
  })
}

sdid_state_run <- function(membership, panel, repetitions = 999L, seed = 20261127L) {
  years <- 2015:2024
  municipalities <- function(group_name) membership[include == TRUE & group == group_name, sort(cvegeo)]
  donor_ids <- municipalities("never_assigned")
  treated_ids <- municipalities("assigned_2020")
  n_donors <- length(donor_ids)
  n_treated <- length(treated_ids)
  fit_status <- function(donors_remaining) {
    if (!n_treated && !donors_remaining) return("no_groups")
    if (!n_treated) return("no_treated")
    if (!donors_remaining) return("no_donors")
    if (any(membership[include == TRUE, !balanced])) return("incomplete_followup")
    if (donors_remaining == 1L) return("single_donor")
    "sdid"
  }
  status <- fit_status(n_donors)
  if (status %in% c("sdid","single_donor")) {
    wide <- dcast(panel[cvegeo %in% c(donor_ids,treated_ids)], cvegeo ~ year, value.var = "security_pc")
    mat <- as.matrix(wide[, -1L])
    rownames(mat) <- wide$cvegeo
    stopifnot(identical(colnames(mat), as.character(years)), all(is.finite(mat)))
    donors <- mat[donor_ids, , drop = FALSE]
    treated <- mat[treated_ids, , drop = FALSE]
  }
  attempts <- list()
  for (stage_id in c("holdout", "withdrawal")) {
    excluded <- NA_character_
    for (scenario_id in c("full", "omit_top")) {
      n_use <- n_donors - as.integer(!is.na(excluded))
      code <- if (scenario_id == "omit_top" && is.na(excluded)) "no_full_donor" else fit_status(n_use)
      if (code %in% c("sdid", "single_donor")) {
        use_ids <- setdiff(donor_ids, excluded)
        use <- donors[use_ids, , drop = FALSE]
        fit <- sdid_state_stage(stage_id, use, treated, membership, excluded)
      } else {
        fit <- list(fits = data.table(stage = stage_id, scenario = scenario_id, excluded_cvegeo = excluded,
                                      n_treated = n_treated, n_donors = n_use))
      }
      fit$fits[, status := code]
      if (stage_id == "withdrawal") {
        # Con una sola trayectoria de control no hay distribución empírica de
        # municipios donantes que permita inferencia del mismo tipo que en Guanajuato.
        inference_code <- if (code == "sdid" && n_treated == 1L) "single_treated" else code
        estimate <- if ("att" %in% names(fit$fits)) fit$fits$att else NA_real_
        se <- NA_real_
        n_rep <- 0L
        if (inference_code == "sdid") {
          draws <- sdid_state_bootstrap(use, treated, repetitions, seed)
          stopifnot(length(draws) == repetitions, all(is.finite(draws)))
          fit$bootstrap_draws <- data.table(scenario = scenario_id, replicate = seq_along(draws), att = draws)
          se <- sd(draws)
          n_rep <- length(draws)
          inference_code <- "bootstrap"
        }
        fit$inference <- data.table(scenario = scenario_id, att = estimate, se = se,
          ci_low = estimate - qnorm(.975) * se, ci_high = estimate + qnorm(.975) * se,
          replicates = n_rep, seed = if (n_rep > 0L) seed else NA_integer_,
          inference_status = inference_code)
      }
      attempts[[length(attempts) + 1L]] <- fit
      if (scenario_id == "full" && code %in% c("sdid", "single_donor")) excluded <- fit$fits$top_cvegeo
    }
  }
  tables <- sdid_state_stack(attempts)
  tables$sample <- membership
  tables$panel <- panel
  tables$state_summary <- membership[, .(
    fiscal_municipalities = .N, n_historical = sum(is.finite(population_fixed)),
    n_assigned_2020 = sum(group == "assigned_2020"),
    n_never_assigned = sum(group == "never_assigned"), n_past_only = sum(group == "past_only"),
    n_no_fixed = sum(reason == "no_historical_population"),
    n_no_training = sum(reason == "incomplete_training"), n_incomplete_followup = sum(reason == "incomplete_followup"),
    n_treated = n_treated, n_donors = n_donors, status = status)]
  tables
}

sdid_state_stack <- function(runs) {
  table_names <- unique(unlist(lapply(runs, names)))
  setNames(lapply(table_names, function(nm) rbindlist(lapply(runs, `[[`, nm), fill = TRUE)), table_names)
}

sdid_state_write <- function(tables, out) {
  dir.create(out, recursive = TRUE, showWarnings = FALSE)
  for (name in names(tables)) {
    temp <- tempfile(".sdid-", tmpdir = out)
    fwrite(tables[[name]], temp, na = "NA")
    if (!file.rename(temp, file.path(out, paste0(name, ".csv")))) stop("No se pudo publicar ", name)
  }
  writeLines(capture.output(sessionInfo()), file.path(out, "sessionInfo.txt"))
}
