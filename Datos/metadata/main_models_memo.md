# Modelos principales retenidos

Fecha de actualización: 2026-07-10.

El pipeline empírico activo fue reorientado para seguir la ruta de exposición directa 2020:

1. **DiD continuo CGBS/CCK principal con pérdida directa 2020**
   - Exposición: `FORTASEG_2020 / ingreso municipal promedio 2017-2019 excluyendo FORTASEG`.
   - Escala: puntos porcentuales del ingreso municipal pre-COVID no financiado por FORTASEG.
   - Muestra preferida: receptores FORTASEG en 2020 y municipios nunca receptores 2016-2020.
   - Los receptores históricos que no recibieron en 2020 se documentan por separado y se excluyen del modelo principal.
   - Ventana balanceada: promedio 2017-2020 contra promedio 2021-2024, exigiendo los ocho outcomes anuales.
   - Estimandos principales: curva ATT(d|d) y promedio ATT^{loc}; la derivada/ACRT es sólo exploratoria.
   - Script: `Codigo/04_analysis/24_cgbs_continuous_did.R`.

2. **Event study agregado principal**
   - Compara cualquier dosis positiva contra dosis cero y promedia efectos de nivel sobre la distribución de dosis.
   - Año de referencia: 2020; ventana 2017-2024.
   - Bandas uniformes y prueba max-t con 9,999 multiplicadores gaussianos.
   - Sirve para diagnosticar tendencias paralelas agregadas; no valida strong parallel trends.

3. **TWFE lineal como benchmark no primario**
   - `Codigo/04_analysis/25_main_models.R` conserva el slope `Post2021 x dosis` con efectos fijos municipales y estado-año.
   - CGBS muestra que este slope no es, en general, un ATT o ACRT bajo heterogeneidad.
   - Exposición secundaria: promedio anual 2016-2020 de `FORTASEG_mt / ingresos municipales_mt`.
   - Se mantiene como `historical_reliance_2016_2020` dentro del benchmark, no como shock fiscal directo.

4. **Margen extensivo/intensivo**
   - Modelo con `Post2021 x receptor_2020` y `Post2021 x pérdida_2020_centrada_entre_receptores`.
   - Distingue perder cualquier asignación activa de perder una asignación más grande entre receptores.

5. **Pass-through fiscal**
   - Outcomes: gasto bruto en seguridad pública per cápita, gasto de seguridad neto de la asignación anual FORTASEG, gasto municipal no relacionado con seguridad, presupuesto municipal total, ingresos propios, transferencias federales y FORTAMUN pagado.
   - Exposición: FORTASEG 2020 per cápita.
   - Interpretación: pesos de outcome fiscal por peso de FORTASEG 2020 retirado.
   - FORTAMUN, ingresos y transferencias se tratan como outcomes diagnósticos de sustitución o ajuste fiscal, no como controles.
   - La medida neta es diagnóstica, no una medición limpia de esfuerzo propio municipal, porque no tenemos ejecución, coparticipación pagada y fuente de financiamiento contable completamente trazadas.
   - Para 2020 sí se deriva la coparticipación requerida por regla DOF: 20% del monto asignado. Esta variable no mide depósitos ni ejercicio de recursos propios.

6. **Robustez retenida del benchmark TWFE**
   - Sensibilidad del DiD directo a horizonte 2015-2024, trimming/winsor del top 1% de exposición y pesos poblacionales.
   - Comparación de inferencia con errores estándar agrupados por municipio y por estado.
   - Wild-cluster bootstrap agrupado por estado para los dos outcomes del benchmark TWFE, usando regresiones residualizadas por Frisch-Waugh-Lovell y pesos Webb.
   - Diagnósticos leave-one-state-out para revisar si los coeficientes del benchmark TWFE dependen de una sola entidad federativa.
   - Covariables basales predeterminadas interactuadas con año: población, marginación, ingresos totales, ingresos propios, homicidios y nivel inicial del outcome.
   - Potencia de las pruebas conjuntas de pre-tendencias, expresada como desviación lineal mínima detectable con 80% de poder.
   - PPML para conteos de delitos registrados de narcomenudeo con offset de población.
   - Ajuste max-t y Romano-Wolf stepdown por familia de delitos registrados usando wild bootstrap por estado.
   - HonestDiD/Rambachan-Roth para sensibilidad a violaciones de tendencias paralelas.
   - Script: `Codigo/04_analysis/35_robustness_agenda.R`.
   - Estas verificaciones no agregan covariables ni efectos fijos estado-año al estimador CGBS, pues `contdid` 0.1.0 no los admite.

