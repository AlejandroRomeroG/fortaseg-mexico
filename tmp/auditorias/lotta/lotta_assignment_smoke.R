source('Codigo/utils/00_helpers.R')
.libPaths(c(file.path(root,'R_libs_lotta'),file.path(root,'R_libs'),.libPaths()))
library(LoTTA)
runjags::runjags.options(jagspath=file.path(root,'tmp/lotta_runtime_build_2026_10_05/jags_runtime/bin/jags'))
set.seed(202610050L)
x <- seq(55001,144999,length.out=240)
t <- rbinom(240,1,ifelse(x<100000,.2,.85))
for (mode in c('unknown','fixed')) {
  cat('SMOKE', mode, ': short synthetic run, not an inferential fit\n')
  prior <- if(mode=='unknown') list(clb=90000,cub=110000) else 100000
  z <- LoTTA::LoTTA_treatment(x,t,prior,jlb=.1,n_min=25,n.chains=4,
    adapt=100,burnin=100,sample=100,seed=if(mode=='unknown')202610051L else 202610052L)
  saveRDS(z,file.path(root,paste0('tmp/auditorias/lotta/lotta_assignment_smoke_',mode,'.rds')))
  stopifnot(is.list(z),!is.null(z$JAGS_output),!is.null(z$Samples),
    length(z$JAGS_output$mcmc)==4L,nrow(z$Samples)==400L,all(is.finite(as.matrix(z$Samples))))
  cat('SMOKE structure and finite samples PASS:',mode,'\n')
}
