# ¿Cambió el registro del gasto en seguridad en Tabasco?

Revisión documental del 28 de noviembre de 2026. Las cantidades de esta nota son pesos corrientes. Los cuestionarios identifican los conceptos que capta INEGI. Los informes PT-1 del Periódico Oficial identifican el ejercicio presupuestario de una unidad administrativa. La comparación se limita a Jonuta y Tacotalpa.

## La partida de remuneraciones ya existía antes de 2022

Los tres cuestionarios municipales EE-5-1 de la Estadística de Finanzas Públicas Estatales y Municipales (EFIPEM) contienen la misma clave **1130**, con el concepto 2.1.1.1.5 *Seguridad pública y tránsito*, dentro de *Servicios personales → Remuneraciones al personal*. Se verificó la página impresa 7, página 13 del PDF, en los tres ejercicios. Por tanto, la aparición del importe en 2022 no se explica por la incorporación de esta partida al cuestionario nacional ese año. El instrumento en blanco acredita la definición disponible. Para verificar cómo se integró el dato de cada municipio haría falta la conciliación entre las cuentas locales y su envío a INEGI. [INEGI 2021](https://www.inegi.org.mx/rnm/index.php/catalog/783/download/26583#page=13), [INEGI 2022](https://www.inegi.org.mx/rnm/index.php/catalog/882/download/28283#page=13), [INEGI 2023](https://www.inegi.org.mx/rnm/index.php/catalog/1014/download/34439#page=13).

| Municipio | 1130 en 2021 | 1130 en 2022 | 1130 en 2023 |
| --- | ---: | ---: | ---: |
| Jonuta | Sin renglón | 8,657,412 | 7,796,630 |
| Tacotalpa | Sin renglón | 26,258,333 | Sin renglón |

“Sin renglón” indica que la EFIPEM municipal publicada carece de una fila para ese concepto y ejercicio. Ambas tesorerías sí reportaron otros egresos. La clave 1130 pertenece al cuestionario de INEGI. Los registros usados por el proyecto se identificaron por el concepto y su jerarquía. [Detalle de la EFIPEM en el proyecto](reported_security_lines.csv), [partidas desglosadas de remuneraciones](payroll_children.csv).

## Ejercicio de las direcciones municipales de seguridad

Para comparar el mismo período se transcribió el gasto **ejercido acumulado al 30 de septiembre** de la unidad responsable 11, Dirección de Seguridad Pública. Cada monto corresponde a la fila de la dirección. El informe municipal también presenta sus programas, de modo que sumarlos al total duplicaría el gasto.

| Municipio | 30/09/2021 | 30/09/2022 | 30/09/2023 |
| --- | ---: | ---: | ---: |
| Tacotalpa | [23,718,418.96, p. 30](https://publicacionperiodico.tabasco.gob.mx/documento/2945/firmado_qr.pdf#page=30) | [23,972,338.60, p. 12](https://publicacionperiodico.tabasco.gob.mx/documento/3918/firmado_qr.pdf#page=12) | [25,623,917.06, p. 16](https://publicacionperiodico.tabasco.gob.mx/documento/5034/firmado_qr.pdf#page=16) |
| Jonuta | [18,766,563.32, p. 61](https://publicacionperiodico.tabasco.gob.mx/documento/3010/firmado_qr.pdf#page=61) | [18,839,705.05, p. 28](https://publicacionperiodico.tabasco.gob.mx/documento/4796/firmado_qr.pdf#page=28) | Sin verificar al mismo corte |

En Tacotalpa, la Dirección de Seguridad Pública ejerció recursos en los tres años. En el cierre al 31 de diciembre de 2022 reportó **35,707,122.41 ejercidos** y **35,372,121.91 pagados**. El primero coincide, redondeado a pesos enteros, con el presupuesto ejercido de la institución de seguridad en el Censo Nacional de Gobiernos Municipales y Demarcaciones Territoriales de la Ciudad de México (CNGMD). En el CNGMD, los servicios personales de esa institución ascienden a **25,879,784 en 2021**, **26,258,333 en 2022** y **27,514,307 en 2023**. El segundo valor coincide al peso con la fila de EFIPEM. Esta comparación permite descartar que la falta de fila en los otros dos años corresponda a la desaparición de los servicios personales de la institución. El procedimiento administrativo que produjo ese desglose intermitente sigue sin documentarse. [PT-1, cuarto trimestre de 2022, p. 16](https://publicacionperiodico.tabasco.gob.mx/documento/4264/firmado_qr.pdf#page=16), [comparación con CNGMD](cngmd_comparison.csv).

En Jonuta, el ejercicio acumulado de la Dirección de Seguridad Pública sólo varió **73,141.73 pesos** entre septiembre de 2021 y septiembre de 2022, mientras la EFIPEM pasó a publicar el concepto salarial en el segundo año. Al cierre de 2022, la dirección ejerció **26,523,576.85**. Los PT-1 cubren todos los objetos de gasto de la unidad 11. Jonuta registra la Dirección de Tránsito como unidad 12, con presupuesto propio. Estas diferencias de cobertura impiden atribuir los 8,657,412 de EFIPEM a uno de los programas del PT-1 o identificar cuánto cambió la nómina municipal de un año al siguiente. [PT-1 de Jonuta al 30/09/2021, p. 61](https://publicacionperiodico.tabasco.gob.mx/documento/3010/firmado_qr.pdf#page=61), [PT-1 al 30/09/2022, p. 28](https://publicacionperiodico.tabasco.gob.mx/documento/4796/firmado_qr.pdf#page=28), [PT-1 al 31/12/2022, p. 83](https://publicacionperiodico.tabasco.gob.mx/documento/4796/firmado_qr.pdf#page=83).

## Cambio documentado en Jonuta

El cabildo de Jonuta registró un cambio de denominación en el **anexo de plazas del presupuesto 2022**. El rubro que agrupaba las plazas de seguridad pública pasó a identificar también las de tránsito. La modificación figura en los acuerdos de las sesiones del **8 de enero** y el **28 de octubre de 2022**, publicados el 2 de septiembre y el 28 de junio de 2023, respectivamente. Ambos documentos modifican el resumen de plazas y el tabulador de remuneraciones. Ninguno consigna una póliza que traspase el monto observado en EFIPEM ni una instrucción que cambie su clasificación estadística. [Acuerdo 9782, pp. 2–3](https://publicacionperiodico.tabasco.gob.mx/documento/4815/firmado_qr.pdf#page=3), [acuerdo 9387, pp. 2–3](https://publicacionperiodico.tabasco.gob.mx/documento/4649/firmado_qr.pdf#page=3).

Para cuantificar una eventual reclasificación en Jonuta y conocer su origen sería necesario conciliar el auxiliar anual por unidad responsable y objeto de gasto de 2021–2023 con el registro enviado a INEGI. El cambio del anexo y los importes de los PT-1 permiten localizar el problema de comparabilidad, pero dejan abierta la proporción del salto atribuible al registro.
