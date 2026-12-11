# Tables and scientific figures for the fixed comparability/capture extension.
source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("data.table", "ggplot2", "jsonlite", "digest"))
src <- file.path(processed_dir, "models/veb_comparability_2026_10_26")
diag <- file.path(processed_dir, "diagnostics/veb_comparability_2026_10_26")
dest <- file.path(root, "output/veb_comparability_2026_10_26")
dir.create(dest, recursive = TRUE, showWarnings = FALSE)
main_outcomes <- c("mayor_attacks", "mayor_murders", "all_political_events", "mayor_attacks_any_category")
samples <- c("original", "marginal_support", "matched_state")
families <- c("Wooldridge", "CGBS_aggregate_state")
jobs <- rbindlist(list(CJ(sample_id = samples, window_id = "full", outcome = main_outcomes),
  CJ(sample_id = c("original", "matched_state"), window_id = c("early_2021", "late_2022_2024"), outcome = "all_political_events"),
  CJ(sample_id = c("original", "matched_state"), window_id = "full", outcome = c("registry_lethal", "registry_severe"))))
jobs[, path := file.path(src, sample_id, window_id, "fits", paste0(outcome, ".rds"))]
stopifnot(nrow(jobs) == 20L, all(file.exists(jobs$path)))
bundles <- lapply(jobs$path, readRDS)
for (b in bundles) {
  stopifnot(all(vapply(names(b$signature$sha256), function(p)
    identical(digest::digest(file = p, algo = "sha256"), unname(b$signature$sha256[[p]])), logical(1))))
}
collect <- function(field) rbindlist(lapply(bundles, function(b) {
  d <- as.data.table(copy(b[[field]]))
  if (!nrow(d)) return(NULL)
  # Base assignment avoids a data column shadowing the bundle variable.
  d[["sample_id"]] <- b$sample_id
  d[["window_id"]] <- b$window_id
  d
}), fill = TRUE)
est <- collect("results")
# Inspect the saved bootstrap draws without rerunning or changing estimators.
# A constant |t*| distribution cannot support the reported bootstrap p-value:
# with numerical ties, the package's strict comparison is rounding-sensitive.
bootstrap_audit <- rbindlist(lapply(bundles, function(b) {
  rows <- list()
  for (nm in names(b$fits)) {
    a <- b$fits[[nm]]
    is_w <- startsWith(nm, "Wooldridge_")
    is_binary <- startsWith(nm, "binary_DiD_")
    if (is_w) {
      boots <- a$boots; family <- "Wooldridge"; spec <- sub("^Wooldridge_", "", nm)
    } else if (is_binary || nm %in% c("CGBS_aggregate_state", "capture_gap_state")) {
      contrast <- if (nm == "capture_gap_state") "late_minus_2021" else "post_minus_pre"
      boots <- setNames(list(a$boot), contrast)
      family <- if (is_binary) "binary_DiD" else nm
      spec <- if (is_binary) paste0("municipality_state_year_through_", sub("^binary_DiD_", "", nm)) else "unconditional_state_inference"
    } else next
    for (cn in names(boots)) {
      boot <- boots[[cn]]
      if (!inherits(boot, "boottest")) next
      tb <- abs(as.numeric(boot$t_boot)); observed <- abs(as.numeric(boot$t_stat))
      tol <- 1e-8 * (1 + observed)
      finite <- all(is.finite(tb)) && is.finite(observed) && length(tb) == 9999L
      span <- if (finite) diff(range(tb)) else NA_real_
      degenerate <- finite && span <= tol
      rows[[length(rows) + 1L]] <- data.table(sample_id = b$sample_id, window_id = b$window_id,
        outcome = b$outcome, family = family, spec_id = spec, contrast = cn,
        p_package = as.numeric(boot$p_val), B = length(tb), observed_abs_t = observed,
        abs_t_span = span, tolerance = tol, finite_draws = finite, degenerate_abs_t = degenerate,
        tied_draws = if (finite) sum(abs(tb - observed) <= tol) else NA_integer_,
        p_gt_tolerance = if (finite) mean(tb > observed + tol) else NA_real_,
        p_ge_tolerance = if (finite) mean(tb >= observed - tol) else NA_real_)
    }
  }
  rbindlist(rows)
}), fill = TRUE)
est[, wild_p_raw_package := wild_p]
audit_columns <- c("sample_id", "window_id", "outcome", "family", "spec_id", "contrast")
est <- merge(est, bootstrap_audit, by = audit_columns, all.x = TRUE, sort = FALSE)
stopifnot(all(is.na(est$p_package) | abs(est$wild_p_raw_package - est$p_package) < 1e-12 | is.na(est$wild_p_raw_package)))
est[degenerate_abs_t == TRUE, `:=`(wild_p = NA_real_, bootstrap_status = "degenerate_abs_t_distribution")]
est[finite_draws == FALSE, `:=`(wild_p = NA_real_, bootstrap_status = "invalid_draws")]
# Discard multiplicity columns inherited from the separate original analysis.
old_adjustment <- grep("^p_holm_|^primary_test$", names(est), value = TRUE)
if (length(old_adjustment)) est[, (old_adjustment) := NULL]
est[, p_declared := fifelse(family %in% c("Wooldridge", "binary_DiD", "CGBS_aggregate_state", "capture_gap_state"), wild_p, p_value)]
est[, p_holm_outcomes := NA_real_]
est[outcome %in% main_outcomes, p_holm_outcomes := p.adjust(p_declared, "holm", n = 4L),
  by = .(sample_id, window_id, family, spec_id, contrast)]
