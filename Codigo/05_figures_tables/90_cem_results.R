# Nota de resultados generada con las salidas de 88.
library(data.table)
out <- file.path("output", "cem_fortaseg_2026_11_27")
read_table <- function(name) fread(file.path(out, paste0(name, ".csv")), na.strings = "NA")
support <- read_table("support")
results <- read_table("estimates")
rd <- read_table("rd_estimates")
influence <- read_table("rd_influence")
twfe <- read_table("twfe_original_window")
annual <- read_table("annual_estimates")
matches <- read_table("membership")
curve <- read_table("cck_attempts")
table_md <- function(d) {
  number <- function(v) if (is.numeric(v) && !is.integer(v)) {
    ifelse(is.finite(v), formatC(v, digits = 2, format = "f"), "—")
  } else ifelse(is.na(v), "—", as.character(v))
  d <- lapply(as.data.frame(d), number)
  row <- function(x) paste0("| ", paste(x, collapse = " | "), " |")
  c(row(names(d)), row(rep("---",length(d))), apply(as.data.frame(d), 1, row), "")
}
label <- c(security_ihs = "Gasto IHS", narcomenudeo = "Narcomenudeo", homicide_inegi = "Homicidio INEGI",
           homicide_sesnsp = "Homicidio SESNSP", all_political_events = "Eventos políticos registrados")
s <- support[scope == "national" & outcome %in% names(label) &
  ((sample == "eligible" & design == "main") | sample == "cem"),
  .(Resultado = label[outcome], Regla = ifelse(sample == "eligible","Elegible",design),
    Receptores = recipients, Controles = controls, Entidades = states,
    `ESS controles` = ess_control, `Máxima |SMD|` = max_abs_smd)]
setnames(s, "Máxima |SMD|", "Máx. SMD absoluta")
e <- results[scope == "national" & design == "main" & model == "att_change" & window == "full" &
    contrast == "post_pre" & outcome %in% names(label)]
cols <- c("eligible","retained","cem")
points <- dcast(e[sample %in% cols], outcome ~ sample, value.var = "estimate")
ci <- e[sample == "cem", .(outcome, `IC inferior estatal` = state_cluster_ci_low,
                          `IC superior estatal` = state_cluster_ci_high)]
points <- merge(points, ci, by = "outcome")
points[, outcome := label[outcome]]
setcolorder(points, c("outcome",cols,names(ci)[-1]))
setnames(points, c("outcome",cols), c("Resultado","Elegible","Retenida sin pesos","CEM"))
placebo <- results[outcome %in% names(label) & scope == "national" & design == "main" &
  contrast == "placebo_pre" & model == "att_change" & window == "full" & sample %in% c("cem","eligible"),
  .(Resultado = label[outcome], Muestra = sample, Contraste = estimate,
    `IC inferior estatal` = state_cluster_ci_low, `IC superior estatal` = state_cluster_ci_high)]
local <- rd[outcome %in% c("security_pc","security_log","inegi_homicide","sesnsp_homicide") & sample %in% c("original","retained","cem"),
 .(Ámbito = scope, Resultado = outcome, Muestra = sample, Debajo = left, Encima = right,
   Salto = estimate_bc, `IC inferior` = ci_low, `IC superior` = ci_high, `p Holm (6)` = p_holm_six)]
fiscal_influence <- influence[outcome %in% c("security_pc","security_log"), .(
  Medida = ifelse(outcome == "security_pc", "Pesos por habitante", "Log(1 + gasto)"),
  Contraste = fcase(contrast == "pre_active_change", "Cambio previo",
    omitted_state == "11", "Retiro sin Guanajuato", omitted_state == "25", "Retiro sin Sinaloa",
    omitted_state == "27", "Retiro sin Tabasco", default = "Retiro, todos"),
  Debajo = left_h, Encima = right_h, Salto = estimate_bc, `IC inferior` = ci_low,
  `IC superior` = ci_high, `p Holm (6)` = ifelse(is.finite(p_holm_six),
    formatC(p_holm_six, digits = 3, format = "f"), "—"))]
long <- twfe[scope == "national" & sample %in% c("original","retained","cem") &
      outcome %in% c("log1p_security_public_broad_expenditure_real_2020_pc","sesnsp_narcomenudeo",
                     "sesnsp_narcomenudeo_rate_100k"),
   .(Resultado = fcase(grepl("^log1p",outcome),"Gasto log(1+x)",
                      model == "ppml_offset","Narcomenudeo PPML",default = "Narcomenudeo por 100 mil"),
     Muestra = sample, Coeficiente = estimate, `EE municipal` = se_municipality,
     `EE estatal` = se_state, Observaciones = observations_fit)]
active <- annual[, .(Intentos = .N, `Puntos por intervalos` = sum(is.finite(estimate_bins_only)),
                     `Puntos con rango` = sum(is.finite(estimate_cem)),
                     `Con EE estatal y rango` = sum(is.finite(se_state))), by = .(universe, contrast)]
