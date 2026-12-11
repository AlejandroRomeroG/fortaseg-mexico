# Outcome-blind comparison samples for the VEB/FORTASEG extension.
# Rules fixed on 2026-10-26 before examining VEB outcomes in these samples.
source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("data.table", "lpSolve", "highs", "jsonlite", "digest"))

out <- file.path(processed_dir, "diagnostics", "veb_comparability_2026_10_26", "sample")
dir.create(out, recursive = TRUE, showWarnings = FALSE)
input <- file.path(processed_dir, "models", "veb_fortaseg_2026_10_26", "municipality_sample_audit.csv")
input_sha <- digest::digest(file = input, algo = "sha256")
covariates <- c("log_population_2015", "marginalization_2015", "log_revenue_pc_2015")
population_ratio_limit <- 1.25
balance_limit <- 0.10
checks <- data.table(check = character(), passed = logical(), detail = character())
check <- function(name, passed, detail) {
  checks <<- rbind(checks, data.table(check = name, passed = isTRUE(passed), detail = detail))
  if (!isTRUE(passed)) stop(name, ": ", detail, call. = FALSE)
}

audit <- fread(input, colClasses = c(cvegeo = "character", cve_ent = "character"))
setorder(audit, cvegeo)
check("unique_source_municipalities", !anyDuplicated(audit$cvegeo), "One source row per municipality.")
base <- audit[included_fe == TRUE]
check("source_cohort", nrow(base) == 1970L && sum(base$treated) == 258L,
  "Reuse the original 258 active and 1,712 never-assigned municipalities.")
check("only_active_or_never", all(base$recipient_history %in% c("assigned_2020", "never_assigned_2016_2020")),
  "Past-only recipients never become untreated controls.")
check("no_cdmx", !any(base$cve_ent == "09"), "Same institutional exclusion as the original extension.")
check("finite_baseline_covariates", all(is.finite(as.matrix(base[, ..covariates]))),
  "Only complete 2015 covariates define the samples; no VEB outcomes are read.")

bounds <- rbindlist(lapply(covariates, function(v) {
  tv <- base[treated == 1L][[v]]; cv <- base[treated == 0L][[v]]
  data.table(variable = v, treated_min = min(tv), treated_max = max(tv),
    control_min = min(cv), control_max = max(cv),
    lower = max(min(tv), min(cv)), upper = min(max(tv), max(cv)))
}))
inside <- function(d) Reduce(`&`, lapply(seq_len(nrow(bounds)), function(j) {
  d[[bounds$variable[j]]] >= bounds$lower[j] & d[[bounds$variable[j]]] <= bounds$upper[j]
}))
supported <- base[inside(base)]
tr <- supported[treated == 1L]; co <- supported[treated == 0L]
check("marginal_support_nonempty", nrow(tr) > 1L && nrow(co) > 1L, "Both groups have baseline support.")
S <- (cov(as.matrix(tr[, ..covariates])) + cov(as.matrix(co[, ..covariates]))) / 2
fixed_sd <- sqrt(diag(S))
check("positive_definite_covariance", all(eigen(S, symmetric = TRUE, only.values = TRUE)$values > 0),
  "Mahalanobis metric is the pooled within-group covariance in marginal support.")
fixed_scale <- data.table(variable = covariates, fixed_support_pooled_sd = fixed_sd)
bounds <- merge(bounds, fixed_scale, by = "variable", sort = FALSE)
fwrite(bounds, file.path(out, "support_bounds.csv"))
fwrite(data.table(variable = covariates, as.data.table(S)), file.path(out, "matching_covariance.csv"))

# Admit only pairs from the same state and with at most a 25% population ratio.
edges <- CJ(ti = seq_len(nrow(tr)), ci = seq_len(nrow(co)))
edges <- edges[tr$cve_ent[ti] == co$cve_ent[ci] &
  abs(tr$log_population_2015[ti] - co$log_population_2015[ci]) <= log(population_ratio_limit)]
