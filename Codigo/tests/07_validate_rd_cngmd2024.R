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
org_rank[, missingness_discrepancy := is.na(value_org) != is.na(value_rank)]
org_rank[, numeric_discrepancy := is.finite(value_org) & is.finite(value_rank) & value_org != value_rank]
write_tabular(merge(org_rank[missingness_discrepancy | numeric_discrepancy], rule, by = "cvegeo", all.x = TRUE),
              "diagnostics/rd_cngmd2024_personnel_cross_question_discrepancies")
record("personnel2024_orthogonal_finite_totals_and_missingness", nrow(org_rank) == 2478L &&
  !any(org_rank$numeric_discrepancy) && all(org_rank[missingness_discrepancy == TRUE, cvegeo] %in%
    staff_org[!is.finite(token_value(graojtt, na_zero = TRUE, blank_zero = TRUE)), cvegeo]),
  "All finite totals agree; published P31/P22 missingness differences are exported, never filled from P22.")
record("personnel_blank_only_residual", all(staff_org[graojtt %in% c("", "NULL"), orgapoli_i] == "99"),
  "Blank category contributes zero only in published residual organization row99.")
add(org_total$cvegeo, 2024L, variables[3], org_total$value)
add(cup$cvegeo, 2024L, variables[4], token_value(cup$sexostt, na_zero = TRUE))
add(training$cvegeo, 2024L, variables[5], conditioned_value(training$rnsnni1, training$sexostt))
record("training2024_filter_no_inconsistent_positive_counts", !any(
  training$rnsnni1 %in% c("0", "2") & token_value(training$sexostt) > 0, na.rm = TRUE),
  "No positive count hidden by a no/not-applicable filter; yes with nonnumeric count remains missing.")

# Reconstruct the selected historical measures directly from old ZIP members.
legacy <- function(edition, archive, question) read_member(file.path(raw_dir, "cngmd",
  paste0("cngmd_", edition, "_by_module"), "m3", paste0(archive, "_cngmd", edition, "_csv.zip")),
  paste0("conjunto_de_datos/", question, "_cngmd", edition, ".csv"))
for (edition in c(2021L, 2023L)) {
  old_budget <- legacy(edition, "rec_presup", if (edition == 2021L) "m3s1p73" else "m3s1p99")
  ycol <- if (edition == 2021L) "aniorefe_a" else "aniorefe_b"
  old_year <- edition - 3L + as.integer(old_budget[[ycol]])
  add(old_budget$cvegeo, old_year, variables[1], token_value(old_budget$presup3))
  for (k in 1:2) {
    q <- if (edition == 2021L) paste0("m3s1p74", c("a", "b")[k]) else paste0("m3s1p100", c("a", "b")[k])
    old_chapter <- legacy(edition, "rec_presup", q)
    add(old_chapter$cvegeo, edition - 3L + k, variables[2], token_value(old_chapter$capobg1, na_zero = TRUE))
  }
  person <- legacy(edition, "pers_func_segpub", if (edition == 2021L) "m3s1p3" else "m3s1p4")
  z <- category_sum(person, if (edition == 2021L) "opasextt" else "graojtt")
  add(z$cvegeo, edition - 1L, variables[3], z$value)
  strength <- if (edition == 2021L) "fort_polic" else "fortalec_polic"
  old_cup <- legacy(edition, strength, if (edition == 2021L) "m3s1p15" else "m3s1p20")
  if (edition == 2021L) {
    z <- category_sum(old_cup, "sexostt"); add(z$cvegeo, 2020L, variables[4], z$value)
    ff <- legacy(edition, strength, "m3s1p16")
    tt <- legacy(edition, strength, "m3s1p17")
    z <- merge(ff[, .(cvegeo, filter_code = rensnn1)], tt[, .(cvegeo, count = opasextt)], by = "cvegeo", all = TRUE)
  } else {
    add(old_cup$cvegeo, 2022L, variables[4], token_value(old_cup$sexostt, na_zero = TRUE))
    tt <- legacy(edition, strength, "m3s1p22")
    z <- tt[, .(cvegeo, filter_code = rnsnni1, count = sexostt)]
  }
  add(z$cvegeo, edition - 1L, variables[5], conditioned_value(z$filter_code, z$count))
}
ex <- rbindlist(expected)
# Apply the semantic correction independently to contemporaneous unknown
# institution status. Numerical zero and an explicit training no remain zero.
unknown_ids <- app[toupper(trimws(sitopemu_b)) %in% c("9", "96", "97", "98", "ND", "NSS", "NP", "", "NULL"), cvegeo]
staff_uncertain <- staff_org[cvegeo %in% unknown_ids, .(
  uncertain = any(toupper(trimws(graojtt)) %in% c("NA", "N/A")) ||
    any(toupper(trimws(graojtt)) %in% c("", "NULL") & orgapoli_i != "99") ||
    all(!is.finite(token_value(graojtt)))), by = cvegeo][uncertain == TRUE, cvegeo]
