# Exploratory known-cutoff LoTTA reduced forms for the 2021 withdrawal contrast.
# This is NOT sharp FORTASEG assignment and never divides by a first stage.
# The author model is pinned below; state effects and regularizing priors are
# explicit extensions. Random intercepts are not cluster-robust inference.
source(file.path("Codigo", "utils", "00_helpers.R"), encoding = "UTF-8")
.libPaths(c(file.path(root, "R_libs_lotta"), file.path(root, "R_libs"), .libPaths()))
load_required_packages(c("data.table", "arrow", "jsonlite"))

argv <- commandArgs(trailingOnly = TRUE)
option <- function(name, default) {
  z <- argv[startsWith(argv, paste0("--", name, "="))]
  if (!length(z)) return(default)
  if (length(z) != 1L) stop("Repeated option: ", name)
  sub(paste0("^--", name, "="), "", z)
}
stage <- option("stage", "prepare")
selected_outcome <- option("outcome", "all")
selected_model <- option("model", "all")
workers <- as.integer(option("workers", "1"))
stopifnot(stage %in% c("prepare", "fit", "summarize", "all"), workers %in% 1:2)
outcome_ids <- c("security_log", "security_pc", "inegi_homicide",
                 "sesnsp_homicide", "total_crime", "narcomenudeo")
models <- data.table(
  model_id = c("state_re_1", "state_re_0_5", "state_re_2",
               "iid_matched", "iid_author"),
  state_effect = c(TRUE, TRUE, TRUE, FALSE, FALSE),
  state_prior_scale = c(1, .5, 2, NA_real_, NA_real_),
  prior = c(rep("regularized", 4), "author_default"),
  analysis_role = c("reference", "state_scale_sensitivity", "state_scale_sensitivity",
                    "matched_prior_independence", "author_default_independence")
)
stopifnot(selected_outcome %in% c("all", outcome_ids),
          selected_model %in% c("all", models$model_id))
prefix <- file.path(processed_dir, "models", "lotta_withdrawal_")
checkpoint_dir <- paste0(prefix, "checkpoints")
dir.create(checkpoint_dir, recursive = TRUE, showWarnings = FALSE)
write_result <- function(x, suffix) write_tabular(x, paste0("models/lotta_withdrawal_", suffix))
input_path <- file.path(model_inputs_dir, "rd_withdrawal_2021_panel.parquet")
contrast_path <- file.path(model_inputs_dir, "rd_withdrawal_2021_contrasts.parquet")
event_path <- file.path(processed_dir, "models", "rd_event_sensitivity_joint.rds")
plan_path <- file.path(root, "Datos", "metadata", "lotta_pilot_analysis_plan_2026_10_05.md")
script_path <- file.path(root, "Codigo", "04_analysis", "67_lotta_withdrawal_pilot.R")
author_root <- file.path(root, "tmp", "lotta_code_review_2026_10_05",
                        "LoTTA-1fc3a9204828502e0f6ceb3aa03d412d2b1bdbc3")
