"""Read-only-source audit of the coauthor's political-violence extracts.

Run from the project root with the bundled Python (pandas/openpyxl).
Outputs are descriptive diagnostics; no causal model or significance search.
Downloaded R files are inspected as text and are never executed.
"""

from __future__ import annotations

import hashlib
import json
from pathlib import Path

import pandas as pd


ROOT = Path(__file__).resolve().parents[2]
RAW = ROOT / "Datos/raw/coauthor_2026_10_26/data"
OUT = ROOT / "Datos/processed/diagnostics/coauthor_political_2026_10_26"
DELIVERY = ROOT / "output/coauthor_2026_10_26"
UCDP = ROOT / "Datos/processed/diagnostics/coauthor_ucdp_2026_10_26"
INPUTS = [
    RAW / "Datos votar entre balas/political_violence.csv",
    RAW / "violencia_alcaldes.xlsx",
    RAW / "violencia_alcaldes_por_anio.xlsx",
    RAW / "Violencia_Alcaldes_VEB.R",
    DELIVERY / "fortaseg_municipality_history.csv",
]


def sha(path: Path) -> str:
    with path.open("rb") as handle:
        return hashlib.file_digest(handle, "sha256").hexdigest()


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    DELIVERY.mkdir(parents=True, exist_ok=True)
    before = {str(p.relative_to(ROOT)): sha(p) for p in INPUTS}
    checks: list[dict] = []

    def check(name: str, passed: bool, detail: str) -> None:
        checks.append({"check": name, "passed": bool(passed), "detail": detail})

    def save(table: pd.DataFrame, name: str) -> None:
        table.to_csv(OUT / f"{name}.csv", index=False)

    # The export uses #N/A in the INEGI columns of otherwise index-only rows.
    # Treat those explicit missing-value tokens as missing, never as observed IDs.
    raw = pd.read_csv(INPUTS[0], dtype="string", keep_default_na=True, na_values=["#N/A"])
    substantive = [c for c in raw if not c.startswith("Unnamed:")]
    structural_blank = raw[substantive].isna().all(axis=1)
    data = raw.loc[~structural_blank, substantive].copy()
    check("blank_rows_are_only_index", structural_blank.sum() == 374,
          "374 rows contain only the export index; no observed event is removed.")
    check("retained_source_rows", len(data) == 3005, "3,005 nonempty victim-event records.")
    check("victim_event_key", not data.duplicated(["id_evento", "id_victima"]).any(),
          "Victim-event pair is unique; victim IDs may recur across attacks.")
    check("identifiers_complete", data[["id_evento", "id_victima"]].notna().all().all(),
          "Event/victim identifiers are present on every nonempty record.")
    data["date"] = pd.to_datetime(data["fecha"], format="%Y-%m-%d", errors="coerce")
    check("dates_parse_without_loss", data["date"].notna().all(), "All nonempty dates parse as ISO dates.")
    data["year"] = data["date"].dt.year
    check("date_endpoints", str(data["date"].min().date()) == "2017-12-29" and
          str(data["date"].max().date()) == "2026-07-29", "The two endpoint years are partial.")
    check("inegi_codes_numeric_when_present", all(
        data[c].dropna().str.fullmatch(r"\d+").all() for c in ["cve_edoINEGI", "cve_munINEGI"]),
        "Pad published state/municipal codes; never infer a missing municipality.")
    data["cvegeo"] = data["cve_edoINEGI"].str.zfill(2) + data["cve_munINEGI"].str.zfill(3)
    history = pd.read_csv(INPUTS[4], dtype={"cvegeo": "string"})
    check("history_unique", len(history) == 2478 and not history.cvegeo.duplicated().any(),
          "One history record per catalogue ID.")
    cols = ["cvegeo", "recipient_history", "ever_assigned_2016_2020", "assigned_2020"]
    joined = data.merge(history[cols], on="cvegeo", how="left", validate="many_to_one", indicator=True)
    check("join_preserves_grain", len(joined) == len(data), "Many-to-one history join preserves source rows.")
    check("all_observed_codes_match", joined.loc[joined.cvegeo.notna(), "_merge"].eq("both").all(),
          "All 3,004 records with published municipal codes match; one municipality is missing.")
    joined["recipient_history"] = joined.recipient_history.fillna("unmatched_geography")
    joined["partial_endpoint_year"] = joined.year.isin([2017, 2026])
    geography_counts = joined.groupby("id_evento").cvegeo.nunique(dropna=False)
    ambiguous_ids = set(geography_counts[geography_counts > 1].index)
    check("source_event_date_consistency", data.groupby("id_evento").fecha.nunique().max() == 1,
          "Each event ID has a single date.")
    check("conflicting_event_locations_recorded", len(ambiguous_ids) == 1,
          "One ID spans Tijuana and Jilotepec. Retain source rows; exclude this ID from municipal event counts.")
    conflict = joined[joined.id_evento.isin(ambiguous_ids)]
    save(conflict[["id_evento", "year", "cvegeo", "tipo_evento", "recipient_history"]],
         "conflicting_event_locations")
    missing = joined[joined.cvegeo.isna()]
    save(missing[["id_evento", "year", "tipo_evento"]], "missing_municipality")

    primary_mayor = joined.cat_puesto1.eq("Alcalde(sa)").fillna(False)
    any_mayor = joined[["cat_puesto1", "cat_puesto2", "cat_puesto3"]].eq("Alcalde(sa)").any(axis=1)
    narrow_types = joined.tipo_evento.isin(["Asesinato", "Atentado"])
    scopes = {
        "all_victim_event_records": pd.Series(True, index=joined.index),
        "mayor_primary_all_types": primary_mayor,
        "mayor_primary_assassination_attempt": primary_mayor & narrow_types,
        "mayor_any_category_assassination_attempt": any_mayor & narrow_types,
    }
    profiles = []
    annual = []
    typed = []
    by_history = []
    for label, mask in scopes.items():
        part = joined.loc[mask].copy()
        profiles.append({"scope": label, "victim_event_records": len(part),
                         "unique_events": part.id_evento.nunique(), "unique_victims": part.id_victima.nunique(),
                         "municipalities": part.cvegeo.nunique(), "missing_municipal_records": part.cvegeo.isna().sum()})
        for yr in range(2017, 2027):
            y = part.loc[part.year == yr]
            annual.append({"scope": label, "year": yr, "victim_event_records": len(y),
                           "unique_events": y.id_evento.nunique(), "unique_victims": y.id_victima.nunique(),
                           "partial_endpoint_year": yr in [2017, 2026],
                           "capture_regime": "retrospective" if yr < 2022 else "monthly_monitoring"})
        for (yr, typ), y in part.groupby(["year", "tipo_evento"], dropna=False):
            typed.append({"scope": label, "year": yr, "tipo_evento": typ,
                          "victim_event_records": len(y), "unique_events": y.id_evento.nunique(),
                          "event_counts_nonadditive_across_types": True})
        for (yr, group), y in part.groupby(["year", "recipient_history"], dropna=False):
            by_history.append({"scope": label, "year": yr, "recipient_history": group,
                               "victim_event_records": len(y), "unique_events": y.id_evento.nunique(),
                               "conflicting_location_event_ids": y.loc[y.id_evento.isin(ambiguous_ids), "id_evento"].nunique(),
                               "event_counts_nonadditive_across_histories": True})
    save(pd.DataFrame(profiles), "scope_profile")
    save(pd.DataFrame(annual), "annual_scope_counts")
    save(pd.DataFrame(typed), "annual_type_counts")
    save(pd.DataFrame(by_history), "annual_history_counts")

    # Keep only consistent event geographies for this diagnostic aggregation.
    located = joined.loc[joined.cvegeo.notna() & ~joined.id_evento.isin(ambiguous_ids)].copy()
    muni = located.groupby(["cvegeo", "year", "recipient_history"]).agg(
        victim_event_records=("id_evento", "size"), unique_events=("id_evento", "nunique"),
        unique_victims=("id_victima", "nunique")).reset_index()
    muni["absence_of_row_is_not_verified_zero"] = True
    save(muni, "observed_municipality_year_counts")
    check("municipal_aggregation_unique", not muni.duplicated(["cvegeo", "year"]).any(),
          "Only observed cells, with the conflicting event and missing municipality kept separately.")
    check("municipal_row_reconciliation", muni.victim_event_records.sum() == len(located),
          "No victim-event row is multiplied or silently reassigned.")

    # Reproduce the supplied spreadsheet exactly, excluding its explicit Total row.
    selected = joined.loc[scopes["mayor_primary_assassination_attempt"]]
    counts = selected.groupby(["year", "tipo_evento"]).size().unstack(fill_value=0)
    counts = counts.reindex(index=range(2017, 2027), columns=["Asesinato", "Atentado"], fill_value=0)
    counts = counts.rename(columns={"Asesinato": "Asesinatos", "Atentado": "Atentados"})
    counts["Total"] = counts.sum(axis=1)
    counts.index.name = "year"
    save(counts.reset_index(), "reconstructed_mayor_spreadsheet")
    workbooks = [(INPUTS[1], "Datos_VotosentreBalas"), (INPUTS[2], "Datos anuales")]
    for path, sheet in workbooks:
        sheet_data = pd.read_excel(path, sheet_name=sheet)
        year = pd.to_numeric(sheet_data["Año"], errors="coerce")
        totals = sheet_data.loc[year.isna(), ["Asesinatos", "Atentados", "Total"]]
        body = sheet_data.loc[year.notna(), ["Asesinatos", "Atentados", "Total"]].copy()
        body.index = year[year.notna()].astype(int)
        check(f"spreadsheet_{path.stem}_body", body.sort_index().eq(counts).all().all(),
              "All ten annual rows exactly match the published-role filter, without a FORTASEG restriction.")
        check(f"spreadsheet_{path.stem}_totals", len(totals) == 1 and
              (totals.iloc[0].to_numpy() == counts.sum().to_numpy()).all(), "The Total row is not an extra year.")
    lee = pd.read_excel(INPUTS[1], sheet_name="Datos_SHL")
    lee_year = pd.to_numeric(lee["Año"], errors="coerce")
    lee_annual = lee.loc[lee_year.notna()].copy()
    lee_annual["year"] = lee_year[lee_year.notna()].astype(int)
    lee_annual = lee_annual[["year", "Asesinatos"]]
    save(lee_annual, "lee_supplied_annual_assassinations")
    check("lee_annual_totals", len(lee_annual) == 20 and lee_annual.Asesinatos.sum() == 85,
          "Only the supplied annual assassination table is verified; Lee's event microdata and attempts are absent.")
    mayor_groups = selected.groupby("recipient_history").id_evento.nunique().to_dict()
    check("narrow_mayor_scope_reconciliation", len(selected) == 59 and selected.id_evento.nunique() == 59 and
          counts.Asesinatos.sum() == 41 and counts.Atentados.sum() == 18,
          "59 national records reproduce the narrow graph definition.")
    check("narrow_mayor_history_reconciliation", mayor_groups == {
        "assigned_2020": 6, "never_assigned_2016_2020": 49, "past_only_2016_2019": 4},
        "49 of the 59 graph events occur outside the ever-assigned roster.")
    check("no_lee_event_microdata_supplied", not list(RAW.rglob("*.dta")),
          "Downloaded R scripts refer to a .dta file absent from the shared download.")
    check("source_bytes_preserved", before == {str(p.relative_to(ROOT)): sha(p) for p in INPUTS},
          "All political-violence inputs and the assignment-history export remain unchanged.")
    save(pd.DataFrame(checks), "validation_checks")
    summary = {
        "source_rows": len(raw), "index_only_rows_removed": int(structural_blank.sum()),
        "victim_event_records": len(data), "unique_events": int(data.id_evento.nunique()),
        "unique_victims": int(data.id_victima.nunique()), "missing_municipality_records": len(missing),
        "conflicting_location_event_ids": len(ambiguous_ids),
        "first_date": str(data.date.min().date()), "last_date": str(data.date.max().date()),
        "narrow_mayor_events": len(selected), "narrow_mayor_history": mayor_groups,
        "narrow_mayor_assassinations": int(counts.Asesinatos.sum()),
        "narrow_mayor_attempts": int(counts.Atentados.sum()),
        "checks": len(checks), "passed": sum(r["passed"] for r in checks),
        "input_sha256": before, "script_sha256": sha(Path(__file__)),
    }
    (OUT / "summary.json").write_text(json.dumps(summary, ensure_ascii=False, indent=2), encoding="utf-8")
    if not all(r["passed"] for r in checks):
        raise AssertionError("Political data audit failed; inspect validation_checks.csv.")
    (OUT / "AUDIT_README.md").write_text(
        "# Political-violence audit, 2026-10-26\n\n"
        f"The CSV has {len(raw):,} exported rows. {int(structural_blank.sum()):,} rows contain only an index. "
        f"The remaining {len(data):,} records represent event-victim pairs, comprising "
        f"{data.id_evento.nunique():,} event IDs and {data.id_victima.nunique():,} victim IDs. "
        "Do not count victims as independent events. The dictionary permits victims to recur.\n\n"
        f"Observed dates: {summary['first_date']} to {summary['last_date']}. Neither endpoint year is complete. "
        "The supplied methodology describes retrospective reconstruction in 2022 for earlier years and monthly monitoring from 2022. "
        "The observed range does not certify equal capture across years.\n\n"
        "The exact supplied graph filter is first role Alcalde(sa), event type Asesinato or Atentado. "
        f"It yields {len(selected)} national events: {int(counts.Asesinatos.sum())} assassinations and "
        f"{int(counts.Atentados.sum())} attempts. The annual spreadsheets are reproduced exactly. "
        f"Assignment history: {mayor_groups}. Therefore this series is not restricted to FORTASEG beneficiaries.\n\n"
        "The any-role filter is a separately labelled sensitivity; it is not silently substituted for the graph. "
        "Other attack types are not part of the narrow graph total. One source event ID spans two municipalities, "
        "and one record lacks a municipality. Both remain documented; the conflicting ID is excluded only from the municipal event aggregation.\n\n"
        "Annual event counts by attack type are not additive because the same event can have victims with different attack types. "
        "The source-preserving history breakdown is also nonadditive for the one conflicting-location event. "
        "Both tables carry explicit flags; use annual_scope_counts for national unique-event totals. "
        "The narrow mayor graph subset has no conflicting geography, so its 49/6/4 partition is exact.\n\n"
        "The download contains Lee's annual assassination totals and scripts pointing to absent event microdata. "
        "Municipal filtering, failed-attempt totals and event-level reconciliation of Lee cannot be certified. "
        "No source series is concatenated, and no result is interpreted as an effect of the grant or its withdrawal.\n\n"
        f"Validation: {summary['passed']}/{summary['checks']} checks passed. No input was changed. "
        "Reproduce with Codigo/04_analysis/75_coauthor_political_data_audit.py using pandas and openpyxl.\n",
        encoding="utf-8")
    print(f"Political audit: {summary['passed']}/{summary['checks']} checks passed.")


if __name__ == "__main__":
    main()
