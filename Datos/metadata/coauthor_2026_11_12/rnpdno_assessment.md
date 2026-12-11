# RNPDNO: auditoría del snapshot recibido el 12 de noviembre de 2026

El paquete puede aportar un resultado complementario de desapariciones al proyecto FORTASEG. Su recepción no implica que ya sea un insumo causal validado. Se preserva el ZIP sin alterar las bases y estimaciones anteriores.

## Identidad y reproducción

Archivo: `Datos/raw/coauthor_2026_11_12/rnpdno/4aymz-osfstorage-archive.zip`. SHA256: `880cef58ebad6e17204d31fc8f02a35db65433f1e6902ddfeb0aa82984341ece`. Tamaño: 1,127,175 bytes.
La procedencia OSF consta en el README del paquete y coincide con el enlace del repositorio de código. No se cotejaron los bytes ni la versión del ZIP con el depósito OSF remoto: el acceso web devolvió HTTP 403. Las fechas de recepción, modificación o commit no equivalen a fecha de extracción del registro.

Ejecutar desde la raíz: `python3 Codigo/01_download/audit_rnpdno_snapshot_2026_11_12.py`. Sólo usa la biblioteca estándar, lee los cuatro CSV dentro del ZIP y el catálogo municipal local; escribe esta nota y `rnpdno_audit.json`. No ejecuta código descargado, no consulta la red y no modifica datos crudos.

## Grano y comprobaciones

La llave es municipio–año–mes–estatus, con hombres, mujeres y sexo indeterminado en columnas. Hay observaciones para los 132 meses de 2015–2025. Son tablas dispersas de conteos positivos; no un panel municipal balanceado.

| Componente | Filas CSV | Personas | Municipios válidos observados | Personas sin municipio válido |
|---|---:|---:|---:|---:|
| Total | 57,373 | 269,507 | 1,959 | 6,105 (2.265%) |
| Desaparecidas/no localizadas | 34,617 | 92,486 | 1,715 | 2,855 (3.087%) |
| Localizadas con vida | 37,379 | 160,901 | 1,768 | 2,911 (1.809%) |
| Localizadas sin vida | 9,936 | 15,777 | 1,200 | 339 (2.149%) |

El cotejo geográfico usa `Datos/processed/crosswalks/municipalities_2020_inegi.csv`, no un crosswalk histórico. Las llaves son únicas; los conteos son no negativos; las sumas por sexo, estatus esperados, formatos de claves y dominios de año/mes pasan. Una fila de desaparecidas/no localizadas tiene nombre municipal vacío y código centinela. Los desajustes aritméticos de clave corresponden al centinela documentado 99998, no a un municipio real.

## Alertas y alcance

1. **Conciliación pendiente.** Los tres componentes suman 269,164, frente a 269,507 del total: diferencia 343. La comparación de registros disponibles arroja 75 diferencias municipio–mes, 40 con suma de componentes mayor que total. En 16 diferencias hay fila en las cuatro series; en 59 falta al menos una. Para este diagnóstico, una serie sin fila aporta cero a la suma de registros disponibles: esa convención no certifica un cero real ni rellena el panel. La diferencia anual neta se conserva en el JSON. Posibles consultas o revisiones en momentos distintos son una hipótesis, no una causa demostrada.
2. **Geografía.** El reporte incluido declara 100% de match porque no quedan claves vacías; conserva centinelas. El total incluye 1,805 filas y 6,105 personas sin municipio válido. Deben conservarse aparte; no asignarlas por centroides ni distribuirlas artificialmente.
3. **Ceros y solicitudes fallidas.** El scraper descarta explícitamente filas con los tres sexos en cero. También continúa tras peticiones estatales fallidas y puede guardar un mes parcial, que después omite si el archivo ya existe. La ausencia de fila no certifica cero sin revisar integridad de las consultas. No se identificó un manifiesto completo de peticiones exitosas en el paquete.
4. **Temporalidad y corte.** El scraper envía fechaInicio/fechaFin de cada mes y excluye fechas nulas. Los archivos no aclaran por sí solos si ese filtro corresponde a desaparición, registro o localización, ni aportan fecha de extracción por observación. El historial menciona una reextracción de octubre–diciembre de 2025 en abril de 2026; no establece un único corte para todas las consultas. El estatus puede cambiar con el seguimiento: localización sin vida no equivale a homicidio ocurrido ese mes.
5. **Recuento de una fila: alerta resuelta como documentación rezagada.** El README dice 57,374/34,618 filas; CSV y quality_report contienen 57,373/34,617. El commit del 6 de abril de 2026 documenta exactamente esa reducción al reasignar Tijuana desde CDMX a Baja California y fusionarla con la fila ya existente. Esto concuerda con los recuentos recibidos; no prueba identidad de versiones contra OSF remoto.
6. **Versionado y licencia.** El código revisado se fija por commit en las fuentes siguientes. El README del ZIP declara CC-BY 4.0 para datos; GitHub declara MIT para código. El artículo se presenta con DOI pendiente: no se certificó su publicación. El DOI OSF es el enlace declarado por GitHub, sin verificación independiente del registro DOI.

## Parquet: comprobación anterior, fuera del script estándar

Una lectura previa con Arrow R, sin ejecutar código de terceros, encontró 57,466/34,666/37,425/9,938 filas raw y las mismas sumas de personas de los CSV. No había duplicados de la llave raw por estado, nombre municipal, año, mes y estatus. La reducción de filas es compatible con la normalización/agregación geográfica descrita por el código, pero no se reconstruyó esa transformación. Esta ejecución estándar no vuelve a leer los Parquet ni certifica cada reasignación geográfica.

## Uso para FORTASEG

La cobertura anterior y posterior a 2021 y la desagregación mensual/por sexo son útiles para estudiar resultados complementarios. Antes de modelar: definir qué fecha y población mide cada serie; recuperar el corte y cobertura de solicitudes; resolver diferencias entre estatus; fijar geografía y reglas de ceros; conservar desconocidos; y mantener separados asignados 2020, beneficiarios anteriores y nunca asignados. El registro puede responder a denuncia, búsqueda y capacidad institucional además de desapariciones reales. Sus cambios no identifican por sí solos el efecto del retiro.

## Fuentes primarias revisadas

- [README del código, commit f93fc65b42af](https://github.com/marco-escobar/rnpdno-scraper/blob/f93fc65b42af01ee4c04dd52bfea3f4a3122a8eb/README.md).
- [Scraper: filtros, omisión de ceros y manejo de solicitudes](https://github.com/marco-escobar/rnpdno-scraper/blob/f93fc65b42af01ee4c04dd52bfea3f4a3122a8eb/scripts/scrapers/scrape_rnpdno_single_status.py).
- [Pipeline: normalización, centinelas y agregación](https://github.com/marco-escobar/rnpdno-scraper/blob/f93fc65b42af01ee4c04dd52bfea3f4a3122a8eb/scripts/processing/clean_pipeline.py).
- [Corrección de Tijuana y recuentos, 6 de abril de 2026](https://github.com/marco-escobar/rnpdno-scraper/commit/d350fb78f82afd1bd846e630eb8ac5ea2763ae0a).
- [Historial de reextracción de octubre–diciembre de 2025](https://github.com/marco-escobar/rnpdno-scraper/commit/79e526a46afd863cb97021a4984012375b7dc3a4).
- [Depósito OSF indicado por el usuario](https://osf.io/4aymz/overview): acceso remoto no verificado; HTTP 403.
- README y docs/quality_report.csv dentro del ZIP archivado; firmas de sus miembros en el JSON.
