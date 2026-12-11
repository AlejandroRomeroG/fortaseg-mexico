# Ejecutar desde la raíz. Sensibilidad aislada de los experimentos existentes.
source("Codigo/utils/00_helpers.R", encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("arrow", "data.table", "rdrobust", "digest", "fixest", "contdid"))
setDTthreads(1L)
source("Codigo/utils/cem_withdrawal_estimates.R", encoding = "UTF-8")
source("Codigo/utils/cem_annual_assignments.R", encoding = "UTF-8")
source("Codigo/utils/cem_rd_sensitivity.R", encoding = "UTF-8")
source("Codigo/utils/cem_rd_influence.R", encoding = "UTF-8")
source("Codigo/utils/cem_legacy_twfe.R", encoding = "UTF-8")
source("Codigo/utils/cem_cck_curve.R", encoding = "UTF-8")

out_dir <- file.path(root, "output", "cem_fortaseg_2026_11_27")
in_dir <- file.path(root, "Datos", "model_inputs")
cases <- c("02", "03", "06", "09", "11", "23", "25", "27")
scopes <- c("national", "cases", paste0("state_", cases))
state_codes <- function(scope) {
  switch(scope, national = sprintf("%02d", 1:32), cases = cases, sub("^state_", "", scope))
}
fiscal_path <- file.path(in_dir, "fiscal_adjustment_panel.parquet")
veb_path <- file.path(in_dir, "veb_fortaseg_exploratory_panel.parquet")
rd_path <- file.path(in_dir, "rd_withdrawal_2021_panel.parquet")
pairs_path <- file.path(processed_dir, "diagnostics/veb_comparability_2026_10_26/sample/sample_membership.csv")
legacy_pairs <- fread(pairs_path, colClasses = c(cvegeo = "character"))[sample_id == "matched_state", cvegeo]
panel <- as.data.table(read_parquet(fiscal_path))
normalize_keys <- function(d) {
  d[, `:=`(cvegeo = std_cvegeo_from_any(cvegeo), cve_ent = std_cve_ent(cve_ent))]
  stopifnot(!anyNA(d$cvegeo), all(substr(d$cvegeo, 1, 2) == d$cve_ent),
            !anyDuplicated(d, by = c("cvegeo", "year")))
}
normalize_keys(panel)
base <- panel[year == 2015L, .(cvegeo, population = as.numeric(population),
  logpop = log(population), marg = marginalization_index_normalized,
  logrev = log1p(total_revenue_real_2020_pc), base_hom = log1p(homicide_occurrence_deaths_rate_100k),
  population_source)]
stopifnot(!anyDuplicated(base$cvegeo))
history <- panel[year == 2020L & (fortaseg_received_2020 == 1L | fortaseg_never_2016_2020 == 1L),
  .(cvegeo, cve_ent, treated = as.integer(fortaseg_received_2020),
    dose = fortaseg_2020_loss_revenue_pre_covid_pct)]
history <- merge(history, base, by = "cvegeo", sort = FALSE, all.x = TRUE)
stopifnot(all(history[is.finite(dose), (dose > 0) == (treated == 1L)]))
rd_panel <- as.data.table(read_parquet(rd_path))
normalize_keys(rd_panel)
panel[rd_panel, on = .(cvegeo, year), valid_sesnsp := i.sesnsp_valid_year]
panel[, `:=`(security_log1p = log1p(security_public_broad_expenditure_real_2020_pc),
  security_ihs = asinh(security_public_broad_expenditure_real_2020_pc),
  narcomenudeo = sesnsp_narcomenudeo_rate_100k,
  homicide_inegi = homicide_occurrence_deaths_rate_100k,
  homicide_sesnsp = fifelse(valid_sesnsp %in% TRUE, sesnsp_homicide_doloso_rate_100k, NA_real_))]
common <- is.finite(panel$homicide_inegi) & is.finite(panel$homicide_sesnsp)
panel[, `:=`(homicide_inegi_common = fifelse(common, homicide_inegi, NA_real_),
  homicide_sesnsp_common = fifelse(common, homicide_sesnsp, NA_real_))]
veb <- as.data.table(read_parquet(veb_path))[included_fe == TRUE & primary_window == TRUE]
normalize_keys(veb)
veb_outcomes <- c("mayor_attacks", "mayor_murders", "all_political_events", "mayor_attacks_any_category")
outcomes <- c("security_log1p", "security_ihs", "narcomenudeo", "homicide_inegi", "homicide_sesnsp",
              "homicide_inegi_common", "homicide_sesnsp_common", veb_outcomes)
