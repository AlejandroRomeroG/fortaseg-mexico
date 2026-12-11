# Desaparicion FORTASEG

This project studies the fiscal, institutional, and public security consequences of FORTASEG and its disappearance in 2021. It retains separate exploratory local designs for assignment under the 2019 population rule and withdrawal after 2020. The latter compares changes on both sides of the 100,000-inhabitant threshold using the historical population in the 2020 rule. A causal interpretation still requires continuity of counterfactual changes and resolution of treatment histories and concurrent policies. The continuous-treatment withdrawal design remains complementary.

The threshold route uses historical CONAPO vintages, an outcome-blind RD gate, CNGMD mechanisms, co-treatment audits, and security outcomes. Fuzzy Wald ratios by receipt or dose remain descriptive because treatment histories and policies sharing the same population threshold are unresolved. CGBS/CCK estimates based on the 2020 allocation relative to pre-COVID non-FORTASEG revenue are retained as a separate analysis of the 2021 withdrawal.

## November 2026 CEM sensitivity

The optional CEM experiment compares the 2021 withdrawal estimates before selection, on the retained municipalities with equal weights, and with CEM weights. It covers the national sample and the eight high-coverage states, with separate analyses of annual allocation and the population-threshold design. The [analysis plan](Datos/metadata/cem_fortaseg_plan_2026_11_27.md) describes the matching rules. The [results and replication commands](output/cem_fortaseg_2026_11_27/RESULTADOS.md) document balance, effective sample sizes, prior changes and inference.

## Guanajuato synthetic difference-in-differences

The [municipal SDID experiment](output/guanajuato_sdid_2026_11_27/RESULTADOS.md) holds out 2019–2020, estimates the 2021–2024 spending difference, and refits each comparison after excluding its highest-weight donor. The [design note](Datos/metadata/guanajuato_sdid_2026_11_27.md) defines the cohorts, spending measure and uncertainty calculation.

The [cross-state replication](output/high_coverage_sdid_2026_11_27/RESULTADOS.md) applies the same design within each of the eight states above 35% coverage of municipality-years, including Guanajuato for comparison. Its [methods](Datos/metadata/high_coverage_sdid_2026_11_27.md) document the selection denominator and the comparisons possible with one or zero donors.

The [Tabasco 2022 audit](output/tabasco_2022_2026_11_28/RESULTADOS.md) traces the fiscal contrast to municipal payroll reporting and documents Jonuta's 2018 FORTASEG agreement. Tacotalpa is the sole eligible donor in the revised Tabasco comparison.

The [local projections DiD analysis](output/lp_did_2026_11_30/RESULTADOS.md) compares withdrawal estimates and held-out predictions with the synthetic design in the same states. It also studies first sustained assignment through 2020 using comparison municipalities with no prior assignment through each horizon.

The [covariate-adjusted LP-DiD analysis](output/lp_did_covariates_2026_11_30/RESULTADOS.md) examines conditional spending trends, held-out prediction and within-state support using municipal population and adult illiteracy in 2010.

## October 2026 LoTTA pilot

The exploratory pilot has two separate components: assignment-only models of
the historical 2019 and 2020 population rules, and known-cutoff LoTTA outcome
models for mean 2021--2022 minus mean 2019--2020. The latter estimates a change
in the discontinuity at 100,000 inhabitants. Attributing that change to
withdrawal still requires a counterfactual continuation restriction. State
random intercepts are a parametric extension, not cluster-robust inference.

The dated plan is `Datos/metadata/lotta_pilot_analysis_plan_2026_10_05.md`.
All ten assignment specifications and thirty outcome specifications retain
their attempts, posterior draws and convergence diagnostics. The independent
audit is `Codigo/tests/09_validate_lotta_pilot.R`. This optional MCMC pilot is
run explicitly rather than through the main cleaning pipeline:

```sh
# First installation only: local JAGS 4.3.2 and isolated R packages.
bash Codigo/00_setup/02_build_lotta_jags.sh
Rscript Codigo/00_setup/02_install_lotta_runtime.R

# Checkpoints reuse completed fits with matching data/code/model signatures.
Rscript Codigo/04_analysis/66_lotta_assignment_pilot.R
Rscript Codigo/05_figures_tables/66_lotta_assignment_diagnostics.R
Rscript Codigo/04_analysis/67_lotta_withdrawal_pilot.R --stage=all --workers=2
Rscript Codigo/05_figures_tables/67_lotta_withdrawal_diagnostics.R
Rscript Codigo/tests/09_validate_lotta_pilot.R
Rscript Codigo/05_figures_tables/68_lotta_pilot_figures_tables.R
```

The isolated library is `R_libs_lotta`; the native runtime is under
`tmp/lotta_runtime_build_2026_10_05/jags_runtime`. Version and source records
are in `Datos/metadata/lotta_runtime_2026_10_05.json`. Failed convergence and
predictive misfit must qualify interpretation. The assignment prior imposes
a positive jump; that constraint is not evidence that the RD is valid.
Generated results are documented in
`Datos/metadata/lotta_pilot_results_2026_10_05.md` separately from the existing
manuscript.

## September 2026 withdrawal extension

`Datos/metadata/rd_withdrawal_2021_results_memo.md` reports the new exploratory
difference-in-discontinuities analysis: mean 2021--2022 minus mean 2019--2020,
paired municipalities, a fixed population denominator, six outcomes, and
robust bias-corrected local linear inference. No reference reduced form passes
Holm across the six outcomes. SESNSP homicide has a nominal negative signal;
some state-clustered fuzzy normalizations pass their narrower six-outcome
blocks, but none passes adjustment across the full post-period specification
grid. These results do not establish a FORTASEG-specific causal effect.

The treatment-only audit of the alternative 50,000-person screen finds
imprecise first stages at all three fixed bandwidths; it does not proceed to
outcome selection. The dated plan, source hashes, complete estimates, sample
audits and independent validation suite are retained. Run this extension from
the existing model inputs with:

```sh
Rscript Codigo/03_build_panel/19_rd_withdrawal_inputs.R
Rscript Codigo/04_analysis/56_rd_withdrawal_2021.R
Rscript Codigo/04_analysis/57_rd_50k_assignment_gate.R
Rscript Codigo/tests/06_validate_rd_withdrawal_outputs.R
Rscript Codigo/05_figures_tables/58_rd_withdrawal_figures_tables.R
```

The LaTeX manuscript now distinguishes the withdrawal extension from the older
assignment and continuous-DiD exercises. Figures and tables are generated by
their source scripts; raw data and earlier model estimates are preserved.

The expanded online search recovered all five annual DOF rules and additional
official evaluation reports. The 2018 feasibility report documents historical
Excel files with complete eligibility scores for 2016--2018; those workbooks
have not yet been recovered. See `Datos/metadata/rd_research_2026_09_09_dof_refresh.md`,
`rd_online_assignment_search_2026_09_09.md`, and the unsent targeted-records
draft `rd_targeted_records_request_2026_09_09.md`. Downloads and source hashes
are retained under `Datos/raw/fortaseg/rd_research_2026_09_09/`.

Updated manuscript: `output/pdf/fortaseg_rd_withdrawal_update.pdf`.
Compilation and visual QA: `Datos/metadata/rd_withdrawal_pdf_qa.md`.

## Extended causal-design audit and CNGMD follow-up

The follow-up distinguishes the total FORTASEG package from its cash component.
Police and civic-justice activities financed through the grant can be mechanisms
of withdrawal; their existence is not automatically an external confounder.
The local difference-in-discontinuities remains conditional on the evolution
of the threshold discontinuity under continuation. See
`Datos/metadata/rd_identification_referee_2026_09_09.md`.

Script 60 estimates annual changes in the discontinuity using balanced
2017--2024 samples and a joint state-clustered RBC covariance matrix. HonestDiD
relative-magnitude sensitivity targets mean 2021--2022 minus 2020. All six
Bonferroni confidence sets include zero at the examined sensitivity values;
at Mbar=0.5 all marginal 95% sets also include zero. This sensitivity quantifies
counterfactual drift; it does not validate RD continuity or instrument exclusion.

