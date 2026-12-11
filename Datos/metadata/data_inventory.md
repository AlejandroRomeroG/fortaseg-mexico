# First-Pass Data Inventory

This inventory records candidate public datasets for the minimum viable paper. A first raw download pass was completed on 2026-05-31; see `Datos/metadata/download_log.md` for exact files, routes, validation checks, and failed/partial attempts. URLs and availability should still be re-verified when rebuilding because official portals are updated and historical files may move.

## 1. FORTASEG Allocations, 2016-2020

- **Source:** Secretariado Ejecutivo del Sistema Nacional de Seguridad Publica (SESNSP), FORTASEG program page; Diario Oficial de la Federacion lineamientos and annexes; SESNSP distribution PDFs where available.
- **URL / route:** https://www.gob.mx/sesnsp/acciones-y-programas/programa-de-fortalecimiento-para-la-seguridad-fortaseg ; example 2016 distribution PDF: https://www.secretariadoejecutivo.gob.mx/docs/pdfs/fasp/FORTASEG_2016.pdf ; example 2020 DOF lineamientos: https://www.dof.gob.mx/nota_detalle.php?codigo=5584605&fecha=23/01/2020
- **Years needed:** 2016-2020.
- **Unit:** Municipality-year or demarcation-year.
- **Key identifiers:** State name, municipality/demarcation name; must be harmonized to CVE_ENT, CVE_MUN, and CVEGEO.
- **Main variables:** Beneficiary indicator, approved amount, modified/final amount if available, allocation formula variables, priority or eligibility status.
- **Download status:** Mostly downloaded on 2026-05-31, with remaining gaps for dead historical links. Raw files are in `Datos/raw/fortaseg/`; DOF/gob.mx pages, official gob.mx attachments, reports/workbooks, 2020 allocation/detail files, Internet Archive recoveries, selected municipal transparency sources, and alternative-source contextual downloads are available. The follow-up searches recovered `Base_de_datos_informe_FORTASEG_2017.xls`, 55 high-value Wayback files, and 4 municipal files from Guadalajara/San Juan del Rio. The exhaustive round also recovered adjacent FASP 2018/2019 catalog/structure Excel files, but these are not substitutes for the missing national FORTASEG base workbooks. The alternative-source round downloaded 67 Harvard Dataverse replication files on municipal finance/security spending and 6 municipal FORTASEG evaluation PDFs, but found no public copy of the missing national 2018/2019 Excel files in GitHub, Zenodo, Harvard Dataverse, Figshare, OSF, university-style searches, or paper replication repositories. A renewed official-source round re-tested direct SESNSP/mesjp routes and again found no reachable copies. The 2019 Google Drive base-data file still returns a sign-in HTML page, the 2018 `mesjp03` Excel link is not resolvable, and targeted Wayback/GitHub/repository/official filename searches did not find the exact missing 2018/2019 FORTASEG Excel files. Formal PNT request drafts are stored in `Datos/raw/fortaseg/round6_official_sources/pnt_sipot/official_request_drafts.md`.
- **Cleaning requirements:** Extract tables from PDF/HTML/DOF files; standardize municipality names; handle CDMX demarcations; convert nominal pesos; create zero values for non-beneficiaries; verify whether amounts are approved, convened, modified, or paid.
- **Known limitations:** Some annual records may be in PDFs rather than machine-readable files; beneficiary counts and final amounts can differ across approved, convened, and exercised resources.
- **Essential for MVP:** Yes.

## 2. INEGI EFIPEM: Finanzas Publicas Estatales y Municipales

- **Source:** INEGI Finanzas Publicas Estatales y Municipales (EFIPEM).
- **URL / route:** https://www.inegi.org.mx/programas/finanzas/
- **Years needed:** At minimum 2015 through the latest available post-2021 year; earlier years useful for balance and pre-trends.
- **Unit:** Municipality-year for municipal revenue and expenditure.
- **Key identifiers:** CVE_ENT, CVE_MUN, CVEGEO or INEGI entity/municipality identifiers.
- **Main variables:** Total revenue, total expenditure, own-source revenue, federal transfers, revenue by chapter/source, expenditure by function or object, public security spending if consistently available.
- **Download status:** Downloaded on 2026-05-31. Raw files are in `Datos/raw/efipem/`.
- **Cleaning requirements:** Audit classification changes, especially post-2012 CONAC harmonization; identify the most stable public-security expenditure concept; deflate monetary variables; construct per-capita and share outcomes.
- **Known limitations:** Reporting quality varies across municipalities; category definitions may change; some municipalities may have missing or zero entries that are accounting artifacts.
- **Essential for MVP:** Yes.

## 3. SESNSP Municipal Crime Incidence

