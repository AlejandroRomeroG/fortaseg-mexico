source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("data.table", "arrow", "stringi", "rddensity"))
setup_processed_dirs()
metadata_dir <- file.path(root, "Datos", "metadata")

# Treatment-only feasibility audit. The selection uses pre-assignment crime,
# geographic capital status and historical CONAPO population; never analyzes
# post-assignment outcomes. The raw file is filtered to 2017:2019 immediately.
# Six variants were fixed in rd_sharp_structural_gate_plan_2026_09_09.md before
# the candidate sample or its observed allocation was calculated.
prefix <- "rd_sharp_structural_gate_2026_09_09"
vintage_status <- "revised_crime_proxy_not_original_rule_vintage"
raw_path <- file.path(raw_dir, "sesnsp_crime/IDM_NM_dic25_incidencia_delictiva_municipal.csv")
population_path <- file.path(processed_dir, "conapo/population_municipality_year_rule_vintage_2015_2030.csv")
assignment_path <- file.path(processed_dir, "fortaseg/fortaseg_eligibility_reconstruction_municipality_year.csv")
geo_path <- file.path(processed_dir, "crosswalks/municipalities_2020_inegi.parquet")
plan_path <- file.path(metadata_dir, "rd_sharp_structural_gate_plan_2026_09_09.md")
rule_path <- file.path(raw_dir, "fortaseg/rd_research_2026_09_09/dof_rules/20260909T182851Z/2020_5584605_sidof_docFuente.extracted.txt")
stopifnot(all(file.exists(c(raw_path, population_path, assignment_path, geo_path, plan_path, rule_path))))
norm <- function(x) stringi::stri_trans_general(tolower(trimws(x)), "Latin-ASCII")
key5 <- function(x) sprintf("%05d", as.integer(x))
write_out <- function(x, suffix) write_tabular(x, file.path("diagnostics", paste0(prefix, suffix)))
sum_complete <- function(x) if (anyNA(x)) NA_real_ else as.numeric(sum(x))

population <- fread(population_path, encoding = "UTF-8", colClasses = c(cvegeo = "character"))[
  year == 2019L, .(cvegeo, population, state_name, municipality_name)]
stopifnot(nrow(population) == 2457L, !anyDuplicated(population$cvegeo),
          all(is.finite(population$population)), all(population$population > 0))
population[, running := population - 100000]
geo <- as.data.table(arrow::read_parquet(geo_path))
stopifnot(!anyDuplicated(geo$cvegeo))

# Municipal keys identify the seat, not the whole urban/metropolitan area.
# Capital names: DOF2020 note9 points to INEGI Cuéntame; corroborated by INEGI
# Anuario estadístico y geográfico por entidad federativa 2016, table1.10.
# Tabasco's Villahermosa is Centro; Quintana Roo's Chetumal is Othón P. Blanco.
# All CDMX alcaldías are conservatively excluded, symmetrically by geography.
capital_keys <- c("01001", "02002", "03003", "04002", "05030", "06002", "07101", "08019",
                  "10005", "11015", "12029", "13048", "14039", "15106", "16053", "17007",
                  "18017", "19039", "20067", "21114", "22014", "23004", "24028", "25006",
                  "26030", "27004", "28041", "29033", "30087", "31050", "32056")
capitals <- geo[cvegeo %in% capital_keys | cve_ent == "09",
                .(cvegeo, state_name, municipality_name)]
stopifnot(nrow(capitals) == 47L, all(capital_keys %in% capitals$cvegeo),
          uniqueN(substr(capital_keys, 1, 2)) == 31L)
capitals[, `:=`(exclusion_basis = fifelse(substr(cvegeo, 1, 2) == "09",
  "conservative_all_cdmx_alcaldias", "state_capital_municipal_seat"),
  source_capital_names = "https://internet.contenidos.inegi.org.mx/contenidos/Productos/prod_serv/contenidos/espanol/bvinegi/productos/nueva_estruc/AEGPEF_2016/702825087357.pdf",
  source_municipal_keys = "Datos/processed/crosswalks/municipalities_2020_inegi.parquet")]