mask_keys <- rbindlist(list(
  data.table(cvegeo = staff_uncertain, variable = variables[3]),
  cup[cvegeo %in% unknown_ids & !is.finite(token_value(sexostt)), .(cvegeo, variable = variables[4])],
  training[cvegeo %in% unknown_ids & rnsnni1 == "0", .(cvegeo, variable = variables[5])],
  chapter[year == 2024 & cvegeo %in% unknown_ids & !is.finite(token_value(capobg1)), .(cvegeo, variable = variables[2])]))
mask_keys[, year := 2024L]
expected_corrections <- merge(ex, mask_keys, by = c("cvegeo", "year", "variable"))[is.finite(expected)]
ex[mask_keys, on = .(cvegeo, year, variable), expected := NA_real_]
corrections <- pq("Datos/processed/diagnostics/rd_cngmd2024_applicability_corrections.parquet")
correction_match <- merge(expected_corrections, corrections, by = c("cvegeo", "year", "variable"), all = TRUE)
record("unknown_institution_completion_corrected_only_contemporaneously", nrow(correction_match) == nrow(expected_corrections) &&
  nrow(corrections) == nrow(expected_corrections) && num_equal(correction_match$expected, correction_match$previous_value) &&
  all(corrections$year == 2024) && all(corrections$cvegeo %in% unknown_ids),
  "Unknown institution does not justify NA-to-zero; retain numerical zero and explicit no, never project2024 into2023.")
lx <- merge(long, ex, by = c("cvegeo", "year", "variable"), all = TRUE)
record("all_raw_values_match_extended_long", nrow(lx) == nrow(long) && nrow(ex) == nrow(long) &&
  !anyDuplicated(ex[, .(cvegeo, year, variable)]) && num_equal(lx$value, lx$expected),
  paste("Reconstructed", nrow(ex), "measures from original2021/2023/2025 ZIPs without helpers48/62."))
prior <- old[variable %in% variables, .(cvegeo, year, variable, value, status, source_table)]
unchanged <- merge(prior, long[year <= 2022], by = c("cvegeo", "year", "variable"), all = TRUE,
                   suffixes = c("_old", "_new"))
record("legacy_values_statuses_and_sources_preserved", nrow(unchanged) == nrow(prior) &&
  num_equal(unchanged$value_old, unchanged$value_new) &&
  identical(unchanged$status_old, unchanged$status_new) &&
  identical(unchanged$source_table_old, unchanged$source_table_new),
  "No overwrite or redefinition of historical selected long measures.")
record("unknown_tokens_not_zero", all(is.na(long[grepl("no_elements|information_unavailable|confidential|not_identified|institution_status_unknown", status), value])),
  "NSS/ND/NP and unidentified filters retained missing; direct NA behavior is separately flagged.")
record("panel_universe_and_no_interpolation", nrow(panel) == 2457L * 6L &&
  !anyDuplicated(panel[, .(cvegeo, year)]) && setequal(panel$cvegeo, rule$cvegeo) &&
  setequal(panel$year, 2019:2024) && all(is.na(as.matrix(panel[year %in% c(2019, 2021, 2023),
    .(personnel, cup, training)]))), "Historical rule universe retained; stocks only in2020/2022/2024.")
