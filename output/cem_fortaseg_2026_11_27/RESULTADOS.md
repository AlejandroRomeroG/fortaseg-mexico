# FORTASEG · Sensibilidad al emparejamiento municipal

## Retiro de 2021

En las ocho entidades de alta cobertura ninguna de las tres reglas produjo estratos con receptores de 2020 y municipios nunca asignados en la muestra balanceada. En el país, la principal conserva seis receptores y seis controles en tres entidades. Para narcomenudeo la brecha de población basal cae de 2.91 a 0.04 desviaciones estándar. Persiste una brecha de 0.51 en homicidio basal. Un control concentra la mitad de la masa de controles. Los resultados describen una población de menor tamaño y quedan sensibles a unos pocos municipios.

Se comparan asignados en 2020 con nunca asignados entre 2016 y 2020. Los municipios que sólo participaron antes de 2020 tienen otra historia y quedan fuera. La dosis es la asignación federal convenida en 2020 como porcentaje del ingreso real medio 2017–2019 neto de FORTASEG. El padrón mide asignaciones. El grupo de casos incluye Ciudad de México, Baja California, Tabasco, Baja California Sur, Quintana Roo, Guanajuato, Colima y Sinaloa. Las alcaldías de Ciudad de México carecen del denominador fiscal de la dosis.

### Balance y retención

El máximo corresponde al valor absoluto más alto entre las brechas estandarizadas en log población, marginación, log(1 + ingreso por habitante) y log(1 + tasa de homicidio), todas de 2015. El denominador de cada SMD se fija en la muestra elegible de cada resultado y ámbito. ESS mide el número efectivo de controles bajo los pesos. main exige intersección de los rangos de población dentro del estado. fine refina las bandas y añade homicidio basal. bins_only usa las bandas principales sin recorte adicional de población.

| Resultado | Regla | Receptores | Controles | Entidades | ESS controles | Máx. SMD absoluta |
| --- | --- | --- | --- | --- | --- | --- |
| Gasto IHS | Elegible | 247 | 1426 | 31 | 1426.00 | 2.92 |
| Gasto IHS | main | 6 | 6 | 3 | 3.27 | 0.51 |
| Gasto IHS | fine | 2 | 1 | 1 | 1.00 | 0.37 |
| Gasto IHS | bins_only | 16 | 32 | 9 | 14.61 | 0.47 |
| Narcomenudeo | Elegible | 258 | 1712 | 31 | 1712.00 | 2.91 |
| Narcomenudeo | main | 6 | 6 | 3 | 3.27 | 0.51 |
| Narcomenudeo | fine | 2 | 1 | 1 | 1.00 | 0.37 |
| Narcomenudeo | bins_only | 16 | 34 | 9 | 14.79 | 0.48 |
| Homicidio INEGI | Elegible | 258 | 1712 | 31 | 1712.00 | 2.91 |
| Homicidio INEGI | main | 6 | 6 | 3 | 3.27 | 0.51 |
| Homicidio INEGI | fine | 2 | 1 | 1 | 1.00 | 0.37 |
| Homicidio INEGI | bins_only | 16 | 34 | 9 | 14.79 | 0.48 |
| Homicidio SESNSP | Elegible | 257 | 504 | 31 | 504.00 | 2.73 |
| Homicidio SESNSP | main | 6 | 6 | 3 | 3.27 | 0.64 |
| Homicidio SESNSP | fine | 2 | 1 | 1 | 1.00 | 0.46 |
| Homicidio SESNSP | bins_only | 16 | 30 | 9 | 14.65 | 0.56 |
| Eventos políticos registrados | Elegible | 258 | 1712 | 31 | 1712.00 | 2.91 |
| Eventos políticos registrados | main | 6 | 6 | 3 | 3.27 | 0.51 |
| Eventos políticos registrados | fine | 2 | 1 | 1 | 1.00 | 0.37 |
| Eventos políticos registrados | bins_only | 16 | 34 | 9 | 14.79 | 0.48 |

