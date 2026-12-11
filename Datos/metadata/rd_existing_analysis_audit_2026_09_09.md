# Auditoría independiente de la ruta RD existente

Fecha: 2026-09-09. Alcance: lectura de `README.md`, `Codigo/README.md`, `Datos/README.md`, manuscrito activo `LaTeX/main.tex` y sus secciones; auditoría de scripts 47, 50, 52, 53 y 54 y de salidas `rd_*`; ejecución de validaciones existentes. No se modificaron código, datos crudos, modelos anteriores ni sus salidas. La carpeta no contiene un repositorio Git accesible: `git status --short` devuelve `not a git repository`.

## Dictamen

La RD poblacional, fuzzy RD descriptiva y extensiones temporales **ya estaban implementadas**. El trabajo existente no aporta una estimación identificada del efecto de la desaparición en 2021. Su evidencia más visible es un salto negativo de homicidios alrededor de la regla de 2019, medido durante y después de FORTASEG, relativo a 2018. La similitud del salto antes y después de la desaparición impide atribuirlo a la retirada.

No hay resultados en las familias RD principales existentes que sobrevivan Holm al 5%. Hay resultados nominales exploratorios; conservar su búsqueda completa y sus ajustes evita convertir una elección posterior de ventana, fuente o estimador en aparente confirmación.

## Lo que está bien construido

- Score: población histórica disponible para las reglas, centrada en 100,000; evita usar proyecciones revisadas como variable de asignación. Universo: 2,457 municipios por regla.
- Regla 2019: 252 receptores = 234 sobre el umbral + 18 por componentes especiales debajo. Regla 2020: 286 = 238 + 48. Todos los municipios sobre el umbral reciben; debajo también hay receptores. Por ello **la recepción no sigue un sharp RD**. El salto en el indicador del umbral es sharp por construcción, pero es un instrumento/paquete, no recepción FORTASEG determinista.
- Local lineal, kernel triangular, corrección robusta de sesgo con polinomio cuadrático y `rdrobust`; anchos fijos 20/30/50 mil y selección MSE/CER según especificación.
- Reporte separado de forma reducida, normalización Wald por recepción y normalización por dosis. La advertencia de que estas últimas no son LATE anual ni efecto marginal de dosis está correctamente presente.
- Contrastes anuales restan resultados a nivel municipal antes de estimar, preservando la covarianza temporal. Los promedios confirmatorios no usan `na.rm=TRUE`: necesitan observación de todos los años del contraste.
- Siete mecanismos y seis contrastes principales de seguridad tienen familias y ajustes Holm explícitos. Q2 2019 cuenta con plan fechado previo a su análisis; Q4 se etiqueta post hoc. No se verificó externamente la fecha histórica de preespecificación.
- Auditoría de cointervenciones no confunde no rechazo con equivalencia; sus 120 gates binarios permanecen sin superar. PRONAPRED, MNPJC, PUMOT y leyes estatales siguen limitando la exclusión FORTASEG-específica.

## Cifras verificadas en salidas existentes

Todos los efectos de seguridad de esta tabla son formas reducidas robustas de sesgo, con h=30,000. La tasa anual usa el denominador del panel anual original.

| Fuente y contraste vs. 2018 | Estimación por 100 mil | IC robusto 95% | p nominal | p Holm familia |
|---|---:|---:|---:|---:|
| INEGI: media 2019–2020 | -17.685 | [-32.756, -2.614] | 0.02145 | 0.10725 |
| INEGI: media 2021–2024 | -18.441 | [-36.332, -0.550] | 0.04336 | 0.17345 |
| SESNSP homicidio: media 2019–2020 | -14.434 | [-25.865, -3.003] | 0.01333 | 0.07999 |
| SESNSP homicidio: media 2021–2024 | -14.724 | [-29.115, -0.332] | 0.04495 | 0.17345 |

La diferencia aritmética de estimaciones post menos activo es aproximadamente -0.756 INEGI y -0.290 SESNSP. No se calculó una prueba de esas diferencias mediante restar errores estándar; la prueba correcta debe reestimar el contraste municipal y preservar covarianzas.

- Mecanismos CNGMD: ninguno de siete supera Holm. Capacitación es el nominal menor: 1.374, p=0.06090, Holm=0.42631.
- Q2 preespecificado: INEGI -2.647, IC [-12.357, 7.063], p=0.59318; SESNSP 0.081, IC [-6.542, 6.704], p=0.98086. Ambos Holm=1.
- Q4 2019 menos Q4 2018: INEGI -7.249, p=0.04512, Holm del barrido completo=0.67678; SESNSP -6.882, p=0.004746, Holm del barrido completo=0.07593. La corrección restringida a la pareja Q4 sería significativa pero es post hoc. El bootstrap wild por estado da p=0.007501/0.014301 para los respectivos estimadores locales convencionales, con 9,999 réplicas y 29 estados; no corrige la selección de Q4 ni es el mismo estimador puntual robusto de sesgo.
- Primera etapa 2019, h30: salto recepción=0.8590, IC [0.7480, 0.9700]. En el mismo score, la recepción de 2020 salta solo 0.1694, IC [-0.1344, 0.4733]; su dosis 2020 sí salta 0.5242 unidades de 100 pesos, IC [0.1968, 0.8516]. Por ello no basta dividir efectos post-2021 por la primera etapa de recepción 2019.
- Primera etapa regla 2020, h30: recepción=0.4657, IC [0.2039, 0.7275], p=0.000490; dosis=0.5221 centenas de pesos pc, IC [0.2603, 0.7840], p=0.000093. Muestra efectiva: 91 debajo y 52 arriba. Estas primeras etapas deben reestimarse sobre cada muestra efectiva de outcomes al usar fuzzy RD.