a <- unique(panel[, .(cvegeo, cve_ent, population_fixed, running_2020, receipt_2020, allocation_2020)])
a <- merge(a, rule, by = "cvegeo", suffixes = c("_new", "_rule"), all = TRUE)
record("fixed_assignment_and_population", nrow(a) == 2457L && !anyDuplicated(a$cvegeo) &&
  all(vapply(c("population_fixed", "running_2020", "receipt_2020", "allocation_2020"), function(v)
    num_equal(a[[paste0(v, "_new")]], a[[paste0(v, "_rule")]]), logical(1))) &&
  all(a$population_fixed_new > 0) && all(a$cve_ent_new == a$cve_ent_rule),
  "No contemporary staff denominator or geography-driven treatment substitution.")
dv <- merge(panel[, .(cvegeo, year, deflator_to_2020)], deflator[, .(year, expected_deflator = deflator_to_2020)], by = "year")
record("deflators_and_units", nrow(dv) == nrow(panel) &&
  num_equal(dv$deflator_to_2020, dv$expected_deflator) &&
  num_equal(panel$budget_pc, panel$cngmd_security_budget_exercised_nominal * panel$deflator_to_2020 / panel$population_fixed) &&
  num_equal(panel$budget_log, log1p(panel$budget_pc)) &&
  num_equal(panel$payroll_pc, panel$cngmd_security_payroll_spending_nominal * panel$deflator_to_2020 / panel$population_fixed) &&
  num_equal(panel$personnel, panel$cngmd_security_personnel_total / panel$population_fixed * 1e5) &&
  num_equal(panel$cup, panel$cngmd_cup_current / panel$population_fixed * 1e5) &&
  num_equal(panel$training, panel$cngmd_training_personnel_trained / panel$population_fixed * 1e5),
  "Annual nominal pesos deflated before logs/averages; rates use fixed residents.")
expected_unmatched <- long[!cvegeo %in% rule$cvegeo,
  .(variables = .N, observed = sum(is.finite(value))), by = .(cvegeo, year)]
um <- merge(unmatched, expected_unmatched, by = c("cvegeo", "year"), all = TRUE,
            suffixes = c("_saved", "_raw"))
record("unmatched_geographies_are_explicit", nrow(um) == nrow(expected_unmatched) &&
  num_equal(um$variables_saved, um$variables_raw) && num_equal(um$observed_saved, um$observed_raw),
  "Unmatched municipalities reported, not merged into parent municipalities.")

specs <- data.table(spec = c("reference", "h20", "h50", "unclustered", "early", "late"),
  h = c(30000, 20000, 50000, 30000, 30000, 30000), b = c(45000, 30000, 75000, 45000, 45000, 45000),
  clustered = c(TRUE, TRUE, TRUE, FALSE, TRUE, TRUE), y = c(rep("delta_full", 4), "delta_early", "delta_late"))
record("all_prespecified_models_present", nrow(est) == 36L && nrow(first) == 36L &&
  !anyDuplicated(est[, .(outcome_id, spec)]) && !anyDuplicated(first[, .(outcome_id, spec)]) &&
  setequal(est$outcome_id, ids) && setequal(est$spec, specs$spec) &&
  sum(est$primary_specification) == 6L && all(est$primary_specification == (est$spec == "reference")),
  "Six outcomes by six specifications, with first stages on exact samples.")
