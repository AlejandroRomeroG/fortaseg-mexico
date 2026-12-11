# Independent validation for the VEB comparability extension (scripts83--86).
# RDS fits are never modified. --partial allows a running batch; default requires20.
.libPaths(c("R_libs", .libPaths()))
suppressPackageStartupMessages({
  library(data.table); library(arrow); library(fixest); library(digest); library(jsonlite)
})
root <- normalizePath(getwd(), mustWork = TRUE)
stopifnot(file.exists("Codigo/04_analysis/85_veb_comparable_models.R"))
partial <- "--partial" %in% commandArgs(trailingOnly = TRUE)
base <- file.path(root, "Datos/processed/models/veb_comparability_2026_10_26")
diag <- file.path(root, "Datos/processed/diagnostics/veb_comparability_2026_10_26")
out <- file.path(diag, "validation")
dir.create(out, recursive = TRUE, showWarnings = FALSE)
checks <- list(); boot_diagnostics <- list(); joint_bootstrap_count <- 0L
check <- function(name, ok, detail) checks[[length(checks)+1L]] <<- data.table(check=name, passed=isTRUE(ok), detail=detail)
same <- function(x,y,tol=1e-8) length(x)==length(y) && all(is.na(x)==is.na(y)) &&
  all(abs(x[!is.na(x)]-y[!is.na(y)]) <= tol*(1+abs(y[!is.na(y)])))
hash <- function(p) digest(file=p, algo="sha256")
read_codes <- function(p) fread(p, colClasses=list(character=intersect(names(fread(p,nrows=0)),
  c("cvegeo","cve_ent","pair_id","cvegeo_treated","cvegeo_control"))))
covars <- c("log_population_2015","marginalization_2015","log_revenue_pc_2015")
zvars <- c("z_population","z_marginalization","z_revenue")
main <- c("mayor_attacks","mayor_murders","all_political_events","mayor_attacks_any_category")
extra_names <- c("registry_lethal","registry_severe")
panel <- as.data.table(read_parquet("Datos/model_inputs/veb_fortaseg_exploratory_panel.parquet"))
members <- read_codes(file.path(diag,"sample/sample_membership.csv"))
extra <- read_codes(file.path(diag,"capture/municipality_year_capture_outcomes.csv"))
check("panel_keys",nrow(panel)==2478L*8L && !anyDuplicated(panel[,.(cvegeo,year)]),"Unique municipality-year grid,2018--2025.")
check("extra_keys",nrow(extra)==2478L*7L && !anyDuplicated(extra[,.(cvegeo,year)]),"Unique composition-outcome grid,2018--2024.")
check("membership_keys",!anyDuplicated(members[,.(sample_id,cvegeo)]) && all(members$weight==1),"Unique equal-weight membership within each sample.")
panel <- merge(panel,extra[,c("cvegeo","year",extra_names),with=FALSE],by=c("cvegeo","year"),all.x=TRUE,sort=FALSE)

# Reconstruct six outcomes from victim-event records rather than stored totals.
raw_path <- "Datos/raw/coauthor_2026_10_26/data/Datos votar entre balas/political_violence.csv"
raw <- fread(raw_path,colClasses="character",na.strings=c("","NA","#N/A"))
fields <- names(raw)[!grepl("^(Unnamed:|V1$)",names(raw))]
for(v in fields) set(raw,which(raw[[v]] %in% c("","NA","#N/A")),v,NA_character_)
empty <- raw[,rowSums(!is.na(.SD))==0L,.SDcols=fields]
ev <- raw[!empty,..fields]
ev$year <- as.integer(substr(ev$fecha,1,4))
ev$cvegeo <- ifelse(is.na(ev$cve_edoINEGI)|is.na(ev$cve_munINEGI),NA_character_,
  sprintf("%02d%03d",as.integer(ev$cve_edoINEGI),as.integer(ev$cve_munINEGI)))
conflicts <- ev[,.(n=uniqueN(cvegeo,na.rm=FALSE)),by=id_evento][n>1,id_evento]
check("raw_grain",sum(empty)==374L && nrow(ev)==3005L && !anyDuplicated(ev[,.(id_evento,id_victima)]) &&
  length(conflicts)==1L && sum(is.na(ev$cvegeo))==1L,"Raw grain, structural blanks and geography exclusions independently reconcile.")