stopifnot(!anyDuplicated(est[, .(sample_id, window_id, outcome, family, spec_id, contrast)]))
reference_rows <- est[(family == "Wooldridge" & spec_id == "heterogeneous_slopes") | family == "CGBS_aggregate_state"]
complete_reference <- function(grid, rows = reference_rows, contrast_value = "post_minus_pre") {
  d <- merge(grid, rows[contrast == contrast_value], by = c("sample_id", "window_id", "outcome", "family"), all.x = TRUE, sort = FALSE)
  stopifnot(nrow(d) == nrow(grid))
  d[is.na(status), `:=`(status = "failed_no_estimate", contrast = contrast_value)]
  d
}
primary <- complete_reference(CJ(sample_id = samples, window_id = "full", outcome = main_outcomes, family = families))
primary[, `:=`(p_holm_24 = p.adjust(p_declared, "holm", n = 24L), p_holm_matched_8 = NA_real_)]
primary[sample_id == "matched_state", p_holm_matched_8 := p.adjust(p_declared, "holm", n = 8L)]
temporal <- complete_reference(CJ(sample_id = c("original", "matched_state"),
  window_id = c("full", "early_2021", "late_2022_2024"), outcome = "all_political_events", family = families))
temporal[, p_holm_matched_temporal_6 := NA_real_]
temporal[sample_id == "matched_state", p_holm_matched_temporal_6 := p.adjust(p_declared, "holm", n = 6L)]
composition <- complete_reference(CJ(sample_id = c("original", "matched_state"), window_id = "full",
  outcome = c("registry_lethal", "registry_severe"), family = families))
composition[, p_holm_composition_8 := p.adjust(p_declared, "holm", n = 8L)]
gap <- complete_reference(CJ(sample_id = c("original", "matched_state"), window_id = "full",
  outcome = "all_political_events", family = c("Wooldridge", "capture_gap_state")),
  rows = est[(family == "Wooldridge" & spec_id == "heterogeneous_slopes") | family == "capture_gap_state"],
  contrast_value = "late_minus_2021")
gap[, p_holm_capture_gap_4 := p.adjust(p_declared, "holm", n = 4L)]
tables <- list(all_estimates = est, primary_references = primary, temporal_references = temporal,
  composition_references = composition, capture_gap_references = gap,
  pretests = collect("pretests"), warnings = collect("warnings"), failures = collect("failures"),
  support = collect("support"), leave_one_state = collect("leave_one_state"), dose_curves = collect("curves"),
  bootstrap_audit = bootstrap_audit)
