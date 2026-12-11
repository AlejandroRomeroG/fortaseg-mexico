# Dictamen independiente de identificación: retirada de FORTASEG

9 de septiembre de 2026. Revisión de las auditorías de 100 mil/50 mil, scripts 24/47/49/52/56/57, plan y memo de retirada, normativa primaria y literatura metodológica. Esta nota no estima resultados nuevos ni modifica análisis anteriores. El único cálculo nuevo es un puente de poblaciones y asignaciones, sin outcomes.

## Conclusión del referee

**La diferencia en discontinuidades de 100 mil sigue siendo el candidato principal defendible bajo condiciones explícitas.** La evidencia institucional permite definir el tratamiento como el paquete de subsidio condicionado y sus mecanismos; no obliga a interpretar toda reforma policial como confusor externo. Su debilidad central es la evolución contrafactual del salto después de 2020, incluida la persistencia de subsidios anteriores. No es imposible por definición, pero tampoco está validado por las primeras etapas o por pruebas previas no significativas.

El cambio de vintage no produce por sí solo un experimento natural: mueve el componente poblacional en diez municipios y deja muy poco soporte para comparar historias de elegibilidad similares. Existe una restricción sharp potencial construible sin variables policiales administrativas, mediante condiciones suficientes de exclusión de todas las rutas especiales; requiere todavía comprobar los datos delictivos históricos y el soporte. El gate de 50 mil permanece sin una primera etapa precisa y no se propone volver a buscar outcomes allí.

| Candidato | Clasificación actual | Parámetro al que podría aspirar | Diagnóstico que decide el siguiente paso |
|---|---|---|---|
| 100 mil, cambio de discontinuidades con score 2020 fijo | **Defendible condicionalmente; principal** | Cambio local causado por retirar el paquete, relativo a una continuación definida, bajo estabilidad o cota de la deriva contrafactual. | Trayectoria del salto y sensibilidad a desviaciones de su continuidad temporal; financiación externa que cambie diferencialmente. |
| Cruces de vintage/regla entre 2019 y 2020 | **Descartado como identificación autónoma de abolición** | Como máximo, entrada o un año adicional en 2020 y su persistencia; la retirada requiere otro contrafactual. | Puente a igual año, rutas alternativas y soporte: ya muestran pocas unidades y cambios no atribuibles sólo a población. |
| Sharp dentro de subuniverso predeterminado simétrico | **Candidato lógico; requiere datos y soporte** | Retirada local del paquete entre municipios que jurídicamente sólo podían entrar por población. | Reconstrucción independiente de condiciones suficientes que descarten cada ruta especial y cumplimiento completo en ambos lados. |

## 1. Diferencias en discontinuidades: precisar el contrafactual

Sea `X = población CONAPO 2019 usada en 2020 − 100000`; se conserva fijo. Sea `J(V)` la diferencia entre los límites de `E[V|X=x]` a derecha e izquierda del cero. El estimador principal existente es:

\[
\Delta_J=J(\overline Y_{2021:2022})-J(\overline Y_{2019:2020}).
\]

Para hablar de retirada hay que especificar una **continuación**: por ejemplo, conservar en 2021–2022 el paquete, padrón y reglas presupuestales de 2020, con una convención expresa sobre monto nominal o real. No es idéntico a suponer una fórmula desconocida que el gobierno habría elegido en 2021. La exposición 2020 es una aproximación al subsidio perdido bajo esa continuación, no una medición de las transferencias contrafactuales.

Denote `C` continuación y `W` retirada, conservando en ambos mundos la historia efectiva hasta 2020. Bajo ausencia de anticipación en el periodo base, hay una descomposición conceptual:

\[
\Delta_J=
\underbrace{J\{\overline Y_{post}(W)-\overline Y_{post}(C)\}}_{\psi:\ cambio\ local\ del\ efecto\ de\ retirada}
+\underbrace{J\{\overline Y_{post}(C)\}-J(\overline Y_{pre})}_{B:\ deriva\ del\ salto\ bajo\ continuación}.
\]

Esta identidad no impone `B=0`. La condición central de identificación es justificar `B=0`, o presentar inferencia condicionada a un conjunto de valores de `B`. El parámetro `ψ` es una diferencia de efectos de política a ambos lados; convertirlo en efecto medio de retirada para cumplidores exige además una estructura de cumplimiento/exclusión que vincule la discontinuidad de asignación 2020 con la exposición que habría continuado.

