# FORTASEG · DiD sintético municipal en estados con más de 35% de cobertura

**Corrección documental del 28 de noviembre.** El convenio federal de 2018 asignó 10 millones de pesos a Jonuta. En Tabasco sólo Tacotalpa cumple el criterio de comparación con el historial revisado. Las tablas de esta réplica conservan el resultado original con Jonuta para su trazabilidad. El resultado aplicable es la comparación con Tacotalpa de la columna sin el mayor donante, sin intervalo de remuestreo estatal. El intervalo y la prueba de Holm del ajuste de dos donantes corresponden al historial que se corrigió. [Auditoría de Tabasco](../tabasco_2022_2026_11_28/RESULTADOS.md) · [Convenio federal de 2018](https://dof.gob.mx/nota_detalle_popup.php?codigo=5519085)

El padrón utilizado originalmente clasificaba al menos dos donantes en Colima, Sinaloa y Tabasco, además de Guanajuato, la referencia. En Sinaloa los errores previos fueron −5.09 y −7.76, frente a una brecha media posterior de −7.30. En Tabasco y Colima, la brecha negativa más grande aparece en 2022. Todas las cifras monetarias son pesos de 2020 por habitante.

Los conteos, errores de predicción, contrastes, intervalos y pesos principales de las ocho entidades se pueden consultar en una [tabla comparativa descargable](comparacion_estatal.csv).

## Cobertura y grupos de comparación

La cobertura suma los municipio-años con asignación en 2016–2020, incluido el complemento de 2016, y los divide entre cinco veces el número de municipios con población censal positiva en 2020 en cada entidad. En Sinaloa el suplemento de 2016 eleva el numerador de 31 a 33 de 90 y determina su inclusión. Dentro de cada entidad, se comparan municipios con asignación en 2020 y municipios nunca asignados en 2016–2020. Cada municipio asignado tiene el mismo peso. Los que sólo tuvieron asignación antes de 2020 quedan fuera. [Cobertura y denominadores](coverage.csv).

| Entidad | Municipio-años asignados / posibles | Cobertura | Asignados elegibles | Donantes | Comparación |
| --- | --- | --- | --- | --- | --- |
| Ciudad de México | 80/80 | 100.0% |  0 |  0 | Sin grupos elegibles |
| Baja California | 25/30 | 83.3% |  5 |  0 | Sin donantes |
| Tabasco | 66/85 | 77.6% | 10 |  2 | SDID |
| Baja California Sur | 18/25 | 72.0% |  4 |  1 | Comparador único |
| Quintana Roo | 28/55 | 50.9% |  4 |  1 | Comparador único |
| Guanajuato | 94/230 | 40.9% | 17 | 19 | SDID |
| Colima | 20/50 | 40.0% |  4 |  6 | SDID |
| Sinaloa | 33/90 | 36.7% |  6 |  9 | SDID |

La elegibilidad requiere población histórica válida y observación del gasto fiscal en los años de entrenamiento. En Baja California los municipios con historia y datos comparables fueron asignados. En Ciudad de México las 16 alcaldías tuvieron asignación en 2020 y carecen de una serie fiscal elegible. Baja California Sur y Quintana Roo cuentan con un único donante cada uno. En esos dos casos se reporta una comparación descriptiva que corrige la diferencia media de nivel anterior con años equiponderados. Al retirar a ese municipio se pierde toda referencia.

## Predicción de los dos años reservados

Los pesos y el ajuste de nivel se aprenden de 2015–2018. Con esos parámetros fijos, el gasto observado de los donantes en 2019 y 2020 predice el promedio de los asignados. El error es gasto observado menos predicho. Un signo negativo indica sobreestimación. Los dos años reservados tuvieron FORTASEG vigente.

| Entidad | Observado 2019 | Predicción 2019 | Error 2019 | Observado 2020 | Predicción 2020 | Error 2020 |
| --- | --- | --- | --- | --- | --- | --- |
| Ciudad de México | — | — | — | — | — | — |
| Baja California | 76.26 | — | — | 165.47 | — | — |
| Tabasco | 26.33 | 35.15 | −8.82 | 24.74 | 27.17 | −2.43 |
| Baja California Sur | 1.36 | −327.00 | +328.36 | 65.80 | −327.00 | +392.80 |
| Quintana Roo | 272.54 | 84.44 | +188.10 | 107.32 | 128.27 | −20.95 |
| Guanajuato | 47.88 | 107.55 | −59.67 | 42.11 | 65.00 | −22.89 |
| Colima | 10.07 | 49.43 | −39.36 | 12.02 | 26.66 | −14.64 |
| Sinaloa | 10.59 | 15.68 | −5.09 | 7.72 | 15.47 | −7.76 |

El RMSE es la raíz del promedio de los dos errores al cuadrado. El referente equiponderado aplica el mismo ajuste de nivel a la media simple de los donantes. Para la exclusión se vuelve a entrenar con el mayor donante de esa fase fuera del grupo.

| Entidad | RMSE completo | RMSE equiponderado | Error 2019 sin mayor donante | Error 2020 sin mayor donante | RMSE sin mayor donante |
| --- | --- | --- | --- | --- | --- |
| Tabasco | 6.47 | 6.26 | +5.72 | +16.04 | 12.04 |
| Baja California Sur | 362.02 | 362.02 | — | — | — |
| Quintana Roo | 133.83 | 133.83 | — | — | — |
| Guanajuato | 45.19 | 57.05 | −67.24 | −32.48 | 52.80 |
| Colima | 29.70 | 66.15 | −50.66 | −8.21 | 36.29 |
| Sinaloa | 6.56 | 5.89 | −0.85 | −6.49 | 4.63 |

## Gasto posterior al retiro

El SDID ajusta nuevamente los pesos municipales con 2015–2020. Los pesos temporales permiten que la combinación de años previos reproduzca, para los donantes, su gasto medio posterior. Se resta la brecha previa ponderada al diferencial medio observado en 2021–2024. El resultado corresponde al municipio expuesto promedio de cada panel estatal.

| Entidad | Brecha media | IC 95% completo | Sin mayor donante | IC 95% tras omitir | Cambio |
| --- | --- | --- | --- | --- | --- |
| Ciudad de México | — | — | — | — | — |
| Baja California | — | — | — | — | — |
| Tabasco | −77.71 | [−139.58, −15.84] | −76.43 | — | +1.28 |
| Baja California Sur | +274.75 | — | — | — | — |
| Quintana Roo | +66.05 | — | — | — | — |
| Guanajuato | −8.30 | [−91.60, 75.00] | −47.01 | [−142.03, 48.01] | −38.71 |
| Colima | −45.50 | [−141.20, 50.20] | −66.59 | [−176.72, 43.54] | −21.09 |
| Sinaloa | −7.30 | [−14.78, 0.17] | −7.38 | [−15.56, 0.79] | −0.08 |

Los intervalos puntuales del 95% emplean un bootstrap estratificado con 999 réplicas municipales y reajuste de pesos. El error estándar resume la dispersión condicionada al diseño y, después de la exclusión, a la identidad del donante retirado. Con dos donantes las combinaciones disponibles para el remuestreo son muy pocas. Las celdas sin intervalo identifican comparaciones que carecen de inferencia disponible.

La comparación histórica de 4 estados incluyó un contraste de Tabasco que trataba a Jonuta como donante elegible. La auditoría retiró el intervalo de Tabasco, su valor p bilateral y el ajuste de Holm de esa familia de cuatro contrastes. Con el padrón corregido, Tacotalpa es el único comparador y el remuestreo municipal del diseño original no permite calcular un intervalo ni un valor p para Tabasco.

### Trayectoria anual de la brecha

Cada columna utiliza los pesos del ajuste posterior completo. La media simple de las cuatro columnas reproduce el contraste del cuatrienio.

| Entidad | 2021 | 2022 | 2023 | 2024 |
| --- | --- | --- | --- | --- |
| Tabasco | −23.84 | −293.20 | +23.72 | −17.54 |
| Baja California Sur | +221.21 | +321.08 | +263.21 | +293.50 |
| Quintana Roo | −40.52 | +77.40 | +139.91 | +87.41 |
| Guanajuato | +8.35 | −24.90 | −57.15 | +40.51 |
| Colima | −2.89 | −171.01 | −13.72 | +5.63 |
| Sinaloa | −7.92 | −4.67 | −6.99 | −9.64 |

![Brechas estatales en validación y después del retiro](brechas_estatales.png)

## Peso del mayor donante

| Entidad | Mayor peso en validación | N efectivo, validación | Mayor peso en retiro | N efectivo, retiro |
| --- | --- | --- | --- | --- |
| Tabasco | Jonuta (50.8%) | 2.00 | Jonuta (50.6%) | 2.00 |
| Baja California Sur | Loreto (100.0%) | 1.00 | Loreto (100.0%) | 1.00 |
| Quintana Roo | Bacalar (100.0%) | 1.00 | Bacalar (100.0%) | 1.00 |
| Guanajuato | Huanímaro (8.5%) | 17.88 | Huanímaro (7.5%) | 18.21 |
| Colima | Cuauhtémoc (21.2%) | 5.17 | Cuauhtémoc (19.2%) | 5.66 |
| Sinaloa | Rosario (14.1%) | 8.83 | Concordia (13.6%) | 8.55 |

El tamaño efectivo de los donantes es el inverso de la suma de sus pesos al cuadrado. Cada etapa vuelve a identificar su propio mayor donante. Cada máximo fue único en estas comparaciones.

## Interpretación

- **Sinaloa.** El RMSE fue de 6.56 pesos. Las medias observadas de 2019 y 2020 fueron 10.59 y 7.72. La exclusión de Concordia cambia el promedio posterior en −0.08 pesos. La estabilidad ante esa exclusión coexiste con errores previos de una magnitud semejante al contraste posterior.
- **Tabasco.** Con el padrón corregido, Tacotalpa es el único comparador elegible y la brecha media de 2021–2024 es −76.43 pesos. En 2022 alcanza −400.34. La comparación es descriptiva y carece de intervalo de remuestreo estatal. La especificación histórica que incluía a Jonuta promediaba −77.71 pesos, con −293.20 en 2022 y −5.89 al promediar los otros tres años. El intervalo de esa especificación se retiró al verificar la asignación federal de 2018.
- **Colima.** La brecha de −171.01 en 2022 también concentra la diferencia posterior. En el cuatrienio son −45.50 pesos, frente a −3.66 al promediar los otros tres años con los pesos fijos. Al retirar al mayor donante y volver a estimar el modelo, la brecha del cuatrienio pasa a −66.59. En 2024 la predicción de gasto del ajuste completo cae a −5.32, por debajo de su límite presupuestario de cero.
- **Guanajuato.** Se reproduce el promedio de −8.30 y el cambio de −38.71 pesos al retirar al mayor donante del [experimento anterior](../guanajuato_sdid_2026_11_27/RESULTADOS.md).
- **Baja California Sur.** Con el único donante disponible, la corrección aditiva predice −327.00 y −327.00 pesos en 2019 y 2020, y gasto negativo en los cuatro años posteriores. Un contrafactual de gasto negativo carece de interpretación presupuestaria. La gran brecha positiva refleja este problema de predicción.

Una lectura causal requiere que la relación entre los municipios asignados y su comparación se hubiera mantenido si el programa hubiera continuado. El retiro fue nacional y las estimaciones reproducen gasto registrado. Un cero puede corresponder a un ejercicio con egresos totales pero sin una partida identificada de seguridad. El tamaño de un error en pesos depende también de la escala de gasto de cada entidad. Los estados elegidos tienen alta cobertura histórica y estas comparaciones no estiman un promedio nacional.

## Reproducción

Desde la raíz del proyecto con las dependencias de R instaladas.

```sh
Rscript Codigo/04_analysis/93_high_coverage_sdid.R
Rscript Codigo/tests/17_validate_high_coverage_sdid.R
Rscript Codigo/05_figures_tables/94_high_coverage_sdid_results.R
```

El [plan del análisis](../../Datos/metadata/high_coverage_sdid_2026_11_27.md) describe el estimando, la definición fiscal y las decisiones de elegibilidad. [sample.csv](sample.csv) y [panel.csv](panel.csv) contienen la muestra y el gasto. Las predicciones, estados y ponderaciones están en [annual.csv](annual.csv), [fits.csv](fits.csv), [weights_units.csv](weights_units.csv) y [weights_time.csv](weights_time.csv). [inference.csv](inference.csv) reúne los intervalos y su disponibilidad. [frozen_post.csv](frozen_post.csv) prolonga a 2021–2024 el ajuste entrenado para la validación. [Arkhangelsky et al. (2021)](https://doi.org/10.1257/aer.20190159)