w <- results[scope == "national" & sample %in% c("eligible","cem") & model == "heterogeneous_slopes" &
   contrast == "post_pre" & window == "full" & design == "main" &
   outcome %in% c("security_ihs","narcomenudeo"), .(Resultado = label[outcome], Muestra = sample,
     Contraste = estimate, `EE estatal` = state_cluster_se, Estado = status)]
ss <- matches[scope == "national" & outcome == "narcomenudeo" & weight > 0 & design == "main",
              .(Receptores = sum(treated), Controles = sum(!treated), `Masa por brazo` = sum(weight)/2),
              by = .(Entidad = sprintf("%02d",as.integer(cve_ent)))]
msg <- c("# FORTASEG · Sensibilidad al emparejamiento municipal", "",
  "## Retiro de 2021", "",
  "En las ocho entidades de alta cobertura ninguna de las tres reglas produjo estratos con receptores de 2020 y municipios nunca asignados en la muestra balanceada. En el país, la principal conserva seis receptores y seis controles en tres entidades. Para narcomenudeo la brecha de población basal cae de 2.91 a 0.04 desviaciones estándar. Persiste una brecha de 0.51 en homicidio basal. Un control concentra la mitad de la masa de controles. Los resultados describen una población de menor tamaño y quedan sensibles a unos pocos municipios.", "",
  "Se comparan asignados en 2020 con nunca asignados entre 2016 y 2020. Los municipios que sólo participaron antes de 2020 tienen otra historia y quedan fuera. La dosis es la asignación federal convenida en 2020 como porcentaje del ingreso real medio 2017–2019 neto de FORTASEG. El padrón mide asignaciones. El grupo de casos incluye Ciudad de México, Baja California, Tabasco, Baja California Sur, Quintana Roo, Guanajuato, Colima y Sinaloa. Las alcaldías de Ciudad de México carecen del denominador fiscal de la dosis.", "",
  "### Balance y retención", "",
  "El máximo corresponde al valor absoluto más alto entre las brechas estandarizadas en log población, marginación, log(1 + ingreso por habitante) y log(1 + tasa de homicidio), todas de 2015. El denominador de cada SMD se fija en la muestra elegible de cada resultado y ámbito. ESS mide el número efectivo de controles bajo los pesos. main exige intersección de los rangos de población dentro del estado. fine refina las bandas y añade homicidio basal. bins_only usa las bandas principales sin recorte adicional de población.", "",
  table_md(s), "La distribución territorial de la muestra nacional principal para narcomenudeo es la siguiente.", "", table_md(ss),
  "![Balance y retención](diagnostico_balance_retencion.png)", "",
  "### Diferencias de cambios", "",
  "Cada municipio aporta su media de 2021–2024 menos su media de 2017–2020. En Votar entre Balas, la ventana anterior empieza en 2018. Las tasas se expresan por 100 mil y los eventos políticos en registros por municipio-año. El gasto IHS expresa la transformación anual asinh de pesos de 2020 por habitante. La columna retenida aísla el cambio por composición y la columna CEM añade los pesos.", "",
  table_md(points),
  "La dirección del contraste de narcomenudeo depende de la regla de emparejamiento. Con las mismas bandas y sin recorte adicional por población, el contraste es +27.09 por 100 mil en 16 receptores y 34 controles. La estimación principal de −2.67 corresponde a seis receptores. La diferencia muestra cuánto importa qué municipios aportan la comparación.", "",
  "Los intervalos estatales de la muestra principal usan tres entidades y dos grados de libertad. El intervalo fiscal puede estrecharse aun cuando caigan el tamaño efectivo y el número de estados. La inferencia es condicional al emparejamiento, con aproximación particularmente frágil en esta muestra. Los resultados VEB también dependen de un cambio de captura a partir de 2022. estimates.csv conserva 2021 y 2022–2024, junto con la referencia de los 17 pares del estudio anterior.", "",
  "#### Contraste previo", "",
  "Diferencia de cambios entre las medias de 2019–2020 y 2017–2018 (2018 para VEB). El programa estaba activo. Para el gasto fiscal el contraste cambia de signo y para el homicidio su incertidumbre crece. Estos diagnósticos dejan abierta la plausibilidad de tendencias paralelas bajo continuidad del programa.", "", table_md(placebo),
  "### Pendientes heterogéneas", "",
  "La parametrización de los scripts 69/72 permite interacciones de la participación y la intensidad con tres covariables basales. Se reproducen los contrastes originales sobre su muestra. Después del emparejamiento principal la matriz de regresores tiene rango insuficiente.", "", table_md(w),
  "### TWFE y PPML en las ventanas del script 25", "",
  "Los coeficientes corresponden a post × dosis en puntos porcentuales, con efectos municipales y estado por año, en la ventana disponible de cada resultado. El modelo PPML usa el conteo con log de población como offset. Los resultados detallados también identifican el soporte efectivo después de eliminar efectos fijos perfectamente predichos.", "", table_md(long),
  "### RD de retiro", "",
  "Cambio de la discontinuidad en 100 mil habitantes, con población histórica y comparación de 2021–2022 frente a 2019–2020. Se empareja por entidad, marginación e ingreso de 2015 a ambos lados del umbral. Se conserva la vía especial de asignación debajo del corte. Los puntos y los intervalos del cuadro incluyen corrección de sesgo. security_pc expresa pesos reales de 2020 por habitante y security_log corresponde a log(1 + gasto por habitante). El intervalo usa la varianza robusta de vecinos del diseño de referencia, condicional a los pesos. El balance sobre toda la ventana de 30 mil por lado tampoco garantiza balance justo en el umbral.", "", table_md(local),
  "En los casos, los dos resultados fiscales pasan el ajuste Holm por seis desenlaces en esta especificación. Catorce de los 18 municipios retenidos dentro de h pertenecen a Guanajuato. El cambio en gasto por habitante de −45.84 a −194.32 ocurre al seleccionar municipios y llega a −198.24 con los pesos. Las dos transformaciones usan los mismos registros fiscales. El ajuste por seis resultados cubre esta especificación local, mientras que la exploración comprende más diseños y ventanas. rd_balance.csv documenta las diferencias de covariables dentro de h, con y sin kernel triangular.", "",
  "#### Influencia de cada entidad y cambio previo", "",
  "Esta comprobación se añadió después de observar el resultado fiscal. Al omitir Guanajuato quedan dos municipios por lado, insuficientes para el ajuste local y su corrección de sesgo. Al omitir Sinaloa o Tabasco, el salto en pesos por habitante se mantiene cerca de −200. En escala logarítmica el intervalo y la conclusión después del ajuste múltiple son más sensibles a la exclusión de Sinaloa. El contraste previo compara los cambios de 2017–2018 a 2019–2020 a ambos lados del corte con la misma regla de selección. Para el gasto en pesos su intervalo es amplio e incluye cero. rd_influence.csv reporta los seis desenlaces y el ajuste Holm por separado en cada escenario.", "",
  table_md(fiscal_influence),
  "### Asignación anual y dosis positivas", "",
  "Los experimentos por año emparejan dentro del estado y de la historia binaria previa. Se reportan como dos contrastes separados la asignación frente a ausencia en el año y las dosis en los terciles extremos entre beneficiarios. Para cada año, annual_estimates.csv indica año previo, año del resultado, controles y cambios. Un municipio puede pasar a tener asignación en ejercicios posteriores. En esta rama la regla de rango exige que la población de cada receptor esté dentro del rango de los controles de su propio estrato.", "", table_md(active),
  "En las ocho entidades hay comparación entre asignados y no asignados en seis de las quince combinaciones de año y desenlace bajo la regla con rango. Sólo tres permiten calcular un error agrupado por estado. Ninguna de las 21 comparaciones de terciles positivos por ámbito conserva ambos grupos.", "",
  "### Curvas continuas y LoTTA", "",
  "cck_attempts.csv registra los intentos de recuperar las curvas de dosis del script 24. cck_curve.csv contiene los puntos que permiten los datos y la especificación. El contraste entre terciles de la rama anual tiene otro estimando que el ATET en dos dosis puntuales del DML. Las cadenas bayesianas de LoTTA se conservan como análisis propio de la discontinuidad. Reponderar su verosimilitud requeriría especificar un modelo distinto.", "",
  "Los ajustes puntuales nacionales emplean una media de cambio de controles ponderada para toda la muestra. Interpretar la curva en cada dosis exige que esa referencia sea válida también para los municipios con esa dosis. En la especificación principal quedan seis receptores con cinco términos de spline y un grado de libertad residual. Las bandas del estimador original corresponden a otra muestra y otro contrafactual.", "",
  table_md(curve[scope == "national", .(Resultado = outcome, Regla = design, Receptores = treated,
    Controles = controls, `Dosis distintas` = distinct_doses, `Dimensión spline` = spline_dimension,
    `Grados de libertad` = residual_df, Estado = status)]),
  "## Lectura de los archivos y reproducción", "",
  "Ejecutar desde la raíz del proyecto con las bibliotecas de R instaladas.", "",
  "```sh", "Rscript Codigo/04_analysis/88_cem_fortaseg.R", "Rscript Codigo/tests/15_validate_cem_withdrawal.R",
  "Rscript Codigo/05_figures_tables/89_cem_diagnostics.R", "Rscript Codigo/05_figures_tables/90_cem_results.R", "```", "",
  "membership.csv contiene las claves municipales, covariables basales, estrato y peso. sample_flow.csv muestra pérdidas por dosis, cobertura de resultados y covariables. support.csv y balance.csv documentan composición y balance por regla. estimates.csv conserva estimaciones, estados de identificación, errores municipales y estatales, los dos homicidios también en muestra común y Holm para la familia principal. rd_membership.csv y twfe_membership.csv permiten rastrear las muestras de diseños con otras ventanas. Los insumos y sus firmas están en inputs.csv. El plan y las reglas están en [la nota metodológica](../../Datos/metadata/cem_fortaseg_plan_2026_11_27.md).")
writeLines(msg, file.path(out,"RESULTADOS.md"), useBytes = TRUE)
