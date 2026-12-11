source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs_lotta"), file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("data.table", "arrow"))

# Outcome-blind assignment diagnostic, predeclared 2026-10-05. This is not an
# effect estimator for withdrawal. Every posterior uses conditionally independent
# Bernoulli municipalities; no state-clustered interpretation is warranted.
args <- commandArgs(trailingOnly = TRUE)
prepare_only <- "--prepare-only" %in% args
reprocess_only <- "--reprocess-only" %in% args
chosen <- sub("^--fit-id=", "", args[grepl("^--fit-id=", args)])
input_path <- file.path(model_inputs_dir, "fortaseg_population_rd_rule_year_panel.parquet")
script_path <- file.path(root, "Codigo/04_analysis/66_lotta_assignment_pilot.R")
plan_path <- file.path(root, "Datos/metadata/lotta_pilot_analysis_plan_2026_10_05.md")
expected_commit <- "1fc3a9204828502e0f6ceb3aa03d412d2b1bdbc3"
source_dir <- file.path(root, "tmp/lotta_code_review_2026_10_05", paste0("LoTTA-", expected_commit))
posterior_dir <- file.path(processed_dir, "models/lotta_assignment_posterior")
jags_executable <- file.path(root, "tmp/lotta_runtime_build_2026_10_05/jags_runtime/bin/jags")
if (file.exists(jags_executable)) Sys.setenv(PATH = paste(dirname(jags_executable), Sys.getenv("PATH"), sep = .Platform$path.sep))
dir.create(posterior_dir, recursive = TRUE, showWarnings = FALSE)
set.seed(20261005L)

specs <- data.table(kind = c("unknown", "unknown", "unknown", "fixed", "narrow"),
  eta = c(.05, .10, .20, .10, .10), lower = c(90000, 90000, 90000, 100000, 95000),
  upper = c(110000, 110000, 110000, 100000, 105000))
plan <- rbindlist(lapply(2019:2020, function(y) copy(specs)[, rule_year := y]))
plan[, `:=`(spec_index = .I, fit_id = sprintf("rule%d_%s_eta%02d", rule_year, kind, as.integer(100 * eta)),
  domain_lower = 55000, domain_upper = 145000, n_min = 25L, n_chains = 4L,
  adapt_initial = 2000L, burnin_initial = 5000L, sample_initial = 10000L,
  rhat_max = 1.01, ess_min = 1000, max_attempts = 3L)]
plan[, seed_initial := 20261005L + 100L * spec_index + 1L]
stopifnot(!anyDuplicated(plan$fit_id), !length(chosen) || all(chosen %in% plan$fit_id))
write_tabular(plan, "models/lotta_assignment_fit_plan")

input <- as.data.table(arrow::read_parquet(input_path))
stopifnot(all(c("cvegeo", "cve_ent", "rule_year", "population", "received_fortaseg", "amount_nominal") %in% names(input)),
  !anyDuplicated(input[, .(cvegeo, rule_year)]), setequal(input$rule_year, 2019:2020),
  all(is.finite(input$population)), all(is.finite(input$received_fortaseg)),
  all(input$received_fortaseg %in% 0:1), all(input$received_fortaseg == (input$amount_nominal > 0)))
dat <- input[population >= 55000 & population <= 145000,
  .(cvegeo, cve_ent, rule_year, population, assignment = as.integer(received_fortaseg), amount_nominal)]
setorder(dat, rule_year, population, cvegeo)
write_tabular(dat, "diagnostics/lotta_assignment_samples")
input_summary <- dat[, .(municipalities = .N, treated = sum(assignment),
  n_left = sum(population < 100000), treated_left = sum(assignment[population < 100000]),
  n_right = sum(population >= 100000), treated_right = sum(assignment[population >= 100000]),
  states = uniqueN(cve_ent), unique_scores = uniqueN(population),
  min_population = min(population), max_population = max(population),
  max_score_below_100k = max(population[population < 100000]),
  min_score_above_100k = min(population[population >= 100000])), by = rule_year]
write_tabular(input_summary, "diagnostics/lotta_assignment_input_summary")

hash_paths <- c(input_path, script_path, plan_path,
  jags_executable, list.files(source_dir, recursive = TRUE, full.names = TRUE))
