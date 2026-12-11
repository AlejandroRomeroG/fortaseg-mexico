# Oráculos para la réplica de diferencias en diferencias sintéticas por entidad.
# Emplean tablas CSV fuente, padrones anuales e identidades del estimador.
suppressPackageStartupMessages(library(data.table))
setDTthreads(1L)
out <- "output/high_coverage_sdid_2026_11_27"
gto <- "output/guanajuato_sdid_2026_11_27"
src <- "Datos/model_inputs"
check_count <- 0L
check <- function(valid, message) {
  if (!isTRUE(valid)) stop("Falló la comprobación de ", message, call. = FALSE)
  check_count <<- check_count + 1L
}
near <- function(x, y, tol = 1e-7) {
  a <- as.numeric(x)
  b <- as.numeric(y)
  length(a) == length(b) && identical(is.na(a), is.na(b)) &&
    all(abs(a - b) <= tol * pmax(1, abs(a), abs(b)), na.rm = TRUE)
}
read_result <- function(name, directory = out) {
  path <- file.path(directory, paste0(name, ".csv"))
  ids <- intersect(names(fread(path, nrows = 0)), c("cvegeo","cve_ent","excluded_cvegeo","top_cvegeo"))
  fread(path, na.strings = c("", "NA"), colClasses = list(character = ids))
}
check_optimum <- function(A, target, w, zeta, tag) {
  check(length(w) == ncol(A) && all(is.finite(w)) && min(w) >= -1e-10 && near(sum(w), 1),
        paste(tag, "simplex"))
  x <- scale(A, center = TRUE, scale = FALSE)
  residual <- drop(x %*% w) - target + mean(target)
  gradient <- drop(crossprod(x, residual)) / nrow(A) + zeta^2 * w
  # El mínimo del gradiente en el simplex es el de una de sus componentes.
  check(sum(gradient*w) - min(gradient) < 1e-6 * max(1, abs(gradient)),
        paste(tag, "óptimo penalizado con intercepto libre"))
}
read_source <- function(path, cols) fread(path, select = cols, colClasses = c(cvegeo = "character"))

# Universo nacional de selección. Agrupar componentes 2016 antes de contar años.
alloc <- read_source("Datos/processed/fortaseg/fortaseg_allocations_municipality_year.csv",
                     c("cvegeo", "year", "amount_nominal", "allocation_component"))
pos <- alloc[year %in% 2016:2020, .(amount = sum(amount_nominal)), by = .(cvegeo, year)][amount > 0]
check(identical(pos[, .N, by = year][order(year), N], c(308L,300L,300L,252L,286L)),
      "padrones positivos y complemento 2016 sin doble conteo")
census <- read_source("Datos/processed/crosswalks/municipalities_2020_inegi.csv",
                      c("cvegeo", "pop_2020"))[is.finite(pop_2020) & pop_2020 > 0]
check(nrow(census) == 2469L && !anyDuplicated(census$cvegeo) && all(pos$cvegeo %in% census$cvegeo),
      "universo censal 2020 y asignaciones con clave válida")
coverage <- census[, .(n_cens = .N), by = .(cve_ent = substr(cvegeo, 1, 2))]
counts <- pos[, .(n_pos = .N), by = .(cve_ent = substr(cvegeo, 1, 2))]
coverage[counts, on = "cve_ent", n_pos := i.n_pos]
states <- sort(coverage[n_pos / (5 * n_cens) > .35, cve_ent])
check(identical(states, c("02","03","06","09","11","23","25","27")),
      "selección nacional estricta por porcentaje de municipio-años")
without_extra <- unique(alloc[year %in% 2016:2020 & amount_nominal > 0 &
                       !allocation_component %in% "complement_pending_subsemun_2015", .(cvegeo, year)])
without_extra <- without_extra[, .(without = .N), by = .(cve_ent = substr(cvegeo,1,2))]
coverage[without_extra, on = "cve_ent", without := i.without]
coverage[, n_period := fifelse(cve_ent %in% states, 5L * n_cens - 4L * (cve_ent == "02"), NA_integer_)]
coverage_check <- merge(coverage, read_result("coverage"), by = "cve_ent")
check(nrow(coverage_check) == 32L && !anyDuplicated(coverage_check$cve_ent) && near(coverage_check$n_cens,coverage_check$census_municipalities) &&
      near(5*coverage_check$n_cens,coverage_check$census_municipality_years) && near(coverage_check$n_pos,coverage_check$allocated_municipality_years) &&
      near(coverage_check$without,coverage_check$allocated_without_2016_supplement) && near(coverage_check$n_pos/(5*coverage_check$n_cens), coverage_check$census_share),
      "32 coberturas censales y sensibilidad al complemento de 2016")