author_model <- file.path(author_root, "inst", "models", "LoTTA_SHARP_CONT.txt")
author_functions <- file.path(author_root, "R", "functions_model.R")
prepared_path <- paste0(prefix, "prepared.rds")
config <- list(
  outcome_ids = outcome_ids, model_ids = models$model_id,
  contrast = "mean(2021:2022)-mean(2019:2020)",
  population_domain = c(55000, 145000), domain_open = TRUE,
  cutoff = 100000, x_scale = 90000, n_min = 25L,
  chains = 4L, adapt = 2000L, burnin = 5000L, sample = 10000L,
  max_extensions = 2L, max_attempts_total = 3L, rhat_max = 1.01, ess_min = 1000,
  seed = 20261005L, ppc_draws = 1000L, drift_draws = 50000L,
  ppc_bin_breaks = seq(55000, 145000, by = 15000),
  ppc_statistics = c("mean", "sd", "min", "max", "q99"),
  ppc_scope = "in_sample_conditional_on_observed_states",
  drift_multipliers = c(0, .5, 1, 2), interval_levels = c(.95, 1 - .05 / 6),
  estimand = "jump in the audited withdrawal outcome change, delta=psi+B",
  fixed_cutoff = TRUE, normalization_by_receipt_or_dose = FALSE,
  error_interpretation = "parametric conditional independence given additive state RE; not cluster robust",
  state_exogeneity = "E[u_state|X]=0 and exchangeable normal state effects",
  family_interpretation = "six-outcome widened marginal credible intervals; no joint posterior guarantee",
  drift_interpretation = paste("fixed scenarios B=sign*K*G, in outcome-change units;",
    "G from a different preperiod RD sample; not a bound, prior, or posterior on B"),
  author_commit = "1fc3a9204828502e0f6ceb3aa03d412d2b1bdbc3"
)
md5 <- function(paths) unname(tools::md5sum(paths))
same_numeric <- function(a, b, tol = 1e-10) {
  length(a) == length(b) && all(is.finite(a) == is.finite(b)) &&
    all(abs(a[is.finite(a)] - b[is.finite(b)]) <= tol * pmax(1, abs(a[is.finite(a)])))
}
replace_once <- function(s, old, new) {
  stopifnot(length(strsplit(s, old, fixed = TRUE)[[1]]) == 2L)
  sub(old, new, s, fixed = TRUE)
}
model_text <- function(model_id) {
  model_index <- match(model_id, models$model_id)
  spec <- models[model_index]
  s <- paste(readLines(author_model, warn = FALSE), collapse = "\n")
  # Add deterministic noise SDs also to the exact author model for diagnostics.
  if (spec$prior == "author_default") {
    s <- replace_once(s, "    MAX=max(x)",
      "    sigma1l <- pow(tau1l,-0.5)\n    sigma1r <- pow(tau1r,-0.5)\n    MAX=max(x)")
  } else {
    for (side in c("l", "r")) {
      s <- replace_once(s, paste0("tau1", side, "~dgamma(shape, scale)"),
        paste0("sigma1", side, "~dt(0,1,3) T(0,)\n    tau1", side,
               "<-pow(sigma1", side, ",-2)"))
      s <- replace_once(s, paste0("a0", side, "~dnorm(0,pr)"),
                        paste0("a0", side, "~dnorm(0,0.16)"))
      s <- replace_once(s, paste0("a1", side, "~dnorm(0,pr)"),
                        paste0("a1", side, "~dnorm(0,0.04)"))
    }
    s <- gsub("pr*(c-kl)", "0.04*(c-kl)", s, fixed = TRUE)
    s <- gsub("pr*(kr-c)", "0.04*(kr-c)", s, fixed = TRUE)
  }
  if (spec$state_effect) {
    s <- replace_once(s, "param[i] <-ifelse", "mu[i] <-ifelse")
    s <- replace_once(s, "      Tau[i]<-ifelse", "      param[i] <- mu[i]+u[state[i]]\n      Tau[i]<-ifelse")
    s <- replace_once(s, "    MAX=max(x)", paste0(
      "    for (s in 1:S) {\n      z_state[s]~dnorm(0,1)\n",
      "      u[s]<-sigma_state*z_state[s]\n    }\n",
      "    sigma_state~dt(0,state_prior_precision,3) T(0,)\n    MAX=max(x)"))
  }
  s
}

