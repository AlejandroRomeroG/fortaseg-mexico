# Replicar los contrastes de retiro directamente desde el panel fiscal y el padrón auditado.
suppressPackageStartupMessages(library(data.table))
setDTthreads(1L)
prior <- "output/high_coverage_sdid_2026_11_27"
tabasco <- "output/tabasco_2022_2026_11_28"
out <- "output/lp_did_2026_11_30"
checks <- 0L
check <- function(ok, concept) {
  if (!isTRUE(ok)) stop("Falló la comprobación de ", concept, call. = FALSE)
  checks <<- checks + 1L
}
near <- function(x, y) {
  x <- as.numeric(x)
  y <- as.numeric(y)
  length(x) == length(y) && identical(is.na(x), is.na(y)) &&
    all(abs(x-y) < 1e-7 * pmax(1, abs(x), abs(y)), na.rm = TRUE)
}
read_result <- function(folder, name) {
  path <- file.path(folder, paste0(name, ".csv"))
  ids <- intersect(names(fread(path, nrows = 0)), c("cve_ent", "cvegeo", "omitted"))
  fread(path, colClasses = list(character = ids), na.strings = c("NA", ""))
}
cohort <- read_result(prior, "sample")
audit <- read_result(tabasco, "donor_roster_audit")[year == 2020L, .(cvegeo, audited_group)]
check(!anyDuplicated(cohort$cvegeo) && nrow(audit) == 17L && !anyDuplicated(audit$cvegeo),
      "una unidad por municipio en cada padrón")
cohort[audit, on = "cvegeo", group := i.audited_group]
eligible <- cohort[include == TRUE & group %in% c("assigned_2020", "never_assigned"),
                   .(cvegeo, cve_ent, exposed = group == "assigned_2020")]
check(identical(eligible[cve_ent == "27" & !exposed, cvegeo], "27015") &&
      !("27011" %in% eligible$cvegeo), "exclusión de Jonuta y único comparador de Tabasco")
panel <- read_result(prior, "panel")
fiscal <- merge(eligible, panel[, .(cvegeo, year, y = security_public_broad_expenditure_real_2020 / population_fixed)],
               by = "cvegeo")
check(!anyDuplicated(fiscal, by = c("cvegeo", "year")) && all(is.finite(fiscal$y)) &&
      all(fiscal[, setequal(year, 2015:2024), by = cvegeo]$V1), "panel equilibrado 2015–2024 y escala por habitante")
path <- read_result(out, "withdrawal_paths")
summary_state <- read_result(out, "withdrawal_summary")
holdout <- read_result(out, "withdrawal_holdout")
omitted <- read_result(out, "withdrawal_omissions")
annual <- read_result(prior, "annual")[scenario == fifelse(cve_ent == "27", "omit_top", "full")]
states <- read_result(prior, "coverage")[selected == TRUE, cve_ent]
check(nrow(path) == 80L && !anyDuplicated(path, by = c("cve_ent", "year")) &&
      setequal(states, path$cve_ent) && all(path[, setequal(year, 2015:2024), by = cve_ent]$V1),
      "ocho entidades y diez años en la trayectoria")
check(nrow(summary_state) == 8L && !anyDuplicated(summary_state$cve_ent) &&
      setequal(states, summary_state$cve_ent), "una fila por entidad en la media posterior")
check(nrow(holdout) == 16L && !anyDuplicated(holdout, by = c("cve_ent", "year")) &&
      setequal(states, holdout$cve_ent) && all(holdout[, setequal(year, 2019:2020), by = cve_ent]$V1),
      "dos años reservados por entidad")
check(!anyDuplicated(omitted$omitted) && setequal(omitted$omitted, eligible[exposed == FALSE, cvegeo]),
      "una omisión para cada donante elegible")
