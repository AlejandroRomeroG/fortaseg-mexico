# LP-DiD del retiro simultáneo. Dentro de una entidad hay una sola cohorte de retiro.
source("Codigo/utils/00_helpers.R", encoding = "UTF-8")
load_required_packages(c("data.table", "digest"))
setDTthreads(1L)
out <- file.path(root, "output", "lp_did_2026_11_30")
prior <- file.path(root, "output", "high_coverage_sdid_2026_11_27")
audit <- file.path(root, "output", "tabasco_2022_2026_11_28")
dir.create(out, recursive = TRUE, showWarnings = FALSE)
read_ids <- function(dir, name) {
  path <- file.path(dir, paste0(name, ".csv"))
  ids <- intersect(names(fread(path, nrows = 0)), c("cve_ent", "cvegeo"))
  fread(path, colClasses = list(character = ids), na.strings = "NA")
}
states <- read_ids(prior, "coverage")[selected == TRUE, .(cve_ent, state_name)]
sample <- read_ids(prior, "sample")
tab <- read_ids(audit, "donor_roster_audit")[year == 2020L]
stopifnot(!anyDuplicated(sample$cvegeo), !anyDuplicated(tab$cvegeo),
          setequal(sample[cve_ent == "27", cvegeo], tab$cvegeo))
sample[tab, on = "cvegeo", group := i.audited_group]
sample[, eligible := include & group %chin% c("assigned_2020", "never_assigned")]
unit <- sample[eligible == TRUE, .(cvegeo, cve_ent, municipality, treated = group == "assigned_2020")]
d <- merge(read_ids(prior, "panel")[, .(cvegeo, year, security_pc)], unit, by = "cvegeo")
stopifnot(!anyDuplicated(d, by = c("cvegeo", "year")), !anyNA(d$security_pc),
          all(d[, identical(sort(year), 2015:2024), by = cvegeo]$V1))
support <- merge(states, unit[, .(n_treated = sum(treated), n_controls = sum(!treated)), by = cve_ent],
                 by = "cve_ent", all.x = TRUE)
support[is.na(n_treated), `:=`(n_treated = 0L, n_controls = 0L)]
support[, status := fcase(n_treated == 0L & n_controls == 0L, "no_groups",
  n_treated == 0L, "no_assigned", n_controls == 0L, "no_controls",
  n_controls == 1L, "single_control", default = "multiple_controls")]
d[, `:=`(base2020 = security_pc[year == 2020L], base2018 = security_pc[year == 2018L],
         base15_18 = mean(security_pc[year <= 2018L]), base15_20 = mean(security_pc[year <= 2020L])),
  by = cvegeo]
did <- function(x, tr) {
  if (!any(tr) || all(tr)) return(NA_real_)
  mean(x[tr]) - mean(x[!tr])
}
# En cada horizonte hay un solo cambio por municipio. Para el cuatrienio
# primero se promedian los años del mismo municipio, conservando su covarianza.
contrast <- function(x, tr) {
  b <- did(x, tr)
  n <- c(sum(tr), sum(!tr))
  missing <- list(estimate = b, se = NA_real_, df = NA_real_, low = NA_real_, high = NA_real_)
  if (any(n < 2L)) return(missing)
  v <- c(var(x[tr]), var(x[!tr])) / n
  if (sum(v) == 0) return(missing)
  se <- sqrt(sum(v))
  df <- sum(v)^2 / sum(v^2 / (n - 1))
  margin <- qt(.975, df) * se
  list(estimate = b, se = se, df = df, low = b - margin, high = b + margin)
}
annual <- read_ids(prior, "annual")[(cve_ent == "27" & scenario == "omit_top") |
                                   (cve_ent != "27" & scenario == "full")]
stopifnot(!anyDuplicated(annual, by = c("cve_ent", "stage", "year")),
          !("27011" %chin% unit$cvegeo))
grid <- merge(CJ(cve_ent = support$cve_ent, year = 2015:2024), support, by = "cve_ent")
diffs <- d[, c(contrast(security_pc - base2020, treated), list(
  premean_estimate = did(security_pc - base15_20, treated),
  observed = if (any(treated)) mean(security_pc[treated]) else NA_real_,
  control_mean = if (any(!treated)) mean(security_pc[!treated]) else NA_real_)), by = .(cve_ent, year)]
