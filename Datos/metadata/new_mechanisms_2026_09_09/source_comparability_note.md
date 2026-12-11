# Fuentes nuevas para mecanismos: corte 2026-09-09

## Dictamen y alcance

Se recuperaron cinco paquetes oficiales nuevos de CNGMD 2025 con microtablas municipales, diccionarios y catálogos. Permiten construir gasto de seguridad de **2023 y 2024** y capacidades al cierre de **2024**. La edición del censo no es el año de resultado. La ampliación es viable, condicionada a conservar códigos de respuesta, auditar valores extremos y documentar los cambios de universo. No se estimaron efectos, no se modificaron los paneles existentes ni el manuscrito/PDF preservado.

La evidencia nueva permite contrastar mecanismos de recursos, personal, certificación y capacitación; no recupera el puntaje completo de asignación FORTASEG ni resuelve por sí sola la exclusión del instrumento o la historia previa del umbral.

## Procedencia y disponibilidad

- [Programa CNGMD 2025](https://www.inegi.org.mx/programas/cngmd/2025/): configuración actual incluye datos abiertos; la copia antigua del repositorio no los incluía.
- [RNM, catálogo 1151](https://www.inegi.org.mx/rnm/index.php/catalog/1151), [diccionario](https://www.inegi.org.mx/rnm/index.php/catalog/1151/data-dictionary), [materiales](https://www.inegi.org.mx/rnm/index.php/catalog/1151/related-materials): referencia 2023–2024; levantamiento 9 de junio–17 de octubre de 2025. El registro del recurso CSV identifica 30 de junio de 2026. El informe de resultados es de marzo de 2026.
- [Cuestionario 2025, módulo 3 sección I](https://www.inegi.org.mx/contenidos/programas/cngmd/2025/doc/cngmd_2025_m3s1.pdf), [2023](https://www.inegi.org.mx/contenidos/programas/cngmd/2023/doc/cngmd_2023_m3s1.pdf), [2021, módulo 3 completo](https://www.inegi.org.mx/contenidos/programas/cngmd/2021/doc/cngmd_2021_m3.pdf). Las tres ediciones usan módulo 3; cambian numeración, organización y algunas preguntas.

Los archivos nuevos se conservan en `Datos/raw/fortaseg/new_mechanisms_2026_09_09/`. El manifiesto `fetch_manifest.json` registra URL, tamaño, tipo, SHA256 y, cuando se retuvo, respuesta HTTP. Los cinco ZIP pasaron verificación CRC. El inventario municipal de la API actual tiene 130 archivos: `idBiinegi=3430`, `proyecto=0`, `tipodocto=12`. La configuración oficial `cngmd2025_pestanadata_current.js` y el código del componente de descargas explican esos parámetros. La consulta con `proyecto=3430` devolvió error y se conserva como evidencia, sin usarla como prueba de ausencia de datos.

Paquetes descargados, exclusivamente para los mecanismos seleccionados:

| Archivo ZIP, prefijo común `conjunto_de_datos_` | Bytes | Contenido utilizado |
|---|---:|---|
| `rec_presu_sp_cngmd2025_csv.zip` | 2,455,476 | P124–P130: presupuesto y aportaciones |
| `aplicabilidad_m3s1_cngmd2025_csv.zip` | 1,945,251 | Situación institucional y aplicabilidad |
| `rec_huma_sp_cngmd2025_csv.zip` | 9,928,948 | Personal y organización policial |
| `fortalec_polic_cngmd2025_csv.zip` | 5,314,006 | Evaluaciones, CUP y capacitación |
| `estruc_orga_infra_sp_cngmd2025_csv.zip` | 5,116,479 | Vehículos e infraestructura |

Los tabulados estatales 2025 ya existían en `Datos/raw/cngmd/cngmd_2025_tabulados/`; no se duplicaron. Los cinco paquetes municipales no estaban en el inventario revisado. El antiguo archivo `cngmd_2025_archivos_api.json` con `[]` ya no describe la disponibilidad actual.

## Contrato de ingestión

Leer **todas las columnas como cadenas**, sin convertir automáticamente `NA` ni campos vacíos. Los CSV nuevos contienen `cvegeo` de cinco caracteres y `cve_ent`/`cve_mun` de dos/tres; se verificó su concatenación en las 13 tablas auditadas. Las ediciones anteriores usan `ubicageo_c` o `ubicageo_f`, a veces sin cero inicial: rellenar a cinco dígitos antes de unir. No usar nombres municipales como llave.

En tablas financieras, `aniorefe_d`: **1 = 2023; 2 = 2024**, según `catalogos/aniorefe_d_cngmd2025.csv`. El catálogo también contempla 3 no identificado y 9 no especificado; no aparecen en P124/P125. La llave de esas tablas es `(cvegeo, aniorefe_d)`; cada una tiene 4,956 filas = 2,478 municipios por dos años, sin duplicados y con llaves coincidentes.

Los importes y conteos admiten números, `NA` (no aplica), `NSS` (no cuenta con elementos para responder), `ND` (información no disponible), `NP` (no publicable), `NULL` y blancos. **Cero observado no equivale a cualquiera de esos códigos.** No convertir NSS/ND/NP en cero. Para cantidades condicionadas por una pregunta binaria, `rnsnni1=2` permite identificar ausencia declarada del concepto; el valor numérico derivado puede ser cero sólo conservando ese estatus. `rnsnni1=0` indica no aplica, no una respuesta negativa ordinaria. Los otros códigos del catálogo son 1 sí, 9 no identificado, 96 confidencial, 97 sin elementos y 98 no disponible.

El script 48 contiene reglas particulares para categorías residuales y ceros estructurales. No trasladarlas sin comprobar el universo de cada tabla nueva. Un campo residual vacío puede contribuir cero a una **comprobación contable explícita** cuando todos los capítulos son numéricos; eso no autoriza imputar cero a presupuestos o personas faltantes.

## Correspondencias entre ediciones

Todos los miembros indicados están bajo `conjunto_de_datos/`, con sufijo `_cngmdAAAA.csv`; sus diccionarios bajo `diccionario_de_datos/`. El archivo `cngmd2025_schema_contract.csv` da columnas y llaves completas de las 13 tablas auditadas.

| Concepto | Edición 2021 (2020, salvo gasto) | Edición 2023 (2022, salvo gasto) | Edición 2025 (2024, salvo gasto) | Juicio |
|---|---|---|---|---|
| Gasto ejercido anual | P73 `presup3`, 2019/2020 | P99 `presup3`, 2021/2022 | P124 `presup3`, 2023/2024 | Concepto central comparable; calidad numérica pendiente |
| Nómina, operación y capital | P74a/b `capobg1:9` | P100a/b `capobg1:9` | P125 `capobg1:9`, `capobgne`, año en filas | Nómina capítulo1000; operación2000+3000; capital5000+6000, conservar composición no especificada |
| Personal total institucional | P3 `opasextt` | P4 `graojtt` | P22 `sexostt`, por `gradorga_b` | Sumar categorías disjuntas, no subtotales dobles; incluye personal no policial |
| Corporaciones/administración | P3 por organización | P4 por organización | P31 `graojtt`, por `orgapoli_i` | Necesita puente explícito de categorías; no etiquetar todo personal como policías |
| Evaluación de control de confianza | P13a `evacsxtt`, `evacsxs1` | P17a `esevsett`, `esevses1` | P36, `evaluati_a=1`, mismas dos columnas; P37a permite contraste por corporación | Denominador: personal obligado, no toda la institución |
| CUP vigente | P15 `sexostt` por corporación | P20 `sexostt` total | P40 `sexostt` total; P41 por corporación | Comparabilidad conceptual buena; conservar no aplica y denominador policial |
| Acciones y personas capacitadas | P16 filtro + P17 `accfor1`, `accfor2`, `opasextt` | P22 `rnsnni1`, `acfoic1`, `acfoic6`, `sexostt` | P42 mismas columnas de 2023 | Flujo anual; total de personas únicas por instrucción, no participaciones |
| Vehículos | P92 `vehfuntt`, expresamente en funcionamiento | P119 `vehicttt` | P18 `vehicttt` | Ruptura 2020→2022: no principal sin puente; 2022→2024 más próximo |

En P22 2025 la llave es `(cvegeo, gradorga_b)`, 39,648 filas, 16 categorías observadas por municipio. El catálogo contiene además código99; no presumir su presencia. En P31 es `(cvegeo, orgapoli_i)`, 22,302 filas, nueve categorías por municipio. Para corporaciones policiales, categorías11–14; dirección21 (mandos) y22 (administración); apoyo30;40 no identificado y99 no especificado. La institución total suma categorías, pero una medida de policías debe mantener su universo específico y exponer la parte no clasificada.

P36 tiene 7,434 filas, tres tipos de evaluación por municipio. **Filtrar `evaluati_a=1`**, porque sumar los tres tipos triplicaría personas obligadas en muchas localidades. `esevsett` es total obligado y `esevses1` aprobado vigente. CUP P40, capacitación P42 y vehículos P18 tienen una fila por municipio.

### Interpretación fiscal

Los cuestionarios 2021 P73 p53, 2023 P99 p115 y 2025 P124 p150 incluyen en el ejercido la cantidad del presupuesto aprobado y aportaciones estatales, federales y privadas. Es gasto total de la institución, **no gasto financiado exclusivamente con recursos propios municipales**. No sumar de nuevo P126/P128/P129 a `presup3`. P128 desglosa FORTAMUN, FASP, FOFISP y otras aportaciones federales; permite explorar composición y sustitución financiera, sin inferir una ministración específica de FORTASEG.

Para cantidades reales, deflactar cada año nominal antes de promediar, con el deflactor del panel y base2020 documentada; usar el denominador poblacional elegido en el diseño, manteniéndolo fijo en los contrastes. El archivo bruto no contiene pesos constantes ni tasas por habitante.

### Capacitación: corrección documental

Los cuestionarios **2021 P17 p22, 2023 P22 p40 y 2025 P42 p67** instruyen contar una sola vez a quien concluyó más de una acción durante el año. La repetición se permite en los cuadros por **tema** (por ejemplo2021 P18), que no son el total seleccionado en el script48. Por tanto, la cautela previa de que el total puede contar repetidas participaciones no está respaldada por las instrucciones de estas tres preguntas. Debe corregirse en la documentación de la futura extensión y revisarse cualquier narrativa que la use; no se alteró el PDF preservado.

Las tres ediciones excluyen acciones del Programa Rector de Profesionalización. Las ediciones2023/2025 también excluyen expresamente evaluaciones de control, competencias y desempeño. No usar capacitación general como sustituto de CUP, formación inicial ni acreditación PRP. Un cero de acciones concluidas condiciona el campo de personas; conservar el filtro y evitar cocientes cuando el denominador sea cero o desconocido.

### Vehículos

2021 P92 p68 pide vehículos en funcionamiento y excluye fuera de servicio/no asignados. 2023 P119 p138 y 2025 P18 p35 no repiten esa exclusión; distinguen bicicletas, drones y otros tipos, además de categorías vehiculares anteriores. P18 considera cualquier posesión y recursos para movilizar personal/equipo. El total no garantiza un stock de patrullas operativas comparable2020–2024. Se recomienda mantenerlo como mecanismo secundario y estudiar un subconjunto de tipos comunes, sin presumir que esto resuelve el cambio de funcionamiento.

## Perfil y alertas verificadas

El archivo `cngmd2025_source_audit.json` contiene perfiles por columna, códigos, llaves y controles contables. La auditoría ejecutada verificó 13 tablas, sin duplicados de llave ni errores de clave geográfica y con los cinco ZIP íntegros.

| `presup3` | 2023 | 2024 |
|---|---:|---:|
| Numérico positivo | 1,407 | 1,620 |
| Cero observado | 13 | 7 |
| NSS | 472 | 269 |
| NA | 585 | 581 |
| ND | 1 | 1 |

La fuerte diferencia de disponibilidad entre2023 y2024 puede cambiar la muestra de contrastes. Reportar por lado del umbral la observabilidad, continuidad de la respuesta y retención de muestras completas; la falta de respuesta no es un resultado de gasto cero. No restringir silenciosamente a instituciones existentes en2024: esa condición puede ser posterior al tratamiento.

La pregunta de aplicabilidad PAp1 distingue1,573 municipios con institución propia,324 con institución y participación conjunta,91 atendidos por otras instituciones,3 por cuerpos comunales autogestivos,400 por cuerpos comunales adscritos a otras áreas municipales y23 sin esos proveedores. Hay16 no aplica (CDMX),45 no identificado,2 otra situación y1 ND. Los recursos de cuerpos comunales no deben confundirse automáticamente con cero recursos institucionales. El universo2025 incorpora claves nuevas24059 Villa de Pozos,25019 Eldorado y25020 Juan José Ríos respecto a2023. Documentar cambios territoriales y correspondencias con municipios padres antes de unir con población histórica/tratamiento.

**Alerta contable:** entre2,786 municipio-año con nueve capítulos numéricos y residual vacío o numérico, Unión de San Antonio (14109),2023 presenta capítulos que exceden `presup3` por1,215,366,223 pesos. Se usó tolerancia de un peso para el diagnóstico. Conservar total y capítulos publicados; no reconstruir el dato a partir de una hipótesis de error de captura.

**Alerta de magnitudes:** Tepic (18017) reporta16,528,826,330 pesos de gasto2023 y18,266,626,194 en2024. Escuinapa (25009) reporta5,245,113,788 y5,434,079,820; Etchojoa (26026),2,636,171,443 y3,020,728,858. Son valores brutos publicados, no cifras corregidas. El cuadre interno por capítulos no basta para validar su escala: Tepic y Etchojoa cuadran; Escuinapa presenta capítulos NSS y todo en no especificado. Contrastar con EFIPEM/cuentas públicas y definir reglas de alerta por unidades y coherencia antes de mirar resultados. No dividir por100, recortar extremos ni excluir localidades buscando significancia.

## EDR2025 y replicación temporal

Al corte, INEGI publicó [resultados anuales preliminares2025](https://www.inegi.org.mx/app/saladeprensa/?p=3358): homicidios el3 de agosto de2026 y defunciones generales el7 de agosto. La [consulta OLAP oficial](https://www.inegi.org.mx/sistemas/olap/Proyectos/bd/continuas/mortalidad/MortalidadGeneral.asp) advierte que2025 está disponible sólo en vistas de defunciones registradas y accidentales/violentas, pendiente la confronta con Salud; anuncia cifras definitivas para10 de noviembre de2026, consistente con el [calendario SNIEG](https://snieg.inegi.org.mx/calendario_iin_2026/).

Las consultas actuales de la API del programa3358 arrojan13 archivos abiertos y11 archivos de microdatos, ambos con último año2024. Se guardaron `edr_open_data_api_current.json`, `edr_microdata_api_current.json`, configuración y avisoOLAP. No se recuperó un CSV municipal2025 ni se da por disponible una base de registros individuales2025. El panel actual debe conservar2024 definitiva; una extracciónOLAP2025 necesitaría auditar municipio de ocurrencia/residencia, año de registro/ocurrencia, cobertura y códigos desconocidos, y etiquetarse como validación preliminar separada. No mezclarla silenciosamente con microdatos definitivos.

## Propuesta de extensión reproducible

1. Añadir un constructor separado que lea los ZIP nuevos directamente como cadenas y produzca un panel anual financiero2019–2024 y stocks2020/2022/2024, con origen y estatus por medida. Conservar el constructor48 y los resultados previos.
2. Fijar antes de estimar un bloque pequeño de mecanismos: gasto ejercido real, nómina real, personal policial, CUP/control vigente y capacitación general; decidir el denominador de cada razón. Evitar meter total institucional y todas sus desagregaciones como hallazgos independientes sin ajuste por pruebas múltiples.
3. Validar cambios geográficos, observabilidad, consistencia contable y magnitudes. Mantener datos publicados y banderas; reportar sensibilidades de calidad definidas por fuente y unidades. Para2023–2024, separar retención de años completos de disponibilidad de un solo año.
4. Estimar sólo después de ese control una extensión temporal consistente con el estimando, ancho de banda y periodos previamente fijados. Las capacidades2024 son mecanismos intermedios y no deben controlarse como covariables predeterminadas en el efecto total sobre violencia.
5. Preservar el PDF actual; documentar la nueva disponibilidad, rectificar la definición de capacitación y presentar nuevos resultados únicamente cuando el constructor y los diagnósticos estén validados.

Reproducir auditoría desde la raíz: `python3 Codigo/01_download/audit_cngmd2025_sources_2026_09_09.py`. Sólo usa la biblioteca estándar; lee datos crudos y escribe JSON/CSV de metadatos. No estima regresiones ni produce figuras de efectos. Validación realizada: ejecución completa, llaves, concatenación, códigos de año, comparación de universos, CRC/SHA256 y comprobación total-capítulos. Queda pendiente la corroboración externa de magnitudes y el puente final de personal por organización entre ediciones.

## Addendum: edición2019 y posibilidad de un periodo previo2018

Se revisó el paquete **ya existente** `Datos/raw/cngmd/cngmd_2019_by_module/m3/recursos_sp_cngmd2019_csv.zip`, su diccionario y el [cuestionario2019 oficial, módulo3](https://www.inegi.org.mx/contenidos/programas/cngmd/2019/doc/cngmd_2019_m3.pdf). La ruta del cuestionario se obtuvo del árbol documental del programa, guardado en el directorio nuevo. El paquete aporta **2018 únicamente; no2017**. La mención a archivosDBF en su diccionario es nomenclatura del esquema: los miembros disponibles y auditados sonCSV.

| Miembro2019 | Llave | Variable | Referencia/uso |
|---|---|---|---|
| `conjunto_de_datos/recursos_cngmd2019.csv` | `ubic_geo` | `totalca4` | Presupuesto ejercido durante2018, pregunta22 |
| mismo | `ubic_geo` | `totalca5` | Parte del presupuesto ejercido aportada por Gobierno Federal, pregunta24; no sumar de nuevo |
| mismo | `ubic_geo` | `totalca1` | Personal destinado a seguridad al31 de diciembre de2018, pregunta1 |
| `conjunto_de_datos/presucap_cngmd2019.csv` | `ubic_geo` | `capobg1:9`, `capobgne` | Capítulos del ejercido2018; `capobg1` es nómina |
| `conjunto_de_datos/perssegu_cngmd2019.csv` | `ubic_geo,orgapoli` | `sexostt` | Desglose del personal2018 por organización; no sumar además `totalca1` |

Las primeras dos tablas tienen2,463 filas y municipios únicos. La de personal tiene22,167 filas, nueve categorías por municipio y llave única. `ubic_geo` conserva cinco dígitos. Para gasto, hay1,911 respuestas numéricas,475NSS,56NA y21ND; para personal,2,366 numéricas,20NSS,56NA y21ND. Los códigos no numéricos deben conservarse como en las ediciones posteriores.

**Alcance fiscal.** La pregunta22, p15, solicita gasto de instituciones cuya función principal era seguridad e incluye expresamente fondos federales. Excluye procuración de justicia y sistema penitenciario y exige pesos, sin multiplicar por miles/millones. Por tanto, es defendible usar2018 como diagnóstico previo de gasto/nómina institucional. No obstante, la instrucción no enumera por separado aportaciones estatales/privadas como2021/2023/2025; no afirmar identidad completa de captación de esas fuentes. La pregunta23 exige que capítulos sumen el total;24 identifica una parte federal del total, no un ingreso adicional.

**Alcance del personal.** Las preguntas1–2, pp7–8, recogen total y desglose con corporaciones, dirección administrativa y apoyo. En2019 `orgapoli=1:5` son corporaciones,6 mandos,7 administración,8 apoyo y9 no especificado; la categoría4 identifica agencia municipal, cuya correspondencia posterior exige revisión. La instrucción general4, p6, excluye normalmente personal estatal/federal, pero manda considerar personal **estatal y municipal bajo mando único**. Ese tratamiento no debe confundirse con la institución exclusivamente municipal del esquema posterior. Hay una amenaza de comparabilidad en municipios cuyo proveedor cambió. Usar2018 como diagnóstico señalado de cobertura; no imponer sin revisión el mismo universo que2020–2024.

**Límite en certificación/capacitación.** `totalca3`2019 son personas que aprobaron evaluaciones realizadas durante2018, no stock de control aprobado vigente. `perscapa`/`cantdest` son cuadros por temas y pueden duplicar personas. `instcapa` se refiere a capacitación en instituto municipal u homólogo y no al total de personas únicas de formación general de2021P17/2023P22/2025P42. No fabricar un2018 de CUP/personas únicas a partir de esos conceptos diferentes.

El archivo de auditoría añade `legacy2019_reference2018` con SHA256, llaves y perfiles. No se estimaron efectos ni se añadió este periodo a ningún panel: su incorporación debe quedar fijada en el plan como diagnóstico con advertencia de medición, antes de observar su significancia.
