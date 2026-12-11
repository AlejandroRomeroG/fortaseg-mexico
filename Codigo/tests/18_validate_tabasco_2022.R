# Auditoría independiente: leer CSV oficiales sin llamar a los constructores 95–97.
suppressPackageStartupMessages(library(data.table))
setDTthreads(1L)
out <- file.path("output", "tabasco_2022_2026_11_28")
ref <- file.path("output", "high_coverage_sdid_2026_11_27")
checks <- 0L
check <- function(test, what) {
  if (!isTRUE(test)) stop("Falló la validación de ", what, call. = FALSE)
  checks <<- checks + 1L
}
near <- function(x, y, tolerance = 1e-8) {
  a <- as.numeric(x)
  b <- as.numeric(y)
  identical(is.na(a), is.na(b)) && length(a) == length(b) &&
    all(abs(a - b) <= tolerance * pmax(1, abs(a), abs(b)), na.rm = TRUE)
}
read_output <- function(name, folder = out) {
  path <- file.path(folder, paste0(name, ".csv"))
  cols <- intersect(c("cvegeo","cve_ent"), names(fread(path, nrows = 0)))
  fread(path, colClasses = list(character = cols), na.strings = c("NA",""), encoding = "UTF-8")
}
raw_member <- function(path, member, cols = NULL) {
  tmp <- tempfile("audit-tabasco-")
  dir.create(tmp)
  on.exit(unlink(tmp, recursive = TRUE))
  unzip(path, files = member, exdir = tmp)
  fread(file.path(tmp, member), select = cols, encoding = "UTF-8", showProgress = FALSE)
}
efipem <- "Datos/raw/efipem/conjunto_de_datos_efipem_municipal_csv.zip"
years <- 2015:2024
raw <- rbindlist(lapply(years, function(y) {
  z <- raw_member(efipem, sprintf("conjunto_de_datos/efipem_municipal_anual_tr_cifra_%s.csv", y))
  z[CVE_ENT == 27L & TEMA == "Egresos", .(year = ANIO, cvegeo = as.character(CVEGEO),
    category = CATEGORIA, label = gsub("\u00A0", " ", DESCRIPCION_CATEGORIA, fixed = TRUE),
    value = as.numeric(VALOR), status = ESTATUS)]
}))
roster <- read_output("sample", ref)[cve_ent == "27", .(cvegeo, population_fixed, group, include)]
check(nrow(roster) == 17L && !anyDuplicated(roster$cvegeo) &&
      roster[include == TRUE & group == "assigned_2020", .N] == 10L &&
      setequal(roster[include == TRUE & group == "never_assigned", cvegeo], c("27011","27015")),
      "grupos fiscales de Tabasco")
dict <- fread("Datos/processed/efipem/efipem_security_manual_dictionary.csv", encoding = "UTF-8")[
  included_security_broad_conservative == TRUE, .(item_id = manual_dictionary_id, category, label = category_description)]
check(nrow(dict) == 9L && !anyDuplicated(dict, by = c("category","label")) && !anyDuplicated(dict$item_id),
      "nueve partidas de gasto de la definición amplia")
df <- fread("Datos/processed/deflators/inpc_annual_deflator_2020.csv")[year %in% years, .(year, deflator_to_2020)]
check(nrow(df) == 10L && !anyDuplicated(df$year) && near(df[year == 2020L, deflator_to_2020], 1), "INPC base 2020")
matches <- merge(raw, dict, by = c("category", "label"))
raw_items <- matches[, .(rows = .N, nominal = sum(value)), by = .(year,cvegeo,item_id)]
items <- read_output("municipal_items")
keys <- c("year","cvegeo","item_id")
ords <- merge(CJ(cvegeo = roster$cvegeo, year = years, item_id = dict$item_id), raw_items, by = keys, all.x = TRUE)
reporting <- raw[category == "Tema" & label == "Total de egresos", .(year, cvegeo, total = value)]
check(nrow(reporting) == 169L && !anyDuplicated(reporting, by = c("year","cvegeo")), "169 retornos y un faltante")
ords <- merge(merge(merge(ords, df, by = "year"), roster, by = "cvegeo"), reporting,
              by = c("year","cvegeo"), all.x = TRUE)
ords[, source_state := fcase(!is.finite(total),"no_expenditure_return",is.na(rows),"absent_line",
                             nominal == 0,"reported_zero",default = "reported_positive")]
ords[is.na(rows), rows := 0L]
ords[source_state == "absent_line", nominal := 0]
ords[, real := nominal * deflator_to_2020]
ords[, pc := real / population_fixed]
audit <- merge(ords, items, by = keys, all = TRUE)
check(nrow(audit) == nrow(items) && nrow(audit) == 17L*10L*9L && !anyDuplicated(audit, by = keys), "grano municipio-año-partida")
check(identical(audit$source_state, audit$record_status) && near(audit$source_rows, audit$rows),
      "distinción entre renglón, ausencia de categoría y falta de cuenta")
