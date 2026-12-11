# Primera asignación sostenida. Restricción de historia de Dube et al. (2023), ec. 16.
# Se compara dentro de entidad y año de entrada, con igual peso por municipio tratado.
source("Codigo/utils/00_helpers.R", encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("data.table", "digest"))
setDTthreads(1L)

out <- file.path(root, "output", "lp_did_2026_11_30")
prior <- file.path(root, "output", "high_coverage_sdid_2026_11_27")
audit_path <- file.path(root, "output", "tabasco_2022_2026_11_28", "donor_roster_audit.csv")
allocation_path <- file.path(processed_dir, "fortaseg", "fortaseg_allocations_municipality_year.csv")
pre2014_path <- file.path(out, "entry_pre2014.csv")
paths <- c(file.path(prior, c("panel.csv", "sample.csv", "coverage.csv")), allocation_path, audit_path, pre2014_path)
read_csv <- function(path) {
  ids <- intersect(c("cve_ent", "cvegeo"), names(fread(path, nrows = 0L)))
  fread(path, colClasses = list(character = ids), encoding = "UTF-8", na.strings = c("NA", ""))
}
roster <- read_csv(file.path(prior, "sample.csv"))[, .(cve_ent, state_name, cvegeo, municipality)]
scope <- read_csv(file.path(prior, "coverage.csv"))[selected == TRUE]
panel <- read_csv(file.path(prior, "panel.csv"))[year %between% c(2015L, 2020L), .(cvegeo, year, security_pc)]
pre2014 <- read_csv(pre2014_path)[, .(cvegeo, year, security_pc)]
stopifnot(nrow(scope) == 8L, !anyDuplicated(roster$cvegeo), setequal(roster$cve_ent, scope$cve_ent),
          all(pre2014$year == 2014L), !anyDuplicated(pre2014$cvegeo),
          all(pre2014$cvegeo %chin% roster$cvegeo), nrow(panel) == nrow(roster) * 6L,
          setequal(panel$cvegeo, roster$cvegeo))
panel <- rbind(pre2014, panel)
stopifnot(!anyDuplicated(panel, by = c("cvegeo", "year")), all(panel$security_pc >= 0, na.rm = TRUE))

# El complemento de 2016 se incluye para reproducir el universo del proyecto.
# El indicador lo distingue de la lista principal. Su origen son compromisos
# de SUBSEMUN 2015 y carece de interpretación como primera exposición a seguridad federal.
alloc <- read_csv(allocation_path)[cve_ent %chin% scope$cve_ent & year %between% c(2016L, 2020L)]
stopifnot(all(alloc$cvegeo %chin% roster$cvegeo), all(is.finite(alloc$amount_nominal)))
amount <- alloc[, .(amount = sum(amount_nominal),
  principal_2016 = any(year == 2016L & allocation_component %chin% "principal_300" & amount_nominal > 0),
  supplement_2016 = any(year == 2016L & allocation_component %chin% "complement_pending_subsemun_2015" & amount_nominal > 0)),
  by = .(cvegeo, year)]
history <- merge(CJ(cvegeo = roster$cvegeo, year = 2016:2020), roster, by = "cvegeo")
history <- merge(history, amount, by = c("cvegeo", "year"), all.x = TRUE)
history[is.na(amount), `:=`(amount = 0, principal_2016 = FALSE, supplement_2016 = FALSE)]
history[, listed := amount > 0]
history[, assigned := listed]
audit <- read_csv(audit_path)[, .(cvegeo, year, original_listed, documentary_listed)]
stopifnot(nrow(audit) == 85L, !anyDuplicated(audit, by = c("cvegeo", "year")), !anyNA(audit$documentary_listed),
          all(history[audit, on = .(cvegeo, year), listed == i.original_listed]))
history[audit, on = .(cvegeo, year), assigned := i.documentary_listed]
setorder(history, cvegeo, year)
stopifnot(history[assigned != listed, .N] == 1L, history[cvegeo == "27011" & year == 2018L, assigned],
          history[cvegeo == "27015", all(!assigned)])
timing <- history[, {
  years <- year[assigned]
  first <- if (length(years)) min(years) else NA_integer_
  first_end <- if (length(years)) {
    exits <- year[year > first & !assigned]
    if (length(exits)) min(exits) - 1L else 2020L
  } else NA_integer_
  .(first_year = first, first_spell_end = first_end,
    supplement_2016 = any(supplement_2016), supplement_only_2016 = any(supplement_2016) && !any(principal_2016))
}, by = cvegeo]
timing <- merge(roster, timing, by = "cvegeo")

