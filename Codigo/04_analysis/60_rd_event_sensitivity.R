source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("data.table", "arrow", "rdrobust", "HonestDiD"))
stopifnot(as.character(utils::packageVersion("HonestDiD")) == "0.2.8")

# Dated, exploratory plan: rd_event_sensitivity_plan_2026_09_09.md.
# Run --stage=events for all covariance oracles, then --stage=sensitivity.
# --outcome=security_log permits a pilot; default is all six outcomes.
argv <- commandArgs(trailingOnly = TRUE)
option <- function(name, default) {
  hit <- argv[startsWith(argv, paste0("--", name, "="))]
  if (!length(hit)) return(default)
  if (length(hit) != 1L) stop("Repeated option: ", name)
  sub(paste0("^--", name, "="), "", hit)
}
stage <- option("stage", "all")
requested_outcome <- option("outcome", "all")
stopifnot(stage %in% c("events", "sensitivity", "all"))
outcome_ids <- c("security_log", "security_pc", "inegi_homicide",
                 "sesnsp_homicide", "total_crime", "narcomenudeo")
stopifnot(requested_outcome %in% c("all", outcome_ids))
event_years <- c(2017L, 2018L, 2019L, 2021L, 2022L, 2023L, 2024L)
l_vec <- c(.5, .5, 0, 0)
oracle_weights <- list(
  short_target = c(0, 0, 0, .5, .5, 0, 0),
  pre_2019_minus_2017 = c(-1, 0, 1, 0, 0, 0, 0),
  mixed_fixed = c(1, -.5, .25, .5, .5, -.25, .125)
)
seed <- 20260909L
set.seed(seed)
prefix <- "models/rd_event_sensitivity_"
input_path <- file.path(model_inputs_dir, "rd_withdrawal_2021_panel.parquet")
joint_path <- file.path(processed_dir, "models", "rd_event_sensitivity_joint.rds")
manifest_path <- file.path(processed_dir, "models", "rd_event_sensitivity_sources.parquet")
write_result <- function(x, suffix) write_tabular(x, paste0(prefix, suffix))
same_numeric <- function(a, b, tol = 1e-7) {
  length(a) == length(b) && all(is.finite(a)) && all(is.finite(b)) &&
    all(abs(a - b) <= tol * pmax(1, abs(a), abs(b)))
}
capture_warnings <- function(expr) {
  seen <- character()
  ans <- withCallingHandlers(expr, warning = function(w) {
    seen <<- c(seen, conditionMessage(w))
  })
  list(value = ans, warnings = paste(unique(seen), collapse = " | "))
}
rd_direct <- function(y, x, state) {
  stopifnot(length(y) == length(x), length(x) == length(state),
            all(is.finite(y)), all(is.finite(x)), !anyNA(state))
  ans <- capture_warnings(rdrobust::rdrobust(
    y = as.numeric(y), x = as.numeric(x), c = 0, p = 1, q = 2,
    h = c(30000, 30000), b = c(45000, 45000), kernel = "triangular",
    vce = "nn", masspoints = "adjust", cluster = as.integer(factor(state))))
  fit <- ans$value
  stopifnot(all(fit$bws[1, ] == 30000), all(fit$bws[2, ] == 45000))
  list(estimate_bc = unname(fit$coef[2, 1]),
       estimate = unname(fit$coef[1, 1]), variance = unname(fit$se[3, 1]^2),
       n_left = unname(fit$N_h[1]), n_right = unname(fit$N_h[2]),
       warnings = ans$warnings)
}