7. **Familia completa de delitos registrados como benchmark TWFE**
   - Estima el DiD directo para homicidios SESNSP, homicidios INEGI por ocurrencia, feminicidio, extorsión, secuestro, robo de vehículo, narcomenudeo y total de delitos registrados.
   - Robo a negocio se intenta en el script, pero en la versión actual del panel queda registrado como no estimable porque la variable es constante.
   - Reporta p-values nominales y ajustes Benjamini-Hochberg/Holm dentro de la familia.
   - Sirve para que narcomenudeo no quede como outcome escogido de forma aislada.

8. **Efectos de nivel dentro del soporte**
   - Reporta `ATT(d|d)` cerca de los percentiles 10, 25, 50, 75 y 90 de la dosis positiva.
   - Incluye bandas uniformes; ya no multiplica el slope TWFE por cambios de exposición.
   - Output: `Datos/processed/models/main_substantive_effects.csv`.

## Inputs directos

Los modelos leen únicamente estos insumos directos:

- `Datos/model_inputs/municipality_year_analysis_panel.parquet`
- `Datos/model_inputs/fiscal_adjustment_panel.parquet`

`Datos/processed/` queda como caché de construcción, diagnósticos y outputs, no como la capa de datos que alimenta directamente las estimaciones.

## Dato crítico todavía faltante

El siguiente avance metodológico no es otro modelo nacional, sino obtener el universo de elegibilidad FORTASEG 2020: municipios evaluados, no beneficiarios, componentes de la fórmula, índice o puntaje final, ranking u orden de prelación, corte, excepciones, asignaciones y coparticipación. Los archivos públicos actuales documentan reglas, fórmulas y beneficiarios, pero no entregan el universo completo ni el running variable necesario para un posible diseño local alrededor del corte.

El script opcional `Codigo/02_clean/23_fortaseg_2020_eligibility.R` registra este faltante, define el esquema esperado y escribe una auditoría de preparación para RD/local DiD. También escribe una auditoría de archivos públicos y una tabla compacta de campos faltantes para el diseño de corte. La solicitud oficial lista para copiar y pegar está en `Datos/metadata/fortaseg_2020_official_request_package.md`; el draft histórico más largo está en `Datos/raw/fortaseg/round6_official_sources/pnt_sipot/official_request_drafts.md`.

## Outputs activos

