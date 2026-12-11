source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("data.table", "arrow", "rdrobust"))

# See the dated analysis plan. All results are exploratory, not preregistered.
# The receipt/dose denominator ALWAYS refers to 2020, including score 2019.
panel <- read_model_input("rd_withdrawal_2021_panel.parquet")
stopifnot(!anyDuplicated(panel[, .(cvegeo, year)]))
outcomes <- data.table::data.table(
  outcome_id = c("security_log", "security_pc", "inegi_homicide",
                 "sesnsp_homicide", "total_crime", "narcomenudeo"),
  label = c("Security spending: log(1 + real MXN per capita)",
            "Security spending: real MXN per capita", "INEGI homicide deaths",
            "SESNSP intentional homicide", "SESNSP total recorded crime",
            "SESNSP recorded retail-drug offenses"),
  unit = c("log(1 + real-2020 MXN per capita)", "real-2020 MXN per capita",
           rep("annual count per 100,000 fixed-rule residents", 4))
)
contrasts <- list(
  withdrawal_short = list(pre = 2019:2020, post = 2021:2022, required = 2019:2022),
  withdrawal_long = list(pre = 2019:2020, post = 2021:2024, required = 2019:2024),
  withdrawal_short_common_long_sample = list(pre = 2019:2020, post = 2021:2022, required = 2019:2024),
  pre_active_change = list(pre = 2017:2018, post = 2019:2020, required = 2017:2020),
  pre_covid_change = list(pre = 2019L, post = 2020L, required = 2019:2020)
)
assignment <- unique(panel[, .(cvegeo, cve_ent, population_fixed, running_2020,
                               running_2019, receipt_2020, dose_2020_100mxn_pc)])
stopifnot(!anyDuplicated(assignment$cvegeo))
samples <- list()
for (v in outcomes$outcome_id) {
  variants <- if (v %in% c("sesnsp_homicide", "total_crime", "narcomenudeo")) {
    c("audited", "retain_reporting_zeros")
  } else "audited"
  for (variant in variants) {
    value_col <- if (variant == "audited") v else paste0(v, "_raw")
    for (cid in names(contrasts)) {
      cs <- contrasts[[cid]]
      zz <- panel[year %in% cs$required, .(
        complete = .N == length(cs$required) && all(is.finite(get(value_col))),
        n_required = length(cs$required), n_observed = sum(is.finite(get(value_col))),
        pre_value = mean(get(value_col)[year %in% cs$pre]),
        post_value = mean(get(value_col)[year %in% cs$post])
      ), by = cvegeo]
      zz[complete == FALSE, c("pre_value", "post_value") := list(NA_real_, NA_real_)]
      zz[, `:=`(outcome_value = post_value - pre_value,
                 outcome_id = v, contrast_id = cid, data_variant = variant)]
      zz <- merge(assignment, zz, by = "cvegeo", all.x = TRUE, sort = FALSE)
      samples[[length(samples) + 1L]] <- zz
    }
  }
}
samples <- data.table::rbindlist(samples)
stopifnot(!anyDuplicated(samples[, .(cvegeo, outcome_id, contrast_id, data_variant)]))
write_model_input(samples, "rd_withdrawal_2021_contrasts", csv = FALSE)

