# Oráculo independiente de los ajustes por covariables. No importa funciones de estimación.
suppressPackageStartupMessages(library(data.table))
setDTthreads(1L)
out <- "output/lp_did_covariates_2026_11_30"
lp <- "output/lp_did_2026_11_30"
prior <- "output/high_coverage_sdid_2026_11_27"
xs <- c("log_population", "illiteracy_pct_2010")
checks <- 0L
check <- function(ok, label) {
  if (!isTRUE(ok)) stop("Falló la validación de ", label, call. = FALSE)
  checks <<- checks + 1L
}
same <- function(a, b) {
  a <- as.numeric(a)
  b <- as.numeric(b)
  length(a) == length(b) && identical(is.na(a), is.na(b)) &&
    all(abs(a - b) < 1e-7 * pmax(1, abs(a), abs(b)), na.rm = TRUE)
}
csv <- function(dir, name) {
  path <- file.path(dir, paste0(name, ".csv"))
  cols <- intersect(names(fread(path, nrows = 0)), c("cvegeo", "cve_ent"))
  fread(path, colClasses = list(character = cols), na.strings = c("NA", ""))
}
keys_equal <- function(a, b, keys) {
  !anyDuplicated(a, by = keys) && !anyDuplicated(b, by = keys) && fsetequal(a[, ..keys], b[, ..keys])
}
base <- csv(out, "baseline_covariates")
panel <- csv(prior, "panel")
geo <- unique(panel[, .(cvegeo, cve_ent, population_fixed)])
check(keys_equal(base, geo, "cvegeo"), "universo de municipios del panel")
source2010 <- fread("Datos/raw/conapo_marginalization/imm_dp2_2010.csv")[
  , .(cvegeo = sprintf("%05d", CVE_MUN), log_pop = log(POB_TOT), analf = ANALF)]
check(!anyDuplicated(source2010$cvegeo), "clave única en la fuente de 2010")
baseline <- merge(geo, source2010, by = "cvegeo", all.x = TRUE)
b <- baseline[base, on = "cvegeo"]
check(same(b$log_pop, b$log_population) && same(b$analf, b$illiteracy_pct_2010),
      "ambas covariables directamente de los indicadores municipales de 2010")

# Construcción independiente del primer año fiscal requerido por el segundo placebo.
zip <- "Datos/raw/efipem/conjunto_de_datos_efipem_municipal_csv.zip"
member <- "conjunto_de_datos/efipem_municipal_anual_tr_cifra_2013.csv"
raw <- fread(unzip(zip, files = member, exdir = tempdir()), colClasses = c(CVEGEO = "character"))
raw <- raw[TEMA == "Egresos" & CVEGEO %chin% geo$cvegeo]
accounts <- raw[CATEGORIA == "Tema" & DESCRIPCION_CATEGORIA == "Total de egresos", CVEGEO]
dict <- fread("Datos/processed/efipem/efipem_security_manual_dictionary.csv")[
  included_security_broad_conservative == TRUE, .(CATEGORIA = category, DESCRIPCION_CATEGORIA = category_description)]
tagged <- merge(raw, dict, by = c("CATEGORIA", "DESCRIPCION_CATEGORIA"))
tot <- tagged[, .(nominal = sum(as.numeric(VALOR))), by = .(cvegeo = CVEGEO)]
d13 <- merge(geo, tot, by = "cvegeo", all.x = TRUE)
d13[is.na(nominal) & cvegeo %chin% accounts, nominal := 0]
def <- fread("Datos/processed/deflators/inpc_annual_deflator_2020.csv")[year == 2013L, deflator_to_2020]
check(!anyDuplicated(accounts) && length(def) == 1L && is.finite(def), "cuentas y deflactor de 2013")
d13[, y := nominal * def / population_fixed]
check(same(d13$y[match(base$cvegeo, d13$cvegeo)], base$security_pc_2013),
      "gasto de 2013 desde las nueve partidas y cuenta de egresos crudas")