write_out(capitals, "_capital_roster")

message("Reading the immutable December2025 SESNSP revision; no NA-to-zero imputation.")
crime <- fread(raw_path, encoding = "Latin-1", na.strings = c("", "NA", "N/A"), showProgress = FALSE)
setnames(crime, clean_names(names(crime)))
stopifnot(all(c("ano", "cve_municipio", "tipo_de_delito", "subtipo_de_delito", "modalidad") %in% names(crime)))
crime <- crime[ano %in% 2017:2019]
crime[, `:=`(cvegeo = key5(cve_municipio), crime_type = norm(tipo_de_delito),
  subtype = norm(subtipo_de_delito), modality = norm(modalidad))]
crime[, valid_municipal_key := !is.na(cve_municipio) & grepl("^[0-9]{5}$", cvegeo) &
  as.integer(substr(cvegeo, 1, 2)) %between% c(1L, 32L) &
  !substr(cvegeo, 3, 5) %in% c("000", "998", "999")]
excluded_keys <- crime[valid_municipal_key == FALSE, .(raw_rows = .N), by = .(ano, cvegeo, municipio)]
write_out(excluded_keys, "_excluded_raw_keys")
crime <- crime[valid_municipal_key == TRUE]
stopifnot(!anyDuplicated(crime[, .(ano, cvegeo, crime_type, subtype, modality)]))
robbery_subtypes <- c("robo a casa habitacion", "robo a negocio", "robo a transeunte en espacio abierto al publico",
                     "robo a transeunte en via publica", "robo a transportista", "robo de vehiculo automotor",
                     "robo a institucion bancaria")
crime[, in_basket := crime_type %in% c("extorsion", "feminicidio") |
  (crime_type == "homicidio" & subtype == "homicidio doloso") |
  (crime_type == "robo" & subtype %in% robbery_subtypes)]
catalog <- unique(crime[, .(crime_type, subtype, modality, in_basket)])
setorder(catalog, crime_type, subtype, modality)
stopifnot(nrow(catalog) == 98L, sum(catalog$in_basket) == 27L)
catalog[, `:=`(mapping_status = "literal_DOF_basket_to_new_methodology_proxy_not_CNI_certified",
              source = "DOF2020 Anexo1 note3; archived SIDOF5584605")]
write_out(catalog, "_crime_basket")
months <- c("enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto",
            "septiembre", "octubre", "noviembre", "diciembre")
stopifnot(all(months %in% names(crime)))
for (m in months) stopifnot(is.numeric(crime[[m]]))
negative_rows <- rbindlist(lapply(seq_along(months), function(m) {
  d <- crime[!is.na(get(months[m])) & get(months[m]) < 0,
    .(cvegeo, ano, crime_type, subtype, modality, in_basket, recorded_value = get(months[m]))]
  d[, `:=`(month = m, year_month = ano * 100L + m)]
  d[, in_rule_period := year_month >= 201710L & year_month <= 201909L]
  d
}))
write_out(negative_rows, "_negative_raw_values")
monthly <- rbindlist(lapply(seq_along(months), function(m) {
  ans <- crime[, .(crime_total = sum_complete(get(months[m])),
    crime_high_impact = sum_complete(get(months[m])[in_basket]),
    catalog_rows = .N, basket_rows = sum(in_basket),
    missing_total_rows = sum(is.na(get(months[m]))),
    missing_basket_rows = sum(is.na(get(months[m])[in_basket])),
    negative_total_rows = sum(get(months[m]) < 0, na.rm = TRUE),
    negative_basket_rows = sum(get(months[m])[in_basket] < 0, na.rm = TRUE)), by = .(cvegeo, ano)]
  ans[, `:=`(month = m, year_month = ano * 100L + m)]
  ans[year_month >= 201710L & year_month <= 201909L]
}))
rm(crime)
monthly[, period := fifelse(year_month <= 201809L, "pre", "recent")]
monthly[, complete_month := catalog_rows == 98L & basket_rows == 27L &
  missing_total_rows == 0L & missing_basket_rows == 0L & negative_total_rows == 0L &
  negative_basket_rows == 0L & !is.na(crime_total) & !is.na(crime_high_impact)]
