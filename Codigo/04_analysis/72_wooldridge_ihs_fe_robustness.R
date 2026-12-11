source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("data.table", "arrow", "fixest", "fwildclusterboot", "dqrng", "jsonlite", "digest"))
source(file.path("Codigo", "utils", "wooldridge_wild_pretrend.R"), encoding = "UTF-8")
fixest::setFixest_nthreads(1)
setup_processed_dirs()
B <- 9999L
seed_base <- 20261018L
years <- 2017:2024
specs <- c("conditional_intensity", "conditional_extensive_intensive", "heterogeneous_slopes", "heterogeneous_cohort_trend")
configs <- data.table(
  config_id = c("security_log1p_state_year", "security_ihs_state_year", "security_log1p_year", "security_ihs_year",
                "narcomenudeo_state_year", "narcomenudeo_year"),
  outcome_id = c(rep("security_spending", 4), rep("narcomenudeo", 2)),
  transformation = c("log1p", "asinh", "log1p", "asinh", "level", "level"),
  fe_id = c("municipal_plus_state_year", "municipal_plus_state_year", "municipal_plus_year", "municipal_plus_year",
            "municipal_plus_state_year", "municipal_plus_year")
)
fit_dir <- file.path(processed_dir, "models", "wooldridge_ihs_fe_fits")
dir.create(fit_dir, recursive = TRUE, showWarnings = FALSE)
old_dir <- file.path(processed_dir, "models", "wooldridge_pilot_fits")
input_path <- file.path(model_inputs_dir, "fiscal_adjustment_panel.parquet")
old_paths <- unlist(lapply(c("security_spending", "narcomenudeo"), function(id)
  file.path(old_dir, paste0(id, "_", specs, ".rds"))))
protection_path <- file.path(root, "Datos/metadata/wooldridge_ihs_fe_protected_files_2026_10_08.json")
protected <- jsonlite::read_json(protection_path, simplifyVector = TRUE)
stopifnot(all(vapply(names(protected), function(p) file.exists(p) &&
  identical(digest::digest(file = p, algo = "sha256"), unname(protected[[p]])), logical(1))))
old <- setNames(lapply(old_paths, readRDS), sub("\\.rds$", "", basename(old_paths)))
stopifnot(all(vapply(old, function(b) identical(unname(tools::md5sum(names(b$signature$md5))),
                                                unname(b$signature$md5)), logical(1))))
panel <- as.data.table(arrow::read_parquet(input_path))
panel[, `:=`(cvegeo = std_cvegeo_from_any(cvegeo), cve_ent = std_cve_ent(cve_ent), year = as.integer(year))]
stopifnot(!anyDuplicated(panel[, .(cvegeo, year)]))
warnings_seen <- data.table(config_id = character(), spec_id = character(), operation = character(), warning = character())
record_warnings <- function(expr, config_id, spec_id, operation) withCallingHandlers(expr, warning = function(w) {
  warnings_seen <<- rbindlist(list(warnings_seen, data.table(config_id = config_id, spec_id = spec_id,
    operation = operation, warning = conditionMessage(w))))
})

fiscal <- copy(old$security_spending_heterogeneous_slopes$data)
raw <- panel[, .(cvegeo, year, raw_security_pc = as.numeric(security_public_broad_expenditure_real_2020_pc))]
fiscal[, raw_security_pc := raw[fiscal, on = .(cvegeo, year), raw_security_pc]]
stopifnot(nrow(fiscal) == 13384L, all(is.finite(fiscal$raw_security_pc)), all(fiscal$raw_security_pc >= 0),
  max(abs(log1p(fiscal$raw_security_pc) - fiscal$log1p_security_public_broad_expenditure_real_2020_pc)) < 1e-12)
