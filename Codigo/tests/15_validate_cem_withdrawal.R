# Ejecutar desde la raíz, después del análisis CEM. Esta validación lee los
# archivos publicados y los insumos originales sin invocar funciones del ajuste.
suppressPackageStartupMessages({
  library(data.table)
  library(arrow)
})
setDTthreads(1L)
base <- "output/cem_fortaseg_2026_11_27"
read_result <- function(name) {
  path <- file.path(base, paste0(name, ".csv"))
  ids <- intersect(names(fread(path, nrows = 0)), c("cvegeo", "cve_ent", "history", "stratum"))
  fread(path, colClasses = list(character = ids), na.strings = c("", "NA"))
}
checks <- 0L
verify <- function(condition, label) {
  if (!isTRUE(condition)) stop("Error de validación: ", label, call. = FALSE)
  checks <<- checks + 1L
}
same <- function(x, y, tolerance = 1e-7) {
  if (length(x) != length(y) || !identical(is.na(x), is.na(y))) return(FALSE)
  keep <- !is.na(x)
  all(is.finite(x[keep]) & is.finite(y[keep]) &
        abs(x[keep] - y[keep]) <= tolerance * pmax(1, abs(y[keep])))
}

members <- read_result("membership")
est <- read_result("estimates")
support <- read_result("support")
keys <- c("outcome", "scope", "design")
cases <- c("02", "03", "06", "09", "11", "23", "25", "27")
veb_outcomes <- c("mayor_attacks", "mayor_murders", "all_political_events",
                  "mayor_attacks_any_category")
core_outcomes <- c("security_log1p", "security_ihs", "narcomenudeo",
                   "homicide_inegi", "homicide_sesnsp", "homicide_inegi_common", "homicide_sesnsp_common")
verify(!anyDuplicated(members, by = c(keys, "cvegeo")), "una membresía municipal por contraste")
verify(!anyDuplicated(est, by = c(keys, "window", "sample", "model", "contrast")),
       "una estimación por especificación")
verify(all(grepl("^\\d{5}$", members$cvegeo)) &&
       all(members$cve_ent == substr(members$cvegeo, 1, 2)), "claves INEGI")
verify(setequal(unique(support$outcome), c(core_outcomes, veb_outcomes)),
       "cobertura de resultados fiscales, de seguridad y de VEB")
verify(setequal(unique(support$scope), c("national", "cases", paste0("state_", cases))),
       "cobertura de ámbitos previstos")
verify(all(members$scope == "national" | (members$scope == "cases" & members$cve_ent %in% cases) |
       members$scope == paste0("state_", members$cve_ent)), "geografía de los ámbitos")
verify(all(is.finite(members$weight) & members$weight >= 0), "pesos finitos y no negativos")
verify(all(members[weight > 0 & treated == 1, weight] == 1), "peso unitario de asignados")
verify(all(members[weight > 0 & design %in% c("main", "fine"), raw_support]),
       "rango observado requerido para los diseños protegidos")

fiscal <- as.data.table(read_parquet("Datos/model_inputs/fiscal_adjustment_panel.parquet"))
veb <- as.data.table(read_parquet("Datos/model_inputs/veb_fortaseg_exploratory_panel.parquet"))
verify(!anyDuplicated(fiscal, by = c("cvegeo", "year")) &&
       !anyDuplicated(veb, by = c("cvegeo", "year")), "unicidad de los insumos")
baseline <- fiscal[year == 2015L, .(cvegeo, population, logpop = log(population),
  marg = marginalization_index_normalized,
  logrev = log1p(total_revenue_real_2020 / population),
  base_hom = log1p(homicide_occurrence_deaths_rate_100k),
  dose = fortaseg_2020_loss_revenue_pre_covid_pct, treated = as.integer(fortaseg_received_2020),
  never = fortaseg_never_2016_2020)]
metadata <- unique(members[, .(cvegeo, population, logpop, marg, logrev, base_hom, dose, treated)])
verify(!anyDuplicated(metadata$cvegeo), "covariables y exposición constantes")
paired <- merge(metadata, baseline, by = "cvegeo", suffixes = c("_reported", "_source"))
verify(nrow(paired) == nrow(metadata) && all(paired$never | paired$treated_source == 1L),
       "sólo expuestos en 2020 o nunca asignados")
