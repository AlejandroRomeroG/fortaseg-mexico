# Restricted wild cluster bootstrap for a joint zero restriction C %*% beta = 0.
#
# X and y must already have the SAME fixed effects projected out. All remaining
# regressors, including nuisance covariates, must stay in X. Projection before
# the bootstrap is exact when the absorbed effects are nested in cluster (here:
# municipality and state-year effects, with state multipliers). It is generally
# not exact to project out cross-cluster nuisance regressors only once.
#
# The statistic is max(abs(t)) over the rows of C. Each bootstrap draw imposes
# ALL the restrictions, re-estimates every column of X, and recomputes the CRV1
# standard errors. It is a joint test, not a set of individual restricted tests.
#
# No generalized inverse, covariance repair, or deletion of invalid draws is
# used. A rank-deficient X or restriction system returns status = "failed".
# P-values use (1 + exceedances) / (B + 1); the raw fraction is also returned.
# The default CRV1 correction is G/(G-1), matching the pilot's fixed convention.
# adj = TRUE additionally multiplies by (N-1)/(N-p), with absorbed FE excluded
# from p. A common correction cancels in the comparison of observed and bootstrap
# t statistics. It is recorded to make reported SEs reproducible.

wooldridge_wild_pretrend <- function(X, y, cluster, C, B = 9999L,
                                    seed = 20261008L, keep_draws = TRUE,
                                    rank_tol = 1e-10, adj = FALSE) {
  result <- list(
    status = "failed", failure_code = NA_character_, failure_message = NA_character_,
    method = "WCR joint max-|t|, Webb six-point multipliers, CRV1",
    null = "C beta = 0", B = B, seed = seed, rank_tol = rank_tol,
    p_value = NA_real_, p_value_raw = NA_real_, max_t = NA_real_,
    finite_draws = 0L, invalid_draws = NA_integer_,
    conditional_on_design = TRUE
  )
  fail <- function(code, message) {
    result$failure_code <- code
    result$failure_message <- message
    result
  }
  if (!is.matrix(X) || !is.numeric(X) || !is.matrix(C) || !is.numeric(C)) {
    return(fail("input_type", "X and C must be numeric matrices."))
  }
  if (!is.numeric(y) || !is.null(dim(y)) || length(y) != nrow(X) || length(cluster) != nrow(X) ||
      ncol(C) != ncol(X) || nrow(C) < 1L || ncol(X) < 1L) {
    return(fail("input_dimensions", "The dimensions of X, y, cluster, and C do not agree."))
  }
  if (any(!is.finite(X)) || any(!is.finite(y)) || any(!is.finite(C)) || anyNA(cluster)) {
    return(fail("input_nonfinite", "Inputs contain missing or non-finite values."))
  }
  if (!is.numeric(B) || length(B) != 1L || !is.finite(B) || B < 1 ||
      B > .Machine$integer.max || B != floor(B) ||
      !is.numeric(seed) || length(seed) != 1L || !is.finite(seed) || seed < 0 ||
      seed > .Machine$integer.max || seed != floor(seed) ||
      !is.numeric(rank_tol) || length(rank_tol) != 1L || !is.finite(rank_tol) || rank_tol <= 0 ||
      length(keep_draws) != 1L || is.na(keep_draws) || !is.logical(keep_draws) ||
      length(adj) != 1L || is.na(adj) || !is.logical(adj)) {
    return(fail("input_options", "B, seed, rank_tol, keep_draws, or adj is invalid."))
  }
  B <- as.integer(B)
  n <- nrow(X)
  p <- ncol(X)
  q <- nrow(C)
  cluster_levels <- sort(unique(as.character(cluster)))
  group <- match(as.character(cluster), cluster_levels)
  G <- length(cluster_levels)
  result$N <- n
  result$p <- p
  result$q <- q
  result$G <- G
  result$cluster_levels <- cluster_levels
  result$cluster_sizes <- as.integer(tabulate(group, nbins = G))
  if (n <= p || G < 2L) {
    return(fail("degrees_of_freedom", "Require N > p and at least two clusters."))
  }

  # Column normalization changes coordinates only; it neither regularizes nor
  # drops regressors. C is transformed consistently, preserving its estimand.
  column_scale <- sqrt(colSums(X^2))
  result$column_scale <- column_scale
  if (any(!is.finite(column_scale)) || any(column_scale == 0)) {
    return(fail("design_rank", "At least one design column is zero or has non-finite norm."))
  }
  Z <- sweep(X, 2L, column_scale, "/")
  Cz <- sweep(C, 2L, column_scale, "/")
  design_rank <- qr(Z, tol = rank_tol, LAPACK = FALSE)$rank
  result$design_rank <- design_rank
  if (design_rank != p) {
    return(fail("design_rank", "The normalized design matrix is rank deficient."))
  }
  ztz <- crossprod(Z)
  result$design_rcond <- rcond(ztz)
  ztz_chol <- tryCatch(chol(ztz), error = function(e) e)
  if (inherits(ztz_chol, "error")) {
    return(fail("design_factorization", conditionMessage(ztz_chol)))
  }
  H <- chol2inv(ztz_chol)
  theta_hat <- as.numeric(H %*% crossprod(Z, y))
  beta_hat <- theta_hat / column_scale
  names(beta_hat) <- colnames(X)
  result$beta_hat <- beta_hat

  # Normalize restriction rows solely for the constrained fit and rank test.
  # Original units are retained for contrasts, SEs, and reported t statistics.
  restriction_scale <- sqrt(rowSums(Cz^2))
  result$restriction_scale <- restriction_scale
  if (any(!is.finite(restriction_scale)) || any(restriction_scale == 0)) {
    return(fail("restriction_rank", "At least one restriction is identically zero."))
  }
  Cn <- sweep(Cz, 1L, restriction_scale, "/")
  restriction_rank <- qr(t(Cn), tol = rank_tol, LAPACK = FALSE)$rank
  result$restriction_rank <- restriction_rank
  if (restriction_rank != q) {
    return(fail("restriction_rank", "Restrictions are linearly dependent; no substitute test was run."))
  }
  HC <- H %*% t(Cn)
  restriction_bread <- Cn %*% HC
  result$restriction_rcond <- rcond(restriction_bread)
  restriction_chol <- tryCatch(chol(restriction_bread), error = function(e) e)
  if (inherits(restriction_chol, "error")) {
    return(fail("restriction_factorization", conditionMessage(restriction_chol)))
  }
  theta_null <- as.numeric(theta_hat - HC %*% chol2inv(restriction_chol) %*%
                            (Cn %*% theta_hat))
  beta_null <- theta_null / column_scale
  names(beta_null) <- colnames(X)
  result$beta_null <- beta_null
  result$null_constraint <- as.numeric(C %*% beta_null)
  constraint_error <- max(abs(Cn %*% theta_null))
  constraint_bound <- 100 * .Machine$double.eps *
    max(1, sqrt(sum(theta_hat^2))) / max(result$restriction_rcond, .Machine$double.eps)
  result$null_constraint_error_scaled <- constraint_error
  result$null_constraint_bound_scaled <- constraint_bound
  if (!is.finite(constraint_error) || constraint_error > constraint_bound) {
    return(fail("restriction_residual", "The constrained fit did not satisfy the zero restrictions numerically."))
  }

  residual_hat <- as.numeric(y - Z %*% theta_hat)
  residual_null <- as.numeric(y - Z %*% theta_null)
  index <- lapply(seq_len(G), function(g) which(group == g))
  crossproducts <- lapply(index, function(ii) crossprod(Z[ii, , drop = FALSE]))
  scores_hat <- vapply(index, function(ii) {
    as.numeric(crossprod(Z[ii, , drop = FALSE], residual_hat[ii]))
  }, numeric(p))
  scores_null <- vapply(index, function(ii) {
    as.numeric(crossprod(Z[ii, , drop = FALSE], residual_null[ii]))
  }, numeric(p))
  # vapply simplifies to a vector when p = 1; restore the documented shape.
  scores_hat <- matrix(scores_hat, nrow = p, ncol = G)
  scores_null <- matrix(scores_null, nrow = p, ncol = G)
  projection <- Cz %*% H
  crv1_factor <- G / (G - 1) * if (adj) (n - 1) / (n - p) else 1
  contrast_hat <- as.numeric(C %*% beta_hat)
  variance_hat <- crv1_factor * rowSums((projection %*% scores_hat)^2)
  se_hat <- sqrt(variance_hat)
  names(contrast_hat) <- names(se_hat) <- rownames(C)
  result$crv1_factor <- crv1_factor
  result$small_sample_adj <- adj
  result$contrast <- contrast_hat
  result$se <- se_hat
  result$C <- C
  if (any(!is.finite(se_hat)) || any(se_hat <= 0)) {
    return(fail("observed_standard_error", "At least one observed contrast has a non-positive or non-finite CRV1 SE."))
  }
  observed_t <- contrast_hat / se_hat
  result$t_observed <- observed_t
  result$max_t <- max(abs(observed_t))

  # Keep this helper from altering its caller's random-number stream.
  old_kind <- RNGkind()
  old_seed_exists <- exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)
  if (old_seed_exists) old_seed <- get(".Random.seed", envir = .GlobalEnv)
  on.exit({
    do.call(RNGkind, as.list(old_kind))
    if (old_seed_exists) {
      assign(".Random.seed", old_seed, envir = .GlobalEnv)
    } else if (exists(".Random.seed", envir = .GlobalEnv, inherits = FALSE)) {
      rm(".Random.seed", envir = .GlobalEnv)
    }
  }, add = TRUE)
  set.seed(seed, kind = "Mersenne-Twister", normal.kind = "Inversion", sample.kind = "Rejection")
  webb_support <- c(-sqrt(1.5), -1, -sqrt(0.5), sqrt(0.5), 1, sqrt(1.5))
  weights <- matrix(webb_support[sample.int(6L, G * B, replace = TRUE)], nrow = G, ncol = B)
  rownames(weights) <- cluster_levels
  delta_theta <- H %*% (scores_null %*% weights)
  variance_boot <- matrix(0, nrow = q, ncol = B)
  for (g in seq_len(G)) {
    contrast_scores <- tcrossprod(as.numeric(projection %*% scores_null[, g]), weights[g, ]) -
      (projection %*% crossproducts[[g]]) %*% delta_theta
    variance_boot <- variance_boot + contrast_scores^2
  }
  se_boot <- sqrt(crv1_factor * variance_boot)
  contrast_boot <- Cz %*% delta_theta
  t_boot <- contrast_boot / se_boot
  valid <- colSums(!is.finite(t_boot) | !is.finite(se_boot) | se_boot <= 0) == 0L
  result$finite_draws <- sum(valid)
  result$invalid_draws <- sum(!valid)
  result$webb_support <- webb_support
  result$rng_kind <- c("Mersenne-Twister", "Inversion", "Rejection")
  result$invalid_draw_indices <- which(!valid)
  if (keep_draws) {
    result$weights <- weights
    result$t_boot <- t_boot
    result$se_boot <- se_boot
    result$contrast_boot <- contrast_boot
  }
  if (!all(valid)) {
    return(fail("bootstrap_standard_error", "At least one bootstrap draw is invalid; no draws were discarded and no p-value was computed."))
  }
  max_t_boot <- apply(abs(t_boot), 2L, max)
  exceedances <- sum(max_t_boot >= result$max_t)
  result$status <- "ok"
  result$failure_code <- NA_character_
  result$failure_message <- NA_character_
  result$exceedances <- exceedances
  result$p_value <- (1 + exceedances) / (B + 1)
  result$p_value_raw <- exceedances / B
  result$mc_se_raw <- sqrt(result$p_value_raw * (1 - result$p_value_raw) / B)
  result$max_t_boot <- if (keep_draws) max_t_boot else NULL
  result
}