check("eligible_edges_exist", nrow(edges) > 0L, "Exact state and population caliper leave admissible pairs.")
D <- as.matrix(tr[edges$ti, ..covariates]) - as.matrix(co[edges$ci, ..covariates])
Z <- sweep(D, 2L, fixed_sd, "/")
distance2 <- rowSums((D %*% solve(S)) * D)

# Maximum cardinality subject to no replacement and fixed-denominator mean balance.
# For each j: |sum_e x_e (X_Tej-X_Cej)/SD_j| <= 0.10 * sum_e x_e.
unique_constraints <- rbind(
  sapply(edges$ti, function(i) as.integer(seq_len(nrow(tr)) == i)),
  sapply(edges$ci, function(i) as.integer(seq_len(nrow(co)) == i)))
A <- rbind(unique_constraints, t(Z - balance_limit), t(-Z - balance_limit))
rhs <- c(rep(1, nrow(unique_constraints)), rep(0, 2L * length(covariates)))
cardinality <- lpSolve::lp("max", rep(1, nrow(edges)), A, rep("<=", nrow(A)), rhs, all.bin = TRUE)
check("max_cardinality_optimal", cardinality$status == 0L, "lpSolve reports a proven optimum.")
K <- as.integer(round(cardinality$objval))
check("positive_cardinality", K > 0L, "The fixed balanced comparison is feasible.")
A2 <- rbind(A, rep(1, nrow(edges)))
rhs2 <- c(rhs, K)
directions2 <- c(rep("<=", nrow(A)), "=")
minimum_distance <- lpSolve::lp("min", distance2, A2, directions2, rhs2, all.bin = TRUE)
check("minimum_distance_optimal", minimum_distance$status == 0L,
  "Given maximum cardinality, minimize total squared Mahalanobis distance.")
chosen <- as.logical(round(minimum_distance$solution))
check("integer_solution", max(abs(minimum_distance$solution - round(minimum_distance$solution))) < 1e-7,
  "Every edge decision is binary.")
check("all_lp_constraints", all(as.vector(A %*% as.integer(chosen)) <= rhs + 1e-7) && sum(chosen) == K,
  "No replacement, common balance bounds and fixed cardinality hold.")

# Independent optimizer checks both objective values; it need not select the same
# optimum when several pair sets have exactly the same distance.
highs_control <- highs::highs_control(log_to_console = FALSE, threads = 1L,
  random_seed = 20261026L, mip_rel_gap = 0, mip_abs_gap = 0)
h1 <- highs::highs_solve(L = rep(1, nrow(edges)), lower = rep(0, nrow(edges)), upper = rep(1, nrow(edges)),
  A = A, lhs = rep(-Inf, nrow(A)), rhs = rhs, types = rep("I", nrow(edges)), maximum = TRUE,
  control = highs_control)
h2 <- highs::highs_solve(L = distance2, lower = rep(0, nrow(edges)), upper = rep(1, nrow(edges)),
  A = A2, lhs = c(rep(-Inf, nrow(A)), K), rhs = rhs2, types = rep("I", nrow(edges)),
  control = highs_control)
check("independent_solver_cardinality", grepl("optimal", h1$status_message, ignore.case = TRUE) &&
  abs(h1$objective_value - K) < 1e-7, "HiGHS independently obtains the same maximum number of pairs.")
check("independent_solver_distance", grepl("optimal", h2$status_message, ignore.case = TRUE) &&
  abs(h2$objective_value - minimum_distance$objval) < 1e-6,
  "HiGHS independently obtains the same conditional distance optimum.")
repeat_distance <- lpSolve::lp("min", distance2, A2, directions2, rhs2, all.bin = TRUE)
check("deterministic_pair_set", identical(as.integer(round(repeat_distance$solution)), as.integer(chosen)),
  "Sorted municipality IDs and a repeated deterministic solve return the same selected edges.")

