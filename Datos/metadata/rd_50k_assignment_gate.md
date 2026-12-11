# Auditoría de asignación alrededor de 50 mil habitantes

Documento generado por `Codigo/04_analysis/57_rd_50k_assignment_gate.R`. Fecha de especificación: 9 de septiembre de 2026.

Las 12 estimaciones conservadas tienen intervalos robustos de 95% que incluyen cero. El soporte de municipios supera 20 por lado en las seis ventanas, pero hay pocos receptores cerca del corte. Esta auditoría no acredita una primera etapa local suficientemente precisa para usar el umbral como alternativa sólida de identificación.

## Especificación y datos

Se usa exclusivamente `Datos/model_inputs/fortaseg_population_rd_rule_year_panel.parquet`, con las poblaciones históricas de las reglas de 2019 y 2020. La variable de asignación es población menos 50,000. Se estiman recepción y asignación nominal por habitante dividida entre 100: una unidad equivale a 100 pesos nominales del ejercicio por habitante. Asignación no equivale a pago ni ejecución. No se leen resultados fiscales, institucionales o delictivos.

Todos los anchos fijados son 5,000, 10,000 y 15,000 habitantes, con ancho para corregir sesgo igual a 1.5 veces el ancho de estimación. Se usa `rdrobust` con p=1, q=2, kernel triangular, inferencia robusta corregida por sesgo, varianza NN y ajuste de puntos de masa. Se conservan los 12 resultados; no se elige una ventana por significancia.

## Primera etapa y composición

Recepción se expresa como probabilidad (0 a 1). La tabla reporta estimaciones sin truncarlas al soporte teórico.

| Regla | Medida | h | Salto RBC | IC robusto 95% | p robusto | Municipios izq. / der. | Receptores izq. / der. |
|---|---|---:|---:|---|---:|---|---|
| 2019 | Asignación / 100 pesos pc | 5000 | 0.439 | [-0.223, 1.101] | 0.194 | 47 / 40 | 0 / 3 |
| 2019 | Asignación / 100 pesos pc | 10000 | 0.370 | [-0.094, 0.834] | 0.118 | 100 / 64 | 0 / 6 |
| 2019 | Asignación / 100 pesos pc | 15000 | 0.234 | [-0.121, 0.589] | 0.196 | 184 / 92 | 0 / 8 |
| 2019 | Recepción | 5000 | 0.211 | [-0.109, 0.531] | 0.195 | 47 / 40 | 0 / 3 |
| 2019 | Recepción | 10000 | 0.170 | [-0.053, 0.393] | 0.134 | 100 / 64 | 0 / 6 |
| 2019 | Recepción | 15000 | 0.092 | [-0.078, 0.262] | 0.287 | 184 / 92 | 0 / 8 |
| 2020 | Asignación / 100 pesos pc | 5000 | 0.021 | [-0.253, 0.295] | 0.879 | 58 / 36 | 0 / 5 |
| 2020 | Asignación / 100 pesos pc | 10000 | 0.147 | [-0.037, 0.331] | 0.118 | 116 / 63 | 0 / 6 |
| 2020 | Asignación / 100 pesos pc | 15000 | 0.109 | [-0.057, 0.276] | 0.198 | 184 / 93 | 0 / 13 |
| 2020 | Recepción | 5000 | 0.012 | [-0.220, 0.245] | 0.917 | 58 / 36 | 0 / 5 |
| 2020 | Recepción | 10000 | 0.125 | [-0.032, 0.283] | 0.119 | 116 / 63 | 0 / 6 |
| 2020 | Recepción | 15000 | 0.093 | [-0.051, 0.238] | 0.205 | 184 / 93 | 0 / 13 |

El conteo usa pesos triangulares positivos, es decir, distancia absoluta menor a h. Los CSV de soporte conservan también puntajes únicos, proporción de receptores, población mínima/máxima y distancia al receptor más cercano. El archivo de muestra incluye además el soporte para corrección de sesgo hasta 22,500 habitantes del corte.

## Densidad y alcance institucional

La prueba de densidad separada, con selección automática de ancho de `rddensity`, arroja p=0.714 para 2019 y p=0.286 para 2020.
No rechazar continuidad de densidad no prueba aleatoriedad local, balance ni exclusión. El estadístico z robusto al cuadrado de las primeras etapas se guarda como diagnóstico descriptivo; no es un test F calibrado de instrumentos débiles.

El corte de 50 mil es una condición de varias rutas especiales, no garantía de elegibilidad al superarlo. En 2020 capitalidad no lleva un mínimo poblacional explícito. Se verifica que no hay receptores observados bajo 50 mil en ambas cohortes; esto último es un contrato empírico para 2020. Véase [la auditoría institucional](rd_institutional_audit_2026_09_09.md) y sus fuentes DOF.

La identificación causal queda sin establecer: faltan continuidad de resultados potenciales, exclusión y justificación del contrafactual del retiro de 2021. Este diagnóstico no estima efectos posteriores ni implica una continuación automática hacia regresiones de resultados.

## Reproducción

```bash
Rscript Codigo/04_analysis/57_rd_50k_assignment_gate.R
```

MD5 del insumo: `e5aecc39cb518dfebd3f735e0ab1f609`.
Versiones: R 4.5.3; rdrobust 4.0.0; rddensity 3.0. Los contratos internos verifican universo, vintages, unicidad, selección observada, cuadrícula completa e identidad numérica entre estimación, error estándar, intervalo y valor p.

Salidas CSV y Parquet: `Datos/processed/models/rd_50k_assignment_gate*`.