hash_paths <- hash_paths[file.exists(hash_paths) & !dir.exists(hash_paths)]
manifest <- data.table(path = sub(paste0(root, "/"), "", hash_paths, fixed = TRUE),
  md5 = unname(tools::md5sum(hash_paths)), bytes = file.info(hash_paths)$size)
write_tabular(manifest, "diagnostics/lotta_assignment_source_manifest")
versions <- data.table(package = c("LoTTA", "runjags", "rjags", "posterior", "coda", "bayestestR", "ggplot2", "ggpubr", "arrow", "data.table"))
versions[, installed := vapply(package, requireNamespace, logical(1), quietly = TRUE)]
versions[, version := vapply(package, function(p) if (requireNamespace(p, quietly = TRUE))
  as.character(utils::packageVersion(p)) else NA_character_, character(1))]
write_tabular(versions, "diagnostics/lotta_assignment_package_versions")
writeLines(c(capture.output(sessionInfo()), paste("Expected LoTTA commit:", expected_commit),
  paste("JAGS executable:", Sys.which("jags"))), file.path(processed_dir, "diagnostics/lotta_assignment_session_info.txt"))
if (prepare_only) {
  message("Preparation only: assignment sample, fixed plan and source manifest written; no model fit.")
  quit(save = "no", status = 0L)
}
stopifnot(file.exists(plan_path))
load_required_packages(c("LoTTA", "runjags", "posterior", "coda", "bayestestR"))
stopifnot(file.exists(jags_executable))
runjags::runjags.options(jagspath = jags_executable)
stopifnot(as.character(packageVersion("LoTTA")) == "0.1.0")
installed_desc <- utils::packageDescription("LoTTA")
recorded_sha <- unname(installed_desc[["RemoteSha"]])
if (length(recorded_sha) && !is.na(recorded_sha) && recorded_sha != expected_commit)
  stop("Installed LoTTA RemoteSha does not match the audited commit.")
source_nodes <- parse(file.path(source_dir, "R/functions_main.R"))
source_treatment <- Filter(function(n) is.call(n) && identical(n[[1]], as.name("<-")) &&
  identical(n[[2]], as.name("LoTTA_treatment")), source_nodes)[[1]][[3]]
stopifnot(identical(deparse(body(LoTTA::LoTTA_treatment)), deparse(source_treatment[[3]])))
for (f in c("LoTTA_treatment_CONT.txt", "LoTTA_treatment_c.txt", "cutoff_initial_CONT.txt")) {
  stopifnot(identical(unname(tools::md5sum(system.file("models", f, package = "LoTTA"))),
    unname(tools::md5sum(file.path(source_dir, "inst/models", f)))))
}

# Independent shape-free plots must not be described as a test of a jump.
# The two smooth logistic diagnostics are both retained, never selected by AIC.
breaks <- c(55000, seq(60000, 140000, by = 10000), 145000)
bin_number <- function(x) findInterval(x, breaks, rightmost.closed = TRUE, all.inside = TRUE)
no_jump_models <- list(); no_jump_bins <- list()
for (year in 2019:2020) {
  d <- copy(dat[rule_year == year]); d[, scaled_population := (population - 100000) / 10000]
  for (degree in c(1L, 3L)) {
    warnings_seen <- character(); error_seen <- NA_character_
    formula <- if (degree == 1L) assignment ~ scaled_population else
      assignment ~ scaled_population + I(scaled_population^2) + I(scaled_population^3)
    fit <- tryCatch(withCallingHandlers(glm(formula, data = d, family = binomial()),
      warning = function(w) warnings_seen <<- c(warnings_seen, conditionMessage(w))),
      error = function(e) { error_seen <<- conditionMessage(e); NULL })
    ok <- !is.null(fit) && isTRUE(fit$converged) && all(is.finite(fit$fitted.values))
    no_jump_models[[length(no_jump_models) + 1L]] <- data.table(rule_year = year, degree = degree,
      status = if (ok) "completed" else "failed", converged = if (is.null(fit)) FALSE else fit$converged,
      deviance = if (is.null(fit)) NA_real_ else fit$deviance, n = nrow(d),
      warnings = paste(unique(warnings_seen), collapse = " | "), error = error_seen)
    if (!is.null(fit)) {
      d[, `:=`(bin = bin_number(population), fitted_probability = fit$fitted.values)]
      tab <- d[, .(n = .N, assigned = sum(assignment), observed_rate = mean(assignment),
        fitted_rate = mean(fitted_probability), pearson_residual = (sum(assignment) - sum(fitted_probability)) /
          sqrt(sum(fitted_probability * (1 - fitted_probability)) + 1e-9)), by = bin]
      tab[, `:=`(rule_year = year, degree = degree, lower = breaks[bin], upper = breaks[bin + 1L])]
      no_jump_bins[[length(no_jump_bins) + 1L]] <- tab
    }
  }
}
write_tabular(rbindlist(no_jump_models), "diagnostics/lotta_assignment_nojump_models")
write_tabular(rbindlist(no_jump_bins), "diagnostics/lotta_assignment_nojump_bins")

