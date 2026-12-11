// Run from the project root with the bundled workspace Node.js runtime.
// Project the audited allocation export without changing its amounts or geography.
import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import path from 'node:path';
import { createHash } from 'node:crypto';
import { createRequire } from 'node:module';

const root = process.cwd();
const outputDir = path.join(root, 'output/coauthor_2026_10_26');
const workDir = path.join(root, 'tmp/fortaseg_simple_panels_2026_10_26');
const sourcePath = path.join(outputDir, 'fortaseg_assignments_2016_2020.csv');
const sourceBytes = await fs.readFile(sourcePath);
const sha256 = bytes => createHash('sha256').update(bytes).digest('hex');
const sourceHash = sha256(sourceBytes);

await fs.mkdir(workDir, { recursive: true });
const runtimeModules = path.resolve(path.dirname(process.execPath), '../node_modules');
await fs.access(path.join(runtimeModules, '@oai/artifact-tool'));
const modulesLink = path.join(workDir, 'node_modules');
try {
  await fs.symlink(runtimeModules, modulesLink, 'dir');
} catch (error) {
  if (error.code !== 'EEXIST') throw error;
  assert.equal(await fs.realpath(modulesLink), await fs.realpath(runtimeModules));
}
const runtimeRequire = createRequire(path.join(workDir, 'artifact-runtime.cjs'));
const { Workbook } = await import(runtimeRequire.resolve('@oai/artifact-tool'));

const imported = await Workbook.fromCSV(sourceBytes.toString('utf8').replace(/^\uFEFF/, ''), {
  sheetName: 'Source',
});
const sourceMatrix = imported.worksheets.getItemAt(0).getUsedRange().values;
const positions = new Map(sourceMatrix[0].map((name, i) => [name, i]));
const required = ['cvegeo', 'year', 'state_name', 'municipality_name',
  'assigned_nominal_mxn', 'ever_assigned_2016_2020'];
for (const name of required) assert(positions.has(name), `Missing source column: ${name}`);
const value = (row, name) => row[positions.get(name)];

const rows = sourceMatrix.slice(1).map(row => {
  const id = value(row, 'cvegeo');
  const state = value(row, 'state_name');
  const municipality = value(row, 'municipality_name');
  const rawYear = value(row, 'year');
  const rawAmount = value(row, 'assigned_nominal_mxn');
  assert.equal(typeof id, 'string');
  assert.match(id, /^\d{5}$/);
  for (const label of [state, municipality]) {
    assert.equal(typeof label, 'string');
    assert(label.length > 0 && label === label.trim());
    assert(!/^[=+@]/.test(label));
  }
  assert(rawYear !== '' && rawYear !== null && rawAmount !== '' && rawAmount !== null);
  const year = Number(rawYear);
  const amount = Number(rawAmount);
  assert(Number.isInteger(year) && year >= 2016 && year <= 2020);
  assert(Number.isSafeInteger(amount) && amount >= 0);
  assert(['TRUE', 'FALSE'].includes(value(row, 'ever_assigned_2016_2020')));
  return [id, state, municipality, year, amount];
}).sort((a, b) => a[0].localeCompare(b[0]) || a[3] - b[3]);

const years = [2016, 2017, 2018, 2019, 2020];
const municipalities = new Map();
const keys = new Set();
for (const row of rows) {
  const key = `${row[0]}-${row[3]}`;
  assert(!keys.has(key), `Duplicate municipality/year: ${key}`);
  keys.add(key);
  if (!municipalities.has(row[0])) municipalities.set(row[0], []);
  municipalities.get(row[0]).push(row);
}
for (const observations of municipalities.values()) {
  assert.deepEqual(observations.map(row => row[3]), years);
  assert.equal(new Set(observations.map(row => row[1])).size, 1);
  assert.equal(new Set(observations.map(row => row[2])).size, 1);
}
const beneficiaryIds = new Set(rows.filter(row => row[4] > 0).map(row => row[0]));
const beneficiaryRows = rows.filter(row => beneficiaryIds.has(row[0]));
for (const row of sourceMatrix.slice(1)) {
  assert.equal(value(row, 'ever_assigned_2016_2020') === 'TRUE',
    beneficiaryIds.has(value(row, 'cvegeo')));
}
assert.equal(municipalities.size, 2478);
assert.equal(rows.length, 12390);
assert.equal(beneficiaryIds.size, 370);
assert.equal(beneficiaryRows.length, 1850);

const summarize = data => years.map(year => {
  const observations = data.filter(row => row[3] === year);
  return { year, rows: observations.length,
    municipalities_with_allocation: observations.filter(row => row[4] > 0).length,
    assigned_nominal_mxn: observations.reduce((sum, row) => sum + row[4], 0) };
});
const fullSummary = summarize(rows);
const beneficiarySummary = summarize(beneficiaryRows);
assert.deepEqual(fullSummary.map(row => row.assigned_nominal_mxn),
  beneficiarySummary.map(row => row.assigned_nominal_mxn));

