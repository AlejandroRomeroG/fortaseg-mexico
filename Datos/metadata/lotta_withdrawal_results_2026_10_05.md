# Diagnósticos completos del piloto LoTTA de retirada (script 67)

Generado desde las salidas finales de 67 a 2026-10-06 00:27:59 UTC.

Este documento complementa la síntesis generada por 68 y el plan previo. Es un piloto exploratorio definido después de conocer análisis anteriores, no una confirmación independiente ni un prerregistro. Incluye todos los modelos fijados antes de esta estimación; los no convergentes se conservan para documentar el fallo y no se acreditan como resúmenes inferenciales. Ningún ajuste estima por sí solo el efecto exclusivo de abolir FORTASEG.

## Ejecución y puerta de convergencia

Se usaron cuatro cadenas por ajuste, con adaptación de 2,000, burn-in de 5,000 y 10,000 draws retenidos por cadena en el primer intento; hasta dos reinicios adicionales duplican esas longitudes. Cada intento conserva su solicitud, inicialización, semillas, draws, diagnóstico y resultado. Los reinicios responden a convergencia y adaptación, no al signo. No se concatenan cadenas de intentos diferentes.

El estado converged exige adaptación completada, Rhat de rango/plegado ≤ 1.01 y ESSbulk y ESStail ≥ 1,000 en eff, kl, kr, sigma1l/r, tau2pl/r y sigma_state donde aplica; también exige pasar cada elemento del vector de efectos estatales. El umbral es una condición de precisión Monte Carlo, no de validez del likelihood o de identificación causal. Los coeficientes auxiliares se diagnostican y se reportan aunque no formen parte de esa puerta.

Escala descriptiva de los cambios observados, sin modificar ninguna muestra o modelo:

| outcome_id | n | n_exact_zero | median | sd | min | max |
| --- | --- | --- | --- | --- | --- | --- |
| security_log |     220 |      14 | -0.399053 | 1.59533 | -5.4031 | 4.59429 |
| security_pc |     220 |      14 | -1.72271 | 74.5256 | -436.703 | 452.693 |
| inegi_homicide |     246 |      11 | -0.744369 |  18.507 | -122.794 | 65.7357 |
| sesnsp_homicide |     243 |      11 | -0.823859 | 15.2034 | -84.4206 | 85.8345 |
| total_crime |     243 |       1 | 76.8564 | 280.162 |  -666.1 | 1909.54 |
| narcomenudeo |     243 |      11 | 2.57422 | 44.9377 | -210.21 | 376.096 |

n_exact_zero cuenta cambios exactamente iguales a cero; no implica ausencia de actividad ni imputación.

| status | modelos |
| --- | --- |
| converged |      15 |
| not_converged |      15 |

La siguiente tabla corresponde sólo al intento final de cada ajuste. min_ESS y max_Rhat se calculan sobre los parámetros de la puerta, incluidos los efectos estatales. auxiliary_fail cuenta los otros parámetros que incumplen al menos un umbral, sin ocultarlos.