New official CNGMD 2025 microdata add security budgets for 2023--2024 and
personnel, CUP and unique people trained in 2024. None of the six main
mechanism estimates or the 36 predeclared post-period specifications excludes
zero at the nominal 5% level. Fiscal coverage and a published Escuinapa budget
anomaly limit interpretation. The exhaustive leave-one-municipality-out budget
diagnostic is retained separately and does not replace the reference estimate.

```sh
Rscript Codigo/04_analysis/60_rd_event_sensitivity.R
Rscript Codigo/tests/08_validate_rd_event_sensitivity.R
Rscript Codigo/05_figures_tables/60_rd_event_sensitivity_figures.R
Rscript Codigo/03_build_panel/62_rd_cngmd2024_inputs.R
Rscript Codigo/04_analysis/63_rd_cngmd2024.R
Rscript Codigo/04_analysis/65_rd_cngmd_budget_influence.R
Rscript Codigo/tests/07_validate_rd_cngmd2024.R
Rscript Codigo/05_figures_tables/64_rd_cngmd2024_figures.R
```

Plans, full results and sources: `Datos/metadata/rd_event_sensitivity_*`,
`rd_cngmd2024_*`, and `new_mechanisms_2026_09_09/source_comparability_note.md`.
The population-vintage bridge is a treatment-only diagnostic, not a new
instrument for abolition; the prior-assignment-guaranteed subgroup has only
three municipalities below the 2020 threshold.

Latest manuscript: `output/pdf/fortaseg_rd_causal_design_update.pdf`.
The earlier withdrawal PDF remains available as an intermediate version.

## Current Status

- The local project structure has been inspected.
- The thesis in `Literatura/` has been read and summarized in `Literatura/notas_tesis_torres_guevara.md`.
- Raw data files have been organized under `Datos/raw/`.
- Cleaning scripts in `Codigo/02_clean/` build the source-specific processed tables used by the active model inputs: crosswalks, CONAPO, INPC deflators, FORTASEG, SESNSP crime, INEGI mortality, EFIPEM, and FORTAMUN.
- The FORTASEG cleaner now also writes a treatment audit by year and a 2020 program-level financial audit, separating allocation/convened amounts from modified, committed, accrued, and paid amounts where those fields are observed.
- The eligibility reconstruction documents every annual rule. It exactly reproduces the 252-beneficiary 2019 union using historical CONAPO population and the official SESNSP component rosters; the 2020 population component independently recovers 238 of 286 beneficiaries with no false positives and isolates the remaining 48 cases for archival review.
- `Codigo/03_build_panel/10_build_analysis_panel.R` builds the municipality-year analysis panel and the pre-2021 FORTASEG dependency exposure.
- `Codigo/03_build_panel/18_fiscal_adjustment_pivot.R` builds the fiscal adjustment panel and the manual public-security spending definitions used by the main models.
- The fiscal-adjustment builder also writes measurement audits for the security-spending outcome, including zero gross spending, positive spending, and allocation-net negative values by period and year.
- `Codigo/04_analysis/24_cgbs_continuous_did.R` estimates the complementary continuous-treatment DiD using the Callaway--Goodman-Bacon--Sant'Anna (CGBS) framework and the data-adaptive CCK estimator implemented by `contdid`. It reports the dose-specific level-effect curve `ATT(d|d)`, the overall `ATT^{loc}`, and an aggregate level-effect event study.
- `Codigo/04_analysis/25_main_models.R` retains the earlier linear continuous-treatment TWFE specifications as non-primary benchmarks, together with historical reliance, the extensive/intensive decomposition, pass-through in per-capita pesos, PPML for recorded retail-drug counts, and the recorded-crime outcome family.
- The TWFE benchmark script also estimates a recorded-crime outcome family so the retail-drug result is reported alongside homicide, femicide, extortion, kidnapping, vehicle theft, and total recorded offenses with within-family p-value adjustments. Business robbery is attempted but currently logged as non-estimable because that panel variable is constant.
- `Codigo/04_analysis/35_robustness_agenda.R` implements the retained robustness checks for the TWFE benchmark: recipient-history balance, exposure support and state-leverage diagnostics, top-exposure trimming/winsorization, population weights, state-clustered inference, state wild-cluster bootstrap, leave-one-state-out diagnostics, baseline covariates interacted with year, pretrend-power diagnostics, PPML count models, and Rambachan-Roth/HonestDiD sensitivity using the direct 2020 loss.
- `Codigo/05_figures_tables/26_main_model_figures.R` and `Codigo/05_figures_tables/36_robustness_figures.R` generate retained PNG figures and LaTeX tables from the model outputs.
- The models read direct inputs only from `Datos/model_inputs/`. `Datos/processed/` is treated as build cache and diagnostics, not as the model-facing data layer.
- The main remaining administrative gaps are criterion values for the evaluated universe, special-selection reasons, exceptions, allocation stages, and municipal coparticipation deposits/execution. The 2020 rule joins component sets rather than defining an overall score or ranking. Historical population and beneficiary rosters already support the population-threshold analysis; the older `fortaseg_2020_eligibility_rd_blockers.csv` is an administrative-file inventory and must not be read as evidence that the statutory population cutoff is missing.
- The 2019 temporal extension uses monthly INEGI/SESNSP outcomes. Its predeclared April--June contrast is null in both homicide sources. A negative fourth-quarter pattern is stable to state exclusions and wild-cluster inference but remains post hoc and does not survive Holm across the full quarterly scan; it is a replication hypothesis, not the headline result.

