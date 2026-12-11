# Download Log

Attempt date: 2026-05-31

Scope: first raw-data download pass and follow-up missing-data searches for the datasets listed in `Datos/metadata/data_inventory.md`. Files were saved under `Datos/raw/`. No cleaning, harmonization, table extraction, or panel construction has been done yet.

## Summary

| Dataset | Status | Local location | Notes |
| --- | --- | --- | --- |
| FORTASEG allocations and reports | Mostly downloaded; still partial for dead historical links | `Datos/raw/fortaseg/` | Downloaded gob.mx program pages, DOF lineamientos for 2016-2020, 2020 allocation/detail workbook, 2020 advance workbook, 2018-2020 reports/PDFs, 528 official gob.mx files, Internet Archive recoveries, selected municipal transparency sources, and alternative-source contextual datasets/PDFs. Several old `secretariadoejecutivo.gob.mx`, `mesjp03`, Google Drive, and bank-report links remain unavailable or returned HTML instead of data. |
| INEGI EFIPEM | Downloaded | `Datos/raw/efipem/` | Downloaded municipal annual ZIP covering 1989-2024, state annual ZIP, quarterly ZIP, and INEGI metadata/API pages. |
| SESNSP municipal crime incidence | Downloaded | `Datos/raw/sesnsp_crime/` | Downloaded official municipal incidence CSV `IDM_NM_dic25_incidencia_delictiva_municipal.csv` from the public data repository. |
| INEGI EDR mortality | Downloaded | `Datos/raw/inegi_mortality/edr_by_year/` | Downloaded 13 official EDR ZIPs for 2012-2024 from the INEGI descarga masiva API. The earlier standalone 2024 ZIP remains in the root folder as a duplicate raw attempt. |
| CNGMD municipal government census | Downloaded for available waves; 2025 tabulados only | `Datos/raw/cngmd/cngmd_2015_by_module/`, `cngmd_2017_by_module/`, `cngmd_2019_by_module/`, `cngmd_2021_by_module/`, `cngmd_2023_by_module/`, `cngmd_2025_tabulados/` | Downloaded 333 official datos abiertos ZIPs: 46 for 2015, 72 for 2017, 56 for 2019, 72 for 2021, and 87 for 2023. The 2025 page has official tabulados, so 13 XLSX tabulation files were downloaded, but the public API returned no 2025 datos abiertos/microdata files. |
| CONAPO population projections | Downloaded | `Datos/raw/conapo_population/` | Downloaded municipal age/sex and grouped population CSVs, plus `00_Pob_Mitad_1950_2070.csv`. |
| CONAPO marginalization index | Downloaded | `Datos/raw/conapo_marginalization/` | Downloaded municipal marginacion files for 2010, 2015, and 2020, plus the 2020 state file and source page. |
| Ramo 33 / FORTAMUN / federalized spending | Downloaded | `Datos/raw/ramo33_fortamun/` | Downloaded national Gasto Federalizado ZIPs/workbooks for 2016-2025 where available, plus catalog and dictionary files. Cleaning must filter the relevant FORTAMUN/I005 records. |
| Price deflators | Downloaded | `Datos/raw/deflators/` | Downloaded official INEGI INPC monthly CSV ZIP and supporting pages. |
| Marco geoestadistico / crosswalks | Downloaded via API | `Datos/raw/marco_geoestadistico/` | Downloaded INEGI WSCatGeo state/municipality JSON and GeoJSON files for all 32 states. The full Marco Geoestadistico 2024 ZIP was identified as about 3.18 GiB and was not downloaded because the API files are sufficient for the initial municipality crosswalk/geometries. |

## Validation Performed

- `file` checks confirmed main ZIP/XLSX/PDF types where relevant.
- `zipinfo -t` passed for canonical CNGMD ZIPs and EDR ZIPs.
- EFIPEM, INPC, and EDR ZIP contents were spot-checked with `zipinfo -1`.
- Follow-up validation confirmed 491 FORTASEG gob.mx document-page attachments as PDFs, 36 direct main-page attachments as 31 PDFs, 4 Excel workbooks, and 1 Word document, 1 additional official gob.mx search PDF, 55 round-4 high-value Internet Archive downloads as PDFs/Word/Excel, 4 municipal transparency files as 2 Excel workbooks plus 2 PDFs, 67 Harvard Dataverse replication files, 6 alternative municipal evaluation PDFs, and 13 CNGMD 2025 tabulados as valid Excel workbooks.
- Directory sizes after the pass:
  - `fortaseg`: 1.8G after follow-up attachment, Wayback, municipal-source, and alternative-source downloads
  - `cngmd`: 783M, including 50M of CNGMD 2025 tabulados
  - `inegi_mortality`: 370M
  - `sesnsp_crime`: 368M
  - `ramo33_fortamun`: 207M
  - `marco_geoestadistico`: 137M
  - `conapo_population`: 102M
  - `efipem`: 101M
  - `conapo_marginalization`: 1.7M
  - `deflators`: 48K