| outcome_id | model_id | status | attempt | max_Rhat | min_ESSbulk | min_ESStail | gate_fail | auxiliary_fail |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| inegi_homicide | iid_author | not_converged |       2 | 1.007171 | 691.053 |  1644.1 |       1 |       6 |
| inegi_homicide | iid_matched | converged |       0 | 1.000988 | 1748.68 |  4914.2 |       0 |       3 |
| inegi_homicide | state_re_0_5 | converged |       0 | 1.001925 | 1786.44 | 4113.39 |       0 |       4 |
| inegi_homicide | state_re_1 | converged |       0 | 1.001406 |    1697 | 1337.72 |       0 |       3 |
| inegi_homicide | state_re_2 | converged |       0 | 1.001698 | 1543.85 | 2593.07 |       0 |       5 |
| narcomenudeo | iid_author | not_converged |       2 | 1.010037 |  431.85 | 874.708 |       1 |       8 |
| narcomenudeo | iid_matched | not_converged |       2 | 1.004840 | 942.387 |  583.39 |       3 |       5 |
| narcomenudeo | state_re_0_5 | not_converged |       2 | 1.002187 | 1177.87 | 729.769 |       3 |       5 |
| narcomenudeo | state_re_1 | not_converged |       2 | 1.008773 | 915.055 | 454.106 |       3 |       5 |
| narcomenudeo | state_re_2 | not_converged |       2 | 1.009154 | 827.453 | 546.455 |       3 |       5 |
| security_log | iid_author | not_converged |       2 | 1.008514 | 139.735 | 641.902 |       2 |       8 |
| security_log | iid_matched | converged |       2 | 1.003701 |  1471.6 | 2217.65 |       0 |       3 |
| security_log | state_re_0_5 | converged |       2 | 1.002719 |  1240.3 | 1988.28 |       0 |       3 |
| security_log | state_re_1 | converged |       2 | 1.002090 | 1021.67 | 1925.15 |       0 |       3 |
| security_log | state_re_2 | converged |       2 | 1.001129 | 1202.91 | 2760.81 |       0 |       3 |
| security_pc | iid_author | not_converged |       2 | 1.026831 | 254.469 | 1122.25 |       2 |       8 |
| security_pc | iid_matched | converged |       2 | 1.002378 | 1124.34 | 5300.39 |       0 |       4 |
| security_pc | state_re_0_5 | not_converged |       2 | 1.004202 | 950.977 |  4324.3 |       1 |       4 |
| security_pc | state_re_1 | converged |       2 | 1.002516 | 1150.21 | 5271.94 |       0 |       3 |
| security_pc | state_re_2 | converged |       2 | 1.003896 | 1232.57 | 5125.09 |       0 |       4 |
| sesnsp_homicide | iid_author | not_converged |       2 | 1.007632 | 776.427 | 2245.49 |       1 |       4 |
| sesnsp_homicide | iid_matched | converged |       0 | 1.002231 | 1435.63 | 3585.59 |       0 |       5 |
| sesnsp_homicide | state_re_0_5 | converged |       0 | 1.002479 | 1377.96 | 3415.83 |       0 |       5 |
| sesnsp_homicide | state_re_1 | converged |       0 | 1.002875 | 1381.63 | 4261.59 |       0 |       5 |
| sesnsp_homicide | state_re_2 | converged |       0 | 1.004219 | 1340.26 |  3477.4 |       0 |       5 |
| total_crime | iid_author | not_converged |       2 | 1.005938 | 738.991 | 571.078 |       2 |       7 |
| total_crime | iid_matched | not_converged |       2 | 1.002188 | 2658.69 | 698.357 |       1 |       0 |
| total_crime | state_re_0_5 | not_converged |       2 | 1.020479 | 207.782 | 1015.74 |       3 |       4 |
| total_crime | state_re_1 | not_converged |       2 | 1.008395 | 349.118 | 1050.63 |       3 |       4 |
| total_crime | state_re_2 | not_converged |       2 | 1.023806 |  380.56 | 953.642 |       3 |       4 |

Parámetros que incumplen la puerta en el último intento:

| outcome_id | model_id | variable | rhat | ess_bulk | ess_tail |
| --- | --- | --- | --- | --- | --- |
| inegi_homicide | iid_author | eff | 1.007171 | 691.053 |  1644.1 |
| narcomenudeo | iid_author | eff | 1.010037 |  431.85 | 874.708 |
| narcomenudeo | iid_matched | kl | 1.004840 | 1099.99 |  583.39 |
| narcomenudeo | iid_matched | sigma1l | 1.004253 | 942.387 |  853.58 |
| narcomenudeo | iid_matched | tau2pl | 1.003972 | 988.633 | 951.736 |
| narcomenudeo | state_re_0_5 | kl | 1.002057 | 1177.87 | 729.769 |
| narcomenudeo | state_re_0_5 | sigma1l | 1.002187 | 1239.77 | 758.761 |
| narcomenudeo | state_re_0_5 | tau2pl | 1.001959 | 1272.05 |  798.61 |
| narcomenudeo | state_re_1 | kl | 1.007246 | 915.055 | 454.106 |
| narcomenudeo | state_re_1 | sigma1l | 1.008773 | 970.571 | 494.041 |
| narcomenudeo | state_re_1 | tau2pl | 1.008521 | 980.666 | 507.391 |
| narcomenudeo | state_re_2 | kl | 1.009154 | 827.453 | 546.455 |
| narcomenudeo | state_re_2 | sigma1l | 1.007071 | 980.955 | 624.637 |
| narcomenudeo | state_re_2 | tau2pl | 1.006751 | 1025.05 | 607.773 |
| security_log | iid_author | eff | 1.007921 | 214.616 | 641.902 |
| security_log | iid_author | kl | 1.008514 | 139.735 | 662.221 |
| security_pc | iid_author | eff | 1.026831 | 254.469 | 1122.25 |
| security_pc | iid_author | kl | 1.011939 | 341.474 |  1127.8 |
| security_pc | state_re_0_5 | kl | 1.004202 | 950.977 |  4324.3 |
| sesnsp_homicide | iid_author | eff | 1.007632 | 776.427 | 2245.49 |
| total_crime | iid_author | eff | 1.003862 | 738.991 | 1197.63 |
| total_crime | iid_author | kl | 1.005938 | 1135.98 | 571.078 |
| total_crime | iid_matched | kl | 1.002188 | 2658.69 | 698.357 |
| total_crime | state_re_0_5 | kl | 1.017737 |  210.63 | 1371.13 |
| total_crime | state_re_0_5 | sigma1l | 1.020479 | 207.782 | 1015.74 |
| total_crime | state_re_0_5 | tau2pl | 1.017618 | 263.424 | 1018.36 |
| total_crime | state_re_1 | kl | 1.008395 | 349.118 |  1738.2 |
| total_crime | state_re_1 | sigma1l | 1.006501 | 399.572 | 1050.63 |
| total_crime | state_re_1 | tau2pl | 1.004272 | 553.745 | 1050.71 |
| total_crime | state_re_2 | kl | 1.023806 |  380.56 | 1353.97 |
| total_crime | state_re_2 | sigma1l | 1.019277 | 455.235 | 953.642 |
| total_crime | state_re_2 | tau2pl | 1.012989 | 635.178 | 975.881 |

Coeficientes auxiliares a0–a3, de ambos lados, en las seis referencias RE1 (último intento). Se muestran también los que cumplen; pass exige simultáneamente Rhat y ambos ESS:

| outcome_id | status | variable | rhat | ess_bulk | ess_tail | pass |
| --- | --- | --- | --- | --- | --- | --- |
| inegi_homicide | converged | a0l | 1.002563 | 1486.89 | 3325.93 | TRUE |
| inegi_homicide | converged | a0r | 1.001131 | 1871.16 | 4789.03 | TRUE |
| inegi_homicide | converged | a1l | 1.003644 | 1088.94 | 2035.33 | TRUE |
| inegi_homicide | converged | a1r | 1.002394 | 1024.38 | 2189.49 | TRUE |
| inegi_homicide | converged | a2l | 1.011179 | 664.848 | 1258.73 | FALSE |
| inegi_homicide | converged | a2r | 1.002372 | 856.683 | 1652.31 | FALSE |
| inegi_homicide | converged | a3l | 1.010741 | 780.172 | 1733.49 | FALSE |
| inegi_homicide | converged | a3r | 1.000887 | 1420.22 | 2553.42 | TRUE |
| narcomenudeo | not_converged | a0l | 1.005970 | 959.323 | 3043.94 | FALSE |
| narcomenudeo | not_converged | a0r | 1.001192 | 8258.99 | 22726.6 | TRUE |
| narcomenudeo | not_converged | a1l | 1.013572 | 236.826 | 473.241 | FALSE |
| narcomenudeo | not_converged | a1r | 1.001531 | 3082.58 |  5299.4 | TRUE |
| narcomenudeo | not_converged | a2l | 1.015072 | 197.219 |     328 | FALSE |
| narcomenudeo | not_converged | a2r | 1.001772 | 2265.14 | 2972.19 | TRUE |
| narcomenudeo | not_converged | a3l | 1.013337 | 211.187 | 343.898 | FALSE |
| narcomenudeo | not_converged | a3r | 1.001550 |    3170 | 4121.78 | TRUE |
| security_log | converged | a0l | 1.001296 | 1545.35 | 5076.17 | TRUE |
| security_log | converged | a0r | 1.000490 | 7661.47 | 17512.6 | TRUE |
| security_log | converged | a1l | 1.005790 | 389.986 | 352.404 | FALSE |
| security_log | converged | a1r | 1.000986 | 4611.29 | 9030.02 | TRUE |
| security_log | converged | a2l | 1.006445 |  338.41 |   276.7 | FALSE |
| security_log | converged | a2r | 1.001149 | 4069.07 | 6999.76 | TRUE |
| security_log | converged | a3l | 1.004878 | 398.832 | 330.401 | FALSE |
| security_log | converged | a3r | 1.000491 | 7088.56 | 12386.5 | TRUE |
| security_pc | converged | a0l | 1.002275 | 1005.74 | 3364.14 | TRUE |
| security_pc | converged | a0r | 1.000407 | 9913.85 | 23195.5 | TRUE |
| security_pc | converged | a1l | 1.007252 | 281.104 | 461.575 | FALSE |
| security_pc | converged | a1r | 1.000832 | 3176.18 | 7216.71 | TRUE |
| security_pc | converged | a2l | 1.009788 | 237.729 | 339.335 | FALSE |
| security_pc | converged | a2r | 1.001156 | 2124.05 | 4126.23 | TRUE |
| security_pc | converged | a3l | 1.008003 | 263.049 | 421.267 | FALSE |
| security_pc | converged | a3r | 1.000769 | 2876.87 | 4607.11 | TRUE |
| sesnsp_homicide | converged | a0l | 1.002250 | 1768.73 | 4288.05 | TRUE |
| sesnsp_homicide | converged | a0r | 1.001313 | 1729.42 | 4321.43 | TRUE |
| sesnsp_homicide | converged | a1l | 1.001952 | 1291.11 | 2638.99 | TRUE |
| sesnsp_homicide | converged | a1r | 1.004007 | 780.891 | 1612.25 | FALSE |
| sesnsp_homicide | converged | a2l | 1.008330 | 696.975 | 1286.04 | FALSE |
| sesnsp_homicide | converged | a2r | 1.006056 | 602.453 | 897.133 | FALSE |
| sesnsp_homicide | converged | a3l | 1.009992 | 790.193 | 1715.45 | FALSE |
| sesnsp_homicide | converged | a3r | 1.003094 | 848.063 | 1485.82 | FALSE |
| total_crime | not_converged | a0l | 1.002363 | 2435.05 | 7977.94 | TRUE |
| total_crime | not_converged | a0r | 1.000430 | 6015.18 | 12784.2 | TRUE |
| total_crime | not_converged | a1l | 1.018031 | 244.571 | 346.646 | FALSE |
| total_crime | not_converged | a1r | 1.000701 | 4202.93 | 7212.98 | TRUE |
| total_crime | not_converged | a2l | 1.018747 | 236.339 | 263.771 | FALSE |
| total_crime | not_converged | a2r | 1.000517 | 3563.77 | 5949.97 | TRUE |
| total_crime | not_converged | a3l | 1.014669 | 307.347 | 335.607 | FALSE |
| total_crime | not_converged | a3r | 1.000341 | 5859.75 | 10994.8 | TRUE |

