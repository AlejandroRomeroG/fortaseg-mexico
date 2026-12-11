# Datos

Data folders are separated by role:

- `model_inputs/`: direct inputs read by the retained model scripts.
- `processed/`: build cache, diagnostics, and model outputs.
- `raw/`: immutable source files used to rebuild the pipeline.
- `metadata/`: inventories, notes, and data-contract documentation.
- `intermediate/`: reserved for temporary intermediate products when needed.

The model-facing panels and their [inventory](model_inputs/README.md) are included in the checkout. The population-threshold design uses the withdrawal panels. National fiscal analyses use the municipality-year and fiscal adjustment panels. Some extensions also read source-specific tables and diagnostics from `processed/`.

`Codigo/99_run_all.R` processes the CNGMD inputs needed for threshold co-treatments and the municipal-capacity analysis. Its `primary_scripts` and `secondary_scripts` lists define which stages run. See the [data access guide](../docs/DATOS.md) for archived data, externally retrieved sources and release checksums.

## Source organization

In the original local workspace, the SESNSP replies are archived in
`raw/fortaseg/respuestas_secretariado_2026_07_29/`; their contents are unchanged.
Workspace movements and verified duplicate removals are recorded in
`metadata/organizacion_2026_10_27/`. Raw source files and the deliberate
CSV/Parquet interfaces are retained.
