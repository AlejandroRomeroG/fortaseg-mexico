# Ejecutar desde la raíz con los insumos de archivo restaurados (docs/DATOS.md).
# Contrasta 105 y 106 con el padrón, el Anexo A y las fuentes de resultados.
library(data.table)
setDTthreads(1L)
out <- file.path("output", "paper_tigers")
processed <- file.path("Datos", "processed")
check <- function(condition, what) {
  if (!isTRUE(condition)) stop("Falló la comprobación: ", what, call. = FALSE)
}
close_to <- function(x, y, atol = 1e-7) {
  length(x) == length(y) && identical(is.na(x), is.na(y)) &&
    all(abs(x - y) <= atol + 1e-12 * abs(y), na.rm = TRUE)
}
read_output <- function(name) fread(file.path(out, paste0(name, ".csv")))
read_geo <- function(path, ...) fread(path, colClasses = c(cvegeo = "character"), ...)
check_keys <- function(tab, keys) check(!anyDuplicated(tab, by = keys), paste("llaves", paste(keys, collapse = ", ")))

# Reconstruir la regla histórica con censo fijo y asignaciones anteriores a la
# auditoría de Jonuta. El ejercicio de alta cobertura usó el padrón original.
census <- read_geo(file.path(processed, "crosswalks", "municipalities_2020_inegi.csv"),
                   select = c("cvegeo", "state_name", "pop_2020"))
alloc <- read_geo(file.path(processed, "fortaseg", "fortaseg_allocations_municipality_year.csv"),
                  select = c("cvegeo", "year", "amount_nominal"))
check_keys(census, "cvegeo")
positive <- unique(alloc[amount_nominal > 0 & year %in% 2016:2020, .(cvegeo, year)])
den <- census[pop_2020 > 0, .(municipalities = .N, label = unique(state_name)), by = .(state = substr(cvegeo, 1, 2))]
num <- positive[, .(allocated = .N), by = .(state = substr(cvegeo, 1, 2))]
selected <- merge(num, den, by = "state")[allocated / (5 * municipalities) > .35]
check(setequal(selected$state, c("02","03","06","09","11","23","25","27")), "selección censal de ocho entidades")

# Leer la hoja original con readxl. Recuperar la clave del último encabezado
# municipal y clasificar las partidas por su nombre completo, sin usar el
# catálogo procesado ni los resultados del script 105.
book <- file.path("Datos", "raw", "fortaseg", "AnexoACifrasdetalladasFORTASEG2020.xlsx")
annex <- as.data.table(readxl::read_excel(book, sheet = 1L, range = readxl::cell_cols("B:K"),
                                         col_types = c(rep("text", 5), rep("numeric", 5))))
check(identical(names(annex)[5], "Subprograma"), "columna de subprograma de Anexo A")
setnames(annex, c("id", "state_label", "municipality", "program", "subprogram",
                  "convenido", "modificado", "comprometido", "devengado", "pagado"))
id <- gsub("[[:space:]]", "", as.character(annex$id))
first <- which(grepl("^[0-9]{5}$", id))
idx <- findInterval(seq_len(nrow(annex)), first)
territory <- c(NA_character_, id[first])[idx + 1L]
annex[, cvegeo := territory]
annex <- annex[!is.na(subprogram) & nzchar(trimws(subprogram))]
check(all(grepl("^[0-9]{5}$", annex$cvegeo)), "claves beneficiadas del Anexo A")
check_keys(annex, c("cvegeo", "subprogram"))
annex[, state := substr(cvegeo, 1, 2)]
audit <- read_output("allocation_audit_2020")
check_keys(audit, c("grupo", "jurisdiccion", "etapa"))
check(nrow(audit) == 30L && all(audit$anio == 2020L) &&
        setequal(audit$etapa, c("convenido", "modificado", "pagado")), "universos y etapas fiscales")
labels <- c("Equipamiento de las Instituciones de Seguridad Pública",
            "Infraestructura de las Instituciones de Seguridad Pública")
