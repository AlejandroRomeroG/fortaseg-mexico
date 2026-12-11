# Verificación visual: eventos y sensibilidad temporal RD

Fecha: 9 de septiembre de 2026. Generador: `Codigo/05_figures_tables/60_rd_event_sensitivity_figures.R`. Archivos de salida de 3450 × 2460 píxeles, 300 dpi, revisados mediante `view_image` tras ejecutar el generador.

- `LaTeX/figures/models/rd_event_discontinuity_trajectory.png`: seis resultados y escalas verticales propias, años 2017–2024, cero de referencia 2020 distinguido con punto abierto, fecha de retirada entre 2020/2021 e intervalos anuales RBC puntuales. Los siete coeficientes por resultado y sus errores estándar coinciden con `rd_event_sensitivity_events.csv`. Etiquetas de unidades, referencia temporal y población fija legibles; sin cortes ni solapamiento.
- `LaTeX/figures/models/rd_event_honestdid_bonferroni.png`: 24 conjuntos Bonferroni correspondientes a seis resultados y cuatro valores fijados de Mbar. Extremos y puntos coinciden con `rd_event_sensitivity_confidence_sets.csv`. Las bandas incluyen cero; la leyenda explicativa distingue interpolación visual de valores efectivamente calculados. Escalas por resultado, unidades, ajuste y límites interpretativos visibles.

Los 46 controles independientes de la prueba 08 pasaron antes de generar estas figuras. No se modificó el manuscrito ni se reemplazaron las figuras de la especificación principal anterior.

Se ejecutó de nuevo el corredor completo `Rscript Codigo/04_analysis/60_rd_event_sensitivity.R`: recalculó los eventos y covarianzas y reutilizó los 48 checkpoints sólo después de verificar firmas idénticas. Los 11 Parquet de resultados y el RDS conjunto conservaron exactamente sus MD5. La reproducción de seis conjuntos C-LF desde la interfaz pública del paquete, con covarianzas reconstruidas de forma independiente, forma parte de la prueba 08 y no depende del caché del estimador.