fiscal[, `:=`(ihs_security_pc = asinh(raw_security_pc), zero = raw_security_pc == 0)]
transform_audit <- fiscal[, .(observations = .N, municipalities = uniqueN(cvegeo),
  zeros = sum(zero), zero_share = mean(zero), negatives = sum(raw_security_pc < 0),
  missing_level = sum(!is.finite(raw_security_pc)), positive_min = min(raw_security_pc[raw_security_pc > 0]),
  positive_median = median(raw_security_pc[raw_security_pc > 0]), maximum = max(raw_security_pc),
  log1p_reconstruction_error = max(abs(log1p(raw_security_pc) - log1p_security_public_broad_expenditure_real_2020_pc)),
  transform_before_averaging = TRUE), by = .(treated, year)]
transitions <- merge(fiscal[year == 2020L, .(cvegeo, treated, zero_2020 = zero)],
                     fiscal[year == 2021L, .(cvegeo, zero_2021 = zero)], by = "cvegeo")
transitions <- transitions[, .(municipalities = .N, positive_to_zero = sum(!zero_2020 & zero_2021),
  zero_to_positive = sum(zero_2020 & !zero_2021), zero_both = sum(zero_2020 & zero_2021),
  positive_both = sum(!zero_2020 & !zero_2021)), by = treated]
write_tabular(configs, "models/wooldridge_ihs_fe_config")
write_tabular(transform_audit, "models/wooldridge_ihs_fe_fiscal_transform_audit")
write_tabular(transitions, "models/wooldridge_ihs_fe_zero_transitions")

signature_paths <- c(input_path, old_paths, file.path(root, "Codigo/04_analysis/72_wooldridge_ihs_fe_robustness.R"),
  file.path(root, "Codigo/utils/wooldridge_wild_pretrend.R"),
  file.path(root, "Datos/metadata/wooldridge_ihs_fe_analysis_plan_2026_10_08.md"), protection_path)
versions <- vapply(c("data.table", "arrow", "fixest", "fwildclusterboot", "dqrng"), function(p) as.character(packageVersion(p)), character(1))
signature <- list(md5 = tools::md5sum(signature_paths), versions = versions, B = B, seed = seed_base)

config_data <- function(previous, config) {
  dt <- copy(previous$data)
  if (config$outcome_id == "security_spending") {
    dt[, raw_security_pc := raw[dt, on = .(cvegeo, year), raw_security_pc]]
    dt[, pilot_y := if (config$transformation == "asinh") asinh(raw_security_pc) else log1p(raw_security_pc)]
  } else dt[, pilot_y := as.numeric(sesnsp_narcomenudeo_rate_100k)]
  stopifnot(all(is.finite(dt$pilot_y)))
  dt
}
add_config <- function(dt, config, reused = FALSE) {
  dt <- copy(dt)
  dt[, `:=`(config_id = config$config_id, transformation = config$transformation,
    fe_id = config$fe_id, reused_original = reused)]
  dt
}