for (field in c("population", "logpop", "marg", "logrev", "base_hom", "treated", "dose")) {
  verify(same(paired[[paste0(field, "_reported")]], paired[[paste0(field, "_source")]]),
         paste("insumo original", field))
}

# Los pesos ATT se pueden obtener contando unidades en cada estrato, sin
# utilizar el código de CEM. Se reproduce la masa tratada y de control.
stratum_counts <- members[weight > 0, .(states = uniqueN(cve_ent), nt = sum(treated == 1),
  nc = sum(treated == 0), wt = sum(weight[treated == 1]), wc = sum(weight[treated == 0])),
  by = c(keys, "stratum")]
verify(nrow(stratum_counts) > 0 && all(stratum_counts$states == 1L &
       stratum_counts$nt > 0 & stratum_counts$nc > 0), "estratos mixtos intraestado")
verify(same(stratum_counts$wt, stratum_counts$wc), "masa de controles por estrato")
weighted <- merge(members[weight > 0], stratum_counts, by = c(keys, "stratum"))
verify(same(weighted$weight, ifelse(weighted$treated == 1, 1, weighted$nt / weighted$nc)),
       "pesos ATT de todos los municipios")

support_bounds <- members[, {
  ac <- population[treated == 1]
  co <- population[treated == 0]
  inside <- rep(FALSE, .N)
  if (length(ac) && length(co)) {
    inside <- population >= max(min(ac), min(co)) & population <= min(max(ac), max(co))
  }
  .(cvegeo, inside, raw_support)
}, by = c(keys, "cve_ent")]
verify(identical(as.logical(support_bounds$raw_support), support_bounds$inside),
       "intersección empírica de rangos de población para ambos brazos")
verify(!nrow(weighted[design %in% c("main", "fine") & cve_ent %in% cases]),
       "ausencia de soporte poblacional entre expuestos y nunca asignados en los ocho casos")

# Cambios de resultado reconstruidos desde las series anuales originales.
source_values <- list(
  security_log1p = log1p(fiscal$security_public_broad_expenditure_real_2020_pc),
  security_ihs = asinh(fiscal$security_public_broad_expenditure_real_2020_pc),
  narcomenudeo = fiscal$sesnsp_narcomenudeo_rate_100k,
  homicide_inegi = fiscal$homicide_occurrence_deaths_rate_100k,
  homicide_sesnsp = fiscal$sesnsp_homicide_doloso_rate_100k
)
rd_panel <- as.data.table(read_parquet("Datos/model_inputs/rd_withdrawal_2021_panel.parquet",
                            col_select = c(cvegeo, year, sesnsp_valid_year)))
observed <- rd_panel[fiscal[, .(cvegeo, year)], on = .(cvegeo, year), sesnsp_valid_year] %in% TRUE
source_values$homicide_sesnsp[!observed] <- NA_real_
common <- is.finite(source_values$homicide_inegi) & is.finite(source_values$homicide_sesnsp)
for (name in c("homicide_inegi", "homicide_sesnsp")) {
  source_values[[paste0(name, "_common")]] <- ifelse(common, source_values[[name]], NA_real_)
}
veb <- veb[included_fe == TRUE & primary_window == TRUE]
for (name in veb_outcomes) source_values[[name]] <- veb[[name]]

metadata_ok <- baseline[is.finite(dose) & (treated == 1L | never) & is.finite(base_hom) &
                          is.finite(logpop) & is.finite(logrev) & is.finite(marg), cvegeo]
