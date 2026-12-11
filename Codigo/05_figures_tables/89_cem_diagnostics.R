# Desde la raíz: Rscript Codigo/05_figures_tables/89_cem_diagnostics.R
# Figura de los tres resultados primarios del experimento de retiro.
source("Codigo/utils/00_helpers.R", encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("data.table", "ggplot2", "ragg"))

out_dir <- file.path(root, "output", "cem_fortaseg_2026_11_27")
support <- fread(file.path(out_dir, "support.csv"))
balance <- fread(file.path(out_dir, "balance.csv"))
outcomes <- c(security_ihs = "Gasto en\nseguridad", narcomenudeo = "Narcomenudeo",
              homicide_inegi = "Homicidio\nINEGI")
designs <- c(eligible = "Elegibles", main = "CEM principal", fine = "CEM fino",
             bins_only = "Sólo intervalos")
scopes <- c(national = "Nacional", cases = "Ocho entidades")
filter_rows <- function(d) {
  d[scope %in% names(scopes) & outcome %in% names(outcomes) &
    ((sample == "eligible" & design == "main") | sample == "cem")]
}
cells <- filter_rows(support)
covariates <- c("logpop", "marg", "logrev", "base_hom")
balance_cells <- filter_rows(balance)[, {
  stopifnot(.N == length(covariates), setequal(variable, covariates))
  .(max_smd = if (all(is.finite(smd))) max(abs(smd)) else NA_real_)
}, by = .(scope, outcome, design, sample)]
keys <- c("scope", "outcome", "design", "sample")
stopifnot(nrow(cells) == 24L, nrow(balance_cells) == 24L,
          !anyDuplicated(cells, by = keys), !anyDuplicated(balance_cells, by = keys))
cells <- merge(cells, balance_cells, by = keys)
stopifnot(nrow(cells) == 24L,
          isTRUE(all.equal(cells$max_smd, cells$max_abs_smd, tolerance = 1e-10)))
denominators <- cells[sample == "eligible", .(scope, outcome, eligible_treated = recipients)]
cells <- merge(cells, denominators, by = c("scope", "outcome"))
stopifnot(nrow(cells) == 24L, all(cells$eligible_treated > 0),
          all(cells$recipients >= 0 & cells$recipients <= cells$eligible_treated))

cells[, `:=`(
  specification = factor(ifelse(sample == "eligible", "eligible", design),
                         levels = rev(names(designs)), labels = rev(unname(designs))),
  measure = factor(outcome, levels = names(outcomes), labels = unname(outcomes)),
  universe = factor(scope, levels = names(scopes), labels = unname(scopes))
)]
retention_title <- "A. Receptores retenidos / elegibles"
balance_title <- "B. Máxima diferencia estandarizada absoluta"
retention_colour <- scales::col_numeric(c("#f7fafb", "#88b8c5"), domain = c(0, 1))
balance_colour <- scales::col_numeric(c("#fffaf4", "#dfaa72"),
                                      domain = c(0, max(cells$max_smd, na.rm = TRUE)))
labels <- c("universe", "specification", "measure")
retention <- cells[, .(metric = retention_title, value = sprintf("%d / %d", recipients, eligible_treated),
                       fill = retention_colour(recipients / eligible_treated)), by = labels]
differences <- cells[, .(metric = balance_title,
  value = fifelse(is.finite(max_smd), sprintf("%.2f", max_smd),
                  fifelse(municipalities == 0L, "Sin pares", "Sin balance")),
  fill = fifelse(is.finite(max_smd), balance_colour(max_smd), "#edeff0")), by = labels]
d <- rbind(retention, differences)

plot <- ggplot(d, aes(measure, specification)) +
  geom_tile(aes(fill = fill), width = .97, height = .92) +
  geom_text(aes(label = value), size = 4, colour = "#182c38") +
  facet_grid(rows = vars(universe), cols = vars(metric), switch = "y") +
  scale_fill_identity() +
  scale_x_discrete(position = "top", expand = expansion(add = .5)) +
  scale_y_discrete(expand = expansion(add = .5)) +
  labs(title = "Retención municipal y balance tras el emparejamiento",
       subtitle = "Retiro de FORTASEG en 2021 · Resultados primarios del panel 2017–2024",
       caption = paste(
         "A muestra el número de receptores de 2020 retenidos por el diseño sobre el total elegible para cada resultado.",
         "B resume población, marginación, ingreso por habitante y homicidio en 2015. Valores más cercanos a cero indican mayor balance.",
         "Principal y fino exigen solapamiento en población dentro del estado. Sólo intervalos conserva los cortes del principal y relaja ese requisito.",
         sep = "\n"), x = NULL, y = NULL) +
  theme_minimal(base_size = 13) +
  theme(panel.grid = element_blank(), strip.placement = "outside",
        strip.text.x = element_text(face = "bold", size = 12, margin = margin(b = 8)),
        strip.text.y.left = element_text(face = "bold", size = 12, angle = 90),
        axis.text = element_text(colour = "#243746"),
        axis.text.x.top = element_text(margin = margin(b = 3), size = 11),
        plot.title = element_text(face = "bold", size = 18),
        plot.subtitle = element_text(size = 12, margin = margin(t = 4, b = 14)),
        plot.caption = element_text(size = 10, hjust = 0, lineheight = 1.25, margin = margin(t = 10)),
        plot.caption.position = "plot", plot.title.position = "plot",
        panel.spacing.x = grid::unit(.45, "cm"), panel.spacing.y = grid::unit(.65, "cm"),
        plot.margin = margin(14, 16, 12, 16))
ggsave(file.path(out_dir, "diagnostico_balance_retencion.png"), plot, device = ragg::agg_png,
       width = 13.4, height = 7.6, units = "in", dpi = 180, bg = "white")
