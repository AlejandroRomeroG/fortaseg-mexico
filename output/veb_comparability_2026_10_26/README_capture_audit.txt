AUDITORÍA DE CAPTURA VOTAR ENTRE BALAS

Unidad: evento único por municipio de ocurrencia y año/mes, unión de las filas por víctima. Ventana principal: 2018–2024.
Las muestras y sus ponderadores municipales unitarios son externos a este diagnóstico; no se eligen usando resultados VEB.
Los conteos de tipos y roles son multietiqueta. No deben sumarse; sus participaciones no forman una partición.
registry_lethal = Asesinato o Ataque armado. registry_severe = Asesinato, Atentado o Ataque armado.
all_severe_legacy conserva Asesinato/Atentado; no confundirlo con una categoría exhaustiva de eventos letales/graves.
Ceros: ausencia de registro coincidente bajo el supuesto de cobertura; no prueban ausencia de violencia.
La metodología documenta reconstrucción retrospectiva desde 2018 hecha en 2022, monitoreo mensual desde 2022 y cambio Twitter→Google News desde marzo de 2023.
También describe una expansión del foco electoral original a violencia política-criminal continua; no permite fechar cambios de alcance para cada evento.
La selección y verificación de fuentes se describe en documentación, pero la exportación no tiene medio, URL, fecha de publicación, fecha de ingreso o versiones.
No se puede estimar directamente la probabilidad de captura, el rezago ni la captura diferencial por FORTASEG con esta exportación.
2018–2020 frente a 2021 evita el salto explícito a monitoreo mensual; no prueba que la reconstrucción retrospectiva sea homogénea.
2022–2024 se analiza separado para exponer esa amenaza. Marzo de 2023 marca otra transición de búsqueda.
Cambios observados de volumen, composición o faltantes pueden reflejar violencia real, búsqueda, selección informativa o cambios de población en riesgo; no identifican un efecto causal de captura.
Incluso un aumento proporcional común de captura puede sesgar un contraste aditivo: si el registro esperado es p_t * violencia_g,t, un cambio común de p_t multiplica diferencias iniciales de niveles entre grupos. Comparar tasas de crecimiento parecidas no valida por sí solo un DiD en niveles.
La ausencia de ruptura tampoco validaría la igualdad de captura. Se requieren registros de fuentes/ingreso/versiones o una validación externa homogénea.
cat_puesto2/3 son categorías adicionales opcionales; sus faltantes no son automáticamente errores.
Las tasas de faltantes usan blancos y tokens NA/#N/A; un campo rellenado con una categoría desconocida no equivale a información completa.
2017 y 2026 se reportan sólo como cobertura del extracto; no se rellenan ni entran a las comparaciones. 2025 también queda fuera de la ventana documentada principal.
Los archivos sólo contienen agregados o conteos municipio-año, no nombres ni microdatos de víctimas.

Reproducir: Rscript Codigo/04_analysis/84_veb_capture_audit.R --membership=Datos/processed/diagnostics/veb_comparability_2026_10_26/sample/sample_membership.csv