projection <- fiscal[year == 2015L & population_source == "conapo_projection", cvegeo]
for (id in names(source_values)) {
  series <- if (id %in% veb_outcomes) veb else fiscal
  yrs <- if (id %in% veb_outcomes) 2018:2024 else 2017:2024
  samp <- data.table(cvegeo = series$cvegeo, year = series$year, y = source_values[[id]])
  complete <- samp[year %in% yrs & is.finite(y), .N, by = cvegeo][N == length(yrs), cvegeo]
  target <- Reduce(intersect, list(complete, metadata_ok, projection))
  national <- members[outcome == id & scope == "national" & design == "main", cvegeo]
  verify(setequal(national, target), paste("reconstrucción del universo completo elegible", id))
}
legacy_path <- "Datos/processed/diagnostics/veb_comparability_2026_10_26/sample/sample_membership.csv"
legacy <- fread(legacy_path, colClasses = list(character = "cvegeo"))[sample_id == "matched_state"]
# Reconstruir los estratos por categorías a partir de cortes predefinidos.
ordinal <- function(x, cuts) as.integer(cut(x, c(-Inf, cuts, Inf), right = FALSE)) - 1L
for (fine in c(FALSE, TRUE)) {
  d <- members[(design == "fine") == fine]
  boundaries <- if (fine) c(12.5, 25, 37.5, 50, 62.5, 75, 87.5, 100, 125, 150, 200, 250, 375, 500) else
    c(25, 50, 75, 100, 150, 250, 500)
  expected <- paste(d$cve_ent, ordinal(d$population, 1000 * boundaries),
    ordinal(d$marg, if (fine) c(.75, .8, .85, .9) else c(.8, .9)),
    ordinal(d$logrev, log1p(if (fine) c(3000, 4000, 6000, 8000, 12000) else c(4000, 8000))),
    sep = "/")
  if (fine) expected <- paste(expected, ordinal(d$base_hom, log1p(c(5, 20))), sep = "/")
  verify(identical(expected, d$stratum), "clasificación por intervalos establecidos")
}
eligible_strata <- members[raw_support == TRUE | design == "bins_only",
      .(mixed = uniqueN(treated) == 2L, observed = all(weight > 0), all_zero = all(weight == 0)),
      by = c(keys, "stratum")]
verify(all(with(eligible_strata, mixed == observed & mixed != all_zero)),
       "selección exhaustiva de estratos y descarte de celdas puras")

# Balance continuo y muestra efectiva sobre las mismas covariables basales.
balance <- read_result("balance")
setkeyv(members, keys)
setkeyv(balance, c(keys, "sample"))
for (i in seq_len(nrow(support))) {
  s <- support[i]
  d <- members[list(s$outcome, s$scope, s$design), nomatch = 0L]
  w <- switch(s$sample, eligible = rep(1, nrow(d)), cem = d$weight,
              retained = as.numeric(d$weight > 0),
              legacy_pairs = as.numeric(d$cvegeo %in% legacy$cvegeo))
  t <- d$treated == 1
  obs <- w > 0
  wc <- w[!t & obs]
  ess <- if (length(wc)) sum(wc)^2 / sum(wc^2) else 0
  verify(sum(obs) == s$municipalities && sum(obs & t) == s$recipients &&
         sum(obs & !t) == s$controls && same(ess, s$ess_control) &&
         uniqueN(d$cve_ent[obs]) == s$states, "retenciones, estados y ESS")
  b <- balance[list(s$outcome, s$scope, s$design, s$sample)]
  verify(nrow(b) == 4L, "cuatro métricas de balance")
  smd <- rep(NA_real_, nrow(b))
  if (sum(t) > 1 && sum(!t) > 1 && any(obs & t) && any(obs & !t)) {
    for (v in seq_len(nrow(b))) {
      x <- d[[b$variable[v]]]
      sd_fixed <- sqrt((var(x[t]) + var(x[!t])) / 2)
      gap <- sum(w[t] * x[t]) / sum(w[t]) - sum(w[!t] * x[!t]) / sum(w[!t])
      if (is.finite(sd_fixed) && sd_fixed > 0) smd[v] <- gap / sd_fixed
    }
  }
  verify(same(smd, b$smd) && same(if (all(is.finite(smd))) max(abs(smd)) else NA_real_,
                                  s$max_abs_smd), "diferencias estandarizadas del balance")
}

get_changes <- function(outcome_name, window_name, contrast_name) {
  political <- outcome_name %in% veb_outcomes
  series <- if (political) veb else fiscal
  ref <- if (political) 2018:2020 else 2017:2020
  followup <- switch(window_name, full = 2021:2024, early = 2021L, late = 2022:2024)
  if (contrast_name == "placebo_pre") {
    ref <- if (political) 2018L else 2017:2018
    followup <- 2019:2020
  }
  d <- data.table(cvegeo = series$cvegeo, year = series$year, y = source_values[[outcome_name]])
  d[year %in% c(ref, followup), .(change = mean(y[year %in% followup]) - mean(y[year %in% ref])),
    by = cvegeo]
}

