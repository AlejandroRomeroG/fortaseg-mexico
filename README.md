<div align="center">
  <h1>FORTASEG y la seguridad pública municipal en México</h1>
  <p><strong>Asignación del subsidio entre 2016 y 2020 y retiro nacional en 2021</strong></p>
  <p>
    <a href="output/pdf/fortaseg_rd_causal_design_update.pdf">Leer el borrador</a> ·
    <a href="#resultados-y-alcance">Resultados</a> ·
    <a href="docs/DATOS.md">Acceso a los datos</a> ·
    <a href="#reproducir-el-análisis">Reproducir el análisis</a>
  </p>
</div>

¿Qué ocurrió con la violencia y la capacidad policial municipal cuando desapareció el subsidio federal para el fortalecimiento de la seguridad (FORTASEG)? El proyecto reconstruye quién recibió una asignación, qué proporción de los ingresos municipales estaba en juego y cómo evolucionaron los homicidios, los delitos registrados y el gasto en seguridad. El borrador estudia el retiro. Las extensiones también examinan la primera asignación y las trayectorias de gasto durante la vigencia del programa.

[![Municipios con asignación de FORTASEG en cada uno de los cinco años de operación](output/mapas_fortaseg/mapa_fortaseg_beneficiarios_2016_2020.png)](output/mapas_fortaseg/mapa_fortaseg_beneficiarios_2016_2020.png)

Los mapas usan los padrones de asignación de 2016–2019 y los montos convenidos en 2020. En 2016 incluyen los apoyos complementarios vinculados a compromisos de SUBSEMUN. El padrón original de 2018 y los convenios posteriores difieren en el caso de Jonuta, Tabasco. [Mapa de montos en pesos de 2020](output/mapas_fortaseg/mapa_fortaseg_montos_2016_2020.png) · [Auditoría de Jonuta y Tacotalpa](output/tabasco_2022_2026_11_28/AUDITORIA_DONANTES.md)

## Resultados y alcance

El borrador compara municipios a ambos lados del umbral de **100 mil habitantes** usado en la regla de asignación de 2020. Estima cuánto cambió la discontinuidad en cada resultado entre el promedio de 2019–2020 y el de 2021–2022. Atribuir ese cambio al retiro exige que, de haber continuado el programa, la discontinuidad se hubiera mantenido estable. Otras políticas también usaban ese umbral y algunos municipios por debajo de él calificaban por criterios adicionales. [Diseño y supuestos](LaTeX/sections/rd_design.tex)

En la especificación de referencia, la discontinuidad en el homicidio doloso registrado por el SESNSP cambió en **−8.97 delitos por cada 100 mil habitantes** (IC del 95 % de −17.02 a −0.93). El valor *p* nominal fue 0.029 y el ajustado por Holm para los seis resultados fue 0.173. La estimación basada en defunciones por homicidio del INEGI también fue negativa, con un intervalo que abarca el cero. La evidencia disponible deja abierta la dirección del efecto del retiro sobre la violencia. [Resultados locales](Datos/metadata/rd_withdrawal_2021_results_memo.md) · [Sensibilidad a cambios previos en la discontinuidad](Datos/metadata/rd_event_sensitivity_results_2026_09_09.md)

| Ejercicio complementario | Qué aporta |
| --- | --- |
| Exposición fiscal al retiro | La comparación nacional mide la asignación de 2020 como proporción del ingreso municipal medio de 2017–2019 neto de FORTASEG. Las trayectorias previas de gasto y narcomenudeo registrado ya divergían entre asignados y municipios sin asignación. [Resultados del borrador](LaTeX/sections/first_results.tex) |
| Emparejamiento y controles sintéticos | El emparejamiento nacional principal conserva seis asignados y seis controles. Las comparaciones estatales con controles sintéticos examinan la capacidad de predecir el gasto de 2019–2020 antes de interpretar brechas posteriores. [Emparejamiento](output/cem_fortaseg_2026_11_27/RESULTADOS.md) · [Comparación entre estados](output/high_coverage_sdid_2026_11_27/RESULTADOS.md) |
| Auditoría fiscal de Tabasco | El convenio de Jonuta en 2018 deja a Tacotalpa como único comparador documentado. Una variación en el desglose de la nómina explica la mayor parte de la brecha de gasto registrado en 2022. [Descomposición y fuentes contables](output/tabasco_2022_2026_11_28/RESULTADOS.md) |
| Primera asignación y retiro | Con fecha común de retiro, las proyecciones locales reproducen el DiD anual a igualdad de muestra y pesos. La comparación de primeras asignaciones presenta diferencias previas de gasto. El ajuste por población y analfabetismo de 2010 muestra poco soporte común. [LP-DiD](output/lp_did_2026_11_30/RESULTADOS.md) · [Sensibilidad a covariables](output/lp_did_covariates_2026_11_30/RESULTADOS.md) |