La distribución territorial de la muestra nacional principal para narcomenudeo es la siguiente.

| Entidad | Receptores | Controles | Masa por brazo |
| --- | --- | --- | --- |
| 13 | 1 | 1 | 1.00 |
| 15 | 4 | 3 | 4.00 |
| 30 | 1 | 2 | 1.00 |

![Balance y retención](diagnostico_balance_retencion.png)

### Diferencias de cambios

Cada municipio aporta su media de 2021–2024 menos su media de 2017–2020. En Votar entre Balas, la ventana anterior empieza en 2018. Las tasas se expresan por 100 mil y los eventos políticos en registros por municipio-año. El gasto IHS expresa la transformación anual asinh de pesos de 2020 por habitante. La columna retenida aísla el cambio por composición y la columna CEM añade los pesos.

| Resultado | Elegible | Retenida sin pesos | CEM | IC inferior estatal | IC superior estatal |
| --- | --- | --- | --- | --- | --- |
| Eventos políticos registrados | 0.52 | -0.08 | -0.00 | -0.99 | 0.99 |
| Homicidio INEGI | -0.41 | 2.42 | 4.69 | -24.25 | 33.64 |
| Homicidio SESNSP | 0.57 | 1.21 | 2.67 | -30.39 | 35.73 |
| Narcomenudeo | 16.04 | -1.66 | -2.67 | -33.03 | 27.69 |
| Gasto IHS | -0.61 | -0.96 | -1.35 | -1.74 | -0.96 |

La dirección del contraste de narcomenudeo depende de la regla de emparejamiento. Con las mismas bandas y sin recorte adicional por población, el contraste es +27.09 por 100 mil en 16 receptores y 34 controles. La estimación principal de −2.67 corresponde a seis receptores. La diferencia muestra cuánto importa qué municipios aportan la comparación.

Los intervalos estatales de la muestra principal usan tres entidades y dos grados de libertad. El intervalo fiscal puede estrecharse aun cuando caigan el tamaño efectivo y el número de estados. La inferencia es condicional al emparejamiento, con aproximación particularmente frágil en esta muestra. Los resultados VEB también dependen de un cambio de captura a partir de 2022. estimates.csv conserva 2021 y 2022–2024, junto con la referencia de los 17 pares del estudio anterior.

#### Contraste previo

Diferencia de cambios entre las medias de 2019–2020 y 2017–2018 (2018 para VEB). El programa estaba activo. Para el gasto fiscal el contraste cambia de signo y para el homicidio su incertidumbre crece. Estos diagnósticos dejan abierta la plausibilidad de tendencias paralelas bajo continuidad del programa.

| Resultado | Muestra | Contraste | IC inferior estatal | IC superior estatal |
| --- | --- | --- | --- | --- |
| Gasto IHS | eligible | 0.20 | -0.22 | 0.63 |
| Gasto IHS | cem | -0.53 | -2.29 | 1.24 |
| Narcomenudeo | eligible | 7.34 | -1.78 | 16.46 |
| Narcomenudeo | cem | 0.33 | -2.77 | 3.44 |
| Homicidio INEGI | eligible | 2.58 | -2.60 | 7.76 |
| Homicidio INEGI | cem | -3.86 | -20.09 | 12.36 |
| Homicidio SESNSP | eligible | 0.25 | -2.75 | 3.26 |
| Homicidio SESNSP | cem | 0.23 | -8.13 | 8.59 |
| Eventos políticos registrados | eligible | -0.05 | -0.11 | 0.02 |
| Eventos políticos registrados | cem | 0.25 | -0.57 | 1.07 |

### Pendientes heterogéneas

La parametrización de los scripts 69/72 permite interacciones de la participación y la intensidad con tres covariables basales. Se reproducen los contrastes originales sobre su muestra. Después del emparejamiento principal la matriz de regresores tiene rango insuficiente.

