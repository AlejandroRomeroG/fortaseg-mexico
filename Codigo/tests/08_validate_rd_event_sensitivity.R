source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("data.table", "arrow", "rdrobust", "HonestDiD"))

# Independent test: never source estimator 60. Rebuild differences from the
# source panel, use plus/minus polarization, and call the public HonestDiD
# wrapper rather than estimator 60's grid-level interface.
read_output <- function(suffix) data.table::as.data.table(arrow::read_parquet(
  file.path(processed_dir, "models", paste0("rd_event_sensitivity_", suffix, ".parquet"))))
numeric_equal <- function(a, b, tol = 1e-7) {
  if (length(a) != length(b) || !identical(is.na(a), is.na(b))) return(FALSE)
  use <- !is.na(a)
  all(is.finite(a[use])) && all(is.finite(b[use])) &&
    all(abs(a[use] - b[use]) <= tol * pmax(1, abs(a[use]), abs(b[use])))
}
checks <- data.table::data.table(check = character(), passed = logical(), detail = character())
record <- function(check, condition, detail) {
  checks <<- data.table::rbindlist(list(checks, data.table::data.table(
    check = check, passed = isTRUE(condition), detail = detail)))
}
rd_oracle <- function(y, x, state) {
  f <- rdrobust::rdrobust(y = as.numeric(y), x = as.numeric(x), c = 0,
    p = 1, q = 2, h = c(30000, 30000), b = c(45000, 45000),
    vce = "nn", kernel = "triangular", masspoints = "adjust",
    cluster = as.integer(factor(state)))
  c(beta = f$coef[2, 1], variance = f$se[3, 1]^2)
}
p <- read_model_input("rd_withdrawal_2021_panel.parquet")
e <- read_output("events")
vc <- read_output("covariance")
su <- read_output("support")
sa <- read_output("samples")
audit <- read_output("covariance_oracles")
cs <- read_output("confidence_sets")
grid <- read_output("confidence_grid")
components <- read_output("confidence_components")
attempts <- read_output("grid_attempts")
original <- read_output("original_intervals")
manifest <- read_output("sources")
joint <- readRDS(file.path(processed_dir, "models", "rd_event_sensitivity_joint.rds"))
ids <- c("security_log", "security_pc", "inegi_homicide", "sesnsp_homicide",
         "total_crime", "narcomenudeo")
years <- c(2017L, 2018L, 2019L, 2021L, 2022L, 2023L, 2024L)
all_years <- as.character(2017:2024)
alpha_expected <- c(marginal = .05, bonferroni_six = .05 / 6)

record("input_and_event_schema", nrow(p) == 2457L * 8L &&
  !anyDuplicated(p[, .(cvegeo, year)]) && nrow(e) == 42L &&
  !anyDuplicated(e[, .(outcome_id, year)]) && setequal(e$outcome_id, ids) &&
  setequal(e$year, years) && all(e$reference_year == 2020L),
  "Six outcomes, eight source years, seven differences relative to 2020.")
record("covariance_and_sample_keys", nrow(vc) == 294L &&
  !anyDuplicated(vc[, .(outcome_id, year_row, year_col)]) && nrow(sa) == 2457L * 6L &&
  !anyDuplicated(sa[, .(outcome_id, cvegeo)]) && !anyNA(sa$complete),
  "Full 7x7 covariance for each outcome and explicit selection from the universe.")
record("all_planned_confidence_sets_present", nrow(cs) == 48L &&
  !anyDuplicated(cs[, .(outcome_id, family, Mbar)]) && setequal(cs$outcome_id, ids) &&
  setequal(cs$Mbar, c(0, .5, 1, 2)) && setequal(cs$family, names(alpha_expected)) &&
  all(cs$status == "ok") && all(cs$method == "C-LF") && all(cs$Delta == "DeltaRM") &&
  all(cs$num_pre == 3L & cs$num_post == 4L & cs$seed == 20260909L) &&
  numeric_equal(cs$alpha, unname(alpha_expected[cs$family])),
  "6 outcomes x 2 confidence levels x 4 relative-magnitude bounds; no omitted failures.")
record("original_intervals_complete", nrow(original) == 12L &&
  !anyDuplicated(original[, .(outcome_id, family)]) && all(original$method == "Original") &&
  all(original$reference_year == 2020L & original$target_years == "2021:2022") &&
  numeric_equal(original$alpha, unname(alpha_expected[original$family])),
  "Target is mean 2021:2022 minus 2020, explicitly distinct from main baseline 2019:2020.")
record("documented_sources_unchanged", nrow(manifest) == 3L &&
  !anyDuplicated(manifest$path) &&
  all(unname(tools::md5sum(file.path(root, manifest$path))) == manifest$md5) &&
  all(file.info(file.path(root, manifest$path))$size == manifest$bytes),
  "Panel, estimator and pre-estimation plan match recorded MD5 and bytes.")
