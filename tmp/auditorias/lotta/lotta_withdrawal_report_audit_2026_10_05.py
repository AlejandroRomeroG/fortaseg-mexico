"""Read-only checks of final withdrawal reports; no fitting or new estimands."""
from pathlib import Path
from collections import Counter
import csv
import hashlib
import json
import math
import re

root = Path.cwd()
models = root / "Datos/processed/models"
diagnostic = root / "Datos/processed/diagnostics"


def rows(path):
    with path.open(encoding="utf-8-sig", newline="") as handle:
        return list(csv.DictReader(handle))


def same(a, b):
    return math.isclose(float(a), float(b), rel_tol=1e-10, abs_tol=1e-12)


manifest = rows(root / "Datos/metadata/lotta_pilot_figures_tables_manifest_2026_10_05.csv")
checks = {
    "figure_table_manifest_unique_paths": len({r["path"] for r in manifest}) == len(manifest),
    "figure_table_manifest_hashes_and_sizes": all(
        hashlib.md5((root / r["path"]).read_bytes()).hexdigest() == r["md5"]
        and (root / r["path"]).stat().st_size == int(r["bytes"])
        for r in manifest
    ),
}
estimates = rows(models / "lotta_withdrawal_estimates.csv")
diagnostics = rows(models / "lotta_withdrawal_diagnostics.csv")
ppc = rows(models / "lotta_withdrawal_ppc.csv")
scenarios = rows(models / "lotta_withdrawal_drift_scenarios.csv")
flags = rows(diagnostic / "lotta_withdrawal_reference_ppc_flags.csv")
aux_summary = rows(diagnostic / "lotta_withdrawal_reference_auxiliary_summary.csv")
reference = {r["outcome_id"]: r for r in estimates if r["model_id"] == "state_re_1"}
observed_aux = {r["outcome_id"]: r for r in aux_summary}
aux_expected = {}
for outcome, fit in reference.items():
    selected = [r for r in diagnostics if r["outcome_id"] == outcome
                and r["model_id"] == "state_re_1"
                and r["attempt"] == fit["final_attempt"]
                and re.fullmatch(r"a[0-3][lr]", r["variable"])]
    aux_expected[outcome] = {
        "status": fit["status"],
        "coefficient_count": len(selected),
        "below_criterion": sum(r["pass"] == "FALSE" for r in selected),
        "max_rhat": max(float(r["rhat"]) for r in selected),
        "min_ess_bulk": min(float(r["ess_bulk"]) for r in selected),
        "min_ess_tail": min(float(r["ess_tail"]) for r in selected),
    }
checks["auxiliary_reference_rows_complete"] = len(observed_aux) == len(aux_summary) == 6 and all(
    z["coefficient_count"] == 8 for z in aux_expected.values()
)
checks["auxiliary_reference_statistics"] = all(
    observed_aux[outcome]["status"] == expected["status"]
    and all(same(observed_aux[outcome][column], value)
            for column, value in expected.items() if column != "status")
    for outcome, expected in aux_expected.items()
)
expected_flags = [r for r in ppc if r["model_id"] == "state_re_1" and r["status"] == "converged"
                  and (float(r["probability_replicate_ge_observed"]) < .025
                       or float(r["probability_replicate_ge_observed"]) > .975)]
key = lambda r: (r["outcome_id"], r["model_id"], r["group"], r["statistic"])
checks["predictive_flags_exact_subset"] = (
    sorted(map(key, expected_flags)) == sorted(map(key, flags))
    and all(r["status"] == "converged" for r in flags)
)
checks["complete_reporting_counts"] = (
    len(estimates) == 30 and len(scenarios) == 420 and len(ppc) == 390
    and len({(r["outcome_id"], r["model_id"]) for r in estimates}) == 30
)
eligible = [r for r in estimates if r["status"] == "converged"]
excluded_zero = lambda r, lower, upper: float(r[lower]) > 0 or float(r[upper]) < 0
summary = {
    "checks": checks,
    "all_checks_passed": all(checks.values()),
    "manifest_files": len(manifest),
    "status_counts": dict(Counter(r["status"] for r in estimates)),
    "reference_status_counts": dict(Counter(r["status"] for r in reference.values())),
    "gate_eligible_95_intervals_excluding_zero": sum(excluded_zero(r, "cri95_low", "cri95_high") for r in eligible),
    "gate_eligible_family_intervals_excluding_zero": sum(excluded_zero(r, "cri_family_low", "cri_family_high") for r in eligible),
    "ppc_flags": len(flags),
    "auxiliary_reference_summary": aux_expected,
}
(diagnostic / "lotta_withdrawal_report_validation.json").write_text(json.dumps(summary, indent=2) + "\n")
print(json.dumps(summary, indent=2))
if not summary["all_checks_passed"]:
    raise SystemExit("Withdrawal reporting audit failed")