signature <- list(input_md5 = unname(tools::md5sum(input_path)),
  script_md5 = unname(tools::md5sum(script_path)), plan_md5 = unname(tools::md5sum(plan_path)),
  package_commit = expected_commit, packages = versions)
original_code_md5 <- "ab70443af3e36fb4ff4c087aa437a04d"
original_code_path <- file.path(posterior_dir, "code_revisions", paste0("66_initial_", original_code_md5, ".R"))
compatible_signature <- function(s) {
  same_model_sources <- all(vapply(c("input_md5", "plan_md5", "package_commit"),
    function(k) identical(s[[k]], signature[[k]]), logical(1))) &&
    identical(as.data.frame(s$packages), as.data.frame(signature$packages))
  code_ok <- identical(s$script_md5, signature$script_md5) ||
    (identical(s$script_md5, original_code_md5) && file.exists(original_code_path) &&
      identical(unname(tools::md5sum(original_code_path)), original_code_md5))
  same_model_sources && code_ok
}
rounding_bound <- function(value, digits = 6L) {
  # Half a unit in the last retained significant decimal. The bound at a
  # rounded power of ten is conservative because its decimal exponent grew.
  ans <- numeric(length(value)); nonzero <- value != 0
  ans[nonzero] <- .5 * 10^(floor(log10(abs(value[nonzero]))) - digits + 1L)
  ans
}
linear_probability_bound <- function(a, b, x) {
  qa <- rounding_bound(a); qb <- rounding_bound(b); qx <- rounding_bound(x, 15L)
  abs(x) * qa + qb + (abs(a) + qa) * qx +
    16 * .Machine$double.eps * pmax(1, abs(a * x), abs(b))
}
# Deterministic full-precision arithmetic check, including the saturated edge
# observed in CODA. This is a postprocessing check, not a statistical fit.
smoke_x <- rep(seq(-.5, .5, length.out = 31), 3)
smoke_a <- rep(c(1.234567891e-7, .123456789123, .987654321234), each = 31)
smoke_b <- rep(c(1 - 6.172839456e-8, .234567891234, .5), each = 31)
smoke_true <- smoke_a * smoke_x + smoke_b
smoke_rounded <- signif(smoke_a, 6) * smoke_x + signif(smoke_b, 6)
smoke_bound <- linear_probability_bound(signif(smoke_a, 6), signif(smoke_b, 6), smoke_x)
stopifnot(all(smoke_true >= 0 & smoke_true <= 1), any(smoke_rounded > 1),
  all(abs(smoke_rounded - smoke_true) <= smoke_bound))
write_tabular(data.table(x = smoke_x, a_full = smoke_a, b_full = smoke_b,
  p_full = smoke_true, p_rounded = smoke_rounded, absolute_error = abs(smoke_rounded - smoke_true),
  derived_bound = smoke_bound, covered = abs(smoke_rounded - smoke_true) <= smoke_bound),
  "diagnostics/lotta_assignment_quantization_smoke")
