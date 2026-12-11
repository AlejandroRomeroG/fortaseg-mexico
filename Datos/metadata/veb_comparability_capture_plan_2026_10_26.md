# FORTASEG y VEB: comparabilidad y captura

Fecha local: 26 de octubre de 2026. Extensión exploratoria solicitada después de conocer los resultados de la muestra original; no es un prerregistro. Las reglas de selección se fijan con covariables antes de estimar los nuevos resultados. No se elige muestra, ventana o resultado por significancia.

## Comparación y estimando

Se conserva la comparación de asignados FORTASEG en 2020 con municipios nunca asignados en 2016–2020, fuera de CDMX y con exposición fiscal y covariables 2015 observadas. Los beneficiarios anteriores sin asignación2020 no se convierten en controles. La exposición sigue siendo asignación2020/ingreso previo a COVID; no acredita ministración ni gasto.

Se estiman cambios en eventos registrados por municipio-año. Una interpretación causal requeriría que, si el programa hubiera continuado, los cambios contrafactuales de los beneficiarios y controles fueran comparables, sin anticipación diferencial, interferencia relevante ni cambios diferenciales de medición. El efecto diferencial en los beneficiarios retenidos no es el efecto nacional total de la abolición.

## Reglas de muestra, fijadas sin resultados posteriores

Covariables: log población2015, marginación2015 y log(1+ingreso real por habitante2015), con las definiciones ya utilizadas. Se guardan tres muestras:

1. `original`: los1970 municipios de la estimación anterior (258asignados y1712controles), como referencia.
2. `marginal_support`: intersección de los rangos observados de cada una de las tres covariables entre tratados y controles; se exige pertenencia simultánea. El diagnóstico previo al ajuste arroja36asignados y86controles. Es sensibilidad de soporte, no garantía de balance.
3. `matched_state`, principal: sobre el soporte anterior, emparejamiento1:1 sin reemplazo, estado exacto y razón entre poblaciones no mayor de1.25. Se maximiza el número de pares sujeto a diferencias medias estandarizadas absolutas≤0.10 en las tres covariables, con denominadores SD pooled fijos calculados en el soporte común. Condicionado al máximo número de pares, se minimiza la distancia de Mahalanobis. El algoritmo es determinista y guarda aristas admisibles, solución, pares, balances y exclusiones. El diagnóstico de factibilidad da17pares en9estados. No se relajan reglas por los resultados. Los umbrales son decisiones de diseño, no pruebas de intercambiabilidad.

El alcance de la comparación principal se restringe a municipios de menor población con pares disponibles. Si falta variación o soporte para alguna especificación, se registra el fallo; no se altera la muestra para hacerla estimable.

## Ventanas y familias de modelos

Ventana principal2018–2024: previo2018–2020; posterior2021–2024. 2017,2025 y2026 quedan fuera de esta extensión.

Para los cuatro resultados anteriores (ataques principales a alcaldes, asesinatos principales de alcaldes, todo el registro, ataques a alcaldes en cualquier categoría) se repiten las cuatro especificaciones de Wooldridge, CGBS/CCK, DiD binario y PPML en `marginal_support` y `matched_state`. Se conserva la referencia original. El RD anterior conserva su muestra y especificación: aplicar el matching al RD cambiaría su diseño y no forma parte de esta extensión.

Para `all_political_events`, en muestras `original` y `matched_state`, se repiten las referencias Wooldridge de pendientes heterogéneas y el agregado CGBS, además del resto de especificaciones disponibles, con el mismo previo y dos posteriores separados: sólo2021 y2022–2024. La comparación temporal evalúa si el aumento coincide con las transiciones documentadas; no identifica por sí sola un efecto de captura. Una muestra sólo desde2022 no contiene un periodo previo a la retirada.

Sensibilidades de composición fijadas antes de estimar: `registry_lethal` (evento con al menos una etiqueta Asesinato o Ataque armado) y `registry_severe` (las anteriores o Atentado), sujeto a confirmar en la metodología que Ataque armado incluye muertes. Se cuentan IDs de evento únicos y se conservan etiquetas múltiples. Se estiman las dos referencias en2018–2024, en muestras original y emparejada. No se reemplazan las definiciones previas de alcaldes.

