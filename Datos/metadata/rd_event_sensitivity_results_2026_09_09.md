# Sensibilidad temporal del salto poblacional: retirada de FORTASEG en 2021

Fecha: 9 de septiembre de 2026. Nota generada por `Codigo/05_figures_tables/60_rd_event_sensitivity_figures.R` a partir de las salidas del estimador 60 y la prueba independiente 08.

Ningún resultado excluye cero con ajuste Bonferroni sobre los seis resultados en los valores de sensibilidad examinados. Con Mbar = 0.5, tampoco lo excluye ningún conjunto marginal del 95%. El indicio negativo de homicidio SESNSP bajo estabilidad exacta del contrafactual es limítrofe y no resiste esta relajación. Los intervalos amplios no establecen un efecto nulo: cuantifican lo poco que permite concluir el diseño sin restricciones temporales fuertes.

## Contraste y alcance

Se estiman siete cambios anuales en el salto poblacional respecto de 2020, usando la regla histórica de 2020 y una muestra balanceada 2017–2024 por resultado. El parámetro resumido es el promedio de 2021–2022 menos 2020. Difiere del contraste principal anterior, que promedia 2019–2020 como referencia, y exige más años completos. No debe compararse su precisión con la anterior como si sólo cambiara el estimador.

Los denominadores son la población fija de la regla 2020. Se conservan las definiciones del panel 19 y sus faltantes/apagones SESNSP. Los modelos son formas reducidas locales lineales, kernel triangular, h = 30,000, b = 45,000, corrección cuadrática del sesgo e inferencia RBC por vecinos con clusters por estado. No se estiman cocientes fuzzy ni efectos por peso retirado en esta extensión.

## Resultados y sensibilidad

Intervalos originales con referencia 2020 y conjuntos C-LF de HonestDiD. El ajuste Bonferroni usa alpha = 0.05/6 para cada Mbar fijado; no es una banda simultánea sobre toda la rejilla de supuestos. Las tasas son por 100,000 habitantes fijos.

| Resultado | Estimación | IC original Bonferroni | C-LF Mbar = 0.5 Bonferroni | C-LF Mbar = 1 Bonferroni | N debajo / arriba |
|---|---:|---:|---:|---:|---:|
| Gasto en seguridad: log(1 + pesos por habitante) | -1.184 | [-3.931, 1.563] | [-5.857, 2.981] | [-8.776, 5.732] | 72 / 48 |
| Gasto en seguridad: pesos de 2020 por habitante | -51.966 | [-181.096, 77.164] | [-302.783, 187.157] | [-451.725, 345.898] | 72 / 48 |
| Homicidios INEGI | -12.972 | [-43.869, 17.925] | [-65.413, 38.216] | [-92.610, 62.600] | 91 / 52 |
| Homicidio doloso SESNSP | -11.408 | [-26.712, 3.895] | [-50.284, 14.284] | [-76.530, 31.703] | 86 / 52 |
| Delitos totales registrados | 41.300 | [-190.367, 272.968] | [-406.092, 409.608] | [-711.980, 697.916] | 86 / 52 |
| Narcomenudeo registrado | 11.633 | [-38.394, 61.661] | [-72.508, 74.786] | [-117.304, 93.767] | 86 / 52 |

Homicidio SESNSP: estimación -11.408, IC original marginal [-22.778, -0.039]. El conjunto C-LF Mbar = 0 marginal tiene límites de rejilla [-22.878, -0.116], pero su paso numérico es 0.232. Por esta cercanía, no se declara exclusión de cero a partir de esos puntos discretos: se guarda una regla conservadora que extiende cada componente un paso antes de clasificarla. Esta cuestión no afecta la conclusión Bonferroni ni la sensibilidad Mbar = 0.5, cuyos límites abarcan cero claramente.

## Qué se está restringiendo