fit_config <- function(previous, config, spec, seed) {
  dt <- config_data(previous, config)
  design <- previous$design
  design$data <- NULL
  design_terms <- design$terms$term
  fe_rhs <- if (config$fe_id == "municipal_plus_year") "cvegeo + year" else "cvegeo + state_year"
  form <- as.formula(paste("pilot_y ~", paste(design_terms, collapse = " + "), "|", fe_rhs))
  fit <- record_warnings(fixest::feols(form, data = dt, vcov = ~cve_ent,
    ssc = fixest::ssc(adj = FALSE, cluster.adj = TRUE, fixef.K = "none", t.df = "min"),
    fixef.rm = "none", demeaned = TRUE, nthreads = 1), config$config_id, spec, "feols")
  stopifnot(nobs(fit) == nrow(dt), identical(names(coef(fit)), design_terms))
  time_terms <- character()
  if (config$fe_id == "municipal_plus_year") {
    # Global time effects are not nested in the state cluster. Keep them in X
    # and re-estimate them in every wild draw; only municipal FE are absorbed.
    time_terms <- paste0("nuisance_year_", setdiff(years, 2020L))
    for (yr in setdiff(years, 2020L)) dt[, (paste0("nuisance_year_", yr)) := as.numeric(year == yr)]
    bootstrap_terms <- c(design_terms, time_terms)
    absorbed <- fixest::demean(cbind(pilot_y = dt$pilot_y, as.matrix(dt[, ..bootstrap_terms])),
                               f = dt[, .(cvegeo)], as.matrix = TRUE, nthreads = 1)
    y <- absorbed[, "pilot_y"]
    X <- absorbed[, bootstrap_terms, drop = FALSE]
  } else {
    bootstrap_terms <- design_terms
    X <- fit$X_demeaned
    y <- fit$y_demeaned
  }
  boot_data <- as.data.frame(X)
  boot_data$y <- y
  boot_data$cve_ent <- dt$cve_ent
  fwl <- lm(as.formula(paste("y ~ 0 +", paste(bootstrap_terms, collapse = " + "))), data = boot_data)
  stopifnot(max(abs(coef(fwl)[design_terms] - coef(fit))) < 1e-7,
            max(abs(residuals(fwl) - residuals(fit))) < 1e-7)
  H <- solve(crossprod(X))
  groups <- split(seq_len(nrow(dt)), dt$cve_ent)
  S <- do.call(rbind, lapply(groups, function(idx) colSums(X[idx, , drop = FALSE] * residuals(fwl)[idx])))
  G <- length(groups)
  V <- G/(G-1) * H %*% crossprod(S) %*% H
  stopifnot(max(abs(V[design_terms, design_terms] - vcov(fit))) / max(abs(vcov(fit))) < 1e-6)
  C <- matrix(0, nrow(previous$contrast_matrix), length(bootstrap_terms),
              dimnames = list(rownames(previous$contrast_matrix), bootstrap_terms))
  C[, design_terms] <- previous$contrast_matrix
  results <- list(); boots <- list()
  for (j in seq_len(nrow(C))) {
    cn <- rownames(C)[j]; active <- abs(C[j, ]) > 1e-14
    set.seed(seed + j); dqrng::dqset.seed(seed + j)
    message(config$config_id, " / ", spec, " / ", cn)
    boot <- record_warnings(fwildclusterboot::boottest(fwl, param = colnames(C)[active], R = C[j, active],
      r = 0, clustid = "cve_ent", B = B, type = "webb", impose_null = TRUE,
      bootstrap_type = "fnw11", engine = "R", conf_int = TRUE, maxiter = 30L, tol = 1e-6, nthreads = 1,
      ssc = fwildclusterboot::boot_ssc(adj = FALSE, cluster.adj = TRUE, fixef.K = "none")),
      config$config_id, spec, paste0("boottest_", cn))
    ci <- as.numeric(confint(boot))
    point <- as.numeric(C[j, ] %*% coef(fwl)); se <- sqrt(as.numeric(C[j, ] %*% V %*% C[j, ]))
    stopifnot(length(ci) == 2L, all(is.finite(ci)), boot$N == nrow(dt),
              abs(point - boot$point_estimate) < 1e-6)
    unit <- if (config$transformation == "asinh") "IHS units (2020 pesos per capita)" else previous$results$outcome_unit[1]
    results[[j]] <- data.table(outcome_id = config$outcome_id, outcome = if (config$transformation == "asinh")
      "ihs_security_public_broad_expenditure_real_2020_pc" else previous$results$outcome[1],
      outcome_label = previous$results$outcome_label[1], outcome_unit = unit, spec_id = spec,
      primary_spec = spec == "heterogeneous_slopes", contrast = cn,
      event_year = if (grepl("^[0-9]{4}$", cn)) as.integer(cn) else NA_integer_,
      estimate = point, state_cluster_se = se, state_cluster_p = 2*pt(-abs(point/se), G-1),
      state_cluster_ci_low = point - qt(.975, G-1)*se, state_cluster_ci_high = point + qt(.975, G-1)*se,
      wild_p = as.numeric(fwildclusterboot::pval(boot)), wild_ci_low = ci[1], wild_ci_high = ci[2],
      B = B, seed = seed + j, municipalities = uniqueN(dt$cvegeo),
      recipients = uniqueN(dt[treated == 1L, cvegeo]), nobs = nrow(dt), states = G,
      reference_year = 2020L, status = "estimated")
    boots[[cn]] <- boot
  }
  pretests <- list()
  if (spec != "heterogeneous_cohort_trend") {
    pre_names <- design$terms[role == "effect" & year < 2020L, term]
    full <- matrix(0, length(pre_names), ncol(X), dimnames = list(pre_names, colnames(X)))
    full[cbind(seq_along(pre_names), match(pre_names, colnames(X)))] <- 1
    Rs <- list(mean_recipient_leads = C[as.character(2017:2019), , drop = FALSE], all_exposure_leads = full)
    for (j in seq_along(Rs)) {
      b <- wooldridge_wild_pretrend(X, y, dt$cve_ent, Rs[[j]], B = B, seed = seed + 100L + j)
      pretests[[j]] <- data.table(outcome_id = config$outcome_id, spec_id = spec, test = names(Rs)[j],
        statistic = b$max_t, wild_p = b$p_value, restrictions = nrow(Rs[[j]]), B = B, seed = seed + 100L + j,
        status = b$status, detail = if (b$status == "failed") b$failure_message else b$method)
      boots[[paste0("pretrend_", names(Rs)[j])]] <- b
    }
  } else pretests[[1]] <- data.table(outcome_id = config$outcome_id, spec_id = spec, test = "pretrend_not_tested",
    statistic = NA_real_, wild_p = NA_real_, restrictions = 0L, B = B, seed = NA_integer_, status = "not_applicable",
    detail = "Cohort trend is extrapolated; no saturated lead test.")
  list(data = dt, fit = fit, lm = fwl, design = design, contrast_matrix = C, covariance = V,
    bootstrap_X = X, bootstrap_y = y, bootstrap_terms = bootstrap_terms, time_terms = time_terms,
    results = add_config(rbindlist(results), config), pretests = add_config(rbindlist(pretests), config),
    boots = boots, B = B, seed = seed,
    fit_diagnostics = add_config(data.table(outcome_id = config$outcome_id, spec_id = spec,
      regressors = ncol(X), design_regressors = length(design_terms), time_nuisance = length(time_terms),
      rank = qr(X)$rank, condition_number = kappa(X, exact = TRUE),
      fwl_coefficient_max_error = max(abs(coef(fwl)[design_terms] - coef(fit))),
      fwl_residual_max_error = max(abs(residuals(fwl) - residuals(fit))),
      crv1_relative_error = max(abs(V[design_terms, design_terms] - vcov(fit))) / max(abs(vcov(fit)))), config))
}