check(identical(sort(coverage_check[selected == TRUE, cve_ent]), states) && near(coverage_check$n_period,coverage_check$period_municipality_years) &&
      near(coverage_check$n_pos/coverage_check$n_period, coverage_check$period_share), "geografías censal e histórica al cierre de cada año")
check(coverage_check[cve_ent=="25", n_pos==33L && without==31L && n_period==90L] &&
      coverage_check[cve_ent=="02", n_pos==25L && n_period==26L], "sensibilidad de Sinaloa y alta de San Quintín")
fiscal <- read_source(file.path(src, "fiscal_adjustment_panel.csv"), c("cvegeo", "year", "population",
  "security_public_broad_expenditure_real_2020"))[substr(cvegeo, 1, 2) %in% states & year %in% 2015:2024]
rule <- read_source(file.path(src, "fortaseg_population_rd_rule_year_panel.csv"), c("cvegeo",
  "rule_year", "population"))[substr(cvegeo, 1, 2) %in% states & rule_year == 2020L]
check(!anyDuplicated(rule$cvegeo) && !anyDuplicated(fiscal, by = c("cvegeo","year")), "unidad y año fuente")
fiscal[rule, on = "cvegeo", population_fixed := i.population]
fiscal[, security_pc := security_public_broad_expenditure_real_2020 / population_fixed]
fiscal[, group := fcase(cvegeo %in% pos[year==2020, cvegeo], "assigned_2020",
                        cvegeo %in% pos$cvegeo, "past_only", default = "never_assigned")]
fiscal[, cve_ent := substr(cvegeo, 1, 2)]
roster <- fiscal[, .(group = first(group), fixed_pop = first(population_fixed),
  population_2015 = population[year == 2015], valid_years = sum(is.finite(security_pc)),
  train_years = sum(is.finite(security_pc) & year <= 2018)), by = .(cve_ent,cvegeo)]
roster[, include := train_years == 4L & group != "past_only"]
check(all(roster[include == TRUE, valid_years == 10L]), "seguimiento sin pérdidas después del entrenamiento")
expected <- roster[, .(n_tr = sum(include & group == "assigned_2020"),
                       n_co = sum(include & group == "never_assigned")), by = cve_ent][order(cve_ent)]
check(identical(expected$n_tr, c(5L,4L,4L,0L,17L,4L,6L,10L)) &&
      identical(expected$n_co, c(0L,1L,6L,0L,19L,1L,9L,2L)), "soporte con las reglas fiscales estatales")
sample <- read_result("sample")
published <- read_result("panel")
check(!anyDuplicated(sample$cvegeo) && setequal(sample$cvegeo, roster$cvegeo), "universo municipal auditado")
check(!anyDuplicated(published, by = c("cvegeo","year")) && nrow(published) == nrow(fiscal),
      "claves del panel municipal publicado")
merged <- merge(roster, sample, by = c("cve_ent","cvegeo"))
check(near(merged$fixed_pop, merged$population_fixed) &&
      near(merged$population_2015.x, merged$population_2015.y), "denominadores fijos e históricos")
check(identical(merged$group.x, merged$group.y) && identical(merged$include.x, merged$include.y),
      "cohortes y disponibilidad desde los archivos independientes")
reason <- merged[, fcase(is.na(fixed_pop), "no_historical_population", group.x == "past_only", "past_only",
                         train_years < 4L, "incomplete_training", default = "included")]
check(identical(reason, merged$reason) && near(merged$train_years,merged$train_observed) &&
      near(merged$valid_years,merged$years_observed) && identical(merged$valid_years==10L,merged$balanced),
      "faltantes anteriores, posteriores y claves sin población histórica")
summary <- merge(expected, read_result("state_summary"), by="cve_ent")
check(nrow(summary) == 8L && near(summary$n_tr,summary$n_treated) && near(summary$n_co,summary$n_donors),
      "números efectivos de municipios por cohorte estatal")
match_panel <- merge(fiscal, published, by = c("cve_ent","cvegeo","year"))
check(nrow(match_panel) == nrow(fiscal) && near(match_panel$security_pc.x, match_panel$security_pc.y) &&
      identical(match_panel$group.x, match_panel$group.y), "gasto real y clasificación por municipio")
check(near(published$security_zero, as.numeric(published$security_pc == 0)), "ceros y faltantes separados")
rd <- read_source(file.path(src, "rd_withdrawal_2021_panel.csv"), c("cvegeo","year","security_pc"))
rd <- merge(fiscal[cvegeo %in% rule$cvegeo & year >= 2017L], rd, by = c("cvegeo","year"))
check(nrow(rd) == 8L * nrow(rule) && near(rd$security_pc.y, rd$security_pc.x), "escala original del RD")

