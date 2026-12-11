# Reuses the equations of script81 in prespecified comparable samples.
source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("data.table", "arrow", "fixest", "fwildclusterboot", "dqrng", "contdid", "jsonlite", "digest"))
source(file.path("Codigo", "utils", "wooldridge_wild_pretrend.R"), encoding = "UTF-8")
fixest::setFixest_nthreads(1)
args <- commandArgs(trailingOnly = TRUE)
arg <- function(name, default) {
  x <- sub(paste0("^--", name, "="), "", grep(paste0("^--", name, "="), args, value = TRUE))
  stopifnot(length(x) <= 1L)
  if (length(x)) x else default
}
sample_id <- arg("sample", "matched_state")
window_id <- arg("window", "full")
stopifnot(sample_id %in% c("original", "marginal_support", "matched_state"),
  window_id %in% c("full", "early_2021", "late_2022_2024"))
reuse_original <- "--reuse-original" %in% args
stopifnot(!reuse_original || (sample_id == "original" && window_id == "full"))
base_out <- file.path(processed_dir, "models", "veb_comparability_2026_10_26")
out <- file.path(base_out, sample_id, window_id)
fit_dir <- file.path(out, "fits")
dir.create(fit_dir, recursive = TRUE, showWarnings = FALSE)
input <- file.path(model_inputs_dir, "veb_fortaseg_exploratory_panel.parquet")
membership_path <- file.path(processed_dir, "diagnostics/veb_comparability_2026_10_26/sample/sample_membership.csv")
plan <- file.path(root, "Datos/metadata/veb_comparability_capture_plan_2026_10_26.md")
script <- file.path(root, "Codigo/04_analysis/85_veb_comparable_models.R")
extra_path <- file.path(processed_dir, "diagnostics/veb_comparability_2026_10_26/capture/municipality_year_capture_outcomes.csv")
B <- 9999L
seed_base <- 20261026L + match(sample_id, c("original", "marginal_support", "matched_state")) * 1000000L +
  match(window_id, c("full", "early_2021", "late_2022_2024")) * 100000L
pre_years <- 2018:2020
post_years <- switch(window_id, full = 2021:2024, early_2021 = 2021L, late_2022_2024 = 2022:2024)
years <- c(pre_years, post_years)
reference_year <- 2020L
main_outcomes <- c("mayor_attacks", "mayor_murders", "all_political_events", "mayor_attacks_any_category")
outcomes <- c(main_outcomes, "registry_lethal", "registry_severe")
requested <- sub("^--outcome=", "", grep("^--outcome=", args, value = TRUE))
stopifnot(length(requested) == 1L, requested %in% outcomes)
specs <- if (requested %in% main_outcomes) c("conditional_intensity", "conditional_extensive_intensive",
  "heterogeneous_slopes", "heterogeneous_cohort_trend") else "heterogeneous_slopes"
base_vars <- c("log_population_2015", "marginalization_2015", "log_revenue_pc_2015")
z_vars <- c("z_population", "z_marginalization", "z_revenue")
paths <- c(input, membership_path, plan, script, file.path(root, "Codigo/utils/wooldridge_wild_pretrend.R"),
  file.path(root, "Codigo/03_build_panel/83_veb_comparable_samples.R"),
  file.path(base_out, "protected_files_sha256.json"))
if (!requested %in% main_outcomes) paths <- c(paths, extra_path)
legacy_path <- file.path(processed_dir, "models/veb_fortaseg_2026_10_26/fits", paste0(requested, ".rds"))
if (reuse_original) paths <- c(paths, legacy_path)
stopifnot(all(file.exists(paths)))
signature <- list(sha256 = setNames(vapply(paths, function(p) digest::digest(file = p, algo = "sha256"), character(1)), paths),
  sample_id = sample_id, window_id = window_id, pre_years = pre_years, post_years = post_years,
  B = B, seed_base = seed_base, reuse_original = reuse_original,
  versions = setNames(vapply(c("fixest", "contdid", "fwildclusterboot"), function(p) as.character(packageVersion(p)), character(1)),
    c("fixest", "contdid", "fwildclusterboot")))
protected <- jsonlite::read_json(file.path(base_out, "protected_files_sha256.json"), simplifyVector = TRUE)
check_protected <- function() stopifnot(all(vapply(names(protected), function(p)
  identical(digest::digest(file = file.path(root, p), algo = "sha256"), unname(protected[[p]])), logical(1))))
