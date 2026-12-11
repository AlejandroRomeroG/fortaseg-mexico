# Anexo A, FORTASEG 2020. Ejecutar desde la raíz con Rscript.
# La descripción de la conferencia dice «seven states and Mexico City» sin nombrarlos.
# Se aplica la regla de cobertura archivada en el ejercicio 93, anterior a este cálculo.
# Cada clave identifica el territorio beneficiado. La autoridad que ejerció el recurso
# pudo ser municipal o estatal, de manera directa o coordinada (IAED 2020, introducción).
source("Codigo/utils/00_helpers.R", encoding = "UTF-8")
load_required_packages(c("data.table", "readxl", "arrow", "stringi"))
source("Codigo/utils/fortaseg_state_coverage.R", encoding = "UTF-8")

fortaseg <- file.path(processed_dir, "fortaseg")
coverage <- sdid_state_coverage(
  file.path(processed_dir, "crosswalks", "municipalities_2020_inegi.parquet"),
  file.path(fortaseg, "fortaseg_allocations_municipality_year.parquet")
)
archived <- fread(file.path(root, "output", "high_coverage_sdid_2026_11_27", "coverage.csv"),
                  colClasses = c(cve_ent = "character"))
cols <- c("cve_ent", "allocated_municipality_years", "census_municipality_years", "selected")
stopifnot(identical(as.list(coverage[order(cve_ent), ..cols]), as.list(archived[order(cve_ent), ..cols])))
# Se conserva la regla original del script 93. La auditoría posterior de Jonuta
# añade una asignación en Tabasco en 2018 (67/85 frente a 66/85) y deja a la
# entidad por encima del umbral. La asignación de este anexo corresponde a 2020.
cases <- coverage[selected == TRUE]
stopifnot(nrow(cases) == 8L, "09" %in% cases$cve_ent)

# Hoja de avance financiero general. La última fila numérica contiene los totales
# nacionales y las columnas B:E agrupan visualmente las filas de cada territorio.
book <- file.path(raw_dir, "fortaseg", "AnexoACifrasdetalladasFORTASEG2020.xlsx")
sheet <- "1.- AvanceFinanGralyEspecífico"
raw <- as.data.table(readxl::read_excel(
  book, sheet = sheet, range = readxl::cell_cols("B:K"),
  col_types = c(rep("text", 5), rep("numeric", 5))
))
raw_headers <- c("clave", "entidad_federativa", "municipio_demarcacion_territorial",
                 "programa", "subprograma", "monto_convenido_a", "monto_modificado_b",
                 "monto_comprometido_c", "monto_devengado_d", "monto_pagado_e")
stopifnot(identical(clean_names(names(raw)), raw_headers))
money <- c("amount_convened", "amount_modified", "amount_committed", "amount_accrued", "amount_paid")
setnames(raw, c("cvegeo", "entidad", "territorio", "program", "subprogram", money))
total_row <- raw[is.na(subprogram) & is.finite(amount_convened), ..money]
x <- raw[!is.na(subprogram) & nzchar(trimws(subprogram))]
for (nm in c("cvegeo", "entidad", "territorio", "program")) set(x, j = nm, value = fill_down(x[[nm]]))
x[, cvegeo := gsub("[[:space:]]+", "", cvegeo)]
x[, cve_ent := substr(cvegeo, 1, 2)]

# Controlar llaves y faltantes antes de sumar. El Anexo A informa las cinco etapas
# por separado. Una celda de comprometido está vacía; se conserva al cotejar el
# detalle. Las tres etapas publicadas aquí tienen importes para todas sus partidas.
stopifnot(all(grepl("^[0-9]{5}$", x$cvegeo)), !anyDuplicated(x, by = c("cvegeo", "subprogram")),
          all(colSums(is.na(x[, ..money])) == c(0, 0, 1, 0, 0)),
          all(x[, .N, by = cvegeo]$N == uniqueN(x$subprogram)),
          nrow(total_row) == 1L, all(abs(colSums(x[, ..money], na.rm = TRUE) - unlist(total_row)) < .01))
keys <- c("cvegeo", "subprogram", "program")
detail <- fread(file.path(fortaseg, "fortaseg_2020_subprogram_detail.csv"),
                colClasses = c(cvegeo = "character"))