rd_fit <- function(z, y_col = "outcome_value", treatment = NULL, score = 2020L,
                   h = 30000, cluster_state = FALSE, donut = 0, bandwidth_override = NULL) {
  xx <- z[[paste0("running_", score)]]
  valid <- is.finite(xx) & is.finite(z[[y_col]]) & abs(xx) >= donut
  if (!is.null(treatment)) valid <- valid & is.finite(z[[treatment]])
  d <- z[valid]
  x <- d[[paste0("running_", score)]]
  args <- list(y = as.numeric(d[[y_col]]), x = x, c = 0, p = 1, q = 2,
               kernel = "triangular", vce = "nn", masspoints = "adjust")
  if (is.null(h)) args$bwselect <- "mserd" else {
    args$h <- c(h, h)
    args$b <- c(h, h) * 1.5
  }
  if (!is.null(bandwidth_override)) {
    args$h <- bandwidth_override[1:2]
    args$b <- bandwidth_override[3:4]
  }
  if (!is.null(treatment)) args$fuzzy <- as.numeric(d[[treatment]])
  if (cluster_state) args$cluster <- as.integer(factor(d$cve_ent))
  # Warnings remain visible and are also retained in output; errors are not
  # converted to zero estimates or p=1.
  warnings_seen <- character()
  fit <- tryCatch(withCallingHandlers(do.call(rdrobust::rdrobust, args),
    warning = function(w) warnings_seen <<- c(warnings_seen, conditionMessage(w))),
    error = function(e) e)
  if (inherits(fit, "error")) return(data.table::data.table(
    status = "error", error_message = conditionMessage(fit),
    warnings = paste(unique(warnings_seen), collapse = " | "), observations = nrow(d)))
  hside <- ifelse(x < 0, fit$bws[1, 1], fit$bws[1, 2])
  bside <- ifelse(x < 0, fit$bws[2, 1], fit$bws[2, 2])
  data.table::data.table(
    status = "ok", error_message = NA_character_,
    warnings = paste(unique(warnings_seen), collapse = " | "),
    observations = nrow(d), n_left = fit$N_h[1], n_right = fit$N_h[2],
    clusters_h = data.table::uniqueN(d$cve_ent[abs(x) < hside]),
    clusters_b = data.table::uniqueN(d$cve_ent[abs(x) < bside]),
    h_left = fit$bws[1, 1], h_right = fit$bws[1, 2],
    b_left = fit$bws[2, 1], b_right = fit$bws[2, 2],
    estimate = fit$coef[1, 1], estimate_bc = fit$coef[2, 1],
    se_robust = fit$se[3, 1], p_value = fit$pv[3, 1],
    ci_low = fit$ci[3, 1], ci_high = fit$ci[3, 2],
    approximate_mde80 = (qnorm(.975) + qnorm(.8)) * fit$se[3, 1],
    cluster_state = cluster_state, donut = donut,
    inference = if (cluster_state) "rdrobust_RBC_state_cluster" else "rdrobust_RBC_NN"
  )
}

specs <- data.table::data.table(
  spec_id = c("h30000", "h20000", "h50000", "mserd", "h30000_state_cluster", "h30000_donut1000"),
  h = c(30000, 20000, 50000, NA_real_, 30000, 30000),
  state_cluster = c(FALSE, FALSE, FALSE, FALSE, TRUE, FALSE),
  donut = c(0, 0, 0, 0, 0, 1000)
)
estimates <- list()
first_stages <- list()
missingness <- list()
keys <- unique(samples[, .(outcome_id, contrast_id, data_variant)])
for (i in seq_len(nrow(keys))) {
  key <- keys[i]
  z <- samples[outcome_id == key$outcome_id & contrast_id == key$contrast_id &
                 data_variant == key$data_variant]
  is_main <- key$contrast_id == "withdrawal_short" && key$data_variant == "audited"
  score_set <- if (key$data_variant == "audited") c(2020L, 2019L) else 2020L
  for (score in score_set) {
    spec_set <- if (is_main && score == 2020L) specs else specs[spec_id == "h30000"]
    for (j in seq_len(nrow(spec_set))) {
      sp <- spec_set[j]
      meta <- cbind(key, data.table::data.table(score_year = score, spec_id = sp$spec_id))
      treatments <- if (is_main) c("reduced_form", "receipt_2020", "dose_2020_100mxn_pc") else "reduced_form"
      matched_fits <- list()
      for (tr in treatments) {
        fit <- rd_fit(z, treatment = if (tr == "reduced_form") NULL else tr,
                      score = score, h = if (is.na(sp$h)) NULL else sp$h,
                      cluster_state = sp$state_cluster, donut = sp$donut)
        fit[, `:=`(estimand = tr, causal_status = if (tr == "reduced_form")
          "exploratory_difference_in_population_discontinuities" else
          "descriptive_Wald_not_validated_LATE")]
        matched_fits[[tr]] <- fit
        estimates[[length(estimates) + 1L]] <- cbind(meta, fit)
      }
      if (is_main) for (tr in c("receipt_2020", "dose_2020_100mxn_pc")) {
        target <- matched_fits[[tr]]
        if (target$status != "ok") stop("Cannot document first stage for failed fuzzy fit.")
        actual_bandwidths <- as.numeric(target[, .(h_left, h_right, b_left, b_right)])
        fit <- rd_fit(z[complete == TRUE], y_col = tr, score = score,
                      h = if (is.na(sp$h)) NULL else sp$h,
                      cluster_state = sp$state_cluster, donut = sp$donut,
                      bandwidth_override = actual_bandwidths)
        fit[, `:=`(treatment = tr, bandwidth_matched_to = "corresponding_fuzzy_fit")]
        first_stages[[length(first_stages) + 1L]] <- cbind(meta, fit)
      }
    }
    obs <- data.table::copy(z)
    obs[, observed := as.numeric(complete)]
    if (stats::var(obs$observed) > 0) {
      fit <- rd_fit(obs, y_col = "observed", score = score)
      missingness[[length(missingness) + 1L]] <- cbind(key, data.table::data.table(score_year = score), fit)
    }
  }
}
est <- data.table::rbindlist(estimates, fill = TRUE)
est[, p_holm_block := p.adjust(p_value, "holm", n = 6L),
    by = .(score_year, contrast_id, data_variant, spec_id, estimand)]
