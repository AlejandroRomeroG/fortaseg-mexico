# Pipeline R

## Trabajo de conferencia y análisis previos

*Paper tigers* estudia la primera asignación de FORTASEG en 2016–2020 y las trayectorias de gasto y homicidio después de 2020 según la dependencia fiscal previa de los receptores. El padrón sale de `02_clean/03_fortaseg.R`. Los scripts `02_clean/04_sesnsp_crime.R` y `02_clean/05_mortality.R` construyen las dos series de homicidio. `03_build_panel/10_build_analysis_panel.R` las cruza con población, historia de asignación e ingresos municipales. Las variables y denominadores están en la [guía de insumos](../Datos/model_inputs/README.md).

El ejecutor `99_run_all.R` reproduce los diseños históricos de umbral y las comparaciones nacionales. Las proyecciones locales 99–104 en las subcarpetas de construcción, análisis y figuras estudian gasto registrado. Los resultados descriptivos de conferencia se reproducen con el [desglose de asignación 2020](05_figures_tables/105_conference_allocation_audit.R) y las [trayectorias de entrada y retiro](05_figures_tables/106_conference_outcomes.R). La [cobertura nacional por fuente y año](05_figures_tables/107_data_coverage.R) se calcula sobre el mismo panel. El [validador 22](tests/22_validate_paper_tigers.R) reconstruye las cifras desde el Anexo A, el padrón y las fuentes de resultados. Los moderadores pendientes se documentan en la [guía para agentes](../AGENTS.txt).

## Piloto LoTTA de octubre de 2026

`04_analysis/66_lotta_assignment_pilot.R` estima diez especificaciones de
asignación, separando las reglas 2019 y 2020. `04_analysis/67_lotta_withdrawal_pilot.R`
prepara y estima treinta modelos del contraste 2021–2022 menos 2019–2020,
con el corte legal fijo de 100 mil y seis resultados. Ambos preservan todos
los intentos y aplican los criterios del plan fechado antes de estimar.
El corte estimado por 66 no determina la muestra ni los modelos de 67.

El entorno aislado se instala con `00_setup/02_build_lotta_jags.sh` y
`00_setup/02_install_lotta_runtime.R`. Los paquetes se guardan en
`R_libs_lotta`, sin sustituir las dependencias anteriores. Ejecutar desde
la raíz mediante `Rscript`, fuera de `99_run_all.R`:

```sh
Rscript Codigo/04_analysis/66_lotta_assignment_pilot.R
Rscript Codigo/05_figures_tables/66_lotta_assignment_diagnostics.R
Rscript Codigo/04_analysis/67_lotta_withdrawal_pilot.R --stage=all --workers=2
Rscript Codigo/05_figures_tables/67_lotta_withdrawal_diagnostics.R
Rscript Codigo/tests/09_validate_lotta_pilot.R
Rscript Codigo/05_figures_tables/68_lotta_pilot_figures_tables.R
```

El script 67 admite `--stage=prepare`, `--stage=fit` y `--stage=summarize`,
así como subconjuntos `--outcome=` y `--model=`. No lanzar dos procesos
sobre el mismo ajuste: el checkpoint final permite reuso, pero no es un
lock de una cadena en curso. Los procesos por subconjuntos deben ser disjuntos.

`tests/09_validate_lotta_pilot.R` reconstruye muestras y resúmenes desde
las fuentes y cadenas sin ejecutar las funciones de estimación.
`05_figures_tables/68_lotta_pilot_figures_tables.R` genera figuras, tabla
y nota de resultados. Un posterior con mezcla deficiente no acredita
inferencia; convergencia tampoco demuestra identificación ni buen ajuste.
La interpretación de la retirada conserva `delta = psi + B` y reporta
escenarios de deriva. Consultar el plan y las adendas en `Datos/metadata/`.

## Extensión de sensibilidad y CNGMD hasta 2024

`04_analysis/60_rd_event_sensitivity.R` construye siete cambios anuales del
salto respecto de 2020 y su covarianza RBC conjunta, y ejecuta HonestDiD
con restricciones de magnitud relativa. `tests/08_validate_rd_event_sensitivity.R`
verifica de forma independiente muestras, covarianzas y conjuntos C-LF.
`05_figures_tables/60_rd_event_sensitivity_figures.R` genera dos figuras y la nota.