draw_array <- function(fit) {
  chains <- lapply(fit$JAGS_output$mcmc, as.matrix)
  stopifnot(length(chains) == 4L, length(unique(vapply(chains, nrow, integer(1)))) == 1L,
    length(unique(vapply(chains, ncol, integer(1)))) == 1L,
    all(vapply(chains, function(z) identical(colnames(z), colnames(chains[[1]])), logical(1))))
  a <- array(NA_real_, c(nrow(chains[[1]]), length(chains), ncol(chains[[1]])),
    dimnames = list(iteration = NULL, chain = paste0("chain", 1:4), variable = colnames(chains[[1]])))
  for (ch in seq_along(chains)) a[, ch, ] <- chains[[ch]]
  stopifnot(all(is.finite(a)))
  a
}
diagnose <- function(fit, spec, attempt) {
  if (!is.list(fit) || is.null(fit$JAGS_output) || is.null(fit$Samples))
    stop("LoTTA returned initial values or malformed output, not a posterior fit.")
  a <- draw_array(fit)
  targets <- if (spec$kind == "fixed") "j" else c("c", "j")
  stopifnot(all(targets %in% dimnames(a)$variable))
  da <- posterior::as_draws_array(a)
  z <- as.data.table(posterior::summarise_draws(da, "rhat", "ess_bulk", "ess_tail"))
  z[, `:=`(fit_id = spec$fit_id, attempt = attempt,
    required_for_acceptance = variable %in% targets,
    passed = is.finite(rhat) & is.finite(ess_bulk) & is.finite(ess_tail) &
      rhat <= spec$rhat_max & ess_bulk >= spec$ess_min & ess_tail >= spec$ess_min)]
  z
}
posterior_summary <- function(fit, spec, attempt) {
  # Official Samples transforms the cutoff back to original population units.
  d <- as.data.table(fit$Samples)
  stopifnot(all(is.finite(as.matrix(d))), all(d$j >= spec$eta - 1e-10), all(d$j <= 1 + 1e-10))
  rbindlist(lapply(names(d), function(v) data.table(fit_id = spec$fit_id, attempt = attempt,
    rule_year = spec$rule_year, kind = spec$kind, eta = spec$eta, variable = v,
    draws = nrow(d), mean = mean(d[[v]]), median = median(d[[v]]), sd = sd(d[[v]]),
    q025 = unname(quantile(d[[v]], .025)), q975 = unname(quantile(d[[v]], .975)),
    mass_near_lower = if (v == "j") mean(d[[v]] <= spec$eta + .02) else mean(d[[v]] <= spec$lower + 500),
    mass_near_upper = if (v == "j") mean(d[[v]] >= .98) else mean(d[[v]] >= spec$upper - 500))))
}
predictive_check <- function(fit, spec, attempt, original) {
  a <- draw_array(fit)
  stopifnot(all(abs(a - signif(a, 6)) <= 8 * .Machine$double.eps * pmax(1, abs(a))))
  inds <- unique(round(seq(1, dim(a)[1], length.out = min(500L, dim(a)[1]))))
  selected <- do.call(rbind, lapply(1:4, function(ch) a[inds, ch, , drop = FALSE][, 1, ]))
  x <- fit$Normalized_data$x
  stopifnot(length(x) == nrow(original), all(abs(x * fit$Normalized_data$s_x + fit$Normalized_data$d_x - original$population) < 1e-6))
  c_known <- if (spec$kind == "fixed") fit$Normalized_data$c else NA_real_
  p <- matrix(NA_real_, nrow(selected), length(x))
  probability_bound <- p
  ambiguous_cut <- ambiguous_knots <- matrix(FALSE, nrow(selected), length(x))
  for (r in seq_len(nrow(selected))) {
    s <- selected[r, ]; cc <- if (spec$kind == "fixed") c_known else s["c"]
    left_near <- x < cc & x >= cc - s["k1t"]
    right_near <- x >= cc & x <= cc + s["k2t"]
    slope <- ifelse(x < cc, ifelse(left_near, s["a1lt"], s["a2lt"]),
      ifelse(right_near, s["a1rt"], s["a2rt"]))
    intercept <- ifelse(x < cc, ifelse(left_near, s["b1lt"], s["b2lt"]),
      ifelse(right_near, s["b1rt"], s["b2rt"]))
    p[r, ] <- slope * x + intercept
    probability_bound[r, ] <- linear_probability_bound(slope, intercept, x)
    qc <- if (spec$kind == "fixed") rounding_bound(cc, 15L) else rounding_bound(cc)
    qx <- rounding_bound(x, 15L)
    ambiguous_cut[r, ] <- abs(x - cc) <= qc + qx
    ambiguous_knots[r, ] <- abs(x - (cc - s["k1t"])) <= qc + rounding_bound(s["k1t"]) + qx |
      abs(x - (cc + s["k2t"])) <= qc + rounding_bound(s["k2t"]) + qx
  }
  stopifnot(all(is.finite(p)), all(p >= -probability_bound), all(p <= 1 + probability_bound))
  below <- p < 0; above <- p > 1
  max_adjustment <- max(pmax(-p, p - 1, 0))
  max_excess_to_bound <- max(pmax(-p, p - 1, 0) / probability_bound)
  # This bound addresses linear arithmetic only. Potential cut/knot
  # reclassification is retained as a separate diagnostic, never concealed.
  p <- pmin(pmax(p, 0), 1)
  set.seed(20261005L + 100L * spec$spec_index + attempt + 50000L)
  yrep <- matrix(rbinom(length(p), 1L, as.vector(p)), nrow(p), ncol(p))
  bins <- bin_number(original$population)
  tabs <- list(); tobs <- trep <- numeric(nrow(p))
  for (b in sort(unique(bins))) {
    ii <- which(bins == b); observed <- sum(original$assignment[ii])
    expected <- rowSums(p[, ii, drop = FALSE]); simulated <- rowSums(yrep[, ii, drop = FALSE])
    variance <- rowSums(p[, ii, drop = FALSE] * (1 - p[, ii, drop = FALSE]))
    tobs <- tobs + (observed - expected)^2 / (variance + 1e-9)
    trep <- trep + (simulated - expected)^2 / (variance + 1e-9)
    tabs[[length(tabs) + 1L]] <- data.table(fit_id = spec$fit_id, attempt = attempt,
      rule_year = spec$rule_year, bin = b, lower = breaks[b], upper = breaks[b + 1L],
      n = length(ii), assigned = observed, observed_rate = observed / length(ii),
      predicted_rate_mean = mean(expected) / length(ii),
      predicted_rate_q025 = unname(quantile(expected / length(ii), .025)),
      predicted_rate_q975 = unname(quantile(expected / length(ii), .975)),
      replicated_assigned_q025 = unname(quantile(simulated, .025)),
      replicated_assigned_q975 = unname(quantile(simulated, .975)),
      p_replicated_at_least_observed = mean(simulated >= observed), predictive_draws = nrow(p),
      ambiguous_cut_pairs = sum(ambiguous_cut[, ii, drop = FALSE]),
      ambiguous_knot_pairs = sum(ambiguous_knots[, ii, drop = FALSE]))
  }
  list(bins = rbindlist(tabs), summary = data.table(fit_id = spec$fit_id, attempt = attempt,
    pearson_posterior_predictive_tail = mean(trep >= tobs), predictive_draws = nrow(p),
    verified_coda_significant_digits = 6L, below_zero_pairs = sum(below), above_one_pairs = sum(above),
    max_probability_adjustment = max_adjustment, max_excess_to_derived_bound = max_excess_to_bound,
    ambiguous_cut_pairs = sum(ambiguous_cut), ambiguous_cut_draws = sum(rowSums(ambiguous_cut) > 0),
    ambiguous_knot_pairs = sum(ambiguous_knots), ambiguous_knot_draws = sum(rowSums(ambiguous_knots) > 0)),
    seed = 20261005L + 100L * spec$spec_index + attempt + 50000L)
}
trace_plot <- function(fit, spec, attempt, destination) {
  a <- draw_array(fit); targets <- if (spec$kind == "fixed") "j" else c("c", "j")
  png(destination, width = 1500, height = 650 * length(targets), res = 150)
  on.exit(dev.off(), add = TRUE)
  par(mfrow = c(length(targets), 1L), mar = c(4, 4, 3, 1))
  ii <- unique(round(seq(1, dim(a)[1], length.out = min(2000, dim(a)[1]))))
  for (v in targets) {
    z <- a[ii, , v]
    if (v == "c") z <- z * fit$Normalized_data$s_x + fit$Normalized_data$d_x
    matplot(ii, z, type = "l", lty = 1, col = c("#006D77", "#D55E00", "#7B3294", "#A68A00"),
      xlab = "Retained iteration (visual subsample only)", ylab = v,
      main = paste(spec$fit_id, "attempt", attempt))
    legend("topright", legend = paste("Chain", 1:4), lty = 1,
      col = c("#006D77", "#D55E00", "#7B3294", "#A68A00"), bty = "n", cex = .8)
  }
}

