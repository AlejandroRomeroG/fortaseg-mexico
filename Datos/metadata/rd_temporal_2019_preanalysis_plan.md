# Plan previo al analisis: discontinuidad temporal alrededor del umbral de 100 mil habitantes en 2019

Fecha de cierre del plan: 2026-07-11, antes de construir o inspeccionar los resultados municipales mensuales/trimestrales.

## Pregunta y alcance

El objetivo es comprobar si la discontinuidad de resultados en el umbral poblacional aparece en una ventana temporal compatible con el inicio operativo de FORTASEG 2019. El analisis no puede, por si solo, atribuir el contraste a FORTASEG porque otras politicas usaron el mismo umbral y el Modelo Nacional de Policia y Justicia Civica (MNPJC) se estaba preparando antes de su aprobacion formal.

Cronologia que fija las ventanas:

- Los lineamientos FORTASEG 2019 se publicaron el 15 de febrero de 2019 y establecieron una primera ministracion de 70% y una segunda de hasta 30%.
- El calendario oficial de concertacion ubico la gestion federal de la primera ministracion el 29 de marzo de 2019. Evaluaciones municipales documentan recepciones a mediados de abril.
- La solicitud de segunda ministracion debia presentarse del 1 al 12 de julio, acreditando metas y al menos 50% de recursos de la primera ministracion comprometidos, devengados o pagados al 28 de junio.
- El MNPJC fue aprobado formalmente por el Consejo Nacional de Seguridad Publica el 8 de julio de 2019, pero documentos de capacitacion FORTASEG de febrero ya incluian el Modelo Nacional de Policia entre los proyectos financiables. La aprobacion formal no equivale a un inicio limpio de implementacion.

Fuentes primarias fijadas antes de estimar:

- Lineamientos FORTASEG 2019: https://sidof.segob.gob.mx/notas/docFuente/5550497
- Capacitacion y calendario FASP-FORTASEG 2019: https://www.secretariadoejecutivo.gob.mx/fasp-fortaseg-2019/Capacitacion_Integrada.pdf
- Metodologia de segunda ministracion: https://secretariadoejecutivo.gob.mx/fasp-fortaseg-2019/fortaseg/Metodologia_2da_Ministracion_FORTASEG_2019.pdf
- Aprobacion del MNPJC: https://www.gob.mx/sesnsp/articulos/modelo-nacional-de-policia-y-justicia-civica-238637

## Datos y unidad

- Diseno: regla FORTASEG 2019 con poblacion CONAPO 2018 historica y variable de asignacion centrada en 100,000 habitantes.
- Unidad de estimacion: municipio; los resultados se agregan por trimestre.
- Denominador: poblacion de la regla 2019 fija para todos los periodos, de modo que los cambios no provengan de cambiar el denominador.
- Resultados confirmatorios: (1) muertes por homicidio INEGI por municipio y mes de ocurrencia; (2) homicidio doloso registrado por SESNSP.
- Resultados exploratorios: total de delitos registrados y narcomenudeo SESNSP.
- Ausencia de una muerte en los microdatos INEGI se completa como cero solamente para municipios presentes en el universo de la regla y meses con cobertura valida. Los codigos de mes fuera de 1--12 se excluyen y se auditan.

## Estimando principal fijado

Para cada municipio y resultado se construye:

`[(tasa Q2 2019 - tasa Q1 2019) - (tasa Q2 2018 - tasa Q1 2018)]`.

El estimando principal es la discontinuidad local de este cambio estacional neto en el umbral de 100,000 habitantes. Q2 (abril--junio) es la unica ventana completa posterior a la primera ministracion planeada y anterior a la aprobacion formal del MNPJC. Se usa regresion local lineal, kernel triangular, ancho comun de 30,000 habitantes, correccion robusta de sesgo y ajuste de puntos de masa (`rdrobust`).

