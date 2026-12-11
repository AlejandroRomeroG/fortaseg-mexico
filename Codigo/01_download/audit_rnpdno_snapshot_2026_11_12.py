"""Audit the archived RNPDNO CSV snapshot with Python's standard library.

Run from any directory: python3 Codigo/01_download/audit_rnpdno_snapshot_2026_11_12.py
Reads the ZIP and local municipal catalogue; never executes downloaded code.
Only writes rnpdno_audit.json and rnpdno_assessment.md in the dated metadata folder.
"""

from __future__ import annotations

import csv
import hashlib
import io
import json
import re
import zipfile
from collections import Counter, defaultdict
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
ARCHIVE = ROOT / "Datos/raw/coauthor_2026_11_12/rnpdno/4aymz-osfstorage-archive.zip"
CATALOGUE = ROOT / "Datos/processed/crosswalks/municipalities_2020_inegi.csv"
OUTPUT = ROOT / "Datos/metadata/coauthor_2026_11_12"
EXPECTED_COLUMNS = [
    "cvegeo", "cve_estado", "state", "cve_mun", "municipality", "male",
    "female", "undefined", "total", "year", "month", "status_id",
]
STATUSES = {
    "rnpdno_total": 0,
    "rnpdno_disappeared_not_located": 7,
    "rnpdno_located_alive": 2,
    "rnpdno_located_dead": 3,
}
COMMIT = "f93fc65b42af01ee4c04dd52bfea3f4a3122a8eb"
REPOSITORY = "https://github.com/marco-escobar/rnpdno-scraper"
SOURCES = {
    "osf_requested": "https://osf.io/4aymz/overview",
    "dataset_doi_linked_by_readme": "https://doi.org/10.17605/OSF.IO/4AYMZ",
    "repository": REPOSITORY,
    "repository_head_verified": COMMIT,
    "repository_head_date_utc": "2026-05-21T21:39:22Z",
    "readme": f"{REPOSITORY}/blob/{COMMIT}/README.md",
    "scraper": f"{REPOSITORY}/blob/{COMMIT}/scripts/scrapers/scrape_rnpdno_single_status.py",
    "cleaning": f"{REPOSITORY}/blob/{COMMIT}/scripts/processing/clean_pipeline.py",
    "row_count_correction": f"{REPOSITORY}/commit/d350fb78f82afd1bd846e630eb8ac5ea2763ae0a",
    "rescrape_history": f"{REPOSITORY}/commit/79e526a46afd863cb97021a4984012375b7dc3a4",
    "verification_scope": (
        "Public GitHub README, scraper, cleaning source, tree and commit history were read. "
        "OSF web returned HTTP 403; no remote OSF checksum/version comparison was obtained. "
        "The script itself makes no network requests."
    ),
}


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for block in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def read_csv_bytes(payload: bytes) -> tuple[list[str], list[dict[str, str]]]:
    reader = csv.DictReader(io.StringIO(payload.decode("utf-8-sig")))
    return list(reader.fieldnames or []), list(reader)


