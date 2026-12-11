"""Comparación descriptiva Lee–VEB y panel por fuentes, 2016–2025.

No construye un outcome empalmado ni ejecuta estimaciones. Los vínculos
revisados son un insumo explícito de auditoría; se preservan fechas, cargos
y geografía originales. Ceros = ausencia de registro bajo el filtro.
"""
from pathlib import Path
import hashlib
import importlib.util
import json
import re
import unicodedata
import zipfile

import pandas as pd

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "output/lee_veb_comparacion_2026_10_27"
AUDIT = ROOT / "Datos/processed/diagnostics/lee_veb_comparacion_2026_10_27"
PATHS = {
    "lee": ROOT / "Datos/raw/lee_original_2026_10_27/extracted/data_descriptive/data_descriptive/list_20250213_withtenure.xlsx",
    "veb": ROOT / "Datos/raw/coauthor_2026_10_26/data/Datos votar entre balas/political_violence.csv",
    "fortaseg": ROOT / "output/coauthor_2026_10_26/fortaseg_panel_completo_2016_2020.csv",
    "vinculos_revisados": ROOT / "Datos/metadata/lee_veb_links_2026_10_27.csv",
    "excepciones_cargo": ROOT / "Datos/metadata/veb_role_exceptions_2026_10_27.csv",
    "revision_episodios": ROOT / "Datos/metadata/lee_veb_episode_review_2026_10_27.csv",
    "documentacion": ROOT / "Datos/metadata/lee_veb_comparison_readme_2026_10_27.txt",
    "funciones_lee": ROOT / "Codigo/04_analysis/78_lee_fortaseg_coverage.py",
}
TYPES = ["Asesinato", "Atentado", "Ataque armado"]


def digest(path):
    with path.open("rb") as handle:
        return hashlib.file_digest(handle, "sha256").hexdigest()


def save(frame, filename, directory=OUT):
    frame.to_csv(directory / filename, index=False, encoding="utf-8", na_rep="NA", lineterminator="\n")


