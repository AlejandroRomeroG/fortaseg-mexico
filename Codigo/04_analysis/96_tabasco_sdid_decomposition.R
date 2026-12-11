# Descomposición aditiva del ajuste SDID estatal ya estimado en el script 93.
source("Codigo/utils/00_helpers.R", encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("data.table", "digest"))
setDTthreads(1L)

input <- file.path(root, "output", "high_coverage_sdid_2026_11_27")
out <- file.path(root, "output", "tabasco_2022_2026_11_28")
dir.create(out, recursive = TRUE, showWarnings = FALSE)
years <- 2015:2024
pre <- 2015:2020
post <- 2021:2024
read_tabasco <- function(name) {
  path <- file.path(input, paste0(name, ".csv"))
  ids <- intersect(names(fread(path, nrows = 0)), c("cve_ent", "cvegeo", "excluded_cvegeo", "top_cvegeo"))
  fread(path, na.strings = "NA", colClasses = list(character = ids))[cve_ent == "27"]
}
full_fit <- function(d) d[stage == "withdrawal" & scenario == "full"]
near <- function(x, y) isTRUE(all.equal(as.numeric(x), as.numeric(y), tolerance = 1e-8))

sample <- read_tabasco("sample")[include == TRUE, .(cvegeo, municipality, group, population_fixed)]
donors <- full_fit(read_tabasco("weights_units"))[, .(cvegeo, unit_weight = weight)]
times <- full_fit(read_tabasco("weights_time"))[, .(year, time_weight = weight)]
published <- full_fit(read_tabasco("annual"))[order(year)]
fit <- full_fit(read_tabasco("fits"))
panel <- read_tabasco("panel")[cvegeo %chin% sample$cvegeo,
    .(cvegeo, year, spending_pc = security_pc, spending_real_2020 = security_public_broad_expenditure_real_2020)]
assigned_ids <- sample[group == "assigned_2020", cvegeo]
donor_ids <- sample[group == "never_assigned", cvegeo]
stopifnot(!anyDuplicated(sample$cvegeo), !anyDuplicated(donors$cvegeo), !anyDuplicated(times$year),
          !anyDuplicated(panel, by = c("cvegeo", "year")), !anyDuplicated(published$year),
          all(is.finite(panel$spending_pc)), all(is.finite(panel$spending_real_2020)),
          nrow(fit) == 1L, fit$n_treated == length(assigned_ids), fit$n_donors == length(donor_ids),
          length(assigned_ids) == 10L, setequal(donor_ids, c("27011", "27015")),
          setequal(donors$cvegeo, donor_ids), all(donors$unit_weight >= 0), near(sum(donors$unit_weight), 1),
          identical(sort(times$year), pre), all(times$time_weight >= 0), near(sum(times$time_weight), 1),
          nrow(panel) == nrow(sample)*length(years), all(panel[, identical(sort(year), years), by = cvegeo]$V1))

# s_i = 1/N para asignados y -omega_i para donantes; los pesos publicados por
# municipio son positivos dentro de cada grupo. La corrección se reparte usando
# la trayectoria previa del propio municipio y los mismos lambda para todos.
unit <- merge(sample, donors, by = "cvegeo", all.x = TRUE)
unit[group == "assigned_2020", unit_weight := 1 / length(assigned_ids)]
unit[, signed_weight := fifelse(group == "assigned_2020", unit_weight, -unit_weight)]
unit[, component := fcase(group == "assigned_2020", "assigned",
                          cvegeo == "27011", "jonuta", cvegeo == "27015", "tacotalpa")]
stopifnot(!anyNA(unit$signed_weight), !anyNA(unit$component), near(sum(unit$signed_weight), 0))

municipal <- merge(panel, unit, by = "cvegeo")
municipal <- merge(municipal, times, by = "year", all.x = TRUE)
municipal[year %in% post, time_weight := 0]
setorder(municipal, cvegeo, year)
stopifnot(near(municipal$spending_pc, municipal$spending_real_2020 / municipal$population_fixed))
municipal[, baseline_pc := sum(time_weight * spending_pc), by = cvegeo]
municipal[, `:=`(change_from_baseline_pc = spending_pc - baseline_pc,
                annual_change_pc = spending_pc - shift(spending_pc)), by = cvegeo]
