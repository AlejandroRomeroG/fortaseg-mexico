# Cobertura nacional de las fuentes dentro del panel municipio-año.
# Ejecutar desde la raíz. La cobertura del reporte fiscal requiere ingresos y egresos
# totales observados. La ventana EDR indica años de ocurrencia disponibles en el
# proyecto según el script 05; no mide cobertura municipal ni registros de cero muertes.
library(data.table)
setDTthreads(1L)

years <- 2015:2025
panel <- as.data.table(arrow::read_parquet(
  "Datos/model_inputs/fiscal_adjustment_panel.parquet",
  col_select = c("cvegeo", "year", "total_revenue", "total_expenditure",
                 "population", "population_source")
))[year %in% years]
monthly <- as.data.table(arrow::read_parquet(
  "Datos/processed/sesnsp_crime/sesnsp_selected_outcomes_municipality_month.parquet",
  col_select = c("cvegeo", "year", "month", "homicide_doloso",
                 "total_reported_crimes", "reporting_blackout")
))[year %in% years]

stopifnot(
  setequal(panel$year, years), setequal(monthly$year, years),
  all(grepl("^[0-9]{5}$", panel$cvegeo)), all(grepl("^[0-9]{5}$", monthly$cvegeo)),
  !anyDuplicated(panel, by = c("cvegeo", "year")),
  !anyDuplicated(monthly, by = c("cvegeo", "year", "month")),
  all(panel[, .N, by = cvegeo]$N == length(years)),
  monthly[!panel, on = .(cvegeo, year), .N] == 0L,
  all(monthly$month %in% 1:12),
  all(panel$population_source %chin% c("conapo_projection", "inegi_2020_fallback")),
  all(panel[!is.na(population), is.finite(population) & population > 0]),
  is.logical(monthly$reporting_blackout),
  identical(monthly$reporting_blackout, monthly$total_reported_crimes == 0),
  all(monthly[!is.na(homicide_doloso), is.finite(homicide_doloso) & homicide_doloso >= 0]),
  all(monthly[!is.na(total_reported_crimes),
              is.finite(total_reported_crimes) & total_reported_crimes >= 0])
)

panel_counts <- panel[, .(
  panel_units = .N,
  municipal_finance_observed = sum(is.finite(total_revenue) & is.finite(total_expenditure)),
  conapo_projected = sum(population_source == "conapo_projection" & is.finite(population) & population > 0)
), by = year]

# Mismo criterio de observación para homicidio doloso que el script 106.
# Cada fila de reported es una clave que figura en la fuente mensual; un mes con
# cero homicidios puede ser válido si el total registrado de delitos es positivo.
reported <- monthly[, .(
  complete = .N == 12L && all(is.finite(homicide_doloso)) && all(reporting_blackout %in% FALSE)
), by = .(year, cvegeo)]
sesnsp_counts <- reported[, .(sesnsp_reported = .N, sesnsp_complete = sum(complete)), by = year]

coverage <- merge(panel_counts, sesnsp_counts, by = "year")
coverage[, mortality_window := year <= 2024L]
setcolorder(coverage, c("year", "panel_units", "municipal_finance_observed", "mortality_window",
                        "sesnsp_reported", "sesnsp_complete", "conapo_projected"))
stopifnot(
  identical(coverage$year, years), !anyNA(coverage),
  all(coverage$sesnsp_complete <= coverage$sesnsp_reported),
  all(coverage$sesnsp_reported <= coverage$panel_units),
  all(coverage$municipal_finance_observed <= coverage$panel_units),
  all(coverage$conapo_projected <= coverage$panel_units)
)

out <- file.path("output", "paper_tigers")
dir.create(out, recursive = TRUE, showWarnings = FALSE)
fwrite(coverage, file.path(out, "national_source_coverage.csv"), logical01 = FALSE)