`03_build_panel/62_rd_cngmd2024_inputs.R` amplía presupuesto hasta 2024 y
capacidades hasta la ola 2024, conservando estados de respuesta y población fija.
`04_analysis/63_rd_cngmd2024.R` estima seis resultados por seis especificaciones
predefinidas. `tests/07_validate_rd_cngmd2024.R` audita fuentes y cálculos.
`05_figures_tables/64_rd_cngmd2024_figures.R` genera la tabla, figura y nota.
`04_analysis/65_rd_cngmd_budget_influence.R` es un diagnóstico adicional posterior
al primer ajuste: omite por turno todos los municipios completos dentro de b45
para los tres resultados monetarios, sin reemplazar las estimaciones originales.

Los planes y adendas fechados están en `Datos/metadata/`. Los microdatos 2025
son fuentes de resultados de 2023–2024, no observaciones de capacidades de 2025.
El desglose documental y la comprobación de archivos se reproducen con
`python3 Codigo/01_download/audit_cngmd2025_sources_2026_09_09.py`.

Los diagnósticos de asignación no seleccionan resultados posteriores.
`04_analysis/61_rd_sharp_structural_gate.R` contrasta subuniversos definidos por
condiciones suficientes y documenta su soporte y su dependencia del vintage
delictivo. El puente entre vintages poblacionales se reproduce con
`python3 Codigo/04_analysis/rd_vintage_assignment_bridge_2026_09_09.py`.

## Extensión de retirada 2021 (septiembre de 2026)

La ruta nueva es exploratoria y se distingue de la asignación de 2019.
`03_build_panel/19_rd_withdrawal_inputs.R` reconstruye resultados con población
fija y cobertura mensual SESNSP. `04_analysis/56_rd_withdrawal_2021.R` compara
2021--2022 con 2019--2020 mediante diferencias en discontinuidades; conserva
los seis resultados, cocientes fuzzy descriptivos, ventanas e inferencias.
`04_analysis/57_rd_50k_assignment_gate.R` audita sólo asignación en 50 mil,
sin buscar resultados posteriores. `tests/06_validate_rd_withdrawal_outputs.R`
comprueba muestras, fórmulas, inferencia, multiplicidad y fuentes;
`05_figures_tables/58_rd_withdrawal_figures_tables.R` genera el informe,
la tabla y las figuras. Todos se integran a `99_run_all.R`.

Ver `Datos/metadata/rd_withdrawal_2021_analysis_plan.md` y
`Datos/metadata/rd_withdrawal_2021_results_memo.md`. La revisión independiente
de los análisis previos está en `rd_existing_analysis_audit_2026_09_09.md`.
La existencia de primera etapa no acredita un efecto causal exclusivo de
FORTASEG; tampoco los contrastes nominalmente significativos validan el diseño.

## Ejecución completa

Corre todo desde la raíz del proyecto:

```r
source("Codigo/99_run_all.R")
```

O corre una fuente a la vez:

```r
source("Codigo/00_setup/01_inventory.R")
source("Codigo/02_clean/02_crosswalks_conapo_deflators.R")
source("Codigo/02_clean/03_fortaseg.R")
source("Codigo/02_clean/24_fortaseg_eligibility_reconstruction.R")
source("Codigo/02_clean/04_sesnsp_crime.R")
source("Codigo/02_clean/05_mortality.R")
source("Codigo/02_clean/06_efipem.R")
source("Codigo/02_clean/21_efipem_manual_security_dictionary.R")
source("Codigo/02_clean/07_ramo33_fortamun.R")
source("Codigo/03_build_panel/10_build_analysis_panel.R")
source("Codigo/03_build_panel/18_fiscal_adjustment_pivot.R")
source("Codigo/02_clean/08_cngmd.R")
source("Codigo/02_clean/48_cngmd_security_mechanisms.R")
source("Codigo/04_analysis/47_fuzzy_rd_population_gate.R")
source("Codigo/02_clean/49_population_threshold_policy_confounders.R")
source("Codigo/04_analysis/50_rd_did_mechanisms_outcomes.R")
source("Codigo/04_analysis/52_population_threshold_cotreatment_audit.R")
source("Codigo/04_analysis/53_rd_temporal_2019.R")
source("Codigo/04_analysis/54_rd_temporal_q4_exploration.R")
source("Codigo/05_figures_tables/51_rd_figures.R")
source("Codigo/05_figures_tables/55_rd_temporal_figures.R")
source("Codigo/tests/05_validate_fortaseg_eligibility_reconstruction.R")
source("Codigo/tests/03_validate_rd_outputs.R")
source("Codigo/tests/04_validate_rd_temporal_outputs.R")
source("Codigo/04_analysis/24_cgbs_continuous_did.R")
source("Codigo/04_analysis/25_main_models.R")
source("Codigo/04_analysis/35_robustness_agenda.R")
source("Codigo/05_figures_tables/26_main_model_figures.R")
source("Codigo/05_figures_tables/36_robustness_figures.R")
```

