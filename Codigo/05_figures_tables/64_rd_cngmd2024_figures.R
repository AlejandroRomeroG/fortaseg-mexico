source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
load_required_packages(c("data.table", "ggplot2"))
read_result <- function(suffix) fread(file.path(processed_dir, "models", paste0("rd_cngmd2024_", suffix, ".csv")))
est <- read_result("estimates")
primary <- est[spec == "reference"]
outcome_order <- c("budget_log", "budget_pc", "payroll_pc", "personnel", "cup", "training")
primary <- primary[match(outcome_order, outcome_id)]
stopifnot(nrow(primary) == 6L, nrow(est) == 36L)
labels <- c("Security budget\nlog(1 + real MXN per capita)",
            "Security budget\nreal MXN per capita",
            "Security personnel spending\nreal MXN per capita",
            "Security personnel\nper 100,000 residents",
            "Personnel with valid CUP\nper 100,000 residents",
            "People completing training\nper 100,000 residents")
primary[, label := factor(labels, levels = labels)]
primary[, sample := paste0("N = ", n_left + n_right)]
p <- ggplot(primary, aes(estimate_bc, sample)) +
  geom_vline(xintercept = 0, color = "#64748b", linetype = 2, linewidth = .4) +
  geom_errorbar(aes(xmin = ci_low, xmax = ci_high), orientation = "y", width = .15,
                color = "#0f4c81", linewidth = .7) +
  geom_point(color = "#0f4c81", size = 2.7) +
  facet_wrap(~label, ncol = 2, scales = "free") +
  labs(title = "Resources and police capacity after FORTASEG withdrawal",
       subtitle = "Changes in the population-threshold discontinuity; extended CNGMD follow-up through 2024",
       x = "Change in discontinuity (panel-specific units and scales)", y = NULL,
       caption = "Budget/personnel spending: mean 2021–2024 minus mean 2019–2020. Capacity: mean of 2022 and 2024 minus 2020.\nBias-corrected local linear estimates; h = 30k, b = 45k, state clusters, pointwise robust 95% intervals.\nEach outcome uses a balanced sample and fixed rule-2020 population. Budget includes external contributions.") +
  theme_minimal(base_size = 11) +
  theme(panel.grid.minor = element_blank(), panel.grid.major.y = element_blank(),
        strip.text = element_text(face = "bold"),
        plot.title = element_text(face = "bold", size = 14),
        plot.caption = element_text(hjust = 0, size = 9, color = "#475569"),
        plot.margin = margin(14, 18, 14, 14))
ggsave(file.path(root, "LaTeX/figures/models/rd_cngmd2024_intervals.png"), p,
       width = 11.5, height = 7.7, dpi = 320, bg = "white")

short <- c("Security budget, log(1+pc)", "Security budget, pesos pc",
           "Personnel spending, pesos pc", "Security personnel", "Personnel with valid CUP", "People completing training")
table <- c("\\begin{table}[H]", "\\centering", "\\small",
           "\\caption{Extended CNGMD resources and capacity contrasts}",
           "\\label{tab:rd-cngmd2024}", "\\setlength{\\tabcolsep}{3pt}",
           "\\begin{tabular}{lrrrrrr}", "\\toprule",
           "Outcome & Estimate & Robust 95\\% CI & $p$ & Holm $p$ & $N_-$ & $N_+$ \\\\", "\\midrule")
for (i in seq_len(nrow(primary))) {
  z <- primary[i]
  table <- c(table, sprintf("%s & %.2f & [%.2f, %.2f] & %.3f & %.3f & %d & %d \\\\",
    short[i], z$estimate_bc, z$ci_low, z$ci_high, z$p_value, z$p_holm_six, z$n_left, z$n_right))
}
table <- c(table, "\\bottomrule", "\\end{tabular}", "\\vspace{0.35em}",
           "\\begin{minipage}{0.99\\textwidth}", "\\footnotesize",
           "Notes: Budget and personnel spending compare mean 2021--2024 with mean 2019--2020. Personnel, certification and training compare the mean of 2022 and 2024 with 2020. Each outcome requires all its calendar observations. Monetary values are in real-2020 pesos per fixed-rule resident; capacity counts are per 100,000 fixed-rule residents. Local linear estimates use the historical 2020 population rule, triangular weights, $h=30,000$, quadratic bias correction with $b=45,000$, and state-clustered nearest-neighbor robust inference. Estimates are bias corrected; intervals are pointwise. Holm covers all six outcomes. Budget includes external contributions. Training counts unique people and excludes the Programa Rector de Profesionalizaci\\'on (PRP); it does not measure training quality. Complete-case selection and counterfactual continuity remain identifying restrictions.",
           "\\end{minipage}", "\\end{table}")
