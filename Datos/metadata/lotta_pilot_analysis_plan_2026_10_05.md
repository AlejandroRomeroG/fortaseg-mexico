# Plan previo al piloto LoTTA de asignación y cambio del salto poblacional

Fecha: 5 de octubre de 2026. Este plan se escribe antes de ejecutar los modelos66/67 y conocer sus resultados. Es una extensión exploratoria tras conocer las estimaciones anteriores del proyecto; no es un prerregistro ni una confirmación independiente de sus resultados. El usuario autorizó ejecutar LoTTA. Se conservarán todas las especificaciones fijadas, los intentos fallidos y las limitaciones institucionales, sin seleccionar modelos por signo, exclusión de cero o probabilidad posterior.

## Preguntas y alcance

1. Asignación: ¿qué aprende el componente de tratamiento de LoTTA acerca de la relación entre población histórica y asignación positiva en las reglas2019 y2020? El corte estatutario de100000 es conocido y sirve como referencia; inferirlo de nuevo es un diagnóstico del modelo. No constituye descubrimiento de una regla ni prueba de su validez causal.
2. Retirada: ¿cuál es el salto local en el cambio del resultado entre el promedio2019–2020 y el promedio2021–2022, medido con la población histórica de la regla2020 y corte fijo100000? Se estima una **forma reducida de diferencia en discontinuidades poblacionales**. No se divide por la primera etapa ni se denomina sharp FORTASEG o LATE. El indicador artificial Z=1(X≥100000) es sharp por definición; FORTASEG no lo es porque existen asignaciones mediante rutas especiales debajo del corte.

Un ajuste exitoso no recupera variables administrativas faltantes, no prueba exclusión instrumental ni continuidad de cambios contrafactuales, y no separa automáticamente la abolición de historia de tratamiento, pandemia o políticas concurrentes.

## Fuentes, muestra y medición

- Asignación: `Datos/model_inputs/fortaseg_population_rd_rule_year_panel.parquet`, constructor47. Llave única `cvegeo,rule_year`; usar2019/2020 separados. X es `population` en habitantes históricos: para regla2019, población2018 vintage CONAPO2010–2030 archivado2013; para regla2020, población2019 vintage CONAPO2015–2030 publicado2019. No mezclar vintages ni apilar ambos años como observaciones independientes.
- T es `as.integer(received_fortaseg)`, verificado igual a1(`amount_nominal`>0). Es asignación/convenio positivo; no recepción bancaria, ministración ni gasto ejecutado. No usar `selection_route_observed` como covariable independiente ni eliminar receptores especiales para producir artificialmente un sharp RD.
- Dominio fijo de ambos ejercicios: población entre55000 y145000 habitantes. Los extremos no tienen observaciones en estos insumos; `<` o `≤` en ellos no cambia la muestra actual. No ponderación poblacional y una fila por municipio/modelo. El soporte de asignación ya observado, antes de ajustes, es2019 N=240 (170izquierda/70derecha) y2020 N=246 (177/69).
- Retirada: `Datos/model_inputs/rd_withdrawal_2021_panel.parquet` y contraste `withdrawal_short`, `data_variant=audited` de `rd_withdrawal_2021_contrasts.parquet`. Verificar independientemente desde el panel anual: ΔY=0.5(Y2021+Y2022)−0.5(Y2019+Y2020), con los cuatro valores finitos. Seis resultados fijos: `security_log`, `security_pc`, `inegi_homicide`, `sesnsp_homicide`, `total_crime`, `narcomenudeo`.
- Gasto: pesos reales2020 por habitante histórico fijo; `security_log` usa `log1p` de cada observación anual antes de promediar. No aplicar log al contraste, al promedio monetario o a sus valores absolutos. Delito/homicidio: tasas anuales por100000 de esa misma población fija. Mantener filtros de cobertura SESNSP y ceros fiscales según el constructor19, sin imputar faltantes ni seleccionar por outcome positivo.
- La muestra completa puede variar entre outcomes. Dentro de cada outcome será idéntica para las cinco especificaciones posteriores descritas abajo. El panel anual repite la asignación ocho veces: deduplicar a municipio tras construir ΔY. No utilizar esas repeticiones como tamaño muestral de la asignación.
- Historia y rutas sólo documentan límites. El indicador existente `fortaseg_received_2016_2019` tiene semántica de sólo pasado, no cualquier asignación previa; no se utilizará como ajuste. La secuencia de asignaciones2016–2020 requiere agregación anual explícita y separar conceptualmente los complementos SUBSEMUN2015 de2016. Las membresías especiales2019 están reconstruidas desde listas oficiales, pero las de2020 permanecen incompletas.