for (name in names(tables)) {
  fwrite(tables[[name]], file.path(src, paste0(name, ".csv")), na = "NA")
  fwrite(tables[[name]], file.path(dest, paste0(name, ".csv")), na = "NA")
}
members <- fread(file.path(diag, "sample/sample_membership.csv"), colClasses = c(cvegeo = "character"))
sample_counts <- members[, .(municipalities = .N, recipients = sum(treated), controls = sum(1 - treated),
  states = uniqueN(substr(cvegeo, 1, 2))), by = sample_id]
fwrite(sample_counts, file.path(dest, "sample_counts.csv"))
state_counts <- members[, .(municipalities = .N, recipients = sum(treated), controls = sum(1 - treated)),
  by = .(sample_id, state = substr(cvegeo, 1, 2))]
state_counts[, recipient_share := recipients / sum(recipients), by = sample_id]
fwrite(state_counts, file.path(dest, "sample_state_weights.csv"))
for (name in c("matched_pairs_readable.csv", "sample_membership.csv", "covariate_balance.csv", "README_sample.txt"))
  stopifnot(file.copy(file.path(diag, "sample", name), dest, overwrite = TRUE))
for (name in c("README_capture_audit.txt", "documentary_evidence.csv", "annual_counts.csv", "role_composition.csv",
  "period_comparisons.csv", "capture_rate_by_year.png", "capture_role_composition.png", "outcome_dictionary.csv"))
  stopifnot(file.copy(file.path(diag, "capture", name), dest, overwrite = TRUE))
stopifnot(file.copy(file.path(root, "Datos/metadata/veb_comparability_capture_plan_2026_10_26.md"), dest, overwrite = TRUE))

sample_labels <- c(original = "Original\n258 tratados / 1,712 controles",
  marginal_support = "Soporte común\n36 tratados / 86 controles",
  matched_state = "Pares dentro del estado\n17 tratados / 17 controles")
method_labels <- c(Wooldridge = "Wooldridge: pendientes heterogéneas", CGBS_aggregate_state = "CGBS: agregado sin covariables")
palette <- c("Wooldridge: pendientes heterogéneas" = "#245587", "CGBS: agregado sin covariables" = "#A46A1A")
theme_research <- theme_minimal(base_size = 11, base_family = "sans") +
  theme(panel.grid.minor = element_blank(), panel.grid.major.y = element_blank(),
    plot.title = element_text(face = "bold", size = 16), plot.subtitle = element_text(margin = margin(b = 12)),
    plot.caption = element_text(size = 9, hjust = 0, lineheight = 1.15, margin = margin(t = 14)),
    plot.margin = margin(16, 20, 14, 16), legend.position = "bottom", legend.title = element_blank(),
    strip.text = element_text(face = "bold", size = 11), panel.spacing = grid::unit(1.6, "lines"))
decorate <- function(d) {
  d <- copy(d)
  d[, sample_label := factor(sample_id, levels = rev(samples), labels = unname(sample_labels[rev(samples)]))]
  d[, method := factor(family, levels = families, labels = unname(method_labels))]
  d
}
save_plot <- function(p, name, width = 11.5, height = 6.5) {
  ggsave(file.path(dest, paste0(name, ".png")), p, width = width, height = height, dpi = 180, bg = "white")
  ggsave(file.path(dest, paste0(name, ".pdf")), p, width = width, height = height, device = cairo_pdf, bg = "white")
}
broad <- decorate(primary[outcome == "all_political_events"])
pd <- position_dodge(width = .45)
p <- ggplot(broad, aes(x = estimate, y = sample_label, colour = method, group = method)) +
  geom_vline(xintercept = 0, colour = "#8B8B8B", linewidth = .4) +
  geom_errorbar(aes(xmin = ci_low, xmax = ci_high), orientation = "y", width = .12, position = pd, linewidth = .7) +
  geom_point(position = pd, size = 3) + scale_colour_manual(values = palette) +
  labs(title = "La estimación cambia al exigir municipios comparables",
    subtitle = "Todos los eventos político-criminales registrados. 2018–2020 frente a 2021–2024.",
    x = "Diferencia en eventos registrados por municipio-año", y = NULL,
    caption = paste("IC 95% puntuales t con clustering estatal en ambos métodos; p bootstrap y ajustes Holm en los CSV.",
      "Los pares se seleccionan con covariables de 2015, sin resultados posteriores. La muestra emparejada cambia la población objetivo.",
      "Mejora el balance de medias, pero no resuelve por sí sola tendencias contrafactuales ni cambios de registro. Nueve estados en los pares.", sep = "\n")) + theme_research
