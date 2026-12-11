# Conciliar el padrón usado por 93 con convenios y anexos de Tabasco.
source("Codigo/utils/00_helpers.R", encoding = "UTF-8")
load_required_packages(c("data.table", "xml2", "readxl", "digest"))
out <- file.path(root, "output", "tabasco_2022_2026_11_28")
dir.create(out, showWarnings = FALSE, recursive = TRUE)
prev <- file.path(root, "output", "high_coverage_sdid_2026_11_27")
raw <- file.path(root, "Datos", "raw", "fortaseg")
attachment_dir <- file.path(raw, "round2_gobmx_attachments")
absolute <- function(path) normalizePath(path, mustWork = TRUE)
relative <- function(path) substring(absolute(path), nchar(root) + 2L)
roster <- fread(file.path(prev, "sample.csv"), colClasses = c(cvegeo = "character",
              cve_ent = "character"))[cve_ent == "27", .(cvegeo, municipality, group, include)]
roster[, mun_key := name_key(municipality)]
stopifnot(nrow(roster) == 17L, !anyDuplicated(roster$mun_key))
allocation_csv <- file.path(processed_dir,"fortaseg","fortaseg_allocations_municipality_year.csv")
old <- fread(allocation_csv, colClasses = c(cvegeo = "character", cve_ent = "character"))[
  cve_ent == "27", .(original_amount = sum(as.numeric(amount_nominal))), by = .(cvegeo,year)]
stopifnot(all(old$original_amount > 0))

# 2016: el catálogo de anexos técnicos es una segunda lista independiente del
# padrón de lineamientos (incluido el componente complementario) usado por 93.
annex_html <- file.path(raw, "round2_gobmx_document_pages",
  "documentos_anexos-de-los-convenios-del-programa-de-fortalecimiento-para-la-seguridad-fortaseg-2016_state_published.html")
# El archivo de replicación conserva las etiquetas públicas de esta ficha web.
annex_source <- annex_html
if (file.exists(annex_html)) {
  labels <- trimws(xml2::xml_text(xml2::xml_find_all(xml2::read_html(annex_html, encoding = "UTF-8"), "//li/div[1]")))
} else {
  annex_source <- file.path(root, "Datos", "metadata", "tabasco_anexos_sesnsp_2016.txt")
  labels <- readLines(annex_source, encoding = "UTF-8")
}
labels <- grep("^Anexo .+, Tabasco$", labels, value = TRUE, ignore.case = TRUE)
names2016 <- sub("^Anexo (.*), Tabasco$", "\\1", labels, ignore.case = TRUE)
# La ficha de descarga del SESNSP rotula «Comacalco» al anexo de Comalcalco.
names2016[names2016 == "Comacalco"] <- "Comalcalco"
technical <- data.table(year = 2016L, mun_key = name_key(names2016), documentary_amount = NA_real_,
                        source = relative(annex_source))
stopifnot(nrow(technical) == 14L)

# 2017–2019: leer sólo la tabla de montos federales de la cláusula segunda
# de cada convenio. Se excluyen del monto las tablas de coparticipación y
# ministraciones contenidas más adelante en la misma publicación oficial.
doc_ids <- data.table(year = c(2017L,2017L,2018L,2018L,2018L,2019L,2019L),
  id = c("209356","210855","315673","315674","315675","464959","464960"),
  rows = c(13L,1L,1L,14L,1L,11L,1L))