# La regresión del cambio contra tratamiento/dosis con intercepto o interceptos
# estatales reproduce la pendiente correspondiente al panel balanceado. Se
# obtiene usando la residualización ponderada directa y sin fijar efectos con fixest.
model_check <- est[is.finite(estimate)]
verify(nrow(model_check) > 0L, "estimaciones finitas para la validación numérica")
combos <- unique(model_check[, .(outcome, window, contrast)])
setkeyv(members, keys)
for (j in seq_len(nrow(combos))) {
  spec <- combos[j]
  delta <- get_changes(spec$outcome, spec$window, spec$contrast)
  rows <- model_check[outcome == spec$outcome & window == spec$window & contrast == spec$contrast]
  for (k in seq_len(nrow(rows))) {
    s <- rows[k]
    d <- members[list(s$outcome, s$scope, s$design), nomatch = 0L]
    if (s$sample == "legacy_pairs") d <- d[cvegeo %in% legacy$cvegeo]
    if (s$sample %in% c("cem", "retained")) d <- d[weight > 0]
    d <- merge(d, delta, by = "cvegeo")
    w <- if (s$sample == "cem") d$weight else rep(1, nrow(d))
    if (s$model == "heterogeneous_slopes") {
      # Base equivalente de pendientes: dosis directa y moderadores centrados en
      # toda la muestra. El funcional es el efecto predicho medio en receptores.
      z <- scale(as.matrix(d[, .(logpop, marg, logrev)]))
      effect <- cbind(d$treated, d$dose, z * d$treated, z * d$dose)
      x <- cbind(effect, z)
      target <- c(colSums(effect * (w * d$treated)) / sum(w * d$treated), rep(0, ncol(z)))
    } else {
      x <- as.matrix(if (s$model == "fe_dose") d$dose else d$treated)
      target <- 1
    }
    y <- d$change
    group <- if (s$model == "att_change") rep(1L, nrow(x)) else d$cve_ent
    center <- function(v) v - ave(v * w, group, FUN = sum) / ave(w, group, FUN = sum)
    xr <- apply(x, 2, center)
    yr <- center(y)
    design_fit <- lm.fit(xr * sqrt(w), yr * sqrt(w))
    beta <- sum(target * design_fit$coefficients)
    # Ecuación de influencia para el funcional lineal y el sandwich condicional.
    scaled <- sweep(xr, 2, sqrt(colSums(w * xr^2)), "/")
    col_norm <- sqrt(colSums(w * xr^2))
    influence <- solve(crossprod(scaled * sqrt(w)), target / col_norm) / col_norm
    score <- w * as.numeric(xr %*% influence) * (yr - drop(xr %*% design_fit$coefficients))
    label <- paste(s$outcome, s$window, s$scope, s$design, s$sample, s$model, s$contrast)
    verify(same(beta, s$estimate), paste("coeficiente", label))
    if (is.finite(s$std_error)) {
      n <- length(score)
      oracle_se <- sqrt(sum(score^2) * n / (n - 1))
      verify(same(oracle_se, s$std_error), paste("error estándar", label))
      width <- qt(0.975, n - 1L) * oracle_se
      verify(same(c(s$conf_low, s$conf_high), beta + c(-width, width)), paste("IC municipal", label))
    }
    if (is.finite(s$state_cluster_se)) {
      scores <- tapply(score, d$cve_ent, sum)
      ng <- length(scores)
      se <- sqrt(sum(scores^2) * ng / (ng - 1))
      width <- qt(0.975, ng - 1L) * se
      verify(same(c(s$state_cluster_se, s$state_cluster_ci_low, s$state_cluster_ci_high),
                  c(se, beta - width, beta + width)), paste("inferencia estatal", label))
    }
  }
}

verify(all(is.na(est[status == "not_estimable", estimate])), "estimaciones sin soporte")
verify(all(is.finite(est[status == "estimated", estimate])), "coeficientes estimados finitos")
# Concordancia con tres ramas archivadas. La base CGBS incluye unidades
# sin covariables de 2015, por lo que se emparejan primero sus claves.
old_cgbs <- fread("Datos/processed/models/main_cgbs_collapsed_panel.csv",
                  colClasses = list(character = "cvegeo"))