write_combined <- function() {
  files <- list.files(posterior_dir, pattern = "_result\\.rds$", recursive = TRUE, full.names = TRUE)
  if (!length(files)) return(invisible(NULL))
  preferred <- sub("_result\\.rds$", "_result_reprocessed.rds", files)
  files[file.exists(preferred)] <- preferred[file.exists(preferred)]
  objects <- lapply(files, readRDS)
  write_tabular(rbindlist(lapply(objects, `[[`, "record"), fill = TRUE), "models/lotta_assignment_attempts")
  for (pair in list(c("diagnostics", "models/lotta_assignment_chain_diagnostics"),
    c("summary", "models/lotta_assignment_posterior_summary"),
    c("ppc_bins", "diagnostics/lotta_assignment_ppc_bins"),
    c("ppc_summary", "diagnostics/lotta_assignment_ppc_summary"))) {
    z <- rbindlist(lapply(objects, `[[`, pair[1]), fill = TRUE)
    if (nrow(z)) {
      labels <- rbindlist(lapply(objects, function(o) o$record[, .(fit_id, attempt, status)]))
      z <- merge(z, labels, by = c("fit_id", "attempt"), all.x = TRUE)
      z[, inference_eligible := status == "completed"]
      write_tabular(z, pair[2])
    }
  }
}

