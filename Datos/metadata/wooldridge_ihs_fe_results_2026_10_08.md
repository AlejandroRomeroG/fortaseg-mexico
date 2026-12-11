# Extensión Wooldridge: IHS y efectos fijos

Fecha: 2026-10-08.

Esta robustez exploratoria fue solicitada después de conocer el primer piloto. La cuadrícula se fijó antes de los nuevos ajustes; no es un prerregistro externo.

Se presentan 24 ajustes, 192 contrastes escalares y 42 registros de pruebas previas/no aplicabilidad en seis configuraciones. Los resultados proceden de los CSV del estimador 72; este generador no estima modelos ni recalcula ajustes de multiplicidad.

## Lectura de referencia

El contraste fiscal es negativo en 4 de las 4 configuraciones de transformación y efectos fijos. Esto describe una regularidad de signo dentro de la cuadrícula; las magnitudes de log1p e IHS pertenecen a escalas distintas y no se comparan como porcentajes.

Resultados del modelo de pendientes heterogéneas y del contraste post menos pre, condicionados a su especificación. El gasto se expresa en unidades IHS y narcomenudeo en registros por 100 mil:

- Gasto IHS con FE municipio y estado×año: contraste -0.660 [IC95% -1.206, -0.129]; p WCR = 0.0211, Holm pareja = 0.0422, Holm42 = 0.2535. Diagnósticos previos: p del promedio = 0.0233; p de todos los coeficientes de exposición = 0.1483.
- Gasto IHS con FE municipio y año: contraste -1.071 [IC95% -1.501, -0.679]; p WCR = 0.0001, Holm pareja = 0.0002, Holm42 = 0.0037. Diagnósticos previos: p del promedio = 0.2215; p de todos los coeficientes de exposición = 0.0038.
- Narcomenudeo con FE municipio y estado×año: contraste 6.999 [IC95% -2.410, 17.248]; p WCR = 0.1393, Holm pareja = 0.1393, Holm42 = 0.4125. Diagnósticos previos: p del promedio = 0.1959; p de todos los coeficientes de exposición = 0.9422.
- Narcomenudeo con FE municipio y año: contraste 11.228 [IC95% 0.720, 23.752]; p WCR = 0.0365, Holm pareja = 0.0365, Holm42 = 0.2535. Diagnósticos previos: p del promedio = 0.7204; p de todos los coeficientes de exposición = 0.6642.

Estas cifras describen sensibilidad a la estructura de efectos fijos. No constituyen una prueba formal de diferencia entre configuraciones ni resuelven las amenazas de identificación descritas a continuación.

## Diseño e interpretación

La exposición sigue siendo la asignación FORTASEG 2020 relativa al ingreso no FORTASEG medio 2017–2019. Se conserva el panel balanceado 2017–2024 y la muestra de covariables 2015 de cada resultado. El retiro es común en 2021: la variación identifica contrastes diferenciales por exposición bajo los supuestos del modelo, no el efecto nacional común de la abolición.

La estructura municipal + estado×año permite shocks anuales distintos por estado. La estructura municipal + año sólo elimina shocks comunes anuales; sus resultados pueden reflejar shocks estatales omitidos asociados a la exposición. El cambio entre estructuras no se interpreta como una mejora de identificación por producir un p menor.

El bootstrap por estado absorbe los efectos municipales. Cuando los efectos de año son comunes se conservan sus siete indicadores explícitos, y todos los controles se reestiman en cada réplica. Los indicadores comunes de año no se proyectan una sola vez como si estuvieran anidados dentro del estado.

El efecto promedio se calcula mediante contrastes de predicciones por receptor, incluyendo los productos dosis×covariable. El promedio post menos pre usa las mismas ventanas CGBS: 2021–2024 y 2017–2020. En `heterogeneous_cohort_trend`, `post_average_vs_2020` conserva la tendencia receptora dentro del contrafactual extrapolado; no equivale a un cambio bruto respecto de 2020 y no tiene anticipos saturados para probar.

## Transformación fiscal, unidades y ceros

El resultado fiscal parte de gasto real en pesos de 2020 por habitante. Se comparan `log1p(Y)` e `asinh(Y) = log(Y + sqrt(1 + Y^2))` sobre exactamente las mismas observaciones. Ambas transformaciones conservan los ceros y modifican la ponderación implícita de los márgenes extensivo e intensivo; no convierten los contrastes automáticamente en porcentajes. La transformación IHS no se aplica a la exposición ni al resultado de narcomenudeo.

En la muestra fiscal retenida se registran 7152 ceros entre 13384 observaciones municipio-año (53.44%). La transformación se aplica a cada observación anual antes de promediar ventanas.