Interpretacion permitida: cambio en el resultado asociado con cruzar el paquete de politicas del umbral durante la ventana inicial de FORTASEG 2019.

Interpretacion no permitida: efecto marginal de pesos FORTASEG, LATE anual de recepcion, mediacion por una compra/capacitacion concreta o separacion definitiva de MNPJC/PUMOT.

## Multiplicidad, falsificaciones y sensibilidad

- Familia confirmatoria: dos resultados de homicidio en el contraste Q2; valores p ajustados por Holm.
- Placebo temporal preespecificado: el mismo cambio Q2-Q1 para 2018 frente a 2017, usando el score 2019. Se reporta para los dos resultados confirmatorios.
- Control negativo pretransferencia: discontinuidad en Q1 2019 menos Q1 2018 para los dos resultados de homicidio. Un valor Holm menor a .05 bloquea la lectura de Q2 como una aparicion posterior a la primera ministracion.
- Trayectoria exploratoria: Q2, Q3 y Q4 de 2019, cada uno relativo a Q1 y neto de la misma diferencia de 2018. Se ajusta Holm dentro del escaneo de resultado por trimestre.
- Contraste semestral secundario: H2-H1 de 2019 menos H2-H1 de 2018; mezcla FORTASEG con MNPJC y se etiqueta como paquete de umbral.
- Sensibilidad: anchos 20k/30k/50k, errores agrupados por entidad en la especificacion h=30k y donuts de 500/1,000/2,500/5,000 habitantes.
- Se conserva la advertencia del test de densidad ya documentada. La estabilidad a agrupamiento/donuts no elimina los co-tratamientos.

## Gates previos a cualquier conclusion

1. Cobertura: ambos lados deben tener al menos 20 municipios efectivos en h=30k para cada resultado confirmatorio.
2. Integridad temporal: no se permiten meses faltantes en 2017--2019 para SESNSP; en INEGI se audita la proporcion de homicidios con mes valido y debe ser al menos 99% en cada anio.
3. Placebo: un placebo Holm < .05 bloquea la lectura del contraste Q2 como evidencia nueva de 2019, aunque el coeficiente Q2 sea significativo.
4. Confirmacion: se exige Holm < .05 en al menos un resultado, mismo signo en ambos y signo estable bajo agrupamiento estatal y al menos tres de cuatro donuts para hablar de una senal temporal replicada.
5. Atribucion: aun pasando los cuatro gates anteriores, el resultado se reporta como discontinuidad del paquete de politicas de 100 mil habitantes. Solo una lista real de implementacion/fechas de MNPJC y otros programas permitiria intentar una atribucion especifica a FORTASEG.

Si no se cumplen estos gates, el resultado principal del ejercicio sera negativo: la granularidad mensual/trimestral no consigue separar un mecanismo causal digno de paper con los datos actualmente disponibles.

### Enmienda outcome-blind de calidad (2026-07-11)

Antes de inspeccionar efectos se detectaron dos problemas de medicion y se fijaron estas correcciones:

- La definicion INEGI se restringe a X85--Y09 y Y87.1. La version previa incluia por prefijo Y87.0/Y87.2, que corresponden a secuelas de autolesion o intencion no determinada. La correccion se aplica tanto a resultados mensuales como anuales.
- Un municipio-mes SESNSP con cero delitos totales se trata como apagon de reporte, no como cero verdadero de homicidio. Los periodos agregados SESNSP son validos solo cuando sus tres o seis meses tienen reporte; se agrega una sensibilidad que excluye cualquier municipio con un apagon en 2017--2019.

La auditoria outcome-blind tambien mostro que el resultado INEGI es esparso a nivel mensual y trimestral. Se conserva Q2 como contraste temporal principal porque es la unica ventana prevista antes de la aprobacion formal de julio; H2 frente a H1 se mantiene secundario por mayor potencia, pero mezcla las dos ministraciones y la instrumentacion inicial del MNPJC.
