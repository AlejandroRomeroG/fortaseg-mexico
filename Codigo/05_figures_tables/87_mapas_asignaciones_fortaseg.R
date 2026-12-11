# Ejecutar desde la raíz: Rscript Codigo/05_figures_tables/87_mapas_asignaciones_fortaseg.R
source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("data.table", "ggplot2", "sf", "ragg"))

anios <- 2016:2020
claves_entidad <- sprintf("%02d", 1:32)
dir_geo <- file.path(raw_dir, "marco_geoestadistico")
dir_fortaseg <- file.path(processed_dir, "fortaseg")
dir_salida <- file.path(root, "output", "mapas_fortaseg")

# La base de asignaciones incluye dos componentes en 2016 y el monto
# federal convenido en 2020. Se suman los componentes de cada municipio-año.
registros <- fread(
  file.path(dir_fortaseg, "fortaseg_allocations_municipality_year.csv"),
  select = c("year", "cvegeo", "amount_nominal", "amount_type"),
  colClasses = c(cvegeo = "character", amount_nominal = "numeric")
)
stopifnot(
  setequal(registros$year, anios),
  all(grepl("^[0-9]{5}$", registros$cvegeo)),
  all(is.finite(registros$amount_nominal) & registros$amount_nominal > 0),
  anyDuplicated(registros, by = c("year", "cvegeo", "amount_type")) == 0L
)
asignaciones <- registros[, .(monto_nominal = sum(amount_nominal)), by = .(year, cvegeo)]
auditoria <- fread(
  file.path(dir_fortaseg, "fortaseg_allocations_diagnostics.csv"),
  colClasses = c(amount_nominal = "numeric")
)
totales <- asignaciones[, .(municipios = .N, monto_nominal = sum(monto_nominal)), by = year]
totales <- totales[match(anios, year)]
auditoria <- auditoria[match(anios, year)]
stopifnot(
  all(auditoria$unmatched == 0),
  all(totales$municipios == auditoria$n_municipalities),
  all(abs(totales$monto_nominal - auditoria$amount_nominal) < 0.01)
)

deflactor <- fread(file.path(processed_dir, "deflators", "inpc_annual_deflator_2020.csv"))
deflactor <- deflactor[year %in% anios]
stopifnot(
  setequal(deflactor$year, anios),
  anyDuplicated(deflactor$year) == 0L,
  all(deflactor$base_year == 2020),
  all(is.finite(deflactor$deflator_to_2020) & deflactor$deflator_to_2020 > 0),
  deflactor[year == 2020L, deflator_to_2020] == 1
)
asignaciones[deflactor, on = "year", millones_2020 := monto_nominal * i.deflator_to_2020 / 1e6]
stopifnot(all(is.finite(asignaciones$millones_2020) & asignaciones$millones_2020 > 0))

# La misma cartografía de INEGI se usa en todos los paneles.
archivos_municipales <- file.path(dir_geo, sprintf("wscatgeo_v2_geo_mgem_%s.geojson", claves_entidad))
municipios <- do.call(rbind, lapply(archivos_municipales, function(archivo) {
  st_read(archivo, quiet = TRUE)["cvegeo"]
}))
entidades <- st_read(file.path(dir_geo, "wscatgeo_v2_geo_mgee_all.geojson"), quiet = TRUE)["cve_ent"]
stopifnot(
  all(grepl("^[0-9]{5}$", municipios$cvegeo)),
  anyDuplicated(municipios$cvegeo) == 0L,
  setequal(substr(municipios$cvegeo, 1, 2), claves_entidad),
  setequal(entidades$cve_ent, claves_entidad),
  anyDuplicated(entidades$cve_ent) == 0L
)
sin_poligono <- setdiff(asignaciones$cvegeo, municipios$cvegeo)
if (length(sin_poligono)) {
  stop("Hay asignaciones sin polígono municipal: ", paste(sin_poligono, collapse = ", "), call. = FALSE)
}

# Proyección cónica conforme de Lambert de INEGI. La simplificación de
# 150 metros queda por debajo de la resolución de los paneles nacionales.
municipios <- st_simplify(st_transform(municipios, 6372), dTolerance = 150)
entidades <- st_simplify(st_transform(entidades, 6372), dTolerance = 150)
stopifnot(
  !any(st_is_empty(municipios)), all(st_is_valid(municipios)),
  !any(st_is_empty(entidades)), all(st_is_valid(entidades))
)