save_plot(p, "comparacion_muestras")
td <- decorate(temporal)
td[, window_label := factor(window_id, levels = c("late_2022_2024", "early_2021", "full"),
  labels = c("Posterior: 2022–2024", "Posterior: sólo 2021", "Posterior: 2021–2024"))]
p <- ggplot(td, aes(x = estimate, y = window_label, colour = method, group = method)) +
  geom_vline(xintercept = 0, colour = "#8B8B8B", linewidth = .4) +
  geom_errorbar(aes(xmin = ci_low, xmax = ci_high), orientation = "y", width = .12, position = pd, linewidth = .7) +
  geom_point(position = pd, size = 2.7) + facet_wrap(~sample_label, ncol = 2) + scale_colour_manual(values = palette) +
  labs(title = "Separación temporal alrededor del cambio de monitoreo",
    subtitle = "Todos los eventos registrados. El periodo previo siempre es 2018–2020.",
    x = "Diferencia en eventos registrados por municipio-año", y = NULL,
    caption = paste("IC t al 95%, clustering estatal. Reconstrucción retrospectiva 2018–2021; monitoreo mensual desde 2022.",
      "Las ventanas se superponen y no son evidencia independiente. Su diferencia puede mezclar efectos dinámicos, elecciones y medición.",
      "El contraste directo 2022–2024 menos 2021, con covarianza conjunta, se entrega en capture_gap_references.csv.", sep = "\n")) + theme_research
save_plot(p, "comparacion_ventanas", width = 13.4, height = 6.4)
balance <- fread(file.path(diag, "sample/covariate_balance.csv"))
balance[, sample_label := factor(sample_id, levels = samples, labels = unname(sample_labels))]
balance[, variable_label := factor(variable, levels = c("log_revenue_pc_2015", "marginalization_2015", "log_population_2015"),
  labels = c("Ingreso real por habitante (log)", "Marginación", "Población (log)"))]
p <- ggplot(balance, aes(x = abs(smd_fixed_support), y = variable_label)) +
  geom_vline(xintercept = .10, linetype = 2, colour = "#A46A1A") +
  geom_point(size = 3, colour = "#245587") +
  geom_text(aes(label = sprintf("%.3f", abs(smd_fixed_support))), nudge_y = .20, size = 3.2) +
  facet_wrap(~sample_label, ncol = 3, scales = "free_x") +
  scale_x_continuous(limits = c(0, NA), expand = expansion(mult = c(.05, .20))) +
  labs(title = "Balance de las covariables anteriores al retiro",
    subtitle = "Diferencias de medias estandarizadas absolutas. Covariables de 2015.",
    x = "Diferencia / desviación estándar fija del soporte común", y = NULL,
    caption = paste("Escalas X distintas. Los tres paneles usan el mismo denominador para cada covariable; línea discontinua = 0.10.",
      "El balance de medias no asegura igualdad de distribuciones: en los pares, la razón de varianzas de marginación es 2.41.",
      "Con SD interna de cada muestra, la diferencia de marginación emparejada es 0.116; ambas convenciones se entregan en el CSV.", sep = "\n")) + theme_research
save_plot(p, "balance_covariables", width = 13.4, height = 6.3)

format_p <- function(x, adjusted = FALSE) if (!is.finite(x)) "NA" else if (x == 0) {
  if (adjusted) "0 numérico a la resolución bootstrap; no es p exacto" else "0/9999 excedencias; resolución aproximada 0.0001"
} else sprintf("%.4f", x)
row_line <- function(r, adj) sprintf("%s / %s / %s: %.6f; IC95%% [%.6f, %.6f]; p bootstrap=%s; Holm=%s; estado=%s.",
  r$sample_id, r$window_id, r$family, r$estimate, r$ci_low, r$ci_high, format_p(r$p_declared), format_p(r[[adj]], TRUE),
  paste(r$status, r$bootstrap_status, sep = "/"))