writeLines(table, file.path(root, "LaTeX/tables/rd_cngmd2024_results.tex"))

spanish <- c("Presupuesto seguridad, log(1+pc)", "Presupuesto seguridad, pesos pc",
             "Capítulo 1000 seguridad, pesos pc", "Personal de seguridad por 100 mil",
             "Personal con CUP vigente por 100 mil", "Personas formadas por 100 mil")
memo <- c("# CNGMD: recursos y capacidades después de retirar FORTASEG", "",
          "Extensión exploratoria fechada el 9 de septiembre de 2026. Generada por el script 64 a partir del constructor 62 y el estimador 63. El plan se escribió antes de estimar estos resultados nuevos, con conocimiento de análisis anteriores.", "",
          sprintf("Ninguno de los seis resultados principales excluye cero al 95%%. Tampoco lo hace ninguna de las %d especificaciones posteriores prefijadas sin ajuste: el menor p nominal es %.4f. El nuevo censo mejora la medición del gasto y permite seguir las capacidades hasta 2024, pero no establece ni deterioro ni compensación completa tras el retiro.", nrow(est), min(est$p_value)), "",
          "## Resultados", "",
          "Formas reducidas en el umbral de la regla 2020; h=30 mil, b=45 mil, local lineal, corrección cuadrática de sesgo e inferencia robusta agrupada por estado. Presupuesto/nómina: promedio 2021–2024 menos 2019–2020; capacidades: promedio de 2022 y 2024 menos 2020. En cada resultado se usa exactamente la misma muestra completa para las sensibilidades temporales.", "",
          "| Resultado | Estimación | IC95% puntual | p | p Holm seis | N debajo / arriba |",
          "|---|---:|---:|---:|---:|---:|")
