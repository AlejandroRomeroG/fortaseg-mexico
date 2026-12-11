# Guanajuato · DiD sintético del retiro de FORTASEG

Para los 17 municipios asignados en 2020, el DiD sintético estima una diferencia media de −8.30 pesos por habitante en 2021–2024. Al excluir a Huanímaro, el mayor donante del ajuste posterior, la estimación queda en −47.01. El cambio entre especificaciones es de −38.71 pesos.

## Validación con 2019 y 2020 reservados

En 2015–2018 se estiman los pesos municipales y una diferencia constante de nivel. Con ambos fijos, el gasto observado de los donantes en 2019 y 2020 permite predecir el gasto medio de los municipios asignados en esos años. FORTASEG seguía operando. Las predicciones son condicionales al gasto contemporáneo de los donantes.

| Año | Observado | Sintético completo | Brecha | Sintético sin el mayor donante | Brecha sin él |
| --- | --- | --- | --- | --- | --- |
| 2019 | 47.88 | 107.55 | −59.67 | 115.12 | −67.24 |
| 2020 | 42.11 | 65.00 | −22.89 | 74.59 | −32.48 |

El error se calcula como gasto observado menos gasto sintético. La raíz del error cuadrático medio (RMSE) del ajuste completo fue 29.92 pesos durante 2015–2018 y 45.19 en los dos años reservados. Al excluir a Huanímaro y estimar de nuevo los pesos, el RMSE de validación fue 52.80. El promedio de los mismos donantes con pesos iguales y corrección de nivel aprendida en 2015–2018 arroja un RMSE de 57.05 pesos en 2019–2020.

## Gasto después del retiro

Para estimar el contraste de 2021–2024 se vuelven a ajustar los pesos municipales con 2015–2020. El método pondera también los años anteriores para aproximar el período posterior en el grupo donante. Se añade al gasto ponderado de los donantes la brecha previa con esos pesos temporales. El promedio de las cuatro brechas anuales resultantes es el DiD sintético.

| Año | Observado | Sintético completo | Brecha | Sintético sin el mayor donante | Brecha sin él |
| --- | --- | --- | --- | --- | --- |
| 2021 | 56.72 | 48.37 | +8.35 | 84.29 | −27.57 |
| 2022 | 24.21 | 49.11 | −24.90 | 85.06 | −60.85 |
| 2023 | 20.64 | 77.79 | −57.15 | 116.94 | −96.30 |
| 2024 | 161.18 | 120.67 | +40.51 | 164.49 | −3.31 |

Entre 2023 y 2024 el gasto medio registrado en los municipios asignados pasó de 20.64 a 161.18 pesos. Valle de Santiago y San Miguel de Allende aportaron 93.2% del aumento neto de ese promedio.

| Especificación | Donantes | SDID | Error estándar | IC 95% aproximado |
| --- | --- | --- | --- | --- |
| Todos los donantes | 19 | −8.30 | 42.50 | [−91.60, +75.00] |
| Sin el mayor donante | 18 | −47.01 | 48.48 | [−142.03, +48.01] |

Intervalos normales del 95% con 999 réplicas bootstrap estratificadas por grupo municipal. Cada réplica vuelve a ajustar el modelo. En la sensibilidad se mantiene fija la identidad del municipio excluido. Los intervalos describen la variabilidad municipal condicional a este diseño en un solo estado.

En el ajuste completo de 2021–2024, los años con peso temporal superior a 0.01% fueron 2015 (19.2%), 2016 (30.5%), 2017 (22.3%), 2018 (14.0%), 2020 (14.0%).

Si se conservan los pesos municipales y la diferencia de nivel aprendidos exclusivamente en 2015–2018, la brecha media de 2021–2024 es −4.05 pesos y pasa a −14.16 al omitir a Huanímaro. Esta prolongación de la predicción mantiene los parámetros del ejercicio de validación. El SDID del cuadro anterior aprovecha también 2019 y 2020 y pondera los años previos.

![Trayectorias observadas y sintéticas en Guanajuato](trayectorias.png)

## Dependencia de los donantes e interpretación

| Etapa | Municipio | Peso del mayor donante | N efectivo de donantes |
| --- | --- | --- | --- |
| Validación 2019–2020 | Huanímaro | 8.5% | 17.88 |
| Retiro 2021–2024 | Huanímaro | 7.5% | 18.21 |

El tamaño efectivo es el inverso de la suma de los pesos municipales al cuadrado. En cada etapa se excluye al municipio que tuvo mayor peso en su propio ajuste completo y se recalculan los pesos disponibles.

La sensibilidad se explica principalmente por el reajuste de la brecha previa. Al excluir a Huanímaro, el promedio ponderado del gasto de los donantes en 2021–2024 pasa de 26.31 a 29.15 (+2.85). La corrección por la brecha previa ponderada en el tiempo pasa de 47.68 a 83.54 (+35.86). En conjunto elevan la trayectoria de comparación en 38.71 pesos y reducen el SDID en la misma cantidad.

Los errores previos de −59.67 en 2019 y −22.89 en 2020 superan en valor absoluto la diferencia media posterior de 8.30 pesos. La predicción sobrestima el gasto observado en los dos años reservados. Ese desempeño, la variación al omitir un donante y la amplitud de los intervalos dejan abierta la magnitud del efecto del retiro.

Se comparan 17 municipios de Guanajuato con asignación FORTASEG en 2020 frente a 19 sin asignación durante 2016–2020. Se excluyen 8 municipios con asignación sólo en años anteriores y 2 de los grupos candidatos sin panel elegible. El promedio da la misma importancia a cada municipio asignado. El resultado divide el gasto municipal de seguridad de definición amplia en pesos de 2020 entre la población histórica fija que usó la regla de 2020.

En 2015, el menor de los municipios asignados tenía 95,765 habitantes y el mayor de los donantes 84,629. En 2020 hubo gasto de seguridad registrado en cero en 12 de 19 donantes y en 1 de 17 municipios asignados. La clasificación contable afecta la interpretación de esos ceros.

Una interpretación causal requiere que, bajo la continuación del programa, los municipios asignados hubieran conservado su relación previa con el grupo sintético. Los años de ajuste incluyen distintos historiales de asignación y el retiro ocurrió en todo el país. Cambios simultáneos en el gasto o en su registro que difieran por exposición también pueden producir una brecha. El promedio municipal estatal y el salto local alrededor de 100 mil habitantes corresponden a poblaciones y preguntas distintas.

## Reproducción

Desde la raíz del proyecto, ejecutar en orden las tres instrucciones. Las definiciones y las decisiones del diseño constan en el [plan de análisis](../../Datos/metadata/guanajuato_sdid_2026_11_27.md).

```sh
Rscript Codigo/04_analysis/91_guanajuato_sdid.R
Rscript Codigo/tests/16_validate_guanajuato_sdid.R
Rscript Codigo/05_figures_tables/92_guanajuato_sdid_results.R
```

Los pesos por municipio y año están en [weights_units.csv](weights_units.csv) y [weights_time.csv](weights_time.csv). Las brechas y los ajustes se pueden reconstruir desde [annual.csv](annual.csv), [fits.csv](fits.csv), [sample.csv](sample.csv) y [panel.csv](panel.csv). Las proyecciones con el ajuste de 2015–2018 y el resumen de incertidumbre están en [frozen_post.csv](frozen_post.csv) e [inference.csv](inference.csv). La implementación sigue el planteamiento de Arkhangelsky et al. (2021). [Artículo metodológico](https://doi.org/10.1257/aer.20190159)
