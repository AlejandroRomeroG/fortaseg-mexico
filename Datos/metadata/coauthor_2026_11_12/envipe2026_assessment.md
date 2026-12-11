# ENVIPE 2026: auditoría del paquete recibido

Fecha: 12 de noviembre de 2026. Alcance: integridad del archivo comprimido, identificación de tablas y diccionarios, correspondencia de campos y referencia temporal. Esta es una revisión técnica previa a la integración; no establece que los datos estén listos para estimación.

## Fuente y trazabilidad

Archivo conservado: `Datos/raw/coauthor_2026_11_12/inegi/envipe/2026/conjunto_de_datos_envipe_2026_csv.zip` (20.258.782 bytes). El manifiesto de ingesta registra SHA-256 `dd79f589eb6ed7d3675cc86e21ac9bbdbf269913963091d8698d6e28e0540a17`, fecha de recepción 2026-11-12 y carpeta compartida de origen `FORTASEG/Datos/INEGI/ENVIPE/2026`. El flujo de ingesta verificó el hash y la conservación tras el traslado desde Descargas.

La distribución oficial declarada por el metadato interno es [ENVIPE 2026, INEGI](https://www.inegi.org.mx/programas/envipe/2026/). Esa referencia identifica el programa; no se verificó aquí una URL pública directa del ZIP ni se descargó otra copia.

## Comprobaciones ejecutadas

El CRC del ZIP pasó con `zipfile.ZipFile.testzip()`: ninguna entrada dañada. Contiene 662 entradas, de las cuales 626 son archivos y 36 directorios, con 260.041.069 bytes sin comprimir. No se detectaron nombres de entradas duplicados ni rutas absolutas o con componentes `..`. No se extrajo el paquete ni se ejecutó código de terceros.

El índice `0_indice_tablas_envipe2026.csv` identifica las siguientes seis tablas. Cada una tiene su diccionario correspondiente:

| Tabla | Contenido según el índice | Columnas del encabezado | Filas del diccionario |
|---|---|---:|---:|
| TVIVIENDA | Secciones 1 y 2 del cuestionario principal | 21 | 95 |
| THOGAR | Información de los hogares | 19 | 55 |
| TSDEM | Sección 3 del cuestionario principal | 27 | 99 |
| TPER_VIC1 | Secciones 4 y 5 del cuestionario principal | 255 | 884 |
| TPER_VIC2 | Secciones 6 y 7 del cuestionario principal | 150 | 543 |
| TMOD_VIC | Módulo de victimización | 144 | 453 |

En las seis tablas, el conjunto de campos del encabezado coincide con el conjunto de nemónicos del diccionario: las diferencias en ambos sentidos están vacías. El número de filas del diccionario no equivale al número de variables; hay nemónicos repetidos por categorías. No se comprobó por separado la unicidad de nombres en cada encabezado ni la conformidad de los registros con tipos, longitudes o rangos.

Los CSV de diccionario usan terminadores CR. La lectura correcta se realizó con `utf-8-sig` y `newline=''`. Solo se inspeccionaron encabezados, diccionarios y metadatos; no se examinaron registros individuales ni se calcularon estadísticas de su contenido.

## Referencia temporal y alcance geográfico

El metadato revisado está en `thogar_envipe2026/metadatos/metadatos_envipe2026.txt`. Identifica a INEGI como editor, registra modificación el 2026-09-10 y periodicidad anual. Su campo temporal se conserva literalmente en la auditoría JSON:

`2025-01-01-2025-12-31, 2026-02-16-2026-04-10 y 2026-02-16-2026-12-31`.

La descripción refiere victimización durante el año previo a la captación. En combinación con el primer intervalo, esto sitúa la referencia anual de victimización de esta edición en **2025**. No debe asignarse automáticamente 2026 como año de ocurrencia a todos los resultados. Percepción, desempeño institucional y otros reactivos requieren documentar su propio periodo de referencia mediante el cuestionario. Los otros dos intervalos se transcriben sin resolver su papel; no se corrigió ni reinterpretó el intervalo que termina en diciembre.

La descripción del paquete declara representatividad **nacional y estatal**. La presencia de `CVE_MUN` en los diccionarios no demuestra representatividad, precisión ni soporte suficiente para estimaciones municipales. La integración con un panel municipal de FORTASEG requiere primero revisar el diseño muestral y la documentación, y después evaluar soporte y precisión para el estimando elegido.

## Completitud y pendientes

Al cierre de esta recepción, solo está materializado el paquete ENVIPE 2026 de la serie solicitada 2011–2026. Las ediciones 2011–2025 siguen pendientes. El ZIP de 2026 no contiene cuestionarios PDF y no hay un cuestionario ENVIPE separado materializado en esta recepción. Por tanto, no se ha comprobado comparabilidad entre ediciones.

No se contaron observaciones ni se evaluaron faltantes, códigos especiales, ceros, unicidad de llaves, cardinalidad de enlaces, ponderadores, diseño muestral o cobertura municipal. Tampoco se estimaron resultados ni se incorporó ENVIPE al panel. Antes de esa integración deben fijarse, para cada resultado, reactivo, universo, unidad de observación, factor de expansión y periodo de referencia.

## Evidencia reproducible

`envipe2026_audit.json` conserva rutas internas exactas, tamaños, resultados de checks, metadatos, límites y una receta de Python de solo lectura para reproducir CRC, hash, inventario y comparación de esquemas. El bloque consolidado no se volvió a ejecutar al redactar este documento; reúne las comprobaciones ya realizadas y toma el hash de referencia del manifiesto de ingesta. La integridad del archivo y la correspondencia de campos pasaron; la aptitud para una estimación sustantiva queda por evaluar.

