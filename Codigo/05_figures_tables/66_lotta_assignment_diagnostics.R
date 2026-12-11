# Reproduce the assignment-only LoTTA report; no MCMC estimation.
source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs_lotta"), file.path(root, "R_libs"), .libPaths()))
load_required_packages("data.table")

# Read-only statistical postprocessing of the predeclared pilot; no model fits.
read_table <- function(name) fread(file.path(processed_dir, paste0(name, ".csv")))
plan <- read_table("models/lotta_assignment_fit_plan")
attempts <- read_table("models/lotta_assignment_attempts")
diagnostics <- read_table("models/lotta_assignment_chain_diagnostics")
sample_summary <- read_table("diagnostics/lotta_assignment_input_summary")
smooth <- read_table("diagnostics/lotta_assignment_nojump_bins")
smooth_models <- read_table("diagnostics/lotta_assignment_nojump_models")
ppc <- read_table("diagnostics/lotta_assignment_ppc_summary")
final <- attempts[order(attempt), .SD[.N], by = fit_id]
stopifnot(nrow(final) == nrow(plan), setequal(final$fit_id, plan$fit_id),
  !any(final$status == "diagnostics_failed" & final$attempt < 3L))
last_diagnostics <- merge(diagnostics, final[, .(fit_id, attempt)], by = c("fit_id", "attempt"))
final <- merge(final, plan[, .(fit_id, spec_index)], by = "fit_id")
setorder(final, spec_index)
write_tabular(final, "models/lotta_assignment_final_status")

draw_assignment <- function() {
  par(mfrow = c(1, 2), mar = c(4.5, 4.7, 4, 1), oma = c(3, 0, 0, 0))
  for (year in 2019:2020) {
    z <- smooth[rule_year == year & degree == 1L][order(lower)]
    z3 <- smooth[rule_year == year & degree == 3L][order(lower)]
    xx <- (z$lower + z$upper) / 2000
    plot(xx, z$observed_rate, type = "n", ylim = c(0, 1.03), xlim = c(55, 145),
      xlab = "Población histórica (miles)", ylab = "Fracción asignada / probabilidad ajustada",
      main = paste("Regla", year), las = 1)
    abline(v = 100, lty = 3, col = "grey40")
    lines(xx, z$fitted_rate, col = "#006D77", lwd = 2)
    lines(xx, z3$fitted_rate, col = "#D55E00", lwd = 2, lty = 2)
    points(xx, z$observed_rate, pch = 21, bg = "black", col = "black", cex = sqrt(z$n / max(z$n)) * 1.9)
    legend("topleft", c("Asignación observada por bin", "Logit continuo lineal", "Logit continuo cúbico"),
      pch = c(21, NA, NA), pt.bg = "black", lty = c(NA, 1, 2), lwd = c(NA, 2, 2),
      col = c("black", "#006D77", "#D55E00"), bty = "n", cex = .78)
  }
  mtext("Diagnósticos descriptivos separados: no estiman un efecto ni prueban la existencia o ausencia de salto.",
    side = 1, outer = TRUE, line = 1, cex = .83)
}
fig_path <- file.path(processed_dir, "diagnostics/lotta_assignment_observed_smooth")
png(paste0(fig_path, ".png"), width = 2000, height = 1000, res = 170)
draw_assignment(); dev.off()
pdf(paste0(fig_path, ".pdf"), width = 12, height = 6, useDingbats = FALSE)
draw_assignment(); dev.off()

draw_convergence <- function() {
  zz <- merge(diagnostics[variable == "j"], plan[, .(fit_id, spec_index)], by = "fit_id")
  cols <- c("#A6CEE3", "#1F78B4", "#D55E00")
  labels <- sub("rule", "", final$fit_id)
  par(mfrow = c(1, 3), mar = c(4.5, 12, 4, 1), oma = c(3, 0, 0, 0))
  for (v in c("rhat", "ess_bulk", "ess_tail")) {
    values <- zz[[v]]
    threshold <- if (v == "rhat") 1.01 else 1000
    plot(1, 1, type = "n", xlim = range(c(values, threshold), finite = TRUE),
      ylim = c(10.6, .4), log = if (v == "rhat") "" else "x", yaxt = "n",
      ylab = "", xlab = switch(v, rhat = "Rhat de j", ess_bulk = "ESS central de j (escala log)", ess_tail = "ESS colas de j (escala log)"),
      main = switch(v, rhat = "Criterio <= 1.01", ess_bulk = "Criterio >= 1,000", ess_tail = "Criterio >= 1,000"))
    axis(2, at = seq_len(10), labels = labels, las = 1, cex.axis = .8)
    abline(v = threshold, lty = 3, col = "grey30")
    for (a in 1:3) {
      d <- zz[attempt == a]
      points(d[[v]], d$spec_index + (a - 2) * .16, pch = 16, col = cols[a])
    }
  }
  mtext("Intentos: 1 azul claro; 2 azul; 3 naranja. Ningún umbral se relaja tras observar las cadenas.",
    side = 1, outer = TRUE, line = 1, cex = .85)
}
conv_path <- file.path(processed_dir, "diagnostics/lotta_assignment_convergence")
png(paste0(conv_path, ".png"), width = 2700, height = 1500, res = 170)
draw_convergence(); dev.off()
pdf(paste0(conv_path, ".pdf"), width = 16, height = 9, useDingbats = FALSE)
draw_convergence(); dev.off()

