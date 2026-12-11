# Synthetic-only validation. No research outcomes or model outputs are read.
source(file.path("Codigo", "utils", "wooldridge_wild_pretrend.R"), encoding = "UTF-8")

checks <- list()
check <- function(name, ok, detail = "") {
  checks[[length(checks) + 1L]] <<- data.frame(
    check = name, passed = isTRUE(ok), detail = as.character(detail)
  )
  if (!isTRUE(ok)) stop("FAILED: ", name, " / ", detail, call. = FALSE)
}
near <- function(x, y, tol = 2e-8) {
  identical(dim(x), dim(y)) && length(x) == length(y) &&
    all(is.finite(x)) && all(is.finite(y)) &&
    max(abs(x - y)) <= tol * max(1, abs(x), abs(y))
}

# Independent oracle: impose constraints via an orthonormal null-space basis,
# fit lm.fit in observation space, and reconstruct each bootstrap outcome and
# every cluster covariance. No fast score or constrained-beta formula is used.
brute_wcr <- function(X, y, cluster, C, weights, crv1_factor = NULL) {
  n <- nrow(X)
  p <- ncol(X)
  q <- nrow(C)
  G <- length(unique(cluster))
  B <- ncol(weights)
  groups <- lapply(rownames(weights), function(g) which(as.character(cluster) == g))
  basis <- qr.Q(qr(t(C)), complete = TRUE)
  null_space <- if (q < p) basis[, seq.int(q + 1L, p), drop = FALSE] else matrix(0, p, 0)
  beta0 <- if (q < p) {
    as.numeric(null_space %*% stats::lm.fit(X %*% null_space, y)$coefficients)
  } else rep(0, p)
  u0 <- as.numeric(y - X %*% beta0)
  H <- solve(crossprod(X))
  correction <- if (is.null(crv1_factor)) G / (G - 1) else crv1_factor
  one_fit <- function(response) {
    fit <- stats::lm.fit(X, response)
    meat <- matrix(0, p, p)
    for (ii in groups) {
      score <- crossprod(X[ii, , drop = FALSE], fit$residuals[ii])
      meat <- meat + tcrossprod(score)
    }
    V <- correction * H %*% meat %*% H
    se <- sqrt(diag(C %*% V %*% t(C)))
    estimate <- as.numeric(C %*% fit$coefficients)
    list(beta = fit$coefficients, se = se, contrast = estimate, t = estimate / se)
  }
  observed <- one_fit(y)
  t_boot <- se_boot <- contrast_boot <- matrix(NA_real_, q, B)
  group_id <- match(as.character(cluster), rownames(weights))
  for (b in seq_len(B)) {
    yb <- as.numeric(X %*% beta0) + u0 * weights[group_id, b]
    fit <- one_fit(yb)
    t_boot[, b] <- fit$t
    se_boot[, b] <- fit$se
    contrast_boot[, b] <- fit$contrast
  }
  max_t <- max(abs(observed$t))
  max_t_boot <- apply(abs(t_boot), 2L, max)
  list(beta0 = beta0, observed = observed, t_boot = t_boot, se_boot = se_boot,
       contrast_boot = contrast_boot, max_t_boot = max_t_boot,
       p_value = (1 + sum(max_t_boot >= max_t)) / (B + 1))
}

set.seed(202610081L)
sizes <- c(7L, 11L, 15L, 19L, 26L, 31L, 38L, 47L, 61L)
cluster <- rep(sprintf("s%02d", seq_along(sizes)), sizes)
n <- length(cluster)
X <- cbind(intercept = 1, matrix(rnorm(n * 6), nrow = n))
colnames(X) <- c("intercept", paste0("x", 1:6))
y <- as.numeric(X %*% c(0.2, 0.15, -0.05, 0.3, 0.4, -0.2, 0.1)) +
  rep(rnorm(length(sizes)), sizes) + rnorm(n, sd = seq(0.5, 2, length.out = n))
C <- rbind(c(0, 1, 0.3, 0, 0, 0, 0), c(0, 0, 0, 1, -0.2, 0, 0),
           c(0, 0, 0, 0, 0, 0.4, 1))