La sensibilidad aplica las restricciones DeltaRM por defecto de [HonestDiD](https://github.com/asheshrambachan/HonestDiD): limita los cambios post de la desviación contrafactual respecto del máximo cambio previo. Mbar = 0 exige que esa desviación no cambie después de la retirada; Mbar = 1 permite cambios hasta la magnitud previa. La incertidumbre de los coeficientes previos se incorpora mediante la matriz conjunta; no se sustituyen por tendencias conocidas. No se imponen signos ni monotonía.

Los periodos 2017–2020 corresponden a un programa activo. El contrafactual relevante es cómo habría evolucionado el salto si FORTASEG hubiera continuado. Las restricciones de [Rambachan y Roth (2023)](https://doi.org/10.1093/restud/rdad018) permiten examinar esa sensibilidad, pero no prueban continuidad del RD, ausencia de anticipación, exclusión de instrumentos, ausencia de políticas concurrentes ni validez de trasladar una regla histórica a un efecto exclusivo de la desaparición. Tampoco identifican el efecto de eliminar gasto realmente ejecutado: aquí el insumo de tratamiento previo sigue siendo la asignación/convenio de 2020.

## Auditoría de cálculo y resolución

Las seis matrices de covarianza son positivas definidas sin modificaciones de autovalores. Las 18 combinaciones lineales prefijadas coinciden con varianzas y coeficientes RBC directos. La prueba 08 reconstruye además cada matriz por polarización alternativa con sumas y diferencias, verifica los siete eventos y contrasta el wrapper público C-LF para los seis resultados. Pasaron 46/46 comprobaciones independientes.

Se guardan 48 conjuntos y 49 intentos de rejilla; expansiones requeridas: 1. La rejilla inicial contiene 1000 puntos entre ±20 errores estándar del objetivo. La única expansión corresponde a homicidio SESNSP, Mbar = 2, alpha = 0.05/6: se duplicó el alcance y se usaron 1999 puntos para conservar el paso. La advertencia original sobre un extremo abierto se conserva y los conjuntos finales no tocan los extremos. No hubo conjuntos vacíos ni disjuntos en esta ejecución. Tiempo acumulado de sensibilidad: 168.8 segundos.

El universo completo balanceado consta de 1851 municipios en gasto, 2457 en INEGI y 957 en SESNSP; dentro de h las muestras son las mostradas en la tabla. Las ventanas h/b contienen respectivamente 29/30 estados en gasto, 29/31 en INEGI y 28/31 en SESNSP. La pérdida de observaciones por balance temporal limita la población a la que se pueden referir los resultados.

La inferencia usa la aproximación normal conjunta y supuestos de suavidad del RD con corrección de sesgo; disponer de 28–29 clusters efectivos no convierte esa aproximación en una garantía exacta en muestra finita. HonestDiD no corrige por sí mismo esa limitación de la primera etapa de estimación.

## Reproducción y archivos

```sh
Rscript Codigo/04_analysis/60_rd_event_sensitivity.R
Rscript Codigo/tests/08_validate_rd_event_sensitivity.R
Rscript Codigo/05_figures_tables/60_rd_event_sensitivity_figures.R
```

El estimador guarda coeficientes, covarianza, muestras, soporte, oráculos, intervalos originales, puntos y componentes de confianza, intentos y checkpoints bajo `Datos/processed/models/rd_event_sensitivity_*`. Los hashes MD5 cubren el panel, el estimador y el plan; los checkpoints verifican también la matriz conjunta. La semilla es 20260909. Los archivos 19, 56 y 58 y el manuscrito no se modificaron.

Figuras: `LaTeX/figures/models/rd_event_discontinuity_trajectory.png` y `rd_event_honestdid_bonferroni.png`. Los intervalos anuales de la primera son puntuales; la segunda muestra Bonferroni por resultado para cada valor de sensibilidad. Las líneas entre puntos de Mbar sólo interpolan visualmente los valores evaluados.