| Resultado | Muestra | Contraste | EE estatal | Estado |
| --- | --- | --- | --- | --- |
| Gasto IHS | eligible | -0.66 | 0.20 | estimated |
| Gasto IHS | cem | — | — | not_estimable |
| Narcomenudeo | eligible | 7.00 | 4.53 | estimated |
| Narcomenudeo | cem | — | — | not_estimable |

### TWFE y PPML en las ventanas del script 25

Los coeficientes corresponden a post × dosis en puntos porcentuales, con efectos municipales y estado por año, en la ventana disponible de cada resultado. El modelo PPML usa el conteo con log de población como offset. Los resultados detallados también identifican el soporte efectivo después de eliminar efectos fijos perfectamente predichos.

| Resultado | Muestra | Coeficiente | EE municipal | EE estatal | Observaciones |
| --- | --- | --- | --- | --- | --- |
| Gasto log(1+x) | original | -0.34 | 0.04 | 0.04 | 21112 |
| Gasto log(1+x) | retained | -0.21 | 0.08 | 0.09 | 120 |
| Gasto log(1+x) | cem | -0.27 | 0.10 | 0.12 | 120 |
| Narcomenudeo por 100 mil | original | 4.84 | 1.50 | 2.17 | 24871 |
| Narcomenudeo por 100 mil | retained | 1.33 | 1.08 | 0.87 | 132 |
| Narcomenudeo por 100 mil | cem | 0.61 | 1.28 | 1.18 | 132 |
| Narcomenudeo PPML | original | 0.01 | 0.05 | 0.05 | 19586 |
| Narcomenudeo PPML | retained | 0.06 | 0.11 | 0.12 | 126 |
| Narcomenudeo PPML | cem | -0.04 | 0.17 | 0.13 | 126 |

### RD de retiro

Cambio de la discontinuidad en 100 mil habitantes, con población histórica y comparación de 2021–2022 frente a 2019–2020. Se empareja por entidad, marginación e ingreso de 2015 a ambos lados del umbral. Se conserva la vía especial de asignación debajo del corte. Los puntos y los intervalos del cuadro incluyen corrección de sesgo. security_pc expresa pesos reales de 2020 por habitante y security_log corresponde a log(1 + gasto por habitante). El intervalo usa la varianza robusta de vecinos del diseño de referencia, condicional a los pesos. El balance sobre toda la ventana de 30 mil por lado tampoco garantiza balance justo en el umbral.

| Ámbito | Resultado | Muestra | Debajo | Encima | Salto | IC inferior | IC superior | p Holm (6) |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| national | security_log | original | 81 | 49 | -0.21 | -1.71 | 1.29 | 1.00 |
| national | security_log | retained | 44 | 28 | -1.70 | -3.69 | 0.30 | 0.46 |
| national | security_log | cem | 44 | 28 | -1.24 | -3.70 | 1.21 | 1.00 |
| cases | security_log | original | 14 | 11 | -1.74 | -4.65 | 1.18 | 0.87 |
| cases | security_log | retained | 10 | 8 | -3.39 | -5.75 | -1.03 | 0.02 |
| cases | security_log | cem | 10 | 8 | -3.44 | -5.83 | -1.05 | 0.02 |
| national | security_pc | original | 81 | 49 | -12.02 | -80.50 | 56.47 | 1.00 |
| national | security_pc | retained | 44 | 28 | -83.73 | -158.48 | -8.98 | 0.17 |
| national | security_pc | cem | 44 | 28 | -85.23 | -154.56 | -15.90 | 0.10 |
| cases | security_pc | original | 14 | 11 | -45.84 | -273.13 | 181.45 | 0.87 |
| cases | security_pc | retained | 10 | 8 | -194.32 | -318.48 | -70.16 | 0.01 |
| cases | security_pc | cem | 10 | 8 | -198.24 | -324.18 | -72.29 | 0.01 |
| national | inegi_homicide | original | 91 | 52 | -13.01 | -27.37 | 1.35 | 0.38 |
| national | inegi_homicide | retained | 52 | 31 | -17.77 | -42.76 | 7.23 | 0.49 |
| national | inegi_homicide | cem | 52 | 31 | -14.80 | -39.98 | 10.39 | 1.00 |
| cases | inegi_homicide | original | 14 | 11 | -30.40 | -77.71 | 16.91 | 0.87 |
| cases | inegi_homicide | retained | 10 | 8 | -49.57 | -128.97 | 29.84 | 0.52 |
| cases | inegi_homicide | cem | 10 | 8 | -54.73 | -135.76 | 26.30 | 0.52 |
| national | sesnsp_homicide | original | 89 | 52 | -8.97 | -17.02 | -0.93 | 0.17 |
| national | sesnsp_homicide | retained | 52 | 31 | -12.14 | -26.29 | 2.01 | 0.46 |
| national | sesnsp_homicide | cem | 52 | 31 | -9.80 | -23.38 | 3.78 | 0.79 |
| cases | sesnsp_homicide | original | 14 | 11 | -18.57 | -43.57 | 6.42 | 0.87 |
| cases | sesnsp_homicide | retained | 10 | 8 | -18.63 | -65.23 | 27.97 | 0.52 |
| cases | sesnsp_homicide | cem | 10 | 8 | -22.02 | -69.83 | 25.79 | 0.52 |