signature <- paste(unname(tools::md5sum(c(
  file.path(model_inputs_dir, "rd_withdrawal_2021_panel.parquet"),
  file.path(processed_dir, "models", "rd_event_sensitivity_joint.rds"),
  file.path(root, "Codigo/04_analysis/60_rd_event_sensitivity.R")))), collapse = ":")
record("confidence_sets_use_current_joint_source", all(cs$source_signature == signature) &&
  all(original$source_signature == signature), "No pilot checkpoint from a different panel or covariance.")

for (v in ids) {
  # Construct the selection independently through a wide matrix and complete.cases.
  w <- data.table::dcast(p, cvegeo ~ year, value.var = v)
  val <- as.matrix(w[, ..all_years])
  good <- rowSums(!is.finite(val)) == 0L
  ref <- unique(p[, .(cvegeo, cve_ent, running_2020, population_fixed)])
  a <- merge(w[good], ref, by = "cvegeo", sort = TRUE)
  Y <- as.matrix(a[, ..all_years])
  D <- Y[, as.character(years), drop = FALSE] - Y[, "2020"]
  sx <- sa[outcome_id == v][order(cvegeo)]
  record(paste0(v, "_balanced_sample_and_fixed_denominator"),
    identical(w$cvegeo[good], sx[complete == TRUE, cvegeo]) &&
    identical(a$cvegeo, joint[[v]]$cvegeo) &&
    numeric_equal(as.numeric(D), as.numeric(joint[[v]]$delta_matrix)) &&
    numeric_equal(a$running_2020, a$population_fixed - 100000) &&
    numeric_equal(a$running_2020, joint[[v]]$x) &&
    identical(a$cve_ent, joint[[v]]$state),
    paste("Complete municipalities", nrow(a), "; source values, score and ordering reconstructed."))
  ev <- e[outcome_id == v][order(year)]
  direct <- vapply(seq_along(years), function(k)
    rd_oracle(D[, k], a$running_2020, a$cve_ent), numeric(2))
  cov_rows <- vc[outcome_id == v]
  cov_wide <- data.table::dcast(cov_rows, year_row ~ year_col, value.var = "covariance_rbc")
  S <- as.matrix(cov_wide[, as.character(years), with = FALSE])
  record(paste0(v, "_direct_rd_events"), numeric_equal(ev$estimate_bc, direct[1, ]) &&
    numeric_equal(ev$variance_rbc, direct[2, ]) && numeric_equal(diag(S), direct[2, ]) &&
    numeric_equal(as.numeric(S), as.numeric(joint[[v]]$sigma)) &&
    all(ev$h == 30000 & ev$b == 45000), "Seven independent rdrobust RBC coefficients and variances.")
  S_alt <- diag(direct[2, ])
  for (i in 1:6) for (j in (i + 1L):7) {
    plus <- rd_oracle(D[, i] + D[, j], a$running_2020, a$cve_ent)
    minus <- rd_oracle(D[, i] - D[, j], a$running_2020, a$cve_ent)
    S_alt[i, j] <- S_alt[j, i] <- (plus[["variance"]] - minus[["variance"]]) / 4
  }
  eig <- eigen(S, symmetric = TRUE, only.values = TRUE)$values
  bound <- 1e-10 * max(1, max(abs(eig)))
  record(paste0(v, "_independent_covariance_psd_and_polarization"),
    numeric_equal(as.numeric(S), as.numeric(S_alt)) &&
    max(abs(S - t(S))) == 0 && min(eig) >= -bound &&
    numeric_equal(min(eig), su[outcome_id == v, min_eigenvalue]) &&
    all(audit[outcome_id == v, coefficient_pass & variance_pass]) &&
    joint[[v]]$oracle_pass && joint[[v]]$psd_pass,
    paste("Plus/minus polarization, minimum eigenvalue", signif(min(eig), 6), "; no repair."))
  target_w <- c(0, 0, 0, .5, .5, 0, 0)
  target_rd <- rd_oracle(as.numeric(D %*% target_w), a$running_2020, a$cve_ent)
  oi <- original[outcome_id == v]
  crit <- qnorm(1 - oi$alpha / 2)
  record(paste0(v, "_target_original_and_bonferroni"),
    numeric_equal(oi$target_estimate, rep(target_rd[["beta"]], 2)) &&
    numeric_equal(oi$target_se, rep(sqrt(target_rd[["variance"]]), 2)) &&
    numeric_equal(as.numeric(oi$lb), oi$target_estimate - crit * oi$target_se) &&
    numeric_equal(as.numeric(oi$ub), oi$target_estimate + crit * oi$target_se),
    "Direct RD on the individual target versus analytic normal intervals at both alpha levels.")
  sup <- su[outcome_id == v]
  record(paste0(v, "_effective_support"), sup$n_complete == nrow(a) &&
    sup$n_left_h == sum(a$running_2020 < 0 & abs(a$running_2020) < 30000) &&
    sup$n_right_h == sum(a$running_2020 >= 0 & abs(a$running_2020) < 30000) &&
    sup$clusters_h == data.table::uniqueN(a$cve_ent[abs(a$running_2020) < 30000]) &&
    sup$clusters_b == data.table::uniqueN(a$cve_ent[abs(a$running_2020) < 45000]) &&
    all(ev$n_complete == sup$n_complete & ev$n_left == sup$n_left_h & ev$n_right == sup$n_right_h),
    paste("Clusters in h/b:", sup$clusters_h, sup$clusters_b))
  # One nonzero Mbar / stricter family per outcome: public wrapper oracle.
  selected <- cs[outcome_id == v & family == "bonferroni_six" & Mbar == 1]
  wrapper <- HonestDiD::createSensitivityResults_relativeMagnitudes(
    betahat = direct[1, ], sigma = S_alt, numPrePeriods = 3, numPostPeriods = 4,
    Mbarvec = 1, l_vec = c(.5, .5, 0, 0), method = "C-LF", alpha = .05 / 6,
    gridPoints = selected$grid_points, grid.lb = selected$grid_low,
    grid.ub = selected$grid_high, seed = 20260909L)
  record(paste0(v, "_HonestDiD_public_wrapper_oracle"),
    numeric_equal(as.numeric(wrapper$lb), selected$ci_low) &&
    numeric_equal(as.numeric(wrapper$ub), selected$ci_high) &&
    identical(wrapper$method, "C-LF") && identical(wrapper$Delta, "DeltaRM"),
    "Direct wrapper at Mbar=1, alpha=.05/6, same documented grid; covariance independently reconstructed.")
}

