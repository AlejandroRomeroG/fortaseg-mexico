# Revisión de artefactos del piloto LoTTA

5 de octubre de 2026. Generador: `Codigo/05_figures_tables/68_lotta_pilot_figures_tables.R`, MD5 `14f2e4a096320098670a413c0e793855`.

Se ejecutó el generador final sin errores ni advertencias en su log: `tmp/logs/lotta/lotta_pilot_figures_tables_2026_10_05.log`. Se comprobaron los tamaños y MD5 de las 24 rutas del manifiesto de insumos, fuente y productos. La sesión de generación está en `Datos/metadata/lotta_pilot_figures_tables_sessionInfo_2026_10_05.txt`.

Se inspeccionaron visualmente las cuatro figuras PNG finales: todos los modelos, referencias, escenarios de deriva y chequeos predictivos. Los paneles sin un ajuste aceptado muestran su estado, sin ejes numéricos ficticios ni intervalos inferenciales. Las unidades fiscales indican pesos reales de 2020; las tasas usan 100 mil habitantes; cada panel tiene su propia escala. Los escenarios no representan una posterior estimada de la deriva.

La tabla se generó desde las estimaciones de 67 y se embebió en una fuente LaTeX autónoma con el margen de 1 pulgada del manuscrito. El compilador nativo confirmó éxito de la primera revisión. Tras corregir la justificación de la columna de nombres en el generador, la fuente final compiló con pdflatex y produjo un PDF de una página sin errores, advertencias ni cajas Overfull/Underfull. El PDF se renderizó con pdftoppm y se inspeccionó visualmente: nombres, seis filas, cuatro intervalos válidos y dos estados de falta de convergencia legibles, sin recortes. Fuente, PDF, PNG y log quedan bajo `tmp/documentos/lotta_table_qa_2026_10_05/`.

Esta revisión verifica presentación y trazabilidad. La auditoría de cálculos y cadenas se documenta separadamente en `Datos/metadata/lotta_pilot_independent_audit_2026_10_05.md`. Ninguna de estas comprobaciones establece identificación causal ni corrige los incumplimientos MCMC o las discrepancias predictivas.

El manuscrito principal no incorporó automáticamente estos resultados exploratorios.