matched_broad <- primary[sample_id == "matched_state" & outcome == "all_political_events"]
lines <- c("FORTASEG y Votar entre Balas: comparabilidad municipal y cambios de captura", "",
  "Diseño fijado el 26 de octubre de 2026; ejecución y verificación completadas en la continuación del 27 de octubre.",
  "Extensión exploratoria posterior a conocer los resultados originales. No es un prerregistro ni una búsqueda de especificación significativa.", "",
  "HALLAZGO PRINCIPAL",
  sprintf("Para el registro amplio, Wooldridge baja de 0.338 a %.3f y CGBS de 0.515 a %.3f en los pares; Holm8 = %s y %s, respectivamente.",
    matched_broad[family == "Wooldridge", estimate], matched_broad[family == "CGBS_aggregate_state", estimate],
    format_p(matched_broad[family == "Wooldridge", p_holm_matched_8], TRUE),
    format_p(matched_broad[family == "CGBS_aggregate_state", p_holm_matched_8], TRUE)),
  "La señal amplia original pierde estabilidad al exigir comparabilidad observada. Esto no demuestra ausencia de efecto: cambia la población objetivo y hay pocos eventos.", "",
  "MUESTRAS Y ALCANCE",
  "Original: 258 asignados en 2020 y 1712 nunca asignados en 2016–2020. Soporte común: 36 y 86. Pares: 17 y 17 en nueve estados.",
  "Los pares son del mismo estado, sin reemplazo, con razón de poblaciones 2015 <=1.25 y diferencias medias estandarizadas <=0.10 usando SD fijas del soporte común.",
  "Se maximiza el número de pares y después se minimiza la suma de distancias de Mahalanobis al cuadrado, con población, marginación e ingreso de 2015. No se utilizan resultados para seleccionar.",
  "Sólo se retienen 17/258 (6.59%) beneficiarios originales, con población 2015 de 48177 a 91903. El efecto objetivo cambia a estos municipios.",
  "Los 221 beneficiarios originales por encima del máximo de población de los controles carecen de ese soporte observado. No se extrapola el resultado emparejado al conjunto nacional.",
  "Mejora el balance de medias; la razón de varianzas de marginación sigue en 2.41. Estado de México aporta cinco de los 17 pares (29.4%).", "",
  "REFERENCIAS PARA TODOS LOS EVENTOS REGISTRADOS",
  "Previo 2018–2020; posterior 2021–2024. IC t al 95% con clustering estatal; p bootstrap Webb restringido, 9999 réplicas.",
  "Holm de las siguientes líneas corresponde a las 24 referencias planificadas: tres muestras x cuatro resultados x dos métodos.")
for (i in seq_len(nrow(broad))) lines <- c(lines, row_line(broad[i], "p_holm_24"))
lines <- c(lines, "", "Referencias principales emparejadas; Holm entre ocho referencias:")
for (i in which(primary$sample_id == "matched_state")) lines <- c(lines, primary$outcome[i], row_line(primary[i], "p_holm_matched_8"))
lines <- c(lines, "", "DESCOMPOSICIÓN TEMPORAL",
  "Mismo previo 2018–2020. Holm6 sólo para las seis referencias emparejadas; NA en la muestra original.")
