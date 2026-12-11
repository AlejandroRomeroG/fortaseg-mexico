# Piloto Wooldridge: resultados reproducibles

Fecha: 2026-10-08.

Se ejecutaron las cuatro especificaciones prefijadas para los dos resultados: ocho ajustes, 64 contrastes escalares, 12 pruebas conjuntas previas y dos registros de no aplicabilidad. No se seleccionó modelo por significancia.

## Qué se estima

Retiro en 2021 de la asignación FORTASEG2020, normalizada por ingreso no FORTASEG promedio 2017–2019. El estado cero es continuidad del paquete2020, compartiendo la historia hasta2020. La exposición mide asignación, no ministración ni ejecución. El contraste es diferencial por pérdida directa; no identifica el efecto nacional común.

La referencia `heterogeneous_slopes` usa FE municipal y estado×año, población, marginación e ingreso per cápita2015×año, y receptor e intensidad centrada×año con moderación por esas covariables. Las características se centran en receptores y se escalan por la SD municipal. Se promedian predicciones de efectos individuales; no se confunde un coeficiente o pendiente con ATT.

El resumen que conserva las ventanas CGBS es post(2021–2024) menos pre(2017–2020). El promedio post relativo a2020 también se reporta: es otro contraste cuando los anticipos estimados son diferentes de cero. En la sensibilidad lineal se contrasta con una trayectoria extrapolada; no hay test de anticipos saturados en ese modelo.

## Muestras y soporte

- security_spending: 1673 municipios (247 receptores, 1426 controles), 13384 observaciones, 31 estados. Se excluyen 104 municipios de la muestra CGBS por covariables faltantes, incluidos 3 receptores.
- narcomenudeo: 1970 municipios (258 receptores, 1712 controles), 15760 observaciones, 31 estados. Se excluyen 380 municipios de la muestra CGBS por covariables faltantes, incluidos 4 receptores.

- narcomenudeo: 221/258 receptores (85.7%) están fuera del rango poblacional de controles nacionales. Dentro del estado: 240 fuera de rango y 5 sin controles estatales. La correlación dosis–log población entre receptores es -0.613.
- security_spending: 215/247 receptores (87.0%) están fuera del rango poblacional de controles nacionales. Dentro del estado: 223 fuera de rango y 13 sin controles estatales. La correlación dosis–log población entre receptores es -0.610.

El modelo tiene rango completo, pero esto no acredita comparabilidad. La población de la mayoría de los receptores excede el máximo de controles: la estimación promedio depende fuertemente de extrapolación funcional. No se recorta la muestra según outcomes ni se convierte esta advertencia en una afirmación de identificación.

## Todos los resúmenes prefijados

Intervalos95% por inversión WCR estatal, multiplicadores Webb, 9,999 réplicas. Los p=0 de la implementación se muestran como <0.0001 (resolución Monte Carlo). Holm2 ajusta los dos outcomes por especificación/contraste; Holm14 ajusta los14 resúmenes del piloto, incluidos los distintos contrafactuales de sensibilidad.

La clave técnica `post_average_vs_2020` en el modelo `heterogeneous_cohort_trend` significa efecto neto respecto de la trayectoria extrapolada, no un cambio bruto frente a2020. Se conserva el nombre para mantener el esquema del archivo; la interpretación difiere explícitamente.

| Outcome | Especificación | Contraste | Estimación | IC95% WCR | p WCR | Holm2 | Holm14 |
|---|---|---|---:|---|---:|---:|---:|
| security_spending | conditional_intensity | post_average_vs_2020 | -0.665 | [-0.927, -0.388] | <0.0001 | <0.0001 | <0.0001 |
| security_spending | conditional_intensity | post_minus_pre | -0.501 | [-0.637, -0.336] | <0.0001 | <0.0001 | <0.0001 |
| security_spending | conditional_extensive_intensive | post_average_vs_2020 | -1.077 | [-1.967, -0.263] | 0.0139 | 0.0184 | 0.1112 |
| security_spending | conditional_extensive_intensive | post_minus_pre | -0.558 | [-0.989, -0.123] | 0.0171 | 0.0342 | 0.1197 |
| security_spending | heterogeneous_slopes | post_average_vs_2020 | -1.059 | [-2.000, -0.212] | 0.0178 | 0.0198 | 0.1197 |
| security_spending | heterogeneous_slopes | post_minus_pre | -0.560 | [-1.011, -0.081] | 0.0275 | 0.0550 | 0.1220 |
| security_spending | heterogeneous_cohort_trend | post_average_vs_2020 | -1.359 | [-2.161, -0.482] | 0.0053 | 0.0076 | 0.0583 |
| narcomenudeo | conditional_intensity | post_average_vs_2020 | 7.702 | [0.776, 15.916] | 0.0244 | 0.0244 | 0.1220 |
| narcomenudeo | conditional_intensity | post_minus_pre | 4.921 | [-1.460, 12.503] | 0.1624 | 0.1624 | 0.4125 |
| narcomenudeo | conditional_extensive_intensive | post_average_vs_2020 | 8.615 | [1.987, 15.645] | 0.0092 | 0.0184 | 0.0920 |
| narcomenudeo | conditional_extensive_intensive | post_minus_pre | 5.717 | [-1.972, 13.809] | 0.1375 | 0.1375 | 0.4125 |
| narcomenudeo | heterogeneous_slopes | post_average_vs_2020 | 10.076 | [2.807, 18.085] | 0.0099 | 0.0198 | 0.0920 |
| narcomenudeo | heterogeneous_slopes | post_minus_pre | 6.999 | [-2.410, 17.248] | 0.1393 | 0.1393 | 0.4125 |
| narcomenudeo | heterogeneous_cohort_trend | post_average_vs_2020 | 14.759 | [5.081, 25.579] | 0.0038 | 0.0076 | 0.0456 |