covars <- c("logpop", "marg", "logrev", "base_hom")

# Los rangos crudos se calculan antes de ver el resultado o los pesos.
make_membership <- function(units, design) {
  d <- copy(units)
  fine <- design == "fine"
  pop_cuts <- if (fine) c(12500,25000,37500,50000,62500,75000,87500,100000,125000,150000,200000,250000,375000,500000) else
    c(25000,50000,75000,100000,150000,250000,500000)
  marg_cuts <- if (fine) c(.75,.80,.85,.90) else c(.8,.9)
  rev_cuts <- if (fine) c(3000,4000,6000,8000,12000) else c(4000,8000)
  d[, stratum := character(.N)]
  d[, weight := numeric(.N)]
  d[, raw_support := logical(.N)]
  if (!nrow(d)) return(d)
  d[, raw_support := {
    tpop <- population[treated == 1L]
    cpop <- population[treated == 0L]
    if (!length(tpop) || !length(cpop)) rep(FALSE, .N) else
      between(population, max(min(tpop), min(cpop)), min(max(tpop), max(cpop)), check = FALSE)
  }, by = cve_ent]
  d[, stratum := paste(cve_ent, findInterval(population, pop_cuts), findInterval(marg, marg_cuts),
                       findInterval(logrev, log1p(rev_cuts)), sep = "/")]
  if (fine) d[, stratum := paste(stratum, findInterval(base_hom, log1p(c(5,20))), sep = "/")]
  d[raw_support | design == "bins_only", weight := {
    nt <- sum(treated)
    nc <- .N - nt
    if (nt && nc) ifelse(treated == 1L, 1, nt / nc) else rep(0, .N)
  }, by = stratum]
  d
}

summarize_balance <- function(d, w, v) {
  x <- d[[v]]
  if (!all(c(0L,1L) %in% d$treated)) return(data.table(variable = v, smd = NA_real_, gap = NA_real_, scale = NA_real_))
  scale <- sqrt((var(x[d$treated == 0L]) + var(x[d$treated == 1L])) / 2)
  keep_t <- d$treated == 1L & w > 0
  keep_c <- d$treated == 0L & w > 0
  gap <- if (any(keep_t) && any(keep_c)) weighted.mean(x[keep_t], w[keep_t]) -
    weighted.mean(x[keep_c], w[keep_c]) else NA_real_
  data.table(variable = v, smd = if (is.finite(scale) && scale > 0) gap / scale else NA_real_,
             gap = gap, scale = scale)
}
ess <- function(w) if (sum(w) > 0) sum(w)^2/sum(w^2) else 0

members <- support <- balances <- estimates <- sample_flow <- list()
k <- 0L
for (y in outcomes) {
  political <- y %in% veb_outcomes
  pre <- if (political) 2018:2020 else 2017:2020
  yrs <- c(pre, 2021:2024)
  src <- if (political) veb else panel
  observed <- src[year %in% yrs, .(cvegeo, year, outcome = as.numeric(get(y)))]
  ids <- observed[, .(ok = .N == length(yrs) && all(is.finite(outcome))), by = cvegeo][ok == TRUE, cvegeo]
  complete_baseline <- history[, Reduce(`&`, lapply(.SD, is.finite)) &
    population_source %in% "conapo_projection", .SDcols = covars]
  cand <- history[cvegeo %in% ids & is.finite(dose) & complete_baseline]
  for (s in scopes) {
    states <- state_codes(s)
    u <- cand[cve_ent %in% states]
    hist <- history[cve_ent %in% states]
    sample_flow[[length(sample_flow)+1L]] <- hist[, .(history = .N, dose_available = sum(is.finite(dose)),
      outcome_and_dose = sum(is.finite(dose) & cvegeo %in% ids),
      eligible = sum(cvegeo %in% u$cvegeo)), by = treated][, `:=`(outcome = y, scope = s)]
    for (spec in c("main", "fine", "bins_only")) {
      d <- make_membership(u, spec)
      k <- k + 1L
      tag <- function(x) {
        x[, `:=`(outcome = rep(y,.N), scope = rep(s,.N), design = rep(spec,.N))]
        x
      }
      members[[k]] <- tag(copy(d))
      wsets <- list(eligible = rep(1, nrow(d)), retained = as.numeric(d$weight > 0), cem = d$weight)
      if (political && s == "national" && spec == "main") {
        stopifnot(all(legacy_pairs %in% d$cvegeo))
        wsets$legacy_pairs <- as.numeric(d$cvegeo %in% legacy_pairs)
      }
      for (samp in names(wsets)) {
        w <- wsets[[samp]]
        positive <- w > 0
        incl <- d[positive]
        incl[, weight := w[positive]]
        b <- rbindlist(lapply(covars, function(v) summarize_balance(d, w, v)))
        balances[[length(balances)+1L]] <- tag(b[, sample := samp])
        support[[length(support)+1L]] <- tag(data.table(sample = samp, municipalities = nrow(incl),
          recipients = sum(incl$treated), controls = sum(incl$treated == 0L), states = uniqueN(incl$cve_ent),
          ess_treated = ess(incl[treated == 1L,weight]), ess_control = ess(incl[treated == 0L,weight]),
          strata = uniqueN(incl$stratum), outside_raw = sum(!incl$raw_support),
          max_abs_smd = if (all(is.finite(b$smd))) max(abs(b$smd)) else NA_real_))
        dt <- merge(observed, incl[, .(cvegeo,cve_ent,treated,dose,weight,logpop,marg,logrev)],
                    by = "cvegeo", sort = FALSE)
        windows <- list(full = 2021:2024)
        if (political && s %in% c("national","cases") && spec == "main") {
          windows$early <- 2021L
          windows$late <- 2022:2024
        }
        for (win in names(windows)) {
          post <- windows[[win]]
          result <- cem_withdrawal_estimates(dt[year %in% c(pre,post)], wooldridge = TRUE,
            pre_years = pre, post_years = post, placebo_early = pre[pre < 2019L], placebo_late = 2019:2020)
          estimates[[length(estimates)+1L]] <- tag(result[, `:=`(sample = samp, window = win)])
        }
      }
    }
  }
}
tables <- list(membership = rbindlist(members), support = rbindlist(support), balance = rbindlist(balances),
               estimates = rbindlist(estimates, fill = TRUE), sample_flow = rbindlist(sample_flow))