for (i in seq_len(nrow(audit))) {
  row <- audit[i]
  subgroup <- switch(row$grupo, nacional = unique(annex$state), alta_cobertura = selected$state,
                     entidad_de_alta_cobertura = selected$state[selected$label == row$jurisdiccion])
  block <- annex[state %in% subgroup]
  money <- block[[row$etapa]]
  check(nrow(block) > 0L && all(is.finite(money)) && all(labels %in% block$subprogram),
        paste("lectura original", row$jurisdiccion, row$etapa))
  eq <- sum(money[block$subprogram == labels[1]])
  infra <- sum(money[block$subprogram == labels[2]])
  targets <- c(eq, infra, eq + infra, sum(money), 100 * (eq + infra) / sum(money))
  check(close_to(as.numeric(row[, .(equipamiento_mxn, infraestructura_mxn, equipo_infraestructura_mxn,
                                     total_mxn, porcentaje)]), targets),
        paste("pesos y proporción", row$jurisdiccion, row$etapa))
  count <- unique(block[, .(cvegeo, state)])
  check(all(c(row$receptores, row$entidades, row$alcaldias_cdmx, row$municipios) ==
              c(nrow(count), uniqueN(count$state), sum(count$state == "09"), sum(count$state != "09"))),
        paste("universo del Anexo A", row$jurisdiccion))
}
check(audit[grupo == "alta_cobertura" & etapa == "convenido",
            round(porcentaje) == 63L & receptores == 67L & alcaldias_cdmx == 16L] &&
        audit[grupo == "nacional" & etapa == "convenido", round(porcentaje, 2L) == 58.63],
      "63% territorial y referencia nacional")

# Incorporar la evidencia documental Tabasco sólo para la historia municipal.
positive <- positive[substr(cvegeo, 1, 2) %in% selected$state]
doc <- read_geo("output/tabasco_2022_2026_11_28/donor_roster_audit.csv")
tab <- doc[documentary_listed == TRUE, .(cvegeo, year)]
change <- fsetdiff(tab, positive[startsWith(cvegeo, "27")])
check(nrow(change) == 1L && change$cvegeo == "27011" && change$year == 2018L &&
        nrow(fsetdiff(positive[startsWith(cvegeo, "27")], tab)) == 0L, "corrección documental de Jonuta")
history <- rbind(positive[!startsWith(cvegeo, "27")], tab)
cohort <- history[, .(entry = min(year), active = 2020L %in% year), by = cvegeo][order(cvegeo)]
check(identical(as.integer(table(cohort$entry)), c(79L, 3L, 6L)) &&
        identical(sort(unique(cohort$entry)), 2016:2018) && nrow(cohort) == 88L, "cohortes 2016–2018")

# Recalcular las tasas en matrices municipio por año. Mortalidad usa el archivo
# por ocurrencia. Para SESNSP verificar los meses con el total de delitos, al
# margen de la bandera guardada, e incluir 2015–2016 en la prueba.
fiscal <- read_geo("Datos/model_inputs/fiscal_adjustment_panel.csv",
  select = c("cvegeo","year","population","population_source","total_revenue_real_2020",
             "fortaseg_amount_nominal_real_2020","fortaseg_2020_loss_revenue_pre_covid_pct",
             "security_public_broad_expenditure_real_2020_pc"))
mort <- read_geo(file.path(processed, "inegi_mortality", "homicides_by_occurrence_municipality_year.csv"),
                 select = c("cvegeo", "year", "homicide_deaths"))
months <- as.data.table(arrow::read_parquet(
  file.path(processed, "sesnsp_crime", "sesnsp_selected_outcomes_municipality_month.parquet"),
  col_select = c("cvegeo","year","month","total_reported_crimes","reporting_blackout","homicide_doloso")))