def profile(rows: list[dict[str, str]], codes: set[str], expected_status: int) -> dict:
    keys = Counter((r["cvegeo"], r["year"], r["month"], r["status_id"]) for r in rows)
    unknown = [r for r in rows if r["cvegeo"] not in codes]
    periods = sorted({(int(r["year"]), int(r["month"])) for r in rows})
    expected_periods = {(y, m) for y in range(2015, 2026) for m in range(1, 13)}
    annual = []
    for year in sorted({r["year"] for r in rows}):
        subset = [r for r in rows if r["year"] == year]
        annual.append({
            "year": int(year), "rows": len(subset),
            "persons": sum(int(r["total"]) for r in subset),
            "valid_municipalities_with_positive_record": len({r["cvegeo"] for r in subset if r["cvegeo"] in codes}),
            "persons_without_valid_municipality": sum(int(r["total"]) for r in subset if r["cvegeo"] not in codes),
        })
    total = sum(int(r["total"]) for r in rows)
    unknown_total = sum(int(r["total"]) for r in unknown)
    mismatched_geo = [r for r in rows if int(r["cvegeo"]) != int(r["cve_estado"]) * 1000 + int(r["cve_mun"])]
    return {
        "rows": len(rows), "persons": total,
        "columns": list(rows[0]) if rows else [],
        "blank_or_na_fields": {c: sum(r[c] in ("", "NA", "NaN", "nan") for r in rows) for c in EXPECTED_COLUMNS},
        "duplicate_keys": sum(n > 1 for n in keys.values()),
        "duplicate_extra_rows": sum(n - 1 for n in keys.values()),
        "sex_total_mismatch_rows": sum(int(r["total"]) != sum(int(r[c]) for c in ("male", "female", "undefined")) for r in rows),
        "negative_count_rows": sum(any(int(r[c]) < 0 for c in ("male", "female", "undefined", "total")) for r in rows),
        "zero_total_rows": sum(int(r["total"]) == 0 for r in rows),
        "invalid_year_month_rows": sum(not (2015 <= int(r["year"]) <= 2025 and 1 <= int(r["month"]) <= 12) for r in rows),
        "wrong_status_rows": sum(int(r["status_id"]) != expected_status for r in rows),
        "invalid_geo_code_format_rows": sum(not (re.fullmatch(r"\d{5}", r["cvegeo"]) and re.fullmatch(r"\d{2}", r["cve_estado"]) and re.fullmatch(r"\d{3}", r["cve_mun"])) for r in rows),
        "geo_arithmetic_mismatch_rows": len(mismatched_geo),
        "geo_arithmetic_mismatches_are_documented_99998_sentinel": all(r["cvegeo"] == "99998" for r in mismatched_geo),
        "observed_months": len(periods),
        "missing_global_months": sorted(expected_periods - set(periods)),
        "first_period": periods[0], "last_period": periods[-1],
        "municipal_codes_observed": len({r["cvegeo"] for r in rows}),
        "valid_municipalities_observed": len({r["cvegeo"] for r in rows if r["cvegeo"] in codes}),
        "rows_without_valid_municipality": len(unknown),
        "persons_without_valid_municipality": unknown_total,
        "percent_persons_without_valid_municipality": 100 * unknown_total / total,
        "codes_without_valid_municipality": sorted({r["cvegeo"] for r in unknown}),
        "all_unmatched_codes_are_sentinels": all(r["cve_mun"] in ("998", "999") or r["cvegeo"] in ("99998", "99999") for r in unknown),
        "annual": annual,
    }


