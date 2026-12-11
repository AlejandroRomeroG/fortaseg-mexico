# Oráculo de la primera asignación sostenida. Construye las historias por
# municipio desde los padrones y los cambios fiscales desde los archivos fuente.
suppressPackageStartupMessages(library(data.table))
setDTthreads(1L)
out <- "output/lp_did_2026_11_30"
audit <- "output/tabasco_2022_2026_11_28"
passed <- 0L
check <- function(test, text) {
  if (!isTRUE(test)) stop("Falló la validación de ", text, call. = FALSE)
  passed <<- passed + 1L
}
same <- function(x, y, tol = 1e-8) {
  identical(is.na(x), is.na(y)) && all(abs(x - y) <= tol * pmax(1, abs(y)), na.rm = TRUE)
}
read_out <- function(name) {
  path <- file.path(out, paste0(name, ".csv"))
  ids <- intersect(names(fread(path, nrows = 0)), c("cvegeo", "cve_ent"))
  fread(path, colClasses = list(character = ids), na.strings = c("NA", ""))
}
check_keys <- function(oracle, actual, keys, text) {
  check(!anyDuplicated(oracle, by = keys) && !anyDuplicated(actual, by = keys) &&
        fsetequal(oracle[, ..keys], actual[, ..keys]), text)
}
alloc <- fread("Datos/processed/fortaseg/fortaseg_allocations_municipality_year.csv",
  select = c("cvegeo", "year", "amount_nominal", "allocation_component"), colClasses = c(cvegeo = "character"))
funding <- alloc[year %in% 2016:2020, .(assigned = sum(amount_nominal) > 0), by = .(cvegeo, year)]
official <- fread(file.path(audit, "donor_roster_audit.csv"), colClasses = c(cvegeo = "character"))
funding <- rbind(funding[substr(cvegeo, 1L, 2L) != "27"],
                 official[, .(cvegeo, year, assigned = documentary_listed)])
check(funding[cvegeo == "27011" & assigned, identical(year, 2018L)] &&
      !funding[cvegeo == "27015", any(assigned)], "padrón convenido de ambos municipios de Tabasco")
census <- fread("Datos/processed/crosswalks/municipalities_2020_inegi.csv",
  select = c("cvegeo", "pop_2020"), colClasses = c(cvegeo = "character"))
den <- census[pop_2020 > 0 & is.finite(pop_2020), .(den = 5L * .N), by = .(ent = substr(cvegeo, 1, 2))]
num <- funding[assigned == TRUE, .(num = .N), by = .(ent = substr(cvegeo, 1, 2))]
states <- sort(merge(den, num, by = "ent")[num / den > .35, ent])
check(identical(states, c("02", "03", "06", "09", "11", "23", "25", "27")),
      "selección de estados por municipio-años")
fiscal <- fread("Datos/model_inputs/fiscal_adjustment_panel.csv",
  select = c("cvegeo", "year", "security_public_broad_expenditure_real_2020"), colClasses = c(cvegeo = "character"))
fiscal <- fiscal[year %in% 2015:2020 & substr(cvegeo, 1, 2) %chin% states]
pop <- fread("Datos/model_inputs/fortaseg_population_rd_rule_year_panel.csv",
  select = c("cvegeo", "rule_year", "population"), colClasses = c(cvegeo = "character"))[rule_year == 2020]
check(!anyDuplicated(fiscal, by = c("cvegeo", "year")) && !anyDuplicated(pop$cvegeo),
      "cardinalidad fiscal y población fija de la regla 2020")
fiscal[, outcome := security_public_broad_expenditure_real_2020 / pop$population[match(cvegeo, pop$cvegeo)]]
geo <- sort(unique(fiscal$cvegeo))

# Verificar el año adicional del placebo en el CSV de 2014. La falta de una cuenta
# municipal es missing; el cero exige que el municipio haya reportado egresos.
raw <- "Datos/raw/efipem/conjunto_de_datos_efipem_municipal_csv.zip"
member <- "conjunto_de_datos/efipem_municipal_anual_tr_cifra_2014.csv"
z <- fread(unzip(raw, files = member, exdir = tempdir()), encoding = "UTF-8",
           colClasses = c(CVEGEO = "character"))
