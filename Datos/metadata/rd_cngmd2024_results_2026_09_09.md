# CNGMD: recursos y capacidades después de retirar FORTASEG

Extensión exploratoria fechada el 9 de septiembre de 2026. Generada por el script 64 a partir del constructor 62 y el estimador 63. El plan se escribió antes de estimar estos resultados nuevos, con conocimiento de análisis anteriores.

Ninguno de los seis resultados principales excluye cero al 95%. Tampoco lo hace ninguna de las 36 especificaciones posteriores prefijadas sin ajuste: el menor p nominal es 0.0990. El nuevo censo mejora la medición del gasto y permite seguir las capacidades hasta 2024, pero no establece ni deterioro ni compensación completa tras el retiro.

## Resultados

Formas reducidas en el umbral de la regla 2020; h=30 mil, b=45 mil, local lineal, corrección cuadrática de sesgo e inferencia robusta agrupada por estado. Presupuesto/nómina: promedio 2021–2024 menos 2019–2020; capacidades: promedio de 2022 y 2024 menos 2020. En cada resultado se usa exactamente la misma muestra completa para las sensibilidades temporales.

| Resultado | Estimación | IC95% puntual | p | p Holm seis | N debajo / arriba |
|---|---:|---:|---:|---:|---:|
| Presupuesto seguridad, log(1+pc) | 0.789 | [-0.576, 2.155] | 0.2571 | 1.0000 | 62 / 35 |
| Presupuesto seguridad, pesos pc | 137.771 | [-203.031, 478.573] | 0.4282 | 1.0000 | 62 / 35 |
| Capítulo 1000 seguridad, pesos pc | -25.249 | [-243.025, 192.527] | 0.8202 | 1.0000 | 52 / 22 |
| Personal de seguridad por 100 mil | 11.693 | [-19.504, 42.890] | 0.4626 | 1.0000 | 89 / 51 |
| Personal con CUP vigente por 100 mil | -23.005 | [-84.723, 38.714] | 0.4651 | 1.0000 | 86 / 51 |
| Personas formadas por 100 mil | -10.725 | [-81.835, 60.384] | 0.7675 | 1.0000 | 81 / 38 |

## Medición y selección

El presupuesto ejercido reportado al CNGMD incluye aportaciones estatales, federales y privadas. No se vuelve a sumar esas aportaciones al total. Un aumento de este resultado no demostraría sustitución con recursos propios; la financiación requiere un desglose separado. El capítulo 1000 comprende remuneraciones y prestaciones, no sólo salario base.

El personal incluye las categorías administrativas y de apoyo adscritas a la institución. CUP vigente es un stock de certificación. Formación cuenta personas únicas que concluyeron acciones durante el año, excluyendo el Programa Rector de Profesionalización; no es un indicador de calidad ni un sustituto de formación inicial/CUP. Se corrige la advertencia anterior de participaciones duplicadas: correspondía a cuadros por tema, no a los totales seleccionados.

El presupuesto total NA se conserva faltante; no se imputa como cero. Los ceros estructurales de capítulos y categorías se conservan con estado separado. NSS/ND/NP nunca se convierten en cero. No se filtra por existencia de institución en 2024. El archivo de aplicabilidad se usa para diagnosticar la medición.

La auditoría corrigió 180 ceros derivados en 45 municipios con situación institucional no identificada en 2024: ahora son faltantes, sin modificar ceros numéricos explícitos ni proyectar la situación a otros años. Todos quedan fuera de h30/b45; las seis estimaciones principales son idénticas antes y después. La corrección y los resultados anteriores se preservan en la adenda y sus snapshots; cambia únicamente parte de la sensibilidad amplia.

Los seis diagnósticos de disponibilidad completa arrojan p entre 0.240 y 0.866; no rechazar continuidad no prueba que la selección sea ignorable. Presupuesto retiene 97 de 143 municipios en h, y capítulo 1000 sólo 74. Personal retiene 140, CUP 137 y formación 119. La escasa muestra fiscal limita precisión y alcance.

