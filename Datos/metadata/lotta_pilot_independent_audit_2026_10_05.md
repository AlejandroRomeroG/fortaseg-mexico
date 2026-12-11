# Auditoría independiente del piloto LoTTA

**Estado: auditoría de integridad terminada.** Pasaron 404/404 comprobaciones de asignación y 660/660 de retirada, sobre las cuarenta especificaciones completas. La equivalencia de los cálculos no acredita por sí sola aceptación MCMC, ajuste del modelo o identificación causal: ningún modelo de asignación satisface el gate; quince de treinta modelos de retirada satisfacen el conjunto obligatorio, con limitaciones de mezcla en auxiliares.

## Alcance y separación de funciones

La auditoría revisa `Codigo/04_analysis/66_lotta_assignment_pilot.R` y `67_lotta_withdrawal_pilot.R` mediante `Codigo/tests/09_validate_lotta_pilot.R`. El validador no ejecuta ni importa las funciones de estimación de esos scripts y no ajusta modelos. Reconstruye muestras, transformaciones, resúmenes y diagnósticos desde los Parquet originales y las cadenas conservadas. No modifica los modelos ni el manuscrito.

SHA256 del validador al cierre: `cc6bcd863d1fa16a96d74e42b1b5dd68e53233bafcc8c621ba54cd097ce5ee93`.

El plan común se guardó antes de la primera extracción posterior en `Datos/metadata/lotta_pilot_analysis_plan_2026_10_05.md`. Su SHA256 fijo es `3271ffd0a90a958c547066ef4ed48aa3d1e8426d7bfa8837bbfcbb712ea3bf01`. Los cambios posteriores de posprocesamiento y paralelismo constan en adendas separadas; no se reescribe ese plan.

## Comprobaciones de preparación verificadas

La ejecución `Rscript Codigo/tests/09_validate_lotta_pilot.R --stage=prepare --scope=both` terminó con **51/51 comprobaciones aprobadas**. El registro está en `tmp/logs/lotta/lotta_validation09_prepare_both.log` y los resultados estructurados en `Datos/processed/diagnostics/lotta_pilot_validation_checks_prepare_both.{csv,parquet}`. Se verificaron también los tamaños y SHA256 de los **93 archivos anteriores protegidos**, enumerados en `Datos/metadata/lotta_protected_artifacts_2026_10_05.csv`.

Las comprobaciones de preparación están incluidas de nuevo en las dos ejecuciones finales, con verificación adicional del soporte por estado y del orden temporal de las anclas externas. Los conteos por etapa corresponden a comprobaciones ejecutadas, no deben sumarse como pruebas estadísticas distintas.

La asignación usa una observación por municipio y regla. El dominio fijo de 55–145 mil habitantes contiene 240 municipios para 2019 (170 debajo y 70 arriba del umbral) y 246 para 2020 (177 y 69). Se conservan los asignatarios por debajo de 100 mil habitantes: 15 en 2019 y 43 en 2020. El tratamiento de este piloto es asignación monetaria positiva; no identifica ministración, ejercicio o pago. Las dos reglas emplean distintas versiones históricas de población y se modelan separadamente.

La retirada mantiene el contraste auditado `mean(2021:2022)-mean(2019:2020)`, exige cuatro observaciones finitas y usa el dominio abierto de 55–145 mil habitantes. Las dos medidas fiscales tienen 220 municipios (155/65), homicidios INEGI 246 (177/69) y las tres medidas SESNSP 243 (174/69). Los ceros declarados como problemas de reporte en la fuente auditada no vuelven a convertirse en observaciones válidas. Las cinco especificaciones de un mismo outcome utilizan exactamente la misma muestra.

El validador reconstruye el score `x=(population_fixed-100000)/90000`, el centrado y escalado de cada contraste, los índices estatales, los límites de las transiciones de cola y el plan de 360 semillas de retirada. Comprueba el modelo IID de los autores contra su archivo original y los priors efectivamente escritos en los demás grafos JAGS. La vuelta a unidades originales aplica `sd(Delta)*(a0r-a0l)`; no suma el centro, no divide por la asignación y no convierte automáticamente el contraste logarítmico en porcentaje.

## Integridad de las cadenas y posprocesamiento

### Asignación: auditoría final terminada

