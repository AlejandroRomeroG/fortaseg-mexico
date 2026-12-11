# DiD continuo variante en el tiempo con DML: memo experimental

## Conclusión ejecutiva

La implementación mejora sustancialmente la medición del margen intensivo de
FORTASEG, pero no produce evidencia causal robusta de que una dosis alta haya
mejorado los tres resultados analizados frente a una dosis baja.

- La dosis primaria es predeterminada y comparable entre años: asignación real
  anual dividida por población fija de 2015.
- El contraste se fijó antes de estimar outcomes: 85.437 frente a 52.925 pesos
  de 2020 por residente de 2015.
- Ninguno de los 30 estimados primarios tiene \(p<0.05\); todos los efectos
  contemporáneos y dinámicos primarios tienen intervalos de 95% que incluyen
  cero.
- Cuatro resultados de sensibilidad tienen \(p<0.05\) sin ajuste, pero ninguno
  sobrevive Holm dentro de su familia. Dos pertenecen a diagnósticos previos no
  causales.
- Hay soporte marginal razonable alrededor de ambas dosis, pero los pesos
  finales son más concentrados que los kernels crudos. Cinco celdas primarias de
  narcomenudeo quedan marcadas por una participación máxima de 11.62%.
- La historia de 2016 ya integra la lista principal y los 84 premios
  complementarios: 76 se superponen y 8 agregan municipios, para 308
  receptores únicos. La validación reproduce exactamente ese contrato.

Decisión: conservar este módulo como apéndice exploratorio del margen intensivo.
No reemplaza la forma reducida local del umbral poblacional y no debe usarse
para afirmar que la desaparición de FORTASEG tuvo el efecto estimado aquí.

## Artículo, código y estimando