annual <- cem_annual_assignments(root, case_states = cases)
local_rd <- cem_rd_sensitivity(in_dir, base, cases)
rd_influence <- cem_rd_influence(local_rd$rd_membership, in_dir)
original_window <- cem_legacy_twfe(panel, history, cases, make_membership)
cck <- cem_cck_curve(tables$membership, root)
tables <- c(tables, annual, local_rd, rd_influence, original_window, cck)
tables$experiment_scope[experiment == "24_CGBS_CCK", interpretation := paste(
  "CEM para el contraste agregado de cambios y las curvas CCK puntuales.",
  "Se pondera el cambio medio de los controles y se verifica la curva de referencia con pesos uniformes."
)]
tables$experiment_scope[experiment == "25_35_TWFE", interpretation := paste(
  "Retiro según la dosis fiscal de 2020. Se preservan las ventanas originales de TWFE y PPML del 25,",
  "y se reportan comparaciones armonizadas para 2017–2024."
)]
stopifnot(!anyDuplicated(names(tables)))
# La familia principal comprende gasto IHS, narcomenudeo y homicidio INEGI.
# Todas las pruebas exploratorias adicionales quedan identificadas como tales.
e <- tables$estimates
e[, holm_primary_state := NA_real_]
primary_names <- c("security_ihs", "narcomenudeo", "homicide_inegi")
e[outcome %in% primary_names & scope %in% c("cases","national") & design == "main" &
    sample == "cem" & model == "att_change" & contrast == "post_pre" & window == "full",
  holm_primary_state := p.adjust(state_cluster_p, method = "holm", n = length(primary_names)), by = scope]
# Publicar sólo tablas completamente calculadas. Cada reemplazo es atómico.
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)
for (nm in names(tables)) {
  target <- file.path(out_dir, paste0(nm, ".csv"))
  stage <- tempfile(pattern = ".cem-", tmpdir = out_dir)
  fwrite(tables[[nm]], stage, na = "NA")
  if (!file.rename(stage, target)) stop("Error al publicar ", target)
}
inputs <- c(fiscal_path, veb_path, rd_path, pairs_path,
  file.path(in_dir, c("rd_withdrawal_2021_contrasts.parquet","fortaseg_timevarying_treatment_panel.parquet")),
  file.path(processed_dir, "models", c("main_cgbs_collapsed_panel.parquet", "main_cgbs_att_curve.parquet")))
fwrite(data.table(path = substring(inputs, nchar(root)+2L),
                  sha256 = vapply(inputs, function(p) digest::digest(file = p, algo = "sha256"), character(1))),
       file.path(out_dir, "inputs.csv"))
writeLines(capture.output(sessionInfo()), file.path(out_dir,"sessionInfo.txt"))
