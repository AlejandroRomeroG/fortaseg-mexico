# Área de trabajo auxiliar

Los archivos se agrupan por función:

- `logs/`: registros históricos de ejecución, separados por tema.
- `auditorias/`: scripts auxiliares, comprobaciones y sus archivos asociados. Se ejecutan desde la raíz del proyecto; el pipeline vigente está en `Codigo/`.
- `documentos/`: compilaciones anteriores, páginas renderizadas e inspecciones visuales. Los PDF finales están en `output/pdf/`.
- `fuentes/`: texto extraído de cuestionarios para consulta.
- `exploracion/`: gráficos exploratorios sueltos.

Algunas carpetas conservan su ubicación porque son dependencias activas:

- `lotta_code_review_2026_10_05/`: fuentes fijadas de LoTTA.
- `lotta_runtime_build_2026_10_05/`: JAGS y su entorno de compilación.
- `coauthor_2026_10_26/`: entorno Python del notebook y extractos documentales que utiliza la auditoría VEB.
- `fortaseg_simple_panels_2026_10_26/`, `veb_models_2026_10_26/` y `veb_comparability_2026_10_26/`: directorios utilizados por scripts o pruebas.
- `lotta_glm_sampler_probe_2026_10_05/`: diagnóstico citado por el generador de resultados.

Esta carpeta contiene dependencias además de temporales: no debe vaciarse en bloque. Las fuentes originales se archivan en `Datos/raw/`; los nuevos registros auxiliares deben guardarse en la subcarpeta correspondiente.

Los movimientos del 27 de octubre de 2026 están documentados en `Datos/metadata/organizacion_2026_10_27/`. Los manifiestos históricos generados conservan sus rutas originales; `rutas.json` permite localizar los archivos reubicados.
