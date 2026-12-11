# Adenda de calidad e influencia CNGMD

Fecha: 9 de septiembre de 2026. Esta adenda se fija **después** de las 36 estimaciones del plan original y se motiva por la revisión independiente de microdatos, no por la búsqueda de significancia. No se reetiqueta como análisis previsto antes de estimar.

El auditor detectó que Escuinapa (25009), con running variable aproximadamente −37,891, queda fuera de h=30 mil pero dentro de b=45 mil. Por ello sus valores de presupuesto 2023–2024 afectan la corrección de sesgo de los resultados monetarios. Los valores publicados son de escala extraordinaria. No se corrigen ni eliminan automáticamente.

El script 65 calcula influencia omitiendo **cada municipio completo dentro de b=45 mil**, uno a la vez, para los tres resultados monetarios principales. Mantiene h/b, especificación y agrupación estatal. Se guardan todas las omisiones; no se escoge una como nuevo resultado principal ni se interpretan los valores p de ese barrido como pruebas confirmatorias. La comparación con la cuenta pública de Escuinapa se conserva separada: las clasificaciones presupuestarias y contables no se sustituyen sin conciliar alcances.

La auditoría también revisa la interpretación de NA estructural cuando la situación institucional está no identificada; no se debe describir ese cero derivado como ausencia económica verificada. Toda corrección de esta regla se registrará con alcance por año y ventana, preservando el resultado original como artefacto de auditoría cuando cambie.

## Corrección de ceros derivados bajo institución desconocida

Se corrigieron 180 valores derivados de 2024: 45 municipios con situación institucional no identificada, por cuatro medidas (capítulo 1000, personal, CUP y formación). Sus NA o filtro no-aplica no acreditaban cero económico. Se convirtieron a faltantes con estado explícito `institution_status_unknown`; los ceros numéricos observados y el filtro explícito de ausencia no se recodifican. Para personal agregado, categorías desconocidas tampoco permiten completar un total con ceros. No se aplicó la situación institucional 2024 retroactivamente a 2023.

Los 45 municipios están fuera de h30 y b45. Se verificó igualdad de los seis coeficientes, IC, valores p y N de referencia antes y después; sólo cambian las sensibilidades amplias que alcanzan algunos de estos municipios. El mínimo p nominal de las 36 estimaciones pasa de 0.099152 a 0.099008; todos los ajustes Holm36 siguen en 1. Las ocho tablas Parquet anteriores a la corrección se preservan con hashes en `Datos/processed/diagnostics/rd_cngmd2024_before_applicability_fix/`. La lista de correcciones registra valores y estados previos, año y razón.

La pregunta de situación institucional de 2022 se auditó en el ZIP histórico correspondiente. Su único caso desconocido, 16051, ya tenía las cinco medidas faltantes y no requirió corrección. Para 2020 no se encontró una pregunta local equivalente: no se infiere desconocimiento institucional a partir del nombre del titular. Esta verificación delimitada y la dependencia de reglas heredadas permanecen explícitas en la auditoría.

## Corroboración externa de Escuinapa

El CSV original P124 reporta ejercido de **5,245,113,788 pesos en 2023** y **5,434,079,820 en 2024**. El [informe de fiscalización de la ASE Sinaloa para Escuinapa 2024](https://www.ase-sinaloa.gob.mx/SIPOT/Auditorias/2025/Inf_Individuales/Informe_Individual_2024_Escuinapa_VP.pdf), p. 4, presenta el estado de actividades con gastos y otras pérdidas municipales de **278,342,006.74 en 2023** y **273,640,573.23 en 2024**. Se verificó visualmente la tabla y su unidad en pesos. En el resultado 06 se identifica además presupuesto municipal aprobado 2024 de 303,681,378 pesos.

La discrepancia de escala es severa. Los conceptos contables y presupuestarios no son idénticos; esta comparación no recupera el valor correcto del gasto de la institución de seguridad. Tampoco permite dividir automáticamente el dato CNGMD por 100 aunque parezca una hipótesis de captura plausible. El PDF, texto y manifiesto SHA256/URL/fecha permanecen en `Datos/raw/fortaseg/new_mechanisms_2026_09_09/escuinapa_crosscheck/`. No se contactó al municipio ni se modificaron los microdatos.

## Influencia exhaustiva

El script 65 estimó 428 omisiones: 154 para cada resultado de presupuesto y 120 para capítulo 1000. Se mantuvieron todos los resultados: ninguna omisión aislada produce un IC95% que excluya cero (p mínimo 0.05290). Escuinapa no es la observación de mayor influencia absoluta en el coeficiente; omitirla mueve el presupuesto por habitante de 137.77 a 252.44, IC95% [−3.16, 508.04]. El log cambia de 0.7895 a 0.7979. Esto confirma que el presupuesto en niveles es sensible a la medición, sin justificar sustituir el resultado principal por la omisión más favorable. Los rangos y todas las claves omitidas se guardan en `rd_cngmd2024_budget_{leave_one_out,influence_summary}.csv` bajo diagnósticos.
