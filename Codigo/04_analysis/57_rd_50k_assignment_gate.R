source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("data.table", "arrow", "tidyselect", "rdrobust", "rddensity"))
setup_processed_dirs()

# Treatment-only audit of the statutory 50,000-person screen for special routes.
# No fiscal, institutional, crime, or other post-assignment outcome is read.
# Every fixed bandwidth is retained; none is selected using a p-value.
# In 2020 the capital-city route has no explicit 50k population requirement.
# Zero observed recipients below 50k is therefore an observed contract, not a
# universal implication of every conceivable application of the 2020 rule.

cutoff_population <- 50000
fixed_bandwidths <- c(5000, 10000, 15000)
minimum_support_each_side <- 20L
input_path <- file.path(model_inputs_dir, "fortaseg_population_rd_rule_year_panel.parquet")
if (!file.exists(input_path)) {
  stop("Run 47_fuzzy_rd_population_gate.R to build the historical assignment input.", call. = FALSE)
}
required_columns <- c(
  "cvegeo", "rule_year", "population", "population_reference_year",
  "population_source_id", "amount_nominal", "received_fortaseg"
)
rule <- data.table::as.data.table(arrow::read_parquet(
  input_path, col_select = tidyselect::all_of(required_columns)
))
rule[, `:=`(
  cvegeo = std_cvegeo_from_any(cvegeo),
  rule_year = as.integer(rule_year),
  population_reference_year = as.integer(population_reference_year),
  population = as.numeric(population),
  amount_nominal = as.numeric(amount_nominal),
  received_fortaseg = as.integer(received_fortaseg)
)]
if (!setequal(unique(rule$rule_year), c(2019L, 2020L))) {
  stop("Expected exactly the 2019 and 2020 assignment cohorts.", call. = FALSE)
}
if (rule[, anyDuplicated(paste(rule_year, cvegeo))] > 0L ||
    rule[, anyNA(cvegeo) || any(!grepl("^[0-9]{5}$", cvegeo))]) {
  stop("Assignment cohort keys must be valid and unique.", call. = FALSE)
}
if (rule[, any(!is.finite(population) | population <= 0) ||
         any(!is.finite(amount_nominal) | amount_nominal < 0) ||
         anyNA(received_fortaseg) || any(!received_fortaseg %in% c(0L, 1L))]) {
  stop("Invalid population, allocation, or recipient status.", call. = FALSE)
}
if (rule[, any(received_fortaseg != as.integer(amount_nominal > 0))]) {
  stop("Recipient status does not match positive observed allocation.", call. = FALSE)
}

expected <- data.table::data.table(
  rule_year = c(2019L, 2020L),
  expected_population_reference_year = c(2018L, 2019L),
  expected_source_id = c(
    "CONAPO_municipal_2010_2030_archived_2013",
    "CONAPO_municipal_2015_2030_files_2019_08_23"
  ),
  expected_universe = 2457L,
  expected_recipients = c(252L, 286L)
)
contracts <- rule[, .(
  universe_municipalities = .N,
  population_reference_year = unique(population_reference_year),
  population_source_id = unique(population_source_id),
  recipients_total = sum(received_fortaseg),
  municipalities_below_50k = sum(population < cutoff_population),
  municipalities_at_or_above_50k = sum(population >= cutoff_population),
  recipients_below_50k = sum(received_fortaseg[population < cutoff_population]),
  recipients_50k_to_under_100k = sum(received_fortaseg[
    population >= cutoff_population & population < 100000
  ]),
  municipalities_exactly_50k = sum(population == cutoff_population)
), by = rule_year]
contracts <- merge(contracts, expected, by = "rule_year", all.x = TRUE)
contracts[, contract_pass :=
  universe_municipalities == expected_universe &
  recipients_total == expected_recipients & recipients_below_50k == 0L &
  population_reference_year == expected_population_reference_year &
  population_source_id == expected_source_id
]
if (nrow(contracts) != 2L || anyNA(contracts$contract_pass) || !all(contracts$contract_pass)) {
  stop("Historical assignment contracts failed.", call. = FALSE)
}
contracts[, legal_interpretation := data.table::fifelse(
  rule_year == 2019L,
  "All published routes require at least 50k; crossing 50k alone does not guarantee eligibility.",
  "Special routes require at least 50k except capital-city selection; zero receipt below 50k is observed."
)]

