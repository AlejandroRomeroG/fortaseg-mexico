"""Read-only independent checks of final assignment reporting and preservation."""
from pathlib import Path
from collections import Counter
import csv
import hashlib
import json

root = Path.cwd()
diagnostic = root / "Datos/processed/diagnostics"
models = root / "Datos/processed/models"


def rows(path):
    with path.open(encoding="utf-8-sig", newline="") as handle:
        return list(csv.DictReader(handle))


def md5(path):
    return hashlib.md5(path.read_bytes()).hexdigest()


manifest = rows(diagnostic / "lotta_assignment_final_manifest.csv")
checks = {
    "final_manifest_unique_paths": len({r["path"] for r in manifest}) == len(manifest),
    "final_manifest_hashes_and_sizes": all(
        md5(root / r["path"]) == r["md5"]
        and (root / r["path"]).stat().st_size == int(r["bytes"])
        for r in manifest
    ),
}
snapshots = json.loads(
    (diagnostic / "lotta_assignment_before_ppc_repair/manifest.json").read_text()
)
checks["initial_tables_snapshot_preserved"] = len(snapshots) == 21 and all(
    md5(root / r["snapshot"]) == r["md5"] for r in snapshots
)
ledger = rows(models / "lotta_assignment_attempts.csv")
final = rows(models / "lotta_assignment_final_status.csv")
latest = {}
for record in ledger:
    key = record["fit_id"]
    if key not in latest or int(record["attempt"]) > int(latest[key]["attempt"]):
        latest[key] = record
checks["report_uses_all_latest_attempts"] = (
    len(final) == len(latest) == 10
    and len({r["fit_id"] for r in final}) == 10
    and all(
        all(r[column] == value for column, value in latest[r["fit_id"]].items())
        for r in final
    )
)
checks["all_ten_statuses_exhausted"] = all(
    r["status"] == "diagnostics_failed"
    and int(r["attempt"]) == 3
    and r["exhausted"] == "TRUE"
    for r in final
)
diagnostics = rows(models / "lotta_assignment_chain_diagnostics.csv")
last_diagnostics = [
    r for r in diagnostics if r["attempt"] == latest[r["fit_id"]]["attempt"]
]
ppc = rows(diagnostic / "lotta_assignment_ppc_summary.csv")
summary = {
    "checks": checks,
    "all_checks_passed": all(checks.values()),
    "manifest_files": len(manifest),
    "initial_table_snapshots": len(snapshots),
    "attempts": len(ledger),
    "final_status_counts": dict(Counter(r["status"] for r in final)),
    "final_core_pass_counts": {
        variable: {
            "passed": sum(r["variable"] == variable and r["passed"] == "TRUE" for r in last_diagnostics),
            "total": sum(r["variable"] == variable for r in last_diagnostics),
        }
        for variable in ["c", "j"]
    },
    "final_auxiliary_failed": sum(
        r["required_for_acceptance"] == "FALSE" and r["passed"] == "FALSE"
        for r in last_diagnostics
    ),
    "ppc_attempt_rows": len(ppc),
    "max_probability_adjustment": max(float(r["max_probability_adjustment"]) for r in ppc),
    "max_excess_to_derived_bound": max(float(r["max_excess_to_derived_bound"]) for r in ppc),
    "ambiguous_cut_draws_sum_across_attempts": sum(int(r["ambiguous_cut_draws"]) for r in ppc),
    "ambiguous_knot_draws_sum_across_attempts": sum(int(r["ambiguous_knot_draws"]) for r in ppc),
}
destination = diagnostic / "lotta_assignment_report_validation.json"
destination.write_text(json.dumps(summary, indent=2) + "\n")
print(json.dumps(summary, indent=2))
if not summary["all_checks_passed"]:
    raise SystemExit("Assignment reporting audit failed")
