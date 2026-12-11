# Sensibilidad a composición predeterminada para el contraste primario de 56.
# El lado del score define los grupos; la selección especial bajo el umbral
# permanece en la muestra. El kernel triangular se aplica dentro de rdrobust.
cem_rd_sensitivity <- function(in_dir, baseline, cases) {
  d <- as.data.table(arrow::read_parquet(file.path(in_dir, "rd_withdrawal_2021_contrasts.parquet")))
  d <- d[contrast_id == "withdrawal_short" & data_variant == "audited" & complete == TRUE]
  d <- merge(d, baseline[, .(cvegeo, marg, logrev, logpop, base_hom)], by = "cvegeo", all.x = TRUE)
  stopifnot(!anyDuplicated(d, by = c("outcome_id", "cvegeo")))
  d[, `:=`(side = as.integer(running_2020 >= 0), inner = abs(running_2020) < 30000)]
  d[, stratum := paste(cve_ent, findInterval(marg, c(.8,.9)),
                       findInterval(logrev, log1p(c(4000,8000))), sep = "/")]
  results <- members <- balances <- list()
  for (y in unique(d$outcome_id)) for (s in c("national", "cases")) {
    local <- d[outcome_id == y & (s == "national" | cve_ent %in% cases)]
    available <- local[is.finite(marg) & is.finite(logrev)]
    strata <- available[inner == TRUE, .(nr = sum(side == 1L), nl = sum(side == 0L)), by = stratum][nr > 0 & nl > 0]
    weighted <- merge(available, strata, by = "stratum")[, weight := fifelse(side == 1L, 1, nr / nl)]
    # Sólo el kernel necesita truncamiento; usar el universo original al
    # calcular varianzas nearest-neighbor en el ajuste de referencia.
    for (sample in c("original","eligible","retained","cem")) {
      z <- copy(switch(sample, original = local, eligible = available, weighted))
      if (sample != "cem") z[, weight := rep(1,.N)]
      members[[length(members)+1L]] <- z[abs(running_2020) < 45000,
        .(scope = s, outcome = y, sample = sample, cvegeo, cve_ent, running_2020, side,
          receipt_2020, inner, stratum, weight)]
      # Escala fija en casos completos de la ventana local. Para la
      # referencia original se informa el N observado de cada covariable.
      for (v in c("marg","logrev","logpop","base_hom")) {
        ref <- available[inner == TRUE & is.finite(get(v))]
        denom <- sqrt((var(ref[side == 0L, get(v)]) + var(ref[side == 1L, get(v)])) / 2)
        obs <- z[inner == TRUE & is.finite(get(v))]
        for (kernel in c("uniform","triangular")) {
          w <- obs$weight
          if (kernel == "triangular") w <- w * (1 - abs(obs$running_2020) / 30000)
          hi <- obs$side == 1L
          gap <- if (any(hi) && any(!hi)) weighted.mean(obs[[v]][hi], w[hi]) -
            weighted.mean(obs[[v]][!hi], w[!hi]) else NA_real_
          balances[[length(balances)+1L]] <- data.table(scope = s, outcome = y, sample = sample,
            variable = v, kernel = kernel, n_left = sum(!hi), n_right = sum(hi), gap = gap,
            scale = denom, smd = if (is.finite(denom) && denom > 0) gap / denom else NA_real_)
        }
      }
      counts <- z[inner == TRUE, .(left = sum(side == 0L), right = sum(side == 1L),
                           states = uniqueN(cve_ent), treated_below = sum(side == 0L & receipt_2020 == 1L))]
      rec <- data.table(scope = s, outcome = y, sample = sample, counts,
        estimate = NA_real_, estimate_bc = NA_real_, se_robust = NA_real_, ci_low = NA_real_,
        ci_high = NA_real_, p_value = NA_real_, status = "insufficient_support", detail = "")
      # p=1, q=2; se NN usa tres vecinos. Evitar ajustes interpolantes sin
      # replicación local y registrar cualquier degeneración numérica adicional.
      distinct <- z[abs(running_2020) < 45000, .(nh = uniqueN(running_2020[inner]),
                                                nb = uniqueN(running_2020)), by = side]
      if (nrow(distinct) == 2L && all(distinct$nh >= 4L & distinct$nb >= 4L)) {
        notes <- character()
        fit <- tryCatch(withCallingHandlers(rdrobust::rdrobust(y = z$outcome_value,
          x = z$running_2020, weights = z$weight, h = 30000, b = 45000, p = 1, q = 2,
          kernel = "triangular", vce = "nn", masspoints = "adjust"),
          warning = function(w) notes <<- c(notes, conditionMessage(w))), error = function(e) e)
        if (inherits(fit, "error")) {
          rec[, `:=`(status = "fit_error", detail = conditionMessage(fit))]
        } else {
          rec[, `:=`(estimate = fit$coef[1,1], estimate_bc = fit$coef[2,1], se_robust = fit$se[3,1],
            ci_low = fit$ci[3,1], ci_high = fit$ci[3,2], p_value = fit$pv[3,1],
            status = "estimated", detail = paste(unique(notes), collapse = " | "))]
          if (any(!is.finite(unlist(rec[, .(estimate, estimate_bc, se_robust, ci_low, ci_high, p_value)]))) ||
              rec$se_robust <= 0) rec[, status := "degenerate_inference"]
        }
      }
      results[[length(results)+1L]] <- rec
    }
  }
  ans <- rbindlist(results)
  ans[, p_holm_six := p.adjust(fifelse(status == "estimated", p_value, NA_real_), "holm", n = 6L),
      by = .(sample, scope)]
  list(rd_estimates = ans, rd_membership = rbindlist(members), rd_balance = rbindlist(balances))
}
