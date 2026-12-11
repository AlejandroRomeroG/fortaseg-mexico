# Covariables predeterminadas de 2010 y desenlace previo de 2013 para LP-DiD.
# La población censal es un regresor. El gasto por habitante usa la misma
# población fija de la regla que todos los demás años del panel fiscal.
source("Codigo/utils/00_helpers.R", encoding = "UTF-8")
load_required_packages(c("data.table", "digest"))
setDTthreads(1L)
out <- file.path(root, "output", "lp_did_covariates_2026_11_30")
dir.create(out, recursive = TRUE, showWarnings = FALSE)
roster_path <- file.path(root, "output", "high_coverage_sdid_2026_11_27", "sample.csv")
raw_baseline <- file.path(raw_dir, "conapo_marginalization", "imm_dp2_2010.csv")
processed_baseline <- file.path(processed_dir, "conapo", "marginalization_municipality_year.csv")
fiscal_zip <- file.path(raw_dir, "efipem", "conjunto_de_datos_efipem_municipal_csv.zip")
dictionary_path <- file.path(processed_dir, "efipem", "efipem_security_manual_dictionary.csv")
deflators_path <- file.path(processed_dir, "deflators", "inpc_annual_deflator_2020.csv")
ref2014_path <- file.path(root, "output", "lp_did_2026_11_30", "entry_pre2014.csv")
roster <- fread(roster_path, colClasses = c(cvegeo = "character", cve_ent = "character"))[
  , .(cvegeo, cve_ent, state_name, municipality, population_fixed)]
stopifnot(!anyDuplicated(roster$cvegeo), all(substr(roster$cvegeo, 1L, 2L) == roster$cve_ent))

# POB_TOT son habitantes. ANALF es un porcentaje en puntos de 0 a 100,
# cuyo denominador es la población de 15 años o más. Fuente: CONAPO,
# Índice de marginación municipal 2010, con datos del Censo INEGI 2010.
baseline <- fread(processed_baseline, colClasses = c(cvegeo = "character"))[
  year == 2010L, .(cvegeo, population_2010 = population, illiteracy_pct_2010 = illiteracy)]
original <- fread(raw_baseline, select = c("CVE_MUN", "POB_TOT", "ANALF"))[
  , .(cvegeo = std_cvegeo_from_any(CVE_MUN), POB_TOT, ANALF)]
stopifnot(!anyDuplicated(baseline$cvegeo), !anyDuplicated(original$cvegeo),
          setequal(baseline$cvegeo, original$cvegeo))
check <- merge(baseline, original, by = "cvegeo")
stopifnot(identical(as.numeric(check$population_2010), as.numeric(check$POB_TOT)),
          isTRUE(all.equal(check$illiteracy_pct_2010, check$ANALF, tolerance = 1e-12)))
x <- merge(roster, baseline, by = "cvegeo", all.x = TRUE)
stopifnot(nrow(x) == nrow(roster), all(x$population_2010 > 0, na.rm = TRUE),
          all(between(x$illiteracy_pct_2010, 0, 100), na.rm = TRUE))
x[, log_population := log(population_2010)]

# Reproducir el desenlace de 2014 del ejercicio sin covariables antes de
# aplicar el mismo diccionario fiscal a 2013 como segundo diagnóstico previo.
dict <- fread(dictionary_path)[included_security_broad_conservative == TRUE,
                               .(category, category_description)]
deflators <- fread(deflators_path)[year %in% 2013:2014, .(year, deflator_to_2020)]
stopifnot(nrow(dict) == 9L, !anyDuplicated(dict), nrow(deflators) == 2L,
          setequal(deflators$year, 2013:2014), all(deflators$deflator_to_2020 > 0))
fiscal_year <- function(y) {
  member <- sprintf("conjunto_de_datos/efipem_municipal_anual_tr_cifra_%d.csv", y)
  d <- read_zip_member(fiscal_zip, member)
  stopifnot(all(d$ANIO == y))
  d[, cvegeo := std_cvegeo_from_any(CVEGEO)]
  d <- d[TEMA == "Egresos" & cvegeo %chin% roster$cvegeo,
         .(cvegeo, category = CATEGORIA, category_description = clean_text(DESCRIPCION_CATEGORIA),
           value = parse_number(VALOR))]
  returns <- d[category == "Tema" & name_key(category_description) == "total egresos",
               .(cvegeo, fiscal_return = TRUE)]
  lines <- merge(d, dict, by = c("category", "category_description"))
  stopifnot(!anyDuplicated(returns$cvegeo), all(lines$cvegeo %chin% returns$cvegeo),
            all(is.finite(lines$value)))
  identified <- lines[, .(n_lines = .N, nominal = sum(value)), by = "cvegeo"]
  tab <- merge(roster[, .(cvegeo, population_fixed)], returns, by = "cvegeo", all.x = TRUE)
  tab <- merge(tab, identified, by = "cvegeo", all.x = TRUE)
  tab[is.na(fiscal_return), fiscal_return := FALSE]
  tab[fiscal_return == TRUE & is.na(n_lines), `:=`(nominal = 0, n_lines = 0L)]
  tab[, security_pc := nominal * deflators[year == y, deflator_to_2020] / population_fixed]
  stopifnot(nrow(tab) == nrow(roster), !anyDuplicated(tab$cvegeo),
            all(tab$security_pc >= 0, na.rm = TRUE),
            all(is.na(tab[fiscal_return == FALSE, security_pc])))
  tab
}
ref2014 <- fread(ref2014_path, colClasses = c(cvegeo = "character"))[
  , .(cvegeo, old_pc = security_pc, old_lines = n_lines, old_nominal = identified_nominal)]
check <- merge(fiscal_year(2014L), ref2014, by = "cvegeo")
stopifnot(nrow(check) == nrow(roster), !anyDuplicated(ref2014$cvegeo),
          isTRUE(all.equal(check$security_pc, check$old_pc, tolerance = 1e-11)),
          isTRUE(all.equal(check$n_lines, check$old_lines)),
          isTRUE(all.equal(check$nominal, check$old_nominal)))
early <- fiscal_year(2013L)[, .(cvegeo, security_pc_2013 = security_pc,
                                 expenditure_return_2013 = fiscal_return, n_security_lines_2013 = n_lines)]
x <- merge(x, early, by = "cvegeo")
setcolorder(x, c("cvegeo", "cve_ent", "state_name", "municipality", "log_population", "illiteracy_pct_2010",
                 "population_2010", "security_pc_2013", "population_fixed",
                 "expenditure_return_2013", "n_security_lines_2013"))
fwrite(x, file.path(out, "baseline_covariates.csv"), na = "NA")
paths <- c(raw_baseline, processed_baseline, roster_path, fiscal_zip, dictionary_path, deflators_path, ref2014_path)
roles <- c("CONAPO municipal 2010 POB_TOT: residentes; ANALF: porcentaje de población de 15 años o más analfabeta",
           "Población 2010 y analfabetismo 2010 armonizados y cotejados contra la base original",
           "Ámbito municipal y denominador fiscal fijo de la regla",
           "Egresos municipales EFIPEM 2013 para el placebo y 2014 para conciliación",
           "Nueve partidas del indicador amplio de seguridad",
           "Deflactor del INPC anual para expresar el gasto en pesos de 2020",
           "Desenlace 2014 de la especificación LP-DiD sin covariables")
fwrite(data.table(path = substring(paths, nchar(root) + 2L), role = roles,
  sha256 = vapply(paths, function(p) digest::digest(file = p, algo = "sha256"), character(1))),
  file.path(out, "baseline_inputs.csv"))