markdown_table <- function(d) {
  d <- as.data.frame(d)
  header <- paste0("| ", paste(names(d), collapse = " | "), " |")
  separator <- paste0("| ", paste(rep("---", ncol(d)), collapse = " | "), " |")
  rows <- apply(d, 1, function(r) paste0("| ", paste(r, collapse = " | "), " |"))
  c(header, separator, rows)
}
jj <- merge(final[, .(fit_id, spec_index, attempt, status)],
  last_diagnostics[variable == "j", .(fit_id, rhat, ess_bulk, ess_tail)], by = "fit_id")
setorder(jj, spec_index)
jj[, `:=`(rhat = round(rhat, 4), ess_bulk = round(ess_bulk, 1), ess_tail = round(ess_tail, 1))]
display <- jj[, .(Ajuste = fit_id, Intentos = attempt, Estado = status,
  `Rhat de j` = rhat, `ESS central de j` = ess_bulk, `ESS en colas de j` = ess_tail)]
accepted <- sum(final$status == "completed")
aux_bad <- last_diagnostics[required_for_acceptance == FALSE & passed == FALSE, .N]
note <- c("# Piloto de asignación LoTTA: ejecución y diagnóstico",
  "", paste("Generado:", format(Sys.time(), tz = "UTC", usetz = TRUE)), "",
  sprintf("Se ejecutaron %d ajustes de MCMC para diez especificaciones predefinidas. %d de diez cumplen conjuntamente el criterio fijado de Rhat ≤ 1.01 y ESS central/colas ≥ 1,000 para c y j (sólo j cuando el corte es fijo).", nrow(attempts), accepted), "",
  if (accepted == 0) "No se acepta ningún posterior como resultado inferencial. Las medias e intervalos conservados en los archivos de diagnóstico no deben utilizarse para afirmar la ubicación o el tamaño del salto. El fracaso de mezcla del muestreador tampoco demuestra ausencia de discontinuidad en la asignación." else
    "Sólo las especificaciones con estado completed satisfacen el criterio predefinido; las demás se conservan exclusivamente como diagnóstico. Los parámetros auxiliares se reportan por separado.", "",
  "Este piloto utiliza exclusivamente la asignación/convenio y la población histórica de las reglas 2019 y 2020. No incluye outcomes ni identifica el efecto de la retirada de 2021. Se conserva el universo 55–145 mil habitantes con municipios asignados y no asignados debajo de 100 mil; la variable recibida en el panel equivale a asignación positiva, no a ministración bancaria o ejercicio.", "",
  markdown_table(sample_summary[, .(Regla = rule_year, Municipios = municipalities,
    `Menos de 100 mil` = n_left, `Asignados debajo` = treated_left, `Desde 100 mil` = n_right,
    `Asignados desde 100 mil` = treated_right)]), "",
  "## Especificación y criterios",
  "", "LoTTA 0.1.0, commit 1fc3a9204828502e0f6ceb3aa03d412d2b1bdbc3; modelo oficial de asignación Bernoulli independiente y monótono. No modela dependencia entre municipios del mismo estado. El salto j tiene prior uniforme entre eta y 1: su positividad es impuesta, no una prueba de salto.", "",
  "Se ajustan por regla tres priors de salto eta = .05, .10 y .20 con corte uniforme 90–110 mil, un corte fijo de 100 mil con eta = .10 y corte uniforme 95–105 mil con eta = .10. Se fijan normalize=TRUE y n_min=25. Cada ajuste tiene cuatro cadenas; el intento 1 usa 2,000 iteraciones de adaptación, 5,000 de descarte inicial y 10,000 draws por cadena; los intentos 2 y 3 duplican y cuadruplican esas cantidades sólo si falla Rhat/ESS. La semilla es 20261005 + 100 × índice de especificación + intento. Se retienen todos los intentos y se permite un máximo de tres.", "",
  markdown_table(display), "",
  sprintf("En los últimos intentos, c satisface sus tres umbrales en %d de ocho especificaciones con corte desconocido; j los satisface en %d de diez. La aceptación requiere los parámetros conjuntamente, de modo que la mezcla de c aislada no valida su posterior marginal.", last_diagnostics[variable == "c" & passed == TRUE, .N], last_diagnostics[variable == "j" & passed == TRUE, .N]), "",
  sprintf("En los últimos intentos hay %d diagnósticos auxiliares que no alcanzan los mismos umbrales. Los diagnósticos se calculan por parámetro combinando cuatro cadenas; las trazas muestran cada cadena; no se ocultan por el estado de c/j.", aux_bad), "",
  "## Posprocesamiento y comprobación predictiva",
  "", "La primera tanda guardó posteriores nativos completos pero falló al reconstruir probabilidades de PPC porque CODA transmite seis cifras significativas. La adenda lotta_assignment_ppc_repair_2026_10_05.md documenta una reparación exclusivamente numérica, con cota derivada del redondeo. Los request/native/result originales permanecen intactos; el resultado del intento 1 se reprocesó a un archivo nuevo con hashes separados y diagnósticos idénticos. Ninguna extensión se activó por el error de PPC. El archivo lotta_assignment_coda_format_evidence.txt documenta además la escritura de CODA en la fuente JAGS y una comprobación compilada del formato con la misma herramienta C++ del runtime.", "",
  sprintf("En todos los PPC disponibles la corrección máxima a [0,1] es %.8g y la mayor razón exceso/cota derivada es %.6f. Los draws con posible reclasificación por cuantización del corte suman %d; los de nudos suman %d, contabilizados dentro de cada ajuste/intento. Estas sumas no representan draws únicos entre ajustes.",
    max(ppc$max_probability_adjustment), max(ppc$max_excess_to_derived_bound),
    sum(ppc$ambiguous_cut_draws), sum(ppc$ambiguous_knot_draws)), "",
  "Los PPC usan 500 posiciones equiespaciadas por cadena y semilla de ajuste + 50,000. Publican tasas esperadas, réplicas y discrepancias por intervalos de 10 mil habitantes, con extremos de 55–60 y 140–145 mil. Su interpretación estadística exige convergencia; aquí sirven para verificar reconstrucción y describir los draws retenidos, sin validar el modelo por sí mismos.", "",
  "## Diagnósticos continuos separados",
  "", "Se conservan ambos logit sin salto, lineal y cúbico, con x = (población − 100000) / 10000. La figura observed_smooth muestra fracciones observadas (tamaño de punto proporcional a raíz del n del bin) y probabilidades ajustadas agregadas a los mismos bins. No se escoge uno mediante AIC ni se interpretan como test definitivo de presencia/ausencia de discontinuidad. Ambos logit cúbicos emitieron advertencia de probabilidades numéricamente 0 o 1, preservada en nojump_models.", "",
  markdown_table(smooth_models[, .(Regla = rule_year, Grado = degree, Estado = status,
    Devianza = round(deviance, 4), Advertencia = warnings)]), "",
  "## Archivos y alcance",
  "", "Código de estimación: Codigo/04_analysis/66_lotta_assignment_pilot.R. Plan: Datos/metadata/lotta_pilot_analysis_plan_2026_10_05.md. Cada carpeta de posterior conserva request, native, result y traza por intento; los agregados attempts, chain_diagnostics, posterior_summary y final_status distinguen estado e inference_eligible. Los manifiestos fijan entradas, código, fuente oficial, ejecutable JAGS y paquetes. Este informe se reproduce ejecutando Codigo/05_figures_tables/66_lotta_assignment_diagnostics.R; no vuelve a ajustar modelos.", "",
  "El siguiente paso metodológico requiere resolver y verificar el comportamiento del muestreador oficial antes de interpretar sus posteriores, y mantener una estrategia causal propia para la desaparición de FORTASEG. Ni un corte bien localizado ni un salto de asignación válido bastan para justificar exclusión o estabilidad del contrafactual después de 2020.")
