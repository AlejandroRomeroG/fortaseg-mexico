"""Audit population-vintage assignment changes; never read or estimate outcomes.

The bridge decomposes population, not a causal policy effect. Eligibility has
other routes in both years, so a population switch need not be a receipt switch.
"""

from collections import Counter
import csv
import hashlib
import math
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "Datos/processed/diagnostics"
OUT.mkdir(parents=True, exist_ok=True)
SOURCES = {
    "old": "Datos/processed/conapo/population_municipality_year_rule_vintage_2010_2030.csv",
    "new": "Datos/processed/conapo/population_municipality_year_rule_vintage_2015_2030.csv",
    "assignment": "Datos/processed/fortaseg/fortaseg_eligibility_reconstruction_municipality_year.csv",
}


def read_csv(path):
    with path.open(encoding="utf-8-sig", newline="") as stream:
        return list(csv.DictReader(stream))


def write_csv(rows, name):
    path = OUT / f"rd_vintage_assignment_bridge_2026_09_09{name}.csv"
    with path.open("w", encoding="utf-8-sig", newline="") as stream:
        writer = csv.DictWriter(stream, fieldnames=list(rows[0]))
        writer.writeheader()
        writer.writerows(rows)
    return path


population = {}
for vintage in ("old", "new"):
    rows = read_csv(ROOT / SOURCES[vintage])
    for year in (2018, 2019):
        year_rows = [r for r in rows if int(r["year"]) == year]
        assert len(year_rows) == 2457
        series = {r["cvegeo"]: float(r["population"]) for r in year_rows}
        assert len(series) == len(year_rows)
        assert all(math.isfinite(v) and v > 0 for v in series.values())
        population[(vintage, year)] = series

assignment_rows = read_csv(ROOT / SOURCES["assignment"])
assignment = {(r["cvegeo"], int(r["rule_year"])): r for r in assignment_rows}
assert len(assignment) == len(assignment_rows) == 4914
keys = set(population[("old", 2018)])
assert all(set(p) == keys for p in population.values())
assert {key[0] for key in assignment} == keys
bridge = []
for key in sorted(keys):
    o18, o19, n18, n19 = [population[k][key] for k in
                         (("old", 2018), ("old", 2019), ("new", 2018), ("new", 2019))]
    a19, a20 = assignment[(key, 2019)], assignment[(key, 2020)]
    assert abs(o18 - float(a19["population"])) < 1e-5
    assert abs(n19 - float(a20["population"])) < 1e-5
    z_o18, z_o19, z_n18, z_n19 = [int(v >= 100000) for v in (o18, o19, n18, n19)]
    receipt19, receipt20 = [int(r["observed_recipient"]) for r in (a19, a20)]
    assert (not z_o18 or receipt19) and (not z_n19 or receipt20)
    row = {
        "cvegeo": key, "municipality_name": a20["municipality_name"],
        "state_name": a20["state_name"],
        "old_vintage_population_2018": o18, "old_vintage_population_2019": o19,
        "new_vintage_population_2018": n18, "new_vintage_population_2019": n19,
        "growth_2018_2019_old_vintage": o19-o18,
        "revision_at_2019": n19-o19, "total_rule_population_change": n19-o18,
        "revision_at_2018": n18-o18, "growth_2018_2019_new_vintage": n19-n18,
        "z_rule_2019": z_o18, "z_old_vintage_2019": z_o19,
        "z_new_vintage_2018": z_n18, "z_rule_2020": z_n19,
        "population_rule_switch": z_n19-z_o18,
        "growth_threshold_switch_old_vintage": z_o19-z_o18,
        "revision_threshold_switch_at_2019": z_n19-z_o19,
        "revision_threshold_switch_at_2018": z_n18-z_o18,
        "growth_threshold_switch_new_vintage": z_n19-z_n18,
        "receipt_2019": receipt19, "receipt_2020": receipt20,
        "receipt_change": receipt20-receipt19,
        "assigned_nominal_2019": float(a19["amount_nominal"]),
        "assigned_nominal_2020": float(a20["amount_nominal"]),
        "running_rule_2019": o18-100000,
        "running_rule_2020": n19-100000,
        "unresolved_counterfactual_special_route_2020": True,
    }
    assert math.isclose(row["growth_2018_2019_old_vintage"]+row["revision_at_2019"],
                        row["total_rule_population_change"], abs_tol=1e-8)
    assert row["population_rule_switch"] == (
        row["growth_threshold_switch_old_vintage"]+row["revision_threshold_switch_at_2019"])
    assert row["population_rule_switch"] == (
        row["revision_threshold_switch_at_2018"]+row["growth_threshold_switch_new_vintage"])
    bridge.append(row)