for (i in seq_len(nrow(primary))) {
  z <- primary[i]
  memo <- c(memo, sprintf("| %s | %.3f | [%.3f, %.3f] | %.4f | %.4f | %d / %d |",
                         spanish[i], z$estimate_bc, z$ci_low, z$ci_high,
                         z$p_value, z$p_holm_six, z$n_left, z$n_right))
}
av <- read_result("availability")
pre <- read_result("preperiod")
first <- read_result("first_stages")[spec == "reference"]
memo <- c(memo, "", "## Medición y selección", "",
  "El presupuesto ejercido reportado al CNGMD incluye aportaciones estatales, federales y privadas. No se vuelve a sumar esas aportaciones al total. Un aumento de este resultado no demostraría sustitución con recursos propios; la financiación requiere un desglose separado. El capítulo 1000 comprende remuneraciones y prestaciones, no sólo salario base.", "",
  "El personal incluye las categorías administrativas y de apoyo adscritas a la institución. CUP vigente es un stock de certificación. Formación cuenta personas únicas que concluyeron acciones durante el año, excluyendo el Programa Rector de Profesionalización; no es un indicador de calidad ni un sustituto de formación inicial/CUP. Se corrige la advertencia anterior de participaciones duplicadas: correspondía a cuadros por tema, no a los totales seleccionados.", "",
  "El presupuesto total NA se conserva faltante; no se imputa como cero. Los ceros estructurales de capítulos y categorías se conservan con estado separado. NSS/ND/NP nunca se convierten en cero. No se filtra por existencia de institución en 2024. El archivo de aplicabilidad se usa para diagnosticar la medición.", "",
  "La auditoría corrigió 180 ceros derivados en 45 municipios con situación institucional no identificada en 2024: ahora son faltantes, sin modificar ceros numéricos explícitos ni proyectar la situación a otros años. Todos quedan fuera de h30/b45; las seis estimaciones principales son idénticas antes y después. La corrección y los resultados anteriores se preservan en la adenda y sus snapshots; cambia únicamente parte de la sensibilidad amplia.", "",
  sprintf("Los seis diagnósticos de disponibilidad completa arrojan p entre %.3f y %.3f; no rechazar continuidad no prueba que la selección sea ignorable. Presupuesto retiene 97 de 143 municipios en h, y capítulo 1000 sólo 74. Personal retiene 140, CUP 137 y formación 119. La escasa muestra fiscal limita precisión y alcance.", min(av$p_value), max(av$p_value)), "",
  sprintf("Los tres contrastes presupuestarios previos 2020−2019 en la misma muestra completa tienen p entre %.3f y %.3f. Sólo cubren un cambio previo y no prueban estabilidad temporal. Las primeras etapas de asignación en las muestras principales van de %.3f a %.3f; se reportan todos sus intervalos en rd_cngmd2024_first_stages.csv, sin normalizar estos resultados por un Wald.", min(pre$p_value), max(pre$p_value), min(first$estimate_bc), max(first$estimate_bc)), "",
  "Los valores extremos publicados de Tepic (18017) y la discrepancia entre total y capítulos en 14109 se conservan. Ambos municipios quedan fuera del ancho de estimación y del ancho de corrección de referencia. No se corrigen escalas, no se winsoriza y no se excluyen observaciones por sus resultados. Las nuevas claves municipales no se asignan arbitrariamente a sus municipios de origen; el inventario de no emparejados permanece visible.", "",
  "La prueba independiente detectó además Escuinapa (25009), fuera de h30 pero dentro de b45: su presupuesto publicado de 5.2/5.4 mil millones en 2023/2024 afecta la corrección de sesgo. La cuenta pública auditada tiene gasto municipal de escala muy inferior, aunque su concepto contable no sustituye el presupuesto institucional. Se conservaron los datos y se añadió un diagnóstico posterior al ajuste: 428 omisiones, una por cada municipio dentro de b45 en los tres resultados monetarios. Ninguna excluye cero al 95%; omitir Escuinapa mueve el presupuesto por habitante de 137.77 a 252.44 (p=0.05290). La [adenda de calidad](rd_cngmd2024_quality_addendum_2026_09_09.md) conserva fuentes y resultados; no se escoge una omisión como estimación principal.", "",
  "## Qué aporta al diseño", "",
  "Esta medición directa de gasto institucional evita depender exclusivamente de la identificación de partidas de seguridad en EFIPEM. La falta de una caída precisa aquí impide sostener que la desaparición redujo mecánicamente el presupuesto o el personal de todas las instituciones cercanas al corte. Tampoco identifica compensación: los intervalos admiten cambios de magnitud relevante. El efecto total local del paquete sólo puede interpretarse causalmente bajo restricciones de continuidad y evolución contrafactual; incorporar nuevas olas no elimina esas restricciones.", "",
  "El CNGMD 2019 contiene presupuesto y personal de 2018, pero con diferencias en instrucciones sobre mando único y aportaciones. Fue auditado y documentado, no incorporado a esta familia ni utilizado para escoger resultados. Los microdatos de mortalidad oficiales recuperables llegan a 2024; no se mezcla EDR2025 preliminar con este panel definitivo.", "",
  "## Reproducción", "", "```sh",
  "Rscript Codigo/03_build_panel/62_rd_cngmd2024_inputs.R",
  "Rscript Codigo/04_analysis/63_rd_cngmd2024.R",
  "Rscript Codigo/04_analysis/65_rd_cngmd_budget_influence.R",
  "Rscript Codigo/tests/07_validate_rd_cngmd2024.R",
  "Rscript Codigo/05_figures_tables/64_rd_cngmd2024_figures.R", "```", "",
  "Las fuentes, diccionarios y comparabilidad están en [la auditoría documental](new_mechanisms_2026_09_09/source_comparability_note.md). Datos, muestras, primeros estadios, disponibilidad, preperiodos y especificaciones completas se conservan en los archivos con prefijo rd_cngmd2024. Los microdatos y estimaciones anteriores permanecen intactos.", "",
  "Fuentes primarias: [CNGMD2025](https://www.inegi.org.mx/programas/cngmd/2025/), [cuestionario2025 M3S1](https://www.inegi.org.mx/contenidos/programas/cngmd/2025/doc/cngmd_2025_m3s1.pdf), [cuestionario2023](https://www.inegi.org.mx/contenidos/programas/cngmd/2023/doc/cngmd_2023_m3s1.pdf), [cuestionario2021](https://www.inegi.org.mx/contenidos/programas/cngmd/2021/doc/cngmd_2021_m3.pdf).")
writeLines(memo, file.path(root, "Datos/metadata/rd_cngmd2024_results_2026_09_09.md"))
message("Generated CNGMD table, figure and results note.")