ev <- ev[!is.na(cvegeo) & !id_evento %in% conflicts & year %in% 2018:2024]
primary <- ev$cat_puesto1 %in% "Alcalde(sa)"
any_mayor <- Reduce(function(a,b)a|b,lapply(ev[,.(cat_puesto1,cat_puesto2,cat_puesto3)],function(x)x %in% "Alcalde(sa)"))
masks <- list(mayor_attacks=primary & ev$tipo_evento %in% c("Asesinato","Atentado"),
  mayor_murders=primary & ev$tipo_evento %in% "Asesinato",all_political_events=rep(TRUE,nrow(ev)),
  mayor_attacks_any_category=any_mayor & ev$tipo_evento %in% c("Asesinato","Atentado"),
  registry_lethal=ev$tipo_evento %in% c("Asesinato","Ataque armado"),
  registry_severe=ev$tipo_evento %in% c("Asesinato","Atentado","Ataque armado"))
for(v in names(masks)){
  expected <- unique(ev[masks[[v]],.(cvegeo,year,id_evento)])[,.(expected=.N),by=.(cvegeo,year)]
  q <- merge(panel[year %in% 2018:2024,.(cvegeo,year,actual=get(v))],expected,by=c("cvegeo","year"),all.x=TRUE)
  q$expected[is.na(q$expected)] <- 0L
  check(paste0("raw_",v),all(q$actual==q$expected) && all(q$actual>=0 & q$actual==floor(q$actual)),
    "All17,346 municipal-year cells reconcile to unique source IDs and the declared union/filter.")
}
ucols <- c("cvegeo","cve_ent","treated","never","past_only","dose","population_2015",covars)
original <- unique(panel[included_fe==TRUE,..ucols])
check("original_sample",nrow(original)==1970L && sum(original$treated)==258L && all(original$past_only==0L) &&
  all(original$cve_ent!="09") && setequal(original$cvegeo,members[sample_id=="original",cvegeo]),"Original258assigned/1712never retained.")
inside <- rep(TRUE,nrow(original))
for(v in covars){
  lo <- max(min(original[treated==1,get(v)]),min(original[treated==0,get(v)]))
  hi <- min(max(original[treated==1,get(v)]),max(original[treated==0,get(v)]))
  inside <- inside & original[[v]]>=lo & original[[v]]<=hi
}
common <- original[inside]
check("common_support",nrow(common)==122L && sum(common$treated)==36L &&
  setequal(common$cvegeo,members[sample_id=="marginal_support",cvegeo]),"One simultaneous intersection of three marginal ranges.")
check("population_excluded",sum(original$treated==1 & original$population_2015>max(original[treated==0,population_2015]))==221L,
  "221recipients exceed the largest control population2015.")
m <- merge(members,original,by="cvegeo",suffixes=c("_m","_p"))
check("member_metadata",nrow(m)==nrow(members) && all(m$treated_m==m$treated_p & m$cve_ent_m==m$cve_ent_p) &&
  all(vapply(c("dose","population_2015",covars),function(v)same(m[[paste0(v,"_m")]],m[[paste0(v,"_p")]]),logical(1))),
  "Treatment, state, dose and baseline covariates match the protected source panel.")
paired <- members[sample_id=="matched_state"]
pairs <- paired[,.(n=.N,nt=sum(treated),states=uniqueN(cve_ent),ratio=max(population_2015)/min(population_2015)),by=pair_id]
check("pair_constraints",nrow(paired)==34L && nrow(pairs)==17L && uniqueN(paired$cve_ent)==9L &&
  all(pairs$n==2 & pairs$nt==1 & pairs$states==1 & pairs$ratio<=1.25+1e-12) && all(paired$cvegeo %in% common$cvegeo),
  "17disjoint exact-state pairs satisfy the population caliper inside baseline support.")
for(v in covars){
  den <- sqrt((var(common[treated==1,get(v)])+var(common[treated==0,get(v)]))/2)
  smd <- (paired[treated==1,mean(get(v))]-paired[treated==0,mean(get(v))])/den
  check(paste0("balance_",v),abs(smd)<=.1+1e-10,sprintf("Fixed-support pooledSD; independentSMD=%.12f.",smd))
}
check("state_balance",all(paired[,.(t=sum(treated),c=sum(1-treated)),by=cve_ent][,t==c]),
  "Each state has equal numbers assigned and never assigned.")