check_protected()
stopifnot(length(requested) == 1L)
outcome <- requested[[1]]
target <- file.path(fit_dir, paste0(outcome, ".rds"))
if (file.exists(target)) {
  cached <- readRDS(target)
  if (identical(cached$signature, signature)) { message("Reuse ", outcome); quit(save = "no") }
}
seed <- seed_base + match(outcome, outcomes) * 10000L
panel <- as.data.table(arrow::read_parquet(input))
members <- fread(membership_path, colClasses = c(cvegeo = "character"))
sample_value <- sample_id
selected <- members[sample_id == sample_value]
stopifnot(nrow(selected) > 0L, !anyDuplicated(selected$cvegeo), all(selected$weight == 1))
if (!outcome %in% main_outcomes) {
  extra <- fread(extra_path, colClasses = c(cvegeo = "character"))
  stopifnot(!anyDuplicated(extra[, .(cvegeo, year)]))
  panel <- merge(panel, extra[, c("cvegeo", "year", "registry_lethal", "registry_severe"), with = FALSE],
    by = c("cvegeo", "year"), all.x = TRUE, sort = FALSE)
  # The extra file is a complete 2018--2024 grid; 2025 is outside every analysis.
  stopifnot(!anyNA(panel[year %in% years, get(outcome)]))
}
panel[, included_fe := included_fe & cvegeo %in% selected$cvegeo]
panel[, post := as.integer(year %in% post_years)]
dt <- copy(panel[included_fe == TRUE & year %in% years])
stopifnot(uniqueN(dt$cvegeo) == nrow(selected), nrow(dt) == nrow(selected) * length(years),
  !anyDuplicated(dt[, .(cvegeo, year)]), all(dt$year %in% years),
  all(dt$past_only == 0L), all(dt$cve_ent != "09"))
units <- unique(dt[, c("cvegeo", "cve_ent", "treated", "dose", base_vars), with = FALSE])
centers <- units[treated == 1L, lapply(.SD, mean), .SDcols = base_vars]
scales <- units[, lapply(.SD, sd), .SDcols = base_vars]
mean_dose <- units[treated == 1L, mean(dose)]
for (j in seq_along(base_vars)) dt[, (z_vars[j]) := (get(base_vars[j]) - centers[[j]]) / scales[[j]]]
dt[, `:=`(intensity = treated * (dose - mean_dose), y = as.numeric(get(outcome)))]
warnings_seen <- data.table(outcome = character(), operation = character(), warning = character())
failures <- data.table(outcome = character(), operation = character(), error = character())
operation <- ""
attempt <- function(label, expression) {
  operation <<- label
  tryCatch(withCallingHandlers(expression, warning = function(w) {
    warnings_seen <<- rbind(warnings_seen, data.table(outcome = outcome, operation = label, warning = conditionMessage(w)))
  }), error = function(e) {
    failures <<- rbind(failures, data.table(outcome = outcome, operation = label, error = conditionMessage(e)))
    message("FAILED ", outcome, "/", label, ": ", conditionMessage(e))
    NULL
  })
}
results <- list(); fit_objects <- list(); pretests <- list(); curves <- list()
leave_one_state <- list()
if (reuse_original) {
  legacy <- readRDS(legacy_path)
  stopifnot(setequal(legacy$sample_units$cvegeo, units$cvegeo),
    identical(unname(legacy$signature$sha256[[input]]), digest::digest(file = input, algo = "sha256")),
    isTRUE(all.equal(legacy$centers, centers)), isTRUE(all.equal(legacy$scales, scales)),
    isTRUE(all.equal(legacy$mean_positive_dose, mean_dose)))
  results[[1L]] <- legacy$results[family != "RD" & !grepl("2025", spec_id)]
  fit_objects <- legacy$fits[!grepl("^RD_|2025", names(legacy$fits))]
  pretests[[1L]] <- legacy$pretests
  curves[[1L]] <- legacy$curves
  warnings_seen <- legacy$warnings
  failures <- legacy$failures[!grepl("^RD|2025", operation)]
  specs <- character()
}
support <- dt[, .(municipalities = uniqueN(cvegeo), events = sum(y),
  municipalities_with_event = uniqueN(cvegeo[y > 0]), states_with_event = uniqueN(cve_ent[y > 0])), by = .(treated, year)]
