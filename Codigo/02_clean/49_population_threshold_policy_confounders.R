source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c(required_packages, "rdrobust", "fixest"))
setup_processed_dirs()

# Audit policies other than FORTASEG that mention the same 100,000-person
# threshold. A fuzzy-RD Wald ratio is FORTASEG-specific only if no other policy
# changes discontinuously at the cutoff (or if a difference-in-discontinuities
# design can credibly remove the other policy's time-invariant effect).

rule_path <- file.path(
  model_inputs_dir,
  "fortaseg_population_rd_rule_year_panel.parquet"
)
if (!file.exists(rule_path)) {
  stop("Run 47_fuzzy_rd_population_gate.R before the policy-confounder audit.", call. = FALSE)
}
rule <- data.table::as.data.table(arrow::read_parquet(rule_path))
rule <- rule[rule_year == 2019L]
rule[, cvegeo := std_cvegeo_from_any(cvegeo)]

pronapred_path <- file.path(
  raw_dir,
  "policy_confounders",
  "pronapred_2018_official_recipients.csv"
)
if (!file.exists(pronapred_path)) {
  stop("Missing manually transcribed official PRONAPRED recipient table.", call. = FALSE)
}
pronapred <- data.table::fread(
  pronapred_path,
  colClasses = list(character = c("cvegeo", "cve_ent")),
  encoding = "UTF-8",
  showProgress = FALSE
)
pronapred[, cvegeo := std_cvegeo_from_any(cvegeo)]
if (nrow(pronapred) != 64L || pronapred[, anyDuplicated(cvegeo)] > 0L) {
  stop("PRONAPRED 2018 contract failed: expected 64 unique municipalities.", call. = FALSE)
}
if (pronapred[!cvegeo %in% rule$cvegeo, .N] > 0L) {
  stop("One or more PRONAPRED recipients do not match the archived 2019 municipal universe.", call. = FALSE)
}

pronapred_rd <- data.table::copy(rule)
pronapred_rd[, pronapred_2018_recipient := as.integer(cvegeo %in% pronapred$cvegeo)]
pronapred_recipient_audit <- merge(
  pronapred,
  rule[, .(cvegeo, population_2018_rule = population, running_population)],
  by = "cvegeo",
  all.x = TRUE,
  sort = FALSE
)
data.table::setorder(pronapred_recipient_audit, running_population)

rdrobust_binary <- function(dt, outcome, spec_id = "mserd", h = NULL) {
  z <- dt[is.finite(running_population) & is.finite(get(outcome))]
  args <- list(
    y = as.numeric(z[[outcome]]),
    x = as.numeric(z$running_population),
    c = 0,
    p = 1,
    q = 2,
    kernel = "triangular",
    vce = "nn",
    masspoints = "adjust"
  )
  if (is.null(h)) {
    args$bwselect <- "mserd"
  } else {
    args$h <- c(h, h)
    args$b <- c(1.5 * h, 1.5 * h)
  }
  fit <- do.call(rdrobust::rdrobust, args)
  data.table::data.table(
    policy_id = "pronapred_2018",
    outcome = outcome,
    spec_id = spec_id,
    bandwidth_left = as.numeric(fit$bws[1, 1]),
    bandwidth_right = as.numeric(fit$bws[1, 2]),
    estimate_conventional = as.numeric(fit$coef[1, 1]),
    estimate_bias_corrected = as.numeric(fit$coef[2, 1]),
    std_error_robust = as.numeric(fit$se[3, 1]),
    p_value_robust = as.numeric(fit$pv[3, 1]),
    conf_low_robust = as.numeric(fit$ci[3, 1]),
    conf_high_robust = as.numeric(fit$ci[3, 2]),
    effective_left = as.integer(fit$N_h[1]),
    effective_right = as.integer(fit$N_h[2])
  )
}

pronapred_discontinuity <- data.table::rbindlist(c(
  list(rdrobust_binary(pronapred_rd, "pronapred_2018_recipient", "mserd")),
  lapply(c(10000, 20000, 30000, 50000), function(h) {
    rdrobust_binary(
      pronapred_rd,
      "pronapred_2018_recipient",
      paste0("fixed_h", h),
      h = h
    )
  })
), fill = TRUE)

primary_pronapred <- pronapred_discontinuity[spec_id == "mserd"]
pronapred_has_jump <- !(
  primary_pronapred$conf_low_robust <= 0 && primary_pronapred$conf_high_robust >= 0
)

