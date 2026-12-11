source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
load_required_packages()
setup_processed_dirs()

efipem_long <- data.table::as.data.table(
  arrow::read_parquet(file.path(processed_dir, "efipem", "efipem_municipal_annual_long_2015_onward.parquet"))
)

manual_dictionary <- unique(efipem_long[
  topic == "Egresos" & category %in% c("Partida Genérica", "Subpartida Genérica"),
  .(category, category_description, description_key)
])
data.table::setorder(manual_dictionary, category, description_key)

core_keys <- c(
  "seguridad publica y transito",
  "seguridad publica",
  "instituciones y programas seguridad publica"
)

broad_conservative_addons <- c(
  "materiales seguridad publica",
  "prendas proteccion para seguridad publica y nacional",
  "equipo defensa y seguridad",
  "refacciones y accesorios menores equipo defensa y seguridad",
  "reparacion y mantenimiento equipo defensa y seguridad",
  "servicios proteccion y seguridad"
)

extended_sensitivity_addons <- c(
  "otros materiales para seguridad",
  "servicios vigilancia",
  "participaciones por vigilancia en cumplimiento leyes y custodia valores",
  "servicios recaudacion traslado y custodia valores",
  "sustancias y materiales explosivos"
)

manual_dictionary[, `:=`(
  security_manual_class = data.table::fcase(
    description_key %in% core_keys, "public_security_core",
    description_key %in% broad_conservative_addons, "public_security_broad_conservative_addon",
    description_key %in% extended_sensitivity_addons, "public_security_extended_sensitivity_addon",
    grepl("seguridad social", description_key), "exclude_security_social",
    description_key %in% c(
      "prendas seguridad y proteccion personal",
      "vestuario y uniformes",
      "otros vestuario blancos prendas proteccion y articulos deportivos",
      "otros equipos defensa y medico",
      "reparacion y mantenimiento equipo defensa y seguridad e instalacion reparacion y mantenimiento equipo e instrumental medico y laboratorio"
    ), "exclude_ambiguous_or_mixed",
    default = "exclude_not_security"
  ),
  included_security_core = description_key %in% core_keys,
  included_security_broad_conservative = description_key %in% c(core_keys, broad_conservative_addons),
  included_security_extended_sensitivity = description_key %in% c(core_keys, broad_conservative_addons, extended_sensitivity_addons),
  manual_review_status = "reviewed_by_codex_2026_06_15"
)]

manual_dictionary[, classification_note := data.table::fcase(
  security_manual_class == "public_security_core",
    "Etiqueta explicita de seguridad publica municipal.",
  security_manual_class == "public_security_broad_conservative_addon",
    "Insumo, equipo, mantenimiento o servicio directamente etiquetado como seguridad publica, defensa y seguridad, o proteccion y seguridad.",
  security_manual_class == "public_security_extended_sensitivity_addon",
    "Concepto posiblemente relacionado con seguridad, pero menos especifico a seguridad publica municipal; usar solo en sensibilidad.",
  security_manual_class == "exclude_security_social",
    "Seguridad social, no seguridad publica.",
  security_manual_class == "exclude_ambiguous_or_mixed",
    "Concepto generico o mezclado con otros sectores; excluido de la definicion principal.",
  default = "No corresponde a seguridad publica."
)]

manual_dictionary[, manual_dictionary_id := .I]
data.table::setcolorder(
  manual_dictionary,
  c(
    "manual_dictionary_id", "category", "category_description", "description_key",
    "security_manual_class", "included_security_core",
    "included_security_broad_conservative", "included_security_extended_sensitivity",
    "classification_note", "manual_review_status"
  )
)

security_manual_lines <- merge(
  efipem_long[topic == "Egresos" & category %in% c("Partida Genérica", "Subpartida Genérica")],
  manual_dictionary,
  by = c("category", "category_description", "description_key"),
  all.x = TRUE
)

security_manual_panel <- security_manual_lines[, .(
  security_manual_core_expenditure = sum(value_nominal[included_security_core == TRUE], na.rm = TRUE),
  security_manual_broad_conservative_expenditure = sum(value_nominal[included_security_broad_conservative == TRUE], na.rm = TRUE),
  security_manual_extended_sensitivity_expenditure = sum(value_nominal[included_security_extended_sensitivity == TRUE], na.rm = TRUE)
), by = .(year, cvegeo, cve_ent, cve_mun)]

manual_diagnostics <- manual_dictionary[, .N, by = .(
  security_manual_class,
  included_security_core,
  included_security_broad_conservative,
  included_security_extended_sensitivity
)][order(security_manual_class)]

manual_coverage <- security_manual_panel[, .(
  municipality_years = .N,
  municipalities = data.table::uniqueN(cvegeo),
  core_nonzero = sum(security_manual_core_expenditure > 0, na.rm = TRUE),
  broad_conservative_nonzero = sum(security_manual_broad_conservative_expenditure > 0, na.rm = TRUE),
  extended_sensitivity_nonzero = sum(security_manual_extended_sensitivity_expenditure > 0, na.rm = TRUE),
  core_total = sum(security_manual_core_expenditure, na.rm = TRUE),
  broad_conservative_total = sum(security_manual_broad_conservative_expenditure, na.rm = TRUE),
  extended_sensitivity_total = sum(security_manual_extended_sensitivity_expenditure, na.rm = TRUE)
), by = year][order(year)]

write_tabular(manual_dictionary, "efipem/efipem_security_manual_dictionary", csv = TRUE, parquet = TRUE)
write_tabular(security_manual_lines, "efipem/efipem_security_manual_classified_lines", csv = FALSE, parquet = TRUE)
write_tabular(security_manual_panel, "efipem/efipem_security_manual_municipality_year", csv = TRUE, parquet = TRUE)
write_tabular(manual_diagnostics, "efipem/efipem_security_manual_dictionary_diagnostics", csv = TRUE, parquet = TRUE)
write_tabular(manual_coverage, "efipem/efipem_security_manual_coverage", csv = TRUE, parquet = TRUE)

write_build_manifest()
