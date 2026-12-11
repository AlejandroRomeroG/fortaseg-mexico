# Ejecutar desde la raíz tras los scripts 95, 96, 96b y 97.
source("Codigo/utils/00_helpers.R", encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("data.table", "ggplot2", "ragg"))
out <- file.path(root, "output", "tabasco_2022_2026_11_28")
get_table <- function(name) {
  path <- file.path(out, paste0(name, ".csv"))
  cols <- intersect(names(fread(path, nrows = 0)), "cvegeo")
  fread(path, colClasses = list(character = cols), na.strings = "NA", encoding = "UTF-8")
}
num <- function(x, digits = 2L) sub("^-", "−", formatC(x, digits = digits, format = "f"))
signed <- function(x) ifelse(x > 0, paste0("+", num(x)), num(x))
md <- function(tab) {
  line <- function(x) paste0("| ", paste(x, collapse = " | "), " |")
  c(line(names(tab)), line(rep("---", ncol(tab))), apply(as.data.frame(tab), 1, line), "")
}
units <- get_table("municipal_contributions")
period <- get_table("period_contributions")
hist <- get_table("gap_decomposition")
single <- get_table("audited_single_donor")
focal <- get_table("focal_line_diagnostic")[year == 2022L]
items <- get_table("municipal_items")
detail <- get_table("item_contributions")
item <- get_table("item_summary")[year == 2022L]
revised_items <- get_table("tacotalpa_only_item_summary")[year == 2022L]
roster <- get_table("donor_roster_audit")[year == 2020L, .(cvegeo, audited_group)]
payroll <- get_table("payroll_reporting")[year %in% 2021:2023]
independent <- get_table("cngmd_comparison")

# Un renglón por municipio y partida, con NA en las contribuciones ajenas a cada muestra.
# Se conserva el cero que representa a un renglón ausente sólo junto con su indicador de origen.
export <- merge(items[year == 2022L, .(cvegeo, municipality, year, item_id, category_description,
  value_nominal, value_pc, source_rows, record_status)], roster, by = "cvegeo")
export <- merge(export, detail[year == 2022L, .(cvegeo, item_id, historical_component = component,
  historical_signed_weight = signed_weight, historical_contribution = contribution,
  historical_change_from_2021 = change_contribution)], by = c("cvegeo", "item_id"), all.x = TRUE)
audited_ids <- units[year == 2022L & component != "jonuta", .(cvegeo, corrected_signed_weight =
  fifelse(component == "tacotalpa", -1, signed_weight))]
base <- items[year %in% 2015:2020 & cvegeo %chin% audited_ids$cvegeo,
              .(corrected_baseline = mean(value_pc)), by = .(cvegeo, item_id)]
corrected <- merge(base, audited_ids, by = "cvegeo")
export <- merge(export, corrected, by = c("cvegeo", "item_id"), all.x = TRUE)
export[, corrected_contribution := corrected_signed_weight * (value_pc - corrected_baseline)]
stopifnot(nrow(export) == 17L * 9L, !anyDuplicated(export, by = c("cvegeo", "item_id")),
          sum(is.finite(export$historical_contribution)) == 12L * 9L,
          sum(is.finite(export$corrected_contribution)) == 11L * 9L)
check_items <- merge(export[, .(v = sum(corrected_contribution, na.rm = TRUE)), by = item_id],
                     revised_items, by = "item_id")
stopifnot(max(abs(check_items$v - check_items$gap)) < 1e-8)
setorder(export, cvegeo, item_id)
fwrite(export, file.path(out, "municipio_partida_2022.csv"), na = "NA")

components <- c(assigned = "Diez asignados en 2020", jonuta = "Jonuta",
                tacotalpa = "Tacotalpa", total = "Total")
h <- hist[year == 2022L]
a <- single[year == 2022L]
breakdown <- period[, .(Componente = unname(components[component]),
  `Aporte a la brecha 2022` = signed(gap_component_2022),
  `% de la brecha` = num(100 * gap_component_2022 / h$gap, 1),
  `Cambio 2021–22` = signed(change_2021_to_2022), `Cambio 2022–23` = signed(change_2022_to_2023))]
levels <- dcast(units[year %in% 2021:2023], cvegeo ~ year, value.var = "spending_pc")
mt <- merge(units[year == 2022L], levels, by = "cvegeo")[order(component, cvegeo)]
municipal_table <- mt[, .(Municipio = municipality, `Grupo original` = fifelse(component == "assigned", "Asignado", "Donante"),
  `Peso en su grupo (%)` = num(100 * unit_weight, 2), `Gasto 2021` = num(`2021`),
  `Gasto 2022` = num(`2022`), `Gasto 2023` = num(`2023`),
  `Aporte a brecha 2022` = signed(contribution), `Aporte al cambio 2021–22` = signed(change_contribution))]
