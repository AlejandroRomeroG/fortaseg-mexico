# Lectura crítica del diseño propuesto por el análisis PAE 2018

Verificación: 9 de septiembre de 2026. Fuente: [informe oficial del análisis de factibilidad U007](https://www.gob.mx/cms/uploads/attachment/file/708927/Analisis_factiblidad_U007_190919_smi.pdf), copia local `Datos/raw/fortaseg/rd_research_2026_09_09/assignments/factibility2018_cms__Analisis_factiblidad_U007_190919_smi.pdf`, SHA256 `fa4dc2c8802ec60bbc7d185414a95191505fd86a74a980aa2a494b9d6419e2db`. Se revisaron completamente las páginas pertinentes 46–67 y los cuadros/fuentes del resto del documento; se verificaron visualmente las páginas 52, 58, 59 y 70. Numeración física de 1 a 77.

**Conclusión de la auditoría:** el documento ofrece una teoría de cambio y una propuesta de evaluación de resultados, pero no contiene un RDD o DID estimado ni un protocolo suficiente para atribuir causalmente la desaparición de FORTASEG. Su principal contribución nueva al proyecto es documental: permite identificar archivos históricos concretos y el área que acompañó la evaluación. No suministra scores digitalizables ni resultados causales que puedan incorporarse al paper.

## Qué propone y qué contiene

| Páginas | Contenido comprobado |
|---|---|
| 2 | La sigla DRD aparece en el glosario; no se desarrolla después una regresión discontinua. |
| 46–47 | Cadena de recursos, profesionalización, certificación y fortalecimiento policial; indicadores de evaluaciones y formación. |
| 53; 55–56 | Considera factibles técnicamente los componentes de confianza y profesionalización, pero desaconseja la evaluación de impacto por transformación institucional y costo/utilidad. |
| 58–59; 66 | Propone comparar receptores continuos 2016–2018 con nunca receptores, grupos del mismo tamaño próximos al corte. El índice de resultados IFI suma porcentajes de confianza, competencias, desempeño y formación inicial. |
| 53 | Alega ausencia de contaminación sobre certificación policial por la naturaleza del resultado. No presenta una prueba empírica. |
| 61; 67 | Alude a descriptivos y pruebas de medias anteriores, sin una tabla de esas estimaciones identificable en el archivo disponible. |

El IFI de resultados es distinto del índice de elegibilidad. El documento no fija una ventana numérica, score/corte observado, fórmula de estimación, errores estándar, prueba de primera etapa, discontinuidades previas ni tendencias paralelas. No publica valores municipales del IFI.

## Valoración metodológica del proyecto —inferencias propias—

1. **La regla de comparación propuesta no identifica por sí sola un efecto.** Seleccionar municipios que permanecieron tratados durante tres años condiciona la muestra en una trayectoria de tratamiento. Cuando el programa puede afectar variables que entran en la elegibilidad posterior, esa trayectoria puede depender de resultados previos del propio tratamiento. La comparación cerca de un corte de un año no corrige automáticamente esta selección. Igualar tamaños de grupos tampoco garantiza comparabilidad.

2. **La afirmación sobre ausencia de contaminación es limitada.** Una intuición sobre certificaciones individuales no prueba ausencia de cooperación policial, movilidad de personal o desplazamiento de delitos. Tampoco prueba la exclusión necesaria para interpretar la elegibilidad como instrumento de recursos recibidos. Para la retirada de 2021 hay que estudiar además si otras transferencias, arreglos policiales o políticas cambian discontinuamente en el mismo margen.

3. **Diferencias de nivel no equivalen a tendencias no paralelas.** La heterogeneidad institucional descrita en el informe justifica examinar trayectorias; no basta para aceptar o rechazar un DID. En una diferencia de discontinuidades se requiere que la evolución contrafactual del salto sea estable en ausencia de la retirada. La calidad de las bases tampoco verifica ese supuesto.

4. **La decisión administrativa de no contratar una evaluación futura no impide una evaluación retrospectiva.** El rediseño que preocupó a los evaluadores es precisamente parte del contexto que nuestro estudio debe separar. No corresponde citar su conclusión circunstancial como demostración de imposibilidad estadística de estimar efectos después de 2021.

5. **El IFI sería un resultado intermedio y exigiría una definición propia reproducible.** Sumar cuatro porcentajes impone pesos iguales y permite que un componente compense otro. No mide la proporción que cumple simultáneamente todos los requisitos de certificación. Si se usa, deben fijarse denominadores, ventanas, definición de evaluado frente a aprobado, faltantes y cambios de plantilla. Para el paper resulta más claro empezar por componentes comparables que introducir un índice sólo porque esté mencionado en esta fuente.

6. **El archivo histórico no resolvería automáticamente la retirada.** Un score de 2018 podría identificar, bajo supuestos, consecuencias de la asignación de 2018. Usarlo para instrumentar exposición en 2020 exige una primera etapa relevante y justificar que no afecta el cambio posterior a 2021 mediante acumulación de capacidades, persistencia de recursos u otras vías previas. Restar periodos elimina saltos constantes, no efectos previos que siguen evolucionando.

## ¿Hay números o archivos que permitan reconstruir el score?

Se inventariaron los seis cuadros identificados: comparación programática (p. 15), árbol de problemas/objetivos (p. 30), ponderaciones normativas de 2016/2018 (p. 34), MIR y teoría de cambio (pp. 39–40), destinos de gasto (p. 42) y variables de la teoría de cambio (p. 47). El gráfico de p. 46 es una cadena de resultados y el esquema de p. 60 organiza actividades. La página 23 contiene presupuesto nacional. Ninguno es una nube de puntos del score, densidad, tabla municipal de elegibilidad, coeficientes RD/DID o serie tratada/comparación.

`pdfinfo -url` detectó 15 anotaciones con enlaces —11 URLs distintas—, ninguna a Excel/CSV ni a las bases citadas en p. 70. La extracción del texto también recupera enlaces no anotados a portales generales y material teórico; ninguno identifica un libro de elegibilidad. `pdfdetach -list` encontró cero adjuntos. El inventario de anotaciones está en `rd_pae2018_pdf_links_2026_09_09.csv`; se documenta el destino literal y no se afirma haber visitado esos enlaces generales.

Las búsquedas exactas por nombre del informe, fórmula de elegibilidad, fórmula de distribución, IFI y pruebas de medias remitieron al propio informe o a material normativo/municipal distinto. No se localizó una versión adicional con tablas o los libros nacionales. Esto no demuestra que no existan en otro expediente o archivo; los dos enlaces CMS recuperados entregaron el mismo SHA256.

## Fuentes siguientes que sí guardan relación con 2021

- **Capacidades policiales municipales:** el [cuestionario CNGMD 2021, módulo 3](https://www.inegi.org.mx/contenidos/programas/cngmd/2021/doc/cngmd_2021_m3.pdf) debe leerse por año de referencia: sus existencias al cierre de 2020 son pretratamiento. El [CNGMD 2023](https://inegi.org.mx/programas/cngmd/2023/default.html) cubre principalmente 2022, con algunas preguntas sobre 2021 o el momento del levantamiento. Puede aportar mecanismos posteriores si las variables comparan la misma población de policías y reglas de medición. Los cuestionarios, diccionarios y datos abiertos deben auditarse antes de armar un panel; no se han incorporado aquí.
- **Expediente de seguimiento PAE 2018 en DGP:** las bases de elegibilidad, distribución y sustitutos, junto con versiones y diccionarios, permitirían evaluar la asignación histórica. La evidencia de existencia, páginas y rutas está en `rd_online_assignment_evidence_2026_09_09.csv`. Consultar este expediente es un paso de recuperación de fuentes; no sustituye un diseño sobre 2021.
- **Asignación frente a flujo y ejecución:** mantener la etiqueta actual de asignación/convenio 2020. Los libros de metas, ministraciones y ejecución son conceptos distintos; no se debe redefinir el tratamiento para producir una discontinuidad mayor.

La extensión empírica inmediata que esta lectura respalda es comprobar mecanismos de recursos y capacidades medidos de forma comparable antes/después de 2021, dentro de un diseño declarado y con diagnósticos de validez. No respalda ampliar una búsqueda de significancia ni presentar la propuesta PAE como validación externa del diseño.
