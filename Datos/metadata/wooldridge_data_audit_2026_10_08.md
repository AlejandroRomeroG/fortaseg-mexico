# Wooldridge pilot: audit of samples and pre-2017 covariates

Audit date: 2026-10-08. This audit reads existing model inputs and CGBS outputs; it estimates no outcome model and changes no data, previous results, or manuscript. All numerical findings below were computed directly from those files. The recommendations precede the new pilot's outcome estimates.

## Recommended data contract

**Pilot decision, fixed before estimation:** the parent analysis selected the three-variable fiscal-capacity set (log population, normalized marginalization, and log(1 + real revenue per capita), all from 2015). All four pilot specifications will use its common sample: 1,673 municipalities with 247 recipients for spending and 1,970 with 258 recipients for recorded drug offenses. This is an explicit restriction of the target recipient population. The two-variable option below records the audit's sample-preserving alternative; it is not an additional fitted specification. See `Datos/metadata/wooldridge_pilot_analysis_plan_2026_10_08.md`.

Use the outcome-specific CGBS municipality IDs, the same annual outcomes in 2017–2024, and the same time-invariant dose `fortaseg_2020_loss_revenue_pre_covid_pct`. Do not replace them with the longer and partly unbalanced 2015–2025 benchmark samples of scripts 25/35/45. The two outcomes are `log1p_security_public_broad_expenditure_real_2020_pc` and `sesnsp_narcomenudeo_rate_100k`.

For a small adjustment set that retains every original CGBS recipient, use log population in 2015 and the normalized marginalization index in 2015. Both should be constructed from the 2015 row, never from the separate `*_2020` columns. The only missing value in either sample is marginalization for control municipality 23011, Puerto Morelos. A complete-case rule for these two covariates yields 1,776 municipalities for spending and 2,349 for recorded drug offenses, while preserving all 250/262 recipients. The unconditional comparator should also be shown on these same samples.

A third, substantively motivated candidate is `log1p(homicide_occurrence_deaths_rate_100k)` from 2015: this is complete in both samples and addresses baseline violence. Choosing it must be based on the identification model before looking at pilot effects. It is not required to preserve sample coverage. The raw rate has a large upper tail among controls (maximum 803.96 per 100,000); a predetermined `log1p` transformation avoids assigning that point a linear influence proportional to the untransformed rate. This does not fix outcome or assignment endogeneity.

Log(1 + real revenue per capita in 2015) is useful for fiscal capacity but should be an explicit sample sensitivity if preserving the original recipient population is the priority. Requiring it loses three spending recipients and four drug-offense recipients, along with many controls. Using outcome-specific 2015 levels as primary controls is particularly costly for narcomenudeo because baseline reporting is missing for 535 controls. Do not recode these missing outcomes to zero or select a richer set because its pretrend test passes.

These covariates have **reference year 2015**, strictly before the 2017–2024 outcome window. This does not establish that all currently used source vintages were published before 2017. Current CONAPO historical projections and harmonized geography are retrospective inputs. The population builder can fall back to INEGI 2020; importantly, **none of the CGBS municipality IDs uses that fallback in its 2015 row**. All are `population_source == "conapo_projection"`. The fallback applies to three municipalities elsewhere in the full model panel.

## Exact reconstruction of the CGBS samples

The fiscal model panel contains 27,258 municipality-year rows, 229 columns, 2,478 municipalities, and annual rows for 2015–2025. The time-varying-treatment input has the same rows and keys and 32 columns. Both are unique by municipality-year; no duplicate key was found.

Reconstruct script 24 as follows:

1. Normalize municipality IDs to five-character strings and state IDs to two-character strings.
2. Retain `fortaseg_received_2020 == 1` or `fortaseg_never_2016_2020 == 1`; exclude past-only recipients.
3. Restrict years to 2017–2024 and require a finite `fortaseg_2020_loss_revenue_pre_covid_pct`. Check that group and dose metadata are constant within municipality, with zero dose for never recipients and positive dose for 2020 recipients.
4. Separately for each outcome, require exactly eight annual rows, eight distinct years, and a finite outcome in every year.
5. Compare the recovered IDs with `main_cgbs_collapsed_panel.csv` by outcome. The `id` column in that file is assigned separately within each outcome and is not a cross-outcome key; join by `cvegeo` and, where relevant, `outcome`.

| Outcome | Original N | Recipients | Controls | States | ID comparison |
|---|---:|---:|---:|---:|---|
| Security spending | 1,777 | 250 | 1,527 | 31 | Exact equality |
| Recorded drug offenses | 2,350 | 262 | 2,088 | 31 | Exact equality |

Recomputed dose and mean outcomes for 2017–2020 and 2021–2024 match the stored collapsed values to floating-point/CSV precision: maximum absolute discrepancy is 5.33e-15 for spending and 5.12e-13 for the drug-offense outcome. This verifies data reconstruction, not causal identification.