if (stage %in% c("prepare", "all")) {
  stopifnot(file.exists(input_path), file.exists(contrast_path), file.exists(event_path),
            file.exists(author_model), file.exists(author_functions))
  # Only x determines the author's transition-prior bounds; no outcome search.
  author_env <- new.env(parent = baseenv())
  author_env$quantile <- stats::quantile
  source(author_functions, local = author_env, encoding = "UTF-8")
  panel <- read_model_input("rd_withdrawal_2021_panel.parquet")
  stopifnot(nrow(panel) == 2457L * 8L, !anyDuplicated(panel[, .(cvegeo, year)]),
            setequal(panel$year, 2017:2024))
  old <- read_model_input("rd_withdrawal_2021_contrasts.parquet")
  old <- old[contrast_id == "withdrawal_short" & data_variant == "audited"]
  fixed <- unique(panel[, .(cvegeo, cve_ent, population_fixed, running_2020, receipt_2020)])
  stopifnot(nrow(fixed) == 2457L, !anyDuplicated(fixed$cvegeo),
            all(fixed$population_fixed - 100000 == fixed$running_2020))
  samples <- scales <- support <- state_support <- list()
  datasets <- list()
  for (v in outcome_ids) {
    z <- dcast(panel[year %in% 2019:2022], cvegeo ~ year, value.var = v)
    z <- merge(fixed, z, by = "cvegeo", all = TRUE, sort = TRUE)
    cols <- as.character(2019:2022)
    z[, complete := rowSums(is.finite(as.matrix(.SD))) == 4L, .SDcols = cols]
    z[, pre_value := (get("2019") + get("2020")) / 2]
    z[, post_value := (get("2021") + get("2022")) / 2]
    z[, outcome_value := post_value - pre_value]
    z[complete == FALSE, c("pre_value", "post_value", "outcome_value") :=
        list(NA_real_, NA_real_, NA_real_)]
    z[, `:=`(outcome_id = v, in_domain = abs(running_2020) < 45000,
              Z = as.integer(running_2020 >= 0))]
    z[, included := complete & in_domain]
    oo <- old[outcome_id == v][order(cvegeo)]
    stopifnot(identical(z$cvegeo, oo$cvegeo), identical(z$complete, oo$complete),
              same_numeric(z$outcome_value, oo$outcome_value))
    d <- z[included == TRUE]
    d[, `:=`(x = running_2020 / 90000,
              state = as.integer(factor(cve_ent, levels = sort(unique(cve_ent)))))]
    center <- mean(d$outcome_value)
    scale_y <- sd(d$outcome_value)
    stopifnot(is.finite(scale_y), scale_y > 0, min(d$x) < 0, max(d$x) > 0,
              !anyNA(d$cve_ent), !anyDuplicated(d$cvegeo), all(d$x != 0))
    d[, y := (outcome_value - center) / scale_y]
    b <- author_env$bounds(d$x, 25)
    stopifnot(b$ubl < -b$lb, b$ubr > b$lb, b$lb > 0)
    samples[[v]] <- z[, .(outcome_id, cvegeo, cve_ent, population_fixed, running_2020,
                          receipt_2020, Z, complete, in_domain, included,
                          pre_value, post_value, outcome_value)]
    scales[[v]] <- data.table(outcome_id = v, y_center = center, y_scale = scale_y,
      x_center = 100000, x_scale = 90000, c_normalized = 0,
      kl_low = b$ubl, kl_high = -b$lb, kr_low = b$lb, kr_high = b$ubr,
      bounds_n_min = 25L)
    support[[v]] <- data.table(outcome_id = v, n_universe = nrow(z),
      n_complete = sum(z$complete), n_domain = sum(z$in_domain), n = nrow(d),
      n_left = sum(d$Z == 0), n_right = sum(d$Z == 1), n_states = uniqueN(d$cve_ent),
      recipients_below = sum(d$Z == 0 & d$receipt_2020 == 1),
      min_population = min(d$population_fixed), max_population = max(d$population_fixed))
    state_support[[v]] <- d[, .(n = .N, n_left = sum(Z == 0), n_right = sum(Z == 1)),
                            by = .(outcome_id, cve_ent, state)]
    datasets[[v]] <- list(data = d, center = center, scale = scale_y, bounds = b)
  }
  # Previously estimated preperiod coefficients are an external scenario anchor.
  # They have another balanced sample and h30/b45, not this short-contrast sample.
  joint <- readRDS(event_path)
  drift <- list()
  for (i in seq_along(outcome_ids)) {
    v <- outcome_ids[i]
    jj <- joint[[v]]
    stopifnot(identical(as.integer(jj$event_years[1:3]), 2017:2019), jj$oracle_pass)
    beta <- jj$beta[1:3]
    V <- jj$sigma[1:3, 1:3]
    stopifnot(all(eigen(V, symmetric = TRUE, only.values = TRUE)$values > 0))
    set.seed(config$seed + 1000L + i)
    sim <- matrix(rnorm(config$drift_draws * 3L), ncol = 3) %*% chol(V)
    sim <- sweep(sim, 2, beta, "+")
    G <- apply(abs(cbind(sim[, 2] - sim[, 1], sim[, 3] - sim[, 2], -sim[, 3])), 1, max)
    drift[[v]] <- data.table(outcome_id = v,
      anchor = c("pre_max_point", "pre_max_normal_q95"),
      G = c(max(abs(diff(c(beta, 0)))), unname(quantile(G, .95, type = 8))),
      normal_draws = c(0L, config$drift_draws), seed = config$seed + 1000L + i,
      source_sample = "balanced_2017_2024_RD_h30000_b45000_state_RBC",
      interpretation = "scenario calibration, not a bound or posterior on confounding")
  }
  model_paths <- vapply(models$model_id, function(m) {
    path <- paste0(prefix, "model_", m, ".bug")
    writeLines(model_text(m), path)
    path
  }, character(1))
  chain_plan <- CJ(outcome_id = outcome_ids, model_id = models$model_id,
                   attempt = 0:config$max_extensions, chain = 1:config$chains)
  chain_plan[, `:=`(seed = config$seed + match(outcome_id, outcome_ids) * 100000L +
    match(model_id, models$model_id) * 10000L + attempt * 100L + chain,
    adapt = config$adapt * 2L^attempt, burnin = config$burnin * 2L^attempt,
    retained_per_chain = config$sample * 2L^attempt,
    ppc_seed = config$seed + match(outcome_id, outcome_ids) * 1000L +
      match(model_id, models$model_id), continuation = "restart_with_longer_fixed_schedule")]
  sources <- c(input_path, contrast_path, event_path, author_model, author_functions, plan_path)
  source_manifest <- data.table(path = substring(sources, nchar(root) + 2L),
                                md5 = md5(sources), bytes = file.info(sources)$size)
  prepared <- list(config = config, models = models, datasets = datasets,
    scales = rbindlist(scales), support = rbindlist(support), samples = rbindlist(samples),
    state_support = rbindlist(state_support), drift_anchors = rbindlist(drift),
    chain_plan = chain_plan,
    sources = source_manifest, model_paths = model_paths, model_md5 = md5(model_paths))
  # Re-preparation may only reproduce the original immutable design/data object.
  if (file.exists(prepared_path)) {
    previous <- readRDS(prepared_path)
    # data.table serialization changes its internal pointer, not table values.
    if (!isTRUE(all.equal(previous, prepared, tolerance = 0))) {
      stop("Prepared design changed; preserve/inspect old outputs before proceeding")
    }
  } else saveRDS(prepared, prepared_path, version = 3)
  for (name in c("scales", "support", "samples", "state_support", "drift_anchors", "chain_plan", "sources")) {
    write_result(prepared[[name]], name)
  }
  write_result(models, "model_dictionary")
  jsonlite::write_json(config, paste0(prefix, "config.json"), pretty = TRUE, auto_unbox = TRUE)
  message("Prepared six audited samples and five fixed models; no MCMC in prepare stage.")
  print(prepared$support)
}