paths <- character()
for (i in seq_len(nrow(configs))) for (j in seq_along(specs)) {
  config <- configs[i]; spec <- specs[j]
  previous_path <- file.path(old_dir, paste0(config$outcome_id, "_", spec, ".rds"))
  previous <- old[[paste0(config$outcome_id, "_", spec)]]
  path <- file.path(fit_dir, paste0(config$config_id, "_", spec, ".rds")); paths <- c(paths, path)
  cached <- if (file.exists(path)) readRDS(path) else NULL
  if (!is.null(cached) && identical(cached$signature, signature)) { message("Reuse ", basename(path)); next }
  reused <- config$fe_id == "municipal_plus_state_year" && config$transformation != "asinh"
  if (reused) {
    bundle <- previous
    bundle$data <- config_data(previous, config)
    bundle$original_signature <- previous$signature
    bundle$bootstrap_X <- previous$fit$X_demeaned
    bundle$bootstrap_y <- previous$fit$y_demeaned
    bundle$bootstrap_terms <- colnames(bundle$bootstrap_X)
    bundle$time_terms <- character()
    bundle$results <- add_config(previous$results, config, TRUE)
    bundle$pretests <- add_config(previous$pretests, config, TRUE)
    bundle$fit_diagnostics <- add_config(previous$fit_diagnostics, config, TRUE)
    bundle$fit_diagnostics[, `:=`(design_regressors = regressors, time_nuisance = 0L)]
    bundle$warnings <- data.table(config_id = character(), spec_id = character(), operation = character(), warning = character())
    if (nrow(previous$warnings)) {
      bundle$warnings <- copy(previous$warnings)
      bundle$warnings[, config_id := config$config_id]
    }
  } else {
    bundle <- fit_config(previous, config, spec, seed_base + i*1000L + j*100L)
    bundle$warnings <- copy(warnings_seen[config_id == config$config_id & spec_id == spec])
  }
  bundle$source_rds <- previous_path
  bundle$source_rds_sha256 <- digest::digest(file = previous_path, algo = "sha256")
  bundle$signature <- signature
  saveRDS(bundle, path)
}
bundles <- lapply(paths, readRDS)
stopifnot(length(bundles) == 24L, all(vapply(bundles, function(b) identical(b$signature, signature), logical(1))))
est <- rbindlist(lapply(bundles, `[[`, "results"), fill = TRUE)
est[, `:=`(holm_outcome_pair_log1p = NA_real_, holm_outcome_pair_ihs = NA_real_, holm_all_summaries = NA_real_)]
for (tr in c("log1p", "asinh")) {
  column <- if (tr == "log1p") "holm_outcome_pair_log1p" else "holm_outcome_pair_ihs"
  idx <- which(est$outcome_id == "narcomenudeo" | est$transformation == tr)
  sub <- est[idx]
  sub[, adj := p.adjust(wild_p, "holm"), by = .(fe_id, spec_id, contrast)]
  est[idx, (column) := sub$adj]
}
est[, holm_two_outcomes := fifelse(transformation == "log1p", holm_outcome_pair_log1p, holm_outcome_pair_ihs)]
est[is.na(event_year), holm_all_summaries := p.adjust(wild_p, "holm")]
write_tabular(est, "models/wooldridge_ihs_fe_estimates")
write_tabular(rbindlist(lapply(bundles, `[[`, "pretests")), "models/wooldridge_ihs_fe_pretrend_tests")
write_tabular(rbindlist(lapply(bundles, `[[`, "fit_diagnostics"), fill = TRUE), "models/wooldridge_ihs_fe_fit_diagnostics")
write_tabular(rbindlist(lapply(bundles, `[[`, "warnings"), fill = TRUE), "models/wooldridge_ihs_fe_warnings")

