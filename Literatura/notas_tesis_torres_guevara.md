# Notes on Torres Guevara (2022)

Source file: `Literatura/MA Thesis final draft - Torres Guevara.pdf`

## Bibliographic Record

- Title on cover: **Local Security Spending and the Presence of Criminal Groups in Mexico**
- Running/header title: **Local Security Funding and the Presence of Criminal Groups in Mexico**
- Author: Angel Torres Guevara
- Institution: The University of Chicago, Master of Arts Program in the Committee on International Relations
- Date: August 2022
- Faculty advisor: Fernanda Sobrino Macias
- Preceptor: Burcu Pinar Alakoc
- Length: 26 PDF pages, including references

## Core Research Question

The thesis asks: **What is the effect of local public security spending on the presence of criminal organizations and violence in Mexico?**

It uses the implementation of FORTASEG in 2016 as the empirical setting. The paper treats the program as a federal subsidy that increased municipal security resources and estimates whether municipalities receiving FORTASEG diverged from non-recipient municipalities in:

1. the number of organized criminal groups present in the municipality; and
2. homicide rates per 100,000 inhabitants.

The main empirical claim is that, after FORTASEG began, recipient municipalities experienced an increase in the number of criminal groups and a decrease in homicide rates relative to the comparison group.

## Contribution Claimed by the Thesis

The thesis positions itself against a literature that mostly studies the relationship between security spending and aggregate crime or violence. Its contribution is to focus on organized criminal presence, not only conventional crime or homicide. The author argues that organized criminal groups differ from ordinary offenders because they operate as durable, profit-seeking organizations that must maintain illicit markets, manage competition, and interact with state officials through confrontation, corruption, or protection arrangements.

The claimed contribution has three pieces:

1. It links local security spending to organized criminal presence rather than only to crime rates.
2. It introduces the possibility that higher local security capacity can change relationships between criminal groups and local authorities, including through state-sponsored protection rackets.
3. It studies local security finance in a country where federal security policy is heavily militarized, so municipal policing and national security interventions coexist.

## Institutional Background Extracted from the Thesis

The thesis describes FORTASEG as a successor to earlier federal support for local security. It notes that federal security funding has long included both state-level and municipal-level instruments. FASP and FORTAMUN are described as longer-running federal contributions that can support local public security, while FORTASEG is presented as a subsidy specifically aimed at strengthening municipal public security performance.

The key institutional facts used by the thesis are:

- FORTASEG operated from 2016 to 2020.
- It was administered through the federal public security system, specifically the Secretariado Ejecutivo del Sistema Nacional de Seguridad Publica.
- It replaced or restructured the previous SUBSEMUN subsidy.
- It was limited to roughly 300 municipal or territorial beneficiaries per year, though the exact beneficiary count varies by year.
- It prioritized professionalization, certification, equipment, control de confianza, police working conditions, infrastructure, prevention, emergency call systems, databases, and information technology.
- Selection and allocation depended on formulas that considered population, crime, police force indicators, institutional capacity, enforcement effectiveness, and municipal characteristics such as state capital status or tourism.

An important lesson for our project is that FORTASEG was not randomly assigned. Program selection explicitly used baseline traits related to crime, population, and institutional capacity. Any design based on FORTASEG exposure must treat selection as a core threat, not as a footnote.

## Data Sources Used by the Thesis

The thesis reports the following data sources:

- **Criminal organization presence:** Fernanda Sobrino Macias's Mapping Criminal Organizations data, generated from an algorithmic classification and geolocation of press articles. The variable is the number of criminal organizations present in a municipality-year.
- **FORTASEG allocations:** Mexican Ministry of the Interior / SESNSP information on municipalities meeting the criteria to receive the subsidy and the amounts assigned, 2016-2020.
- **Municipal demographic and fiscal controls:** INEGI and related municipal data, including population, municipal spending, inequality, and homicide rates.
- **Militarization controls:** confrontations between organized criminal groups and federal police or armed forces.

The thesis does not provide a fully reproducible data pipeline in the PDF. It identifies sources, but the exact raw files, variable construction steps, and harmonization decisions are not documented in enough detail to replicate the study without additional work.

## Sample Construction

The thesis says it compiled annual information for all 2,446 Mexican municipalities from 1990 to 2020. The analytical sample is narrowed to 1,476 municipalities after dropping 970 municipalities with no recorded criminal organization presence since 1990. The stated motivation is to balance the treatment and control groups around municipalities exposed to criminal organization presence.