const workbook = Workbook.create();
const headers = ['cvegeo', 'entidad', 'municipio', 'anio', 'asignacion_mxn_nominales'];
const specifications = [
  { sheet: 'Completo', filename: 'fortaseg_panel_completo_2016_2020.csv', data: rows },
  { sheet: 'Beneficiarios', filename: 'fortaseg_panel_beneficiarios_2016_2020.csv', data: beneficiaryRows },
];
for (const specification of specifications) {
  const sheet = workbook.worksheets.add(specification.sheet);
  sheet.getRange(`A1:E${specification.data.length + 1}`).values = [headers, ...specification.data];
  sheet.getRange(`A2:A${specification.data.length + 1}`).setNumberFormat('@');
  sheet.getRange(`D2:E${specification.data.length + 1}`).setNumberFormat('0');
  sheet.getRange(`A1:E${specification.data.length + 1}`).format.font = { name: 'Arial', size: 10 };
  sheet.getRange('A1:E1').format.font.bold = true;
  for (const [column, width] of [['A', 12], ['B', 32], ['C', 54], ['D', 9], ['E', 34]]) {
    sheet.getRange(`${column}1`).format.columnWidth = width;
  }
  sheet.showGridLines = false;
  sheet.freezePanes.freezeRows(1);
}
workbook.recalculate();

const csvField = cell => {
  const text = String(cell);
  return /[",\r\n]/.test(text) ? `"${text.replaceAll('"', '""')}"` : text;
};
async function saveConsistent(filename, content) {
  let existing;
  try { existing = await fs.readFile(filename); }
  catch (error) { if (error.code !== 'ENOENT') throw error; }
  const bytes = Buffer.from(content, 'utf8');
  if (existing) assert(existing.equals(bytes), `Existing output differs: ${filename}`);
  else await fs.writeFile(filename, bytes, { flag: 'wx' });
  return sha256(bytes);
}

const exports = [];
for (const specification of specifications) {
  const sheet = workbook.worksheets.getItem(specification.sheet);
  const matrix = sheet.getRange(`A1:E${specification.data.length + 1}`).values;
  assert.deepEqual(matrix, [headers, ...specification.data]);
  const inspected = await workbook.inspect({ kind: 'table',
    range: `${specification.sheet}!A1:E4`, include: 'values',
    tableMaxRows: 4, tableMaxCols: 5, maxChars: 1500 });
  console.log(inspected.ndjson);
  const csv = matrix.map(row => row.map(csvField).join(',')).join('\r\n') + '\r\n';
  const destination = path.join(outputDir, specification.filename);
  const hash = await saveConsistent(destination, csv);
  const preview = await workbook.render({ sheetName: specification.sheet, range: 'A1:E9',
    scale: 1, format: 'png' });
  await fs.writeFile(path.join(workDir, `${specification.sheet.toLowerCase()}_preview.png`),
    new Uint8Array(await preview.arrayBuffer()));
  exports.push({ filename: specification.filename, rows: specification.data.length,
    municipalities: new Set(specification.data.map(row => row[0])).size, sha256: hash,
    annual_summary: summarize(specification.data) });
}

const notes = [
  'Paneles municipales de asignaciones FORTASEG, 2016–2020',
  '',
  'fortaseg_panel_completo_2016_2020.csv: 2,478 identificadores del catálogo municipal × 5 años (12,390 filas).',
  'fortaseg_panel_beneficiarios_2016_2020.csv: los 370 municipios con alguna asignación en 2016–2020 × 5 años (1,850 filas). Incluye sus años sin asignación y las 16 alcaldías de CDMX.',
  '',
  'Columnas: cvegeo (clave INEGI de 5 caracteres), entidad, municipio, anio y asignacion_mxn_nominales.',
  'Una fila por cvegeo/anio. Orden: cvegeo y anio ascendente. CSV separado por comas, codificación UTF-8, importes sin separador de miles.',
  'Importar cvegeo como texto para conservar los ceros iniciales. No se agregan fórmulas de Excel a los identificadores.',
  'Los importes son pesos mexicanos nominales, sin deflactar. No están expresados en millones.',
  'Cero significa que el identificador no figura en el padrón anual completo de asignaciones. No significa que el municipio existiera en todos los años.',
  'Los identificadores y nombres proceden del catálogo geográfico usado en el proyecto, con atributos censales 2020 y consulta INEGI de mayo de 2026. No es una reconstrucción de límites históricos.',
  'El monto 2016 suma las asignaciones principal y complementaria. El complemento depende de antecedentes de SUBSEMUN 2015, pero financia metas de FORTASEG 2016.',
  'El monto 2020 es la asignación federal convenida. Estos archivos no miden ministraciones, recursos efectivamente recibidos ni gasto ejercido o pagado.',
  '',
  'Fuente de transformación: fortaseg_assignments_2016_2020.csv, generado por Codigo/04_analysis/74_coauthor_ucdp_data_audit.R.',
  'Fuentes oficiales y definiciones adicionales: public_sources.csv y README.md en esta misma carpeta.',
  'Reproducción: ejecutar Codigo/03_build_panel/79_export_fortaseg_simple_panels.mjs desde la raíz con el Node.js del entorno de trabajo.',
  '',
].join('\n');
await saveConsistent(path.join(outputDir, 'LEEME_paneles_FORTASEG.txt'), notes);
assert.equal(sha256(await fs.readFile(sourcePath)), sourceHash);
await fs.writeFile(path.join(workDir, 'validation.json'), JSON.stringify({
  source: path.relative(root, sourcePath), source_sha256: sourceHash,
  source_unchanged: true, columns: headers, exports,
}, null, 2) + '\n');
console.log(JSON.stringify({ exports: exports.map(({ filename, rows, municipalities }) =>
  ({ filename, rows, municipalities })), source_unchanged: true }, null, 2));
