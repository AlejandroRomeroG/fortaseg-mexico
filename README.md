<div align="center">
  <h1>Paper tigers: how municipal budget affects law enforcement effectiveness</h1>
  <p><strong>Financiamiento federal de la policía municipal y violencia homicida en México</strong></p>
  <p>
    <a href="output/pdf/paper_tigers.pdf">Leer el manuscrito</a> ·
    <a href="docs/abstract_conferencia.md">Abstract enviado</a> ·
    <a href="#qué-muestran-los-datos">Resultados</a> ·
    <a href="#datos-disponibles-cobertura-y-calidad">Datos, cobertura y calidad</a> ·
    <a href="#reproducir-el-análisis">Reproducir el análisis</a>
  </p>
</div>

¿Disminuyeron los homicidios cuando un municipio recibió su primera asignación de FORTASEG? Cuando el gobierno federal retiró el subsidio en 2021, ¿evolucionó de forma distinta la violencia donde estaba en juego una mayor proporción de los ingresos municipales? *Paper tigers* estudia ambos momentos del Programa de Fortalecimiento para la Seguridad (FORTASEG), que financió a las policías locales entre 2016 y 2020. Sigue la violencia con dos registros de origen distinto. Las cuentas municipales y el censo de gobiernos permiten examinar cómo se tradujo el financiamiento en gasto y capacidad policial.

## Dónde operó el programa y cuánto estaba en juego

El proyecto reconstruye las asignaciones de los cinco años en **Baja California, Baja California Sur, Colima, Guanajuato, Quintana Roo, Sinaloa, Tabasco y Ciudad de México**. El abstract describe siete estados y la capital. Para identificar las entidades usamos el criterio de alta cobertura ya documentado en el proyecto. Se incluye una entidad cuando las asignaciones abarcan más del 35 % de los municipio-años posibles, con las claves de población positiva del catálogo censal de 2020 como denominador fijo. El historial incorpora los complementos de 2016 vinculados a SUBSEMUN y el convenio de Jonuta de 2018. [Cobertura por entidad](output/high_coverage_sdid_2026_11_27/coverage.csv) · [Auditoría de Tabasco](output/tabasco_2022_2026_11_28/AUDITORIA_DONANTES.md)

[![Mapas de México con los municipios y alcaldías que recibieron una asignación de FORTASEG en cada año de 2016 a 2020](output/mapas_fortaseg/mapa_fortaseg_beneficiarios_2016_2020.png)](output/mapas_fortaseg/mapa_fortaseg_beneficiarios_2016_2020.png)

[![Montos de FORTASEG asignados a cada municipio y alcaldía de México en 2016–2020, en millones de pesos de 2020](output/mapas_fortaseg/mapa_fortaseg_montos_2016_2020.png)](output/mapas_fortaseg/mapa_fortaseg_montos_2016_2020.png)

El primer mapa identifica los municipios y alcaldías con asignación en cada año. El segundo muestra cuánto se les asignó, en millones de pesos de 2020. Ambos usan los padrones originales, donde Jonuta aparece sin asignación en 2018. El historial del artículo incorpora el convenio localizado después.

