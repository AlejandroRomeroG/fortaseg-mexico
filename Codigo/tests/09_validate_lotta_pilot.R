# Independent audit: do not source 66/67 or invoke either fitting function.
# Rebuild samples from authoritative Parquet inputs; recover summaries directly
# from retained chains, with independent scaling, diagnostics and PPC algebra.
root <- normalizePath(getwd(), winslash = "/", mustWork = TRUE)
.libPaths(c(file.path(root, "R_libs_lotta"), file.path(root, "R_libs"), .libPaths()))
library(data.table)
library(arrow)
argv <- commandArgs(trailingOnly = TRUE)
option <- function(name, default) {
  z <- argv[startsWith(argv, paste0("--", name, "="))]
  if (!length(z)) return(default)
  stopifnot(length(z) == 1L)
  sub(paste0("^--", name, "="), "", z)
}
stage <- option("stage", "all")
scope <- option("scope", "both")
stopifnot(stage %in% c("prepare", "available", "all"),
          scope %in% c("assignment", "withdrawal", "both"))
model_dir <- file.path(root, "Datos/processed/models")
diagnostic_dir <- file.path(root, "Datos/processed/diagnostics")
plan_path <- file.path(root, "Datos/metadata/lotta_pilot_analysis_plan_2026_10_05.md")
read_p <- function(relative) as.data.table(read_parquet(file.path(root, relative)))
read_a <- function(suffix, where = "diagnostics") read_p(paste0(
  "Datos/processed/", where, "/lotta_assignment_", suffix, ".parquet"))
read_w <- function(suffix) read_p(paste0(
  "Datos/processed/models/lotta_withdrawal_", suffix, ".parquet"))
eq <- function(a, b, tol = 1e-9) {
  if (length(a) != length(b) || !identical(unname(is.na(a)), unname(is.na(b)))) return(FALSE)
  ok <- !is.na(a)
  all(is.finite(a[ok])) && all(is.finite(b[ok])) &&
    all(abs(a[ok] - b[ok]) <= tol * pmax(1, abs(a[ok]), abs(b[ok])))
}
checks <- data.table(check = character(), passed = logical(), detail = character())
record <- function(id, value, detail) {
  checks <<- rbindlist(list(checks, data.table(check = id, passed = isTRUE(value), detail = detail)))
}
pick <- function(d, ...) {
  wanted <- list(...)
  take <- rep(TRUE, nrow(d))
  for (column in names(wanted)) take <- take & d[[column]] == wanted[[column]]
  d[which(take)]
}
manifest_ok <- function(m) {
  paths <- file.path(root, m$path)
  !anyDuplicated(m$path) && all(file.exists(paths)) &&
    identical(unname(tools::md5sum(paths)), m$md5) &&
    eq(file.info(paths)$size, m$bytes, tol = 0)
}
chain_matrix <- function(chains, variable) do.call(cbind, lapply(chains, function(ch)
  as.matrix(ch)[, variable]))
chain_diagnostic <- function(chains, variable) {
  x <- chain_matrix(chains, variable)
  c(rhat = posterior::rhat(x), ess_bulk = posterior::ess_bulk(x),
    ess_tail = posterior::ess_tail(x))
}
diagnostic_pass <- function(d) all(is.finite(d)) && d["rhat"] <= 1.01 &&
  d["ess_bulk"] >= 1000 && d["ess_tail"] >= 1000
posterior_stats <- function(z, type = 8) {
  q <- unname(quantile(z, c(.025, .975, .05 / 12, 1 - .05 / 12), type = type))
  c(mean = mean(z), median = median(z), sd = sd(z), cri95_low = q[1], cri95_high = q[2],
    cri_family_low = q[3], cri_family_high = q[4], probability_positive = mean(z > 0),
    probability_negative = mean(z < 0))
}
bound_oracle <- function(x) {
  n <- length(x)
  tails <- unname(quantile(x, c(25 / n, 1 - 25 / n), type = 7))
  gaps <- diff(sort(unique(x)))
  adjacent_max <- pmax(head(gaps, -1), tail(gaps, -1))
  c(ubl = tails[1], ubr = tails[2], lb = unname(quantile(adjacent_max, .75, type = 7)))
}
decimal_rounding_radius <- function(value, digits = 6L) {
  out <- rep(0, length(value))
  nonzero <- value != 0
  scientific <- formatC(abs(value[nonzero]), digits = 14, format = "e")
  exponent <- as.numeric(sub(".*e", "", scientific))
  out[nonzero] <- 0.5 * 10^(exponent - digits + 1L)
  out
}
ids <- c("security_log", "security_pc", "inegi_homicide",
         "sesnsp_homicide", "total_crime", "narcomenudeo")
record("dated_plan_exists", file.exists(plan_path), "Common plan required before either pilot.")
stopifnot(requireNamespace("digest", quietly = TRUE))
record("pre_estimation_plan_frozen", identical(digest::digest(file = plan_path, algo = "sha256"),
  "3271ffd0a90a958c547066ef4ed48aa3d1e8426d7bfa8837bbfcbb712ea3bf01"),
  "Plan bytes agree with the hash fixed before the first posterior draw; later changes require separate addenda.")
protected <- fread(file.path(root, "Datos/metadata/lotta_protected_artifacts_2026_10_05.csv"))
protected_paths <- file.path(root, protected$path)
protected_ok <- !anyDuplicated(protected$path) && all(file.exists(protected_paths))
if (protected_ok) protected_ok <- eq(file.info(protected_paths)$size, protected$bytes, tol = 0) &&
  identical(vapply(protected_paths, function(path) digest::digest(file = path, algo = "sha256"),
                   character(1), USE.NAMES = FALSE), protected$sha256)
record("previous_inputs_and_artifacts_preserved", protected_ok,
  sprintf("All %d protected pre-LoTTA inputs/results retain their recorded sizes and SHA256 hashes.", nrow(protected)))

