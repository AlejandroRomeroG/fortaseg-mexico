# SDID sin covariables para un único bloque de retiro. Convenciones de pesos
# y penalizaciones de Arkhangelsky et al. (2021), DOI 10.1257/aer.20190159.
# Se minimiza el criterio cuadrático en el simplex con quadprog; el paquete
# de los autores usa Frank-Wolfe para aproximar el mismo objetivo.

gj_sdid_time_faces <- function(x, y, zeta) {
  # En remuestras con muy pocos donantes distintos la matriz temporal puede
  # perder rango. Resolver el mismo mínimo sobre las caras del simplex evita
  # invertir las ecuaciones normales casi singulares. Hay sólo seis años.
  n <- nrow(x)
  k <- ncol(x)
  best_weights <- NULL
  best_loss <- Inf
  best_norm <- Inf
  tol_loss <- 16 * .Machine$double.eps * max(1, mean(y^2))
  for (size in seq.int(k, 1L)) {
    for (face in combn(k, size, simplify = FALSE)) {
      w <- rep(1 / size, size)
      if (size > 1L) {
        basis <- qr.Q(qr(contr.helmert(size)))
        xf <- x[, face, drop = FALSE]
        target <- (y - drop(xf %*% w)) / sqrt(n)
        design <- xf %*% basis / sqrt(n)
        decomp <- svd(design)
        d <- decomp$d
        # Valores singulares indistinguibles de cero en esta matriz finita.
        d[d <= max(dim(design)) * .Machine$double.eps * max(d)] <- 0
        coords <- decomp$v %*% ((d / (d^2 + zeta^2)) * crossprod(decomp$u, target))
        w <- w + drop(basis %*% coords)
      }
      if (min(w) < -1e-9) next
      w <- pmax(w, 0)
      w <- w / sum(w)
      candidate <- numeric(k)
      candidate[face] <- w
      norm_sq <- sum(w^2)
      loss <- mean((y - drop(x %*% candidate))^2) + zeta^2 * norm_sq
      if (loss < best_loss - tol_loss || (abs(loss - best_loss) <= tol_loss && norm_sq < best_norm)) {
        best_loss <- loss
        best_norm <- norm_sq
        best_weights <- candidate
      }
    }
  }
  stopifnot(!is.null(best_weights))
  best_weights
}

gj_sdid_simplex <- function(design, target, zeta) {
  # Descontar la media de cada columna y del objetivo perfila el intercepto.
  x <- sweep(design, 2L, colMeans(design), "-")
  y <- target - mean(target)
  n <- nrow(x)
  k <- ncol(x)
  # Con un solo donante el peso es uno. Para los pesos temporales con
  # una sola trayectoria, el intercepto absorbe toda la variación entre filas.
  if (k == 1L || n == 1L) return(setNames(rep(1 / k, k), colnames(design)))
  if (zeta == 0) {
    # Ruido cero significa primeras diferencias idénticas para los donantes.
    # Todas las combinaciones ajustan igual después de perfilar el intercepto.
    discrepancy <- sweep(x, 1L, x[, 1L], "-")
    stopifnot(max(abs(discrepancy)) <= 1e-10 * max(1, abs(design)))
    return(setNames(rep(1 / k, k), colnames(design)))
  }
  gram <- crossprod(x) / n + diag(zeta^2, k)
  rhs <- drop(crossprod(x, y)) / n
  constraints <- cbind(rep(1, k), diag(k))
  # Las ecuaciones de pesos de unidad tienen una penalización sustancial.
  # Para los pesos temporales la penalización de referencia es diminuta.
  fragile_time <- k <= 6L && zeta^2 < 1e-8 * max(diag(gram)) && qr(x)$rank < k
  solve_qp <- function() quadprog::solve.QP(gram, rhs, constraints, c(1, rep(0, k)), meq = 1L)$solution
  if (fragile_time) {
    stable <- gj_sdid_time_faces(x, y, zeta)
    # Conservar el resultado original cuando ambos procedimientos coinciden
    # a la tolerancia de pesos. El caso singular tiene una solución explícita.
    qp <- tryCatch(solve_qp(), error = function(e) NULL)
    agree <- length(qp) == k && all(is.finite(qp)) && max(abs(qp - stable)) <= 1e-8 &&
      min(qp) >= -1e-8 && abs(sum(qp) - 1) <= 1e-8
    weights <- if (agree) qp else stable
  } else {
    weights <- solve_qp()
  }
  stopifnot(all(is.finite(weights)), min(weights) >= -1e-8, abs(sum(weights) - 1) <= 1e-8)
  weights <- pmax(weights, 0)
  setNames(weights / sum(weights), colnames(design))
}

gj_sdid_panel <- function(donors, treated) {
  for (panel in list(donors, treated)) {
    stopifnot(is.matrix(panel), is.numeric(panel), all(is.finite(panel)),
              !anyDuplicated(rownames(panel)), !anyDuplicated(colnames(panel)))
  }
  stopifnot(nrow(donors) >= 1L, nrow(treated) >= 1L, ncol(treated) >= 1L,
            ncol(donors) == ncol(treated), identical(colnames(donors), colnames(treated)),
            length(intersect(rownames(donors), rownames(treated))) == 0L)
}

gj_sdid_training <- function(donors_pre, treated_pre, n_post) {
  gj_sdid_panel(donors_pre, treated_pre)
  stopifnot(ncol(donors_pre) >= 2L, length(n_post) == 1L, is.finite(n_post),
            n_post >= 1, n_post == floor(n_post))
  changes <- donors_pre[, -1L, drop = FALSE] - donors_pre[, -ncol(donors_pre), drop = FALSE]
  noise <- stats::sd(as.vector(changes))
  zeta <- noise * (nrow(treated_pre) * n_post)^(1/4)
  target <- colMeans(treated_pre)
  omega <- gj_sdid_simplex(t(donors_pre), target, zeta)
  gap <- target - drop(crossprod(omega, donors_pre))
  list(omega = omega, intercept = mean(gap), noise_level = noise, zeta_omega = zeta)
}

gj_sdid_fit <- function(donors_pre, treated_pre, donors_post, treated_post) {
  gj_sdid_panel(donors_post, treated_post)
  for (pair in list(list(donors_pre, donors_post), list(treated_pre, treated_post))) {
    stopifnot(nrow(pair[[1L]]) == nrow(pair[[2L]]),
              identical(rownames(pair[[1L]]), rownames(pair[[2L]])),
              length(intersect(colnames(pair[[1L]]), colnames(pair[[2L]]))) == 0L)
  }
  fit <- gj_sdid_training(donors_pre, treated_pre, n_post = ncol(donors_post))
  fit$zeta_lambda <- 1e-6 * fit$noise_level
  # Lambda aproxima la media posterior de los controles con sus años previos.
  fit$lambda <- gj_sdid_simplex(donors_pre, rowMeans(donors_post), fit$zeta_lambda)
  pre_gap <- colMeans(treated_pre) - drop(crossprod(fit$omega, donors_pre))
  fit$baseline_gap <- sum(fit$lambda * pre_gap)
  fit$counterfactual <- setNames(as.numeric(crossprod(fit$omega, donors_post)) + fit$baseline_gap,
                                 colnames(donors_post))
  fit$annual_effect <- colMeans(treated_post) - fit$counterfactual
  fit$att <- mean(fit$annual_effect)
  fit
}
