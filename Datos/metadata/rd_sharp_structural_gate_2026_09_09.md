# Gate sharp estructural de asignación 2020

Generado por `Codigo/04_analysis/61_rd_sharp_structural_gate.R`. Plan fijado antes de contrastar candidaturas con asignación: `rd_sharp_structural_gate_plan_2026_09_09.md`.

**No se estimaron outcomes.** Las seis variantes usan incidencia preasignación en un extracto revisado a diciembre2025: no es el archivo CNI aplicado en 2019. El ajuste al padrón es diagnóstico, no certificación de la regla jurídica ni identificación causal.

Canasta: 27 rubros de los 98 del catálogo; periodos octubre2017–septiembre2018 y octubre2018–septiembre2019. Se conservan NA. Un mes sin delitos totales acreditados impide entrar al filtro, aunque los ceros registrados sí participan en las referencias nacionales. No se interpreta todo cero como ausencia de reporte.

Se conservaron dos valores negativos en una tabla separada; sólo el robo de vehículo de Jonuta en mayo2018 cae dentro del periodo de regla. Su periodo se declara inválido sin corregir el valor. La tabla de atrición local separa la restricción estructural del filtro de meses en cero.

Regla suficiente propuesta: no capital ni alcaldía CDMX, incidencia menor a la media en ambos periodos y descenso porcentual no superior a su referencia. Ninguna variante usa recepción para seleccionar. RNPSP, CUP y confianza no se imputan.

| Universo nacional | N | Media pre | Media reciente | Descenso agregado (%) | Media descensos (%) | DE reciente (DOF:1043) |
|---|---:|---:|---:|---:|---:|---:|
| all_valid_raw_municipalities | 2457 | 226.379 | 221.024 | 2.365 | -25.369 | 1126.343 |
| historical_population_universe | 2456 | 226.404 | 221.032 | 2.373 | -25.370 | 1126.572 |

| Variante | Seleccionados nacionales | Discrepancias nacionales | Menor lado h30 | Discrepancias h30 | Decisión |
|---|---:|---:|---:|---:|---|
| all_valid_raw_municipalities__aggregate_decline | 457 | 0 | 13 | 0 | STOP_gate_insufficient_support_no_outcomes |
| all_valid_raw_municipalities__conservative_intersection | 262 | 0 | 3 | 0 | STOP_gate_insufficient_support_no_outcomes |
| all_valid_raw_municipalities__mean_municipal_decline | 262 | 0 | 3 | 0 | STOP_gate_insufficient_support_no_outcomes |
| historical_population_universe__aggregate_decline | 457 | 0 | 13 | 0 | STOP_gate_insufficient_support_no_outcomes |
| historical_population_universe__conservative_intersection | 262 | 0 | 3 | 0 | STOP_gate_insufficient_support_no_outcomes |
| historical_population_universe__mean_municipal_decline | 262 | 0 | 3 | 0 | STOP_gate_insufficient_support_no_outcomes |

El piso operativo de 20 municipios y 20 scores únicos por lado en h30 fue fijado antes del contraste; no sustituye un cálculo de potencia. Densidad se registra por separado, únicamente cuando ese piso se cumple. Su p no valida continuidad de resultados potenciales.

Fuentes de incertidumbre: vintage delictivo original, equivalencia exacta de canasta CNI, universo de medias, definición administrativa del promedio de disminución y cobertura de ceros. Los archivos de discrepancias no se depuran para restaurar sharp.

La pregunta causal sigue siendo la retirada del paquete FORTASEG en 2021. Aun verificando sharp de asignación2020, un RD de resultados posteriores no identifica automáticamente desaparición: deben modelarse historia de recepción, persistencia y discontinuidad contrafactual bajo continuación. Este gate no autoriza estimar outcomes automáticamente.
