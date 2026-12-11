# Ampliación documental: reglas DOF, oficios y bases históricas

Fecha de consulta: 9 de septiembre de 2026. Esta ampliación documenta la búsqueda posterior a la auditoría institucional y al gate de asignación de 50 mil habitantes. No estima efectos sobre resultados.

## Resultado verificable

Se recuperaron nuevamente los cinco documentos normativos oficiales de 2016 a 2020 mediante SIDOF, con respuesta HTTP 200 y contenido de los lineamientos. No se recuperó de esos cinco documentos un archivo de cálculo con el universo completo de elegibilidad. Un informe oficial de evaluación, recuperado en paralelo por la auditoría de asignaciones, sí documenta que el evaluador examinó bases Excel completas de 2016–2018. Este hallazgo cambia la precisión de la ruta de búsqueda, pero todavía no permite calcular el índice histórico.

## Reglas anuales y archivo preservado

Captura: `Datos/raw/fortaseg/rd_research_2026_09_09/dof_rules/20260909T182851Z/`.

Inventario: `dof_rule_download_inventory.csv`, dentro de esa carpeta. Contiene URL solicitada/final, instante UTC, código HTTP, tamaño, SHA-256, ruta local, copia previa, comparación de bytes, estructura de asignación y error. Cada descarga conserva además cabeceras HTTP, texto extraído y enlaces encontrados. Las copias crudas anteriores se conservaron.

