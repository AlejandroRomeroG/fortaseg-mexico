# LP-DiD y el gasto municipal en seguridad

**Para el retiro, LP-DiD no ofrece una mejora sistemática.** Al reservar 2019 y 2020, reduce la raíz del error cuadrático medio (RMSE) en 3 de 6 estados comparables y en 1 de los 3 con varios controles. La coincidencia de fechas de retiro hace que cada proyección local sea el DiD convencional de dos grupos para ese año. Para la primera asignación, LP-DiD permite construir un grupo de comparación válido respecto del historial de FORTASEG en cada horizonte. Persisten diferencias fiscales previas importantes.

El desenlace es el gasto amplio identificado en las nueve partidas de seguridad de EFIPEM, en pesos de 2020 por habitante de la población municipal histórica fija. La exposición es la asignación documentada. Se conserva el umbral previo de más de 35% de cobertura municipio-año y la corrección del padrón de Tabasco. Los resultados describen gasto registrado. [Diseño fiscal estatal](../../Datos/metadata/high_coverage_sdid_2026_11_27.md) · [Auditoría de Tabasco](../tabasco_2022_2026_11_28/RESULTADOS.md)

## Retiro nacional de 2021

Para cada año y estado se estima el coeficiente de asignación 2020 en una regresión del cambio municipal de gasto respecto de 2020 sobre una constante y el indicador de grupo. Se comparan los asignados con los municipios de su mismo estado sin asignación documentada en 2016–2020. Ambos grupos usan pesos iguales por municipio y mantienen la muestra fiscal elegible del ejercicio sintético. Los beneficiarios exclusivamente anteriores a 2020 quedan fuera. La base de 2020 tiene coeficiente cero por construcción. Los contrastes 2015–2019 respecto de 2020 se produjeron antes del retiro, con el programa vigente desde 2016.

En la validación, el LP usa la última brecha de nivel disponible en 2018 y el gasto contemporáneo de los controles para predecir la media de los asignados en 2019 y 2020. El SDID aprende sus pesos y su ajuste de nivel en 2015–2018. Ambos ven el mismo periodo disponible y ninguno usa los resultados de los asignados en los dos años reservados para ajustar su predicción. Estos errores evalúan la estabilidad previa de la comparación. [Errores anuales](withdrawal_holdout.csv)

| Entidad | Asignados / controles | RMSE LP | RMSE con base 2015–18 | RMSE SDID¹ | Media LP | Media con base 2015–20 | Media SDID¹ |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Baja California | 5 / 0 | — | — | — | — | — | — |
| Baja California Sur | 4 / 1 | 52.86 | 362.02 | 362.02 | +2.14 | +274.75 | +274.75 |
| Colima | 4 / 6 | 112.07 | 66.15 | 29.70 | −137.55 | −116.05 | −45.50 |
| Ciudad de México | 0 / 0 | — | — | — | — | — | — |
| Guanajuato | 17 / 19 | 39.22 | 57.05 | 45.19 | +19.61 | +14.65 | −8.30 |
| Quintana Roo | 4 / 1 | 177.28 | 133.83 | 133.83 | +114.86 | +66.05 | +66.05 |
| Sinaloa | 6 / 9 | 7.43 | 5.89 | 6.56 | +0.67 | −4.68 | −7.30 |
| Tabasco | 10 / 1 | 5.17 | 12.04 | 12.04 | −88.84 | −76.43 | −76.43 |

¹ Con varios controles, la referencia es el SDID ya estimado. Con un solo control es un DiD bilateral con base previa promedio. En Tabasco se usa exclusivamente a Tacotalpa, según el convenio revisado para Jonuta. En Baja California hay asignados pero ningún control elegible. En Ciudad de México faltan registros fiscales elegibles para este diseño. Las medias posteriores cubren 2021–2024. La columna intermedia conserva pesos municipales iguales y sustituye la base 2020 por la media de 2015–2020. Permite distinguir el cambio de base del cambio de pesos.

