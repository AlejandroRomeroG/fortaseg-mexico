source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
setup_processed_dirs()

# Este ejecutor reproduce el análisis histórico de discontinuidades y los modelos
# nacionales. Los ejercicios del manuscrito Paper tigers se ejecutan con 105 y
# 106 en Codigo/05_figures_tables/, según la secuencia del README de la raíz.
primary_scripts <- c(
  "00_setup/01_inventory.R",
  "02_clean/02_crosswalks_conapo_deflators.R",
  "02_clean/03_fortaseg.R",
  "02_clean/24_fortaseg_eligibility_reconstruction.R",
  "02_clean/04_sesnsp_crime.R",
  "02_clean/05_mortality.R",
  "02_clean/06_efipem.R",
  "02_clean/21_efipem_manual_security_dictionary.R",
  "02_clean/07_ramo33_fortamun.R",
  "03_build_panel/10_build_analysis_panel.R",
  "03_build_panel/18_fiscal_adjustment_pivot.R",
  "02_clean/08_cngmd.R",
  "02_clean/48_cngmd_security_mechanisms.R",
  "04_analysis/47_fuzzy_rd_population_gate.R",
  "02_clean/49_population_threshold_policy_confounders.R",
  "04_analysis/50_rd_did_mechanisms_outcomes.R",
  "04_analysis/52_population_threshold_cotreatment_audit.R",
  "04_analysis/53_rd_temporal_2019.R",
  "04_analysis/54_rd_temporal_q4_exploration.R",
  "03_build_panel/19_rd_withdrawal_inputs.R",
  "04_analysis/56_rd_withdrawal_2021.R",
  "04_analysis/57_rd_50k_assignment_gate.R",
  "04_analysis/61_rd_sharp_structural_gate.R",
  "05_figures_tables/51_rd_figures.R",
  "05_figures_tables/55_rd_temporal_figures.R",
  "05_figures_tables/58_rd_withdrawal_figures_tables.R",
  "04_analysis/60_rd_event_sensitivity.R",
  "tests/08_validate_rd_event_sensitivity.R",
  "05_figures_tables/60_rd_event_sensitivity_figures.R",
  "03_build_panel/62_rd_cngmd2024_inputs.R",
  "04_analysis/63_rd_cngmd2024.R",
  "04_analysis/65_rd_cngmd_budget_influence.R",
  "tests/07_validate_rd_cngmd2024.R",
  "05_figures_tables/64_rd_cngmd2024_figures.R",
  "tests/05_validate_fortaseg_eligibility_reconstruction.R",
  "tests/03_validate_rd_outputs.R",
  "tests/04_validate_rd_temporal_outputs.R",
  "tests/06_validate_rd_withdrawal_outputs.R"
)

secondary_scripts <- c(
  "04_analysis/24_cgbs_continuous_did.R",
  "04_analysis/25_main_models.R",
  "04_analysis/35_robustness_agenda.R",
  "05_figures_tables/26_main_model_figures.R",
  "05_figures_tables/36_robustness_figures.R"
)

scripts <- c(primary_scripts, secondary_scripts)

run_pipeline_script <- function(script) {
  if (!identical(script, "02_clean/08_cngmd.R")) {
    return(source_script(script))
  }

  # El auditor 52 necesita cinco ZIPs exactos de M1, M2 y M4 de CNGMD
  # 2019/2021. El modo dirigido los reconstruye sin procesar el censo completo
  # y neutraliza temporalmente cualquier limite heredado.
  old_mode <- Sys.getenv("CNGMD_MODE", unset = NA_character_)
  old_max_zips <- Sys.getenv("CNGMD_MAX_ZIPS", unset = NA_character_)
  on.exit({
    if (is.na(old_mode)) Sys.unsetenv("CNGMD_MODE") else Sys.setenv(CNGMD_MODE = old_mode)
    if (is.na(old_max_zips)) Sys.unsetenv("CNGMD_MAX_ZIPS") else Sys.setenv(CNGMD_MAX_ZIPS = old_max_zips)
  }, add = TRUE)
  Sys.setenv(CNGMD_MODE = "threshold_cotreatments")
  Sys.unsetenv("CNGMD_MAX_ZIPS")
  source_script(script)
}

for (script in scripts) {
  message("\n==============================")
  message("Running ", script)
  message("==============================")
  run_pipeline_script(script)
}

write_build_manifest()
message("Pipeline complete. Outputs are in: ", processed_dir)