it <- merge(item, revised_items[, .(item_id, audited_gap = gap)], by = "item_id")[order(-abs(gap))]
item_table <- it[, .(Partida = category_description, Asignados = signed(assigned), Jonuta = signed(jonuta),
  Tacotalpa = signed(tacotalpa), `Brecha original` = signed(gap), `Brecha corregida` = signed(audited_gap))]
item_table <- rbind(item_table, data.table(Partida = "Total", Asignados = signed(h$assigned_contribution),
  Jonuta = signed(h$jonuta_contribution), Tacotalpa = signed(h$tacotalpa_contribution),
  `Brecha original` = signed(h$gap), `Brecha corregida` = signed(a$gap)))
state_counts <- payroll[, .(cuentas = sum(expenditure_return),
  con_partida = sum(named_security_nominal > 0), todo_en_diversas = sum(diverse_nominal == parent_nominal)),
  by = year][order(year)]
target <- independent[order(cvegeo, year)]
target <- merge(target, items[year %in% 2021:2023 & description_key == "seguridad publica y transito",
                             .(cvegeo, year, record_status)], by = c("cvegeo", "year"))
pay_table <- target[, .(Municipio = municipality, Año = year, `Total remuneraciones` = num(parent_nominal / 1e6),
  `Dependencias diversas` = num(diverse_nominal / 1e6),
  `Seguridad y tránsito` = fifelse(record_status == "absent_line", "Sin renglón", num(named_security_nominal / 1e6)))]
plot_data <- target[, .(municipality, year = factor(year), `Dependencias diversas` = diverse_nominal,
  `Seguridad pública y tránsito` = named_security_nominal,
  `Otras dependencias identificadas` = parent_nominal - diverse_nominal - named_security_nominal)]
plot_data <- melt(plot_data, id.vars = c("municipality", "year"), variable.name = "partida", value.name = "nominal")
stopifnot(all(plot_data$nominal >= 0), all(state_counts$cuentas == 17L))
fig <- ggplot(plot_data, aes(year, nominal / 1e6, fill = partida)) +
  geom_col(position = position_stack(reverse = TRUE), width = .64) + facet_wrap(vars(municipality), nrow = 1) +
  scale_fill_manual(values = c("Dependencias diversas" = "#a9b5bc", "Seguridad pública y tránsito" = "#10685f",
                               "Otras dependencias identificadas" = "#dfb26a")) +
  scale_y_continuous(expand = expansion(mult = c(0, .04))) +
  labs(title = "Cómo se desglosaron las remuneraciones municipales",
       subtitle = "La altura total de cada barra corresponde a la cuenta de remuneraciones al personal.",
       x = NULL, y = "Millones de pesos corrientes", fill = NULL,
       caption = "Fuente: EFIPEM municipal, INEGI. Una partida sin renglón no aparece en la barra.") +
  theme_minimal(base_size = 12) +
  theme(panel.grid.major.x = element_blank(), panel.grid.minor = element_blank(),
        plot.title = element_text(face = "bold"), strip.text = element_text(face = "bold", hjust = 0),
        plot.title.position = "plot", plot.caption.position = "plot", plot.caption = element_text(hjust = 0),
        legend.position = "bottom", legend.justification = "left")
ggsave(file.path(out, "registro_nomina.png"), fig, device = ragg::agg_png, width = 9.4,
       height = 4.6, units = "in", dpi = 170, bg = "white")

original <- focal[design == "full"]
revised <- focal[design == "omit_top"]
ratio <- 100 * original$payroll_item / original$total_gap
post <- single[stage == "withdrawal"]
observed_donors <- export[municipality %chin% c("Jonuta", "Tacotalpa"),
  .(payroll = sum(value_nominal[category_description == "Seguridad pública y tránsito"]),
    materials = sum(value_nominal[category_description == "Materiales de seguridad pública"]),
    total = sum(value_nominal)), by = municipality]