protected <- read_json(file.path(base,"protected_files_sha256.json"),simplifyVector=TRUE)
check("protected_count",length(protected)==131L,"131frozen files, including previous results and manuscript.")
for(p in names(protected))check(paste0("sha/",p),file.exists(file.path(root,p)) && identical(hash(file.path(root,p)),unname(protected[[p]])),
  "Current SHA256 equals the pre-extension protected snapshot.")
expected <- rbindlist(list(CJ(sample_id=c("original","marginal_support","matched_state"),window_id="full",outcome=main),
  CJ(sample_id=c("original","matched_state"),window_id=c("early_2021","late_2022_2024"),outcome="all_political_events"),
  CJ(sample_id=c("original","matched_state"),window_id="full",outcome=extra_names)))
expected$path <- paste(expected$sample_id,expected$window_id,"fits",paste0(expected$outcome,".rds"),sep="/")
files <- list.files(base,pattern="[.]rds$",recursive=TRUE,full.names=TRUE)
rel <- substring(files,nchar(base)+2L)
check("bundle_inventory",length(files)>0 && all(rel %in% expected$path) && (partial || setequal(rel,expected$path)),
  paste("Expected20bundles; available",length(files),"partial",partial))
group_means <- function(M,g){
  id <- match(as.character(g),unique(as.character(g)))
  means <- rowsum(M,id,reorder=TRUE)/tabulate(id)
  means[id,,drop=FALSE]
}
within <- function(M,d){M<-as.matrix(M);M-group_means(M,d$cvegeo)-group_means(M,paste(d$cve_ent,d$year))+group_means(M,d$cve_ent)}
sandwich <- function(X,y,state){
  Q <- qr(X);stopifnot(Q$rank==ncol(X));beta<-qr.coef(Q,y);u<-as.numeric(y-X%*%beta)
  H<-solve(crossprod(X));S<-rowsum(X*u,as.character(state),reorder=FALSE);G<-nrow(S)
  list(beta=beta,V=G/(G-1)*H%*%crossprod(S)%*%H,G=G)
}
audit_boot <- function(bt,key,point=NULL,row_p=NULL){
  if(is.null(bt))return(invisible(NULL))
  if(!is.null(bt$boot_iter)){
    vals<-abs(bt$t_boot);obs<-abs(bt$t_stat);tol<-1e-8*(1+obs);deg<-all(is.finite(vals)) && diff(range(vals))<=tol
    check(paste0(key,"/boot_draws"),bt$boot_iter==9999L && length(vals)==9999L && all(is.finite(vals)) &&
      bt$type=="webb" && isTRUE(bt$impose_null) && bt$clustid=="cve_ent","All9999restrictedWebb state draws are stored and finite.")
    pp<-mean(vals>obs)
    check(paste0(key,"/boot_package_tail"),same(pp,as.numeric(bt$p_val),1e-12),"Package strict-tail p reconstructed from saved t draws.")
    if(!is.null(point))check(paste0(key,"/boot_target"),same(point,as.numeric(bt$point_estimate)),"Bootstrap targets the same point contrast.")
    if(!is.null(row_p))check(paste0(key,"/boot_raw_result"),same(row_p,as.numeric(bt$p_val),1e-12),"ImmutableRDS retains package p before86audits degeneracy.")
    boot_diagnostics[[length(boot_diagnostics)+1L]] <<- data.table(test_key=key,B=length(vals),observed_abs_t=obs,
      abs_t_span=diff(range(vals)),tolerance=tol,degenerate_abs_t=deg,tied_draws=sum(abs(vals-obs)<=tol),
      p_package=pp,p_gt_tolerance=mean(vals>obs+tol),p_ge_tolerance=mean(vals>=obs-tol))
  }else{
    joint_bootstrap_count <<- joint_bootstrap_count + 1L
    ok<-bt$status=="ok"
    check(paste0(key,"/pretest_draws"),bt$B==9999L && if(ok) bt$finite_draws==9999L && bt$invalid_draws==0L &&
      length(bt$max_t_boot)==9999L && all(is.finite(bt$max_t_boot)) &&
      same(bt$p_value,(1+sum(bt$max_t_boot>=bt$max_t))/10000,1e-12) else is.na(bt$p_value),
      "Jointmax-|t| p independently reconstructed; failures have unavailable p and no discarded draws.")
  }
}
for(file in files){
  b<-readRDS(file);key<-paste(b$sample_id,b$window_id,b$outcome,sep="/")
  pre<-2018:2020;post<-switch(b$window_id,full=2021:2024,early_2021=2021L,late_2022_2024=2022:2024)
  yy<-c(pre,post)
  selected<-members[sample_id==b$sample_id];d<-panel[cvegeo %in% selected$cvegeo & year %in% yy];setorder(d,cvegeo,year)
  check(paste0(key,"/sample_window"),identical(as.integer(b$pre_years),as.integer(pre)) &&
    identical(as.integer(b$post_years),as.integer(post)) && setequal(b$sample_units$cvegeo,selected$cvegeo) &&
    nrow(d)==nrow(selected)*length(c(pre,post)) && all(d$included_fe & d$past_only==0 & d$cve_ent!="09"),
    "Actual sample and calendar window equal the prespecified membership.")
  for(p in names(b$signature$sha256))check(paste0(key,"/signature/",basename(p)),file.exists(p)&&identical(hash(p),unname(b$signature$sha256[[p]])),
    "Current saved input, plan and source signatures match the fitted bundle.")
  u<-unique(d[,c("cvegeo","treated","dose",covars),with=FALSE])
  for(j in seq_along(covars)){
    mu<-u[treated==1,mean(get(covars[j]))];ss<-sd(u[[covars[j]]])
    check(paste0(key,"/scale/",covars[j]),same(mu,b$centers[[j]])&&same(ss,b$scales[[j]])&&ss>0,"Independent treated mean and all-selected-unit SD.")
    set(d,j=zvars[j],value=(d[[covars[j]]]-mu)/ss)
  }
  md<-u[treated==1,mean(dose)]
  check(paste0(key,"/dose"),same(md,b$mean_positive_dose)&&all(d[treated==0,dose]==0)&&all(d[treated==1,dose]>0),"Immutable dose and within-sample centering.")
  d$intensity<-d$treated*(d$dose-md);d$y<-as.numeric(d[[b$outcome]]);d$post_treated<-d$treated*as.integer(d$year %in% post)
  for(tr in c("treated","intensity"))for(zz in zvars)set(d,j=paste(tr,zz,sep="_"),value=d[[tr]]*d[[zz]])
  check(paste0(key,"/unique_results"),!anyDuplicated(b$results[,.(family,spec_id,contrast)]),"Unique stored result keys.")
  bad<-b$results[status!="estimated"]
  check(paste0(key,"/failed_inference"),!nrow(bad)||all(is.na(bad$estimate)&is.na(bad$std_error)&is.na(bad$p_value)),
    "Nonconvergent and degenerate fits retain no inferential estimates.")
  for(name in grep("^(Wooldridge_|binary_DiD_)",names(b$fits),value=TRUE)){
    z<-b$fits[[name]];if(is.null(z))next;pref<-paste(key,name,sep="/")
    idx<-match(paste(z$municipality,z$year),paste(d$cvegeo,d$year));qd<-d[idx]
    check(paste0(pref,"/rows"),!anyNA(idx)&&!anyDuplicated(idx)&&length(idx)==nrow(d),"Every selected municipal-year occurs exactly once.")
    terms<-colnames(z$X);rx<-matrix(NA_real_,nrow(qd),length(terms),dimnames=list(NULL,terms))
    for(j in seq_along(terms)){
      v<-terms[j]
      if(v=="cohort_trend")rx[,j]<-qd$treated*(qd$year-2020L)
      else if(v=="post_treated")rx[,j]<-qd$post_treated
      else{basis<-sub("_y[0-9]{4}$","",sub("^(effect|control)_","",v));yr<-as.integer(sub(".*_y","",v));rx[,j]<-qd[[basis]]*(qd$year==yr)}
    }
    check(paste0(pref,"/design"),same(as.numeric(within(rx,qd)),as.numeric(z$X),1e-7)&&same(as.numeric(within(qd$y,qd)),z$y,1e-7),
      "Independent raw regressors and balanced municipality/state-year projection reproduce storedX/y.")
    alg<-sandwich(z$X,z$y,z$state)
    check(paste0(pref,"/QR"),same(alg$beta,coef(z$fit),1e-7),"IndependentQR coefficients.")
    check(paste0(pref,"/CRV1"),same(as.numeric(alg$V),as.numeric(vcov(z$fit)),1e-6),"IndependentG/(G-1)state score sandwich.")
    isw<-startsWith(name,"Wooldridge_")
    rr<-if(isw)b$results[family=="Wooldridge"&spec_id==sub("^Wooldridge_","",name)] else b$results[family=="binary_DiD"]
    Cmat<-if(isw)z$contrasts else matrix(as.numeric(terms=="post_treated"),1L,dimnames=list("post_minus_pre",terms))
    for(cn in rownames(Cmat)){
      C<-Cmat[cn,];point<-as.numeric(C%*%alg$beta);se<-sqrt(as.numeric(C%*%alg$V%*%C));r<-rr[contrast==cn]
      check(paste0(pref,"/contrast/",cn),nrow(r)==1L && if(r$status=="estimated")same(point,r$estimate)&&same(se,r$std_error)&&
        same(r$ci_low,point-qt(.975,alg$G-1)*se)&&same(r$ci_high,point+qt(.975,alg$G-1)*se)&&same(r$p_value,2*pt(-abs(point/se),alg$G-1),1e-10)
        else !is.finite(se)||se<=0,"Contrast point,SE,t(G-1)interval and nativep reconstructed.")
      bt<-if(isw)z$boots[[cn]] else z$boot
      audit_boot(bt,paste(pref,cn,sep="/"),if(r$status=="estimated")point else NULL,if(r$status=="estimated")r$wild_p else NULL)
    }
    if(isw&&"post_minus_pre" %in% rownames(Cmat))check(paste0(pref,"/window_weights"),
      same(Cmat["post_minus_pre",],colMeans(Cmat[as.character(post),,drop=FALSE])-colSums(Cmat[c("2018","2019"),,drop=FALSE])/3,1e-12),
      "Normalized2020 remains in the three-year prior mean.")
    if(isw&&"late_minus_2021" %in% rownames(Cmat))check(paste0(pref,"/late_weights"),
      same(Cmat["late_minus_2021",],colMeans(Cmat[as.character(2022:2024),,drop=FALSE])-Cmat["2021",],1e-12),"Direct late-minus2021contrast with joint covariance.")
    if(isw)for(nm in grep("^pre_",names(z$boots),value=TRUE))audit_boot(z$boots[[nm]],paste(pref,nm,sep="/"))
  }
  if(!is.null(b$fits$CGBS)){
    z<-b$fits$CGBS;before<-pre;after<-post
    cc<-d[,.(change=mean(y[year %in% after])-mean(y[year %in% before])),by=.(cvegeo,treated)]
    oracle<-cc[treated==1,mean(change)]-cc[treated==0,mean(change)]
    check(paste0(key,"/CGBS_oracle"),same(oracle,z$summary$overall_att),"CCK scalar aggregate equals independent mean-change contrast.")
    check(paste0(key,"/CGBS_dose"),nrow(z$two_period)==2*nrow(selected)&&
      all(z$two_period[,.(n=uniqueN(period),d=uniqueN(D)),by=id][,n==2 & d==1])&&setequal(z$collapsed$cvegeo,selected$cvegeo),"Two periods, immutable dose, common sample.")
  }
  for(nm in c("CGBS_aggregate_state","capture_gap_state")){
    z<-b$fits[[nm]];if(is.null(z))next
    before<-if(nm=="capture_gap_state")2021L else pre;after<-if(nm=="capture_gap_state")2022:2024 else post
    cc<-d[,.(change=mean(y[year %in% after])-mean(y[year %in% before])),by=.(cvegeo,cve_ent,treated)]
    cc<-cc[match(z$municipality,cvegeo)];oracle<-cc[treated==1,mean(change)]-cc[treated==0,mean(change)]
    X<-cbind("(Intercept)"=1,treated=cc$treated);alg<-sandwich(X,cc$change,cc$cve_ent);r<-b$results[family==nm];se<-sqrt(alg$V[2,2])
    check(paste0(key,"/",nm,"/oracle"),same(z$y,cc$change)&&same(as.numeric(z$X),as.numeric(X))&&same(coef(z$fit)[["treated"]],oracle)&&same(r$estimate,oracle),
      "Same unconditional point; state inference changes uncertainty, not the estimand.")
    check(paste0(key,"/",nm,"/CRV1"),same(as.numeric(alg$V),as.numeric(vcov(z$fit)),1e-7)&&same(r$std_error,se)&&
      same(r$ci_low,oracle-qt(.975,alg$G-1)*se)&&same(r$ci_high,oracle+qt(.975,alg$G-1)*se),"Independent scalar state sandwich andt interval.")
    audit_boot(z$boot,paste(key,nm,"post_minus_pre",sep="/"),oracle,r$wild_p)
  }
  if(nrow(b$leave_one_state)){
    before<-pre;after<-post;cc<-d[,.(delta=mean(y[year %in% after])-mean(y[year %in% before])),by=.(cvegeo,cve_ent,treated)]
    for(st in b$leave_one_state$removed_state){q<-cc[cve_ent!=st];oracle<-q[treated==1,mean(delta)]-q[treated==0,mean(delta)]
      check(paste0(key,"/leave_state/",st),same(oracle,b$leave_one_state[removed_state==st,estimate]),"Independent leave-one-state descriptive aggregate.")}
  }
  if(!is.null(b$fits$PPML)){
    f<-b$fits$PPML;obs<-fixest::obs(f);retained<-d[obs];r<-b$results[family=="PPML"]
    check(paste0(key,"/PPML_retained"),length(obs)==nobs(f)&&!anyDuplicated(obs)&&all(obs %in% seq_len(nrow(d)))&&
      all(r$nobs==nrow(retained))&&all(r$municipalities==uniqueN(retained$cvegeo))&&
      all(is.na(r$states)|r$states==uniqueN(retained$cve_ent))&&all(is.na(r$recipients)|r$recipients==uniqueN(retained[treated==1,cvegeo])),
      "PPML counts use all observation-selection steps; legacy unavailable counts remainNA.")
    check(paste0(key,"/PPML_convergence"),isTRUE(f$convStatus)||all(r$status=="not_converged"&is.na(r$estimate)&is.na(r$p_value)),"Nonconvergence is explicit and inferential output unavailable.")
  }
}
# Reproduce the three degenerate distributions by drawing restricted residuals
# and re-estimating coefficient and state sandwich in every draw. This is an
# independent numerical diagnostic, not a substitute inferential estimator.
manual <- list()
for(o in c("mayor_attacks","mayor_murders","mayor_attacks_any_category")){
  f <- file.path(base,"matched_state/full/fits",paste0(o,".rds"))
  if(!file.exists(f))next
  dd <- readRDS(f)$fits$CGBS_aggregate_state$collapsed
  X <- cbind(1,dd$treated);H <- solve(crossprod(X));g <- match(dd$cve_ent,unique(dd$cve_ent));G <- max(g)
  stat <- function(ys){be<-as.numeric(H%*%crossprod(X,ys));u<-as.numeric(ys-X%*%be);S<-rowsum(X*u,g)
    V<-G/(G-1)*H%*%crossprod(S)%*%H;be[2]/sqrt(V[2,2])}
  set.seed(20261027)
  weights <- matrix(sample(c(-sqrt(1.5),-1,-sqrt(.5),sqrt(.5),1,sqrt(1.5)),G*9999L,replace=TRUE),G,9999L)
  null_mean <- mean(dd$delta);null_residual <- dd$delta-null_mean
  tb <- vapply(seq_len(9999L),function(k)stat(null_mean+null_residual*weights[g,k]),numeric(1))
  observed <- stat(dd$delta);tol <- 1e-8*(1+abs(observed))
  manual[[o]] <- data.table(outcome=o,observed_t=observed,manual_abs_min=min(abs(tb)),manual_abs_max=max(abs(tb)),
    manual_abs_sd=sd(abs(tb)),ties=sum(abs(abs(tb)-abs(observed))<=tol),B=9999L,
    manual_strict_p=mean(abs(tb)>abs(observed)),manual_inclusive_tolerant_p=mean(abs(tb)>=abs(observed)-tol),
    nonzero_change_states=uniqueN(dd[delta!=0,cve_ent]),seed=20261027L)
  check(paste0("manual_bootstrap/",o),diff(range(abs(tb)))<=tol && manual[[o]]$ties==9999L && manual[[o]]$nonzero_change_states==1L,
    "Independent restricted Webb simulation confirms constant absolute t and only one state with nonzero changes.")
}
fwrite(rbindlist(manual),file.path(out,"manual_degenerate_bootstrap.csv"))
holm <- function(p,n){ans<-rep(NA_real_,length(p));ii<-which(is.finite(p));ii<-ii[order(p[ii],method="radix")]
  if(length(ii))ans[ii]<-pmin(1,cummax((n-seq_along(ii)+1)*p[ii]));ans}
