# Resultados del piloto LoTTA para FORTASEG

5 de octubre de 2026. Extensión exploratoria de asignación y diferencias en discontinuidades. El plan se fijó antes de estas cadenas, después de conocer los análisis anteriores: no es un prerregistro ni evidencia confirmatoria independiente. Todos los modelos, intentos y diagnósticos fijados en el plan se conservan; la tabla muestra sólo ajustes que cumplieron los criterios MCMC declarados para los parámetros objetivo.

Cumplieron los criterios MCMC declarados 15 de 30 modelos de resultados y 0 de 10 modelos de asignación.

## Resultado principal y alcance

El parámetro es el cambio del salto en el promedio 2021–2022 menos el promedio 2019–2020, en la población histórica de la regla 2020. La referencia añade interceptos aleatorios estatales de escala prior 1. Su posterior está condicionada a la media LoTTA, priors, error paramétrico y exogeneidad de los efectos estatales; no equivale a inferencia robusta agrupada. Estima un salto común condicionado a los interceptos estatales. Igualarlo al salto marginal requiere E[u_estado|X] = 0 y la composición geográfica supuesta. Los efectos estatales modifican la media y su regularización, de modo que la comparación con independencia es sensibilidad de modelización, no sólo de errores estándar.

| Resultado y unidades | Mediana | CrI 95% | CrI 99.1667% | P(delta < 0) | N |
| --- | --- | --- | --- | --- | --- |
| Gasto de seguridad, log(1 + pesos reales de 2020 por habitante) | -0.47 | [-1.46, 0.50] | [-1.81, 0.85] | 0.829 | 220 |
| Gasto de seguridad, pesos reales de 2020 por habitante | -20.85 | [-71.57, 31.85] | [-89.49, 51.66] | 0.786 | 220 |
| Homicidios INEGI por 100 mil | -9.36 | [-20.27, 1.38] | [-24.50, 5.43] | 0.956 | 246 |
| Homicidios SESNSP por 100 mil | -6.60 | [-14.29, 1.38] | [-16.81, 4.25] | 0.947 | 243 |
| Delitos registrados por 100 mil | Sin convergencia | -- | -- | -- | 243 |
| Narcomenudeo registrado por 100 mil | Sin convergencia | -- | -- | -- | 243 |

En la referencia, 0 intervalos marginales de 95% excluyen cero y 0 intervalos ampliados de 99.1667% lo excluyen. Estas cuentas describen posteriors condicionadas; no validan el contrafactual de continuación ni convierten esta extensión en confirmatoria.

Un intervalo que incluye cero expresa incertidumbre y no demuestra ausencia de efecto.

### Soporte estatal

| Resultado | Estados | Con ambos lados | Con un solo lado | Municipios en estados con un lado |
| --- | --- | --- | --- | --- |
| Gasto de seguridad, log(1 + pesos reales de 2020 por habitante) | 30 | 20 | 10 | 34 |
| Gasto de seguridad, pesos reales de 2020 por habitante | 30 | 20 | 10 | 34 |
| Homicidios INEGI por 100 mil | 31 | 22 | 9 | 27 |
| Homicidios SESNSP por 100 mil | 31 | 22 | 9 | 27 |
| Delitos registrados por 100 mil | 31 | 22 | 9 | 27 |
| Narcomenudeo registrado por 100 mil | 31 | 22 | 9 | 27 |

Los estados con un solo lado del umbral no aportan una comparación interna de ambos lados. El modelo los incorpora mediante intercambiabilidad y exogeneidad paramétricas; el número total de estados no equivale al número de comparaciones dentro del estado.

El contraste de log(1 + gasto real por habitante) no se convierte directamente en un cambio porcentual mediante exp(delta) - 1. Los resultados SESNSP describen delitos registrados y pueden cambiar con la actividad delictiva, la detección o el registro; narcomenudeo registrado tampoco mide consumo. Las tasas INEGI utilizan defunciones por lugar de ocurrencia.