![Brecha anual por estado en las dos especificaciones](retiro_por_estado.png)

**Guanajuato.** El RMSE baja de 45.19 a 39.22. Aun así, la brecha posterior pasa de −8.30 con SDID a +19.61 con LP. En Colima la predicción empeora; en Sinaloa ambos errores son de magnitud parecida. En Baja California Sur y Tabasco, donde LP reduce el error con un único comparador, el cambio entre métodos proviene exclusivamente del año base.

**Tabasco.** En 2022 la brecha LP es −412.75 frente a 2020. La nómina «Seguridad pública y tránsito» explica −402.86 y las ocho partidas restantes suman −9.88. La auditoría municipal documentó gasto de personal de seguridad en Tacotalpa en años en que EFIPEM no lo desglosó. La discontinuidad de medición persiste al cambiar de estimador. [Partidas del LP](withdrawal_tabasco_items.csv) · [Fuentes contables](../tabasco_2022_2026_11_28/FUENTES_CONTABLES.md)

| Entidad | LP 2021–24 | IC puntual 95% | Mínimo al omitir un control | Máximo al omitir un control | Máx. diferencia previa absoluta vs. 2020 |
| --- | --- | --- | --- | --- | --- |
| Colima | −137.55 | −344.77 a 69.67 | −168.39 | −66.05 | 150.41 |
| Guanajuato | +19.61 | −70.58 a 109.79 | +1.28 | +39.45 | 85.63 |
| Sinaloa | +0.67 | −7.78 a 9.12 | −1.59 | +1.52 | 8.83 |

Los intervalos de Welch para las medias son puntuales. Primero se promedian los cuatro cambios dentro de cada municipio y luego se calcula la varianza entre municipios de cada brazo. Esto conserva la dependencia temporal de la trayectoria individual. Condicionan en las entidades observadas, suponen independencia entre municipios y no cubren perturbaciones correlacionadas, selección o cambios de registro. Se omiten con un único control. La exclusión sucesiva de cada control mide influencia. Con un solo comparador la exclusión deja el contraste sin identificar. [Trayectorias y errores estándar](withdrawal_paths.csv) · [Exclusiones municipales](withdrawal_omissions.csv)

El contraste identifica un efecto diferencial del retiro sólo si, de haber continuado FORTASEG, ambos grupos habrían tenido cambios paralelos. También exige ausencia de anticipación, derrames y cambios diferenciales de medición. Ningún municipio siguió teniendo FORTASEG después de 2020. El año de pandemia entra en todas las diferencias con base 2020. El gasto de los controles y la corrección de nivel pueden producir predicciones fiscalmente imposibles, como las negativas de Quintana Roo en 2023 y 2024.

## Primera asignación entre 2016 y 2020