all_pdfs <- list.files(attachment_dir, full.names = TRUE)
doc_ids[, path := vapply(id, function(x) {
  paths <- all_pdfs[startsWith(basename(all_pdfs), paste0(x,"__"))]
  stopifnot(length(paths) == 1L)
  paths
}, character(1))]
stopifnot(nzchar(Sys.which("pdftotext")))
extract_limits <- function(i) {
  p <- doc_ids$path[i]
  rows <- system2("pdftotext", c("-layout", shQuote(p), "-"), stdout = TRUE)
  start <- grep("MUNICIPIO.*MONTO .FORTASEG", rows, ignore.case = TRUE)[1L]
  end <- grep("efecto de complementar", rows, ignore.case = TRUE)
  end <- min(end[end > start])
  stopifnot(is.finite(start), is.finite(end))
  amount_re <- "^\\s*([^$]+?)\\s+\\$([0-9,]+\\.[0-9]{2})\\s*$"
  rows <- grep(amount_re, rows[(start+1L):(end-1L)], value = TRUE, perl = TRUE)
  stopifnot(length(rows) == doc_ids$rows[i])
  data.table(year = doc_ids$year[i], mun_key = name_key(trimws(sub(amount_re, "\\1", rows, perl = TRUE))),
    documentary_amount = as.numeric(gsub(",", "", sub(amount_re, "\\2", rows, perl = TRUE))),
    source = relative(p))
}
technical <- rbind(technical, rbindlist(lapply(seq_len(nrow(doc_ids)), extract_limits)))

# 2020: conservo sólo los renglones de subprograma y sumo el campo convenido.
workbook <- file.path(raw,"AnexoACifrasdetalladasFORTASEG2020.xlsx")
x <- as.data.table(readxl::read_excel(workbook, sheet = "1.- AvanceFinanGralyEspecífico"))
setnames(x, clean_names(names(x)))
for (v in c("clave", "municipio_demarcacion_territorial", "entidad_federativa")) set(x, j = v, value = fill_down(x[[v]]))
tab2020 <- x[!is.na(subprograma) & nzchar(clean_text(subprograma)) & name_key(entidad_federativa) == "tabasco",
  .(documentary_amount = sum(parse_number(monto_convenido_a), na.rm = TRUE)), by = .(mun_key = name_key(municipio_demarcacion_territorial))]
stopifnot(nrow(tab2020) == 11L, all(tab2020$documentary_amount > 0))
technical <- rbind(technical, tab2020[, `:=`(year = 2020L, source = relative(workbook))], use.names = TRUE)
stopifnot(!anyDuplicated(technical, by = c("year","mun_key")), all(technical$mun_key %in% roster$mun_key))
technical <- merge(technical, roster[,.(mun_key,cvegeo)], by = "mun_key")[, mun_key := NULL]

audit <- merge(CJ(cvegeo = roster$cvegeo, year = 2016:2020), roster[,.(cvegeo,municipality,group,include)], by = "cvegeo")
audit <- merge(audit, old, by = c("cvegeo","year"), all.x = TRUE)
audit <- merge(audit, technical, by = c("cvegeo","year"), all.x = TRUE)
audit[, `:=`(original_listed = !is.na(original_amount), documentary_listed = !is.na(source))]
audit[, ever_documented := any(documentary_listed), by = cvegeo]
audit[, audited_group := fcase(any(documentary_listed & year == 2020L), "assigned_2020",
  any(documentary_listed), "past_only", default = "never_assigned"), by = cvegeo]
dist <- audit[original_listed != documentary_listed]
stopifnot(nrow(dist) == 1L, dist$cvegeo == "27011", dist$year == 2018L,
          dist$documentary_amount == 10000000, !dist$original_listed, dist$documentary_listed,
          audit[cvegeo == "27015", all(!documentary_listed)],
          all(abs(audit[year >= 2017L & original_listed, original_amount - documentary_amount]) < .02),
          nrow(audit) == 85L)

