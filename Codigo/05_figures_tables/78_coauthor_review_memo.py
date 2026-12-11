"""Build the source-backed coauthor review from the new audit outputs only."""

import csv
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
U = ROOT / "Datos/processed/diagnostics/coauthor_ucdp_2026_10_26"
P = ROOT / "Datos/processed/diagnostics/coauthor_political_2026_10_26"
O = ROOT / "output/coauthor_2026_10_26"


def read_rows(path):
    with path.open(encoding="utf-8-sig", newline="") as handle:
        return list(csv.DictReader(handle))


def main():
    u = json.loads((U / "summary.json").read_text())
    p = json.loads((P / "summary.json").read_text())
    annual = read_rows(U / "descriptive_group_year.csv")
    reference = {int(r["year"]): r for r in annual if r["mapping_definition"] == "strict" and
                 r["comparison_group"] == "ever_assigned_2016_2020" and
                 r["grouping"] == "ever_vs_never" and r["excludes_cdmx"] == "TRUE"}
    assert len(reference) == 19 and all(int(r["municipalities"]) == 354 for r in reference.values())
    periods = read_rows(U / "coverage_period.csv")
    coverage_rows = []
    for period in ["2011-2015", "2016-2020", "2021-2025"]:
        selected = [r for r in periods if r["period"] == period]
        total = sum(float(r["deaths_best"]) for r in selected)
        retained = sum(float(r["deaths_best"]) for r in selected if r["included_municipal"] == "TRUE")
        coverage_rows.append({"period": period, "total_best_deaths": int(total),
                              "municipal_best_deaths": int(retained), "retained_percent": 100 * retained / total})
    mean_rows = [r for r in read_rows(U / "graph_mean_comparison.csv") if
                 r["mapping_definition"] == "strict" and r["pre_period_start"] == "2007"]
    assert len(mean_rows) == 9
    mean_match = sum(r["matches_reported_rounding"] == "TRUE" for r in mean_rows)
    history = p["narrow_mayor_history"]
    def val(y, k):
        return float(reference[y][k])
    memo = f"""# Revisión de datos y gráficas del coautor

Fecha: 26 de octubre de 2026. Exploración descriptiva y auditoría de medición. No se estimó un nuevo efecto causal ni se modificaron los modelos anteriores.

## Evaluación para reactivar el proyecto

Las bases amplían los fenómenos observables y permiten examinar trayectorias largas de violencia organizada. Justifican reactivar el trabajo y discutir el diseño con el mentor. Las gráficas no permiten concluir que FORTASEG fue ineficaz, que elevó o redujo violencia, ni que su desaparición produjo los cambios. Sus propias notas ya las califican como asociaciones exploratorias.

Entregar nuestras asignaciones hará verificables las historias e intensidades. No crea por sí solo un contrafactual: recibir más recursos puede responder a mayor violencia, población o prioridades administrativas. La clasificación correcta de exposición es necesaria, pero no suficiente para identificación.

## Lo descargado y comprobado

Se descargaron las carpetas de investigación de OneDrive, incluyendo los tres extractos UCDP, Votar entre Balas, tablas anuales y scripts relacionados con Lee, gráficas originales y la propuesta MPSA. Los archivos crudos se preservan bajo `Datos/raw/coauthor_2026_10_26/`, con un manifiesto SHA256. El formulario personal ajeno al análisis no se descargó. Las imágenes 2 y 3 adjuntas por el usuario son idénticas byte por byte.

UCDP: {u['complete_events']:,} eventos y {u['complete_best_deaths']:,} muertes best en el archivo completo; {u['municipal_events']:,} eventos y {u['municipal_best_deaths']:,} muertes en el filtro municipal; {u['supplied_annual_rows']:,} filas en la tabla municipal-anual. Las tres CSV se reconcilian exactamente. La tabla anual original contiene sólo celdas con eventos, no un panel balanceado.

Votar entre Balas: {p['source_rows']:,} filas exportadas, de las cuales {p['index_only_rows_removed']:,} sólo contienen índice y marcadores de faltante. Quedan {p['victim_event_records']:,} combinaciones evento-víctima, {p['unique_events']:,} eventos y {p['unique_victims']:,} víctimas distintas. Fechas observadas: {p['first_date']} a {p['last_date']}. Se conservan los faltantes y las incompatibilidades geográficas. No se ejecutó ningún script descargado.

## La muestra de 354 no representa sólo a quienes perdieron la asignación en 2021

El padrón integrado tiene {u['ever_assigned']} municipios alguna vez asignados en 2016–2020 y {u['ever_assigned_outside_cdmx']} fuera de CDMX. En 2020 son {u['assigned_2020']} y {u['assigned_2020_outside_cdmx']} respectivamente. Los otros {u['past_only']} son beneficiarios anteriores que no tenían asignación 2020. No son nunca beneficiarios y no deben mezclarse automáticamente con ellos como controles.

Los 76 municipios con dos componentes legales de asignación en 2016 requieren sumar componentes antes del cruce. Seleccionar una fila o hacer un join directo multiplica o pierde recursos. La exportación adjunta ya los agrega a una llave municipal-año única. Asignación, recepción de efectivo y ejecución son conceptos distintos.

## Primera gráfica: ataques a alcaldes, alcance nacional

El filtro exacto del código compartido es `cat_puesto1 == Alcalde(sa)` y tipo Asesinato o Atentado. Reproduce las dos hojas de Excel con {p['narrow_mayor_events']} eventos: {p['narrow_mayor_assassinations']} asesinatos y {p['narrow_mayor_attempts']} atentados. Al cruzar INEGI con nuestra historia de asignaciones, {history['never_assigned_2016_2020']} corresponden a municipios nunca asignados, {history['assigned_2020']} a asignados en 2020 y {history['past_only_2016_2019']} a beneficiarios anteriores. Por tanto, esa serie no está restringida a los 354 municipios FORTASEG.

2017 sólo comienza el 29 de diciembre y 2026 termina el 29 de julio. Compararlos como años completos con Lee es incorrecto. El filtro de la primera categoría omite casos con Alcalde(sa) en otras categorías: la sensibilidad de cualquier categoría registra 68 combinaciones víctima-evento y 63 eventos. Se conserva como definición distinta, sin sustituirla silenciosamente por la original. El total estrecho tampoco abarca amenazas, secuestros, desapariciones o ataques armados.

La metodología suministrada describe reconstrucción retrospectiva hecha en 2022 para el pasado y recopilación mensual desde 2022. Esto exige evaluar cambios de registro antes de atribuir un cambio posterior a 2021. Un evento puede contener víctimas con tipos distintos; sus conteos por tipo no son aditivos. Un ID aparece con localizaciones incompatibles y queda documentado, sin elegir una arbitrariamente. No afecta el subconjunto estrecho de 59 eventos.

Lee: la carpeta contiene un Excel con 85 asesinatos anuales, pero no el `.dta` al que apuntan los scripts. El reporte menciona 64 atentados y un comentario de R menciona 65; sin microdatos no puede resolverse esa diferencia ni certificarse el filtrado municipal de su serie. Lee estudia el efecto de ataques fatales frente a ataques sobrevividos sobre capacidad estatal; esa identificación no se traslada automáticamente al efecto de transferencias o de su retirada.

## UCDP: cobertura geográfica y trayectoria

El filtro municipal exige ADM2 observado y precisión espacial 1–3. Conserva {u['municipal_best_deaths']:,} de {u['complete_best_deaths']:,} muertes del propio extracto, y excluye {u['omitted_best_deaths']:,} ({100*u['omitted_best_death_share']:.1f}%). Muchos registros excluidos son agregados estatales. No se deben asignar a municipios por centroides, repartir proporcionalmente ni interpretar su ausencia como cero violencia.

| Periodo | Muertes en extracto completo | Retenidas en filtro municipal | Retenidas (%) |
|---|---:|---:|---:|
"""
    memo += "\n".join(f"| {r['period']} | {r['total_best_deaths']:,} | {r['municipal_best_deaths']:,} | {r['retained_percent']:.2f} |" for r in coverage_rows)
    memo += f"""

Son proporciones dentro del extracto recibido, no una estimación de cobertura de toda la violencia real. UCDP registra violencia organizada bajo sus criterios de inclusión, no todos los homicidios ni todos los delitos. La versión GED 26.1 aparece en las figuras; no se autenticó el extracto contra la descarga oficial. Un archivo PRIO separado no resuelve esa procedencia. La geografía histórica, los alias provisionales y los registros no asignables siguen documentados.

Las seis medias impresas de eventos y muertes se reproducen al redondeo con periodo previo 2007–2015, programa 2016–2020 y posterior 2021–2025. En conjunto, {mean_match}/9 etiquetas coinciden; dos porcentajes de presencia de eventos presentan diferencias pequeñas. Se requiere el script que generó las figuras para certificar ventanas, porcentajes y pruebas. No se alteró el mapa para obtener coincidencia ni se certificaron los p de Wilcoxon.

En la reconstrucción estricta de los 354 municipios, los eventos medios pasan de {val(2016,'mean_events_fixed_catalogue'):.2f} en 2016 a {val(2020,'mean_events_fixed_catalogue'):.2f} en 2020, antes del retiro. En 2025 son {val(2025,'mean_events_fixed_catalogue'):.2f}. Las muertes medias pasan de {val(2020,'mean_deaths_fixed_catalogue'):.2f} en 2020 a {val(2025,'mean_deaths_fixed_catalogue'):.2f} en 2025. Un promedio posterior mayor que el promedio del programa puede coexistir con descenso desde 2020/2021. Esta trayectoria no aísla un quiebre atribuible a la abolición.

## Lectura de las restantes gráficas

- Wilcoxon pareado contrasta rangos de cambios municipales, no identifica causalidad ni equivale directamente a probar las medias aritméticas dibujadas. Holm corrige multiplicidad dentro de una familia, no selección del programa, shocks comunes ni dependencia espacial.
- La correlación positiva asignación–eventos puede reflejar focalización y tamaño municipal. Montos nominales y conteos totales deben distinguirse de intensidad fiscal, recursos reales por habitante y tasas. Las observaciones repetidas requieren inferencia que reconozca el municipio y la dependencia pertinente. La gráfica ya advierte que no son efectos.
- La figura de correlación declara una fuente oficial de asignaciones, aunque aún no haya recibido nuestro panel. En la carpeta descargada no se incluyó la tabla de asignaciones que alimentó esa gráfica ni el script de extracción/figuras UCDP. Hay que recuperar esos insumos para conciliar padrones, montos y el rho impreso. No asumir que desconocer nuestro panel implica que el coautor no consultó ninguna asignación.
- Seleccionar los 20 municipios por violencia posterior produce una muestra elegida según el resultado. Es una ilustración de casos, no una prueba de robustez independiente. No usar esa selección para estimar el retiro.
- Lee y Votar entre Balas tienen definiciones, fechas y coberturas distintas y fuentes parcialmente compartidas. No concatenar series ni interpretar discrepancias como validación independiente o ausencia de efecto.

## Propuesta concreta para continuar

1. Compartir el paquete público de asignaciones y fijar el contraste de retirada: asignados en 2020, anteriores y nunca asignados separados. Acordar previamente la población objetivo y el estimando.
2. Recuperar el `.dta` de Lee y el script de extracción/figuras de UCDP. Reconciliar el lugar del ataque frente al municipio gobernado, roles, eventos/víctimas, fronteras históricas y cambios de captura.
3. Usar los datos nuevos como resultados complementarios y diagnósticos del contrafactual, junto a mortalidad/crimen oficial y ajuste fiscal. No sustituir el resultado o la muestra según el p menor. Estimar sólo después de congelar definiciones, ventanas y familia de pruebas.
4. Mantener ajuste fiscal/capacidades como posibles respuestas o mecanismos, sin controlarlos mecánicamente al estimar un efecto total del retiro. Las amenazas de soporte y tendencias de los análisis anteriores siguen pendientes.
5. Aprovechar la mentoría para decidir si la pregunta causal puede sostenerse para una población local o más acotada. Un efecto diferencial municipal bajo supuestos no equivale al efecto nacional total.

## MPSA

La convocatoria oficial fija el 27 de octubre de 2026 para propuestas generales. La conferencia será del 1 al 4 de abril de 2027, híbrida en Chicago y virtual. El abstract permite 1,500 caracteres con espacios; no se carga un paper completo al proponer. No se confirmó la hora límite. Las restricciones por nivel profesional y sección deben revisarlas los autores.

El borrador suministrado no debe presentar FORTASEG como experimento natural ni concluir que el presupuesto carece de efecto. La alternativa en `output/coauthor_2026_10_26/mpsa_abstract_proposed.txt` conserva una pregunta evaluable y explicita los supuestos. No se ha enviado nada.

## Reproducción y archivos

- `Codigo/04_analysis/74_coauthor_ucdp_data_audit.R`: UCDP, llaves, padrones y exportación pública; {u['passed']}/{u['checks']} comprobaciones.
- `Codigo/04_analysis/75_coauthor_political_data_audit.py`: Votar/Excel/Lee agregado; {p['passed']}/{p['checks']} comprobaciones.
- `Codigo/05_figures_tables/76_coauthor_data_audit_figures.R`: dos figuras diagnósticas nuevas.
- `Codigo/05_figures_tables/77_coauthor_exploration_notebook.py`: cuaderno acompañante que reconstruye las cifras desde los CSV y guarda salidas ejecutadas, sin volver a estimar los modelos previos.
- `output/coauthor_2026_10_26/README.md`: diccionario y límites del paquete de asignaciones.
- `output/coauthor_2026_10_26/fortaseg_public_assignments.zip`: archivos públicos y diccionario listos para compartir; no se han enviado.
- Los CSV/Parquet de UCDP y CSV políticos se guardan en subdirectorios nuevos de `Datos/processed/diagnostics/`. No son nuevos insumos causales aprobados.
- Las firmas y validación final se registran separadamente. Las pruebas correctas certifican cálculos, no supuestos causales.

## Fuentes primarias y documentación

- [UCDP GED Codebook 26.1](https://ucdp.uu.se/downloads/ged/ged261.pdf).
- [Lee, JDE 2026, DOI10.1016/j.jdeveco.2026.103817](https://doi.org/10.1016/j.jdeveco.2026.103817).
- [Versión actual del autor, 20/04/2026](https://seunghunlee918.github.io/research/Mexico_Mayors.pdf).
- [Votar entre Balas](https://votarentrebalas.datacivica.org/) y diccionario/metodología incluidos en la carpeta cruda suministrada.
- [Fechas MPSA](https://www.mpsanet.org/conference/important-dates-and-deadlines/) y [requisitos](https://www.mpsanet.org/conference/submission-guidelines/).

Las referencias nuevas se documentan aquí sin modificar la bibliografía ni el manuscrito previos. La falta de un salto causal establecido sigue siendo un resultado del estado de identificación, no evidencia de que el programa tuvo efecto cero.
"""
    target = ROOT / "Datos/metadata/coauthor_data_review_2026_10_26.md"
    target.write_text(memo, encoding="utf-8")
    (O / "review_evidence.json").write_text(json.dumps({
        "ucdp": u, "political": p, "geographic_retention_periods": coverage_rows,
        "graph_labels_matching": mean_match, "graph_labels_total": len(mean_rows)},
        ensure_ascii=False, indent=2), encoding="utf-8")
    print("Generated coauthor review memo and evidence summary.")


if __name__ == "__main__":
    main()