assert sum(r["receipt_2019"] for r in bridge) == 252
assert sum(r["receipt_2020"] for r in bridge) == 286
assert sum(r["z_rule_2019"] for r in bridge) == 234
assert sum(r["z_rule_2020"] for r in bridge) == 238
summary = []
for score in (2019, 2020):
    for h in (20000, 30000, 50000, None):
        sample = [r for r in bridge if h is None or abs(r[f"running_rule_{score}"]) < h]
        for measure in ("population_rule_switch", "growth_threshold_switch_old_vintage",
                        "revision_threshold_switch_at_2019", "revision_threshold_switch_at_2018",
                        "growth_threshold_switch_new_vintage", "receipt_change"):
            counts = Counter(r[measure] for r in sample)
            summary.append({"score_year": score, "h_population": h or "full_universe",
                            "measure": measure, "n": len(sample),
                            "down": counts[-1], "unchanged": counts[0], "up": counts[1]})

cross = []
counts = Counter((r["z_rule_2019"], r["z_rule_2020"], r["receipt_2019"], r["receipt_2020"])
                 for r in bridge)
for key, n in sorted(counts.items()):
    cross.append(dict(zip(("z_rule_2019", "z_rule_2020", "receipt_2019", "receipt_2020", "n"), (*key, n))))

support = []
for h in (20000, 30000, 50000):
    for prior in (0, 1):
        sample = [r for r in bridge if abs(r["running_rule_2020"]) < h and r["z_rule_2019"] == prior]
        for side in ("below", "above"):
            ss = [r for r in sample if (r["running_rule_2020"] < 0) == (side == "below")]
            support.append({"score_year": 2020, "h_population": h, "population_guaranteed_2019": prior,
                            "side": side, "n": len(ss),
                            "unique_population_values": len({r["running_rule_2020"] for r in ss}),
                            "recipients_2019": sum(r["receipt_2019"] for r in ss),
                            "recipients_2020": sum(r["receipt_2020"] for r in ss)})

sources = [{"source_role": role, "relative_path": path,
            "bytes": (ROOT/path).stat().st_size,
            "sha256": hashlib.sha256((ROOT/path).read_bytes()).hexdigest()}
           for role, path in SOURCES.items()]
for rows, suffix in ((bridge, ""), (summary, "_summary"), (cross, "_cross"),
                     (support, "_support"), (sources, "_sources")):
    path = write_csv(rows, suffix)
    print(path.relative_to(ROOT))
print("PASS: 2457 municipalities, four population series, assignment contracts, two-order decomposition; no outcomes read.")
for row in summary:
    if row["score_year"] == 2020 and row["h_population"] in (30000, "full_universe"):
        print(row)
print("Population-component switches:")
for row in bridge:
    if row["population_rule_switch"]:
        print({k: row[k] for k in ("cvegeo", "municipality_name", "state_name", "population_rule_switch",
                                   "receipt_2019", "receipt_2020", "growth_threshold_switch_old_vintage",
                                   "revision_threshold_switch_at_2019", "running_rule_2020")})
