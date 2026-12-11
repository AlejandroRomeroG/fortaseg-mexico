# Extensión exploratoria FORTASEG y Votar entre Balas

Fecha local: 26 de octubre de 2026. Fijado antes de estimar estos modelos, después de conocer las auditorías descriptivas. No es un prerregistro ni resuelve las amenazas de identificación del proyecto.

## Pregunta, ventana y medición

Examinar si los municipios con asignación FORTASEG en 2020 registran cambios distintos en violencia político-criminal tras su eliminación en 2021. Ventana principal: 2018–2024, con 2018–2020 previo y 2021–2024 posterior. Se excluyen 2017 y 2026. La cobertura de 2025 se presenta sólo por separado como descripción del extracto y sensibilidad binaria predefinida. No se recodifican sus meses como observaciones de 2026.

La unidad es municipio-año y el lugar es el municipio de ocurrencia del ataque, no necesariamente el municipio gobernado por la víctima. Se cuenta cada `id_evento` una vez por resultado y municipio-año. Se conservan aparte los registros sin municipio y el ID con municipios incompatibles. No se elige una localización arbitraria.

Resultados fijados: (1) eventos de asesinato o atentado con `cat_puesto1 == Alcalde(sa)`; (2) eventos de asesinato con esa misma categoría principal; (3) todos los eventos político-criminales del extracto; (4) asesinato o atentado con Alcalde(sa) en cualquiera de las tres categorías, como sensibilidad de definición. Los dos primeros preservan el filtro del coautor. Un evento puede contribuir a varios resultados; no se suman entre sí. La unidad de los cuatro es eventos registrados por municipio-año, sin dividir ataques a alcaldes por población.

La cuadrícula completa registra cero cuando no hay evento VEB coincidente dentro de la ventana, bajo el supuesto explícito de cobertura del registro. No equivale a ausencia verificada de violencia ni corrige el cambio de captura: reconstrucción retrospectiva para 2018–2021 y seguimiento mensual desde 2022. El documento metodológico suministrado describe 2018–2024; la extensión del CSV a 2025 no certifica retrospectivamente una captura homogénea.

## Exposición, muestras y covariables

Se reutiliza la pérdida potencial de asignación 2020 como porcentaje del ingreso municipal previo a COVID, construida en `fiscal_adjustment_panel.parquet`. Asignación no acredita ministración o ejercicio. Los beneficiarios anteriores sin asignación en 2020 se mantienen separados y no entran como nunca beneficiarios. CDMX se excluye porque sus alcaldías no son comparables en función policial municipal con el resto del país.

Para CGBS, Wooldridge y el contraste binario se fija una muestra común, independiente de violencia observada: asignados 2020 o nunca asignados, exposición finita, población 2015 positiva y las tres covariables 2015 completas. Son log población, marginación normalizada y log(1 + ingreso real por habitante). Se registrará toda exclusión. No se controlará por gasto, ingresos ni capacidades posteriores a la retirada.

El RD conserva municipios a ambos lados del umbral sin seleccionar por tratamiento ni por resultado. Usa el score histórico de la regla 2020 ya disponible y excluye CDMX; los beneficiarios anteriores pueden entrar. No se usa población revisada después de la asignación como score.

## Modelos e inferencia

1. Se adaptan las cuatro especificaciones de `69_wooldridge_heterogeneous_slopes_pilot.R`: intensidad condicional; márgenes extensivo e intensivo; pendientes heterogéneas; y tendencia lineal de cohorte. Efectos fijos de municipio y estado-año, ponderación municipal uniforme. Referencia: 2020. Las covariables se centran en los asignados de la muestra común y se escalan por su desviación estándar en toda la muestra. Se reportan años, promedio posterior versus 2020 y promedio posterior menos promedio previo. Especificación de referencia: pendientes heterogéneas, contraste posterior menos previo. Para la tendencia de cohorte sólo existe el contraste posterior versus 2020, condicionado a extrapolar dicha tendencia.
2. CGBS/CCK: las medias municipales 2018–2020 y 2021–2024 se colapsan en dos periodos, manteniendo exposición constante. `contdid::cont_did`, nivel, agregación por dosis, controles nunca asignados, selección CCK, 999 réplicas para la banda de la curva. No incluye covariables ni estado-año. Se concilia su agregado con la diferencia de cambios medios entre asignados y controles. Es distinto del contraste condicional de Wooldridge.
3. RD de retirada: diferencia de medias 2021–2022 menos 2019–2020, score histórico 2020 centrado en 100 mil, local lineal, kernel triangular, corrección cuadrática. Referencia h=30 mil y b=45 mil, RBC y NN como en `56_rd_withdrawal_2021.R`. Sensibilidades fijas: h=20 mil/b=30 mil, h=50 mil/b=75 mil, h=30 mil con clustering estatal, score 2019 con h=30 mil y placebo 2018–2019 frente a 2020. Sólo forma reducida, sin cociente Wald ni LATE atribuido a FORTASEG. Se documentan observaciones, estados y municipios con eventos por lado. Una ventana que contiene muy pocos municipios con eventos se identifica como evidencia de baja información.
4. Conteos: PPML con municipio y estado-año, interacción posterior por asignación activa y exposición centrada, con covariables predeterminadas por año. Se documentan separación, observaciones y municipios retirados por efectos fijos con cero eventos. Es una sensibilidad con su propio estimando. Se añade un DiD binario con municipio y estado-año, en 2018–2024 y, por separado, 2018–2025.

OLS: CRV1 por estado, convención `adj=FALSE`, `cluster.adj=TRUE`, `fixef.K=none`, t con G−1 grados de libertad. Para los dos contrastes resumen de Wooldridge y el DiD binario, p mediante bootstrap restringido por estado, Webb, B=9,999, semilla base 20261026 y desplazamientos guardados. Los intervalos entregados son t por estado; no se presentan como intervalos invertidos del bootstrap. Los diagnósticos de tendencias previas de Wooldridge usan el helper existente, 9,999 réplicas y guardan fallos de rango o de draws, sin reparar matrices ni eliminar restricciones. No rechazar no valida tendencias paralelas.

Se conservan todas las especificaciones, advertencias y fallos, sin sustituir estimaciones fallidas por cero o p=1. Se reporta Holm entre los cuatro resultados para cada bloque modelo/especificación/contraste y también entre las doce pruebas de referencia de CGBS, Wooldridge y RD. Los conteos escasos, la focalización de asignaciones, los ciclos electorales, el cambio de captura en 2022, el soporte fiscal y las políticas concurrentes mantienen la interpretación exploratoria.

## Trazabilidad

Scripts nuevos separados de los modelos anteriores. Se preservan las fuentes crudas y salidas previas mediante SHA256. Se guardan el panel agregado, auditoría de cobertura, diccionario, muestras, ajustes, covarianzas, resultados completos, pretests, advertencias, semillas y versiones. Las comprobaciones reproducen agregaciones e identidades y no certifican identificación causal.