- `Datos/processed/analysis/fortaseg_main_exposure_municipality.csv`
- `Datos/processed/analysis/fortaseg_recipient_history_manifest.csv`
- `Datos/processed/fortaseg/fortaseg_treatment_audit_year.csv`
- `Datos/processed/fortaseg/fortaseg_2020_program_financial_audit.csv`
- `Datos/processed/fortaseg/fortaseg_2020_coparticipation_rule_audit.csv`
- `Datos/processed/models/main_cgbs_overall_att.csv`
- `Datos/processed/models/main_cgbs_att_curve.csv`
- `Datos/processed/models/main_cgbs_att_curve_quantiles.csv`
- `Datos/processed/models/main_cgbs_event_study.csv`
- `Datos/processed/models/main_cgbs_event_tests.csv`
- `Datos/processed/models/main_cgbs_collapsed_panel.csv`
- `Datos/processed/models/main_cgbs_sample_audit.csv`
- `Datos/processed/models/main_cgbs_sample_attrition_state.csv`
- `Datos/processed/models/main_cgbs_validation_checks.csv`
- `Datos/processed/models/main_cgbs_estimation_config.csv`
- `Datos/processed/models/main_cgbs_warnings.csv`
- `Datos/processed/models/main_did_summary.csv`
- `Datos/processed/models/main_substantive_effects.csv`
- `Datos/processed/models/main_event_coefficients.csv`
- `Datos/processed/models/main_event_tests.csv`
- `Datos/processed/models/main_extensive_intensive_coefficients.csv`
- `Datos/processed/models/main_pass_through_did_coefficients.csv`
- `Datos/processed/models/main_pass_through_event_coefficients.csv`
- `Datos/processed/models/main_pass_through_event_tests.csv`
- `Datos/processed/efipem/efipem_security_public_net_fortaseg_diagnostics.csv`
- `Datos/processed/efipem/efipem_security_measurement_audit_period.csv`
- `Datos/processed/efipem/efipem_security_measurement_audit_year.csv`
- `Datos/processed/sesnsp_crime/sesnsp_measurement_audit_period.csv`
- `Datos/processed/sesnsp_crime/sesnsp_measurement_audit_year.csv`
- `Datos/processed/models/main_ppml_narcomenudeo.csv`
- `Datos/processed/models/main_crime_family_did_summary.csv`
- `Datos/processed/models/main_crime_family_event_tests.csv`
- `Datos/processed/fortaseg/fortaseg_2020_eligibility_required_fields.csv`
- `Datos/processed/fortaseg/fortaseg_2020_eligibility_field_presence.csv`
- `Datos/processed/fortaseg/fortaseg_2020_eligibility_rd_readiness.csv`
- `Datos/processed/fortaseg/fortaseg_2020_eligibility_status.csv`
- `Datos/processed/fortaseg/fortaseg_2020_eligibility_public_file_audit.csv`
- `Datos/processed/fortaseg/fortaseg_2020_eligibility_rd_blockers.csv`
- `Datos/processed/models/robustness_did_sensitivity.csv`
- `Datos/processed/models/robustness_exposure_support_summary.csv`
- `Datos/processed/models/robustness_exposure_state_support.csv`
- `Datos/processed/models/robustness_top_exposure_municipalities.csv`
- `Datos/processed/models/robustness_cluster_inference.csv`
- `Datos/processed/models/robustness_state_wild_bootstrap.csv`
- `Datos/processed/models/robustness_leave_one_state_out.csv`
- `Datos/processed/models/robustness_conditional_baseline_trends.csv`
- `Datos/processed/models/robustness_pretrend_power.csv`
- `Datos/processed/models/robustness_crime_family_max_t.csv`
- `Datos/processed/models/robustness_ppml_count_offset.csv`
- `Datos/processed/models/robustness_honestdid_relative_magnitude.csv`
- `Datos/processed/models/main_figure_manifest.csv`
- `Datos/processed/models/robustness_figure_manifest.csv`
- `LaTeX/figures/models/main_direct_loss_exposure_support.png`
- `LaTeX/figures/models/main_cgbs_att_curve.png`
- `LaTeX/figures/models/main_cgbs_event_study.png`
- `LaTeX/figures/models/main_extensive_intensive_coefficients.png`
- `LaTeX/figures/models/main_pass_through_did_coefficients.png`
- `LaTeX/figures/models/main_pass_through_event_study.png`
- `LaTeX/figures/models/main_crime_family_forest.png`
- `LaTeX/figures/models/robustness_did_sensitivity.png`
- `LaTeX/figures/models/robustness_exposure_balance.png`
- `LaTeX/figures/models/robustness_exposure_state_support.png`
- `LaTeX/figures/models/robustness_leave_one_state_out.png`
- `LaTeX/figures/models/robustness_honestdid_relative_magnitude.png`

Las figuras se generan en `Codigo/05_figures_tables/26_main_model_figures.R` y `Codigo/05_figures_tables/36_robustness_figures.R`.

Los scripts y outputs de especificaciones exploratorias descartadas siguen fuera del pipeline activo.
