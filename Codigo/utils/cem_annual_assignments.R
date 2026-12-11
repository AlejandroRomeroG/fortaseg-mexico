# Sensibilidades CEM del experimento de asignación anual. Se usan resultados
# originales del panel del script 44. Cada estimación contiene una fila por
# municipio. Los grupos de intensidad se definen con los terciles nacionales
# de dosis positivas de 2018–2020 usados por el script 45.
cem_annual_assignments <- function(root, case_states = c("02", "03", "06", "09", "11", "23", "25", "27")) {
  panel <- data.table::as.data.table(arrow::read_parquet(file.path(
    root, "Datos", "model_inputs", "fortaseg_timevarying_treatment_panel.parquet"
  )))
  outcomes <- c("outcome_security_log", "outcome_narcomenudeo_rate", "outcome_homicide_rate")
  balance_vars <- c("log_population_2015", "marginalization_2015", "log_revenue_pc_2015",
                    "baseline_homicide_rate_2015", "baseline_narcomenudeo_rate_2015",
                    "baseline_security_log_2015")
  cols <- c("cvegeo", "cve_ent", "year", "fortaseg_amount_nominal_real_2020",
            "active_fortaseg_pc2015", "population_2015", balance_vars, outcomes)
  stopifnot(all(cols %in% names(panel)), !anyDuplicated(panel, by = c("cvegeo", "year")),
            all(panel$cve_ent == substr(panel$cvegeo, 1, 2)),
            all(grepl("^[0-9]{5}$", panel$cvegeo)), all(case_states %in% panel$cve_ent))
  panel <- panel[year %in% 2015:2024, ..cols]
  data.table::setorder(panel, cvegeo, year)
  stopifnot(panel[, all(.N == 10L), by = cvegeo][, all(V1)])
  # La cuantificación de dosis reproduce primero el universo nacional original.
  cuts <- panel[year %in% 2018:2020 & is.finite(active_fortaseg_pc2015) &
                  active_fortaseg_pc2015 > 0,
                stats::quantile(active_fortaseg_pc2015, c(0.33, 0.67), names = FALSE)]
  # Se exige línea basal fiscal y presencia en el catálogo de marginación de
  # 2015. Los polígonos creados posteriormente carecen de esta última medición.
  panel <- panel[is.finite(population_2015) & population_2015 > 0 &
                   is.finite(marginalization_2015) & is.finite(log_revenue_pc_2015)]
  stopifnot(all(is.finite(panel$fortaseg_amount_nominal_real_2020)),
            all(panel$fortaseg_amount_nominal_real_2020 >= 0))
  panel[, assigned := as.integer(fortaseg_amount_nominal_real_2020 > 0)]
  panel[, history := data.table::shift(
    Reduce(paste0, assigned[year >= 2016L], accumulate = TRUE), fill = "inicio"
  )[match(year, 2016:2024)], by = cvegeo]
  panel[, pop_bin := findInterval(population_2015,
    c(25000, 50000, 75000, 100000, 150000, 250000, 500000))]
  panel[, marginal_bin := findInterval(marginalization_2015, c(0.8, 0.9))]
  panel[, revenue_bin := findInterval(log_revenue_pc_2015, log1p(c(4000, 8000)))]
  panel[, stratum := paste(cve_ent, history, pop_bin, marginal_bin, revenue_bin, sep = "/")]
  panel[, dose := active_fortaseg_pc2015]

  # CR1 por entidad para la brecha de cambios entre medias ponderadas.
  # Inferencia condicional en muestra y pesos fijados, con t(G-1).
  contrast_stats <- function(d, w) {
    arm <- d$treated == 1L
    y <- d$change
    n <- nrow(d)
    g <- data.table::uniqueN(d$cve_ent)
    ans <- c(estimate = NA_real_, se = NA_real_, lo = NA_real_, hi = NA_real_,
             p = NA_real_, clusters = as.numeric(g))
    if (!any(arm) || !any(!arm)) return(ans)
    wt <- sum(w[arm])
    wc <- sum(w[!arm])
    mt <- sum(w[arm] * y[arm]) / wt
    mc <- sum(w[!arm] * y[!arm]) / wc
    ans["estimate"] <- mt - mc
    if (g < 2L || n <= 2L) return(ans)
    influence <- ifelse(arm, w * (y - mt) / wt, -w * (y - mc) / wc)
    scores <- rowsum(influence, d$cve_ent)
    se <- sqrt(sum(scores^2) * (g / (g - 1)) * ((n - 1) / (n - 2)))
    if (!is.finite(se) || se <= sqrt(.Machine$double.eps) * max(1, abs(mt), abs(mc))) {
      return(ans)
    }
    ans["se"] <- se
    half <- stats::qt(0.975, g - 1L) * se
    ans[c("lo", "hi")] <- (mt - mc) + c(-half, half)
    ans["p"] <- 2 * stats::pt(-abs((mt - mc) / se), g - 1L)
    ans
  }

  run_contrast <- function(year_t, year_y, kind, variable, universe, states) {
    base <- panel[year == year_t & cve_ent %in% states]
    if (kind == "annual_assignment") {
      base[, treated := assigned]
    } else {
      base <- base[is.finite(dose) & dose > 0 & (dose <= cuts[1] | dose >= cuts[2])]
      base[, treated := as.integer(dose >= cuts[2])]
    }
    prior <- panel[year == year_t - 1L, .(cvegeo, y_pre = get(variable))]
    after <- panel[year == year_y, .(cvegeo, y_post = get(variable))]
    base[prior, on = "cvegeo", y_pre := i.y_pre]
    base[after, on = "cvegeo", y_post := i.y_post]
    base[, change := y_post - y_pre]
    d <- base[is.finite(change)]
    # Soporte para ATT: cada tratado debe quedar dentro del rango de
    # población basal de los controles de su MISMO estrato. Un empate
    # exacto es válido cuando sólo hay un control en la celda.
    ranges <- d[treated == 0L, .(control_min = min(population_2015),
                                 control_max = max(population_2015)), by = stratum]
    weight_mixed_strata <- function(x) {
      x[, nt := sum(treated), by = stratum]
      x <- x[nt > 0L]
      x[, cem_weight := ifelse(treated == 1L, 1, nt / sum(treated == 0L)), by = stratum]
      x
    }
    bins <- weight_mixed_strata(ranges[d, on = "stratum", nomatch = NULL])
    matched <- weight_mixed_strata(bins[treated == 0L | data.table::between(
      population_2015, control_min, control_max
    )])
    stopifnot(!anyDuplicated(matched$cvegeo), all(is.finite(matched$cem_weight)),
              isTRUE(all.equal(sum(matched[treated == 1L, cem_weight]),
                               sum(matched[treated == 0L, cem_weight]))))
    raw <- contrast_stats(d, rep(1, nrow(d)))
    fit_bins <- contrast_stats(bins, bins$cem_weight)
    unweighted <- contrast_stats(matched, rep(1, nrow(matched)))
    fit <- contrast_stats(matched, matched$cem_weight)
    weight_controls <- matched[treated == 0L, cem_weight]
    support <- data.table::data.table(
      design_treated = sum(base$treated), design_controls = sum(base$treated == 0L),
      complete_treated = sum(d$treated), complete_controls = sum(d$treated == 0L),
      bins_only_treated = sum(bins$treated), bins_only_controls = sum(bins$treated == 0L),
      bins_only_states = data.table::uniqueN(bins$cve_ent),
      retained_treated = sum(matched$treated), retained_controls = length(weight_controls),
      control_ess = if (length(weight_controls)) sum(weight_controls)^2 / sum(weight_controls^2) else 0,
      max_control_weight_share = if (length(weight_controls)) max(weight_controls) / sum(weight_controls) else NA_real_,
      strata = data.table::uniqueN(matched$stratum), states = data.table::uniqueN(matched$cve_ent),
      dose_q33 = cuts[1], dose_q67 = cuts[2]
    )
    estimates <- data.table::data.table(
      estimate_raw = unname(raw["estimate"]), se_raw_state = unname(raw["se"]),
      raw_ci_low = unname(raw["lo"]), raw_ci_high = unname(raw["hi"]),
      estimate_bins_only = unname(fit_bins["estimate"]), se_bins_only_state = unname(fit_bins["se"]),
      estimate_retained_unweighted = unname(unweighted["estimate"]),
      estimate_cem = unname(fit["estimate"]), se_state = unname(fit["se"]),
      ci_low = unname(fit["lo"]), ci_high = unname(fit["hi"]), p_value = unname(fit["p"]),
      clusters = as.integer(fit["clusters"]),
      status = if (!nrow(matched)) "sin_soporte" else if (!is.finite(fit["se"])) "solo_puntual" else "estimado"
    )
    balance <- data.table::rbindlist(lapply(balance_vars, function(v) {
      gaps <- function(s, w) {
        ok <- is.finite(s[[v]])
        t <- ok & s$treated == 1L
        c <- ok & s$treated == 0L
        if (!any(t) || !any(c)) return(NA_real_)
        stats::weighted.mean(s[[v]][t], w[t]) - stats::weighted.mean(s[[v]][c], w[c])
      }
      # Escalamiento fijo específico de outcome y universo antes del matching.
      tv <- d[treated == 1L & is.finite(get(v)), get(v)]
      cv <- d[treated == 0L & is.finite(get(v)), get(v)]
      scale <- sqrt((stats::var(tv) + stats::var(cv)) / 2)
      a <- gaps(d, rep(1, nrow(d)))
      b <- gaps(matched, matched$cem_weight)
      b_bins <- gaps(bins, bins$cem_weight)
      data.table::data.table(variable = v, gap_raw = a, gap_cem = b, scale_raw = scale,
        smd_raw = if (is.finite(scale) && scale > 0) a / scale else NA_real_,
        smd_bins_only = if (is.finite(scale) && scale > 0) b_bins / scale else NA_real_,
        smd_cem = if (is.finite(scale) && scale > 0) b / scale else NA_real_,
        observed_matched_treated = matched[treated == 1L & is.finite(get(v)), .N],
        observed_matched_controls = matched[treated == 0L & is.finite(get(v)), .N])
    }))
    weight_cols <- c("cvegeo", "cve_ent", "history", "stratum", "treated", "cem_weight",
                     "population_2015", "control_min", "control_max", "dose", "y_pre", "y_post", "change")
    add_keys <- function(tab) {
      n <- nrow(tab)
      keys <- data.table::data.table(universe = rep(universe, n), contrast = rep(kind, n),
        treatment_year = rep(year_t, n), reference_year = rep(year_t - 1L, n),
        outcome_year = rep(year_y, n), outcome = rep(variable, n))
      cbind(keys, tab)
    }
    lapply(list(annual_support = support, annual_estimates = estimates, annual_balance = balance,
                annual_weights = matched[, ..weight_cols], annual_bins_weights = bins[, ..weight_cols]), add_keys)
  }

  cells <- list()
  geographies <- list(national = sort(unique(panel$cve_ent)), selected_states = case_states)
  for (universe in names(geographies)) {
    for (year_t in 2016:2020) {
      kinds <- "annual_assignment"
      if (year_t >= 2018L) kinds <- c(kinds, "positive_dose_terciles")
      for (kind in kinds) {
        years_y <- year_t
        # 2021–2024 replican las ventanas de seguimiento de la dosis de 2020
        # del experimento DML, para el estimando descriptivo de grupos extremos.
        if (year_t == 2020L && kind == "positive_dose_terciles") years_y <- 2020:2024
        for (year_y in years_y) {
          for (v in outcomes) {
            cells[[length(cells) + 1L]] <- run_contrast(year_t, year_y, kind, v, universe,
                                                       geographies[[universe]])
          }
        }
      }
    }
  }
  out <- lapply(names(cells[[1L]]), function(nm) {
    data.table::rbindlist(lapply(cells, `[[`, nm), use.names = TRUE)
  })
  names(out) <- names(cells[[1L]])
  out$annual_estimates[, p_holm := stats::p.adjust(p_value, method = "holm", n = .N),
                       by = .(universe, contrast)]
  out$experiment_scope <- data.table::data.table(
    experiment = c("24_CGBS_CCK", "25_35_TWFE", "69_72_Wooldridge", "81_85_VEB",
                   "44_45_DML", "47_63_RD", "66_67_LoTTA"),
    interpretation = c(
      "CEM para el contraste agregado de cambios de asignados frente a nunca asignados. La curva CCK requiere su propio estimador.",
      "Sensibilidad de FE y dosis a la composición y ponderación de la muestra con soporte.",
      "Sensibilidad del contraste de retiro a soporte y pendientes heterogéneas según la especificación estimable.",
      "Eventos de violencia política registrados. El emparejamiento deja por evaluar cambios temporales en la captura.",
      "Dos asociaciones de cambios: asignación binaria anual y terciles positivos extremos. Comparar grupos discretos difiere del ATET DML en dos dosis puntuales.",
      "Sensibilidad RD de composición a ambos lados del umbral. Conserva la variable de asignación poblacional y el estimador local.",
      "El análisis bayesiano local modela selección o resultados en el umbral. Introducir pesos CEM en su verosimilitud requeriría especificar y validar otro modelo."
    )
  )
  out
}