Estos fallos auxiliares no se usan para cambiar retrospectivamente la puerta declarada. Sí impiden describir converged como una posterior global o un ajuste completamente validados: algunas pendientes y términos de cola pueden estar peor explorados que el salto. La mezcla de eff no garantiza por sí sola precisión Monte Carlo de cualquier funcional de la curva o de las predicciones.

Todos los diagnósticos por parámetro y por intento están en `lotta_withdrawal_diagnostics.csv`; las longitudes, tiempos, advertencias y estado de adaptación están en `lotta_withdrawal_attempts.csv`. La adenda de paralelización registra el cambio de reparto de CPU y los hashes congelados.

## Chequeos predictivos fijados previamente

Se usan 1,000 draws por modelo (250 por cadena), transformados de vuelta a las unidades originales. Las réplicas son condicionales a los estados observados y a los supuestos del modelo; no constituyen validación fuera de muestra. Se conservan media, desviación estándar, mínimo, máximo y percentil 99 globales; medias por lado y seis bins fijados de 15,000 habitantes. El RMSE del promedio posterior ajustado es descriptivo dentro de muestra. La probabilidad Pr(Trep≥Tobs) no es un p-valor de causalidad ni una prueba corregida por multiplicidad.

Esta tabla conserva los extremos y dispersión globales de todos los ajustes. Los valores 0 o 1 indican que ninguna réplica cruzó el valor observado en la dirección correspondiente dentro de las 1,000 simulaciones; no son probabilidades exactas 0 o 1 del modelo. El estado MCMC acompaña cada fila.

| outcome_id | model_id | status | fitted_mean_rmse | max | mean | min | q99 | sd |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| inegi_homicide | iid_author | not_converged | 18.2401 |    0.18 |   0.525 |       1 |   0.036 |   0.658 |
| inegi_homicide | iid_matched | converged | 18.2934 |   0.157 |   0.518 |       1 |   0.029 |   0.585 |
| inegi_homicide | state_re_0_5 | converged | 17.4337 |   0.116 |   0.508 |       1 |   0.017 |   0.621 |
| inegi_homicide | state_re_1 | converged | 17.4376 |   0.129 |   0.505 |       1 |   0.022 |   0.608 |
| inegi_homicide | state_re_2 | converged | 17.4186 |   0.162 |   0.535 |       1 |   0.028 |   0.616 |
| narcomenudeo | iid_author | not_converged | 43.4955 |       0 |   0.535 |   0.974 |   0.002 |   0.678 |
| narcomenudeo | iid_matched | not_converged | 43.7674 |       0 |   0.529 |   0.974 |   0.004 |   0.607 |
| narcomenudeo | state_re_0_5 | not_converged | 39.1172 |       0 |   0.512 |   0.984 |       0 |   0.515 |
| narcomenudeo | state_re_1 | not_converged | 38.8978 |       0 |   0.528 |   0.992 |   0.001 |   0.519 |
| narcomenudeo | state_re_2 | not_converged | 38.8129 |       0 |   0.504 |   0.988 |       0 |   0.525 |
| security_log | iid_author | not_converged | 1.54875 |   0.231 |   0.518 |   0.346 |   0.304 |   0.729 |
| security_log | iid_matched | converged | 1.55844 |   0.199 |   0.494 |   0.388 |   0.246 |   0.656 |
| security_log | state_re_0_5 | converged | 1.28017 |   0.184 |   0.472 |    0.34 |    0.21 |    0.66 |
| security_log | state_re_1 | converged | 1.27787 |    0.17 |   0.469 |   0.353 |   0.202 |   0.684 |
| security_log | state_re_2 | converged | 1.27761 |   0.168 |   0.468 |   0.345 |   0.202 |   0.673 |
| security_pc | iid_author | not_converged | 73.5999 |   0.015 |   0.475 |   0.967 |   0.149 |    0.71 |
| security_pc | iid_matched | converged | 73.7355 |   0.008 |   0.522 |   0.972 |   0.121 |   0.642 |
| security_pc | state_re_0_5 | not_converged | 67.4361 |   0.002 |     0.5 |   0.986 |   0.064 |   0.503 |
| security_pc | state_re_1 | converged | 67.2426 |   0.006 |   0.493 |   0.988 |   0.071 |   0.526 |
| security_pc | state_re_2 | converged | 67.1801 |   0.009 |   0.492 |    0.98 |   0.089 |   0.536 |
| sesnsp_homicide | iid_author | not_converged | 14.9992 |   0.001 |   0.499 |   0.998 |   0.003 |   0.665 |
| sesnsp_homicide | iid_matched | converged | 15.0409 |       0 |    0.49 |   0.998 |   0.004 |   0.613 |
| sesnsp_homicide | state_re_0_5 | converged | 13.7781 |       0 |    0.51 |   0.998 |   0.001 |   0.573 |
| sesnsp_homicide | state_re_1 | converged | 13.7622 |   0.001 |   0.504 |       1 |   0.005 |   0.582 |
| sesnsp_homicide | state_re_2 | converged | 13.7439 |   0.001 |   0.508 |       1 |       0 |    0.55 |
| total_crime | iid_author | not_converged | 276.575 |       0 |   0.454 |   0.277 |   0.197 |   0.695 |
| total_crime | iid_matched | not_converged | 278.175 |   0.001 |   0.497 |   0.317 |   0.179 |   0.647 |
| total_crime | state_re_0_5 | not_converged | 203.635 |       0 |   0.498 |   0.604 |   0.366 |   0.483 |
| total_crime | state_re_1 | not_converged | 203.393 |       0 |   0.517 |   0.615 |   0.408 |   0.544 |
| total_crime | state_re_2 | not_converged | 203.015 |       0 |   0.479 |   0.588 |   0.431 |    0.56 |