def assess(report: dict) -> str:
    profiles = report["profiles"]
    reconciliation = report["cross_status_reconciliation"]
    total_profile = profiles["rnpdno_total"]
    lines = [
        "# RNPDNO: auditoría del snapshot recibido el 12 de noviembre de 2026", "",
        "El paquete puede aportar un resultado complementario de desapariciones al proyecto FORTASEG. Su recepción no implica que ya sea un insumo causal validado. Se preserva el ZIP sin alterar las bases y estimaciones anteriores.", "",
        "## Identidad y reproducción", "",
        f"Archivo: `{report['archive']['path']}`. SHA256: `{report['archive']['sha256']}`. Tamaño: {report['archive']['bytes']:,} bytes.",
        "La procedencia OSF consta en el README del paquete y coincide con el enlace del repositorio de código. No se cotejaron los bytes ni la versión del ZIP con el depósito OSF remoto: el acceso web devolvió HTTP 403. Las fechas de recepción, modificación o commit no equivalen a fecha de extracción del registro.", "",
        "Ejecutar desde la raíz: `python3 Codigo/01_download/audit_rnpdno_snapshot_2026_11_12.py`. Sólo usa la biblioteca estándar, lee los cuatro CSV dentro del ZIP y el catálogo municipal local; escribe esta nota y `rnpdno_audit.json`. No ejecuta código descargado, no consulta la red y no modifica datos crudos.", "",
        "## Grano y comprobaciones", "",
        "La llave es municipio–año–mes–estatus, con hombres, mujeres y sexo indeterminado en columnas. Hay observaciones para los 132 meses de 2015–2025. Son tablas dispersas de conteos positivos; no un panel municipal balanceado.", "",
        "| Componente | Filas CSV | Personas | Municipios válidos observados | Personas sin municipio válido |",
        "|---|---:|---:|---:|---:|",
    ]
    labels = {"rnpdno_total": "Total", "rnpdno_disappeared_not_located": "Desaparecidas/no localizadas", "rnpdno_located_alive": "Localizadas con vida", "rnpdno_located_dead": "Localizadas sin vida"}
    for name, p in profiles.items():
        lines.append(f"| {labels[name]} | {p['rows']:,} | {p['persons']:,} | {p['valid_municipalities_observed']:,} | {p['persons_without_valid_municipality']:,} ({p['percent_persons_without_valid_municipality']:.3f}%) |")
    lines += [
        "", "El cotejo geográfico usa `Datos/processed/crosswalks/municipalities_2020_inegi.csv`, no un crosswalk histórico. Las llaves son únicas; los conteos son no negativos; las sumas por sexo, estatus esperados, formatos de claves y dominios de año/mes pasan. Una fila de desaparecidas/no localizadas tiene nombre municipal vacío y código centinela. Los desajustes aritméticos de clave corresponden al centinela documentado 99998, no a un municipio real.", "",
        "## Alertas y alcance", "",
        f"1. **Conciliación pendiente.** Los tres componentes suman {reconciliation['component_persons']:,}, frente a {reconciliation['total_persons']:,} del total: diferencia {reconciliation['total_minus_components']:,}. La comparación de registros disponibles arroja {reconciliation['discrepant_cells']} diferencias municipio–mes, {reconciliation['cells_components_exceed_total']} con suma de componentes mayor que total. En {reconciliation['discrepant_cells_all_four_observed']} diferencias hay fila en las cuatro series; en {reconciliation['discrepant_cells_with_missing_series']} falta al menos una. Para este diagnóstico, una serie sin fila aporta cero a la suma de registros disponibles: esa convención no certifica un cero real ni rellena el panel. La diferencia anual neta se conserva en el JSON. Posibles consultas o revisiones en momentos distintos son una hipótesis, no una causa demostrada.",
        f"2. **Geografía.** El reporte incluido declara 100% de match porque no quedan claves vacías; conserva centinelas. El total incluye {total_profile['rows_without_valid_municipality']:,} filas y {total_profile['persons_without_valid_municipality']:,} personas sin municipio válido. Deben conservarse aparte; no asignarlas por centroides ni distribuirlas artificialmente.",
        "3. **Ceros y solicitudes fallidas.** El scraper descarta explícitamente filas con los tres sexos en cero. También continúa tras peticiones estatales fallidas y puede guardar un mes parcial, que después omite si el archivo ya existe. La ausencia de fila no certifica cero sin revisar integridad de las consultas. No se identificó un manifiesto completo de peticiones exitosas en el paquete.",
        "4. **Temporalidad y corte.** El scraper envía fechaInicio/fechaFin de cada mes y excluye fechas nulas. Los archivos no aclaran por sí solos si ese filtro corresponde a desaparición, registro o localización, ni aportan fecha de extracción por observación. El historial menciona una reextracción de octubre–diciembre de 2025 en abril de 2026; no establece un único corte para todas las consultas. El estatus puede cambiar con el seguimiento: localización sin vida no equivale a homicidio ocurrido ese mes.",
        "5. **Recuento de una fila: alerta resuelta como documentación rezagada.** El README dice 57,374/34,618 filas; CSV y quality_report contienen 57,373/34,617. El commit del 6 de abril de 2026 documenta exactamente esa reducción al reasignar Tijuana desde CDMX a Baja California y fusionarla con la fila ya existente. Esto concuerda con los recuentos recibidos; no prueba identidad de versiones contra OSF remoto.",
        "6. **Versionado y licencia.** El código revisado se fija por commit en las fuentes siguientes. El README del ZIP declara CC-BY 4.0 para datos; GitHub declara MIT para código. El artículo se presenta con DOI pendiente: no se certificó su publicación. El DOI OSF es el enlace declarado por GitHub, sin verificación independiente del registro DOI.", "",
        "## Parquet: comprobación anterior, fuera del script estándar", "",
        "Una lectura previa con Arrow R, sin ejecutar código de terceros, encontró 57,466/34,666/37,425/9,938 filas raw y las mismas sumas de personas de los CSV. No había duplicados de la llave raw por estado, nombre municipal, año, mes y estatus. La reducción de filas es compatible con la normalización/agregación geográfica descrita por el código, pero no se reconstruyó esa transformación. Esta ejecución estándar no vuelve a leer los Parquet ni certifica cada reasignación geográfica.", "",
        "## Uso para FORTASEG", "",
        "La cobertura anterior y posterior a 2021 y la desagregación mensual/por sexo son útiles para estudiar resultados complementarios. Antes de modelar: definir qué fecha y población mide cada serie; recuperar el corte y cobertura de solicitudes; resolver diferencias entre estatus; fijar geografía y reglas de ceros; conservar desconocidos; y mantener separados asignados 2020, beneficiarios anteriores y nunca asignados. El registro puede responder a denuncia, búsqueda y capacidad institucional además de desapariciones reales. Sus cambios no identifican por sí solos el efecto del retiro.", "",
        "## Fuentes primarias revisadas", "",
        f"- [README del código, commit {COMMIT[:12]}]({SOURCES['readme']}).",
        f"- [Scraper: filtros, omisión de ceros y manejo de solicitudes]({SOURCES['scraper']}).",
        f"- [Pipeline: normalización, centinelas y agregación]({SOURCES['cleaning']}).",
        f"- [Corrección de Tijuana y recuentos, 6 de abril de 2026]({SOURCES['row_count_correction']}).",
        f"- [Historial de reextracción de octubre–diciembre de 2025]({SOURCES['rescrape_history']}).",
        "- [Depósito OSF indicado por el usuario](https://osf.io/4aymz/overview): acceso remoto no verificado; HTTP 403.",
        "- README y docs/quality_report.csv dentro del ZIP archivado; firmas de sus miembros en el JSON.", "",
    ]
    return "\n".join(lines)