La ejecución `Rscript Codigo/tests/09_validate_lotta_pilot.R --stage=all --scope=assignment` terminó con **404/404 comprobaciones aprobadas**, registro `tmp/logs/lotta/lotta_validation09_all_assignment.log` y tablas `Datos/processed/diagnostics/lotta_pilot_validation_checks_all_assignment.{csv,parquet}`. Se comprobaron los treinta intentos completos. Los diez modelos finalizaron con `diagnostics_failed`, cada uno tras el tercer intento; **ninguno es elegible para interpretación posterior inferencial**. En los últimos intentos, `j` no supera el criterio conjunto en ninguno de diez modelos; `c` lo supera en cuatro de ocho modelos con corte desconocido. La mezcla de `c` aislada no valida su posterior cuando el ajuste completo falla.

La revisión adicional del reporte verificó los **173 archivos** de su manifiesto, sin duplicados ni discrepancias de tamaño o MD5; los **21 respaldos de tablas iniciales** también coinciden con su manifiesto. `final_status` reproduce exactamente el último intento de cada especificación. Evidencia reproducible: `tmp/auditorias/lotta/lotta_assignment_report_audit_2026_10_05.py` y `Datos/processed/diagnostics/lotta_assignment_report_validation.json`. El generador final es `Codigo/05_figures_tables/66_lotta_assignment_diagnostics.R`.

En los treinta PPC, el máximo recorte numérico a `[0,1]` fue aproximadamente `1.0e-6`, con razón máxima exceso/cota `0.8375581162`. Hubo cero draws ambiguos respecto al corte y 19 respecto a nudos, sumados dentro de ajustes e intentos, no como draws únicos. Estos números describen la reparación y los diagnósticos retenidos, sin validar un posterior no convergente. Se conservaron también 97 diagnósticos auxiliares fallidos en los intentos finales.

### Retirada: auditoría final terminada

La ejecución `Rscript Codigo/tests/09_validate_lotta_pilot.R --stage=all --scope=withdrawal` terminó con **660/660 comprobaciones aprobadas**, registro `tmp/logs/lotta/lotta_validation09_all_withdrawal.log` y tablas `Datos/processed/diagnostics/lotta_pilot_validation_checks_all_withdrawal.{csv,parquet}`. Se comprobaron los treinta modelos y sus **74 intentos**, incluidos diagnósticos de todos los parámetros monitorizados. Los estados finales son 15 `converged`, 15 `not_converged` y cero errores de ejecución. Los quince no convergentes se conservaron tras agotar el tercer intento.

La referencia estatal de escala 1 satisface el gate en las dos medidas fiscales y las dos medidas de homicidio. No lo satisface en delitos totales ni narcomenudeo. **Ninguno de los quince modelos admitidos por el gate tiene un intervalo marginal de 95% que excluya cero**; tampoco lo excluyen sus intervalos ampliados de 99.1667%. Esto describe las posteriors condicionadas y no demuestra ausencia de efecto.

En las cuatro referencias admitidas persisten problemas en parte del conjunto de ocho coeficientes de media `a0–a3` de ambos lados. Su resumen independiente coincide con el reporte de 68:

| Referencia | Coeficientes fuera de criterio (de 8) | Rhat máximo | ESS bulk mínimo | ESS tail mínimo |
| --- | ---: | ---: | ---: | ---: |
| security_log | 3 | 1.006445 | 338.41 | 276.70 |
| security_pc | 3 | 1.009788 | 237.73 | 339.34 |
| inegi_homicide | 3 | 1.011179 | 664.85 | 1258.73 |
| sesnsp_homicide | 5 | 1.009992 | 602.45 | 897.13 |

El reporte conserva los 390 chequeos predictivos y los 420 escenarios de deriva. Los siete flags predictivos de la referencia coinciden exactamente con el filtro declarado; son diagnósticos descriptivos sin ajuste de multiplicidad. Las limitaciones de colas y extremos observadas en los PPC acompañan los resultados, sin alterar la muestra.

Los **seis controles finales del reporte** verificaron sus 24 rutas, hashes y tamaños, las seis filas de auxiliares, el subconjunto de flags y la completitud de escenarios/PPC. Se ejecutaron después de la última corrección tipográfica de la tabla. Código y evidencia: `tmp/auditorias/lotta/lotta_withdrawal_report_audit_2026_10_05.py` y `Datos/processed/diagnostics/lotta_withdrawal_report_validation.json`. La revisión visual independiente de las cuatro figuras PNG de 68 confirmó unidades, leyendas, intervalos, escenarios y avisos explícitos de no convergencia, sin ejes o intervalos ficticios en paneles no admitidos.

### Reglas comunes de auditoría

