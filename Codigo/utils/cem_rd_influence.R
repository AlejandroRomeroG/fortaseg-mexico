# Diagnóstico posterior a observar los resultados RD en los casos seleccionados.
# Reutiliza los pesos municipales de cada estrato y lado, incluso fuera de b
# para preservar los vecinos utilizados por la varianza NN. Un estado omitido
# contiene estratos enteros porque el emparejamiento fue exacto por entidad.
cem_rd_influence <- function(rd_membership, in_dir) {
  members <- data.table::as.data.table(rd_membership)[scope == "cases" & sample == "cem"]
  weights <- unique(members[, .(outcome, stratum, side, weight)])
  stopifnot(!anyDuplicated(weights, by = c("outcome", "stratum", "side")))
  fiscal <- data.table::as.data.table(arrow::read_parquet(file.path(in_dir, "fiscal_adjustment_panel.parquet"),
    col_select = c("cvegeo", "year", "marginalization_index_normalized", "total_revenue_real_2020_pc")))
  baseline <- fiscal[year == 2015L & is.finite(marginalization_index_normalized) &
                     is.finite(total_revenue_real_2020_pc), .(cvegeo,
    margin = marginalization_index_normalized, logrev = log1p(total_revenue_real_2020_pc))]
  d <- data.table::as.data.table(arrow::read_parquet(file.path(in_dir, "rd_withdrawal_2021_contrasts.parquet")))
  d <- d[data_variant == "audited" & contrast_id %in% c("withdrawal_short", "pre_active_change")]
  stopifnot(!anyDuplicated(d, by = c("cvegeo", "outcome_id", "contrast_id")),
            !anyDuplicated(baseline$cvegeo))
  pre <- d[contrast_id == "pre_active_change", .(cvegeo, outcome_id, placebo = outcome_value)]
  d <- merge(d[contrast_id == "withdrawal_short" & complete == TRUE], pre,
             by = c("cvegeo", "outcome_id"), all.x = TRUE)
  d <- merge(d, baseline, by = "cvegeo")
  d[, stratum := paste(cve_ent, findInterval(margin, c(.8, .9)),
                       findInterval(logrev, log1p(c(4000, 8000))), sep = "/")]
  d[, `:=`(side = as.integer(running_2020 >= 0), outcome = outcome_id)]
  d <- merge(d, weights, by = c("outcome", "stratum", "side"), sort = FALSE)
  within_b <- d[abs(running_2020) < 45000, .(outcome, cvegeo, weight)]
  check <- merge(within_b, members[, .(outcome, cvegeo, published = weight)], by = c("outcome", "cvegeo"))
  stopifnot(nrow(check) == nrow(within_b), nrow(check) == nrow(members),
            all(abs(check$weight - check$published) < 1e-12))
  attempt <- function(dt, y, omit) {
    placebo <- y == "placebo"
    z <- if (omit == "none") dt else dt[cve_ent != omit]
    val <- if (placebo) z$placebo else z$outcome_value
    missing_h <- sum(abs(z$running_2020) < 30000 & !is.finite(val))
    z <- z[is.finite(val)]
    x <- z$running_2020
    dep <- if (placebo) z$placebo else z$outcome_value
    nh <- c(length(unique(x[x < 0 & x > -30000])), length(unique(x[x >= 0 & x < 30000])))
    nb <- c(length(unique(x[x < 0 & x > -45000])), length(unique(x[x >= 0 & x < 45000])))
    out <- data.table::data.table(
      outcome = dt$outcome[1L], contrast = if (placebo) "pre_active_change" else "withdrawal_short",
      omitted_state = omit, states_h = data.table::uniqueN(z$cve_ent[abs(x) < 30000]),
      left_h = sum(x < 0 & x > -30000), right_h = sum(x >= 0 & x < 30000),
      distinct_left_h = nh[1L], distinct_right_h = nh[2L],
      distinct_left_b = nb[1L], distinct_right_b = nb[2L], missing_h = missing_h,
      available_nn = length(x), outside_b_nn = sum(abs(x) >= 45000),
      estimate = NA_real_, estimate_bc = NA_real_, se_robust = NA_real_, ci_low = NA_real_,
      ci_high = NA_real_, p_value = NA_real_, status = "insufficient_support", detail = "")
    if (any(c(nh, nb) < 4L)) {
      out[, detail := "Se requieren cuatro valores distintos de población por lado en h y b, como en el RD CEM principal."]
      return(out)
    }
    notes <- character()
    fit <- tryCatch(withCallingHandlers(rdrobust::rdrobust(y = dep, x = x, weights = z$weight,
      h = 30000, b = 45000, p = 1L, q = 2L, kernel = "triangular", vce = "nn", masspoints = "adjust"),
      warning = function(w) notes <<- c(notes, conditionMessage(w))), error = function(e) e)
    if (inherits(fit, "error")) return(out[, `:=`(status = "fit_error", detail = conditionMessage(fit))][])
    out[, `:=`(estimate = fit$coef[1, 1], estimate_bc = fit$coef[2, 1], se_robust = fit$se[3, 1],
               ci_low = fit$ci[3, 1], ci_high = fit$ci[3, 2], p_value = fit$pv[3, 1],
               status = "estimated", detail = paste(notes, collapse = " | "))]
    if (!all(is.finite(unlist(out[, .(estimate, estimate_bc, se_robust, ci_low, ci_high, p_value)]))) ||
        out$se_robust <= 0) out[, status := "degenerate_inference"]
    out
  }
  result <- list()
  for (id in sort(unique(members$outcome))) {
    selected <- d[outcome == id]
    states <- sort(unique(selected[abs(running_2020) < 30000, cve_ent]))
    for (omit in c("none", states)) {
      result[[length(result) + 1L]] <- attempt(selected, "withdrawal", omit)
    }
    result[[length(result) + 1L]] <- attempt(selected, "placebo", "none")
  }
  table <- data.table::rbindlist(result)
  table[, p_holm_six := p.adjust(ifelse(status == "estimated", p_value, NA_real_), method = "holm",
                                n = 6L), by = .(contrast, omitted_state)]
  list(rd_influence = table[])
}