fits <- read_result("fits")
units <- read_result("weights_units")
periods <- read_result("weights_time")
annual <- read_result("annual")
frozen <- read_result("frozen_post")
inference <- read_result("inference")
draws <- read_result("bootstrap_draws")
fit_keys <- c("cve_ent","stage","scenario")
check(identical(sort(unique(fits$cve_ent)), states) && nrow(fits) == 4L * length(states) &&
      !anyDuplicated(fits, by = fit_keys), "cuatro decisiones por estado")
check(!anyDuplicated(annual, by = c(fit_keys,"year")) && !anyDuplicated(units, by = c(fit_keys,"cvegeo")) &&
      !anyDuplicated(periods, by = c(fit_keys,"year")) && all(periods$stage == "withdrawal"),
      "series y ponderaciones sin duplicación ni pesos temporales en la validación")
check(nrow(inference) == 2L * length(states) && !anyDuplicated(inference, by = c("cve_ent","scenario")) &&
      !anyDuplicated(draws, by = c("cve_ent","scenario","replicate")), "un resultado de inferencia por escenario")

wide <- dcast(fiscal[roster[include == TRUE], on = c("cve_ent","cvegeo")],
              cvegeo ~ year, value.var = "security_pc")
Y <- as.matrix(wide[, -1L])
rownames(Y) <- wide$cvegeo

for (i in seq_len(nrow(fits))) {
  f <- fits[i]
  e <- f$cve_ent
  st <- f$stage
  scenario_id <- f$scenario
  label <- paste(e, st, scenario_id)
  pre <- if (st == "holdout") 2015:2018 else 2015:2020
  eval <- if (st == "holdout") 2019:2020 else 2021:2024
  yrs <- c(pre, eval)
  tr <- roster[cve_ent == e & group == "assigned_2020" & include == TRUE, sort(cvegeo)]
  all_co <- roster[cve_ent == e & group == "never_assigned" & include == TRUE, sort(cvegeo)]
  full_top <- fits[cve_ent == e & stage == st & scenario == "full", top_cvegeo]
  co <- if (scenario_id == "omit_top") setdiff(all_co, full_top) else all_co
  expected_status <- if (scenario_id == "omit_top" && is.na(full_top)) "no_full_donor" else if (!length(tr) && !length(co)) {
    "no_groups"
  } else if (!length(tr)) "no_treated" else if (!length(co)) "no_donors" else if (length(co) == 1L) "single_donor" else "sdid"
  check(identical(f$status, expected_status), paste(label, "regla de estimabilidad"))
  w <- units[cve_ent == e & stage == st & scenario == scenario_id][order(cvegeo)]
  a <- annual[cve_ent == e & stage == st & scenario == scenario_id][order(year)]
  l <- periods[cve_ent == e & stage == st & scenario == scenario_id][order(year)]
  if (!expected_status %in% c("sdid","single_donor")) {
    check(is.na(f$att) && !nrow(w) && !nrow(l) && !nrow(a), paste(label, "sin estimación ni pesos fabricados"))
    next
  }
  d <- Y[co, as.character(yrs), drop = FALSE]
  dp <- d[,as.character(pre),drop = FALSE]
  observed <- colMeans(Y[tr, as.character(yrs), drop = FALSE])
  check(identical(w$cvegeo, co) && identical(a$year, yrs) && f$n_treated == length(tr) &&
        f$n_donors == length(co), paste(label, "cohortes originales y ventana"))
  if (scenario_id == "omit_top") check(identical(f$excluded_cvegeo, full_top), paste(label, "exclusión correcta"))
  noise <- sd(as.numeric(dp[, -1L, drop=FALSE] - dp[, -ncol(dp), drop=FALSE]))
  omega_penalty <- noise * (length(tr) * length(eval))^.25
  if (expected_status == "sdid") {
    check(near(f$noise_level, noise) && near(f$zeta_omega, omega_penalty), paste(label, "regularización previa"))
    check_optimum(t(dp), observed[as.character(pre)], w$weight, omega_penalty, paste(label, "pesos municipales"))
  } else check(near(w$weight, 1), paste(label, "donante único"))
  donor_mean <- drop(crossprod(w$weight,d))
  raw_gap <- observed - donor_mean
  shift <- mean(raw_gap[as.character(pre)])
  check(identical(f$top_cvegeo, w$cvegeo[which.max(w$weight)]) && near(f$top_weight, max(w$weight)) &&
        near(f$donor_ess, 1/sum(w$weight^2)) && near(f$intercept, shift), paste(label, "concentración y constante"))
  if (st == "withdrawal") {
    check(identical(l$year, pre), paste(label, "años de referencia"))
    if (expected_status == "sdid") {
      check(near(f$zeta_lambda, noise*1e-6), paste(label, "regularización temporal"))
      check_optimum(dp, rowMeans(d[,as.character(eval),drop=FALSE]), l$weight, noise*1e-6,
                    paste(label, "pesos temporales"))
    } else check(near(l$weight, rep(1/length(pre), length(pre))), paste(label, "DiD de referencia simple"))
    shift <- sum(l$weight * raw_gap[as.character(pre)])
    check(near(f$att, mean(raw_gap[as.character(eval)]) - shift) && near(f$baseline_gap, shift),
          paste(label, "contraste de diferencias ponderado"))
  } else {
    check(is.na(f$att) && !nrow(l), paste(label, "ventana previa sin ATT"))
    locked <- frozen[cve_ent == e & scenario == scenario_id][order(year)]
    pred <- drop(crossprod(w$weight,Y[co,as.character(2021:2024),drop=FALSE])) + shift
    post_obs <- colMeans(Y[tr, as.character(2021:2024),drop=FALSE])
    check(identical(locked$year,2021:2024) && near(locked$predicted,pred) &&
          near(locked$gap,post_obs-pred), paste(label, "extrapolación del ajuste congelado"))
  }
  pred <- donor_mean + shift
  res <- observed - pred
  eq <- colMeans(d) + mean((observed - colMeans(d))[as.character(pre)])
  check(identical(a$period, ifelse(yrs %in% pre, "train", if (st=="holdout") "holdout" else "post")) &&
        near(a$observed, observed) && near(a$predicted, pred) && near(a$donor_weighted, donor_mean) &&
        near(a$gap, res) && near(a$predicted_equal, eq) && near(a$gap_equal, observed-eq),
        paste(label, "trayectorias y referencia equiponderada"))
  check(near(f$train_rmse,sqrt(mean(res[as.character(pre)]^2))) &&
        near(f$eval_rmse,sqrt(mean(res[as.character(eval)]^2))) &&
        near(f$eval_mean_gap,mean(res[as.character(eval)])), paste(label, "errores del ajuste y la evaluación"))
}