for (y in c("security_log1p", "narcomenudeo")) {
  original_y <- if (y == "security_log1p") "log1p_security_public_broad_expenditure_real_2020_pc" else
    "sesnsp_narcomenudeo_rate_100k"
  ids <- members[outcome == y & scope == "national" & design == "main", cvegeo]
  z <- old_cgbs[outcome == original_y & cvegeo %in% ids]
  original <- mean(z[treated == 1, delta_outcome]) - mean(z[treated == 0, delta_outcome])
  val <- est[outcome == y & scope == "national" & design == "main" & sample == "eligible" &
             model == "att_change" & window == "full" & contrast == "post_pre", estimate]
  verify(setequal(z$cvegeo, ids) && same(val, original), paste("CGBS extensivo en muestra elegible", y))
}
old_w <- fread("Datos/processed/models/wooldridge_ihs_fe_estimates.csv")
for (y in c("security_log1p", "security_ihs", "narcomenudeo")) {
  original <- old_w[spec_id == "heterogeneous_slopes" & config_id == paste0(y, "_state_year") &
                    contrast == "post_minus_pre", estimate]
  delivered <- est[outcome == y & scope == "national" & design == "main" & sample == "eligible" &
                   model == "heterogeneous_slopes" & window == "full" & contrast == "post_pre", estimate]
  verify(same(delivered, original), paste("Wooldridge 72 original", y))
}
rd_e <- read_result("rd_estimates")
rd_m <- read_result("rd_membership")
rd_k <- c("scope", "outcome", "sample")
verify(nrow(rd_e) == 48L && !anyDuplicated(rd_e, by = rd_k) &&
       !anyDuplicated(rd_m, by = c(rd_k, "cvegeo")), "muestras y seis resultados RD")
old_rd <- fread("Datos/processed/models/rd_withdrawal_estimates.csv")
old_rd <- old_rd[contrast_id == "withdrawal_short" & data_variant == "audited" & score_year == 2020 &
                 spec_id == "h30000" & primary_specification == TRUE]
joined <- merge(rd_e[sample == "original" & scope == "national"], old_rd,
                by.x = "outcome", by.y = "outcome_id", suffixes = c("_here", "_old"))
verify(nrow(joined) == 6L, "seis RD principales archivados")
for (v in c("estimate", "estimate_bc", "se_robust", "ci_low", "ci_high", "p_value")) {
  verify(same(joined[[paste0(v, "_here")]], joined[[paste0(v, "_old")]]), paste("RD del script 56", v))
}
rd_y <- as.data.table(read_parquet("Datos/model_inputs/rd_withdrawal_2021_contrasts.parquet"))
rd_y <- rd_y[contrast_id == "withdrawal_short" & data_variant == "audited" & complete == TRUE,
             .(cvegeo, outcome = outcome_id, outcome_value, score_source = running_2020,
               receipt_source = receipt_2020)]
rmerged <- merge(rd_m, rd_y, by = c("cvegeo", "outcome"))
verify(nrow(rmerged) == nrow(rd_m) && all(rmerged$side == as.integer(rmerged$score_source >= 0)) &&
       all(rmerged$receipt_2020 == rmerged$receipt_source) &&
       all(rmerged$inner == (abs(rmerged$score_source) < 30000)) &&
       all(abs(rmerged$score_source) < 45000), "variable de asignación y ventanas h/b originales")
rweights <- rmerged[sample == "cem" & inner, .(left = sum(weight[side == 0]),
                    right = sum(weight[side == 1]), both = uniqueN(side)), by = c(rd_k, "stratum")]
verify(all(rweights$both == 2L) && same(rweights$left, rweights$right), "estratos RD por lado del umbral")
rmerged <- rmerged[inner == TRUE]
rd_coeff <- rmerged[, {
  kernel_weight <- weight * (1 - abs(score_source) / 30000)
  if (uniqueN(side) == 2L && uniqueN(score_source) >= 4L) {
    fits <- lapply(0:1, function(k) {
      use <- side == k
      unname(lm.wfit(cbind(1, score_source[use]), outcome_value[use], kernel_weight[use])$coef[1L])
    })
    .(manual = fits[[2L]] - fits[[1L]])
  } else .(manual = NA_real_)
}, by = rd_k]
rd_fits <- merge(rd_e[status == "estimated"], rd_coeff, by = rd_k)
verify(nrow(rd_fits) == rd_e[status == "estimated", .N] && same(rd_fits$estimate, rd_fits$manual),
       "discontinuidades convencionales con kernel triangular y pesos municipales")