# Un punto del plano pertenece a la envolvente convexa si pertenece a un
# segmento o a un triángulo formado por donantes (teorema de Carathéodory).
within_hull <- function(controls, treated) {
  m <- unique(as.matrix(controls))
  q <- as.matrix(treated)
  if (!nrow(q) || !nrow(m)) return(rep(FALSE, nrow(q)))
  scales <- pmax(apply(rbind(m, q), 2, function(col) diff(range(col))), 1)
  m <- sweep(m, 2, scales, "/")
  q <- sweep(q, 2, scales, "/")
  eps <- 1e-9
  apply(q, 1, function(point) {
    rel <- sweep(m, 2, point, "-")
    if (any(rowSums(rel^2) <= eps^2)) return(TRUE)
    if (nrow(m) < 2L) return(FALSE)
    pairs <- combn(nrow(m), 2)
    a <- rel[pairs[1, ], , drop = FALSE]
    b <- rel[pairs[2, ], , drop = FALSE]
    cross <- function(u, v) u[, 1] * v[, 2] - u[, 2] * v[, 1]
    if (any(abs(cross(a, b)) <= eps & rowSums(a*b) <= eps)) return(TRUE)
    if (nrow(m) < 3L) return(FALSE)
    triangles <- combn(nrow(m), 3)
    a <- rel[triangles[1, ], , drop = FALSE]
    b <- rel[triangles[2, ], , drop = FALSE]
    c <- rel[triangles[3, ], , drop = FALSE]
    ab <- cross(a, b)
    bc <- cross(b, c)
    ca <- cross(c, a)
    any(abs(ab + bc + ca) > eps &
        ((ab >= -eps & bc >= -eps & ca >= -eps) | (ab <= eps & bc <= eps & ca <= eps)))
  })
}
check(identical(as.logical(within_hull(rbind(c(0,0),c(0,1),c(1,0)),
  rbind(c(.2,.2),c(.8,.8),c(.5,.5),c(0,0)))), c(TRUE,FALSE,TRUE,TRUE)), "borde e interior de una envolvente")
check(identical(as.logical(within_hull(rbind(c(1,2),c(3,6)), rbind(c(2,4),c(4,8),c(1,1)))),
                c(TRUE,FALSE,FALSE)), "envolvente de controles colineales")

# Se reutiliza la membresía de tratamientos auditada por las pruebas 19 y 20.
# El ajuste y los tres cambios se reconstruyen desde los desenlaces municipales.
membership <- csv(lp, "entry_members")[, .(cvegeo, cve_ent, cohort, horizon, role)]
recent <- panel[, .(cvegeo, year, y = security_public_broad_expenditure_real_2020 / population_fixed)]
fiscal <- rbind(recent, csv(lp, "entry_pre2014")[, .(cvegeo, year, y = security_pc)],
                d13[, .(cvegeo, year = 2013L, y)])
check(!anyDuplicated(fiscal, by = c("cvegeo", "year")), "un desenlace por municipio y año")
entry <- merge(membership, base[, c("cvegeo", xs), with = FALSE], by = "cvegeo")
take_year <- function(ids, yr) fiscal[data.table(cvegeo = ids, year = yr), on = .(cvegeo, year), y]
entry[, `:=`(prev3 = take_year(cvegeo, cohort-3L), prev2 = take_year(cvegeo, cohort-2L),
  prev1 = take_year(cvegeo, cohort-1L), end = take_year(cvegeo, cohort+horizon))]
entry <- entry[complete.cases(entry[, c(xs, "prev3", "prev2", "prev1", "end"), with = FALSE])]
entry[, `:=`(y = end-prev1, pre1 = prev1-prev2, pre2 = prev2-prev3)]
entry[, treated := role == "treated"]
entry <- entry[, if (any(treated) && any(!treated)) .SD, by = .(horizon, cve_ent, cohort)]
entry[, inside := within_hull(.SD[treated == FALSE, xs, with = FALSE], .SD[, xs, with = FALSE]),
      by = .(horizon, cve_ent, cohort)]
variables <- c("y","pre1","pre2")
cols <- c("n_treated", "n_control_uses", "n_unique_controls", "n_cells", "n_states",
          "raw", "adjusted", "raw_pre1", "adjusted_pre1", "raw_pre2", "adjusted_pre2")
summary <- csv(out, "entry_summary")
actual_cells <- csv(out, "entry_cells")
actual_predictions <- csv(out, "entry_predictions")
check(nrow(actual_cells) == 240L && !anyDuplicated(actual_cells, by = c("cve_ent", "cohort", "horizon", "scenario")),
      "cuadrícula completa de comparaciones de primera asignación")
check(nrow(summary) == 10L && !anyDuplicated(summary, by = c("scenario", "horizon")) &&
      setequal(summary$scenario, c("all_complete", "inside_hull")) &&
      setequal(summary$horizon, 0:4), "diez horizontes y escenarios de primera entrada")