for (pair in list(c("nominal","value_nominal"),c("real","value_real_2020"),c("pc","value_pc")))
  check(near(audit[[pair[1L]]], audit[[pair[2L]]]), paste("escala de partida", pair[2L]))
panel <- merge(ords[, .(raw_amount = sum(real), raw_pc = sum(pc)), by = .(year,cvegeo)],
               read_output("panel", ref)[cve_ent == "27"], by = c("year","cvegeo"))
check(nrow(panel) == 170L && near(panel$raw_amount, panel$security_public_broad_expenditure_real_2020) &&
      near(panel$raw_pc, panel$security_pc), "agregación directa de EFIPEM al panel SDID anterior")

# Seguir todas las filas hasta el siguiente cambio de concepto o capítulo.
raw[, block := cumsum(category %chin% c("Tema","Capítulo","Concepto")), by = .(year,cvegeo)]
salary <- raw[, if (category[1L] == "Concepto" && label[1L] == "Remuneraciones al personal") {
   .(salary = value[1L], children = sum(category == "Partida Genérica"),
     sum_items = sum(value[category == "Partida Genérica"]),
     security = sum(value[category == "Partida Genérica" & label == "Seguridad pública y tránsito"]),
     diverse = sum(value[category == "Partida Genérica" & label == "Dependencias diversas"]))
}, by = .(year,cvegeo,block)]
pay <- merge(salary, read_output("payroll_reporting"), by = c("cvegeo","year"))
check(nrow(pay) == 169L && near(pay$salary, pay$sum_items) && near(pay$parent_nominal,pay$salary) &&
      near(pay$n_children, pay$children) && near(pay$named_security_nominal,pay$security) &&
      near(pay$diverse_nominal,pay$diverse), "conciliación de padre e hijas de la nómina en los 169 retornos")
check(pay[year==2021L, all(n_children == 1L & diverse == salary)] &&
      pay[year==2022L & security>0, .N] == 8L &&
      pay[year==2022L & security>0 & include == TRUE & group=="assigned_2020", .N] == 3L,
      "cambio de desglose estatal y de los municipios asignados")
check(pay[cvegeo=="27011" & between(year,2021L,2023L), identical(children,c(1L,5L,5L)) &&
       near(security,c(0,8657412,7796630)) && near(salary,c(68540261,51062521,49819576))],
      "remuneraciones de Jonuta 2021–23")
check(pay[cvegeo=="27015" & between(year,2021L,2023L), identical(children,c(1L,4L,1L)) &&
       near(security,c(0,26258333,0)) && near(salary,c(65262580,61840578,61657307))],
      "remuneraciones de Tacotalpa 2021–23")

# Recalcular todas las contribuciones desde los datos crudos y pesos publicados.
u <- read_output("weights_units",ref)[cve_ent=="27" & stage=="withdrawal" & scenario=="full", .(cvegeo,w = -weight)]
t <- read_output("weights_time",ref)[cve_ent=="27" & stage=="withdrawal" & scenario=="full", .(year,lambda=weight)]
e <- ords[include == TRUE]
e <- merge(e, u, by = "cvegeo", all.x = TRUE)
e[is.na(w), w := 1 / uniqueN(cvegeo)]
e <- merge(e, t, by = "year", all.x = TRUE)
e[, base := sum(pc[year <= 2020] * lambda[year <= 2020]), by = .(cvegeo,item_id)]
setorder(e, cvegeo, item_id, year)
e[, delta := w * (pc - shift(pc)), by = .(cvegeo,item_id)]
e[, con := w * (pc - base)]
e[, component := fcase(cvegeo=="27011","jonuta", cvegeo=="27015","tacotalpa",default="assigned")]
m <- merge(e[,.(expected = sum(con), expected_change = sum(delta)),by=.(cvegeo,year)],
           read_output("municipal_contributions"), by=c("cvegeo","year"))
check(nrow(m) == 120L && near(m$expected,m$contribution) && near(m$expected_change,m$change_contribution),
      "contribuciones municipales de nivel y variación interanual")
j <- merge(e, read_output("item_contributions"), by=keys)
check(nrow(j) == nrow(e) && !anyDuplicated(j,by=keys) && near(j$pc,j$value_pc) &&
      near(j$base,j$baseline_item_pc) && near(j$con,j$contribution) && near(j$delta,j$change_contribution),
      "contribuciones de los 12 municipios, las nueve partidas y los diez años")
sg <- e[, .(independent=sum(con),dy=sum(delta), tr=sum(con[component=="assigned"]),
            jo=sum(con[component=="jonuta"]),ta=sum(con[component=="tacotalpa"])), by=.(item_id,year)]
h <- merge(sg,read_output("item_summary"),by=c("item_id","year"))
check(nrow(h)==90L && !anyDuplicated(h,by=c("item_id","year")) && near(h$independent,h$gap) &&
      near(h$tr,h$assigned) && near(h$jo,h$jonuta) && near(h$ta,h$tacotalpa) && near(h$dy,h$change_gap),
      "suma por partida y los tres grupos sin cambiar la base")