Resumen de las medias por lado y por bin en las referencias. Las medias agrupadas y los extremos examinan aspectos distintos del ajuste dentro de muestra:

| outcome_id | status | groups | observed_outside_replicated95 | min_probability | max_probability |
| --- | --- | --- | --- | --- | --- |
| security_log | converged |       8 |       0 |   0.217 |   0.629 |
| security_pc | converged |       8 |       0 |   0.456 |    0.54 |
| inegi_homicide | converged |       8 |       0 |   0.365 |   0.723 |
| sesnsp_homicide | converged |       8 |       0 |   0.316 |   0.705 |
| total_crime | not_converged |       8 |       0 |   0.389 |   0.719 |
| narcomenudeo | not_converged |       8 |       0 |   0.305 |   0.853 |

Las referencias que cumplen la puerta declarada aportan 32 grupos de medias. Las filas de referencias no aceptadas se conservan como registro diagnóstico; no acreditan exploración suficiente de su posterior ni validez del ajuste. Que una media observada esté dentro de su intervalo predictivo tampoco valida otros aspectos de la distribución.

Los valores observados, mediana y percentiles 2.5/97.5 de cada estadístico replicado, además de lados/bins y error predictivo, permanecen íntegros en `lotta_withdrawal_ppc.csv`. La comparación gráfica de 68 permite revisar la magnitud, sin reducir la evaluación a un umbral binario.

## Alcance del modelo y del estimando

El outcome es el promedio 2021–2022 menos el promedio 2019–2020; se exigen los cuatro años completos. El dominio fijo es 55,000–145,000 habitantes de la población histórica de regla 2020 y el corte 100,000. Z=1(P≥100000) sólo indexa los dos lados de la forma reducida; no transforma la asignación real de FORTASEG en sharp ni elimina municipios con asignación bajo el corte. No hay división por primera etapa o dosis. El salto en cambios es δ=ψ+B, con B no identificado por este ajuste.

