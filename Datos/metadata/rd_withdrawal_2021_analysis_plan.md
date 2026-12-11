# Extensión exploratoria RD de la retirada de 2021

Diseño fijado el 9 de septiembre de 2026 antes de ejecutar esta extensión. No es
un prerregistro: los resultados previos del proyecto ya eran conocidos.

- Pregunta: ¿cambió la discontinuidad de resultados municipales alrededor de
  100 mil habitantes después de desaparecer FORTASEG?
- Variable de asignación principal: proyección CONAPO de 2019 que empleó la regla
  2020, menos 100,000; se conserva la población histórica, sin reconstruir un
  índice a partir de la condición de beneficiario. Score 2019 como sensibilidad.
- Tratamiento: asignación positiva de FORTASEG en 2020. Dosis: asignación 2020 por
  cada 100 pesos por habitante de la población histórica de la regla 2020.
  El año monetario es 2020; asignación no equivale a recurso ejecutado.
- Contraste principal: promedio anual 2021–2022 menos promedio anual 2019–2020,
  con los cuatro años observados para cada municipio/resultado. Seguimiento:
  promedio 2021–2024 menos 2019–2020; también se estima el contraste corto en
  esa misma muestra de seis años para distinguir horizonte de composición.
- Seis resultados, sin selección por signo ni p: gasto público de seguridad
  amplio en log(1+pesos reales per cápita), gasto en nivel per cápita, homicidios
  INEGI por ocurrencia, homicidio doloso SESNSP, delitos totales SESNSP y
  narcomenudeo SESNSP. Tasas por 100 mil. Denominador fijo para todos los años
  y ambas variables de asignación: población de la regla 2020. No ponderación
  poblacional. Los promedios del resultado log se calculan después del log anual.
- SESNSP: exigir doce meses y ningún indicador de apagón de registro; un cero
  de homicidios con otros delitos positivos permanece válido. Comparar con
  retener los ceros de registro como sensibilidad, sin convertir ausencias en 0.
- EFIPEM: conservar definición amplia del proyecto. Sus ceros incluyen ausencia
  de partida clasificada en un municipio con egreso total observado. Auditar
  ceros y faltantes; no seleccionar municipios por gasto positivo posterior.
- RD local lineal, kernel triangular, corrección de sesgo cuadrática e intervalos
  robustos de rdrobust; h=30 mil, b=45 mil heredados del análisis previo. Sensibilidad
  h=20/50 mil (b=1.5h), selector MSE, agrupación por estado y donut de mil.
- Forma reducida principal. Fuzzy por recepción y dosis se reportan como
  normalizaciones descriptivas, no como LATE validado. Primera etapa estimada
  en la misma muestra de cada resultado. No se fuerza sharp eliminando receptores
  bajo el umbral. Sharp sólo describe el indicador de cruzar el umbral.
- Holm conjunto sobre los seis resultados de la especificación principal;
  ajustes por cada bloque y sobre todo el barrido de resultados posteriores.
  Los diagnósticos no se mezclan con la familia de efectos posteriores.
- Diagnósticos: cambio 2017–2018 a 2019–2020 y cambio 2019 a 2020; los dos ocurren
  con programa activo, así que no son placebos de ausencia de tratamiento.
  Examinar densidad, trayectorias anteriores, observación y primera etapa.
- Identificación requerida: continuidad local del cambio contrafactual bajo
  continuación del programa, estabilidad de discontinuidades de otras políticas,
  ausencia de anticipación relevante y cambios diferenciales de composición o
  registro. Diferenciar elimina niveles fijos, no tendencias, pandemia, efectos
  dinámicos de subsidios anteriores ni políticas concurrentes. Monotonicidad y
  exclusión adicionales para interpretar una normalización fuzzy causalmente.
- La significancia no valida el diseño; la ausencia de significancia tampoco
  prueba efecto cero. No se modifica el plan después de ver los resultados sin
  registrar explícitamente la modificación.

Fuentes metodológicas: [CCT 2014](https://doi.org/10.3982/ECTA11757),
[rdrobust](https://rdpackages.github.io/rdrobust/),
[Grembi, Nannicini y Troiano 2016](https://doi.org/10.1257/app.20150076).