if (reprocess_only) {
  originals <- list.files(posterior_dir, pattern = "_result\\.rds$", recursive = TRUE, full.names = TRUE)
  for (path in originals) {
    repaired_path <- sub("_result\\.rds$", "_result_reprocessed.rds", path)
    if (file.exists(repaired_path)) next
    old <- readRDS(path)
    if (!identical(old$signature$script_md5, original_code_md5)) next
    stopifnot(compatible_signature(old$signature), old$record$attempt == 1L,
      old$record$error == "max(p) <= 1 + 1e-10 is not TRUE")
    spec <- plan[fit_id == old$record$fit_id]
    d <- dat[rule_year == spec$rule_year]
    req <- readRDS(sub("_result\\.rds$", "_request.rds", path))
    stopifnot(identical(req$signature, old$signature), identical(req$args$x, d$population),
      identical(req$args$t, d$assignment), req$args$jlb == spec$eta,
      req$args$seed == spec$seed_initial, req$args$sample == 10000L,
      req$args$burnin == 5000L, req$args$adapt == 2000L, req$args$n.chains == 4L)
    expected_prior <- if (spec$kind == "fixed") 100000 else
      list(clb = spec$lower, cub = spec$upper, alpha = 1, beta = 1)
    stopifnot(identical(req$args$c_prior, expected_prior))
    native_path <- sub("_result\\.rds$", "_native.rds", path)
    fit <- readRDS(native_path)
    diagnostics <- diagnose(fit, spec, 1L)
    stopifnot(identical(as.data.frame(diagnostics), as.data.frame(old$diagnostics)))
    pp <- predictive_check(fit, spec, 1L, d)
    trace_plot(fit, spec, 1L, sub("_result\\.rds$", "_trace_reprocessed.png", path))
    repaired <- old
    repaired$record <- copy(old$record)
    repaired$record[, `:=`(status = if (all(diagnostics[required_for_acceptance == TRUE, passed])) "completed" else "diagnostics_failed",
      error = NA_character_, processing_revision = "coda_quantization_v1")]
    repaired$diagnostics <- diagnostics
    repaired$summary <- posterior_summary(fit, spec, 1L)
    repaired$ppc_bins <- pp$bins; repaired$ppc_summary <- pp$summary
    repaired$processing_signature <- list(script_md5 = signature$script_md5,
      original_result_md5 = unname(tools::md5sum(path)), native_md5 = unname(tools::md5sum(native_path)),
      original_request_md5 = unname(tools::md5sum(sub("_result\\.rds$", "_request.rds", path))),
      processed_utc = format(Sys.time(), tz = "UTC", usetz = TRUE))
    saveRDS(repaired, repaired_path)
    message("Reprocessed without resampling: ", spec$fit_id, "; ", repaired$record$status)
  }
  write_combined()
  quit(save = "no", status = 0L)
}

