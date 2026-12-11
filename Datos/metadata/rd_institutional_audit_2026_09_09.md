# Auditoría institucional de RD: FORTASEG y retiro de 2021

Fecha: 9 de septiembre de 2026. Alcance: reglas de asignación, respuestas de transparencia, supuestos de identificación y auditorías existentes. Esta nota no selecciona especificaciones por significancia ni reestima resultados.

## Dictamen

**La falta del índice completo no impide estimar una RD poblacional.** El expediente ya contiene el umbral legal y las proyecciones históricas pertinentes para 2019 y 2020. El obstáculo principal para interpretar un Wald como efecto exclusivo de FORTASEG es la identificación: otras políticas, historias previas de tratamiento y posibles efectos persistentes. La discontinuidad de asignación de 2019 tampoco identifica automáticamente la desaparición de 2021.

## Qué regla existe y qué se puede reproducir

| Ejercicio | Regla y variable de asignación | Evidencia existente | Implicación para RD |
|---|---|---|---|
| 2016-2018 | Índice compuesto y selección principal de los primeros 300, con exclusiones y, en 2016, selección complementaria. | Faltan insumos administrativos para reproducir el índice completo. | RD alrededor del índice/ranking bloqueada. No sustituirlo por un score ajustado al padrón. |
| 2019 | Unión de población CONAPO 2018 >=100,000 y tres rutas especiales con población >=50,000. Frontera/puerto requieren conductas antisociales >89.15%; turismo requiere además especialización >1.1. | 234 municipios por población +18 especiales publicados por SESNSP =252; coincidencia exacta con el padrón. | El umbral poblacional es observable. La recepción total no es sharp porque existen elegibles debajo de 100,000. |
| 2020 | Unión de población CONAPO 2019 >=100,000; desempeño policial, turismo, frontera, conurbación/proximidad; y capitalidad. Las cuatro rutas especiales mencionadas exigen >=50,000. | El componente poblacional recupera 238 de 286 beneficiarios sin falsos positivos. Quedan 48 receptores entre 50,000 y 100,000 cuya ruta exacta falta. | Fuzzy poblacional estimable sin reconstruir toda la unión; el LATE requiere supuestos adicionales. No existe ranking general en la regla publicada. |

