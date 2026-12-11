# Datos

Data folders are separated by role:

- `model_inputs/`: direct inputs read by the retained model scripts.
- `processed/`: build cache, diagnostics, and model outputs.
- `raw/`: immutable source files used to rebuild the pipeline.
- `metadata/`: inventories, notes, and data-contract documentation.
- `intermediate/`: reserved for temporary intermediate products when needed.

The model-facing panels and their [inventory](model_inputs/README.md) are included in the checkout. The population-threshold design uses the withdrawal panels. National fiscal analyses use the municipality-year and fiscal adjustment panels. Some extensions also read source-specific tables and diagnostics from `processed/`.

`Codigo/99_run_all.R` processes the CNGMD inputs needed for threshold co-treatments and the municipal-capacity analysis. Its `primary_scripts` and `secondary_scripts` lists define which stages run. See the [data access guide](../docs/DATOS.md) for archived data, externally retrieved sources and release checksums.

## Data for the conference paper

The first-grant question uses annual assignment histories. The withdrawal question compares 2020 recipients by their last allocation relative to prior revenue from other sources. The historical high-coverage rule selects seven states and Mexico City. Fiscal reporting and homicide reporting determine which units enter each comparison. Outcome and exposure fields are documented in the [model input guide](model_inputs/README.md).

The project holds partial sources for the proposed heterogeneity analysis. The Lee replication includes a municipal election file with votes and party of the incumbent for election years from 1994 through 2019. The 2021 CNGMD council module also records party affiliation for síndicos and regidores. Those snapshots can document council composition. Building municipal–federal and municipal–municipal alignment requires a dated roster of governing parties after elections, coalition rules, federal terms and a definition of the municipal pair. Party fields in Votar entre Balas describe victims in recorded events. UCDP event counts and fatality estimates can inform a measure of conflict intensity once the violence types, window, location precision and coverage are fixed. Neither an attack against an official nor a recorded drug offense establishes that an official participated in an illicit economy. The model inputs have no validated indicator of that involvement.

## Source organization

In the original local workspace, the SESNSP replies are archived in
`raw/fortaseg/respuestas_secretariado_2026_07_29/`; their contents are unchanged.
Workspace movements and verified duplicate removals are recorded in
`metadata/organizacion_2026_10_27/`. Raw source files and the deliberate
CSV/Parquet interfaces are retained.