# Cotejo directo con la tabla nacional del DOF 2018, que alimentó el padrón.
dof <- file.path(raw, "dof_fortaseg_2018_lineamientos_print.html")
trs <- xml2::xml_find_all(xml2::read_html(dof, encoding = "UTF-8"), ".//tr")
primary18 <- rbindlist(lapply(trs, function(tr) {
  cells <- clean_text(xml2::xml_text(xml2::xml_find_all(tr, "./th|./td")))
  cells <- cells[nzchar(cells)]
  if (length(cells) >= 4L && grepl("^[0-9]{1,4}$", cells[1L]) && identical(name_key(cells[2L]), "tabasco") &&
      grepl("[0-9],[0-9]", tail(cells,1L))) {
    data.table(mun_key = name_key(paste(cells[3:(length(cells)-1L)], collapse=" ")), amount = parse_number(tail(cells,1L)))
  } else NULL
}))
check18 <- merge(primary18, roster[,.(mun_key,cvegeo)], by = "mun_key")
line18 <- audit[year == 2018L & original_listed]
stopifnot(nrow(check18) == nrow(primary18), setequal(check18$cvegeo,line18$cvegeo),
          all(merge(check18,line18,by="cvegeo")[,abs(amount-original_amount) < .01]),
          sum(audit[year==2018L, documentary_amount], na.rm = TRUE) == 202187311)

# Con un donante, el ajuste de nivel del DiD corresponde a la media anterior.
# El importe financiado en 2018 reclasifica a Jonuta como receptor previo.
sp <- fread(file.path(prev,"panel.csv"), colClasses = c(cvegeo="character",cve_ent="character"))[cve_ent == "27"]
eligible <- unique(audit[include == TRUE, .(cvegeo, audited_group)])
stopifnot(eligible[audited_group=="never_assigned", identical(cvegeo,"27015")],
          eligible[audited_group=="assigned_2020",.N] == 10L)
path <- merge(sp, eligible[audited_group != "past_only"], by="cvegeo")
series <- path[, .(observed = mean(security_pc[audited_group == "assigned_2020"]),
                   donor_pc = security_pc[audited_group == "never_assigned"]), by=year][order(year)]
series[, raw_gap := observed - donor_pc]
training <- function(train, eval, phase) {
  pre_assigned <- series[year %in% train, mean(observed)]
  pre_donor <- series[year %in% train, mean(donor_pc)]
  shift <- pre_assigned - pre_donor
  series[year %in% eval, .(stage=phase, year, observed,donor_pc, pre_gap=shift,
    predicted=donor_pc+shift, gap=raw_gap-shift, treated_count=10L,donor_count=1L,donor_cvegeo="27015",
    pre_assigned, pre_donor, assigned_contribution = observed - pre_assigned,
    tacotalpa_contribution = pre_donor - donor_pc, design_status="audited_single_donor_benchmark")]
}
corrected <- rbind(training(2015:2018,2019:2020,"holdout"),training(2015:2020,2021:2024,"withdrawal"))
published <- fread(file.path(prev,"annual.csv"),colClasses=c(cve_ent="character",excluded_cvegeo="character"))[
  cve_ent=="27" & scenario=="omit_top" & excluded_cvegeo=="27011" & period %in% c("holdout","post"),
  .(stage,year,published_gap=gap,published_prediction=predicted)]
check <- merge(corrected,published,by=c("stage","year"))
stopifnot(nrow(check) == 6L,all(abs(check$gap - check$published_gap) < 1e-8),
          all(abs(check$assigned_contribution + check$tacotalpa_contribution - check$gap) < 1e-8),
          all(abs(check$predicted - check$published_prediction) < 1e-8))
fwrite(audit,file.path(out,"donor_roster_audit.csv"),na="NA")
fwrite(corrected,file.path(out,"audited_single_donor.csv"),na="NA")
annex <- all_pdfs[startsWith(basename(all_pdfs),"332242__")]
inputs <- c(annex_source,doc_ids$path,workbook,dof,annex,allocation_csv,
            file.path(prev,c("sample.csv","panel.csv","annual.csv")))
stopifnot(length(annex)==1L)
fwrite(data.table(path = relative(inputs),sha256=vapply(inputs,function(p) digest::digest(file=p,algo="sha256"),character(1))),
       file.path(out,"donor_audit_inputs.csv"))