rownames(C) <- c("pre_1", "pre_2", "pre_3")
colnames(C) <- colnames(X)
B <- 399L
seed <- 202610082L
old_rng <- .Random.seed
fast <- wooldridge_wild_pretrend(X, y, cluster, C, B = B, seed = seed)
check("fast_status", fast$status == "ok", fast$failure_message)
check("caller_rng_preserved", identical(.Random.seed, old_rng))
check("unbalanced_clusters_preserved", identical(fast$cluster_sizes, sizes))
check("all_draws_finite", fast$finite_draws == B && fast$invalid_draws == 0L)
oracle <- brute_wcr(X, y, cluster, C, fast$weights)
check("null_beta_vs_nullspace_OLS", near(as.numeric(fast$beta_null), oracle$beta0))
check("observed_beta_vs_lm", near(as.numeric(fast$beta_hat), as.numeric(oracle$observed$beta)))
check("observed_contrasts_vs_lm", near(as.numeric(fast$contrast), oracle$observed$contrast))
check("observed_SE_vs_full_CRV1", near(as.numeric(fast$se), oracle$observed$se))
check("all_bootstrap_SE_vs_bruteforce", near(fast$se_boot, oracle$se_boot))
check("all_bootstrap_contrasts_vs_bruteforce", near(fast$contrast_boot, oracle$contrast_boot))
check("all_bootstrap_t_vs_bruteforce", near(fast$t_boot, oracle$t_boot))
check("max_t_draws_vs_bruteforce", near(fast$max_t_boot, oracle$max_t_boot))
check("joint_p_vs_bruteforce", identical(fast$p_value, oracle$p_value))
check("p_MC_formula", fast$p_value == (1 + fast$exceedances) / (B + 1))
check("p_raw_formula", fast$p_value_raw == fast$exceedances / B)
check("Webb_support", all(fast$weights %in% fast$webb_support) &&
        abs(mean(fast$webb_support)) < 1e-15 && abs(mean(fast$webb_support^2) - 1) < 1e-15)

again <- wooldridge_wild_pretrend(X, y, cluster, C, B = B, seed = seed)
check("same_seed_exact_reproduction", identical(fast, again))
column_scaling <- c(0.01, 20, 1e4, 0.3, 4, 2, 0.05)
scaled <- wooldridge_wild_pretrend(sweep(X, 2L, column_scaling, "*"), y, cluster,
                                  sweep(C, 2L, column_scaling, "*"), B = B, seed = seed)
check("column_rescaling_preserves_status", scaled$status == "ok")
check("column_rescaling_preserves_t", near(fast$t_boot, scaled$t_boot))
check("column_rescaling_preserves_p", identical(fast$p_value, scaled$p_value))
row_scaling <- c(-5, 0.02, 13)
rescaled_C <- wooldridge_wild_pretrend(X, y, cluster, sweep(C, 1L, row_scaling, "*"),
                                      B = B, seed = seed)
check("constraint_rescaling_preserves_max_t", near(fast$max_t_boot, rescaled_C$max_t_boot))
check("constraint_rescaling_preserves_p", identical(fast$p_value, rescaled_C$p_value))
lean <- wooldridge_wild_pretrend(X, y, cluster, C, B = B, seed = seed, keep_draws = FALSE)
check("keep_draws_false_preserves_p", identical(fast$p_value, lean$p_value))
check("keep_draws_false_omits_draws", is.null(lean$weights) && is.null(lean$t_boot))
adjusted <- wooldridge_wild_pretrend(X, y, cluster, C, B = B, seed = seed, adj = TRUE)
check("small_sample_adj_preserves_p", identical(fast$p_value, adjusted$p_value))
check("small_sample_adj_expected_SE", near(as.numeric(adjusted$se),
      as.numeric(fast$se) * sqrt((nrow(X) - 1) / (nrow(X) - ncol(X)))))

one_X <- matrix(X[, 2], ncol = 1)
one_C <- matrix(1, 1, 1)
one <- wooldridge_wild_pretrend(one_X, y, cluster, one_C, B = B, seed = seed)
one_oracle <- brute_wcr(one_X, y, cluster, one_C, one$weights)
check("p1_q1_status", one$status == "ok")
check("p1_q1_t_vs_bruteforce", near(one$t_boot, one_oracle$t_boot))
check("p1_q1_p_vs_bruteforce", identical(one$p_value, one_oracle$p_value))

bad_C <- wooldridge_wild_pretrend(X, y, cluster, rbind(C, C[1, ]), B = B, seed = seed)
check("redundant_restrictions_fail", bad_C$status == "failed" &&
        bad_C$failure_code == "restriction_rank" && is.na(bad_C$p_value))
bad_X <- wooldridge_wild_pretrend(cbind(X, X[, 2]), y, cluster, cbind(C, 0), B = B, seed = seed)
check("redundant_design_fails", bad_X$status == "failed" &&
        bad_X$failure_code == "design_rank" && is.na(bad_X$p_value))
zero_C <- wooldridge_wild_pretrend(X, y, cluster, matrix(0, 1, ncol(X)), B = B, seed = seed)
check("zero_restriction_fails", zero_C$status == "failed" && is.na(zero_C$p_value))
missing_y <- y
missing_y[1] <- NA_real_
missing <- wooldridge_wild_pretrend(X, missing_y, cluster, C, B = B, seed = seed)
check("missing_input_fails", missing$status == "failed" && missing$failure_code == "input_nonfinite")
large_B <- wooldridge_wild_pretrend(X, y, cluster, C, B = 2147483648, seed = seed)
check("integer_overflow_B_fails", large_B$status == "failed" && large_B$failure_code == "input_options")
large_seed <- wooldridge_wild_pretrend(X, y, cluster, C, B = B, seed = 2147483648)
check("integer_overflow_seed_fails", large_seed$status == "failed" && large_seed$failure_code == "input_options")
matrix_y <- wooldridge_wild_pretrend(X, matrix(y, nrow = 1), cluster, C, B = B, seed = seed)
check("nonvector_y_fails", matrix_y$status == "failed" && matrix_y$failure_code == "input_dimensions")