# Historias binarias previas y horizontes de resultados del experimento anual.
annual <- read_result("annual_weights")
annual_e <- read_result("annual_estimates")
annual_s <- read_result("annual_support")
akeys <- c("universe", "contrast", "treatment_year", "reference_year", "outcome_year", "outcome")
verify(!anyDuplicated(annual, by = c(akeys, "cvegeo")) &&
       !anyDuplicated(annual_e, by = akeys), "unicidad de celdas del experimento anual")
verify(nrow(annual_e) == nrow(annual_s) && nrow(annual_e) == 72L &&
       all(annual_e$reference_year == annual_e$treatment_year - 1L), "72 contrastes anuales y fechas")
tv <- as.data.table(read_parquet("Datos/model_inputs/fortaseg_timevarying_treatment_panel.parquet"))
setkey(tv, cvegeo, year)
cuts <- quantile(tv[year %in% 2018:2020 & active_fortaseg_pc2015 > 0,
                    active_fortaseg_pc2015], c(.33, .67), na.rm = TRUE)
verify(same(annual_s$dose_q33, rep(unname(cuts[1L]), nrow(annual_s))) &&
       same(annual_s$dose_q67, rep(unname(cuts[2L]), nrow(annual_s))), "terciles de dosis originales")
verify(all(annual[universe == "selected_states", cve_ent %in% cases]), "ámbito histórico anual")
groups <- unique(annual[, ..akeys])
for (i in seq_len(nrow(groups))) {
  g <- groups[i]
  d <- annual[g, on = akeys]
  treatment <- tv[d[, .(cvegeo, year = treatment_year)], on = .(cvegeo, year)]
  prior <- tv[d[, .(cvegeo, year = reference_year)], on = .(cvegeo, year)]
  after <- tv[d[, .(cvegeo, year = outcome_year)], on = .(cvegeo, year)]
  arms <- if (g$contrast == "annual_assignment") {
    as.integer(treatment$fortaseg_amount_nominal_real_2020 > 0)
  } else as.integer(treatment$active_fortaseg_pc2015 >= cuts[2L])
  verify(all(d$treated == arms) && same(d$dose, treatment$active_fortaseg_pc2015) &&
         same(d$change, after[[g$outcome]] - prior[[g$outcome]]), "contraste anual a partir de panel")
  if (g$treatment_year > 2016L) {
    hist <- tv[year >= 2016L & year < g$treatment_year & cvegeo %in% d$cvegeo,
               .(expected = paste0(as.integer(fortaseg_amount_nominal_real_2020[order(year)] > 0),
                                  collapse = "")), by = cvegeo]
    verify(all(d$history == hist$expected[match(d$cvegeo, hist$cvegeo)]), "historia sin años futuros")
  } else verify(all(d$history == "inicio"), "historia vacía en 2016")
  ranges <- d[, .(nt = sum(treated), nc = sum(1L - treated), mass0 = sum(cem_weight[treated == 0]),
    mass1 = sum(cem_weight[treated == 1]), one_state = uniqueN(cve_ent),
    tt_inside = all(population_2015[treated == 1] >= min(population_2015[treated == 0]) &
                    population_2015[treated == 1] <= max(population_2015[treated == 0]))),
    by = stratum]
  verify(all(ranges$one_state == 1L & ranges$nt > 0 & ranges$nc > 0 & ranges$tt_inside) &&
         same(ranges$mass0, ranges$mass1), "soporte y pesos anuales por estrato")
  r <- annual_e[g, on = akeys]
  q <- annual_s[g, on = akeys]
  t <- d$treated == 1L
  gap <- weighted.mean(d$change[t], d$cem_weight[t]) - weighted.mean(d$change[!t], d$cem_weight[!t])
  verify(same(r$estimate_cem, gap) &&
         same(r$estimate_retained_unweighted, mean(d$change[t]) - mean(d$change[!t])) &&
         q$retained_treated == sum(t) && q$retained_controls == sum(!t) &&
         same(q$control_ess, sum(d$cem_weight[!t])^2 / sum(d$cem_weight[!t]^2)),
         "estimación y tamaño efectivo anuales")
}
verify(all(is.na(annual_e[status == "sin_soporte", estimate_cem])) &&
       all(is.na(annual_e[status == "solo_puntual", se_state])), "tratamiento anual de celdas sin inferencia")
annual_p <- annual_e[, .(expected = p.adjust(p_value, method = "holm", n = .N), p_holm),
                     by = .(universe, contrast)]
verify(same(annual_p$expected, annual_p$p_holm), "multiplicidad en la comparación anual")