edges[, `:=`(cvegeo_treated = tr$cvegeo[ti], cvegeo_control = co$cvegeo[ci],
  cve_ent = tr$cve_ent[ti], municipality_treated = tr$municipality_name[ti],
  municipality_control = co$municipality_name[ci], state_name = tr$state_name[ti],
  population_treated = tr$population_2015[ti], population_control = co$population_2015[ci],
  population_ratio = exp(abs(D[, 1L])), squared_mahalanobis = distance2, selected = chosen)]
for (j in seq_along(covariates)) {
  edges[, (paste0("difference_", covariates[j])) := D[, j]]
  edges[, (paste0("standardized_difference_", covariates[j])) := Z[, j]]
}
pairs <- copy(edges[selected == TRUE])
setorder(pairs, cvegeo_treated, cvegeo_control)
pairs[, pair_id := sprintf("pair_%03d", seq_len(.N))]
check("unique_matched_units", !anyDuplicated(pairs$cvegeo_treated) && !anyDuplicated(pairs$cvegeo_control),
  "One treated and one distinct control per pair, without replacement.")
check("matched_exact_states", all(tr$cve_ent[pairs$ti] == co$cve_ent[pairs$ci]), "All pairs are within state.")
check("matched_population_caliper", all(pairs$population_ratio <= population_ratio_limit + 1e-10),
  "All paired population ratios are at most 1.25.")
check("matched_mean_balance", all(abs(colMeans(Z[chosen, , drop = FALSE])) <= balance_limit + 1e-7),
  "Absolute mean differences satisfy the fixed-support-SD limit 0.10.")
fwrite(edges, file.path(out, "eligible_edges.csv"))
fwrite(pairs, file.path(out, "matched_pairs.csv"))
fwrite(pairs[, .(pair_id, state_name, cvegeo_treated, municipality_treated,
  cvegeo_control, municipality_control, population_treated, population_control,
  population_ratio, squared_mahalanobis)], file.path(out, "matched_pairs_readable.csv"))

pair_map <- rbind(pairs[, .(cvegeo = cvegeo_treated, pair_id)], pairs[, .(cvegeo = cvegeo_control, pair_id)])
matched <- merge(base, pair_map, by = "cvegeo", sort = TRUE)
samples <- list(original = copy(base), marginal_support = copy(supported), matched_state = copy(matched))
membership <- rbindlist(lapply(names(samples), function(nm) {
  d <- copy(samples[[nm]])
  if (!"pair_id" %in% names(d)) d[, pair_id := NA_character_]
  d[, `:=`(sample_id = nm, weight = 1)]
  d[, c("sample_id", "cvegeo", "treated", "cve_ent", "pair_id", "weight", "municipality_name",
    "state_name", "recipient_history", "dose", "population_2015", covariates), with = FALSE]
}))
setorder(membership, sample_id, cvegeo)
check("unique_membership_keys", !anyDuplicated(membership[, .(sample_id, cvegeo)]),
  "Membership is long format with one included row per sample and municipality.")
fwrite(membership, file.path(out, "sample_membership.csv"))