**Normalización fuzzy.** Dividir por `π=J(D2020)` puede interpretarse como efecto local del paquete retirado entre los municipios cuya asignación cambió por el corte sólo bajo continuidad de los cambios potenciales, relevancia, monotonicidad, exclusión y una historia de exposición compatible. No basta que `π` sea positivo. Dividir por dosis tampoco identifica automáticamente el efecto marginal de un peso: la subvención combina cantidad, obligaciones, coparticipación y destinos de gasto. La literatura fuzzy con múltiples tratamientos requiere restricciones adicionales sobre sus saltos y efectos; no se traslada mecánicamente un Wald estático a retirada. [Galindo-Silva, Some y Tchuente, secciones 2–3](https://arxiv.org/html/1812.06537v3).

**Persistencia.** Gastos previos pueden producir capacidades duraderas. Una disminución del salto después de retirar la transferencia puede mezclar depreciación del stock, falta de nuevas inversiones y tendencias generales. Un ejemplo algebraico propio aclara el problema: si la capacidad cumple `K_t=K_{t−1}+D_t`, retirar `D_t` deja constante el stock, mientras continuarlo lo elevaría. Un cambio observado del salto igual a cero puede coexistir con un efecto de retirada distinto de cero respecto a continuación. Restar años no resuelve este contrafactual. Los modelos RD dinámicos distinguen efectos totales de trayectorias y efectos de una intervención adicional, con condiciones extra de dependencia temporal y soporte. [Hsu y Shen 2024, secciones 1–2](https://doi.org/10.3982/QE2150).

**Lo que ya sabemos.** En h30 del score 2020 hay 91/52 municipios en el soporte de asignación y una primera etapa de recepción cercana a 0.466; las muestras efectivas de outcomes varían. Las seis formas reducidas principales no superan Holm. El contraste preactivo de homicidio SESNSP es parecido en magnitud al posterior: eso obliga a examinar deriva, no a seleccionar fuentes o ventanas. El gate de 50 mil conserva doce IC robustos que incluyen cero. Estas cifras son lectura de salidas existentes, no nuevas estimaciones.

**Diagnóstico decisivo.** Evaluar la secuencia de saltos anuales con el mismo score, fuente y muestra; tratar 2019/2020 como programa activo y 2020 como pandemia, no como periodos universalmente inocuos. Calibrar una cota o sensibilidad sobre `B` usando variaciones anteriores y conocimiento institucional, propagando su incertidumbre. Un intervalo que contiene cero bajo desviaciones pequeñas no sostiene una afirmación de signo; uno estable bajo desviaciones sustantivas respaldaría una conclusión condicional. No fijar tolerancias a posteriori para preservar significancia. El argumento clásico exige estabilidad temporal de la discontinuidad contrafactual, y la generalización del efecto puede exigir ausencia de interacción con la política concurrente. [Grembi, Nannicini y Troiano, sección 4.2](https://docs.iza.org/dp6952.pdf).

La densidad 2019 y el balance preprograma merecen investigación, pero una prueba de densidad no es condición necesaria ni suficiente de identificación. Los ajustes por covariables pueden mejorar precisión; no reparan automáticamente una discontinuidad contrafactual inválida. [Cattaneo y Titiunik 2022, secciones 2 y 4](https://rdpackages.github.io/references/Cattaneo-Titiunik_2022_ARE.pdf).

## 2. Puente vintage: hallazgos de asignación y descarte

Se compararon para los mismos 2,457 municipios cuatro poblaciones: 2018 y 2019 en el vintage 2010–2030; 2018 y 2019 en el vintage 2015–2030. Esto separa dos conceptos que el cambio total mezcla:

\[
P^{nuevo}_{2019}-P^{viejo}_{2018}
=(P^{viejo}_{2019}-P^{viejo}_{2018})
+(P^{nuevo}_{2019}-P^{viejo}_{2019}).
\]

La primera parte es crecimiento previsto dentro del vintage anterior; la segunda, revisión para un mismo año. También se comprobó la descomposición en orden inverso, primero revisión para 2018 y luego crecimiento en el vintage nuevo. Atribuir cruces del umbral puede depender de este orden: dos cruces ascendentes por crecimiento en el vintage antiguo se revierten al actualizarlo.

| Universo | Cruza componente poblacional hacia arriba / abajo | Cambia asignación hacia arriba / abajo |
|---|---:|---:|
| 2,457 municipios | 7 / 3 | 44 / 10 |
| h30 alrededor del score 2020, N=143 | 6 / 3 | 28 / 5 |

De los siete cruces ascendentes, seis coinciden con entrada al subsidio; Paraíso ya recibía en 2019. De los tres descendentes, dos coinciden con salida; Jilotepec continúa recibiendo. **Coincidir con un cambio del componente no prueba que el vintage sea su única causa:** para un municipio ascendente sigue faltando comprobar qué habría hecho la unión de criterios 2020 si hubiera permanecido bajo el corte.

| Municipio | Población vieja 2018 | Población nueva 2019 | Asignación 2019→2020 |
|---|---:|---:|---|
| Ramos Arizpe | 92,859 | 100,825 | 0→1 |
| Cortazar | 93,101 | 100,521 | 0→1 |
| Jilotepec | 100,808 | 93,752 | 1→1 |
| Tultepec | 92,467 | 158,680 | 0→1 |
| San José del Rincón | 107,082 | 98,231 | 1→0 |
| Emiliano Zapata, Morelos | 98,306 | 104,829 | 0→1 |
| Pesquería | 30,099 | 108,796 | 0→1 |
| Tamazunchale | 102,912 | 99,598 | 1→0 |
| Paraíso | 93,721 | 100,672 | 1→1 |
| Tihuatlán | 98,010 | 100,234 | 0→1 |

Poblaciones redondeadas sólo para esta tabla; el cálculo mantiene decimales. Tultepec cae fuera de h50 del score nuevo. Las revisiones de Pesquería y Tultepec son grandes: no procede describir todo el conjunto como perturbaciones demográficas pequeñas o aleatorias. Que CONAPO calcule centralmente la proyección no garantiza que su revisión sea independiente de urbanización, migración o determinantes de los resultados.

**Subgrupo con asignación 2019 garantizada por población.** La restricción simétrica `P_vieja2018>=100000` evita usar recepción observada, pero deja sólo tres municipios bajo el umbral 2020: Jilotepec, San José del Rincón y Tamazunchale. En h20/h30/h50, los conteos debajo/arriba son 3/37, 3/46 y 3/67. Uno de esos tres continúa recibiendo en 2020. No recomendaría una nueva estimación RD de outcomes con ese soporte.

**Estimando alternativo posible.** Con suficientes unidades y supuestos condicionales creíbles, el score nuevo podría instrumentar un año adicional de asignación en 2020 o una entrada en 2020, y el seguimiento posterior mediría su persistencia al cesar el programa para todos. Comparar a quienes salen en 2020 con quienes salen en 2021 no separa automáticamente el efecto de abolir en 2021: compara historias de duración distintas. Recuperar mejores scores no soluciona esa diferencia de parámetro. La restricción de soporte y las rutas alternativas hacen que éste sea, hoy, un expediente descriptivo de casos y no el diseño causal principal.

Trazabilidad: `Codigo/04_analysis/rd_vintage_assignment_bridge_2026_09_09.py`; cinco CSV con prefijo `Datos/processed/diagnostics/rd_vintage_assignment_bridge_2026_09_09` (municipios, resumen, cruce, soporte y fuentes/SHA-256). El script no lee mortalidad, delitos como outcomes, gasto ni resultados posteriores. Las poblaciones proceden de los dos archivos históricos CONAPO ya documentados por el script 24; el padrón procede de su reconstrucción anual.

## 3. Subuniverso sharp: condición suficiente que sí sería verificable

Sea `S_i` una característica definida antes de asignar en 2020 y aplicada idénticamente arriba y abajo. Se necesita demostrar, en una vecindad de 100 mil, que todos los municipios con `S=1` incumplen todas las rutas distintas de población. Entonces la **asignación legal** cumple `A2020=1(X>=0)` dentro de `S=1`. Pago/ejecución podrían seguir siendo fuzzy si el cumplimiento financiero es imperfecto.

Una propuesta concreta que evita recuperar el estado de fuerza, CUP y control de confianza es:

1. Municipio que no es capital estatal.
2. Incidencia delictiva de alto impacto menor que la media nacional en **ambos** periodos oct2017–sep2018 y oct2018–sep2019.
3. Disminución porcentual entre esos periodos no mayor que la media nacional utilizada por la regla.

**Demostración normativa de suficiencia, condicionada a medición exacta.** La condición 2 impide las rutas turismo y frontera que exigen incidencia alta; también impide la de proximidad, cuya nota 8 requiere incidencia propia al menos igual a la media. La condición 3 impide la ruta de desempeño, que exige superar simultáneamente los promedios de reducción del delito, policías y certificación. La condición 1 impide capitalidad. No hace falta conocer un componente policial cuando otro requisito necesario ya falla. [DOF 2020, anexo 01, criterios I y notas 3/8/9](https://sidof.segob.gob.mx/notas/docFuente/5584605).

Este subuniverso puede definirse con población, capitalidad y registros previos de delitos, sin utilizar los 48 receptores especiales como filtro. No propongo usar la lista de «no beneficiarios especiales»: sería confundir el resultado del mecanismo con una condición predeterminada. Excluir fronterizos, turísticos o capitales solamente tampoco basta, porque permanece la ruta de desempeño policial.

**Datos y criterios de aceptación.** Hay que reproducir la canasta exacta de delitos, meses, unidades, universo nacional y cálculo de la media/reducción; comprobar revisiones históricas y registros ausentes. Las cifras de la regla son incidencia de alto impacto, no cualquier tasa del panel; no reemplazar el promedio nacional por la media de la muestra local o la de beneficiarios. Casos con denominador inicial cero o vintage incierto se marcan indeterminados, sin construir arbitrariamente una reducción. Antes de leer resultados, se fija la regla `S`, se mide cuántos municipios quedan a ambos lados y se verifica la asignación prevista contra el padrón completo. Cualquier incumplimiento observado exige investigar medición/regla; no borrar el municipio para recuperar sharp.

**Límite temporal y selección.** Los delitos 2017–2019 son previos a la asignación 2020 y al retiro, pero pueden haber sido afectados por FORTASEG anterior. Además seleccionar baja incidencia y poca disminución puede inducir regresión a la media. La condición sharp no reemplaza continuidad de los cambios potenciales dentro de `S`, ni balance de historias, ni estabilidad del salto bajo continuación. El estimando sería local para esa subpoblación específica, no para todos los municipios ni todos los beneficiarios. Su disponibilidad y soporte aún no fueron evaluados; no se afirma que esta ruta ya pase el gate.

## 4. MNPJC, PUMOT y políticas concurrentes: clasificación razonada

Una política concurrente no invalida por su nombre una RD. Importa si cambia independientemente en el mismo corte/periodo, si es estable, o si es inducida por el tratamiento cuyo efecto total interesa.

| Evidencia jurídica | Clasificación para retirada del paquete | Qué no establece |
|---|---|---|
| FORTASEG 2020, arts. 9 y 13: destinos de gasto de Modelo Nacional de Policía y Justicia Cívica, dignificación y justicia cívica. | Componentes financiados o condicionados por FORTASEG son **mecanismos del paquete**; retirar su financiación puede integrar el efecto total. | No identifica el efecto puro de transferir un peso manteniendo obligaciones constantes. |
| Acuerdo 03/XLIV/19: instrumentación del Modelo en segundo semestre de 2019. | Antecedente nacional previo; sus consecuencias pueden ser persistencia o cointervención según financiación y ejecución. | No dispone un inicio universal en enero de 2021 ni recepción determinada por el score FORTASEG. |
| Acuerdos 04/05 XLVI/20 y anexos publicados el 26 de enero de 2021: nuevos instrumentos e indicadores nacionales. | Cambio temporal real; posible expansión externa diferencial que debe examinarse. | La publicación no prueba un salto de tratamiento municipal inmediato exactamente en 100 mil. |
| PUMOT 2019 y PMU/PUMOT 2021: criterios y montos de planeación urbana. | Programa externo. Un salto estable podría cancelarse; una variación de recepción/intensidad coincidente con el retiro podría sesgar. | Compartir el número 100 mil no demuestra que el score, universo o probabilidad de recepción tengan la misma discontinuidad. |
| Reforma IMPLAN de junio de 2021 y leyes estatales | Cambios externos potenciales con tiempos y aplicación específicos. | Su entrada en vigor no acredita que todos los municipios de cierto tamaño abrieran un instituto inmediatamente. |

**Evidencia positiva del paquete.** Los arts. 9 y 13 de los [lineamientos FORTASEG 2020](https://sidof.segob.gob.mx/notas/docFuente/5584605) vinculan recursos a esos subprogramas. El [comunicado oficial de concertaciones 2020](https://www.gob.mx/sesnsp/articulos/concertaciones-fasp-y-fortaseg-2020) describe reuniones entre enero y febrero con los 286 beneficiarios, donde el Modelo es una prioridad financiada. Ajustar por capacitación o justicia cívica posteriores podría bloquear parte del mecanismo de FORTASEG. La desaparición del subsidio tampoco implica abolición de toda la estrategia nacional: continuaban otras vías financieras y organizativas.

**Fecha y alcance del Modelo.** El [Acuerdo 03/XLIV/19](https://sidof.segob.gob.mx/notas/docFuente/5565946), aprobado el 8 de julio de 2019 y publicado el 17 de julio de 2019, instruye coordinación durante el segundo semestre. El [Acuerdo 04/XLVI/20](https://sidof.segob.gob.mx/notas/docFuente/5609178) ordena desarrollar indicadores en el primer semestre de 2021 y recopilar desde junio. Los anexos del 26 de enero de 2021, documento base pp. 38 y 49–52, contemplan prioridad a municipios/zonas urbanas mayores de 100 mil **o** con policía sólida y suficiente; la comisión de 130 ciudades debe desarrollar estrategia y grupo de trabajo. No especifican ahí un vintage poblacional ni una activación municipal automática el 1 de enero de 2021. El texto publicado conserva referencias prospectivas al segundo semestre de 2019 y PEF 2020, por lo que no debe fecharse todo su contenido por la publicación tardía. [Anexos DOF, copia oficial Edomex](https://sesespem.edomex.gob.mx/sites/sesespem.edomex.gob.mx/files/files/Marco%20Juridico/Modelo_Nacional_de_Policia_y_Justicia_Civica.pdf).

**PUMOT y planeación.** PUMOT 2019 define población objetivo mediante SUN 2018 y bandas de monto mediante Censo 2010. Para 2021, el numeral 8.1 de PMU/PUMOT fija techos de apoyo municipal diferentes entre 15–100 mil y 100–400 mil, con solicitudes y selección; no se atribuye aquí a esas bandas un vintage no comprobado. [DOF 2019, 4.3/4.7.3](https://dof.gob.mx/nota_detalle_popup.php?codigo=5551585), [DOF 2021, 8.1/8.3](https://dof.gob.mx/nota_detalle_popup.php?codigo=5609367). La reforma federal de IMPLAN se publicó el 1 de junio de 2021, con vigencia al día siguiente y definiciones que distinguen rangos poblacionales, pero su instrumento jurídico y momento difieren del retiro presupuestal de enero. [Decreto del 1 de junio de 2021](https://www.dof.gob.mx/abrirPDF.php?anio=2021&archivo=01062021-MAT.pdf&repo=repositorio%2F).

**Juicio institucional.** No se encontró en estas fuentes una obligación independiente que active inmediatamente MNPJC sólo al cruzar el mismo score de 100 mil en enero de 2021. Sí existe renovación normativa nacional y vías de financiación autónomas. La hipótesis de continuidad del cambio contrafactual es más defendible para el efecto total del paquete FORTASEG que para el efecto exclusivo del dinero, pero depende de que esas vías externas no cambien diferencialmente en el corte. La falta de un padrón limita la comprobación empírica; no constituye por sí sola una demostración de violación ni un veto absoluto a todo diseño causal.

Las tres fuentes nuevas de MNPJC se preservaron en `Datos/raw/fortaseg/rd_research_2026_09_09/referee_mnpjc/`, con URL, fecha UTC, HTTP 200 y SHA-256 en `source_inventory.json`. Se extrajo el texto del PDF; las páginas citadas son la numeración impresa DOF.

## Verificación y siguiente decisión

El puente comprobó cuatro universos de 2,457 municipios, llaves únicas, identidad con las poblaciones del script 24, padrón 252/286, componente poblacional 234/238 e identidad de ambas descomposiciones. Los CSV conservan todos los municipios y ventanas prefijadas de 20/30/50 mil. No se eligió ningún subconjunto por valor p ni se estimaron efectos posteriores. La recomendación inmediata es desarrollar la sensibilidad temporal del candidato 1 y verificar sólo el soporte/asignación del candidato 3 si sus fuentes quedan disponibles. Los casos de vintage pueden enriquecer la historia institucional; no deben convertirse en un nuevo instrumento por conveniencia estadística.
