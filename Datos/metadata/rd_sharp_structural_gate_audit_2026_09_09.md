# Auditoría institucional del subuniverso sharp estructural 2020

El filtro suficiente propuesto produce concordancia perfecta con la asignación observada en las seis variantes fijadas, pero **no habilita todavía un diseño sharp causal para la desaparición de 2021**. Ninguna variante alcanza el soporte local fijado antes del contraste; además, la incidencia empleada es una revisión de diciembre2025 y no el archivo CNI con el que se aplicó la regla. Se detuvo el gate sin estimar outcomes ni pruebas de densidad con soporte insuficiente.

Código: `Codigo/04_analysis/61_rd_sharp_structural_gate.R`. Plan y enmienda de calidad anteriores al contraste: `Datos/metadata/rd_sharp_structural_gate_plan_2026_09_09.md`. Reporte numérico generado: `Datos/metadata/rd_sharp_structural_gate_2026_09_09.md`. Tablas CSV/Parquet: `Datos/processed/diagnostics/rd_sharp_structural_gate_2026_09_09_*`.

## Por qué la selección puede eliminar rutas alternativas sin RNPSP

El [DOF del23 de enero2020, Anexo01 y notas3,8 y9](https://sidof.segob.gob.mx/notas/docFuente/5584605) establece una unión de conjuntos. El respaldo local inmutable es `Datos/raw/fortaseg/rd_research_2026_09_09/dof_rules/20260909T182851Z/2020_5584605_sidof_docFuente.extracted.txt`, líneas518–527 y3308–3316. `Codigo/02_clean/24_fortaseg_eligibility_reconstruction.R`, líneas368–389, inventaría estas rutas pero no computa los componentes faltantes.

| Ruta2020 | Requisito que el filtro hace fallar | Información que ya no se necesitaría para descartar esa ruta |
|---|---|---|
| MPIDC, desempeño | Disminución porcentual **no mayor** al promedio nacional aplicado; la regla exige que los cuatro indicadores superen sus respectivas medias | RNPSP, policías destacamentados, CUP y confianza |
| MPTID, turismo | Incidencia propia menor a la media en ambos periodos; la ruta exige incidencia al menos igual a la media en ambos | Padrón SECTUR |
| MPFID, frontera | Incidencia propia menor a la media en ambos periodos; el cuerpo no precisa de nuevo un único periodo | Frontera/franja de20km |
| MPCPG, conurbación y proximidad | Incidencia propia menor a la media reciente, condición necesaria de la nota8, además de la alta incidencia del vecino | SUN2018 y matriz de colindancias |
| MCAP, capital | No ser municipio sede de capital estatal; se excluyen también todas las alcaldías CDMX por una regla geográfica simétrica y conservadora | Padrón de capitalidad aplicado por SESNSP, una vez corroborada la clasificación geográfica |

Por tanto, dentro de un subuniverso `S` que satisficiera esas condiciones con los datos **efectivamente empleados por SESNSP**, la única ruta restante sería población2019≥100mil. La conclusión lógica no necesita conocer cuál de las otras condiciones incumplen los municipios; sí necesita verificar correctamente al menos una condición necesaria por ruta. El filtro no se construye eliminando receptores bajo el corte ni descartando discrepancias tras ver la asignación.

La capitalidad usa nombres del [INEGI, Anuario estadístico y geográfico por entidad federativa2016, cuadro1.10](https://internet.contenidos.inegi.org.mx/contenidos/Productos/prod_serv/contenidos/espanol/bvinegi/productos/nueva_estruc/AEGPEF_2016/702825087357.pdf) y claves del catálogo geográfico disponible localmente. Se documentan31 municipios sede más16 alcaldías. Chetumal se mapea a Othón P. Blanco23004; Villahermosa a Centro27004. Se verificaron las47 claves contra el crosswalk, sin consultar recepción para construirlas. La tabla INEGI se verificó mediante su texto indexado; la descarga directa del PDF devolvió502 durante esta consulta.

## Qué insumos son auténticos y cuáles siguen siendo aproximaciones

La población es la serie CONAPO2015–2030 difundida en2019 y recuperada previamente en el proyecto; el año de referencia es2019. Sus2457 claves y valores coinciden con la reconstrucción de asignación2020. Se usa como variable de asignación `X=population2019−100000`, con clasificación jurídica `X≥0`. Esto preserva el vintage poblacional; no convierte una revisión demográfica en aleatoria.

La nota3 del DOF precisa **octubre2017–septiembre2018** y **octubre2018–septiembre2019**. Enumera extorsión, homicidio doloso, feminicidio y robos con/sin violencia a casa, negocio, transeúntes, transportistas, vehículos e instituciones bancarias. El script mapea literalmente estos conceptos a27 rubros hoja de los98 existentes en el CSV de metodología nueva, incluyendo ambas modalidades de transeúnte y las seis modalidades de vehículo automotor. Se excluyen homicidio culposo, secuestro, autopartes y robos en transporte. La tabla completa permite auditar esta correspondencia; todavía no equivale a una certificación de la canasta agregada por CNI.

Se inspeccionó el crudo local `Datos/raw/sesnsp_crime/IDM_NM_dic25_incidencia_delictiva_municipal.csv`. No se heredó la conversión de faltantes a ceros del limpiador04. El archivo registra dos negativos en2017–2019: Jonuta27011, mayo2018, robo de coche sin violencia=-1; e Iztacalco09006, septiembre2017, otros delitos contra libertad personal=-1. Sólo el primero cae en los periodos de regla. El gate inicial se detuvo antes de la selección; se fijó una enmienda de calidad para conservar las filas y declarar inválido todo periodo con un mes negativo, sin corregirlo. Jonuta queda fuera de las referencias y candidaturas.

El extracto contiene2463 claves municipales válidas en los periodos analizados. Cinco nuevas claves de Chiapas07120–07124 tienen sólo nueve meses del primer periodo; Puerto Morelos23011 tiene ambos periodos completos pero no pertenece al universo poblacional histórico. El universo crudo completo y válido suma2457 municipios; el histórico completo,2456. El tamaño2457 del primero no significa que coincida con las2457 claves CONAPO.

La regla publicada no entrega en el texto el vector completo aplicado ni una definición algebraica inequívoca del promedio nacional de disminución. Se fijaron dos universos nacionales y tres convenciones de referencia, conservando todas: descenso de la suma nacional, media simple de descensos municipales con denominador inicial positivo, e intersección conservadora de ambas. El descenso municipal se aproxima por `100*(Cpre−Crecent)/Cpre`; con denominador cero queda indefinido. No se supone que esta sea necesariamente la convención administrativa usada, ni se asegura que ésta utilizara conteos sin otra transformación.

La ambigüedad es material: la referencia agregada indica descenso cercano a2.37%, mientras la media simple de descensos municipales es aproximadamente−25.37%. No son medidas intercambiables. Las dos referencias nacionales producen aquí los mismos conjuntos seleccionados, y la intersección coincide con la media municipal; las seis variantes representan dos conjuntos distintos, no seis evidencias independientes.

Una comprobación documental adicional tampoco certifica el vintage: la desviación estándar reciente reconstruida es1126.34/1126.57 delitos, frente a1043 publicado en la nota8 del DOF. La diferencia puede provenir de revisión, canasta, universo o convención; no prueba por sí sola cuál es el problema ni autoriza cambiar categorías hasta acercarse a1043. No se calibró la canasta con ese objetivo.

La búsqueda complementaria encontró un catálogo cosechado en Datamx con referencia al recurso original `https://datosabiertos.segob.gob.mx/DatosAbiertos/SESNSP/IDM_NM`: su página de metadatos sitúa la actualización en30octubre2018, y el enlace gubernamental devolvió502. No se recuperó un archivo CNI de septiembre2019 por esa vía. Fuente de rastreo: `https://datamx.io/es/dataset/secretariado-ejecutivo-del-sistema-nacional-de-seguridad-publica/resource/741dd72b-5487-49f5-86f1-aa3c1f87b4a9`. Este catálogo es una pista archivística, no fuente sustitutiva de valores ni prueba de inexistencia del vintage original.

## Resultado del gate y límites de interpretación

Las variantes de descenso agregado seleccionan457 municipios nacionales; las otras,262. **Cero discrepancias de asignación** en cada muestra completa: todos los seleccionados bajo100mil carecen de asignación y todos los seleccionados encima la tienen. Este resultado útil fortalece la plausibilidad lógica del filtro suficiente y queda separado de la evaluación de soporte y validez.

El soporte es decisivo. Con descenso agregado, los conteos izquierda/derecha son18/10 en±20mil,29/13 en±30mil y83/15 en±50mil. Con media municipal/intersección son9/2,14/3 y35/4. Ninguna ventana alcanza20 municipios por lado; en la especificación conservadora el municipio derecho más cercano está17,537 habitantes encima del corte. No hay base para tratar como vecindad densa ese vacío. El piso20 por lado era una decisión operacional anterior a los resultados, no un teorema ni un cálculo formal de potencia.

El filtro de meses con cero delitos totales es conservador: no afirma que cada cero sea falta de reporte. La tabla de atrición local muestra que **no elimina candidatos adicionales en±30mil**. La escasez local no se resuelve relajando esa comprobación. Los empates de población se conservan y se cuentan scores únicos; un empate no es un duplicado municipal.

Conforme al plan, las12 filas de densidad (seis variantes por dos especificaciones) se conservan con estado `not_run_insufficient_support` y valores p faltantes. No se transforma la ausencia de prueba en validación de continuidad. No se estimó ningún outcome posterior ni se ajustaron reglas para producir efectos significativos.

Finalmente, `S` usa incidencia2017–2019, anterior a asignación2020 pero posterior a programas y asignaciones FORTASEG previas. Condicionar en ella puede seleccionar por un resultado de tratamientos anteriores. Aun con vintage exacto y soporte mayor, habría que defender continuidad conjunta de composición e historia de tratamiento dentro de `S`; llamarlo pretratamiento2020 no resuelve ese problema. Un RD posterior identifica una comparación local asociada a la historia de elegibilidad2020 bajo supuestos adicionales, y no automáticamente el efecto de abolir FORTASEG en2021. Para este último estimando siguen siendo necesarios una discontinuidad contrafactual bajo continuación, tratamiento de persistencia y una justificación temporal, como se explica en `rd_identification_referee_2026_09_09.md`.

## Reproducibilidad

Ejecución: `Rscript Codigo/04_analysis/61_rd_sharp_structural_gate.R`. El script verifica unicidad de claves y rubros, los98/27 rubros del catálogo, meses, faltantes, negativos, cardinalidad de cruces,2457 municipios CONAPO,286 receptores, equivalencia entre monto positivo y recepción, correspondencia exacta del vintage poblacional y dimensiones de las tablas. La pertenencia a cada variante se escribe antes de leer asignación. Las fuentes locales quedan inventariadas con SHA256. El reporte cuantitativo y todas las tablas se regeneran; esta nota interpreta las reglas y sus límites.

Dos ejecuciones finales completas produjeron los35 archivos generados idénticos por SHA256, sin advertencias ni errores en los logs finales. Una comprobación independiente en Python reconstruyó las72 celdas de soporte, verificó claves, clasificación de asignación, las12 omisiones justificadas de densidad y la atrición local por meses en cero. Evidencia y versiones: `Datos/metadata/rd_sharp_structural_gate_validation_2026_09_09.json`.