combined <- merge(sg[,.(rebuild=sum(independent),without=sum(independent[item_id!=209L]),
                        transit=independent[item_id==209L]),by=year],
                  read_output("gap_decomposition"),by="year")
original <- read_output("annual",ref)[cve_ent=="27" & stage=="withdrawal" & scenario=="full"][order(year)]
check(near(combined$rebuild,original$gap) && near(combined$without,combined$gap-combined$transit),
      "brechas originales y exclusión contable de nómina con pesos fijos")
check(near(mean(combined[year>=2021, rebuild]), read_output("fits",ref)[
            cve_ent=="27" & stage=="withdrawal" & scenario=="full",att]), "contraste medio de 2021–2024")

# Fijar los pesos de cada diseño y reconstruir desde cero la medida que
# conserva las otras ocho partidas. Se comprueba también el caso sin Jonuta.
focal <- read_output("focal_line_diagnostic")
all_unit <- read_output("weights_units", ref)[cve_ent=="27" & stage=="withdrawal"]
all_time <- read_output("weights_time", ref)[cve_ent=="27" & stage=="withdrawal"]
for (s in c("full","omit_top")) {
  wd <- all_unit[scenario == s, .(cvegeo, omega = -weight)]
  wt <- roster[include == TRUE & group == "assigned_2020", .(cvegeo, omega = 1/.N)]
  comp <- merge(ords, rbind(wd,wt), by="cvegeo")
  comp <- comp[, .(gap_before_centering=sum(omega * pc)), by=.(year, payroll=(item_id == 209L))]
  comp <- merge(comp, all_time[scenario==s,.(year,weight)], by="year",all.x=TRUE)
  comp[, contrast := gap_before_centering - sum(gap_before_centering[year<=2020L]*weight[year<=2020L]), by=payroll]
  fw <- focal[design==s][order(year)]
  check(nrow(fw)==10L && near(comp[payroll==TRUE][order(year), contrast],fw$payroll_item) &&
        near(comp[payroll==FALSE][order(year),contrast],fw$other_items) &&
        near(fw$total_gap,fw$payroll_item+fw$other_items), paste("sensibilidad contable sin modificar pesos", s))
}

# Capítulos de gasto de la institución de seguridad en los microdatos oficiales.
ids <- c("27011","27015")
z23 <- "Datos/raw/cngmd/cngmd_2023_by_module/m3/rec_presup_cngmd2023_csv.zip"
z25 <- file.path("Datos/raw/fortaseg/new_mechanisms_2026_09_09","conjunto_de_datos_rec_presu_sp_cngmd2025_csv.zip")
budget <- raw_member(z23,"conjunto_de_datos/m3s1p99_cngmd2023.csv")[
  ubicageo_f %in% ids, .(cvegeo=as.character(ubicageo_f), year=2020L+aniorefe_b, budget=as.numeric(presup3))]
budget <- rbind(budget,raw_member(z25,"conjunto_de_datos/m3s1p124_cngmd2025.csv")[
  cvegeo %in% ids & aniorefe_d == 1L,.(cvegeo=as.character(cvegeo),year=2023L,budget=as.numeric(presup3))])
chap <- rbindlist(lapply(2021:2022,function(y) {
  f <- sprintf("conjunto_de_datos/m3s1p100%s_cngmd2023.csv",if (y==2021L) "a" else "b")
  raw_member(z23,f)[ubicageo_f %in% ids,.(cvegeo=as.character(ubicageo_f),year=y,payroll=as.numeric(capobg1))]
}))
chap <- rbind(chap, raw_member(z25,"conjunto_de_datos/m3s1p125_cngmd2025.csv")[
  cvegeo %in% ids & aniorefe_d == 1L,.(cvegeo=as.character(cvegeo),year=2023L,payroll=as.numeric(capobg1))])
cng <- merge(merge(budget,chap,by=c("cvegeo","year")),read_output("cngmd_comparison"),by=c("cvegeo","year"))
check(nrow(cng)==6L && !anyDuplicated(cng,by=c("cvegeo","year")) &&
      near(cng$budget,cng$cngmd_security_budget_exercised_nominal) &&
      near(cng$payroll,cng$cngmd_security_payroll_spending_nominal), "dos ediciones de microdatos CNGMD para ambos donantes")
tac <- cng[cvegeo=="27015" & year==2022L]
check(abs(tac$payroll-tac$named_security_nominal) < 1 &&
      near(cng[cvegeo=="27015" & year==2021L,payroll],25879783.99),"coincidencia de Tacotalpa en 2022 y nómina previa")
municipal_chapter <- raw[category == "Capítulo" & label=="Servicios personales" &
  cvegeo=="27011" & year %in% 2021:2022, .(year, chapter=value)]
jon <- merge(cng[cvegeo=="27011" & year<=2022],municipal_chapter,by="year")
check(nrow(jon)==2L && all(abs(jon$chapter-jon$payroll)<1), "alcance del capítulo de Jonuta")

cat(sprintf("Tabasco 2022: %d comprobaciones independientes correctas.\n", checks))