Chen y Roth (2024), [Logs with Zeros? Some Problems and Solutions](https://doi.org/10.1093/qje/qjad054), QJE 139(2): 891–936, muestran que los efectos promedio de transformaciones de este tipo dependen de las unidades del resultado, especialmente con cambios en el margen extensivo. [Versión de los autores consultada](https://arxiv.org/abs/2212.06080). Se mantiene la unidad monetaria declarada; no se transforma un contraste IHS mediante exponenciación para llamarlo cambio porcentual.

Auditoría fiscal copiada del output del estimador. Los ceros observados no distinguen ausencia efectiva de gasto y problemas de registro:

| treated | year | observations | municipalities | zeros | zero_share | negatives | missing_level | positive_min | positive_median | maximum | log1p_reconstruction_error | transform_before_averaging |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 2017 | 247 | 247 | 50 | 0.2024 | 0 | 0 | 0.0034 | 10.6103 | 600.6421 | 0 | TRUE |
| 1 | 2018 | 247 | 247 | 54 | 0.2186 | 0 | 0 | 2.888e-05 | 9.8913 | 1034.8501 | 0 | TRUE |
| 1 | 2019 | 247 | 247 | 51 | 0.2065 | 0 | 0 | 0.0066 | 7.9751 | 847.9622 | 0 | TRUE |
| 1 | 2020 | 247 | 247 | 50 | 0.2024 | 0 | 0 | 0.0105 | 13.9180 | 1347.5316 | 0 | TRUE |
| 1 | 2021 | 247 | 247 | 89 | 0.3603 | 0 | 0 | 0.0001 | 1.9980 | 1268.4564 | 0 | TRUE |
| 1 | 2022 | 247 | 247 | 68 | 0.2753 | 0 | 0 | 0.0004 | 4.4963 | 1309.5450 | 0 | TRUE |
| 1 | 2023 | 247 | 247 | 76 | 0.3077 | 0 | 0 | 0.0037 | 5.4799 | 1459.1825 | 0 | TRUE |
| 1 | 2024 | 247 | 247 | 75 | 0.3036 | 0 | 0 | 0.0015 | 5.4805 | 1523.4054 | 0 | TRUE |
| 0 | 2017 | 1426 | 1426 | 788 | 0.5526 | 0 | 0 | 0.0125 | 3.7541 | 2535.2657 | 0 | TRUE |
| 0 | 2018 | 1426 | 1426 | 752 | 0.5273 | 0 | 0 | 0.0116 | 3.7546 | 1053.7643 | 0 | TRUE |
| 0 | 2019 | 1426 | 1426 | 781 | 0.5477 | 0 | 0 | 0.0063 | 3.7313 | 1586.9703 | 0 | TRUE |
| 0 | 2020 | 1426 | 1426 | 758 | 0.5316 | 0 | 0 | 0.0087 | 2.9470 | 3245.7512 | 0 | TRUE |
| 0 | 2021 | 1426 | 1426 | 829 | 0.5813 | 0 | 0 | 0.0019 | 2.5018 | 631.1822 | 0 | TRUE |
| 0 | 2022 | 1426 | 1426 | 784 | 0.5498 | 0 | 0 | 0.0015 | 3.1039 | 933.6260 | 0 | TRUE |
| 0 | 2023 | 1426 | 1426 | 975 | 0.6837 | 0 | 0 | 0.0009 | 3.3365 | 994.4939 | 0 | TRUE |
| 0 | 2024 | 1426 | 1426 | 972 | 0.6816 | 0 | 0 | 0.0007 | 3.1349 | 1016.9196 | 0 | TRUE |

Transiciones observadas entre 2020 y 2021:

| treated | municipalities | positive_to_zero | zero_to_positive | zero_both | positive_both |
|---|---|---|---|---|---|
| 1 | 247 | 59 | 20 | 30 | 138 |
| 0 | 1426 | 256 | 185 | 573 | 412 |

Diagnóstico de unidades IHS (puntos sin nueva inferencia): el multiplicador se aplica al gasto en niveles antes de transformar. Comparar esos puntos documenta sensibilidad del estimando a la unidad; no permite escoger una unidad por significancia.

| fe_id | config_id | outcome_scale_multiplier | contrast | estimate | inference | transformed_unit |
|---|---|---|---|---|---|---|
| municipal_plus_state_year | security_ihs_state_year | 0.0010 | post_average_vs_2020 | -0.0423 | point_only_not_computed | thousands_of_pesos_2020_pc |
| municipal_plus_state_year | security_ihs_state_year | 0.0010 | post_minus_pre | -0.0109 | point_only_not_computed | thousands_of_pesos_2020_pc |
| municipal_plus_state_year | security_ihs_state_year | 1.0000 | post_average_vs_2020 | -1.2032 | point_only_not_computed | pesos_2020_pc |
| municipal_plus_state_year | security_ihs_state_year | 1.0000 | post_minus_pre | -0.6603 | point_only_not_computed | pesos_2020_pc |
| municipal_plus_state_year | security_ihs_state_year | 1000.0000 | post_average_vs_2020 | -1.7734 | point_only_not_computed | one_thousandth_of_peso_2020_pc |
| municipal_plus_state_year | security_ihs_state_year | 1000.0000 | post_minus_pre | -1.1370 | point_only_not_computed | one_thousandth_of_peso_2020_pc |
| municipal_plus_year | security_ihs_year | 0.0010 | post_average_vs_2020 | -0.0407 | point_only_not_computed | thousands_of_pesos_2020_pc |
| municipal_plus_year | security_ihs_year | 0.0010 | post_minus_pre | -0.0134 | point_only_not_computed | thousands_of_pesos_2020_pc |
| municipal_plus_year | security_ihs_year | 1.0000 | post_average_vs_2020 | -1.4544 | point_only_not_computed | pesos_2020_pc |
| municipal_plus_year | security_ihs_year | 1.0000 | post_minus_pre | -1.0714 | point_only_not_computed | pesos_2020_pc |
| municipal_plus_year | security_ihs_year | 1000.0000 | post_average_vs_2020 | -3.0117 | point_only_not_computed | one_thousandth_of_peso_2020_pc |
| municipal_plus_year | security_ihs_year | 1000.0000 | post_minus_pre | -2.7010 | point_only_not_computed | one_thousandth_of_peso_2020_pc |

## Configuraciones y muestra

| config_id | outcome_id | transformation | fe_id | municipalities | recipients | B |
|---|---|---|---|---|---|---|
| security_log1p_state_year | security_spending | log1p | municipal_plus_state_year | 1673 | 247 | 9999 |
| security_ihs_state_year | security_spending | asinh | municipal_plus_state_year | 1673 | 247 | 9999 |
| security_log1p_year | security_spending | log1p | municipal_plus_year | 1673 | 247 | 9999 |
| security_ihs_year | security_spending | asinh | municipal_plus_year | 1673 | 247 | 9999 |
| narcomenudeo_state_year | narcomenudeo | level | municipal_plus_state_year | 1970 | 258 | 9999 |
| narcomenudeo_year | narcomenudeo | level | municipal_plus_year | 1970 | 258 | 9999 |

Muestras originales del piloto y exclusiones por covariables:

| outcome_id | cgbs_municipalities | cgbs_recipients | retained_municipalities | retained_recipients | retained_controls | excluded_missing_x | excluded_recipients_missing_x | nobs | states | mean_positive_dose | pre_window | post_window | covariate_year |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| security_spending | 1777 | 250 | 1673 | 247 | 1426 | 104 | 3 | 13384 | 31 | 1.7094 | 2017-2020 | 2021-2024 | 2015 |
| narcomenudeo | 2350 | 262 | 1970 | 258 | 1712 | 380 | 4 | 15760 | 31 | 1.7331 | 2017-2020 | 2021-2024 | 2015 |

El soporte poblacional sigue siendo limitado. El cambio de transformación o de efectos fijos no crea municipios de comparación en regiones sin soporte. Diagnósticos ya documentados, mantenidos en la misma muestra:

| outcome_id | covariate | control_min | control_p05 | control_p95 | control_max | treated_min | treated_max | treated_median | control_median | treated_outside_control_range | treated_outside_control_p05_p95 | treated_without_state_controls | treated_outside_state_control_range | dose_covariate_correlation_treated |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| security_spending | log_population_2015 | 4.4998 | 6.6201 | 10.7827 | 11.4111 | 10.7826 | 14.3539 | 11.9773 | 9.2118 | 215 | 246 | 13 | 223 | -0.6102 |
| narcomenudeo | log_population_2015 | 4.4998 | 6.6959 | 10.7873 | 11.4325 | 10.7826 | 14.3539 | 11.9692 | 9.2445 | 221 | 257 | 5 | 240 | -0.6134 |

## Comparación de referencia

Las filas siguientes pertenecen a `heterogeneous_slopes` y al contraste entre ventanas. Cada intervalo es puntual; ni su exclusión de cero ni la comparación visual de intervalos constituye una prueba de diferencia entre configuraciones.

| config_id | estimate | wild_ci_low | wild_ci_high | wild_p | holm_outcome_pair_log1p | holm_outcome_pair_ihs | holm_two_outcomes | holm_all_summaries | mean_pre_p | all_pre_p |
|---|---|---|---|---|---|---|---|---|---|---|
| security_log1p_state_year | -0.5604 | -1.0107 | -0.0811 | 0.0275 | 0.0550 | NA | 0.0550 | 0.2535 | 0.0305 | 0.1255 |
| security_ihs_state_year | -0.6603 | -1.2058 | -0.1291 | 0.0211 | NA | 0.0422 | 0.0422 | 0.2535 | 0.0233 | 0.1483 |
| security_log1p_year | -0.8945 | -1.2607 | -0.5550 | 0.0001 | 0.0002 | NA | 0.0002 | 0.0037 | 0.2239 | 0.0043 |
| security_ihs_year | -1.0714 | -1.5014 | -0.6790 | 0.0001 | NA | 0.0002 | 0.0002 | 0.0037 | 0.2215 | 0.0038 |
| narcomenudeo_state_year | 6.9992 | -2.4096 | 17.2480 | 0.1393 | 0.1393 | 0.1393 | 0.1393 | 0.4125 | 0.1959 | 0.9422 |
| narcomenudeo_year | 11.2277 | 0.7200 | 23.7520 | 0.0365 | 0.0365 | 0.0365 | 0.0365 | 0.2535 | 0.7204 | 0.6642 |

## Todos los resúmenes prefijados

Se preservan las familias Holm del estimador: `holm_outcome_pair_log1p`, `holm_outcome_pair_ihs`, `holm_two_outcomes`, `holm_all_summaries`. Las parejas usan gasto log1p o gasto IHS por separado, junto con narcomenudeo, dentro de cada combinación FE/modelo/contraste. `holm_two_outcomes` usa la transformación propia del gasto y la pareja IHS para narcomenudeo. `holm_all_summaries` ajusta los 42 resúmenes de la extensión. No se combinan valores ajustados de familias diferentes ni se selecciona la familia que produce el menor p. Los p reportados como cero se muestran como <0.0001, según la resolución Monte Carlo.

| config_id | spec_id | contrast | estimate | wild_ci_low | wild_ci_high | wild_p | holm_outcome_pair_log1p | holm_outcome_pair_ihs | holm_two_outcomes | holm_all_summaries |
|---|---|---|---|---|---|---|---|---|---|---|
| security_log1p_state_year | conditional_intensity | post_average_vs_2020 | -0.6652 | -0.9274 | -0.3881 | <0.0001 | <0.0001 | NA | <0.0001 | <0.0001 |
| security_log1p_state_year | conditional_intensity | post_minus_pre | -0.5014 | -0.6374 | -0.3358 | <0.0001 | <0.0001 | NA | <0.0001 | <0.0001 |
| security_log1p_state_year | conditional_extensive_intensive | post_average_vs_2020 | -1.0773 | -1.9673 | -0.2628 | 0.0139 | 0.0184 | NA | 0.0184 | 0.2224 |
| security_log1p_state_year | conditional_extensive_intensive | post_minus_pre | -0.5583 | -0.9888 | -0.1225 | 0.0171 | 0.0342 | NA | 0.0342 | 0.2535 |
| security_log1p_state_year | heterogeneous_slopes | post_average_vs_2020 | -1.0593 | -1.9999 | -0.2116 | 0.0178 | 0.0198 | NA | 0.0198 | 0.2535 |
| security_log1p_state_year | heterogeneous_slopes | post_minus_pre | -0.5604 | -1.0107 | -0.0811 | 0.0275 | 0.0550 | NA | 0.0550 | 0.2535 |
| security_log1p_state_year | heterogeneous_cohort_trend | post_average_vs_2020 | -1.3594 | -2.1614 | -0.4816 | 0.0053 | 0.0076 | NA | 0.0076 | 0.1248 |
| security_ihs_state_year | conditional_intensity | post_average_vs_2020 | -0.7833 | -1.0768 | -0.4648 | 0.0001 | NA | 0.0002 | 0.0002 | 0.0037 |
| security_ihs_state_year | conditional_intensity | post_minus_pre | -0.5970 | -0.7555 | -0.4089 | <0.0001 | NA | <0.0001 | <0.0001 | <0.0001 |
| security_ihs_state_year | conditional_extensive_intensive | post_average_vs_2020 | -1.2274 | -2.1780 | -0.3516 | 0.0091 | NA | 0.0182 | 0.0182 | 0.1911 |
| security_ihs_state_year | conditional_extensive_intensive | post_minus_pre | -0.6594 | -1.1452 | -0.1419 | 0.0176 | NA | 0.0352 | 0.0352 | 0.2535 |
| security_ihs_state_year | heterogeneous_slopes | post_average_vs_2020 | -1.2032 | -2.2383 | -0.2422 | 0.0185 | NA | 0.0198 | 0.0198 | 0.2535 |
| security_ihs_state_year | heterogeneous_slopes | post_minus_pre | -0.6603 | -1.2058 | -0.1291 | 0.0211 | NA | 0.0422 | 0.0422 | 0.2535 |
| security_ihs_state_year | heterogeneous_cohort_trend | post_average_vs_2020 | -1.5238 | -2.3625 | -0.5764 | 0.0052 | NA | 0.0076 | 0.0076 | 0.1248 |
| security_log1p_year | conditional_intensity | post_average_vs_2020 | -0.7619 | -1.0217 | -0.4733 | 0.0003 | 0.0006 | NA | 0.0006 | 0.0099 |
| security_log1p_year | conditional_intensity | post_minus_pre | -0.6432 | -0.7611 | -0.5088 | <0.0001 | <0.0001 | NA | <0.0001 | <0.0001 |
| security_log1p_year | conditional_extensive_intensive | post_average_vs_2020 | -1.2386 | -2.0061 | -0.5019 | 0.0024 | 0.0048 | NA | 0.0048 | 0.0648 |
| security_log1p_year | conditional_extensive_intensive | post_minus_pre | -0.8597 | -1.1967 | -0.5052 | 0.0003 | 0.0006 | NA | 0.0006 | 0.0099 |
| security_log1p_year | heterogeneous_slopes | post_average_vs_2020 | -1.2559 | -2.0632 | -0.5379 | 0.0012 | 0.0024 | NA | 0.0024 | 0.0348 |
| security_log1p_year | heterogeneous_slopes | post_minus_pre | -0.8945 | -1.2607 | -0.5550 | 0.0001 | 0.0002 | NA | 0.0002 | 0.0037 |
| security_log1p_year | heterogeneous_cohort_trend | post_average_vs_2020 | -1.2959 | -2.2436 | -0.2343 | 0.0219 | 0.0438 | NA | 0.0438 | 0.2535 |
| security_ihs_year | conditional_intensity | post_average_vs_2020 | -0.9022 | -1.1955 | -0.5796 | 0.0001 | NA | 0.0002 | 0.0002 | 0.0037 |
| security_ihs_year | conditional_intensity | post_minus_pre | -0.7684 | -0.9061 | -0.6139 | <0.0001 | NA | <0.0001 | <0.0001 | <0.0001 |
| security_ihs_year | conditional_extensive_intensive | post_average_vs_2020 | -1.4330 | -2.2598 | -0.6242 | 0.0018 | NA | 0.0036 | 0.0036 | 0.0504 |
| security_ihs_year | conditional_extensive_intensive | post_minus_pre | -1.0292 | -1.4277 | -0.6080 | 0.0006 | NA | 0.0012 | 0.0012 | 0.0186 |
| security_ihs_year | heterogeneous_slopes | post_average_vs_2020 | -1.4544 | -2.2927 | -0.6655 | 0.0009 | NA | 0.0018 | 0.0018 | 0.0270 |
| security_ihs_year | heterogeneous_slopes | post_minus_pre | -1.0714 | -1.5014 | -0.6790 | 0.0001 | NA | 0.0002 | 0.0002 | 0.0037 |
| security_ihs_year | heterogeneous_cohort_trend | post_average_vs_2020 | -1.4796 | -2.4820 | -0.3153 | 0.0169 | NA | 0.0338 | 0.0338 | 0.2535 |
| narcomenudeo_state_year | conditional_intensity | post_average_vs_2020 | 7.7018 | 0.7765 | 15.9159 | 0.0244 | 0.0244 | 0.0244 | 0.0244 | 0.2535 |
| narcomenudeo_state_year | conditional_intensity | post_minus_pre | 4.9207 | -1.4598 | 12.5032 | 0.1624 | 0.1624 | 0.1624 | 0.1624 | 0.4125 |
| narcomenudeo_state_year | conditional_extensive_intensive | post_average_vs_2020 | 8.6148 | 1.9874 | 15.6451 | 0.0092 | 0.0184 | 0.0182 | 0.0182 | 0.1911 |
| narcomenudeo_state_year | conditional_extensive_intensive | post_minus_pre | 5.7171 | -1.9717 | 13.8095 | 0.1375 | 0.1375 | 0.1375 | 0.1375 | 0.4125 |
| narcomenudeo_state_year | heterogeneous_slopes | post_average_vs_2020 | 10.0758 | 2.8075 | 18.0852 | 0.0099 | 0.0198 | 0.0198 | 0.0198 | 0.1911 |
| narcomenudeo_state_year | heterogeneous_slopes | post_minus_pre | 6.9992 | -2.4096 | 17.2480 | 0.1393 | 0.1393 | 0.1393 | 0.1393 | 0.4125 |
| narcomenudeo_state_year | heterogeneous_cohort_trend | post_average_vs_2020 | 14.7587 | 5.0813 | 25.5787 | 0.0038 | 0.0076 | 0.0076 | 0.0076 | 0.0950 |
| narcomenudeo_year | conditional_intensity | post_average_vs_2020 | 9.4693 | 2.8648 | 17.1727 | 0.0025 | 0.0025 | 0.0025 | 0.0025 | 0.0650 |
| narcomenudeo_year | conditional_intensity | post_minus_pre | 7.6633 | 1.3967 | 15.4720 | 0.0096 | 0.0096 | 0.0096 | 0.0096 | 0.1911 |
| narcomenudeo_year | conditional_extensive_intensive | post_average_vs_2020 | 11.7250 | 2.8355 | 21.3178 | 0.0095 | 0.0095 | 0.0095 | 0.0095 | 0.1911 |
| narcomenudeo_year | conditional_extensive_intensive | post_minus_pre | 9.9480 | -0.7998 | 22.1705 | 0.0693 | 0.0693 | 0.0693 | 0.0693 | 0.2772 |
| narcomenudeo_year | heterogeneous_slopes | post_average_vs_2020 | 12.9423 | 4.0050 | 23.2332 | 0.0070 | 0.0070 | 0.0070 | 0.0070 | 0.1540 |
| narcomenudeo_year | heterogeneous_slopes | post_minus_pre | 11.2277 | 0.7200 | 23.7520 | 0.0365 | 0.0365 | 0.0365 | 0.0365 | 0.2535 |
| narcomenudeo_year | heterogeneous_cohort_trend | post_average_vs_2020 | 15.4818 | 1.9167 | 30.5987 | 0.0258 | 0.0438 | 0.0338 | 0.0338 | 0.2535 |

## Diagnósticos previos

| config_id | spec_id | test | restrictions | wild_p | status |
|---|---|---|---|---|---|
| security_log1p_state_year | conditional_intensity | mean_recipient_leads | 3 | 0.1375 | ok |
| security_log1p_state_year | conditional_intensity | all_exposure_leads | 3 | 0.1487 | ok |
| security_log1p_state_year | conditional_extensive_intensive | mean_recipient_leads | 3 | 0.0180 | ok |
| security_log1p_state_year | conditional_extensive_intensive | all_exposure_leads | 6 | 0.0294 | ok |
| security_log1p_state_year | heterogeneous_slopes | mean_recipient_leads | 3 | 0.0305 | ok |
| security_log1p_state_year | heterogeneous_slopes | all_exposure_leads | 24 | 0.1255 | ok |
| security_log1p_state_year | heterogeneous_cohort_trend | pretrend_not_tested | 0 | NA | not_applicable |
| security_ihs_state_year | conditional_intensity | mean_recipient_leads | 3 | 0.1764 | ok |
| security_ihs_state_year | conditional_intensity | all_exposure_leads | 3 | 0.1680 | ok |
| security_ihs_state_year | conditional_extensive_intensive | mean_recipient_leads | 3 | 0.0222 | ok |
| security_ihs_state_year | conditional_extensive_intensive | all_exposure_leads | 6 | 0.0282 | ok |
| security_ihs_state_year | heterogeneous_slopes | mean_recipient_leads | 3 | 0.0233 | ok |
| security_ihs_state_year | heterogeneous_slopes | all_exposure_leads | 24 | 0.1483 | ok |
| security_ihs_state_year | heterogeneous_cohort_trend | pretrend_not_tested | 0 | NA | not_applicable |
| security_log1p_year | conditional_intensity | mean_recipient_leads | 3 | 0.5586 | ok |
| security_log1p_year | conditional_intensity | all_exposure_leads | 3 | 0.5534 | ok |
| security_log1p_year | conditional_extensive_intensive | mean_recipient_leads | 3 | 0.1997 | ok |
| security_log1p_year | conditional_extensive_intensive | all_exposure_leads | 6 | 0.3168 | ok |
| security_log1p_year | heterogeneous_slopes | mean_recipient_leads | 3 | 0.2239 | ok |
| security_log1p_year | heterogeneous_slopes | all_exposure_leads | 24 | 0.0043 | ok |
| security_log1p_year | heterogeneous_cohort_trend | pretrend_not_tested | 0 | NA | not_applicable |
| security_ihs_year | conditional_intensity | mean_recipient_leads | 3 | 0.5005 | ok |
| security_ihs_year | conditional_intensity | all_exposure_leads | 3 | 0.5011 | ok |
| security_ihs_year | conditional_extensive_intensive | mean_recipient_leads | 3 | 0.1816 | ok |
| security_ihs_year | conditional_extensive_intensive | all_exposure_leads | 6 | 0.3141 | ok |
| security_ihs_year | heterogeneous_slopes | mean_recipient_leads | 3 | 0.2215 | ok |
| security_ihs_year | heterogeneous_slopes | all_exposure_leads | 24 | 0.0038 | ok |
| security_ihs_year | heterogeneous_cohort_trend | pretrend_not_tested | 0 | NA | not_applicable |
| narcomenudeo_state_year | conditional_intensity | mean_recipient_leads | 3 | 0.3496 | ok |
| narcomenudeo_state_year | conditional_intensity | all_exposure_leads | 3 | 0.3445 | ok |
| narcomenudeo_state_year | conditional_extensive_intensive | mean_recipient_leads | 3 | 0.1955 | ok |
| narcomenudeo_state_year | conditional_extensive_intensive | all_exposure_leads | 6 | 0.3497 | ok |
| narcomenudeo_state_year | heterogeneous_slopes | mean_recipient_leads | 3 | 0.1959 | ok |
| narcomenudeo_state_year | heterogeneous_slopes | all_exposure_leads | 24 | 0.9422 | ok |
| narcomenudeo_state_year | heterogeneous_cohort_trend | pretrend_not_tested | 0 | NA | not_applicable |
| narcomenudeo_year | conditional_intensity | mean_recipient_leads | 3 | 0.4568 | ok |
| narcomenudeo_year | conditional_intensity | all_exposure_leads | 3 | 0.4663 | ok |
| narcomenudeo_year | conditional_extensive_intensive | mean_recipient_leads | 3 | 0.7167 | ok |
| narcomenudeo_year | conditional_extensive_intensive | all_exposure_leads | 6 | 0.9056 | ok |
| narcomenudeo_year | heterogeneous_slopes | mean_recipient_leads | 3 | 0.7204 | ok |
| narcomenudeo_year | heterogeneous_slopes | all_exposure_leads | 24 | 0.6642 | ok |
| narcomenudeo_year | heterogeneous_cohort_trend | pretrend_not_tested | 0 | NA | not_applicable |

La prueba del promedio de anticipos y la prueba de todos los coeficientes de exposición son hipótesis distintas. No rechazar no acredita exogeneidad estricta ni ausencia de selección sobre ganancias. La tendencia lineal tiene una restricción contrafactual impuesta y no una prueba saturada equivalente.

## Diagnósticos numéricos y verificación

| config_id | spec_id | regressors | rank | condition_number | fwl_coefficient_max_error | fwl_residual_max_error | crv1_relative_error |
|---|---|---|---|---|---|---|---|
| security_log1p_state_year | conditional_intensity | 28 | 28 | 7.46181051 | 1.517e-13 | 9.386e-13 | 8.887e-14 |
| security_log1p_state_year | conditional_extensive_intensive | 35 | 35 | 15.72817135 | 3.751e-12 | 2.651e-12 | 2.236e-12 |
| security_log1p_state_year | heterogeneous_slopes | 77 | 77 | 46.61541470 | 5.415e-12 | 3.482e-12 | 8.814e-13 |
| security_log1p_state_year | heterogeneous_cohort_trend | 54 | 54 | 46.15418996 | 9.738e-12 | 2.767e-12 | 2.265e-12 |
| security_ihs_state_year | conditional_intensity | 28 | 28 | 7.46181051 | 1.860e-13 | 1.101e-12 | 8.659e-14 |
| security_ihs_state_year | conditional_extensive_intensive | 35 | 35 | 15.72817135 | 4.226e-12 | 2.978e-12 | 2.268e-12 |
| security_ihs_state_year | heterogeneous_slopes | 77 | 77 | 46.61541470 | 6.059e-12 | 3.896e-12 | 8.887e-13 |
| security_ihs_state_year | heterogeneous_cohort_trend | 54 | 54 | 46.15418996 | 1.085e-11 | 3.141e-12 | 1.946e-12 |
| security_log1p_year | conditional_intensity | 35 | 35 | 20.53450871 | 3.343e-13 | 1.482e-12 | 1.751e-12 |
| security_log1p_year | conditional_extensive_intensive | 42 | 42 | 35.40568324 | 2.272e-12 | 1.212e-12 | 2.568e-12 |
| security_log1p_year | heterogeneous_slopes | 84 | 84 | 97.96197135 | 4.033e-12 | 6.164e-12 | 2.441e-12 |
| security_log1p_year | heterogeneous_cohort_trend | 61 | 61 | 52.29329258 | 1.339e-11 | 3.787e-12 | 1.043e-11 |
| security_ihs_year | conditional_intensity | 35 | 35 | 20.53450871 | 3.988e-13 | 1.756e-12 | 1.695e-12 |
| security_ihs_year | conditional_extensive_intensive | 42 | 42 | 35.40568324 | 2.574e-12 | 1.359e-12 | 2.557e-12 |
| security_ihs_year | heterogeneous_slopes | 84 | 84 | 97.96197135 | 4.570e-12 | 7.183e-12 | 2.364e-12 |
| security_ihs_year | heterogeneous_cohort_trend | 61 | 61 | 52.29329258 | 1.526e-11 | 4.335e-12 | 9.214e-12 |
| narcomenudeo_state_year | conditional_intensity | 28 | 28 | 7.48991217 | 6.893e-12 | 2.886e-11 | 1.845e-13 |
| narcomenudeo_state_year | conditional_extensive_intensive | 35 | 35 | 15.85879482 | 4.574e-12 | 1.342e-11 | 7.135e-14 |
| narcomenudeo_state_year | heterogeneous_slopes | 77 | 77 | 47.87222604 | 1.320e-10 | 7.857e-11 | 3.698e-13 |
| narcomenudeo_state_year | heterogeneous_cohort_trend | 54 | 54 | 46.17242245 | 3.405e-11 | 2.776e-11 | 7.364e-14 |
| narcomenudeo_year | conditional_intensity | 35 | 35 | 21.24592493 | 1.110e-11 | 4.875e-11 | 1.309e-12 |
| narcomenudeo_year | conditional_extensive_intensive | 42 | 42 | 36.29660530 | 1.916e-11 | 1.137e-11 | 1.773e-12 |
| narcomenudeo_year | heterogeneous_slopes | 84 | 84 | 103.20494438 | 1.405e-10 | 1.744e-10 | 3.050e-12 |
| narcomenudeo_year | heterogeneous_cohort_trend | 61 | 61 | 53.77700321 | 6.418e-11 | 5.492e-11 | 2.734e-12 |

Validación independiente 12: 1160/1160 comprobaciones aprobadas.

Los CSV, gráficos y tablas constituyen resultados condicionales y exploratorios. Persisten las restricciones de continuidad contrafactual, no anticipación, selección de pendientes y soporte. Los registros de narcomenudeo pueden responder a actividad policial y a cambios de reporte.

## Trazabilidad y reproducción

| file | md5 |
|---|---|
| wooldridge_ihs_fe_estimates.csv | 70e8ce8d50c667b4fc76f857c0502ebd |
| wooldridge_ihs_fe_pretrend_tests.csv | c2db16db967ef0d9747f129d988f1b3a |
| wooldridge_ihs_fe_fit_diagnostics.csv | ee38d8764c83ac6a3f76827a728c5fa7 |
| wooldridge_ihs_fe_fiscal_transform_audit.csv | 4e94a1fb62284a9584411d690c3c8ee1 |
| wooldridge_ihs_fe_zero_transitions.csv | 87db6af0258108428466280cf6e6d394 |
| wooldridge_ihs_fe_unit_scale_diagnostics.csv | a017f3482e9fcef0fbbabf414b002ff3 |
| wooldridge_pilot_sample_summary.csv | 8e6a2e393370f260bdf71f7c43a8a7b2 |
| wooldridge_pilot_covariate_support.csv | fb23b58d579509e7a1479900b7882792 |
| wooldridge_ihs_fe_analysis_plan_2026_10_08.md | 24734bf6611a22deaccf47cadbfca7bc |
| 73_wooldridge_ihs_fe_figures_tables.R | 15d8f77090bdb315f8c7dca812411edc |

```sh
Rscript Codigo/04_analysis/72_wooldridge_ihs_fe_robustness.R
Rscript Codigo/tests/12_validate_wooldridge_ihs_fe.R
Rscript Codigo/05_figures_tables/73_wooldridge_ihs_fe_figures_tables.R
```

Este generador sólo escribe figuras `wooldridge_ihs_fe_*`, la tabla nueva, el manifest de figuras y este memo. Los resultados anteriores y las fuentes del manuscrito se conservan.