## Diagnósticos previos

| Outcome | Especificación | Prueba | Restricciones | p WCR | Estado |
|---|---|---|---:|---:|---|
| security_spending | conditional_intensity | mean_recipient_leads | 3 | 0.1375 | ok |
| security_spending | conditional_intensity | all_exposure_leads | 3 | 0.1487 | ok |
| security_spending | conditional_extensive_intensive | mean_recipient_leads | 3 | 0.0180 | ok |
| security_spending | conditional_extensive_intensive | all_exposure_leads | 6 | 0.0294 | ok |
| security_spending | heterogeneous_slopes | mean_recipient_leads | 3 | 0.0305 | ok |
| security_spending | heterogeneous_slopes | all_exposure_leads | 24 | 0.1255 | ok |
| security_spending | heterogeneous_cohort_trend | pretrend_not_tested | 0 | NA | not_applicable |
| narcomenudeo | conditional_intensity | mean_recipient_leads | 3 | 0.3496 | ok |
| narcomenudeo | conditional_intensity | all_exposure_leads | 3 | 0.3445 | ok |
| narcomenudeo | conditional_extensive_intensive | mean_recipient_leads | 3 | 0.1955 | ok |
| narcomenudeo | conditional_extensive_intensive | all_exposure_leads | 6 | 0.3497 | ok |
| narcomenudeo | heterogeneous_slopes | mean_recipient_leads | 3 | 0.1959 | ok |
| narcomenudeo | heterogeneous_slopes | all_exposure_leads | 24 | 0.9422 | ok |
| narcomenudeo | heterogeneous_cohort_trend | pretrend_not_tested | 0 | NA | not_applicable |

La prueba de los tres contrastes previos promedio y la prueba de todos los coeficientes previos tienen distintas hipótesis, potencia y restricciones conjuntas. No se elige la más favorable. No rechazar ninguna de ellas prueba exogeneidad estricta o ausencia de selección sobre ganancias.

## Interpretación

La referencia presenta una caída ajustada de gasto en el contraste entre ventanas y un aumento impreciso de registros de narcomenudeo. La significancia nominal de gasto no supera Holm entre los dos resultados; además, su prueba previa promedio rechaza. El mayor resultado de narcomenudeo relativo a2020 tiene un intervalo que excluye cero, pero el contraste entre ventanas incluye cero. La comparación con una tendencia lineal arroja señales más fuertes bajo otro supuesto sobre continuidad; no reemplaza la referencia ni valida ese supuesto.

No hay una estimación causal confirmada de la desaparición. El piloto documenta una asociación fiscal persistente y sensibilidad del resultado delictivo al contrafactual temporal, con extrapolación considerable. Quedan por defender continuidad condicional, no anticipación, exogeneidad estricta de la trayectoria y selección limitada de las pendientes. Narcomenudeo es un registro sensible a actividad policial y reporte; no se interpreta automáticamente como delincuencia latente ni bienestar.

## Verificación y reproducción

Matrices de diseño de rango completo en ocho ajustes; condición máxima 47.87. Error máximo FWL de coeficientes 1.320473e-10; error relativo máximo CRV1 2.26529e-12.

Validación independiente11: 563/563 comprobaciones aprobadas.
Validación sintética10 del WCR conjunto: 44/44 comprobaciones aprobadas.

Warnings registrados: 1. El aviso registrado concierne al cambio de RNG de fwildclusterboot0.13; la ejecución utiliza semillas de set.seed y dqset.seed y versiones registradas.

```sh
Rscript Codigo/04_analysis/69_wooldridge_heterogeneous_slopes_pilot.R
Rscript Codigo/tests/10_validate_wooldridge_wild_pretrend.R
Rscript Codigo/tests/11_validate_wooldridge_pilot.R --stage=all
Rscript Codigo/05_figures_tables/70_wooldridge_pilot_figures_tables.R
```

Checkpoints se reutilizan sólo con firmas iguales de código, helper, plan, input, B y versiones. No ejecutar dos procesos sobre el mismo ajuste. Las fuentes y resultados previos permanecen protegidos; el manuscrito no incorpora aún este piloto.

Fuente metodológica: Wooldridge(2026), SSRN7530698, https://papers.ssrn.com/sol3/papers.cfm?abstract_id=7530698. El borrador incluye erratas de notación; la implementación deriva desde(3.3),(3.6),(4.1) y§5.

Outputs: `Datos/processed/models/wooldridge_pilot_*.csv/parquet`, ocho bundles en `wooldridge_pilot_fits/`, manifest/versiones en `Datos/metadata/wooldridge_pilot_runtime_2026_10_08.json`, figuras y tabla generadas en `LaTeX/figures/models/` y `LaTeX/tables/wooldridge_pilot_results.tex`.
