# Revisión de datos y gráficas del coautor

Fecha: 26 de octubre de 2026. Exploración descriptiva y auditoría de medición. No se estimó un nuevo efecto causal ni se modificaron los modelos anteriores.

## Evaluación para reactivar el proyecto

Las bases amplían los fenómenos observables y permiten examinar trayectorias largas de violencia organizada. Justifican reactivar el trabajo y discutir el diseño con el mentor. Las gráficas no permiten concluir que FORTASEG fue ineficaz, que elevó o redujo violencia, ni que su desaparición produjo los cambios. Sus propias notas ya las califican como asociaciones exploratorias.

Entregar nuestras asignaciones hará verificables las historias e intensidades. No crea por sí solo un contrafactual: recibir más recursos puede responder a mayor violencia, población o prioridades administrativas. La clasificación correcta de exposición es necesaria, pero no suficiente para identificación.

## Lo descargado y comprobado

Se descargaron las carpetas de investigación de OneDrive, incluyendo los tres extractos UCDP, Votar entre Balas, tablas anuales y scripts relacionados con Lee, gráficas originales y la propuesta MPSA. Los archivos crudos se preservan bajo `Datos/raw/coauthor_2026_10_26/`, con un manifiesto SHA256. El formulario personal ajeno al análisis no se descargó. Las imágenes 2 y 3 adjuntas por el usuario son idénticas byte por byte.

UCDP: 25,714 eventos y 149,132 muertes best en el archivo completo; 24,400 eventos y 56,110 muertes en el filtro municipal; 3,001 filas en la tabla municipal-anual. Las tres CSV se reconcilian exactamente. La tabla anual original contiene sólo celdas con eventos, no un panel balanceado.

Votar entre Balas: 3,379 filas exportadas, de las cuales 374 sólo contienen índice y marcadores de faltante. Quedan 3,005 combinaciones evento-víctima, 2,537 eventos y 2,803 víctimas distintas. Fechas observadas: 2017-12-29 a 2026-07-29. Se conservan los faltantes y las incompatibilidades geográficas. No se ejecutó ningún script descargado.

## La muestra de 354 no representa sólo a quienes perdieron la asignación en 2021

El padrón integrado tiene 370 municipios alguna vez asignados en 2016–2020 y 354 fuera de CDMX. En 2020 son 286 y 270 respectivamente. Los otros 84 son beneficiarios anteriores que no tenían asignación 2020. No son nunca beneficiarios y no deben mezclarse automáticamente con ellos como controles.

Los 76 municipios con dos componentes legales de asignación en 2016 requieren sumar componentes antes del cruce. Seleccionar una fila o hacer un join directo multiplica o pierde recursos. La exportación adjunta ya los agrega a una llave municipal-año única. Asignación, recepción de efectivo y ejecución son conceptos distintos.

## Primera gráfica: ataques a alcaldes, alcance nacional

El filtro exacto del código compartido es `cat_puesto1 == Alcalde(sa)` y tipo Asesinato o Atentado. Reproduce las dos hojas de Excel con 59 eventos: 41 asesinatos y 18 atentados. Al cruzar INEGI con nuestra historia de asignaciones, 49 corresponden a municipios nunca asignados, 6 a asignados en 2020 y 4 a beneficiarios anteriores. Por tanto, esa serie no está restringida a los 354 municipios FORTASEG.

2017 sólo comienza el 29 de diciembre y 2026 termina el 29 de julio. Compararlos como años completos con Lee es incorrecto. El filtro de la primera categoría omite casos con Alcalde(sa) en otras categorías: la sensibilidad de cualquier categoría registra 68 combinaciones víctima-evento y 63 eventos. Se conserva como definición distinta, sin sustituirla silenciosamente por la original. El total estrecho tampoco abarca amenazas, secuestros, desapariciones o ataques armados.