El experimento sigue a Haddad, Huber, Medina-Reyes y Zhang,
*Difference-in-Differences with Time-varying Continuous Treatments Using
Double/Debiased Machine Learning*,
[arXiv:2410.21105](https://arxiv.org/abs/2410.21105), versión 2 del 15 de enero
de 2026.

Se usa la implementación oficial de R
[`causalweight`](https://cran.r-project.org/package=causalweight), versión
1.1.5, función `didcontDMLpanel()`. No se encontró un repositorio de
replicación separado ni código oficial en Python.

El parámetro es un ATET local y asimétrico entre dos dosis positivas:

\[
\Delta_{d,d',t}=E\{Y_t(d)-Y_t(d')\mid D_t=d\}.
\]

No es una pendiente TWFE, una derivada causal ni un promedio sobre todas las
dosis. Para los efectos rezagados de la dosis de 2020 sobre \(Y_t\), la
diferencia correcta del artículo es \(Y_t-Y_{2019}\).

## Tratamiento seleccionado antes de ver outcomes

La construcción primaria es

\[
D_{mt}=\frac{\text{asignación FORTASEG real}_{mt}}
{\text{población}_{m,2015}},
\]

en pesos de 2020 por residente de 2015. Esto evita dividir por población o
ingresos fiscales contemporáneos potencialmente afectados por el programa.

En 2018--2020 hay 838 municipio-años con dosis positiva y 337 municipios. Los
objetivos q33 y q67 agrupados son 52.9247 y 85.4371. Ambos caen en la
intersección anual p10--p90, [41.5321, 116.9363]. La asignación dividida por
ingreso municipal real de 2015 queda construida como sensibilidad de escala,
pero no se escogió ni estimó en función de sus resultados.

No existe una dosis sucesora municipal armonizada para 2021--2024. FORTASEG es
cero para todos los municipios desde 2021. Definir la pérdida de 2021 como la
dosis 2020 destruye el soporte una vez que se condiciona en la historia
requerida. Por eso el método no identifica la abolición frente a cero.

## Implementación

Cada llamada oficial contiene una sola observación por municipio. Esto evita
que el cross-fitting por fila del paquete coloque al mismo municipio en
entrenamiento y prueba dentro de un stack multiperiodo.

Especificación primaria:

- lasso para la regresión del resultado y la media condicional de la dosis;
- GPS normal homocedástico (`psmethod = 1`);
- dos folds;
- kernel Epanechnikov de orden 2;
- regla \(2.34\,sd(D)n^{-1/4}\) multiplicada por 0.5;
- trimming oficial de 10%;
- historia de dosis disponible, log población 2015, marginación 2015,
  log ingreso per cápita 2015, outcome base 2015 y dummies estatales.

Sensibilidades:

- factores de ancho 0.7 y 1.0;
- random forest con factor 0.7;
- GPS log-normal con lasso y factor 0.5;
- GPS kernel no paramétrico con random forest (`psmethod = 2`) y factor 0.7.

Se estiman tres familias sin duplicar el horizonte cero:

1. Efectos contemporáneos 2018--2020 con \(Y_t-Y_{t-1}\).
2. Diagnósticos previos 2016--2018 con cambios adyacentes y solo historia de
   tratamiento observada antes del año diagnóstico. No son ATET causales ni una
   prueba formal de no anticipación.
3. Efectos dinámicos de la dosis 2020 sobre 2021--2024 con \(Y_t-Y_{2019}\).
   El efecto contemporáneo 2020 se reutiliza una sola vez como puente gráfico.

Holm se calcula conjuntamente sobre todos los outcome-año dentro de cada
especificación y familia contemporánea, diagnóstica o dinámica.

## Soporte, pesos y warnings

Los ajustes primarios usan entre 223 y 279 municipios. Al contar exactamente
los pesos no nulos que produce `np`, el soporte kernel mínimo es 91, el ESS
kernel mínimo 75.34 y la participación kernel máxima 1.64%.

Los pesos finales del score son menos favorables:

- ESS final primario mínimo: 27.67;
- participación final primaria máxima: 11.62%;
- 5 de 30 celdas primarias quedan marcadas por soporte débil bajo el umbral de
  10%: narcomenudeo contemporáneo 2020 y los cuatro horizontes dinámicos;
- entre todas las especificaciones, ESS mínimo 20.80, participación máxima
  19.96% y 39 de 180 celdas con flag de soporte débil.

No hay errores de ejecución, GPS no positivos ni outputs numéricamente
inválidos. Sin embargo, 53 de 180 ajustes emiten warnings de `SuperLearner`
compatibles con una regresión nuisance degenerada; 10 de 30 celdas primarias
tienen ese flag. En conjunto, 77 de 180 celdas tienen algún warning de nuisance
o soporte. Estos flags impiden tratar valores p aislados como evidencia robusta.

## Resultados primarios

Estimado (error estándar), dosis alta frente a baja:

| Outcome | 2018 | 2019 | 2020 |
|---|---:|---:|---:|
| Gasto en seguridad, log puntos | 0.095 (0.112) | 0.332 (0.289) | -0.215 (0.378) |
| Narcomenudeo por 100 mil | 0.415 (1.042) | -8.834 (4.872) | -4.810 (4.092) |
| Homicidios por 100 mil | -0.647 (0.997) | -0.487 (1.817) | 2.082 (3.599) |

Ninguno tiene \(p<0.05\). El menor valor p primario contemporáneo es 0.0698
para narcomenudeo en 2019; su Holm es 0.6281.

Los diagnósticos adyacentes primarios 2016--2018 tampoco rechazan cero; el
menor valor p es 0.1144 y todos los Holm son 1. Esto no valida tendencias
paralelas: son diagnósticos con potencia limitada y comparan grupos definidos
por una dosis futura.

Efectos dinámicos primarios de la dosis 2020, todos relativos a 2019:

| Outcome | 2021 | 2022 | 2023 | 2024 |
|---|---:|---:|---:|---:|
| Gasto en seguridad, log puntos | -0.262 (0.348) | -0.087 (0.326) | -0.127 (0.336) | 0.556 (0.448) |
| Narcomenudeo por 100 mil | 3.148 (5.381) | 4.102 (7.603) | -0.162 (8.202) | -1.333 (8.597) |
| Homicidios por 100 mil | 0.243 (5.773) | 3.848 (4.182) | 1.924 (3.282) | 3.720 (3.143) |

Todos los intervalos incluyen cero y todos los Holm primarios son 1.

## Sensibilidad y multiplicidad

Cuatro celdas de sensibilidad tienen \(p<0.05\) sin ajuste:

- narcomenudeo contemporáneo 2020, lasso y factor 0.7: -8.927 (3.785),
  \(p=0.0183\), Holm 0.1650, con warning;
- diagnóstico de narcomenudeo 2016, lasso y factor 0.7: 3.505 (1.728),
  \(p=0.0425\), Holm 0.3829, con warning;
- el mismo diagnóstico con factor 1.0: 4.825 (1.804), \(p=0.00748\),
  Holm 0.0674;
- narcomenudeo dinámico 2022, random forest y GPS normal: 16.457 (6.408),
  \(p=0.0102\), Holm 0.1227, con warning.

Ninguno sobrevive Holm al 5%. En 19 de los 30 estimandos cambia el signo entre
especificaciones. Las tres celdas que mantienen signo y donde alguna
especificación excluye cero son precisamente narcomenudeo 2020, el diagnóstico
de narcomenudeo 2016 y narcomenudeo 2022; su sensibilidad a learner, ancho de
banda, GPS, warnings y multiplicidad impide convertirlas en resultados
principales.

## Smoke test simulado

Con semilla 2026, \(n=2000\), 100 controles y ATET verdadero 5:

| Factor de ancho | Estimado | EE | Error absoluto |
|---:|---:|---:|---:|
| 1.0 | 4.4151 | 0.0750 | 0.5849 |
| 0.7 | 4.7105 | 0.0794 | 0.2895 |
| 0.5 | 4.8762 | 0.0875 | 0.1238 |

El undersmoothing fuerte reduce el sesgo en esta realización y motiva el factor
0.5 primario. Es un smoke test reproducible de una semilla, no un Monte Carlo;
no demuestra cobertura, RMSE ni calibración general.

## Amenazas que DML no resuelve

- La asignación y el monto respondían a violencia y capacidad institucional;
  falta el score o ranking administrativo completo.
- La medición 2016 ya integra y audita la distribución principal y los 84
  premios complementarios; esta amenaza de datos quedó resuelta en la versión
  actual.
- El soporte nacional no garantiza soporte condicional dentro de estados; 21--23
  de las 32 celdas estado-año tienen menos de diez receptores.
- Los errores estándar del paquete tratan municipios como sujetos
  independientes; no implementan correlación espacial o clustering estatal en
  esta versión del experimento.
- La rutina oficial forma folds por fila, supone por defecto un GPS normal
  homocedástico y calcula su escala residual con el fold retenido. Las llamadas
  separadas evitan leakage municipal, y `psmethod = 2` sirve de sensibilidad,
  pero esas limitaciones permanecen.
- DML mejora ajuste a observables; no vuelve verdaderas SUTVA, no anticipación,
  soporte condicional ni tendencias paralelas dinámicas.

## Archivos reproducibles

- Construcción del tratamiento:
  `Codigo/04_analysis/44_timevarying_fortaseg_treatment.R`
- Estimación oficial:
  `Codigo/04_analysis/45_dml_timevarying_contdid_experiment.R`
- Figuras y tabla:
  `Codigo/05_figures_tables/46_dml_timevarying_contdid_figures.R`
- Validación (18 checks):
  `Codigo/tests/02_validate_dml_timevarying_outputs.R`
- Resultados:
  `Datos/processed/models/experimental_dml_timevarying_contdid_results.csv`
- Soporte y pesos:
  `Datos/processed/models/experimental_dml_timevarying_contdid_support.csv`
- Warnings:
  `Datos/processed/models/experimental_dml_timevarying_contdid_warnings.csv`
- Serie gráfica:
  `Datos/processed/models/experimental_dml_timevarying_contdid_event_series.csv`
- Tabla LaTeX:
  `LaTeX/tables/experimental_dml_timevarying_results.tex`
- Nota metodológica extensa:
  `Literatura/time_varying_continuous_did_dml_notes.md`