# Point-only unit diagnostic, specified before fitting; not a search over p.
unit_diagnostics <- list()
for (fe in unique(configs$fe_id)) {
  config <- configs[transformation == "asinh" & fe_id == fe]
  b <- readRDS(file.path(fit_dir, paste0(config$config_id, "_heterogeneous_slopes.rds")))
  for (scale in c(.001, 1, 1000)) {
    outcome <- asinh(scale * b$data$raw_security_pc)
    absorbed <- fixest::demean(outcome,
      f = if (fe == "municipal_plus_year") b$data[, .(cvegeo)] else b$data[, .(cvegeo, state_year)],
      nthreads = 1)
    coefficients <- qr.coef(qr(b$bootstrap_X), as.numeric(absorbed))
    for (cn in c("post_average_vs_2020", "post_minus_pre")) unit_diagnostics[[length(unit_diagnostics)+1L]] <- data.table(
      fe_id = fe, config_id = config$config_id, outcome_scale_multiplier = scale,
      contrast = cn, estimate = as.numeric(b$contrast_matrix[cn, ] %*% coefficients),
      inference = "point_only_not_computed", transformed_unit = if (scale == 1) "pesos_2020_pc" else
        if (scale == .001) "thousands_of_pesos_2020_pc" else "one_thousandth_of_peso_2020_pc")
  }
}
write_tabular(rbindlist(unit_diagnostics), "models/wooldridge_ihs_fe_unit_scale_diagnostics")
jsonlite::write_json(list(signature = signature, R = R.version.string, session = capture.output(sessionInfo()),
  configs = configs, inference = "State WCR Webb; municipal-only absorption plus explicit year nuisance for global year FE",
  plan = "Datos/metadata/wooldridge_ihs_fe_analysis_plan_2026_10_08.md", protected_files = length(protected)),
  file.path(root, "Datos/metadata/wooldridge_ihs_fe_runtime_2026_10_08.json"), pretty = TRUE, auto_unbox = TRUE)
stopifnot(all(vapply(names(protected), function(p) identical(digest::digest(file=p, algo="sha256"),
                                                          unname(protected[[p]])), logical(1))))
