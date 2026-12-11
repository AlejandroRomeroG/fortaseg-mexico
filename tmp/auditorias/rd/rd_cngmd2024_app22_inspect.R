source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("data.table", "arrow", "rdrobust"))

# Independent validation: do not import decoding functions from 48/62 or source
# estimators 62/63. Read published tokens directly, reconstruct the calendar,
# compare orthogonal personnel totals, and use direct RBC and WLS oracles.
checks <- data.table(check = character(), passed = logical(), detail = character())
record <- function(id, condition, detail) {
  checks <<- rbindlist(list(checks, data.table(check = id, passed = isTRUE(condition), detail = detail)))
}
num_equal <- function(x, y, tol = 1e-8) {
  if (length(x) != length(y) || !identical(is.na(x), is.na(y))) return(FALSE)
  ok <- !is.na(x)
  all(is.finite(x[ok])) && all(is.finite(y[ok])) &&
    all(abs(x[ok] - y[ok]) <= tol * pmax(1, abs(x[ok]), abs(y[ok])))
}
pq <- function(path) as.data.table(arrow::read_parquet(file.path(root, path)))
out <- function(name) pq(paste0("Datos/processed/models/rd_cngmd2024_", name, ".parquet"))
read_member <- function(zip, member) {
  temp <- tempfile("cngmd07_"); dir.create(temp)
  on.exit(unlink(temp, recursive = TRUE), add = TRUE)
  stopifnot(member %in% unzip(zip, list = TRUE)$Name)
  unzip(zip, files = member, exdir = temp)
  z <- fread(file.path(temp, member), colClasses = "character", na.strings = character(),
             encoding = "UTF-8", showProgress = FALSE)
  key <- intersect(c("cvegeo", "ubicageo_c", "ubicageo_f"), names(z))
  if (length(key) == 1L) z[, cvegeo := sprintf("%05d", as.integer(get(key)))]
  z
}
token_value <- function(x, na_zero = FALSE, blank_zero = FALSE) {
  t <- toupper(trimws(x))
  stripped <- gsub(",", "", t, fixed = TRUE)
  is_number <- grepl("^[-+]?(?:[0-9]+\\.?[0-9]*|\\.[0-9]+)(?:[Ee][-+]?[0-9]+)?$", stripped, perl = TRUE)
  value <- rep(NA_real_, length(t)); value[is_number] <- as.numeric(stripped[is_number])
  if (na_zero) value[t %in% c("NA", "N/A")] <- 0
  if (blank_zero) value[t %in% c("", "NULL")] <- 0
  value
}
category_sum <- function(z, field) {
  z <- copy(z)
  z[, decoded := token_value(get(field), na_zero = TRUE, blank_zero = TRUE)]
  z[, .(value = if (all(is.finite(decoded))) sum(decoded) else NA_real_), by = cvegeo]
}
conditioned_value <- function(code, token) {
  z <- rep(NA_real_, length(code))
  z[code == "1"] <- token_value(token[code == "1"])
  z[code %in% c("0", "2")] <- 0
  z
}
panel <- read_model_input("rd_cngmd2024_panel.parquet")
long <- pq("Datos/processed/cngmd/rd_cngmd2024_long.parquet")
old <- pq("Datos/processed/cngmd/cngmd_security_mechanisms_long.parquet")
old[, cvegeo := sprintf("%05d", as.integer(cvegeo))]
rule <- unique(read_model_input("rd_withdrawal_2021_panel.parquet")[,
  .(cvegeo, population_fixed, running_2020, receipt_2020, allocation_2020, cve_ent)])
samples <- out("samples"); est <- out("estimates"); first <- out("first_stages")
availability <- out("availability"); preperiod <- out("preperiod"); support <- out("support")
manifest <- pq("Datos/processed/diagnostics/rd_cngmd2024_sources.parquet")
deflator <- pq("Datos/processed/deflators/inpc_annual_deflator_2020.parquet")
accounting <- pq("Datos/processed/diagnostics/rd_cngmd2024_accounting.parquet")
unmatched <- pq("Datos/processed/diagnostics/rd_cngmd2024_unmatched.parquet")
ids <- c("budget_log", "budget_pc", "payroll_pc", "personnel", "cup", "training")
variables <- c("cngmd_security_budget_exercised_nominal", "cngmd_security_payroll_spending_nominal",
               "cngmd_security_personnel_total", "cngmd_cup_current", "cngmd_training_personnel_trained")