stopifnot(!anyDuplicated(monthly[, .(cvegeo, year_month)]))
setorder(monthly, cvegeo, year_month)
periods <- monthly[, .(months = .N, complete_months = sum(complete_month),
  high_impact_count = if (.N == 12L && all(complete_month)) sum(crime_high_impact) else NA_real_,
  total_count = if (.N == 12L && all(complete_month)) sum(crime_total) else NA_real_,
  zero_total_months = sum(crime_total == 0, na.rm = TRUE),
  zero_high_impact_months = sum(crime_high_impact == 0, na.rm = TRUE)), by = .(cvegeo, period)]
municipal <- dcast(periods, cvegeo ~ period, value.var = c("months", "complete_months", "high_impact_count",
  "total_count", "zero_total_months", "zero_high_impact_months"))
municipal[, periods_complete := !is.na(high_impact_count_pre) & !is.na(high_impact_count_recent) &
  months_pre == 12L & months_recent == 12L & complete_months_pre == 12L & complete_months_recent == 12L]
municipal[, decline_pct := fifelse(periods_complete & high_impact_count_pre > 0,
  100 * (high_impact_count_pre - high_impact_count_recent) / high_impact_count_pre, NA_real_)]
municipal[, `:=`(in_historical_population_universe = cvegeo %in% population$cvegeo,
                 capital_or_cdmx = cvegeo %in% capitals$cvegeo)]
municipal[, coverage_accredited_proxy := periods_complete & zero_total_months_pre == 0L & zero_total_months_recent == 0L]
municipal[, vintage_status := vintage_status]
write_out(monthly, "_monthly_crime_proxy")
write_out(municipal, "_period_crime_proxy")

# National references include registered zeros; candidate selection separately
# requires a nonzero all-crime count in every month. This is a coverage screen,
# not proof that a recorded zero was a reporting failure.
references <- rbindlist(lapply(c("all_valid_raw_municipalities", "historical_population_universe"), function(u) {
  d <- municipal[periods_complete & (u == "all_valid_raw_municipalities" | in_historical_population_universe)]
  stopifnot(nrow(d) > 0L, sum(d$high_impact_count_pre) > 0)
  data.table(reference_universe = u, reference_n = nrow(d),
    reference_pre_positive_n = sum(d$high_impact_count_pre > 0),
    zero_total_any_month_n = sum(!d$coverage_accredited_proxy),
    mean_pre = mean(d$high_impact_count_pre), mean_recent = mean(d$high_impact_count_recent),
    sd_recent = sd(d$high_impact_count_recent),
    decline_aggregate_pct = 100 * (sum(d$high_impact_count_pre) - sum(d$high_impact_count_recent)) / sum(d$high_impact_count_pre),
    decline_mean_municipal_pct = mean(d$decline_pct, na.rm = TRUE))
}))
references[, `:=`(dof_recent_sd_published = 1043, vintage_status = vintage_status)]
references[, recent_sd_proxy_minus_dof := sd_recent - dof_recent_sd_published]
write_out(references, "_national_references")