# 24 valid restrictions are permitted even with fewer than 25 clusters: max-t
# uses individual variances and does not invert the singular joint CRVE.
X24 <- cbind(1, matrix(rnorm(n * 24), nrow = n))
C24 <- cbind(0, diag(24))
y24 <- rnorm(n) + rep(rnorm(length(sizes)), sizes)
joint24 <- wooldridge_wild_pretrend(X24, y24, cluster, C24, B = 199L, seed = seed)
check("q24_full_rank_status", joint24$status == "ok" && joint24$restriction_rank == 24L)
oracle24 <- brute_wcr(X24, y24, cluster, C24, joint24$weights)
check("q24_all_draws_vs_bruteforce", near(joint24$t_boot, oracle24$t_boot))
check("q24_joint_p_vs_bruteforce", identical(joint24$p_value, oracle24$p_value))

# Nested municipality and state-year effects: compare the residualized helper
# with a full dummy regression, including refitting every nuisance FE per draw.
units_by_state <- c(3L, 4L, 5L, 7L, 8L, 10L)
unit_state <- rep(seq_along(units_by_state), units_by_state)
T <- 4L
unit <- rep(seq_along(unit_state), each = T)
state <- rep(unit_state, each = T)
year <- rep(seq_len(T), length(unit_state))
n_fe <- length(unit)
F0 <- stats::model.matrix(~0 + factor(unit) + factor(state):factor(year))
qrF <- qr(F0)
F <- F0[, qrF$pivot[seq_len(qrF$rank)], drop = FALSE]
QF <- qr.Q(qr(F))
XF <- matrix(rnorm(n_fe * 5), nrow = n_fe)
yF <- as.numeric(XF %*% c(0.3, 0.5, -0.2, 0.4, -0.1)) +
  as.numeric(F %*% rnorm(ncol(F))) + rnorm(n_fe)
Xdm <- XF - QF %*% crossprod(QF, XF)
ydm <- as.numeric(yF - QF %*% crossprod(QF, yF))
CF <- rbind(c(1, 0.2, 0, 0, 0), c(0, 0, 1, 0.3, 0), c(0, 0, 0, 0, 1))
fe_fast <- wooldridge_wild_pretrend(Xdm, ydm, state, CF, B = 199L, seed = seed)
check("nested_FE_status", fe_fast$status == "ok")
Xfull <- cbind(F, XF)
Cfull <- cbind(matrix(0, nrow(CF), ncol(F)), CF)
fe_oracle <- brute_wcr(Xfull, yF, state, Cfull, fe_fast$weights,
                       crv1_factor = fe_fast$crv1_factor)
check("nested_FE_observed_contrast_vs_full_dummies", near(as.numeric(fe_fast$contrast), fe_oracle$observed$contrast))
check("nested_FE_observed_SE_vs_full_dummies", near(as.numeric(fe_fast$se), fe_oracle$observed$se))
check("nested_FE_all_bootstrap_t_vs_full_dummies", near(fe_fast$t_boot, fe_oracle$t_boot))
check("nested_FE_joint_p_vs_full_dummies", identical(fe_fast$p_value, fe_oracle$p_value))

out_dir <- file.path("tmp", "wooldridge_wild_pretrend_test_2026_10_08")
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)
check_table <- do.call(rbind, checks)
utils::write.csv(check_table, file.path(out_dir, "checks.csv"), row.names = FALSE)
saveRDS(list(base = fast, base_oracle = oracle, q24 = joint24, q24_oracle = oracle24,
             nested_FE = fe_fast, nested_FE_oracle = fe_oracle), file.path(out_dir, "synthetic_oracles.rds"))
manifest <- data.frame(
  file = c("Codigo/utils/wooldridge_wild_pretrend.R", "Codigo/tests/10_validate_wooldridge_wild_pretrend.R"),
  stringsAsFactors = FALSE
)
manifest$md5 <- unname(tools::md5sum(manifest$file))
utils::write.csv(manifest, file.path(out_dir, "source_manifest.csv"), row.names = FALSE)
writeLines(capture.output(sessionInfo()), file.path(out_dir, "session_info.txt"))
print(check_table, row.names = FALSE)
cat("\nSynthetic validation:", sum(check_table$passed), "/", nrow(check_table), "passed.\n")
