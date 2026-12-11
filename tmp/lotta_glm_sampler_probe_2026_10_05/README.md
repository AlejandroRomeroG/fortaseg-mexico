# Diagnóstico sintético del módulo GLM de JAGS para los modelos 67

5 de octubre de 2026. Prueba aislada del algoritmo de muestreo; no se estimaron datos reales, no se modificaron 67, sus modelos BUG, priors, inicializaciones o cadenas activas, y no se iniciaron extensiones de esos modelos.

## Dictamen

El módulo `glm` de JAGS 4.3.2 reconoce los coeficientes gaussianos de los cinco grafos BUG de 67 y selecciona `glm::Generic` para actualizarlos conjuntamente. La configuración base realiza actualizaciones escalares. En los modelos IID se forma un bloque de ocho coeficientes; con efectos estatales se agrupan esos ocho y los ocho `z_state` del ejemplo sintético. Los nudos, parámetros de ruido/colas y `sigma_state` siguen usando `base::RealSlicer`.

La compatibilidad observada justifica considerar una comparación computacional futura, con el mismo grafo, likelihood y priors. Esta prueba no demuestra mejora del ESS, convergencia ni igualdad de aproximaciones posteriores en las muestras reales. No se propone seleccionar modelos por signo o intervalo. No se ha ejecutado esa comparación real.

## Diseño y comprobaciones ejecutadas

Se ejecutó `probe.R` en dos procesos R independientes, argumentos `base` y `glm`. Ambos comenzaron sólo con `basemod` y `bugs`; únicamente el segundo llamó `load.module("glm")` antes de `jags.model`. Runtime: JAGS 4.3.2, rjags 4.17, R 4.5.3.

Datos artificiales: 80 observaciones, x equiespaciada entre −.49 y .49, ocho estados distribuidos a ambos lados, y generada como 0.4×1(x≥0)+0.3x+0.15sin(estado)+ruido normal de desviación estándar 0.4. Semilla 20261005. No se calibró esta distribución a los outcomes reales. Los límites de nudos son artificiales y fijos: ubl=−.30, ubr=.30, lb=.02.

Por cada modelo: dos cadenas; adaptación 500, descarte 200 y 500 draws por cadena. Las semillas de cadena son 20261005+1000×índice de modelo+cadena. Se comprobó que los datos sintéticos, inicializaciones, semillas y MD5 del BUG son idénticos entre ambos procesos, para los cinco modelos. Los diez ajustes completaron adaptación y entregaron 1000 observaciones monitorizadas finitas; no hubo advertencias. No se calculan Rhat, ESS, efectos ni intervalos, porque son pruebas de reconocimiento y ejecución, no de precisión posterior.

| Modelo | Backend | Actualizaciones escalares | Mayor bloque | Muestreadores totales | Adaptó | Valores finitos |
| --- | --- | ---: | ---: | ---: | --- | --- |
| state_re_1 | base | 23 | 1 | 23 | TRUE | TRUE |
| state_re_1 | glm | 7 | 16 | 8 | TRUE | TRUE |
| state_re_0_5 | base | 23 | 1 | 23 | TRUE | TRUE |
| state_re_0_5 | glm | 7 | 16 | 8 | TRUE | TRUE |
| state_re_2 | base | 23 | 1 | 23 | TRUE | TRUE |
| state_re_2 | glm | 7 | 16 | 8 | TRUE | TRUE |
| iid_matched | base | 14 | 1 | 14 | TRUE | TRUE |
| iid_matched | glm | 6 | 8 | 7 | TRUE | TRUE |
| iid_author | base | 14 | 1 | 14 | TRUE | TRUE |
| iid_author | glm | 6 | 8 | 7 | TRUE | TRUE |

Los tiempos de ejecución se conservan en el CSV como metadatos, sin comparación de desempeño: diez corridas diminutas no constituyen un benchmark. Los draws sintéticos no son estimaciones del paper.

