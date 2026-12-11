# Auditoría independiente del insumo de asignación para un piloto LoTTA

Fecha: 2026-10-05. Alcance: datos de asignación y código de construcción; no se estimaron efectos causales ni se consultaron valores de outcomes. Sólo se escribieron tres archivos propios bajo `tmp/`. Reproducción: `Rscript tmp/auditorias/lotta/lotta_assignment_panel_check_2026_10_05.R`. El JSON del mismo nombre guarda todos los conteos, bins, esquemas y cruces.

## Insumos y trazabilidad

`Datos/model_inputs/fortaseg_population_rd_rule_year_panel.parquet`: 4,914 filas, 29 columnas, 2,457 municipios por año-regla 2019/2020; claves únicas y población finita positiva. Script constructor: `Codigo/04_analysis/47_fuzzy_rd_population_gate.R:39–89`. Población 2019-regla = referencia 2018 del vintage CONAPO 2010–2030 archivado en 2013. Población 2020-regla = referencia 2019 del vintage CONAPO 2015–2030, archivos 2019-08-23. No son poblaciones contemporáneas de dos años tomadas de una misma proyección.

Variables suficientes para el piloto de asignación: `cvegeo`, `cve_ent`, `rule_year`, `population`, `population_reference_year`, `population_source_id`, `projection_vintage`, `running_population` (= población − 100000), `above_100k`, `received_fortaseg`, `amount_nominal`, `allocation_records`, `amount_types`. `received_fortaseg` es exactamente 1(asignación/convenio positivo), no recepción bancaria. No hay faltantes en población, running, indicador ni monto nominal. Identificadores/fuentes adicionales: `municipality_name`, `state_name`, `year.x`, `year.y`, `component_rows`, `age_groups`, `sexes`, `state_source_file`, `source_original_url`, `source_archive_url`, `source_retrieved_date`, `analysis_role`, `source_part`, `source_file`, `amount_nominal_millions`, `selection_route_observed`. El JSON detalla tipos y faltantes.

Dos advertencias de campos: `selection_route_observed` se construye desde D y Z; no es una covariable independiente de elegibilidad. `amount_nominal_millions` conserva NA para los 4,376 no beneficiarios, aunque `amount_nominal` sea cero: no usar ese campo para borrar observaciones o inferir ausencia de monto. Las fuentes geográficas tienen columnas específicas por vintage, de modo que `state_name` es NA en las 2,457 filas de 2019, sin afectar `cve_ent`.

`Datos/model_inputs/rd_withdrawal_2021_panel.parquet`: 19,656 filas = 2,457 municipios × 2017:2024. Script `Codigo/03_build_panel/19_rd_withdrawal_inputs.R` conserva `population_fixed`, `running_2020`, `running_2019`, `receipt_2020`, `allocation_2020`, `score_2019_source`, `score_2020_source` y `dose_2020_100mxn_pc`. Comprobé igualdad exacta del score, población, asignación y monto 2020 con el panel regla; los campos se repiten por año. Para modelar asignación hay que deduplicar a municipio; tratar las ocho filas como unidades independientes inflaría la muestra. El panel retirada no incorpora las membresías especiales ni historia anual 2016–2020.

## Conteos reproducidos

| Regla | Debajo: municipios / asignados | Arriba: municipios / asignados |
|---|---:|---:|
| 2019 | 2223 / 18 | 234 / 234 |
| 2020 | 2219 / 48 | 238 / 238 |

No hay municipio exactamente en 100 mil. Los más cercanos: 2019 Rioverde 99,723.6259 (D=0), Teziutlán 100,379.5257 (D=1); 2020 Tamazunchale 99,598 (D=0), Tihuatlán 100,234 (D=1). Localmente no hay scores repetidos hasta ±50 mil; en 2020 sí hay masa discreta/empates más lejos del corte.

| Regla | Ventana | Debajo n / D=1 | Arriba n / D=1 |
|---|---:|---:|---:|
| 2019 | ±10 mil | 25 / 3 | 29 / 29 |
| 2019 | ±20 mil | 63 / 7 | 42 / 42 |
| 2019 | ±30 mil | 95 / 9 | 53 / 53 |
| 2019 | ±50 mil | 210 / 18 | 73 / 73 |
| 2020 | ±10 mil | 28 / 12 | 28 / 28 |
| 2020 | ±20 mil | 63 / 24 | 43 / 43 |
| 2020 | ±30 mil | 91 / 29 | 52 / 52 |
| 2020 | ±50 mil | 213 / 48 | 73 / 73 |

Ventanas abiertas (`abs(running)<h`). No implican elección de bandwidth óptimo ni modelo de outcomes.

## Forma descriptiva de la asignación

Bins izquierdos de 10 mil [50,60), [60,70), [70,80), [80,90), [90,100), unidades miles:

- Regla 2019: 6/64=9.38%, 3/51=5.88%, 2/32=6.25%, 4/38=10.53%, 3/25=12.00%.
- Regla 2020: 6/63=9.52%, 13/59=22.03%, 5/28=17.86%, 12/35=34.29%, 12/28=42.86%.
- Todos los bins desde 100 mil hasta 150 mil tienen D=1 en ambos años.

Los promedios agrupados presentan descensos; no justifican imponer monotonía global como hecho. En bins de 5 mil dentro de [70,100): 2019 = 1/22, 1/10, 1/23, 3/15, 3/17, 0/8; 2020 = 2/15, 3/13, 9/23, 3/12, 4/15, 8/13. Estas fluctuaciones con celdas pequeñas NO constituyen una prueba formal contra una probabilidad subyacente monótona. Tampoco identifican monotonía individual contrafactual. Un modelo de asignación con restricciones de forma debe contrastarse descriptivamente y mediante sus diagnósticos; no basta asumirlas por la figura.

## Rutas especiales e historias

`Datos/processed/fortaseg/fortaseg_eligibility_reconstruction_municipality_year.parquet`, generado por `Codigo/02_clean/24_fortaseg_eligibility_reconstruction.R`, contiene `criterion_population_100k`, `criterion_population_50k`, `criterion_2019_mf`, `criterion_2019_mpto`, `criterion_2019_met`, `criterion_2019_union`, `reconstructed_population_lower_bound`, `reconstructed_full_selection`, `observed_recipient`, estado/tier de evidencia. En 2019 MF=2, MPto=3, MET=13, sin solapamiento y todos debajo de 100 mil; la unión más población coincide con los 252 asignados. Son listas oficiales completas de miembros con algunas entradas, no recálculo de todas las variables para todo el universo. En 2020 los cuatro flags 2019 y `reconstructed_full_selection` son NA para los 2,457 municipios. `fortaseg_2020_unresolved_special_beneficiaries` enumera 48 receptores y las posibles rutas, sin adjudicar su pertenencia. Las proxies de `61_rd_sharp_structural_gate.R` no reemplazan membresía oficial 2020.

Historia reconstruible desde `Datos/processed/fortaseg/fortaseg_allocations_municipality_year.parquet`: 2016 tiene 384 registros de 308 municipios (300 principales más complemento de pendientes SUBSEMUN2015); 2017/2018, 300/300 municipios; 2019,252; 2020,286. La agregación por municipio/año es necesaria en 2016. Un piloto de historia debe decidir explícitamente si separa el complemento SUBSEMUN2015: los patrones del JSON incluyen toda cantidad positiva registrada, igual que la agregación general existente.

En el universo regla, los patrones 2016–2020 más frecuentes son 00000 (2087), 11111 (210), 11101 (24); hay 29 patrones en total. Transiciones 2019→2020: 242 asignados ambos, 10 que salen, 44 que entran, 2161 ninguno. De quienes superaban 100 mil en 2019, tres quedan debajo en 2020: dos dejan de ser asignados y uno sigue. No es una transición pura de crecimiento, porque cambió el vintage poblacional.

En la ventana de ±30 mil con score2020, debajo hay 91 municipios: 55 con asignación registrada en algún año 2016–2019, 11 asignados2019 y 29 asignados2020. Arriba hay 52: 51 con historia2016–2019, 47 asignados2019 y 52 asignados2020. Con score2019 la asignación previa2016–2018 ocurre en 57/95 debajo y 47/53 arriba. Por tanto, el piloto2019 tampoco representa ingreso inaugural al subsidio para todos.

Advertencia de nomenclatura: `fortaseg_received_2016_2019` en `municipality_year_analysis_panel` se construye en script10 línea364 como `ever && last_year<2020`; identifica sólo pasado, no cualquier recepción previa. Para distinguir historias debe reconstruirse la secuencia anual o calcular cualquier asignación2016–2019 directamente; no reutilizar ese nombre como indicador de exposición previa general. No se modificó el constructor.

## Límite del piloto

Un piloto sin outcomes puede comprobar recuperación del corte conocido, ajuste del mecanismo de asignación, incertidumbre computacional y sensibilidad a priors/ventana; mantener 2019 y 2020 separados por vintage y norma. Usar D de asignación y X histórico, sin borrar receptores especiales ni condicionar por `selection_route_observed`. El lado derecho está completamente asignado: cualquier familia paramétrica debe admitir correctamente ese límite y diagnosticar identificación/convergencia de parámetros allí. El piloto no recupera componentes administrativos faltantes, no prueba exclusión ni historia comparable, y no identifica por sí solo el efecto causal de abolición en 2021. No se instalaron paquetes, no se ejecutó LoTTA y no se modificó ningún input, estimación ni manuscrito.