if (stage %in% c("events", "all")) {
  p <- read_model_input("rd_withdrawal_2021_panel.parquet")
  stopifnot(nrow(p) == 2457L * 8L, !anyDuplicated(p[, .(cvegeo, year)]),
            setequal(p$year, 2017:2024))
  fixed <- unique(p[, .(cvegeo, cve_ent, population_fixed, running_2020,
                        receipt_2020, allocation_2020)])
  stopifnot(nrow(fixed) == 2457L, !anyDuplicated(fixed$cvegeo),
            all(fixed$population_fixed > 0),
            all(fixed$running_2020 == fixed$population_fixed - 100000))
  events <- covariance <- supports <- samples <- audits <- joint <- list()
  for (v in outcome_ids) {
    wide <- data.table::dcast(p, cvegeo ~ year, value.var = v)
    wide <- merge(fixed, wide, by = "cvegeo", all = TRUE, sort = TRUE)
    year_cols <- as.character(2017:2024)
    wide[, complete := rowSums(is.finite(as.matrix(.SD))) == 8L, .SDcols = year_cols]
    samples[[v]] <- wide[, .(outcome_id = v, cvegeo, cve_ent,
                            population_fixed, running_2020, complete)]
    z <- wide[complete == TRUE]
    data.table::setorder(z, cvegeo)
    Y <- as.matrix(z[, ..year_cols])
    D <- sweep(Y[, as.character(event_years), drop = FALSE], 1, Y[, "2020"], "-")
    x <- z$running_2020
    state <- z$cve_ent
    fits <- lapply(seq_along(event_years), function(j) rd_direct(D[, j], x, state))
    beta <- vapply(fits, `[[`, numeric(1), "estimate_bc")
    V <- diag(vapply(fits, `[[`, numeric(1), "variance"))
    dimnames(V) <- list(as.character(event_years), as.character(event_years))
    for (j in seq_along(event_years)) {
      f <- fits[[j]]
      events[[length(events) + 1L]] <- data.table::data.table(
        outcome_id = v, year = event_years[j], reference_year = 2020L,
        estimate_bc = f$estimate_bc, estimate = f$estimate, se_robust = sqrt(f$variance),
        variance_rbc = f$variance, n_complete = nrow(z), n_left = f$n_left,
        n_right = f$n_right, warnings = f$warnings,
        inference = "rdrobust_RBC_NN_state_cluster", h = 30000, b = 45000)
      if (j < length(event_years)) for (k in (j + 1L):length(event_years)) {
        combined <- rd_direct(D[, j] + D[, k], x, state)
        V[j, k] <- V[k, j] <- (combined$variance - V[j, j] - V[k, k]) / 2
        if (!same_numeric(combined$estimate_bc, beta[j] + beta[k])) {
          stop("Bias-corrected coefficient failed pairwise linearity: ", v)
        }
      }
    }
    eig <- eigen(V, symmetric = TRUE, only.values = TRUE)$values
    psd_tol <- 1e-10 * max(1, max(abs(eig)))
    psd <- all(is.finite(V)) && max(abs(V - t(V))) == 0 && min(eig) >= -psd_tol
    supports[[v]] <- data.table::data.table(
      outcome_id = v, universe = nrow(wide), n_complete = nrow(z),
      n_left_h = sum(x < 0 & abs(x) < 30000),
      n_right_h = sum(x >= 0 & abs(x) < 30000),
      n_left_b = sum(x < 0 & abs(x) < 45000),
      n_right_b = sum(x >= 0 & abs(x) < 45000),
      clusters_h = data.table::uniqueN(state[abs(x) < 30000]),
      clusters_b = data.table::uniqueN(state[abs(x) < 45000]),
      min_eigenvalue = min(eig), max_eigenvalue = max(eig), psd_tolerance = psd_tol,
      psd_pass = psd, h = 30000, b = 45000, sample_years = "2017:2024")
    ok <- psd
    for (comb in names(oracle_weights)) {
      w <- oracle_weights[[comb]]
      direct <- rd_direct(as.numeric(D %*% w), x, state)
      implied_beta <- sum(w * beta)
      implied_var <- as.numeric(crossprod(w, V %*% w))
      pass_coef <- same_numeric(direct$estimate_bc, implied_beta)
      pass_var <- same_numeric(direct$variance, implied_var)
      audits[[length(audits) + 1L]] <- data.table::data.table(
        outcome_id = v, combination = comb, direct_estimate_bc = direct$estimate_bc,
        implied_estimate_bc = implied_beta, direct_variance_rbc = direct$variance,
        implied_variance_rbc = implied_var, coefficient_pass = pass_coef,
        variance_pass = pass_var, relative_tolerance = 1e-7, warnings = direct$warnings)
      ok <- ok && pass_coef && pass_var
    }
    vv <- data.table::as.data.table(as.table(V))
    data.table::setnames(vv, c("year_row", "year_col", "covariance_rbc"))
    vv[, `:=`(outcome_id = v, year_row = as.integer(as.character(year_row)),
              year_col = as.integer(as.character(year_col)))]
    covariance[[v]] <- vv
    joint[[v]] <- list(outcome_id = v, event_years = event_years, beta = beta,
                      sigma = V, cvegeo = z$cvegeo, x = x, state = state,
                      delta_matrix = D, psd_pass = psd, oracle_pass = ok)
    message("Event covariance: ", v, "; n=", nrow(z), "; PSD=", psd,
            "; all oracles=", ok)
  }
  write_result(data.table::rbindlist(events), "events")
  write_result(data.table::rbindlist(covariance), "covariance")
  write_result(data.table::rbindlist(supports), "support")
  write_result(data.table::rbindlist(samples), "samples")
  write_result(data.table::rbindlist(audits), "covariance_oracles")
  saveRDS(joint, joint_path, version = 3)
  sources <- c(input_path, file.path(root, "Codigo/04_analysis/60_rd_event_sensitivity.R"),
               file.path(root, "Datos/metadata/rd_event_sensitivity_plan_2026_09_09.md"))
  write_result(data.table::data.table(
    path = substring(sources, nchar(root) + 2L),
    md5 = unname(tools::md5sum(sources)), bytes = file.info(sources)$size), "sources")
  if (!all(vapply(joint, `[[`, logical(1), "oracle_pass"))) {
    stop("Covariance audit failed. Outputs retained; HonestDiD was NOT run.")
  }
}

