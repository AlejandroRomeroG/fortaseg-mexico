"""Build and execute the descriptive coauthor audit notebook.

Run with tmp/coauthor_2026_10_26/notebook_venv/bin/python from the project.
Only this notebook, its HTML preview, logs and notebook_audit outputs are written.
No global kernel is installed; scripts 74, 75 and 76 are never executed here.
"""

from __future__ import annotations

import hashlib
import html
import json
import logging
import os
from pathlib import Path
import re
import sys
import tempfile
from textwrap import dedent

import nbformat
from nbclient import NotebookClient


ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "output/coauthor_2026_10_26"
SCRATCH = ROOT / "tmp/coauthor_2026_10_26"
NOTEBOOK = OUT / "exploration.ipynb"


def build_notebook() -> nbformat.NotebookNode:
    cells = []

    def add(kind: str, source: str) -> None:
        source = dedent(source).strip()
        factory = nbformat.v4.new_markdown_cell if kind == "markdown" else nbformat.v4.new_code_cell
        cell = factory(source)
        cell["id"] = hashlib.sha256((str(len(cells)) + source).encode()).hexdigest()[:12]
        cells.append(cell)

    add("markdown", """
    # FORTASEG: auditoría de los extractos compartidos
    **Cuaderno descriptivo · 26 de octubre de 2026**

    ## Resumen
    El extracto UCDP contiene 25,714 eventos y 149,132 muertes estimadas (`best`).
    El filtro municipal conserva 24,400 eventos y 56,110 muertes; su cobertura cambia
    entre periodos. En Votar entre Balas hay 374 filas con sólo índice y 3,005 registros
    evento-víctima. El filtro literal de la gráfica de alcaldes produce 59 eventos:
    41 asesinatos y 18 atentados. Su historia de asignación es 49 nunca beneficiarios,
    6 asignados en 2020 y 4 beneficiarios anteriores.

    Las celdas siguientes reconstruyen estas cifras desde CSV y detienen la ejecución
    si no concuerdan. Estas diferencias describen medición y composición; no estiman
    efectos del programa ni prueban que el efecto de su retirada sea nulo.
    """)
    add("markdown", """
    ## Contexto y método
    Unidad UCDP: evento identificado por `id`. Unidad inicial Votar entre Balas:
    pareja `id_evento`–`id_victima`; personas y eventos son unidades distintas.
    La historia FORTASEG es un registro por clave municipal del catálogo utilizado.

    ### Supuestos y límites
    - El archivo municipal UCDP exige ADM2 observado y `where_prec` en {1, 2, 3}.
      Un punto puede representar un área; no reasignamos agregados estatales a centroides.
    - Los ceros del filtro significan ausencia de registros que satisfacen ese filtro.
      No certifican ausencia de violencia ni captura periodística constante.
    - La asignación histórica no equivale a ministración, gasto o recursos netos.
      El cruce es por municipio del ataque y no acredita municipio gobernado por la víctima.
    - No se leen nombres de víctimas en las salidas ni se concatenan series de Lee y VEB.
      No se ejecutan modelos, scripts descargados ni scripts 74, 75 o 76.

    Para regenerar desde la raíz del proyecto:
    `tmp/coauthor_2026_10_26/notebook_venv/bin/python Codigo/05_figures_tables/77_coauthor_exploration_notebook.py`
    """)
    add("code", r"""
    from pathlib import Path
    import hashlib
    import json
    import platform
    import pandas as pd
    from IPython.display import Image, display

    candidates = (Path.cwd(), *Path.cwd().parents)
    ROOT = next(p for p in candidates if (p / "Datos/raw/coauthor_2026_10_26/data").is_dir())
    RAW = ROOT / "Datos/raw/coauthor_2026_10_26/data"
    OUT = ROOT / "output/coauthor_2026_10_26"
    AUDIT = OUT / "notebook_audit"
    AUDIT.mkdir(exist_ok=True)
    pd.set_option("display.max_rows", 15)
    pd.set_option("display.max_columns", 7)
    pd.set_option("display.max_colwidth", None)
    checks = []

    def verify(name, condition):
        passed = bool(condition)
        checks.append({"check": name, "passed": passed})
        assert passed, name

    def sha256(path):
        with path.open("rb") as stream:
            return hashlib.file_digest(stream, "sha256").hexdigest()

    display(pd.DataFrame({"Componente": ["Python", "pandas"],
                          "Versión": [platform.python_version(), pd.__version__]}))
    """)
    add("markdown", """
    ## Datos y procedencia
    Se usan los CSV archivados entregados por el coautor y el cruce público ya generado.
    Los nombres de los archivos y sus hashes fijan esta revisión; no se descargan versiones nuevas.
    Las figuras son salidas de `Codigo/05_figures_tables/76_coauthor_data_audit_figures.R`.

    Fuentes externas: [UCDP GED 26.1](https://ucdp.uu.se/downloads/ged/ged261.pdf),
    [Votar entre Balas](https://votarentrebalas.datacivica.org/) y su
    [metodología](https://votar-entre-balas.datacivica.org/homeassets/REPORTEANALITICO-VOTARENTREBALAS2024.pdf).
    Las fuentes de asignación están inventariadas en `output/coauthor_2026_10_26/public_sources.csv`.
    """)
    add("code", r"""
    inputs = {
        "ucdp_all": RAW / "ucdp_mexico_eventos.csv",
        "ucdp_municipal": RAW / "ucdp_mexico_eventos_municipales.csv",
        "veb": RAW / "Datos votar entre balas/political_violence.csv",
        "history": OUT / "fortaseg_municipality_history.csv",
        "ucdp_figure": OUT / "ucdp_geographic_coverage_audit.png",
        "veb_figure": OUT / "political_violence_scope_audit.png",
    }
    verify("all_inputs_present", all(p.is_file() for p in inputs.values()))
    hashes_before = {name: sha256(path) for name, path in inputs.items()}
    manifest = pd.DataFrame([
        {"source": name, "path": str(path.relative_to(ROOT)), "sha256": hashes_before[name]}
        for name, path in inputs.items()
    ])
    display(manifest[["source", "path"]])
    """)
    add("markdown", """
    ## Resultados de auditoría
    ### 1. Reconstruir el filtro municipal UCDP
    Se leen únicamente identificadores, año, estimación de muertes y precisión espacial.
    Se comprueba la identidad de IDs y valores entre el filtro reconstruido y el CSV municipal.
    """)
    add("code", r"""
    ucdp_columns = ["id", "year", "best", "adm_2", "where_prec"]
    all_events = pd.read_csv(inputs["ucdp_all"], usecols=ucdp_columns, dtype={"id": "string"})
    municipal = pd.read_csv(inputs["ucdp_municipal"], usecols=ucdp_columns, dtype={"id": "string"})
    for label, data in [("all", all_events), ("municipal", municipal)]:
        verify(label + "_unique_event_ids", data.id.notna().all() and data.id.is_unique)
        verify(label + "_observed_nonnegative_best", data.best.notna().all() and data.best.ge(0).all())
    municipal_mask = all_events.adm_2.notna() & all_events.where_prec.isin([1, 2, 3])
    reconstructed = all_events.loc[municipal_mask]
    verify("municipal_filter_ids", set(reconstructed.id) == set(municipal.id))
    pd.testing.assert_frame_equal(
        reconstructed.sort_values("id").reset_index(drop=True),
        municipal.sort_values("id").reset_index(drop=True),
    )
    verify("municipal_filter_values", True)
    """)
    add("code", r"""
    omitted = all_events.loc[~municipal_mask]
    ucdp_totals = pd.DataFrame([
        {"Extracto": label, "Eventos": len(data), "Muertes_best": int(data.best.sum())}
        for label, data in [("Completo", all_events), ("Municipal", municipal), ("Omitido", omitted)]
    ])
    verify("ucdp_complete_totals", (len(all_events), int(all_events.best.sum())) == (25714, 149132))
    verify("ucdp_municipal_totals", (len(municipal), int(municipal.best.sum())) == (24400, 56110))
    omitted_death_pct = 100 * omitted.best.sum() / all_events.best.sum()
    display(ucdp_totals)
    print(f"Muertes best omitidas por el filtro: {omitted_death_pct:.2f}%")
    """)
    add("markdown", """
    ### 2. Comparar cobertura entre periodos
    Denominador: muertes `best` del extracto completo dentro de cada periodo.
    Los totales anteriores abarcan todo el archivo; esta tabla compara tres ventanas
    de cinco años. La figura siguiente amplía la trayectoria a 2007–2025.
    """)
    add("code", r"""
    windows = [(2011, 2015), (2016, 2020), (2021, 2025)]
    coverage_rows = []
    for first, last in windows:
        total = all_events.loc[all_events.year.between(first, last), "best"].sum()
        retained = municipal.loc[municipal.year.between(first, last), "best"].sum()
        coverage_rows.append({"Periodo": f"{first}–{last}", "Muertes_completo": int(total),
                              "Muertes_municipal": int(retained), "Muertes_omitidas": int(total-retained),
                              "Porcentaje_retenido": 100 * retained / total})
    coverage = pd.DataFrame(coverage_rows)
    display(coverage.round({"Porcentaje_retenido": 2}))
    """)
    add("markdown", """
    ### Figura 1. Cobertura geográfica UCDP
    Imagen existente del script 76: muertes `best` y porcentaje retenido del mismo
    extracto. El porcentaje no es la fracción de todos los homicidios de México.
    El cambio de cobertura impide atribuir directamente un cambio del total municipal
    a cambios reales de violencia o al retiro de FORTASEG.
    """)
    add("code", r"""
    display(Image(data=inputs["ucdp_figure"].read_bytes(), format="png", width=1050))
    """)
    add("markdown", """
    ### 3. Distinguir filas vacías, víctimas y eventos en VEB
    Se eliminan exclusivamente filas cuyas columnas sustantivas están vacías:
    el índice de exportación y el token de faltante `#N/A` no son eventos.
    Nunca se muestran nombres, notas ni descripciones de las víctimas.
    """)
    add("code", r"""
    raw_veb = pd.read_csv(inputs["veb"], dtype="string", keep_default_na=True, na_values=["#N/A"])
    substantive = [c for c in raw_veb if not c.startswith("Unnamed:")]
    index_only = raw_veb[substantive].isna().all(axis=1)
    veb = raw_veb.loc[~index_only, substantive].copy()
    verify("veb_index_only_rows", int(index_only.sum()) == 374)
    verify("veb_substantive_rows", len(veb) == 3005)
    verify("veb_event_victim_identifiers", veb[["id_evento", "id_victima"]].notna().all().all())
    verify("veb_unique_event_victim_pairs", not veb.duplicated(["id_evento", "id_victima"]).any())
    veb_grain = pd.DataFrame({
        "Unidad": ["Filas exportadas", "Filas sólo índice", "Registros evento-víctima", "IDs de evento", "IDs de víctima"],
        "Cantidad": [len(raw_veb), int(index_only.sum()), len(veb), veb.id_evento.nunique(), veb.id_victima.nunique()],
    })
    display(veb_grain)
    """)
    add("markdown", """
    ### 4. Verificar fechas y años parciales
    La cobertura observada es la del CSV archivado, no la fecha de actualización actual
    del sitio. El comienzo en diciembre de 2017 y el final en julio de 2026 impiden
    tratar ambos años como completos. El rango de fechas tampoco garantiza observación
    uniforme: la metodología describe reconstrucción retrospectiva y monitoreo mensual desde 2022.
    """)
    add("code", r"""
    veb["date"] = pd.to_datetime(veb.fecha, format="%Y-%m-%d", errors="raise")
    veb["year"] = veb.date.dt.year
    first_date, last_date = veb.date.min().date(), veb.date.max().date()
    verify("veb_date_endpoints", (str(first_date), str(last_date)) == ("2017-12-29", "2026-07-29"))
    partial_years = [first_date.year, last_date.year]
    display(pd.DataFrame({"Cobertura": ["Primera fecha", "Última fecha", "Años extremos parciales"],
                          "Valor": [str(first_date), str(last_date), ", ".join(map(str, partial_years))]}))
    """)
    add("markdown", """
    ### 5. Reconstruir el filtro literal de la gráfica de alcaldes
    Filtro exacto: `cat_puesto1 == 'Alcalde(sa)'` y `tipo_evento` en
    {'Asesinato', 'Atentado'}. Esto reproduce una definición publicada; no equipara
    todas las categorías de cargo ni todos los ataques a alcaldes con los criterios de Lee.
    """)
    add("code", r"""
    mayor_mask = veb.cat_puesto1.eq("Alcalde(sa)").fillna(False)
    attack_mask = veb.tipo_evento.isin(["Asesinato", "Atentado"])
    selected = veb.loc[mayor_mask & attack_mask].copy()
    narrow_types = selected.groupby("tipo_evento").agg(
        Registros=("id_evento", "size"), Eventos=("id_evento", "nunique")
    ).reindex(["Asesinato", "Atentado"])
    verify("narrow_mayor_total", len(selected) == 59 and selected.id_evento.nunique() == 59)
    verify("narrow_mayor_split", narrow_types.Eventos.to_dict() == {"Asesinato": 41, "Atentado": 18})
    display(narrow_types.reset_index().rename(columns={"tipo_evento": "Tipo"}))
    """)
    add("markdown", """
    ### 6. Auditar el cruce con historia FORTASEG
    Las claves publicadas se rellenan con ceros a la izquierda. El cruce es muchos-a-uno
    y debe conservar las 3,005 filas sustantivas. Los registros sin municipio y los IDs
    con geografía contradictoria quedan explícitos; no se inventa una ubicación.
    """)
    add("code", r"""
    for column in ["cve_edoINEGI", "cve_munINEGI"]:
        verify(column + "_numeric", veb[column].dropna().str.fullmatch(r"\d+").all())
    veb["cvegeo"] = veb.cve_edoINEGI.str.zfill(2) + veb.cve_munINEGI.str.zfill(3)
    history = pd.read_csv(inputs["history"], dtype={"cvegeo": "string"})
    verify("history_key_unique", history.cvegeo.notna().all() and history.cvegeo.is_unique)
    joined = veb.merge(history[["cvegeo", "recipient_history"]], on="cvegeo", how="left",
                       validate="many_to_one", indicator=True)
    verify("history_join_preserves_rows", len(joined) == len(veb))
    verify("history_observed_keys_match", joined.loc[joined.cvegeo.notna(), "_merge"].eq("both").all())
    event_locations = joined.groupby("id_evento").cvegeo.nunique(dropna=False)
    conflict_ids = set(event_locations[event_locations.gt(1)].index)
    geography = pd.DataFrame({"Diagnóstico": ["Filas antes", "Filas después", "Registros sin municipio", "IDs con municipio contradictorio"],
                              "Cantidad": [len(veb), len(joined), int(joined.cvegeo.isna().sum()), len(conflict_ids)]})
    display(geography)
    """)
    add("code", r"""
    narrow_joined = joined.loc[joined.cat_puesto1.eq("Alcalde(sa)").fillna(False)
                               & joined.tipo_evento.isin(["Asesinato", "Atentado"])]
    verify("narrow_geography_observed", narrow_joined.cvegeo.notna().all())
    verify("narrow_geography_consistent", not narrow_joined.id_evento.isin(conflict_ids).any())
    group_counts = narrow_joined.groupby("recipient_history").id_evento.nunique()
    expected_groups = {"never_assigned_2016_2020": 49, "assigned_2020": 6, "past_only_2016_2019": 4}
    verify("narrow_assignment_history", group_counts.to_dict() == expected_groups)
    history_counts = group_counts.reindex(expected_groups).rename("Eventos").reset_index()
    history_counts["Historia"] = ["Nunca asignado 2016–2020", "Asignado en 2020", "Sólo asignaciones anteriores"]
    display(history_counts[["Historia", "Eventos"]])
    """)
    add("markdown", """
    ### 7. Mostrar la serie con sus años parciales
    Son conteos de registros del filtro, no tasas ni una muestra restringida a beneficiarios.
    Como en este subconjunto cada ID de evento es único, sus 59 filas también son 59 eventos.
    Las celdas con cero indican ningún registro del filtro en el extracto, sin certificar captura completa.
    """)
    add("code", r"""
    annual = selected.groupby(["year", "tipo_evento"]).size().unstack(fill_value=0)
    annual = annual.reindex(index=range(first_date.year, last_date.year + 1),
                            columns=["Asesinato", "Atentado"], fill_value=0)
    annual["Total"] = annual.sum(axis=1)
    annual["Año_parcial"] = annual.index.isin(partial_years)
    annual.index.name = "Año"
    verify("annual_narrow_reconciliation", int(annual.Total.sum()) == len(selected))
    display(annual.reset_index())
    """)
    add("markdown", """
    ### Figura 2. Alcance e historia de asignación de los ataques
    Imagen existente del script 76. Panel superior: asesinatos y atentados registrados;
    panel inferior: los mismos 59 eventos por historia de asignación. Son conteos nacionales,
    con años extremos parciales; no deben interpretarse como efecto de FORTASEG.
    """)
    add("code", r"""
    display(Image(data=inputs["veb_figure"].read_bytes(), format="png", width=1050))
    """)
    add("markdown", """
    ## Validación y resultados guardados
    Las comprobaciones siguientes preservan los bytes de todas las entradas y guardan
    únicamente agregados sin nombres ni IDs de víctimas en `notebook_audit/`.
    Los scripts originales y sus resultados permanecen intactos.
    """)
    add("code", r"""
    verify("source_bytes_preserved", hashes_before == {name: sha256(path) for name, path in inputs.items()})
    results = {"ucdp_totals": ucdp_totals, "coverage_period": coverage,
               "veb_grain": veb_grain, "veb_geography": geography,
               "mayor_history": history_counts[["Historia", "Eventos"]],
               "mayor_annual": annual.reset_index(), "input_manifest": manifest,
               "validation_checks": pd.DataFrame(checks)}
    for name, table in results.items():
        table.to_csv(AUDIT / f"{name}.csv", index=False)
    summary = {"ucdp_complete_events": len(all_events), "ucdp_complete_best": int(all_events.best.sum()),
               "ucdp_municipal_events": len(municipal), "ucdp_municipal_best": int(municipal.best.sum()),
               "veb_index_only_rows": int(index_only.sum()), "veb_event_victim_rows": len(veb),
               "narrow_events": len(selected), "narrow_history": {k: int(v) for k, v in group_counts.items()},
               "veb_first_date": str(first_date), "veb_last_date": str(last_date),
               "passed": sum(c["passed"] for c in checks), "checks": len(checks)}
    (AUDIT / "summary.json").write_text(json.dumps(summary, ensure_ascii=False, indent=2) + "\n")
    print(f"{summary['passed']}/{summary['checks']} comprobaciones aprobadas. Entradas sin cambios.")
    print("Resultados agregados guardados en output/coauthor_2026_10_26/notebook_audit/")
    """)
    add("markdown", """
    ## Lectura e implicaciones
    - La pérdida de muertes al filtrar geografía es mucho mayor que la pérdida de eventos;
      la fracción retenida cambia entre periodos. Hay que separar observabilidad y violencia.
    - La serie de 59 ataques de VEB es nacional: 49 ocurren fuera del padrón histórico
      2016–2020. Sus tendencias no describen por sí solas a los municipios expuestos al retiro.
    - Los años parciales y el cambio de proceso de captura requieren tratamiento explícito.
      El notebook no completa periodos ni rellena violencia no observada.
    - La identificación del retiro de 2021 sigue siendo un problema separado. Estos
      cruces no establecen efectos causales, compensación fiscal ni ausencia de efecto.
    """)
    notebook = nbformat.v4.new_notebook(cells=cells)
    notebook.metadata["kernelspec"] = {"display_name": "Python 3 (FORTASEG audit environment)",
                                        "language": "python", "name": "python3"}
    notebook.metadata["language_info"] = {"name": "python", "version": sys.version.split()[0]}
    return notebook