support[, outcome := outcome]
ssc <- fixest::ssc(adj = FALSE, cluster.adj = TRUE, fixef.K = "none", t.df = "min")

design <- function(spec) {
  d <- copy(dt)
  basis <- if (spec == "conditional_intensity") "dose" else c("treated", "intensity")
  if (spec %in% c("heterogeneous_slopes", "heterogeneous_cohort_trend")) for (b in c("treated", "intensity")) for (z in z_vars) {
    name <- paste(b, z, sep = "_")
    d[, (name) := get(b) * get(z)]
    basis <- c(basis, name)
  }
  terms <- list()
  add <- function(vars, yrs, role) for (v in vars) for (yr in yrs) {
    name <- paste0(role, "_", v, "_y", yr)
    d[, (name) := get(v) * as.integer(year == yr)]
    terms[[length(terms) + 1L]] <<- data.table(term = name, basis = v, year = yr, role = role)
  }
  effect_years <- if (spec == "heterogeneous_cohort_trend") post_years else setdiff(years, reference_year)
  add(basis, effect_years, "effect")
  add(z_vars, setdiff(years, reference_year), "control")
  if (spec == "heterogeneous_cohort_trend") {
    d[, cohort_trend := treated * (year - reference_year)]
    terms[[length(terms) + 1L]] <- data.table(term = "cohort_trend", basis = "treated", year = NA_integer_, role = "trend")
  }
  terms <- rbindlist(terms)
  u <- unique(d[, unique(c("cvegeo", "treated", basis)), with = FALSE])
  weights <- u[treated == 1L, lapply(.SD, mean), .SDcols = basis]
  C <- matrix(0, length(effect_years), nrow(terms), dimnames = list(as.character(effect_years), terms$term))
  for (yr in effect_years) for (b in basis) C[as.character(yr), paste0("effect_", b, "_y", yr)] <- weights[[b]]
  C <- rbind(C, post_average_vs_2020 = colMeans(C[as.character(post_years), , drop = FALSE]))
  if (spec != "heterogeneous_cohort_trend") C <- rbind(C,
    post_minus_pre = C["post_average_vs_2020", ] - colSums(C[as.character(setdiff(pre_years, reference_year)), , drop = FALSE]) / length(pre_years))
  list(data = d, terms = terms, contrasts = C)
}
freeze_lm <- function(fit, data) {
  # boottest reconstructs the model call. Freeze its data/formula so a saved
  # fit cannot accidentally refer to a later loop's bd/X objects.
  fit$call$data <- as.data.frame(data)
  fit$call$formula <- formula(fit)
  fit
}
wild_test <- function(fwl, contrast, boot_seed) {
  active <- abs(contrast) > 1e-14
  set.seed(boot_seed); dqrng::dqset.seed(boot_seed)
  fwildclusterboot::boottest(fwl, param = names(contrast)[active], R = contrast[active], r = 0,
    clustid = "cve_ent", B = B, type = "webb", impose_null = TRUE, bootstrap_type = "fnw11",
    engine = "R", conf_int = FALSE, nthreads = 1,
    ssc = fwildclusterboot::boot_ssc(adj = FALSE, cluster.adj = TRUE, fixef.K = "none"))
}
contrast_row <- function(fit, C, contrast, family, spec_id, boot = NULL, n = nrow(dt), ids = uniqueN(dt$cvegeo)) {
  beta <- coef(fit); V <- vcov(fit)
  estimate <- as.numeric(C %*% beta)
  se <- sqrt(as.numeric(C %*% V %*% C))
  G <- uniqueN(dt$cve_ent)
  valid <- is.finite(estimate) && is.finite(se) && se > 0 && G > 1L
  data.table(outcome = outcome, family = family, spec_id = spec_id, contrast = contrast,
    event_year = if (grepl("^[0-9]{4}$", contrast)) as.integer(contrast) else NA_integer_,
    estimate = if (valid) estimate else NA_real_, std_error = if (valid) se else NA_real_,
    raw_estimate = estimate, raw_std_error = se,
    ci_low = if (valid) estimate - qt(.975, G - 1L) * se else NA_real_,
    ci_high = if (valid) estimate + qt(.975, G - 1L) * se else NA_real_,
    p_value = if (valid) 2 * pt(-abs(estimate / se), G - 1L) else NA_real_,
    wild_p = if (is.null(boot) || !valid) NA_real_ else as.numeric(fwildclusterboot::pval(boot)),
    bootstrap_status = if (is.null(boot)) "not_available_or_not_requested" else "estimated",
    nobs = n, municipalities = ids, recipients = sum(units$treated), states = G,
    unit = "recorded_events_per_municipality_year", status = if (valid) "estimated" else "degenerate_inference")
}