for (i in seq_len(nrow(summary))) {
  ref <- summary[i]
  x <- entry[horizon == ref$horizon]
  if (ref$scenario == "inside_hull") x <- x[!treated | inside]
  x[, has_both := any(treated) && any(!treated), by = .(cve_ent, cohort)]
  x <- x[has_both == TRUE]
  x[, cell := paste(cve_ent, cohort)]
  controls <- x[treated == FALSE]
  treated <- x[treated == TRUE]
  n <- c(nrow(treated), nrow(controls), uniqueN(controls$cvegeo), uniqueN(x$cell), uniqueN(x$cve_ent))
  check(same(n, unlist(ref[, ..cols][, 1:5])), paste("soporte de ingreso", ref$scenario, ref$horizon))
  val <- rep(NA_real_, 6)
  rms <- rep(NA_real_, 4)
  if (nrow(x)) {
    # Resolver simultáneamente los interceptos de celda y las dos pendientes
    # comunes usando la matriz de indicadoras explícitas y lpmatrix evaluada en los tratados.
    cells <- sort(unique(controls$cell))
    matrix_for <- function(d) {
      fixed <- outer(d$cell, cells, "==") * 1
      cbind(fixed, as.matrix(d[, ..xs]))
    }
    M <- matrix_for(controls)
    Y <- as.matrix(controls[, ..variables])
    fit <- lm.fit(M, Y)
    check(fit$rank == ncol(M), paste("rango con efectos fijos explícitos", ref$scenario, ref$horizon))
    prediction <- matrix_for(treated) %*% fit$coefficients
    mean_controls <- controls[, lapply(.SD, mean), by = cell, .SDcols = variables]
    mu <- mean_controls[match(treated$cell, cell)]
    residuals <- as.matrix(treated[, ..variables]) - as.matrix(mu[, ..variables])
    differences <- as.matrix(treated[, ..variables]) - prediction
    val <- as.vector(rbind(colMeans(residuals), colMeans(differences)))
    obs <- actual_predictions[scenario == ref$scenario & horizon == ref$horizon]
    expected_units <- treated[, .(cvegeo, cohort)]
    check(keys_equal(expected_units, obs, c("cvegeo", "cohort")), paste("municipios de predicción", ref$scenario, ref$horizon))
    rowid <- obs[expected_units, on = c("cvegeo", "cohort"), which = TRUE]
    check(same(prediction, as.matrix(obs[rowid, .(fitted_post, fitted_pre1, fitted_pre2)])),
          paste("tres contrafactuales por municipio", ref$scenario, ref$horizon))
    check(same(sum(treated$prev1 + prediction[, 1] < 0), ref$n_negative_counterfactual),
          paste("niveles contrafactuales negativos", ref$scenario, ref$horizon))
    # Un RMS sobre medias por celda mantiene la misma unidad de peso (cada tratado).
    means_by_cell <- function(x) ave(x, treated$cell)
    rms <- sqrt(colMeans(apply(cbind(residuals[, 2], differences[, 2], residuals[, 3],
                                     differences[, 3]), 2, means_by_cell)^2))
  }
  check(same(val, unlist(ref[, ..cols][, 6:11])), paste("ajuste de entrada y dos placebos", ref$scenario, ref$horizon))
  check(same(rms, unlist(ref[, .(rms_pre1_raw, rms_pre1_adjusted, rms_pre2_raw, rms_pre2_adjusted)])),
        paste("RMS ponderado entre celdas", ref$scenario, ref$horizon))
}

# Retiro simultáneo, cambios del panel y predicción del centroide expuesto.
eligible <- csv(lp, "withdrawal_sample")[eligible == TRUE, .(cvegeo, cve_ent, treated = group == "assigned_2020")]
check(!anyDuplicated(eligible$cvegeo) && eligible[cve_ent == "27" & !treated, identical(cvegeo, "27015")] &&
      !"27011" %chin% eligible$cvegeo, "clasificación corregida de Jonuta y Tacotalpa")
units <- merge(eligible, base[, c("cvegeo", xs), with = FALSE], by = "cvegeo")
units[, complete_x := complete.cases(.SD), .SDcols = xs]
units[complete_x == TRUE, inside := within_hull(.SD[treated == FALSE, xs, with = FALSE], .SD[, xs, with = FALSE]),
      by = cve_ent]
membership <- csv(out, "withdrawal_support")
listed <- membership[cvegeo %chin% units$cvegeo]
check(keys_equal(units, listed, "cvegeo"), "membresía de retiro con o sin covariables")
compare <- merge(units, listed, by = "cvegeo", suffixes = c("", "_file"))
check(all(compare$complete_x == compare$complete_x_file) &&
      all(compare[complete_x & treated, inside == in_hull]), "envolvente y faltantes del retiro")
wr <- csv(out, "withdrawal_results")
key <- c("cve_ent", "scope", "stage", "year")
states <- csv(prior, "coverage")[selected == TRUE, cve_ent]
periods <- rbind(data.table(stage = "event", year = 2015:2024),
  data.table(stage = "annual_pre", year = 2016:2020), data.table(stage = "holdout", year = 2019:2020),
  data.table(stage = "post_mean", year = 2024L))