Cada resultado exige cuatro valores anuales finitos, de 2019 a 2022, en el dominio fijo; no se pondera por población. Las sensibilidades mantienen la misma muestra dentro de cada resultado, pero las muestras difieren entre resultados. Los faltantes no se convierten en cero. El alcance corresponde a los municipios con datos completos; extenderlo a todos los municipios del dominio requiere justificar la cobertura y su relación con el tratamiento y los resultados.

Los seis resultados y cinco especificaciones están en `Datos/processed/models/lotta_withdrawal_estimates.csv`. Los modelos sin convergencia conservan sus draws y diagnósticos, pero no suministran una conclusión inferencial acreditada. No se escoge una especificación por su signo o intervalo.

La nota técnica y los fallos por parámetro se reproducen con `Codigo/05_figures_tables/67_lotta_withdrawal_diagnostics.R` y se guardan en `Datos/metadata/lotta_withdrawal_results_2026_10_05.md`.

### Diagnósticos auxiliares de las referencias

El gate declarado exige Rhat <= 1.01 y ESS bulk/tail >= 1000 para el salto, nudos, escalas y vector de efectos estatales. Los ocho coeficientes a0–a3 de ambos lados se diagnostican, pero no forman parte de ese gate. Sus mínimos de ESS y máximo Rhat se reportan aquí para el último intento de cada referencia, incluidas las que no cumplen el gate objetivo.

| Resultado | Coeficientes bajo criterio (de 8) | Rhat máximo | ESS bulk mínimo | ESS tail mínimo |
| --- | --- | --- | --- | --- |
| Gasto de seguridad, log(1 + pesos reales de 2020 por habitante) | 3 | 1.0064 | 338 | 277 |
| Gasto de seguridad, pesos reales de 2020 por habitante | 3 | 1.0098 | 238 | 339 |
| Homicidios INEGI por 100 mil | 3 | 1.0112 | 665 | 1259 |
| Homicidios SESNSP por 100 mil | 5 | 1.0100 | 602 | 897 |
| Delitos registrados por 100 mil | 3 | 1.0187 | 236 | 264 |
| Narcomenudeo registrado por 100 mil | 4 | 1.0151 | 197 | 328 |

Cumplir el gate del objetivo no acredita exploración suficiente de toda la posterior. En particular, la baja ESS de pendientes y términos de cola limita la precisión de sus resúmenes y chequeos predictivos. Los diagnósticos por coeficiente están en `lotta_withdrawal_diagnostics.csv`; el cumplimiento del gate y el ajuste predictivo se evalúan por separado.

## Asignación y corte

El piloto usa población histórica y asignación/convenio positivo por separado en 2019 y 2020. Conserva beneficiarios debajo de 100 mil. El dominio es 55–145 mil y se comparan el corte legal fijo, un prior uniforme 90–110 mil, tres cotas mínimas del salto y un prior 95–105 mil. El salto positivo está impuesto por el modelo, de modo que su positividad posterior no prueba una discontinuidad.

Las cadenas y auxiliares de asignación se documentan en `lotta_assignment_attempts.csv`, `lotta_assignment_posterior_summary.csv` y los diagnósticos; un corte con buen diagnóstico y un salto mal mezclado no acredita el ajuste completo. Una falla de mezcla tampoco demuestra ausencia de discontinuidad de asignación. Los problemas de redondeo de CODA se separan de los problemas reales de convergencia y se conservan sus archivos originales y adenda. El informe específico está en `Datos/processed/diagnostics/lotta_assignment_execution_note_2026_10_05.md`; sus figuras muestran asignación observada, referencias continuas y diagnósticos de todos los intentos, sin atribuir inferencia a cadenas fallidas.

## Ajuste predictivo y sensibilidad

En la referencia hubo 7 discrepancias predictivas con cola menor a .025 o mayor a .975 entre los chequeos fijados. Es un diagnóstico descriptivo de especificación, sin ajuste de multiplicidad; no una prueba de identificación.