def inline_markdown(text: str) -> str:
    text = html.escape(text)
    text = re.sub(r"\[([^\]]+)\]\((https?://[^)]+)\)", r'<a href="\2">\1</a>', text)
    text = re.sub(r"`([^`]+)`", r"<code>\1</code>", text)
    return re.sub(r"\*\*([^*]+)\*\*", r"<strong>\1</strong>", text)


def render_preview(notebook: nbformat.NotebookNode) -> str:
    """Small standalone HTML preview of these known Markdown/table/image outputs."""
    chunks = []
    for cell in notebook.cells:
        if cell.cell_type == "markdown":
            paragraphs = []
            source = re.sub(r"\n(?=#{1,6} )", "\n\n", cell.source)
            source = re.sub(r"(?m)^(#{1,6} .+)\n(?!\n)", r"\1\n\n", source)
            for block in source.split("\n\n"):
                block = block.strip()
                if not block:
                    continue
                if block.startswith("#"):
                    first, _, rest = block.partition("\n")
                    depth = min(len(first) - len(first.lstrip("#")), 4)
                    paragraphs.append(f"<h{depth}>{inline_markdown(first.lstrip('# ').strip())}</h{depth}>")
                    if rest:
                        paragraphs.append(f"<p>{inline_markdown(rest)}</p>")
                elif block.startswith("- "):
                    items = re.split(r"\n- ", block[2:])
                    paragraphs.append("<ul>" + "".join(f"<li>{inline_markdown(t)}</li>" for t in items) + "</ul>")
                else:
                    paragraphs.append(f"<p>{inline_markdown(block)}</p>")
            chunks.append("<section>" + "".join(paragraphs) + "</section>")
            continue
        chunks.append(f"<details><summary>Celda de código {cell.execution_count}</summary><pre>{html.escape(cell.source)}</pre></details>")
        for output in cell.get("outputs", []):
            if output.output_type == "stream":
                chunks.append(f"<pre class='output'>{html.escape(output.text)}</pre>")
            elif output.output_type in {"display_data", "execute_result"}:
                data = output.data
                if "image/png" in data:
                    chunks.append(f"<img alt='Figura de auditoría' src='data:image/png;base64,{data['image/png']}'>")
                elif "text/html" in data:
                    chunks.append("<div class='table-wrap'>" + data["text/html"] + "</div>")
                elif "text/plain" in data:
                    chunks.append(f"<pre class='output'>{html.escape(data['text/plain'])}</pre>")
    css = """
    body{font-family:system-ui,sans-serif;color:#192b3e;background:#f4f6f9;margin:0;line-height:1.55}
    main{max-width:1100px;margin:auto;padding:36px;background:white} h1,h2,h3{line-height:1.25;color:#173c59}
    h2{margin-top:38px;border-bottom:1px solid #d8e1e9;padding-bottom:9px} p,li{max-width:1000px}
    a{color:#165a88} code,pre{font-family:ui-monospace,monospace;font-size:13px}
    pre{white-space:pre-wrap;overflow-wrap:anywhere;background:#f3f5f7;padding:14px;border-radius:6px}
    details{margin:12px 0;color:#456} summary{cursor:pointer} .table-wrap{overflow:auto;margin:15px 0}
    table{border-collapse:collapse;font-size:14px;width:auto;max-width:100%} th,td{padding:8px 12px;border-bottom:1px solid #d8e1e9;text-align:left!important}
    th{background:#eaf0f5} td{overflow-wrap:anywhere} img{display:block;max-width:100%;height:auto;margin:16px 0} .output{color:#173c59}
    """
    return "<!doctype html><html lang='es'><meta charset='utf-8'><title>Auditoría FORTASEG</title><style>" + css + "</style><main>" + "".join(chunks) + "</main></html>"


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    SCRATCH.mkdir(parents=True, exist_ok=True)
    logging.basicConfig(filename=OUT / "exploration_execution.log", filemode="w", level=logging.INFO,
                        format="%(asctime)s %(levelname)s %(message)s")
    notebook = build_notebook()
    nbformat.validate(notebook)
    logging.info("Notebook built and format validated; interpreter=%s", sys.executable)
    previous_path = os.environ.get("JUPYTER_PATH")
    try:
        with tempfile.TemporaryDirectory(prefix="notebook_kernel_", dir=SCRATCH) as temporary:
            kernel_path = Path(temporary) / "kernels/fortaseg-audit"
            kernel_path.mkdir(parents=True)
            spec = {"argv": [sys.executable, "-m", "ipykernel_launcher", "-f", "{connection_file}"],
                    "display_name": "Temporary FORTASEG audit", "language": "python"}
            (kernel_path / "kernel.json").write_text(json.dumps(spec))
            os.environ["JUPYTER_PATH"] = temporary + (os.pathsep + previous_path if previous_path else "")
            client = NotebookClient(notebook, timeout=180, kernel_name="fortaseg-audit", allow_errors=False,
                                    record_timing=False, resources={"metadata": {"path": str(ROOT)}})
            client.create_kernel_manager().transport = "ipc"
            client.execute()
    except Exception:
        nbformat.write(notebook, NOTEBOOK)
        logging.exception("Notebook execution failed; partial notebook saved")
        raise
    finally:
        if previous_path is None:
            os.environ.pop("JUPYTER_PATH", None)
        else:
            os.environ["JUPYTER_PATH"] = previous_path
    nbformat.validate(notebook)
    code_cells = [cell for cell in notebook.cells if cell.cell_type == "code"]
    outputs = [output for cell in code_cells for output in cell.outputs]
    errors = [output for output in outputs if output.output_type == "error"]
    images = [output for output in outputs if "image/png" in output.get("data", {})]
    assert not errors
    assert [cell.execution_count for cell in code_cells] == list(range(1, len(code_cells) + 1))
    assert len(images) == 2
    nbformat.write(notebook, NOTEBOOK)
    (OUT / "exploration_preview.html").write_text(render_preview(notebook), encoding="utf-8")
    validation = {"nbformat_valid": True, "execution_order_valid": True, "code_cells": len(code_cells),
                  "error_outputs": len(errors), "embedded_png_outputs": len(images),
                  "global_kernel_installed": False, "builder": str(Path(__file__).relative_to(ROOT))}
    (OUT / "exploration_validation.json").write_text(json.dumps(validation, indent=2) + "\n")
    logging.info("Successful execution and saved-output checks: %s", validation)
    print(json.dumps(validation, indent=2))
    print(f"Saved {NOTEBOOK.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
