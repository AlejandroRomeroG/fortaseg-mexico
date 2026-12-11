# Desagregación de gasto registrada en EFIPEM, con el perímetro del SDID de Tabasco.
source("Codigo/utils/00_helpers.R", encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("arrow", "data.table", "digest", "stringi"))
setDTthreads(1L)

out <- file.path(root, "output", "tabasco_2022_2026_11_28")
prior <- file.path(root, "output", "high_coverage_sdid_2026_11_27")
zip_path <- file.path(raw_dir, "efipem", "conjunto_de_datos_efipem_municipal_csv.zip")
dictionary_path <- file.path(processed_dir, "efipem", "efipem_security_manual_dictionary.parquet")
upstream_path <- file.path(processed_dir, "efipem", "efipem_security_public_definition_lines.parquet")
deflator_path <- file.path(processed_dir, "deflators", "inpc_annual_deflator_2020.parquet")
source_paths <- c(zip_path, dictionary_path, upstream_path, deflator_path,
                  file.path(prior, c("sample.csv", "panel.csv")))
years <- 2015:2024
roster <- fread(file.path(prior, "sample.csv"), colClasses = c(cvegeo = "character", cve_ent = "character")
                )[cve_ent == "27", .(cvegeo, municipality, group, include, population_fixed)]
reference <- fread(file.path(prior, "panel.csv"), colClasses = c(cvegeo = "character", cve_ent = "character"),
                   na.strings = c("NA", ""))[cve_ent == "27" & year %in% years,
                    .(cvegeo, year, security_pc, security_public_broad_expenditure_real_2020)]
dictionary <- as.data.table(read_parquet(dictionary_path))[included_security_broad_conservative == TRUE,
   .(item_id = manual_dictionary_id, category, category_description, description_key,
     security_manual_class)]
deflators <- as.data.table(read_parquet(deflator_path))[year %in% years, .(year, deflator_to_2020)]
stopifnot(!anyDuplicated(roster$cvegeo), !anyDuplicated(reference, by = c("cvegeo","year")),
          !anyDuplicated(dictionary$item_id), !anyDuplicated(dictionary, by = c("category","category_description")),
          !anyDuplicated(deflators$year), setequal(deflators$year, years), all(deflators$deflator_to_2020 > 0))

# El CSV crudo conserva la secuencia jerárquica de renglones por municipio y tema.
# Las columnas publicadas contienen el nivel y la descripción, sin código numérico de partida.
read_year <- function(y) {
  member <- sprintf("conjunto_de_datos/efipem_municipal_anual_tr_cifra_%d.csv", y)
  z <- read_zip_member(zip_path, member)
  stopifnot(identical(names(z), c("ANIO","CVEGEO","CVE_ENT","CVE_MUN","TEMA",
                                  "CATEGORIA","DESCRIPCION_CATEGORIA","VALOR","ESTATUS")))
  z[, source_row := .I]
  z <- z[CVE_ENT == 27L & TEMA == "Egresos", .(source_row, cvegeo = std_cvegeo_from_any(CVEGEO),
           year = as.integer(ANIO), category = CATEGORIA, category_description = DESCRIPCION_CATEGORIA,
           value_nominal = parse_number(VALOR), source_status = ESTATUS, source_member = member)]
  stopifnot(all(z$year == y), all(z$cvegeo %in% roster$cvegeo), all(is.finite(z$value_nominal)))
  # Cada cambio superior reinicia los niveles inferiores. Los identificadores de
  # fila enlazan a un renglón original incluso si se repite una etiqueta.
  z[, chapter_row := cummax(fifelse(category == "Capítulo", source_row, 0L)), by = cvegeo]
  z[, concept_row := cummax(fifelse(category == "Concepto", source_row, 0L)), by = .(cvegeo, chapter_row)]
  z[, generic_row := cummax(fifelse(category == "Partida Genérica", source_row, 0L)),
    by = .(cvegeo, chapter_row, concept_row)]
  stopifnot(all(z[category %in% c("Concepto","Partida Genérica","Subpartida Genérica"), chapter_row > 0]),
            all(z[category %in% c("Partida Genérica","Subpartida Genérica"), concept_row > 0]),
            all(z[category == "Subpartida Genérica", generic_row > 0]))
  z[, `:=`(chapter = category_description[match(chapter_row, source_row)],
           concept = category_description[match(concept_row, source_row)],
           generic_item = category_description[match(generic_row, source_row)])]
  z
}
raw <- rbindlist(lapply(years, read_year))
raw[, `:=`(description_key = name_key(category_description), chapter = clean_text(chapter),
           concept = clean_text(concept), generic_item = clean_text(generic_item))]