for (j in seq_along(specs)) {
  spec <- specs[j]
  bundle <- attempt(paste0("Wooldridge/", spec), {
    de <- design(spec); d <- de$data
    fit <- fixest::feols(as.formula(paste("y ~", paste(de$terms$term, collapse = " + "), "| cvegeo + state_year")),
      data = d, vcov = ~cve_ent, ssc = ssc, fixef.rm = "none", demeaned = TRUE, nthreads = 1)
    stopifnot(nobs(fit) == nrow(d), identical(names(coef(fit)), de$terms$term))
    X <- fit$X_demeaned; y <- fit$y_demeaned
    bd <- as.data.frame(X); bd$y <- y; bd$cve_ent <- d$cve_ent
    fwl <- lm(as.formula(paste("y ~ 0 +", paste(colnames(X), collapse = " + "))), data = bd)
    fwl <- freeze_lm(fwl, bd)
    stopifnot(max(abs(coef(fwl) - coef(fit))) < 1e-7, max(abs(residuals(fwl) - residuals(fit))) < 1e-7)
    boot_objects <- list()
    for (k in seq_len(nrow(de$contrasts))) {
      name <- rownames(de$contrasts)[k]
      C <- de$contrasts[k, ]
      boot <- if (grepl("^post_", name)) attempt(paste(spec, name, "wild", sep = "/"),
        wild_test(fwl, C, seed + j * 100L + k)) else NULL
      results[[length(results) + 1L]] <- contrast_row(fit, C, name, "Wooldridge", spec, boot)
      if (!is.null(boot)) boot_objects[[name]] <- boot
    }
    if (spec != "heterogeneous_cohort_trend") {
      leads <- as.character(setdiff(pre_years, reference_year))
      effect_terms <- de$terms[role == "effect" & year < reference_year, term]
      all_leads <- matrix(0, length(effect_terms), ncol(X), dimnames = list(effect_terms, colnames(X)))
      all_leads[cbind(seq_along(effect_terms), match(effect_terms, colnames(X)))] <- 1
      restrictions <- list(mean_recipient_leads = de$contrasts[leads, , drop = FALSE], all_exposure_leads = all_leads)
      for (k in seq_along(restrictions)) {
        b <- wooldridge_wild_pretrend(X, y, d$cve_ent, restrictions[[k]], B = B, seed = seed + j * 100L + 50L + k)
        pretests[[length(pretests) + 1L]] <- data.table(outcome = outcome, family = "Wooldridge", spec_id = spec,
          test = names(restrictions)[k], restrictions = nrow(restrictions[[k]]), wild_p = b$p_value,
          statistic = b$max_t, status = b$status, detail = b$failure_message, B = B, seed = b$seed)
        boot_objects[[paste0("pre_", names(restrictions)[k])]] <- b
      }
    }
    list(fit = fit, fwl = fwl, contrasts = de$contrasts, terms = de$terms,
      X = X, y = y, municipality = d$cvegeo, year = d$year, state = d$cve_ent, boots = boot_objects)
  })
  fit_objects[[paste0("Wooldridge_", spec)]] <- bundle
  message("Finished ", outcome, " / ", spec)
}