# Los horizontes finalizan como máximo en 2020. Sólo se requiere dato fiscal
# para ambos extremos: un cero observado entra y una cuenta ausente queda fuera.
make_risk_set <- function(g, h) {
  end <- g + h
  x <- copy(timing)
  x[, role := fcase(first_year == g & first_spell_end >= end, "treated",
                    is.na(first_year) | first_year > end, "control", default = NA_character_)]
  x <- x[!is.na(role)]
  x[, `:=`(cohort = g, horizon = h, base_year = g - 1L, end_year = end)]
  x[panel[year == g - 2L], on = "cvegeo", outcome_pre := i.security_pc]
  x[panel[year == g - 1L], on = "cvegeo", outcome_base := i.security_pc]
  x[panel[year == end], on = "cvegeo", outcome_end := i.security_pc]
  x[, `:=`(change = outcome_end - outcome_base, prechange = outcome_base - outcome_pre)]
  x
}
windows <- rbindlist(lapply(2016:2020, function(g) data.table(cohort = g, horizon = 0L:(2020L - g))))
members <- rbindlist(Map(make_risk_set, windows$cohort, windows$horizon))
by_cell <- c("cve_ent", "state_name", "cohort", "horizon")
members[, observed := is.finite(change)]
members[, observed_pre := observed & is.finite(prechange)]
stopifnot(!anyDuplicated(members, by = c("cvegeo", "cohort", "horizon")), all(members$end_year <= 2020L),
          members[role == "control", all(is.na(first_year) | first_year > end_year)],
          members[role == "treated", all(first_year == cohort & first_spell_end >= end_year)])

counts <- members[, .(at_risk_treated = sum(role == "treated"), at_risk_control = sum(role == "control"),
  n_treated = sum(role == "treated" & observed), n_control = sum(role == "control" & observed),
  n_treated_pre = sum(role == "treated" & observed_pre), n_control_pre = sum(role == "control" & observed_pre)), by = by_cell]
cells <- merge(scope[, .(cve_ent, state_name, cross = 1L)], windows[, .(cohort, horizon, cross = 1L)],
               by = "cross", allow.cartesian = TRUE)[, cross := NULL]
cells <- merge(cells, counts, by = by_cell, all.x = TRUE)
count_cols <- setdiff(names(counts), by_cell)
for (col in count_cols) set(cells, which(is.na(cells[[col]])), col, 0L)
cells[, support := n_treated > 0L & n_control > 0L]
cells[, pre_support := n_treated_pre > 0L & n_control_pre > 0L]
cells[, status := fcase(support, "supported", n_treated == 0L & n_control == 0L, "neither_arm",
                        n_treated == 0L, "no_treated", default = "no_controls")]
members <- merge(members, cells[, c(by_cell, "support", "pre_support"), with = FALSE], by = by_cell)
cell_contrasts <- members[support & observed, .(treated_change = mean(change[role == "treated"]),
  control_change = mean(change[role == "control"])), by = by_cell]
cell_pre <- members[pre_support & observed_pre, .(placebo = mean(prechange[role == "treated"]) - mean(prechange[role == "control"]),
  estimate_on_placebo_sample = mean(change[role == "treated"]) - mean(change[role == "control"])), by = by_cell]
cells <- merge(cells, cell_contrasts, by = by_cell, all.x = TRUE)
cells <- merge(cells, cell_pre, by = by_cell, all.x = TRUE)
cells[, estimate := treated_change - control_change]
stopifnot(nrow(cells) == nrow(scope) * nrow(windows), all(cells$support == is.finite(cells$estimate)),
          all(cells$pre_support == is.finite(cells$placebo)))

# Una celda pesa por sus tratados observados, no por el número de controles ni la población.
# La eliminación sucesiva de cada estado es un diagnóstico de concentración, no un IC.
summarize_scope <- function(id, min_g) {
  all <- cells[cohort >= min_g]
  use <- all[support == TRUE]
  pre <- all[pre_support == TRUE]
  main <- use[, {
    state_total <- tapply(estimate * n_treated, cve_ent, sum)
    state_n <- tapply(n_treated, cve_ent, sum)
    leave_state <- if (length(state_n) > 1L) (sum(state_total) - state_total) / (sum(state_n) - state_n) else NA_real_
    .(n_cells = .N, n_states = uniqueN(cve_ent), n_cohorts = uniqueN(cohort),
      n_treated = sum(n_treated), n_control_cell_uses = sum(n_control),
      n_treated_2016 = sum(n_treated[cohort == 2016L]), estimate = weighted.mean(estimate, n_treated),
      min_omit_state = min(leave_state), max_omit_state = max(leave_state))
  }, by = horizon]
  treated <- members[cohort >= min_g & support & observed & role == "treated"]
  controls <- members[cohort >= min_g & support & observed & role == "control",
                      .(n_unique_controls = uniqueN(cvegeo)), by = horizon]
  pre_summary <- pre[, .(n_placebo_cells = .N, n_treated_pre = sum(n_treated_pre),
    n_control_uses_pre = sum(n_control_pre), placebo = weighted.mean(placebo, n_treated_pre),
    estimate_on_placebo_sample = weighted.mean(estimate_on_placebo_sample, n_treated_pre)), by = horizon]
  main <- Reduce(function(x, y) merge(x, y, by = "horizon", all.x = TRUE),
    list(data.table(horizon = 0:4), main, controls, pre_summary,
      treated[, .(n_supplement_2016 = sum(supplement_2016), n_supplement_only_2016 = sum(supplement_only_2016)), by = horizon]))
  for (col in grep("^n_", names(main), value = TRUE)) set(main, which(is.na(main[[col]])), col, 0L)
  main[, scope := id]
  setcolorder(main, c("scope", "horizon"))
  main
}
summary <- rbind(summarize_scope("all_cohorts", 2016L), summarize_scope("post_2016_cohorts", 2017L))