raw_new <- file.path(raw_dir, "fortaseg", "new_mechanisms_2026_09_09")
archives <- c(budget = "rec_presu_sp", personnel = "rec_huma_sp", strength = "fortalec_polic",
              applicability = "aplicabilidad_m3s1")
archives <- file.path(raw_new, paste0("conjunto_de_datos_", archives, "_cngmd2025_csv.zip"))
names(archives) <- c("budget", "personnel", "strength", "applicability")
get25 <- function(archive, question) read_member(archives[[archive]],
  paste0("conjunto_de_datos/", question, "_cngmd2025.csv"))
budget <- get25("budget", "m3s1p124"); chapter <- get25("budget", "m3s1p125")
staff_org <- get25("personnel", "m3s1p31"); staff_rank <- get25("personnel", "m3s1p22")
cup <- get25("strength", "m3s1p40"); training <- get25("strength", "m3s1p42")
app <- get25("applicability", "m3s1pap1")
year_catalog <- read_member(archives[["budget"]], "catalogos/aniorefe_d_cngmd2025.csv")
record("new_geographical_keys_and_cardinality", all(vapply(list(budget, chapter, staff_org,
  staff_rank, cup, training, app), function(z) all(z$cvegeo == paste0(z$cve_ent, z$cve_mun)), logical(1))) &&
  nrow(budget) == 4956L && nrow(chapter) == 4956L && nrow(staff_org) == 2478L * 9L &&
  nrow(staff_rank) == 2478L * 16L && nrow(cup) == 2478L && nrow(training) == 2478L &&
  !anyDuplicated(budget[, .(cvegeo, aniorefe_d)]) &&
  !anyDuplicated(chapter[, .(cvegeo, aniorefe_d)]) &&
  !anyDuplicated(staff_org[, .(cvegeo, orgapoli_i)]) &&
  !anyDuplicated(staff_rank[, .(cvegeo, gradorga_b)]) && !anyDuplicated(cup$cvegeo) &&
  !anyDuplicated(training$cvegeo) && !anyDuplicated(app$cvegeo),
  "Read all raw columns as character; municipal keys, orthogonal categories and financial years unique.")
record("new_year_codes_match_official_catalog", all(budget$aniorefe_d %in% c("1", "2")) &&
  all(chapter$aniorefe_d %in% c("1", "2")) &&
  any(apply(year_catalog, 1, function(r) all(c("1", "2023") %in% r))) &&
  any(apply(year_catalog, 1, function(r) all(c("2", "2024") %in% r))),
  "Edition2025 financial references1=2023 and2=2024, not survey year2025.")
budget[, year := 2022L + as.integer(aniorefe_d)]
chapter[, year := 2022L + as.integer(aniorefe_d)]
expected <- list()
add <- function(id, year, variable, value) {
  expected[[length(expected) + 1L]] <<- data.table(cvegeo = id, year = year, variable = variable, expected = value)
}
add(budget$cvegeo, budget$year, variables[1], token_value(budget$presup3))
add(chapter$cvegeo, chapter$year, variables[2], token_value(chapter$capobg1, na_zero = TRUE))
org_total <- category_sum(staff_org, "graojtt")
rank_total <- category_sum(staff_rank, "sexostt")
org_rank <- merge(org_total, rank_total, by = "cvegeo", suffixes = c("_org", "_rank"))


f <- file.path(raw_dir,"cngmd","cngmd_2023_by_module","m3","sit_oper_ejec_func_segpub_cngmd2023_csv.zip")
a22 <- read_member(f,"conjunto_de_datos/m3s1p1a_cngmd2023.csv")
print(a22[,.N,by=sitopemu_a])
u <- a22[sitopemu_a %in% c("9","96","97","98"),.(cvegeo,sitopemu_a)]
print(merge(u,merge(old[year==2022 & variable %in% variables],rule,by="cvegeo"),by="cvegeo")[,.(N=.N,zero=sum(value==0,na.rm=TRUE),h=sum(abs(running_2020)<30000),b=sum(abs(running_2020)<45000),h_zero=sum(value==0 & abs(running_2020)<30000,na.rm=TRUE)),by=.(variable,status)])

print(u)
print(merge(u, old[year==2022 & variable %in% variables],by="cvegeo"))
print(merge(u,rule,by="cvegeo"))