for (i in seq_len(nrow(temporal))) lines <- c(lines, row_line(temporal[i], "p_holm_matched_temporal_6"))
lines <- c(lines, "", "CONTRASTE DIRECTO 2022–2024 MENOS 2021 (Holm4; no es efecto causal de captura)")
for (i in seq_len(nrow(gap))) lines <- c(lines, row_line(gap[i], "p_holm_capture_gap_4"))
lines <- c(lines, "", "COMPOSICIÓN DEL REGISTRO (Holm8)")
for (i in seq_len(nrow(composition))) lines <- c(lines, composition$outcome[i], row_line(composition[i], "p_holm_composition_8"))
lines <- c(lines, "", "CAPTURA Y MEDICIÓN",
  "La metodología documenta reconstrucción retrospectiva de 2018–2021 en 2022, monitoreo mensual desde 2022 y cambio de Twitter a Google News desde marzo de 2023.",
  "En la muestra original, eventos de 2021 a 2022: tratados 74 a 199; controles 54 a 136. Con víctimas de seguridad: tratados 3 a 103; controles 2 a 58.",
  "La participación de víctimas de seguridad sube de 4.1% a 51.8% en tratados y de 3.7% a 42.6% en controles. El cambio de composición es material.",
  "El incremento de eventos con víctimas de seguridad equivale aritméticamente al 80% del incremento tratado y 68.3% del control. No es una descomposición causal del sesgo de captura.",
  "Un cambio proporcional parecido en captura puede producir una diferencia aditiva cuando los niveles iniciales son distintos. Ni efectos fijos estado-año ni matching garantizan eliminar ese problema.",
  "La exportación carece de fecha de ingreso/publicación, medio, URL e historial de versiones. No se identifica qué fracción del aumento es violencia real o mejor registro.",
  "Los pares acumulan sólo 34 eventos amplios en siete años (23 en tratados y 11 en controles). Desagregar por rol o tipo vuelve la evidencia particularmente escasa.",
  "registry_lethal reúne eventos con alguna etiqueta Asesinato o Ataque armado; registry_severe añade Atentado. Ataque armado incluye muertes según metodología.",
  "No se altera el filtro original de alcaldes (Asesinato/Atentado). Las etiquetas de un evento pueden ser múltiples; las participaciones no necesariamente suman 100%.", "",
  "INTERPRETACIÓN",
  "La comparación emparejada mejora soporte y balance observado; no establece tendencias paralelas contrafactuales, ausencia de interferencia o estabilidad diferencial de medición.",
  "Los métodos usan los mismos eventos: su concordancia no es evidencia independiente. La diferencia entre muestras combina composición, población objetivo y estimación, no una prueba causal de sesgo original.",
  "Los tres años previos y los eventos raros limitan los pretests. Nueve estados hacen frágil la aproximación inferencial. No rechazar un pretest no demuestra validez.",
  "Los IC t y los p bootstrap son procedimientos distintos. No se selecciona el que produzca significancia.",
  "La auditoría de 160 pruebas bootstrap detectó tres distribuciones degeneradas: los agregados estatales de los tres resultados de alcaldes en la muestra emparejada.",
  "Sus únicos cambios no nulos se concentran en Veracruz; numerador y error estándar se escalan juntos. Las 9999 réplicas tienen el mismo |t*|, dentro de tolerancia 1e-8*(1+|t observado|).",
  "Los p crudos 0/0/0.3325 responden a redondeo en una comparación estricta, no a evidencia inferencial. Se conservan en p_package/wild_p_raw_package, pero wild_p y p_declared son NA; siguen contando en Holm8/Holm24.",
  "Para distribuciones no degeneradas se conserva el procedimiento original y se reportan p_gt_tolerance/p_ge_tolerance y número de empates como sensibilidad, sin escoger según significancia.",
  "Los coeficientes y los IC t de esas tres filas se conservan como diagnósticos muy frágiles; no sustituyen una prueba bootstrap válida.",
  "La tabla conserva NA y fallas de identificación/convergencia; coeficientes PPML no convergentes no se presentan como inferencia válida.",
  "Holm corrige multiplicidad dentro de las familias declaradas, no selección, medición ni violaciones de identificación. Las estimaciones corresponden a eventos registrados por municipio-año, no porcentajes.",
  "El contrafactual para un efecto de retirar FORTASEG sería su continuación. La exposición es asignación 2020 / ingreso previo a COVID; no es gasto ejercido.",
  "2017, 2025 y 2026 no entran en esta extensión. El RD previo conserva su propio diseño y muestra. Se preservan datos crudos, estimaciones anteriores y manuscrito.", "",
  "ARCHIVOS Y REPRODUCCIÓN",
  "matched_pairs_readable.csv: municipios y sus contrapartes; sample_membership.csv: llaves y pertenencia; covariate_balance.csv: balance completo.",
  "primary_references.csv: 24 referencias, Holm24 y Holm8 emparejado. temporal_references.csv: ventanas y Holm6 emparejado.",
  "composition_references.csv: definiciones alternativas y Holm8. capture_gap_references.csv: contraste directo temporal y Holm4.",
  "all_estimates.csv: cuadrícula completa, incluyendo especificaciones secundarias, DiD binario, PPML y CGBS con IF municipal como sensibilidad.",
  "p_declared usa p bootstrap para Wooldridge, DiD binario y agregados estatales; usa p_value para las demás familias. p_value siempre conserva el p original de cada ajuste.",
  "Las referencias CGBS conservan el punto original y añaden clustering estatal. El IC antiguo IF municipal sólo se conserva en all_estimates.csv.",
  "Los ajustes Holm incluyen los fallos NA en el tamaño planificado. Las figuras muestran intervalos puntuales sin corrección simultánea.",
  "pretests.csv, support.csv, failures.csv, warnings.csv y leave_one_state.csv permiten examinar escasez, fallas y concentración.",
  "bootstrap_audit.csv conserva todas las distribuciones auditadas; veb_bootstrap_degeneracy_audit_2026_10_27.md documenta la corrección posterior a la estimación.",
  "1. Rscript Codigo/03_build_panel/83_veb_comparable_samples.R",
  "2. Rscript Codigo/04_analysis/84_veb_capture_audit.R",
  "3. python3 Codigo/04_analysis/85_run_veb_comparable_models.py",
  "4. Rscript Codigo/05_figures_tables/86_veb_comparability_results.R",
  "5. Ejecutar Codigo/tests/14_validate_veb_comparability.R con las instrucciones de su cabecera.",
  "Las firmas verifican datos, selección, plan y código; un cambio invalida la caché. Las validaciones independientes se guardan en la carpeta diagnostics correspondiente.")