El modelo gaussiano de cambios y su tratamiento de colas deben contrastarse con la distribución observada, incluidos ceros fiscales, asimetrías y extremos. Ver `lotta_withdrawal_ppc.csv` y `LaTeX/figures/models/lotta_withdrawal_reference_ppc.png`; los chequeos se condicionan a los estados ya observados y no son validación fuera de muestra.

La deriva se conserva mediante delta = psi(r) + B(r), para un régimen de continuación r explícito. psi(r) es el salto local en el efecto de abolición frente a esa continuación, y B(r) es el cambio que habría tenido el salto bajo r respecto del periodo previo. El referente institucional hipotético prolonga la regla de asignación y el paquete de 2020 durante 2021–2022; sus montos, requisitos y ejecución deben precisarse para sostener una afirmación causal. psi(r) no es el efecto promedio en beneficiarios ni un LATE. Los modelos estiman delta, sin identificar r o B(r).

Se reportan escenarios B = +/-K G, con K = 0, .5, 1 y 2, utilizando como escalas G las variaciones previas del salto y su incertidumbre conjunta. Además de utilizar otra muestra, G procede de saltos marginales previos, mientras el delta de RE es un salto común condicionado al estado. El puente entre ambos depende de las restricciones de composición y exogeneidad; G sigue siendo una escala externa, no una medida identificada de B. Los escenarios no son cotas identificadas, una posterior de B ni HonestDiD. Los resultados completos están en `lotta_withdrawal_drift_scenarios.csv`.

## Interpretación causal

LoTTA estima la relación local observada bajo sus supuestos paramétricos. Atribuir el cambio del salto a la desaparición requiere además un régimen explícito de continuación y restricciones sobre su deriva, historia de asignación, composición municipal y políticas concurrentes. La estimación no recupera el índice administrativo faltante de 2016–2018, ni transforma asignación en ministración, ejercicio o pago. Los registros SESNSP y fiscales retienen las reglas de medición originales.

## Diagnóstico computacional adicional

Diez pruebas con datos exclusivamente sintéticos compararon el backend por defecto y el módulo GLM de JAGS en los cinco modelos. Ambos completaron adaptación y produjeron valores finitos. GLM agrupa los coeficientes gaussianos; los nudos y escalas permanecen en actualizaciones escalares. Esta compatibilidad no demuestra mejora de mezcla en la muestra municipal. LoTTA/runjags no carga GLM por defecto, de modo que la tanda real no omitió una autoconfiguración oficial. La opción queda pendiente de validar con datos reales, sin cambiar el target posterior ni elegir modelos por su signo. Fuente y evidencia: `tmp/lotta_glm_sampler_probe_2026_10_05/README.md`.

## Reproducción

```sh
Rscript Codigo/04_analysis/66_lotta_assignment_pilot.R
Rscript Codigo/05_figures_tables/66_lotta_assignment_diagnostics.R
Rscript Codigo/04_analysis/67_lotta_withdrawal_pilot.R --stage=all --workers=2
Rscript Codigo/05_figures_tables/67_lotta_withdrawal_diagnostics.R
Rscript Codigo/tests/09_validate_lotta_pilot.R
Rscript Codigo/05_figures_tables/68_lotta_pilot_figures_tables.R
```

El entorno aislado y sus versiones están en `Datos/metadata/lotta_runtime_2026_10_05.json`; los instaladores son `Codigo/00_setup/02_build_lotta_jags.sh` y `02_install_lotta_runtime.R`. Los checkpoints evitan repetir una cadena con la misma firma y preservan los intentos fallidos. El plan previo y sus límites están en `lotta_pilot_analysis_plan_2026_10_05.md`.

El manifiesto `Datos/metadata/lotta_pilot_figures_tables_manifest_2026_10_05.csv` registra las huellas de los insumos, el generador y los productos de esta síntesis. Fuentes primarias: [artículo LoTTA v3](https://arxiv.org/abs/2406.11585v3), [implementación fijada](https://github.com/JuliaMKowalska/LoTTA/tree/1fc3a9204828502e0f6ceb3aa03d412d2b1bdbc3). Las tablas y figuras se generan con el script 68, y no se editan a mano.