raw <- merge(raw, deflators, by = "year", sort = FALSE)
raw[, value_real_2020 := value_nominal * deflator_to_2020]
reports <- raw[category == "Tema" & description_key == "total egresos",
               .(expenditure_return = TRUE, expenditure_nominal = value_nominal,
                 source_status_return = source_status), by = .(cvegeo, year)]
stopifnot(!anyDuplicated(reports, by = c("cvegeo","year")))

lines <- merge(raw, dictionary, by = c("category","category_description","description_key"))
stopifnot(!anyDuplicated(lines, by = c("year","source_row")))
selected_parents <- lines[category == "Partida Genérica", .(year, generic_row)]
selected_children <- lines[category == "Subpartida Genérica", .(year, generic_row)]
stopifnot(nrow(merge(selected_parents, selected_children, by = c("year","generic_row"))) == 0L)
# Conciliación independiente con todos los renglones amplios del constructor del panel.
upstream <- as.data.table(read_parquet(upstream_path))[startsWith(cvegeo, "27") &
             year %in% years & included_in_broad == TRUE]
line_counts <- function(d) d[, .N, by = .(year, cvegeo, category, category_description, value_nominal)]
source_check <- merge(line_counts(lines), line_counts(upstream),
           by = c("year","cvegeo","category","category_description","value_nominal"), all = TRUE)
stopifnot(all(source_check$N.x == source_check$N.y))

calendar <- CJ(cvegeo = roster$cvegeo, year = years)
calendar <- merge(calendar, roster, by = "cvegeo")
calendar <- merge(calendar, deflators, by = "year")
calendar <- merge(calendar, reports, by = c("cvegeo","year"), all.x = TRUE)
calendar[is.na(expenditure_return), expenditure_return := FALSE]
stopifnot(nrow(calendar) == nrow(reference), !anyDuplicated(calendar, by = c("cvegeo","year")))
items <- merge(CJ(cvegeo = roster$cvegeo, year = years, item_id = dictionary$item_id), calendar,
               by = c("cvegeo","year"))
items <- merge(items, dictionary, by = "item_id")
items <- merge(items, lines[, .(source_rows = .N, value_nominal = sum(value_nominal)),
                             by = .(cvegeo, year, item_id)], by = c("cvegeo","year","item_id"), all.x = TRUE)
items[is.na(source_rows), source_rows := 0L]
items[, record_status := fcase(!expenditure_return, "no_expenditure_return",
                              source_rows == 0L, "absent_line",
                              value_nominal == 0, "reported_zero", default = "reported_positive")]
stopifnot(items[expenditure_return == FALSE, all(source_rows == 0L)])
items[expenditure_return & source_rows == 0L, value_nominal := 0]
items[, value_real_2020 := value_nominal * deflator_to_2020]
items[, value_pc := value_real_2020 / population_fixed]
items[, c("expenditure_nominal","source_status_return") := NULL]
setorder(items, cvegeo, year, item_id)
setcolorder(items, c("cvegeo","municipality","year","group","include","item_id","category","category_description",
                    "description_key","value_nominal","value_real_2020","value_pc","population_fixed",
                    "source_rows","record_status"))