# Same pre/post population as the conditional models; CGBS itself is unconditional.
cgbs <- if (reuse_original) legacy$fits$CGBS else attempt("CGBS_CCK", {
  collapsed <- dt[, .(pre = mean(y[year %in% pre_years]), post = mean(y[year %in% post_years])),
    by = .(cvegeo, cve_ent, dose, treated)]
  collapsed[, `:=`(id = .I, delta = post - pre)]
  two <- rbind(collapsed[, .(id, period = 1L, G = fifelse(treated == 1L, 2L, 0L), D = dose, Y = pre)],
    collapsed[, .(id, period = 2L, G = fifelse(treated == 1L, 2L, 0L), D = dose, Y = post)])
  setorder(two, id, period)
  set.seed(seed + 1000L)
  fit <- contdid::cont_did(yname = "Y", tname = "period", idname = "id", dname = "D", gname = "G",
    data = as.data.frame(two), target_parameter = "level", aggregation = "dose", treatment_type = "continuous",
    dose_est_method = "cck", control_group = "nevertreated", alp = .05, biters = 999L, cband = TRUE)
  sm <- summary(fit)
  oracle <- collapsed[treated == 1L, mean(delta)] - collapsed[treated == 0L, mean(delta)]
  stopifnot(is.finite(sm$overall_att), abs(sm$overall_att - oracle) < 1e-8)
  se <- as.numeric(sm$overall_att_se)
  stopifnot(is.finite(se), se > 0)
  results[[length(results) + 1L]] <- data.table(outcome = outcome, family = "CGBS_CCK", spec_id = "unconditional_common_sample",
    contrast = "post_minus_pre", event_year = NA_integer_, estimate = as.numeric(sm$overall_att), std_error = se,
    ci_low = sm$overall_att - qnorm(.975) * se, ci_high = sm$overall_att + qnorm(.975) * se,
    p_value = 2 * pnorm(-abs(sm$overall_att / se)), wild_p = NA_real_,
    bootstrap_status = "package_dose_curve_999_draws_overall_IF_se", nobs = nrow(two), municipalities = nrow(collapsed),
    recipients = sum(collapsed$treated), states = uniqueN(collapsed$cve_ent),
    unit = "recorded_events_per_municipality_year", oracle_discrepancy = sm$overall_att - oracle, status = "estimated")
  curves[[1L]] <- data.table(outcome = outcome, dose = as.numeric(sm$dose), estimate = as.numeric(sm$att.d),
    std_error = as.numeric(sm$att.d_se), uniform_critical_value = as.numeric(sm$att.d_crit.val))
  list(fit = fit, collapsed = collapsed, two_period = two, summary = sm)
})
fit_objects$CGBS <- cgbs

# The scalar CGBS estimand is a difference of mean municipal changes. Its
# state inference is computed directly, without changing the point estimate
# or relying on a well-supported dose curve in a small matched sample.
state_aggregate <- function(before, after, family, contrast, boot_seed) {
  collapsed <- dt[, .(pre = mean(y[year %in% before]), post = mean(y[year %in% after])),
    by = .(cvegeo, cve_ent, treated, dose)]
  collapsed[, delta := post - pre]
  stopifnot(all(is.finite(collapsed$delta)), uniqueN(collapsed$treated) == 2L)
  oracle <- collapsed[treated == 1L, mean(delta)] - collapsed[treated == 0L, mean(delta)]
  fit <- fixest::feols(delta ~ treated, data = collapsed, vcov = ~cve_ent,
    ssc = ssc, nthreads = 1)
  fwl <- lm(delta ~ treated, data = as.data.frame(collapsed))
  fwl <- freeze_lm(fwl, collapsed)
  stopifnot(max(abs(coef(fit) - coef(fwl))) < 1e-8,
    abs(coef(fit)[["treated"]] - oracle) < 1e-8,
    is.finite(vcov(fit)["treated", "treated"]), vcov(fit)["treated", "treated"] > 0)
  C <- setNames(as.numeric(names(coef(fit)) == "treated"), names(coef(fit)))
  boot <- attempt(paste0(family, "/wild"), wild_test(fwl, C, boot_seed))
  row <- contrast_row(fit, C, contrast, family, "unconditional_state_inference", boot,
    nrow(collapsed), nrow(collapsed))
  row[, `:=`(oracle_discrepancy = estimate - oracle, source_panel_observations = nrow(dt))]
  if (family == "CGBS_aggregate_state" && !is.null(cgbs))
    stopifnot(abs(oracle - cgbs$summary$overall_att) < 1e-8)
  results[[length(results) + 1L]] <<- row
  if (outcome == "all_political_events" && family == "CGBS_aggregate_state") {
    loo <- rbindlist(lapply(sort(unique(collapsed$cve_ent)), function(st) {
      z <- collapsed[cve_ent != st]
      data.table(removed_state = st, estimate = z[treated == 1L, mean(delta)] - z[treated == 0L, mean(delta)],
        municipalities = nrow(z), recipients = sum(z$treated), states = uniqueN(z$cve_ent))
    }))
    loo[, `:=`(outcome = outcome, full_estimate = oracle)]
    leave_one_state[[length(leave_one_state) + 1L]] <<- loo
  }
  list(fit = fit, fwl = fwl, boot = boot, contrasts = matrix(C, 1L, dimnames = list(contrast, names(C))),
    X = model.matrix(fwl), y = collapsed$delta, state = collapsed$cve_ent,
    municipality = collapsed$cvegeo, collapsed = collapsed)
}
fit_objects$CGBS_aggregate_state <- attempt("CGBS_aggregate_state",
  state_aggregate(pre_years, post_years, "CGBS_aggregate_state", "post_minus_pre", seed + 2000L))