months[, cvegeo := sprintf("%05d", as.integer(cvegeo))]
check(all(months[year %in% 2015:2016, reporting_blackout == (total_reported_crimes == 0)]) &&
        all(months[year %in% 2015:2016, .(n = sum(total_reported_crimes == 0)), by = year]$n > 0L),
      "apagones definidos por conteo de todos los delitos, incluso en 2015–2016")
months <- months[cvegeo %chin% cohort$cvegeo & year %in% 2015:2024]
check_keys(months, c("cvegeo","year","month"))
cases <- months[, .(value = if (identical(sort(month), 1:12) && all(total_reported_crimes > 0) &&
                                all(is.finite(homicide_doloso))) sum(homicide_doloso) else NA_real_),
                by = .(cvegeo, year)]
frame <- fiscal[cvegeo %chin% cohort$cvegeo & year %in% 2015:2024]
check_keys(frame, c("cvegeo", "year"))
check(nrow(frame) == nrow(cohort) * 10L && all(frame$population_source == "conapo_projection") &&
        all(frame$population > 0), "población anual y panel balanceado")
frame[, inegi := 0]
frame[mort, on = .(cvegeo, year), inegi := 1e5 * i.homicide_deaths / population]
frame[cases, on = .(cvegeo, year), sesnsp := 1e5 * i.value / population]
setnames(frame, "security_public_broad_expenditure_real_2020_pc", "spending")
net <- frame[year %in% 2017:2019 & is.finite(total_revenue_real_2020),
             .(prior = sum(pmax(total_revenue_real_2020 - fcoalesce(fortaseg_amount_nominal_real_2020, 0), 0)) / .N,
               observed_years = .N), by = cvegeo]
active <- frame[year == 2020L & cvegeo %chin% cohort[active == TRUE, cvegeo],
                .(cvegeo, reference = fortaseg_2020_loss_revenue_pre_covid_pct,
                  allocation = fortaseg_amount_nominal_real_2020)]
active[net, on = "cvegeo", reliance := 100 * allocation / i.prior]
check(all(active$allocation > 0) && close_to(active$reference, active$reliance) &&
        all(net[cvegeo %chin% active$cvegeo, observed_years] == 3L), "dependencia de ingresos previos")
cutoff <- median(active$reliance, na.rm = TRUE)
check(close_to(cutoff, 1.36502954696473) && sum(is.finite(active$reliance)) == 51L &&
        setequal(active[is.na(reliance), cvegeo], cohort[startsWith(cvegeo, "09"), cvegeo]),
      "mediana previa, 51 comparables y 16 alcaldías sin denominador")

paths <- read_output("annual_paths")
tr <- read_output("transitions")
state <- fread(file.path(out, "sample_by_state.csv"), colClasses = c(cve_ent = "character"))
check_keys(paths, c("phase","group","outcome","period"))
check_keys(tr, c("contrast","group","outcome"))
check_keys(state, c("phase","group","cve_ent"))
check(nrow(paths) == 57L && nrow(tr) == 12L &&
        all(paths$phase == ifelse(paths$group == "first_assignment", "entry", "withdrawal")),
      "número completo de celdas y fase correspondiente")
allocations <- cohort[, .(phase = "entry", group = "first_assignment", cvegeo, anchor = entry)]
active[, band := fifelse(is.na(reliance), "missing_revenue", fifelse(reliance <= cutoff, "lower", "higher"))]
allocations <- rbind(allocations, active[, .(phase = "withdrawal", group = band, cvegeo, anchor = 0L)])
allocations[, cve_ent := substr(cvegeo, 1, 2)]
check(setequal(unique(allocations$group), unique(state$group)), "grupos declarados")
units <- merge(frame[, .(cvegeo, year, inegi, sesnsp, spending)], allocations,
               by = "cvegeo", allow.cartesian = TRUE)
units[, period := year - anchor]
units <- units[(phase == "entry" & period %in% -1:1) | (phase == "withdrawal" & period %in% 2017:2024)]
samples <- units[, .(paired_homicide = group[1] != "missing_revenue" && all(complete.cases(inegi, sesnsp)),
                     spending = group[1] != "missing_revenue" && all(is.finite(spending))),
                 by = .(phase, group, cve_ent, cvegeo)]
