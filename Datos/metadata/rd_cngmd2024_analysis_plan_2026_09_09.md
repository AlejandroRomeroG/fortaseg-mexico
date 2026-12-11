# Extensión exploratoria CNGMD hasta 2024

Plan fechado el 9 de septiembre de 2026, escrito después de auditar las fuentes y antes de estimar estos resultados nuevos. No es un prerregistro externo; ya conocemos los análisis anteriores del proyecto. No seleccionaremos variables, ventanas ni municipios por significancia.

## Pregunta y población

¿Cambió el salto en recursos y capacidades de seguridad municipal alrededor del umbral poblacional FORTASEG 2020 después de retirar el subsidio? El estimando primario es la diferencia de discontinuidades en resultados; interpretarla como retiro del paquete requiere estabilidad o una cota defendible para la evolución del salto bajo continuación. La asignación de 2020 es un paquete financiero y organizativo. La primera etapa de asignación no prueba por sí sola la exclusión temporal.

Universo: los 2,457 municipios del panel de reglas 2020. Score y denominador fijo: proyección histórica utilizada por esa regla (población de referencia 2019), sin reemplazarla por el Censo 2020 ni proyecciones revisadas. Los municipios nuevos no se fusionan automáticamente con municipios de origen. Se conservarán las exclusiones por falta de correspondencia en la auditoría.

## Familia de seis resultados

1. Log(1 + presupuesto ejercido de seguridad por habitante), pesos de 2020.
2. Presupuesto ejercido de seguridad por habitante, pesos de 2020.
3. Capítulo 1000 de seguridad por habitante, pesos de 2020 (remuneraciones y prestaciones; no sólo salario base).
4. Personal total adscrito a seguridad por 100 mil habitantes, incluyendo las categorías administrativas de los censos.
5. Personal con CUP vigente por 100 mil habitantes.
6. Personas que concluyeron acciones formativas por 100 mil habitantes. El total solicitado por los tres cuestionarios cuenta una vez a cada persona; no equivale al número de participaciones por tema ni mide calidad de formación.

El presupuesto incluye aportaciones recibidas de otras fuentes; no mide exclusivamente recursos propios ni sustitución fiscal. No se incluye vehículos en esta familia por cambios en el universo de vehículos en funcionamiento. Los montos se deflactan por el INPC anual; las tasas usan población fija. No se utilizan cocientes divididos por personal contemporáneo como resultados primarios.

## Periodos y estimación

Presupuesto y nómina: promedio 2021–2024 menos promedio 2019–2020; observación completa en los seis años. Personal, CUP y formación: promedio de las observaciones 2022 y 2024 menos 2020; observación completa en las tres olas. Son calendarios diferentes, explícitos en tablas. Para log presupuesto se promedian logaritmos anuales. No se interpolan capacidades en años impares.

Referencia: RD local lineal, corrección cuadrática de sesgo, núcleo triangular, h=30 mil y b=45 mil, inferencia robusta de rdrobust con residuos de vecinos cercanos y agrupación estatal. No hay ponderación poblacional. Se reportan coeficiente convencional y corregido, IC95%, p y Holm en la familia de seis. La familia no incluye sólo resultados favorables.

Sensibilidad predefinida: h=20/b=30 y h=50/b=75 mil, referencia sin agrupación, y periodos temprano/tardío calculados en la misma muestra balanceada del resultado primario. Temprano: 2021–2022 o 2022, tardío: 2023–2024 o 2024, siempre menos el mismo periodo previo. El ancho de 50 mil y su ancho de corrección alcanzan otras reglas y se interpretan con cautela. Holm separado por especificación y también conjunto sobre todas las 36 estimaciones posteriores (seis resultados por seis especificaciones).

Diagnósticos: primera etapa en cada muestra exacta; discontinuidad de disponibilidad completa en el universo; resultados previos 2020−2019 para los tres resultados monetarios en la misma muestra completa. Los datos anteriores, si se validan comparables, se documentarán como extensión separada; no se sustituyen a posteriori estos contrastes. No se estima una división fuzzy nueva de cada mecanismo: el resultado primario es el cambio del salto en el umbral.

## Calidad y faltantes

Se preservan los tokens publicados NA (no aplica), NSS, ND, NP y blancos en los microdatos crudos. Presupuesto total NA sigue faltante. Capítulos NA y categorías de personal NA representan cero estructural conforme al constructor existente; se conservan sus estados, y no se convierten NSS/ND/NP en cero. Para formación se usa el filtro de existencia (no explícito implica cero; sí sin conteo implica faltante). El CUP directo NA se mantiene como cero estructural conforme a los censos anteriores, con diagnóstico explícito de disponibilidad/aplicabilidad.

Se conservan montos extremos publicados y se marcan inconsistencias contables; no se corrigen escalas ni se winsorizan por intuición. La auditoría previa identificó Tepic (18017) y una inconsistencia en 14109; se verifica si entran en h o b y se advierte su alcance. No se excluyen municipios para mejorar ajuste o significancia. Se comprobarán llaves, joins, años, suma de capítulos y fuentes contra diccionarios.

## Interpretación

Esta extensión mejora medición y seguimiento, no hace que los datos censales sean automáticamente comparables ni que selección por disponibilidad sea ignorable. Los IC amplios y los nulos se reportan. Cualquier resultado nominal debe evaluarse junto con multiplicidad, soporte, preperiodos y disponibilidad. El objetivo es distinguir pérdida de financiación/capacidad, compensación o evidencia insuficiente; no imponer una historia de deterioro.