La metodología suministrada describe reconstrucción retrospectiva hecha en 2022 para el pasado y recopilación mensual desde 2022. Esto exige evaluar cambios de registro antes de atribuir un cambio posterior a 2021. Un evento puede contener víctimas con tipos distintos; sus conteos por tipo no son aditivos. Un ID aparece con localizaciones incompatibles y queda documentado, sin elegir una arbitrariamente. No afecta el subconjunto estrecho de 59 eventos.

Lee, revisión inicial del material del coautor: la descarga local contiene un Excel con 85 asesinatos anuales, pero no el `.dta` al que apuntan los scripts. El reporte menciona 64 atentados y un comentario de R menciona 65; con ese material no pudo resolverse la diferencia ni certificarse el filtrado municipal de su serie. Lee estudia el efecto de ataques fatales frente a ataques sobrevividos sobre capacidad estatal; esa identificación no se traslada automáticamente al efecto de transferencias o de su retirada.

Comprobación directa del 27 de octubre de 2026: en el OneDrive compartido, `FORTASEG/Datos/UCPD_Lee_Votarentrebalas/Taiwan_dataset_Organized_crime/dataverse_files/data_regression` muestra 0 elementos y, al abrirla, «This folder is empty». El archivo esperado por los scripts es `main_data.dta`. Esto confirma su ausencia en esa carpeta visible mediante el enlace compartido; no acredita que falte en otras ubicaciones del coautor. En ese momento la cobertura municipal de Lee no se había calculado; no era cero. Evidencia estructurada: `Datos/processed/diagnostics/coauthor_coverage_2026_10_27/lee_onedrive_check.json`.

### Actualización: paquete original de Lee recuperado el 27 de octubre