Las salidas de construccion quedan en `Datos/processed/`. Los insumos que leen
directamente los modelos quedan en `Datos/model_inputs/`. Las tablas grandes se
guardan en Parquet; las tablas de uso directo y diagnosticos compactos tambien
se guardan como CSV.

## Diseño histórico del ejecutor principal en el umbral de 100 mil

El estimando principal es la **forma reducida local** de cruzar el umbral de
100,000 habitantes usado por las reglas FORTASEG. Es, por tanto, el efecto del
paquete de políticas que cambia en ese umbral sobre cada resultado local; no se
interpreta automáticamente como un efecto exclusivo de FORTASEG.

La construcción reproduce el dato administrativo disponible al momento de cada
regla. `02_clean/02_crosswalks_conapo_deflators.R` armoniza dos vintages
históricos de CONAPO: para la regla 2019 usa la población proyectada de 2018 del
vintage municipal 2010--2030 archivado, y para la regla 2020 usa la población
proyectada de 2019 del vintage municipal 2015--2030. No se sustituye la variable
de asignación por una proyección CONAPO revisada ex post. Además,
`02_clean/03_fortaseg.R` integra la distribución principal y el componente
complementario de 2016: 300 asignaciones principales, 84 complementarias, 76
superpuestas y 8 municipios adicionales, para 308 receptores únicos.
`02_clean/24_fortaseg_eligibility_reconstruction.R` codifica además las
fórmulas de elegibilidad 2016--2020. Para 2019 reproduce exactamente los 252
beneficiarios al unir 234 municipios del criterio poblacional con los 18
registros de los subconjuntos especiales publicados por el SESNSP. Para 2020,
el criterio poblacional recupera 238 de 286 beneficiarios sin falsos positivos;
los 48 restantes quedan en un padrón explícito de insumos pendientes.

La secuencia reproducible es:

1. `02_clean/08_cngmd.R` extrae los cinco ZIPs exactos de M1, M2 y M4 de
   2019/2021 que requiere la auditoría de cointervenciones. `99_run_all.R`
   fuerza temporalmente `CNGMD_MODE=threshold_cotreatments` y elimina cualquier
   límite `CNGMD_MAX_ZIPS`; así no reconstruye innecesariamente todo el censo.
2. `02_clean/48_cngmd_security_mechanisms.R` lee directamente los ZIP oficiales
   CNGMD 2021 y 2023, conserva la distinción entre cero estructural y no
   especificado, y construye mecanismos comparables para 2019--2022 con
   cobertura y QA auditable.
3. `04_analysis/47_fuzzy_rd_population_gate.R` construye el score histórico,
   verifica el contrato de la regla, estima primeras etapas de recepción y dosis,
   densidad y balance pretratamiento sin mirar outcomes posteriores. La cohorte
   2019 es primaria; la regla 2020 queda como corroboración mediante cambios.
4. `02_clean/49_population_threshold_policy_confounders.R` audita otras
   intervenciones vinculadas al mismo corte, incluida PRONAPRED y reglas de
   policía, justicia cívica, planeación urbana y gobierno municipal.
5. `04_analysis/50_rd_did_mechanisms_outcomes.R` estima formas reducidas para
   mecanismos CNGMD y resultados de seguridad. La familia confirmatoria usa un
   ancho común de 30 mil habitantes, corrección Holm, inferencia agrupada por
   estado y exclusiones tipo donut. Los barridos anuales/MSE son descriptivos.
6. `04_analysis/52_population_threshold_cotreatment_audit.R` prueba proxies
   CNGMD del Modelo Homologado de Justicia Cívica y huellas PUMOT, reestima
   primeras etapas/outcomes excluyendo conjuntamente estados con leyes de 100
   mil actualmente documentadas y aplica un gate de equivalencia binario con
   SESOI de +/-0.10. Los proxies no sustituyen padrones reales de implementación
   y la matriz legal estatal se declara explícitamente no exhaustiva.
7. `04_analysis/53_rd_temporal_2019.R` construye resultados mensuales y
   trimestrales con población fija del score 2019. El contraste confirmatorio
   es `(T2 2019 - T1 2019) - (T2 2018 - T1 2018)` para homicidios INEGI y
   SESNSP. La primera ministración fue escalonada entre abril y junio, por lo
   que esta extensión es una prueba de compatibilidad temporal del paquete del
   umbral, no un event study alineado a una fecha común de pago.