bin_members <- read_result("annual_bins_weights")
bin_est <- bin_members[, .(result_bins = weighted.mean(change[treated == 1], cem_weight[treated == 1]) -
                                weighted.mean(change[treated == 0], cem_weight[treated == 0])), by = akeys]
bin_est <- merge(annual_e, bin_est, by = akeys, all.x = TRUE)
verify(same(bin_est$result_bins, bin_est$estimate_bins_only),
       "CEM anual convencional en todos los contrastes")

# Comparaciones del script 25 en ventana original, incluido PPML con offset.
window_e <- read_result("twfe_original_window")
window_m <- read_result("twfe_membership")
wk <- c("outcome", "model", "scope", "sample")
verify(nrow(window_e) == 132L && !anyDuplicated(window_e, by = wk) &&
       !anyDuplicated(window_m, by = c(wk, "cvegeo")), "11 resultados en ventanas originales")
count_fit <- window_m[, .(members = .N, fitted = sum(included_fit),
                 actives = sum(treated[included_fit]), ng = uniqueN(cve_ent[included_fit])), by = wk]
win <- merge(window_e, count_fit, by = wk, all.x = TRUE)
for (field in c("members", "fitted", "actives", "ng")) set(win, which(is.na(win[[field]])), field, 0L)
verify(all(win$members == win$municipalities_input & win$fitted == win$municipalities_fit &
           win$actives == win$recipients_fit & win$ng == win$states_fit),
       "desgaste municipal después de estimar PPML y TWFE")
existing <- rbindlist(lapply(c("main_did_coefficients", "main_crime_family_did_coefficients",
                               "main_ppml_narcomenudeo"), function(file) {
  fread(file.path("Datos/processed/models", paste0(file, ".csv")))[
    exposure_id == "direct_loss_2020" & sample_id == "direct_2020_vs_never",
    .(outcome, reference = estimate, reference_se = std_error, nobs)]
}))
existing <- unique(existing)
reference <- merge(window_e[scope == "national" & sample == "original" & status == "ok"],
                   existing, by = "outcome")
verify(nrow(reference) == 10L && same(reference$estimate, reference$reference) &&
       same(reference$se_municipality, reference$reference_se) &&
       all(reference$observations_fit == reference$nobs), "diez referencias TWFE/PPML con ventanas originales")
verify(window_e[outcome == "sesnsp_business_robbery_rate_100k" & sample == "original" &
                  scope == "national", status] == "resultado_constante", "robo a negocio sin variación")
verify(all(is.na(window_e[model == "twfe_dose", irr])) &&
       same(window_e[model == "ppml_offset", irr], exp(window_e[model == "ppml_offset", estimate])),
       "razón de tasas de incidencia del PPML")
# Concordancia entre la curva evaluada en dosis tratadas observadas y el
# margen extensivo agregado independiente en idéntica muestra CEM.
cca <- read_result("cck_attempts")
cc <- read_result("cck_curve")
verify(nrow(cca) == 12L && all(cca$benchmark_max_error < 1e-7) &&
       !anyDuplicated(cca, by = keys) && !anyDuplicated(cc, by = c(keys, "cvegeo")),
       "cobertura y verificación del CCK archivado")
spline_members <- merge(cc, members[weight > 0 & treated == 1L, .(outcome, scope, design, cvegeo,
                          expected_dose = dose)], by = c(keys, "cvegeo"), all.x = TRUE)
verify(same(spline_members$dose, spline_members$expected_dose), "curvas sólo en dosis tratadas observadas")
curves <- cc[, .(points = .N, average = mean(att_d_given_d)), by = keys]
summary_curve <- merge(cca, curves, by = keys, all.x = TRUE)
points <- summary_curve[status == "point_curve"]
aggregate <- est[sample == "cem" & window == "full" & model == "att_change" & contrast == "post_pre",
                 .(outcome, scope, design, estimate)]
ccheck <- merge(points, aggregate, by = keys)
verify(nrow(points) == nrow(ccheck) && all(ccheck$points == ccheck$treated) &&
       all(is.na(summary_curve[status != "point_curve", points])) &&
       same(ccheck$average, ccheck$estimate), "promedio de ATT(d) en receptores recupera el contraste del panel")
