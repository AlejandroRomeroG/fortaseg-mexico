# En panel balanceado, con pesos municipales fijos y regresores invariantes
# interactuados con el periodo, la pendiente post-pre se obtiene por WLS
# sobre los cambios municipales. En el modelo saturado por año de 69 y 72,
# la misma linealidad vale para cualquier contraste de medias anuales.
cem_withdrawal_estimates <- function(panel, wooldridge = FALSE,
                                     pre_years = 2017:2020, post_years = 2021:2024,
                                     placebo_early = 2017:2018, placebo_late = 2019:2020) {
  windows <- list(pre_years, post_years, placebo_early, placebo_late)
  stopifnot(all(vapply(windows, function(y) {
    length(y) > 0L && is.numeric(y) && all(is.finite(y)) && !anyDuplicated(y)
  }, logical(1))), !length(intersect(pre_years, post_years)),
  max(pre_years) < min(post_years), max(placebo_early) < min(placebo_late),
  all(c(placebo_early, placebo_late) %in% pre_years))
  years <- c(pre_years, post_years)
  covariates <- if (wooldridge) c("logpop", "marg", "logrev") else character()
  attributes <- c("cve_ent", "treated", "dose", "weight", covariates)
  required <- c("cvegeo", "year", "outcome", attributes)
  stopifnot(all(required %in% names(panel)))
  p <- data.table::as.data.table(panel)[year %in% years, ..required]
  if (anyNA(p) || anyDuplicated(p, by = c("cvegeo", "year")) ||
      !all(p$treated %in% 0:1) || any(p$weight <= 0) ||
      !all(p$treated == as.integer(p$dose > 0)) || any(p$dose < 0) ||
      !all(vapply(p[, c("weight", "outcome", "dose", covariates), with = FALSE],
                  function(x) all(is.finite(x)), logical(1)))) {
    stop("Invalid or incomplete record in CEM estimation input.")
  }
  ids <- unique(p[, c("cvegeo", attributes), with = FALSE])
  if (anyDuplicated(ids$cvegeo) || nrow(p) != nrow(ids) * length(years)) {
    stop("CEM estimation requires a balanced panel with fixed municipal attributes and weights.")
  }
  changes <- if (nrow(p)) p[, .(
    post_pre = mean(outcome[year %in% post_years]) - mean(outcome[year %in% pre_years]),
    placebo_pre = mean(outcome[year %in% placebo_late]) - mean(outcome[year %in% placebo_early])
  ), by = cvegeo] else data.table::data.table(cvegeo = p$cvegeo, post_pre = numeric(), placebo_pre = numeric())
  units <- changes[ids, on = "cvegeo"]
  models <- c("att_change", "fe_binary", "fe_dose", if (wooldridge) "heterogeneous_slopes")
  rows <- lapply(models, function(model) cem_withdrawal_fit(units, model, covariates))
  data.table::rbindlist(rows)
}

