# La rama CCK de contdid 0.1.0 (script 24) resta mean(dy[D == 0]) y ajusta
# npiv(Y=dy_centrado, X=D, W=D) en receptores. Sus pesos CEM son unitarios.
# Aquí sustituimos sólo la media del grupo control por su media ponderada.
cem_cck_curve <- function(membership, root) {
  inputs <- file.path(root, "Datos", "processed", "models")
  collapsed <- data.table::as.data.table(arrow::read_parquet(
    file.path(inputs, "main_cgbs_collapsed_panel.parquet")))
  original <- data.table::as.data.table(arrow::read_parquet(
    file.path(inputs, "main_cgbs_att_curve.parquet")))
  outcome_ids <- c(security_log1p = "log1p_security_public_broad_expenditure_real_2020_pc",
                   narcomenudeo = "sesnsp_narcomenudeo_rate_100k")
  seeds <- c(security_log1p = 20260711L, narcomenudeo = 20260712L)
  selected <- data.table::as.data.table(membership)
  stopifnot(!anyDuplicated(collapsed, by = c("outcome", "cvegeo")))

  fit_cck <- function(dose, change, seed) {
    set.seed(seed)
    # Misma selección de dimensión, base, grilla y réplicas que en 24.
    # npiv evalúa h en las dosis observadas. X.grid entra en la selección.
    npiv::npiv(Y = change, X = dose, W = dose,
               X.grid = seq(min(dose), max(dose), length.out = 50L),
               knots = "quantile", boot.num = 999L, J.x.degree = 3L,
               K.w.degree = 3L, progress = FALSE)
  }
  attempts <- curves <- list()
  for (y in names(outcome_ids)) {
    code <- outcome_ids[[y]]
    source <- collapsed[outcome == code][order(cvegeo)]
    source[, cvegeo := as.character(cvegeo)]
    recipients <- source[treated == 1L]
    benchmark <- fit_cck(recipients$dose, recipients$delta_outcome -
                           mean(source[treated == 0L, delta_outcome]), seeds[[y]])
    check <- data.table::data.table(dose = recipients$dose, fitted = as.numeric(benchmark$h))[order(dose)]
    published <- original[outcome == code][order(dose)]
    stopifnot(nrow(check) == nrow(published), isTRUE(all.equal(check$dose, published$dose)))
    reference_error <- max(abs(check$fitted - published$att_d_given_d))
    stopifnot(is.finite(reference_error), reference_error < 1e-7)

    for (scope_id in c("national", "cases")) for (spec in c("main", "fine", "bins_only")) {
      d <- selected[outcome == y & scope == scope_id & design == spec & weight > 0,
                    .(cvegeo, treated, dose, weight)]
      stopifnot(!anyDuplicated(d$cvegeo), all(d$cvegeo %in% source$cvegeo),
                all(d[treated == 1L, weight] == 1))
      s <- source[d, on = "cvegeo"]
      stopifnot(identical(as.integer(s$treated), as.integer(d$treated)),
                isTRUE(all.equal(s$dose, d$dose, tolerance = 1e-10)))
      s <- s[order(cvegeo)]
      tx <- s[treated == 1L]
      ct <- s[treated == 0L]
      dose <- tx$dose
      bounds <- if (nrow(tx)) as.numeric(quantile(dose, c(0, .05, .95, 1))) else rep(NA_real_, 4L)
      center <- if (nrow(ct)) weighted.mean(ct$delta_outcome, ct$weight) else NA_real_
      centered <- tx$delta_outcome - center
      report <- data.table::data.table(outcome = y, scope = scope_id, design = spec,
        treated = nrow(tx), controls = nrow(ct), distinct_doses = data.table::uniqueN(dose),
        dose_min = bounds[1], dose_p05 = bounds[2], dose_p95 = bounds[3], dose_max = bounds[4],
        control_change_weighted = center, control_change_unweighted = if (nrow(ct)) mean(ct$delta_outcome) else NA_real_,
        att_change_oracle = if (nrow(tx) && nrow(ct)) mean(centered) else NA_real_,
        benchmark_max_error = reference_error, seed = seeds[[y]],
        spline_segments = NA_integer_, spline_dimension = NA_integer_, spline_rank = NA_integer_,
        residual_df = NA_integer_, att_oracle_error = NA_real_, spline_oracle_error = NA_real_,
        status = "no_matched_sample", detail = "", warnings = "")
      if (nrow(tx) && nrow(ct)) {
        if (report$distinct_doses < 4L) {
          report[, `:=`(status = "insufficient_distinct_doses",
                        detail = "Fewer than four distinct doses for the cubic B-spline basis.")]
        } else {
          messages <- character()
          fit <- tryCatch(withCallingHandlers(fit_cck(dose, centered, seeds[[y]]),
            warning = function(w) { messages <<- c(messages, conditionMessage(w)) }),
            error = function(e) e)
          report[, warnings := paste(unique(messages), collapse = " | ")]
          if (inherits(fit, "error")) {
            report[, `:=`(status = "cck_error", detail = conditionMessage(fit))]
          } else {
            segments <- as.integer(fit$J.x.segments)
            stopifnot(fit$J.x.degree == 3L, fit$K.w.segments == segments, segments >= 1L)
            cuts <- as.numeric(stats::quantile(dose, seq(0, 1, length.out = segments + 1L)))
            report[, `:=`(spline_segments = segments, spline_dimension = segments + 3L)]
            if (anyDuplicated(cuts)) {
              report[, `:=`(status = "repeated_knots", detail = "Repeated quantiles in selected spline.")]
            } else {
              basis <- splines::bs(dose, knots = cuts[-c(1L, length(cuts))],
                                   degree = 3L, intercept = TRUE, Boundary.knots = range(cuts))
              lsfit <- stats::lm.fit(basis, centered)
              report[, `:=`(spline_rank = lsfit$rank, residual_df = nrow(tx) - lsfit$rank)]
              points <- as.numeric(fit$h)
              if (lsfit$rank < ncol(basis) || length(points) != length(dose) || any(!is.finite(points))) {
                report[, `:=`(status = "unidentified_curve", detail = "Singular basis or invalid fitted values.")]
              } else {
                # X=W y una base con intercepto: oráculos independientes de
                # mínimos cuadrados por dosis y de la media del contraste.
                report[, `:=`(spline_oracle_error = max(abs(points - lsfit$fitted.values)),
                              att_oracle_error = abs(mean(points) - att_change_oracle))]
                tolerance <- 1e-7 * max(1, abs(centered))
                stopifnot(report$spline_oracle_error < tolerance, report$att_oracle_error < tolerance)
                report[, `:=`(status = "point_curve",
                  detail = paste("Dose-specific changes relative to the pooled CEM control mean.",
                                 "Dose-specific causal attribution requires this reference to be valid at each dose."))]
                curves[[length(curves) + 1L]] <- data.table::data.table(
                  outcome = y, scope = scope_id, design = spec, cvegeo = tx$cvegeo,
                  dose = dose, att_d_given_d = points, interior_support = dose >= bounds[2] & dose <= bounds[3])
              }
            }
          }
        }
      }
      attempts[[length(attempts) + 1L]] <- report
    }
  }
  curve <- if (length(curves)) data.table::rbindlist(curves)[order(outcome, scope, design, dose)] else
    data.table::data.table(outcome = character(), scope = character(), design = character(),
                          cvegeo = character(), dose = numeric(), att_d_given_d = numeric(),
                          interior_support = logical())
  list(cck_attempts = data.table::rbindlist(attempts), cck_curve = curve)
}