if (stage %in% c("sensitivity", "all")) {
  joint <- readRDS(joint_path)
  manifest <- data.table::as.data.table(arrow::read_parquet(manifest_path))
  stopifnot(all(unname(tools::md5sum(file.path(root, manifest$path))) == manifest$md5),
            all(vapply(joint, `[[`, logical(1), "oracle_pass")))
  selected <- if (requested_outcome == "all") outcome_ids else requested_outcome
  # Partial pilots use the same output schema; full rerun retains validated
  # checkpoints only when every method setting and input signature match.
  signature <- paste(unname(tools::md5sum(c(input_path, joint_path,
    file.path(root, "Codigo/04_analysis/60_rd_event_sensitivity.R")))), collapse = ":")
  checkpoint_dir <- file.path(processed_dir, "models", "rd_event_sensitivity_checkpoints")
  dir.create(checkpoint_dir, recursive = TRUE, showWarnings = FALSE)
  originals <- list()
  for (v in selected) {
    j <- joint[[v]]
    target <- sum(j$beta[4:7] * l_vec)
    target_se <- sqrt(as.numeric(crossprod(l_vec, j$sigma[4:7, 4:7] %*% l_vec)))
    stopifnot(is.finite(target_se), target_se > 0)
    for (family in c("marginal", "bonferroni_six")) {
      alpha <- if (family == "marginal") .05 else .05 / 6
      orig <- data.table::as.data.table(HonestDiD::constructOriginalCS(
        betahat = j$beta, sigma = j$sigma, numPrePeriods = 3, numPostPeriods = 4,
        l_vec = l_vec, alpha = alpha))
      orig[, `:=`(outcome_id = v, family = family, alpha = alpha,
                   target_estimate = target, target_se = target_se,
                   reference_year = 2020L, target_years = "2021:2022",
                   source_signature = signature)]
      originals[[length(originals) + 1L]] <- orig
      for (m in c(0, .5, 1, 2)) {
        ck <- file.path(checkpoint_dir, paste(v, family, paste0("M", m), sep = "_"))
        ck <- paste0(ck, ".rds")
        if (file.exists(ck)) {
          previous <- readRDS(ck)
          if (identical(previous$signature, signature) && previous$result$status == "ok") {
            message("Reusing identical validated checkpoint: ", basename(ck))
            next
          }
        }
        started <- proc.time()[["elapsed"]]
        attempts <- list()
        grid_low <- -20 * target_se
        grid_high <- 20 * target_se
        grid_points <- 1000L
        success <- FALSE
        for (expansion in 0:6) {
          message("HonestDiD: ", v, "; ", family, "; Mbar=", m,
                  "; grid=", grid_points, "; expansion=", expansion)
          seen <- character()
          fit <- tryCatch(withCallingHandlers(
            HonestDiD::computeConditionalCS_DeltaRM(
              betahat = j$beta, sigma = j$sigma, numPrePeriods = 3,
              numPostPeriods = 4, l_vec = l_vec, Mbar = m, alpha = alpha,
              hybrid_flag = "LF", hybrid_kappa = alpha / 10,
              postPeriodMomentsOnly = TRUE, gridPoints = grid_points,
              grid.lb = grid_low, grid.ub = grid_high, seed = seed),
            warning = function(w) seen <<- c(seen, conditionMessage(w))),
            error = function(e) e)
          failed <- inherits(fit, "error")
          if (!failed) {
            fit <- data.table::as.data.table(fit)
            failed <- nrow(fit) != grid_points || anyNA(fit) ||
              !all(is.finite(fit$grid)) || !all(fit$accept %in% c(0, 1))
          }
          edge <- if (failed) NA else any(fit$accept[c(1L, nrow(fit))] == 1)
          attempts[[length(attempts) + 1L]] <- data.table::data.table(
            outcome_id = v, family = family, Mbar = m, alpha = alpha,
            expansion = expansion, grid_low = grid_low, grid_high = grid_high,
            grid_points = grid_points, grid_spacing = (grid_high - grid_low) / (grid_points - 1),
            accepted_points = if (failed) NA_integer_ else sum(fit$accept == 1),
            touches_boundary = edge, status = if (failed) "error" else "computed",
            warnings = paste(unique(seen), collapse = " | "),
            error_message = if (inherits(fit, "error")) conditionMessage(fit) else
              if (failed) "Malformed or nonfinite confidence grid" else NA_character_)
          if (failed) break
          if (!edge) { success <- TRUE; break }
          grid_low <- grid_low * 2
          grid_high <- grid_high * 2
          grid_points <- 2L * (grid_points - 1L) + 1L
        }
        attempt_dt <- data.table::rbindlist(attempts)
        result <- data.table::data.table(
          outcome_id = v, family = family, alpha = alpha, Mbar = m,
          method = "C-LF", Delta = "DeltaRM", num_pre = 3L, num_post = 4L,
          target_estimate = target, target_se = target_se,
          status = if (success) "ok" else if (failed) "error" else "truncated_grid",
          seed = seed, grid_points = attempt_dt$grid_points[nrow(attempt_dt)],
          grid_spacing = attempt_dt$grid_spacing[nrow(attempt_dt)],
          grid_low = attempt_dt$grid_low[nrow(attempt_dt)],
          grid_high = attempt_dt$grid_high[nrow(attempt_dt)],
          expansions = nrow(attempt_dt) - 1L,
          elapsed_seconds = proc.time()[["elapsed"]] - started,
          warnings = paste(unique(attempt_dt$warnings[nzchar(attempt_dt$warnings)]), collapse = " | "),
          source_signature = signature)
        components <- data.table::data.table()
        if (success) {
          fit[, component := data.table::rleid(accept)]
          components <- fit[accept == 1, .(lb = min(grid), ub = max(grid),
                                           accepted_points = .N), by = component]
          spacing <- result$grid_spacing
          result[, `:=`(empty_set = nrow(components) == 0L,
                         components = nrow(components),
                         ci_low = if (nrow(components)) min(components$lb) else NA_real_,
                         ci_high = if (nrow(components)) max(components$ub) else NA_real_,
                         zero_excluded_with_grid_margin = if (!nrow(components)) NA else
                           !any(components$lb - spacing <= 0 & components$ub + spacing >= 0))]
          fit[, `:=`(outcome_id = v, family = family, Mbar = m, alpha = alpha)]
          components[, `:=`(outcome_id = v, family = family, Mbar = m, alpha = alpha)]
        }
        saveRDS(list(signature = signature, result = result, grid = if (success) fit else NULL,
                     components = components, attempts = attempt_dt), ck, version = 3)
        if (!success) stop("HonestDiD failed; checkpoint preserved: ", basename(ck))
        message("Completed ", v, "; ", family, "; Mbar=", m,
                "; seconds=", round(result$elapsed_seconds, 1),
                "; CI=[", signif(result$ci_low, 5), ", ", signif(result$ci_high, 5), "]")
      }
    }
  }
  # Aggregate all compatible completed checkpoints, including an earlier pilot.
  checkpoints <- lapply(list.files(checkpoint_dir, pattern = "\\.rds$", full.names = TRUE), readRDS)
  checkpoints <- Filter(function(x) identical(x$signature, signature), checkpoints)
  write_result(data.table::rbindlist(lapply(checkpoints, `[[`, "result"), fill = TRUE), "confidence_sets")
  write_result(data.table::rbindlist(lapply(checkpoints, `[[`, "grid"), fill = TRUE), "confidence_grid")
  write_result(data.table::rbindlist(lapply(checkpoints, `[[`, "components"), fill = TRUE), "confidence_components")
  write_result(data.table::rbindlist(lapply(checkpoints, `[[`, "attempts"), fill = TRUE), "grid_attempts")
  # Original intervals are deterministic and cheap; publish all six even in pilot mode.
  original_all <- data.table::rbindlist(lapply(outcome_ids, function(v) {
    j <- joint[[v]]
    data.table::rbindlist(lapply(c("marginal", "bonferroni_six"), function(family) {
      alpha <- if (family == "marginal") .05 else .05 / 6
      a <- data.table::as.data.table(HonestDiD::constructOriginalCS(j$beta, j$sigma,
        numPrePeriods = 3, numPostPeriods = 4, l_vec = l_vec, alpha = alpha))
      a[, `:=`(outcome_id = v, family = family, alpha = alpha,
                target_estimate = sum(j$beta[4:7] * l_vec),
                target_se = sqrt(as.numeric(crossprod(l_vec, j$sigma[4:7, 4:7] %*% l_vec))),
                reference_year = 2020L, target_years = "2021:2022", source_signature = signature)]
      a
    }))
  }))
  write_result(original_all, "original_intervals")
  writeLines(capture.output(sessionInfo()), file.path(processed_dir, "models", "rd_event_sensitivity_sessionInfo.txt"))
  message("HonestDiD completed for requested outcomes; see full confidence-set status and grid audit.")
}