# Balance del gasto en casos: reconstruir el peso total (kernel por peso
# CEM) y el denominador común dentro de la ventana de estimación.
rd_balance <- read_result("rd_balance")[outcome == "security_pc" & scope == "cases"]
rb <- merge(rd_m[outcome == "security_pc" & scope == "cases" & abs(running_2020) < 30000],
            baseline[, .(cvegeo, logpop, marg, logrev, base_hom)], by = "cvegeo", all.x = TRUE)
verify(nrow(rd_balance) == 32L && all(rb$inner) && all(rb$side == (rb$running_2020 >= 0)),
       "ventana interior y denominador de los 32 diagnósticos de balance fiscal")
for (i in seq_len(nrow(rd_balance))) {
  b <- rd_balance[i]
  ref <- rb[sample == "eligible", .(value = get(b$variable), side)]
  scale <- sqrt((var(ref[side == 1L, value], na.rm = TRUE) +
                 var(ref[side == 0L, value], na.rm = TRUE)) / 2)
  sel <- rb[sample == b$sample & is.finite(get(b$variable))]
  x <- sel[[b$variable]]
  w <- sel$weight
  if (b$kernel == "triangular") w <- w * (1 - abs(sel$running_2020) / 30000)
  hi <- sel$side == 1L
  gap <- weighted.mean(x[hi], w[hi]) - weighted.mean(x[!hi], w[!hi])
  verify(all(c(sum(!hi), sum(hi)) == c(b$n_left, b$n_right)) &&
         same(c(gap, scale, gap / scale), c(b$gap, b$scale, b$smd)),
         paste("SMD en ventana RD y peso de kernel", b$sample, b$variable, b$kernel))
}

# Influencia exploratoria en casos. Comprobar el ajuste íntegro con el RD CEM
# y reconstruir las discontinuidades locales convencionales para cada exclusión.
influence <- read_result("rd_influence")
reference <- merge(influence[contrast == "withdrawal_short" & omitted_state == "none"],
                   rd_e[scope == "cases" & sample == "cem"], by = "outcome", suffixes = c("_new", "_base"))
verify(nrow(influence) == 30L && nrow(reference) == 6L && all(reference$outside_b_nn > 0L),
       "influencia y NN en los tres estados del RD ponderado")
for (v in c("estimate", "estimate_bc", "se_robust", "p_value", "ci_low", "ci_high")) {
  verify(same(reference[[paste0(v, "_new")]], reference[[paste0(v, "_base")]]),
         paste("referencia de influencia con universo NN completo", v))
}
ipanel <- as.data.table(read_parquet("Datos/model_inputs/rd_withdrawal_2021_panel.parquet"))
for (i in seq_len(nrow(influence))) {
  r <- influence[i]
  z <- rmerged[scope == "cases" & sample == "cem" & outcome == r$outcome]
  if (r$omitted_state != "none") z <- z[cve_ent != r$omitted_state]
  if (r$contrast == "pre_active_change") {
    v <- r$outcome
    prior <- ipanel[cvegeo %in% z$cvegeo & year %in% 2017:2020,
      .(delta = mean(get(v)[year %in% 2019:2020]) - mean(get(v)[year %in% 2017:2018])), by = cvegeo]
    z <- merge(z, prior, by = "cvegeo")[is.finite(delta)]
  } else z[, delta := outcome_value]
  verify(r$left_h == sum(z$side == 0L) && r$right_h == sum(z$side == 1L) &&
         r$states_h == uniqueN(z$cve_ent), "conteos por lado al excluir el estado y en placebo")
  if (r$status == "estimated") {
    b <- z[, .(intercept = unname(lm.wfit(cbind(1, score_source), delta,
                weight * (1 - abs(score_source) / 30000))$coef[1L])), by = side][order(side)]
    verify(same(diff(b$intercept), r$estimate), "salto con exclusión o placebo por mínimos cuadrados")
  } else verify(r$status == "insufficient_support" && min(r$distinct_left_h, r$distinct_right_h) < 4L &&
                is.na(r$estimate), "insuficiencia de puntos por lado")
}
inputs <- read_result("inputs")
verify(all(file.exists(inputs$path)) &&
       identical(inputs$sha256, unname(vapply(inputs$path, digest::digest, character(1L),
                                              file = TRUE, algo = "sha256"))),
       "firmas de todos los insumos protegidos")

cat(sprintf("Validación independiente del CEM: %d comprobaciones correctas.\n", checks))