La validación definitiva exige los diez ajustes de asignación y los treinta de retirada, incluidos los fallidos. Comprueba las cuatro cadenas por intento, los tamaños y semillas previstos, el máximo de tres intentos totales y la ausencia de ampliaciones posteriores a la convergencia. Recalcula Rhat por rangos y plegado, ESS bulk y ESS tail desde las cadenas; los compara con los diagnósticos guardados y con el estado que determina su elegibilidad inferencial. Un ajuste que agota los intentos sin satisfacer los criterios debe seguir etiquetado como no convergente.

En retirada, el estado `converged` significa cumplimiento del gate fijado para salto, nudos, ruido, atenuación de colas y efectos estatales. No certifica una exploración suficiente de todos los coeficientes de la media. El validador recalcula también los diagnósticos de los coeficientes auxiliares y conserva sus fallas, aunque no cambian retrospectivamente el criterio de aceptación. Los ESS bajos en auxiliares limitan la evaluación de la posterior conjunta y deben acompañar cualquier interpretación de los resúmenes del parámetro objetivo.

Los resúmenes se reconstruyen desde las extracciones y en sus unidades originales. Los chequeos predictivos se reproducen con las semillas fijadas y álgebra independiente de medias, precisiones, estados y bins. La comprobación de estas operaciones certifica el posprocesamiento, no la adecuación empírica del modelo: un PPC desfavorable o una cadena no convergida se conserva como tal.

El posprocesamiento inicial de asignación detectó probabilidades apenas superiores a uno por el formato CODA de seis cifras significativas. La reparación conserva requests, resultados y cadenas originales; escribe archivos `_result_reprocessed.rds` con sus firmas de origen y procesamiento. Sólo admite recortes dentro de una cota derivada del redondeo de coeficientes y del score. Registra magnitudes, cantidades y ambigüedades de clasificación alrededor del corte y las transiciones. La adenda y evidencia están en `Datos/processed/diagnostics/lotta_assignment_ppc_repair_2026_10_05.md` y `lotta_assignment_coda_format_evidence.txt`. Esta reparación no modifica cadenas, priors ni criterios de convergencia.

La adenda computacional `Datos/metadata/lotta_withdrawal_computational_addendum_2026_10_05.md` cambia exclusivamente el reparto de procesos. Conserva modelos, semillas y muestras; exige finalizar y guardar los hijos activos antes del cambio de scheduler y evita ejecutar simultáneamente dos veces un mismo ajuste. La orquestación queda registrada separadamente.

## Límites de interpretación

- En asignación, `j > eta` está impuesto por el prior. Un intervalo positivo de `j` no constituye una prueba independiente de existencia del salto. La no convergencia tampoco constituye evidencia de ausencia de salto.
- En retirada, el objetivo es la forma reducida del cambio de outcome en un umbral poblacional fijo. No es un sharp RD de recepción de FORTASEG ni un LATE obtenido por división entre forma reducida y primera etapa.
- Los interceptos aleatorios estatales modifican la media condicional y su regularización. No equivalen a errores estándar robustos agrupados. El salto común condicionado a esos efectos requiere supuestos adicionales de exogeneidad y composición para interpretarse marginalmente.
- La lectura causal de retirada requiere estabilidad del salto contrafactual, además de las condiciones de continuidad y ausencia de cambios concomitantes en el umbral. Ni convergencia ni PPC verifican esos supuestos.
- Los escenarios `psi=delta-B` fijan magnitudes externas de `B`. Sus anclas proceden del RD previo de otra muestra y ancho de banda, no del mismo ajuste LoTTA. El cuantil normal simulado no es una cota garantizada sobre `B`; los escenarios no son un posterior de sesgo ni un procedimiento HonestDiD.
- Los intervalos de 99.1667% son intervalos marginales ampliados para seis outcomes. No se les atribuye cobertura frecuentista, ajuste Holm ni una garantía conjunta derivada sin un modelo posterior conjunto explícito.

## Dictamen

La cadena datos–muestras–modelos–extracciones–resúmenes–reportes es reproducible en las comprobaciones ejecutadas y no se detectaron discrepancias pendientes de cálculo. Las salidas previas permanecen intactas. La revisión de 68 verificó unidades fiscales en pesos reales de 2020, el periodo 2017–2020 de las anclas externas y la separación de errores de ejecución y no convergencia; no transforma el resultado logarítmico a porcentajes.

Este dictamen de integridad no convierte las posteriors no convergentes en evidencia, no certifica exploración global por el solo cumplimiento del gate y no resuelve el contrafactual de continuación. Los resultados admitidos conservan incertidumbre, limitaciones de mezcla auxiliar y discrepancias predictivas; no aportan por sí solos una nueva conclusión causal sobre la abolición de FORTASEG.