## Piloto66: componente de asignación

Implementación: `Codigo/04_analysis/66_lotta_assignment_pilot.R`, tomando el código público de `LoTTA_treatment`; registrar versión/commit, URL, hash y cualquier diferencia de implementación. X de entrada en habitantes; `normalize=TRUE` y `n_min=25`. Documentar la transformación interna de X y devolver el corte a habitantes para todas las salidas.

Por cada regla se fijan cinco modelos, en este orden, con sufijos de ID análogos para2019/2020:

| ID por regla | Corte | Prior mínimo del salto |
|---|---|---:|
| `unknown_eta05` | libre, uniforme90000–110000 | eta=.05 |
| `unknown_eta10` | libre, uniforme90000–110000 | eta=.10 |
| `unknown_eta20` | libre, uniforme90000–110000 | eta=.20 |
| `fixed_eta10` | fijo100000 | eta=.10 |
| `narrow_eta10` | libre, uniforme95000–105000 | eta=.10 |

Eta es el argumento `jlb`; el prior del salto es j~Uniforme(eta,1). **La positividad y un salto al menos eta están impuestos por el modelo.** Una posterior positiva de j no prueba existencia de discontinuidad. No cambiar eta, prior del corte o ventana después de examinar resultados. La sensibilidad contempla ambos años y las diez combinaciones, sin ranking por el resultado económico.

Como referencias descriptivas se ajustarán, por separado para cada año y en el mismo dominio, dos GLM binomiales logit continuos: lineal y cúbico en X centrado/escalado. Conservar ambos sin selección por AIC ni por el ajuste observado. Reportar problemas de separación, advertencias y calibración; estos modelos tampoco constituyen estimadores causales ni pruebas definitivas de ausencia de salto.

Chequeo predictivo de asignación:500 draws equiespaciados por cadena convergida; semilla de cada ajuste+50000. Bins fijados por límites55000,60000,70000,...,140000,145000. Guardar n, asignados observados, probabilidad predicha y sus cuantiles, y conteos replicados con sus cuantiles. La monotonía de la probabilidad subyacente no se valida por una sucesión ruidosa de promedios agrupados. Todo el lado derecho observado tiene T=1; reportar acumulación de posterior en límites, sensibilidad de priors y cualquier problema de identificación paramétrica asociado a esa saturación.

## Piloto67: forma reducida de retirada

Implementación: `Codigo/04_analysis/67_lotta_withdrawal_pilot.R`, basada en la media y colas del componente de outcomes LoTTA, con corte fijo y Z observado. El componente de asignación66 no determina muestra, corte, ventana, prior ni selección de outcomes67. No propagar su primera etapa como denominador.

X normalizado explícitamente como `(population_fixed−100000)/90000`, corte0 y dominio(−.5,.5). Para cada outcome: `y_std=(ΔY−mean(ΔY))/sd(ΔY)` usando su muestra analítica fija. Guardar centro, escala y tamaño; detener si escala no positiva/finita. El salto posterior en unidades originales será **τ=sd(ΔY)×eff_std**; el centro se cancela en la diferencia. No exponenciar τ de `security_log` como si fuera automáticamente un efecto porcentual ni deshacer el log con `expm1` sobre una diferencia de medias.

Se fijan cinco especificaciones para cada uno de los seis outcomes:

1. Principal: intercepto aleatorio estatal no centrado `u_s=σ_state z_s`, `z_s~N(0,1)`, `σ_state~half-t(df=3,scale=1)` en unidades estandarizadas del outcome.
2. Sensibilidad RE estatal, misma forma, escala prior deσ_state=.5.
3. Sensibilidad RE estatal, misma forma, escala prior deσ_state=2.
4. Independencia condicional sin RE, conservando los demás priors de la principal para aislar esa diferencia.
5. Independencia con priors predeterminados del código público LoTTA, identificada como referencia de implementación.

En los cuatro modelos de priors comunes: interceptos locales a0 normales consd2.5; pendientes a1 normales consd5; términos a2/a3 de cola con varianza25 dividida por la distancia pertinente al cambio de régimen de cola, conforme a la parametrización que queda congelada en el código67 antes de ejecutar. Ruidosσizquierda/derecha half-t3 escala1, conservando el componente de varianza de colas beta de LoTTA. Registrar ecuaciones y diferencias respecto del código público junto al modelo JAGS, sin sustituciones silenciosas.

**RE estatal no equivale a errores estándar agrupados robustos.** Es un supuesto distributivo sobre dependencia: aditividad, distribución de u y exogeneidad `E[u_s|X]=0`, además del likelihood de observaciones. La comparación con IID y las dos escalas documenta sensibilidad a esa modelización; no proporciona por sí misma robustez frente a correlación intrastatal arbitraria o composición geográfica discontinua. Mantener fuera del ajuste mediadores posteriores y flags derivados de asignación.

## Cadenas, semillas y regla de continuación

- Cuatro cadenas. Inicio:2000 iteraciones de adaptación,5000 de burn-in y10000 draws guardados por cadena; thinning1. Inicializaciones factibles y semillas específicas, conservadas en el checkpoint. Registrar respuesta de adaptación y versión de JAGS/R/paquetes.
- Dependencias aisladas en `R_libs_lotta`, primera entrada en `.libPaths`, conservando las bibliotecas anteriores sin reemplazarlas. JAGS4.3.2 instalado localmente bajo `tmp/lotta_runtime_build_2026_10_05/jags_runtime`; registrar ejecutable, rutas y versiones efectivos. No inferir disponibilidad sólo de una instalación solicitada: verificar carga/enlace y un ejemplo sintético antes de los ajustes del paper.
- Criterio necesario para resumen inferencial: máximo de Rhat basado en rangos y su variante plegada≤1.01, ESSbulk≥1000 y ESStail≥1000 para c y j en66; en67, para τ/eff, kL, kR, los parámetros de ruidoσ y σ_state donde exista. También se reportarán diagnósticos de los vectores estatales. Un corte fijo es un parámetro determinista: no se exige Rhat de una constante. Guardar diagnósticos de parámetros auxiliares; mezclas patológicas, valores no finitos, priors incumplidos o adaptación incompleta deben quedar explícitos y pueden invalidar el ajuste.
- Extensiones sólo por diagnóstico de convergencia, nunca por signo o intervalo. En66 se permiten tres intentos totales, duplicando adaptación/burn-in/draws en intentos2/3 (dos extensiones, dentro del máximo autorizado de tres). Semilla base de ajuste i=1,...,10: `20261005+100*i+attempt`; conservar los intentos anteriores y marcar cuál cumple. Un error de ejecución no genera cambios oportunistas de prior ni reintentos arbitrarios.
- En67 se permiten tres intentos totales (dos extensiones), con duplicación de iteraciones y semilla por modelo/outcome/intento congelada antes de comenzar en el código y manifiesto, igual que el máximo de66. Registrar si una extensión continúa la cadena o reinicia un ajuste más largo; no concatenar corridas con burn-in incompatible ni combinar selectivamente cadenas. Si no cumple al límite, `status=nonconverged` y sin afirmación inferencial. No presentar draws insuficientes como una estimación validada.
- Conservar tiempo, iteraciones previstas/efectivas, dimensiones y cadenas crudas, diagnósticos por intento, advertencias, errores y estado. No convertir un error en estimación cero, intervalo válido o probabilidad posterior arbitraria. Checkpoints sólo reutilizables si concuerdan hashes de datos, código, configuración y versión del modelo.