En 2020 se convinieron **929.68 millones de pesos** para 51 municipios y 16 alcaldías en estas entidades. El Anexo A registra 560.71 millones para equipamiento y 24.22 millones para infraestructura. Juntos representan **62.92 % del monto federal convenido**, el 63 % citado en la conferencia. La clasificación corresponde al destino convenido de los fondos y distingue los importes modificados y pagados. [Anexo A del SESNSP](https://www.gob.mx/cms/uploads/attachment/file/665396/AnexoACifrasdetalladasFORTASEG2020.xlsx) · [Cálculo por entidad y etapa contable](output/paper_tigers/allocation_audit_2020.csv)

La **dependencia fiscal** mide la asignación federal de 2020 como porcentaje del ingreso municipal medio de 2017–2019, descontando la asignación FORTASEG de cada año y expresando los importes en pesos de 2020. Se puede calcular para los 51 municipios. Las 16 alcaldías de CDMX sí cuentan en la asignación y en la comparación de homicidios a la entrada. Sus ingresos previos faltan en la serie fiscal utilizada para comparar grados de dependencia al retiro. [Muestra por entidad y desenlace](output/paper_tigers/sample_by_state.csv)

## Datos disponibles, cobertura y calidad

El panel nacional reserva una fila por **clave municipal y año** para 2,478 claves de 2015 a 2025. Sus 27,258 filas describen la estructura del panel. En el CSV de cobertura, las finanzas requieren ingresos y egresos observados. Para mortalidad se indica si el año cae dentro de la ventana de observación. En las ocho entidades del estudio hay 129 municipios y alcaldías en la geografía censal de referencia. De ellos, 88 tuvieron una asignación documentada y 67 seguían en el programa en 2020. [Cobertura nacional por fuente y año en CSV](output/paper_tigers/national_source_coverage.csv) · [Muestras del artículo por entidad](output/paper_tigers/sample_by_state.csv)

| Fuente y unidad | Cobertura disponible | Uso y calidad de la medición |
| --- | --- | --- |
| **FORTASEG · SESNSP y DOF.** Asignación por municipio y año. | Padrones nacionales de los cinco ejercicios, 2016–2020. El Anexo A de 2020 además desglosa 286 territorios por subprograma y etapa financiera. | El historial distingue la primera asignación y la vigencia al retiro. Un convenio documenta el monto asignado al territorio. Para probar su pago se necesita la etapa financiera correspondiente. En 2018 el convenio de Jonuta corrige una omisión del padrón. [Historial de las ocho entidades](output/lp_did_2026_11_30/entry_history.csv) |
| **Defunciones · INEGI.** Persona fallecida, agregada al municipio y año de ocurrencia. | Archivos nacionales de registro 2012–2024. El análisis de conferencia usa años de ocurrencia 2015–2024. | Se identifican agresiones con CIE-10 X85–Y09 y Y87.1. En el panel, un municipio-año sin conteo de defunciones asignadas se codifica como cero dentro de la ventana. Esa convención depende de la geocodificación, y las inscripciones tardías pueden reducir el conteo observado en los años más recientes. [Construcción y reglas de los paneles](Datos/model_inputs/README.md) |
| **Incidencia delictiva · SESNSP.** Delitos de homicidio doloso registrados en investigaciones, por municipio y mes. | Enero de 2015 a diciembre de 2025. En 2024 aparecen 2,478 claves municipales y 1,403 cumplen el filtro anual. | Se exigen doce meses con dato y algún delito de cualquier tipo registrado en cada mes. Esto permite conservar meses con cero homicidios y aparta también municipios pequeños que pudieron tener meses genuinamente sin delitos. La serie depende del registro ministerial. [Construcción de la serie mensual](Codigo/02_clean/04_sesnsp_crime.R) |
| **Finanzas municipales · EFIPEM, INEGI.** Ingresos y partidas de egresos por municipio y año. | El archivo municipal abarca 1989–2024. El panel usa 21,980 cuentas municipio-año de 31 entidades en 2015–2024, entre 2,031 y 2,386 municipios por año. En la entrada se observa gasto comparable para 71 de los 88 territorios. | Las partidas identificables de seguridad miden gasto registrado. Una cuenta ausente queda como faltante y una cuenta que omite el desglose de seguridad puede arrojar cero. Las 16 alcaldías carecen del denominador de ingresos para el retiro. [Conciliación de cuentas municipales](output/tabasco_2022_2026_11_28/FUENTES_CONTABLES.md) |
| **Población, geografía y precios · CONAPO e INEGI.** Población municipal anual, catálogo censal e INPC. | El panel usa proyecciones 2015–2025 para 2,475 claves y población censal de 2020 para las tres restantes. Todos los territorios comparados en el artículo tienen proyección anual. | Las tasas son por 100 mil residentes y los importes reales están en pesos de 2020. La cobertura del programa usa una geografía fija. Los cambios de límites municipales importan al comparar los primeros años. [Construcción de denominadores](Codigo/02_clean/02_crosswalks_conapo_deflators.R) |
| **Gobiernos municipales · CNGMD, INEGI.** Institución municipal de seguridad por edición censal. | Ediciones 2015, 2017, 2019, 2021, 2023 y 2025. El panel de capacidad contiene 2,457 claves. El gasto cubre 2019–2024 y el personal, la certificación y la capacitación se observan en 2020, 2022 y 2024. | La respuesta varía según el módulo. Se preserva la falta de información y se distinguen los ceros estructurales. El año de la edición puede diferir del ejercicio presupuestario. [Auditoría de calidad del censo](Datos/metadata/rd_cngmd2024_quality_addendum_2026_09_09.md) |

<details>
<summary><strong>Otras fuentes disponibles y alcance para las extensiones</strong></summary>

| Fuente | Periodo, alcance y limitación |
| --- | --- |
| **FORTAMUN (SHCP) y marginación (CONAPO)** | El panel de FORTAMUN reúne 18,036 municipio-años de 2016–2025. En 2017 sólo aparecen 84 municipios, por lo que comparar totales entre años exige fijar la muestra y la etapa contable. Los índices municipales de marginación corresponden a 2010, 2015 y 2020. [Inventario de fuentes](Datos/metadata/data_inventory.md) |
| **UCDP** | El extracto de violencia organizada cubre 1989–2025. La selección geográfica municipal conserva el 27.0 % de las muertes estimadas en el extracto completo durante 2016–2020 y el 37.2 % en 2021–2025. Este cambio de cobertura importa para comparar la intensidad del conflicto. [Auditoría por periodo](output/coauthor_2026_10_26/notebook_audit/coverage_period.csv) |
| **Elecciones y violencia política** | La réplica de Lee incluye elecciones municipales de 1994–2019 y ataques a alcaldes en 2002–2021. Votar entre Balas cubre de diciembre de 2017 a julio de 2026 y su método de captación cambió en 2022. El CNGMD 2021 ofrece una fotografía de la afiliación de síndicos y regidores. Falta una serie validada de partidos gobernantes y coaliciones para las dos transiciones. [Fuentes electorales](Datos/README.md) · [Auditoría de Votar entre Balas](output/veb_comparability_2026_10_26/README_capture_audit.txt) |
| **Desapariciones y encuestas** | El corte del RNPDNO contiene conteos municipales por mes y estatus en 2015–2025, con vacíos geográficos y de estatus que impiden interpretar cada ausencia como cero. La ENVIPE 2026 mide victimización de 2025 con representatividad nacional y estatal. De la ENSU se conservan los cuestionarios de los primeros tres trimestres de 2026. Estas fuentes quedan fuera de las estimaciones del artículo. [Revisión de los paquetes](Datos/metadata/coauthor_2026_11_12/README.md) · [Calidad del RNPDNO](Datos/metadata/coauthor_2026_11_12/rnpdno_assessment.md) |

</details>

**Dónde obtener los datos.** El clon incluye los paneles municipales en CSV y Parquet, las tablas de resultados y los scripts. Los originales seleccionados y las bases intermedias se restauran desde el archivo de replicación con verificación SHA-256. Para los archivos restringidos y las entregas originales de coautoría, el repositorio conserva inventarios, procedencia y auditorías. [Guía de acceso](docs/DATOS.md) · [Paneles listos para análisis](Datos/model_inputs/)

## Qué muestran los datos

Los cambios se expresan por 100 mil habitantes. Para comparar las dos fuentes de homicidio, seguimos a los mismos municipios en todos los años de cada ventana y damos a cada municipio el mismo peso.

| Comparación descriptiva | Municipios | Cambio en defunciones por homicidio (INEGI) | Cambio en homicidios dolosos registrados (SESNSP) |
| --- | ---: | ---: | ---: |
| Año de la primera asignación respecto al año previo | 88 | +8.40 | +6.05 |
| Año siguiente a la primera asignación respecto al mismo año previo | 88 | +19.73 | +11.20 |
| Retiro, dependencia igual o inferior a la mediana | 26 | −9.85 | −7.77 |
| Retiro, dependencia superior a la mediana | 25 | −8.80 | −4.95 |

Al alinear los municipios por su primera asignación, ambas tasas medias subieron. De las 88 primeras asignaciones, 79 ocurrieron en 2016. Por eso, la trayectoria de entrada recoge en gran medida lo ocurrido en esos años calendario. Para el retiro, la tabla compara el promedio de 2021–2022 con el de 2019–2020. Ambas tasas bajaron en los dos grupos, definidos con la mediana de dependencia entre los receptores con ingreso observado (1.365 %). Los municipios más dependientes ya tenían tasas más altas antes del retiro. La selección de los receptores y la desaparición nacional del subsidio impiden atribuir estos cambios por sí solos a FORTASEG. [Niveles, cambios y tamaños de muestra](output/paper_tigers/transitions.csv) · [Series anuales](output/paper_tigers/annual_paths.csv)

[![Tasas municipales medias de homicidio de 2017 a 2024, según fuente y dependencia fiscal antes del retiro](output/paper_tigers/homicide_withdrawal.png)](output/paper_tigers/homicide_withdrawal.png)

La línea vertical separa el último ejercicio de FORTASEG del primero sin el subsidio. Cada línea sigue a los mismos municipios entre 2017 y 2024.

**Gasto y capacidades.** En las mismas ventanas del retiro, el gasto de seguridad registrado en EFIPEM bajó en promedio 21.34 pesos de 2020 por habitante en el grupo de menor dependencia y subió 32.64 en el más dependiente. Comparar cuentas requiere distinguir un cambio de recursos de un cambio contable. En Tabasco, por ejemplo, el desglose intermitente de la nómina explica gran parte de la brecha observada en 2022. El censo municipal aporta medidas de personal, certificación y capacitación para los años cubiertos. [Descomposición fiscal de Tabasco](output/tabasco_2022_2026_11_28/RESULTADOS.md) · [Auditoría del censo municipal](Datos/metadata/rd_cngmd2024_results_2026_09_09.md)

**Heterogeneidad planteada en la conferencia.** Queda por estimar si las trayectorias varían con la alineación partidista, la intensidad del conflicto criminal y los vínculos de funcionarios con economías ilícitas. La comparación municipal–federal requiere identificar los partidos en funciones antes de cada transición. Para la alineación entre municipios queda por definir qué pares o territorios se compararán. UCDP permite explorar eventos previos dentro de su cobertura documentada. Medir participación en economías ilícitas requiere evidencia independiente; sufrir un ataque político no acredita esa participación. [Fuentes y límites de medición](Datos/README.md)

## Reproducir el análisis

Desde la raíz del repositorio, el primer comando recupera los insumos del archivo de replicación. El segundo reconstruye la composición del subsidio desde el Anexo A. El tercero genera las trayectorias, los cuadros y la figura. El cuarto reconstruye el cuadro nacional de cobertura y el último contrasta los resultados del artículo con las fuentes. Se requiere GitHub CLI autenticado para la descarga, Python 3 y R 4.5 o posterior con `data.table`, `arrow`, `readxl`, `stringi` y `ggplot2`. [Acceso a las fuentes y sumas de verificación](docs/DATOS.md)

```sh
python3 Codigo/01_download/restaurar_archivo.py --grupo crudos-fortaseg fuentes-procesadas
Rscript --vanilla Codigo/05_figures_tables/105_conference_allocation_audit.R
Rscript --vanilla Codigo/05_figures_tables/106_conference_outcomes.R
Rscript --vanilla Codigo/05_figures_tables/107_data_coverage.R
Rscript --vanilla Codigo/tests/22_validate_paper_tigers.R
```

Para compilar el manuscrito desde sus fuentes se necesita una distribución TeX con `latexmk` y BibTeX.

```sh
cd LaTeX
latexmk -pdf -halt-on-error -interaction=nonstopmode main.tex
```

## Cómo se relaciona con el trabajo anterior

El análisis alrededor del umbral de 100 mil habitantes pregunta cómo cambió la discontinuidad local tras el retiro. El DiD nacional compara municipios de distinta exposición. El emparejamiento, el DiD sintético y las proyecciones locales examinan, entre otras cosas, soporte común, tendencias previas y medición del gasto. Estos ejercicios tienen sus propias muestras y supuestos. El [borrador de septiembre](output/pdf/fortaseg_rd_causal_design_update.pdf), los [resultados de LP-DiD](output/lp_did_2026_11_30/RESULTADOS.md) y el [historial técnico](HISTORIAL.md) conservan su interpretación original. `Codigo/99_run_all.R` reproduce el pipeline histórico.

| Ruta | Contenido |
| --- | --- |
| [Codigo/](Codigo/) | Descarga, limpieza, construcción de paneles, estimación, tablas, figuras y validadores. |
| [Datos/](Datos/) | Fuentes y definiciones, paneles municipales de entrada y trazabilidad de los productos intermedios. |
| [LaTeX/](LaTeX/) | Manuscrito en inglés, bibliografía, tablas y figuras. |
| [output/paper_tigers/](output/paper_tigers/) | Resultados del análisis de conferencia en CSV y figura de homicidios. |
| [AGENTS.txt](AGENTS.txt) | Guía para modificar el proyecto, regenerar sus productos e interpretar los resultados. |