El [borrador de septiembre de 2026](output/pdf/fortaseg_rd_causal_design_update.pdf) y las [entregas posteriores](output/) corresponden a etapas distintas. El [historial técnico](HISTORIAL.md) conserva los pilotos LoTTA, los modelos nacionales y los diagnósticos previos, así como las rutas del entorno local donde se ejecutaron. Algunos de esos archivos requieren restaurar datos o disponer de acceso autorizado según la [guía de datos](docs/DATOS.md).

## Datos y medición

| Dimensión | Fuente y unidad |
| --- | --- |
| Asignación federal | Lineamientos y padrones del Diario Oficial de la Federación, convenios y anexos del SESNSP. La exposición se construye con la asignación o el monto convenido por municipio y año. La ejecución y la coparticipación municipal requieren registros propios. |
| Violencia | Incidencia delictiva municipal del SESNSP y defunciones por homicidio del INEGI. Una serie cuenta delitos registrados y la otra, personas fallecidas. La construcción de tasas documenta el denominador y la cobertura de meses por fuente. |
| Gasto y capacidad policial | Finanzas públicas municipales (EFIPEM), FORTAMUN y Censo Nacional de Gobiernos Municipales y Demarcaciones Territoriales (CNGMD). El diccionario de partidas identifica gasto de seguridad en pesos de 2020. El censo mide presupuesto, personal y capacitación en los años que cubre cada módulo. |
| Población y geografía | Proyecciones históricas de CONAPO para reconstruir las reglas de elegibilidad y claves municipales del INEGI para vincular fuentes. El diseño de retiro usa un denominador poblacional fijo. |

La observación principal es el municipio-año. Hay extensiones mensuales y trimestrales, y la muestra efectiva cambia según el desenlace y la historia de asignación. Los paneles en Parquet alimentan los modelos. El [diccionario de paneles](Datos/model_inputs/README.md) y la [guía de acceso y restauración](docs/DATOS.md) documentan los archivos para cada etapa.

## Reproducir el análisis

El panel CSV está incluido en el clon. Desde la raíz del proyecto, esta comprobación usa únicamente R base. Verifica que la clave municipio-año sea única y cuenta los municipios del panel de retiro por año.

```sh
Rscript -e '
  d <- read.csv("Datos/model_inputs/rd_withdrawal_2021_panel.csv",
                colClasses = c(cvegeo = "character"))
  stopifnot(!anyDuplicated(d[c("cvegeo", "year")]))
  print(table(d$year))
'
```

El panel contiene 2,457 municipios en cada año de 2017 a 2024. Cada estimación exige además la cobertura de su variable de resultado.

Para reconstruir desde las fuentes, restaura los grupos de datos y recupera los originales externos de SHCP e INEGI que requiera la etapa. La [guía de datos](docs/DATOS.md) enlaza el archivo de replicación y el catálogo de fuentes. El [archivo de dependencias comunes](Codigo/utils/00_helpers.R) enumera los paquetes de lectura y transformación. Las etapas de estimación usan, entre otros, `rdrobust`, `rddensity`, `fixest`, `HonestDiD`, `fwildclusterboot` y `contdid` 0.1.0 con `npiv`. La [guía del código](Codigo/README.md) detalla los requisitos adicionales de los pilotos.

```sh
Rscript Codigo/99_run_all.R
Rscript Codigo/tests/01_validate_cgbs_outputs.R
```

El primer comando ejecuta la limpieza, la construcción de paneles, los modelos alrededor del umbral poblacional con sus pruebas y los modelos nacionales complementarios. El segundo valida las salidas del DiD continuo. Las extensiones fechadas tienen sus propias secuencias de ejecución en los informes de resultados enlazados arriba.

Para compilar el manuscrito con sus tablas, figuras y bibliografía, usa una distribución TeX que incluya `latexmk` y BibTeX.

```sh
cd LaTeX
latexmk -pdf -halt-on-error -interaction=nonstopmode main.tex
```

## Estructura del proyecto

| Ruta | Contenido |
| --- | --- |
| [Codigo/](Codigo/) | Inventario y descarga, limpieza, construcción de paneles, estimación, generación de tablas y figuras y pruebas independientes. |
| `Datos/raw/` | Fuentes originales organizadas por institución o programa. La [guía de datos](docs/DATOS.md) especifica su disponibilidad. |
| [Datos/model_inputs/](Datos/model_inputs/) | Paneles de entrada para la estimación, esquemas y manifiesto de dimensiones. |
| `Datos/processed/` y `Datos/metadata/` | Datos intermedios por fuente, estimaciones, reglas de construcción, auditorías y procedencia. |
| [LaTeX/](LaTeX/) | Manuscrito, bibliografía y productos generados por los scripts de tablas y figuras. |
| [output/](output/) | Borradores en PDF, mapas e informes de las extensiones con estimaciones y diagnósticos. |
| [AGENTS.txt](AGENTS.txt) | Guía para intervenir en el código, regenerar productos y conservar los supuestos de identificación. |