## Follow-up Missing-Data Search

### FORTASEG

- Downloaded 20 gob.mx document pages in `Datos/raw/fortaseg/round2_gobmx_document_pages/`.
- Extracted 1,149 unique document attachments from those pages: 491 official `www.gob.mx/cms/uploads` files and 658 historical `secretariadoejecutivo.gob.mx` files.
- Downloaded all 491 official gob.mx attachment files to `Datos/raw/fortaseg/round2_gobmx_attachments/`; all validate as PDFs and no download failures were recorded.
- Downloaded 36 direct gob.mx attachments from the main FORTASEG pages to `Datos/raw/fortaseg/round2_main_page_attachments/`; validation found 31 PDFs, 4 Excel workbooks, and 1 Word document.
- Downloaded one additional official gob.mx PDF found through web search, `PRESENTACION_FASP-FORTASEG_2019.pdf`, to `Datos/raw/fortaseg/round2_web_search_gobmx/`.
- Downloaded 21 still-available internal gob.mx pages to `Datos/raw/fortaseg/round3_gobmx_internal_pages/`. Six linked pages returned 404: `bolsa-concursable-fortaseg-2019`, `circulares-fortaseg-2017`, `circulares-fortaseg-2018`, `circulares-fortaseg-2019`, `circulares-fortaseg-2020`, and one duplicated prevention guide URL.
- Re-tested a sample of old `secretariadoejecutivo.gob.mx` links over HTTP and HTTPS; both timed out. The full extracted list is retained at `Datos/raw/fortaseg/round2_secretariado_links/urls_secretariado.txt`.
- Re-tested non-gob.mx direct links from the main pages. `sesnsp.com` returned 404 and `mesjp03.mes-sjp.com.mx` did not resolve; the failed list is retained at `Datos/raw/fortaseg/round2_external_main_links/download_failures_external_main.txt`.
- Re-tested the Google Drive base-data link for FORTASEG 2019 using `uc?export=download`; it returned a Google sign-in HTML page, retained at `Datos/raw/fortaseg/round2_google_drive/Base_de_Datos_FORTASEG_2019_google_uc_download.bin`.
- Queried Internet Archive for high-value dead historical files. Recovered 11 files to `Datos/raw/fortaseg/round3_wayback/downloads/`, including `Base_de_datos_informe_FORTASEG_2017.xls`, 2016 result/distribution PDFs, 2018 formulas/concertation presentation, and 2019 methodology/directorio/support PDFs. Wayback did not have captures for the 2018 `mesjp03` Excel file or 2019 `Catalogo`, `Estructura Programatica`, `SARF`, and `Municipios con mando coordinado` Excel files.

### FORTASEG exhaustive round

- Created `Datos/raw/fortaseg/round4_exhaustive_search/` for a broader search of the remaining FORTASEG gaps.
- Queried Internet Archive CDX with 15 directory-level patterns covering `fasp-fortaseg-2019`, `fondos-subsidios`, `fortaseg`, `docs`, `docs/pdfs/fortaseg`, `docs/pdfs/fasp`, and `mesjp03`. Parsed 1,536 unique CDX rows into `round4_exhaustive_search/wayback_cdx/all_cdx_rows.tsv`.
- Extracted 694 relevant Wayback captures containing FORTASEG/FASP document patterns into `round4_exhaustive_search/wayback_relevant_captures.tsv`.
- Ran 22 targeted Wayback filename wildcard queries for `bd*fortaseg*`, `Base*FORTASEG*2018/2019`, `Catalogo*FORTASEG*2019`, `Estructura*FORTASEG*2019`, `SARF*2019`, `MUNICIPIOS*MANDO*2019`, and `mes-sjp` variants. All returned empty `[]`, so no archived copy of the exact FORTASEG 2018/2019 Excel files was found.
- Downloaded 55 high-value Wayback files to `round4_exhaustive_search/downloads/`: 5 Excel files, 2 Word documents, and 48 PDFs. These include FORTASEG 2016/2017 general documents, FORTASEG 2019 methodology/directorio/model PDFs, 2019 committee session PDFs, and adjacent FASP 2018/2019 Excel catalog/structure files.
- Important distinction: the newly recovered 2018/2019 Excel files are FASP catalog/structure workbooks, not the missing FORTASEG 2018 base Excel and not the missing FORTASEG 2019 Google Drive base workbook.
- Downloaded municipal transparency sources to `round4_exhaustive_search/municipal_sources/`: Guadalajara 2017 and 2018 FORTASEG evaluation base Excel files, Guadalajara 2019 municipal evaluation PDF, and San Juan del Rio `bd_informe_fortaseg2019.pdf`. These are municipal complements, not national substitutes.
- Web search located municipal evaluation PDFs that reference the 2019 base-data format, but no public copy of the national 2019 Google Drive Excel or exact 2018 `bd_informe_fortaseg2018.xls` file.