stopifnot(all(observed_donors$payroll + observed_donors$materials == observed_donors$total))
report <- c("# Tabasco en 2022 · Gasto municipal en seguridad y registro de la nómina", "",
  sprintf(paste("**La brecha de %s pesos de 2020 por habitante del ajuste original se concentra en el desglose de nómina.**",
                "La partida «Seguridad pública y tránsito» aporta %s (%s%% de la brecha neta).",
                "La comparación corregida con Tacotalpa arroja %s, de los cuales %s corresponden a esa partida.",
                "En Tacotalpa, el censo municipal documenta gasto de personal de la institución de seguridad antes, durante y después del año en que EFIPEM lo desglosó.",
                "El salto de 2022 no permite identificar una caída del gasto efectivo causada por el retiro de FORTASEG."),
          signed(h$gap), signed(original$payroll_item), num(ratio), signed(a$gap), signed(revised$payroll_item)), "",
  "## Quién aporta a la brecha", "",
  sprintf(paste("El cálculo original comparó diez de los once asignados en 2020 con Jonuta y Tacotalpa. Cunduacán quedó fuera por falta de una serie completa.",
               "En 2022 los diez asignados promediaron %s pesos por habitante. Los dos donantes, ponderados, registraron %s.",
               "Al añadir la diferencia previa de nivel (%s), el contrafactual original fue %s."),
          num(h$observed), num(h$donor_weighted), signed(h$baseline_gap), num(h$predicted)), "",
  md(breakdown),
  "El aporte a la brecha compara el gasto de cada municipio en 2022 con su propio promedio ponderado de 2015–2020. Se multiplica por su peso, con signo positivo para los asignados y negativo para los donantes. Las dos últimas columnas miden cuánto movió cada grupo la brecha entre años consecutivos. Un aporte negativo de un donante indica que su gasto registrado superó su propia referencia.", "",
  sprintf(paste("El gasto **registrado** de los asignados subió %s pesos por habitante de 2021 a 2022.",
    "Comalcalco, Huimanguillo y Cárdenas explican %s pesos de ese aumento en la media de los diez.",
    "La brecha se hizo más negativa porque la subida registrada en los dos municipios de comparación fue mayor."),
    num(h$assigned_change), num(mt[municipality %chin% c("Comalcalco", "Huimanguillo", "Cárdenas"), sum(change_contribution)])), "",
  md(municipal_table),
  "Los pesos suman 100% dentro de cada grupo. El gasto está en pesos de 2020 por habitante y usa la población histórica fija del diseño original. Un cero significa que el indicador no encontró gasto en sus nueve partidas en una cuenta de egresos disponible. [Desglose de los 17 municipios y nueve partidas de 2022](municipio_partida_2022.csv) · [Serie municipal 2015–2024](municipal_items.csv)", "",
  "## Qué partidas explican el resultado", "",
  "Cada celda mide el aporte de una partida a la brecha anual con la misma referencia previa y los mismos pesos de su diseño. Las tres columnas municipales descomponen el original. La última columna recalcula cada partida con Tacotalpa como única referencia. Las cifras pueden diferir en un centavo por redondeo.", "",
  md(item_table),
  sprintf(paste("En montos observados de 2022, los %s millones de pesos corrientes identificados en Jonuta corresponden íntegramente a remuneraciones de seguridad y tránsito.",
    "En Tacotalpa, de %s millones en las nueve partidas, %s corresponden a remuneraciones y %s a materiales de seguridad pública."),
    num(observed_donors[municipality == "Jonuta", total] / 1e6),
    num(observed_donors[municipality == "Tacotalpa", total] / 1e6),
    num(observed_donors[municipality == "Tacotalpa", payroll] / 1e6),
    num(observed_donors[municipality == "Tacotalpa", materials] / 1e6)), "",
  sprintf(paste("Conservando los pesos y retirando sólo la partida salarial, las otras ocho partidas aportan en conjunto %s pesos en el cálculo original y %s en el corregido.",
    "El importe neto contiene compensaciones entre materiales, prendas y otros conceptos. Esta operación localiza la procedencia contable de la brecha."),
    signed(original$other_items), signed(revised$other_items)), "",
  "## Qué cambió en el registro", "",
  sprintf(paste("En 2021, los %d municipios registraron todas las remuneraciones al personal en «Dependencias diversas».",
    "En 2022, %d de 17 distinguieron la nómina de seguridad y tránsito, incluidos Jonuta, Tacotalpa y tres de los diez asignados (Cárdenas, Comalcalco y Huimanguillo).",
    "En 2023 lo hicieron %d de 17. El cuestionario nacional mantuvo la clave 1130 en los tres ejercicios. La diferencia observable es el nivel de desglose de las cuentas publicadas.",
    "[Cuestionarios de INEGI y fuentes municipales](FUENTES_CONTABLES.md)"), state_counts$todo_en_diversas[1], state_counts$con_partida[2], state_counts$con_partida[3]), "",
  "Millones de pesos corrientes. El total cubre todas las dependencias municipales. Las dos columnas siguientes muestran las partidas relevantes para este contraste.", "",
  md(pay_table), "![Composición de las remuneraciones en Jonuta y Tacotalpa, 2021 a 2023](registro_nomina.png)", "",
  sprintf(paste("**Tacotalpa.** En el Censo Nacional de Gobiernos Municipales (CNGMD) los servicios personales de la institución de seguridad ascienden a %s, %s y %s millones de pesos corrientes en 2021, 2022 y 2023.",
    "El valor de 2022 coincide al peso con EFIPEM. Al mismo corte de septiembre, la Dirección de Seguridad Pública ejerció 23.72, 23.97 y 25.62 millones.",
    "Estas dos series confirman continuidad del gasto durante los dos años sin renglón salarial específico en EFIPEM. [Comparación con el CNGMD](cngmd_comparison.csv) · [Informes trimestrales, con páginas](FUENTES_CONTABLES.md)"),
    num(target[municipality == "Tacotalpa", cngmd_security_payroll_spending_nominal[1] / 1e6]),
    num(target[municipality == "Tacotalpa", cngmd_security_payroll_spending_nominal[2] / 1e6]),
    num(target[municipality == "Tacotalpa", cngmd_security_payroll_spending_nominal[3] / 1e6])), "",
  "**Jonuta.** A septiembre la Dirección de Seguridad Pública ejerció 18.77 millones de pesos en 2021 y 18.84 en 2022. El cabildo modificó el nombre del anexo de plazas de seguridad para incluir tránsito. Los acuerdos no cuantifican un traslado contable. La dirección incluye gasto distinto de nómina y el municipio registra tránsito en otra unidad. Sigue abierta la proporción exacta del salto atribuible a reclasificación. [Acuerdos y cuentas municipales](FUENTES_CONTABLES.md)", "",
  "## Corrección del padrón y alcance para el artículo", "",
  "El análisis anterior clasificó a Jonuta como nunca asignado porque utilizó el listado inicial de 2018. El convenio federal posterior registró 10 millones de pesos convenidos para Jonuta. Tras cotejar los 85 registros municipio-año de Tabasco en 2016–2020, la cobertura documentada pasa de 66 a 67 de 85. Jonuta pertenece al grupo de beneficiarios previos sin asignación en 2020. Tacotalpa es el único comparador que cumple el criterio original. La evidencia acredita la asignación convenida. [Convenio federal, cláusula segunda](https://dof.gob.mx/nota_detalle_popup.php?codigo=5519085) · [Auditoría de los 17 municipios](AUDITORIA_DONANTES.md)", "",
  sprintf(paste("Con ese padrón, los asignados aportan %s y Tacotalpa %s a la brecha de %s de 2022.",
     "De 2021 a 2024 las brechas son %s, %s, %s y %s. La media es %s, mientras que los tres años distintos de 2022 promedian %s.",
     "Es una comparación descriptiva con un solo municipio y años previos equiponderados. El intervalo municipal y la prueba de Holm del ajuste anterior de dos donantes quedan retirados para Tabasco.",
     "La discontinuidad de medición en ese único comparador impide atribuir al retiro la magnitud de 2022. [Cálculo con Tacotalpa](audited_single_donor.csv)"),
     signed(a$assigned_contribution), signed(a$tacotalpa_contribution), signed(a$gap),
     signed(post$gap[1]), signed(post$gap[2]), signed(post$gap[3]), signed(post$gap[4]),
     signed(mean(post$gap)), signed(mean(post[year != 2022, gap]))), "",
  "## Reproducción", "",
  "Desde la raíz del proyecto, con los insumos locales de la réplica estatal y Poppler disponibles.", "",
  "```sh", "Rscript Codigo/04_analysis/95_tabasco_efipem_items.R", "Rscript Codigo/04_analysis/96_tabasco_sdid_decomposition.R",
  "Rscript Codigo/04_analysis/96b_tabasco_donor_audit.R", "Rscript Codigo/04_analysis/97_tabasco_item_decomposition.R",
  "Rscript Codigo/tests/18_validate_tabasco_2022.R", "Rscript Codigo/05_figures_tables/98_tabasco_2022_results.R", "```", "",
  "El archivo de 2022 contiene las 153 combinaciones de los 17 municipios y nueve partidas. Incluye montos nominales, pesos de 2020 por habitante, estado del registro, grupo auditado y las contribuciones de cada diseño. Una celda de contribución ausente identifica municipios fuera de la comparación respectiva. En la serie completa se distingue también la falta de cuenta de egresos. [Partidas y aportes de 2022](municipio_partida_2022.csv) · [Renglones originales identificados](reported_security_lines.csv) · [Conciliación con el indicador anterior](fiscal_reconciliation.csv) · [Pesos y contribuciones municipales](municipal_contributions.csv) · [Detalle anual por municipio y partida del cálculo original](item_contributions.csv)")
writeLines(report, file.path(out, "RESULTADOS.md"), useBytes = TRUE)