if (scope %in% c("assignment", "both")) {
  rp <- read_p("Datos/model_inputs/fortaseg_population_rd_rule_year_panel.parquet")
  sample_a <- read_a("samples")
  plan_a <- read_a("fit_plan", "models")
  manifest_a <- read_a("source_manifest")
  expected_a <- rp[population >= 55000 & population <= 145000][order(rule_year, population, cvegeo)]
  record("assignment_source_contract", nrow(rp) == 4914L &&
    !anyDuplicated(rp[, .(cvegeo, rule_year)]) && all(is.finite(rp$population)) &&
    all(rp$received_fortaseg %in% 0:1) && all(rp$received_fortaseg == (rp$amount_nominal > 0)),
    "2457 municipalities per historical rule; positive allocation, not bank receipt.")
  record("assignment_sample_exact", identical(expected_a$cvegeo, sample_a$cvegeo) &&
    identical(expected_a$rule_year, sample_a$rule_year) &&
    identical(expected_a$cve_ent, sample_a$cve_ent) &&
    eq(expected_a$population, sample_a$population) &&
    eq(expected_a$received_fortaseg, sample_a$assignment) &&
    eq(expected_a$amount_nominal, sample_a$amount_nominal) &&
    !anyDuplicated(sample_a[, .(cvegeo, rule_year)]),
    "Exact source rows in fixed 55k-145k domain, including special-route assignees.")
  record("assignment_predeclared_support", sample_a[rule_year == 2019, .N] == 240L &&
    sample_a[rule_year == 2020, .N] == 246L &&
    sample_a[rule_year == 2019 & population < 100000, .N] == 170L &&
    sample_a[rule_year == 2020 & population < 100000, .N] == 177L,
    "Previously fixed outcome-blind counts: 2019 170/70; 2020 177/69.")
  expected_kind <- rep(c("unknown", "unknown", "unknown", "fixed", "narrow"), 2)
  expected_eta <- rep(c(.05, .10, .20, .10, .10), 2)
  record("assignment_ten_specs", nrow(plan_a) == 10L && !anyDuplicated(plan_a$fit_id) &&
    identical(plan_a$kind, expected_kind) && eq(plan_a$eta, expected_eta) &&
    eq(plan_a$rule_year, rep(2019:2020, each = 5)) &&
    eq(plan_a$lower, rep(c(90000, 90000, 90000, 100000, 95000), 2)) &&
    eq(plan_a$upper, rep(c(110000, 110000, 110000, 100000, 105000), 2)) &&
    all(plan_a$n_min == 25 & plan_a$n_chains == 4 & plan_a$max_attempts == 3) &&
    all(plan_a$adapt_initial == 2000 & plan_a$burnin_initial == 5000 & plan_a$sample_initial == 10000) &&
    all(plan_a$rhat_max == 1.01 & plan_a$ess_min == 1000),
    "Both years; three jlb values, fixed cutoff and narrow cutoff prior; no selected model.")
  record("assignment_manifest", manifest_ok(manifest_a) &&
    "Datos/metadata/lotta_pilot_analysis_plan_2026_10_05.md" %in% manifest_a$path,
    "Actual input, code, common plan and pinned author-source bytes/hash.")

  if (stage != "prepare") {
    stopifnot(requireNamespace("posterior", quietly = TRUE))
    no_jump <- read_a("nojump_models")
    no_jump_bins <- read_a("nojump_bins")
    record("continuous_reference_models_complete", nrow(no_jump) == 4L &&
      !anyDuplicated(no_jump[, .(rule_year, degree)]) &&
      setequal(no_jump$degree, c(1L, 3L)) && setequal(no_jump$rule_year, 2019:2020),
      "Both continuous logistic models retained for both rules, without AIC selection.")
    breaks <- c(55000, seq(60000, 140000, 10000), 145000)
    for (yr in 2019:2020) for (degree in c(1L, 3L)) {
      d <- sample_a[rule_year == yr]
      xs <- (d$population - 100000) / 10000
      design <- if (degree == 1L) cbind(1, xs) else cbind(1, xs, xs^2, xs^3)
      fit <- glm.fit(x = design, y = d$assignment, family = binomial())
      bins <- cut(d$population, breaks = breaks, right = FALSE, include.lowest = TRUE, labels = FALSE)
      observed <- pick(no_jump_bins, rule_year = yr, degree = degree)[order(bin)]
      expected <- data.table(bin = bins, y = d$assignment, p = fit$fitted.values)[,
        .(n = .N, assigned = sum(y), observed_rate = mean(y), fitted_rate = mean(p)), by = bin][order(bin)]
      record(paste0("logit_calibration_", yr, "_degree", degree),
        eq(observed$bin, expected$bin) && eq(observed$n, expected$n) &&
        eq(observed$assigned, expected$assigned) && eq(observed$observed_rate, expected$observed_rate) &&
        eq(observed$fitted_rate, expected$fitted_rate),
        "Independent glm.fit design matrix and cut() bins reproduce calibration.")
    }
    posterior_root <- file.path(model_dir, "lotta_assignment_posterior")
    result_paths <- list.files(posterior_root, pattern = "_result\\.rds$", recursive = TRUE, full.names = TRUE)
    ledger_a <- read_a("attempts", "models")
    summaries_a <- read_a("posterior_summary", "models")
    diagnostic_a <- read_a("chain_diagnostics", "models")
    ppc_bins_a <- read_a("ppc_bins")
    ppc_summary_a <- read_a("ppc_summary")
    record("assignment_aggregate_keys", !anyDuplicated(ledger_a[, .(fit_id, attempt)]) &&
      !anyDuplicated(summaries_a[, .(fit_id, attempt, variable)]) &&
      !anyDuplicated(diagnostic_a[, .(fit_id, attempt, variable)]) &&
      !anyDuplicated(ppc_bins_a[, .(fit_id, attempt, bin)]),
      "Consolidated attempt/parameter/bin tables have unique keys.")
    seen <- character()
    for (result_path in result_paths) {
      original_result <- readRDS(result_path)
      repaired_path <- sub("_result\\.rds$", "_result_reprocessed.rds", result_path)
      repaired <- file.exists(repaired_path)
      saved <- if (repaired) readRDS(repaired_path) else original_result
      rec <- saved$record
      spec <- plan_a[fit_id == rec$fit_id]
      stopifnot(nrow(rec) == 1L, nrow(spec) == 1L)
      seen <- c(seen, rec$fit_id)
      name <- paste0("assignment_", rec$fit_id, "_attempt", rec$attempt)
      request <- readRDS(sub("_result\\.rds$", "_request.rds", result_path))
      native <- readRDS(sub("_result\\.rds$", "_native.rds", result_path))
      d <- sample_a[rule_year == spec$rule_year]
      ledger_row <- pick(ledger_a, fit_id = rec$fit_id, attempt = rec$attempt)
      record(paste0(name, "_active_ledger"), nrow(ledger_row) == 1 &&
        ledger_row$status == rec$status && ledger_row$seed == rec$seed && ledger_row$sample == rec$sample,
        "Consolidated ledger uses the repaired record where available, never the superseded processing failure.")
      if (repaired) {
        native_path <- sub("_result\\.rds$", "_native.rds", result_path)
        request_path <- sub("_result\\.rds$", "_request.rds", result_path)
        ps <- saved$processing_signature
        snapshot <- file.path(posterior_root, "code_revisions",
          paste0("66_initial_", saved$signature$script_md5, ".R"))
        record(paste0(name, "_repair_provenance"),
          identical(saved$signature, original_result$signature) &&
          identical(ps$original_result_md5, unname(tools::md5sum(result_path))) &&
          identical(ps$native_md5, unname(tools::md5sum(native_path))) &&
          identical(ps$original_request_md5, unname(tools::md5sum(request_path))) &&
          file.exists(snapshot) &&
          identical(unname(tools::md5sum(snapshot)), saved$signature$script_md5) &&
          identical(ps$script_md5, unname(tools::md5sum(file.path(root, "Codigo/04_analysis/66_lotta_assignment_pilot.R")))) &&
          isTRUE(all.equal(as.data.frame(saved$diagnostics), as.data.frame(original_result$diagnostics), tolerance = 0)) &&
          rec$processing_revision == "coda_quantization_v1",
          "Separate repaired result links immutable original request/native/result and reproduces unchanged diagnostics.")
      }
      record(paste0(name, "_request"), identical(request$signature, saved$signature) &&
        eq(request$args$x, d$population) && eq(request$args$t, d$assignment) &&
        isTRUE(request$args$normalize) && request$args$jlb == spec$eta &&
        request$args$n.chains == 4L && request$args$n_min == 25L &&
        rec$seed == 20261005 + 100 * spec$spec_index + rec$attempt &&
        rec$sample == 10000 * 2^(rec$attempt - 1) &&
        rec$adapt == 2000 * 2^(rec$attempt - 1) && rec$burnin == 5000 * 2^(rec$attempt - 1),
        "Raw x/t, frozen specification, iteration counts and seed schedule.")
      if (rec$status == "execution_failed") {
        record(paste0(name, "_execution_failure_explicit"),
          !is.na(rec$error) && nzchar(rec$error), "Failed execution is recorded, never interpreted as converged.")
        next
      }
      chains <- native$JAGS_output$mcmc
      required <- if (spec$kind == "fixed") "j" else c("c", "j")
      record(paste0(name, "_chains"), length(chains) == 4L &&
        all(vapply(chains, nrow, integer(1)) == rec$sample) &&
        all(is.finite(do.call(rbind, lapply(chains, as.matrix)))),
        "Four finite chains with the prescribed retained iterations.")
      dx <- mean(range(d$population)); sx <- diff(range(d$population))
      record(paste0(name, "_score_normalization"),
        eq(native$Normalized_data$d_x, dx) && eq(native$Normalized_data$s_x, sx) &&
        eq(native$Normalized_data$x, (d$population - dx) / sx) &&
        eq(native$Normalized_data$t, d$assignment),
        "Independent min/max affine map, no outcome-dependent score scaling.")
      gates <- logical()
      for (variable in required) {
        dg <- chain_diagnostic(chains, variable)
        observed <- pick(saved$diagnostics, variable = variable)
        gates <- c(gates, diagnostic_pass(dg))
        record(paste0(name, "_diagnostic_", variable), nrow(observed) == 1L &&
          eq(as.numeric(observed[, .(rhat, ess_bulk, ess_tail)]), unname(dg)) &&
          isTRUE(observed$passed) == diagnostic_pass(dg),
          "Direct posterior rank Rhat/bulk ESS/tail ESS from chain matrices.")
        z <- as.numeric(chain_matrix(chains, variable))
        if (variable == "c") z <- z * sx + dx
        expected <- c(mean(z), median(z), sd(z), unname(quantile(z, c(.025, .975), type = 7)))
        summary <- pick(saved$summary, variable = variable)
        published <- pick(summaries_a, fit_id = rec$fit_id, attempt = rec$attempt, variable = variable)
        record(paste0(name, "_summary_units_", variable),
          eq(as.numeric(summary[, .(mean, median, sd, q025, q975)]), expected) &&
          eq(as.numeric(published[, .(mean, median, sd, q025, q975)]), expected) &&
          published$status == rec$status && isTRUE(published$inference_eligible) == (rec$status == "completed") &&
          eq(sort(z), sort(native$Samples[[variable]])) &&
          if (variable == "c") all(z >= spec$lower & z <= spec$upper) else
            all(z >= spec$eta & z <= 1),
          "Original-population cutoff and probability jump reconstructed from native chains.")
      }
      record(paste0(name, "_status_gate"),
        (rec$status == "completed") == (all(gates) && !isTRUE(rec$adaptation_warning)) &&
        rec$status %in% c("completed", "diagnostics_failed", "adaptation_incomplete"),
        "No inference eligibility based on sign or prior-forced positive jump.")
      record(paste0(name, "_chain_initial_seeds"),
        eq(vapply(native$Inits, function(z) z$.RNG.seed, numeric(1)), rec$seed + 1:4),
        "Each native chain retains its specified separate initial RNG seed.")
      # Independent segment and hinge geometry checks for the exported CODA draws.
      ix <- unique(round(seq(1, nrow(chains[[1]]), length.out = 500)))
      selected <- do.call(rbind, lapply(chains, function(ch) as.matrix(ch)[ix, , drop = FALSE]))
      xn <- (d$population - dx) / sx
      # CODA is a six-significant-digit transport. Independently select the
      # native line through a segment-number matrix; never demand exact hinge
      # identities from independently rounded coefficients.
      probability <- bound <- matrix(NA_real_, nrow(selected), nrow(d))
      ambiguous_cut <- ambiguous_knot <- matrix(FALSE, nrow(selected), nrow(d))
      continuity_ok <- TRUE
      for (r in seq_len(nrow(selected))) {
        a <- selected[r, ]
        cc <- if (spec$kind == "fixed") (100000 - dx) / sx else a["c"]
        segment <- ifelse(xn < cc, ifelse(xn < cc - a["k1t"], 1L, 2L),
          ifelse(xn > cc + a["k2t"], 4L, 3L))
        slopes <- a[c("a2lt", "a1lt", "a1rt", "a2rt")]
        intercepts <- a[c("b2lt", "b1lt", "b1rt", "b2rt")]
        slope <- unname(slopes[segment]); intercept <- unname(intercepts[segment])
        qa <- decimal_rounding_radius(slope); qb <- decimal_rounding_radius(intercept)
        qx <- decimal_rounding_radius(xn, 15L)
        probability[r, ] <- slope * xn + intercept
        bound[r, ] <- abs(xn) * qa + qb + (abs(slope) + qa) * qx +
          16 * .Machine$double.eps * pmax(1, abs(slope * xn), abs(intercept))
        qc <- decimal_rounding_radius(cc, if (spec$kind == "fixed") 15L else 6L)
        ambiguous_cut[r, ] <- abs(xn - cc) <= qx + qc
        qkl <- decimal_rounding_radius(a["k1t"]); qkr <- decimal_rounding_radius(a["k2t"])
        ambiguous_knot[r, ] <- abs(xn - cc + a["k1t"]) <= qx + qc + qkl |
          abs(xn - cc - a["k2t"]) <= qx + qc + qkr
        # Bound each continuity/jump identity by all rounded inputs involved.
        points <- c(cc - a["k1t"], cc, cc + a["k2t"])
        point_radius <- c(qc + qkl, qc, qc + qkr)
        for (edge in 1:3) {
          ai <- slopes[edge + 1] - slopes[edge]
          bi <- intercepts[edge + 1] - intercepts[edge]
          qa_pair <- sum(decimal_rounding_radius(slopes[c(edge, edge + 1)]))
          qb_pair <- sum(decimal_rounding_radius(intercepts[c(edge, edge + 1)]))
          expected_jump <- if (edge == 2) a["j"] else 0
          jump_radius <- if (edge == 2) decimal_rounding_radius(a["j"]) else 0
          uncertainty <- abs(points[edge]) * qa_pair + qb_pair +
            (abs(ai) + qa_pair) * point_radius[edge] + jump_radius +
            64 * .Machine$double.eps * max(1, abs(ai * points[edge]), abs(bi))
          continuity_ok <- continuity_ok && abs(ai * points[edge] + bi - expected_jump) <= uncertainty
        }
      }
      record(paste0(name, "_probability_support"),
        all(is.finite(probability)) && all(probability >= -bound) && all(probability <= 1 + bound) &&
        all(abs(selected - signif(selected, 6)) <= 8 * .Machine$double.eps * pmax(1, abs(selected))) && continuity_ok,
        "Native probabilities and hinge/jump identities obey independent six-digit rounding-error bounds.")
      pp_summary <- saved$ppc_summary
      adjustment <- pmax(-probability, probability - 1, 0)
      record(paste0(name, "_rounding_adjustment_audit"),
        eq(pp_summary$max_probability_adjustment, max(adjustment)) &&
        eq(pp_summary$max_excess_to_derived_bound, max(adjustment / bound)) &&
        pp_summary$above_one_pairs == sum(probability > 1) &&
        pp_summary$below_zero_pairs == sum(probability < 0) &&
        pp_summary$ambiguous_cut_pairs == sum(ambiguous_cut) &&
        pp_summary$ambiguous_knot_pairs == sum(ambiguous_knot) &&
        pp_summary$ambiguous_cut_draws == sum(rowSums(ambiguous_cut) > 0) &&
        pp_summary$ambiguous_knot_draws == sum(rowSums(ambiguous_knot) > 0),
        "All tiny clamps and separately classified cut/knot ambiguities agree with archived audit fields.")
      probability[probability < 0] <- 0
      probability[probability > 1] <- 1
      set.seed(rec$seed + 50000L)
      replicated <- matrix(rbinom(length(probability), 1, as.vector(probability)), nrow(probability))
      bins <- cut(d$population, breaks, right = FALSE, include.lowest = TRUE, labels = FALSE)
      T_observed <- T_replicated <- rep(0, nrow(probability))
      ppc_oracle <- rbindlist(lapply(sort(unique(bins)), function(bin_id) {
        take <- which(bins == bin_id)
        expected <- rowSums(probability[, take, drop = FALSE])
        vv <- rowSums(probability[, take, drop = FALSE] * (1 - probability[, take, drop = FALSE]))
        yr <- rowSums(replicated[, take, drop = FALSE])
        yo <- sum(d$assignment[take])
        T_observed <<- T_observed + (yo - expected)^2 / (vv + 1e-9)
        T_replicated <<- T_replicated + (yr - expected)^2 / (vv + 1e-9)
        data.table(bin = bin_id, n = length(take), assigned = yo,
          observed_rate = yo / length(take), predicted_rate_mean = mean(expected) / length(take),
          predicted_rate_q025 = unname(quantile(expected / length(take), .025, type = 7)),
          predicted_rate_q975 = unname(quantile(expected / length(take), .975, type = 7)),
          replicated_assigned_q025 = unname(quantile(yr, .025, type = 7)),
          replicated_assigned_q975 = unname(quantile(yr, .975, type = 7)),
          p_replicated_at_least_observed = mean(yr >= yo), predictive_draws = nrow(probability))
      }))
      observed_ppc <- saved$ppc_bins[order(bin)]
      published_ppc <- pick(ppc_bins_a, fit_id = rec$fit_id, attempt = rec$attempt)[order(bin)]
      published_ppc_summary <- pick(ppc_summary_a, fit_id = rec$fit_id, attempt = rec$attempt)
      ppc_cols <- names(ppc_oracle)
      record(paste0(name, "_predictive_calibration"),
        eq(as.matrix(observed_ppc[, ..ppc_cols]), as.matrix(ppc_oracle[, ..ppc_cols]), tol = 1e-8) &&
        eq(as.matrix(published_ppc[, ..ppc_cols]), as.matrix(ppc_oracle[, ..ppc_cols]), tol = 1e-8) &&
        all(published_ppc$status == rec$status) &&
        all(published_ppc$inference_eligible == (rec$status == "completed")) &&
        eq(saved$ppc_summary$pearson_posterior_predictive_tail, mean(T_replicated >= T_observed)) &&
        eq(published_ppc_summary$pearson_posterior_predictive_tail, mean(T_replicated >= T_observed)),
        "Independent segment indexing, bounded CODA rounding and seeded replicated assignments reproduce PPC.")
    }
    if (stage == "all") {
      record("assignment_all_ten_accounted", setequal(seen, plan_a$fit_id),
        "Every predeclared fit must have an explicit completed or failed record.")
      terminal <- ledger_a[order(attempt), .SD[.N], by = fit_id]
      record("assignment_all_fits_terminal", nrow(terminal) == 10 &&
        all(terminal$status != "diagnostics_failed" | (terminal$attempt == 3 & terminal$exhausted)),
        "Unconverged fits require the planned third attempt before this audit can call the pilot complete.")
    }
  }
}

