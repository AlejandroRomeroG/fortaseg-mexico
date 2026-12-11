from pathlib import Path
import hashlib,csv,concurrent.futures,datetime,re,urllib.parse,json,urllib.request,urllib.error
BASE=Path('Datos/raw/fortaseg/rd_research_2026_09_09/assignments'); OUT=Path('Datos/metadata/rd_online_assignment_search_2026_09_09.csv')
URLS=[
('factibility2018_report','https://secretariadoejecutivo.gob.mx/work/models/SecretariadoEjecutivo/Resource/1051/1/images/Analisis_factiblidad_U007_190919_smi.pdf','search engine official report; references formula01/02 and substitutes'),
('factibility2018_report_www','https://www.secretariadoejecutivo.gob.mx/work/models/SecretariadoEjecutivo/Resource/1051/1/images/Analisis_factiblidad_U007_190919_smi.pdf','official www hostname'),
('2017_evaluation_workbook','https://www.secretariadoejecutivo.gob.mx/docs/Base_de_datos_informe_FORTASEG_2017.xls','observed link official2017page (http upgraded to https)'),
('2018_evaluation_workbook','http://mesjp03.mes-sjp.com.mx/archivos/dgp/bd_informe_fortaseg2018.xls','literal link official2018page'),
('2019_base_drive','https://drive.google.com/file/d/18BYxDNMGeLjtBCZq6TP-3I3CUB_WRJ8a/view','literal link official2019page'),
('2020_annex_financial','https://www.gob.mx/cms/uploads/attachment/file/665396/AnexoACifrasdetalladasFORTASEG2020.xlsx','literal official2020page'),
('2017_eligibility_training','https://www.gob.mx/cms/uploads/attachment/file/188139/2._Capacitaci_n_FORTASEG_F_rmula_Elegibilidad.pdf','official2017trainingpage attachment'),
('2019_mando_coordinado','https://secretariadoejecutivo.gob.mx/fasp-fortaseg-2019/fortaseg/MUNICIPIOS_CON_MANDO_COORDINADO_FORTASEG_2019.xls','official2019page link'),
('2016_page','https://www.gob.mx/sesnsp/acciones-y-programas/presupuesto-2016-fortaseg?state=published','official allocation and rules page'),
('2017_page','https://www.gob.mx/sesnsp/acciones-y-programas/programa-de-fortalecimiento-para-la-seguridad-fortaseg-2017?state=published','official program2017'),
('2019_page','https://www.gob.mx/sesnsp/acciones-y-programas/programa-de-fortalecimiento-para-la-seguridad-fortaseg-2019','official program2019'),
('2020_page','https://www.gob.mx/sesnsp/acciones-y-programas/programa-de-fortalecimiento-para-la-seguridad-fortaseg','official active mainpage')]
existing={}
for p in Path('Datos/raw/fortaseg').rglob('*'):
 if p.is_file() and 'rd_research_2026_09_09' not in str(p):existing.setdefault(p.stat().st_size,[]).append(p)
def fetch(t):
 ident,url,origin=t
 row=dict(id=ident,url=url,origin=origin,checked_at_utc=datetime.datetime.now(datetime.timezone.utc).isoformat(),http_status='',final_url='',content_type='',bytes='',sha256='',download_path='',existing_identical_path='',novelty='',rd_potential='',error='')
 try:
  try:
   r=urllib.request.urlopen(urllib.request.Request(url,headers={'User-Agent':'Mozilla/5.0'}),timeout=35)
  except urllib.error.HTTPError as e:r=e
  payload=r.read();status=r.status
  row.update(http_status=status,final_url=r.url,content_type=r.headers.get('content-type',''),bytes=len(payload),sha256=hashlib.sha256(payload).hexdigest())
  good=status==200 and (payload.startswith(b'%PDF') or payload.startswith(b'PK\x03\x04') or payload.startswith(bytes.fromhex('d0cf11e0a1b11ae1')))
  if good:
   found=''
   for p in existing.get(len(payload),[]):
    if hashlib.sha256(p.read_bytes()).hexdigest()==row['sha256']: found=str(p);break
   row['existing_identical_path']=found
   row['novelty']='exact_duplicate_local' if found else 'new_binary_document'
   if not found:
    name=urllib.parse.unquote(Path(urllib.parse.urlsplit(r.url).path).name)
    name=re.sub('[^a-zA-Z0-9_.-]','_',name)
    path=BASE/(ident+'__'+name)
    if not path.exists():path.write_bytes(payload)
    row['download_path']=str(path)
  elif status==200:
   row['novelty']='html_or_nondata_response'
   path=BASE/(ident+'__response.html')
   if not path.exists():path.write_bytes(payload)
   row['download_path']=str(path)
  else:row['novelty']='unavailable_http'
 except Exception as e:row['novelty']='request_failed';row['error']=type(e).__name__+': '+str(e)
 return row
rows=[]
with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
 for row in pool.map(fetch,URLS):rows.append(row);print(row['id'],row['http_status'],row['bytes'],row['novelty'],row['download_path'],flush=True)
with OUT.open('w',newline='') as f:
 w=csv.DictWriter(f,fieldnames=list(rows[0]));w.writeheader();w.writerows(rows)
