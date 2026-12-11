"""Computational dispatcher only: preserve frozen R code, data and RNG seeds."""
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path
import datetime
import hashlib
import json
import os
import signal
import subprocess
import threading
import time

ROOT = Path.cwd()
SCRIPT = ROOT / "Codigo/04_analysis/67_lotta_withdrawal_pilot.R"
PREPARED = ROOT / "Datos/processed/models/lotta_withdrawal_prepared.rds"
CHECKPOINTS = ROOT / "Datos/processed/models/lotta_withdrawal_checkpoints"
EVENTS = ROOT / "Datos/processed/models/lotta_withdrawal_orchestration.jsonl"
prior = json.loads((ROOT / "tmp/auditorias/lotta/lotta_withdrawal_paused_scheduler.json").read_text())
lock = threading.Lock()

def record(event, **details):
    value = dict(utc=datetime.datetime.now(datetime.timezone.utc).isoformat(), event=event, **details)
    with lock:
        with EVENTS.open("a") as f:
            f.write(json.dumps(value) + "\n")
        print(json.dumps(value), flush=True)

def unchanged():
    assert hashlib.sha256(SCRIPT.read_bytes()).hexdigest() == prior["script_sha256"]
    assert hashlib.sha256(PREPARED.read_bytes()).hexdigest() == prior["prepared_sha256"]

def process_state(pid):
    out = subprocess.run(["ps", "-p", str(pid), "-o", "stat="], capture_output=True, text=True)
    return out.stdout.strip() if out.returncode == 0 else None

unchanged()
assert "T" in process_state(prior["parent_pid"]), "Scheduler must already be stopped"
time.sleep(1)
events = [json.loads(line) for line in EVENTS.read_text().splitlines()]
prior_wait = next(e for e in events if e["event"] == "waiting_for_existing_children")
unfinished = prior_wait["jobs"]
record("waiting_for_existing_children", children=[c["pid"] for c in prior["children"]], jobs=unfinished)
while True:
    state = {str(c["pid"]): process_state(c["pid"]) for c in prior["children"]}
    finals_exist = all((CHECKPOINTS / (job + ".rds")).exists() for job in unfinished)
    completed_log = (ROOT / "tmp/logs/lotta/lotta_withdrawal_fit_2026_10_05.log").read_text()
    markers_present = all("Completed " + job + ":" in completed_log for job in unfinished)
    children_idle = all(s is None or s.startswith(("S", "Z")) for s in state.values())
    if finals_exist and markers_present and children_idle:
        break
    time.sleep(2)
unchanged()
for job in unfinished:
    p = CHECKPOINTS / (job + ".rds")
    assert p.exists() and p.stat().st_size > 0, f"Missing final checkpoint: {job}"
    subprocess.run(["Rscript", "-e", "z<-readRDS(commandArgs(TRUE)[1]);stopifnot(z$status %in% c('converged','not_converged','execution_failed'))", str(p)], check=True)
record("existing_children_finished", jobs=unfinished, process_states=state)
# mclapply children may wait for the stopped parent's acknowledgement after
# saving their final result. Close only these verified-completed idle children.
for child in prior["children"]:
    child_state = process_state(child["pid"])
    if child_state is not None and child_state.startswith("S"):
        os.kill(child["pid"], signal.SIGTERM)
        record("completed_child_ack_wait_closed", pid=child["pid"], process_state=child_state)
# Only the stopped orchestration parent remains. Child fits are fully saved.
os.kill(prior["parent_pid"], signal.SIGKILL)
record("previous_scheduler_closed", parent_pid=prior["parent_pid"], model_processes_running=0)

outcomes = ["narcomenudeo", "security_log", "security_pc", "sesnsp_homicide", "total_crime", "inegi_homicide"]
assert len(outcomes) == len(set(outcomes))

active = {}
pending = list(outcomes)
results = []
previous_capacity = None
while pending or active:
    capacity = 5 if (ROOT / "tmp/auditorias/lotta/lotta_assignment_66_complete.flag").exists() else 3
    if capacity != previous_capacity:
        record("dispatcher_capacity", maximum_outcome_processes=capacity,
               reason="initial_three" if capacity == 3 else "assignment66_completed_root_confirmed")
        previous_capacity = capacity
    while pending and len(active) < capacity:
        outcome = pending.pop(0)
        unchanged()
        path = ROOT / f"tmp/logs/lotta/lotta_withdrawal_fit_{outcome}_2026_10_05.log"
        command = ["Rscript", str(SCRIPT), "--stage=fit", "--outcome=" + outcome, "--workers=1"]
        log = path.open("w")
        p = subprocess.Popen(command, stdout=log, stderr=subprocess.STDOUT, cwd=ROOT)
        active[outcome] = (p, log)
        record("outcome_process_started", outcome_id=outcome, pid=p.pid, command=command,
               log=str(path.relative_to(ROOT)))
    for outcome, (p, log) in list(active.items()):
        rc = p.poll()
        if rc is not None:
            log.close()
            record("outcome_process_finished", outcome_id=outcome, pid=p.pid, exit_code=rc)
            unchanged()
            results.append((outcome, rc))
            del active[outcome]
    if pending or active:
        time.sleep(2)
record("disjoint_dispatch_finished", results=results, all_exit_zero=all(rc == 0 for _, rc in results))
if not all(rc == 0 for _, rc in results):
    raise SystemExit("One or more outcome processes failed; inspect logs and retain all checkpoints")
