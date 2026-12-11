# Búsqueda pública de archivos de elegibilidad y asignación FORTASEG

Fecha de verificación: 9 de septiembre de 2026. Se revisaron rutas institucionales SESNSP de 2016–2020, los diez enlaces de convenios/anexos transcritos de la página 14 de ambos oficios de transparencia, el catálogo histórico de evaluaciones PAE y las búsquedas por nombres de bases y fórmulas. El alcance es una búsqueda dirigida con registro de acceso; no una prueba de inexistencia de archivos en internet o en los archivos administrativos.

**Resultado:** se recuperaron seis documentos PDF oficiales únicos nuevos para el repositorio, mediante ocho descargas —dos son copias idénticas entre sí—. No se recuperó un nuevo Excel con el universo municipal y el índice completo de elegibilidad. Por tanto, estos hallazgos permiten precisar la ruta documental, pero todavía no habilitan una nueva estimación del RDD por índice. No se modificaron datos analíticos, estimaciones ni tratamiento.

## Evidencia histórica nueva y utilidad

El [informe de factibilidad del PAE 2018](https://www.gob.mx/cms/uploads/attachment/file/708927/Analisis_factiblidad_U007_190919_smi.pdf) declara haber revisado Excel completos de 2016–2018 para 2,458 municipios (p. 52), incluidos componentes, puntajes, corte, beneficiarios y recursos ministrados (p. 61). Su bibliografía identifica las bases de elegibilidad, distribución y sustitutos de 2018 (p. 70); identifica a DGP como área de seguimiento (p. 77). Son afirmaciones del evaluador sobre archivos históricos que este proyecto aún no ha recibido. El PDF no incorpora los microdatos ni adjuntos: `pdfdetach -list` reporta cero. Tiene 77 páginas físicas aunque el pie emplea un total de 90; aquí se citan páginas físicas, verificadas por extracción y, en 52/70, visualmente. La cifra municipal histórica exige reconciliación geográfica con las 2,457 unidades actuales antes de unir futuras bases.

La [evaluación de procesos de 2017](https://www.gob.mx/cms/uploads/attachment/file/708905/Informe_Evaluacion_de_Procesos_del_Pp_U007.pdf), pp. 49 y 68–69, atribuye a la DGP la elaboración de las fórmulas y menciona CONAPO, RNPSP y PIB municipal del IIEc-UNAM entre sus insumos. Esto respalda buscar también en el expediente de Planeación y de seguimiento de evaluaciones, además de DGVS. No demuestra que tales insumos sigan disponibles, ni que los índices reconstruidos con fuentes actuales coincidan con los originales.

Las seis piezas únicas recuperadas son: informe de factibilidad PAE 2018, posición institucional, ficha FARE anexo 4, términos de referencia, evaluación de procesos 2017 y evaluación de diseño 2016. Se localizaron en el [catálogo oficial de evaluaciones PAE](https://www.gob.mx/sesnsp/documentos/evaluaciones-derivadas-del-programa-anual-de-evaluacion-pae-296684). Las referencias, rutas, contenido binario y hashes están en el inventario; las páginas y sus implicaciones se consignan en `rd_online_assignment_evidence_2026_09_09.csv`.

## Acceso observado y distinción entre archivos

| Ruta | Verificación actual | Alcance para la investigación |
|---|---|---|
| Libro `Base_de_datos_informe_FORTASEG_2017.xls` | El servidor histórico no resolvió DNS; ya hay copias locales en `round3_wayback` y `round4_exhaustive_search`. No se pudo comparar la copia remota hoy. | El inventario local de hojas registra un `Concentrado` de dos filas y hojas de evaluación/metas. No constituye el índice completo de 2,458 municipios. |
| Libro `bd_informe_fortaseg2018.xls` | El servidor enlazado históricamente no resolvió DNS. | El nombre corresponde a informes de evaluación. No se debe identificar con la base de elegibilidad citada en el PAE por compartir año. |
| Base de datos 2019 enlazada por SESNSP a Drive | Se verificó el enlace en la página oficial. El navegador muestra acceso denegado y necesidad de permiso; no se envió solicitud. | La etiqueta oficial corresponde a metas y avances de programas. No se conoce el archivo actual ni puede afirmarse que contenga índices de elegibilidad. |
| Anexo A de cifras detalladas 2020 | El intento actual devolvió HTML de validación, pese a HTTP 200. El XLSX real ya existe en `round2_main_page_attachments`. | Cifras de programas y ejecución: no son un índice de elegibilidad ni acreditan por sí solas ingreso efectivo de recursos al municipio. |
| Capacitación de fórmula 2017 | PDF descargable, idéntico por SHA256 al archivo local `round2_gobmx_attachments/188139__2._Capacitaci_n_FORTASEG_F_rmula_Elegibilidad.pdf`. | Material ya cubierto; no se duplicó el binario. |
| Diez enlaces de convenios/anexos de los oficios | Las solicitudes HTTP devolvieron páginas de validación. El catálogo de anexos 2020 sí se abrió en navegador y mostró 32 entidades. | El contenido se refiere a convenios y metas de seleccionados; no aporta por ese alcance el universo de no seleccionados. No se descargaron indiscriminadamente todos los convenios municipales. |

El enlace literal de anexos 2017 de los oficios termina en `fortaseg2017?idiom=es`: en navegador muestra página no encontrada. La [variante publicada con guion](https://www.gob.mx/sesnsp/documentos/anexos-de-los-convenios-del-programa-de-fortalecimiento-para-la-seguridad-fortaseg-2017?idiom=es), también presente en la copia HTML local, abre correctamente. Se conserva el enlace literal y se registra la corrección por separado. No se interpreta la errata como ausencia de anexos.

El estado HTTP, el tipo real del cuerpo y el acceso por navegador se registran por separado. Un HTTP 200 con HTML de validación no se contó como PDF/XLSX, ni como demostración de que el documento público no exista. Las rutas DOF de los oficios se cubren en la auditoría institucional paralela y no se duplicaron aquí.

## Siguiente paso concreto

Buscar o consultar el expediente histórico de DGP relativo al seguimiento de las evaluaciones de 2016–2018, incluyendo las versiones entregadas al evaluador, libros de elegibilidad y distribución, sustitutos, diccionarios, fórmulas y fechas de corte. La tabla de evidencia adjunta sirve para identificar los objetos documentales y páginas de respaldo. Es una recomendación de consulta; no se presentó una nueva solicitud ni se contactó a terceros.

Si se recuperan esas bases, antes de estimar se debe verificar universo y claves, versiones de los insumos, score y orden completos, punto de corte, reglas de sustitución y correspondencia con la asignación publicada. Aun con un índice histórico completo, identificar el efecto de la retirada en 2021 exigiría justificar por qué ese índice predice la exposición de 2020 y descartar discontinuidades previas o políticas concurrentes. No se solicita un ranking único de 2020, cuya regla opera por conjuntos.

## Trazabilidad y validación

- Inventario: `Datos/metadata/rd_online_assignment_search_2026_09_09.csv`, 32 URLs únicas, con origen, fecha UTC, HTTP, contenido, SHA256, duplicados, acceso por navegador y potencial RD.
- Evidencia por página: `Datos/metadata/rd_online_assignment_evidence_2026_09_09.csv`, cinco entradas.
- Descargas: `Datos/raw/fortaseg/rd_research_2026_09_09/assignments/`. Los `.txt` son extracciones auxiliares de los PDF; los `.html` preservan las respuestas de validación y no son datos.
- Se compararon tamaños y SHA256 con archivos previos en `Datos/raw/fortaseg`, excluyendo la carpeta de esta investigación. Las dos copias idénticas dentro de la búsqueda se conservaron y etiquetaron explícitamente.
- Se verificaron existencia y SHA256 de cada cuerpo guardado, unicidad de URLs y seis hashes PDF nuevos distintos. Los scripts de captura son `tmp/auditorias/rd/rd_assignment_fetch.py`, `tmp/auditorias/rd/rd_assignment_fetch_modern.py` y `tmp/auditorias/rd/rd_assignment_fetch_oficios.py`; las verificaciones de navegador están documentadas en el CSV y no se infieren de esos scripts.
