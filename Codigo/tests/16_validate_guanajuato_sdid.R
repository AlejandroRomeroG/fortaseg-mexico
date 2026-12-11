# Validación de las salidas del DiD sintético, independiente del conductor y su optimizador.
# Ejecutar desde la raíz después de construir las tablas de Guanajuato.
suppressPackageStartupMessages(library(data.table))
setDTthreads(1L)
directory <- "output/guanajuato_sdid_2026_11_27"
checked <- 0L
check <- function(ok, description) {
  if (!isTRUE(ok)) stop("Fallo de validación: ", description, call. = FALSE)
  checked <<- checked + 1L
}
near <- function(x, y, tol = 1e-7) {
  length(x) == length(y) && identical(is.na(as.numeric(x)), is.na(as.numeric(y))) &&
    all(abs(x - y) <= tol * pmax(1, abs(y)), na.rm = TRUE)
}
read_result <- function(name) {
  path <- file.path(directory, paste0(name, ".csv"))
  cols <- intersect(names(fread(path, nrows = 0)), c("cvegeo", "excluded_cvegeo", "top_cvegeo"))
  fread(path, na.strings = c("NA", ""), colClasses = list(character = cols))
}
read_source <- function(path, cols) {
  fread(path, select = cols, colClasses = c(cvegeo = "character"))[startsWith(cvegeo, "11")]
}

# Reconstruir los grupos con los registros anuales del programa y los importes
# originales en pesos reales; el denominador es el de la regla 2020.
src <- "Datos/model_inputs"
fiscal <- read_source(file.path(src, "fiscal_adjustment_panel.csv"), c("cvegeo", "year", "population",
  "security_public_broad_expenditure_real_2020"))[between(year, 2015L, 2024L)]
rule <- read_source(file.path(src, "fortaseg_population_rd_rule_year_panel.csv"),
                    c("cvegeo", "rule_year", "population"))[rule_year == 2020]
alloc <- read_source("Datos/processed/fortaseg/fortaseg_allocations_municipality_year.csv",
                     c("cvegeo", "year", "amount_nominal"))[between(year, 2016L, 2020L) & amount_nominal > 0]
check(!anyDuplicated(fiscal, by = c("cvegeo", "year")) && !anyDuplicated(rule$cvegeo),
      "claves de fuentes fiscales y regla 2020")
check(setequal(fiscal$cvegeo, rule$cvegeo) && nrow(rule) == 46L, "universo de municipios del estado")
fiscal[rule, on = "cvegeo", population_fixed := i.population]
fiscal[, security_pc := security_public_broad_expenditure_real_2020 / population_fixed]
fiscal[, group := fcase(cvegeo %in% alloc[year == 2020, cvegeo], "assigned_2020",
                        cvegeo %in% alloc$cvegeo, "past_only", default = "never_assigned")]
source_sample <- fiscal[, .(group = first(group), population_fixed = first(population_fixed),
  population_2015 = population[year == 2015], balanced = .N == 10L && all(is.finite(security_pc)),
  training_complete = all(is.finite(security_pc[year <= 2018]))), by = cvegeo]
source_sample[, include := balanced & group != "past_only"]
check(all(source_sample$balanced == source_sample$training_complete),
      "el filtro del panel completo coincide con el de observabilidad 2015–2018")
check(source_sample[include == TRUE & group == "assigned_2020", .N] == 17L &&
      source_sample[include == TRUE & group == "never_assigned", .N] == 19L,
      "17 municipios asignados y 19 donantes nunca asignados")

sample <- read_result("sample")
check(!anyDuplicated(sample$cvegeo) && setequal(sample$cvegeo, source_sample$cvegeo),
      "una decisión de inclusión por municipio del estado")
setorder(sample, cvegeo)
setorder(source_sample, cvegeo)
for (v in c("group", "balanced", "include")) {
  check(all(sample[[v]] == source_sample[[v]]), paste("criterio de muestra", v))
}
for (v in c("population_fixed", "population_2015")) {
  check(near(sample[[v]], source_sample[[v]]), paste("población", v))
}
eligible <- source_sample[include == TRUE, cvegeo]
treated <- sort(source_sample[include == TRUE & group == "assigned_2020", cvegeo])
donors <- sort(setdiff(eligible, treated))
panel <- read_result("panel")
check(!anyDuplicated(panel, by = c("cvegeo", "year")), "claves del panel publicado")
check(setequal(panel[cvegeo %in% eligible, cvegeo], eligible) &&
  panel[cvegeo %in% eligible, .N] == 10L * length(eligible), "panel completo para el estimador")
compare <- merge(panel, fiscal[, .(cvegeo, year, source_pc = security_pc, source_group = group)],
                  by = c("cvegeo", "year"))
check(nrow(compare) == nrow(panel) && near(compare$security_pc, compare$source_pc) &&
  all(compare$source_group == compare$group), "gasto anual por habitante e historia de asignación")
existing_rd <- read_source(file.path(src, "rd_withdrawal_2021_panel.csv"), c("cvegeo", "year", "security_pc"))
rd <- merge(fiscal[cvegeo %in% eligible & year >= 2017, .(cvegeo,year,security_pc)], existing_rd,
            by = c("cvegeo", "year"))
