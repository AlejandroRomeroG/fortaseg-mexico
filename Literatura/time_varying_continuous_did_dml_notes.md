# DiD con tratamientos continuos que varían en el tiempo y DML

## Referencia y versión revisada

Haddad, Huber, Medina-Reyes y Zhang, *Difference-in-Differences with
Time-varying Continuous Treatments Using Double/Debiased Machine Learning*,
[arXiv:2410.21105](https://arxiv.org/abs/2410.21105), versión 2 del 15 de enero
de 2026.

El código público que acompaña el método está en el paquete de R
[`causalweight`](https://cran.r-project.org/package=causalweight), en particular
`didcontDMLpanel()` para panel y `didcontDML()` para cortes repetidos. No se
encontró un repositorio de replicación separado ni una implementación oficial
en Python.

## Qué identifica el artículo

El parámetro contemporáneo es un ATET local que compara dos dosis específicas
positivas, una alta \(d_t\) y una baja \(d'_t\):

\[
\Delta_{d_t,d'_t,t}
=E\{Y_t(d_t)-Y_t(d'_t)\mid D_t=d_t\}.
\]

No es una pendiente lineal, una derivada causal ni un promedio sobre toda la
distribución de dosis. Tampoco es simétrico: cambiar cuál dosis define a los
tratados cambia la población del ATET.

Para una dosis aplicada en \(t-s\) y un resultado posterior en \(t\), el
parámetro dinámico compara \(d_{t-s}\) con \(d'_{t-s}\). En panel, la diferencia
de resultados correcta es

\[
Y_t-Y_{t-s-1},
\]

no \(Y_t-Y_{t-s}\). Por ejemplo, al estudiar la dosis FORTASEG de 2020 sobre un
resultado de 2022, el cambio debe medirse contra 2019.

El efecto dinámico permite que la dosis inicial opere a través de dosis
posteriores. El artículo también estudia una secuencia posterior fijada, pero esa
alternativa requiere kernels producto y pierde soporte rápidamente al aumentar
los horizontes.

## Supuestos que importan para FORTASEG

La identificación requiere, además de consistencia, no interferencia y no
anticipación:

- tendencias paralelas condicionales entre municipios cercanos a las dos dosis,
  bajo el contrafactual de la dosis baja;
- condicionar en la historia previa de tratamiento y en covariables no afectadas
  por FORTASEG;
- soporte condicional alrededor de ambas dosis;
- para efectos rezagados, una versión dinámica más fuerte de tendencias
  paralelas.

Las tendencias paralelas bajo una dosis positiva son más restrictivas que las
tendencias paralelas usuales bajo no tratamiento. DML reduce el sesgo de primer
orden producido al estimar regresiones y densidades con aprendizaje automático;
no corrige selección por variables no observadas, spillovers ni falta de soporte.

## Score, cross-fitting y ancho de banda

El estimador de panel combina dos términos: uno localiza observaciones alrededor
de la dosis alta con un kernel y otro repondera observaciones alrededor de la
dosis baja usando el cociente de densidades condicionales. La regresión del
cambio de resultado bajo la dosis baja aporta la segunda capa de ajuste. Los
nuisances se estiman fuera de muestra mediante cross-fitting.

El artículo usa un kernel Epanechnikov de segundo orden y una regla base

\[
h=2.34\,\operatorname{sd}(D)n^{-1/4}.
\]

La inferencia exige undersmoothing: \(nh\to\infty\) y \(nh^5\to0\). Las
simulaciones muestran menor sesgo al multiplicar la regla base por 0.5 que con
0.7 o 1.0. Por ello la implementación reporta los tres factores, no uno solo.

## Construcción de la dosis FORTASEG

La dosis primaria se seleccionó antes de estimar resultados:

\[
D_{mt}=\frac{\text{asignación FORTASEG real de }m\text{ en }t}
{\text{población de }m\text{ en 2015}}.
\]

La unidad es pesos de 2020 por residente de 2015. El denominador fijo evita
introducir población o ingresos fiscales contemporáneos que pudieran responder
al programa. Los objetivos son los cuantiles 0.33 y 0.67 de la distribución
positiva agrupada de 2018--2020: aproximadamente 52.9 y 85.4. Ambos quedan en la
intersección anual del soporte p10--p90.

La asignación dividida por ingreso municipal real de 2015 se conserva como
sensibilidad de escala, no como criterio para escoger resultados. No se usa el
ingreso del mismo año porque es un denominador potencialmente endógeno.

## Por qué no sustituye el diseño de abolición

FORTASEG es cero para todos los municipios desde 2021. Definir la pérdida de
2021 como \(D_{m,2020}-D_{m,2021}=D_{m,2020}\) y condicionar en la historia
requerida hace que el nuevo tratamiento sea determinista dado \(D_{m,2020}\).
No existe soporte condicional para comparar dos pérdidas.

Por tanto, este DML responde una pregunta de margen intensivo:

> Entre receptores, ¿cómo habrían cambiado los resultados al pasar de una dosis
> cercana a 52.9 a otra cercana a 85.4 pesos por residente base?

No responde el efecto de recibir frente a no recibir ni el efecto de abolir el
programa. En la ruta actual, la forma reducida local del umbral poblacional es
el estimando principal; CGBS y este DML dinámico son complementos que responden
preguntas distintas.

## Auditoría de la implementación oficial

La función de `causalweight`:

- forma folds por fila y fija internamente la semilla 1;
- modela por defecto \(E[D\mid X]\) y convierte sus residuos en una densidad
  normal homocedástica (`psmethod = 1`);
- ofrece como alternativa la predicción directa de pesos kernel
  (`psmethod = 2`);
- aplica clustering solo a los errores estándar, no a los folds;
- usa kernel incluso si cero es un punto de masa, aunque la teoría indica usar
  un indicador en ese caso.

La implementación del proyecto llama la rutina oficial por separado para cada
año y horizonte. Así cada municipio aparece una sola vez por ajuste y los folds
por fila coinciden con folds por municipio. Solo compara dosis positivas, evita
el kernel en la masa de cero y registra soporte, ESS kernel, peso máximo,
trimming, warnings y degeneración de nuisances. También incluye sensibilidades a
learner, ancho de banda, GPS normal/log-normal y GPS kernel no paramétrico.

## Limitaciones de datos

- La lista complementaria de 84 premios de 2016 ya está integrada: 76 se
  superponen con la distribución principal y 8 agregan municipios, para 308
  receptores únicos. El contrato se valida de forma reproducible.
- No existe una dosis sucesora municipal armonizada para 2021--2024.
- El panel actual de FORTAMUN suma dimensiones superpuestas y no puede usarse
  como sustituto sin rehacer su limpieza; además, FORTAMUN es una transferencia
  general, no un sucesor identificado de FORTASEG.
- La elegibilidad y la dosis respondían a violencia y capacidad institucional.
  Sin el score o ranking administrativo completo, las tendencias paralelas
  condicionales siguen siendo una hipótesis fuerte.
