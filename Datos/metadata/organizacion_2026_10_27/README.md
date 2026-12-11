# Organización del proyecto y Descargas — 2026-10-27

Se reubicaron 491 archivos y se enviaron 40 duplicados exactos a la Papelera, por un total de 715.831.280 bytes (715,8 MB). Dentro de ese total, 20 archivos y 703.813.878 bytes correspondían a Descargas. Los duplicados se comprobaron con SHA-256 contra una copia conservada; no se vació la Papelera.

## Estructura resultante

- Descargas contiene el proyecto en su ubicación habitual y `Documentos/`, con los dos PDF que no tenían una copia equivalente entre los archivos revisados.
- La raíz del proyecto conserva código, datos, manuscrito, literatura, resultados, bibliotecas y área auxiliar.
- `tmp/` agrupa logs, auditorías, documentos, textos extraídos y exploraciones. Las carpetas que utilizan los scripts como dependencias conservan sus rutas.
- `LaTeX/` conserva fuentes, bibliografía, tablas y figuras. Los auxiliares anteriores del compilador están en `tmp/documentos/latex_raiz/`; se conservó `main.bbl`.
- Los dos oficios originales del SESNSP están en `Datos/raw/fortaseg/respuestas_secretariado_2026_07_29/`, con contenido idéntico.
- Se actualizaron referencias documentales y rutas de seis scripts auxiliares archivados. No cambió el código productivo ni el contenido de los datos o estimaciones.

Se conservaron las fuentes crudas, versiones de resultados y pares CSV/Parquet necesarios para las interfaces del proyecto. Los logs de ejecuciones distintas también se conservaron, aunque algunos tengan contenido idéntico.

## Trazabilidad y recuperación

- `movimientos.csv`: origen, destino, copia canónica, tamaño y SHA-256 de cada archivo reubicado o retirado; también registra los textos actualizados y su respaldo anterior.
- `rutas.json`: traducción de las rutas anteriores dentro del proyecto a las actuales.
- `operaciones.jsonl`: registro de las operaciones realizadas.
- `integridad_antes.json`: SHA-256 de 7.201 archivos de código, datos, manuscrito, literatura, oficios y resultados antes de la reorganización.
- `validacion_integridad.json`: resultado de la comparación posterior.
- `validacion_rutas_sintaxis.json`: comprobaciones de sintaxis, rutas y dependencias.
- `resumen.json`: conteos y ubicación de los archivos retirados.

Los duplicados retirados y los respaldos de textos están en `/Users/ale_romero/.Trash/Organizacion_FORTASEG_2026-10-27/`. Para recuperar un archivo, consultar su destino en `movimientos.csv` y devolverlo a su ruta de origen si ésta está libre. Los archivos movidos dentro del proyecto se recuperan invirtiendo origen y destino. Los textos editados tienen una columna `backup` con su versión anterior. No sobrescribir archivos nuevos al revertir movimientos.

Los manifiestos históricos generados por los análisis no se reescribieron: conservan la evidencia de su ejecución original. Para resolver una ruta antigua, aplicar primero la coincidencia más larga de `rutas.json`.

## Validación

La comparación SHA-256 verificó los 7.201 archivos del inventario anterior, incluyendo 1.742 archivos crudos y 91 archivos de código productivo sin cambios. También comprobó los 491 archivos reubicados, los 40 duplicados retirados y los textos editados contra sus respaldos y hashes registrados.

Se analizaron sintácticamente 83 scripts R y 18 scripts Python, se comprobó la carga de las dependencias R principales y se resolvieron 35 inclusiones y 18 referencias a figuras LaTeX. No se reestimaron modelos ni se regeneraron tablas o figuras: esta tarea reorganizó archivos y referencias de ubicación.
