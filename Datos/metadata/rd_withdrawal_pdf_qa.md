# Compilación y revisión del manuscrito RD

Fecha: 2026-09-09.

Producto: `output/pdf/fortaseg_rd_withdrawal_update.pdf`, 39 páginas, formato carta. Se creó un archivo nuevo; no se reemplazó el PDF preliminar. SHA-256: `8af74832915a4c7c305a5611f3ef0f66919e1dfabdc95c7186f53d1d739c5c62`.

El manuscrito incluye la extensión de diferencias en discontinuidades de la retirada de 2021, los cocientes fuzzy secundarios, las sensibilidades, los antecedentes RD de 2019 y los resultados CGBS conservados. Distingue la asignación o monto convenido positivo de una transferencia efectivamente recibida o de gasto ejecutado. La referencia al estudio de factibilidad de ONG CCRC de 2018 documenta archivos administrativos históricos; no implica que se hayan recuperado sus bases Excel ni que existiera un ranking general de selección en 2020. Añadir esa referencia no modificó los modelos.

## Comandos de compilación

Se ejecutó una sola vez el registro de creación requerido por la habilidad PDF, antes de la primera compilación:

```sh
node /Users/ale_romero/.codex/plugins/cache/openai-primary-runtime/pdf/26.905.11957/skills/pdf/container_tools/mark_artifact_operation_started.mjs --operation-kind create --expected-output-count 1 --output-format pdf
```

El directorio temporal de esta compilación se conserva ahora en `tmp/documentos/latex_rd`. El primer intento de `latexmk` encontró el `main.bbl` histórico en `LaTeX` y ejecutó BibTeX sobre el auxiliar histórico. Para asegurar que las citas nuevas se procesaran con el auxiliar actualizado, se ejecutó BibTeX explícitamente dentro del directorio temporal y se desactivó su ejecución automática en las compilaciones finales. La secuencia reproducible segura es:

```sh
# Desde LaTeX/, actualizar el auxiliar temporal.
pdflatex -interaction=nonstopmode -halt-on-error -output-directory=../tmp/documentos/latex_rd main.tex

# Desde tmp/documentos/latex_rd/, generar la bibliografía con el auxiliar nuevo.
BIBINPUTS='../../../LaTeX:' bibtex main

# Desde LaTeX/, resolver referencias sin tocar el BibTeX histórico.
latexmk -pdf -bibtex- -interaction=nonstopmode -halt-on-error -outdir=../tmp/documentos/latex_rd main.tex
```

Se copió el PDF temporal al nombre final después de verificar que el destino no existía, y se comprobó igualdad de SHA-256 entre ambos archivos. Los registros finales están en `tmp/logs/documentos/latex_rd_build_final.log`, `tmp/logs/documentos/latex_rd_bibtex_final.log` y `tmp/documentos/latex_rd/main.log`.

## Revisión y resultado

```sh
pdfinfo output/pdf/fortaseg_rd_withdrawal_update.pdf
pdftotext -layout output/pdf/fortaseg_rd_withdrawal_update.pdf tmp/documentos/pdfqa/main.txt
pdftoppm -r 110 -png output/pdf/fortaseg_rd_withdrawal_update.pdf tmp/documentos/pdfqa/page
```

- Se renderizaron las 39 páginas a PNG y se revisó la composición general mediante cuatro hojas de contacto.
- Se inspeccionaron a tamaño completo las páginas 1, 3, 5, 9, 10, 13, 14, 15, 16, 38 y 39: abstract, auditoría de asignaciones, elegibilidad y hallazgo documental, método, tabla RD, figura de sensibilidad, notas reproducibles y bibliografía.
- No se encontraron recortes, superposiciones, símbolos ilegibles, páginas vacías o referencias sin resolver. La tabla de asignaciones de 2016 fue corregida desde su generador para sustituir códigos de origen demasiado largos; la tabla RD no requirió ajustes.
- El log final no contiene errores, citas/referencias indefinidas, referencias duplicadas ni `Overfull`.
- Persisten dos avisos `Underfull hbox` en la referencia bibliográfica preexistente de incidencia delictiva SESNSP, asociados a espacios al justificar una URL larga. La entrada es legible y no se recorta.
- `pypdf` verificó 39 páginas con texto, ausencia de `??` y coincidencia entre el número de páginas y los PNG generados.

Resumen estructurado y evidencia visual: `tmp/documentos/pdfqa/qa_summary.json`, `tmp/documentos/pdfqa/page-*.png` y `tmp/documentos/pdfqa/contact-*.png`.

Nota de organización (2026-10-27): las rutas anteriores de compilación y revisión visual se resuelven en `Datos/metadata/organizacion_2026_10_27/rutas.json`. La copia histórica del PDF está en `output/pdf/fortaseg_rd_withdrawal_update.pdf`; el `main.pdf` temporal duplicado se retiró a la Papelera y se regenera al compilar.