rule[, `:=`(
  running_population_50k = population - cutoff_population,
  above_50k = as.integer(population >= cutoff_population),
  # Units: one unit equals 100 current-year nominal pesos per inhabitant.
  # This is allocated/convened funding, not observed payment or execution.
  allocation_100_nominal_pesos_pc = amount_nominal / population / 100
)]
data.table::setorder(rule, rule_year, running_population_50k, cvegeo)

support <- data.table::rbindlist(lapply(fixed_bandwidths, function(h) {
  x <- rule[abs(running_population_50k) < h]
  out <- x[, .(
    municipalities = .N,
    unique_municipalities = uniqueN(cvegeo),
    unique_population_scores = uniqueN(population),
    recipients = sum(received_fortaseg),
    nonrecipients = sum(received_fortaseg == 0L),
    recipient_share = mean(received_fortaseg),
    mean_allocation_100_nominal_pesos_pc = mean(allocation_100_nominal_pesos_pc),
    mean_allocation_nominal = mean(amount_nominal),
    population_min = min(population),
    population_max = max(population),
    nearest_distance_from_cutoff = min(abs(running_population_50k)),
    nearest_recipient_distance = if (any(received_fortaseg == 1L)) {
      min(abs(running_population_50k[received_fortaseg == 1L]))
    } else NA_real_
  ), by = .(rule_year, side = data.table::fifelse(above_50k == 1L, "right", "left"))]
  out[, `:=`(
    bandwidth = h,
    bias_bandwidth = 1.5 * h,
    support_definition = "abs(population - 50000) < h; positive triangular kernel weights"
  )]
  out[]
}), fill = TRUE)
data.table::setorder(support, rule_year, bandwidth, side)
if (nrow(support) != 12L || support[, any(municipalities != unique_municipalities)]) {
  stop("Fixed-window support table failed its row/key contract.", call. = FALSE)
}

treatment_metadata <- data.table::data.table(
  treatment_measure = c("received_fortaseg", "allocation_100_nominal_pesos_pc"),
  unit = c("recipient probability (0 to 1)", "100 nominal current-year pesos per inhabitant")
)

estimate_first_stage <- function(year_value, treatment_value, h) {
  x <- rule[rule_year == year_value]
  # Warnings are retained and remain visible; no warning is suppressed.
  warnings_seen <- character()
  fit <- tryCatch(withCallingHandlers(
    rdrobust::rdrobust(
      y = x[[treatment_value]], x = x$running_population_50k,
      c = 0, p = 1, q = 2, h = c(h, h), b = c(1.5 * h, 1.5 * h),
      kernel = "triangular", vce = "nn", masspoints = "adjust"
    ),
    warning = function(w) warnings_seen <<- c(warnings_seen, conditionMessage(w))
  ), error = function(e) e)
  base <- data.table::data.table(
    rule_year = year_value, population_cutoff = cutoff_population,
    treatment_measure = treatment_value,
    unit = treatment_metadata[treatment_measure == treatment_value, unit],
    bandwidth = h, bias_bandwidth = 1.5 * h,
    polynomial_order = 1L, bias_polynomial_order = 2L,
    kernel = "triangular", vce = "nn", masspoints = "adjust",
    warning_message = paste(unique(warnings_seen), collapse = "; "),
    rdrobust_version = as.character(utils::packageVersion("rdrobust")),
    input_md5 = unname(tools::md5sum(input_path))
  )
  if (inherits(fit, "error")) {
    base[, `:=`(status = "estimation_error", error_message = conditionMessage(fit))]
    return(base)
  }
  base[, `:=`(
    status = "ok", error_message = NA_character_,
    estimate_conventional = as.numeric(fit$coef[1, 1]),
    estimate_bias_corrected = as.numeric(fit$coef[2, 1]),
    std_error_robust = as.numeric(fit$se[3, 1]),
    p_value_robust = as.numeric(fit$pv[3, 1]),
    conf_low_robust = as.numeric(fit$ci[3, 1]),
    conf_high_robust = as.numeric(fit$ci[3, 2]),
    effective_left = as.integer(fit$N_h[1]),
    effective_right = as.integer(fit$N_h[2]),
    bias_effective_left = as.integer(fit$N_b[1]),
    bias_effective_right = as.integer(fit$N_b[2])
  )]
  base[, `:=`(
    robust_z_squared = (estimate_bias_corrected / std_error_robust)^2,
    positive_jump_ci_excludes_zero = conf_low_robust > 0,
    weak_or_unresolved_first_stage = conf_low_robust <= 0 & conf_high_robust >= 0,
    probability_estimate_outside_feasible_range =
      treatment_value == "received_fortaseg" &
      (estimate_bias_corrected < 0 | estimate_bias_corrected > 1)
  )]
  base[]
}