# Freeze structural membership BEFORE opening the observed receipt data.
base <- merge(population, municipal, by = "cvegeo", all.x = TRUE, sort = TRUE)
stopifnot(nrow(base) == 2457L, !anyDuplicated(base$cvegeo))
variants <- rbindlist(lapply(seq_len(nrow(references)), function(i) {
  ref <- references[i]
  rbindlist(lapply(c("aggregate_decline", "mean_municipal_decline", "conservative_intersection"), function(v) {
    limit <- switch(v, aggregate_decline = ref$decline_aggregate_pct,
      mean_municipal_decline = ref$decline_mean_municipal_pct,
      conservative_intersection = min(ref$decline_aggregate_pct, ref$decline_mean_municipal_pct))
    d <- copy(base)
    d[, `:=`(reference_universe = ref$reference_universe, decline_reference = v,
      decline_limit_pct = limit, national_mean_pre = ref$mean_pre, national_mean_recent = ref$mean_recent)]
    d[, `:=`(variant = paste(reference_universe, decline_reference, sep = "__"),
      low_crime_both = !is.na(high_impact_count_pre) & !is.na(high_impact_count_recent) &
        high_impact_count_pre < national_mean_pre & high_impact_count_recent < national_mean_recent,
      not_above_decline_benchmark = !is.na(decline_pct) & decline_pct <= decline_limit_pct)]
    d[, structural_candidate := !is.na(coverage_accredited_proxy) & coverage_accredited_proxy &
      !is.na(capital_or_cdmx) & !capital_or_cdmx & low_crime_both & not_above_decline_benchmark]
    d
  }))
}))
stopifnot(nrow(variants) == 6L * 2457L, !anyNA(variants$structural_candidate))
write_out(variants, "_membership_before_assignment")
local_attrition <- rbindlist(lapply(c(20000, 30000, 50000), function(h) {
  d <- variants[abs(running) < h]
  a <- d[, .(population_universe_n = .N,
    noncapital_complete_n = sum(periods_complete %in% TRUE & capital_or_cdmx %in% FALSE),
    noncapital_low_both_n = sum(periods_complete %in% TRUE & capital_or_cdmx %in% FALSE & low_crime_both),
    structural_criteria_before_zero_month_screen_n = sum(periods_complete %in% TRUE &
      capital_or_cdmx %in% FALSE & low_crime_both & not_above_decline_benchmark),
    final_candidate_n = sum(structural_candidate)),
    by = .(variant, side = fifelse(running < 0, "left", "right"))]
  a[, `:=`(bandwidth = h, excluded_only_by_zero_month_screen_n =
    structural_criteria_before_zero_month_screen_n - final_candidate_n)]
  a
}))
write_out(local_attrition, "_local_attrition")

# Assignment is loaded only now, solely to audit classification and support.
assignment <- fread(assignment_path, encoding = "UTF-8", colClasses = c(cvegeo = "character"))[
  rule_year == 2020L, .(cvegeo, observed_recipient, amount_nominal, assignment_population = population)]
stopifnot(nrow(assignment) == 2457L, !anyDuplicated(assignment$cvegeo),
          sum(assignment$observed_recipient) == 286L,
          all(assignment$observed_recipient %in% 0:1),
          all(assignment$observed_recipient == as.integer(assignment$amount_nominal > 0)))
audited <- merge(variants, assignment, by = "cvegeo", all.x = TRUE, sort = TRUE)
stopifnot(nrow(audited) == nrow(variants), !anyNA(audited$observed_recipient),
          all(abs(audited$population - audited$assignment_population) < 1e-5))
audited[, `:=`(predicted_population_assignment = as.integer(running >= 0),
  false_positive = running >= 0 & observed_recipient == 0L,
  false_negative = running < 0 & observed_recipient == 1L)]
audited[, classification_error := false_positive | false_negative]
selected <- audited[structural_candidate == TRUE]
stopifnot(!anyDuplicated(selected[, .(variant, cvegeo)]))
write_out(selected, "_candidate_assignment_audit")
write_out(selected[classification_error == TRUE], "_discrepancies")
classification <- selected[, .(municipalities = .N), by = .(variant, reference_universe, decline_reference,
  predicted_population_assignment, observed_recipient)]
classification <- merge(CJ(variant = unique(variants$variant), predicted_population_assignment = 0:1,
  observed_recipient = 0:1), classification, by = c("variant", "predicted_population_assignment", "observed_recipient"), all.x = TRUE)
classification[is.na(municipalities), municipalities := 0L]
classification[, c("reference_universe", "decline_reference") := NULL]
write_out(classification, "_classification")
attrition <- audited[, .(universe_n = .N, raw_crime_matched_n = sum(!is.na(periods_complete)),
  complete_periods_n = sum(periods_complete %in% TRUE),
  coverage_accredited_n = sum(coverage_accredited_proxy %in% TRUE),
  noncapital_complete_coverage_n = sum(coverage_accredited_proxy %in% TRUE & capital_or_cdmx %in% FALSE),
  then_low_both_n = sum(coverage_accredited_proxy %in% TRUE & capital_or_cdmx %in% FALSE & low_crime_both),
  selected_n = sum(structural_candidate), selected_discrepancies_n = sum(structural_candidate & classification_error)), by = variant]