if (stage %in% c("fit", "summarize", "all")) {
  load_required_packages(c("rjags", "coda", "posterior"))
  prepared <- readRDS(prepared_path)
  stopifnot(identical(prepared$config, config),
    isTRUE(all.equal(prepared$models, models, tolerance = 0)),
    identical(md5(file.path(root, prepared$sources$path)), prepared$sources$md5),
    identical(md5(prepared$model_paths), prepared$model_md5))
}

key_parameters <- c("eff", "kl", "kr", "sigma1l", "sigma1r", "tau2pl", "tau2pr", "sigma_state")
monitor_base <- c("eff", "a0l", "a1l", "a2l", "a3l", "a0r", "a1r", "a2r", "a3r",
                  "tau1l", "tau1r", "tau2pl", "tau2pr", "kl", "kr", "sigma1l", "sigma1r")
diagnose <- function(draws) {
  arr <- array(NA_real_, c(nrow(draws[[1]]), length(draws), ncol(draws[[1]])),
               dimnames = list(NULL, paste0("chain", seq_along(draws)), colnames(draws[[1]])))
  for (ch in seq_along(draws)) arr[, ch, ] <- as.matrix(draws[[ch]])
  ans <- as.data.table(posterior::summarise_draws(posterior::as_draws_array(arr),
    "mean", "sd", "rhat", "ess_bulk", "ess_tail"))
  ans[, `:=`(key_parameter = variable %in% key_parameters,
              state_vector = grepl("^u\\[", variable))]
  ans[, pass := is.finite(rhat) & rhat <= config$rhat_max &
        is.finite(ess_bulk) & ess_bulk >= config$ess_min &
        is.finite(ess_tail) & ess_tail >= config$ess_min]
  ans
}
fit_job <- function(v, model_id) {
  model_index <- match(model_id, models$model_id)
  spec <- models[model_index]
  dd <- prepared$datasets[[v]]
  d <- dd$data
  model_path <- prepared$model_paths[[model_id]]
  job <- paste(v, model_id, sep = "__")
  final_path <- file.path(checkpoint_dir, paste0(job, ".rds"))
  signature <- paste(c(md5(prepared_path), md5(model_path), md5(script_path)), collapse = ":")
  if (file.exists(final_path)) {
    obj <- readRDS(final_path)
    stopifnot(identical(obj$signature, signature))
    message("Reusing completed checkpoint: ", job, " (", obj$status, ")")
    return(final_path)
  }
  dat <- list(N = nrow(d), x = d$x, y = d$y, c = 0,
              ubl = dd$bounds$ubl, ubr = dd$bounds$ubr, lb = dd$bounds$lb)
  if (spec$prior == "author_default") dat <- c(dat, list(pr = .0001, shape = .01, scale = .01))
  if (spec$state_effect) dat <- c(dat, list(state = d$state, S = max(d$state),
                                         state_prior_precision = spec$state_prior_scale^-2))
  monitor <- c(monitor_base, if (spec$state_effect) c("sigma_state", "u"))
  warnings_seen <- character()
  attempts <- list()
  all_diags <- list()
  draws <- NULL
  status <- "not_run"
  error_message <- NA_character_
  for (attempt in 0:config$max_extensions) {
    multiplier <- 2L^attempt
    adapt_n <- config$adapt * multiplier
    burn_n <- config$burnin * multiplier
    sample_n <- config$sample * multiplier
    seeds <- config$seed + match(v, outcome_ids) * 100000L +
      match(model_id, models$model_id) * 10000L + attempt * 100L + 1:config$chains
    init <- lapply(seq_len(config$chains), function(ch) {
      set.seed(seeds[ch])
      frac <- c(.2, .4, .6, .8)[ch]
      z <- list(a0l = mean(d$y[d$x < 0]) + rnorm(1, 0, .2), a1l = rnorm(1, 0, .2),
        a2l = 0, a3l = 0, a0r = mean(d$y[d$x >= 0]) + rnorm(1, 0, .2),
        a1r = rnorm(1, 0, .2), a2r = 0, a3r = 0,
        kl = dd$bounds$ubl + frac * (-dd$bounds$lb - dd$bounds$ubl),
        kr = dd$bounds$lb + (1 - frac) * (dd$bounds$ubr - dd$bounds$lb),
        tau2pl = c(.2, .4, .6, .8)[ch], tau2pr = c(.8, .6, .4, .2)[ch],
        .RNG.name = "base::Mersenne-Twister", .RNG.seed = seeds[ch])
      if (spec$prior == "author_default") z <- c(z, list(tau1l = 1, tau1r = 1))
      else z <- c(z, list(sigma1l = 1, sigma1r = 1))
      if (spec$state_effect) z <- c(z, list(sigma_state = spec$state_prior_scale / 2,
                                          z_state = rnorm(max(d$state), 0, .1)))
      z
    })
    message("Fitting ", job, "; attempt ", attempt, "; retained/chain=", sample_n)
    attempt_stem <- file.path(checkpoint_dir, paste0(job, "__attempt_", attempt))
    saveRDS(list(outcome_id = v, model_id = model_id, attempt = attempt,
                 data = dat, inits = init, monitor = monitor, config = config,
                 adapt = adapt_n, burnin = burn_n, sample = sample_n,
                 seeds = seeds, model_md5 = md5(model_path), signature = signature),
            paste0(attempt_stem, "_request.rds"), version = 3)
    started <- proc.time()[[3]]
    result <- tryCatch(withCallingHandlers({
      jm <- rjags::jags.model(model_path, data = dat, inits = init,
                             n.chains = config$chains, n.adapt = 0, quiet = TRUE)
      adapted <- rjags::adapt(jm, n.iter = adapt_n, end.adaptation = TRUE, progress.bar = "none")
      stats::update(jm, n.iter = burn_n, progress.bar = "none")
      draws <- rjags::coda.samples(jm, variable.names = monitor, n.iter = sample_n,
                                   thin = 1, progress.bar = "none")
      list(draws = draws, adapted = adapted)
    }, warning = function(w) { warnings_seen <<- c(warnings_seen, conditionMessage(w)) }),
    error = function(e) structure(list(message = conditionMessage(e)), class = "lotta_fit_error"))
    if (inherits(result, "lotta_fit_error")) {
      error_message <- result$message
      status <- "execution_failed"
      attempts[[attempt + 1L]] <- data.table(outcome_id = v, model_id = model_id,
        attempt = attempt, adapt = adapt_n, burnin = burn_n, retained_per_chain = 0L,
        chains = 4L, seeds = paste(seeds, collapse = ";"), adapted = FALSE,
        key_pass = FALSE, state_pass = FALSE, pass = FALSE,
        elapsed_seconds = proc.time()[[3]] - started, error = error_message,
        warnings = paste(unique(warnings_seen), collapse = " | "))
      saveRDS(list(status = status, error = error_message, attempts = rbindlist(attempts, fill = TRUE),
                   signature = signature), paste0(attempt_stem, "_result.rds"), version = 3)
      draws <- NULL
      break
    }
    draws <- result$draws
    stopifnot(length(draws) == 4L, all(vapply(draws, nrow, integer(1)) == sample_n),
              all(is.finite(as.matrix(draws))))
    dg <- diagnose(draws)
    dg[, `:=`(outcome_id = v, model_id = model_id, attempt = attempt)]
    all_diags[[attempt + 1L]] <- dg
    key_pass <- all(dg[key_parameter == TRUE, pass])
    state_pass <- if (any(dg$state_vector)) all(dg[state_vector == TRUE, pass]) else TRUE
    # State-vector failures are retained; a model is not cleared by eff alone.
    acceptable <- result$adapted && key_pass && state_pass
    attempts[[attempt + 1L]] <- data.table(outcome_id = v, model_id = model_id,
      attempt = attempt, adapt = adapt_n, burnin = burn_n, retained_per_chain = sample_n,
      chains = 4L, seeds = paste(seeds, collapse = ";"), adapted = result$adapted,
      key_pass = key_pass, state_pass = state_pass, pass = acceptable,
      elapsed_seconds = proc.time()[[3]] - started,
      max_key_rhat = max(dg[key_parameter == TRUE, rhat]),
      min_key_bulk = min(dg[key_parameter == TRUE, ess_bulk]),
      min_key_tail = min(dg[key_parameter == TRUE, ess_tail]),
      warnings = paste(unique(warnings_seen), collapse = " | "))
    status <- if (acceptable) "converged" else "not_converged"
    saveRDS(draws, paste0(attempt_stem, "_draws.rds"), version = 3, compress = "gzip")
    saveRDS(list(status = status, diagnostics = dg, attempt = attempts[[attempt + 1L]],
                 signature = signature), paste0(attempt_stem, "_result.rds"), version = 3)
    # Every attempt summary is retained; no extension is triggered by the sign.
    saveRDS(list(attempts = rbindlist(attempts), diagnostics = rbindlist(all_diags),
                 signature = signature, status = status),
            file.path(checkpoint_dir, paste0(job, "__attempt_audit.rds")), version = 3)
    if (acceptable) break
  }
  result <- list(outcome_id = v, model_id = model_id, status = status,
    signature = signature, attempts = rbindlist(attempts, fill = TRUE), diagnostics = rbindlist(all_diags),
    final_attempt = attempt, draws = draws, y_center = dd$center, y_scale = dd$scale,
    sample_cvegeo = d$cvegeo, state_codes = unique(d[, .(state, cve_ent)])[order(state)],
    warnings = unique(warnings_seen), error = error_message, model_md5 = md5(model_path))
  saveRDS(result, final_path, version = 3, compress = "gzip")
  message("Completed ", job, ": ", status)
  final_path
}