first_stages <- data.table::rbindlist(lapply(c(2019L, 2020L), function(y) {
  data.table::rbindlist(lapply(treatment_metadata$treatment_measure, function(treatment) {
    data.table::rbindlist(lapply(fixed_bandwidths, function(h) {
      estimate_first_stage(y, treatment, h)
    }), fill = TRUE)
  }), fill = TRUE)
}), fill = TRUE)
if (nrow(first_stages) != 12L || first_stages[, anyDuplicated(
  paste(rule_year, treatment_measure, bandwidth)
)] > 0L) {
  stop("First-stage specification grid is incomplete or duplicated.", call. = FALSE)
}
support_wide <- data.table::dcast(
  support, rule_year + bandwidth ~ side,
  value.var = c("municipalities", "unique_population_scores", "recipients", "recipient_share")
)
first_stages <- merge(first_stages, support_wide, by = c("rule_year", "bandwidth"), all.x = TRUE)
first_stages[, support_at_least_20_each_side :=
  municipalities_left >= minimum_support_each_side &
  municipalities_right >= minimum_support_each_side &
  unique_population_scores_left >= minimum_support_each_side &
  unique_population_scores_right >= minimum_support_each_side
]
data.table::setorder(first_stages, rule_year, treatment_measure, bandwidth)

density <- data.table::rbindlist(lapply(c(2019L, 2020L), function(y) {
  x <- rule[rule_year == y]
  fit <- rddensity::rddensity(x$running_population_50k, c = 0)
  data.table::data.table(
    rule_year = y, population_cutoff = cutoff_population,
    bandwidth_selection = "rddensity default comb, treatment-blind",
    observations = fit$N["full"],
    effective_left = fit$N["eff_left"], effective_right = fit$N["eff_right"],
    bandwidth_left = fit$h["left"], bandwidth_right = fit$h["right"],
    density_difference = fit$hat$diff,
    test_statistic_jackknife = fit$test$t_jk, p_value_jackknife = fit$test$p_jk,
    rddensity_version = as.character(utils::packageVersion("rddensity")),
    interpretation = paste(
      "Separate density diagnostic; a null result does not establish local randomization,",
      "exclusion, or suitability of the outcome design."
    )
  )
}), fill = TRUE)

gate_summary <- data.table::rbindlist(lapply(c(2019L, 2020L), function(y) {
  x <- first_stages[rule_year == y & treatment_measure == "received_fortaseg"]
  data.table::data.table(
    rule_year = y,
    scope = "treatment_assignment_only; no post-assignment outcomes",
    fixed_bandwidths = paste(fixed_bandwidths, collapse = ";"),
    prespecified_windows = length(fixed_bandwidths),
    estimable_windows = sum(x$status == "ok"),
    windows_with_support_at_least_20_each_side = sum(x$support_at_least_20_each_side),
    windows_with_positive_receipt_jump_ci_excluding_zero = sum(
      x$positive_jump_ci_excludes_zero, na.rm = TRUE
    ),
    windows_with_weak_or_unresolved_receipt_first_stage = sum(
      x$weak_or_unresolved_first_stage, na.rm = TRUE
    ),
    all_receipt_point_estimates_positive = all(x$status == "ok") &&
      all(x$estimate_bias_corrected > 0),
    assignment_diagnostic_status = "reported_without_bandwidth_selection",
    causal_identification_status = "not_established",
    primary_reporting_rule = paste(
      "The 50k screen is necessary for several special routes but is not sufficient for receipt.",
      "A treatment-only audit cannot establish continuity/exclusion or isolate the 2021 withdrawal.",
      "Intervals including zero leave weak-instrument concerns unresolved; robust z-squared is",
      "a descriptive strength statistic, not a calibrated weak-IV F test.",
      "No outcome analysis is authorized by this diagnostic status alone."
    )
  )
}), fill = TRUE)

