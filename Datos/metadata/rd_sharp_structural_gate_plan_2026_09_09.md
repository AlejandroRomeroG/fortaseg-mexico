# Plan fijado: gate sharp estructural de asignación 2020

Fijado el 9 de septiembre de 2026 antes de calcular la selección o contrastarla con asignación. Esta es una auditoría exploratoria de factibilidad, no un prerregistro. Se conocen los resultados agregados anteriores de 100 mil/50 mil; no se usarán outcomes para elegir reglas o muestras.

## Regla lógica

En la vecindad de 100 mil, seleccionar simétricamente municipios no capitales con incidencia de alto impacto menor que la media nacional en ambos periodos oct2017–sep2018 y oct2018–sep2019, y disminución porcentual no mayor que el promedio de referencia. Esto falla al menos un requisito necesario de cada ruta alternativa 2020, sin requerir RNPSP/CUP/control de confianza. No se usará recepción para construir la muestra.

## Construcción y ambigüedades que se conservarán

- La única base municipal de incidencia identificada localmente es `IDM_NM_dic25_incidencia_delictiva_municipal.csv`: revisión de diciembre2025, no un extracto CNI certificado al corte de septiembre2019. Todo resultado con ella se etiquetará `revised_crime_proxy_not_original_rule_vintage` y no validará jurídicamente sharp aunque ajuste perfectamente al padrón.
- Canasta literal de la nota3 del DOF2020: extorsión, homicidio doloso, feminicidio y robos con/sin violencia a casa habitación, negocio, transeúnte, transportista, vehículo e institución bancaria. En el catálogo nuevo se incluyen las dos modalidades territoriales de transeúnte y todos los vehículos automotores. Se excluyen homicidio culposo, secuestro, autopartes y robos en transporte. La correspondencia completa de rubros quedará tabulada; se reconocerá cualquier ambigüedad del agregado CNI.
- Se parte del CSV crudo para conservar faltantes. No se hereda la imputación automática NA→0 del limpiador04. Se verifican año/municipio/rubro únicos, meses y no negativos; meses con cero delitos totales se consideran cobertura no acreditada para seleccionar candidatos.
- Dos periodos de doce meses exactos. La disminución municipal propuesta es `100*(C_pre-C_recent)/C_pre`; si `C_pre=0`, queda indeterminada. La regla publicada no entrega el archivo aplicado ni resuelve aquí todas las convenciones del promedio nacional.
- Se comparan dos universos de referencia sin seleccionar por ajuste: municipios presentes en el extracto crudo con periodos completos; y el universo histórico de población2020 con periodos completos. Se publican sus tamaños, exclusiones y medias. Los agregados no municipales/clave000/998/999 se excluyen y se contabilizan por separado.
- Para cada universo se conservarán dos referencias de disminución: (a) porcentaje de cambio de la suma nacional; (b) media simple de disminuciones municipales con denominador inicial positivo. También se conserva su intersección conservadora, exigiendo no superar ninguna de las dos. Las medias de niveles incluyen ceros registrados, pero estos casos no entran en candidatos si hay apagón mensual. Se reporta esta diferencia entre construcción de referencias y selección.
- Capitalidad: excluir los31 municipios sede de capital de los estados y, conservadoramente, todas las alcaldías de Ciudad de México, aplicando la misma regla a ambos lados. Identificadores/nombres/fuente se documentan; ninguna clave se infiere a partir del padrón FORTASEG.

## Gates antes de outcomes

1. Congelar las variantes anteriores y producir indicadores municipales, medias y canasta delictiva.
2. Contrastar con asignación2020 después de formar cada muestra: asignados bajo100mil, no asignados encima, y matriz completa de clasificación. Cualquier discrepancia se conserva y examina; no se elimina para recuperar cumplimiento perfecto.
3. Soporte en h20/h30/h50mil y sus anchos de sesgo1.5h; conteos por lado, scores únicos, asignación y distancias al corte. Piso operativo heredado del gate50mil:20 municipios y20 scores únicos por lado dentro de h30. No reemplaza requisitos asintóticos ni evaluación de potencia.
4. Densidad separada mediante `rddensity` sólo si supera ese piso en ambos lados: especificación estándar p2/q3, jackknife, ajuste de masspoints, h30 fijo y selector automático por separado. Si no hay soporte, se registra que no se ejecuta; no se inventa un valor p.
5. Estado causal siempre pendiente si falta vintage original. Se detiene este gate si hay discrepancias no resueltas o soporte insuficiente; incluso un ajuste perfecto con proxy requerirá corroborar el vintage y supuestos antes de estimar outcomes. No se estiman resultados posteriores en este script.

Salidas nuevas y separadas: script61, tablas con prefijo `rd_sharp_structural_gate_2026_09_09`, nota de auditoría fechada. No se modifica manuscrito ni análisis previos.

## Enmienda de calidad anterior al contraste con asignación

La primera lectura cruda se detuvo al encontrar valores negativos, antes de formar candidaturas o abrir el padrón en el script61. La inspección identificó Jonuta27011, mayo2018, robo de coche de cuatro ruedas sin violencia=-1, dentro del periodo de referencia; e Iztacalco09006, septiembre2017, otros delitos contra libertad personal=-1, fuera de él. Se conservarán ambas filas en una tabla de anomalías. Un mes con cualquier conteo negativo se considerará incompleto/no válido y su periodo no integrará referencias ni candidaturas. No se corrige el valor, no se imputa cero ni se elimina en función de recepción. El cambio operacionaliza la validación de no negativos prevista y se fija antes del análisis de asignación.