## Hallazgos materiales y límites

1. **Estimando temporal distinto a desaparición.** `50_rd_did_mechanisms_outcomes.R:905` compara activo 2019–2020 y post 2021–2024 separadamente contra 2018. Su signo no informa por sí mismo del cambio al retirar FORTASEG. La diferencia post menos activo es la extensión pertinente.
2. **No se ha establecido validez del umbral.** Densidad 2019 rechaza (p=0.01343; 2020 p=0.05468). Que CONAPO produzca el score centralmente reduce una historia de manipulación municipal, pero no prueba continuidad de potenciales resultados. La regla 2020 también presenta discontinuidades en balance preprograma, con Holm aproximadamente 0.015–0.063. Diferenciar elimina componentes fijos del salto; no garantiza estabilidad de tendencias, ausencia de otros cambios del umbral ni ausencia de selección.
3. **Denominadores distintos entre extensiones.** Las tasas del panel anual usan población contemporánea CONAPO revisada, con fallback censo 2020 (`10_build_analysis_panel.R:108–113`), mientras 53/54 fijan población de la regla 2019. Una extensión de retirada debe reconstruir numeradores por población fija pretratamiento, documentando el estimando por habitante de referencia. En h30 del score2020, la media de población anual/población score pasó de 0.9884 a 1.0267 debajo y de 1.0089 a 1.0669 arriba entre 2019 y 2024; puede afectar tasas diferenciales mecánicamente.
4. **Ceros fiscales ambiguos.** `18_fiscal_adjustment_pivot.R:132–138` suma partidas seleccionadas y `176–177` completa seguridad ausente como cero cuando hay egreso total. Por eso el cero no certifica ausencia económica de gasto de seguridad. En h30 del score2020: ceros debajo/arriba fueron 20/11 en 2019, 36/13 en 2020, 38/18 en 2021, 40/18 en 2022 y 43/21 en 2024. Universo local 91/52; faltantes fiscales varían por año. Conviene estimar observabilidad y cero frente a positivo como diagnósticos y tratar log1p como resultado de medición y magnitud combinadas. El gasto neto de asignación no mide esfuerzo propio y no debería ser outcome fiscal principal.
5. **Apagones SESNSP.** El panel anual no invalida un año que contiene meses con cero delitos totales. Los scripts temporales 53/54 sí tratan esos meses como ausencia de reporte. En score2020 h30 no hay años con cero total anual, pero debajo aparecen 1 mes cero en 2019, 3 en 2021, 6 en 2022, 6 en 2023 y 15 en 2024; arriba no aparecen. La extensión debe usar cobertura mensual para validar los años y documentar la selección, manteniendo homicidios cero cuando otros delitos fueron reportados.
6. **Metadato de estados.** El wrapper 50, línea 177, guarda en `clusters` el número de estados del universo de filas, no del soporte efectivo del ancho. Las pruebas validan 31–32 aunque Q4 documenta 29 efectivos. La inferencia `rdrobust` recibe correctamente los clusters y selecciona su soporte internamente, por lo que no es evidencia de SE incorrectos. Nuevos outputs deben distinguir `clusters_h` y `clusters_b`.
7. **Documentación y manuscrito desalineados.** Los README raíz/Codigo declaran RD principal; `LaTeX/main.tex` importa secciones que aún presentan CGBS como principal. `Datos/README.md` además afirma que CNGMD no corre en el pipeline, contrario a Codigo/README. Es necesario actualizar coherencia narrativa si se elige una nueva ruta; no renombrar hallazgos anteriores como RD.
8. **Alcance de las pruebas.** Las pruebas existentes comprueban contratos, multiplicidad, soporte y consistencia, pero no validan identificación. Varios asserts fijan resultados sustantivos esperados. El manejo de outcomes constantes en wrappers construye SE=0 e IC=[0,0]; no debe leerse como certeza poblacional. Actualmente ninguno de los 120 gates de equivalencia usa ese caso constante.

## Extensión recomendada y validaciones necesarias

Añadir una diferencia-en-discontinuidades dirigida a la retirada: media 2021–2022 menos media 2019–2020, score histórico 2020; mantener 2019 como corroboración y 2021–2024 como horizonte adicional. Fijar antes de estimar una familia de outcomes y h30; mostrar h20/h50 y MSE como sensibilidad, sin escoger por p. Denominarla exploratoria porque usa datos ya parcialmente inspeccionados.