write_tabular(first_stages, "models/rd_50k_assignment_gate")
write_tabular(support, "models/rd_50k_assignment_gate_support")
write_tabular(contracts, "models/rd_50k_assignment_gate_contracts")
write_tabular(density, "models/rd_50k_assignment_gate_density")
write_tabular(gate_summary, "models/rd_50k_assignment_gate_status")
write_tabular(rule[abs(running_population_50k) < 1.5 * max(fixed_bandwidths)],
              "models/rd_50k_assignment_gate_sample")

# Numerical checks cover the estimand, scaling, and the treatment-only grid.
if (first_stages[status == "ok", any(
  !is.finite(estimate_bias_corrected) | !is.finite(std_error_robust) |
  std_error_robust <= 0 | conf_low_robust > conf_high_robust |
  p_value_robust < 0 | p_value_robust > 1
)]) stop("Invalid numerical first-stage output.", call. = FALSE)
if (first_stages[status == "ok", any(
  abs(conf_low_robust - (estimate_bias_corrected - qnorm(0.975) * std_error_robust)) > 1e-8 |
  abs(conf_high_robust - (estimate_bias_corrected + qnorm(0.975) * std_error_robust)) > 1e-8
)]) stop("RBC interval/estimate mismatch.", call. = FALSE)
if (support[side == "left", any(recipients != 0L)] ||
    max(first_stages$bias_bandwidth) >= 100000 - cutoff_population) {
  stop("The 50k audit violates its treatment or isolated-window contract.", call. = FALSE)
}
if (first_stages[status == "ok", any(abs(
  p_value_robust - 2 * pnorm(-abs(estimate_bias_corrected / std_error_robust))
) > 1e-10)]) stop("RBC p-value/estimate mismatch.", call. = FALSE)

