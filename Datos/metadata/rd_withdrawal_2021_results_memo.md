# Evaluación RD de la desaparición del FORTASEG

Fecha: 9 de septiembre de 2026. Datos: archivos locales del proyecto; resultados anuales hasta 2024.

La extensión de diferencias en discontinuidades no encuentra un efecto que supere el ajuste conjunto de los seis resultados principales. Hay una señal nominal negativa en homicidio doloso registrado por SESNSP; no es evidencia suficiente de que la desaparición causara una reducción de homicidios, y tampoco respalda un aumento causal del delito. Los intervalos amplios no permiten concluir efecto cero.

## Qué cambió respecto al trabajo anterior

Los análisis existentes comparaban años posteriores con 2018 usando principalmente la regla de asignación de 2019. Esa comparación incorpora entrada, permanencia y retirada. La nueva extensión usa la población histórica de la regla 2020 y compara el promedio 2021–2022 con 2019–2020. En cada resultado exige los mismos municipios en los cuatro años. Es un ejercicio exploratorio fijado antes de ejecutar esta extensión, con conocimiento de los resultados anteriores; no es un prerregistro.

El gasto y las tasas se reconstruyen desde numeradores con población fija de la regla 2020. El logaritmo se aplica al gasto anual per cápita antes de promediar. SESNSP exige doce meses sin apagones de registro; conservar esos ceros se evalúa por separado. Los datos crudos y las estimaciones anteriores permanecen intactos.

## Resultados principales

Forma reducida, local lineal, kernel triangular, h=30 mil y b=45 mil, corrección robusta de sesgo y varianza NN. Tasas delictivas y de mortalidad por 100 mil habitantes; gasto según unidad indicada. Se muestran estimaciones corregidas por sesgo e intervalos robustos puntuales del 95%.

| Resultado | Estimación | IC 95% | p | p Holm (6) | N debajo / arriba |
|---|---:|---:|---:|---:|---:|
| Gasto en seguridad: log(1 + pesos por habitante) | -0.213 | [-1.714, 1.287] | 0.7804 | 1.0000 | 81 / 49 |
| Gasto en seguridad: pesos de 2020 por habitante | -12.015 | [-80.502, 56.471] | 0.7310 | 1.0000 | 81 / 49 |
| Homicidios INEGI por ocurrencia | -13.012 | [-27.374, 1.350] | 0.0758 | 0.3789 | 91 / 52 |
| Homicidio doloso SESNSP | -8.973 | [-17.017, -0.929] | 0.0288 | 0.1727 | 89 / 52 |
| Delitos totales registrados | 1.705 | [-177.563, 180.972] | 0.9851 | 1.0000 | 89 / 52 |
| Narcomenudeo registrado | 5.286 | [-36.560, 47.132] | 0.8045 | 1.0000 | 89 / 52 |

Las seis muestras abarcan 29 estados. La primera etapa sobre recepción 2020 es de 0.429 en gasto, 0.466 en mortalidad INEGI y 0.452 en SESNSP: el instrumento mueve la asignación, pero eso no acredita exclusión ni tendencias contrafactuales continuas. El nombre receipt_2020 designa una asignación/convenido positivo; no comprueba la recepción efectiva de dinero ni su ejecución.

## Sensibilidad y multiplicidad

La forma reducida SESNSP pasa de p=0.0288 en h=30 mil a 0.0672 en h=20 mil, 0.2432 en h=50 mil, 0.1645 con ancho MSE y 0.1592 con donut de mil habitantes. El horizonte 2021–2024 da p=0.3297; la puntuación 2019 da p=0.5819. La inferencia por estado da p=0.0092, pero Holm sobre seis resultados da 0.0555. El gasto, delito total y narcomenudeo tampoco superan Holm en la especificación principal.

Los cocientes fuzzy con agrupación estatal para homicidio SESNSP sí superan Holm dentro de sus propios bloques: p ajustado=0.0419 por recepción y 0.0170 por dosis. Este resultado se conserva visible. No supera el ajuste sobre el barrido completo de 159 estimaciones posteriores (mínimo p ajustado=0.4495); tampoco valida la interpretación causal de esos cocientes. No se elige ese bloque después de observar los resultados.

Se guardan 189 estimaciones: 159 posteriores y 30 diagnósticos previos. El número de filas no representa pruebas independientes. Holm no requiere independencia y el ajuste global es deliberadamente conservador; el ajuste principal sigue siendo el bloque fijado de seis formas reducidas.

## Qué identifica cada diseño

- **Sharp sobre recepción:** no corresponde a la muestra completa. Hay receptores debajo de 100 mil; eliminarlos para producir cumplimiento perfecto seleccionaría la muestra por tratamiento. El indicador de cruzar el umbral sí es determinista.
- **Fuzzy:** permite estimar una normalización por el salto en recepción o asignación de 2020. Un LATE de retirada requiere, además de relevancia y monotonicidad, exclusión y continuidad del cambio contrafactual bajo continuación del programa; el expediente disponible no las acredita.
- **Diferencias en discontinuidades:** estima el cambio del salto poblacional antes/después de 2021. Elimina discontinuidades de nivel constantes, pero no efectos dinámicos anteriores, tendencias locales distintas, ajustes pandémicos diferenciales ni políticas concurrentes cuya discontinuidad cambie.