z <- z[TEMA == "Egresos" & CVEGEO %chin% geo]
accounts <- z[CATEGORIA == "Tema" & DESCRIPCION_CATEGORIA == "Total de egresos", CVEGEO]
check(!anyDuplicated(accounts) && length(accounts) > 0L, "existencia de egresos 2014")
dictionary <- fread("Datos/processed/efipem/efipem_security_manual_dictionary.csv")[
  included_security_broad_conservative == TRUE, .(CATEGORIA = category, DESCRIPCION_CATEGORIA = category_description)]
tags <- merge(z, dictionary, by = c("CATEGORIA", "DESCRIPCION_CATEGORIA"))
nom <- tags[, .(nom = sum(as.numeric(VALOR))), by = CVEGEO]
out14 <- data.table(cvegeo = geo)
out14[, nominal := nom$nom[match(cvegeo, nom$CVEGEO)]]
out14[cvegeo %chin% accounts & is.na(nominal), nominal := 0]
deflator <- fread("Datos/processed/deflators/inpc_annual_deflator_2020.csv")[year == 2014L, deflator_to_2020]
check(length(deflator) == 1L && is.finite(deflator), "deflactor de 2014")
out14[, outcome := nominal * deflator / pop$population[match(cvegeo, pop$cvegeo)]]
reported14 <- read_out("entry_pre2014")
check(!anyDuplicated(reported14$cvegeo) && all(reported14$year == 2014L) &&
      setequal(geo[is.finite(out14$outcome)], reported14[is.finite(security_pc), cvegeo]) &&
      same(out14$outcome, reported14$security_pc[match(geo, reported14$cvegeo)]),
      "gasto de 2014 reconstruido desde EFIPEM")
y <- rbind(fiscal[, .(cvegeo, year, outcome)], out14[, .(cvegeo, year = 2014L, outcome)])
outcome <- dcast(y, cvegeo ~ year, value.var = "outcome")[match(geo, cvegeo)]
history <- matrix(FALSE, nrow = length(geo), ncol = 5L, dimnames = list(geo, as.character(2016:2020)))
positive <- funding[assigned & cvegeo %chin% geo]
history[cbind(match(positive$cvegeo, geo), match(positive$year, 2016:2020))] <- TRUE
actual_d <- read_out("entry_history")
year_keys <- CJ(cvegeo = geo, year = 2016:2020)
check_keys(year_keys, actual_d, c("cvegeo", "year"), "padrón anual de todos los municipios históricos")
check(identical(history[cbind(match(actual_d$cvegeo, geo), match(actual_d$year, 2016:2020))], actual_d$assigned),
      "historia binaria reconstruida con componentes y revisión de Jonuta")

# Identificamos los municipios directamente por la cadena de ceros y unos hasta
# g+h. El patrón completo excluye readmisiones y las interrupciones intermedias.
membership <- function(g, h) {
  end <- g + h
  length_pre <- g - 2016L
  paths <- apply(history[, as.character(2016L:end), drop = FALSE], 1L,
                 function(row) paste0(as.integer(row), collapse = ""))
  treated <- paste0(strrep("0", length_pre), strrep("1", h + 1L))
  untreated <- strrep("0", end - 2015L)
  d <- data.table(cvegeo = geo, cohort = g, horizon = h, cve_ent = substr(geo, 1, 2),
    role = fcase(paths == treated, "treated", paths == untreated, "control"),
    base = outcome[[as.character(g-1L)]], finish = outcome[[as.character(end)]],
    prev = outcome[[as.character(g-2L)]])
  d[!is.na(role),
    .(cve_ent, cvegeo, cohort, horizon, role, base, finish, dy = finish - base, pre = base - prev)]
}
calendar <- rbindlist(lapply(2016:2020, function(g) data.table(cohort = g, horizon = 0:(2020L-g))))
members <- rbindlist(Map(membership, calendar$cohort, calendar$horizon))
pairs <- c("cve_ent", "cohort", "horizon")
key <- c(pairs, "cvegeo")
actual_m <- read_out("entry_members")
check_keys(members, actual_m, key, "conjunto exacto de controles limpios y de primeras entradas")
both <- merge(members, actual_m, by = key)
check(identical(both$role.x, both$role.y) && same(both$base, both$outcome_base) &&
      same(both$finish, both$outcome_end) && same(both$dy, both$change) && same(both$pre, both$prechange),
      "rol y diferencias largas por municipio, cohorte y horizonte")