sample_counts <- rbindlist(lapply(names(samples), function(nm) {
  d <- samples[[nm]]
  states <- d[, .(both = uniqueN(treated) == 2L), by = cve_ent]
  data.table(sample_id = nm, municipalities = nrow(d), treated = sum(d$treated), controls = sum(1L - d$treated),
    states = uniqueN(d$cve_ent), states_with_both_groups = sum(states$both),
    pairs = if (nm == "matched_state") K else NA_integer_,
    share_original_treated = sum(d$treated) / sum(base$treated))
}))
fwrite(sample_counts, file.path(out, "sample_counts.csv"))
balance <- rbindlist(lapply(names(samples), function(nm) rbindlist(lapply(covariates, function(v) {
  d <- samples[[nm]]; tv <- d[treated == 1L][[v]]; cv <- d[treated == 0L][[v]]
  denominator <- fixed_sd[[v]]
  sd_here <- sqrt((var(tv) + var(cv)) / 2)
  grid <- sort(unique(c(tv, cv)))
  q <- function(x, p) as.numeric(quantile(x, p, names = FALSE, type = 7))
  data.table(sample_id = nm, variable = v, n_treated = length(tv), n_control = length(cv),
    mean_treated = mean(tv), mean_control = mean(cv), mean_difference = mean(tv) - mean(cv),
    sd_treated = sd(tv), sd_control = sd(cv),
    fixed_support_pooled_sd = denominator, smd_fixed_support = (mean(tv) - mean(cv)) / denominator,
    smd_within_sample_pooled = (mean(tv) - mean(cv)) / sd_here, variance_ratio = var(tv) / var(cv),
    ks_distance = max(abs(ecdf(tv)(grid) - ecdf(cv)(grid))),
    p05_treated = q(tv, .05), p05_control = q(cv, .05), p25_treated = q(tv, .25), p25_control = q(cv, .25),
    median_treated = median(tv), median_control = median(cv), p75_treated = q(tv, .75), p75_control = q(cv, .75),
    p95_treated = q(tv, .95), p95_control = q(cv, .95))
}))))
fwrite(balance, file.path(out, "covariate_balance.csv"))
state_balance <- membership[, .(municipalities = .N), by = .(sample_id, cve_ent, state_name, treated)]
state_balance[, share := municipalities / sum(municipalities), by = .(sample_id, treated)]
fwrite(state_balance, file.path(out, "state_balance.csv"))

audit[, `:=`(original = included_fe, marginal_support = cvegeo %in% supported$cvegeo,
  matched_state = cvegeo %in% matched$cvegeo, pair_id = pair_map$pair_id[match(cvegeo, pair_map$cvegeo)])]
audit[, support_exclusion := vapply(seq_len(.N), function(i) {
  if (!audit$included_fe[i]) return("outside_original_complete_case_cohort")
  reasons <- unlist(lapply(seq_len(nrow(bounds)), function(j) {
    value <- audit[[bounds$variable[j]]][i]
    if (value < bounds$lower[j]) paste0("below_common_range:", bounds$variable[j]) else
      if (value > bounds$upper[j]) paste0("above_common_range:", bounds$variable[j]) else character()
  }))
  if (length(reasons)) paste(reasons, collapse = ";") else "included"
}, character(1))]
degree <- table(c(edges$cvegeo_treated, edges$cvegeo_control))
audit[, candidate_edges := as.integer(degree[match(cvegeo, names(degree))])]
audit[is.na(candidate_edges), candidate_edges := 0L]
audit[, matching_exclusion := fifelse(!marginal_support, "outside_marginal_support",
  fifelse(candidate_edges == 0L, "no_same_state_partner_within_population_caliper",
    fifelse(matched_state, "included", "not_selected_under_cardinality_balance_distance_rules")))]
fwrite(audit, file.path(out, "municipality_selection_audit.csv"))

optimizer <- data.table(solver = c("lpSolve", "lpSolve", "HiGHS", "HiGHS"),
  stage = c("maximum_cardinality", "minimum_squared_mahalanobis", "maximum_cardinality", "minimum_squared_mahalanobis"),
  status = c(cardinality$status, minimum_distance$status, h1$status, h2$status),
  status_message = c("optimal", "optimal", h1$status_message, h2$status_message),
  objective = c(cardinality$objval, minimum_distance$objval, h1$objective_value, h2$objective_value))
fwrite(optimizer, file.path(out, "matching_optimization.csv"))
jsonlite::write_json(list(date_local = "2026-10-26", covariate_year = 2015L,
  source = substring(input, nchar(root) + 2L), source_sha256 = input_sha,
  primary_sample = "matched_state", sensitivity_sample = "marginal_support", comparison_sample = "original",
  marginal_support = "Intersection of treated and never-assigned observed min-max ranges for all three covariates simultaneously; no iteration.",
  covariates = covariates, exact = "cve_ent", maximum_population_ratio = population_ratio_limit,
  without_replacement = TRUE, matched_ratio = "1:1", balance_bound = balance_limit,
  balance_denominator = "sqrt((var_treated + var_control)/2) fixed in marginal support, not recalculated after matching",
  matching_objective = "First maximum cardinality with balance constraints, then minimum sum of squared Mahalanobis distances using fixed pooled within-group covariance in marginal support",
  deterministic_order = "Ascending five-digit municipality IDs; deterministic lpSolve solver; repeat solve checked",
  highs_crosscheck_seed = 20261026L, eligible_edges = nrow(edges), matched_pairs = K,
  target = "Previously assigned 2020 municipalities that can be matched under the fixed baseline rules; not all 2020 recipients",
  veb_outcomes_read = FALSE, all_weights = 1), file.path(out, "sample_rules.json"), pretty = TRUE, auto_unbox = TRUE)
