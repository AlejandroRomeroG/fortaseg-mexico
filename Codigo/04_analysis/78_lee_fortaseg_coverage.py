"""Cruce descriptivo de Lee (Dataverse v1.0) con asignaciones FORTASEG.

Ejecutar desde cualquier directorio con Python, pandas y openpyxl.
No ejecuta código de terceros ni modifica insumos. Cero significa ausencia
de registro en la lista, no ausencia verificada de violencia.
"""
from pathlib import Path
import hashlib
import json
import re
import unicodedata
import zipfile

import pandas as pd


ROOT = Path(__file__).resolve().parents[2]
RAW = ROOT / "Datos/raw/lee_original_2026_10_27"
DESCRIPTIVE = RAW / "extracted/data_descriptive/data_descriptive"
REGRESSION = RAW / "extracted/data_regression/data_regression"
OUT = ROOT / "output/lee_fortaseg_2026_10_27"
AUDIT = ROOT / "Datos/processed/diagnostics/lee_fortaseg_2026_10_27"
PATHS = {
    "lista_original": DESCRIPTIVE / "list_20250213_withtenure.xlsx",
    "lista_stata": DESCRIPTIVE / "list_20250213_withtenure.dta",
    "lista_ampliada": DESCRIPTIVE / "list_20250213_withtenure_morecases.xlsx",
    "main_data": REGRESSION / "main_data.dta",
    "fortaseg": ROOT / "output/coauthor_2026_10_26/fortaseg_panel_completo_2016_2020.csv",
}


def digest(path):
    return hashlib.file_digest(path.open("rb"), "sha256").hexdigest()


def normalize_name(value):
    value = unicodedata.normalize("NFKD", str(value)).encode("ascii", "ignore").decode()
    return re.sub(r"[^a-z0-9]", "", value.lower())


def add_code(frame):
    frame = frame.copy()
    for column in ("ymd", "target_name"):
        frame[column] = frame[column].astype(str).str.strip()
    frame["cvegeo"] = (frame.id_state.astype(int).astype(str).str.zfill(2)
                       + frame.id_municipality.astype(int).astype(str).str.zfill(3))
    assert frame.cvegeo.str.fullmatch(r"\d{5}").all()
    return frame


def select_attacks(frame):
    # Categorías 1 y 2 de main_fig1.do. En esta versión no hay secuestros
    # o amenazas fatales a alcaldes en funciones que deban sumarse.
    fatal = frame.target_type.eq(1) & frame.attack_type.isin([1, 3, 4]) & frame.attack_success.eq(1)
    failed = frame.target_type.eq(1) & frame.attack_type.eq(2) & frame.attack_success.eq(0)
    assert not (fatal & frame.attack_type.ne(1)).any()
    out = frame.loc[fatal | failed].copy()
    out["resultado"] = out.attack_success.map({1: "fatal", 0: "no_fatal"})
    return out


def count_cells(events, column):
    return events.groupby(["cvegeo", "anio"]).size().rename(column).reset_index()


