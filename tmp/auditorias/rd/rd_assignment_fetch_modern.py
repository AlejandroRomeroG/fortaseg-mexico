from pathlib import Path
exec(Path('tmp/auditorias/rd/rd_assignment_fetch.py').read_text().split('rows=[]')[0])
modern=[('factibility2018_cms','https://www.gob.mx/cms/uploads/attachment/file/708927/Analisis_factiblidad_U007_190919_smi.pdf'),('factibility2018_current','https://www.gob.mx/cms/uploads/attachment/file/1075417/Informe_final.pdf'),('position2018_current','https://www.gob.mx/cms/uploads/attachment/file/1075420/Posici_n_Institucional.pdf'),('fare2018_current','https://www.gob.mx/cms/uploads/attachment/file/1075418/Anexo_4.pdf'),('position2018_cms','https://www.gob.mx/cms/uploads/attachment/file/708933/Posicion_Institucional_U007.pdf'),('terms2018_cms','https://www.gob.mx/cms/uploads/attachment/file/708901/Terminos_de_Referencia_U007.pdf'),('process2017_cms','https://www.gob.mx/cms/uploads/attachment/file/708905/Informe_Evaluacion_de_Procesos_del_Pp_U007.pdf'),('design2016_cms','https://www.gob.mx/cms/uploads/attachment/file/708923/Evaluacion_diseno_PP_U007.pdf')]
rows=list(csv.DictReader(OUT.open()))
with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
 for row in pool.map(fetch,[(a,b,'visible link modern official PAE historical page; browser verified') for a,b in modern]):
  rows.append(row);print(row['id'],row['http_status'],row['bytes'],row['novelty'],row['download_path'],flush=True)
with OUT.open('w',newline='') as f:
 w=csv.DictWriter(f,fieldnames=list(rows[0]));w.writeheader();w.writerows(rows)