This sample decision is consequential. Dropping all municipalities with no recorded criminal presence changes the estimand from a national municipal effect to an effect among municipalities that ever appear in the criminal-organization data. It can also mechanically condition on a post-treatment or outcome-related variable if the "ever present" criterion includes years after FORTASEG began. For our project, this is a design choice to avoid unless a very specific estimand requires it.

There are also internal inconsistencies that should be noted:

- The thesis states that 252 municipalities received FORTASEG throughout the full duration of the program and that 48 incomplete recipients were omitted.
- Later, it reports that 336 sample municipalities received FORTASEG in at least one of the five program years and 161 received it in all five years.
- The treatment definition is described as a dummy equal to one for municipalities receiving FORTASEG every year from 2016 to 2020, but parts of the descriptive discussion use "ever received" language.

This is not a minor bookkeeping problem. The treatment definition affects the control group, the timing of exposure, and the interpretation of the DiD estimate.

## Treatment Definition

The main treatment in the thesis is binary:

- Treated: municipality received FORTASEG, apparently in all years from 2016 to 2020.
- Control: municipality never received FORTASEG.
- Incomplete recipients appear to be dropped, though the counts are inconsistent.

The thesis does not use treatment intensity based on allocated amounts, per-capita allocations, or dependence relative to the municipal budget. It also does not define treatment as a fiscal shock from the 2021 elimination because the study period ends in 2020.

For our project, this is the most important departure point. Our treatment should be based on pre-2021 dependence:

```text
Dep_m = sum(FORTASEG_mt, 2016-2020) / sum(TotalMunicipalRevenue_mt, 2016-2020)
```

This defines exposure to the disappearance of the program, not exposure to program receipt during implementation.

## Outcomes

The thesis studies two main outcomes:

1. **Number of organized criminal groups present in a municipality-year.**
2. **Homicide rate per 100,000 inhabitants.**

The paper's title emphasizes local security spending, but spending is mainly used as a treatment channel or control rather than as a primary outcome. Our project should reverse this emphasis: the first-order outcomes should be fiscal and institutional, with crime as a downstream outcome.

## Econometric Strategy

The thesis describes a difference-in-differences design comparing changes over time in recipient and non-recipient municipalities before and after FORTASEG began in 2016.

The stated specification is:

```text
Y_mt = beta_0 + beta_1 post_mt + beta_2 treat_mt
       + delta (post_mt x treat_mt) + controls + error
```

The treatment period is the years after the implementation of FORTASEG. The paper's text uses `year > 2016` for the post indicator, though conceptually treatment begins in 2016. This timing should be clarified if the design were replicated.

The design uses visual pre-trend evidence from group means for criminal organization presence and homicide rates. It does not present a full event-study table or plot with dynamic coefficients and standard errors. It also does not clearly specify municipality fixed effects, year fixed effects, state-by-year fixed effects, or the level of clustered standard errors. The DiD table is reported as before/after differences rather than a transparent panel fixed-effects design.

## Identifying Assumption

The thesis explicitly states that FORTASEG was not randomly assigned. The identifying assumption is that, absent the program, recipient and non-recipient municipalities would have followed similar trends in criminal presence and homicide rates.

The main evidence offered for this assumption is graphical: the group averages for criminal groups and homicide rates appear to move similarly before 2016 and then diverge afterward.

For our project, this is useful but insufficient. We need:

- event-study estimates with 2020 as the omitted year;
- formal pre-trend diagnostics;
- sensitivity to state-by-year fixed effects;
- alternative exposure measures;
- checks for differential pandemic-era fiscal or crime shocks;
- robustness to weighting, trimming, and sample restrictions; and
- careful discussion if pre-trends fail.

## Results Reported by the Thesis

The thesis reports:

- FORTASEG recipient municipalities experienced an increase of roughly 1.65 to 2.09 criminal groups after implementation relative to controls.
- Homicide rates decreased by roughly 77 to 80 homicides per 100,000 in recipient municipalities relative to controls, with weaker statistical significance than the criminal-presence estimates.

The thesis interprets the combination as evidence that FORTASEG may have attracted or enabled more criminal organizations while reducing violence. The proposed mechanism is that better-funded local security institutions could either strengthen enforcement capacity or sustain protection arrangements that regulate violence while allowing more criminal groups to operate.

