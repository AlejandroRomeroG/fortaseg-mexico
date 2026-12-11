# Atribución aditiva del indicador ya estimado. Se conservan los pesos de cada diseño.
source("Codigo/utils/00_helpers.R", encoding = "UTF-8")
load_required_packages(c("data.table", "arrow", "digest"))
out <- file.path(root, "output", "tabasco_2022_2026_11_28")
prior <- file.path(root, "output", "high_coverage_sdid_2026_11_27")
read_out <- function(dir, file) fread(file.path(dir, file), colClasses = c(cvegeo = "character"), na.strings = "NA")
items <- read_out(out, "municipal_items.csv")
municipal <- read_out(out, "municipal_contributions.csv")
components <- municipal[, .(cvegeo, municipality, year, component, signed_weight, time_weight)]
stopifnot(!anyDuplicated(items, by = c("cvegeo", "item_id", "year")),
          !anyDuplicated(components, by = c("cvegeo", "year")))
published <- fread(file.path(prior, "annual.csv"), colClasses = c(cve_ent = "character"))[
  cve_ent == "27" & stage == "withdrawal"]
times <- fread(file.path(prior, "weights_time.csv"), colClasses = c(cve_ent = "character"))[
  cve_ent == "27" & stage == "withdrawal" & scenario == "omit_top", .(year, lambda = weight)]
remaining <- fread(file.path(prior, "weights_units.csv"), colClasses = c(cve_ent = "character", cvegeo = "character"))[
  cve_ent == "27" & stage == "withdrawal" & scenario == "omit_top"]
stopifnot(nrow(remaining) == 1L, remaining$cvegeo == "27015", remaining$weight == 1,
          nrow(times) == 6L, all(abs(times$lambda - 1/6) < 1e-10))
single <- copy(components[component != "jonuta"])
single[component == "tacotalpa", signed_weight := -1]
single[, time_weight := 0]
single[times, on = "year", time_weight := i.lambda]

decompose <- function(weights, scenario_id) {
  x <- merge(items[include == TRUE, .(cvegeo, year, item_id, category, category_description,
    description_key, value_nominal, value_pc, record_status)], weights, by = c("cvegeo", "year"))
  setorder(x, cvegeo, item_id, year)
  stopifnot(all(is.finite(x$value_pc)), all(x[, .N, by = .(cvegeo, item_id)]$N == 10L),
            nrow(x) == nrow(weights) * uniqueN(items$item_id))
  x[, baseline_item_pc := sum(time_weight * value_pc), by = .(cvegeo, item_id)]
  x[, contribution := signed_weight * (value_pc - baseline_item_pc)]
  x[, change_contribution := signed_weight * (value_pc - shift(value_pc)), by = .(cvegeo, item_id)]
  sums <- x[, .(gap = sum(contribution), change_gap = sum(change_contribution),
    assigned = sum(contribution[component == "assigned"]),
    jonuta = sum(contribution[component == "jonuta"]), tacotalpa = sum(contribution[component == "tacotalpa"])),
    by = .(year, item_id, category_description, description_key)]
  setorder(sums, year, item_id)
  focal <- sums[, .(total_gap = sum(gap), payroll_item = sum(gap[description_key == "seguridad publica y transito"]),
    other_items = sum(gap[description_key != "seguridad publica y transito"])), by = year]
  ref <- merge(focal, published[scenario == scenario_id, .(year, original = gap)], by = "year")
  stopifnot(nrow(ref) == 10L, max(abs(ref$total_gap - ref$original)) < 1e-8,
            all(abs(sums$gap - sums$assigned - sums$jonuta - sums$tacotalpa) < 1e-8))
  focal[, design := scenario_id]
  list(detail = x, summary = sums, focal = focal)
}

old <- decompose(components, "full")
one <- decompose(single, "omit_top")
municipal_check <- old$detail[, .(value = sum(value_pc), contrib = sum(contribution),
                                  change = sum(change_contribution)), by = .(cvegeo, year)]
municipal_check <- merge(municipal_check, municipal, by = c("cvegeo", "year"))
stopifnot(nrow(municipal_check) == 120L, max(abs(municipal_check$value - municipal_check$spending_pc)) < 1e-8,
          max(abs(municipal_check$contrib - municipal_check$contribution)) < 1e-8,
          max(abs(municipal_check$change - municipal_check$change_contribution), na.rm = TRUE) < 1e-8)

# Triangulación nominal. El CNGMD pregunta por la institución encargada de seguridad.
# EFIPEM recoge importes del presupuesto municipal clasificados por objeto y dependencia.
pay <- read_out(out, "payroll_reporting.csv")[cvegeo %chin% c("27011", "27015") &
  year %in% 2021:2023, .(cvegeo, municipality, year, parent_nominal, diverse_nominal,
  named_security_nominal, municipal_total_nominal = expenditure_nominal)]
spend <- items[cvegeo %chin% pay$cvegeo & year %in% 2021:2023,
  .(efipem_broad_nominal = sum(value_nominal)), by = .(cvegeo, year)]
census_path <- file.path(model_inputs_dir, "rd_cngmd2024_panel.parquet")
census <- as.data.table(arrow::read_parquet(census_path, col_select = c("cvegeo", "year",
  "cngmd_security_budget_exercised_nominal", "cngmd_security_payroll_spending_nominal")))
census[, cvegeo := std_cvegeo_from_any(cvegeo)]
external <- merge(merge(pay, spend, by = c("cvegeo", "year")), census, by = c("cvegeo", "year"))
stopifnot(nrow(external) == 6L, !anyDuplicated(external, by = c("cvegeo", "year")))
outputs <- list(item_contributions = old$detail, item_summary = old$summary,
                tacotalpa_only_item_summary = one$summary, focal_line_diagnostic = rbind(old$focal, one$focal),
                cngmd_comparison = external)
for (nm in names(outputs)) fwrite(outputs[[nm]], file.path(out, paste0(nm, ".csv")), na = "NA")
files <- c(file.path(out, c("municipal_items.csv", "municipal_contributions.csv", "payroll_reporting.csv")),
           file.path(prior, c("annual.csv", "weights_time.csv", "weights_units.csv")), census_path)
fwrite(data.table(path = substring(files, nchar(root) + 2L),
  sha256 = vapply(files, function(f) digest::digest(file = f, algo = "sha256"), character(1))),
  file.path(out, "item_decomposition_inputs.csv"))
