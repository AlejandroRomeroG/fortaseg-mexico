# Reproduce the full withdrawal-model diagnostics note; no MCMC estimation.
source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs_lotta"), file.path(root, "R_libs"), .libPaths()))
load_required_packages("data.table")
prefix <- 'Datos/processed/models/lotta_withdrawal_'
est <- fread(paste0(prefix, 'estimates.csv'))
dg <- fread(paste0(prefix, 'diagnostics.csv'))
at <- fread(paste0(prefix, 'attempts.csv'))
pp <- fread(paste0(prefix, 'ppc.csv'))
samples <- fread(paste0(prefix, 'samples.csv'))
stopifnot(nrow(est) == 30L, uniqueN(est, by=c('outcome_id','model_id')) == 30L)
last <- merge(dg, est[,.(outcome_id, model_id, final_attempt, status)], by=c('outcome_id','model_id'))[attempt == final_attempt]
md <- function(x) {
  z <- copy(x)
  for (nm in names(z)) {
    if (is.numeric(z[[nm]])) z[[nm]] <- if (grepl('rhat',nm,ignore.case=TRUE))
      formatC(z[[nm]],digits=6,format='f') else formatC(z[[nm]],digits=6,format='g')
    z[[nm]] <- gsub('|','/',as.character(z[[nm]]),fixed=TRUE)
  }
  c(paste0('| ',paste(names(z),collapse=' | '),' |'),
    paste0('| ',paste(rep('---',ncol(z)),collapse=' | '),' |'),
    apply(z,1,function(r) paste0('| ',paste(r,collapse=' | '),' |')))
}
lines <- c('# Diagnósticos completos del piloto LoTTA de retirada (script 67)', '',
  paste0('Generado desde las salidas finales de 67 a ',format(Sys.time(),tz='UTC',usetz=TRUE),'.'), '',
  'Este documento complementa la síntesis generada por 68 y el plan previo. Es un piloto exploratorio definido después de conocer análisis anteriores, no una confirmación independiente ni un prerregistro. Incluye todos los modelos fijados antes de esta estimación; los no convergentes se conservan para documentar el fallo y no se acreditan como resúmenes inferenciales. Ningún ajuste estima por sí solo el efecto exclusivo de abolir FORTASEG.', '',
  '## Ejecución y puerta de convergencia', '',
  'Se usaron cuatro cadenas por ajuste, con adaptación de 2,000, burn-in de 5,000 y 10,000 draws retenidos por cadena en el primer intento; hasta dos reinicios adicionales duplican esas longitudes. Cada intento conserva su solicitud, inicialización, semillas, draws, diagnóstico y resultado. Los reinicios responden a convergencia y adaptación, no al signo. No se concatenan cadenas de intentos diferentes.', '',
  'El estado converged exige adaptación completada, Rhat de rango/plegado ≤ 1.01 y ESSbulk y ESStail ≥ 1,000 en eff, kl, kr, sigma1l/r, tau2pl/r y sigma_state donde aplica; también exige pasar cada elemento del vector de efectos estatales. El umbral es una condición de precisión Monte Carlo, no de validez del likelihood o de identificación causal. Los coeficientes auxiliares se diagnostican y se reportan aunque no formen parte de esa puerta.', '')
distribution <- samples[included==TRUE, .(n=.N, n_exact_zero=sum(outcome_value==0),
  median=median(outcome_value), sd=sd(outcome_value), min=min(outcome_value), max=max(outcome_value)), by=outcome_id]
lines <- c(lines, 'Escala descriptiva de los cambios observados, sin modificar ninguna muestra o modelo:', '',
  md(distribution), '', 'n_exact_zero cuenta cambios exactamente iguales a cero; no implica ausencia de actividad ni imputación.', '')
counts <- est[,.(modelos=.N),by=.(status)][order(status)]
lines <- c(lines, md(counts), '',
  'La siguiente tabla corresponde sólo al intento final de cada ajuste. min_ESS y max_Rhat se calculan sobre los parámetros de la puerta, incluidos los efectos estatales. auxiliary_fail cuenta los otros parámetros que incumplen al menos un umbral, sin ocultarlos.', '')