### CNGMD 2025

- Downloaded the 2025 page configuration to `Datos/raw/cngmd/cngmd_2025_pestanadata.js`.
- The official page exposes `Documentación`, `Tabulados`, `Publicaciones`, and `Herramientas`, but no `Datos abiertos` tab.
- The INEGI API returned no 2025 datos abiertos/microdata files for `idBiinegi=3430`; the tabulados API returned 13 XLSX records.
- Downloaded the 13 official CNGMD 2025 tabulados to `Datos/raw/cngmd/cngmd_2025_tabulados/`; validation confirmed 13 Microsoft Excel 2007+ files totaling 50M.
- Probed 87 predictable 2025 datos-abiertos URLs derived from the official 2023 file names and module paths. All returned INEGI HTML "Pagina no encontrada" responses rather than ZIP files; one sample HTML response is retained in `Datos/raw/cngmd/cngmd_2025_candidate_probe/`.

### Alternative-source round

- Created `Datos/raw/fortaseg/round5_alternative_sources/` and `Datos/raw/cngmd/cngmd_2025_alternative_sources/` for non-official-source searches.
- GitHub repository API search found zero repositories for `FORTASEG`. It found two repositories for `CNGMD`, but they were unrelated to 2025 microdata: one unrelated code repository and one student-style CNGMD 2021 CSV repository. GitHub code search API and HTML code search both require authentication, so exact filename code search remains blocked without an authenticated GitHub session.
- Queried Zenodo, Harvard Dataverse, Figshare, and OSF for exact FORTASEG missing filenames, broader `FORTASEG`, `CNGMD`, and CNGMD 2025 terms. Zenodo, Harvard Dataverse, and Figshare returned no matching FORTASEG data files or CNGMD 2025 microdata. OSF returned 502 server errors for the tested queries.
- Downloaded the Harvard Dataverse dataset `Replication Data for: The Decentralization of Death? Local Budgets and Organized Crime Violence` to `Datos/raw/fortaseg/round5_alternative_sources/papers_repos/arends_dataverse_downloads/`. The dataset contains 67 files totaling 115M: 53 tab-delimited data files, 12 Stata do-files, and 2 PDFs. It includes municipal finance, public-security spending, police, homicide, population, and covariate data for a 1995-2015 research design. It is useful for validation/context, but it is not a FORTASEG allocation or base-data substitute.
- Downloaded 6 alternative municipal FORTASEG evaluation PDFs to `Datos/raw/fortaseg/round5_alternative_sources/downloads/municipal_evaluation_pdfs/`, covering San Andres Cholula, Fresnillo, Corregidora, Tultitlan, San Martin Texmelucan, and Hermosillo/Universidad de Sonora. These files are useful municipal complements, but do not replace the missing national 2018/2019 Excel workbooks.
- Web and repository searches found official CNGMD 2025 result pages and announcements, but no public alternative copy of CNGMD 2025 datos abiertos/microdata.

### Official-source round 6

- Created `Datos/raw/fortaseg/round6_official_sources/` and `Datos/raw/cngmd/cngmd_2025_official_round6/` for a renewed official-only search.
- Re-tested 14 direct official/historical URLs for the missing FORTASEG 2018/2019 Excel files across `www.secretariadoejecutivo.gob.mx`, `secretariadoejecutivo.gob.mx`, `fasp-fortaseg-2019`, `fondos-subsidios/FORTASEG/2019`, and `mesjp03.mes-sjp.com.mx`. All returned curl status `000` within an 8-second timeout, meaning no downloadable file was reachable through those official direct routes.
- Re-queried the INEGI descarga masiva endpoints for CNGMD 2025 with `idBiinegi=3430` and `tipoDocto=12` (datos abiertos). Official API responses returned zero areas, zero files, empty agrupaciones, empty `archivoscompaginacion` results, and `descargartodo=0`.
- Official web search found the CNGMD 2025 program page and result report, plus RNM entries for earlier CNGMD waves, but no RNM catalog entry or datos-abiertos microdata route for CNGMD 2025.
- Prepared formal request drafts in `Datos/raw/fortaseg/round6_official_sources/pnt_sipot/official_request_drafts.md` for SESNSP/PNT and INEGI user support/PNT. This is now the highest-probability official route for the remaining files.