municipal[, `:=`(weighted_level = signed_weight * spending_pc,
                weighted_baseline = signed_weight * baseline_pc,
                contribution = signed_weight * change_from_baseline_pc,
                change_contribution = signed_weight * annual_change_pc)]
setcolorder(municipal, c("cvegeo", "municipality", "group", "component", "year", "unit_weight",
  "signed_weight", "time_weight", "population_fixed", "spending_real_2020", "spending_pc", "baseline_pc",
  "change_from_baseline_pc", "weighted_level", "weighted_baseline", "contribution", "annual_change_pc",
  "change_contribution"))

parts <- municipal[, .(observed = sum(weighted_level[group == "assigned_2020"]),
  donor_weighted = -sum(weighted_level[group == "never_assigned"]), baseline_gap = sum(weighted_baseline),
  assigned_contribution = sum(contribution[component == "assigned"]),
  jonuta_contribution = sum(contribution[component == "jonuta"]),
  tacotalpa_contribution = sum(contribution[component == "tacotalpa"]),
  assigned_change = sum(change_contribution[component == "assigned"]),
  jonuta_change = sum(change_contribution[component == "jonuta"]),
  tacotalpa_change = sum(change_contribution[component == "tacotalpa"])), by = year][order(year)]
parts[, `:=`(predicted = donor_weighted + baseline_gap,
            gap = assigned_contribution + jonuta_contribution + tacotalpa_contribution,
            gap_change = assigned_change + jonuta_change + tacotalpa_change)]
stopifnot(identical(parts$year, published$year), near(parts$baseline_gap, rep(fit$baseline_gap, nrow(parts))),
          near(parts$gap, parts$observed - parts$predicted),
          near(parts$gap_change[-1L], diff(parts$gap)), near(parts$gap, published$gap),
          near(parts$observed, published$observed), near(parts$donor_weighted, published$donor_weighted),
          near(parts$predicted, published$predicted), near(parts[year %in% post, mean(gap)], fit$att))

# Para explicar el promedio, el año 2022 pesa 1/4. Para explicar el salto
# interanual se mantienen omega y lambda fijos, de modo que la base se cancela.
component_year <- municipal[year %in% post, .(value = sum(contribution)), by = .(component, year)]
component_year <- rbind(component_year, parts[year %in% post, .(component = "total", year, value = gap)])
periods <- component_year[, .(
  mean_2021_2024 = mean(value),
  gap_component_2022 = value[year == 2022L],
  contribution_2022_to_four_year_mean = value[year == 2022L] / length(post),
  contribution_other_years_to_four_year_mean = sum(value[year != 2022L]) / length(post),
  mean_other_three_years = mean(value[year != 2022L]),
  change_2021_to_2022 = value[year == 2022L] - value[year == 2021L],
  change_2022_to_2023 = value[year == 2023L] - value[year == 2022L]), by = component]
stopifnot(near(periods$mean_2021_2024,
  periods$contribution_2022_to_four_year_mean + periods$contribution_other_years_to_four_year_mean))
for (v in setdiff(names(periods), "component")) {
  stopifnot(near(periods[component != "total", sum(get(v))], periods[component == "total", get(v)]))
}
source_files <- file.path(input, paste0(c("sample","panel","weights_time","weights_units","annual","fits"), ".csv"))
sources <- data.table(path = substring(source_files, nchar(root) + 2L),
  sha256 = vapply(source_files, function(p) digest::digest(file = p, algo = "sha256"), character(1)))
for (result in list(municipal, parts, periods)) {
  result[, design_status := "historical_two_donor_fit_includes_jonuta_2018_beneficiary"]
}
fwrite(municipal, file.path(out, "municipal_contributions.csv"), na = "NA")
fwrite(parts, file.path(out, "gap_decomposition.csv"), na = "NA")
fwrite(periods, file.path(out, "period_contributions.csv"), na = "NA")
fwrite(sources, file.path(out, "sdid_decomposition_inputs.csv"))