## Inferencia y multiplicidad

Se mantienen FE municipio y estado-año, covariables2015 por año, centrado entre beneficiarios de cada muestra y pendientes heterogéneas según el script81. Contraste de referencia: promedio posterior menos promedio previo. Se guardan ajuste, matrices, medias/SD, pesos de contraste y toda colinealidad. Una especificación que no identifica todos sus términos no entrega un coeficiente alternativo por eliminación silenciosa.

Wooldridge/DiD: CRV1 estatal, t con G−1 grados de libertad, y p bootstrap restringido Webb con9999réplicas y semillas guardadas. Los IC t no se presentan como intervalos invertidos del bootstrap. Con9estados y17pares, precisión y aproximación inferencial son limitadas; no se denomina experimento al emparejamiento.

El agregado CGBS es exactamente la diferencia entre los cambios medios municipales de tratados y controles. Se reproduce CCK/IF municipal cuando sea estimable, y se añade inferencia estatal sobre ese mismo agregado usando la regresión delta~tratado, CRV1 y bootstrap Webb9999. Esta inferencia estatal será la referencia para comparar muestras; la curva CCK no aporta asignación exógena ni sustituye el soporte. Se guarda la igualdad de puntos y la diferencia de procedimientos de inferencia.

Para el registro amplio se informa adicionalmente el contraste directo2022–2024 menos2021, calculado con su covarianza conjunta en Wooldridge y con el agregado de cambios e inferencia estatal. Las cuatro pruebas (dos referencias×muestrasoriginal/emparejada) forman una familia diagnóstica Holm4 independiente: no son efectos causales de captura. Se calcula también el agregado amplio omitiendo cada estado por turno, como diagnóstico descriptivo de concentración; la muestra principal no cambia en función de ese diagnóstico. La inferencia se condiciona a los pares fijados y no vuelve a seleccionar municipios en cada réplica.

Holm: cuatro resultados dentro de cada bloque muestra/modelo/especificación/contraste; ocho referencias de la muestra emparejada principal (cuatro resultados×dos modelos);24referencias de tres muestras; seis referencias de la descomposición temporal emparejada (dos modelos×tres ventanas); ocho referencias de composición (dos definiciones×dosmodelos×dosmuestras). Cada familia se informa explícitamente y no se sustituye por la de menor ajuste. Fallos inferenciales permanecen NA y cuentan en el tamaño declarado de la familia. Se conserva toda la cuadrícula, advertencias y fallos.

## Auditoría de captura

Se revisa documentación y esquema, fechas de ocurrencia versus ingreso/publicación, claves, conflictos geográficos y granularidad evento-víctima. Se mantiene la exclusión de registros sin geografía válida o de IDs con geografía contradictoria y se deduplica por evento para cada resultado. Se inspeccionan volúmenes mensuales, composición, faltantes y perfiles de víctima por grupo y muestra. Las etiquetas de tipo pueden coexistir dentro de un evento; sus participaciones no tienen por qué sumar100%.

La metodología documenta reconstrucción retrospectiva desde2018 realizada en2022 y captura mensual desde2022; el buscador cambia de Twitter a Google desde marzo2023. El archivo recibido carece de fechas de ingreso/publicación, versiones y fuentes por caso. Por ello no permite estimar directamente probabilidades de captura ni separar con certeza una ruptura real de una de medición. Cero significa ausencia de evento coincidente registrado bajo un supuesto de cobertura.

## Validación y entrega

Los datos crudos, modelos originales, manuscrito y salidas anteriores se protegen mediante SHA256. Los scripts83–86 y una prueba nueva guardan selección, diagnósticos, ajustes, incertidumbre, familias de pruebas y tablas/figuras reproducibles en carpetas nuevas. Se verifican independientemente membresías y restricciones de matching, agregaciones crudas, cardinalidad de joins, soporte, contrastes, CRV1, multiplicidad y concordancia entre resultados y narrativa. Validar cálculo no valida identificación causal.