## Folder Structure

The existing local folder uses `Codigo/` without an accent, so the project preserves that name.

```text
DesaparicionFORTASEG/
+-- Codigo/                  # setup, downloads, cleaning, analysis, figures, tests
+-- Datos/
|   +-- raw/                 # immutable archived sources, including official replies
|   +-- intermediate/
|   +-- model_inputs/        # direct estimation inputs
|   +-- processed/           # build cache, diagnostics and estimates
|   +-- metadata/            # plans, source records, audits and organization manifest
+-- Literatura/              # papers and reading notes
+-- LaTeX/                   # manuscript, bibliography, tables and figures
+-- output/                  # final reports and dated analysis deliveries
+-- R_libs/                  # active R dependencies
+-- R_libs_lotta/            # isolated LoTTA dependencies
+-- tmp/
    +-- logs/                # historical execution logs, grouped by topic
    +-- auditorias/          # historical checks and auxiliary scripts
    +-- documentos/          # PDF builds, rendered pages and visual QA
    +-- fuentes/             # extracted questionnaire text
    +-- exploracion/         # exploratory graphics
    +-- ...                  # active, path-sensitive runtimes and workspaces
```


### Workspace organization (2026-10-27)

The cleanup retained the project location and all production code, estimation
inputs, estimates and runtime paths. Official replies now live in
`Datos/raw/fortaseg/respuestas_secretariado_2026_07_29/`. Historical scratch
files are grouped under `tmp/`; active LoTTA sources/JAGS, the notebook virtual
environment, and the working directories consumed by scripts remain at their
existing paths. `LaTeX/main.bbl` remains available; earlier compiler auxiliaries
are archived in `tmp/documentos/latex_raiz/`.

Exact duplicate downloads and temporary PDF/PNG copies were moved to the
user's Trash after SHA-256 verification against retained files. The two other
PDFs from Downloads are grouped in `../Documentos/`. CSV/Parquet pairs, raw
source archives and versioned analytical results are retained deliberately.
See `Datos/metadata/organizacion_2026_10_27/` for the movement manifest,
integrity checks and recovery locations. Historical generated manifests keep
their original path strings; the movement manifest resolves those locations.

## Complementary Continuous-Treatment Design

The preferred exposure measure is:

```text
D2020_m = FORTASEG_m,2020 /
          mean over t = 2017,...,2019 of
          (TotalMunicipalRevenue_mt - FORTASEG_mt)
```

The variable is scaled in percentage points for estimation. Municipalities that never received FORTASEG during 2016-2020 are assigned direct-loss exposure equal to zero. Municipalities that received FORTASEG in earlier years but not in 2020 are documented as past-only recipients and excluded from the preferred direct-loss sample.

