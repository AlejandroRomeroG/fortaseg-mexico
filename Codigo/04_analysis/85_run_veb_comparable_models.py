"""Run the fixed comparability grid; each job writes a separate RDS and log."""
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path
import json
import subprocess

ROOT = Path(__file__).resolve().parents[2]
LOG = ROOT / "tmp/veb_comparability_2026_10_26"
LOG.mkdir(parents=True, exist_ok=True)
OUTCOMES = ["mayor_attacks", "mayor_murders", "all_political_events", "mayor_attacks_any_category"]
jobs = [(s, "full", y) for s in ["original", "marginal_support", "matched_state"] for y in OUTCOMES]
jobs += [(s, w, "all_political_events") for s in ["original", "matched_state"] for w in ["early_2021", "late_2022_2024"]]
jobs += [(s, "full", y) for s in ["original", "matched_state"] for y in ["registry_lethal", "registry_severe"]]


def run(job):
    sample, window, outcome = job
    name = "_".join(job)
    cmd = ["Rscript", "Codigo/04_analysis/85_veb_comparable_models.R", f"--sample={sample}", f"--window={window}", f"--outcome={outcome}"]
    if sample == "original" and window == "full" and outcome in OUTCOMES:
        cmd.append("--reuse-original")
    with (LOG / f"{name}.log").open("w") as stream:
        proc = subprocess.run(cmd, cwd=ROOT, stdout=stream, stderr=subprocess.STDOUT)
    return {"sample": sample, "window": window, "outcome": outcome, "returncode": proc.returncode, "log": str(LOG / f"{name}.log")}


if __name__ == "__main__":
    results = []
    with ThreadPoolExecutor(max_workers=3) as pool:
        for future in as_completed([pool.submit(run, job) for job in jobs]):
            result = future.result()
            results.append(result)
            print(json.dumps(result, ensure_ascii=False), flush=True)
            (LOG / "job_status.json").write_text(json.dumps(results, indent=2, ensure_ascii=False) + "\n")
    raise SystemExit(int(any(r["returncode"] for r in results)))