check(nrow(rd) == length(eligible) * 8L && near(rd$security_pc.x, rd$security_pc.y),
      "escala del gasto idéntica al panel de discontinuidad 2017–2024")

annual <- read_result("annual")
units <- read_result("weights_units")
periods <- read_result("weights_time")
fits <- read_result("fits")
frozen <- read_result("frozen_post")
check(!anyDuplicated(annual, by = c("stage","scenario","year")) &&
      !anyDuplicated(units, by = c("stage","scenario","cvegeo")) &&
      !anyDuplicated(periods, by = c("stage","scenario","year")),
      "claves únicas de trayectorias y de pesos")
check(nrow(fits) == 4L && !anyDuplicated(fits, by = c("stage","scenario")) &&
      setequal(fits$stage, c("holdout","withdrawal")) &&
      setequal(fits$scenario, c("full","omit_top")), "cuatro ajustes independientes")
check(all(periods$stage == "withdrawal"), "el pronóstico reservado no usa pesos de años posajuste")
check(!anyNA(annual[, .(observed,donor_weighted,predicted,gap)]), "trayectorias sin valores faltantes")
check(nrow(frozen) == 8L && !anyDuplicated(frozen, by = c("scenario", "year")),
      "cuatro años de pronóstico posterior congelado por escenario")

# Certificado convexo. En el mínimo sobre el simplex, el gradiente en toda
# dirección factible debe ser no negativo. En particular el promedio bajo w
# coincide con el menor componente del gradiente. Funciona con soluciones de borde.
check_optimum <- function(matrix, target, weights, zeta, label) {
  centered <- scale(matrix, center = TRUE, scale = FALSE)
  centered_target <- target - mean(target)
  residual <- drop(centered %*% weights) - centered_target
  grad <- drop(crossprod(centered, residual)) / nrow(centered) + zeta^2 * weights
  optimality_gap <- sum(weights * grad) - min(grad)
  check(all(is.finite(weights)) && min(weights) >= -1e-10 && near(sum(weights), 1),
        paste(label, "simplex"))
  check(optimality_gap <= 1e-6 * max(1, max(abs(grad))), paste(label, "optimalidad KKT"))
}

wide <- dcast(fiscal[cvegeo %in% eligible], cvegeo ~ year, value.var = "security_pc")
Y <- as.matrix(wide[, -1])
rownames(Y) <- wide$cvegeo
for (stage_id in c("holdout","withdrawal")) {
  train <- if (stage_id == "holdout") 2015:2018 else 2015:2020
  evaluation <- if (stage_id == "holdout") 2019:2020 else 2021:2024
  all_years <- c(train, evaluation)
  for (scenario_id in c("full","omit_top")) {
    f <- fits[stage == stage_id & scenario == scenario_id]
    unit <- units[stage == stage_id & scenario == scenario_id][order(cvegeo)]
    annual_fit <- annual[stage == stage_id & scenario == scenario_id][order(year)]
    label <- paste(stage_id, scenario_id)
    top_full <- fits[stage == stage_id & scenario == "full", top_cvegeo]
    omitted <- if (scenario_id == "full") NA_character_ else top_full
    wanted <- if (scenario_id == "full") donors else setdiff(donors, top_full)
    check(identical(f$excluded_cvegeo, omitted) && identical(unit$cvegeo, wanted) &&
          f$n_treated == length(treated) && f$n_donors == length(wanted), paste(label, "composición"))
    check(identical(annual_fit$year, all_years) &&
          all(annual_fit$period == ifelse(all_years %in% train, "train",
                 if (stage_id == "holdout") "holdout" else "post")), paste(label, "ventana temporal"))
    donor_matrix <- Y[wanted, as.character(all_years), drop = FALSE]
    pre <- donor_matrix[, as.character(train), drop = FALSE]
    observed <- colMeans(Y[treated, as.character(all_years), drop = FALSE])
    treated_pre <- observed[as.character(train)]
    noise <- sd(as.numeric(pre[, -1, drop = FALSE] - pre[, -ncol(pre), drop = FALSE]))
    zeta_units <- noise * (length(treated) * length(evaluation))^0.25
    check(near(f$noise_level, noise) && near(f$zeta_omega, zeta_units), paste(label, "penalización pre"))
    check_optimum(t(pre), treated_pre, unit$weight, zeta_units, paste(label, "pesos municipales"))
    donor_mean <- drop(crossprod(unit$weight, donor_matrix))
    delta <- observed - donor_mean
    intercept <- mean(delta[as.character(train)])
    check(near(f$intercept, intercept) && near(f$top_weight, max(unit$weight)) &&
          unit$cvegeo[which.max(unit$weight)] == f$top_cvegeo &&
          near(f$donor_ess, 1/sum(unit$weight^2)), paste(label, "intercepto y concentración"))
    if (stage_id == "holdout") {
      baseline <- intercept
      check(is.na(f$att), paste(label, "estimación previa no presentada como efecto de retiro"))
      projected <- frozen[scenario == scenario_id][order(year)]
      years_post <- as.character(2021:2024)
      frozen_pred <- drop(crossprod(unit$weight, Y[wanted, years_post, drop = FALSE])) + baseline
      frozen_observed <- colMeans(Y[treated, years_post, drop = FALSE])
      check(identical(projected$year, 2021:2024) && near(projected$predicted, frozen_pred) &&
            near(projected$observed, frozen_observed) && near(projected$gap, frozen_observed - frozen_pred),
            paste(label, "pesos y constante congelados realmente hasta 2024"))
    } else {
      time <- periods[stage == stage_id & scenario == scenario_id][order(year)]
      check(identical(time$year, train) && near(f$zeta_lambda, noise*1e-6),
            paste(label, "pesos de periodos previos"))
      target <- rowMeans(donor_matrix[, as.character(evaluation), drop = FALSE])
      check_optimum(pre, target, time$weight, noise*1e-6, paste(label, "pesos temporales"))
      baseline <- sum(delta[as.character(train)] * time$weight)
      check(near(f$baseline_gap, baseline), paste(label, "brecha de referencia temporal"))
      att <- mean(delta[as.character(evaluation)]) - baseline
      check(near(f$att, att), paste(label, "contraste doble ponderado"))
    }
    predicted <- donor_mean + baseline
    gap <- observed - predicted
    equal_donors <- colMeans(donor_matrix)
    equal_pred <- equal_donors + mean(treated_pre - equal_donors[as.character(train)])
    check(near(annual_fit$predicted_equal, equal_pred) &&
          near(annual_fit$gap_equal, observed - equal_pred), paste(label, "referencia equiponderada"))
    check(near(annual_fit$observed, observed) && near(annual_fit$donor_weighted, donor_mean) &&
          near(annual_fit$predicted, predicted) && near(annual_fit$gap, gap),
          paste(label, "serie anual y orientación del error"))
    idx_eval <- as.character(evaluation)
    check(near(f$train_rmse, sqrt(mean(gap[as.character(train)]^2))) &&
          near(f$eval_mean_gap, mean(gap[idx_eval])) &&
          near(f$eval_rmse, sqrt(mean(gap[idx_eval]^2))), paste(label, "error de evaluación"))
  }
}
inference <- read_result("inference")
draws <- read_result("bootstrap_draws")
check(nrow(inference) == 2L && !anyDuplicated(inference$scenario) &&
      !anyDuplicated(draws, by = c("scenario","replicate")), "dos distribuciones bootstrap")