## Canonical Raw Paths

- CNGMD canonical downloads are the `cngmd_<year>_by_module/` folders. The flat `Datos/raw/cngmd/cngmd_2023/` folder is a non-canonical first attempt because repeated basenames across modules caused overwrites.
- EDR canonical downloads are in `Datos/raw/inegi_mortality/edr_by_year/`.
- Ramo 33 files are national reporting files, not yet filtered to FORTAMUN.

## Invalid or Incomplete Download Artifacts Retained

These files are retained as evidence of attempted routes and should not be used as data inputs:

- `Datos/raw/efipem/conjunto_de_datos_efipem_csv.zip`: HTML missing-page response from a guessed URL.
- `Datos/raw/cngmd/ayuntamientos_cngmd2023_csv.zip` and `Datos/raw/cngmd/ayuntamientos_cngmd2021_csv.zip`: HTML missing-page responses from stale schema URLs.
- `Datos/raw/cngmd/cngmd_2023_menu_app_descarga.json`, `cngmd_2023_archivos_app_descarga.json`, and `cngmd_2023_archivos_programas.json`: HTML 404 responses from older descarga masiva endpoint guesses.
- `Datos/raw/fortaseg/Base_de_Datos_FORTASEG_2019_drive_download.bin`: Google Drive HTML/sign-in response, not a data file.
- `Datos/raw/fortaseg/round2_google_drive/Base_de_Datos_FORTASEG_2019_google_uc_download.bin`: Google Drive HTML/sign-in response, not a data file.
- `Datos/raw/fortaseg/Reporte_bancario_2020.xlsx`: HTML response, not an Excel workbook.
- `Datos/raw/cngmd/cngmd_2025_candidate_probe/sample_ayuntamientos_cngmd2025_csv.zip`: INEGI HTML page-not-found response from a guessed 2025 datos-abiertos URL, not a ZIP file.
- `Datos/raw/fortaseg/round5_alternative_sources/github/code_*.json` and `Datos/raw/cngmd/cngmd_2025_alternative_sources/github/code_*.json`: GitHub API responses requiring authentication, not search results.
- `Datos/raw/fortaseg/round5_alternative_sources/data_repositories/osf_*.json` and `Datos/raw/cngmd/cngmd_2025_alternative_sources/data_repositories/osf_*.json`: OSF 502 server-error responses, not usable repository metadata.
- `Datos/raw/fortaseg/round6_official_sources/sesnsp_gobmx/target_official_url_probe*.tsv`: official direct URL probes that returned curl status `000`, not data files.

## Main Remaining Work

1. Extract FORTASEG allocation tables from DOF/gob.mx HTML and 2020 workbook, then harmonize municipality names to INEGI codes.
2. Unzip and normalize EFIPEM, CNGMD, EDR, INPC, and Ramo 33 files into structured processed folders.
3. Filter Ramo 33 records to FORTAMUN/I005 and aggregate to municipality-year.
4. Collapse SESNSP monthly crime data and EDR death records to municipality-year outcomes.
5. Build the municipality crosswalk using WSCatGeo and document boundary/name changes.

## Coauthor OneDrive update — 2026-11-12

- Archived three verified ZIP files under `Datos/raw/coauthor_2026_11_12/`: the RNPDNO 2015–2025 package, ENVIPE 2026 microdata and ENSU 2026 questionnaires (quarters 1–3).
- Total archived size: 24,862,118 bytes. All three passed CRC and SHA-256 checks; their staging copies were moved out of Downloads.
- Source inventory, download signatures, quality assessments and explicit pending items are documented in `Datos/metadata/coauthor_2026_11_12/` and the new raw snapshot's `download_manifest.json`.
- The review is incomplete: additional ENVIPE waves/questionnaires, the RPNDO XLS, mortality files and SESNP folder still require retrieval or comparison. Browser download actions alone were not treated as verified files; the anonymous API fallback returned HTTP 503 twice.
- Existing model inputs and estimates were preserved. No newly obtained data were incorporated into estimation.