La media LoTTA contiene tramos locales lineales y términos de cola cúbicos modulados por transiciones logísticas. La referencia añade interceptos estatales no centrados normales y priors regularizadores explícitos; sus escalas .5/1/2 constituyen la sensibilidad previamente fijada. Este modelo necesita E[u_estado|X]=0 y aditividad/intercambiabilidad; no proporciona errores agrupados robustos frente a cualquier dependencia intrastatal. IID matched aísla la retirada del intercepto estatal manteniendo priors; IID author usa el grafo oficial fijado al commit 1fc3a9204828502e0f6ceb3aa03d412d2b1bdbc3, salvo monitores deterministas de sigma.

Cada outcome se centra y divide por su desviación estándar muestral antes de ajustar; el salto vuelve a su unidad mediante sd(ΔY)×eff. El centro se cancela. En security_log son diferencias de medias anuales de log1p del gasto amplio de seguridad por habitante, en pesos reales de 2020, conforme al constructor19; no son porcentajes obtenidos exponenciando automáticamente el salto. security_pc conserva esos pesos por habitante. Homicidio y delito se expresan por 100,000 habitantes. Todos los denominadores usan la población histórica fija de la regla 2020, no población contemporánea; el gasto amplio no equivale por definición a ejecución exclusiva de FORTASEG.

Los intervalos 95% y 99.1667% son marginales de colas iguales. El segundo nivel amplía el reporte por seis outcomes; no implica una garantía posterior conjunta entre seis modelos separados. No se aplica Holm a probabilidades posteriores. La revisión mantiene todos los resultados, incluida cualquier aparente exclusión de cero que no satisfaga el diagnóstico MCMC.

Los escenarios B=±K×G, K=0,.5,1,2, emplean G puntual y q95 de simulación conjunta de las diferencias preperiodo del script 60. Esa fuente tiene otra muestra (balanceada 2017–2024, h30/b45); los escenarios son externos, en unidades del cambio, sin interpretación automática de tasa anual ni cota identificada. Se conserva la covarianza de los coeficientes previos. El q95 simulado no es cobertura 95 del sesgo real y ψ=δ−B no estima una posterior para B. La información previa proviene de años con FORTASEG activo.

## Trazabilidad

Fuente primaria del método/código: https://arxiv.org/html/2406.11585v3 y https://github.com/JuliaMKowalska/LoTTA . La copia utilizada está fijada por commit; no se afirma que sea la última versión CRAN.

Reproducción de resúmenes: `Rscript Codigo/04_analysis/67_lotta_withdrawal_pilot.R --stage=summarize`. Generación de esta nota: `Rscript Codigo/05_figures_tables/67_lotta_withdrawal_diagnostics.R`. El test independiente 09 se registra separadamente; esta nota no da por pasada una comprobación que no haya terminado.

MD5 de los insumos de esta nota:

| archivo | md5 |
| --- | --- |
| Datos/processed/models/lotta_withdrawal_estimates.csv | 5bb93df803f0ed7f4a2f0625d629f01c |
| Datos/processed/models/lotta_withdrawal_diagnostics.csv | 233886854dc4547f0309fe85a23a2208 |
| Datos/processed/models/lotta_withdrawal_attempts.csv | ef8058ee0fb8ea6139e145b867eafb98 |
| Datos/processed/models/lotta_withdrawal_ppc.csv | cd4a23baae43b234c89230d48c074b12 |
| Datos/processed/models/lotta_withdrawal_drift_scenarios.csv | 548019e38b6ef26559b30db74f050311 |
| Datos/processed/models/lotta_withdrawal_samples.csv | 9c5ff39504b724a59cb6dc7cb8478366 |
| Datos/processed/models/lotta_withdrawal_prepared.rds | 4c6eca38d643c8bb2221c34f4d28add2 |