- **Source:** SESNSP Datos Abiertos de Incidencia Delictiva.
- **URL / route:** https://www.gob.mx/sesnsp/acciones-y-programas/datos-abiertos-de-incidencia-delictiva and https://datos.gob.mx/dataset/incidencia_delictiva
- **Years needed:** 2015 onward under the new methodology; older methodology may be useful only for robustness or descriptive history.
- **Unit:** Municipality-month-offense category.
- **Key identifiers:** State, municipality, year, month; must verify presence and stability of CVEGEO or build crosswalk.
- **Main variables:** Bien juridico, tipo de delito, subtipo, modalidad, monthly count; focus on homicide, extortion, robbery, vehicle theft, business robbery, kidnapping, narcomenudeo, and other high-impact crimes.
- **Download status:** Downloaded on 2026-05-31. Raw file is in `Datos/raw/sesnsp_crime/`.
- **Cleaning requirements:** Collapse monthly data to municipality-year; select consistent offense definitions; construct rates per 100,000; document methodology changes; keep reported-crime caveats explicit.
- **Known limitations:** Reported crimes combine underlying crime, reporting behavior, enforcement, and prosecutor recording practices. Historical files may be retroactively updated.
- **Essential for MVP:** Yes for downstream crime outcomes, but not for first fiscal mechanism tests.

## 4. INEGI Mortality / Homicide Deaths

- **Source:** INEGI mortality statistics and homicide death tabulations.
- **URL / route:** https://www.inegi.org.mx/temas/mortalidad/ and https://www.inegi.org.mx/sistemas/olap/proyectos/bd/continuas/mortalidad/defuncioneshom.asp
- **Years needed:** 2015 through latest definitive year; longer pre-period if accessible and useful.
- **Unit:** Death record or aggregated municipality-year, depending on download route.
- **Key identifiers:** Year of occurrence or registration, municipality of occurrence/residence/registration, entity, ICD cause codes.
- **Main variables:** Homicide counts, year, municipality, sex, age, place of occurrence or residence.
- **Download status:** Downloaded on 2026-05-31 for EDR 2012-2024. Canonical raw files are in `Datos/raw/inegi_mortality/edr_by_year/`.
- **Cleaning requirements:** Decide whether to use occurrence or residence; aggregate to municipality-year; construct rates with population denominators; separate registration year from occurrence year.
- **Known limitations:** Latest definitive year may lag; small municipalities have volatile rates; municipality of occurrence, residence, and registration imply different estimands.
- **Essential for MVP:** Yes for homicide benchmark; fiscal and institutional outcomes should come first.

## 5. CNGMD / Municipal Government Census

- **Source:** INEGI Censo Nacional de Gobiernos Municipales y Demarcaciones Territoriales de la Ciudad de Mexico (CNGMD), plus earlier ENGSPJM/CNG municipal government waves where relevant.
- **URL / route:** https://www.inegi.org.mx/programas/cngmd/
- **Years needed:** 2015, 2017, 2019, 2021, 2023, and 2025 if available and comparable; earlier waves for baseline institutional capacity if stable.
- **Unit:** Municipality-wave.
- **Key identifiers:** CVE_ENT, CVE_MUN, CVEGEO.
- **Main variables:** Police personnel, police per capita, vehicles, equipment, training, certification/control de confianza, security institution existence, emergency call and monitoring infrastructure, budget or resources for security functions if included.
- **Download status:** Downloaded on 2026-05-31 for 2015, 2017, 2019, 2021, and 2023. Canonical raw files are in `Datos/raw/cngmd/cngmd_<year>_by_module/`. For 2025, the page configuration and 13 official tabulados were downloaded to `Datos/raw/cngmd/cngmd_2025_tabulados/`, but the page has no datos abiertos tab and the API returned no 2025 microdata/data-open files. An exhaustive probe of 87 predictable 2025 datos-abiertos URLs derived from the official 2023 module filenames returned INEGI page-not-found HTML instead of ZIP files. Alternative-source searches in GitHub repositories, Zenodo, Harvard Dataverse, Figshare, OSF, web results, and RNM-style queries found official CNGMD 2025 result pages/announcements, but no public alternative microdata copy. A renewed official-source round queried INEGI descarga masiva endpoints for `idBiinegi=3430` and `tipoDocto=12`; official responses still returned zero files.
- **Cleaning requirements:** Identify comparable variables across waves; map survey reference years; treat biennial timing carefully; build long-format institutional indicators.
- **Known limitations:** Questionnaire modules change; not all municipalities report all items; biennial data cannot be treated as annual without assumptions.
- **Essential for MVP:** Yes for institutional mechanism analysis, but after the fiscal panel is stable.

## 6. CONAPO Population Estimates and Projections

- **Source:** CONAPO population projections / datos.gob.mx.
- **URL / route:** https://www.datos.gob.mx/dataset/proyecciones-de-poblacion
- **Years needed:** Annual population denominators for 2015 through latest available post-period.
- **Unit:** Municipality-year, often by sex and age group.
- **Key identifiers:** CVE_ENT, CVE_MUN, CVEGEO.
- **Main variables:** Mid-year population, age/sex groups, total population.
- **Download status:** Downloaded on 2026-05-31. Raw files are in `Datos/raw/conapo_population/`.
- **Cleaning requirements:** Collapse to total population when needed; harmonize municipal identifiers; decide how to treat boundary changes.
- **Known limitations:** Projection vintages can be revised; denominators may differ from INEGI census/intercensal counts.
- **Essential for MVP:** Yes.