check(!nrow(members[cvegeo == "27011" & role == "control" & cohort + horizon >= 2018L]),
      "exclusión de Jonuta de los controles desde su primera asignación")
check(identical(is.finite(both$dy), both$observed) &&
      identical(is.finite(both$dy) & is.finite(both$pre), both$observed_pre), "faltantes de gasto y preperiodos")
cell <- members[, {
  t <- role == "treated" & is.finite(dy)
  c <- role == "control" & is.finite(dy)
  pt <- t & is.finite(pre)
  pc <- c & is.finite(pre)
  .(risk1 = sum(role == "treated"), risk0 = sum(role == "control"), n1 = sum(t), n0 = sum(c),
    b = mean(dy[t]) - mean(dy[c]), n1_pre = sum(pt), n0_pre = sum(pc),
    prior = mean(pre[pt]) - mean(pre[pc]), b_pre = mean(dy[pt]) - mean(dy[pc]))
}, by = pairs]
all_cells <- merge(data.table(cve_ent = states, join = TRUE), copy(calendar)[, join := TRUE],
                   by = "join", allow.cartesian = TRUE)[, join := NULL]
cell <- merge(all_cells, cell, by = pairs, all.x = TRUE)
for (v in c("risk1", "risk0", "n1", "n0", "n1_pre", "n0_pre")) set(cell, which(is.na(cell[[v]])), v, 0L)
actual_c <- read_out("entry_cells")
check_keys(cell, actual_c, pairs, "120 celdas posibles en los ocho estados")
joined <- merge(cell, actual_c, by = pairs)
check(same(joined$n1, joined$n_treated) && same(joined$n0, joined$n_control) &&
      same(joined$risk1, joined$at_risk_treated) && same(joined$risk0, joined$at_risk_control) &&
      same(joined$n1_pre, joined$n_treated_pre) && same(joined$n0_pre, joined$n_control_pre) &&
      identical(is.finite(joined$b), joined$support) && identical(is.finite(joined$prior), joined$pre_support),
      "soporte en ambos brazos, incluidas las celdas sin contrafactual")
check(same(joined$b, joined$estimate) && same(joined$prior, joined$placebo) &&
        same(joined$b_pre, joined$estimate_on_placebo_sample),
      "contrastes de gasto y placebos anteriores en las celdas")

# Cada tratado aporta su cambio neto del promedio de controles de su propia
# celda; de ese modo se verifica la agregación sin usar los pesos del ajuste.
net <- merge(members, cell[, .(cve_ent, cohort, horizon, n1, n0, n1_pre, n0_pre)], by = pairs)
net <- net[is.finite(dy) & n1 > 0L & n0 > 0L]
net[, effect := dy - mean(dy[role == "control"]), by = pairs]
net[, comparable := n1_pre > 0L & n0_pre > 0L & is.finite(pre)]
net[comparable == TRUE, `:=`(pre_effect = pre - mean(pre[role == "control"]),
  same_sample_effect = dy - mean(dy[role == "control"])), by = pairs]