En los casos, los dos resultados fiscales pasan el ajuste Holm por seis desenlaces en esta especificación. Catorce de los 18 municipios retenidos dentro de h pertenecen a Guanajuato. El cambio en gasto por habitante de −45.84 a −194.32 ocurre al seleccionar municipios y llega a −198.24 con los pesos. Las dos transformaciones usan los mismos registros fiscales. El ajuste por seis resultados cubre esta especificación local, mientras que la exploración comprende más diseños y ventanas. rd_balance.csv documenta las diferencias de covariables dentro de h, con y sin kernel triangular.

#### Influencia de cada entidad y cambio previo

Esta comprobación se añadió después de observar el resultado fiscal. Al omitir Guanajuato quedan dos municipios por lado, insuficientes para el ajuste local y su corrección de sesgo. Al omitir Sinaloa o Tabasco, el salto en pesos por habitante se mantiene cerca de −200. En escala logarítmica el intervalo y la conclusión después del ajuste múltiple son más sensibles a la exclusión de Sinaloa. El contraste previo compara los cambios de 2017–2018 a 2019–2020 a ambos lados del corte con la misma regla de selección. Para el gasto en pesos su intervalo es amplio e incluye cero. rd_influence.csv reporta los seis desenlaces y el ajuste Holm por separado en cada escenario.

| Medida | Contraste | Debajo | Encima | Salto | IC inferior | IC superior | p Holm (6) |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Log(1 + gasto) | Retiro, todos | 10 | 8 | -3.44 | -5.83 | -1.05 | 0.024 |
| Log(1 + gasto) | Retiro sin Guanajuato | 2 | 2 | — | — | — | — |
| Log(1 + gasto) | Retiro sin Sinaloa | 9 | 7 | -3.33 | -6.57 | -0.10 | 0.216 |
| Log(1 + gasto) | Retiro sin Tabasco | 9 | 7 | -3.47 | -5.99 | -0.95 | 0.034 |
| Log(1 + gasto) | Cambio previo | 10 | 8 | 0.78 | -2.21 | 3.77 | 1.000 |
| Pesos por habitante | Retiro, todos | 10 | 8 | -198.24 | -324.18 | -72.29 | 0.012 |
| Pesos por habitante | Retiro sin Guanajuato | 2 | 2 | — | — | — | — |
| Pesos por habitante | Retiro sin Sinaloa | 9 | 7 | -204.70 | -339.76 | -69.64 | 0.018 |
| Pesos por habitante | Retiro sin Tabasco | 9 | 7 | -201.71 | -330.77 | -72.65 | 0.013 |
| Pesos por habitante | Cambio previo | 10 | 8 | 120.67 | -6.65 | 247.98 | 0.379 |