Se descargó desde Harvard Dataverse el [paquete público original](https://doi.org/10.7910/DVN/HD2ZFS), versión 1.0, publicada el 9 de junio de 2026, enlazado por el autor. Los seis archivos, su extracción y firmas se preservan en `Datos/raw/lee_original_2026_10_27/`. El cruce se reproduce con `Codigo/04_analysis/78_lee_fortaseg_coverage.py`; resultados y diccionario en `output/lee_fortaseg_2026_10_27/`. No se ejecutaron scripts de terceros ni se alteraron insumos/modelos anteriores.

El panel `main_data.dta` contiene los 370 beneficiarios históricos en todos los años 2016–2020: 1,850/1,850 filas municipio-año. También contiene las 1,430 celdas de los 286 asignados en 2020. Esto acredita presencia de filas, no ausencia de faltantes en todas sus covariables ni exhaustividad del registro de violencia.

La lista descriptiva principal registra 154 ataques a alcaldes en funciones (85 fatales y 69 no fatales), en 140 claves municipales, 2002–2021. Todos sus códigos cruzan por clave exacta con nuestro catálogo. En 2016–2020 aparecen diez ataques en diez municipios FORTASEG (2 fatales y 8 no fatales): 10/370 municipios (2.70%) y 10/1,850 celdas (0.54%). Los diez tenían asignación en el año del ataque y en 2020. Por año son 1, 0, 1, 7 y 1. No se restringió a la muestra causal de Lee.

Acayucan 2020 tiene codificación concurrente en la propia lista: el mismo alcalde/fecha figura como atentado y secuestro. `main_data` conserva el secuestro. Se marca el conflicto y se exporta una sensibilidad que excluye ese caso: nueve ataques FORTASEG. Nacionalmente `main_data` conserva 150 ataques (85+65), pues además no retiene tres ataques distintos que comparten municipio-año con otro. Así se explica la cifra 65 del comentario del coautor; la cifra 64 de su reporte no queda certificada por estos archivos. La lista depositada tampoco reproduce los 163 ataques/138 municipios mencionados en el artículo; se reportan los conteos reproducibles del depósito.

La lista ampliada incluye ataques de intención incierta, según el README. Arroja doce registros FORTASEG en 2016–2020. En 2021 la principal registra cero entre beneficiarios históricos y la ampliada dos (Guaymas y Moroleón). Cero significa ausencia de registro según esa definición, no ausencia real de violencia. Sólo 2021 está disponible después de la desaparición de FORTASEG. La frecuencia escasa y la sensibilidad a definición aconsejan tratar esta fuente como resultado complementario al evaluar el retiro.

Se validaron unicidad, fechas, cardinalidad, correspondencia entre XLSX/DTA, conservación de las sumas fiscales y firmas de insumos. Otro cálculo independiente desde el Excel reprodujo los conteos y denominadores. Evidencia: `Datos/processed/diagnostics/lee_fortaseg_2026_10_27/validacion.json`.

## UCDP: cobertura geográfica y trayectoria

El filtro municipal exige ADM2 observado y precisión espacial 1–3. Conserva 56,110 de 149,132 muertes del propio extracto, y excluye 93,022 (62.4%). Muchos registros excluidos son agregados estatales. No se deben asignar a municipios por centroides, repartir proporcionalmente ni interpretar su ausencia como cero violencia.

| Periodo | Muertes en extracto completo | Retenidas en filtro municipal | Retenidas (%) |
|---|---:|---:|---:|
| 2011-2015 | 23,245 | 7,966 | 34.27 |
| 2016-2020 | 49,197 | 13,279 | 26.99 |
| 2021-2025 | 57,516 | 21,374 | 37.16 |

Son proporciones dentro del extracto recibido, no una estimación de cobertura de toda la violencia real. UCDP registra violencia organizada bajo sus criterios de inclusión, no todos los homicidios ni todos los delitos. La versión GED 26.1 aparece en las figuras; no se autenticó el extracto contra la descarga oficial. Un archivo PRIO separado no resuelve esa procedencia. La geografía histórica, los alias provisionales y los registros no asignables siguen documentados.

Las seis medias impresas de eventos y muertes se reproducen al redondeo con periodo previo 2007–2015, programa 2016–2020 y posterior 2021–2025. En conjunto, 7/9 etiquetas coinciden; dos porcentajes de presencia de eventos presentan diferencias pequeñas. Se requiere el script que generó las figuras para certificar ventanas, porcentajes y pruebas. No se alteró el mapa para obtener coincidencia ni se certificaron los p de Wilcoxon.

En la reconstrucción estricta de los 354 municipios, los eventos medios pasan de 0.37 en 2016 a 4.77 en 2020, antes del retiro. En 2025 son 7.61. Las muertes medias pasan de 13.73 en 2020 a 8.70 en 2025. Un promedio posterior mayor que el promedio del programa puede coexistir con descenso desde 2020/2021. Esta trayectoria no aísla un quiebre atribuible a la abolición.

## Lectura de las restantes gráficas

- Wilcoxon pareado contrasta rangos de cambios municipales, no identifica causalidad ni equivale directamente a probar las medias aritméticas dibujadas. Holm corrige multiplicidad dentro de una familia, no selección del programa, shocks comunes ni dependencia espacial.
- La correlación positiva asignación–eventos puede reflejar focalización y tamaño municipal. Montos nominales y conteos totales deben distinguirse de intensidad fiscal, recursos reales por habitante y tasas. Las observaciones repetidas requieren inferencia que reconozca el municipio y la dependencia pertinente. La gráfica ya advierte que no son efectos.
- La figura de correlación declara una fuente oficial de asignaciones, aunque aún no haya recibido nuestro panel. En la carpeta descargada no se incluyó la tabla de asignaciones que alimentó esa gráfica ni el script de extracción/figuras UCDP. Hay que recuperar esos insumos para conciliar padrones, montos y el rho impreso. No asumir que desconocer nuestro panel implica que el coautor no consultó ninguna asignación.
- Seleccionar los 20 municipios por violencia posterior produce una muestra elegida según el resultado. Es una ilustración de casos, no una prueba de robustez independiente. No usar esa selección para estimar el retiro.
- Lee y Votar entre Balas tienen definiciones, fechas y coberturas distintas y fuentes parcialmente compartidas. No concatenar series ni interpretar discrepancias como validación independiente o ausencia de efecto.

## Propuesta concreta para continuar

1. Compartir el paquete público de asignaciones y fijar el contraste de retirada: asignados en 2020, anteriores y nunca asignados separados. Acordar previamente la población objetivo y el estimando.
2. Conservar el paquete original de Lee ya recuperado y resolver la codificación concurrente de Acayucan. Sigue pendiente recuperar el script de extracción/figuras de UCDP. Reconciliar el lugar del ataque frente al municipio gobernado, roles, eventos/víctimas, fronteras históricas y cambios de captura.
3. Usar los datos nuevos como resultados complementarios y diagnósticos del contrafactual, junto a mortalidad/crimen oficial y ajuste fiscal. No sustituir el resultado o la muestra según el p menor. Estimar sólo después de congelar definiciones, ventanas y familia de pruebas.
4. Mantener ajuste fiscal/capacidades como posibles respuestas o mecanismos, sin controlarlos mecánicamente al estimar un efecto total del retiro. Las amenazas de soporte y tendencias de los análisis anteriores siguen pendientes.
5. Aprovechar la mentoría para decidir si la pregunta causal puede sostenerse para una población local o más acotada. Un efecto diferencial municipal bajo supuestos no equivale al efecto nacional total.

## MPSA

La convocatoria oficial fija el 27 de octubre de 2026 para propuestas generales. La conferencia será del 1 al 4 de abril de 2027, híbrida en Chicago y virtual. El abstract permite 1,500 caracteres con espacios; no se carga un paper completo al proponer. No se confirmó la hora límite. Las restricciones por nivel profesional y sección deben revisarlas los autores.

El borrador suministrado no debe presentar FORTASEG como experimento natural ni concluir que el presupuesto carece de efecto. La alternativa en `output/coauthor_2026_10_26/mpsa_abstract_proposed.txt` conserva una pregunta evaluable y explicita los supuestos. No se ha enviado nada.

## Reproducción y archivos

- `Codigo/04_analysis/74_coauthor_ucdp_data_audit.R`: UCDP, llaves, padrones y exportación pública; 26/26 comprobaciones.
- `Codigo/04_analysis/75_coauthor_political_data_audit.py`: Votar/Excel/Lee agregado; 23/23 comprobaciones.
- `Codigo/05_figures_tables/76_coauthor_data_audit_figures.R`: dos figuras diagnósticas nuevas.
- `Codigo/05_figures_tables/77_coauthor_exploration_notebook.py`: cuaderno acompañante que reconstruye las cifras desde los CSV y guarda salidas ejecutadas, sin volver a estimar los modelos previos.
- `output/coauthor_2026_10_26/README.md`: diccionario y límites del paquete de asignaciones.
- `output/coauthor_2026_10_26/fortaseg_public_assignments.zip`: archivos públicos y diccionario listos para compartir; no se han enviado.
- Los CSV/Parquet de UCDP y CSV políticos se guardan en subdirectorios nuevos de `Datos/processed/diagnostics/`. No son nuevos insumos causales aprobados.
- Las firmas y validación final se registran separadamente. Las pruebas correctas certifican cálculos, no supuestos causales.

## Fuentes primarias y documentación

- [UCDP GED Codebook 26.1](https://ucdp.uu.se/downloads/ged/ged261.pdf).
- [Lee, JDE 2026, DOI10.1016/j.jdeveco.2026.103817](https://doi.org/10.1016/j.jdeveco.2026.103817).
- [Versión actual del autor, 20/04/2026](https://seunghunlee918.github.io/research/Mexico_Mayors.pdf).
- [Votar entre Balas](https://votarentrebalas.datacivica.org/) y diccionario/metodología incluidos en la carpeta cruda suministrada.
- [Fechas MPSA](https://www.mpsanet.org/conference/important-dates-and-deadlines/) y [requisitos](https://www.mpsanet.org/conference/submission-guidelines/).

Las referencias nuevas se documentan aquí sin modificar la bibliografía ni el manuscrito previos. La falta de un salto causal establecido sigue siendo un resultado del estado de identificación, no evidencia de que el programa tuvo efecto cero.