panel <- items[, .(security_nominal = sum(value_nominal), security_real_2020 = sum(value_real_2020),
                  security_pc_rebuilt = sum(value_pc), n_security_lines = sum(source_rows)), by = .(cvegeo, year)]
panel <- merge(merge(calendar, panel, by = c("cvegeo","year")), reference, by = c("cvegeo","year"))
nearly_equal <- function(a, b) identical(is.na(a), is.na(b)) &&
  all(abs(a-b) <= 1e-10 * pmax(1, abs(b)), na.rm = TRUE)
stopifnot(nearly_equal(panel$security_pc_rebuilt, panel$security_pc),
          nearly_equal(panel$security_real_2020, panel$security_public_broad_expenditure_real_2020))

# Registrar el padre y sus hijas inmediatas por separado. Su suma sirve para
# comprobar la conciliación de nómina y nunca se agrega al indicador de seguridad.
payroll <- raw[chapter == "Servicios personales" & concept == "Remuneraciones al personal"]
pay_parent <- payroll[category == "Concepto", .(cvegeo, year, parent_nominal = value_nominal, parent_source_row = source_row)]
children <- payroll[category == "Partida Genérica", .(cvegeo, year, source_row, source_member, source_status,
                child = clean_text(category_description), value_nominal, value_real_2020)]
stopifnot(!anyDuplicated(pay_parent, by = c("cvegeo","year")))
child_summary <- children[, .(n_children = .N, n_child_labels = uniqueN(child), children_nominal = sum(value_nominal),
          diverse_nominal = sum(value_nominal[child == "Dependencias diversas"]),
          named_security_nominal = sum(value_nominal[child == "Seguridad pública y tránsito"]),
          child_labels = paste(child, collapse = " | ")), by = .(cvegeo, year)]
stopifnot(nrow(child_summary[!pay_parent, on = c("cvegeo","year")]) == 0L)
pay <- merge(merge(calendar, pay_parent, by = c("cvegeo","year"), all.x = TRUE), child_summary,
             by = c("cvegeo","year"), all.x = TRUE)
pay[is.na(n_children), `:=`(n_children = 0L, n_child_labels = 0L)]
pay[, parent_less_children := parent_nominal - children_nominal]
stopifnot(all(pay[expenditure_return == TRUE, is.finite(parent_less_children) & abs(parent_less_children) < .5]),
          all(pay[expenditure_return == FALSE, is.na(parent_nominal) & n_children == 0L]))
pay[, `:=`(parent_pc = parent_nominal * deflator_to_2020 / population_fixed,
           named_security_share = fifelse(parent_nominal > 0, named_security_nominal / parent_nominal, NA_real_),
           diverse_share = fifelse(parent_nominal > 0, diverse_nominal / parent_nominal, NA_real_))]
setorder(pay, cvegeo, year)
children <- merge(children, roster, by = "cvegeo")
children[, value_pc := value_real_2020 / population_fixed]
setorder(children, cvegeo, year, source_row)
lines <- merge(lines, roster, by = "cvegeo")
lines[, value_pc := value_real_2020 / population_fixed]
setorder(lines, cvegeo, year, source_row)

dir.create(out, recursive = TRUE, showWarnings = FALSE)
outputs <- list(municipal_items = items, reported_security_lines = lines, fiscal_reconciliation = panel,
                payroll_reporting = pay, payroll_children = children,
                efipem_inputs = data.table(path = substring(source_paths, nchar(root) + 2L),
                    sha256 = vapply(source_paths, function(f) digest::digest(file = f, algo = "sha256"), character(1))))
for (label in names(outputs)) {
  tmp <- tempfile(".items-", tmpdir = out)
  fwrite(outputs[[label]], tmp, na = "NA")
  if (!file.rename(tmp, file.path(out, paste0(label, ".csv")))) stop("No se pudo publicar ", label)
}