supplement <- unique(alloc[year == 2016L & amount_nominal > 0 & allocation_component == "complement_pending_subsemun_2015", cvegeo])
principal <- unique(alloc[year == 2016L & amount_nominal > 0 & allocation_component == "principal_300", cvegeo])
summ <- read_out("entry_summary")
keys <- CJ(scope = c("all_cohorts", "post_2016_cohorts"), horizon = 0:4)
check_keys(keys, summ, c("scope", "horizon"), "horizontes y cartera de primeras entradas tardías")
for (i in seq_len(nrow(summ))) {
  s <- summ[i]
  min_year <- if (s$scope == "all_cohorts") 2016L else 2017L
  x <- net[horizon == s$horizon & cohort >= min_year]
  treated <- x[role == "treated"]
  controls <- x[role == "control"]
  check(nrow(treated) == s$n_treated && uniqueN(controls$cvegeo) == s$n_unique_controls &&
        nrow(controls) == s$n_control_cell_uses && sum(treated$cohort == 2016L) == s$n_treated_2016 &&
        uniqueN(treated, by = c("cve_ent", "cohort")) == s$n_cells &&
        uniqueN(treated$cve_ent) == s$n_states && uniqueN(treated$cohort) == s$n_cohorts &&
        sum(treated$cvegeo %in% supplement) == s$n_supplement_2016 &&
        sum(treated$cvegeo %in% setdiff(supplement, principal)) == s$n_supplement_only_2016,
        paste(s$scope, s$horizon, "muestra, reutilización de controles y complemento"))
  check(same(mean(treated$effect), s$estimate) &&
        same(mean(treated[comparable == TRUE, pre_effect]), s$placebo) &&
        same(mean(treated[comparable == TRUE, same_sample_effect]), s$estimate_on_placebo_sample) &&
        sum(treated$comparable) == s$n_treated_pre && sum(controls$comparable) == s$n_control_uses_pre,
        paste(s$scope, s$horizon, "media municipal de contrastes y placebo previo"))
  leave <- if (uniqueN(treated$cve_ent) > 1L) {
    vapply(unique(treated$cve_ent), function(id) treated[cve_ent != id, mean(effect)], numeric(1))
  } else NA_real_
  check(same(min(leave), s$min_omit_state) && same(max(leave), s$max_omit_state),
        paste(s$scope, s$horizon, "sensibilidad a retirar una entidad"))
}

# Mantener ambos brazos en el mismo panel completo 2014–2020. La restricción
# se obtiene directamente de los siete valores de gasto y los cinco padrones.
complete <- outcome[complete.cases(outcome[, as.character(2014:2020), with = FALSE]), cvegeo]
fixed <- data.table(cvegeo = geo, financed = rowSums(history), cve_ent = substr(geo, 1, 2))
fixed <- fixed[cvegeo %chin% complete & financed %in% c(0L, 5L)]
fixed[, local_contrast := uniqueN(financed) == 2L, by = cve_ent]
fixed <- fixed[local_contrast == TRUE]
coefs <- read_out("entry_fixed_cohort")[order(horizon)]
check(identical(coefs$horizon, 0:4) && all(coefs$cohort == 2016L), "horizontes de la cartera fija")
check(identical(sort(fixed$cvegeo), sort(unique(actual_m[fixed_cohort_status %in% "included", cvegeo]))) &&
      all(coefs$n_treated == fixed[financed == 5L, .N]) &&
      all(coefs$n_unique_controls == fixed[financed == 0L, .N]) &&
      all(coefs$n_states == uniqueN(fixed$cve_ent)) &&
      all(coefs$candidate_treated_h4 == net[horizon == 4L & role == "treated", .N]) &&
      all(coefs$candidate_controls_h4 == net[horizon == 4L & role == "control", .N]), "soporte municipal fijo y candidatos")
long <- merge(members[cohort == 2016L], fixed[, .(cvegeo)], by = "cvegeo")
long[, `:=`(adj = dy - mean(dy[role == "control"]), adj_pre = pre - mean(pre[role == "control"])),
     by = .(horizon, cve_ent)]
path <- long[role == "treated", .(est = mean(adj), placebo = mean(adj_pre)), by = horizon][order(horizon)]
check(same(path$est, coefs$estimate) && same(path$est, coefs$estimate_on_placebo_sample) &&
      same(path$placebo, coefs$placebo), "serie y placebo con municipios constantes")
cat("LP-DiD de primera asignación:", passed, "comprobaciones independientes correctas.\n")