8. `04_analysis/54_rd_temporal_q4_exploration.R` conserva, con etiqueta post
   hoc, la caída observada en T4. Agrega placebos históricos, comparación con
   el promedio 2016--2018, 29 exclusiones estatales y 9,999 réplicas
   wild-cluster. Que esta señal sea estable no la convierte en confirmatoria.
9. `05_figures_tables/51_rd_figures.R` y
   `05_figures_tables/55_rd_temporal_figures.R` producen las figuras activas;
   `tests/03_validate_rd_outputs.R` y
   `tests/04_validate_rd_temporal_outputs.R` validan contratos, cobertura,
   estimandos, multiplicidad y sensibilidades.

Los cocientes Wald normalizados por recepción FORTASEG o por 100 pesos reales
per cápita se reportan sólo como **normalizaciones descriptivas secundarias**.
La asignación en el año de la regla está asociada con una trayectoria de
tratamiento 2016--2020, y la exclusión de cointervenciones en el mismo umbral no
está aclarada. Por ello esos cocientes no son un LATE anual de recepción ni un
efecto marginal de una dosis continua.

Las auditorías 49 y 52 permanecen en estado `not_cleared`: no basta con que
PRONAPRED o un proxy CNGMD no exhiban un salto convencionalmente significativo.
El gate de equivalencia no descarta saltos sustantivos de cointervenciones, no
hay padrones municipales reales de MNPJC/PUMOT y la matriz de leyes estatales no
es exhaustiva. Hasta resolverlo, cualquier lenguaje causal
FORTASEG-específico debe evitarse.

## DiD continuo y TWFE como análisis complementarios

`04_analysis/24_cgbs_continuous_did.R` implementa Callaway--Goodman-Bacon--
Sant'Anna (CGBS) mediante el procedimiento CCK data-adaptive de
`contdid::cont_did()`. Para cada outcome exige observaciones en los ocho años de
la ventana balanceada, promedia 2017--2020 como periodo pre y 2021--2024 como
periodo post, y compara receptores FORTASEG 2020 con dosis positiva contra
municipios nunca receptores 2016--2020 con dosis cero.

Sus parámetros son la curva de efectos de nivel `ATT(d|d)` y el resumen
`ATT^{loc} = E[ATT(D|D) | D > 0]`. El event study agregado usa 2020 como
referencia y bandas simultáneas. La derivada ACRT se guarda sólo como diagnóstico
exploratorio y requiere strong parallel trends para una lectura causal.

La rama CCK de `contdid` 0.1.0 no admite covariables ni efectos fijos
estado-año. `04_analysis/25_main_models.R` conserva regresiones lineales TWFE
con efectos fijos municipales y estado-año como benchmark. Ni CGBS, ni TWFE,
ni el experimento DML variante en el tiempo son el estimando local de ese
diseño histórico. Los outputs `main_did_*` y `main_event_*` no deben describirse
como CGBS. La reproducción de CGBS requiere `contdid` 0.1.0 y `npiv`.

Salidas principales:

- `conapo/population_municipality_year_rule_vintage_2010_2030` y `conapo/population_municipality_year_rule_vintage_2015_2030`: vintages históricos de población usados por las reglas 2019 y 2020, respectivamente.
- `fortaseg/fortaseg_allocations_municipality_year`: montos FORTASEG 2016-2020 con clave municipal; 2016 integra la distribución principal y el componente complementario completo.
- `fortaseg/fortaseg_2016_allocation_components`: auditoría municipal separada de los componentes principal, complementario y total 2016 (308 receptores únicos; 84 premios complementarios, de los cuales 76 se superponen y 8 son nuevos).
- `fortaseg/fortaseg_treatment_audit_year`: auditoría anual del tratamiento FORTASEG, con beneficiarios, montos usados, disponibilidad de ejecución, coparticipación requerida 2020 derivada de regla y faltantes documentales.
- `fortaseg/fortaseg_2020_coparticipation_rule_audit`: auditoría de la regla 2020 que fija la coparticipación requerida en 20% del monto asignado; no mide depósitos ni ejecución.
- `fortaseg/fortaseg_2020_program_financial_audit`: auditoría financiera 2020 por programa, con montos convenidos, modificados, comprometidos, devengados y pagados.
- `fortaseg/fortaseg_eligibility_formula_inventory`: criterios, ponderadores, periodos, fuentes y bloqueadores de las reglas de elegibilidad 2016--2020.
- `fortaseg/fortaseg_eligibility_reconstruction_municipality_year` y `fortaseg_eligibility_reconstruction_validation`: reconstrucción municipal 2019--2020 y matrices de coincidencia contra los padrones observados.
- `fortaseg/fortaseg_2019_special_criterion_roster`: transcripción validada de los 2 municipios fronterizos, 3 portuarios y 13 turísticos publicados por el SESNSP.
- `fortaseg/fortaseg_2020_unresolved_special_beneficiaries`: 48 beneficiarios de 2020 entre 50 mil y 100 mil habitantes cuya ruta especial requiere los archivos administrativos faltantes.
- `sesnsp_crime/sesnsp_selected_outcomes_municipality_year`: outcomes anuales de incidencia delictiva.
- `sesnsp_crime/sesnsp_selected_outcomes_municipality_month`: versión mensual compacta de los outcomes seleccionados, con indicador de apagón cuando el total mensual de delitos es cero.
- `sesnsp_crime/sesnsp_measurement_audit_period`: auditoria por periodo y muestra de cobertura municipal, ceros de narcomenudeo y peso de registros no municipales/inespecificos en SESNSP.
- `sesnsp_crime/sesnsp_measurement_audit_year`: auditoria anual equivalente para revisar cobertura, ceros y registros no municipales por año.
- `inegi_mortality/homicides_by_occurrence_municipality_year`: homicidios INEGI por municipio de ocurrencia.
- `inegi_mortality/homicides_by_occurrence_municipality_month` y `homicide_occurrence_month_validity`: conteos mensuales y auditoría de mes de ocurrencia. La definición ICD-10 es X85--Y09 más Y87.1; Y87.0/Y87.2 se excluyen.
- `efipem/efipem_municipal_annual_summary_2015_onward`: finanzas municipales anuales.
- `efipem/efipem_security_manual_dictionary`: diccionario auditable de clasificacion manual de egresos EFIPEM relacionados con seguridad publica.
- `efipem/efipem_security_manual_municipality_year`: gasto de seguridad EFIPEM por municipio-año usando la clasificacion manual.
- `efipem/efipem_security_public_net_fortaseg_diagnostics`: diagnostico de gasto de seguridad bruto menos asignacion anual FORTASEG; sirve para documentar limites de medicion de esfuerzo propio.
- `efipem/efipem_security_measurement_audit_period`: auditoria por periodo y muestra de ceros, gasto positivo y valores netos negativos en el outcome fiscal de seguridad.
- `efipem/efipem_security_measurement_audit_year`: auditoria anual equivalente para revisar cambios de cobertura y medicion por año.
- `ramo33_fortamun/fortamun_municipality_year`: FORTAMUN/Ramo 33 por municipio-año.
- `fortaseg/fortaseg_2020_eligibility_status`: estatus del universo/ranking/corte de elegibilidad FORTASEG 2020; actualmente se usa como diagnostico de dato faltante para un posible diseno local de corte.
- `fortaseg/fortaseg_2020_eligibility_field_presence`: presencia/ausencia de los campos requeridos, condicionales y preferidos para evaluar ranking/corte.
- `fortaseg/fortaseg_2020_eligibility_rd_readiness`: resumen de si el archivo disponible permite solo documentación, universo con no beneficiarios, ranking sin corte, o candidato a RD/local DiD.
- `fortaseg/fortaseg_2020_eligibility_public_file_audit`: auditoria de los archivos publicos 2020 revisados y los tipos de evidencia que contienen.
- `fortaseg/fortaseg_2020_eligibility_rd_blockers`: campos todavia faltantes para estimar un diseno local alrededor del corte de elegibilidad.
- `fortaseg/fortaseg_2016_2020_official_response_required_fields`: esquema minimo solicitado para validar reglas de seleccion y datos crudos FORTASEG 2016-2020, incluyendo lista complementaria 2016, base completa 2019, variables crudas, ranking/corte, etapas de asignacion/ejecucion y coparticipacion.
- `fortaseg/fortaseg_official_response_file_inventory`: inventario ligero de archivos colocados en `Datos/raw/fortaseg/official_response_2016_2020/` y `Datos/raw/fortaseg/official_response_successors_2021/`, con hojas y nombres de columnas preliminares cuando se pueden leer.
- `fortaseg/fortaseg_official_response_status`: estatus de si ya existen archivos oficiales historicos o de posibles sucesores/compensaciones post-2021; esos archivos son diagnosticos hasta que se armonicen manualmente.
- `Datos/model_inputs/municipality_year_analysis_panel`: panel municipio-año usado para construir la exposición y outcomes principales.
- `Datos/model_inputs/fiscal_adjustment_panel`: panel fiscal con las definiciones manuales de gasto en seguridad usado por los modelos.
- `cngmd/cngmd_security_mechanisms_2019_2022`, `cngmd_security_mechanisms_dictionary`, `cngmd_security_mechanisms_pair_coverage` y `cngmd_security_mechanisms_qa`: panel reproducible de mecanismos, diccionario, cobertura pareada y controles de calidad.
- `Datos/model_inputs/fortaseg_population_rd_rule_year_panel`: universo municipal, score histórico y tratamiento observado para las reglas 2019 y 2020.
- `models/rd_population_rule_contract`, `rd_population_first_stage_rdrobust`, `rd_population_density`, `rd_population_preprogram_balance` y `rd_population_gate_status`: contrato, primera etapa y gate outcome-blind del diseño local.
- `policy_confounders/population_100k_policy_inventory` y `population_100k_exclusion_audit_status`: inventario y estado reproducible de la restricción de exclusión en el umbral.
- `policy_confounders/population_threshold_cotreatment_analysis_rows`, `population_threshold_cotreatment_outcome_manifest` y `population_threshold_pumot_harmonization`: microdatos analíticos, definiciones y armonización de proxies MHJC/PUMOT usados por la auditoría 52.
- `policy_confounders/population_threshold_state_exclusion_samples` y `population_threshold_cotreatment_audit_status`: contratos de las exclusiones estatales conocidas y conclusión `not_cleared`; la lista legal es no exhaustiva.
- `models/rd_population_cotreatment_proxy_estimates`, `rd_population_state_exclusion_first_stages`, `rd_population_state_exclusion_outcomes`, `rd_population_cotreatment_missingness` y `rd_population_cotreatment_equivalence_gates`: estimaciones de proxies, muestras restringidas, missingness y gates de equivalencia con SESOI binario de +/-0.10.
- `diagnostics/population_threshold_cotreatment_qa`: QA reproducible del auditor de cointervenciones.
- `models/rd_threshold_dynamic_first_stages`: saltos en recepción/dosis anual y en la trayectoria 2019--2020; documenta por qué los Wald del año de regla son sólo normalizaciones descriptivas.
- `models/rd_cngmd_mechanism_confirmatory`, `rd_cngmd_mechanism_cluster_state` y `rd_cngmd_mechanism_donut_sensitivity`: familia confirmatoria de mecanismos y sus sensibilidades.
- `models/rd_security_confirmatory`, `rd_security_confirmatory_cluster_state`, `rd_security_donut_sensitivity` y `rd_security_event_estimates`: resultados de seguridad confirmatorios y barrido anual descriptivo.
- `models/rd_outcome_design_status` y `rd_significant_primary_results`: jerarquía de interpretación, advertencias activas y resultados primarios que sobreviven la corrección confirmatoria.
- `models/rd_figure_manifest`: figuras activas de la ruta del umbral poblacional.
- `Datos/model_inputs/rd_temporal_2019_monthly_panel` y `rd_temporal_2019_quarter_contrasts`: panel mensual cero-completado/auditado y microdatos de los contrastes trimestrales.
- `models/rd_temporal_2019_confirmatory`, `rd_temporal_2019_pretransfer_negative_control`, `rd_temporal_2019_placebo` y `rd_temporal_2019_status`: familia temporal preespecificada y conclusión reproducible `no_confirmatory_q2_signal`.
- `models/rd_temporal_q4_main_exploratory`, `rd_temporal_q4_historical_placebos`, `rd_temporal_q4_leave_one_state_out`, `rd_temporal_q4_wild_cluster` y `rd_temporal_q4_delayed_status`: auditoría post hoc del patrón tardío; no sustituye la familia confirmatoria.
- `policy_confounders/iph_movil_pilot_2019_roster`: padrón federal del lanzamiento del 12 de noviembre; sus 15 municipios no se superponen con la muestra local h=30 mil.
- `metadata/rd_temporal_2019_timing_audit`: cronología oficial de reglas, ministraciones escalonadas, MNPJC e IPH-Móvil.
- `models/rd_temporal_figure_manifest`: cuatro figuras temporales en `LaTeX/figures/rd_temporal/`.
- `analysis/fortaseg_main_exposure_municipality`: exposiciones municipales principales, incluyendo pérdida directa FORTASEG 2020, dependencia histórica y grupo de historia de recepción.
- `analysis/fortaseg_recipient_history_manifest`: conteos y soporte por receptores 2020, receptores históricos sin asignación 2020 y nunca receptores.
- `models/main_cgbs_overall_att`: `ATT^{loc}` complementario, su inferencia y la validación contra el oráculo de DiD binario en la misma muestra balanceada.
- `models/main_cgbs_att_curve`: curva CCK de `ATT(d|d)`, bandas puntuales y uniformes, soporte interior p5-p95 y ACRT exploratorio.
- `models/main_cgbs_att_curve_quantiles`: valores de la curva cercanos a los percentiles 10, 25, 50, 75 y 90 de la dosis positiva.
- `models/main_cgbs_event_study` y `models/main_cgbs_event_tests`: event study agregado de efectos de nivel con referencia 2020, bandas simultáneas y pruebas conjuntas de pre-tendencias.
- `models/main_cgbs_collapsed_panel`: panel balanceado colapsado a los promedios 2017--2020 y 2021--2024 usado por CCK.
- `models/main_cgbs_sample_audit` y `models/main_cgbs_sample_attrition_state`: inclusión, soporte y attrition de la muestra CGBS por outcome y estado.
- `models/main_cgbs_validation_checks`, `models/main_cgbs_estimation_config` y `models/main_cgbs_warnings`: verificaciones reproducibles, configuración/versiones y advertencias del análisis CGBS complementario.
- `models/main_did_summary`: benchmark TWFE lineal no primario con pérdida directa FORTASEG 2020; incluye dependencia histórica como comparación secundaria.
- `models/main_substantive_effects`: tabla de nivel CGBS en los percentiles 10, 25, 50, 75 y 90 de la dosis positiva, con bandas uniformes; ya no multiplica un slope TWFE por contrastes de exposición.
- `models/main_event_tests`: pruebas de pre-tendencias del event study TWFE y de la comparación histórica.
- `models/main_extensive_intensive_coefficients`: descomposición entre margen de receptor 2020 y pendiente de pérdida entre receptores.
- `models/main_pass_through_did_coefficients`: pass-through fiscal y sustitución en pesos per cápita, incluyendo seguridad bruta, seguridad neta de asignación FORTASEG, gasto no seguridad, presupuesto municipal total, ingresos propios, transferencias federales y FORTAMUN pagado.
- `models/main_ppml_narcomenudeo`: PPML para conteos de delitos registrados de narcomenudeo con offset poblacional.
- `models/main_crime_family_did_summary`: familia de delitos registrados con coeficientes DiD, p-values nominales y ajustes Benjamini-Hochberg/Holm.
- `models/main_crime_family_event_tests`: pruebas de pre-tendencias y post-tratamiento para la familia de delitos registrados.
- `models/robustness_did_sensitivity`: sensibilidad del DiD de pérdida directa a horizonte, trimming/winsor y pesos poblacionales.
- `models/robustness_exposure_support_summary`: resumen nacional del soporte de la exposición directa FORTASEG 2020, incluyendo masa en cero, exposición positiva y denominadores faltantes.
- `models/robustness_exposure_state_support`: soporte por estado, conteos de receptores/nunca receptores, denominadores faltantes y contribución a la varianza de exposición dentro de estado.
- `models/robustness_top_exposure_municipalities`: municipios con mayor pérdida directa FORTASEG 2020 y exposición centrada dentro de estado.
- `models/robustness_cluster_inference`: comparación entre errores estándar agrupados por municipio y por estado para los modelos del benchmark TWFE.
- `models/robustness_state_wild_bootstrap`: p-values wild-cluster bootstrap agrupando por estado para los dos outcomes del benchmark TWFE.
- `models/robustness_leave_one_state_out`: diagnósticos leave-one-state-out para los dos slopes del benchmark TWFE de pérdida directa.
- `models/robustness_conditional_baseline_trends`: DiD de pérdida directa con covariables basales predeterminadas interactuadas flexiblemente con año.
- `models/robustness_pretrend_power`: potencia de las pruebas conjuntas de pre-tendencias, reportando desviaciones lineales mínimas detectables con 80% de poder.
- `models/robustness_crime_family_max_t`: ajuste max-t y Romano-Wolf stepdown por familia de delitos registrados usando wild bootstrap por estado.
- `models/robustness_ppml_count_offset`: PPML para conteos de delitos registrados de narcomenudeo con offset poblacional.
- `models/robustness_honestdid_relative_magnitude`: intervalos Rambachan-Roth/HonestDiD para sensibilidad a tendencias paralelas.
- `models/main_figure_manifest`: figuras del bloque CGBS/TWFE complementario.
- `models/robustness_figure_manifest`: figuras activas de robustez.

