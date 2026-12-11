# Extensión IHS y efectos de año: plan anterior a los nuevos ajustes

Fecha: 2026-10-08. Solicitada después de conocer el primer piloto: es una
robustez exploratoria, no un prerregistro externo. Se conservan intactos el
plan, código, resultados y ocho ajustes originales de 69.

## Cambios autorizados y muestra

El resultado fiscal nuevo es `asinh(security_public_broad_expenditure_real_2020_pc)`.
La función se aplica a cada observación anual ANTES de promediar ventanas;
escala de referencia: un peso real de 2020 por habitante. Se compara con
log(1+x) sobre EXACTAMENTE los mismos1673 municipios/247 receptores y13384
filas2017–2024. Narcomenudeo permanece en nivel de registros por100mil,
1970 municipios/258 receptores/15760 filas. Covariables2015, centros,
moderadores, dosis, denominador, muestras completas y contrastes de69 no cambian.
No se transforma el ingreso basal2015 ni se modifican datos crudos.

El diagnóstico previo confirma niveles finitos no negativos y coincidencia
exacta con el log(1+x) almacenado. Hay7152 ceros fiscales(53.44%); no se
eliminan ni se sustituyen faltantes por ceros. Se reportan ceros por grupo,
año y transiciones de cero a positivo; ese estado observado no acredita
ausencia de gasto ni distingue registro incompleto de gasto efectivamente cero.

## Cuadrícula fija

Se mantienen los cuatro modelos de69: conditional_intensity,
conditional_extensive_intensive, heterogeneous_slopes y
heterogeneous_cohort_trend. Se calculan seis configuraciones por modelo:

| config_id | Resultado | Transformación | fe_id |
|---|---|---|---|
| security_log1p_state_year | gasto | log1p | municipal_plus_state_year |
| security_ihs_state_year | gasto | asinh | municipal_plus_state_year |
| security_log1p_year | gasto | log1p | municipal_plus_year |
| security_ihs_year | gasto | asinh | municipal_plus_year |
| narcomenudeo_state_year | narcomenudeo | level | municipal_plus_state_year |
| narcomenudeo_year | narcomenudeo | level | municipal_plus_year |

Son24 ajustes: ocho antecedentes reutilizados sin sobrescribir y16 nuevos.
Todos se reportan; referencia de la extensión: heterogeneous_slopes con IHS
para gasto, nivel para narcomenudeo y FE municipales+estado×año. La robustez
municipales+año por separado permite choques nacionales comunes; no controla
choques estado×año heterogéneos. No se denomina municipal×año.

Los modelos anuales saturados reportan siete contrastes anuales relativos
a2020, promedio post(2021–2024) relativo a2020 y promedio post menos promedio
pre(2017–2020). Se promedian los contrastes municipales incluyendo productos
dosis×covariables. En la sensibilidad de tendencia el contraste posterior
es relativo a la trayectoria extrapolada, no un cambio bruto frente a2020;
no tiene anticipos saturados ni contraste post−pre. Total:192 contrastes,
42 resúmenes;36 pruebas previas y seis registros de no aplicabilidad.

## Bootstrap y FE globales

Se mantienen9999 réplicas Webb estatales, null impuesto, CI95% por inversión,
semillas prefijadas y CRV1 G/(G−1) sin corrección N/K. Para FE estado×año se
pueden absorber municipio y estado×año antes del bootstrap por estar anidados
en estado. Para FE año global NO se absorbe año antes de multiplicar por
estado: se absorbe únicamente municipio, y las siete dummies globales de año
(ref2020) permanecen como regresores nuisance explícitos y se reestiman en
cada réplica. Los contrastes llevan cero en esas dummies. Se verifica la
equivalencia de puntos, residuos y CRV1 con el modelo de FE municipio+año.

El helper conjunto WCR de69 se reutiliza sin cambios sobre esa matriz
correcta. Tests previos de los tres promedios receptores y de todos los
coeficientes de exposición se reportan por separado. No rechazar ninguno
demuestra exogeneidad estricta, continuidad contrafactual o selección limitada.

Holm: parejas gasto+narcomenudeo para cada combinación FE/modelo/contraste,
por separado usando log1p o IHS para gasto; narcomenudeo aparece en ambas
familias sin duplicar su estimación. Columnas `holm_outcome_pair_log1p` y
`holm_outcome_pair_ihs`; `holm_two_outcomes` utiliza la transformación propia
en gasto e IHS en narcomenudeo, referencia de esta extensión. Además se
ajusta conjuntamente sobre los42 resúmenes (`holm_all_summaries`). No se
elige escala, FE ni modelo por significancia.

## Interpretación del IHS y diagnóstico de unidades

Asinh(x)=log(x+sqrt(1+x²)); es cero en cero y se aproxima a log(2x) para
valores positivos grandes. El IHS no resuelve medición, confusión ni falta
de soporte. Sus contrastes son diferencias en unidadesIHS, NO porcentajes;
exp(coef)−1 ni sinh(coef) dan automáticamente efectos porcentuales o en pesos.

Fuentes primarias: Chen yRoth(2024), *Logs with Zeros? Some Problems and
Solutions*, QJE139(2):891–936, DOI10.1093/qje/qjad054; Bellemare yWichman(2020),
*Elasticities and the Inverse Hyperbolic Sine Transformation*, OBES82(1):50–61,
DOI10.1111/obes.12325. Se documentan en metadatos sin alterar el manuscrito.

Además de la escala1 se calcula un diagnóstico de puntos (sin nueva
inferencia) para asinh(x/1000) y asinh(1000x), sólo heterogeneous_slopes y
ambas FE, mismas filas y regresores. Se publican12 contrastes escalares
(tres unidades×dos FE×dos resúmenes). Es una demostración de dependencia de
unidades y cambio de estimando, no una búsqueda de un p-valor favorable.

## Trazabilidad y comprobaciones

Fuente inmutable: fiscal_adjustment_panel.parquet y ocho RDS originales de69.
Se guardan firmas de cada input/código/dependencia y un manifest SHA de todos
los archivos previos relevantes, incluidos los resultados originales.
Nuevo prefijo: wooldridge_ihs_fe_; scripts72(estimar),12(validar),73(figuras,
tabla y nota). Se reconstruyen muestras, transformación, centering, bases,
proyecciones y contrastes de forma independiente. El oráculo transversal
post−pre usa FE estado para estado×año, y un intercepto común para año global.
Para global se verifica el bootstrap con dummies año reestimadas y todos los
nuisance; no se reutilizan residuos de una proyección global ya absorbida.
Se revisan ceros, soporte, rango, precisión, multiplicidad, warnings y
protección de archivos. Ningún resultado autoriza todavía una afirmación
causal definitiva sobre la desaparición nacional.