def norm(value):
    text = unicodedata.normalize("NFKD", str(value)).encode("ascii", "ignore").decode().lower()
    return re.sub(r"[^a-z0-9]", "", text)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    AUDIT.mkdir(parents=True, exist_ok=True)
    hashes = {k: digest(v) for k, v in PATHS.items()}
    spec = importlib.util.spec_from_file_location("lee_coverage", ROOT / "Codigo/04_analysis/78_lee_fortaseg_coverage.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    full_lee = module.add_code(pd.read_excel(PATHS["lee"], keep_default_na=False))
    full_lee["fila_excel_lee"] = full_lee.index + 2
    lee = module.select_attacks(full_lee)
    lee["fecha_lee"] = pd.to_datetime(lee.ymd, format="%Y%m%d").dt.strftime("%Y-%m-%d")
    assert len(lee) == 154 and not lee.duplicated(["cvegeo", "fecha_lee", "target_name"]).any()
    raw = pd.read_csv(PATHS["veb"], dtype=str, keep_default_na=False).replace({"NA": "", "#N/A": ""})
    raw["fila_csv_veb"] = raw.index + 2
    veb = raw[raw.id_evento.ne("")].copy()
    assert len(veb) == 3005
    assert not veb.duplicated(["id_evento", "id_victima"]).any()
    veb["anio"] = pd.to_datetime(veb.fecha, errors="raise").dt.year
    veb["cvegeo_veb"] = veb.cve_edoINEGI.str.zfill(2) + veb.cve_munINEGI.str.zfill(3)
    veb["filtro_cargo_principal"] = veb.cat_puesto1.eq("Alcalde(sa)")
    veb["filtro_tres_agresiones"] = veb.tipo_evento.isin(TYPES)
    veb["comparador_principal"] = veb.filtro_cargo_principal & veb.filtro_tres_agresiones
    # Este indicador detecta textos explícitos; no valida ocupación efectiva.
    veb["electo_o_suplente_explicito"] = veb[["puesto1", "puesto2", "puesto3"]].agg(" ".join, axis=1).str.contains(r"elect[oa]|suplente", case=False, regex=True)
    fort = pd.read_csv(PATHS["fortaseg"], dtype={"cvegeo": str})
    assert len(fort) == 12390 and not fort.duplicated(["cvegeo", "anio"]).any()
    cat = fort.drop_duplicates("cvegeo")[["cvegeo", "entidad", "municipio"]].copy()
    ever = set(fort.loc[fort.asignacion_mxn_nominales.gt(0), "cvegeo"])
    active = set(fort.loc[fort.anio.eq(2020) & fort.asignacion_mxn_nominales.gt(0), "cvegeo"])
    cat["beneficiario_2016_2020"] = cat.cvegeo.isin(ever).astype(int)
    cat["asignado_2020"] = cat.cvegeo.isin(active).astype(int)

    def group(code):
        return "asignado_2020" if code in active else "asignado_solo_antes_2020" if code in ever else "nunca_asignado_2016_2020"

    cat["historia_fortaseg"] = cat.cvegeo.map(group)
    selected = veb[veb.comparador_principal].copy()
    assert selected.cvegeo_veb.isin(cat.cvegeo).all()
    assert not selected.duplicated("id_evento").any(), "Si hay varios alcaldes por evento, revisar agregación"
    overlap_lee = lee[lee.anio.between(2018, 2021)].copy()
    overlap_veb = selected[selected.anio.between(2018, 2021)].copy()
    decisions = pd.read_csv(PATHS["vinculos_revisados"], dtype={"id_evento_veb": str, "id_victima_veb": str})
    assert not decisions.fila_excel_lee.duplicated().any()
    assert not decisions.duplicated(["id_evento_veb", "id_victima_veb"]).any()
    lc = overlap_lee[["fila_excel_lee", "target_name", "fecha_lee", "cvegeo", "nom_mun", "anio", "resultado"]].rename(columns={"target_name": "nombre_lee", "cvegeo": "cvegeo_lee", "nom_mun": "municipio_lee", "anio": "anio_lee", "resultado": "resultado_lee"})
    vc = veb[["id_evento", "id_victima", "fila_csv_veb", "nom_vic", "fecha", "cvegeo_veb", "municipio", "anio", "tipo_evento", "cat_puesto1", "puesto1", "puesto2", "puesto3", "comparador_principal"]].rename(columns={"id_evento": "id_evento_veb", "id_victima": "id_victima_veb", "nom_vic": "nombre_veb", "fecha": "fecha_veb", "municipio": "municipio_veb", "anio": "anio_veb"})
    links = decisions.merge(lc, on="fila_excel_lee", how="left", validate="one_to_one").merge(vc, on=["id_evento_veb", "id_victima_veb"], how="left", validate="one_to_one")
    assert links.fecha_lee.notna().all() and links.fecha_veb.notna().all()
    assert links.anio_lee.eq(links.anio_veb).all()
    links["dias_diferencia_veb_menos_lee"] = (pd.to_datetime(links.fecha_veb) - pd.to_datetime(links.fecha_lee)).dt.days
    links["mismo_nombre_normalizado"] = links.nombre_lee.map(norm).eq(links.nombre_veb.map(norm)).astype(int)
    links["misma_fecha"] = links.fecha_lee.eq(links.fecha_veb).astype(int)
    links["misma_clave"] = links.cvegeo_lee.eq(links.cvegeo_veb).astype(int)
    links["historia_fortaseg_lee"] = links.cvegeo_lee.map(group)
    links["historia_fortaseg_veb"] = links.cvegeo_veb.map(group)
    save(links.sort_values(["fecha_lee", "fila_excel_lee"]), "correspondencias_revisadas_2018_2021.csv")
    save(lc[~lc.fila_excel_lee.isin(links.fila_excel_lee)], "lee_sin_correspondencia_2018_2021.csv")
    save(vc[vc.id_evento_veb.isin(set(overlap_veb.id_evento) - set(links.id_evento_veb))], "veb_sin_correspondencia_lee_principal_2018_2021.csv")
    # Matriz de tipo: Ataque armado no identifica por sí solo la muerte del alcalde.
    save(links.groupby(["resultado_lee", "tipo_evento", "comparador_principal"]).size().rename("correspondencias").reset_index(), "comparacion_tipos.csv")
    annual = []
    for year in range(2018, 2022):
        l = overlap_lee[overlap_lee.anio.eq(year)]
        v = overlap_veb[overlap_veb.anio.eq(year)]
        m = links[links.anio_lee.eq(year)]
        for scope, ids in [("nacional", set(cat.cvegeo)), ("beneficiarios_2016_2020", ever), ("asignados_2020", active)]:
            ls = l[l.cvegeo.isin(ids)]
            # El denominador VEB conserva su geografía; los vínculos usan la de Lee.
            annual.append({"anio": year, "universo": scope, "lee_ataques": len(ls), "lee_fatales": ls.resultado.eq("fatal").sum(), "lee_no_fatales": ls.resultado.eq("no_fatal").sum(), "veb_comparador_clave_publicada": v.cvegeo_veb.isin(ids).sum(), "correspondencias_todos_roles_con_geografia_lee": m.cvegeo_lee.isin(ids).sum(), "correspondencias_comparador_con_geografia_lee": (m.cvegeo_lee.isin(ids) & m.comparador_principal).sum()})
    save(pd.DataFrame(annual), "comparacion_anual_2018_2021.csv")

    # Serie VEB por clave publicada. No se la denomina municipio gobernado.
    selected["historia_fortaseg_clave_publicada"] = selected.cvegeo_veb.map(group)
    selected["cvegeo_alcaldia_documentada"] = ""
    selected["base_clave_alcaldia"] = "pendiente_revision"
    # Correspondencias documentadas con Lee permiten auditar jurisdicción.
    lee_keys = links.set_index("id_evento_veb").cvegeo_lee
    matched = selected.id_evento.isin(lee_keys.index)
    selected.loc[matched, "cvegeo_alcaldia_documentada"] = selected.loc[matched, "id_evento"].map(lee_keys)
    selected.loc[matched, "base_clave_alcaldia"] = "municipio_representado_segun_lee"
    # Evidencia explícita en puesto1, sin cambiar la clave original del evento.
    # Se guardan en una columna de sensibilidad, nunca como corrección silenciosa.
    explicit_governed = {"2296": ("25008", "Elota"), "2519": ("12079", "José Joaquín de Herrera"), "358": ("16075", "Los Reyes")}
    for event, (code, municipality) in explicit_governed.items():
        assert cat.set_index("cvegeo").loc[code, "municipio"] == municipality
        selected.loc[selected.id_evento.eq(event), "cvegeo_alcaldia_documentada"] = code
        selected.loc[selected.id_evento.eq(event), "base_clave_alcaldia"] = "municipio_explicito_en_puesto1"
    selected["cvegeo_sensibilidad"] = selected.cvegeo_alcaldia_documentada.where(selected.cvegeo_alcaldia_documentada.ne(""), selected.cvegeo_veb)
    selected["historia_fortaseg_sensibilidad"] = selected.cvegeo_sensibilidad.map(group)
    selected["nota_geografia"] = "La clave de sensibilidad conserva la publicada salvo alcaldia documentada; no es armonizacion exhaustiva"
    event_columns = ["fila_csv_veb", "id_evento", "id_victima", "fecha", "anio", "nom_vic", "tipo_evento", "cat_puesto1", "puesto1", "puesto2", "puesto3", "municipio", "cvegeo_veb", "electo_o_suplente_explicito", "historia_fortaseg_clave_publicada", "cvegeo_alcaldia_documentada", "base_clave_alcaldia", "cvegeo_sensibilidad", "historia_fortaseg_sensibilidad", "nota_geografia"]
    post = selected[selected.anio.between(2022, 2025)].copy()
    save(post[event_columns], "veb_extension_eventos_2022_2025.csv")
    save(selected[selected.anio.eq(2026)][event_columns], "veb_2026_parcial_separado.csv")
    save(selected[event_columns], "veb_comparador_auditado.csv", AUDIT)
    save(veb[veb.cat_puesto1.eq("Familiar") & veb[["cat_puesto2", "cat_puesto3"]].eq("Alcalde(sa)").any(axis=1)], "familiares_con_etiqueta_secundaria_alcalde.csv", AUDIT)
    exceptions = pd.read_csv(PATHS["excepciones_cargo"], dtype={"id_evento": str, "id_victima": str})
    assert not exceptions.duplicated(["id_evento", "id_victima"]).any()
    additions = veb.merge(exceptions[exceptions.incluir_revision_cargo.eq(1)], on=["id_evento", "id_victima"], how="inner", validate="one_to_one")
    assert len(additions) == 5 and not additions.comparador_principal.any()
    additions["cvegeo_sensibilidad"] = additions.cvegeo_veb
    additions["base_clave_alcaldia"] = "puesto_municipal_revisado; clave_publicada"
    revised = post[~post.electo_o_suplente_explicito].merge(exceptions, on=["id_evento", "id_victima"], how="left", validate="one_to_one")
    revised = revised[~revised.incluir_revision_cargo.eq(0)].copy()
    revised["licencia_documentada"] = revised.licencia_documentada.fillna(0).astype(int)
    revised["motivo"] = revised.motivo.fillna("Cribado Alcalde(sa) sin electo/suplente explicito; tenencia y episodio no auditados exhaustivamente")
    revised["fuente"] = revised.fuente.fillna("political_violence.csv:puesto1")
    revised = pd.concat([revised, additions], ignore_index=True).sort_values(["fecha", "id_evento"])
    revised["historia_fortaseg_sensibilidad"] = revised.cvegeo_sensibilidad.map(group)
    revised["compatibilidad_lee_validada"] = 0
    revised["nota"] = "Revision parcial del cargo. No valida objetivo directo ni homogeneidad con Lee; conserva fechas y tipo VEB."
    save(exceptions, "excepciones_cargo_documentadas.csv")
    save(revised[["id_evento", "id_victima", "fecha", "anio", "nom_vic", "tipo_evento", "cat_puesto1", "puesto1", "puesto2", "municipio", "cvegeo_veb", "cvegeo_sensibilidad", "historia_fortaseg_sensibilidad", "licencia_documentada", "motivo", "fuente", "compatibilidad_lee_validada", "nota"]], "veb_extension_revision_cargo_2022_2025.csv")
    episode_review = pd.read_csv(PATHS["revision_episodios"], dtype=str, keep_default_na=False)
    assert not episode_review.id_evento.duplicated().any()
    save(episode_review, "revision_episodios_documentada.csv")
    beneficiaries = revised[revised.cvegeo_sensibilidad.isin(ever)].merge(episode_review, on="id_evento", how="left", validate="one_to_one")
    assert beneficiaries.valoracion.notna().all()
    save(beneficiaries[["id_evento", "id_victima", "nom_vic", "fecha", "tipo_evento", "cvegeo_veb", "cvegeo_sensibilidad", "historia_fortaseg_sensibilidad", "fecha_respaldada", "tema", "valoracion", "fuente_1", "fuente_2"]], "veb_candidatos_beneficiarios_2022_2025.csv")
    # Registrar también candidatos descubiertos por texto sin incluir familiares
    # o colaboradores por una referencia secundaria al cargo de otra persona.
    mentions = veb[["puesto1", "puesto2", "puesto3"]].apply(lambda col: col.str.strip().str.match(r"(?i)(alcald|president[ea] municipal)")).any(axis=1)
    save(veb[veb.anio.between(2022, 2025) & veb.filtro_tres_agresiones & mentions & ~veb.filtro_cargo_principal], "cargos_fuera_categoria_principal.csv", AUDIT)
    rows = []
    for year in range(2022, 2026):
        for screen in ["cargo_principal", "sin_electo_suplente_explicito", "revision_cargo_incluye_licencia", "revision_cargo_sin_licencia_documentada"]:
            sub = revised[revised.anio.eq(year)] if screen.startswith("revision") else post[post.anio.eq(year)]
            if screen == "sin_electo_suplente_explicito":
                sub = sub[~sub.electo_o_suplente_explicito]
            if screen == "revision_cargo_sin_licencia_documentada":
                sub = sub[sub.licencia_documentada.eq(0)]
            for geo in ["cvegeo_veb", "cvegeo_sensibilidad"]:
                for label, ids in [("nacional", set(cat.cvegeo)), ("beneficiarios_2016_2020", ever), ("asignados_2020", active), ("asignados_solo_antes_2020", ever - active), ("nunca_asignados", set(cat.cvegeo) - ever)]:
                    s = sub[sub[geo].isin(ids)]
                    rows.append({"anio": year, "filtro": screen, "geografia": geo, "universo": label, "eventos": s.id_evento.nunique(), "municipios_con_evento": s[geo].nunique(), "asesinatos_etiqueta_veb": s.tipo_evento.eq("Asesinato").sum(), "atentados_etiqueta_veb": s.tipo_evento.eq("Atentado").sum(), "ataques_armados_etiqueta_veb": s.tipo_evento.eq("Ataque armado").sum()})
    save(pd.DataFrame(rows), "cobertura_extension_anual.csv")

    panel = cat.merge(pd.DataFrame({"anio": range(2016, 2026)}), how="cross")
    panel = panel.merge(fort[["cvegeo", "anio", "asignacion_mxn_nominales"]], on=["cvegeo", "anio"], how="left", validate="one_to_one")
    panel["lee_ventana_disponible"] = panel.anio.le(2021).astype(int)
    panel["veb_ventana_completa_disponible"] = panel.anio.ge(2018).astype(int)
    panel["veb_revision_cargo_post2021_disponible"] = panel.anio.ge(2022).astype(int)
    panel["regimen_captura_veb"] = panel.anio.map(lambda y: "fuera_ventana" if y < 2018 else "retrospectivo" if y <= 2021 else "mensual_twitter" if y == 2022 else "transicion_a_google_news_marzo" if y == 2023 else "mensual_google_news")
    counts = {
        "lee_ataques": (lee, "cvegeo", "lee_ventana_disponible"),
        "lee_fatales": (lee[lee.resultado.eq("fatal")], "cvegeo", "lee_ventana_disponible"),
        "lee_no_fatales": (lee[lee.resultado.eq("no_fatal")], "cvegeo", "lee_ventana_disponible"),
        "veb_agresiones_clave_publicada": (selected, "cvegeo_veb", "veb_ventana_completa_disponible"),
        "veb_sin_electo_suplente_clave_publicada": (selected[~selected.electo_o_suplente_explicito], "cvegeo_veb", "veb_ventana_completa_disponible"),
        "veb_sin_electo_suplente_geo_sensibilidad": (selected[~selected.electo_o_suplente_explicito], "cvegeo_sensibilidad", "veb_ventana_completa_disponible"),
        "veb_revision_cargo_post2021": (revised, "cvegeo_sensibilidad", "veb_revision_cargo_post2021_disponible"),
        "veb_revision_cargo_sin_licencia_post2021": (revised[revised.licencia_documentada.eq(0)], "cvegeo_sensibilidad", "veb_revision_cargo_post2021_disponible"),
    }
    for col, (events, geo, availability) in counts.items():
        count = events.groupby([geo, "anio"]).size().rename(col).reset_index().rename(columns={geo: "cvegeo"})
        panel = panel.merge(count, on=["cvegeo", "anio"], how="left", validate="one_to_one")
        panel[col] = panel[col].fillna(0).astype("Int64").where(panel[availability].eq(1))
    panel = panel.sort_values(["cvegeo", "anio"])
    save(panel, "fortaseg_lee_veb_panel_completo_2016_2025.csv")
    save(panel[panel.beneficiario_2016_2020.eq(1)], "fortaseg_lee_veb_panel_beneficiarios_2016_2025.csv")
    definitions = {
        "cvegeo": "Clave municipal de cinco digitos. Leer como texto; catalogo fijo del panel FORTASEG, no equivalencia historica de fronteras.",
        "entidad": "Nombre de entidad en catalogo FORTASEG.", "municipio": "Nombre de municipio en catalogo FORTASEG.",
        "beneficiario_2016_2020": "1 si tuvo asignacion positiva al menos un ano 2016–2020; 370 unidades.",
        "asignado_2020": "1 si tuvo asignacion positiva en 2020; 286 unidades.",
        "historia_fortaseg": "Asignado 2020 / asignado solo antes de 2020 / nunca asignado 2016–2020.",
        "anio": "Ano calendario. Panel balanceado 2016–2025; 2026 se entrega aparte.",
        "asignacion_mxn_nominales": "Asignacion original 2016–2020 en pesos nominales; NA 2021–2025 porque el insumo acaba en 2020. No gasto ejercido.",
        "lee_ventana_disponible": "1 para 2016–2021; 0 despues. Disponibilidad temporal de la lista, no prueba de exhaustividad.",
        "veb_ventana_completa_disponible": "1 para 2018–2025; 0 antes. No se usa 2017 parcial. No prueba de exhaustividad.",
        "veb_revision_cargo_post2021_disponible": "1 para 2022–2025; excepciones de cargo revisadas solo en esta ventana. No equivale a validar todos los cargos.",
        "regimen_captura_veb": "Proceso documentado por VEB; 2018–2021 retrospectivo, mensual desde 2022, cambio de buscador en marzo 2023.",
        "lee_ataques": "Ataques a alcaldes target_type1 segun lista Lee original. Municipio representado. Suma fatales y no fatales.",
        "lee_fatales": "Resultado fatal para el alcalde segun Lee.",
        "lee_no_fatales": "Intentos fallidos segun Lee; no todas las amenazas o secuestros.",
        "veb_agresiones_clave_publicada": "Eventos con cat_puesto1 Alcalde(sa), tipo Asesinato/Atentado/Ataque armado. Clave de ocurrencia publicada; incluye electos/suplentes etiquetados.",
        "veb_sin_electo_suplente_clave_publicada": "Filtro anterior excluyendo texto electo/electa/suplente en puestos. Cribado, no tenencia validada ni validacion de objetivo directo.",
        "veb_sin_electo_suplente_geo_sensibilidad": "Mismo cribado; sustituye clave solo cuando municipio representado viene de vinculo Lee o se explicita en puesto1. Resto conserva clave publicada. Armonizacion incompleta.",
        "veb_revision_cargo_post2021": "Revision parcial del cargo desde 2022: agrega 5 registros fuera de cat1Alcalde y excluye Coxquihui electo. Admite 3 registros con licencia. Geografia de sensibilidad. No valida ataques personales comparables con Lee.",
        "veb_revision_cargo_sin_licencia_post2021": "Revision anterior excluyendo 3 registros con licencia documentada. No prueba ejercicio efectivo en todos los casos restantes.",
    }
    assert set(definitions) == set(panel.columns)
    save(pd.DataFrame([{"variable": c, "descripcion": definitions[c]} for c in panel.columns]), "diccionario_panel.csv")

    assert len(panel) == 24780 and not panel.duplicated(["cvegeo", "anio"]).any()
    assert len(panel[panel.beneficiario_2016_2020.eq(1)]) == 3700
    assert panel.loc[panel.anio.gt(2021), ["lee_ataques", "lee_fatales", "lee_no_fatales"]].isna().all().all()
    assert panel.loc[panel.anio.lt(2018), list(counts)[3:]].isna().all().all()
    assert panel.loc[panel.anio.ge(2021), "asignacion_mxn_nominales"].isna().all()
    assert len(links) == 22 and links.comparador_principal.sum() == 20
    assert len(overlap_lee) == 46 and len(overlap_veb) == 28
    assert links.resultado_lee.value_counts().to_dict() == {"fatal": 17, "no_fatal": 5}
    assert len(post) == 51 and (~post.electo_o_suplente_explicito).sum() == 47
    assert len(revised) == 51 and revised.licencia_documentada.sum() == 3
    assert not revised.duplicated("id_evento").any()
    assert revised.cvegeo_sensibilidad.isin(ever).sum() == 9
    assert panel.loc[panel.anio.lt(2022), ["veb_revision_cargo_post2021", "veb_revision_cargo_sin_licencia_post2021"]].isna().all().all()
    assert len(links[links.misma_fecha.eq(1) & links.misma_clave.eq(1)]) == 13
    for col, (events, geo, availability) in counts.items():
        lower = 2016 if availability.startswith("lee") else 2022 if "post2021" in availability else 2018
        upper = 2021 if availability.startswith("lee") else 2025
        assert panel[col].sum() == len(events[events.anio.between(lower, upper)])
    assert hashes == {k: digest(v) for k, v in PATHS.items()}
    checks = {"inputs_sha256": hashes, "script_sha256": digest(Path(__file__)), "lee_overlap": len(overlap_lee), "veb_overlap_comparador": len(overlap_veb), "correspondencias_comparador": int(links.comparador_principal.sum()), "correspondencias_todos_roles": len(links), "lee_no_vinculados": len(overlap_lee) - len(links), "post_2022_2025_cargo_principal": len(post), "post_sin_electo_suplente_explicito": int((~post.electo_o_suplente_explicito).sum()), "post_revision_parcial_cargo": len(revised), "post_revision_sin_licencia_documentada": int(revised.licencia_documentada.eq(0).sum()), "post_revision_beneficiarios": len(beneficiaries), "post_revision_asignados_2020": int(beneficiaries.cvegeo_sensibilidad.isin(active).sum()), "panel_rows": len(panel), "panel_beneficiarios_rows": 3700, "veb_ultima_fecha_en_extracto": veb.fecha.max(), "raw_sin_cambios": True, "validaciones": "llaves unicas, cardinalidad 1:1, ventanas NA, sumas de eventos y hashes correctos"}
    (AUDIT / "validacion.json").write_text(json.dumps(checks, indent=2, ensure_ascii=False) + "\n")
    (OUT / "validacion.json").write_text(json.dumps(checks, indent=2, ensure_ascii=False) + "\n")
    (OUT / "LEEME.txt").write_text(PATHS["documentacion"].read_text())
    # ZIP determinista: solo entregables identificados y fuentes del procedimiento.
    archive_path = OUT / "fortaseg_lee_veb_comparacion.zip"
    members = [(p, p.name) for p in sorted(OUT.glob("*.csv"))]
    members += [(OUT / "LEEME.txt", "LEEME.txt"), (OUT / "validacion.json", "validacion.json")]
    members += [(Path(__file__), "codigo/87_lee_veb_overlap_extension.py"), (PATHS["funciones_lee"], "codigo/78_lee_fortaseg_coverage.py")]
    members += [(PATHS[key], "metadata/" + PATHS[key].name) for key in ["vinculos_revisados", "excepciones_cargo", "revision_episodios", "documentacion"]]
    with zipfile.ZipFile(archive_path, "w", compression=zipfile.ZIP_DEFLATED) as archive:
        for path, name in members:
            info = zipfile.ZipInfo(name, date_time=(2026, 10, 27, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            archive.writestr(info, path.read_bytes())
    with zipfile.ZipFile(archive_path) as archive:
        assert archive.testzip() is None
    print(json.dumps(checks, indent=2, ensure_ascii=False))


if __name__ == "__main__":
    main()