check("source_unchanged", identical(input_sha, digest::digest(file = input, algo = "sha256")),
  "The source municipality audit checksum is unchanged; this script writes only its new sample directory.")
fwrite(checks, file.path(out, "sample_validation_checks.csv"))
writeLines(capture.output(sessionInfo()), file.path(out, "sessionInfo.txt"))
readme <- c("Muestras comparables VEB/FORTASEG — 26 de octubre de 2026", "",
  "Selección exclusivamente mediante características de 2015; este script no lee resultados VEB.",
  sprintf("Original: %s asignados en 2020 y %s nunca asignados en 2016–2020.", sum(base$treated), sum(1L-base$treated)),
  sprintf("Soporte marginal común: %s asignados y %s controles.", nrow(tr), nrow(co)),
  sprintf("Principal emparejada: %s pares, %s municipios, %s estados.", K, 2L*K, uniqueN(matched$cve_ent)),
  "Reglas: estado exacto, razón de poblaciones de 2015 ≤1.25, sin reemplazo y brechas medias absolutas ≤0.10 SD fijas de soporte en las tres covariables.",
  "Se maximiza el número de pares y luego se minimiza la suma de distancias Mahalanobis al cuadrado. HiGHS corrobora ambos óptimos de lpSolve.",
  "Las SD se fijan antes de emparejar. covariate_balance.csv también entrega SMD con SD recalculada, varianzas, cuantiles y distancia KS; balance de medias no garantiza igualdad de distribuciones.",
  "La muestra marginal se conserva como sensibilidad y no se declara equilibrada.",
  "sample_membership.csv contiene únicamente incluidos y repite un municipio si pertenece a varias muestras. Llave: sample_id+cvegeo. weight=1. pair_id sólo se aplica a matched_state.",
  "municipality_selection_audit.csv conserva todos los municipios del archivo fuente y registra razones de exclusión; eligible_edges.csv conserva todos los pares admisibles.",
  "El emparejamiento cambia la población objetivo: municipios beneficiarios de menor población con comparación factible. No extrapolar a los 258 receptores originales ni al efecto nacional.",
  "Las covariables de 2015 y el balance no eliminan selección por violencia ni verifican tendencias paralelas. La historia de subvenciones y el cambio de captura requieren evaluación separada.",
  "No se modifica el RD ni se elimina a receptores bajo el umbral para construir un diseño sharp.",
  "Reproducción: Rscript Codigo/03_build_panel/83_veb_comparable_samples.R", "",
  "Balance de la muestra principal (brecha = media tratada − media control):",
  capture.output(print(balance[sample_id == "matched_state", .(variable,
    mean_treated, mean_control, mean_difference, smd_fixed_support,
    smd_within_sample_pooled, variance_ratio, ks_distance)])), "",
  "Pares: asignado en 2020 / nunca asignado en 2016–2020; claves municipales entre paréntesis.",
  sprintf("%s | %s | %s (%s) / %s (%s)", pairs$pair_id, pairs$state_name,
    pairs$municipality_treated, pairs$cvegeo_treated, pairs$municipality_control, pairs$cvegeo_control))
writeLines(readme, file.path(out, "README_sample.txt"), useBytes = TRUE)
print(sample_counts)
print(balance[sample_id == "matched_state", .(variable, smd_fixed_support, smd_within_sample_pooled, variance_ratio, ks_distance)])
cat("Comparable samples written to", out, "\n")