checks <- last[, .(max_Rhat=max(rhat[key_parameter|state_vector]),
                   min_ESSbulk=min(ess_bulk[key_parameter|state_vector]),
                   min_ESStail=min(ess_tail[key_parameter|state_vector]),
                   gate_fail=sum(!pass & (key_parameter|state_vector)),
                   auxiliary_fail=sum(!pass & !key_parameter & !state_vector)),
               by=.(outcome_id,model_id,status,attempt)]
checks <- merge(est[,.(outcome_id,model_id,status,attempt=final_attempt)], checks, by=c('outcome_id','model_id','status','attempt'), all.x=TRUE)
lines <- c(lines,md(checks[order(outcome_id,model_id)]),'','Parámetros que incumplen la puerta en el último intento:', '')
fails <- last[(key_parameter|state_vector)&!pass,.(outcome_id,model_id,variable,rhat,ess_bulk,ess_tail)]
lines <- c(lines,if(nrow(fails)) md(fails) else 'Ninguno.', '')
auxiliary_reference <- last[model_id=='state_re_1' & grepl('^a[0-3][lr]$',variable),
  .(outcome_id,status,variable,rhat,ess_bulk,ess_tail,pass)]
lines <- c(lines, 'Coeficientes auxiliares a0–a3, de ambos lados, en las seis referencias RE1 (último intento). Se muestran también los que cumplen; pass exige simultáneamente Rhat y ambos ESS:', '',
  if(nrow(auxiliary_reference)) md(auxiliary_reference) else 'Ninguno.', '',
  'Estos fallos auxiliares no se usan para cambiar retrospectivamente la puerta declarada. Sí impiden describir converged como una posterior global o un ajuste completamente validados: algunas pendientes y términos de cola pueden estar peor explorados que el salto. La mezcla de eff no garantiza por sí sola precisión Monte Carlo de cualquier funcional de la curva o de las predicciones.', '',
  'Todos los diagnósticos por parámetro y por intento están en `lotta_withdrawal_diagnostics.csv`; las longitudes, tiempos, advertencias y estado de adaptación están en `lotta_withdrawal_attempts.csv`. La adenda de paralelización registra el cambio de reparto de CPU y los hashes congelados.', '',
  '## Chequeos predictivos fijados previamente', '',
  'Se usan 1,000 draws por modelo (250 por cadena), transformados de vuelta a las unidades originales. Las réplicas son condicionales a los estados observados y a los supuestos del modelo; no constituyen validación fuera de muestra. Se conservan media, desviación estándar, mínimo, máximo y percentil 99 globales; medias por lado y seis bins fijados de 15,000 habitantes. El RMSE del promedio posterior ajustado es descriptivo dentro de muestra. La probabilidad Pr(Trep≥Tobs) no es un p-valor de causalidad ni una prueba corregida por multiplicidad.', '',
  'Esta tabla conserva los extremos y dispersión globales de todos los ajustes. Los valores 0 o 1 indican que ninguna réplica cruzó el valor observado en la dirección correspondiente dentro de las 1,000 simulaciones; no son probabilidades exactas 0 o 1 del modelo. El estado MCMC acompaña cada fila.', '')
ppsmall <- dcast(pp[group=='all'], outcome_id+model_id+status+fitted_mean_rmse~statistic,
                 value.var='probability_replicate_ge_observed')
lines <- c(lines,md(ppsmall[order(outcome_id,model_id)]),'')
group_checks <- pp[model_id=='state_re_1' & group!='all',
  .(groups=.N, observed_outside_replicated95=sum(observed<predicted_low|observed>predicted_high),
    min_probability=min(probability_replicate_ge_observed),
    max_probability=max(probability_replicate_ge_observed)),by=.(outcome_id,status)]