if (scope %in% c("withdrawal", "both")) {
  prepared <- readRDS(file.path(model_dir, "lotta_withdrawal_prepared.rds"))
  p <- read_p("Datos/model_inputs/rd_withdrawal_2021_panel.parquet")
  sample_w <- read_w("samples")
  scale_w <- read_w("scales")
  support_w <- read_w("support")
  anchor_w <- read_w("drift_anchors")
  models_w <- read_w("model_dictionary")
  state_support_w <- read_w("state_support")
  config <- prepared$config
  record("withdrawal_annual_source_keys", nrow(p) == 2457L * 8L &&
    !anyDuplicated(p[, .(cvegeo, year)]) && setequal(p$year, 2017:2024),
    "Annual source checked independently before constructing paired changes.")
  record("withdrawal_six_outcome_grid", nrow(sample_w) == 2457L * 6L &&
    !anyDuplicated(sample_w[, .(outcome_id, cvegeo)]) && setequal(sample_w$outcome_id, ids) &&
    !anyNA(sample_w$included) && !anyNA(sample_w$complete),
    "All municipalities retained in the sample audit, including exclusions.")
  record("withdrawal_five_models", nrow(models_w) == 5L &&
    identical(models_w$model_id, c("state_re_1", "state_re_0_5", "state_re_2", "iid_matched", "iid_author")) &&
    identical(models_w$state_effect, c(TRUE, TRUE, TRUE, FALSE, FALSE)) &&
    eq(models_w$state_prior_scale, c(1, .5, 2, NA, NA)),
    "Reference plus both RE scales and both IID references; no selective omission.")
  record("withdrawal_fixed_config", config$cutoff == 100000 && config$x_scale == 90000 &&
    identical(config$population_domain, c(55000, 145000)) &&
    isTRUE(config$fixed_cutoff) && !config$normalization_by_receipt_or_dose &&
    config$chains == 4L && config$adapt == 2000 && config$burnin == 5000 && config$sample == 10000 &&
    config$max_extensions == 2L && config$rhat_max == 1.01 && config$ess_min == 1000,
    "Fixed c and reduced-form target; three attempts total and frozen convergence gates.")
  record("withdrawal_sources", manifest_ok(prepared$sources) &&
    identical(unname(tools::md5sum(prepared$model_paths)), prepared$model_md5) &&
    "Datos/metadata/lotta_pilot_analysis_plan_2026_10_05.md" %in% prepared$sources$path,
    "Prepared sources/model texts and pre-estimation plan agree with recorded hashes.")
  source_assignment <- unique(p[, .(cvegeo, cve_ent, running_2020, population_fixed, receipt_2020)])
  record("withdrawal_fixed_assignment", nrow(source_assignment) == 2457 &&
    !anyDuplicated(source_assignment$cvegeo) &&
    eq(source_assignment$running_2020, source_assignment$population_fixed - 100000),
    "Year-repeated assignment reduced to a single fixed row per municipality.")
  source_joint <- readRDS(file.path(model_dir, "rd_event_sensitivity_joint.rds"))
  for (v in ids) {
    w <- dcast(p[year %in% 2019:2022], cvegeo ~ year, value.var = v)
    w <- merge(source_assignment, w, by = "cvegeo", sort = TRUE)
    Y <- as.matrix(w[, c("2019", "2020", "2021", "2022"), with = FALSE])
    complete <- rowSums(!is.finite(Y)) == 0L
    delta <- drop(Y %*% c(-.5, -.5, .5, .5))
    delta[!complete] <- NA_real_
    in_domain <- w$population_fixed > 55000 & w$population_fixed < 145000
    included <- complete & in_domain
    obs <- sample_w[outcome_id == v][order(cvegeo)]
    record(paste0(v, "_sample_and_contrast"), identical(w$cvegeo, obs$cvegeo) &&
      identical(complete, obs$complete) && identical(in_domain, obs$in_domain) &&
      identical(included, obs$included) && eq(delta, obs$outcome_value) &&
      eq(obs$Z, as.integer(w$population_fixed >= 100000)),
      "Independent four-column matrix contrast and missing/domain selection.")
    actual <- prepared$datasets[[v]]$data
    expected_y <- delta[included]
    mu <- mean(expected_y); sy <- sd(expected_y)
    sc <- scale_w[outcome_id == v]
    record(paste0(v, "_scale_and_order"),
      identical(actual$cvegeo, w$cvegeo[included]) &&
      eq(actual$x, (w$population_fixed[included] - 100000) / 90000) &&
      eq(actual$y, (expected_y - mu) / sy) && eq(sc$y_center, mu) && eq(sc$y_scale, sy) &&
      eq(actual$y * sy + mu, expected_y),
      "Stored centered/scaled outcome inverts to exact original contrast, with no log-after-mean.")
    bo <- bound_oracle(actual$x)
    record(paste0(v, "_tail_prior_bounds"),
      eq(c(sc$kl_low, sc$kl_high, sc$kr_low, sc$kr_high), c(bo["ubl"], -bo["lb"], bo["lb"], bo["ubr"])),
      "Author transition limits reconstructed from empirical quantiles and adjacent score gaps.")
    expected_state <- match(actual$cve_ent, sort(unique(actual$cve_ent)))
    sp <- support_w[outcome_id == v]
    expected_state_support <- actual[, .(n = .N, n_left = sum(x < 0), n_right = sum(x >= 0)),
                                      by = .(cve_ent, state)][order(cve_ent)]
    observed_state_support <- state_support_w[outcome_id == v][order(cve_ent)]
    record(paste0(v, "_support_states"), eq(actual$state, expected_state) &&
      sp$n == sum(included) && sp$n_left == sum(actual$x < 0) && sp$n_right == sum(actual$x >= 0) &&
      sp$n_states == uniqueN(actual$cve_ent) && sp$recipients_below == sum(actual$x < 0 & actual$receipt_2020 == 1) &&
      identical(expected_state_support$cve_ent, observed_state_support$cve_ent) &&
      eq(as.matrix(expected_state_support[, .(state, n, n_left, n_right)]),
         as.matrix(observed_state_support[, .(state, n, n_left, n_right)])),
      "Municipalities counted once; state indices preserve geographic groups and special recipients.")
    jj <- source_joint[[v]]
    beta <- jj$beta[1:3]; V <- jj$sigma[1:3, 1:3]
    transform <- rbind(c(-1, 1, 0), c(0, -1, 1), c(0, 0, -1))
    Gpoint <- max(abs(drop(transform %*% beta)))
    seed <- 20261005 + 1000 + match(v, ids)
    set.seed(seed)
    normal <- matrix(rnorm(50000 * 3), ncol = 3)
    simulated_levels <- sweep(normal %*% chol(V), 2, beta, "+")
    annual_changes <- simulated_levels %*% t(transform)
    Gdraw <- apply(abs(annual_changes), 1, max)
    Gupper <- unname(quantile(Gdraw, .95, type = 8))
    aa <- anchor_w[outcome_id == v]
    record(paste0(v, "_external_drift_anchors"), nrow(aa) == 2 &&
      identical(as.integer(jj$event_years), c(2017:2019, 2021:2024)) &&
      identical(rownames(jj$sigma), as.character(jj$event_years)) &&
      identical(colnames(jj$sigma), as.character(jj$event_years)) &&
      eq(aa[anchor == "pre_max_point", G], Gpoint) &&
      eq(aa[anchor == "pre_max_normal_q95", G], Gupper) && all(aa$seed == seed),
      "Independent differencing matrix and preperiod normal simulation; external scenario anchor only.")
  }

  # The chain plan is fixed before fitting; verify all model/outcome/attempt seeds.
  chain_plan <- read_w("chain_plan")
  record("withdrawal_chain_plan_cardinality", nrow(chain_plan) == 6L * 5L * 3L * 4L,
    "30 models times 3 possible attempts times 4 chains, fixed before posterior results.")
  record("withdrawal_chain_plan_seeds_and_schedule",
    !anyDuplicated(chain_plan[, .(outcome_id, model_id, attempt, chain)]) &&
    !anyDuplicated(chain_plan$seed) &&
    eq(chain_plan$seed, 20261005 + match(chain_plan$outcome_id, ids) * 100000 +
      match(chain_plan$model_id, models_w$model_id) * 10000 + chain_plan$attempt * 100 + chain_plan$chain) &&
    eq(chain_plan$adapt, 2000 * 2^chain_plan$attempt) &&
    eq(chain_plan$burnin, 5000 * 2^chain_plan$attempt) &&
    eq(chain_plan$retained_per_chain, 10000 * 2^chain_plan$attempt) &&
    all(chain_plan$continuation == "restart_with_longer_fixed_schedule"),
    "All 360 RNG streams and three fixed iteration schedules are explicit and unique.")
  compact <- function(path) gsub("[[:space:]]", "", paste(readLines(path, warn = FALSE), collapse = ""))
  original_graph <- compact(file.path(root, "tmp/lotta_code_review_2026_10_05",
    "LoTTA-1fc3a9204828502e0f6ceb3aa03d412d2b1bdbc3/inst/models/LoTTA_SHARP_CONT.txt"))
  for (mid in models_w$model_id) {
    graph <- compact(prepared$model_paths[[mid]])
    spec <- pick(models_w, model_id = mid)
    if (mid == "iid_author") {
      stripped <- sub("sigma1l<-pow(tau1l,-0.5)", "", graph, fixed = TRUE)
      stripped <- sub("sigma1r<-pow(tau1r,-0.5)", "", stripped, fixed = TRUE)
      record("withdrawal_exact_author_graph", identical(stripped, original_graph),
        "Author reference only adds deterministic noise-SD monitors; likelihood and priors unchanged.")
    } else {
      required_text <- c("sigma1l~dt(0,1,3)T(0,)", "sigma1r~dt(0,1,3)T(0,)",
        "a0l~dnorm(0,0.16)", "a0r~dnorm(0,0.16)",
        "a1l~dnorm(0,0.04)", "a1r~dnorm(0,0.04)",
        "a2l~dnorm(0,0.04*(c-kl))", "a3l~dnorm(0,0.04*(c-kl))",
        "a2r~dnorm(0,0.04*(kr-c))", "a3r~dnorm(0,0.04*(kr-c))", "eff=(a0r-a0l)")
      state_text <- c("u[s]<-sigma_state*z_state[s]", "z_state[s]~dnorm(0,1)",
        "sigma_state~dt(0,state_prior_precision,3)T(0,)", "param[i]<-mu[i]+u[state[i]]")
      record(paste0("withdrawal_graph_priors_", mid),
        all(vapply(required_text, grepl, logical(1), x = graph, fixed = TRUE)) &&
        if (spec$state_effect) all(vapply(state_text, grepl, logical(1), x = graph, fixed = TRUE)) else
          !grepl("sigma_state", graph, fixed = TRUE),
        "Frozen regularizing priors and optional additive noncentered state intercept appear in the actual JAGS graph.")
    }
  }

  if (stage != "prepare") {
    stopifnot(requireNamespace("posterior", quietly = TRUE))
    checkpoints <- file.path(model_dir, "lotta_withdrawal_checkpoints")
    expected_keys <- CJ(outcome_id = ids, model_id = models_w$model_id)
    expected_keys[, checkpoint := file.path(checkpoints, paste0(outcome_id, "__", model_id, ".rds"))]
    present <- file.exists(expected_keys$checkpoint)
    if (stage == "all") record("withdrawal_all_thirty_accounted", all(present),
      "Every fixed model has an explicit result, including errors/nonconvergence.")
    estimates_path <- file.path(model_dir, "lotta_withdrawal_estimates.parquet")
    summarized <- file.exists(estimates_path)
    if (stage == "all") record("withdrawal_summary_written", summarized,
      "Summary tables must exist after all planned model jobs finish.")
    if (summarized) {
      estimates <- read_w("estimates")
      scenarios <- read_w("drift_scenarios")
      ppc_w <- read_w("ppc")
      record("withdrawal_summary_keys", !anyDuplicated(estimates[, .(outcome_id, model_id)]) &&
        all(estimates$outcome_id %in% ids) && all(estimates$model_id %in% models_w$model_id),
        "Summary model/outcome keys are unique; no duplicate reporting.")
      if (stage == "all") record("withdrawal_summary_complete", nrow(estimates) == 30L &&
        setequal(paste(estimates$outcome_id, estimates$model_id),
                 paste(expected_keys$outcome_id, expected_keys$model_id)),
        "All thirty planned specifications remain in the final summary regardless of status.")
    }
    for (j in which(present)) {
      fit <- readRDS(expected_keys$checkpoint[j])
      v <- expected_keys$outcome_id[j]; model_id <- expected_keys$model_id[j]
      name <- paste0("withdrawal_", v, "_", model_id)
      dd <- prepared$datasets[[v]]; d <- dd$data
      spec <- pick(models_w, model_id = model_id)
      signature <- paste(unname(tools::md5sum(c(
        file.path(model_dir, "lotta_withdrawal_prepared.rds"), prepared$model_paths[[model_id]],
        file.path(root, "Codigo/04_analysis/67_lotta_withdrawal_pilot.R")))), collapse = ":")
      record(paste0(name, "_sample_and_signature"), identical(fit$signature, signature) &&
        identical(fit$sample_cvegeo, d$cvegeo) && eq(fit$y_center, dd$center) && eq(fit$y_scale, dd$scale),
        "Every sensitivity uses the same outcome sample and frozen current model signature.")
      at <- fit$attempts[order(attempt)]
      record(paste0(name, "_extension_policy"), identical(at$attempt, 0:fit$final_attempt) &&
        max(at$attempt) <= 2 && (nrow(at) == 1 || !any(head(at$pass, -1))) &&
        all(at$adapt == 2000 * 2^at$attempt) && all(at$burnin == 5000 * 2^at$attempt),
        "No attempt follows convergence; maximum three attempts, prescribed doubled iterations.")
      final_pass <- FALSE
      for (attempt in at$attempt) {
        stem <- file.path(checkpoints, paste0(v, "__", model_id, "__attempt_", attempt))
        request <- readRDS(paste0(stem, "_request.rds"))
        attempt_result <- readRDS(paste0(stem, "_result.rds"))
        expected_seed <- 20261005 + match(v, ids) * 100000 +
          match(model_id, models_w$model_id) * 10000 + attempt * 100 + 1:4
        request_ok <- identical(request$signature, signature) &&
          eq(request$data$x, d$x) && eq(request$data$y, d$y) && request$data$c == 0 &&
          request$data$N == nrow(d) && eq(request$seeds, expected_seed) &&
          eq(vapply(request$inits, function(z) z$.RNG.seed, numeric(1)), expected_seed) &&
          request$sample == 10000 * 2^attempt && request$adapt == 2000 * 2^attempt &&
          request$burnin == 5000 * 2^attempt
        if (spec$state_effect) request_ok <- request_ok &&
          eq(request$data$state, d$state) && request$data$S == uniqueN(d$cve_ent) &&
          eq(request$data$state_prior_precision, spec$state_prior_scale^-2)
        else request_ok <- request_ok && is.null(request$data$state) && is.null(request$data$S)
        record(paste0(name, "_attempt", attempt, "_request"), request_ok,
          "Data, units, four distinct seeds, state membership and RE prior scale independently checked.")
        if (attempt_result$status == "execution_failed") {
          record(paste0(name, "_attempt", attempt, "_explicit_error"),
            nzchar(attempt_result$error) && fit$status == "execution_failed" &&
            attempt == fit$final_attempt && is.null(fit$draws),
            "Execution failure is preserved without ad hoc retry or inferential summary.")
          next
        }
        chains <- readRDS(paste0(stem, "_draws.rds"))
        M <- do.call(rbind, lapply(chains, as.matrix))
        record(paste0(name, "_attempt", attempt, "_draws"),
          length(chains) == 4 && all(vapply(chains, nrow, integer(1)) == request$sample) &&
          all(is.finite(M)) && eq(M[, "eff"], M[, "a0r"] - M[, "a0l"]) &&
          eq(M[, "sigma1l"], M[, "tau1l"]^-.5) && eq(M[, "sigma1r"], M[, "tau1r"]^-.5),
          "Every attempt preserves four finite chains and the exact reduced-form jump/noise identities.")
        bo <- bound_oracle(d$x)
        constraints <- all(M[, "kl"] >= bo["ubl"] & M[, "kl"] <= -bo["lb"]) &&
          all(M[, "kr"] >= bo["lb"] & M[, "kr"] <= bo["ubr"]) &&
          all(M[, "tau2pl"] >= 0 & M[, "tau2pl"] <= 1) &&
          all(M[, "tau2pr"] >= 0 & M[, "tau2pr"] <= 1) &&
          all(M[, "tau1l"] > 0 & M[, "tau1r"] > 0)
        if (spec$state_effect) constraints <- constraints && all(M[, "sigma_state"] > 0)
        record(paste0(name, "_attempt", attempt, "_parameter_domains"), constraints,
          "Tail transition bounds, positive noise scales and beta precision attenuation respected.")
        critical <- intersect(c("eff", "kl", "kr", "sigma1l", "sigma1r", "tau2pl", "tau2pr", "sigma_state"), colnames(M))
        state_vars <- grep("^u\\[", colnames(M), value = TRUE)
        required_variables <- c(critical, state_vars)
        targets <- colnames(M)
        independent_diag <- rbindlist(lapply(targets, function(variable) {
          z <- chain_diagnostic(chains, variable)
          data.table(variable = variable, rhat = z["rhat"], ess_bulk = z["ess_bulk"],
            ess_tail = z["ess_tail"], passed = diagnostic_pass(z))
        }))
        observed_diag <- attempt_result$diagnostics
        observed_diag <- observed_diag[match(targets, observed_diag$variable)]
        record(paste0(name, "_attempt", attempt, "_convergence_diagnostics"),
          identical(observed_diag$variable, independent_diag$variable) &&
          eq(as.matrix(observed_diag[, .(rhat, ess_bulk, ess_tail)]),
             as.matrix(independent_diag[, .(rhat, ess_bulk, ess_tail)])) &&
          identical(observed_diag$pass, independent_diag$passed) &&
          identical(observed_diag$key_parameter | observed_diag$state_vector,
                    targets %in% required_variables),
          "Direct diagnostics for every monitored parameter, including auxiliary coefficients; the declared acceptance subset is unchanged.")
        ar <- pick(at, attempt = attempt)
        pass <- isTRUE(ar$adapted) &&
          all(independent_diag[variable %in% required_variables, passed])
        record(paste0(name, "_attempt", attempt, "_gate"),
          isTRUE(ar$pass) == pass && (attempt_result$status == "converged") == pass,
          "Adaptation and all required parameters, not just the jump, determine acceptance.")
        if (attempt == fit$final_attempt) {
          final_pass <- pass
          record(paste0(name, "_final_draw_identity"),
            identical(fit$draws, chains), "Final retained draws exactly match the archived final attempt.")
        }
      }
      if (fit$status != "execution_failed") record(paste0(name, "_final_status"),
        (fit$status == "converged") == final_pass &&
        fit$status %in% c("converged", "not_converged") &&
        (fit$status != "not_converged" || fit$final_attempt == 2L),
        "Nonconvergence retains the failed diagnostic status after all three prescribed attempts.")
      if (!summarized) next
      e <- pick(estimates, outcome_id = v, model_id = model_id)
      if (stage == "available" && nrow(e) == 0) next
      record(paste0(name, "_summary_status"), nrow(e) == 1L && e$status == fit$status &&
        e$n == nrow(d) && e$n_left == sum(d$x < 0) && e$n_right == sum(d$x >= 0),
        "Public summary retains the exact sample and convergence/error status.")
      if (is.null(fit$draws)) {
        record(paste0(name, "_no_summary_from_error"), all(is.na(e$mean)) &&
          all(is.na(e$cri95_low)) && e$retained_total == 0,
          "Execution errors do not become numeric treatment effects.")
        next
      }
      M <- do.call(rbind, lapply(fit$draws, as.matrix))
      # Use the two independently retained intercepts, not the producer's eff.
      effect <- (M[, "a0r"] - M[, "a0l"]) * sd(d$outcome_value)
      expected_stats <- posterior_stats(effect)
      summary_columns <- names(expected_stats)
      record(paste0(name, "_posterior_summary_original_units"),
        eq(as.numeric(e[, ..summary_columns]), unname(expected_stats)) &&
        e$retained_total == length(effect) && e$interval_type == "equal_tail" &&
        eq(e$family_interval_level, 1 - .05 / 6),
        "Intercept-difference draws times original SD reproduce all credible intervals and sign probabilities.")
      sc <- pick(scenarios, outcome_id = v, model_id = model_id)
      scenario_keys <- CJ(anchor = c("pre_max_point", "pre_max_normal_q95"),
                          signed_K = c(-2, -1, -.5, 0, .5, 1, 2))
      scenario_ok <- nrow(sc) == 14 && !anyDuplicated(sc[, .(anchor, K, B)])
      for (k in seq_len(nrow(scenario_keys))) {
        an <- scenario_keys$anchor[k]; kk <- scenario_keys$signed_K[k]
        gg <- anchor_w[anchor_w$outcome_id == v & anchor_w$anchor == an, G]
        bias <- kk * gg
        row <- sc[sc$anchor == an & abs(sc$B - bias) < 1e-8 & sc$K == abs(kk)]
        target <- posterior_stats(effect - bias)
        scenario_ok <- scenario_ok && nrow(row) == 1 &&
          eq(as.numeric(row[, ..summary_columns]), unname(target)) && eq(row$G, gg) && row$status == fit$status
      }
      record(paste0(name, "_fixed_bias_scenarios"), scenario_ok,
        "Both external anchors and every predeclared signed magnitude implement psi=delta-B without inferring B.")

      # Matrix-based PPC reconstruction; independent of estimator67's row loop.
      per_chain <- config$ppc_draws / 4L
      ix <- round(seq(1, nrow(fit$draws[[1]]), length.out = per_chain))
      S <- do.call(rbind, lapply(fit$draws, function(ch) as.matrix(ch)[ix, , drop = FALSE]))
      x <- d$x; one <- rep(1, length(x))
      left_gate <- plogis(100 * outer(S[, "kl"], x, "-"))
      right_gate <- plogis(-100 * outer(S[, "kr"], x, "-"))
      left_mean <- outer(S[, "a0l"], one) + outer(S[, "a1l"], x) +
        left_gate * (outer(S[, "a2l"], x^2) + outer(S[, "a3l"], x^3))
      right_mean <- outer(S[, "a0r"], one) + outer(S[, "a1r"], x) +
        right_gate * (outer(S[, "a2r"], x^2) + outer(S[, "a3r"], x^3))
      left_precision <- outer(S[, "tau1l"], one) * (1 - outer(S[, "tau2pl"], one) * left_gate)
      right_precision <- outer(S[, "tau1r"], one) * (1 - outer(S[, "tau2pr"], one) * right_gate)
      mu <- left_mean; precision <- left_precision
      mu[, x >= 0] <- right_mean[, x >= 0, drop = FALSE]
      precision[, x >= 0] <- right_precision[, x >= 0, drop = FALSE]
      if (spec$state_effect) mu <- mu + S[, paste0("u[", d$state, "]"), drop = FALSE]
      set.seed(20261005 + match(v, ids) * 1000 + match(model_id, models_w$model_id))
      rep_y <- matrix(rnorm(length(mu), as.vector(mu), as.vector(precision^-.5)), nrow(mu))
      rep_y <- rep_y * dd$scale + dd$center
      fitted <- mu * dd$scale + dd$center
      bin <- cut(d$population_fixed, seq(55000, 145000, 15000), right = FALSE, labels = FALSE)
      groups <- c(list(all = seq_len(nrow(d)), below = which(x < 0), above = which(x >= 0)),
        setNames(lapply(1:6, function(b) which(bin == b)), paste0("bin_", 1:6)))
      stat_funs <- list(mean = mean, sd = sd, min = min, max = max,
        q99 = function(z) unname(quantile(z, .99, type = 8)))
      expected_ppc <- list()
      for (group in names(groups)) {
        take <- groups[[group]]
        if (length(take) < 2) next
        for (stat in if (group == "all") names(stat_funs) else "mean") {
          observed <- stat_funs[[stat]](d$outcome_value[take])
          replicated_stat <- apply(rep_y[, take, drop = FALSE], 1, stat_funs[[stat]])
          difference <- sweep(rep_y[, take, drop = FALSE], 2, d$outcome_value[take], "-")
          expected_ppc[[length(expected_ppc) + 1L]] <- data.table(group = group, statistic = stat,
            n = length(take), observed = observed, predicted_median = median(replicated_stat),
            predicted_low = unname(quantile(replicated_stat, .025, type = 8)),
            predicted_high = unname(quantile(replicated_stat, .975, type = 8)),
            probability_replicate_ge_observed = mean(replicated_stat >= observed),
            fitted_mean_rmse = sqrt(mean((colMeans(fitted[, take, drop = FALSE]) - d$outcome_value[take])^2)),
            replicated_rmse_mean = mean(sqrt(rowMeans(difference^2))))
        }
      }
      expected_ppc <- rbindlist(expected_ppc)[order(group, statistic)]
      actual_ppc <- pick(ppc_w, outcome_id = v, model_id = model_id)[order(group, statistic)]
      numeric_cols <- setdiff(names(expected_ppc), c("group", "statistic"))
      record(paste0(name, "_posterior_predictive_checks"),
        identical(expected_ppc$group, actual_ppc$group) &&
        identical(expected_ppc$statistic, actual_ppc$statistic) &&
        eq(as.matrix(expected_ppc[, ..numeric_cols]), as.matrix(actual_ppc[, ..numeric_cols]), tol = 1e-8) &&
        all(actual_ppc$status == fit$status),
        "Independent matrix likelihood, state effects and seeds reproduce bins, tails and RMSE PPC.")
    }
  }
}

checks[, `:=`(stage = stage, scope = scope)]
destination <- file.path(diagnostic_dir, paste0("lotta_pilot_validation_checks_", stage, "_", scope))
fwrite(checks, paste0(destination, ".csv"), bom = TRUE)
write_parquet(checks, paste0(destination, ".parquet"))
print(checks)
cat(sprintf("\n%d/%d checks passed; stage=%s; scope=%s.\n", sum(checks$passed), nrow(checks), stage, scope))
if (any(!checks$passed)) stop("Independent LoTTA audit failed; inspect individual checks.")