counts <- samples[, .(municipalities = .N, paired_homicide = sum(paired_homicide), spending = sum(spending)),
                  by = .(phase,group,cve_ent)]
check(fsetequal(counts, state), "cada denominador estatal y cobertura de CDMX")
table_lines <- readLines("LaTeX/tables/homicide_transitions.tex", encoding = "UTF-8")
for (g in c("first_assignment", "lower", "higher")) {
  periods <- if (g == "first_assignment") -1:1 else 2017:2024
  for (outcome_id in c("inegi","sesnsp","spending")) {
    pool <- samples[group == g]
    use <- if (outcome_id == "spending") pool$spending else pool$paired_homicide
    tab <- units[group == g & cvegeo %chin% pool$cvegeo[use], .(cvegeo, period, observed = get(outcome_id))]
    wide <- dcast(tab, cvegeo ~ period, value.var = "observed")
    m <- as.matrix(wide[, as.character(periods), with = FALSE])
    check(all(is.finite(m)), paste("panel balanceado", g, outcome_id))
    published <- paths[group == g & outcome == outcome_id][order(period)]
    check(identical(published$period, periods) && all(published$n == nrow(m)) &&
            close_to(published$mean, unname(colMeans(m))), paste("trayectoria", g, outcome_id))
    refs <- if (g == "first_assignment") list(entry_year = 0L, following_year = 1L) else list(withdrawal = 2021:2022)
    for (contrast_id in names(refs)) {
      pre <- if (contrast_id == "withdrawal") 2019:2020 else -1L
      weight <- as.numeric(periods %in% refs[[contrast_id]]) / length(refs[[contrast_id]]) -
                as.numeric(periods %in% pre) / length(pre)
      row <- tr[contrast == contrast_id & group == g & outcome == outcome_id]
      check(nrow(row) == 1L && row$n == nrow(m) && close_to(row$change, mean(m %*% weight)) &&
              close_to(row$before, mean(m[, as.character(pre), drop = FALSE])) &&
              close_to(row$after, mean(m[, as.character(refs[[contrast_id]]), drop = FALSE])) &&
              close_to(row$cutoff_reliance_pct, if (contrast_id == "withdrawal") cutoff else NA_real_),
            paste("contraste independiente", contrast_id, g, outcome_id))
    }
  }
}
line_key <- data.table(label = c("First assignment year", "Year after first assignment",
                                 "Withdrawal, lower reliance", "Withdrawal, higher reliance"),
                       contrast = c("entry_year", "following_year", "withdrawal", "withdrawal"),
                       group = c("first_assignment","first_assignment","lower","higher"))
check(sum(grepl(" & [+-][0-9]", table_lines)) == nrow(line_key), "número de filas LaTeX")
for (i in seq_len(nrow(line_key))) {
  key <- line_key[i]
  line <- table_lines[startsWith(table_lines, paste0(key$label, " & "))]
  check(length(line) == 1L, key$label)
  check(endsWith(line, r"(\\)"), paste("terminador LaTeX", key$label))
  fields <- trimws(strsplit(substr(line, 1L, nchar(line) - 2L), "&", fixed = TRUE)[[1]])
  row <- tr[key, on = .(contrast, group), nomatch = 0]
  expected <- c(row[outcome == "inegi", round(change, 2)], row[outcome == "sesnsp", round(change, 2)],
                row[outcome == "inegi", n], row[outcome == "spending", round(change, 2)], row[outcome == "spending", n])
  check(length(fields) == 6L && close_to(as.numeric(fields[-1]), expected), paste("fila LaTeX", key$label))
}
message("Conferencia verificada: cobertura, Anexo A, cohortes, dependencia fiscal, muestras estatales, ",
        nrow(paths), " medias anuales, ", nrow(tr), " contrastes y ", nrow(line_key), " filas LaTeX.")
