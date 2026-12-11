# Algorithm recognition only: synthetic observations, separate R processes.
root <- normalizePath('.', mustWork = TRUE)
.libPaths(c(file.path(root, 'R_libs_lotta'), file.path(root, 'R_libs'), .libPaths()))
library(rjags)
library(coda)
mode <- commandArgs(trailingOnly = TRUE)[1]
stopifnot(mode %in% c('base', 'glm'))
dest <- file.path(root, 'tmp/lotta_glm_sampler_probe_2026_10_05')
mods_before <- rjags::list.modules()
stopifnot(!'glm' %in% mods_before)
if (mode == 'glm') rjags::load.module('glm')
factories <- rjags::list.factories('sampler')
write.csv(factories, file.path(dest, paste0(mode, '_factories.csv')), row.names = FALSE)
set.seed(20261005L)
x <- seq(-.49, .49, length.out = 80L)
state <- rep(seq_len(8L), length.out = length(x))
y <- .4 * (x >= 0) + .3 * x + .15 * sin(state) + rnorm(length(x), sd = .4)
# This is not read from or calibrated to the actual outcome panel.
synthetic <- list(N = length(x), x = x, y = y, c = 0, ubl = -.30, ubr = .30, lb = .02)
model_ids <- c('state_re_1','state_re_0_5','state_re_2','iid_matched','iid_author')
results <- list(); tables <- list(); warnings_seen <- list()
for (idx in seq_along(model_ids)) {
  id <- model_ids[idx]
  model_path <- file.path(root, 'Datos/processed/models', paste0('lotta_withdrawal_model_', id, '.bug'))
  model_hash <- unname(tools::md5sum(model_path))
  dat <- synthetic
  is_state <- startsWith(id, 'state_')
  author <- id == 'iid_author'
  if (author) dat <- c(dat, list(pr = .0001, shape = .01, scale = .01))
  if (is_state) dat <- c(dat, list(state = state, S = 8L,
    state_prior_precision = c(state_re_1 = 1, state_re_0_5 = 4, state_re_2 = .25)[id]))
  initial <- lapply(1:2, function(ch) {
    z <- list(a0l = -.05, a0r = .35, a1l = .2, a1r = .2,
      a2l = 0, a2r = 0, a3l = 0, a3r = 0,
      kl = -.15 - .03 * ch, kr = .15 + .03 * ch,
      tau2pl = .4, tau2pr = .6,
      .RNG.name = 'base::Mersenne-Twister', .RNG.seed = 20261005L + 1000L * idx + ch)
    if (author) z <- c(z, list(tau1l = 1, tau1r = 1)) else z <- c(z, list(sigma1l = 1, sigma1r = 1))
    if (is_state) z <- c(z, list(sigma_state = .3, z_state = rep(0,8)))
    z
  })
  warnings_seen[[id]] <- character()
  ans <- tryCatch(withCallingHandlers({
    tm <- system.time({
      jm <- jags.model(model_path, data = dat, inits = initial,
                       n.chains = 2, n.adapt = 0, quiet = TRUE)
      samplers <- list.samplers(jm)
      adapted <- adapt(jm, n.iter = 500, end.adaptation = TRUE, progress.bar = 'none')
      update(jm, n.iter = 200, progress.bar = 'none')
      draws <- coda.samples(jm, variable.names = c('eff','kl','kr'), n.iter = 500,
                            thin = 1, progress.bar = 'none')
    })
    list(ok = TRUE, adapted = adapted, samplers = samplers,
      elapsed = unname(tm['elapsed']), finite = all(is.finite(as.matrix(draws))),
      dims = dim(as.matrix(draws)), monitored = colnames(as.matrix(draws)),
      note = 'Synthetic compatibility smoke only; no convergence/performance/effect claim')
  }, warning = function(w) warnings_seen[[id]] <<- c(warnings_seen[[id]], conditionMessage(w))),
  error = function(e) list(ok = FALSE, error = conditionMessage(e)))
  ans$model_md5 <- model_hash
  ans$model_path <- model_path
  ans$inits <- initial
  ans$data <- dat
  results[[id]] <- ans
  if (isTRUE(ans$ok)) for (k in seq_along(ans$samplers)) {
    tables[[length(tables) + 1L]] <- data.frame(mode = mode, model_id = id,
      sampler_index = k, sampler = names(ans$samplers)[k],
      nodes = paste(ans$samplers[[k]], collapse = ';'), n_nodes = length(ans$samplers[[k]]))
  }
  cat('\nMODEL ', id, ': ', if (ans$ok) 'OK' else 'ERROR', '\n', sep = '')
  if (ans$ok) print(ans$samplers) else cat(ans$error, '\n')
  stopifnot(identical(model_hash, unname(tools::md5sum(model_path))))
}
metadata <- list(mode = mode, jags = as.character(jags.version()),
  rjags = as.character(packageVersion('rjags')), R = R.version.string,
  modules_before = mods_before, modules_after = list.modules(), factories = factories,
  model_ids = model_ids, seed = 20261005L, N = 80L, S = 8L,
  adapt = 500L, burnin = 200L, sample = 500L, chains = 2L,
  source_md5 = unname(tools::md5sum(file.path(dest, 'probe.R'))))
saveRDS(list(metadata = metadata, results = results, warnings = warnings_seen),
  file.path(dest, paste0(mode, '_probe.rds')))
write.csv(do.call(rbind, tables), file.path(dest, paste0(mode, '_samplers.csv')), row.names = FALSE)
writeLines(capture.output(sessionInfo()), file.path(dest, paste0(mode, '_session.txt')))
stopifnot(all(vapply(results, function(r) isTRUE(r$ok) && isTRUE(r$finite), logical(1))))
