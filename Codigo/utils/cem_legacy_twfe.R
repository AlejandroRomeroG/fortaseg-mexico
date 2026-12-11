# Sensibilidad de los benchmarks direct_loss_2020 del script 25 sobre los
# años observables de cada resultado. Los pesos CEM se fijan por municipio.
# PPML conserva los conteos y el offset log(población) original.
cem_legacy_twfe <- function(panel, history, cases, make_membership) {
  outcomes <- c(
    "log1p_security_public_broad_expenditure_real_2020_pc", "sesnsp_narcomenudeo_rate_100k",
    "sesnsp_homicide_doloso_rate_100k", "homicide_occurrence_deaths_rate_100k",
    "sesnsp_femicide_rate_100k", "sesnsp_extortion_rate_100k", "sesnsp_kidnapping_rate_100k",
    "sesnsp_vehicle_theft_rate_100k", "sesnsp_business_robbery_rate_100k",
    "sesnsp_total_reported_crimes_rate_100k", "sesnsp_narcomenudeo"
  )
  stopifnot(all(outcomes %in% names(panel)), !anyDuplicated(panel, by = c("cvegeo", "year")),
            !anyDuplicated(history$cvegeo))
  baseline_ok <- history[, is.finite(population) & population > 0 &
    is.finite(logpop) & is.finite(marg) & is.finite(logrev) & is.finite(base_hom) &
    population_source %in% "conapo_projection"]
  h <- data.table::copy(history)
  h[, baseline_ok := baseline_ok]
  h <- h[is.finite(dose)]
  stopifnot(all((h$dose > 0) == (h$treated == 1L)))

  fit_sample <- function(obs, units, ppml) {
    # La pertenencia se registra antes y después de que fixest elimine efectos
    # fijos singleton o estratos perfectamente predichos en PPML.
    d <- merge(obs, units[, .(cvegeo, dose, treated, weight, stratum)], by = "cvegeo", sort = FALSE)
    used_ids <- character()
    row <- data.table::data.table(
      observations_input = nrow(d), municipalities_input = nrow(units), recipients_input = sum(units$treated),
      states_input = data.table::uniqueN(d$cve_ent),
      first_year = if (nrow(d)) min(d$year) else NA_integer_,
      last_year = if (nrow(d)) max(d$year) else NA_integer_,
      observations_fit = 0L, municipalities_fit = 0L, recipients_fit = 0L, states_fit = 0L,
      mixed_strata_fit = NA_integer_, estimate = NA_real_, se_municipality = NA_real_,
      se_state = NA_real_, p_municipality = NA_real_, p_state = NA_real_,
      ci_low_95 = NA_real_, ci_high_95 = NA_real_, irr = NA_real_,
      status = "ok"
    )
    if (!nrow(d) || data.table::uniqueN(d$treated) < 2L) {
      row[, status := "sin_ambos_grupos"]
    } else if (data.table::uniqueN(d$y) < 2L) {
      row[, status := "resultado_constante"]
    } else {
      d[, post_2021 := as.integer(year >= 2021L)]
      model <- if (ppml) {
        d[, log_population_offset := log(population)]
        fixest::fepois(y ~ post_2021:dose + offset(log_population_offset) | cvegeo + state_year,
                       data = d, weights = ~weight, cluster = ~cvegeo, notes = FALSE, nthreads = 1)
      } else {
        fixest::feols(y ~ post_2021:dose | cvegeo + state_year, data = d,
                      weights = ~weight, cluster = ~cvegeo, notes = FALSE, nthreads = 1)
      }
      idx <- fixest::obs(model)
      used <- d[idx]
      used_ids <- unique(used$cvegeo)
      n_states <- data.table::uniqueN(used$cve_ent)
      stopifnot(nrow(used) == stats::nobs(model))
      row[, `:=`(observations_fit = nrow(used), municipalities_fit = length(used_ids),
        recipients_fit = data.table::uniqueN(used[treated == 1L, cvegeo]), states_fit = n_states)]
      if (all(!is.na(used$stratum))) {
        row[, mixed_strata_fit := used[, .(mixed = data.table::uniqueN(treated) == 2L), by = stratum][, sum(mixed)]]
      }
      term <- "post_2021:dose"
      if (!term %in% names(stats::coef(model)) || data.table::uniqueN(used$treated) < 2L ||
          (ppml && isFALSE(model$convStatus))) {
        row[, status := "margen_no_identificado_o_sin_convergencia"]
      } else {
        ct <- fixest::coeftable(model)[term, ]
        b <- unname(ct[1L])
        row[, `:=`(estimate = b, irr = if (ppml) exp(b) else NA_real_)]
        if (is.finite(ct[2L]) && ct[2L] > sqrt(.Machine$double.eps) * max(1, abs(b))) {
          row[, `:=`(se_municipality = unname(ct[2L]), p_municipality = unname(ct[4L]),
                    ci_low_95 = b - 1.96 * unname(ct[2L]), ci_high_95 = b + 1.96 * unname(ct[2L]))]
        } else {
          row[, status := "inferencia_municipal_degenerada"]
        }
        if (n_states >= 2L) {
          cs <- fixest::coeftable(model, vcov = ~cve_ent, vcov_fix = FALSE)[term, ]
          if (is.finite(cs[2L]) && cs[2L] > sqrt(.Machine$double.eps) * max(1, abs(b))) {
            row[, `:=`(se_state = unname(cs[2L]), p_state = unname(cs[4L]))]
          }
        }
      }
    }
    list(result = row, used = used_ids)
  }

  result <- members <- list()
  for (y in outcomes) {
    ppml <- y == "sesnsp_narcomenudeo"
    source_rows <- panel[cvegeo %in% h$cvegeo & is.finite(get(y)), .(
      cvegeo, cve_ent, year, state_year = paste0(cve_ent, "_", year),
      population = as.numeric(population), y = as.numeric(get(y))
    )]
    if (ppml) source_rows <- source_rows[is.finite(population) & population > 0 & y >= 0]
    for (universe in c("national", "cases")) {
      obs <- if (universe == "cases") source_rows[cve_ent %in% cases] else source_rows
      full <- data.table::copy(h[cvegeo %in% obs$cvegeo])
      full[, `:=`(weight = 1, stratum = NA_character_, raw_support = NA)]
      elig <- full[baseline_ok == TRUE]
      main <- make_membership(elig, "main")[weight > 0]
      bins <- make_membership(elig, "bins_only")[weight > 0]
      samples <- list(original = full, eligible = elig,
        retained = data.table::copy(main)[, weight := 1], cem = main,
        bins_retained = data.table::copy(bins)[, weight := 1], bins_cem = bins)
      for (label in names(samples)) {
        units <- samples[[label]]
        fit <- fit_sample(obs, units, ppml)
        meta <- function(dt) {
          dt[, `:=`(outcome = rep(y, .N), scope = rep(universe, .N), sample = rep(label, .N),
                    model = rep(if (ppml) "ppml_offset" else "twfe_dose", .N))]
          dt
        }
        result[[length(result) + 1L]] <- meta(fit$result)
        members[[length(members) + 1L]] <- meta(units[, .(cvegeo, cve_ent, treated, dose,
          baseline_ok, stratum, weight, raw_support, included_fit = cvegeo %in% fit$used)])
      }
    }
  }
  res <- data.table::rbindlist(result)
  # El denominador incluye el desenlace constante intentado en el script 25.
  res[, p_holm_crime_9 := NA_real_]
  res[model == "twfe_dose" & !grepl("^log1p_", outcome),
    p_holm_crime_9 := stats::p.adjust(p_municipality, method = "holm", n = 9L),
    by = .(scope, sample)]
  list(twfe_original_window = res, twfe_membership = data.table::rbindlist(members))
}