base_delta <- function(data, base_years) {
  baselines <- data[year %in% base_years, .(baseline = mean(y)), by = cvegeo]
  merge(data, baselines, by = "cvegeo")[, change := y-baseline]
}
# Esta regresión de cambios tiene intercepto y una observación por municipio.
# Su coeficiente de exposición coincide con la proyección bivariada para una cohorte.
ols <- function(data) unname(coef(lm(change ~ exposed, data = data))[2L])
interval <- function(change, exposed) {
  a <- change[exposed]
  b <- change[!exposed]
  if (length(a) < 2L || length(b) < 2L || var(a) + var(b) == 0)
    return(list(NA_real_, NA_real_, NA_real_))
  # Utilizar la implementación de Welch de R como oráculo independiente.
  test <- t.test(a, b, var.equal = FALSE)
  list(unname(test$stderr), unname(test$conf.int[1]), unname(test$conf.int[2]))
}
rmse <- function(x) sqrt(mean(x^2))
for (state in states) {
  rows <- path[cve_ent == state][order(year)]
  media <- summary_state[cve_ent == state]
  held <- holdout[cve_ent == state][order(year)]
  local <- fiscal[cve_ent == state]
  nt <- uniqueN(local[exposed == TRUE, cvegeo])
  nc <- uniqueN(local[exposed == FALSE, cvegeo])
  check(all(rows$n_treated == nt & rows$n_controls == nc) && media$n_treated == nt &&
        media$n_controls == nc, paste(state, "recuento por brazo y horizonte"))
  if (nt == 0L || nc == 0L) {
    check(all(is.na(rows$estimate)) && all(is.na(rows$premean_estimate)) &&
          all(is.na(held$lp_error)) && all(is.na(held$premean_error)) &&
          is.na(media$estimate) && is.na(media$rmse_lp), paste(state, "falta de comparación"))
    next
  }
  change <- base_delta(local, 2020L)
  alt <- base_delta(local, 2015:2020)
  ref <- change[, .(lp = ols(.SD)), by = year][order(year)]
  alt_ref <- alt[, .(premean = ols(.SD)), by = year][order(year)]
  check(near(rows$estimate, ref$lp) && near(rows$premean_estimate, alt_ref$premean) &&
        near(rows[year == 2020L, estimate], 0), paste(state, "OLS por horizonte con ambas bases"))
  post <- change[year >= 2021L, .(change = mean(change)), by = .(cvegeo, exposed)]
  check(near(media$estimate, ols(post)) && near(media$estimate, mean(rows[year >= 2021L, estimate])) &&
        near(media$premean_estimate, mean(alt_ref[year >= 2021L, premean])),
        paste(state, "cambio medio del cuatrienio por municipio"))
  test_ci <- change[year != 2020L, interval(change, exposed), by = year][order(year)]
  ci <- rows[year != 2020L]
  check(near(ci$se, test_ci$V1) && near(ci$low, test_ci$V2) && near(ci$high, test_ci$V3) &&
        all(is.na(rows[year == 2020L, .(se, low, high)])), paste(state, "inferencia de Welch por horizonte"))
  post_ci <- interval(post$change, post$exposed)
  check(near(media$se, post_ci[[1]]) && near(media$low, post_ci[[2]]) &&
        near(media$high, post_ci[[3]]), paste(state, "inferencia cuatrienal con un cambio por municipio"))
  omit_state <- omitted[cve_ent == state]
  omit_expected <- vapply(omit_state$omitted, function(id) {
    if (nc == 1L) return(NA_real_)
    ols(post[cvegeo != id])
  }, numeric(1))
  span <- if (nc == 1L) c(NA_real_, NA_real_) else range(omit_expected)
  check(near(omit_state$estimate, omit_expected) && near(c(media$omit_min, media$omit_max), span),
        paste(state, "omitir cada donante y extremos del cuatrienio"))
  held_changes <- base_delta(local, 2018L)[year %in% 2019:2020, .(err = ols(.SD)), by = year][order(year)]
  held_alt <- base_delta(local, 2015:2018)[year %in% 2019:2020, .(err = ols(.SD)), by = year][order(year)]
  held_sd <- annual[cve_ent == state & stage == "holdout" & period == "holdout"][order(year)]
  check(near(held$lp_error, held_changes$err) && near(held$premean_error, held_alt$err) &&
        near(held$sdid_error, held_sd$gap), paste(state, "predicciones con información hasta 2018"))
  check(near(media$rmse_lp, rmse(held_changes$err)) && near(media$rmse_premean, rmse(held_alt$err)) &&
        near(media$rmse_sdid, rmse(held_sd$gap)), paste(state, "tres RMSE en los dos años reservados"))
  sd <- annual[cve_ent == state & stage == "withdrawal"][order(year)]
  check(near(rows$sdid_gap, sd$gap) && near(media$sdid_estimate, mean(sd[year >= 2021L, gap])),
        paste(state, "contraste externo SDID con donantes admisibles"))
}

components <- read_result(out, "withdrawal_tabasco_items")
raw_items <- read_result(tabasco, "municipal_items")[, .(cvegeo, year, item_id, y = value_real_2020 / population_fixed)]
lines <- merge(eligible[cve_ent == "27"], raw_items, by = "cvegeo")
reference <- lines[, .(y = mean(y[exposed]) - mean(y[!exposed])), by = .(item_id, year)]
reference[, coefficient := y-y[year == 2020L], by = item_id]
check(!anyDuplicated(components, by = c("item_id", "year")) && all(2021:2024 %in% components$year) &&
      all(components[, setequal(item_id, unique(reference$item_id)), by = year]$V1),
      "todas las partidas de Tabasco por horizonte")
check(near(components[order(item_id,year), estimate],
           reference[year %in% components$year][order(item_id,year), coefficient]), "cambios 2020 por partida")
sums <- components[, .(total = sum(estimate)), by = year][order(year)]
check(near(sums$total, path[cve_ent == "27" & year %in% sums$year][order(year), estimate]),
      "conciliación de las partidas de Tabasco con el LP-DiD estatal")
cat(sprintf("LP-DiD de retiro: %d comprobaciones independientes correctas.\n", checks))