est[, p_holm_all_post_scan := NA_real_]
est[grepl("^withdrawal_", contrast_id), p_holm_all_post_scan := p.adjust(p_value, "holm")]
est[, primary_specification := score_year == 2020L & contrast_id == "withdrawal_short" &
      data_variant == "audited" & spec_id == "h30000" & estimand == "reduced_form"]
stopifnot(sum(est$primary_specification) == 6L)
first <- data.table::rbindlist(first_stages, fill = TRUE)
missing <- data.table::rbindlist(missingness, fill = TRUE)
missing[, p_holm_block := p.adjust(p_value, "holm", n = 6L),
        by = .(score_year, contrast_id, data_variant)]

# Baseline and post discontinuities on IDENTICAL paired samples. Their
# conventional difference must equal the RD on individual change scores.
decomposition <- list()
for (v in outcomes$outcome_id) {
  z <- samples[outcome_id == v & contrast_id == "withdrawal_short" & data_variant == "audited" & complete]
  for (period in c("pre_value", "post_value", "outcome_value")) {
    decomposition[[length(decomposition) + 1L]] <- cbind(
      data.table::data.table(outcome_id = v, period = period), rd_fit(z, y_col = period))
  }
}
decomposition <- data.table::rbindlist(decomposition, fill = TRUE)
identity <- data.table::dcast(decomposition, outcome_id ~ period, value.var = "estimate")
stopifnot(all(abs(identity$post_value - identity$pre_value - identity$outcome_value) < 1e-7))

# Precision/selection audit: standard errors and MDE are diagnostics, not
# evidence that zero or a policy-relevant effect has been established.
support <- samples[, .(
  universe = .N, complete = sum(complete),
  complete_below_h30 = sum(complete & running_2020 < 0 & abs(running_2020) < 30000),
  complete_above_h30 = sum(complete & running_2020 >= 0 & abs(running_2020) < 30000),
  recipients_below_h30 = sum(complete & receipt_2020 == 1 & running_2020 < 0 & abs(running_2020) < 30000),
  nonrecipients_above_h30 = sum(complete & receipt_2020 == 0 & running_2020 >= 0 & abs(running_2020) < 30000)
), by = .(outcome_id, contrast_id, data_variant)]
write_tabular(outcomes, "models/rd_withdrawal_outcome_dictionary")
write_tabular(est, "models/rd_withdrawal_estimates")
write_tabular(first, "models/rd_withdrawal_first_stages")
write_tabular(missing, "models/rd_withdrawal_missingness")
write_tabular(decomposition, "models/rd_withdrawal_decomposition")
write_tabular(support, "models/rd_withdrawal_support")
# Refresh the existing model-facing manifest from actual Parquet metadata.
# This also removes stale row/column counts left by earlier panel versions.
input_files <- list.files(model_inputs_dir, pattern = "\\.parquet$", full.names = TRUE)
input_manifest <- data.table::rbindlist(lapply(input_files, function(path) {
  tab <- arrow::read_parquet(path, as_data_frame = FALSE)
  data.table::data.table(file = basename(path), rows = nrow(tab), cols = ncol(tab),
                         size_mb = round(file.info(path)$size / 1024^2, 2))
}))
data.table::fwrite(input_manifest, file.path(model_inputs_dir, "model_input_manifest.csv"), bom = TRUE)
writeLines(capture.output(sessionInfo()), file.path(processed_dir, "models", "rd_withdrawal_sessionInfo.txt"))
print(est[primary_specification == TRUE, .(outcome_id, estimate_bc, ci_low, ci_high, p_value,
                                 p_holm_block, n_left, n_right, clusters_h)])
message("Exploratory withdrawal RD complete; full scan retained, no significance-based selection.")