format_number <- function(x, digits = 3L) {
  ifelse(is.na(x), "NA", formatC(x, format = "f", digits = digits))
}
report_rows <- first_stages[, sprintf(
  "| %d | %s | %d | %s | [%s, %s] | %s | %d / %d | %d / %d |",
  rule_year,
  ifelse(treatment_measure == "received_fortaseg", "Recepción", "Asignación / 100 pesos pc"),
  bandwidth, format_number(estimate_bias_corrected),
  format_number(conf_low_robust), format_number(conf_high_robust),
  format_number(p_value_robust), municipalities_left, municipalities_right,
  recipients_left, recipients_right
)]
summary_text <- if (all(first_stages$status == "ok") &&
                    all(first_stages$weak_or_unresolved_first_stage)) {
  paste(
    "Las 12 estimaciones conservadas tienen intervalos robustos de 95% que incluyen cero.",
    "El soporte de municipios supera 20 por lado en las seis ventanas, pero hay pocos",
    "receptores cerca del corte. Esta auditoría no acredita una primera etapa local",
    "suficientemente precisa para usar el umbral como alternativa sólida de identificación."
  )
} else {
  paste(
    "Se conservan las 12 especificaciones sin seleccionar anchos por valores p.",
    "La precisión de la primera etapa se documenta individualmente en la tabla;",
    "su significancia no demuestra por sí sola identificación causal."
  )
}
report <- c(
  "# Auditoría de asignación alrededor de 50 mil habitantes",
  "",
  "Documento generado por `Codigo/04_analysis/57_rd_50k_assignment_gate.R`. Fecha de especificación: 9 de septiembre de 2026.",
  "",
  summary_text,
  "",
  "## Especificación y datos",
  "",
  paste(
    "Se usa exclusivamente `Datos/model_inputs/fortaseg_population_rd_rule_year_panel.parquet`,",
    "con las poblaciones históricas de las reglas de 2019 y 2020. La variable de asignación",
    "es población menos 50,000. Se estiman recepción y asignación nominal por habitante",
    "dividida entre 100: una unidad equivale a 100 pesos nominales del ejercicio por habitante.",
    "Asignación no equivale a pago ni ejecución. No se leen resultados fiscales, institucionales o delictivos."
  ),
  "",
  paste(
    "Todos los anchos fijados son 5,000, 10,000 y 15,000 habitantes, con ancho para corregir",
    "sesgo igual a 1.5 veces el ancho de estimación. Se usa `rdrobust` con p=1, q=2,",
    "kernel triangular, inferencia robusta corregida por sesgo, varianza NN y ajuste de",
    "puntos de masa. Se conservan los 12 resultados; no se elige una ventana por significancia."
  ),
  "",
  "## Primera etapa y composición",
  "",
  "Recepción se expresa como probabilidad (0 a 1). La tabla reporta estimaciones sin truncarlas al soporte teórico.",
  "",
  "| Regla | Medida | h | Salto RBC | IC robusto 95% | p robusto | Municipios izq. / der. | Receptores izq. / der. |",
  "|---|---|---:|---:|---|---:|---|---|",
  report_rows,
  "",
  paste(
    "El conteo usa pesos triangulares positivos, es decir, distancia absoluta menor a h.",
    "Los CSV de soporte conservan también puntajes únicos, proporción de receptores,",
    "población mínima/máxima y distancia al receptor más cercano. El archivo de muestra",
    "incluye además el soporte para corrección de sesgo hasta 22,500 habitantes del corte."
  ),
  "",
  "## Densidad y alcance institucional",
  "",
  sprintf(
    "La prueba de densidad separada, con selección automática de ancho de `rddensity`, arroja p=%s para 2019 y p=%s para 2020.",
    format_number(density[rule_year == 2019L, p_value_jackknife]),
    format_number(density[rule_year == 2020L, p_value_jackknife])
  ),
  paste(
    "No rechazar continuidad de densidad no prueba aleatoriedad local, balance ni exclusión.",
    "El estadístico z robusto al cuadrado de las primeras etapas se guarda como diagnóstico",
    "descriptivo; no es un test F calibrado de instrumentos débiles."
  ),
  "",
  paste(
    "El corte de 50 mil es una condición de varias rutas especiales, no garantía de elegibilidad",
    "al superarlo. En 2020 capitalidad no lleva un mínimo poblacional explícito.",
    "Se verifica que no hay receptores observados bajo 50 mil en ambas cohortes;",
    "esto último es un contrato empírico para 2020. Véase",
    "[la auditoría institucional](rd_institutional_audit_2026_09_09.md) y sus fuentes DOF."
  ),
  "",
  paste(
    "La identificación causal queda sin establecer: faltan continuidad de resultados",
    "potenciales, exclusión y justificación del contrafactual del retiro de 2021.",
    "Este diagnóstico no estima efectos posteriores ni implica una continuación automática",
    "hacia regresiones de resultados."
  ),
  "",
  "## Reproducción",
  "",
  "```bash",
  "Rscript Codigo/04_analysis/57_rd_50k_assignment_gate.R",
  "```",
  "",
  paste0("MD5 del insumo: `", unname(tools::md5sum(input_path)), "`."),
  sprintf(
    "Versiones: R %s; rdrobust %s; rddensity %s. Los contratos internos verifican universo, vintages, unicidad, selección observada, cuadrícula completa e identidad numérica entre estimación, error estándar, intervalo y valor p.",
    getRversion(), utils::packageVersion("rdrobust"), utils::packageVersion("rddensity")
  ),
  "",
  "Salidas CSV y Parquet: `Datos/processed/models/rd_50k_assignment_gate*`."
)
writeLines(report, file.path(root, "Datos", "metadata", "rd_50k_assignment_gate.md"), useBytes = TRUE)
message("50k treatment-only audit completed; causal identification remains not established.")
print(first_stages[, .(
  rule_year, treatment_measure, bandwidth, status,
  estimate_bias_corrected, conf_low_robust, conf_high_robust, p_value_robust,
  municipalities_left, municipalities_right, recipients_left, recipients_right
)])