## 7. CONAPO Marginalization Index

- **Source:** CONAPO indices de marginacion.
- **URL / route:** https://www.gob.mx/conapo/documentos/indices-de-marginacion-2020-284372 and https://datos.gob.mx/dataset/indices_marginacion
- **Years needed:** 2010, 2015, 2020; possibly earlier years for descriptive checks.
- **Unit:** Municipality-year or census/reference-year.
- **Key identifiers:** CVE_ENT, CVE_MUN, CVEGEO.
- **Main variables:** Marginalization index, marginalization grade, component socioeconomic indicators.
- **Download status:** Downloaded on 2026-05-31. Raw files are in `Datos/raw/conapo_marginalization/`.
- **Cleaning requirements:** Use baseline covariates only for pre-treatment controls or heterogeneity; avoid post-treatment controls in causal specifications.
- **Known limitations:** Methodological changes across years; 2020 index should not be mechanically controlled for when studying post-2021 outcomes unless used as predetermined baseline.
- **Essential for MVP:** Useful but not essential for the core fiscal panel.

## 8. Ramo 33 / FORTAMUN and Federalized Spending

- **Source:** SHCP Transparencia Presupuestaria / Datos Abiertos; state finance gazettes for municipal FORTAMUN distributions if national machine-readable data are insufficient.
- **URL / route:** https://www.transparenciapresupuestaria.gob.mx/ and https://www.cmsadmin.hacienda.gob.mx/Datos-Abiertos
- **Years needed:** 2016 through latest available post-period.
- **Unit:** Municipality-year or municipality-quarter, depending on source.
- **Key identifiers:** Entity, municipality, program code, funding source, cycle, period.
- **Main variables:** FORTAMUN approved/modified/paid amounts, FAISMUN, other federalized transfers, expenditure destination where available.
- **Download status:** Downloaded on 2026-05-31 as national Gasto Federalizado files. Raw files are in `Datos/raw/ramo33_fortamun/`; FORTAMUN/I005 filtering remains a cleaning step.
- **Cleaning requirements:** Identify a consistent national file; separate allocations from exercised spending; map program code I005/FORTAMUN; aggregate quarterly records to year.
- **Known limitations:** Data may reflect reporting by subnational governments rather than audited execution; state-level distribution documents may be more reliable for allocations but less convenient.
- **Essential for MVP:** Important for fiscal substitution; not strictly necessary for the first exposure measure if EFIPEM transfer variables are sufficient.

## 9. Price Deflators

- **Source:** INEGI or Banco de Mexico price indices.
- **URL / route:** To verify before download.
- **Years needed:** 2015 onward.
- **Unit:** Month or year.
- **Key identifiers:** Date.
- **Main variables:** CPI or implicit price deflator suitable for converting nominal pesos to real pesos.
- **Download status:** Downloaded on 2026-05-31. Raw files are in `Datos/raw/deflators/`.
- **Cleaning requirements:** Annualize if monthly; select base year; document deflation choice.
- **Known limitations:** CPI is not a municipal-government input-cost deflator, but it is transparent and standard.
- **Essential for MVP:** Yes for monetary outcomes.

## 10. INEGI Marco Geoestadistico / Municipality Crosswalks

- **Source:** INEGI Marco Geoestadistico and catalogos de claves de areas geoestadisticas.
- **URL / route:** https://www.inegi.org.mx/temas/mg/
- **Years needed:** Current catalog plus historical change documentation for the analysis period.
- **Unit:** Municipality or demarcation.
- **Key identifiers:** CVE_ENT, CVE_MUN, CVEGEO, municipality name, state name.
- **Main variables:** Official codes, names, state, geometry if needed, change notes.
- **Download status:** Downloaded on 2026-05-31 via INEGI WSCatGeo API. Raw files are in `Datos/raw/marco_geoestadistico/`; the full 3.18 GiB Marco Geoestadistico 2024 ZIP was not downloaded.
- **Cleaning requirements:** Build canonical crosswalk; document new municipalities, splits, name changes, CDMX demarcations; decide whether to harmonize to constant boundaries.
- **Known limitations:** Boundary changes can create artificial changes in population, finance, and crime outcomes.
- **Essential for MVP:** Yes.

## Minimum Viable Data Build

The first build should prioritize:

1. FORTASEG allocations, 2016-2020.
2. EFIPEM municipal finances, 2015 through latest available.
3. Population denominators.
4. Municipality identifier crosswalk.
5. SESNSP crime only after fiscal outcomes are stable.
6. CNGMD institutional measures after the fiscal panel is reproducible.