The preferred estimator is the Callaway--Goodman-Bacon--Sant'Anna continuous-treatment DiD implemented with the data-adaptive CCK procedure in `contdid::cont_did()`. For each outcome, the sample is balanced annually over all eight years from 2017 through 2024, then collapsed to two equally long periods: the mean for 2017--2020 and the mean for 2021--2024. The comparison group is municipalities that never received FORTASEG during 2016--2020; 2020 recipients have a strictly positive, time-invariant direct-loss dose.

The primary dose-specific estimand is `ATT(d|d)`: the level effect of dose `d` relative to zero for municipalities observed at dose `d`, identified under standard parallel trends in untreated potential outcomes. The scalar summary is

```text
ATT^{loc} = E[ATT(D|D) | D > 0],
```

the average level effect over the positive-dose distribution. On the same balanced sample, this summary equals the positive-dose-versus-zero binary DiD. The reported curve uses uniform confidence bands and emphasizes the interior p5--p95 support of the positive dose.

The accompanying event study aggregates level effects across all positive doses, uses 2020 as the reference year, and reports pointwise and simultaneous multiplier-bootstrap intervals. The derivative/ACRT output is retained only as an exploratory diagnostic: a causal response interpretation requires the stronger parallel-trends restriction discussed by CGBS and is not a primary estimand.

The CCK branch in `contdid` 0.1.0 does not support covariates or state-year fixed effects. The pre/post difference removes time-invariant municipal levels, but it does not reproduce adjustment for state-year shocks. `Codigo/04_analysis/25_main_models.R` retains the earlier linear TWFE specification with municipality and state-year fixed effects as a clearly labeled benchmark, not as the principal continuous-DiD estimator.

## Main Outcome Families

1. Fiscal outcomes: the retained model table currently focuses on conservative broad municipal public-security spending per capita and pass-through/substitution specifications for gross security spending, allocation-net security spending, non-security spending, total municipal budget, own-source revenue, broad federal transfers, and FORTAMUN paid in per-capita pesos.
2. Institutional capacity outcomes: police personnel, vehicles, equipment, training, control de confianza, emergency systems, and related CNGMD measures. This family is active in the threshold-RD mechanism audit, but none of its seven confirmatory measures survives Holm.
3. Crime outcomes: SESNSP municipal crime incidence and INEGI mortality-based homicides.

Crime outcomes are treated as downstream and interpreted cautiously because reported crime reflects underlying activity, enforcement, and registration behavior. Narcomenudeo remains a central administrative outcome, but its aggregate CGBS pretrend test also rejects ($p=0.014$), and PPML count models do not confirm the positive rate pattern.

## Reproducibility Plan

- Keep raw files unchanged in `Datos/raw/`.
- Save cleaned but source-specific files in `Datos/processed/` as rebuildable cache.
- Save only direct model inputs in `Datos/model_inputs/`.
- Record source URLs, download dates, and cleaning notes in `Datos/metadata/`.
- Use project-root-relative paths in code.
- Prefer R for the empirical workflow and use Python only where it is clearly better for scraping, downloads, or file parsing.
- Make scripts idempotent and modular.

## R Pipeline

Run the full cleaning and audit pipeline with:

```bash
Rscript Codigo/99_run_all.R
```

After estimation, validate the CGBS output contracts, numerical oracle, balanced samples, support, confidence bands, event-study normalization, and package configuration with:

```bash
Rscript Codigo/tests/01_validate_cgbs_outputs.R
```

The current R scripts are:

- `00_setup/01_inventory.R`: raw data inventory.
- `02_clean/02_crosswalks_conapo_deflators.R`: INEGI 2020 municipal crosswalk, CONAPO population/marginalization, and INPC deflators.
- `02_clean/03_fortaseg.R`: FORTASEG allocations and 2020 subprogram detail.
- `02_clean/24_fortaseg_eligibility_reconstruction.R`: annual eligibility formula inventory, exact 2019 set-union reconstruction, 2020 population-rule lower bound, validation metrics, and unresolved special-selection roster.
- `02_clean/04_sesnsp_crime.R`: SESNSP municipal crime outcomes. Nonmunicipal aggregate/unspecified rows such as `No Especificado` and `Otros Municipios` are excluded from the municipality-year outputs and saved separately in `Datos/processed/sesnsp_crime/`.
- `02_clean/05_mortality.R`: INEGI homicide mortality outcomes. Occurrence/residence panels are restricted to 2012-2024; deaths with occurrence years outside that window or unknown year codes are preserved in excluded parquet outputs.
- `02_clean/06_efipem.R`: EFIPEM municipal fiscal summaries.
- `02_clean/07_ramo33_fortamun.R`: Ramo 33/FORTAMUN municipal outputs. `Gobierno de la Entidad` and state-total codes are excluded from the municipal panel and saved separately.
- `02_clean/23_fortaseg_2020_eligibility.R`: optional status/ingest script for the still-missing FORTASEG 2020 eligibility universe, ranking, cutoff, and exceptions. It is not part of `99_run_all.R` until an official source file is obtained.
- `03_build_panel/10_build_analysis_panel.R`: analysis-ready municipality-year panel under `Datos/processed/analysis/` and `Datos/model_inputs/`, including FORTASEG dependency, treatment-period indicators, fiscal variables, FORTAMUN, SESNSP crime outcomes, INEGI homicide outcomes, and SESNSP measurement/cobertura audits.
- `03_build_panel/18_fiscal_adjustment_pivot.R`: fiscal-adjustment panel and cleaner public-security spending definitions under `Datos/processed/analysis/`, `Datos/processed/efipem/`, and `Datos/model_inputs/`.
- `04_analysis/24_cgbs_continuous_did.R`: preferred CGBS/CCK continuous-treatment DiD, overall `ATT^{loc}`, `ATT(d|d)` curve, aggregate event study, and sample/validation outputs under `Datos/processed/models/main_cgbs_*`.
- `04_analysis/25_main_models.R`: non-primary linear TWFE benchmark, historical-reliance comparison, extensive/intensive decomposition, pass-through, crime-family, and PPML outputs under `Datos/processed/models/`.
- `04_analysis/35_robustness_agenda.R`: robustness outputs under `Datos/processed/models/`.
- `04_analysis/47_fuzzy_rd_population_gate.R`: outcome-blind population-score contract, first stages, density and predetermined balance.
- `02_clean/49_population_threshold_policy_confounders.R`: inventory and direct audits of policies sharing the 100,000-person threshold.
- `04_analysis/50_rd_did_mechanisms_outcomes.R`: threshold reduced forms for CNGMD mechanisms and annual security outcomes.
- `04_analysis/52_population_threshold_cotreatment_audit.R`: MNPJC/PUMOT/state-law proxy and equivalence audit; the exclusion restriction remains `not_cleared`.
- `04_analysis/53_rd_temporal_2019.R`: frozen monthly/quarterly timing design, falsifications and Q2 confirmatory family.
- `04_analysis/54_rd_temporal_q4_exploration.R`: explicitly post-hoc Q4 placebos, state exclusions and wild-cluster bootstrap.
- `05_figures_tables/26_main_model_figures.R`: main-model PNG figures and LaTeX tables under `LaTeX/figures/models/` and `LaTeX/tables/`.
- `05_figures_tables/36_robustness_figures.R`: robustness PNG figures and LaTeX tables under `LaTeX/figures/models/` and `LaTeX/tables/`.
- `05_figures_tables/51_rd_figures.R` and `55_rd_temporal_figures.R`: threshold and temporal figures.
- `tests/05_validate_fortaseg_eligibility_reconstruction.R`: formula-weight, roster, key, threshold, and selection-match checks.
- `tests/03_validate_rd_outputs.R` and `04_validate_rd_temporal_outputs.R`: reproducible RD validation suites.

`02_clean/08_cngmd.R` is part of the current pipeline in targeted `threshold_cotreatments` mode. `03_build_panel/09_audit_processed_data.R` remains available for broader source audits but is not needed by the model pipeline.