cem_withdrawal_fit <- function(units, model_id, covariates) {
  t <- units$treated == 1L
  w <- units$weight
  n <- nrow(units)
  states <- data.table::uniqueN(units$cve_ent)
  result <- data.table::data.table(
    model = model_id, contrast = c("post_pre", "placebo_pre"),
    estimate = NA_real_, std_error = NA_real_, conf_low = NA_real_, conf_high = NA_real_,
    p_value = NA_real_, state_cluster_se = NA_real_, state_cluster_ci_low = NA_real_,
    state_cluster_ci_high = NA_real_, state_cluster_p = NA_real_,
    n_municipalities = n, n_treated = sum(t), n_controls = sum(!t), n_estados = states,
    residual_df = NA_integer_, informative_states = NA_integer_,
    status = "not_estimable", detail = "", state_inference_status = "not_estimable"
  )
  if (!any(t) || !any(!t)) return(result[, detail := "Missing treated or comparison group."][])

  treated_mean <- function(v) stats::weighted.mean(v[t], w[t])
  if (model_id == "heterogeneous_slopes") {
    z <- as.matrix(units[, ..covariates])
    scales <- apply(z, 2, stats::sd)
    if (any(!is.finite(scales) | scales == 0)) {
      return(result[, detail := "Constant or unidentified moderator scale."][])
    }
    z <- sweep(sweep(z, 2, apply(z, 2, treated_mean), "-"), 2, scales, "/")
    intensity <- t * (units$dose - treated_mean(units$dose))
    effects <- cbind(treated = as.numeric(t), intensity, z * t, z * intensity)
    x <- cbind(effects, z)
    # Las medias de productos dosis × covariable se calculan en receptores.
    target <- c(apply(effects, 2, treated_mean), rep(0, ncol(z)))
  } else {
    x <- cbind(exposure = if (model_id == "fe_dose") units$dose else as.numeric(t))
    target <- 1
  }
  y <- as.matrix(units[, .(post_pre, placebo_pre)])
  fe <- if (model_id == "att_change") rep.int(1L, n) else
    match(units$cve_ent, unique(units$cve_ent))
  weighted_within <- function(m) {
    means <- rowsum(m * w, fe, reorder = FALSE) / as.vector(rowsum(w, fe, reorder = FALSE))
    m - means[fe, , drop = FALSE]
  }
  x_within <- weighted_within(x)
  y_within <- weighted_within(y)
  xw <- x_within * sqrt(w)
  yw <- y_within * sqrt(w)
  scales <- sqrt(colSums(xw^2))
  # An absorbed column can retain roundoff after subtracting weighted means.
  if (any(scales <= sqrt(.Machine$double.eps) * sqrt(colSums(w * x^2)))) {
    return(result[, detail := "At least one regressor is absorbed by fixed effects."][])
  }
  fit <- qr(sweep(xw, 2, scales, "/"), tol = 1e-9)
  if (fit$rank != ncol(xw)) return(result[, detail := "Rank-deficient municipal change design."][])
  df <- n - data.table::uniqueN(fe) - fit$rank
  result[, residual_df := df]
  c_scaled <- target / scales
  b <- qr.coef(fit, yw)
  result[, estimate := as.numeric(crossprod(c_scaled, b))]
  # Para un contraste lineal, q da su influencia sobre el resultado
  # ponderado. Los scores se suman antes de cuadrarlos por conglomerado.
  q <- as.numeric(qr.Q(fit) %*% forwardsolve(t(qr.R(fit)), c_scaled[fit$pivot]))
  residuals <- qr.resid(fit, yw)
  active <- abs(q) > sqrt(.Machine$double.eps) * max(abs(q))
  informative <- data.table::uniqueN(units$cve_ent[active])
  result[, informative_states := informative]
  if (df <= 0L || sum(t) < 2L || sum(!t) < 2L) {
    return(result[, `:=`(status = "point_only", detail = "Insufficient independent residual replication.") ][])
  }
  # Una unidad con leverage uno y peso en el contraste carece de residuo
  # observable. No construir una varianza que ignore su contribución.
  h <- rowSums(qr.Q(fit)^2) + w / as.vector(rowsum(w, fe, reorder = FALSE))[fe]
  if (any(active & h >= 1 - 1e-10)) {
    return(result[, `:=`(status = "point_only", detail = "An influential municipality has unit leverage.") ][])
  }
  for (j in seq_len(nrow(result))) {
    scores <- q * residuals[, j]
    negligible <- 100 * .Machine$double.eps * sum(abs(q * yw[, j]))
    inference <- function(cluster_scores) {
      g <- length(cluster_scores)
      se <- sqrt(g / (g - 1) * sum(cluster_scores^2))
      if (!is.finite(se) || se <= negligible) return(NULL)
      b <- result$estimate[j]
      delta <- stats::qt(0.975, g - 1) * se
      list(se, b - delta, b + delta, 2 * stats::pt(-abs(b / se), g - 1))
    }
    municipal <- inference(scores)
    if (is.null(municipal)) {
      result[j, `:=`(status = "point_only", detail = "Degenerate municipal score variance.")]
    } else {
      result[j, c("std_error", "conf_low", "conf_high", "p_value") := municipal]
      result[j, status := "estimated"]
    }
    state <- if (informative >= 2L) inference(as.numeric(rowsum(scores, units$cve_ent)))
    if (!is.null(state)) {
      result[j, c("state_cluster_se", "state_cluster_ci_low", "state_cluster_ci_high",
                  "state_cluster_p") := state]
      result[j, state_inference_status := "estimated"]
    } else {
      result[j, state_inference_status := if (informative < 2L) "fewer_than_two_informative_states" else
        "degenerate_state_score_variance"]
    }
  }
  result[]
}