direct_fit <- function(y, z, h = 30000, b = 45000, clustered = TRUE) {
  f <- rdrobust::rdrobust(y = y, x = z$running_2020, p = 1, q = 2, c = 0,
    h = h, b = b, kernel = "triangular", vce = "nn", masspoints = "adjust",
    cluster = if (clustered) as.integer(factor(z$cve_ent)) else NULL)
  c(estimate = f$coef[1, 1], estimate_bc = f$coef[2, 1], se_robust = f$se[3, 1],
    ci_low = f$ci[3, 1], ci_high = f$ci[3, 2], p_value = f$pv[3, 1],
    n_left = f$N_h[1], n_right = f$N_h[2])
}
for (v in ids) {
  yrs <- if (v %in% ids[1:3]) 2019:2024 else c(2020, 2022, 2024)
  w <- dcast(panel[year %in% yrs], cvegeo ~ year, value.var = v)
  yy <- as.matrix(w[, as.character(yrs), with = FALSE])
  complete <- rowSums(!is.finite(yy)) == 0
  n_pre <- if (v %in% ids[1:3]) 2L else 1L
  means <- yy %*% cbind(pre = c(rep(1/n_pre, n_pre), rep(0, 2*n_pre)),
    early = c(rep(0, n_pre), rep(1/n_pre, n_pre), rep(0, n_pre)),
    late = c(rep(0, 2*n_pre), rep(1/n_pre, n_pre)))
  ss <- samples[outcome_id == v][order(cvegeo)]
  record(paste0(v, "_sample_and_contrasts"), identical(ss$cvegeo, w$cvegeo) &&
    identical(ss$complete, complete) && num_equal(ss[complete == TRUE, pre], means[complete, "pre"]) &&
    num_equal(ss[complete == TRUE, early], means[complete, "early"]) &&
    num_equal(ss[complete == TRUE, late], means[complete, "late"]) &&
    num_equal(ss[complete == TRUE, delta_full], (means[complete, "early"] + means[complete, "late"])/2 - means[complete, "pre"]) &&
    num_equal(ss[complete == TRUE, delta_early], means[complete, "early"] - means[complete, "pre"]) &&
    num_equal(ss[complete == TRUE, delta_late], means[complete, "late"] - means[complete, "pre"]),
    "Periods, annual log means, equal full/early/late samples rebuilt via matrix averaging.")
  zz <- ss[complete == TRUE]
  rbc <- fs <- support_ok <- TRUE
  for (i in 1:6) {
    sp <- specs[i]; row <- est[outcome_id == v & spec == sp$spec]
    ff <- first[outcome_id == v & spec == sp$spec]
    expected_fit <- direct_fit(zz[[sp$y]], zz, sp$h, sp$b, sp$clustered)
    expected_fs <- direct_fit(zz$receipt_2020, zz, sp$h, sp$b, sp$clustered)
    cols <- names(expected_fit)
    rbc <- rbc && num_equal(as.numeric(row[, ..cols]), unname(expected_fit))
    fs <- fs && num_equal(as.numeric(ff[, ..cols]), unname(expected_fs))
    support_ok <- support_ok && row$n_complete == nrow(zz) && ff$n_complete == nrow(zz) &&
      row$h == sp$h && row$b == sp$b && row$cluster_state == sp$clustered &&
      row$clusters_h == uniqueN(zz$cve_ent[abs(zz$running_2020) < sp$h]) &&
      row$clusters_b == uniqueN(zz$cve_ent[abs(zz$running_2020) < sp$b]) &&
      ff$clusters_h == row$clusters_h && ff$clusters_b == row$clusters_b
  }
  record(paste0(v, "_six_RBC_and_first_stage_oracles"), rbc && fs && support_ok,
    "Six direct RBC fits, six exact-sample first stages, actual h/b and state support verified.")
  local <- zz[abs(running_2020) < 30000]
  x <- local$running_2020 / 30000
  treated <- as.numeric(x >= 0)
  design <- cbind(1, treated, x, treated * x)
  fit_wls <- stats::lm.wfit(design, local$delta_full, w = 1 - abs(x))
  record(paste0(v, "_WLS_conventional_oracle"),
    num_equal(unname(fit_wls$coefficients[2]), est[outcome_id == v & spec == "reference", estimate]),
    "Independent weighted least squares intercept jump; no rdrobust implementation reuse.")
  observed <- direct_fit(as.numeric(ss$complete), ss)
  cc <- names(observed)
  a <- availability[outcome_id == v]
  pre_ok <- TRUE
  if (v %in% ids[1:3]) {
    prior <- yy[complete, "2020"] - yy[complete, "2019"]
    expected_pre <- direct_fit(prior, zz)
    pp <- preperiod[outcome_id == v]
    pre_ok <- num_equal(zz$delta_pre, prior) && num_equal(as.numeric(pp[, ..cc]), unname(expected_pre))
  }
  record(paste0(v, "_availability_and_prior_diagnostics"),
    num_equal(as.numeric(a[, ..cc]), unname(observed)) && a$n_complete == 2457L && pre_ok,
    "Availability on whole rule universe; prior2020−2019 on unchanged complete monetary sample.")
}
adjusted <- copy(est)
adjusted[, expected_holm := p.adjust(p_value, "holm"), by = spec]
record("Holm_six_and_all36", num_equal(est$p_holm_six, adjusted$expected_holm) &&
  num_equal(est$p_holm_all36, p.adjust(est$p_value, "holm")),
  "All six outcomes in each spec, and all36 post estimates in overall adjustment.")