write_out(attrition, "_attrition")

support <- rbindlist(lapply(unique(variants$variant), function(v) {
  rbindlist(lapply(c(20000, 30000, 50000), function(h) {
    rbindlist(lapply(c("estimation_h", "bias_1_5h"), function(role) {
      width <- if (role == "estimation_h") h else 1.5 * h
      rbindlist(lapply(c("left", "right"), function(side_value) {
        d <- selected[variant == v & abs(running) < width & if (side_value == "left") running < 0 else running >= 0]
        data.table(variant = v, bandwidth = h, window_role = role, effective_width = width, side = side_value,
          municipalities = nrow(d), unique_municipalities = uniqueN(d$cvegeo),
          unique_scores = uniqueN(d$running), recipients = sum(d$observed_recipient),
          discrepancies = sum(d$classification_error),
          nearest_distance = if (nrow(d)) min(abs(d$running)) else NA_real_,
          furthest_distance = if (nrow(d)) max(abs(d$running)) else NA_real_)
      }))
    }))
  }))
}))
write_out(support, "_support")
status <- merge(attrition, support[bandwidth == 30000 & window_role == "estimation_h",
  .(minimum_side_n = min(municipalities), minimum_unique_scores = min(unique_scores),
    discrepancies_h30 = sum(discrepancies)), by = variant], by = "variant")
status[, `:=`(support_pass = minimum_side_n >= 20 & minimum_unique_scores >= 20,
  empirical_sharp_proxy_full_selected = selected_discrepancies_n == 0L,
  empirical_sharp_proxy_h30 = discrepancies_h30 == 0L,
  original_crime_vintage_available = FALSE, vintage_status = vintage_status)]
status[, next_step := fifelse(!support_pass, "STOP_gate_insufficient_support_no_outcomes",
  fifelse(!empirical_sharp_proxy_h30, "STOP_gate_unresolved_assignment_discrepancy_no_outcomes",
    "STOP_pending_original_CNI_vintage_and_mean_definition_no_outcomes"))]
write_out(status, "_status")

density <- rbindlist(lapply(seq_len(nrow(status)), function(i) {
  s <- status[i]
  rbindlist(lapply(c("fixed_h30", "automatic"), function(spec) {
    out <- data.table(variant = s$variant, specification = spec, p = 2L, q = 3L,
      vce = "jackknife", masspoints = TRUE, status = "not_run_insufficient_support", statistic = NA_real_,
      p_value = NA_real_, h_left = NA_real_, h_right = NA_real_, warning = "", error = "")
    if (!s$support_pass) return(out)
    warnings <- character()
    args <- list(X = selected[variant == s$variant, running], c = 0, p = 2, q = 3,
      fitselect = "unrestricted", kernel = "triangular", vce = "jackknife", massPoints = TRUE,
      bino = FALSE)
    if (spec == "fixed_h30") args$h <- c(30000, 30000)
    fit <- tryCatch(withCallingHandlers(do.call(rddensity::rddensity, args), warning = function(w) {
      warnings <<- c(warnings, conditionMessage(w)); invokeRestart("muffleWarning")
    }), error = function(e) e)
    out[, warning := paste(unique(warnings), collapse = " | ")]
    if (inherits(fit, "error")) {
      out[, `:=`(status = "error_preserved", error = conditionMessage(fit))]
    } else {
      out[, `:=`(status = "estimated", statistic = as.numeric(fit$test$t_jk),
        p_value = as.numeric(fit$test$p_jk), h_left = fit$h[1], h_right = fit$h[2])]
    }
    out
  }))
}))
write_out(density, "_density")

stopifnot(nrow(status) == 6L, nrow(support) == 72L, nrow(classification) == 24L,
  nrow(density) == 12L, all(support$municipalities == support$unique_municipalities),
  all(support$municipalities >= support$unique_scores),
  all(status$next_step != "estimate_outcomes"))