# Replicar las tablas numéricas de Guanajuato producidas previamente. La prueba 16
# verifica los archivos originales contra su propio panel y tres remuestreos por caso.
for (nm in c("fits", "annual", "weights_time", "weights_units", "frozen_post", "bootstrap_draws", "inference")) {
  old <- read_result(nm, gto)
  new <- read_result(nm)[cve_ent == "11", names(old), with = FALSE]
  keys <- intersect(c("stage","scenario","cvegeo","year","replicate"), names(old))
  setorderv(old, keys)
  setorderv(new, keys)
  check(nrow(old) == nrow(new) && all(vapply(names(old), function(k) {
    if (is.numeric(old[[k]])) near(old[[k]], new[[k]]) else identical(old[[k]],new[[k]])
  }, logical(1))), paste("Guanajuato reproduce la referencia previa en", nm))
}

# Oráculo independiente con intercepto explícito para dos réplicas por escenario.
# Resolver sobre el simplex; con controles idénticos el criterio temporal sólo
# identifica sus ponderadores a través de la penalización (uniformes).
qp_intercept <- function(A, b, zeta) {
  k <- ncol(A)
  if (zeta == 0 || max(abs(scale(A, center=TRUE, scale=FALSE))) == 0) return(rep(1/k,k))
  # Sistema temporal en una remuestra de baja diversidad: obtener el mínimo
  # con la solución dual sobre las observaciones centradas y proyectar en las
  # caras del simplex. Evita las ecuaciones normales casi singulares del QP
  # con intercepto libre usado en los paneles regulares.
  X <- scale(A, center=TRUE, scale=FALSE)
  if (zeta < 1e-4 * max(abs(X)) && qr(X)$rank < k) {
    y <- b - mean(b)
    candidates <- lapply(seq_len(2^k - 1L), function(mask) {
      use <- which(as.logical(intToBits(mask)[seq_len(k)]))
      xf <- X[, use, drop=FALSE]
      base <- rep(1/length(use), length(use))
      centered_rows <- xf - rowMeans(xf)
      # Cada desplazamiento pertenece al subespacio de suma cero. Los
      # singulares nulos no contribuyen a la solución de norma mínima.
      s <- svd(centered_rows)
      active <- s$d > max(dim(xf)) * .Machine$double.eps * max(s$d)
      if (any(active)) {
        singular <- s$d[active]
        base <- base + drop(s$v[,active,drop=FALSE] %*%
          ((singular/(singular^2 + nrow(A)*zeta^2)) *
           crossprod(s$u[,active,drop=FALSE], y-drop(xf %*% base))))
      }
      if (any(base < -1e-10)) return(NULL)
      v <- numeric(k)
      v[use] <- pmax(base,0) / sum(pmax(base,0))
      v
    })
    candidates <- Filter(Negate(is.null), candidates)
    loss <- vapply(candidates, function(w) mean((y - drop(X %*% w))^2)+sum(w^2)*zeta^2, numeric(1))
    close <- which(loss <= min(loss) + 10*.Machine$double.eps*max(1,mean(y^2)))
    norms <- vapply(candidates[close], function(w) sum(w^2), numeric(1))
    return(candidates[[close[which.min(norms)]]])
  }
  Z <- cbind(1, A)
  P <- diag(c(0,rep(nrow(A)*zeta^2,k)))
  con <- rbind(0, cbind(1, diag(k)))
  quadprog::solve.QP(crossprod(Z)+P, drop(crossprod(Z,b)), con,
                     c(1,rep(0,k)),meq=1L)$solution[-1L]
}
# Seis trayectorias con repeticiones en el bootstrap de Colima sitúan el
# mínimo temporal en el vértice 2017. El signo de las derivadas factibles
# en ese vértice verifica la respuesta directamente, sin comparar dos QP.
duplicated_colima <- Y[rep(c("06006","06005","06008"), c(2,3,1)),,drop=FALSE]
pre_colima <- duplicated_colima[, as.character(2015:2020)]
target_colima <- rowMeans(duplicated_colima[, as.character(2021:2024)])
ridge_colima <- sd(as.numeric(pre_colima[,-1]-pre_colima[,-6])) * 1e-6
vertex <- as.numeric(2015:2020 == 2017L)
check_optimum(pre_colima, target_colima, vertex, ridge_colima, "remuestra singular de Colima")
source("Codigo/utils/guanajuato_sdid_estimator.R")
check(near(gj_sdid_simplex(pre_colima, target_colima, ridge_colima), vertex),
      "solucionador publicado recupera el vértice de la remuestra singular")