There is an unresolved tension in the mechanism section. At one point, the argument says stronger protection rackets may attract criminal groups and increase competition, which should raise violence. But the reported homicide estimates are negative. The paper does not fully reconcile why more groups would coexist with lower homicide rates, nor does it provide direct measures of protection rackets, corruption, coordination, or enforcement quality.

## Main Limitations

The main limitations are methodological and interpretive:

1. **Non-random selection into FORTASEG.** Selection depended on crime, population, police capacity, and municipal characteristics.
2. **Treatment definition is inconsistent.** The paper alternates between all-years recipients, ever recipients, and omitted partial recipients.
3. **Sample restriction is outcome-related.** Dropping municipalities with no criminal presence changes the estimand and may condition on outcome dynamics.
4. **Pre-trend evidence is mostly visual.** No full event-study design is presented.
5. **Fixed effects and clustering are unclear.** The paper does not transparently show a modern two-way fixed-effects or state-by-year design.
6. **Criminal organization data are not official administrative data.** The source is valuable but depends on media coverage and algorithmic detection, which may vary across place and time.
7. **The causal mechanism is speculative.** Protection rackets are discussed but not measured.
8. **Fiscal channels are underdeveloped.** Security spending is central to the title but not treated as the main outcome.
9. **Boundary and identifier harmonization are not discussed.** A 1990-2020 municipal panel requires careful handling of municipal changes.
10. **The study ends in 2020.** It cannot answer what happened after FORTASEG disappeared in 2021.

## What We Should Reuse

- The institutional framing that FORTASEG was designed to strengthen municipal policing, professionalization, certification, equipment, prevention, emergency systems, and security databases.
- The emphasis that FORTASEG assignment was formula-based and not random.
- The distinction between local police capacity and federal/military security strategies.
- The literature bridge between security spending, organized crime, violence, and local fiscal capacity.
- The warning that aggregate violence may respond differently from institutional or criminal-presence outcomes.
- The idea that local security finance can reshape the relationship between municipal officials, police institutions, and criminal actors.

## What We Should Avoid

- Do not describe FORTASEG exposure as random.
- Do not rely only on binary receipt if the research question is about fiscal dependence.
- Do not use criminal organization presence as the main outcome unless we can defend the data-generating process and access the data.
- Do not drop all municipalities without criminal organization presence for a fiscal-shock paper.
- Do not treat visual group trends as sufficient evidence of parallel trends.
- Do not mix "ever treated", "always treated", and "treated every year" definitions.
- Do not present protection-racket mechanisms as established unless we have direct evidence.
- Do not let the crime results drive the whole paper before documenting fiscal and institutional channels.

## How Our Project Clearly Differs

| Dimension | Torres Guevara thesis | Our project |
|---|---|---|
| Main question | Effect of receiving FORTASEG during 2016-2020 on criminal group presence and violence | Consequences of eliminating FORTASEG in 2021 for municipalities more dependent on the program before elimination |
| Treatment | Binary receipt of FORTASEG, with inconsistent all-years/ever-treated language | Continuous pre-2021 dependence on FORTASEG, with never recipients assigned zero exposure |
| Shock timing | Program implementation in 2016 | Program disappearance beginning in 2021 |
| Main outcomes | Criminal group presence and homicide rate | Fiscal spending, fiscal substitution, institutional capacity, and crime |
| Main data foundation | Criminal organization data from press-based algorithm plus municipal controls | Official public finance, FORTASEG allocations, SESNSP crime, INEGI mortality, CNGMD institutional data, population controls |
| Design | Binary DiD with visual pre-trends | Continuous DiD and event study with municipality FE and preferably state-by-year FE |
| Identification concern | Selection into FORTASEG | Selection into prior FORTASEG dependence plus differential pandemic and state-level shocks after 2021 |
| Contribution | Organized crime and security spending | Fiscal federalism, local security provision, and withdrawal of earmarked federal security grants |

## Methodological Lessons for Our Design