policy_inventory <- data.table::data.table(
  policy_id = c(
    "pronapred_2018",
    "national_police_justice_model_2019",
    "pumot_2019",
    "pmu_pumot_2021",
    "municipal_planning_institutes_2021",
    "state_municipal_governance_thresholds"
  ),
  policy_name = c(
    "Programa Nacional de Prevención del Delito",
    "Modelo Nacional de Policía y Justicia Cívica",
    "Programa de Fomento a la Planeación Urbana, Metropolitana y Ordenamiento Territorial",
    "Programa de Mejoramiento Urbano, vertiente PUMOT",
    "Federal promotion of municipal planning institutes",
    "State municipal-government and electoral rules"
  ),
  timing = c(
    "pre-FORTASEG-rule baseline",
    "same year as primary rule",
    "same year as primary rule",
    "post-abolition",
    "post-abolition",
    "varies by state and reform year"
  ),
  substantive_domain = c(
    "crime prevention",
    "police and civic justice",
    "urban planning",
    "urban planning",
    "municipal administrative capacity",
    "municipal governance"
  ),
  threshold_role = c(
    "Population of at least 100,000 entered the selection criteria; final selection was two municipalities per state.",
    "The federal implementation announcement targeted 130 cities with more than 100,000 inhabitants.",
    "Municipalities above 100,000 in the 2018 National Urban System entered the target population.",
    "Maximum support changed between the 15,000-100,000 and 100,000-400,000 population bands.",
    "The 2021 federal reform promotes IMPLAN institutions for municipalities with at least 100,000 inhabitants.",
    "Several state laws use 100,000 inhabitants for council size, municipal structure, or electoral rules."
  ),
  actual_receipt_audit = c(
    "complete official list of 64 municipalities transcribed and tested",
    "unresolved critical: municipality-year implementation traffic-light or roster is not available in the current project",
    "unresolved: official rules found; complete 2019 municipal recipient list not yet machine-readable",
    "unresolved: official rules found; realized 2021 municipal support must be cross-checked",
    "unresolved: implementation and timing must be mapped municipality by municipality",
    "unresolved: state-by-year legal matrix must be constructed before state exclusions can be interpreted"
  ),
  discontinuity_result = c(
    paste0(
      "RBC estimate ", round(primary_pronapred$estimate_bias_corrected, 4),
      "; robust CI [", round(primary_pronapred$conf_low_robust, 4), ", ",
      round(primary_pronapred$conf_high_robust, 4), "]"
    ),
    "not estimable from currently recovered implementation data",
    "not estimable from currently recovered recipient data",
    "not estimable from currently recovered recipient data",
    "not estimable from currently recovered implementation data",
    "not estimable until the state-year legal matrix is complete"
  ),
  risk_to_fortaseg_exclusion = c(
    if (pronapred_has_jump) "high" else "low_after_receipt_audit",
    "unresolved_critical",
    "unresolved_high",
    "unresolved_high_for_post_2020_outcomes",
    "unresolved_high_for_post_2020_outcomes",
    "unresolved_state_specific"
  ),
  source_url = c(
    "https://sidof.segob.gob.mx/notas/docFuente/5511236",
    "https://www.gob.mx/sspc/prensa/el-sesnsp-construye-el-modelo-nacional-de-policia-basado-en-casos-de-exito-de-todo-el-pais-205444",
    "https://dof.gob.mx/nota_detalle_popup.php?codigo=5551585",
    "https://sidof.segob.gob.mx/notas/docFuente/5609367",
    "https://www.dof.gob.mx/abrirPDF.php?anio=2021&archivo=01062021-MAT.pdf&repo=repositorio%2F",
    "state statutes require a separate sourced legal crosswalk"
  )
)

audit_status <- data.table::data.table(
  audit = "common_100k_policy_thresholds",
  status = if (
    policy_inventory[grepl("^unresolved", risk_to_fortaseg_exclusion), .N] == 0L
  ) "cleared" else "not_cleared",
  primary_reporting_rule = if (
    policy_inventory[grepl("^unresolved", risk_to_fortaseg_exclusion), .N] == 0L
  ) {
    "FORTASEG fuzzy-RD Wald may be reported as the primary local causal effect."
  } else {
    paste(
      "Report the reduced-form discontinuity as the primary effect of crossing the 100,000-person policy threshold;",
      "keep the FORTASEG fuzzy-RD Wald secondary until the National Police and Civic Justice Model, PUMOT, and state-law co-treatments are ruled out at the cutoff."
    )
  },
  pronapred_recipients = nrow(pronapred),
  pronapred_recipients_within_20k = pronapred_rd[
    abs(running_population) <= 20000, sum(pronapred_2018_recipient)
  ],
  generated_at = as.character(Sys.time())
)

write_tabular(
  pronapred_recipient_audit,
  "policy_confounders/pronapred_2018_recipient_audit"
)
write_tabular(
  pronapred_discontinuity,
  "models/rd_population_pronapred_2018_discontinuity"
)
write_tabular(
  policy_inventory,
  "policy_confounders/population_100k_policy_inventory"
)
write_tabular(
  audit_status,
  "policy_confounders/population_100k_exclusion_audit_status"
)

message("Population-threshold policy-confounder audit status: ", audit_status$status)
message(audit_status$primary_reporting_rule)
