# Decisión de diseño causal y estado del paper

9 de septiembre de 2026. Síntesis de la revisión institucional, reconstrucción de datos y nuevas estimaciones. Los resultados son exploratorios; los planes fechados distinguen lo fijado antes de cada extensión de los diagnósticos añadidos después de observarla.

**La vía defendible es una diferencia en discontinuidades alrededor de la regla poblacional histórica de 2020, interpretada como retirada del paquete FORTASEG bajo restricciones explícitas sobre la evolución contrafactual. Los datos actuales no sostienen un efecto de signo robusto.** Esto es un avance en identificación y medición, pero todavía no un resultado causal consolidado sobre deterioro o mejora de la seguridad.

El parámetro causal es la diferencia local del efecto de retirar el paquete entre ambos lados del corte, respecto de un régimen definido de continuación. No es el efecto promedio sobre todos los municipios ni automáticamente un LATE por beneficiario.

## Qué diseño corresponde a la pregunta

El umbral de 100 mil habitantes aumenta la probabilidad de asignación en 2020. La población debe proceder de la proyección histórica usada por la regla; reemplazarla por población censal o una proyección reciente cambia el instrumento. Los 238 municipios del componente poblacional y los 48 de rutas especiales suman 286 beneficiarios. No existe un ranking agregado de 2020 que simplemente pueda recuperarse e insertarse como score.

| Ruta | Dictamen |
|---|---|
| Sharp sobre asignación en todo el universo | No corresponde: existen beneficiarios bajo 100 mil por otras vías. Excluirlos por haber recibido seleccionaría por tratamiento. |
| Fuzzy con recepción/asignación de 2020 | Primera etapa relevante; la normalización Wald exige supuestos adicionales de exclusión, historia y continuidad. Asignado/convenido no equivale a efectivamente pagado o ejercido. |
| Diferencias en discontinuidades | Es la vía principal condicional para la retirada: cambia el salto después de 2020 y permite cancelar discontinuidades constantes. No cancela automáticamente deriva, persistencia o expansiones externas diferenciales. |
| Sharp en subuniverso estructural | Reglas previas simétricas reproducen el padrón en las variantes examinadas, pero falta validar el vintage delictivo y el soporte cerca del corte es reducido. No se estimaron outcomes de esta vía. |
| Cambios de vintage poblacional | Útiles para reconstruir historias; no identifican por sí solos abolición. El subgrupo con asignación previa garantizada deja tres municipios bajo el corte de 2020. |

La revisión jurídica mejora la interpretación del tratamiento: justicia cívica y profesionalización financiadas o inducidas por FORTASEG pueden ser mecanismos de su efecto total. No se encontró una cláusula que pruebe una activación externa inmediata en enero de 2021 determinada por el mismo score CONAPO. Eso permite razonar una identificación condicional; no demuestra ausencia de cambios externos. Véase el [dictamen institucional](rd_identification_referee_2026_09_09.md).

## Qué muestran los nuevos cálculos

En el contraste 2021–2022 menos 2019–2020, el indicio más claro es una caída SESNSP de 8.97 homicidios por 100 mil habitantes: p nominal 0.0288, p Holm para seis resultados 0.1727. Algunas normalizaciones fuzzy con agrupación estatal sí pasan su bloque reducido de multiplicidad; ninguna pasa el ajuste del barrido completo. Se conservan todas y no se escoge el bloque favorable. [Resultados del retiro](rd_withdrawal_2021_results_memo.md).

La extensión temporal usa muestra completa 2017–2024 y otra referencia, 2020. El promedio 2021–2022 da −11.41 homicidios SESNSP por 100 mil, con IC95% marginal [−22.78, −0.04], pero el intervalo Bonferroni ya incluye cero. Al permitir que el cambio anual del salto contrafactual alcance la mitad del máximo cambio previo, el conjunto marginal se amplía a [−41.46, 5.46]. Ninguno de los seis resultados conserva una conclusión de signo con esa tolerancia. Esta sensibilidad propaga la incertidumbre de la trayectoria previa, sin convertirla en una tendencia conocida. [Nota metodológica y resultados HonestDiD](rd_event_sensitivity_results_2026_09_09.md).

Los nuevos microdatos CNGMD2025 amplían gasto a 2023–2024 y capacidades a 2024. Los seis resultados de presupuesto, capítulo 1000, personal, CUP y formación tienen IC95% que incluyen cero. No se detecta una pérdida precisa de estos recursos, pero los intervalos amplios tampoco establecen compensación completa ni ausencia de efecto. El gasto institucional incluye aportaciones externas; no es una medida de recursos propios. [Resultados censales](rd_cngmd2024_results_2026_09_09.md).

La auditoría preservó valores extremos publicados, corrigió ceros derivados indebidamente de una institución no identificada y examinó exhaustivamente la influencia fiscal. Escuinapa afecta la corrección de sesgo y presenta una discrepancia de escala con su cuenta pública. No se imputó un valor «correcto» por intuición; ninguna omisión individual de la auditoría fiscal excluye cero al 95%. [Adenda de calidad](rd_cngmd2024_quality_addendum_2026_09_09.md).

## Historia académica que sí respalda la evidencia

La desaparición de una transferencia etiquetada no equivale mecánicamente a la desaparición de los recursos y capacidades que financiaba: intervienen otras aportaciones, decisiones municipales, stocks acumulados y cambios organizativos. Esa es la pregunta económica útil. La reconstrucción institucional permite formular un contraste local; la medición directa y la sensibilidad muestran qué afirmaciones admiten los datos. **No se ha demostrado que hubiera sustitución suficiente ni que el retiro mejorara o empeorara el delito.** Una narrativa causal fuerte de cualquiera de esos signos excedería los resultados.

El manuscrito debe separar asignación, duración y retirada; presentar la forma reducida local con su sensibilidad; y conservar los modelos nacionales como evidencia complementaria sujeta a sus pretrends. La contribución verificable hoy es la reconstrucción de la asignación y la delimitación empírica de lo que puede atribuirse al retiro. Su suficiencia como paper publicable exige evaluación académica, no sólo significancia estadística.

## Información pendiente y ruta concreta

La nueva búsqueda recuperó las cinco reglas DOF 2016–2020 y evaluaciones oficiales. El informe de factibilidad 2018 documenta que el evaluador examinó Excel con índices, cortes y universo completo de 2016–2018, e identifica libros concretos. Es una pista archivística más precisa que una petición genérica; esos Excel no fueron recuperados y no serían, por sí solos, un instrumento de abolición. Existe un [borrador dirigido de solicitud](rd_targeted_records_request_2026_09_09.md), que no fue enviado.

Para consolidar la vía poblacional interesa recuperar los registros delictivos originales usados por el CNI, las razones de selección especial, los registros municipales de ejecución y financiación posterior y, donde sea relevante, la expansión autónoma de otras políticas. Mientras tanto, las fuentes, códigos, muestras, especificaciones completas y validaciones quedan disponibles. Las tablas y figuras del manuscrito se generan desde R; las fuentes crudas y versiones previas del PDF se conservan.

La [validación final](rd_causal_design_validation_2026_09_09.md) registra 120 comprobaciones aprobadas y la compilación del manuscrito de 47 páginas, entregado como `output/pdf/fortaseg_rd_causal_design_update.pdf`. El detalle de estimaciones y sus alertas permanece en los informes enlazados arriba.