### Asignación anual y dosis positivas

Los experimentos por año emparejan dentro del estado y de la historia binaria previa. Se reportan como dos contrastes separados la asignación frente a ausencia en el año y las dosis en los terciles extremos entre beneficiarios. Para cada año, annual_estimates.csv indica año previo, año del resultado, controles y cambios. Un municipio puede pasar a tener asignación en ejercicios posteriores. En esta rama la regla de rango exige que la población de cada receptor esté dentro del rango de los controles de su propio estrato.

| universe | contrast | Intentos | Puntos por intervalos | Puntos con rango | Con EE estatal y rango |
| --- | --- | --- | --- | --- | --- |
| national | annual_assignment | 15 | 15 | 12 | 8 |
| national | positive_dose_terciles | 21 | 0 | 0 | 0 |
| selected_states | annual_assignment | 15 | 12 | 6 | 3 |
| selected_states | positive_dose_terciles | 21 | 0 | 0 | 0 |

En las ocho entidades hay comparación entre asignados y no asignados en seis de las quince combinaciones de año y desenlace bajo la regla con rango. Sólo tres permiten calcular un error agrupado por estado. Ninguna de las 21 comparaciones de terciles positivos por ámbito conserva ambos grupos.

### Curvas continuas y LoTTA

cck_attempts.csv registra los intentos de recuperar las curvas de dosis del script 24. cck_curve.csv contiene los puntos que permiten los datos y la especificación. El contraste entre terciles de la rama anual tiene otro estimando que el ATET en dos dosis puntuales del DML. Las cadenas bayesianas de LoTTA se conservan como análisis propio de la discontinuidad. Reponderar su verosimilitud requeriría especificar un modelo distinto.

Los ajustes puntuales nacionales emplean una media de cambio de controles ponderada para toda la muestra. Interpretar la curva en cada dosis exige que esa referencia sea válida también para los municipios con esa dosis. En la especificación principal quedan seis receptores con cinco términos de spline y un grado de libertad residual. Las bandas del estimador original corresponden a otra muestra y otro contrafactual.

| Resultado | Regla | Receptores | Controles | Dosis distintas | Dimensión spline | Grados de libertad | Estado |
| --- | --- | --- | --- | --- | --- | --- | --- |
| security_log1p | main | 6 | 6 | 6 | 5 | 1 | point_curve |
| security_log1p | fine | 2 | 1 | 2 | — | — | insufficient_distinct_doses |
| security_log1p | bins_only | 16 | 32 | 16 | 7 | 9 | point_curve |
| narcomenudeo | main | 6 | 6 | 6 | 5 | 1 | point_curve |
| narcomenudeo | fine | 2 | 1 | 2 | — | — | insufficient_distinct_doses |
| narcomenudeo | bins_only | 16 | 34 | 16 | 4 | 12 | point_curve |

## Lectura de los archivos y reproducción

Ejecutar desde la raíz del proyecto con las bibliotecas de R instaladas.

```sh
Rscript Codigo/04_analysis/88_cem_fortaseg.R
Rscript Codigo/tests/15_validate_cem_withdrawal.R
Rscript Codigo/05_figures_tables/89_cem_diagnostics.R
Rscript Codigo/05_figures_tables/90_cem_results.R
```

membership.csv contiene las claves municipales, covariables basales, estrato y peso. sample_flow.csv muestra pérdidas por dosis, cobertura de resultados y covariables. support.csv y balance.csv documentan composición y balance por regla. estimates.csv conserva estimaciones, estados de identificación, errores municipales y estatales, los dos homicidios también en muestra común y Holm para la familia principal. rd_membership.csv y twfe_membership.csv permiten rastrear las muestras de diseños con otras ventanas. Los insumos y sus firmas están en inputs.csv. El plan y las reglas están en [la nota metodológica](../../Datos/metadata/cem_fortaseg_plan_2026_11_27.md).