def save_csv(frame, path):
    frame.to_csv(path, index=False, encoding="utf-8", na_rep="NA", lineterminator="\n")


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    AUDIT.mkdir(parents=True, exist_ok=True)
    hashes = {name: digest(path) for name, path in PATHS.items()}
    source = add_code(pd.read_excel(PATHS["lista_original"], keep_default_na=False))
    source["fila_excel_lee"] = source.index + 2
    stata = add_code(pd.read_stata(PATHS["lista_stata"], convert_categoricals=False))
    extended = add_code(pd.read_excel(PATHS["lista_ampliada"], keep_default_na=False))
    extended["fila_excel_lee_ampliada"] = extended.index + 2
    identity = ["cvegeo", "anio", "ymd", "target_name"]
    core = identity + ["target_type", "attack_type", "attack_success"]
    pd.testing.assert_frame_equal(source[core], stata[core], check_dtype=False)
    assert (stata.cvegeo == stata.id_statemuni.astype(int).astype(str).str.zfill(5)).all()
    assert not source.duplicated(core).any()
    assert source.anio.between(2002, 2021).all()
    attacks = select_attacks(source)
    attacks_extended = select_attacks(extended)
    assert not attacks.duplicated(identity).any()
    event_dates = pd.to_datetime(attacks.ymd, format="%Y%m%d", errors="raise")
    assert (event_dates.dt.year == attacks.anio).all()
    attacks["fecha"] = event_dates.dt.strftime("%Y-%m-%d")
    original_keys = set(map(tuple, source[core].to_numpy()))
    extended_keys = set(map(tuple, extended[core].to_numpy()))
    assert original_keys <= extended_keys

    fort = pd.read_csv(PATHS["fortaseg"], dtype={"cvegeo": str})
    assert not fort.duplicated(["cvegeo", "anio"]).any()
    assert len(fort) == fort.cvegeo.nunique() * 5 == 12390
    assert set(fort.anio) == set(range(2016, 2021))
    assert fort.asignacion_mxn_nominales.notna().all()
    assert fort.asignacion_mxn_nominales.ge(0).all()
    catalogue = fort.drop_duplicates("cvegeo")[["cvegeo", "entidad", "municipio"]].copy()
    ids = set(catalogue.cvegeo)
    ever = set(fort.loc[fort.asignacion_mxn_nominales.gt(0), "cvegeo"])
    active = set(fort.loc[fort.anio.eq(2020) & fort.asignacion_mxn_nominales.gt(0), "cvegeo"])
    assert len(ever) == 370 and len(active) == 286
    groups = {"catalogo_completo": ids, "beneficiarios_2016_2020": ever,
              "asignados_2020": active, "beneficiarios_anteriores": ever - active,
              "nunca_asignados_2016_2020": ids - ever}
    catalogue["beneficiario_2016_2020"] = catalogue.cvegeo.isin(ever).astype(int)
    catalogue["asignado_2020"] = catalogue.cvegeo.isin(active).astype(int)
    catalogue["grupo_fortaseg"] = catalogue.cvegeo.map(
        lambda x: "asignado_2020" if x in active else
        "beneficiario_anterior" if x in ever else "nunca_asignado_2016_2020")

    cols = ["year", "id_statemuni", "sample", "ymd", "target_name", "target_type",
            "attack_type", "attack_success", "nom_mun", "nom_ent"]
    regression = pd.read_stata(PATHS["main_data"], columns=cols, convert_categoricals=False)
    for column in ("ymd", "target_name"):
        regression[column] = regression[column].astype(str).str.strip()
    regression["cvegeo"] = regression.id_statemuni.astype(int).astype(str).str.zfill(5)
    regression = regression.rename(columns={"year": "anio"})
    assert not regression.duplicated(["cvegeo", "anio"]).any()
    main_attacks = select_attacks(regression)
    # Emparejar eventos antes de comparar clasificación, sin deduplicar ataques
    # distintos que comparten municipio y año.
    main_events = regression.loc[regression.target_type.notna()].copy()
    assert not main_events.duplicated(identity).any()
    comparison = attacks.merge(
        main_events[identity + ["attack_type", "attack_success"]],
        on=identity, how="left", suffixes=("", "_main"),
        indicator="estado_cruce_evento", validate="one_to_one")
    comparison["discrepancia_tipo"] = (
        comparison.estado_cruce_evento.eq("both") &
        comparison.attack_type.ne(comparison.attack_type_main)).astype(int)
    comparison["presente_en_main"] = comparison.estado_cruce_evento.eq("both").astype(int)
    disputed = comparison.loc[comparison.discrepancia_tipo.eq(1)]
    stable_attacks = comparison.loc[comparison.discrepancia_tipo.eq(0)]
    save_csv(comparison, AUDIT / "conciliacion_eventos_lista_main.csv")
    save_csv(source.loc[source.duplicated(identity, keep=False)],
             AUDIT / "registros_misma_persona_fecha_distinto_tipo.csv")
    save_csv(regression.loc[~regression.cvegeo.isin(ids)], AUDIT / "filas_main_fuera_catalogo.csv")
    unmatched = source.loc[~source.cvegeo.isin(ids)]
    save_csv(unmatched, AUDIT / "eventos_sin_clave_en_catalogo.csv")
    assert unmatched.empty
    assert attacks_extended.cvegeo.isin(ids).all()

    names = source.merge(catalogue, on="cvegeo", validate="many_to_one")
    name_diff = names.loc[names.nom_mun.map(normalize_name).ne(names.municipio.map(normalize_name)),
                          ["cvegeo", "nom_ent", "nom_mun", "entidad", "municipio"]].drop_duplicates()
    save_csv(name_diff, AUDIT / "diferencias_nombres_sin_recodificar.csv")

    presence = regression[["cvegeo", "anio", "sample"]].rename(columns={"sample": "lee_sample_original"})
    presence["lee_fila_panel"] = 1
    # Sólo se completan conteos dentro de la ventana documentada 2002–2021.
    # El catálogo actual sirve como denominador fijo, no como geografía histórica.
    grid = catalogue.merge(pd.DataFrame({"anio": range(2002, 2022)}), how="cross")
    assert grid.anio.between(2002, 2021).all()
    count_sources = [
        (attacks, "lee_ataques_registrados"),
        (attacks.loc[attacks.resultado.eq("fatal")], "lee_asesinatos_registrados"),
        (attacks.loc[attacks.resultado.eq("no_fatal")], "lee_atentados_registrados"),
        (stable_attacks, "lee_ataques_sin_discrepancia_tipo"),
        (disputed, "lee_eventos_tipo_discrepante"),
        (attacks_extended, "lee_ataques_lista_ampliada"),
        (main_attacks, "lee_ataques_en_main"),
    ]
    count_columns = []
    for events, column in count_sources:
        grid = grid.merge(count_cells(events, column), on=["cvegeo", "anio"], how="left", validate="one_to_one")
        grid[column] = grid[column].fillna(0).astype(int)
        count_columns.append(column)
    grid = grid.merge(presence, on=["cvegeo", "anio"], how="left", validate="one_to_one")
    grid["lee_fila_panel"] = grid.lee_fila_panel.fillna(0).astype(int)
    grid["lee_sample_original"] = grid.lee_sample_original.astype("Int64")
    grid = grid.sort_values(["cvegeo", "anio"]).reset_index(drop=True)
    assert len(grid) == 2478 * 20
    assert grid.lee_ataques_registrados.sum() == len(attacks)
    assert (grid.lee_ataques_registrados == grid.lee_asesinatos_registrados + grid.lee_atentados_registrados).all()
    assert (grid.lee_ataques_registrados == grid.lee_ataques_sin_discrepancia_tipo + grid.lee_eventos_tipo_discrepante).all()
    save_csv(grid, AUDIT / "lee_catalogo_municipio_anio_2002_2021.csv")

    panel = fort.merge(grid.drop(columns=["entidad", "municipio"]), on=["cvegeo", "anio"], how="left", validate="one_to_one")
    assert len(panel) == len(fort)
    assert panel[count_columns].notna().all().all()
    for year in range(2016, 2021):
        assert panel.loc[panel.anio.eq(year), "asignacion_mxn_nominales"].sum() == fort.loc[fort.anio.eq(year), "asignacion_mxn_nominales"].sum()
    beneficiaries = panel.loc[panel.beneficiario_2016_2020.eq(1)].copy()
    assert len(beneficiaries) == 1850 and beneficiaries.lee_fila_panel.eq(1).all()
    save_csv(panel, OUT / "fortaseg_lee_panel_completo_2016_2020.csv")
    save_csv(beneficiaries, OUT / "fortaseg_lee_panel_beneficiarios_2016_2020.csv")
    save_csv(grid.loc[grid.anio.eq(2021)], OUT / "lee_2021_por_historia_fortaseg.csv")

    event_export = comparison.merge(catalogue, on="cvegeo", validate="many_to_one")
    event_export = event_export.merge(fort[["cvegeo", "anio", "asignacion_mxn_nominales"]], on=["cvegeo", "anio"], how="left", validate="many_to_one")
    event_export["attack_type_main"] = event_export.attack_type_main.astype("Int64")
    event_export["asignacion_mxn_nominales"] = event_export.asignacion_mxn_nominales.astype("Int64")
    event_cols = ["fila_excel_lee", "cvegeo", "entidad", "municipio", "anio", "fecha", "resultado",
                  "attack_type", "attack_type_main", "discrepancia_tipo", "grupo_fortaseg", "asignacion_mxn_nominales"]
    save_csv(event_export[event_cols].sort_values(["anio", "cvegeo", "fecha"]), OUT / "lee_ataques_lista_original_2002_2021.csv")
    relevant = event_export.loc[event_export.beneficiario_2016_2020.eq(1) & event_export.anio.between(2016, 2020)]
    save_csv(relevant[event_cols].sort_values(["anio", "cvegeo"]), OUT / "lee_ataques_municipios_fortaseg_2016_2020.csv")

    summary = []
    for label, codes in groups.items():
        for start, end in [(2002, 2021), (2016, 2020), (2021, 2021)]:
            cells = grid.loc[grid.cvegeo.isin(codes) & grid.anio.between(start, end)]
            positive = cells.loc[cells.lee_ataques_registrados.gt(0)]
            summary.append({"grupo": label, "inicio": start, "fin": end,
                            "municipios_denominador": len(codes), "celdas_denominador": len(cells),
                            "celdas_con_fila_main": int(cells.lee_fila_panel.sum()),
                            "municipios_con_ataques": positive.cvegeo.nunique(),
                            "celdas_con_ataques": len(positive),
                            "porcentaje_municipios_con_ataques": 100 * positive.cvegeo.nunique() / len(codes),
                            "porcentaje_celdas_con_ataques": 100 * len(positive) / len(cells),
                            **{column: int(cells[column].sum()) for column in count_columns}})
    summary = pd.DataFrame(summary)
    save_csv(summary, OUT / "resumen_cobertura.csv")
    annual = []
    for label, codes in groups.items():
        for year in range(2016, 2022):
            cells = grid.loc[grid.cvegeo.isin(codes) & grid.anio.eq(year)]
            annual.append({"grupo": label, "anio": year, "municipios_denominador": len(codes),
                           "municipios_con_ataques": int(cells.lee_ataques_registrados.gt(0).sum()),
                           "municipios_con_fila_main": int(cells.lee_fila_panel.sum()),
                           **{column: int(cells[column].sum()) for column in count_columns}})
    save_csv(pd.DataFrame(annual), OUT / "cobertura_anual.csv")

    dictionary = {
        "cvegeo": "Clave INEGI de cinco caracteres. Importar como texto para conservar ceros iniciales.",
        "entidad": "Nombre en el catálogo del panel FORTASEG.",
        "municipio": "Nombre en el catálogo del panel FORTASEG.",
        "anio": "Año calendario. Las asignaciones proceden exclusivamente del panel 2016–2020.",
        "asignacion_mxn_nominales": "Asignación FORTASEG en pesos nominales. En 2016 suma componentes principal y complementario. Cero: sin asignación en el padrón integrado. NA en eventos fuera de 2016–2020: no hay dato de asignación en este insumo.",
        "beneficiario_2016_2020": "1 si tuvo asignación positiva al menos un año de 2016–2020.",
        "asignado_2020": "1 si tuvo asignación positiva en 2020.",
        "grupo_fortaseg": "asignado_2020; beneficiario_anterior (2016–2019, pero no 2020); nunca_asignado_2016_2020.",
        "lee_ataques_registrados": "Registros de ataques fatales y atentados no fatales a alcaldes en funciones, lista descriptiva principal. Incluye Acayucan 2020 con conflicto de clasificación.",
        "lee_asesinatos_registrados": "Registros fatales de la definición principal.",
        "lee_atentados_registrados": "Registros no fatales de la definición principal.",
        "lee_ataques_sin_discrepancia_tipo": "Sensibilidad: excluye el evento cuya clasificación contradice main_data. No constituye una corrección del original.",
        "lee_eventos_tipo_discrepante": "Número de ataques con attack_type distinto al retenido en main_data. Acayucan 2020 aparece dos veces en la lista (tipos 2 y 3); main_data conserva tipo 3.",
        "lee_ataques_lista_ampliada": "Misma regla aplicada a _morecases.xlsx. Incluye casos adicionales de intención incierta, según README del autor. Definición distinta.",
        "lee_ataques_en_main": "Conteo utilizando target_type/attack_type/attack_success de main_data. Puede perder ataques repetidos dentro de una celda y cambiar tipos.",
        "lee_fila_panel": "1 si la clave municipio-año tiene una fila en main_data. No certifica observación completa de covariables ni exhaustividad del registro de violencia.",
        "lee_sample_original": "Bandera sample del archivo original, sin aplicar filtros posteriores de las regresiones; NA si falta bandera o fila. No se usa para delimitar el cruce.",
    }
    assert set(panel.columns) == set(dictionary)
    save_csv(pd.DataFrame([{"variable": k, "definicion": v} for k, v in dictionary.items()]), OUT / "diccionario.csv")
    validation = {
        "fuente": "https://doi.org/10.7910/DVN/HD2ZFS", "version": "1.0", "publicada": "2026-06-09",
        "fecha_descarga": "2026-10-27", "licencia": "CC0 1.0",
        "archivos_sha256": hashes, "filas_lista_original": len(source),
        "ataques_originales": len(attacks), "municipios_con_ataques_originales": attacks.cvegeo.nunique(),
        "ataques_main": len(main_attacks), "ataques_lista_ampliada": len(attacks_extended),
        "eventos_principales_sin_clave": len(unmatched),
        "eventos_discrepantes_tipo": disputed[identity + ["attack_type", "attack_type_main"]].to_dict("records"),
        "ataques_no_retenidos_como_evento_en_main": comparison.loc[comparison.presente_en_main.eq(0), identity].to_dict("records"),
        "filas_panel_completo": len(panel), "filas_panel_beneficiarios": len(beneficiaries),
        "comprobaciones": ["XLSX y DTA coinciden en claves, fechas, nombres y clasificación",
                           "Llaves municipio-año únicas en FORTASEG, main_data y exportaciones",
                           "Fechas de los ataques principales válidas y consistentes con año",
                           "Todos los registros descriptivos principales y ampliados cruzan por clave exacta",
                           "Totales anuales de asignación conservados sin multiplicar filas",
                           "Conteos municipales concilian con lista de ataques y sus componentes",
                           "No se ejecutó código de terceros; insumos conservados por SHA256"],
        "limites": ["Cero significa sin registro, no ausencia verificada de violencia",
                    "Fuera de 2002–2021 no se completan eventos con cero",
                    "Catálogo fijo del panel actual, no armonización de límites municipales históricos",
                    "Registros de ataques a alcaldes en funciones; no toda violencia política",
                    "Acayucan 2020 tiene codificación concurrente en la lista (tipos 2 y 3); main_data conserva tipo 3",
                    "Sólo 2021 está disponible después de la desaparición de FORTASEG"],
    }
    assert hashes == {name: digest(path) for name, path in PATHS.items()}
    (AUDIT / "validacion.json").write_text(json.dumps(validation, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    # Archivo ligero para compartir: sólo derivados, diccionario y nota, sin los
    # grandes paneles fiscales originales. El ZIP original permanece en raw.
    with zipfile.ZipFile(OUT / "lee_fortaseg_cruce.zip", "w", compression=zipfile.ZIP_DEFLATED) as archive:
        for path in sorted(OUT.glob("*.csv")):
            archive.write(path, arcname=path.name)
        note = OUT / "LEEME.txt"
        if note.exists():
            archive.write(note, arcname=note.name)
    print(summary.loc[summary.grupo.isin(["beneficiarios_2016_2020", "asignados_2020"])].to_string(index=False))
    print(json.dumps(validation, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