record("source_manifest_matches_actual_inputs", nrow(manifest) == 8L &&
  all(unname(tools::md5sum(file.path(root, manifest$path))) == manifest$md5) &&
  all(file.info(file.path(root, manifest$path))$size == manifest$bytes),
  "Old long input, four new ZIPs, INPC, historical assignment and imported-helper source verified.")

# The applicability fix must change only the documented records. Its lack of
# support within b45 implies an identical reference fit, not an assumption.
before_dir <- "Datos/processed/diagnostics/rd_cngmd2024_before_applicability_fix/"
before_long <- pq(paste0(before_dir, "rd_cngmd2024_long.parquet"))
before_compare <- merge(before_long[, .(cvegeo, year, variable, before = value)],
  long[, .(cvegeo, year, variable, after = value)], by = c("cvegeo", "year", "variable"), all = TRUE)
before_compare[, changed := is.na(before) != is.na(after) |
  (is.finite(before) & is.finite(after) & before != after)]
changed <- before_compare[changed == TRUE]
record("applicability_fix_has_only_documented_changes", nrow(changed) == nrow(corrections) &&
  nrow(merge(changed, corrections, by = c("cvegeo", "year", "variable"))) == nrow(changed) &&
  all(is.na(changed$after)) && all(changed$year == 2024),
  "Compare full pre-fix snapshot against new long; no unrelated raw or historical values changed.")
before_est <- pq(paste0(before_dir, "rd_cngmd2024_estimates.parquet"))[spec == "reference"]
ref_compare <- merge(before_est, est[spec == "reference"], by = "outcome_id", suffixes = c("_before", "_after"))
ref_fields <- c("estimate", "estimate_bc", "se_robust", "ci_low", "ci_high", "p_value", "n_left", "n_right", "clusters_h", "clusters_b", "h", "b")
record("reference_RBC_unchanged_after_semantic_fix", nrow(ref_compare) == 6L &&
  all(vapply(ref_fields, function(v) num_equal(ref_compare[[paste0(v, "_before")]], ref_compare[[paste0(v, "_after")]]), logical(1))),
  "All six reference coefficients, inference and effective h/b support are unchanged; global complete N may change.")

# Earlier institutional situation is observable in edition2023 only for2022.
# Check the existing construction, without projecting it into2020 or2021.
app22_path <- file.path(raw_dir, "cngmd/cngmd_2023_by_module/m3/sit_oper_ejec_func_segpub_cngmd2023_csv.zip")
app22 <- read_member(app22_path, "conjunto_de_datos/m3s1p1a_cngmd2023.csv")
hist_unknown <- merge(app22[sitopemu_a %in% c("9", "96", "97", "98", "ND", "NSS", "NP", "", "NULL")],
  old[year == 2022 & variable %in% variables], by = "cvegeo")
write_tabular(merge(hist_unknown, rule, by = "cvegeo", all.x = TRUE),
              "diagnostics/rd_cngmd2024_historical_unknown_applicability")