| Ejercicio | Publicación | Fuente oficial recuperada | Estructura de elegibilidad |
|---|---|---|---|
| 2016 | 20/01/2016 | [SIDOF 5423083](https://sidof.segob.gob.mx/notas/docFuente/5423083) | Índice compuesto, selección principal de 300 y mecanismo complementario. |
| 2017 | 25/01/2017 | [SIDOF 5469803](https://sidof.segob.gob.mx/notas/docFuente/5469803) | Índice compuesto y selección de los primeros 300, con reglas adicionales. |
| 2018 | 25/01/2018 | [SIDOF 5511476](https://sidof.segob.gob.mx/notas/docFuente/5511476) | Índice compuesto y selección de los primeros 300, con reglas adicionales. |
| 2019 | 15/02/2019 | [SIDOF 5550497](https://sidof.segob.gob.mx/notas/docFuente/5550497) | Unión de conjuntos: población, frontera, puerto y turismo. |
| 2020 | 23/01/2020 | [SIDOF 5584605](https://sidof.segob.gob.mx/notas/docFuente/5584605) | Unión de conjuntos: población, desempeño policial, turismo, frontera, conurbación/proximidad y capitalidad. |

Trazas localizables en los textos nuevos: 2016, definición de `IE=A+B+C+D` y selección principal alrededor de líneas 622 y 670; 2017, primeros 300 alrededor de 444; 2018, índice y primeros 300 alrededor de 537 y 585; 2019, conjuntos y unión alrededor de 319–325; 2020, conjuntos y unión alrededor de 518–527. Las fórmulas se consultan junto con las notas y exclusiones de cada anexo: no se trata de cinco aplicaciones idénticas de un mismo índice.

Las cinco capturas nuevas difieren en bytes de las versiones previas tipo `lineamientos_print.html`. Esto es una comparación de representaciones HTML; **no demuestra una reforma ni cambio sustantivo de las reglas**. Algunas ecuaciones aparecen como imágenes externas, cuyos enlaces se preservaron; el texto extraído no reproduce esas imágenes y no constituye una transcripción matemática completa.

Los cinco intentos paralelos con `https://www.dof.gob.mx/nota_detalle_popup.php?codigo=...` fallaron por verificación del certificado del servidor. No se deshabilitó TLS ni se clasificaron los fallos como documentos. El acceso mediante el buscador web también falló para algunos endpoints, aunque la descarga directa SIDOF fue exitosa. Ambos hechos están separados: un fallo de una vía de acceso no implica inexistencia del documento.

Reproducción de la captura: `python3 Codigo/01_download/refresh_dof_rules_2026_09_09.py`. Cada ejecución crea una carpeta fechada nueva y se niega a reutilizar una existente; la disponibilidad y los bytes de las fuentes remotas pueden cambiar. La revisión de las capturas existentes es reproducible sin red con el inventario y sus hashes.

## Enlaces de los dos oficios: puntos 1 a 10

Archivo tabular: `Datos/metadata/rd_research_2026_09_09_response_links.csv`, 16 destinos únicos con documento, página, punto solicitado, ejercicio, función del enlace y alcance probatorio. Los enlaces se transcribieron visualmente de los dos oficios escaneados. Las respuestas comparten los destinos de interés; los folios y las solicitudes siguen siendo distintos.

| Punto | Páginas del PDF | Destino o respuesta | Alcance para identificar RD |
|---|---|---|---|
| 1 | 8 | Cinco enlaces DOF anuales. | Fórmulas, beneficiarios seleccionados y asignación inicial. |
| 2 | 8–9 | No localiza relación de no beneficiarios. | No entrega universo completo de scores. |
| 3 | 9 | Remite a anexos y al [catálogo INEGI](https://www.inegi.org.mx/app/ageeml/#). | Los nombres oficiales requieren cruce de claves y catálogo histórico; INEGI no sustituye elegibilidad. |
| 4 | 9–10 | Remite a variables, fuentes y fechas previstas en los anexos. | Describir la fuente no entrega el valor bruto municipal utilizado. |
| 5 | 10 | Remite a metodología y no localiza documentos independientes con ranking, corte y desempates solicitados. | Conserva el bloqueo del índice aplicado de 2016–2018. |
| 6 | 10–11 | No localiza indicadores individuales de cumplimiento de criterios. | No resuelve las rutas especiales sin reconstrucción adicional. |
| 7 | 11–12 | Explica coordinación estatal y no localiza relaciones independientes de excepciones/sustituciones. | Policía ejercida por el estado no equivale por sí sola a exclusión. |
| 8 | 12–13 | Padrón final en anexos; no localiza motivos individualizados. | Elegibilidad observada no es un score continuo. |
| 9 | 13 | Asignación inicial en anexos; no localiza consolidado de todas las etapas financieras. | Autorizado, convenido, ministrado y ejercido no son intercambiables. |
| 10 | 14–15 | Diez enlaces de convenios/anexos; ofrece consulta de expedientes impresos adicionales. | Potencial para financiación, metas, fechas y ejecución; no prueba que incluyan a no beneficiarios. |

Los diez repositorios del punto 10 se pasaron a la auditoría de asignaciones para verificar acceso y extraer archivos. Un detalle que evita búsquedas fallidas: la URL de anexos 2017 impresa es `...fortaseg2017?idiom=es`, sin guion entre `fortaseg` y `2017`; se preservó literalmente en el CSV. No se normalizó silenciosamente a otro enlace.

## Evidencia histórica de Excel completos

Fuente primaria: SESNSP, *Análisis de factibilidad para llevar a cabo la evaluación de impacto del Programa Presupuestario U007*, elaborado por ONG Contraloría Ciudadana para la Rendición de Cuentas, A.C.; [informe oficial](https://secretariadoejecutivo.gob.mx/work/models/SecretariadoEjecutivo/Resource/1051/1/images/Analisis_factiblidad_U007_190919_smi.pdf). Copia local: `Datos/raw/fortaseg/rd_research_2026_09_09/assignments/factibility2018_cms__Analisis_factiblidad_U007_190919_smi.pdf`; texto extraído adyacente. El PDF contiene 77 páginas físicas, aunque los pies impresos dicen «de 90»; esa discrepancia editorial no se interpreta como recuperación de páginas faltantes.

- **Página 52:** el evaluador dice haber examinado bases de 2016, 2017 y 2018 en Excel, completas para 2,458 municipios, con variables y periodos identificados. La página se corroboró también visualmente; no depende únicamente de extracción automática.
- **Página 61:** describe cobertura de beneficiarios y no beneficiarios, puntuaciones/componentes de elegibilidad, punto de corte y recursos ministrados. Identifica a Dirección General de Planeación y Dirección General de Vinculación y Seguimiento como áreas que debían aportar información a la evaluación.
- **Página 70:** el inventario documental identifica por nombre la base de elegibilidad 2018 (Fórmula 01), la de distribución 2018 (Fórmula 02) y la de municipios sustitutos 2018.
- **Páginas 53 y 55–56:** el informe distingue factibilidad técnica de la conveniencia institucional de evaluar un diseño que estaba cambiando. Su conclusión administrativa negativa no demuestra que todo diseño causal posterior sea imposible. Sus afirmaciones de ausencia de contaminación tampoco validan spillovers o exclusión para outcomes delictivos ni para la retirada de 2021.

**Inferencia limitada:** hay evidencia documental de existencia y examen histórico de esos libros. No se han inspeccionado los libros originales ni comprobado sus filas, fórmulas, scores o conservación actual. El número 2,458 proviene del informe y no se impone al universo reconstruido 2019/2020 de 2,457. El informe permite dirigir una búsqueda documental concreta hacia expedientes de evaluación, entregables, Dirección General de Planeación y copias de trabajo del evaluador. La no localización de DGVS en 2026, acotada expresamente a esa unidad, no cierra por sí sola esas otras rutas.

## Consecuencia para el paper

El índice aplicado de 2016–2018 continúa pendiente de recuperación; encontrarlo abriría un candidato de RD de asignación durante esos ejercicios. No sustituye el tratamiento de 2020 ni identifica automáticamente la abolición de 2021. Para 2019/2020 existe el corte poblacional de 100 mil, y para 50 mil el gate ya ejecutado conserva primeras etapas imprecisas en todos los anchos prefijados. La búsqueda documental amplía lo comprobable; no justifica seleccionar una especificación por significancia.

Comprobaciones ejecutadas: descarga directa de diez endpoints con clasificación de contenido, cinco capturas oficiales válidas, extracción del texto y destinos, lectura visual de enlaces en los oficios, lectura del informe de factibilidad y comprobación visual de su página 52. No hubo contactos con personas, cambios de datos crudos anteriores ni nuevas estimaciones de resultados.
