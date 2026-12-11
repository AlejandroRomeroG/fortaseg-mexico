from pathlib import Path
exec(Path('tmp/auditorias/rd/rd_assignment_fetch.py').read_text().split('rows=[]')[0])
rows=list(csv.DictReader(OUT.open()))
links=list(csv.DictReader(Path('Datos/metadata/rd_research_2026_09_09_response_links.csv').open()))
jobs=[('oficio_'+r['link_role']+'_'+r['year'],r['url'],'oficios SESNSP-UT-0717/0718-2026 p14 punto10; literal URL') for r in links if r['request_point']=='10']
with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
 for row in pool.map(fetch,jobs):
  rows.append(row);print(row['id'],row['http_status'],row['novelty'],flush=True)
with OUT.open('w',newline='') as f:
 w=csv.DictWriter(f,fieldnames=list(rows[0]));w.writeheader();w.writerows(rows)
