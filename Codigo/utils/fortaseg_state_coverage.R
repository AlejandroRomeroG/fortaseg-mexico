# Cobertura de asignación 2016–2020 con la geografía censal de referencia.
sdid_state_coverage <- function(crosswalk_path, allocation_path) {
  geo <- data.table::as.data.table(arrow::read_parquet(crosswalk_path,
    col_select = c("cvegeo", "cve_ent", "state_name", "pop_2020")))
  geo <- geo[is.finite(pop_2020) & pop_2020 > 0]
  a <- data.table::as.data.table(arrow::read_parquet(allocation_path, col_select = c(
    "cvegeo", "year", "amount_nominal", "allocation_component")))
  a <- a[year %in% 2016:2020]
  stopifnot(!anyDuplicated(geo$cvegeo), all(is.finite(a$amount_nominal)),
            all(a$amount_nominal >= 0), all(a$cvegeo %in% geo$cvegeo))
  active <- a[, .(allocated = sum(as.numeric(amount_nominal)) > 0,
                  without_supplement = sum(as.numeric(amount_nominal)[
                    !allocation_component %in% "complement_pending_subsemun_2015"]) > 0),
              by = .(cvegeo, year)]
  calendar <- geo[, .(year = 2016:2020), by = .(cvegeo, cve_ent, state_name)]
  calendar <- merge(calendar, active, by = c("cvegeo", "year"), all.x = TRUE, sort = FALSE)
  result <- calendar[, .(census_municipalities = data.table::uniqueN(cvegeo),
    census_municipality_years = .N, allocated_municipality_years = sum(allocated %in% TRUE),
    allocated_without_2016_supplement = sum(without_supplement %in% TRUE)), by = .(cve_ent, state_name)]
  result[, census_share := allocated_municipality_years / census_municipality_years]
  result[, selected := census_share > .35]
  # Dentro de los ocho casos, la única clave censal que todavía no existía
  # al cierre de alguno de esos años es 02006 (San Quintín, decreto de 2020).
  # Puerto Morelos existía ya al cierre de 2016. Fuentes INEGI en la nota.
  period <- calendar[cve_ent %in% result[selected == TRUE, cve_ent] &
    (cvegeo != "02006" | year >= 2020L), .(period_municipality_years = .N,
      period_share = sum(allocated %in% TRUE) / .N), by = cve_ent]
  result <- merge(result, period, by = "cve_ent", all.x = TRUE, sort = TRUE)
  stopifnot(nrow(result) == 32L, !anyDuplicated(result$cve_ent),
            sum(result$allocated_municipality_years) == sum(active$allocated))
  result[]
}