- Numeradores originales, población fija y reales de 2020; para log usar media anual de log1p(gasto real/población), documentando que no equivale al logaritmo del promedio.
- Unicidad municipio-año y municipio-score; joins 1:1; población positiva y constante; reconciliación de numeradores y máscaras de cobertura; pares completos sin `na.rm`; igual muestra dentro de cada contraste para forma reducida/primeras etapas/fuzzy.
- Evitar un falso sharp de recepción eliminando beneficiarios excepcionales bajo el corte: esa eliminación seleccionaría por tratamiento y características que originaron excepciones.
- Placebos 2019–2020 menos 2017–2018 y 2020 menos 2019, como diagnósticos de estabilidad, reconociendo exposición activa en esos años.
- Familia Holm conjunta; h fijo, kernel triangular, pendientes separadas; inferencia por estado y conteos efectivos; reportar intervalos y tamaño detectable, no solo significación.
- Si fuzzy se mantiene descriptivo, primera etapa sobre muestra de cada outcome; no interpretar como LATE de retirada sin excluir historias y copolíticas. Si un intervalo de primera etapa incluye cero, reportar debilidad y evitar el Wald normal como hallazgo.

## Verificación ejecutada

- `Rscript Codigo/tests/03_validate_rd_outputs.R`: **28/28 PASS**, ejecución exitosa.
- `Codigo/tests/04_validate_rd_temporal_outputs.R`: **21/21 PASS** al evaluar sus expresiones R y omitir únicamente la llamada final `write_tabular(checks, ...)`, para conservar outputs previos. La validación numérica y todos sus asserts se ejecutaron.
- Lectura independiente de CSV UTF-8-BOM y contraste con Parquet para contratos y cifras reportadas. Auditoría local de campos, ceros fiscales, evolución de denominadores y apagones mensuales desde Parquet. Una consulta auxiliar terminó por referirse a `first_stage_variable` cuando el campo correcto es `treatment_variable`; las cifras de primera etapa se verificaron después leyendo el esquema real y el CSV. No afectó datos ni resultados.

## Addendum: auditoría de la extensión 19/56 y prueba independiente

Se auditó la nueva implementación aditiva `Codigo/03_build_panel/19_rd_withdrawal_inputs.R` y `Codigo/04_analysis/56_rd_withdrawal_2021.R`. Se creó `Codigo/tests/06_validate_rd_withdrawal_outputs.R`; no se modificaron los scripts 19 ni 56 durante esta auditoría.

Se detectó y comunicó un desajuste inicial: las primeras etapas MSE elegían su propio ancho, distinto del correspondiente fuzzy. El autor de 56 lo corrigió pasando a la primera etapa los h izquierdo/derecho y b izquierdo/derecho reales de cada fuzzy, etiquetados `bandwidth_matched_to = corresponding_fuzzy_fit`. La validación final verifica esa corrección.

Ejecución final: `Rscript Codigo/tests/06_validate_rd_withdrawal_outputs.R`, **27/27 PASS**. Resultado guardado en `Datos/processed/diagnostics/rd_withdrawal_validation_checks.csv` y `.parquet`; log de ejecución en `tmp/logs/rd/rd_withdrawal_validation_run.log`.

Las comprobaciones independientes cubren:

- 19,656 municipio-años, 2,457 municipios, llaves únicas, población fija y tratamiento de 2020 idéntico para ambos scores.
- Reconciliación de numeradores fiscales/INEGI y conteos mensuales SESNSP contra su fuente anual; máscaras de apagón, meses y tasas auditadas/sensibilidad.
- 45 contrastes reconstruidos mediante matrices, incluyendo media de logaritmos anuales y panel completo requerido; 110,565 filas analíticas.
- Soporte y clusters efectivos de las 189 estimaciones; estimadores convencionales reproducidos mediante mínimos cuadrados ponderados independientes y cocientes Wald al ancho real de cada fuzzy.
- 12 llamadas directas a `rdrobust`: seis formas reducidas primarias y seis sensibilidades por estado, contrastando coeficiente, corrección de sesgo, SE, p e intervalo.
- Las 84 primeras etapas coinciden en muestra, h, b y clusters con su fuzzy; las 12 MSE también verifican la identidad de cociente usando RF al ancho efectivo correspondiente.
- Identidad convencional post menos pre, las seis hipótesis por bloque Holm, el ajuste del barrido post completo de 159 hipótesis, soporte y matching de 45 grupos y fórmula de MDE aproximada.
- MD5 y tamaño de los tres insumos originales; reconstrucción exacta de 19 en memoria, sustituyendo sus escritores por capturas para no sobrescribir datos/modelos previos.

Las seis formas reducidas primarias de retirada no superan Holm. El homicidio SESNSP tiene estimación -8.973 por 100 mil, IC robusto [-17.017, -0.929], p nominal 0.02879, Holm 0.17273; INEGI -13.012, IC [-27.374, 1.350], p 0.07577, Holm 0.37886. La nueva implementación responde temporalmente mejor a la pregunta de desaparición, pero estas pruebas confirman construcción e inferencia computacional, no los supuestos de exclusión, estabilidad de otras discontinuidades ni una conclusión causal FORTASEG-específica.