def main() -> None:
    archive_before, catalogue_before = sha256(ARCHIVE), sha256(CATALOGUE)
    _, catalogue = read_csv_bytes(CATALOGUE.read_bytes())
    codes = {row["cvegeo"] for row in catalogue}
    if len(codes) != len(catalogue):
        raise ValueError("The local municipal catalogue has duplicate codes")
    profiles, tables, members = {}, {}, []
    with zipfile.ZipFile(ARCHIVE) as bundle:
        bad_member = bundle.testzip()
        if bad_member is not None:
            raise ValueError(f"ZIP CRC check failed: {bad_member}")
        for item in bundle.infolist():
            if item.is_dir():
                continue
            payload = bundle.read(item)
            members.append({"path": item.filename, "bytes": len(payload), "sha256": hashlib.sha256(payload).hexdigest()})
        for name, status in STATUSES.items():
            columns, rows = read_csv_bytes(bundle.read(f"processed/{name}.csv"))
            if columns != EXPECTED_COLUMNS:
                raise ValueError(f"Unexpected CSV schema: {name}: {columns}")
            tables[name] = rows
            profiles[name] = profile(rows, codes, status)
        _, quality_report = read_csv_bytes(bundle.read("docs/quality_report.csv"))
    total, components = defaultdict(int), defaultdict(int)
    for name, rows in tables.items():
        target = total if name == "rnpdno_total" else components
        for row in rows:
            target[(row["cvegeo"], int(row["year"]), int(row["month"]))] += int(row["total"])
    differences = [
        {"cvegeo": key[0], "year": key[1], "month": key[2], "total": total[key], "component_sum": components[key], "total_minus_components": total[key] - components[key]}
        for key in sorted(total.keys() | components.keys()) if total[key] != components[key]
    ]
    observed_cells = {
        name: {(row["cvegeo"], int(row["year"]), int(row["month"])) for row in rows}
        for name, rows in tables.items()
    }
    for row in differences:
        key = (row["cvegeo"], row["year"], row["month"])
        row["series_without_record"] = [name for name, keys in observed_cells.items() if key not in keys]
    annual_difference = Counter()
    for row in differences:
        annual_difference[row["year"]] += row["total_minus_components"]
    checks = {
        "zip_crc_ok": bad_member is None,
        "archive_unchanged": archive_before == sha256(ARCHIVE),
        "catalogue_unchanged": catalogue_before == sha256(CATALOGUE),
        "all_csv_schemas_expected": True,
        "all_keys_unique": all(p["duplicate_extra_rows"] == 0 for p in profiles.values()),
        "all_sex_totals_reconcile": all(p["sex_total_mismatch_rows"] == 0 for p in profiles.values()),
        "all_count_domains_valid": all(p["negative_count_rows"] == 0 for p in profiles.values()),
        "all_date_domains_valid": all(p["invalid_year_month_rows"] == 0 for p in profiles.values()),
        "all_statuses_expected": all(p["wrong_status_rows"] == 0 for p in profiles.values()),
        "all_geo_formats_valid": all(p["invalid_geo_code_format_rows"] == 0 for p in profiles.values()),
        "all_global_months_present": all(not p["missing_global_months"] for p in profiles.values()),
        "cross_status_totals_reconcile": not differences,
        "all_rows_have_valid_municipality": all(p["rows_without_valid_municipality"] == 0 for p in profiles.values()),
    }
    report = {
        "audit_date": "2026-11-12", "script": str(Path(__file__).relative_to(ROOT)),
        "script_sha256": sha256(Path(__file__)),
        "scope": "CSV snapshot audit only; no causal analysis, no third-party code execution, no network requests",
        "archive": {"path": str(ARCHIVE.relative_to(ROOT)), "bytes": ARCHIVE.stat().st_size, "sha256": archive_before, "remote_osf_hash_verified": False},
        "catalogue": {"path": str(CATALOGUE.relative_to(ROOT)), "sha256": catalogue_before, "unique_municipalities": len(codes), "historical_boundary_crosswalk": False},
        "members": members, "profiles": profiles, "bundled_quality_report": quality_report,
        "cross_status_reconciliation": {
            "total_persons": sum(total.values()), "component_persons": sum(components.values()),
            "total_minus_components": sum(total.values()) - sum(components.values()),
            "discrepant_cells": len(differences),
            "cells_components_exceed_total": sum(row["total_minus_components"] < 0 for row in differences),
            "discrepant_cells_all_four_observed": sum(not row["series_without_record"] for row in differences),
            "discrepant_cells_with_missing_series": sum(bool(row["series_without_record"]) for row in differences),
            "missing_series_convention": "Absent rows contribute zero only to sums of available records in this diagnostic; they are not certified zeros or panel imputations.",
            "annual_total_minus_components": dict(sorted(annual_difference.items())),
            "discrepant_cells_detail": differences,
        },
        "checks": checks, "sources": SOURCES,
        "interpretation_limits": [
            "No remote OSF version or checksum comparison; source identity is documentary.",
            "No extraction timestamp per query or verified single snapshot cutoff.",
            "Request month is known; official meaning of the date field remains unverified.",
            "Positive rows only; request failures can be omitted by scraper, so absence is not certified zero.",
            "Sentinel codes are preserved; 100% nonempty geographic codes is not 100% valid municipal assignment.",
            "README's one-row count lag is explained by the verified Tijuana correction commit.",
            "Parquet-to-CSV sums were checked previously with R Arrow, not rerun by this standard-library script.",
        ],
    }
    if not checks["archive_unchanged"] or not checks["catalogue_unchanged"]:
        raise RuntimeError("Input changed during audit")
    OUTPUT.mkdir(parents=True, exist_ok=True)
    (OUTPUT / "rnpdno_audit.json").write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    (OUTPUT / "rnpdno_assessment.md").write_text(assess(report), encoding="utf-8")
    print(json.dumps({"outputs": [str((OUTPUT / name).relative_to(ROOT)) for name in ("rnpdno_audit.json", "rnpdno_assessment.md")], "checks": checks, "discrepant_status_cells": len(differences)}, ensure_ascii=False))


if __name__ == "__main__":
    main()
