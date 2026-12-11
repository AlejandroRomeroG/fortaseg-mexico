# Adenda computacional del piloto LoTTA de retirada

Fecha: 5 de octubre de 2026. Complementa el plan previo `lotta_pilot_analysis_plan_2026_10_05.md`; no modifica su especificación, muestra, priors, semillas, número de cadenas, criterios de convergencia ni límite de tres intentos totales. La planificación inicial ejecutaba dos procesos de ajuste en paralelo. Cada proceso JAGS integra secuencialmente sus cuatro cadenas y ocupa aproximadamente un núcleo de CPU durante la simulación.

Para reducir el tiempo total se autorizó pasar a tres procesos de ajuste mediante conjuntos disjuntos de outcomes. La transición se realiza sólo después de guardar los resultados de los hijos ya activos: se suspende el scheduler padre, se espera a que sus dos hijos terminen y escriban checkpoints finales, se verifica que éstos sean legibles y únicamente entonces se termina el padre detenido. No se interrumpe ni reinicia ninguna cadena activa. El nuevo dispatcher ejecuta el mismo script67 con `--stage=fit --outcome=<outcome> --workers=1`, con un máximo de tres outcomes simultáneos. Se reutilizan los checkpoints finalizados cuya firma coincide, incluidos los modelos no convergentes; no se seleccionan ajustes según el signo o la anchura de sus intervalos.

Los sucesos y procesos se conservan en `Datos/processed/models/lotta_withdrawal_orchestration.jsonl`. El programa de orquestación es `tmp/auditorias/lotta/lotta_withdrawal_dispatch_2026_10_05.py`; sus registros y los logs separados por outcome están en `tmp/logs/lotta/lotta_withdrawal_*_2026_10_05.log`. No existe un bloqueo interno de jobs en67: por ello se exige la transición anterior y se asigna cada outcome a un único proceso. No se lanzan simultáneamente dos solicitudes de un mismo ajuste.

Hashes SHA256 que el dispatcher comprueba antes y después de cada proceso:

- Script67: `81154ae1573cba6061cfa5ab9f2f2c85990f12c9edf626d3d32a641d2532218d`.
- Prepared RDS: `cdf6e8cb6e710aba2f4767dcf78df557a737f44415db35e9e1cfe20bf121a263`.
- Plan previo: `3271ffd0a90a958c547066ef4ed48aa3d1e8426d7bfa8837bbfcbb712ea3bf01`.

Esta adenda documenta exclusivamente el cambio de paralelización. Los estados finales y comprobaciones de todos los modelos se reportan separadamente al concluir la ejecución.

Detalle de la transición: `mclapply` puede mantener un hijo dormido esperando la confirmación de recepción del padre después de terminar el ajuste. Para evitar esperar indefinidamente mientras el padre está suspendido, el dispatcher exige conjuntamente el checkpoint final legible, el mensaje `Completed` de cada job y un estado dormido/finalizado de ambos hijos. Sólo después cierra los hijos que estén esperando esa confirmación y termina el padre. El cierre afecta la espera de coordinación posterior al ajuste, no la simulación ni la escritura de draws; queda registrado como `completed_child_ack_wait_closed`.

Ampliación adicional autorizada antes del arranque del nuevo dispatcher: tras confirmar que terminó el piloto66, la misma cola puede pasar de tres a cinco outcomes simultáneos. El hardware verificado por el coordinador tiene ocho núcleos físicos; el incremento afecta sólo el reparto de CPU. El dispatcher mantiene una única lista de pendientes y retira cada outcome una sola vez; no ejecuta una segunda cola superpuesta. La confirmación de cierre de66 habilita `tmp/auditorias/lotta/lotta_assignment_66_complete.flag` y el cambio se registra como `dispatcher_capacity`. Todos los modelos conservan sus cuatro cadenas y la misma firma de código/datos/priors/semillas.
