# Validación de la extensión causal

Fecha: 9 de septiembre de 2026. Registro de comprobaciones ejecutadas; no equivale a acreditar todos los supuestos identificadores.

| Suite | Resultado ejecutado | Alcance |
|---|---:|---|
| `Codigo/tests/06_validate_rd_withdrawal_outputs.R` | 27/27 | Constructor del retiro, muestras pareadas, denominadores, estimaciones, primeras etapas y multiplicidad. Reejecutada al cierre. |
| `Codigo/tests/07_validate_rd_cngmd2024.R` | 47/47 | Microdatos antiguos/nuevos, filtros, corrección de aplicabilidad, periodos, 36 formas reducidas y 36 primeras etapas, seis oráculos WLS, cobertura de 428 omisiones y seis oráculos de omisión. |
| `Codigo/tests/08_validate_rd_event_sensitivity.R` | 46/46 | Muestras y eventos, covarianzas por polarización alternativa, PSD sin reparación, intervalos analíticos y seis oráculos C-LF desde wrapper independiente. Reejecutada al cierre. |

Total: **120 comprobaciones de estas tres suites**, sin fallas en su versión final. El intento inicial 07 con 39/40 se conserva: exigía coincidencia de missingness entre dos cuadros de personal que discrepan en la fuente. Se investigó el municipio 20565; todos los totales finitos concuerdan y se mantiene el faltante del cuadro utilizado, sin rellenarlo con el alternativo. Esa discrepancia se informa como calidad de fuente, no se oculta como error de implementación.

## Reproducibilidad y fuentes

- Constructor 62 y estimador 63 se reejecutaron tras la corrección: ocho Parquet (entrada, tabla larga y seis familias de modelos) conservaron SHA256 idéntico. La corrección previa de aplicabilidad mantiene idénticas las seis estimaciones de referencia; las tablas anteriores se conservaron separadamente.
- El estimador temporal 60 reprodujo once Parquet y el RDS conjunto; los checkpoints verifican sus firmas antes de reutilizarse. La prueba 08 recalcula seis conjuntos de sensibilidad mediante el wrapper público.
- El gate estructural 61 se ejecutó dos veces con 35 productos idénticos por SHA256 y validación Python independiente. No se estimaron outcomes ni densidad cuando falló su umbral de soporte.
- La auditoría de descarga CNGMD verificó 25 archivos y los cinco ZIP nuevos; los microdatos crudos permanecen sin modificaciones. El informe adicional ASE Escuinapa está en un subdirectorio con su propio manifiesto. `fetch_escuinapa_crosscheck_2026_09_09.py` verificó su SHA256 y tamaño sin sustituir el archivo.
- Las rutas de los 43 scripts R únicos referenciados por el pipeline se verificaron existentes. Se analizaron sintácticamente los scripts nuevos 62/63/64/65 y el pipeline. El manifiesto de entradas se actualizó desde los metadatos Parquet reales.
- El PDF intermedio `fortaseg_rd_withdrawal_update.pdf` conserva SHA256 `8af74832915a4c7c305a5611f3ef0f66919e1dfabdc95c7186f53d1d739c5c62`. El PDF preliminar anterior también permanece separado.

## Alcance de estas verificaciones

Se ejecutaron las extensiones y pruebas pertinentes desde las entradas existentes. No se afirma haber reejecutado toda la descarga y reconstrucción histórica del proyecto en este cierre. El directorio no es un repositorio Git; la revisión de cambios usa archivos identificados, snapshots, manifiestos y productos conservados, sin un diff de Git disponible.

Pasar una prueba numérica no elimina faltantes, medición incierta, discontinuidades contrafactuales cambiantes, anticipación ni limitaciones de inferencia con pocas unidades locales. Las alertas de presupuesto y cobertura, los resultados nulos e imprecisos y las especificaciones sin significancia se mantienen visibles. La revisión visual/compilación del manuscrito se documenta por separado junto al nuevo PDF.

## Manuscrito entregado

`output/pdf/fortaseg_rd_causal_design_update.pdf`: 47 páginas, 4,421,860 bytes, SHA256 `3b62e704313eab496adca03e35055c7dd27f097102bb0bb3c42822f9d5484d88`. Compilación final sin advertencias, citas/referencias indefinidas ni overfull/underfull. Se verificaron 24 claves bibliográficas citadas y ausencia de etiquetas duplicadas. Poppler renderizó las 47 páginas; se revisaron contactos y diez páginas completas, además de la revisión independiente de portada y tabla CNGMD. La comprobación final verificó el nombre correcto del PRP en el texto extraído y ausencia de marcadores `??`.

La revisión documental y visual está en [el registro de QA del PDF](rd_causal_design_pdf_qa_2026_09_09.md). No se hicieron publicaciones, commits ni envíos a terceros.