The active causal workflow is deliberately narrow: the primary estimand is the reduced-form local effect of crossing the 100,000-person policy threshold. Annual receipt/dose Wald ratios remain descriptive because treatment paths reverse and co-treatments at the same cutoff are unresolved. CGBS/CCK, TWFE, pass-through, PPML, and crime-family models remain complementary diagnostics for the 2021 withdrawal rather than substitutes for the threshold design.

The fiscal-adjustment pivot revealed an important measurement issue: the earlier broad EFIPEM security keyword measure can include lines related to `seguridad social` and can mix hierarchy levels. The active pipeline uses an auditable manual dictionary of partida/subpartida-level EFIPEM descriptions. The three fiscal security definitions are: `seguridad pública núcleo`, `seguridad pública amplia conservadora`, and `seguridad pública extendida para sensibilidad`.

The fiscal panel also includes a diagnostic allocation-net security measure that subtracts annual FORTASEG allocation from gross public-security spending. This is not a clean own-source spending measure; it is used to show that the current data cannot fully decompose federal grant financing, matching contributions, execution, and municipal effort. For 2020, the DOF lineamientos required coparticipation equal to 20 percent of the assigned amount, so the panel also stores the derived required matching obligation. This is not observed paid or executed coparticipation.

The 2016 treatment repair is complete: the allocation panel combines the 300-municipality principal list with all 84 complementary awards tied to pending SUBSEMUN 2015 resources. Seventy-six overlap and eight are additional, yielding 308 unique recipients.

`Codigo/04_analysis/24_cgbs_continuous_did.R` requires `contdid` 0.1.0 and its `npiv` dependency for the data-adaptive CCK estimator. `Codigo/04_analysis/35_robustness_agenda.R` requires `HonestDiD` for the Rambachan-Roth sensitivity exercise and `fwildclusterboot` for state wild-cluster bootstrap inference. The current local setup searches `R_libs/` before the default R library paths. For external replication, install the core packages listed in `Codigo/utils/00_helpers.R`, plus `contdid` 0.1.0, `npiv`, `fixest`, `ggplot2`, `scales`, `HonestDiD`, and `fwildclusterboot`.

## Next Data Request

The next high-value request to SESNSP/SSPC is the full annual FORTASEG administrative record for every active program year, 2016--2020. The request now asks for two linked pieces each year: the rules, formulas, criteria, workbooks, scripts, ranking/cutoff fields, exceptions, and rule-application files used to choose beneficiary municipalities; and the raw allocation/execution data used to record authorized, convened, modified, committed, accrued, paid, executed, reimbursed, subprogram, physical-target, and coparticipation amounts.

The complete 2020 evaluated universe remains the most important single missing file for identification: beneficiaries and nonbeneficiaries, formula components, score or ranking, cutoff, exceptions, allocation stages, and observed coparticipation could enable a local cutoff or fuzzy RD-style design around the beneficiary threshold. If the agency confirms that no scalar index, ranking, or cutoff existed, the fallback is to request the rule-application workbook that generated the final set of 286 beneficiaries. The 2016--2020 raw files validate the historical-reliance exposure, recipient-history classifications, the ordinary and complementary 2016 lists, and the missing complete 2019 base-data workbook or equivalent administrative extract.

The copy-paste request package is in `Datos/metadata/fortaseg_2020_official_request_package.md`; the technical schema is documented in `Datos/metadata/fortaseg_2020_eligibility_rd_request.md`; and the older historical draft remains in `Datos/raw/fortaseg/round6_official_sources/pnt_sipot/official_request_drafts.md`.

The optional intake script `Codigo/02_clean/23_fortaseg_2020_eligibility.R` now prepares the project for that response. It writes missing-source diagnostics for the 2020 eligibility file and inventories any files placed under `Datos/raw/fortaseg/official_response_2016_2020/` or `Datos/raw/fortaseg/official_response_successors_2021/`. Those historical/successor inventories are intake diagnostics only; the active models should not change until the files are manually harmonized and audited.

## Design Discipline

The identification strategy is promising but fragile. FORTASEG selection was not random, 2021 coincides with pandemic-related shocks, and high-dependence municipalities may have been on different pre-existing trajectories. Event-study diagnostics and robustness checks are central to the project, not optional.