lines <- c(lines, 'Resumen de las medias por lado y por bin en las referencias. Las medias agrupadas y los extremos examinan aspectos distintos del ajuste dentro de muestra:', '',
  md(group_checks), '',
  paste0('Las referencias que cumplen la puerta declarada aportan ',
    group_checks[status=="converged",sum(groups)], ' grupos de medias. Las filas de referencias no aceptadas se conservan como registro diagnóstico; no acreditan exploración suficiente de su posterior ni validez del ajuste. Que una media observada esté dentro de su intervalo predictivo tampoco valida otros aspectos de la distribución.'), '',
  'Los valores observados, mediana y percentiles 2.5/97.5 de cada estadístico replicado, además de lados/bins y error predictivo, permanecen íntegros en `lotta_withdrawal_ppc.csv`. La comparación gráfica de 68 permite revisar la magnitud, sin reducir la evaluación a un umbral binario.', '',
  '## Alcance del modelo y del estimando', '',
  'El outcome es el promedio 2021–2022 menos el promedio 2019–2020; se exigen los cuatro años completos. El dominio fijo es 55,000–145,000 habitantes de la población histórica de regla 2020 y el corte 100,000. Z=1(P≥100000) sólo indexa los dos lados de la forma reducida; no transforma la asignación real de FORTASEG en sharp ni elimina municipios con asignación bajo el corte. No hay división por primera etapa o dosis. El salto en cambios es δ=ψ+B, con B no identificado por este ajuste.', '',
  'La media LoTTA contiene tramos locales lineales y términos de cola cúbicos modulados por transiciones logísticas. La referencia añade interceptos estatales no centrados normales y priors regularizadores explícitos; sus escalas .5/1/2 constituyen la sensibilidad previamente fijada. Este modelo necesita E[u_estado|X]=0 y aditividad/intercambiabilidad; no proporciona errores agrupados robustos frente a cualquier dependencia intrastatal. IID matched aísla la retirada del intercepto estatal manteniendo priors; IID author usa el grafo oficial fijado al commit 1fc3a9204828502e0f6ceb3aa03d412d2b1bdbc3, salvo monitores deterministas de sigma.', '',
  'Cada outcome se centra y divide por su desviación estándar muestral antes de ajustar; el salto vuelve a su unidad mediante sd(ΔY)×eff. El centro se cancela. En security_log son diferencias de medias anuales de log1p del gasto amplio de seguridad por habitante, en pesos reales de 2020, conforme al constructor19; no son porcentajes obtenidos exponenciando automáticamente el salto. security_pc conserva esos pesos por habitante. Homicidio y delito se expresan por 100,000 habitantes. Todos los denominadores usan la población histórica fija de la regla 2020, no población contemporánea; el gasto amplio no equivale por definición a ejecución exclusiva de FORTASEG.', '',
  'Los intervalos 95% y 99.1667% son marginales de colas iguales. El segundo nivel amplía el reporte por seis outcomes; no implica una garantía posterior conjunta entre seis modelos separados. No se aplica Holm a probabilidades posteriores. La revisión mantiene todos los resultados, incluida cualquier aparente exclusión de cero que no satisfaga el diagnóstico MCMC.', '',
  'Los escenarios B=±K×G, K=0,.5,1,2, emplean G puntual y q95 de simulación conjunta de las diferencias preperiodo del script 60. Esa fuente tiene otra muestra (balanceada 2017–2024, h30/b45); los escenarios son externos, en unidades del cambio, sin interpretación automática de tasa anual ni cota identificada. Se conserva la covarianza de los coeficientes previos. El q95 simulado no es cobertura 95 del sesgo real y ψ=δ−B no estima una posterior para B. La información previa proviene de años con FORTASEG activo.', '',
  '## Trazabilidad', '',
  'Fuente primaria del método/código: https://arxiv.org/html/2406.11585v3 y https://github.com/JuliaMKowalska/LoTTA . La copia utilizada está fijada por commit; no se afirma que sea la última versión CRAN.', '',
  'Reproducción de resúmenes: `Rscript Codigo/04_analysis/67_lotta_withdrawal_pilot.R --stage=summarize`. Generación de esta nota: `Rscript Codigo/05_figures_tables/67_lotta_withdrawal_diagnostics.R`. El test independiente 09 se registra separadamente; esta nota no da por pasada una comprobación que no haya terminado.', '',
  'MD5 de los insumos de esta nota:', '')
paths <- paste0(prefix,c('estimates.csv','diagnostics.csv','attempts.csv','ppc.csv','drift_scenarios.csv','samples.csv','prepared.rds'))
lines <- c(lines,md(data.table(archivo=paths,md5=unname(tools::md5sum(paths)))))
writeLines(lines,'Datos/metadata/lotta_withdrawal_results_2026_10_05.md',useBytes=TRUE)