summary_names <- c("all_estimates.csv","primary_references.csv","temporal_references.csv","composition_references.csv","capture_gap_references.csv","bootstrap_audit.csv")
summary_present <- all(file.exists(file.path(base,summary_names)))
check("summary_inventory",partial||summary_present,"Final validation requires all86summary tables and the bootstrap audit.")
if(summary_present){
  estimates<-fread(file.path(base,"all_estimates.csv"));ba<-fread(file.path(base,"bootstrap_audit.csv"))
  check("bootstrap_degeneracy_audit",sum(ba$degenerate_abs_t)==3L && all(ba$B==9999L & ba$finite_draws) &&
    all(ba$degenerate_abs_t==(ba$finite_draws & ba$abs_t_span<=1e-8*(1+ba$observed_abs_t))),
    "Uniform numerical-degeneracy rule identifies exactly three uninformative state-aggregate distributions.")
  deg<-estimates[bootstrap_status=="degenerate_abs_t_distribution"]
  check("degenerate_p_unavailable",nrow(deg)==3L&&all(is.na(deg$wild_p)&is.na(deg$p_declared))&&all(is.finite(deg$p_package)),
    "Strict package p is preserved; degenerate bootstrap inference becomesNA before multiplicity correction.")
  expected_p<-ifelse(estimates$family %in% c("Wooldridge","binary_DiD","CGBS_aggregate_state","capture_gap_state"),estimates$wild_p,estimates$p_value)
  check("declared_p",same(estimates$p_declared,expected_p,1e-12),"Declared inference follows the prespecified method without fallback to a smaller nativep.")
  blocks<-split(estimates[outcome %in% main],by=c("sample_id","window_id","family","spec_id","contrast"),keep.by=TRUE)
  for(i in seq_along(blocks))check(paste0("Holm4/",i),same(blocks[[i]]$p_holm_outcomes,holm(blocks[[i]]$p_declared,4L),1e-12),"Four planned outcomes remain the denominator, even when unavailable.")
  pp<-fread(file.path(base,"primary_references.csv"));mm<-pp[sample_id=="matched_state"]
  check("reference_grid",nrow(pp)==24L&&nrow(mm)==8L&&all(pp[, .N,by=.(sample_id,outcome)]$N==2L),"Three samples times four outcomes times two reference models.")
  check("Holm24",same(pp$p_holm_24,holm(pp$p_declared,24),1e-12),"Independent24-testHolm.")
  check("Holm8_matched",same(mm$p_holm_matched_8,holm(mm$p_declared,8),1e-12),"Independent8-testHolm retains failed tests in planned family size.")
  tt<-fread(file.path(base,"temporal_references.csv"));mm<-tt[sample_id=="matched_state"]
  check("Holm6_temporal",nrow(tt)==12L&&nrow(mm)==6L&&same(mm$p_holm_matched_temporal_6,holm(mm$p_declared,6),1e-12),"Six matched temporal references among12reported comparisons.")
  cc<-fread(file.path(base,"composition_references.csv"))
  check("Holm8_composition",nrow(cc)==8L&&same(cc$p_holm_composition_8,holm(cc$p_declared,8),1e-12),"Two compositions times two models times two samples.")
  gg<-fread(file.path(base,"capture_gap_references.csv"))
  check("Holm4_gap",nrow(gg)==4L&&same(gg$p_holm_capture_gap_4,holm(gg$p_declared,4),1e-12),"Four late-minus2021diagnostics.")
}
tab<-rbindlist(checks);fwrite(tab,file.path(out,"independent_validation_checks.csv"))
fwrite(rbindlist(boot_diagnostics),file.path(out,"independent_bootstrap_checks.csv"))
summary<-list(partial=partial,planned_bundles=20L,inspected_bundles=length(files),pending_bundles=setdiff(expected$path,rel),
  summary_tables_checked=summary_present,checks=nrow(tab),passed=sum(tab$passed),failed=tab[passed==FALSE,check],
  protected_files=length(protected),scalar_bootstrap_distributions=length(boot_diagnostics),joint_pretest_distributions=joint_bootstrap_count,
  raw_sha256=hash(raw_path),validator_sha256=hash("Codigo/tests/14_validate_veb_comparability.R"))
write_json(summary,file.path(out,"independent_validation_summary.json"),auto_unbox=TRUE,pretty=TRUE)
cat(toJSON(summary,auto_unbox=TRUE,pretty=TRUE),"\n")
if(any(!tab$passed))stop("Independent validation failed; inspect independent_validation_checks.csv.",call.=FALSE)