## Diagnósticos y límites que no deben omitirse

1. La densidad del score 2019 ya rechazaba continuidad (p=0.0134); score 2020 presentaba diferencias preprograma. Una proyección central reduce plausibilidad de manipulación municipal directa, pero no convierte estos diagnósticos en prueba de validez.
2. El cambio preactivo 2017–2018 a 2019–2020 para homicidio SESNSP es -9.295 (p=0.0833), de magnitud semejante al cambio posterior. No rechazar una prueba previa no establece continuidad de tendencias. Ambos contrastes previos contienen FORTASEG activo.
3. La clasificación EFIPEM registra ceros cuando existe egreso total y no se identifica una partida de seguridad. En h=30 mil, pasan de 20 a 40 debajo del umbral y de 11 a 18 arriba entre 2019 y 2022. No equivalen necesariamente a ausencia económica de gasto. No se excluyen municipios por gasto positivo posterior.
4. La observabilidad de los resultados principales no presenta un salto significativo tras Holm; no rechazar la prueba no demuestra ausencia de sesgo de selección. Se documentan muestras por resultado y horizonte.
5. Las políticas que comparten el número 100 mil deben compararse por fuente poblacional, fecha, universo y ejecución. PUMOT usa referencias SUN/Censo distintas: la coincidencia numérica no prueba automáticamente contaminación, ni permite descartarla sin padrones.
6. Las ventanas amplias son sensibilidad: h=50 mil usa b=75 mil, cuyo soporte de corrección alcanza el segundo umbral legal de 50 mil. El h=30 mil principal con b=45 mil no lo alcanza.

## Recomendación para el paper

Conservar el objetivo de evaluar la retirada de 2021 y presentar esta extensión como evidencia local exploratoria. La señal SESNSP es una hipótesis a replicar, no un hallazgo causal consolidado. Priorizar registros de ejecución y criterios especiales de los municipios cercanos al corte, y la auditoría de políticas concurrentes; un ranking completo no es imprescindible para la vía poblacional. La consulta impresa ofrecida por el SESNSP puede ayudar con expedientes financieros, pero no promete recuperar todas las variables de elegibilidad.

## Nueva búsqueda de fuentes públicas

Se recuperaron de SIDOF las cinco reglas 2016–2020 y se revisaron los enlaces exactos de los oficios. El análisis oficial de factibilidad de 2018 afirma que su evaluador examinó archivos Excel de 2016, 2017 y 2018 con el universo municipal, puntuaciones y puntos de corte (pp. 52 y 61); en p. 70 identifica libros concretos de 2018. El PDF no adjunta esas bases. La evidencia afina la ruta de recuperación, pero todavía no suministra las puntuaciones necesarias para estimar un diseño de ranking.

La distinción temporal sigue siendo importante: esos índices corresponden a 2016–2018; las reglas 2019–2020 seleccionan uniones de criterios. Se preparó un [borrador de búsqueda dirigida](rd_targeted_records_request_2026_09_09.md), sin enviarlo. La búsqueda y los archivos recuperados se documentan en los inventarios rd_research_2026_09_09 y rd_online_assignment_search_2026_09_09; las fuentes originales permanecen intactas.

[Informe oficial de factibilidad](https://www.gob.mx/cms/uploads/attachment/file/708927/Analisis_factiblidad_U007_190919_smi.pdf). La existencia histórica descrita en ese informe no garantiza que los archivos sigan bajo la misma custodia en 2026.

## Reproducción y trazabilidad

```sh
Rscript Codigo/03_build_panel/19_rd_withdrawal_inputs.R
Rscript Codigo/04_analysis/56_rd_withdrawal_2021.R
Rscript Codigo/04_analysis/57_rd_50k_assignment_gate.R
Rscript Codigo/tests/06_validate_rd_withdrawal_outputs.R
Rscript Codigo/05_figures_tables/58_rd_withdrawal_figures_tables.R
```

- Plan: `Datos/metadata/rd_withdrawal_2021_analysis_plan.md`.
- Auditorías institucional y del código previo: `rd_institutional_audit_2026_09_09.md` y `rd_existing_analysis_audit_2026_09_09.md`.
- Entradas: `Datos/model_inputs/rd_withdrawal_2021_panel.parquet` y `rd_withdrawal_2021_contrasts.parquet`.
- Resultados completos: `Datos/processed/models/rd_withdrawal_*.csv`; versiones de R/paquetes en `rd_withdrawal_sessionInfo.txt`.
- Fuentes locales, MD5 y QA: `Datos/processed/diagnostics/rd_withdrawal_*`.
- Tabla LaTeX y figuras se generan desde el script 58; no se editan manualmente.

Fuentes metodológicas primarias: [CCT (2014)](https://doi.org/10.3982/ECTA11757), [Grembi, Nannicini y Troiano (2016)](https://doi.org/10.1257/app.20150076), [rdrobust](https://rdpackages.github.io/rdrobust/). Reglas: [DOF 2019](https://sidof.segob.gob.mx/notas/docFuente/5550497), [DOF 2020](https://sidof.segob.gob.mx/notas/docFuente/5584605).