if (window_id == "full" && sample_id %in% c("original", "matched_state") && outcome == "all_political_events") {
  # This is a differential change between observation regimes, not a causal
  # effect of capture. It also contains elapsed treatment and calendar effects.
  fit_objects$capture_gap_state <- attempt("capture_gap_state",
    state_aggregate(2021L, 2022:2024, "capture_gap_state", "late_minus_2021", seed + 2100L))
  z <- fit_objects$Wooldridge_heterogeneous_slopes
  if (!is.null(z)) attempt("Wooldridge/capture_gap", {
    frozen_data <- as.data.frame(z$X); frozen_data$y <- z$y; frozen_data$cve_ent <- z$state
    z$fwl <- freeze_lm(z$fwl, frozen_data)
    C <- colMeans(z$contrasts[as.character(2022:2024), , drop = FALSE]) - z$contrasts["2021", ]
    boot <- attempt("Wooldridge/capture_gap/wild", wild_test(z$fwl, C, seed + 2200L))
    results[[length(results) + 1L]] <- contrast_row(z$fit, C, "late_minus_2021", "Wooldridge", "heterogeneous_slopes", boot)
    z$contrasts <- rbind(z$contrasts, late_minus_2021 = C)
    z$boots$late_minus_2021 <- boot
    fit_objects$Wooldridge_heterogeneous_slopes <- z
  })
}