# La comparación de composición fija parte de las claves que entran en h=4.
# El mismo grupo debe aportar los cinco contrastes y el placebo 2014–2015.
possible <- members[horizon == 4L & observed & support, .(cve_ent, cvegeo, role)]
stopifnot(!anyDuplicated(possible$cvegeo))
record <- merge(CJ(cvegeo = possible$cvegeo, year = 2014:2020), panel, by = c("cvegeo", "year"), all.x = TRUE)
coverage <- record[, .(missing_years = paste(year[!is.finite(security_pc)], collapse = ",")), by = cvegeo]
possible <- merge(possible, coverage, by = "cvegeo")
possible[, fixed_cohort_status := fifelse(nzchar(missing_years), paste0("missing_", missing_years), "included")]
possible[, has_both := all(c("treated", "control") %in% role[fixed_cohort_status == "included"]), by = cve_ent]
possible[!has_both & fixed_cohort_status == "included", fixed_cohort_status := "no_local_comparator"]
possible[, cohort := 2016L]
members[possible, on = .(cohort, cvegeo), fixed_cohort_status := i.fixed_cohort_status]
fixed_units <- members[fixed_cohort_status %chin% "included"]
stopifnot(all(fixed_units$observed_pre), all(fixed_units$support),
          all(fixed_units[, identical(sort(horizon), 0:4), by = cvegeo]$V1))
fixed_cells <- fixed_units[, .(n_treated = sum(role == "treated"), n_control = sum(role == "control"),
  estimate = mean(change[role == "treated"]) - mean(change[role == "control"]),
  placebo = mean(prechange[role == "treated"]) - mean(prechange[role == "control"])), by = .(cve_ent, horizon)]
fixed_cohort <- fixed_cells[, .(n_states = .N, n_unique_controls = sum(n_control),
  estimate = weighted.mean(estimate, n_treated), placebo = weighted.mean(placebo, n_treated),
  n_treated = sum(n_treated)), by = horizon][order(horizon)]
fixed_cohort[, `:=`(cohort = 2016L, estimate_on_placebo_sample = estimate,
  candidate_treated_h4 = possible[role == "treated", .N],
  candidate_controls_h4 = possible[role == "control", .N])]
stopifnot(identical(fixed_cohort$horizon, 0:4), uniqueN(fixed_cohort$n_treated) == 1L,
          uniqueN(fixed_cohort$n_unique_controls) == 1L, max(abs(diff(fixed_cohort$placebo))) < 1e-8)
setorder(cells, cohort, horizon, cve_ent)
setorder(members, cohort, horizon, cve_ent, cvegeo)

# Comprobar que una regresión LP con efectos fijos de celda y ponderación
# que iguala el peso total de las dos ramas reproduce la media de ATT de celda.
weighted <- members[support & observed]
weighted[, treat := as.integer(role == "treated")]
weighted[, w := fifelse(treat == 1L, 1, sum(treat) / sum(1L - treat)), by = by_cell]
weighted[, cell_fe := interaction(cve_ent, cohort, drop = TRUE)]
checks <- weighted[, .(regression = unname(coef(lm(change ~ treat + cell_fe, weights = w))["treat"])), by = horizon]
stopifnot(all(abs(checks[summary[scope == "all_cohorts"], on = "horizon", regression - i.estimate]) < 1e-8))

history <- history[, .(cve_ent, state_name, cvegeo, municipality, year, listed, assigned, principal_2016, supplement_2016)]
inputs <- data.table(path = substring(paths, nchar(root) + 2L),
  sha256 = vapply(paths, function(p) digest::digest(file = p, algo = "sha256"), character(1)))
for (name in c("history", "members", "cells", "summary", "fixed_cohort", "inputs")) {
  fwrite(get(name), file.path(out, paste0("entry_", name, ".csv")), na = "NA")
}
print(summary)