record("historical2022_unknown_institution_is_missing", nrow(app22) == 2475L &&
  !anyDuplicated(app22$cvegeo) && all(is.na(hist_unknown$value)),
  "Contemporaneous2022 unknown status already has missing measures; no equivalent2020 situation table found locally.")

# Exhaustive leave-one-municipality-out coverage and deterministic independent
# oracles. Deletion ranking is never used to define preferred estimates.
loo <- pq("Datos/processed/diagnostics/rd_cngmd2024_budget_leave_one_out.parquet")
loo_summary <- pq("Datos/processed/diagnostics/rd_cngmd2024_budget_influence_summary.parquet")
expected_loo <- samples[outcome_id %in% ids[1:3] & complete == TRUE & abs(running_2020) < 45000,
  .(outcome_id, excluded_cvegeo = cvegeo)]
record("leave_one_out_is_exhaustive_not_selected", nrow(loo) == nrow(expected_loo) &&
  !anyDuplicated(loo[, .(outcome_id, excluded_cvegeo)]) &&
  nrow(merge(loo, expected_loo, by = c("outcome_id", "excluded_cvegeo"))) == nrow(expected_loo) &&
  all(is.finite(loo$estimate_bc)) && all(is.finite(loo$p_value)),
  "Every complete municipality inside b45 is omitted once for each monetary outcome; no result-dependent omissions.")
loo_ok <- TRUE
for (v in ids[1:3]) {
  z <- samples[outcome_id == v & complete == TRUE]
  key_ids <- sort(expected_loo[outcome_id == v, excluded_cvegeo])
  selected <- key_ids[c(1L, ceiling(length(key_ids) / 2))]
  for (omitted in selected) {
    d <- z[cvegeo != omitted]
    r <- rdrobust::rdrobust(d$delta_full, d$running_2020, h = 30000, b = 45000,
      p = 1, q = 2, kernel = "triangular", vce = "nn", masspoints = "adjust", cluster = factor(d$cve_ent))
    row <- loo[outcome_id == v & excluded_cvegeo == omitted]
    cols <- c("estimate", "estimate_bc", "se_robust", "ci_low", "ci_high", "p_value", "n_left", "n_right")
    oracle <- c(r$coef[1, 1], r$coef[2, 1], r$se[3, 1], r$ci[3, ], r$pv[3, 1], r$N_h)
    loo_ok <- loo_ok && num_equal(as.numeric(row[, ..cols]), as.numeric(oracle))
  }
}
record("leave_one_out_six_direct_RBC_oracles", loo_ok,
  "First and median municipal key per monetary outcome, selected without coefficient information.")
lsum <- loo[, .(omissions = .N, min_estimate = min(estimate_bc), max_estimate = max(estimate_bc),
  min_p = min(p_value), max_abs_change = max(abs(estimate_bc - reference_estimate_bc))), by = outcome_id]
lcmp <- merge(lsum, loo_summary, by = "outcome_id", suffixes = c("_expected", "_actual"))
record("leave_one_out_summary_recalculates", num_equal(loo$change_in_estimate, loo$estimate_bc - loo$reference_estimate_bc) &&
  all(loo$omitted_from_h == (abs(loo$excluded_running) < 30000)) &&
  all(vapply(setdiff(names(lsum), "outcome_id"), function(v)
    num_equal(lcmp[[paste0(v, "_expected")]], lcmp[[paste0(v, "_actual")]]), logical(1))),
  "Influence summary follows exhaustive diagnostic rows; minimum p is descriptive, not corrected inference.")