grid_checks <- list()
for (i in seq_len(nrow(cs))) {
  row <- cs[i]
  gg <- grid[outcome_id == row$outcome_id & family == row$family & Mbar == row$Mbar][order(grid)]
  aa <- attempts[outcome_id == row$outcome_id & family == row$family & Mbar == row$Mbar][order(expansion)]
  cc <- components[outcome_id == row$outcome_id & family == row$family & Mbar == row$Mbar]
  accept <- gg$accept == 1
  runs <- rle(accept)
  n_comp <- sum(runs$values)
  endpoints <- if (any(accept)) range(gg$grid[accept]) else c(NA_real_, NA_real_)
  margin_exclusion <- if (!nrow(cc)) NA else
    !any(cc$lb - row$grid_spacing <= 0 & cc$ub + row$grid_spacing >= 0)
  grid_checks[[i]] <- data.table::data.table(
    grid_valid = nrow(gg) == row$grid_points && !anyNA(gg) &&
      all(gg$accept %in% c(0, 1)) && !any(accept[c(1, length(accept))]) &&
      numeric_equal(range(gg$grid), c(row$grid_low, row$grid_high)) &&
      numeric_equal(diff(gg$grid), rep(row$grid_spacing, nrow(gg) - 1L)),
    limits_valid = numeric_equal(endpoints, c(row$ci_low, row$ci_high)) &&
      row$components == n_comp && row$empty_set == !any(accept) &&
      identical(row$zero_excluded_with_grid_margin, margin_exclusion),
    expansion_valid = nrow(aa) == row$expansions + 1L && aa$grid_points[1] == 1000L &&
      numeric_equal(aa$grid_low[1], -20 * row$target_se) &&
      numeric_equal(aa$grid_high[1], 20 * row$target_se) &&
      numeric_equal(aa$grid_spacing, rep(aa$grid_spacing[1], nrow(aa))) &&
      all(aa$status == "computed") && !tail(aa$touches_boundary, 1) &&
      (nrow(aa) == 1L || all(head(aa$touches_boundary, -1)))
  )
}
gc <- data.table::rbindlist(grid_checks)
record("all_confidence_grids_valid_and_interior", all(gc$grid_valid),
       "Every accepted grid is finite, ordered, complete and excludes the numerical search endpoints.")
record("confidence_sets_and_components_match_saved_grid", all(gc$limits_valid),
       "Intervals are grid envelopes; empty/disconnected sets and one-grid-step zero margin verified.")
record("default_grid_or_documented_expansion", all(gc$expansion_valid),
       "Initial 1000 points at ±20SE; any doubling preserves grid resolution and records accepted boundaries.")
record("no_silent_covariance_failure", nrow(audit) == 18L &&
  all(audit$coefficient_pass & audit$variance_pass) && all(su$psd_pass) &&
  !anyNA(cs$status) && all(cs$status == "ok"),
  "All prespecified covariance oracles and all 48 sensitivity fits are accounted for.")

write_tabular(checks, "diagnostics/rd_event_sensitivity_validation_checks")
print(checks)
if (any(!checks$passed)) stop(sum(!checks$passed), " event-sensitivity validation checks failed.")
message("PASS: ", nrow(checks), "/", nrow(checks), " independent event-sensitivity checks.")