Notas:

- La tabla mensual compacta de outcomes SESNSP se genera siempre. La tabla
  completa a nivel modalidad-delito-mes puede ser muy pesada. Para generarla:
  `Sys.setenv(WRITE_SESNSP_MONTHLY = "true")` antes de correr `04_sesnsp_crime.R`.
- EFIPEM `security_keyword_expenditure` queda solo como antecedente exploratorio. Los modelos fiscales principales usan el diccionario manual `efipem/efipem_security_manual_dictionary`.
- En mortalidad, los archivos por año de registro pueden contener `anio_ocur` de años anteriores; filtra el periodo del modelo al armar el panel final.
- En FORTAMUN 2016-2017 se empatan municipios por nombre contra el catalogo INEGI; las filas de `Gobierno de la Entidad` se excluyen del panel municipio-año y se guardan aparte en `ramo33_fortamun/fortamun_state_government_records_excluded`.

## Scripts opcionales

FORTASEG 2020 eligibility/ranking/cutoff is not part of the active pipeline because
the public files currently available do not include the full evaluated universe with
nonbeneficiaries, final score, ranking, cutoff, and exceptions. Once an official
CSV/XLSX response is placed under `Datos/raw/fortaseg/eligibility_2020/`, run:

```r
source("Codigo/02_clean/23_fortaseg_2020_eligibility.R")
```

