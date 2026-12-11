# Read-only isolated probe, no installation, no JAGS or posterior fit.
f <- Sys.glob("tmp/lotta_code_review_2026_10_05/LoTTA-*/R/functions_model.R")
e <- new.env(parent = asNamespace("stats"))
for (n in parse(f)) if (is.call(n) && identical(n[[1]], as.name("<-")) && identical(n[[2]], as.name("read_prior"))) eval(n, e)
p <- list(cstart = 90000, cend = 110000, grid = 1000, weights = rep(1, 21))
o <- e$read_prior(p, 0, 1000000, 1000, 999000, 500)
cat("custom weights:", typeof(o$weights), " numeric:", is.numeric(o$weights), "\n")
p$weights <- NULL
z <- e$read_prior(p, 0, 1000000, 1000, 999000, 500)
cat("default weights:", typeof(z$weights), " length:", length(z$weights), "\n")
