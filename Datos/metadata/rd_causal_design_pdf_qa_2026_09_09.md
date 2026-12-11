# Integración y comprobación del manuscrito causal

Fecha: 9 de septiembre de 2026.

## Producto

- Nuevo PDF: `output/pdf/fortaseg_rd_causal_design_update.pdf`, 47 páginas, 4,421,860 bytes.
- SHA256: `3b62e704313eab496adca03e35055c7dd27f097102bb0bb3c42822f9d5484d88`.
- Versión anterior conservada: `output/pdf/fortaseg_rd_withdrawal_update.pdf`; SHA256 comprobado sin cambios: `8af74832915a4c7c305a5611f3ef0f66919e1dfabdc95c7186f53d1d739c5c62`.

## Contenido incorporado

El abstract, la introducción, los datos, la estrategia local y la interpretación distinguen un efecto diferencial local de retirada del paquete FORTASEG frente a una continuidad definida del padrón y montos reales de 2020. Se explicita la descomposición entre efecto y deriva contrafactual, los límites de las normalizaciones fuzzy y la diferencia entre mecanismos inducidos e intervenciones autónomas.

Se integran el puente entre vintages y el gate sharp estructural sin estimar outcomes; las trayectorias anuales y sensibilidad HonestDiD del script 60; los seis resultados CNGMD de los scripts 62–64; la corrección de ceros derivados bajo institución no identificada; y la adenda fiscal con los 428 leave-one-out del script 65. La formación cuenta personas únicas y el año de referencia de capacidades más reciente es 2024. Se conservan las señales fuzzy que pasan su bloque reducido y se informa su falta de supervivencia al ajuste completo. No se interpreta no-rechazo como ausencia de efecto o compensación suficiente.

Las figuras y tablas se incluyeron desde sus generadores; no se editaron sus celdas manualmente. Se añadieron referencias primarias de los censos, reglas PUMOT, anuncio SSPC y auditoría de Escuinapa. El enlace largo SSPC se muestra mediante texto enlazado para evitar desbordamientos tipográficos. La revisión institucional independiente no identificó errores lógicos bloqueantes; sus precisiones sobre continuidad del padrón, exposición asignada y frontera legal de 50 mil se incorporaron.

## Compilación reproducible

Antes de la primera creación se ejecutó una sola vez el marcador de operación de la skill PDF, con `--operation-kind create --expected-output-count 1 --output-format pdf`.

1. Desde `LaTeX`: `pdflatex -interaction=nonstopmode -halt-on-error -output-directory=../tmp/documentos/latex_causal_design main.tex`.
2. Desde `tmp/documentos/latex_causal_design`: `BIBINPUTS='../../../LaTeX:' bibtex main`.
3. Desde `LaTeX`: `latexmk -pdf -bibtex- -interaction=nonstopmode -halt-on-error -outdir=../tmp/documentos/latex_causal_design main.tex`.
4. Desde la raíz: `pdftoppm -png -r 105 tmp/documentos/latex_causal_design/main.pdf tmp/documentos/pdfqa_causal_design/page` y `pdftotext -layout tmp/documentos/latex_causal_design/main.pdf tmp/documentos/pdfqa_causal_design/main.txt`.

BibTeX se ejecuta explícitamente en el directorio temporal para no actualizar los auxiliares ni la bibliografía compilada de la versión previa. Se repitió la compilación cuando cambiaron referencias y una nota del generador 64.

## Resultado de comprobación

- Compilación y BibTeX terminaron con código cero.
- Cero citas inexistentes, referencias faltantes o etiquetas duplicadas; 24 claves citadas.
- Log final sin `Warning`, `Overfull`, `Underfull`, referencias indefinidas o errores.
- Poppler renderizó las 47 páginas sin errores. Se revisaron todas mediante hojas de contacto y, en tamaño completo, páginas 1, 6, 12, 13, 20, 21, 22, 23, 34 y 47. Las páginas 22 y 47 se revisaron nuevamente tras la última regeneración.
- Abstract, ecuación de identificación, diagnósticos sharp, tablas de elegibilidad y CNGMD, tres figuras nuevas, interpretación y bibliografía son legibles, con márgenes y referencias correctos.
- Las validaciones estadísticas se documentan separadamente en `rd_causal_design_validation_2026_09_09.md`: 06=27/27, 07=47/47 y 08=46/46. Este QA editorial no las sustituye.

Los logs, PNG y manifiesto de hashes del PDF y fuentes están en `tmp/documentos/pdfqa_causal_design/`; el manifiesto final es `final_qa.json`. Las restricciones de identificación, precisión, selección por reporte y discrepancias presupuestarias permanecen en el manuscrito.

Nota de organización (2026-10-27): los directorios de compilación y revisión visual se reubicaron; las rutas anteriores se resuelven en `Datos/metadata/organizacion_2026_10_27/rutas.json`. El PDF histórico se conserva en `output/pdf/fortaseg_rd_causal_design_update.pdf`. El `main.pdf` temporal duplicado se retiró a la Papelera; la secuencia anterior lo regenera antes de la revisión visual.
