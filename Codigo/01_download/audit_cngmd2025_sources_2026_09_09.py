"""Audit the selected official CNGMD 2025 archives without estimating outcomes.

Run from the repository root with Python 3 (standard library only).
Raw archives remain immutable. Empty strings and literal response codes remain
distinct; numeric totals are used only for consistency checks, never imputation.
"""

import csv
import hashlib
import io
import json
import re
from collections import Counter
from decimal import Decimal
from pathlib import Path
from zipfile import ZipFile


RAW = Path("Datos/raw/fortaseg/new_mechanisms_2026_09_09")
OUT = Path("Datos/metadata/new_mechanisms_2026_09_09")
TABLES = {
    "rec_presu_sp": {
        "m3s1p124": ["aniorefe_d"], "m3s1p125": ["aniorefe_d"],
        "m3s1p126": ["aniorefe_d"], "m3s1p128": ["aniorefe_d"],
        "m3s1p129": ["aniorefe_d"],
    },
    "aplicabilidad_m3s1": {"m3s1pap1": []},
    "rec_huma_sp": {"m3s1p22": ["gradorga_b"], "m3s1p31": ["orgapoli_i"]},
    "fortalec_polic": {
        "m3s1p36": ["evaluati_a"], "m3s1p37a": ["orgapoli_l"],
        "m3s1p40": [], "m3s1p42": [],
    },
    "estruc_orga_infra_sp": {"m3s1p18": []},
}


def read_csv(z, member):
    return list(csv.DictReader(io.StringIO(z.read(member).decode("utf-8-sig"))))


def number(token):
    if re.fullmatch(r"[-+]?(?:[0-9]+\.?[0-9]*|\.[0-9]+)(?:[Ee][-+]?[0-9]+)?", token):
        return Decimal(token)
    return None