for (i in seq_len(nrow(plan))) {
  spec <- plan[i]
  if (length(chosen) && !spec$fit_id %in% chosen) next
  d <- dat[rule_year == spec$rule_year]
  fit_dir <- file.path(posterior_dir, spec$fit_id)
  dir.create(fit_dir, recursive = TRUE, showWarnings = FALSE)
  for (attempt in 1:3) {
    destination <- file.path(fit_dir, sprintf("attempt_%02d_result.rds", attempt))
    if (file.exists(destination)) {
      reprocessed <- sub("_result\\.rds$", "_result_reprocessed.rds", destination)
      prior_result <- readRDS(if (file.exists(reprocessed)) reprocessed else destination)
      stopifnot(compatible_signature(prior_result$signature))
      if (prior_result$record$status != "diagnostics_failed") break
      next
    }
    seed <- 20261005L + 100L * spec$spec_index + attempt
    multiplier <- 2L^(attempt - 1L)
    c_prior <- if (spec$kind == "fixed") 100000 else list(clb = spec$lower, cub = spec$upper, alpha = 1, beta = 1)
    call_args <- list(x = d$population, t = d$assignment, c_prior = c_prior, jlb = spec$eta,
      n_min = 25L, normalize = TRUE, n.chains = 4L, adapt = 2000L * multiplier,
      burnin = 5000L * multiplier, sample = 10000L * multiplier, seed = seed, method = "parallel")
    started <- Sys.time(); warnings_seen <- character(); error_seen <- NA_character_
    request_path <- file.path(fit_dir, sprintf("attempt_%02d_request.rds", attempt))
    if (file.exists(request_path)) stop("Incomplete earlier attempt is retained at ", request_path,
      "; inspect it before authorizing another execution. Nothing was overwritten.")
    saveRDS(list(spec = spec, attempt = attempt, args = call_args, signature = signature, started = started),
      request_path)
    message("Starting ", spec$fit_id, " attempt ", attempt, "; seed ", seed)
    fit <- tryCatch(withCallingHandlers(do.call(LoTTA::LoTTA_treatment, call_args),
      warning = function(w) warnings_seen <<- c(warnings_seen, conditionMessage(w))),
      error = function(e) { error_seen <<- conditionMessage(e); NULL })
    # Save native object before any downstream summaries, including malformed
    # initial-values returns. Failed diagnostics never erase successful samples.
    saveRDS(fit, file.path(fit_dir, sprintf("attempt_%02d_native.rds", attempt)))
    diagnostics <- summary <- ppc_bins <- ppc_summary <- NULL
    status <- "execution_failed"
    adaptation_warning <- any(grepl("adapt.*(incomplete|not completed|not complete)|incomplete.*adapt|not adapt",
      tolower(warnings_seen)))
    if (!is.null(fit)) {
      checked <- tryCatch({
        diagnostics <- diagnose(fit, spec, attempt)
        summary <- posterior_summary(fit, spec, attempt)
        pp <- predictive_check(fit, spec, attempt, d)
        ppc_bins <- pp$bins; ppc_summary <- pp$summary
        trace_plot(fit, spec, attempt, file.path(fit_dir, sprintf("attempt_%02d_trace.png", attempt)))
        TRUE
      }, error = function(e) { error_seen <<- conditionMessage(e); FALSE })
      if (checked) status <- if (all(diagnostics[required_for_acceptance == TRUE, passed])) "completed" else "diagnostics_failed"
      if (checked && adaptation_warning) {
        status <- "adaptation_incomplete"
        error_seen <- "Sampler reported incomplete adaptation; retained for review, no automatic settings change."
      }
    }
    record <- data.table(fit_id = spec$fit_id, rule_year = spec$rule_year, kind = spec$kind,
      eta = spec$eta, prior_lower = spec$lower, prior_upper = spec$upper, attempt = attempt,
      seed = seed, n_chains = 4L, adapt = call_args$adapt, burnin = call_args$burnin,
      sample = call_args$sample, n = nrow(d), started_utc = format(started, tz = "UTC", usetz = TRUE),
      elapsed_seconds = as.numeric(difftime(Sys.time(), started, units = "secs")), status = status,
      adaptation_warning = adaptation_warning,
      warnings = paste(unique(warnings_seen), collapse = " | "), error = error_seen,
      exhausted = status == "diagnostics_failed" && attempt == 3L)
    saveRDS(list(signature = signature, record = record, diagnostics = diagnostics, summary = summary,
      ppc_bins = ppc_bins, ppc_summary = ppc_summary), destination)
    write_combined()
    message("Finished ", spec$fit_id, " attempt ", attempt, ": ", status)
    if (status != "diagnostics_failed") break
  }
}
write_combined()
message("Pilot finished. Inspect statuses and convergence; posterior positivity of j is imposed by its prior.")