# Count-model and binary-DiD checks. Their sample and estimand are recorded.
for (end_year in if (!reuse_original && outcome %in% main_outcomes) max(post_years) else integer()) attempt(paste0("binary_DiD_", end_year), {
  d <- copy(panel[included_fe == TRUE & year %in% years])
  d[, `:=`(y = as.numeric(get(outcome)), post_treated = post * treated)]
  for (k in seq_along(base_vars)) d[, (z_vars[k]) := (get(base_vars[k]) - centers[[k]]) / scales[[k]]]
  ctrl <- character()
  for (z in z_vars) for (yr in setdiff(years, reference_year)) {
    name <- paste0("control_", z, "_y", yr); d[, (name) := get(z) * as.integer(year == yr)]; ctrl <- c(ctrl, name)
  }
  rhs <- c("post_treated", ctrl)
  form <- as.formula(paste("y ~", paste(rhs, collapse = " + "), "| cvegeo + state_year"))
  fit <- fixest::feols(form, data = d, vcov = ~cve_ent, ssc = ssc, fixef.rm = "none", demeaned = TRUE, nthreads = 1)
  stopifnot(nobs(fit) == nrow(d), identical(names(coef(fit)), rhs), "post_treated" %in% names(coef(fit)))
  X <- fit$X_demeaned; bd <- as.data.frame(X); bd$y <- fit$y_demeaned; bd$cve_ent <- d$cve_ent
  stopifnot(qr(X)$rank == ncol(X))
  fwl <- lm(as.formula(paste("y ~ 0 +", paste(colnames(X), collapse = " + "))), data = bd)
  fwl <- freeze_lm(fwl, bd)
  stopifnot(max(abs(coef(fwl) - coef(fit))) < 1e-7, max(abs(residuals(fwl) - residuals(fit))) < 1e-7)
  C <- setNames(as.numeric(names(coef(fit)) == "post_treated"), names(coef(fit)))
  boot <- attempt(paste0("binary_DiD_wild_", end_year), wild_test(fwl, C, seed + end_year))
  results[[length(results) + 1L]] <- contrast_row(fit, C, "post_minus_pre", "binary_DiD",
    paste0("municipality_state_year_through_", end_year), boot, nrow(d), uniqueN(d$cvegeo))
  fit_objects[[paste0("binary_DiD_", end_year)]] <- list(fit = fit, fwl = fwl, boot = boot,
    X = X, y = fit$y_demeaned, municipality = d$cvegeo, year = d$year, state = d$cve_ent)
  if (TRUE) {
    d[, post_intensity := post * treated * (dose - mean_dose)]
    separated_treatment <- d[post_treated > 0, sum(y)] == 0L
    if (separated_treatment) {
      failures <<- rbind(failures, data.table(outcome = outcome, operation = "PPML",
        error = "No finite treatment coefficient: every exposed post-treatment observation has zero recorded events (separation)."))
    } else {
      pois <- attempt("PPML", fixest::fepois(as.formula(paste("y ~", paste(c("post_treated", "post_intensity", ctrl), collapse = " + "),
        "| cvegeo + state_year")), data = d, vcov = ~cve_ent, ssc = ssc, nthreads = 1))
      if (!is.null(pois)) {
        fit_objects$PPML <- pois
        pois_data <- d[fixest::obs(pois)]
        stopifnot(nrow(pois_data) == nobs(pois))
        converged <- isTRUE(pois$convStatus)
        if (!converged) failures <<- rbind(failures, data.table(outcome = outcome, operation = "PPML_convergence",
          error = "PPML did not converge. Numerical coefficients are retained as raw diagnostics, without inferential estimates."))
        missing_terms <- setdiff(c("post_treated", "post_intensity"), names(coef(pois)))
        if (length(missing_terms)) failures <<- rbind(failures, data.table(outcome = outcome, operation = "PPML_target_collinearity",
          error = paste("Unidentified target regressors removed by the estimator:", paste(missing_terms, collapse = ", "))))
        for (term in intersect(c("post_treated", "post_intensity"), names(coef(pois)))) {
          b <- coef(pois)[[term]]; se <- sqrt(vcov(pois)[term, term])
          valid <- converged && !length(missing_terms) && is.finite(b) && is.finite(se) && se > 0
          results[[length(results) + 1L]] <- data.table(outcome = outcome, family = "PPML", spec_id = "extensive_intensive",
            contrast = term, event_year = NA_integer_, estimate = if (valid) b else NA_real_,
            std_error = if (valid) se else NA_real_, raw_estimate = b, raw_std_error = se,
            ci_low = if (valid) b - qnorm(.975) * se else NA_real_,
            ci_high = if (valid) b + qnorm(.975) * se else NA_real_,
            p_value = if (valid) 2 * pnorm(-abs(b / se)) else NA_real_, wild_p = NA_real_, bootstrap_status = "not_requested",
            nobs = nobs(pois), municipalities = if (!is.null(pois$fixef_id)) uniqueN(pois$fixef_id$cvegeo) else NA_integer_,
            input_observations = nrow(d), observations_removed = nrow(d) - nobs(pois),
            recipients = uniqueN(pois_data[treated == 1L, cvegeo]),
            states = uniqueN(pois_data$cve_ent),
            unit = "log_conditional_count_ratio",
            nuisance_collinear_terms = paste(pois$collin.var, collapse = "; "),
            converged = converged, status = if (!converged) "not_converged" else if (length(missing_terms)) "target_not_identified" else if (!valid) "degenerate_inference" else "estimated")
        }
      }
    }
  }
})

check_protected()
bundle <- list(outcome = outcome, sample_id = sample_id, window_id = window_id, pre_years = pre_years, post_years = post_years, signature = signature, results = rbindlist(results, fill = TRUE),
  pretests = rbindlist(pretests, fill = TRUE), warnings = warnings_seen, failures = failures,
  support = support, curves = rbindlist(curves, fill = TRUE), leave_one_state = rbindlist(leave_one_state, fill = TRUE), fits = fit_objects,
  sample_units = units, selected_membership = selected, centers = centers, scales = scales, mean_positive_dose = mean_dose,
  seed = seed, B = B, unit = "recorded_events_per_municipality_year")
saveRDS(bundle, target)
message("Saved ", target, "; estimates=", nrow(bundle$results), "; failures=", nrow(failures))