setorderv(x, keys)
setorderv(detail, keys)
stopifnot(identical(x[, ..keys], detail[, ..keys]),
          identical(is.na(as.matrix(x[, ..money])), is.na(as.matrix(detail[, ..money]))),
          all(abs(as.matrix(x[, ..money]) - as.matrix(detail[, ..money])) < .01, na.rm = TRUE))

# Numerador: las dos partidas del programa identificado en las hojas 4.1 y 4.2.
equipment <- "Equipamiento de las Instituciones de Seguridad Pública"
infrastructure <- "Infraestructura de las Instituciones de Seguridad Pública"
program4 <- "Equipamiento e Infraestructura de los Elementos Policiales y las Instituciones de Seguridad Pública."
stopifnot(setequal(x[program == program4, unique(subprogram)], c(equipment, infrastructure)),
          all(x[subprogram %in% c(equipment, infrastructure), program] == program4))
audit <- fread(file.path(fortaseg, "fortaseg_2020_program_financial_audit.csv"))
raw_by_program <- x[, lapply(.SD, sum, na.rm = TRUE), by = program, .SDcols = money][order(program)]
setorder(audit, program)
stopifnot(identical(raw_by_program$program, audit$program),
          all(abs(as.matrix(raw_by_program[, ..money]) - as.matrix(audit[, ..money])) < .01))

# Dos referencias con distinto alcance: informe nacional y jurisdicciones seleccionadas.
# El script 93 filtra territorios para sus estimaciones fiscales después de seleccionar los estados.
# Para el denominador presupuestal entran todos los receptores del Anexo A en cada entidad.
stages <- c(convenido = "amount_convened", modificado = "amount_modified", pagado = "amount_paid")
calculate <- function(data, group, label) {
  jurisdictions <- unique(data$cve_ent)
  geographic_coverage <- coverage[cve_ent %in% jurisdictions]
  rbindlist(lapply(names(stages), function(stage) {
    amount <- data[[stages[[stage]]]]
    eq <- sum(amount[data$subprogram == equipment])
    inf <- sum(amount[data$subprogram == infrastructure])
    total <- sum(amount)
    stopifnot(total > 0)
    data.table(anio = 2020L, grupo = group, jurisdiccion = label, etapa = stage,
               entidades = length(jurisdictions),
               municipio_anios_asignados_criterio_93 = sum(geographic_coverage$allocated_municipality_years),
               municipio_anios_censales_criterio_93 = sum(geographic_coverage$census_municipality_years),
               municipios = uniqueN(data[cve_ent != "09", cvegeo]),
               alcaldias_cdmx = uniqueN(data[cve_ent == "09", cvegeo]), receptores = uniqueN(data$cvegeo),
               equipamiento_mxn = eq, infraestructura_mxn = inf, equipo_infraestructura_mxn = eq + inf,
               total_mxn = total, porcentaje = 100 * (eq + inf) / total)
  }))
}
national <- calculate(x, "nacional", "México")
selected <- calculate(x[cve_ent %in% cases$cve_ent], "alta_cobertura", "Siete estados y Ciudad de México")
by_state <- rbindlist(lapply(cases[order(cve_ent), cve_ent], function(code) {
  d <- x[cve_ent == code]
  calculate(d, "entidad_de_alta_cobertura", cases[cve_ent == code, state_name])
}))
# IAED FORTASEG 2020, gráfico 1, p. 7 impresa: 58.63% y 2,299.3 millones
# convenidos a nivel nacional. El informe también consigna información pendiente
# al corte en nueve municipios; los nueve tienen importes convenidos en este anexo.
stopifnot(round(national[etapa == "convenido", porcentaje], 2) == 58.63,
          round(national[etapa == "convenido", equipo_infraestructura_mxn] / 1e6, 1) == 2299.3)
for (stage in names(stages)) {
  stopifnot(sum(by_state[etapa == stage, receptores]) == selected[etapa == stage, receptores],
            abs(sum(by_state[etapa == stage, total_mxn]) - selected[etapa == stage, total_mxn]) < .01,
            abs(sum(by_state[etapa == stage, equipo_infraestructura_mxn]) -
                  selected[etapa == stage, equipo_infraestructura_mxn]) < .01)
}
out <- file.path(root, "output", "paper_tigers")
ensure_dirs(out)
fwrite(rbindlist(list(selected, national, by_state)), file.path(out, "allocation_audit_2020.csv"))
