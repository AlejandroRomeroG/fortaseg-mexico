# Piloto de pendientes heterogéneas: plan previo a estimación

Fecha: 2026-10-08. Extensión exploratoria dentro del proyecto; no es un
prerregistro externo y se formula con conocimiento de resultados anteriores.
Referencia: Jeffrey M. Wooldridge, *A Heterogeneous Slopes Approach to
Difference-in-Differences with Non-Binary Treatments*, 21 septiembre 2026,
SSRN 7530698, DOI 10.2139/ssrn.7530698. Se deriva la especificación desde
(3.3), (3.6), (4.1) y §5; se evita transcribir las erratas de notación del borrador.

## Intervención, población y medición

La intervención nueva es el retiro nacional en 2021. W_mt=L_m 1[t>=2021],
donde L es `fortaseg_2020_loss_revenue_pre_covid_pct`: asignación 2020 sobre
ingreso no FORTASEG promedio 2017–2019, en puntos porcentuales. No se sustituye
el denominador ni se equipara asignación con ministración o gasto ejercido.
El escenario cero significa continuidad del padrón, paquete y asignación de
2020 en pesos reales de 2020, compartiendo la historia efectiva hasta 2020.
Los controles son nunca receptores FORTASEG observados en 2016–2020; antiguos
receptores sin asignación 2020 quedan excluidos. Esto no identifica ausencia
de otras transferencias previas ni el efecto nacional común de la reforma.

Se reconstruyen exactamente las muestras por resultado de script 24: ocho
años completos 2017–2024; resultados gasto amplio en seguridad real per cápita
en log(1+x), y registros de narcomenudeo por 100 mil. Se verifican los IDs y
promedios contra `main_cgbs_collapsed_panel.csv` antes de estimar.

Covariables prefijadas: log población CONAPO con año de referencia 2015,
marginación normalizada con referencia 2015 y log(1+ingreso municipal real
per cápita) de 2015. El año de referencia no es necesariamente la fecha de
publicación del vintage. No se añaden outcomes posteriores, mediadores,
historia completa de dosis×año ni outcomes basales seleccionados por resultados.
Se usa una sola muestra completa en las tres covariables por resultado para
todos los modelos. Se reporta toda la pérdida de muestra: los ingresos 2015
faltan para algunos municipios; no se imputan ni se recodifican faltantes a cero.
La población objetivo del contraste se restringe explícitamente a los
receptores conservados en esa muestra común.

El diagnóstico previo ya muestra extrapolación poblacional considerable:
la mayoría de receptores excede la población máxima de los controles.
Se cuantifica en la muestra final, incluyendo soporte dentro del estado.
La estimabilidad de una regresión no acredita soporte ni identificación.

## Cuatro especificaciones fijas

Todas sin ponderadores, FE municipal y estado×año, tres covariables×año.
Covariables centradas en la media de receptores y escaladas por la SD de
municipios en la muestra; intensidad centrada en la media de dosis positivas.

1. `conditional_intensity`: dosis×año; benchmark de pendiente condicional.
2. `conditional_extensive_intensive`: receptor e intensidad centrada×año.
3. `heterogeneous_slopes` (referencia): los dos márgenes y sus interacciones
   con las tres covariables×año. Las interacciones son moderación, no controles
   fiscales o policiales postratamiento.
4. `heterogeneous_cohort_trend` (sensibilidad): mismas bases posteriores y
   covariables×año, más tendencia lineal receptor×(año−2020). Se omiten las
   bases de exposición×años previos en este modelo para evitar la colinealidad
   exacta entre tendencias y anticipos saturados. Impone una extrapolación
   adicional; su ausencia de anticipos no es una prueba de tendencias paralelas.

Los primeros tres incluyen anticipos 2017–2019 y efectos 2021–2024 relativos
a 2020. Los coeficientes individuales no se denominarán ATT. El efecto por
receptor se calcula contrastando su vector de exposición observado con cero,
conservando sus covariables. Se promedian esos contrastes municipales; no se
multiplica una pendiente media por una dosis media cuando hay moderadores.

Salidas: perfil anual relativo a 2020; promedio 2021–2024 relativo a 2020;
contraste promedio post menos promedio pre (2017–2020), para conservar las
ventanas CGBS. Este último resta un cuarto de cada anticipo estimado y no
es automáticamente ATT cuando las diferencias previas son distintas de cero.
Ambos promedios coinciden con el ATT medio bajo las restricciones mantenidas.
En la sensibilidad de tendencia sólo se reporta el contraste posterior
respecto de la trayectoria extrapolada.

## Inferencia y diagnósticos

Inferencia primaria: wild cluster bootstrap restringido por estado, Webb,
9,999 réplicas, semilla fija por ajuste y contraste, intervalos 95% por inversión
de tests con `fwildclusterboot`. Se absorben sólo FE anidadas en estado; todos
los controles y moderadores permanecen en la regresión residualizada.
Se comprueba equivalencia FWL de coeficientes, residuos y CRV1. La corrección
CRV1 utiliza G/(G−1), sin corrección adicional N/K ni conteo de FE; se reporta
como secundaria con referencia t_(G−1). Se conservan warnings y fallos.

Para los tres modelos saturados se prueba conjuntamente que los contrastes
medios de los tres años previos sean cero mediante WCR max-|t|. También se
prueban todos los coeficientes de exposición previos como diagnóstico más
amplio; fallos de rango o réplicas inválidas no se convierten en aceptación.
No rechazar no demuestra exogeneidad ni selección limitada sobre ganancias.
Holm se reporta entre los dos outcomes para cada resumen y especificación,
y sobre todos los resúmenes comparables del piloto. No se elige una variante
por p-valor, signo, test previo o tamaño del efecto.

Se reportan cobertura, attrition, soporte de X, correlación dosis–X, conteos
estatales, rango/condición de la matriz, parámetros y precisión. Se verifica
que los contrastes post−pre de los tres modelos saturados coincidan con una
regresión transversal de cambios sobre las mismas bases y covariables con
FE estatales. El piloto no demuestra que el contrafactual de continuación,
no anticipación, exogeneidad estricta y selección limitada sean verdaderos.

Los archivos nuevos se separan de las estimaciones anteriores y del manuscrito.
Las fuentes y resultados previos se protegen mediante hashes. Código, semillas,
versiones, contratos de muestra y validación independiente quedan registrados.
