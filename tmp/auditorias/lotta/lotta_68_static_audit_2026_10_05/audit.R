# Static/source audit with an artificial data.table fixture only.
# Does not source the generator, read real model outputs, fit MCMC, or write products.
.libPaths(c('R_libs_lotta','R_libs',.libPaths()))
library(data.table)
path <- 'Codigo/05_figures_tables/68_lotta_pilot_figures_tables.R'
s <- readLines(path,warn=FALSE)
invisible(parse(text=s))
cat('PASS: complete generator parses without execution.\n')
cat('Generator MD5:',unname(tools::md5sum(path)),'\n')
outcomes <- paste0('synthetic_',1:6)
dg <- CJ(outcome_id=outcomes, attempt=0:2,
         variable=c('a0l','a1l','a2l','a3l','a0r','a1r','a2r','a3r'))
dg[, `:=`(model_id='state_re_1',pass=TRUE,rhat=1.001,ess_bulk=2000,ess_tail=2000)]
pri <- data.table(outcome_id=outcomes,final_attempt=c(0,1,2,0,1,2),
  status=c('converged','converged','not_converged','converged','converged','not_converged'))
start <- which(grepl('^reference_aux <- dg',s))
end <- which(grepl('^stopifnot\\(nrow\\(aux_summary\\)',s))
stopifnot(length(start)==1L,length(end)==1L,end>start)
eval(parse(text=s[start:end]))
stopifnot(nrow(aux_summary)==6L,all(aux_summary$coefficient_count==8L),nrow(reference_aux)==48L,
  all(reference_aux$attempt==pri$final_attempt[match(reference_aux$outcome_id,pri$outcome_id)]),
  identical(aux_summary$status,pri$status[match(aux_summary$outcome_id,pri$outcome_id)]))
cat('PASS: auxiliary join selects the exact final attempt for six artificial outcomes, retains eight coefficients each and preserves status.\n')
# Validate only the manifest path expressions, without checking/reading files.
aa <- data.table(); bb <- data.table()
start <- which(grepl('^manifest_inputs <-',s))
end <- which(grepl('^stopifnot\\(all\\(file.exists',s))-1L
stopifnot(length(start)==1L,length(end)==1L,end>start)
eval(parse(text=s[start:end]))
stopifnot(length(manifest_inputs)==9L,length(manifest_outputs)==14L,
  length(manifest_paths)==24L,!anyDuplicated(manifest_paths),
  sum(grepl('\\.png$',manifest_outputs))==4L,sum(grepl('\\.pdf$',manifest_outputs))==4L)
cat('PASS: current branch with no accepted assignment models declares nine inputs, one source and fourteen distinct outputs.\n')
cat('Scope: parser + synthetic join + static manifest expressions. No full generator, real output data, MCMC, or figure generation executed.\n')
