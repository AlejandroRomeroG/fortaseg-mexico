# Datos y archivo de replicación

El clon incluye los paneles municipales de entrada en CSV y Parquet, el código, el manuscrito, las figuras, las tablas y los informes de cada ejercicio. El [README del proyecto](../README.md) describe el manuscrito de conferencia y su reproducción. Los paneles finales están en la copia de trabajo. Los originales seleccionados, las bases intermedias y los objetos de estimación se distribuyen por separado en la [versión del 10 de diciembre de 2026](https://github.com/AlejandroRomeroG/fortaseg-mexico/releases/tag/archivo-2026-12-10).

La versión reúne **5,555 archivos en 36 paquetes**. La descarga completa ocupa 8.86 GB y su contenido restaurado, 9.85 GB (unidades decimales). El restaurador procesa un ZIP a la vez.

## Recuperar una parte del archivo

Desde la raíz del clon, con Python 3 y GitHub CLI (`gh`) autenticado con acceso a este repositorio privado, el primer comando muestra las familias disponibles. El segundo restaura los resultados de estimación en sus rutas originales.

```sh
python3 Codigo/01_download/restaurar_archivo.py --listar
python3 Codigo/01_download/restaurar_archivo.py --grupo estimaciones
```

| Para trabajar con | Qué recuperar |
| --- | --- |
| Análisis del manuscrito de conferencia | `crudos-fortaseg` y `fuentes-procesadas` junto con los paneles y padrones incluidos en Git. Los scripts 105 y 106 reconstruyen el uso convenido del subsidio y las comparaciones de homicidio y gasto. El 107 cuenta las claves con información disponible por fuente y año. |
| Manuscrito, mapas, informes o paneles finales | Están en `LaTeX/`, `output/` y `Datos/model_inputs/` en el propio clon. |
| Tablas por fuente, paneles de construcción y diagnósticos | `fuentes-procesadas`, `paneles-procesados`, `cngmd-procesado`, `diagnosticos` y `estimaciones`. |
| Asignación federal y auditoría documental de Tabasco | `crudos-fortaseg` y `fuentes-procesadas`. El script `96b` también lee los resultados estatales incluidos en `output/`. |
| Incidencia delictiva, defunciones, geografía, población, finanzas y censos | `crudos-violencia`, `crudos-poblacion`, `crudos-fiscales` y `crudos-cngmd`. El catálogo de fuentes externas indica qué originales se recuperan por separado. |
| Objetos ajustados y cadenas de simulación | `ajustes-wooldridge`, `ajustes-lotta` y `ajustes-veb`. Los informes y tablas de referencia se pueden consultar directamente en el clon. |
| Auditorías históricas del manuscrito | `historial-latex` conserva las páginas renderizadas y los auxiliares que permiten contrastar las huellas de las pruebas 11 y 12. |
| Material de replicación complementario | `replicacion-arends` conserva materiales públicos de antecedentes. `replicacion-lee-codigo` contiene las fuentes Stata y el manifiesto de procedencia. [Depósito de Arends](https://doi.org/10.7910/DVN/LZNMBC) · [Depósito de Lee](https://doi.org/10.7910/DVN/HD2ZFS) |

Puedes indicar varios grupos o usar `todos`. La opción `--destino` permite restaurar en otra raíz. `--local` acepta una carpeta que ya contiene los ZIP de la versión. Al repetir una restauración, la utilidad verifica los archivos presentes, recupera los faltantes y se detiene si encuentra contenido local divergente. Para reconstruir una versión histórica, usa el código y los manifiestos de la misma etiqueta.

```sh
python3 Codigo/01_download/restaurar_archivo.py --grupo crudos-fortaseg fuentes-procesadas
python3 Codigo/01_download/restaurar_archivo.py --grupo todos
```

La [cobertura por carpeta](archivo/cobertura.csv) cuenta los archivos en Git, en la versión descargable y en custodia local en este corte. Excluye enlaces simbólicos, cachés de bytecode de Python y archivos de control del sistema. Los bytes corresponden al tamaño lógico de los archivos.

El [inventario de archivos](archivo/archivos.csv) da familia, paquete, ruta de destino, bytes y SHA-256 de cada miembro de los ZIP. El [inventario de paquetes](archivo/paquetes.csv) permite verificar cada descarga antes de abrirla. Los archivos dentro de Git se identifican con el commit de la versión. El [inventario del entorno R](archivo/entorno-r.csv) conserva las versiones que se encontraron en las dos bibliotecas locales del proyecto. Las dependencias comunes están en [el script de utilidades](../Codigo/utils/00_helpers.R) y el entorno de LoTTA se reconstruye con los [instaladores del proyecto](../Codigo/00_setup/).

## Fuentes que requieren recuperación separada

El [catálogo de fuentes externas](archivo/fuentes-externas.csv) identifica 150 rutas de trabajo, huellas de los originales locales y sitios de origen. En 71 casos también señala otra ruta con una copia idéntica dentro de los paquetes. Sirve para contrastar una nueva descarga con la versión usada en el estudio. Un portal puede sustituir una descarga histórica. En ese caso, la fecha de corte y el SHA-256 permiten documentar el cambio de versión antes de reestimar.

| Fuente o familia | Qué se conserva y qué hace falta para reconstruirla |
| --- | --- |
| SHCP, Ramo 33 y FORTAMUN | Se incluyen catálogos y tablas municipales procesadas. La reconstrucción desde cero con `Codigo/02_clean/07_ramo33_fortamun.R` requiere los avances y archivos de ejercicio del gasto de SHCP. Algunos originales contienen información fiscal, bancaria o de contratistas. La descarga oficial de 2024 difiere en tamaño del ZIP congelado. Para replicar los resultados con esa versión están disponibles las tablas municipales procesadas. Una reconstrucción de 2024 desde el original exacto requiere el archivo local con la huella del catálogo. |
| INEGI, CNGMD | Se incluyen módulos y tabulados revisados, medidas municipales, diagnósticos y diccionarios. Las tablas o ZIP con contactos o ubicación precisa de instalaciones quedan bajo custodia local. Para una reconstrucción censal que necesite esos módulos, consulta la edición y el enlace documentados. |
| FORTASEG y SESNSP | Se incluyen lineamientos DOF, padrones y anexos usados en el análisis. Las respuestas institucionales recibidas, los reportes bancarios y las capturas de portales con datos de sesión permanecen en local. El archivo local también conserva búsquedas históricas y anexos municipales. La versión descargable contiene los siete convenios estatales de Tabasco cotejados para 2017–2019 y el anexo público de Jonuta. [Inventario de fuentes](../Datos/metadata/data_inventory.md) · [Bitácora de descargas](../Datos/metadata/download_log.md) |
| Coautoría, Lee, UCDP y Votar entre Balas | Se conservan los programas propios, los paneles municipales, los resultados agregados y sus auditorías. Las entregas originales de coautoría y las correspondencias individuales quedan en el espacio autorizado. Para las extensiones que enlazan episodios se necesitan los insumos autorizados en el entorno de investigación. [Depósito de Lee](https://doi.org/10.7910/DVN/HD2ZFS) |
| RNPDNO, ENVIPE y ENSU | Se archivaron las revisiones de cobertura y comparabilidad. Los paquetes recibidos por coautoría permanecen en local. Las evaluaciones indican la procedencia, la cobertura y cuáles insumos llegaron a verificarse. [Auditoría de las entregas](../Datos/metadata/coauthor_2026_11_12/README.md) |
| Literatura y entornos | Se incluyen la bibliografía, las notas de lectura, los scripts de instalación y los diagnósticos técnicos. Las copias locales de artículos y de una tesis en borrador, los entornos compilados, las cachés y los temporales de trabajo permanecen en el equipo original. |

## Documentación de Tabasco

El cotejo de 2016 utiliza las 14 etiquetas municipales del índice público de anexos técnicos del SESNSP. `Codigo/04_analysis/96b_tabasco_donor_audit.R` lee la ficha original cuando está disponible. En un clon usa la [transcripción literal de las etiquetas](../Datos/metadata/tabasco_anexos_sesnsp_2016.txt), que conserva incluso la grafía «Comacalco» del índice. La extracción aplica `//li/div[1]`, recorta espacios y selecciona las etiquetas que comienzan por «Anexo» y terminan en «, Tabasco». El manifiesto que escribe el script registra la ruta y la huella de la fuente utilizada. La [auditoría de los donantes](../output/tabasco_2022_2026_11_28/AUDITORIA_DONANTES.md) documenta el cotejo por año y la diferencia entre convenio y pago.

## Verificación del manuscrito de conferencia

En una copia limpia se restauraron 212 archivos de las dos familias necesarias para la conferencia. Los scripts 105 a 107 reprodujeron los cinco CSV, las dos versiones de la figura y la tabla LaTeX con huellas SHA-256 idénticas. La prueba 22 cotejó el presupuesto, la composición de las muestras, 57 medias anuales y 12 contrastes frente a los datos de origen. [Validador de la conferencia](../Codigo/tests/22_validate_paper_tigers.R)

## Verificaciones de la versión archivada del 10 de diciembre

El manuscrito compiló a 47 páginas. El panel de retiro conservó una clave municipio-año única y 2,457 municipios por año entre 2017 y 2024. En una copia del contenido versionado, con los insumos correspondientes, pasaron los validadores 01, 03, 04 y 06 de CGBS y RD y la prueba sintética 10. En un clon descargado de GitHub se restauraron 248 archivos de tres familias y pasaron las 205 comprobaciones de LP-DiD de las pruebas 19, 20 y 21. La auditoría de Tabasco recuperó las 85 observaciones del padrón y los seis resultados del comparador único usando la transcripción de la ficha. La ruta y la huella de la transcripción quedan identificadas en los registros de esa corrida.

Las pruebas 11 y 12 en `--stage=prepare` también cotejan el árbol de trabajo con huellas congeladas en octubre. Con los insumos disponibles y `historial-latex`, pasaron 299 de 306 y 347 de 354 comprobaciones, respectivamente. Pasaron todos los controles de cálculo de esa etapa. Las siete diferencias de cada prueba corresponden a archivos de sistema o caché ausentes y a versiones anteriores del README o de los validadores. La prueba 11 también espera un PDF externo. La etapa `all` y la reestimación completa desde los originales quedan fuera de la validación de este corte.