if (stage %in% c("fit", "all")) {
  tasks <- CJ(outcome_id = if (selected_outcome == "all") outcome_ids else selected_outcome,
              model_id = if (selected_model == "all") models$model_id else selected_model)
  # At most two model processes. Each JAGS process contains four chains.
  if (workers == 1L) {
    for (i in seq_len(nrow(tasks))) fit_job(tasks$outcome_id[i], tasks$model_id[i])
  } else {
    jobs <- parallel::mclapply(seq_len(nrow(tasks)), function(i) {
      fit_job(tasks$outcome_id[i], tasks$model_id[i])
    }, mc.cores = workers, mc.preschedule = FALSE, mc.set.seed = FALSE)
    if (any(vapply(jobs, inherits, logical(1), "try-error"))) stop("At least one model failed; inspect retained job logs")
  }
}

summarize_effect <- function(eff) {
  stopifnot(all(is.finite(eff)))
  q <- quantile(eff, c(.025, .975, .05 / 12, 1 - .05 / 12), type = 8)
  data.table(mean = mean(eff), median = median(eff), sd = sd(eff),
    cri95_low = q[1], cri95_high = q[2], cri_family_low = q[3], cri_family_high = q[4],
    probability_positive = mean(eff > 0), probability_negative = mean(eff < 0))
}
ppc_summary <- function(fit, dd) {
  d <- dd$data
  M <- as.matrix(fit$draws)
  # Draw equally often from each chain; these checks are descriptive, in sample.
  per_chain <- config$ppc_draws %/% 4L
  indices <- unlist(lapply(0:3, function(ch) ch * nrow(fit$draws[[1]]) +
    round(seq(1, nrow(fit$draws[[1]]), length.out = per_chain))))
  M <- M[indices, , drop = FALSE]
  mu <- sigma <- matrix(NA_real_, nrow(M), nrow(d))
  for (r in seq_len(nrow(M))) {
    a <- M[r, ]
    left_gate <- plogis(100 * (a["kl"] - d$x))
    right_gate <- plogis(100 * (d$x - a["kr"]))
    mu[r, ] <- ifelse(d$x < 0, a["a0l"] + a["a1l"] * d$x +
      left_gate * (a["a2l"] * d$x^2 + a["a3l"] * d$x^3),
      a["a0r"] + a["a1r"] * d$x + right_gate * (a["a2r"] * d$x^2 + a["a3r"] * d$x^3))
    if ("sigma_state" %in% names(a)) mu[r, ] <- mu[r, ] + a[paste0("u[", d$state, "]")]
    precision <- ifelse(d$x < 0, a["tau1l"] * (1 - a["tau2pl"] * left_gate),
                        a["tau1r"] * (1 - a["tau2pr"] * right_gate))
    sigma[r, ] <- precision^-0.5
  }
  stopifnot(all(is.finite(mu)), all(is.finite(sigma)), all(sigma > 0))
  set.seed(config$seed + match(fit$outcome_id, outcome_ids) * 1000L +
             match(fit$model_id, models$model_id))
  yrep <- matrix(rnorm(length(mu), as.vector(mu), as.vector(sigma)), nrow(mu))
  yrep <- dd$center + dd$scale * yrep
  fitted <- dd$center + dd$scale * mu
  yy <- d$outcome_value
  statistics <- list(mean = function(y) mean(y), sd = function(y) sd(y),
                    min = function(y) min(y), max = function(y) max(y),
                    q99 = function(y) unname(quantile(y, .99, type = 8)))
  groups <- c(list(all = rep(TRUE, nrow(d)), below = d$x < 0, above = d$x >= 0),
    setNames(lapply(1:6, function(b) d$population_fixed >= config$ppc_bin_breaks[b] &
                   d$population_fixed < config$ppc_bin_breaks[b + 1L]), paste0("bin_", 1:6)))
  ans <- list()
  for (group in names(groups)) {
    ix <- groups[[group]]
    if (sum(ix) < 2L) next
    for (stat in if (group == "all") names(statistics) else "mean") {
      fun <- statistics[[stat]]
      pred <- apply(yrep[, ix, drop = FALSE], 1, fun)
      obs <- fun(yy[ix])
      ans[[length(ans) + 1L]] <- data.table(group = group, statistic = stat, n = sum(ix),
        observed = obs, predicted_median = median(pred),
        predicted_low = unname(quantile(pred, .025, type = 8)),
        predicted_high = unname(quantile(pred, .975, type = 8)),
        probability_replicate_ge_observed = mean(pred >= obs),
        fitted_mean_rmse = sqrt(mean((colMeans(fitted[, ix, drop = FALSE]) - yy[ix])^2)),
        replicated_rmse_mean = mean(sqrt(rowMeans(sweep(yrep[, ix, drop = FALSE], 2, yy[ix], "-")^2))))
    }
  }
  out <- rbindlist(ans)
  out[, `:=`(outcome_id = fit$outcome_id, model_id = fit$model_id,
              status = fit$status, draws = nrow(M),
              prediction_scope = "in_sample_conditional_on_observed_states")]
  out
}

