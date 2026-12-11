"""Read-only UCDP overlap checks against the exported FORTASEG panel.

Presence of an event record is not a measure of reporting completeness.
Run from the project root. No imputation or existing data modification.
"""
import csv
import hashlib
import json
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
RAW = ROOT / 'Datos/raw/coauthor_2026_10_26/data'
AUDIT = ROOT / 'Datos/processed/diagnostics/coauthor_ucdp_2026_10_26'
EXPORT = ROOT / 'output/coauthor_2026_10_26'
OUT = ROOT / 'Datos/processed/diagnostics/coauthor_coverage_2026_10_27'
paths = {
    'events': RAW / 'ucdp_mexico_eventos.csv',
    'municipal': RAW / 'ucdp_mexico_eventos_municipales.csv',
    'map': AUDIT / 'municipality_name_map.csv',
    'grid': AUDIT / 'municipality_year_grid_2007_2025.csv',
    'panel': EXPORT / 'fortaseg_panel_completo_2016_2020.csv',
}

def read(path):
    with path.open(encoding='utf-8-sig', newline='') as f:
        return list(csv.DictReader(f))

sha = {k: hashlib.sha256(p.read_bytes()).hexdigest() for k, p in paths.items()}
data = {k: read(p) for k, p in paths.items()}
events, municipal, panel = data['events'], data['municipal'], data['panel']
assert len(events) == len({r['id'] for r in events})
assert len(panel) == len({(r['cvegeo'], r['anio']) for r in panel}) == 12390
filtered = [r for r in events if r['adm_2'] not in ('', 'NA') and r['where_prec'] in ('1', '2', '3')]
assert {r['id']: r for r in filtered} == {r['id']: r for r in municipal}
mapping = {(r['adm_1'], r['adm_2']): r for r in data['map']}
assert len(mapping) == len(data['map'])
all_ids = {r['cvegeo'] for r in panel}
ever = {r['cvegeo'] for r in panel if int(r['asignacion_mxn_nominales']) > 0}
active = {r['cvegeo'] for r in panel if r['anio'] == '2020' and int(r['asignacion_mxn_nominales']) > 0}
groups = {'catalogue': all_ids, 'ever': ever, 'assigned_2020': active,
          'past_only': ever - active, 'never': all_ids - ever,
          'ever_without_cdmx': {i for i in ever if not i.startswith('09')}}
assert (len(all_ids), len(ever), len(active)) == (2478, 370, 286)
result = {'source_hashes': sha, 'interpretation': 'Event presence is not reporting coverage or verified zero violence.',
          'mapping': [], 'overlap': [], 'annual': [], 'retention': []}
for method in ('strict', 'candidate'):
    cells = defaultdict(lambda: [0, 0])
    mapped = []
    for row in municipal:
        code = mapping[(row['adm_1'], row['adm_2'])]['cvegeo_' + method]
        if code in ('', 'NA'):
            continue
        assert code in all_ids
        year = int(row['year'])
        cells[(code, year)][0] += 1
        cells[(code, year)][1] += int(row['best'])
        mapped.append(row)
    result['mapping'].append({'method': method, 'matched_events': len(mapped), 'municipal_events': len(municipal)})
    grid = [r for r in data['grid'] if r['mapping_definition'] == method]
    assert len(grid) == 2478 * 19
    for row in grid:
        key = (row['cvegeo'], int(row['year']))
        assert cells.get(key, [0, 0]) == [int(row['events_recorded']), int(row['deaths_best_recorded'])]
        assert (row['has_matched_event_row'] == 'TRUE') == (key in cells)
    for group, codes in groups.items():
        for start, end in ((2007, 2015), (2016, 2020), (2021, 2025), (2007, 2025)):
            selected = {k: v for k, v in cells.items() if k[0] in codes and start <= k[1] <= end}
            per_id = Counter(k[0] for k in selected)
            result['overlap'].append({'method': method, 'group': group, 'start': start, 'end': end,
                'municipalities': len(codes), 'municipalities_with_events': len(per_id),
                'municipalities_with_events_every_year': sum(v == end-start+1 for v in per_id.values()),
                'cells_with_events': len(selected), 'possible_cells': len(codes)*(end-start+1),
                'events': sum(v[0] for v in selected.values()), 'deaths': sum(v[1] for v in selected.values())})
        if method == 'strict':
            for year in range(2016, 2026):
                selected = [v for (code,y),v in cells.items() if code in codes and y == year]
                result['annual'].append({'group': group, 'year': year, 'municipalities': len(codes),
                    'municipalities_with_events': len(selected), 'events': sum(v[0] for v in selected),
                    'deaths': sum(v[1] for v in selected)})
for start,end in ((2011,2015), (2016,2020), (2021,2025)):
    full = [r for r in events if start <= int(r['year']) <= end]
    sub = [r for r in municipal if start <= int(r['year']) <= end]
    total = sum(int(r['best']) for r in full)
    kept = sum(int(r['best']) for r in sub)
    result['retention'].append({'start': start, 'end': end, 'full_events': len(full),
        'municipal_events': len(sub), 'full_deaths': total, 'municipal_deaths': kept,
        'death_retention_percent': 100*kept/total})
assert sha == {k: hashlib.sha256(p.read_bytes()).hexdigest() for k, p in paths.items()}
result['validation'] = 'Input hashes unchanged; raw event filter and both mapped grids reconciled exactly; panel keys unique.'
OUT.mkdir(parents=True, exist_ok=True)
(OUT / 'ucdp_overlap.json').write_text(json.dumps(result, ensure_ascii=False, indent=2)+'\n', encoding='utf-8')
print(json.dumps({k: v for k,v in result.items() if k in ('mapping','retention','validation')}, indent=2))
for row in result['overlap']:
    if row['method'] == 'strict' and row['group'] in ('ever','assigned_2020','catalogue'):
        print(json.dumps(row))
print('Annual ever:', [r for r in result['annual'] if r['group']=='ever'])
