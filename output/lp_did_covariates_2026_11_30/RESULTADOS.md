# ¿Mejora LP-DiD al condicionar en características municipales?

**Las dos covariables basales no dan mayor credibilidad causal al contraste fiscal.** Para el retiro hay una separación por tamaño municipal en los estados con controles y datos completos. En la primera asignación se pueden hacer unas pocas comparaciones sin extrapolar, pero en la muestra amplia el ajuste aumenta las dos divergencias anteriores al ingreso.

## Qué se condiciona y cómo se evalúa

Antes de evaluar resultados se eligieron dos características del municipio medidas en 2010: logaritmo natural de la población censal y porcentaje de residentes de 15 años o más analfabetos. El tamaño es pertinente para la selección municipal a FORTASEG y el analfabetismo capta rezago educativo inicial. Ninguna depende de los resultados usados como placebos. En la base hay datos conjuntos para 126 de 132 municipios de las ocho entidades, incluidas unidades sin serie de gasto elegible. Una clave municipal ausente en 2010 queda sin dato. [Base municipal](baseline_covariates.csv) · [Fuente y definiciones de CONAPO](https://www.conapo.gob.mx/work/models/CONAPO/indices_margina/2010/anexoc/AnexoC.pdf)

Para cada horizonte se estima el cambio esperado de gasto en los municipios de comparación a partir de las dos covariables. Se predice ese cambio para cada municipio asignado y se promedia la diferencia entre su cambio observado y su predicción. El resultado sin ajuste usa exactamente las mismas unidades. El supuesto causal es que, en ausencia del cambio de política y a iguales características basales, los dos grupos habrían tenido el mismo cambio medio. Hace falta además especificar bien la relación en los controles, contar con soporte para los tratados, ausencia de anticipación y derrames, y una medición comparable del gasto. Los placebos evalúan implicaciones observables de ese supuesto. [Dube, Girardi, Jordà y Taylor, sección 4.1.1](https://doi.org/10.1002/jae.70000)

En cada comparación local se comprueba si las dos características de cada tratado caen en la envolvente convexa de los controles, es decir, si alguna combinación con pesos no negativos de esos controles reproduce el par de características. También se estima un contraste restringido a los tratados que cumplen esa condición. Se trata de soporte empírico en estas muestras. Incluso dentro de la envolvente, las pendientes lineales y la escasez de vecinos pueden afectar el resultado.

## Retiro en 2021

Se conserva el LP de fecha común con base 2020. El gasto son pesos de 2020 por habitante. Se ajustan pendientes distintas por estado y horizonte usando exclusivamente municipios sin asignación en 2016–2020. Los conteos siguientes corresponden a datos fiscales elegibles y ambas covariables observadas.

| Entidad | Asignados / controles con X | Población mínima asignados | Población máxima controles | Asignados en envolvente |
| --- | --- | --- | --- | --- |
| Baja California | 5 / 0 | 90,668 | — | 0 |
| Baja California Sur | 4 / 1 | 59,114 | 16,738 | 0 |
| Colima | 4 / 6 | 112,726 | 28,695 | 0 |
| Ciudad de México | 0 / 0 | — | — | 0 |
| Guanajuato | 17 / 19 | 85,319 | 79,214 | 0 |
| Quintana Roo | 4 / 0 | 79,535 | — | 0 |
| Sinaloa | 6 / 9 | 97,536 | 88,282 | 0 |
| Tabasco | 10 / 1 | 53,555 | 46,302 | 0 |

Bacalar era el único comparador fiscal de Quintana Roo y carece de covariables censales de 2010. Baja California Sur y Tabasco conservan sólo un comparador cada uno, insuficiente para estimar dos pendientes estatales. Tabasco mantiene la corrección documental que excluyó a Jonuta, y sigue expuesto al desglose intermitente de la nómina de Tacotalpa. Baja California y Ciudad de México carecían de una comparación elegible en el ejercicio original. [Muestra y soporte](withdrawal_support.csv) · [Auditoría de Tacotalpa y Jonuta](../tabasco_2022_2026_11_28/RESULTADOS.md)

![Población y analfabetismo basales en tres estados](soporte_retiro.png)

En los tres estados con pendientes estimables, todos los asignados superan en población al control más grande de su estado. Así, cada brecha ajustada de esta tabla depende de proyectar la relación de los controles fuera de los tamaños observados. No hay estimación de retiro en una muestra de tratados dentro de la envolvente.

| Entidad | RMS cambios previos, sin → con X | RMSE 2019–20, sin → con X | RMSE con pendientes congeladas | Brecha 2021–24, sin → con X | Error estándar, sin → con X |
| --- | --- | --- | --- | --- | --- |
| Colima | 115.42 → 328.83 | 112.07 → 392.57 | 96.57 | −137.55 → −252.85 | 84.29 → 209.61 |
| Guanajuato | 66.16 → 64.70 | 39.22 → 37.62 | 41.52 | +19.61 → −18.57 | 44.18 → 75.92 |
| Sinaloa | 3.71 → 6.18 | 7.43 → 7.80 | 10.12 | +0.67 → +1.57 | 3.88 → 13.96 |

El primer diagnóstico resume en raíz cuadrática media las diferencias de cambios anuales 2015→2016 a 2019→2020. El segundo reserva los resultados de los asignados en 2019 y 2020, usa base 2018 y aprende la pendiente del cambio observado en los controles de cada año reservado. En la tercera columna las pendientes quedan congeladas: se estiman con el cambio anual medio de los controles de 2015 a 2018 y sólo se actualiza el cambio medio contemporáneo de los controles. Las últimas dos columnas resumen el gasto posterior al retiro. Todas las columnas de magnitud monetaria están en pesos de 2020 por habitante. Durante buena parte de la etapa previa al retiro FORTASEG estaba vigente.

Guanajuato muestra una mejora pequeña del ajuste previo al permitir pendientes contemporáneas. Con pendientes congeladas aumenta su error frente al modelo sin covariables. Colima muestra el patrón inverso entre las dos versiones de predicción y Sinaloa empeora con ambas. En los tres estados aumenta el error estándar del contraste posterior. La divergencia de los resultados según la versión de predicción desaconseja elegir el ajuste después de mirar el error.

En el promedio posterior se usa un cambio cuatrienal por municipio. El error estándar ajustado combina la varianza entre tratados de la diferencia observada menos predicha y la incertidumbre de la predicción de los controles, con HC3. Los intervalos puntuales usan una t con el menor de los grados de libertad de los dos grupos (asignados menos uno y controles menos tres). La aproximación supone independencia entre municipios y no cubre el error funcional por extrapolación ni shocks locales correlacionados. [Trayectorias, errores estándar y pesos de extrapolación](withdrawal_results.csv)

## Primera asignación y permanencia hasta cada horizonte

Se conserva la regla de historia del LP original. En cada celda de estado y año de ingreso g, los tratados entran por primera vez y permanecen asignados hasta g+h. Los controles permanecen sin asignación hasta ese año. Los datos requeridos son las dos covariables, el cambio posterior y dos cambios anuales previos adyacentes. Para 2016 se reconstruyó EFIPEM 2013 con las nueve partidas y el denominador del proyecto. Los dos placebos usan 2013→2014 y 2014→2015 para esa cohorte. Comparten el nivel de gasto de 2014.

Por horizonte se ajusta un intercepto para cada celda estado–cohorte y dos pendientes comunes entre celdas. Cada uso de un control cuenta una vez en el ajuste. Cada tratado tiene igual peso en la brecha final. Las celdas con un solo control toman prestadas pendientes de otras celdas y carecen de información propia para estimarlas. Para cada placebo se vuelve a estimar la relación sólo con los cambios previos de los controles.

| Horizonte | Asignados originales / completos / dentro | LP mismo grupo, sin → con X | Cambio g−2 a g−1, sin → con X | Cambio g−3 a g−2, sin → con X |
| --- | --- | --- | --- | --- |
| 0 | 66 / 62 / 7 | −20.98 → −46.98 | +77.80 → +83.36 | −112.31 → −148.42 |
| 1 | 54 / 53 / 3 | −73.66 → −85.42 | +69.21 → +76.21 | −128.18 → −133.17 |
| 2 | 48 / 42 / 0 | +14.83 → +25.71 | +129.68 → +161.68 | −95.72 → −108.87 |
| 3 | 39 / 35 / 0 | −40.36 → −37.46 | +139.44 → +166.63 | −96.00 → −109.44 |
| 4 | 37 / 33 / 0 | +5.05 → −24.73 | +126.88 → +243.40 | −62.56 → −134.27 |

En el año de entrada, el LP anterior incluía 66 tratados (brecha −28.27). En los 62 con controles, covariables y ambos cambios previos, el LP sin ajustar es −20.98 y el ajustado −46.98. La magnitud de ambos placebos empeora. También crece la raíz de la media ponderada de los placebos al cuadrado por celda, de 98.59 a 105.06 en el año inmediatamente anterior y de 192.65 a 214.63 un año antes. Esto evita atribuir la conclusión a cancelaciones entre estados y cohortes.

Dentro de la envolvente quedan 7 tratados al entrar (seis de Guanajuato y uno de Sinaloa, cohorte 2016), 3 a un año y ninguno a los horizontes dos a cuatro. En los siete iniciales la brecha pasa de +19.76 a −40.20. El placebo inmediato pasa de +65.29 a +98.33 y el anterior de +26.81 a −6.08. Al quitar y volver a ajustar por separado cada uno de los dos estados, la brecha ajustada se mueve entre −59.18 y +44.06. El rango mide sensibilidad geográfica. La escasez de estados y la reutilización de controles entre cohortes limitan la inferencia de la entrada. [Resultados por horizonte y soporte](entry_summary.csv) · [Exclusiones estatales](entry_omit_state.csv)

La diferencia de soporte entre entrada y retiro se debe en parte a quién puede actuar como control. En la entrada un futuro beneficiario puede servir de comparación antes de su primera asignación. En el retiro se exige que nunca haya tenido asignación en 2016–2020. La asignación identifica un derecho presupuestario y la medida fiscal capta el gasto registrado en partidas identificables. Los resultados son específicos de estas definiciones, del ajuste lineal y de los estados de alta cobertura.

## Reproducción

Desde la raíz del proyecto, con las salidas del [LP-DiD anterior](../lp_did_2026_11_30/RESULTADOS.md) disponibles.

```sh
Rscript Codigo/03_build_panel/102_lp_did_baseline_covariates.R
Rscript Codigo/04_analysis/102_lp_did_withdrawal_covariates.R
Rscript Codigo/04_analysis/103_lp_did_entry_covariates.R
Rscript Codigo/tests/21_validate_lp_covariates.R
Rscript Codigo/05_figures_tables/104_lp_did_covariates_results.R
```

Las fuentes y sus huellas constan en los manifiestos de [covariables](baseline_inputs.csv), [retiro](withdrawal_inputs.csv) y [primera asignación](entry_inputs.csv). Los [municipios por cohorte](entry_members.csv), los [coeficientes](entry_coefficients.csv) y las [predicciones por municipio asignado](entry_predictions.csv) permiten reconstruir las comparaciones.