paths <- c(raw_path, population_path, assignment_path, geo_path, plan_path, rule_path)
sources <- data.table(relative_path = substring(paths, nchar(root) + 2L),
  bytes = as.numeric(file.info(paths)$size), sha256 = vapply(paths, function(p) {
    strsplit(system2("shasum", c("-a", "256", shQuote(p)), stdout = TRUE), " ")[[1]][1]
  }, character(1)))
write_out(sources, "_sources")
report <- c("# Gate sharp estructural de asignación 2020", "",
  "Generado por `Codigo/04_analysis/61_rd_sharp_structural_gate.R`. Plan fijado antes de contrastar candidaturas con asignación: `rd_sharp_structural_gate_plan_2026_09_09.md`.", "",
  "**No se estimaron outcomes.** Las seis variantes usan incidencia preasignación en un extracto revisado a diciembre2025: no es el archivo CNI aplicado en 2019. El ajuste al padrón es diagnóstico, no certificación de la regla jurídica ni identificación causal.", "",
  "Canasta: 27 rubros de los 98 del catálogo; periodos octubre2017–septiembre2018 y octubre2018–septiembre2019. Se conservan NA. Un mes sin delitos totales acreditados impide entrar al filtro, aunque los ceros registrados sí participan en las referencias nacionales. No se interpreta todo cero como ausencia de reporte.", "",
  "Se conservaron dos valores negativos en una tabla separada; sólo el robo de vehículo de Jonuta en mayo2018 cae dentro del periodo de regla. Su periodo se declara inválido sin corregir el valor. La tabla de atrición local separa la restricción estructural del filtro de meses en cero.", "",
  "Regla suficiente propuesta: no capital ni alcaldía CDMX, incidencia menor a la media en ambos periodos y descenso porcentual no superior a su referencia. Ninguna variante usa recepción para seleccionar. RNPSP, CUP y confianza no se imputan.", "",
  "| Universo nacional | N | Media pre | Media reciente | Descenso agregado (%) | Media descensos (%) | DE reciente (DOF:1043) |",
  "|---|---:|---:|---:|---:|---:|---:|")
for (i in seq_len(nrow(references))) {
  d <- references[i]
  report <- c(report, sprintf("| %s | %d | %.3f | %.3f | %.3f | %.3f | %.3f |", d$reference_universe,
    d$reference_n, d$mean_pre, d$mean_recent, d$decline_aggregate_pct, d$decline_mean_municipal_pct, d$sd_recent))
}
report <- c(report, "", "| Variante | Seleccionados nacionales | Discrepancias nacionales | Menor lado h30 | Discrepancias h30 | Decisión |",
  "|---|---:|---:|---:|---:|---|")
for (i in seq_len(nrow(status))) {
  d <- status[i]
  report <- c(report, sprintf("| %s | %d | %d | %d | %d | %s |", d$variant, d$selected_n,
    d$selected_discrepancies_n, d$minimum_side_n, d$discrepancies_h30, d$next_step))
}
report <- c(report, "", "El piso operativo de 20 municipios y 20 scores únicos por lado en h30 fue fijado antes del contraste; no sustituye un cálculo de potencia. Densidad se registra por separado, únicamente cuando ese piso se cumple. Su p no valida continuidad de resultados potenciales.", "",
  "Fuentes de incertidumbre: vintage delictivo original, equivalencia exacta de canasta CNI, universo de medias, definición administrativa del promedio de disminución y cobertura de ceros. Los archivos de discrepancias no se depuran para restaurar sharp.", "",
  "La pregunta causal sigue siendo la retirada del paquete FORTASEG en 2021. Aun verificando sharp de asignación2020, un RD de resultados posteriores no identifica automáticamente desaparición: deben modelarse historia de recepción, persistencia y discontinuidad contrafactual bajo continuación. Este gate no autoriza estimar outcomes automáticamente.")
writeLines(report, file.path(metadata_dir, paste0(prefix, ".md")), useBytes = TRUE)
message("Completed the six frozen assignment-only variants; no outcomes estimated.")