## Resúmenes posteriores, multiplicidad y deriva contrafactual

Para los treinta ajustes67: medias/medianas posteriores, intervalos marginales de colas iguales95% y99.1667% (`1−.05/6`), y P(τ>0), en unidades originales. Los intervalos amplios son una sensibilidad al reporte de seis outcomes. No llamarles intervalos de confianza frecuentistas ni afirmar garantía posterior conjunta de los seis modelos independientes sin justificar un modelo probabilístico conjunto. No aplicar Holm a probabilidades posteriores ni convertir éstas en p-valores. Reportar todos los outcomes y modelos, incluyendo los que no converjan.

Como análisis separado de interpretación, para cada outcome se anclan escenarios de sesgo B en la trayectoria previa ya estimada por script60. A partir deβ2017,β2018,β2019 relativos a2020, formar cambios anuales `β2018−β2017`, `β2019−β2018`, `−β2019` y G=max de sus valores absolutos. Preservar su covarianza conjunta. Dos anclajes: G puntual y percentil95 de G en50000 draws normales con esa covarianza, semilla declarada por outcome antes de generar draws.

Chequeos predictivos67, para todas las especificaciones sin seleccionar por ajuste: bins y lados del corte, colas/extremos y RMSE predictivo. Congelar límites de bins, número de draws y semillas en la etapa `prepare`, antes de ajustar. Guardar la definición de cada discrepancia y los valores observados/replicados. Un chequeo favorable no prueba identificación causal; uno desfavorable se reporta junto al modelo y no se resuelve borrando municipios o cambiando la ventana después de ver resultados.

La fuente60 tiene muestra balanceada2017–2024 y h30mil/b45mil;67 tiene cuatro años completos y dominio±45mil. **Estos anclajes son escenarios externos**, no una cota identificada aplicable automáticamente a la muestra67. El percentil95 simulado no es cobertura95 del sesgo real. Los periodos previos tenían FORTASEG activo.

Fijar K=0,.5,1,2; para cada anclaje G fijar `B=−K×G` y `B=+K×G` y transformar draws mediante `ψ=τ−B`. La escala K×G expresa magnitudes en unidades del outcome; no se presentará como un ritmo anual permitido ni como una cota deducida del horizonte (la distancia entre los puntos medios de periodos es dos años). B es un supuesto fijo, sin posterior estimada. No es HonestDiD, no valida continuidad RD y no modifica la inferenciaMCMC deτ. Reportar todos los escenarios, sin escoger el que conserve un signo.

## Productos y auditoría independiente

-66: conservar muestras por regla, configuraciones, escalas, draws/checkpoints, resúmenes, calibración/bins, GLM de referencia, diagnósticos y estados por intento, fuentes/hashes y sesión.
-67: `Datos/processed/models/lotta_withdrawal_{estimates,diagnostics,samples,scales,drift_scenarios,support,sources}` y sesión/checkpointsRDS por outcome/modelo. El contrato concreto de columnas será documentado por los constructores antes de estimar y no altera las especificaciones de este plan.
- Auditoría separada `Codigo/tests/09_validate_lotta_pilot.R`, sin importar la lógica de preparación de66/67 como único oráculo: llaves, filtros, muestra, transformaciones y fuentes; reconstrucción de ΔY desde años; comparación exacta de muestras entre sensibilidades; inversión de escala c/τ y resúmenes desde draws; cadenas, semillas, longitudes, Rhat/ESS y estado; priors/cotas y calibración; escenarioψ=τ−B y anclajes pre; consistencia de etiquetas y conclusiones con estados.
- Cualquier modificación posterior a ver resultados se añadirá con fecha, motivo y alcance; no se reescribirá este plan para aparentar decisiones previas. Un fallo de implementación se corrige con evidencia preservada y se registra; un supuesto desfavorable no se elimina para obtener un resultado más atractivo.

La entrega distinguirá resultado de asignación, resultado de forma reducida, sensibilidad paramétrica y supuestos causales pendientes. Ningún resultado aislado autoriza afirmar un efecto exclusivo de FORTASEG o ausencia de efecto económico.
