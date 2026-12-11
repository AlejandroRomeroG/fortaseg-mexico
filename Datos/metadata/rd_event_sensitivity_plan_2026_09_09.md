# Plan fechado: sensibilidad temporal del salto poblacional ante la retirada de 2021

Fecha: 9 de septiembre de 2026. Escrito antes de ejecutar esta extensión. Análisis exploratorio definido tras conocer los resultados previos; no es un prerregistro. Se conservarán los seis resultados y toda la rejilla fijada, sin selección por significancia.

## Estimando, muestra y medición

- Fuente única de estimación: `Datos/model_inputs/rd_withdrawal_2021_panel.parquet`, construido por `19_rd_withdrawal_inputs.R`; se conservan su población fija y score de la regla de 2020, unidades, ceros fiscales registrados y exclusión anual de apagones SESNSP.
- Resultados: gasto en seguridad `security_log` y `security_pc`, homicidio INEGI, homicidio doloso SESNSP, delitos totales y narcomenudeo SESNSP. Para cada resultado, se exige observación finita en los ocho años 2017–2024. La muestra puede diferir entre resultados; permanece idéntica entre años y combinaciones de un mismo resultado.
- Vector de eventos, en este orden: saltos RD de `Y2017 − Y2020`, `Y2018 − Y2020`, `Y2019 − Y2020`, `Y2021 − Y2020`, `Y2022 − Y2020`, `Y2023 − Y2020`, `Y2024 − Y2020`.
- Objetivo de sensibilidad: promedio de los saltos de 2021 y 2022 respecto de 2020 (`l_vec = c(.5, .5, 0, 0)`). Difiere del contraste principal anterior, cuyo periodo de referencia promedia 2019–2020, y emplea una muestra balanceada más restrictiva.
- RD reducido: local lineal `p = 1`, corrección cuadrática `q = 2`, kernel triangular, `h = 30000`, `b = 45000`, corte cero, `vce = "nn"`, `masspoints = "adjust"` y clusters por estado. Los coeficientes usados serán los corregidos por sesgo; la varianza será la robusta a corrección de sesgo de `rdrobust`.

## Covarianza conjunta y condición de continuación

Para contrastes individuales `D_t = Y_t − Y2020`, se construirá `Sigma` con varianzas RBC directas y la identidad de polarización:

`Cov(RD(D_t), RD(D_s)) = [Var(RD(D_t + D_s)) − Var(RD(D_t)) − Var(RD(D_s))]/2`.

El score, orden de filas, muestra, vecinos, bandwidths y clusters serán comunes. Antes de HonestDiD se comprobarán simetría, autovalores y tres combinaciones lineales fijadas: objetivo 2021–2022, cambio pre 2019–2017 y combinación mixta `(1, −.5, .25, .5, .5, −.25, .125)`. Sus coeficientes y varianzas se contrastarán con llamadas directas independientes a `rdrobust`. Tolerancia numérica relativa `1e-7` para identidades; PSD con tolerancia de redondeo `1e-10` por norma espectral. No se recortarán autovalores ni se reparará la matriz. Una violación material detendrá la sensibilidad y se registrará como fallo. Se preservarán oráculos, autovalores, coeficientes, matrices y muestras.

## HonestDiD

- Paquete 0.2.8, `numPrePeriods = 3`, `numPostPeriods = 4`, `l_vec = c(.5, .5, 0, 0)`, restricciones por defecto de magnitudes relativas respecto a desviaciones de tendencias paralelas (`DeltaRM`).
- Método condicional híbrido C-LF; sin restricciones de signo o monotonía; `Mbar = 0, .5, 1, 2`; semilla `20260909`; ejecución secuencial reproducible.
- Confianza marginal con `alpha = .05` y familia de seis resultados mediante Bonferroni `alpha = .05/6`. La segunda cubre seis resultados para cada valor fijado de Mbar; no implica cobertura simultánea de la rejilla de sensibilidad ni de otras especificaciones del proyecto.
- Se reportará el intervalo convencional de HonestDiD y el conjunto de confianza robusto. Para preservar puntos aceptados y posibles componentes disjuntos se usará `computeConditionalCS_DeltaRM(hybrid_flag = "LF")`, la función pública que ejecuta el método C-LF dentro de `createSensitivityResults_relativeMagnitudes` en 0.2.8.
- Rejilla inicial de 1000 puntos y extremos por defecto del paquete, `±20 × SE(objetivo)`. Si se acepta un extremo, se duplicará el alcance y se aumentará el número de puntos para conservar la resolución inicial; todos los intentos quedarán registrados. Un conjunto vacío se conservará explícitamente. No se transformará un error del optimizador en un intervalo válido. Si tras seis expansiones continúa tocando extremos, se detendrá con estado truncado para revisión.
- Los límites de rejilla son aproximaciones numéricas. Se guardarán resolución, extremos, número de puntos, componentes aceptados, advertencias y tiempo. Se producirá primero toda la auditoría de covarianza y un resultado de prueba para medir costo de cómputo antes de completar la rejilla.

## Interpretación y límites

Los años previos son años con FORTASEG activo. HonestDiD mide sensibilidad al supuesto de estabilidad de la evolución contrafactual del salto si el subsidio hubiera continuado. No demuestra continuidad del RD, ausencia de anticipación, ausencia de políticas concurrentes, validez de exclusión instrumental o un efecto exclusivo de FORTASEG. Las restricciones relativas acotan cambios de la desviación contrafactual post respecto del máximo cambio previo; Mbar = 0 exige ausencia de cambio contrafactual post, no ausencia del salto previo en niveles. Una trayectoria previa estimada con ruido limita cuánto pueden acotar los datos.

Referencias primarias de implementación: [repositorio oficial HonestDiD](https://github.com/asheshrambachan/HonestDiD) y código instalado 0.2.8; el trabajo de Rambachan y Roth (2023) sustenta las restricciones. Esta extensión no modifica el panel 19, las estimaciones 56, sus figuras 58 ni el manuscrito. Se validará independientemente con `Codigo/tests/08_validate_rd_event_sensitivity.R`.