if (stage %in% c("summarize", "all")) {
  estimates <- diagnostics <- attempt_tables <- drift_scenarios <- ppc <- list()
  for (v in outcome_ids) for (model_id in models$model_id) {
    path <- file.path(checkpoint_dir, paste0(v, "__", model_id, ".rds"))
    if (!file.exists(path)) next
    fit <- readRDS(path)
    stopifnot(identical(fit$signature, paste(c(md5(prepared_path),
                    md5(prepared$model_paths[[model_id]]), md5(script_path)), collapse = ":")))
    eff <- if (is.null(fit$draws)) numeric() else as.matrix(fit$draws)[, "eff"] * fit$y_scale
    e <- if (length(eff)) summarize_effect(eff) else data.table(mean = NA_real_, median = NA_real_,
      sd = NA_real_, cri95_low = NA_real_, cri95_high = NA_real_, cri_family_low = NA_real_,
      cri_family_high = NA_real_, probability_positive = NA_real_, probability_negative = NA_real_)
    ss <- prepared$support[outcome_id == v]
    model_index <- match(model_id, models$model_id)
    role <- models$analysis_role[model_index]
    e[, `:=`(outcome_id = v, model_id = model_id, status = fit$status,
      analysis_role = role,
      n = ss$n, n_left = ss$n_left, n_right = ss$n_right, n_states = ss$n_states,
      y_center = fit$y_center, y_scale = fit$y_scale, final_attempt = fit$final_attempt,
      retained_total = length(eff), interval_type = "equal_tail",
      family_interval_level = 1 - .05 / 6, causal_interpretation = "delta=psi+B; B not identified")]
    estimates[[length(estimates) + 1L]] <- e
    diagnostics[[length(diagnostics) + 1L]] <- fit$diagnostics
    attempt_tables[[length(attempt_tables) + 1L]] <- fit$attempts
    if (!length(eff)) next
    ppc[[length(ppc) + 1L]] <- ppc_summary(fit, prepared$datasets[[v]])
    anchors <- prepared$drift_anchors[outcome_id == v]
    for (a in seq_len(nrow(anchors))) for (K in config$drift_multipliers) {
      for (sign in if (K == 0) 0 else c(-1, 1)) {
        B <- sign * K * anchors$G[a]
        z <- summarize_effect(eff - B)
        z[, `:=`(outcome_id = v, model_id = model_id, status = fit$status,
          anchor = anchors$anchor[a], G = anchors$G[a], K = K, B = B,
          interpretation = "conditional_on_fixed_B_scenario_not_posterior_for_B")]
        drift_scenarios[[length(drift_scenarios) + 1L]] <- z
      }
    }
  }
  if (!length(estimates)) stop("No completed checkpoints to summarize")
  write_result(rbindlist(estimates), "estimates")
  write_result(rbindlist(diagnostics), "diagnostics")
  write_result(rbindlist(attempt_tables, fill = TRUE), "attempts")
  write_result(rbindlist(drift_scenarios), "drift_scenarios")
  write_result(rbindlist(ppc), "ppc")
  writeLines(capture.output(sessionInfo()), paste0(prefix, "sessionInfo.txt"))
  message("Summarized ", length(estimates), " of 30 fixed models; all statuses and scenarios retained.")
  print(rbindlist(estimates)[, .(outcome_id, model_id, status, median, cri95_low, cri95_high,
                                cri_family_low, cri_family_high, probability_positive)])
}