## Missingness and alternative common samples

Missing values below refer to the original CGBS samples. Entries show recipients / controls.

| 2015 covariate | Spending missing | Drug-offense sample missing |
|---|---:|---:|
| Log population | 0 / 0 | 0 / 0 |
| Normalized marginalization | 0 / 1 | 0 / 1 |
| Log(1 + real revenue per capita) | 3 / 101 | 4 / 376 |
| Log(1 + security spending per capita) | 3 / 101 | 4 / 376 |
| Recorded drug-offense rate | 0 / 436 | 0 / 535 |
| Homicide occurrence rate | 0 / 0 | 0 / 0 |

| Covariate set | Spending N (recipients / controls) | Drug-offense N (recipients / controls) |
|---|---:|---:|
| Population + marginalization | 1,776 (250 / 1,526) | 2,349 (262 / 2,087) |
| Above + homicide rate or its log1p transform | 1,776 (250 / 1,526) | 2,349 (262 / 2,087) |
| Population + marginalization + revenue | 1,673 (247 / 1,426) | 1,970 (258 / 1,712) |
| Above + own 2015 outcome | 1,673 (247 / 1,426) | 1,491 (258 / 1,233) |

The recipients lost by requiring revenue are 12038, 12055 and 31041 in both outcomes, plus 12029 in the drug-offense sample. Missing revenue is concentrated geographically: the drug-offense sample loses 180 municipalities in Puebla, 59 in Guerrero and 56 in Oaxaca, among other states. Thus, attrition is not merely a small random reduction in N.

The 2015 security-spending baseline also contains many observed zeros: 50/765 recipients/controls in the original spending sample and 55/902 in the drug-offense sample. Preserve the distinction between a finite reported zero and missing fiscal coverage. In the full 2015 baseline no finite total revenue is nonpositive, and no finite broad-security-spending value is negative. These checks do not prove that a reported zero is a complete measurement of municipal security activity.

## Population support: serious extrapolation risk

These summaries use the original CGBS IDs and population with reference year 2015.

| Outcome/group | Minimum | Median | Maximum |
|---|---:|---:|---:|
| Spending recipients | 48,177 | 157,016.5 | 1,713,207 |
| Spending controls | 90 | 9,815 | 90,321 |
| Drug-offense recipients | 48,177 | 157,016.5 | 1,713,207 |
| Drug-offense controls | 90 | 10,133.5 | 92,271 |

- Spending: 218/250 recipients (87.2%) exceed the national maximum population of controls. The min–max overlap is only 48,177–90,321.
- Drug offenses: 225/262 recipients (85.9%) exceed that maximum. The min–max overlap is only 48,177–92,271.
- Relative to the range of controls **within the same state**, 239/250 and 249/262 recipients lie outside the range or have no controls in their state. These counts remain unchanged under the population + marginalization complete-case sample.
- The original spending sample has no controls in Baja California (state 02; five recipients) or Puebla (state 21; eight recipients). The drug-offense sample has no controls in Baja California. All samples here span 31 states.
- Under the population + marginalization sample, 1,450/1,526 spending controls and 1,981/2,087 drug-offense controls also fall outside the recipient population range.

These min–max diagnostics are necessary-support checks, not proof of joint overlap in the covariate vector. They show that adding population interactions to a national parametric equation depends substantially on extrapolation. State-year fixed effects remove common state-year shocks but do not create comparable controls for large recipients. The extensive effect in a state containing only recipients is absorbed by state-year effects within that state; any standardized overall effect for those recipients borrows common model restrictions from other states. A support restriction would change the target population drastically and must not be introduced as a significance-driven rescue.

## Provenance and reproducible read-only check

Construction sources: `Codigo/04_analysis/24_cgbs_continuous_did.R` (sample contract), `Codigo/04_analysis/44_timevarying_fortaseg_treatment.R` (2015 baseline definitions), `Codigo/04_analysis/45_dml_timevarying_contdid_experiment.R` (use of those baseline covariates), `Codigo/03_build_panel/10_build_analysis_panel.R` (population source and marginalization joins), `Codigo/02_clean/02_crosswalks_conapo_deflators.R` (CONAPO projection and `imm_dp2_2015.csv` input), and `Codigo/03_build_panel/18_fiscal_adjustment_pivot.R` (security-spending measure).

The following code reads files and prints diagnostics only; do not source scripts 24/44/45, which rebuild or estimate outputs.