validation_path <- file.path(diag, "validation/independent_validation_summary.json")
if (file.exists(validation_path)) {
  validation <- jsonlite::read_json(validation_path, simplifyVector = TRUE)
  validator_path <- file.path(root, "Codigo/tests/14_validate_veb_comparability.R")
  validated <- !isTRUE(validation$partial) && validation$passed == validation$checks &&
    !length(validation$failed) && validation$inspected_bundles == 20L &&
    identical(validation$validator_sha256, digest::digest(file = validator_path, algo = "sha256"))
  if (validated) {
    for (name in c("independent_validation_summary.json", "independent_validation_checks.csv",
      "independent_bootstrap_checks.csv", "manual_degenerate_bootstrap.csv"))
      stopifnot(file.copy(file.path(diag, "validation", name), dest, overwrite = TRUE))
    lines <- c(lines, "", "VERIFICACIÓN INDEPENDIENTE",
      sprintf("%d/%d comprobaciones aprobadas sobre20 ajustes guardados;131 archivos previos intactos.", validation$passed, validation$checks),
      "Se reconstruyeron seis resultados desde los datos crudos, muestras, matrices, coeficientes, CRV1, contrastes y ajustes Holm.",
      "Se auditaron160 distribuciones bootstrap escalares y104 pretests. La degeneración de tres pruebas se reprodujo mediante simulación independiente.",
      "La validación respalda los cálculos; no establece los supuestos de identificación causal.")
  }
}
writeLines(lines, file.path(dest, "LEEME_resultados.txt"), useBytes = TRUE)
stopifnot(file.copy(file.path(root, "Datos/metadata/veb_bootstrap_degeneracy_audit_2026_10_27.md"), dest, overwrite = TRUE))
manifest_files <- setdiff(list.files(dest, full.names = TRUE), file.path(dest, "manifest.json"))
manifest <- list(generated_utc = format(Sys.time(), tz = "UTC", usetz = TRUE), jobs = nrow(jobs),
  models = as.list(setNames(vapply(jobs$path, function(p) digest::digest(file = p, algo = "sha256"), character(1)), jobs$path)),
  summary_script_sha256 = digest::digest(file = file.path(root, "Codigo/05_figures_tables/86_veb_comparability_results.R"), algo = "sha256"),
  files = as.list(setNames(vapply(manifest_files, function(p) digest::digest(file = p, algo = "sha256"), character(1)), basename(manifest_files))))
jsonlite::write_json(manifest, file.path(dest, "manifest.json"), auto_unbox = TRUE, pretty = TRUE)
message("Saved tables and figures to ", dest)