all_keys <- merge(CJ(cve_ent = states, scope = c("complete", "overlap"))[, join := TRUE],
                  periods[, join := TRUE], by = "join", allow.cartesian = TRUE)
check(keys_equal(wr, all_keys, key), "dos alcances, dos años reservados y ocho entidades")
average_change <- function(ids, years, origin) {
  if (!length(ids)) return(numeric())
  avg <- Reduce(`+`, lapply(years, function(year) take_year(ids, year))) / length(years)
  avg - take_year(ids, origin)
}
oracle <- vector("list", nrow(wr))
for (i in seq_len(nrow(wr))) {
  r <- wr[i]
  u <- units[cve_ent == r$cve_ent & complete_x == TRUE]
  if (r$scope == "overlap") u <- u[!treated | inside]
  t <- u[treated == TRUE]
  d <- u[treated == FALSE]
  k <- r$year
  origin <- switch(r$stage, annual_pre = k - 1L, holdout = 2018L, 2020L)
  years <- if (r$stage == "post_mean") 2021:2024 else k
  a <- average_change(t$cvegeo, years, origin)
  b <- average_change(d$cvegeo, years, origin)
  raw <- if (length(a) && length(b)) mean(a) - mean(b) else NA_real_
  est <- frozen <- se <- low <- high <- NA_real_
  X <- cbind("(Intercept)" = rep(1, nrow(d)), as.matrix(d[, ..xs]))
  if (nrow(X) > ncol(X) && qr(X)$rank == ncol(X) && length(a)) {
    tx <- cbind("(Intercept)" = 1, as.matrix(t[, ..xs]))
    V <- solve(crossprod(X))
    w <- drop(X %*% V %*% colMeans(tx))
    est <- mean(a) - sum(w*b)
    if (r$stage == "holdout") {
      trend <- average_change(d$cvegeo, 2018L, 2015L) / 3
      frozen <- raw - (k-2018L) * sum((w - 1/nrow(d))*trend)
    }
    beta <- solve(crossprod(X), crossprod(X, b))
    hat <- rowSums((X %*% V)*X)
    if (nrow(t) >= 2L && all(hat < 1 - 1e-8) && !(identical(years, origin))) {
      ue <- drop(b - X %*% beta)
      ut <- drop(a - tx %*% beta)
      variance <- var(ut)/nrow(t) + sum((w*ue/(1-hat))^2)
      if (is.finite(variance) && variance > 1e-20) {
        se <- sqrt(variance)
        cutoff <- qt(.975, min(nrow(t) - 1L, nrow(d) - ncol(X)))
        low <- est - se * cutoff
        high <- est + se * cutoff
      }
    }
  }
  oracle[[i]] <- list(n_treated = length(a), n_controls = length(b), unadjusted = raw, adjusted = est,
                      frozen_adjusted = frozen, adjusted_se = se, low = low, high = high)
}
expected <- rbindlist(oracle)
for (col in c("n_treated", "n_controls", "unadjusted", "adjusted", "adjusted_se", "low", "high"))
  check(same(expected[[col]], wr[[col]]), paste("retiro:", col))
check(same(expected$frozen_adjusted[wr$stage == "holdout"], wr[stage == "holdout", frozen_adjusted]),
      "validación con pendientes fijadas exclusivamente antes de 2019")
check(all(is.na(wr[n_controls <= 1L, adjusted])), "ausencia de ajuste estatal para un solo control")
check(all(is.na(wr[n_treated == 0L | n_controls == 0L, unadjusted])), "NA en ausencia de comparación")
summary_w <- csv(out, "withdrawal_summary")
check(keys_equal(summary_w, wr[stage == "post_mean"], c("cve_ent", "scope")), "resumen por alcance y estado")
for (phase in c("annual_pre", "holdout")) {
  values <- if (phase == "holdout") c("unadjusted", "adjusted", "frozen_adjusted") else c("unadjusted", "adjusted")
  for (which_value in values) {
    recalc <- cbind(wr[, .(scope, cve_ent, stage)], val = expected[[which_value]])[stage == phase,
      .(rms = sqrt(mean(val^2))), by = .(scope, cve_ent)]
    check(same(recalc[summary_w, on = c("cve_ent", "scope"), rms],
               summary_w[[paste(phase, which_value, "rms", sep = "_")]]),
          paste("magnitud de precontrastes", phase, which_value))
  }
}
message("LP-DiD con covariables: ", checks, " comprobaciones independientes correctas.")