```r
.libPaths(c("R_libs", .libPaths()))
library(arrow)
library(data.table)
p <- as.data.table(read_parquet("Datos/model_inputs/fiscal_adjustment_panel.parquet"))
p[, cvegeo := sprintf("%05d", as.integer(cvegeo))]
p[, cve_ent := sprintf("%02d", as.integer(cve_ent))]
stopifnot(anyDuplicated(p[, .(cvegeo, year)]) == 0L)
cg <- fread("Datos/processed/models/main_cgbs_collapsed_panel.csv",
            colClasses = c(cvegeo = "character", cve_ent = "character"))
b <- p[year == 2015L, .(
  cvegeo, population_source, pop15 = population,
  logpop15 = log(population), marg15 = marginalization_index_normalized,
  logrev15 = fifelse(is.finite(total_revenue_real_2020) &
                    total_revenue_real_2020 >= 0 & population > 0,
                    log1p(total_revenue_real_2020 / population), NA_real_),
  sec15 = log1p_security_public_broad_expenditure_real_2020_pc,
  narco15 = sesnsp_narcomenudeo_rate_100k,
  hom15 = homicide_occurrence_deaths_rate_100k
)]
stopifnot(anyDuplicated(b$cvegeo) == 0L)
for (y in unique(cg$outcome)) {
  d <- p[(fortaseg_received_2020 == 1L | fortaseg_never_2016_2020 == 1L) &
           year %in% 2017:2024 & is.finite(fortaseg_2020_loss_revenue_pre_covid_pct)]
  ids <- d[, .(n = .N, ny = uniqueN(year), finite = all(is.finite(get(y)))),
           by = cvegeo][n == 8L & ny == 8L & finite, cvegeo]
  old <- cg[outcome == y]
  stopifnot(setequal(ids, old$cvegeo))
  z <- merge(old[, .(cvegeo, cve_ent, treated, dose, pre_outcome, post_outcome)],
             b, by = "cvegeo", all.x = TRUE)
  stopifnot(nrow(z) == nrow(old), all(z$population_source == "conapo_projection"))
  new <- d[cvegeo %in% ids, .(
    pre_new = mean(get(y)[year <= 2020]),
    post_new = mean(get(y)[year >= 2021]),
    dose_new = first(fortaseg_2020_loss_revenue_pre_covid_pct)), by = cvegeo]
  q <- merge(z, new, by = "cvegeo")
  stopifnot(max(abs(q$dose - q$dose_new)) < 1e-10,
            max(abs(q$pre_outcome - q$pre_new)) < 1e-10,
            max(abs(q$post_outcome - q$post_new)) < 1e-10)
  cat("\n", y, "\n")
  print(rbindlist(lapply(c("logpop15", "marg15", "logrev15", "sec15", "narco15", "hom15"),
    function(v) z[, .(variable = v, n = .N, missing = sum(!is.finite(get(v)))), by = treated])))
  for (vset in list(c("logpop15", "marg15"),
                   c("logpop15", "marg15", "logrev15"),
                   c("logpop15", "marg15", "logrev15",
                     if (grepl("security", y)) "sec15" else "narco15"))) {
    keep <- Reduce(`&`, lapply(vset, function(v) is.finite(z[[v]])))
    print(z[keep, .(n = .N, recipients = sum(treated), controls = sum(1L - treated))])
  }
  print(z[, .(minimum = min(pop15), median = median(pop15), maximum = max(pop15)), by = treated])
  cr <- range(z[treated == 0L, pop15])
  cat("Recipients outside national control range:",
      z[treated == 1L, sum(pop15 < cr[1] | pop15 > cr[2])], "\n")
  st <- z[, .(nt = sum(treated == 1L), nc = sum(treated == 0L),
              cmin = if (any(treated == 0L)) min(pop15[treated == 0L]) else NA_real_,
              cmax = if (any(treated == 0L)) max(pop15[treated == 0L]) else NA_real_), by = cve_ent]
  zs <- merge(z, st, by = "cve_ent")
  cat("Recipients outside own-state control range or without controls:",
      zs[treated == 1L, sum(is.na(cmin) | pop15 < cmin | pop15 > cmax)], "\n")
  print(st[nc == 0L])
}
```

SHA-256 of inspected inputs:

| File | SHA-256 |
|---|---|
| `Datos/model_inputs/fiscal_adjustment_panel.parquet` | `1522a4515df9120c5936750bf114a0e41fe42cc08a98beacb8f9fcf330b6905e` |
| `Datos/model_inputs/fortaseg_timevarying_treatment_panel.parquet` | `8eeb9298cf3658a112621aaba663da44669a847253ee3a1c4a3609d45a2b9a21` |
| `Datos/processed/models/main_cgbs_collapsed_panel.csv` | `d901da400386d06d71ff2bf47068f34a4034ca4bc146a71e2a6cafdcd0df1c9d` |
| `Codigo/04_analysis/24_cgbs_continuous_did.R` | `0bbb6ecaa61aa25e7776142eafff832107e69285595561f9be201d4ce424cb29` |
| `Codigo/04_analysis/44_timevarying_fortaseg_treatment.R` | `c66195b8072c543cfd290ea473a190b712dbf24fb043fca34f544559430383dc` |
