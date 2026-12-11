# Soporte empírico bivariado cerrado. Incluye el borde de la envolvente,
# el segmento de controles colineales y la coincidencia con un control único.
lp_in_hull <- function(controls, targets) {
  controls <- as.matrix(controls)
  targets <- as.matrix(targets)
  stopifnot(ncol(controls) == 2L, ncol(targets) == 2L,
            all(is.finite(controls)), all(is.finite(targets)))
  if (!nrow(controls) || !nrow(targets)) return(rep(FALSE, nrow(targets)))
  center <- controls[1L, ]
  scale <- apply(controls, 2L, function(x) diff(range(x)))
  scale[scale == 0] <- 1
  normalize <- function(x) sweep(sweep(x, 2L, center), 2L, scale, "/")
  pts <- unique(normalize(controls))
  queries <- normalize(targets)
  tol <- 1e-10
  if (nrow(pts) == 1L) return(rowSums(abs(queries)) <= tol)
  vertices <- pts[chull(pts), , drop = FALSE]
  next_vertex <- vertices[c(seq_len(nrow(vertices))[-1L], 1L), , drop = FALSE]
  edges <- next_vertex - vertices
  axis <- pts[which.max(rowSums(pts^2)), ]
  if (max(abs(pts[, 1L] * axis[2L] - pts[, 2L] * axis[1L])) <= tol) {
    along <- as.vector(pts %*% axis)
    position <- as.vector(queries %*% axis)
    return(abs(queries[, 1L] * axis[2L] - queries[, 2L] * axis[1L]) <= tol &
           position >= min(along) - tol & position <= max(along) + tol)
  }
  apply(queries, 1L, function(x) {
    cross <- edges[, 1L] * (x[2L] - vertices[, 2L]) - edges[, 2L] * (x[1L] - vertices[, 1L])
    all(cross <= tol) || all(cross >= -tol)
  })
}
