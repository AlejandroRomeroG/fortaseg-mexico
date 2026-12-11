# Revisión del OneDrive compartido — 12 de noviembre de 2026

La revisión recuperó y verificó tres paquetes nuevos, por un total de 24.862.118 bytes (24,9 MB). Las otras carpetas y descargas siguen pendientes: las acciones del navegador no produjeron archivos locales verificables y la consulta pública de OneDrive devolvió dos veces HTTP 503 (`RequestQueueFull for Global API Queue`). No se da por terminada la revisión completa del espacio compartido.

## Archivos conservados

Los paquetes están en `Datos/raw/coauthor_2026_11_12/`:

- `rnpdno/4aymz-osfstorage-archive.zip`: cuatro Parquet crudos, cuatro CSV procesados, README y reporte de calidad del paquete RNPDNO 2015–2025 que el coautor archivó en `Datos/Escobar_sanchez_reyes/`.
- `inegi/envipe/2026/conjunto_de_datos_envipe_2026_csv.zip`: seis tablas principales, seis diccionarios, catálogos y metadatos ENVIPE 2026. La victimización anual refiere a 2025; otras preguntas tienen referencias de 2026.
- `inegi/ensu/ensu2026_cuest_principal.zip`: cuestionarios ENSU de los trimestres 1–3 de 2026. Este archivo contiene documentación, no microdatos de encuesta.

Los tres ZIP pasaron comprobación CRC, tamaño y SHA-256. `Datos/raw/coauthor_2026_11_12/download_manifest.json` registra las firmas, carpetas de procedencia y fecha de recuperación. `download_moves.json` registra su traslado desde Descargas: no quedaron allí copias de estos tres paquetes.

## Utilidad y alcance

RNPDNO ofrece una fuente complementaria de desapariciones por municipio, mes y sexo, con años anteriores y posteriores al retiro de FORTASEG. El archivo debe distinguirse de una medición de homicidios y de un panel municipal completo. La evaluación específica y sus comprobaciones están en `rnpdno_assessment.md` y `rnpdno_audit.json`.

El README del paquete RNPDNO enlaza [OSF 4aymz](https://osf.io/4aymz/overview) y el [repositorio del scraper](https://github.com/marco-escobar/rnpdno-scraper). El paquete se recuperó de OneDrive; no se certificó igualdad de SHA-256 contra una descarga directa del OSF. La lectura del código de terceros no implica su ejecución.

ENVIPE puede ampliar la medición de victimización, denuncia y percepción o desempeño de autoridades. Su referencia anual no equivale automáticamente al año de la encuesta. Los metadatos internos declaran representatividad nacional y estatal; tener una columna municipal no acredita representatividad de cada municipio. El alcance de las comprobaciones está en `envipe2026_assessment.md` y `envipe2026_audit.json`.

Los datos recuperados se archivaron como fuentes. No se incorporaron a `Datos/model_inputs/`, no se modificaron estimaciones anteriores y no se reestimaron efectos causales.

## Inventario y pendientes

`remote_inventory.csv` y su versión JSON distinguen archivos verificados, coincidencias locales por nombre/tamaño y elementos pendientes. Las fechas son las de modificación visibles en OneDrive; no demuestran cuándo se cargó por primera vez cada archivo.

Se observaron nuevas carpetas con fecha 5 de noviembre: `Escobar_sanchez_reyes`, `INEGI`, `RPNDO` y `SESNP`. Dentro de INEGI aparecen ENSU, ENVIPE y `Estadistica defunciones`. Quedan pendientes:

1. Recuperar y verificar ENVIPE 2011–2025 y los dos cuestionarios sueltos de ENVIPE 2026. Aunque se accionaron algunos controles de descarga, esos archivos no quedaron disponibles localmente y no figuran como descargados.
2. Revisar los 16 elementos de `Estadistica defunciones` frente a los ZIP oficiales 2012–2024 ya conservados en `Datos/raw/inegi_mortality/edr_by_year/`.
3. Recuperar `RPNDO/personas-desaparecidas-_ano_1952-2026.xls` (9,23 KB visibles) y determinar su grano y fecha de corte.
4. Revisar los dos elementos de `SESNP` frente a la incidencia delictiva municipal ya archivada hasta diciembre de 2025.
5. Completar la comparación recursiva de UCDP/Lee/Votar entre Balas, gráficas y MPSA. Las carpetas no muestran cambios al nivel observado, pero eso no certifica igualdad de todos sus archivos.

Los dos paneles FORTASEG y `fortaseg-municipios-anios.html` visibles en la carpeta remota coinciden en nombre y tamaño redondeado con nuestras exportaciones de `output/coauthor_2026_10_26/`. No se descargaron copias adicionales ni se certificó su hash remoto.

## Acceso y validación

La alternativa de acceso público por API se probó sin cookies ni credenciales. La URL de navegación de OneDrive produjo un error de formato (HTTP 400); al usar el enlace de uso compartido original incluido en ella, dos intentos devolvieron HTTP 503. `onedrive_public_api_status.json` conserva el último estado. No se modificaron permisos ni se enviaron archivos o mensajes al coautor.

Se conservaron los 41 archivos del manifiesto OneDrive de octubre, cuyas firmas se verificaron durante esta revisión. Los controles de integridad de los nuevos paquetes y las auditorías específicas no sustituyen la validación del diseño causal ni certifican las descargas pendientes.