writeLines(note, file.path(processed_dir, "diagnostics/lotta_assignment_execution_note_2026_10_05.md"))

code_path <- file.path(root, "Codigo/05_figures_tables/66_lotta_assignment_diagnostics.R")
historical_report_path <- file.path(processed_dir, "models/lotta_assignment_posterior/code_revisions/lotta_assignment_report.R")
report_files <- c(code_path, historical_report_path, file.path(root, "Codigo/04_analysis/66_lotta_assignment_pilot.R"),
  file.path(root, "Datos/metadata/lotta_pilot_analysis_plan_2026_10_05.md"),
  file.path(root, "Datos/metadata/lotta_runtime_2026_10_05.json"),
  file.path(root, "Codigo/utils/00_helpers.R"),
  list.files(file.path(processed_dir, "models/lotta_assignment_posterior/code_revisions"), pattern = "^66_initial_.*\\.R$", full.names = TRUE),
  list.files(file.path(processed_dir, "models/lotta_assignment_posterior"), pattern = "trace.*\\.png$", full.names = TRUE, recursive = TRUE),
  list.files(file.path(processed_dir, "models/lotta_assignment_posterior"), pattern = "\\.rds$", full.names = TRUE, recursive = TRUE),
  list.files(file.path(processed_dir, "models"), pattern = "^lotta_assignment_.*\\.(csv|parquet)$", full.names = TRUE),
  list.files(file.path(processed_dir, "diagnostics"), pattern = "^lotta_assignment_.*\\.(csv|parquet|png|pdf|md|txt)$", full.names = TRUE))
report_files <- report_files[!grepl("lotta_assignment_final_manifest", report_files)]
write_tabular(data.table(path = sub(paste0(root, "/"), "", report_files, fixed = TRUE),
  md5 = unname(tools::md5sum(report_files)), bytes = file.info(report_files)$size),
  "diagnostics/lotta_assignment_final_manifest")