If no source file is present, the script writes an explicit missing-source status
and required-field schema under `Datos/processed/fortaseg/`, including
`fortaseg_2020_eligibility_field_presence` and
`fortaseg_2020_eligibility_rd_readiness`. It also writes
`fortaseg_2020_eligibility_public_file_audit` and
`fortaseg_2020_eligibility_rd_blockers` so the missing data request is explicit
and reproducible.

The same optional script also audits the secondary official-response folders for
historical and successor data. Place historical 2016-2020 responses under
`Datos/raw/fortaseg/official_response_2016_2020/` and any post-2021 successor or
compensation files under `Datos/raw/fortaseg/official_response_successors_2021/`.
The script writes `fortaseg_official_response_file_inventory` and
`fortaseg_official_response_status`; these are intake diagnostics only and do
not change the active models until the files are harmonized into the FORTASEG
cleaner and analysis panel. The copy-paste official request package is stored at
`Datos/metadata/fortaseg_2020_official_request_package.md`.

El builder especializado `02_clean/48_cngmd_security_mechanisms.R` corre desde
los ZIP oficiales sin depender del extractor general. Sin embargo,
`02_clean/08_cngmd.R` también forma parte de la ruta activa porque la auditoría
52 necesita sus tablas M1, M2 y M4 de CNGMD 2019/2021. `99_run_all.R` usa el
modo dirigido `threshold_cotreatments`; el propio script 52 también lo invoca
si detecta que faltan esos Parquet. Para procesar sólo seguridad y justicia:

```r
Sys.setenv(CNGMD_MODE = "security")
source("Codigo/02_clean/08_cngmd.R")
```

Para una prueba corta:

```r
Sys.setenv(CNGMD_MAX_ZIPS = "5")
source("Codigo/02_clean/08_cngmd.R")
```

Antes de volver a correr manualmente el pipeline completo, elimina esos límites
o usa `source("Codigo/99_run_all.R")`, que los neutraliza temporalmente.

El experimento de DiD continuo con tratamiento variante en el tiempo y Double/Debiased
Machine Learning no forma parte del pipeline principal. Para reproducirlo:

```r
source("Codigo/04_analysis/44_timevarying_fortaseg_treatment.R")
source("Codigo/04_analysis/45_dml_timevarying_contdid_experiment.R")
source("Codigo/05_figures_tables/46_dml_timevarying_contdid_figures.R")
source("Codigo/tests/02_validate_dml_timevarying_outputs.R")
```

El tratamiento primario es la asignación FORTASEG real anual dividida por la
población fija de 2015. Compara dosis positivas preseleccionadas en los cuantiles
33 y 67 de 2018--2020. El script llama
`causalweight::didcontDMLpanel()` por separado para cada año y horizonte, con
una sola observación por municipio, historias completas disponibles y cambios
dinámicos contra 2019 cuando la dosis es la de 2020. Incluye sensibilidades al
learner, ancho de banda y construcción del GPS, además de diagnósticos de
soporte, ESS, trimming, warnings y multiplicidad Holm.

Este diseño estima el margen intensivo entre receptores (dosis alta frente a
baja), no la abolición frente a dosis cero. Por ello es exploratorio y no
reemplaza la forma reducida local del umbral poblacional. Tampoco se define una
dosis sucesora después de 2020: FORTASEG es cero para todos y no existe en el
proyecto una transferencia municipal sucesora armonizada.

Las salidas quedan en `Datos/processed/models/experimental_dml_timevarying_*`,
las figuras en `LaTeX/figures/models/experimental_dml_timevarying_*` y el memo
metodológico en `Datos/metadata/experimental_dml_timevarying_contdid_memo.md`.
La lectura del artículo y su mapeo al proyecto está en
`Literatura/time_varying_continuous_did_dml_notes.md`.