panel <- CJ(year = anios, cvegeo = municipios$cvegeo)
panel[asignaciones, on = .(year, cvegeo), millones_2020 := i.millones_2020]
panel[, con_asignacion := !is.na(millones_2020)]
stopifnot(nrow(panel[con_asignacion == TRUE]) == nrow(asignaciones))

leyenda_binaria <- c("Con asignación", "Sin asignación registrada")
panel[, asignacion := factor(leyenda_binaria[ifelse(con_asignacion, 1L, 2L)], levels = leyenda_binaria)]
datos_mapa <- st_sf(panel, geometry = st_geometry(municipios)[match(panel$cvegeo, municipios$cvegeo)])
etiquetas_anuales <- setNames(sprintf("%d · %d con asignación", anios, totales$municipios), anios)

sin_asignacion <- "#E5E9ED"
fuente_asignaciones <- paste(
  "El DOF publica las asignaciones de 2016–2019.",
  "El Anexo A del SESNSP reporta el monto convenido de 2020."
)
nota_geografia <- paste(
  "2016 incluye el complemento por compromisos de SUBSEMUN 2015.",
  "Límites fijos del INEGI, consulta de mayo de 2026."
)

tema_mapa <- theme_void(base_size = 13) +
  theme(
    plot.background = element_rect(fill = "white", colour = NA),
    plot.title = element_text(size = 24, face = "bold", colour = "#172E3B", margin = margin(b = 6)),
    plot.subtitle = element_text(size = 12, colour = "#435967", margin = margin(b = 18)),
    plot.title.position = "plot",
    plot.caption = element_text(size = 9, colour = "#435967", hjust = 0, lineheight = 1.25,
                                margin = margin(t = 14)),
    plot.caption.position = "plot",
    strip.text = element_text(size = 13, face = "bold", colour = "#172E3B", margin = margin(b = 2)),
    panel.spacing = grid::unit(12, "pt"),
    legend.position = "inside",
    legend.position.inside = c(5 / 6, 1 / 4),
    legend.title = element_text(size = 11, face = "bold", colour = "#172E3B"),
    legend.text = element_text(size = 10, colour = "#172E3B"),
    plot.margin = margin(22, 26, 18, 26)
  )

mapa_base <- ggplot(datos_mapa) +
  geom_sf(colour = "white", linewidth = 0.08) +
  geom_sf(data = entidades, fill = NA, colour = "#687983", linewidth = 0.16, inherit.aes = FALSE) +
  coord_sf(datum = NA, expand = FALSE) +
  tema_mapa

mapa_beneficiarios <- mapa_base +
  aes(fill = asignacion) +
  facet_wrap(vars(year), ncol = 3, labeller = labeller(year = etiquetas_anuales)) +
  scale_fill_manual(values = setNames(c("#176D7E", sin_asignacion), leyenda_binaria)) +
  guides(fill = guide_legend(ncol = 1, override.aes = list(colour = NA))) +
  labs(
    title = "Municipios con asignación de FORTASEG",
    subtitle = "México, 2016–2020 · Incluye las demarcaciones territoriales de la Ciudad de México",
    fill = NULL,
    caption = paste(fuente_asignaciones, nota_geografia, sep = "\n")
  )

mapa_montos <- mapa_base +
  aes(fill = millones_2020) +
  facet_wrap(vars(year), ncol = 3) +
  scale_fill_gradientn(
    colours = c("#A0CDD6", "#5198B1", "#26678B", "#133A61"),
    transform = "log10",
    breaks = c(5, 10, 20, 40, 80, 120),
    na.value = sin_asignacion
  ) +
  guides(fill = guide_colourbar(
    direction = "horizontal",
    theme = theme(legend.title.position = "top", legend.key.width = grid::unit(3.2, "in"))
  )) +
  labs(
    title = "Monto de FORTASEG asignado por municipio",
    subtitle = "México, 2016–2020 · En gris, municipios sin asignación registrada",
    fill = "Millones de pesos de 2020\nEscala logarítmica común",
    caption = paste(paste(fuente_asignaciones, "Montos deflactados con el INPC anual."), nota_geografia, sep = "\n")
  )

dir.create(dir_salida, recursive = TRUE, showWarnings = FALSE)
ggsave(file.path(dir_salida, "mapa_fortaseg_beneficiarios_2016_2020.png"), mapa_beneficiarios,
       width = 13.5, height = 8.2, dpi = 300, device = ragg::agg_png, bg = "white")
ggsave(file.path(dir_salida, "mapa_fortaseg_montos_2016_2020.png"), mapa_montos,
       width = 13.5, height = 8.2, dpi = 300, device = ragg::agg_png, bg = "white")