# Measurement warnings are evidence, not pass/fail requirements that data must
# be flawless. Preserve publication values and expose whether flagged records
# enter the estimation bandwidth or bias-correction bandwidth.
chapter_values <- vapply(paste0("capobg", 1:9), function(v) token_value(chapter[[v]], na_zero = TRUE), numeric(nrow(chapter)))
chapter_total <- rowSums(chapter_values) + token_value(chapter$capobgne, na_zero = TRUE, blank_zero = TRUE)
acc <- data.table(cvegeo = chapter$cvegeo, year = chapter$year, expected_total = chapter_total)
acc <- merge(acc, budget[, .(cvegeo, year, expected_budget = token_value(presup3))], by = c("cvegeo", "year"))
acc <- merge(acc, accounting, by = c("cvegeo", "year"))
record("accounting_diagnostic_preserves_raw_values", num_equal(acc$expected_total, acc$chapter_total) &&
  num_equal(acc$expected_budget, acc$budget) && num_equal(acc$expected_total - acc$expected_budget, acc$difference),
  "No inferred unit rescaling; inconsistent chapters flagged against published total.")
flags <- merge(app, panel[year == 2024], by = "cvegeo")
app_summary <- flags[, .(municipalities = .N, within_h30 = sum(abs(running_2020) < 30000),
  within_b45 = sum(abs(running_2020) < 45000), within_b75 = sum(abs(running_2020) < 75000),
  personnel_zero = sum(personnel == 0, na.rm = TRUE), cup_zero = sum(cup == 0, na.rm = TRUE),
  budget_missing = sum(!is.finite(budget_pc))), by = sitopemu_b]
write_tabular(app_summary, "diagnostics/rd_cngmd2024_independent_applicability")
fiscal_flags <- panel[, .(
  payroll_zero_budget_missing = sum(payroll_pc == 0 & !is.finite(budget_pc), na.rm = TRUE),
  payroll_zero_budget_missing_h30 = sum(payroll_pc == 0 & !is.finite(budget_pc) & abs(running_2020) < 30000, na.rm = TRUE),
  payroll_positive_budget_zero = sum(payroll_pc > 0 & budget_pc == 0, na.rm = TRUE),
  chapter1000_exceeds_total = sum(cngmd_security_payroll_spending_nominal > cngmd_security_budget_exercised_nominal + 1, na.rm = TRUE)
), by = year]
write_tabular(fiscal_flags, "diagnostics/rd_cngmd2024_independent_fiscal_flags")
alerts <- samples[cvegeo %in% c("18017", "25009", "26026", "14109") & outcome_id %in% ids[1:3]]
alerts[, `:=`(in_h30 = abs(running_2020) < 30000, in_b45 = abs(running_2020) < 45000,
              in_h50 = abs(running_2020) < 50000, in_b75 = abs(running_2020) < 75000)]
write_tabular(alerts, "diagnostics/rd_cngmd2024_published_alert_exposure")
audit_paths <- unique(c(file.path(root, manifest$path), app22_path,
  file.path(root, c("Codigo/03_build_panel/62_rd_cngmd2024_inputs.R", "Codigo/04_analysis/63_rd_cngmd2024.R",
    "Codigo/04_analysis/65_rd_cngmd_budget_influence.R", "Codigo/tests/07_validate_rd_cngmd2024.R",
    "Datos/metadata/rd_cngmd2024_analysis_plan_2026_09_09.md", "Datos/model_inputs/rd_cngmd2024_panel.parquet")),
  list.files(file.path(processed_dir, "models"), pattern = "^rd_cngmd2024_.*\\.parquet$", full.names = TRUE),
  file.path(processed_dir, "diagnostics", c("rd_cngmd2024_budget_leave_one_out.parquet",
    "rd_cngmd2024_applicability_corrections.parquet"))))
stopifnot(all(file.exists(audit_paths)))
write_tabular(data.table(path = sub(paste0(root, "/"), "", audit_paths, fixed = TRUE),
  md5 = unname(tools::md5sum(audit_paths)), bytes = file.info(audit_paths)$size),
  "diagnostics/rd_cngmd2024_independent_audit_manifest")
write_tabular(checks, "diagnostics/rd_cngmd2024_validation_checks")
print(checks)
if (any(!checks$passed)) stop(sum(!checks$passed), " CNGMD2024 independent checks failed.")
message("PASS: ", nrow(checks), "/", nrow(checks), " CNGMD2024 independent checks; review measurement flags separately.")