def status(token):
    if number(token) is not None:
        return "observed_zero" if number(token) == 0 else "observed_nonzero"
    return {
        "": "blank", "NULL": "literal_null", "NA": "not_applicable",
        "NSS": "no_elements_to_answer", "ND": "information_unavailable",
        "NP": "confidential",
    }.get(token, "other_non_numeric")


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    schemas, profiles, archives, raw = [], [], [], {}
    for theme, tables in TABLES.items():
        path = RAW / f"conjunto_de_datos_{theme}_cngmd2025_csv.zip"
        with ZipFile(path) as z:
            bad = z.testzip()
            assert bad is None, (path, bad)
            archives.append({"file": str(path), "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
                             "members": len(z.namelist()), "crc_ok": True})
            for table, categories in tables.items():
                member = f"conjunto_de_datos/{table}_cngmd2025.csv"
                rows = read_csv(z, member)
                raw[table] = rows
                keys = ["cvegeo"] + categories
                unique = {tuple(r[k] for k in keys) for r in rows}
                assert len(unique) == len(rows), (table, "duplicate key")
                assert all(r["cvegeo"] == r["cve_ent"] + r["cve_mun"] for r in rows)
                assert all(re.fullmatch(r"[0-9]{5}", r["cvegeo"]) for r in rows)
                schema = {"table": table, "archive": str(path), "member": member,
                          "rows": len(rows), "municipalities": len({r["cvegeo"] for r in rows}),
                          "key": keys, "columns": list(rows[0]), "duplicate_keys": 0,
                          "category_values": {k: dict(Counter(r[k] for r in rows)) for k in categories}}
                schemas.append(schema)
                dictionary = read_csv(z, f"diccionario_de_datos/diccionario_de_datos_{table}_cngmd2025.csv")
                labels = {d["COLUMNA"]: d["DESCRIPCION"] for d in dictionary}
                for col in rows[0]:
                    if col in ["cvegeo", "cve_ent", "cve_mun"] + categories:
                        continue
                    for yearcode in sorted({r.get("aniorefe_d", "2024") for r in rows}):
                        subset = [r for r in rows if r.get("aniorefe_d", "2024") == yearcode]
                        counts = Counter(status(r[col]) for r in subset)
                        profiles.append({"table": table, "column": col, "label": labels.get(col, ""),
                                         "reference": {"1": "2023", "2": "2024"}.get(yearcode, yearcode),
                                         "rows": len(subset), "statuses": dict(counts)})
    budget = {(r["cvegeo"], r["aniorefe_d"]): r for r in raw["m3s1p124"]}
    chapters = {(r["cvegeo"], r["aniorefe_d"]): r for r in raw["m3s1p125"]}
    assert budget.keys() == chapters.keys()
    assert {k[1] for k in budget} == {"1", "2"}
    checks = {"budget_chapter_key_match": True, "budget_chapter_complete_comparisons": 0,
              "budget_chapter_discrepancies_gt_1_peso": [], "budget_top10_nominal": []}
    for key, r in budget.items():
        total = number(r["presup3"])
        chapter = [number(chapters[key][f"capobg{i}"]) for i in range(1, 10)]
        # A blank residual is handled only for this diagnostic, and is recorded;
        # an outcome builder must retain its missing-value status.
        residual = chapters[key]["capobgne"]
        if total is not None and all(c is not None for c in chapter) and (residual == "" or number(residual) is not None):
            checks["budget_chapter_complete_comparisons"] += 1
            gap = total - sum(chapter) - (number(residual) or Decimal(0))
            if abs(gap) > 1:
                checks["budget_chapter_discrepancies_gt_1_peso"].append({"cvegeo": key[0], "yearcode": key[1], "gap": str(gap)})
    observed = [r for r in budget.values() if number(r["presup3"]) is not None]
    for r in sorted(observed, key=lambda r: number(r["presup3"]), reverse=True)[:10]:
        checks["budget_top10_nominal"].append(r)
    checks["applicability_counts"] = dict(Counter(r["sitopemu_b"] for r in raw["m3s1pap1"]))
    # Check the municipal universe against the previous raw budget edition.
    old = Path("Datos/raw/cngmd/cngmd_2023_by_module/m3/rec_presup_cngmd2023_csv.zip")
    with ZipFile(old) as z:
        oldrows = read_csv(z, "conjunto_de_datos/m3s1p99_cngmd2023.csv")
    assert all(re.fullmatch(r"[0-9]{4,5}", r["ubicageo_f"]) for r in oldrows)
    oldkeys = {r["ubicageo_f"].zfill(5) for r in oldrows}
    newkeys = {r["cvegeo"] for r in budget.values()}
    checks["municipal_keys_new_since_2023"] = sorted(newkeys - oldkeys)
    checks["municipal_keys_absent_since_2023"] = sorted(oldkeys - newkeys)
    source2019 = Path("Datos/raw/cngmd/cngmd_2019_by_module/m3/recursos_sp_cngmd2019_csv.zip")
    with ZipFile(source2019) as z:
        assert z.testzip() is None
        resources2018 = read_csv(z, "conjunto_de_datos/recursos_cngmd2019.csv")
        chapters2018 = read_csv(z, "conjunto_de_datos/presucap_cngmd2019.csv")
        personnel2018 = read_csv(z, "conjunto_de_datos/perssegu_cngmd2019.csv")
    assert len({r["ubic_geo"] for r in resources2018}) == len(resources2018)
    assert len({r["ubic_geo"] for r in chapters2018}) == len(chapters2018)
    assert len({(r["ubic_geo"], r["orgapoli"]) for r in personnel2018}) == len(personnel2018)
    legacy = {
        "archive": str(source2019), "sha256": hashlib.sha256(source2019.read_bytes()).hexdigest(),
        "reference_year": 2018, "reference_2017_not_present": True,
        "resource_rows": len(resources2018), "chapter_rows": len(chapters2018),
        "personnel_category_rows": len(personnel2018), "all_keys_unique": True,
        "resource_profiles": {c: dict(Counter(status(r[c]) for r in resources2018))
                              for c in ["totalca1", "totalca4", "totalca5"]},
        "definitions": {"totalca1": "institution personnel at year end 2018; Mando Unico scope caveat",
                        "totalca4": "security exercised budget in 2018, includes federal contributions",
                        "totalca5": "federal-funded part of exercised budget, do not add to totalca4"},
    }
    result = {"as_of": "2026-09-09", "scope": "source integrity and comparability; no causal estimation",
              "archives": archives, "schemas": schemas, "profiles": profiles, "checks": checks,
              "legacy2019_reference2018": legacy}
    (OUT / "cngmd2025_source_audit.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
    with (OUT / "cngmd2025_schema_contract.csv").open("w", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=["table", "archive", "member", "rows", "municipalities", "key", "columns"])
        writer.writeheader()
        for s in schemas:
            writer.writerow({k: ";".join(s[k]) if isinstance(s[k], list) else s[k] for k in writer.fieldnames})
    print(json.dumps({"tables": len(schemas), "all_keys_unique": True, "checks": checks}, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