## ¿El wrapper oficial carga GLM?

No por defecto. En la fuente LoTTA fijada al commit `1fc3a9204828502e0f6ceb3aa03d412d2b1bdbc3`, `R/functions_main.R:167–168` define el modelo sharp continuo y llama:

```r
run.jags(model_path, data=dat, inits=inits, monitor=param,
         burnin=burnin, sample=sample, adapt=adapt,
         n.chains=n.chains, method=method, ...)
```

No pasa `modules`; el componente de asignación hace lo mismo en las líneas 1304 y 1392. La búsqueda completa de la fuente LoTTA no encontró `load.module` ni una petición del módulo JAGS `glm`; los usos de `glm()` encontrados son regresiones logit de R para inicializar.

El código instalado de `runjags::run.jags` tiene `modules=runjags.getOption("modules")` y `factories=runjags.getOption("factories")`. En otro proceso limpio ambos valores fueron `""`. Se guardaron el cuerpo exacto de la función, todas las opciones y la ayuda local. Por tanto, el muestreo base no omitió una carga automática de GLM de LoTTA/runjags.

Existe una recomendación opcional en la documentación general de runjags: `R_libs_lotta/runjags/doc/quickjags.Rmd:100–106` ilustra la reducción de autocorrelación en su ejemplo mediante `run.jags(..., modules='glm')`; `UserGuide.Rtex:271–276` explica la misma posibilidad. Es una opción explícita del usuario, no el default ni una validación específica para los modelos LoTTA/FORTASEG. Fuente primaria pública correspondiente: https://runjags.sourceforge.net/quickjags.html .

## Evidencia del algoritmo y limitaciones

- `base_samplers.csv` y `glm_samplers.csv` conservan cada sampler y los nodos de su bloque, obtenidos de `list.samplers`.
- `base_factories.csv` y `glm_factories.csv` conservan `list.factories("sampler")`. GLM agrega factories activas, entre ellas `glm::Generic`; no se desactivó ninguna factory manualmente.
- La fuente JAGS compilada `src/modules/glm/samplers/GLMFactory.cc` agrupa candidatos que comparten outcomes y exige linealidad conjunta; `GLMGenericFactory.cc` admite `NormalLinear` y construye `GLMBlock` o `GLMGibbs`. Esto concuerda con los bloques observados, sin alterar el modelo probabilístico escrito.
- El grafo sigue siendo condicionalmente gaussiano en esos coeficientes. Cargar el módulo no cambia el prior ni el likelihood, pero sí la transición MCMC y el consumo del RNG. Las mismas semillas no implican las mismas trayectorias.
- Los parámetros no gaussianos/no lineales permanecen fuera del bloque. La geometría de nudos, ruido, colas o escala estatal puede continuar siendo difícil; esta prueba no garantiza resolverla.
- La prueba cubre los BUG gaussianos de 67. No muestra que GLM pueda resolver el componente Bernoulli monótono de asignación 66 con priors uniformes restringidos.
- Un futuro análisis real exigiría adenda previa, preservación de todos los intentos base y sus firmas, comparación de todos los modelos/outcomes acordados y los mismos criterios Rhat/ESS, sin conservar solamente resultados favorables. Aquí queda como posibilidad, sin ejecutar.

## Reproducción y archivos

Desde la raíz del proyecto:

```sh
Rscript tmp/lotta_glm_sampler_probe_2026_10_05/probe.R base
Rscript tmp/lotta_glm_sampler_probe_2026_10_05/probe.R glm
```

Cada proceso guarda metadata, datos sintéticos, inicializaciones, hashes del grafo, factories, samplers y estado de adaptación en su RDS. Los logs y `compatibility_summary.csv` documentan 10/10 ejecuciones exitosas y 5/5 coincidencias de diseño entre backends. `manifest.json` fija SHA256, MD5 y tamaños de la evidencia y fuentes leídas. No se instalaron paquetes ni se cambió configuración global de otros procesos.