Se aplicó la ecuación 16 del documento enlazado. Para una cohorte que ingresa en el año g y un horizonte h, se compara el cambio de g−1 a g+h de quienes entran por primera vez y mantienen asignación hasta g+h con el cambio de municipios de su estado sin asignación hasta g+h. Un futuro beneficiario puede ser control antes de entrar. Se excluyen salidas y reingresos durante la ventana, y se detiene el seguimiento en 2020. Se ponderan los contrastes estado–cohorte por sus ingresantes observados, dando el mismo peso a cada tratado. Una regresión ponderada con efectos fijos de estado por cohorte reproduce el resultado. [Dube, Girardi, Jordà y Taylor, ecuación 16](https://www.frbsf.org/wp-content/uploads/wp2023-12.pdf#page=25) · [Versión publicada](https://doi.org/10.1002/jae.70000)

| Horizonte | Asignados | Controles únicos | Asignados de 2016 | LP observado | Asignados con placebo | Placebo previo | LP en muestra del placebo | LP con composición fija |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 0 | 66 | 48 | 57 | −28.27 | 65 | +66.64 | −26.30 | +41.11 |
| 1 | 54 | 45 | 52 | −76.04 | 53 | +70.02 | −75.24 | −95.18 |
| 2 | 48 | 39 | 47 | +15.09 | 47 | +109.76 | +18.56 | −20.02 |
| 3 | 39 | 39 | 38 | −15.90 | 38 | +119.18 | −12.23 | −7.57 |
| 4 | 37 | 39 | 37 | +9.74 | 36 | +106.54 | +15.04 | +10.92 |

El placebo compara el cambio de g−2 a g−1 en los mismos municipios que aportan información a ambos contrastes. Para la cohorte inaugural se reconstruyó 2014 desde el archivo municipal crudo con el mismo diccionario y el deflactor del proyecto. La extracción de 2015 reproduce el panel existente. En el año de entrada, 65 de 66 tratados permiten medir ese cambio anterior. La diferencia previa fue +66.64, frente a −26.30 en el año de entrada para esas mismas unidades. La comparación agrupa entidades con distintas escalas de gasto. Estos contrastes previos son diagnósticos descriptivos, no una prueba de significación.

La última columna conserva los mismos 35 tratados y 37 controles de la cohorte de 2016, con historial de gasto completo en 2014–2020 y sin cambios de asignación durante el seguimiento. Su placebo es +111.93 en todas las columnas. Permite ver la trayectoria sin confundirla con la pérdida de municipios al exigir más años de asignación. Sigue describiendo a quienes permanecieron asignados. [Muestra de composición fija](entry_fixed_cohort.csv)

De los 66 primeros asignados comparables, 57 pertenecen a 2016. El complemento de ese año alcanzó a 21 de los tratados de la muestra, de los cuales 2 sólo figuran en ese componente. El complemento cubría compromisos pendientes de SUBSEMUN 2015. La primera asignación FORTASEG puede tener antecedentes de otro subsidio. Al restringir a las entradas posteriores a 2016 quedan 9 tratados en el año inicial y 2 a un año. Las celdas con soporte corresponden a las cohortes de 2017 y 2018. [Lineamientos de 2016, anexo 2](https://dof.gob.mx/nota_detalle_popup.php?codigo=5423083) · [Resultados por cohorte y horizonte](entry_summary.csv)

La interpretación causal requiere tendencias paralelas entre ingresantes y controles dentro de cada estado y cohorte, ausencia de anticipación y derrames, y medición comparable. La permanencia podría depender de los resultados, y el perfil de asignados cambia con el horizonte. Sólo seis entidades aportan comparaciones y un municipio puede reaparecer como control. Por eso se presentan estimaciones descriptivas y el rango al excluir cada estado en el archivo de resultados. Ese rango mide sensibilidad y carece de cobertura probabilística. El ejercicio fiscal no estima efectos en homicidio ni sustituye el diseño local de umbral.

## Reproducción

Desde la raíz del proyecto, usando el panel de la réplica sintética y la auditoría de Tabasco ya generados.

```sh
Rscript Codigo/03_build_panel/99_lp_did_pre2014.R
Rscript Codigo/04_analysis/99_lp_did_withdrawal.R
Rscript Codigo/04_analysis/100_lp_did_first_assignment.R
Rscript Codigo/tests/19_validate_lp_did.R
Rscript Codigo/tests/20_validate_lp_did_entry.R
Rscript Codigo/05_figures_tables/101_lp_did_results.R
```

Se conservan la [muestra del retiro](withdrawal_sample.csv), el [historial de asignación](entry_history.csv), los [municipios que califican en cada ventana](entry_members.csv) y los [conteos de las 120 celdas estado–cohorte–horizonte](entry_cells.csv). Las huellas de los insumos están en los manifiestos de [retiro](withdrawal_inputs.csv), [entrada](entry_inputs.csv) y [extensión de 2014](entry_pre2014_inputs.csv).