for (i in seq_len(nrow(inference))) {
  inf <- inference[i]
  e <- inf$cve_ent
  scenario_id <- inf$scenario
  label <- paste(e, scenario_id)
  f <- fits[cve_ent == e & stage == "withdrawal" & scenario == scenario_id]
  b <- draws[cve_ent == e & scenario == scenario_id][order(replicate)]
  if (f$status != "sdid") {
    check(inf$inference_status != "bootstrap" && !nrow(b) && all(is.na(c(inf$se, inf$ci_low, inf$ci_high))),
          paste(label, "sin precisión para comparaciones sin combinación de donantes"))
    next
  }
  check(inf$inference_status == "bootstrap" && identical(b$replicate, seq_len(999L)) &&
        inf$replicates == 999 && near(inf$att,f$att) && near(inf$se,sd(b$att)) &&
        near(c(inf$ci_low,inf$ci_high),f$att+c(-1,1)*qnorm(.975)*sd(b$att)), paste(label, "bootstrap municipal"))
  tr <- roster[cve_ent == e & group == "assigned_2020" & include == TRUE, sort(cvegeo)]
  co <- units[cve_ent == e & stage == "withdrawal" & scenario == scenario_id, sort(cvegeo)]
  set.seed(inf$seed)
  for (rep_id in 1:2) {
    d <- Y[sample(co, length(co), replace = TRUE), ,drop=FALSE]
    t <- Y[sample(tr, length(tr), replace = TRUE), ,drop=FALSE]
    dp <- d[,as.character(2015:2020),drop=FALSE]
    scale_pre <- sd(as.numeric(dp[, -1L,drop=FALSE]-dp[, -6L,drop=FALSE]))
    om <- qp_intercept(t(dp), colMeans(t[,as.character(2015:2020),drop=FALSE]), scale_pre*(length(tr)*4)^.25)
    lam <- qp_intercept(dp, rowMeans(d[,as.character(2021:2024),drop=FALSE]),scale_pre*1e-6)
    delta <- colMeans(t) - drop(crossprod(om,d))
    check(near(mean(delta[7:10]) - sum(lam*delta[1:6]), b$att[rep_id], tol = 1e-5),
          paste(label, "reestimación bootstrap independiente", rep_id))
  }
}
cat(sprintf("DiD sintético en entidades de alta cobertura: %d comprobaciones correctas.\n",check_count))