paths <- merge(grid, diffs, by = c("cve_ent", "year"), all.x = TRUE)
bench <- annual[stage == "withdrawal", .(cve_ent, year, sdid_gap = gap, published_equal = gap_equal)]
paths <- merge(paths, bench, by = c("cve_ent", "year"), all.x = TRUE)
stopifnot(identical(is.na(paths$premean_estimate), is.na(paths$published_equal)),
          max(abs(paths$premean_estimate - paths$published_equal), na.rm = TRUE) < 1e-8)
paths[, `:=`(event_time = year - 2021L, published_equal = NULL)]
hold <- d[year %in% 2019:2020, .(lp_error = did(security_pc - base2018, treated),
    premean_error = did(security_pc - base15_18, treated)), by = .(cve_ent, year)]
hold <- merge(grid[year %in% 2019:2020], hold, by = c("cve_ent", "year"), all.x = TRUE)
hold <- merge(hold, annual[stage == "holdout" & period == "holdout",
  .(cve_ent, year, sdid_error = gap, published_equal = gap_equal)], by = c("cve_ent", "year"), all.x = TRUE)
stopifnot(max(abs(hold$premean_error - hold$published_equal), na.rm = TRUE) < 1e-8)
hold[, published_equal := NULL]
rmse <- function(x) sqrt(mean(x^2))
pred <- hold[, .(rmse_lp = rmse(lp_error), rmse_premean = rmse(premean_error), rmse_sdid = rmse(sdid_error)),
             by = cve_ent]
averages <- d[year >= 2021L, .(change = mean(security_pc - base2020)), by = .(cve_ent, cvegeo, treated)]
post <- averages[, contrast(change, treated), by = cve_ent]
summary <- Reduce(function(x, y) merge(x, y, by = "cve_ent", all.x = TRUE),
  list(support, post, paths[year >= 2021L, .(premean_estimate = mean(premean_estimate),
    sdid_estimate = mean(sdid_gap)), by = cve_ent],
    paths[year <= 2019L, .(max_abs_prior = max(abs(estimate))), by = cve_ent], pred))
# Con pesos iguales no hay un único control de máximo peso. Retirar cada uno
# muestra la dispersión de la media posterior sin desempatar de forma arbitraria.
omissions <- averages[treated == FALSE, .(omitted = cvegeo, cve_ent)]
omissions[, estimate := vapply(seq_len(.N), function(i) {
  s <- averages[cve_ent == omissions$cve_ent[i] & cvegeo != omissions$omitted[i]]
  did(s$change, s$treated)
}, numeric(1))]
omissions <- merge(omissions, unit[, .(omitted = cvegeo, municipality)], by = "omitted")
span <- omissions[is.finite(estimate), .(omit_min = min(estimate), omit_max = max(estimate)), by = cve_ent]
summary <- merge(summary, span, by = "cve_ent", all.x = TRUE)

# Diagnóstico de medición en el único comparador auditado de Tabasco.
items <- merge(read_ids(audit, "municipal_items")[, .(cvegeo, year, item_id, category_description, value_pc)],
               unit[cve_ent == "27"], by = "cvegeo")
items[, base2020 := value_pc[year == 2020L], by = .(cvegeo, item_id)]
tab_items <- items[, .(estimate = did(value_pc - base2020, treated)),
                   by = .(year, item_id, category_description)][order(year, item_id)]
recon <- merge(tab_items[, .(reconstructed = sum(estimate)), by = year], paths[cve_ent == "27"], by = "year")
stopifnot(nrow(recon) == 10L, max(abs(recon$reconstructed - recon$estimate)) < 1e-8,
          nrow(paths) == 80L, nrow(hold) == 16L, nrow(summary) == 8L)
inputs <- c(file.path(prior, paste0(c("coverage", "sample", "panel", "annual"), ".csv")),
            file.path(audit, paste0(c("donor_roster_audit", "municipal_items"), ".csv")))
tables <- list(withdrawal_paths = paths, withdrawal_holdout = hold, withdrawal_summary = summary,
  withdrawal_omissions = omissions, withdrawal_tabasco_items = tab_items,
  withdrawal_sample = sample[, .(cve_ent, cvegeo, municipality, group, eligible, population_fixed, train_observed)],
  withdrawal_inputs = data.table(path = substring(inputs, nchar(root) + 2L),
    sha256 = vapply(inputs, function(p) digest::digest(file = p, algo = "sha256"), character(1))))
for (name in names(tables)) fwrite(tables[[name]], file.path(out, paste0(name, ".csv")), na = "NA")