Los tres contrastes presupuestarios previos 2020−2019 en la misma muestra completa tienen p entre 0.292 y 0.398. Sólo cubren un cambio previo y no prueban estabilidad temporal. Las primeras etapas de asignación en las muestras principales van de 0.479 a 0.650; se reportan todos sus intervalos en rd_cngmd2024_first_stages.csv, sin normalizar estos resultados por un Wald.

Los valores extremos publicados de Tepic (18017) y la discrepancia entre total y capítulos en 14109 se conservan. Ambos municipios quedan fuera del ancho de estimación y del ancho de corrección de referencia. No se corrigen escalas, no se winsoriza y no se excluyen observaciones por sus resultados. Las nuevas claves municipales no se asignan arbitrariamente a sus municipios de origen; el inventario de no emparejados permanece visible.

La prueba independiente detectó además Escuinapa (25009), fuera de h30 pero dentro de b45: su presupuesto publicado de 5.2/5.4 mil millones en 2023/2024 afecta la corrección de sesgo. La cuenta pública auditada tiene gasto municipal de escala muy inferior, aunque su concepto contable no sustituye el presupuesto institucional. Se conservaron los datos y se añadió un diagnóstico posterior al ajuste: 428 omisiones, una por cada municipio dentro de b45 en los tres resultados monetarios. Ninguna excluye cero al 95%; omitir Escuinapa mueve el presupuesto por habitante de 137.77 a 252.44 (p=0.05290). La [adenda de calidad](rd_cngmd2024_quality_addendum_2026_09_09.md) conserva fuentes y resultados; no se escoge una omisión como estimación principal.

## Qué aporta al diseño

Esta medición directa de gasto institucional evita depender exclusivamente de la identificación de partidas de seguridad en EFIPEM. La falta de una caída precisa aquí impide sostener que la desaparición redujo mecánicamente el presupuesto o el personal de todas las instituciones cercanas al corte. Tampoco identifica compensación: los intervalos admiten cambios de magnitud relevante. El efecto total local del paquete sólo puede interpretarse causalmente bajo restricciones de continuidad y evolución contrafactual; incorporar nuevas olas no elimina esas restricciones.

El CNGMD 2019 contiene presupuesto y personal de 2018, pero con diferencias en instrucciones sobre mando único y aportaciones. Fue auditado y documentado, no incorporado a esta familia ni utilizado para escoger resultados. Los microdatos de mortalidad oficiales recuperables llegan a 2024; no se mezcla EDR2025 preliminar con este panel definitivo.

## Reproducción

```sh
Rscript Codigo/03_build_panel/62_rd_cngmd2024_inputs.R
Rscript Codigo/04_analysis/63_rd_cngmd2024.R
Rscript Codigo/04_analysis/65_rd_cngmd_budget_influence.R
Rscript Codigo/tests/07_validate_rd_cngmd2024.R
Rscript Codigo/05_figures_tables/64_rd_cngmd2024_figures.R
```

Las fuentes, diccionarios y comparabilidad están en [la auditoría documental](new_mechanisms_2026_09_09/source_comparability_note.md). Datos, muestras, primeros estadios, disponibilidad, preperiodos y especificaciones completas se conservan en los archivos con prefijo rd_cngmd2024. Los microdatos y estimaciones anteriores permanecen intactos.

Fuentes primarias: [CNGMD2025](https://www.inegi.org.mx/programas/cngmd/2025/), [cuestionario2025 M3S1](https://www.inegi.org.mx/contenidos/programas/cngmd/2025/doc/cngmd_2025_m3s1.pdf), [cuestionario2023](https://www.inegi.org.mx/contenidos/programas/cngmd/2023/doc/cngmd_2023_m3s1.pdf), [cuestionario2021](https://www.inegi.org.mx/contenidos/programas/cngmd/2021/doc/cngmd_2021_m3.pdf).