1. **Define the estimand first.** We are estimating the differential post-2021 change associated with pre-existing fiscal exposure to FORTASEG, not the average effect of receiving FORTASEG.
2. **Make treatment continuous and pre-determined.** The baseline measure should be built only from 2016-2020 data.
3. **Keep never-recipient municipalities in the sample.** They provide a natural zero-exposure group, subject to comparability checks.
4. **Use 2020 as the event-study reference year.** It is the last year of FORTASEG and the relevant baseline before disappearance.
5. **Prioritize fiscal and institutional mechanisms.** Crime should be downstream and interpreted cautiously.
6. **State-by-year fixed effects are central.** They absorb state-specific shocks after 2021, including pandemic recovery, state security policies, and fiscal conditions.
7. **Pre-trends are not optional.** If high-dependence municipalities were already diverging before 2021, the causal claim must be narrowed or redesigned.
8. **Document every harmonization decision.** Municipality names, CVEGEO codes, CDMX demarcations, and boundary changes are likely to matter.
9. **Report robustness as design evidence, not decoration.** Alternative exposure definitions, trimming, weights, clustering, and placebo years should be built into the workflow.
10. **Be cautious with crime reporting.** SESNSP reported crimes reflect crime, reporting behavior, enforcement, and prosecutor registration practices.

## Risks in Our Proposed Design

1. **Dependence is endogenous.** Municipalities more dependent on FORTASEG were likely larger, more violent, more urban, more institutionally developed, or more visible to federal authorities.
2. **The 2021 shock is bundled.** FORTASEG disappeared during pandemic recovery and amid broader federal security centralization.
3. **Municipal finance data may be noisy.** Reporting quality and classifications can vary across municipalities and years.
4. **Security spending categories may not be stable.** The EFIPEM classification and municipal accounting practices need to be audited before defining outcomes.
5. **FORTAMUN may substitute for FORTASEG.** This is both a mechanism and a confound if substitution capacity differs by baseline fiscal health.
6. **Institutional data are biennial.** CNGMD outcomes will not form a clean annual panel without careful timing assumptions.
7. **Crime outcomes are not pure safety outcomes.** Changes in police capacity may change reporting or classification.
8. **High-dependence municipalities may have different trends.** Event studies may reveal differential pre-trends even with state-by-year fixed effects.
9. **Small exposure variation may limit power.** If FORTASEG is small relative to total municipal revenue for many recipients, effects may be hard to detect.
10. **Interpretation depends on scaling.** A one-unit increase in dependence is not meaningful if dependence is a share; coefficients should be scaled per percentage point or per interquartile-range increase.

## Literature We Need to Check Next

- Public finance and fiscal federalism: intergovernmental grants, earmarked transfers, flypaper effects, local fiscal substitution, and fiscal shocks.
- Security grants and policing: COPS in the United States, police staffing, public safety spending, and crime.
- Mexican security policy: SUBSEMUN, FORTASEG, FASP, FORTAMUN, National Public Security System, municipal police professionalization.
- Municipal public finance in Mexico: EFIPEM quality, CONAC harmonization, own-source revenue capacity, federal transfers, and expenditure classification.
- Crime measurement in Mexico: SESNSP reporting, INEGI mortality/homicide data, reporting bias, prosecutor behavior, and municipal-level measurement error.
- Applied DiD with continuous treatment: interpretation of continuous exposure, event-study diagnostics, heterogeneous treatment effects, and recent critiques of two-way fixed effects.
- Pandemic-era local government finance and crime in Mexico: shocks that coincided with 2021.

## Concrete Next-Step Plan

1. Build a FORTASEG allocation table for 2016-2020 with CVEGEO, amount, year, source document, and notes on missing or revised allocations.
2. Download or ingest EFIPEM data for at least 2015-2024 if available; audit whether public security spending is consistently defined.
3. Construct preliminary exposure measures using only 2016-2020 data.
4. Build a municipality-year identifier crosswalk, including CVE_ENT, CVE_MUN, CVEGEO, municipality names, CDMX demarcations, and boundary-change notes.
5. Add population denominators from CONAPO or INEGI and deflators for real monetary values.
6. Build a minimum fiscal panel first: total revenue, total expenditure, own-source revenue, federal transfers, security spending, and FORTASEG amount.
7. Run descriptive checks before any causal regression: exposure distribution, top-exposure municipalities, balance by state, fiscal size, population, and baseline crime.
8. Estimate event-study pre-trends for fiscal outcomes before moving to crime outcomes.
9. Add CNGMD institutional variables only after the fiscal panel is stable.
10. Write a transparent data appendix as decisions are made.
