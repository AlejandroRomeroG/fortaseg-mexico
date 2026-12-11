# Extensión puntual para observar la tendencia anterior al ingreso en 2016.
source("Codigo/utils/00_helpers.R", encoding = "UTF-8")
load_required_packages(c("data.table", "digest"))
prior <- file.path(root, "output", "high_coverage_sdid_2026_11_27")
out <- file.path(root, "output", "lp_did_2026_11_30")
dir.create(out, recursive = TRUE, showWarnings = FALSE)
archive <- file.path(raw_dir, "efipem", "conjunto_de_datos_efipem_municipal_csv.zip")
dict_path <- file.path(processed_dir, "efipem", "efipem_security_manual_dictionary.csv")
inpc_path <- file.path(processed_dir, "deflators", "inpc_annual_deflator_2020.csv")
panel_path <- file.path(prior, "panel.csv")
dictionary <- fread(dict_path)[included_security_broad_conservative == TRUE,
                               .(category, category_description)]
ref <- fread(panel_path, colClasses = c(cvegeo = "character", cve_ent = "character"))[
  year == 2015L, .(cvegeo, population_fixed, ref2015 = security_pc)]
def <- fread(inpc_path)[year %in% 2014:2015, .(year, deflator_to_2020)]
stopifnot(nrow(dictionary) == 9L, !anyDuplicated(dictionary), !anyDuplicated(ref$cvegeo),
          setequal(def$year, 2014:2015), nrow(def) == 2L)
extract_year <- function(y) {
  member <- sprintf("conjunto_de_datos/efipem_municipal_anual_tr_cifra_%d.csv", y)
  raw <- read_zip_member(archive, member)
  raw[, cvegeo := std_cvegeo_from_any(CVEGEO)]
  d <- raw[cvegeo %chin% ref$cvegeo & TEMA == "Egresos",
    .(cvegeo, category = CATEGORIA, category_description = clean_text(DESCRIPCION_CATEGORIA),
      amount = parse_number(VALOR))]
  totals <- d[category == "Tema" & name_key(category_description) == "total egresos",
              .(cvegeo, total_nominal = amount)]
  lines <- merge(d, dictionary, by = c("category", "category_description"))
  by_unit <- lines[, .(identified_nominal = sum(amount), n_lines = .N), by = cvegeo]
  stopifnot(!anyDuplicated(totals$cvegeo), all(is.finite(lines$amount)),
            all(by_unit$cvegeo %chin% totals$cvegeo))
  tab <- merge(merge(ref, totals, by = "cvegeo", all.x = TRUE), by_unit, by = "cvegeo", all.x = TRUE)
  tab[is.finite(total_nominal) & is.na(n_lines), `:=`(identified_nominal = 0, n_lines = 0L)]
  tab[, `:=`(year = y, security_pc = identified_nominal * def[year == y, deflator_to_2020] / population_fixed)]
  tab
}
check <- extract_year(2015L)
stopifnot(identical(is.na(check$security_pc), is.na(check$ref2015)),
          max(abs(check$security_pc - check$ref2015), na.rm = TRUE) < 1e-8)
early <- extract_year(2014L)[, .(cvegeo, year, security_pc, identified_nominal, n_lines, population_fixed)]
fwrite(early, file.path(out, "entry_pre2014.csv"), na = "NA")
inputs <- c(archive, dict_path, inpc_path, panel_path)
fwrite(data.table(path = substring(inputs, nchar(root) + 2L), sha256 =
  vapply(inputs, function(p) digest::digest(file = p, algo = "sha256"), character(1))),
  file.path(out, "entry_pre2014_inputs.csv"))