Fuentes normativas: [DOF 2016, anexo 1](https://sidof.segob.gob.mx/notas/docFuente/5423083), [DOF 2017, anexo 1](https://sidof.segob.gob.mx/notas/docFuente/5469803), [DOF 2018, anexo 1](https://sidof.segob.gob.mx/notas/docFuente/5511476), [DOF 2019, anexo 1 y notas 1-4](https://sidof.segob.gob.mx/notas/docFuente/5550497), [DOF 2020, anexo 01](https://sidof.segob.gob.mx/notas/5584605). El anexo 2019 advierte que seis municipios creados después de 2010 carecían de población/especialización: el universo histórico de 2,457 no debe confundirse con un catálogo municipal contemporáneo.

Trazabilidad local: `Codigo/02_clean/24_fortaseg_eligibility_reconstruction.R`; `Datos/metadata/fortaseg_eligibility_reconstruction_2016_2020.md`; `Datos/processed/fortaseg/fortaseg_eligibility_reconstruction_validation.csv`; presentación SESNSP, páginas 39-41, transcrita en `Datos/metadata/fortaseg_2019_special_criterion_roster.csv`. [Presentación oficial](https://www.secretariadoejecutivo.gob.mx/fasp-fortaseg-2019/PRESENTACION_FASP_FORTASEG_2019.pdf).

Las poblaciones usadas son vintages históricos diferentes: proyección 2018 del archivo municipal 2010-2030 para la regla 2019; proyección 2019 del archivo 2015-2030 para 2020. No es válido sustituirlas por el censo 2020 o por proyecciones revisadas. `47_fuzzy_rd_population_gate.R` ya implementa ambos contratos.

## Qué significa sharp, fuzzy y retiro

- **Sharp respecto de cruzar el umbral:** `Z=1(población>=100000)` es determinista. Su forma reducida describe una discontinuidad local asociada con ese criterio. Llamarla efecto causal del paquete requiere continuidad de resultados potenciales y ausencia de cambios de composición relevantes.
- **Sharp respecto de recibir FORTASEG:** no se justifica en el universo actual. Borrar únicamente los receptores bajo el corte fabrica cumplimiento perfecto mediante selección por tratamiento. Una restricción válida tendría que definirse simétricamente mediante características predeterminadas de todos los municipios, sin usar recepción ni resultados para elegir la muestra.
- **Fuzzy:** el cociente entre discontinuidad del resultado y de recepción necesita relevancia, continuidad, exclusión y una condición de monotonicidad. Una primera etapa fuerte no verifica exclusión. Tampoco convierte asignación presupuestal en pago o ejecución efectivos. Referencia: [Cattaneo y Titiunik 2022, sección 3.2](https://rdpackages.github.io/references/Cattaneo-Titiunik_2022_ARE.pdf).
- **Retiro 2021:** congelar el score 2020 y estimar el cambio del salto entre 2020 y 2021 es una diferencia en discontinuidades. El contrafactual exige que, sin retiro, la discontinuidad habría evolucionado como se supone: incluye estabilidad de políticas concurrentes y del efecto de la historia FORTASEG. Diferenciar no elimina automáticamente persistencia, cambios de cumplimiento o cointervenciones. Véanse [Grembi, Nannicini y Troiano, documento 2012, sección 4](https://docs.iza.org/dp6952.pdf) y [Galindo-Silva, Some y Tchuente, versión 2021](https://arxiv.org/abs/1812.06537).

Un salto en 2019 puede reflejar entrada, continuidad, salida o cambios de monto frente a 2018. Una discontinuidad después de 2021 puede reflejar simultáneamente la pérdida de recursos y el legado de la exposición anterior. Ninguna de las dos identifica por sí sola el efecto medio nacional de abolir el programa.

## Co-tratamientos: qué está probado y qué falta

**PUMOT 2019:** la regla incorpora municipios >100,000 habitantes del Sistema Urbano Nacional 2018 a su población objetivo; las bandas de monto del numeral 4.7.3 remiten expresamente al Censo INEGI 2010. También incluye gobiernos metropolitanos y estatales. [DOF, numerales 4.3,4.5,4.7.3 y 4.8](https://dof.gob.mx/nota_detalle_popup.php?codigo=5551585). Por tanto, compartir el número 100,000 no demuestra un salto en la misma proyección CONAPO 2018. Hace falta cruzar fuente, año, unidad geográfica, criterios alternativos y recepción efectiva. Esto matiza el argumento de contaminación automática; no acredita exclusión.

**Modelo Nacional de Policía y Justicia Cívica:** el comunicado oficial del 18 de junio 2019 menciona una comisión para implementación en 130 ciudades de más de 100,000 habitantes y una aprobación prevista para 8 de julio. No publica ahí el padrón, score exacto ni fecha municipal de implementación. [Comunicado SSPC](https://www.gob.mx/sspc/prensa/el-sesnsp-construye-el-modelo-nacional-de-policia-basado-en-casos-de-exito-de-todo-el-pais-205444). La fecha formal no equivale a comienzo operativo limpio; el plan temporal previo del proyecto ya recoge preparación anterior. Si una actividad fue inducida por FORTASEG, puede formar parte de su mecanismo; si otra política varía independientemente en el corte, es una amenaza de exclusión. Se necesita separar ambos casos con financiación y fechas.

**Otros candidatos existentes:** PRONAPRED 2018, PMU/PUMOT 2021, promoción federal de IMPLAN 2021 y leyes estatales de organización municipal. Inventario y URLs en `Datos/processed/policy_confounders/population_100k_policy_inventory.csv` y `Codigo/02_clean/49_population_threshold_policy_confounders.R`. No se verificó exhaustivamente aquí la matriz estatal. La auditoría de proxies `52_population_threshold_cotreatment_audit.R` termina `not_cleared`; sus indicadores de planes o justicia cívica no son padrones de transferencias. Falta de significancia no equivale a demostrar ausencia de co-tratamiento.

## Respuestas de transparencia

Se revisaron visualmente las páginas pertinentes de `Datos/raw/fortaseg/respuestas_secretariado_2026_07_29/SESNSP-UT-0717-2026.pdf` y `SESNSP-UT-0718-2026.pdf`, ambos del 29 de julio 2026. Los folios son 340027600032726 y 340027600032826. **Ambos responden solicitudes históricas 2016-2020; ninguno es un padrón de programas sucesores 2021.**

En ambos: página 8 no localiza relación de no beneficiarios; página 10 no localiza documentos independientes de rankings/cortes; páginas 11-12 no localizan cumplimiento de criterios ni motivos individualizados; página 13 no localiza una base consolidada con todas las etapas financieras; página 16 no localiza consolidado de coparticipación; página 17 no localiza la base completa 2019. Las páginas 3 y 15 sí ofrecen consulta directa de expedientes impresos para adecuaciones, cierres y reportes financieros del punto 10.

La página 18 limita la respuesta a los archivos de DGVS y sus coordinaciones, sin prejuzgar existencia en otras unidades administrativas. Es una no localización en ese ámbito; no demuestra que los datos nunca existieran. La consulta en papel puede servir para ejecución y fechas, pero la respuesta no promete una matriz completa de elegibilidad.

## Decisiones operativas

1. Mantener 100,000 como corte legal principal y separar cohorte 2019 de retirada 2021. El corte 50,000 es otro candidato legal para una auditoría previa a resultados, con primera etapa potencialmente débil y revisión institucional propia.
2. Reportar todo el conjunto previamente definido de outcomes/contrastes, intervalos y multiplicidad. No promover un Wald a resultado causal por obtener p < 0.05.
3. Revisar la densidad y balance: las salidas existentes registran prueba de densidad 2019 p=0.0134 y 2020 p=0.0547. Que CONAPO produzca centralmente la proyección reduce ciertas vías de manipulación, pero no explica ni descarta el salto de densidad.
4. Actualizar en trabajo posterior la documentación de `23_fortaseg_2020_eligibility.R`: sus bloqueos genéricos de «cutoff missing» pertenecen a la ruta de score completo; no deben negar el umbral poblacional ya recuperado por los scripts 24/47.
5. Priorizar padrones y vintages de cointervenciones, ejecución/fechas locales y estabilidad de la discontinuidad pre 2021. No invertir el análisis suponiendo un índice escalar 2020 inexistente en la norma.

Verificación: lectura de README y scripts 23/24/47/49/52, salidas de reconstrucción/primera etapa/densidad y respuestas PDF; consulta web de DOF 2019, ficha DOF 2020, PUMOT 2019, SSPC y fuentes metodológicas. El contenido del anexo 2020 se corroboró en la copia HTML oficial ya archivada (`Datos/raw/fortaseg/dof_fortaseg_2020_lineamientos_print.html`); su endpoint de texto en vivo falló, por lo que no se afirma una descarga nueva exitosa de ese anexo. No se modificaron datos, modelos ni manuscrito y no se ejecutaron estimaciones nuevas en esta auditoría.

## Ampliación posterior: primera etapa en 50 mil

Después del dictamen anterior se implementó `Codigo/04_analysis/57_rd_50k_assignment_gate.R`, limitado a recepción, asignación y población históricas, sin leer resultados fiscales, institucionales o delictivos. El [informe generado](rd_50k_assignment_gate.md) conserva todos los anchos fijados de 5,000, 10,000 y 15,000 habitantes para ambas cohortes, dos medidas de tratamiento, composición y densidad. Las salidas CSV/Parquet tienen prefijo `Datos/processed/models/rd_50k_assignment_gate`.

El soporte municipal es suficiente para el mínimo operativo documentado, pero los pocos receptores a la derecha generan primeras etapas imprecisas: todos los intervalos robustos de 95% incluyen cero. Este hallazgo mantiene abierta la preocupación por instrumentos débiles y no acredita el corte de 50 mil como una alternativa sólida para identificar efectos. No se eligió ventana mediante valores p ni se estimaron efectos posteriores. Las cifras y la especificación completa se regeneran desde el script, incluidas las pruebas separadas de densidad.

Matiz institucional: en 2019 todas las rutas requieren al menos 50 mil habitantes; en 2020 la capitalidad no establece ese mínimo. Cero receptores observados bajo 50 mil se comprueba en ambos años, pero en 2020 es una regularidad de la aplicación observada y no una imposibilidad jurídica universal. Superar 50 mil tampoco garantiza recepción: aún deben cumplirse los restantes criterios de una ruta especial.

Verificación adicional ejecutada: dos ejecuciones consecutivas del script finalizaron sin advertencias y produjeron los mismos hashes SHA-256 en los doce archivos tabulares y el informe Markdown. Los contratos internos comprueban vintages, universo, unicidad, selección, cuadrícula completa e identidad entre coeficiente, error estándar, intervalo y valor p robustos. No se añadieron estas especificaciones a la secuencia principal ni se modificaron los resultados previos.

## Ampliación posterior: recuperación web y evidencia archivística

La búsqueda ampliada logró descargar nuevamente las cinco reglas oficiales 2016–2020 desde SIDOF, incluido el endpoint de 2020 que había fallado durante la revisión inicial. Inventario, hashes, enlaces exactos de ambos oficios y alcance de cada fuente se documentan en [la ampliación DOF](rd_research_2026_09_09_dof_refresh.md). El informe oficial de factibilidad U007 recuperado en paralelo declara haber examinado bases Excel completas de 2016–2018, con componentes y corte de elegibilidad, para 2,458 municipios. Esto identifica expedientes y unidades administrativas adicionales donde buscar las bases originales; todavía no se recuperaron esos libros ni se reconstruyó el índice aplicado. La disponibilidad documental de reglas y la existencia histórica de bases no resuelven por sí solas la identificación del retiro de 2021.
