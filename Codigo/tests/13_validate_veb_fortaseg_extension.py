"""Independent source aggregation and algebra checks for the VEB extension.

Run with the bundled Python (pandas) from the project root after scripts 80/81.
R is used only to read Parquet/RDS and check stored fits against matrix algebra.
No downloaded code is executed and no previous output is overwritten.
"""
from __future__ import annotations

import hashlib
import json
import subprocess
from pathlib import Path

import numpy as np
import pandas as pd

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "Datos/processed/models/veb_fortaseg_2026_10_26"
WORK = ROOT / "tmp/veb_models_2026_10_26"
RAW = ROOT / "Datos/raw/coauthor_2026_10_26/data/Datos votar entre balas/political_violence.csv"
OUTCOMES = ["mayor_attacks", "mayor_murders", "all_political_events", "mayor_attacks_any_category"]


def main() -> None:
    WORK.mkdir(parents=True, exist_ok=True)
    checks = []

    def check(name: str, passed: bool, detail: str) -> None:
        checks.append({"check": name, "passed": bool(passed), "detail": detail})

    extract = r'''
    .libPaths(c("R_libs",.libPaths()))
    library(data.table)
    library(fixest)
    p <- as.data.table(arrow::read_parquet("Datos/model_inputs/veb_fortaseg_exploratory_panel.parquet"))
    cols <- c("cvegeo","year","mayor_attacks","mayor_murders","all_political_events",
      "mayor_attacks_any_category","included_fe","included_rd","treated","never","past_only","cve_ent","dose")
    fwrite(p[,..cols],"tmp/veb_models_2026_10_26/panel_validation_extract.csv")
    files <- list.files("Datos/processed/models/veb_fortaseg_2026_10_26/fits",pattern="[.]rds$",full.names=TRUE)
    stopifnot(length(files)==4L)
    checks <- list()
    add <- function(name,ok,detail) checks[[length(checks)+1L]] <<- data.table(check=name,passed=isTRUE(ok),detail=detail)
    for(file in files){
      b <- readRDS(file)
      for(pth in names(b$signature$sha256)) add(paste(b$outcome,basename(pth),"signature"),
        identical(digest::digest(file=pth,algo="sha256"),unname(b$signature$sha256[[pth]])),"Stored fit uses the current declared input, plan and estimator source.")
      for(name in grep("^Wooldridge_",names(b$fits),value=TRUE)){
        z <- b$fits[[name]]
        if(is.null(z))next
        beta <- qr.coef(qr(z$X),z$y)
        add(paste(b$outcome,name,"QR_coefficients"),max(abs(beta-coef(z$fit)))<1e-7,"Independent QR solution on the stored within-transformed design.")
        H <- solve(crossprod(z$X)); u <- as.numeric(z$y-z$X%*%beta)
        groups <- split(seq_along(u),z$state)
        S <- do.call(rbind,lapply(groups,function(i)colSums(z$X[i,,drop=FALSE]*u[i])))
        G <- length(groups); V <- G/(G-1)*H%*%crossprod(S)%*%H
        add(paste(b$outcome,name,"CRV1_covariance"),max(abs(V-vcov(z$fit)))/max(abs(vcov(z$fit)))<1e-6,"Independent state score aggregation and CRV1 sandwich.")
        es <- b$results[family=="Wooldridge" & spec_id==sub("^Wooldridge_","",name)]
        for(k in seq_len(nrow(z$contrasts))){
          cn <- rownames(z$contrasts)[k]; C <- z$contrasts[k,]
          point <- as.numeric(C%*%beta); se <- sqrt(as.numeric(C%*%V%*%C))
          r <- es[contrast==cn]
          add(paste(b$outcome,name,cn,"contrast"),nrow(r)==1L && abs(point-r$estimate)<1e-8 && abs(se-r$std_error)<1e-8,"Contrast point and uncertainty reconstructed from QR coefficients and independent covariance.")
        }
        if("post_minus_pre" %in% rownames(z$contrasts)){
          expected <- colMeans(z$contrasts[as.character(2021:2024),,drop=FALSE])-colSums(z$contrasts[as.character(2018:2019),,drop=FALSE])/3
          add(paste(b$outcome,name,"window_weights"),max(abs(expected-z$contrasts["post_minus_pre",]))<1e-12,"Four post years and three pre years, including the normalized 2020.")
        }
        for(nm in grep("^pre_",names(z$boots),value=TRUE)){
          bt <- z$boots[[nm]]
          add(paste(b$outcome,name,nm,"draw_accounting"),bt$status!="ok" || (bt$finite_draws==9999L && bt$invalid_draws==0L),"A successful pretest must retain all 9,999 draws; failures stay explicit.")
        }
      }
      if(!is.null(b$fits$CGBS)){
        z <- b$fits$CGBS; d <- z$collapsed
        oracle <- d[treated==1L,mean(post-pre)]-d[treated==0L,mean(post-pre)]
        add(paste(b$outcome,"CGBS_binary_oracle"),abs(oracle-z$summary$overall_att)<1e-8,"Unconditional aggregate reconciles with the difference in mean municipal changes.")
        add(paste(b$outcome,"CGBS_time_invariant_dose"),all(z$two_period[,uniqueN(D),by=id]$V1==1L),"Same exposure in both collapsed rows for each municipality.")
      }
      if(!is.null(b$fits$PPML)){
        good <- isTRUE(b$fits$PPML$convStatus)
        rows <- b$results[family=="PPML"]
        add(paste(b$outcome,"PPML_convergence_disclosure"),good || all(rows$status=="not_converged" & is.na(rows$estimate) & is.na(rows$p_value)),"A nonconverged count fit cannot supply an inferential estimate.")
      }
    }
    fwrite(rbindlist(checks),"tmp/veb_models_2026_10_26/model_algebra_validation.csv")
    '''
    subprocess.run(["Rscript", "-e", extract], cwd=ROOT, check=True)
    actual = pd.read_csv(WORK / "panel_validation_extract.csv", dtype={"cvegeo": "string", "cve_ent": "string"})
    raw = pd.read_csv(RAW, dtype="string", na_values=["#N/A"])
    substantive = [c for c in raw if not c.startswith("Unnamed:")]
    empty = raw[substantive].isna().all(axis=1)
    events = raw.loc[~empty, substantive].copy()
    events["year"] = pd.to_datetime(events.fecha).dt.year
    events["cvegeo"] = events.cve_edoINEGI.str.zfill(2) + events.cve_munINEGI.str.zfill(3)
    conflicting = events.groupby("id_evento").cvegeo.nunique(dropna=False)
    conflicting = set(conflicting[conflicting > 1].index)
    located = events.loc[events.cvegeo.notna() & ~events.id_evento.isin(conflicting)].copy()
    primary = located.cat_puesto1.eq("Alcalde(sa)").fillna(False)
    any_role = located[["cat_puesto1", "cat_puesto2", "cat_puesto3"]].eq("Alcalde(sa)").any(axis=1)
    severe = located.tipo_evento.isin(["Asesinato", "Atentado"])
    masks = {"mayor_attacks": primary & severe,
             "mayor_murders": primary & located.tipo_evento.eq("Asesinato").fillna(False),
             "all_political_events": pd.Series(True, index=located.index),
             "mayor_attacks_any_category": any_role & severe}
    check("source_blank_rows", empty.sum() == 374 and len(events) == 3005, "Pandas independently parses quoted missing tokens and retains every substantive record.")
    check("victim_event_unique", not events.duplicated(["id_evento", "id_victima"]).any(), "The source grain is a victim-event pair.")
    check("geography_conflicts", len(conflicting) == 1 and events.cvegeo.isna().sum() == 1, "One conflicting ID and one missing municipal code stay outside municipal aggregation.")
    check("panel_unique", not actual.duplicated(["cvegeo", "year"]).any(), "Unique municipality/year keys.")
    check("panel_balanced", len(actual) == 2478 * 8 and set(actual.year) == set(range(2018, 2026)), "Exactly eight supported calendar-year slots; no 2017 or 2026 zeros.")
    check("year_coverage_per_id", actual.groupby("cvegeo").year.nunique().eq(8).all(), "All catalogue identifiers retain the same eight years.")
    index = pd.MultiIndex.from_frame(actual[["cvegeo", "year"]])
    for outcome, mask in masks.items():
        selected = located.loc[mask & located.year.between(2018, 2025)]
        counts = selected.drop_duplicates(["id_evento", "cvegeo", "year"]).groupby(["cvegeo", "year"]).size()
        expected = counts.reindex(index, fill_value=0).to_numpy()
        check(f"{outcome}_source_reconstruction", np.array_equal(actual[outcome].to_numpy(), expected), "Every municipal-year count reconstructed from raw event IDs and the declared filter.")
        check(f"{outcome}_integers", actual[outcome].ge(0).all() and actual[outcome].mod(1).eq(0).all(), "No negative, fractional or missing event count.")
    fe = actual.loc[actual.included_fe]
    check("fe_sample_fixed", fe.cvegeo.nunique() == 1970 and fe.loc[fe.treated.eq(1)].cvegeo.nunique() == 258, "Same declared population across all outcomes and seven main years.")
    check("fe_no_past_only_or_cdmx", fe.past_only.eq(0).all() and fe.cve_ent.ne("09").all(), "Past-only recipients are not relabelled as never recipients; CDMX excluded.")
    check("control_dose_zero", fe.loc[fe.treated.eq(0), "dose"].eq(0).all(), "Never-recipient controls have dose zero.")
    check("treated_dose_positive", fe.loc[fe.treated.eq(1), "dose"].gt(0).all(), "Active recipients have finite positive baseline loss.")
    protected = json.loads((OUT / "protected_files_sha256.json").read_text())
    check("legacy_files_preserved", all(hashlib.sha256((ROOT / name).read_bytes()).hexdigest() == digest for name, digest in protected.items()), "Raw source, original fiscal/RD inputs, legacy estimates and manuscript SHA256 remain unchanged.")

    estimates = pd.read_csv(OUT / "all_estimates.csv")
    ref = estimates.loc[estimates.primary_test].copy()
    check("twelve_reference_tests", len(ref) == 12 and ref.groupby("outcome").size().eq(3).all(), "All four prespecified outcomes and all three reference model families are retained.")

    def holm(values, family_size):
        values = np.asarray(values, dtype=float)
        result = np.full(len(values), np.nan)
        order = np.where(np.isfinite(values))[0]
        order = order[np.argsort(values[order], kind="stable")]
        maximum = 0.0
        for rank, idx in enumerate(order):
            maximum = max(maximum, (family_size - rank) * values[idx])
            result[idx] = min(1.0, maximum)
        return result

    expected = holm(ref.p_for_adjustment.to_numpy(), 12)
    check("holm_primary_independent", np.allclose(expected, ref.p_holm_primary_12, equal_nan=True, atol=1e-12), "Independent Holm implementation across the twelve reference tests.")
    for _, block in estimates.groupby(["family", "spec_id", "contrast"], dropna=False):
        expected = holm(block.p_for_adjustment.to_numpy(), 4)
        check("holm_block_" + "_".join(map(str, block.iloc[0][["family", "spec_id", "contrast"]])),
              np.allclose(expected, block.p_holm_outcomes, equal_nan=True, atol=1e-12),
              "Four-outcome family preserved, including unavailable tests.")
    algebra = pd.read_csv(WORK / "model_algebra_validation.csv")
    checks.extend(algebra.to_dict("records"))
    table = pd.DataFrame(checks)
    table.to_csv(OUT / "independent_validation_checks.csv", index=False)
    summary = {"checks": len(table), "passed": int(table.passed.sum()),
               "failed": table.loc[~table.passed, "check"].tolist(),
               "raw_sha256": hashlib.sha256(RAW.read_bytes()).hexdigest()}
    (OUT / "independent_validation_summary.json").write_text(json.dumps(summary, indent=2) + "\n")
    print(json.dumps(summary, indent=2))
    if not table.passed.all():
        raise AssertionError("VEB extension validation failed. Inspect independent_validation_checks.csv.")


if __name__ == "__main__":
    main()