# Oráculo sobre una réplica desde la fuente: ajustar directamente el problema
# en pesos e intercepto libre, sin usar el código del estimador ni sus pesos.
oracle_weights <- function(A, b, zeta) {
  Z <- cbind(constante = 1, A)
  k <- ncol(A)
  penal <- diag(c(0, rep(nrow(A)*zeta^2, k)))
  constraints <- rbind(0, cbind(1, diag(k)))
  quadprog::solve.QP(crossprod(Z) + penal, as.numeric(crossprod(Z, b)), constraints,
                     c(1, rep(0, k)), meq = 1L)$solution[-1]
}
for (scenario_id in c("full","omit_top")) {
  boot <- draws[scenario == scenario_id][order(replicate)]
  stats <- inference[scenario == scenario_id]
  check(identical(boot$replicate, seq_len(999L)) && stats$replicates == nrow(boot) &&
        all(is.finite(boot$att)) && is.finite(stats$seed), paste("remuestreos completos", scenario_id))
  point <- fits[scenario == scenario_id & stage == "withdrawal", att]
  check(near(stats$att, point) && near(stats$se, sd(boot$att)),
        paste("error estándar desde las réplicas publicadas", scenario_id))
  check(near(c(stats$ci_low, stats$ci_high), point + c(-1,1)*qnorm(.975)*sd(boot$att)),
        paste("intervalo normal del bootstrap municipal", scenario_id))
  selected <- units[stage == "withdrawal" & scenario == scenario_id, sort(cvegeo)]
  set.seed(stats$seed)
  for (i in 1:3) {
    d <- Y[sample(selected, length(selected), replace = TRUE), , drop = FALSE]
    t <- Y[sample(treated, length(treated), replace = TRUE), , drop = FALSE]
    pre <- d[, as.character(2015:2020), drop = FALSE]
    post <- d[, as.character(2021:2024), drop = FALSE]
    scale_pre <- sd(as.numeric(pre[, -1] - pre[, -ncol(pre)]))
    w <- oracle_weights(t(pre), colMeans(t[, 1:6]), (nrow(t)*ncol(post))^0.25*scale_pre)
    lambda <- oracle_weights(pre, rowMeans(post), 1e-6*scale_pre)
    contrast <- c(-lambda, rep(1/ncol(post), ncol(post)))
    reconstructed <- mean(t %*% contrast) - sum(w * (d %*% contrast))
    check(near(boot$att[i], reconstructed, tol = 1e-6),
          paste("reajuste bootstrap completo desde municipio y año", scenario_id, i))
  }
}
cat(sprintf("DiD sintético de Guanajuato: %d comprobaciones independientes correctas.\n", checked))
