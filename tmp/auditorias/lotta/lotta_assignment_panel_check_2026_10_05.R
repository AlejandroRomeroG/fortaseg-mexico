library(data.table)
library(arrow)
library(jsonlite)
rd <- as.data.table(read_parquet('Datos/model_inputs/fortaseg_population_rd_rule_year_panel.parquet'))
elig <- as.data.table(read_parquet('Datos/processed/fortaseg/fortaseg_eligibility_reconstruction_municipality_year.parquet'))
alloc <- as.data.table(read_parquet('Datos/processed/fortaseg/fortaseg_allocations_municipality_year.parquet'))
wd <- as.data.table(read_parquet('Datos/model_inputs/rd_withdrawal_2021_panel.parquet', col_select=c('cvegeo','year','population_fixed','running_2020','receipt_2020','allocation_2020','running_2019','score_2019_source','score_2020_source')))
stopifnot(!anyDuplicated(rd[,.(cvegeo,rule_year)]), nrow(rd)==4914, all(is.finite(rd$population)), all(rd$received_fortaseg==(rd$amount_nominal>0)), all(rd$running_population==rd$population-100000))
schema <- rbindlist(lapply(names(rd),function(v) data.table(variable=v,class=paste(class(rd[[v]]),collapse=','),missing=sum(is.na(rd[[v]])))))
counts <- rd[,.(n=.N,assigned=sum(received_fortaseg),min_population=min(population),max_population=max(population),unique_population=uniqueN(population)),by=.(rule_year,above_100k)]
support <- rbindlist(lapply(c(10000,15000,20000,30000,45000,50000,75000),function(h)rd[abs(running_population)<h,.(h=h,n=.N,assigned=sum(received_fortaseg),rate=mean(received_fortaseg),unique_score=uniqueN(running_population)),by=.(rule_year,above_100k)]))
bins <- rbindlist(lapply(c(5000,10000),function(w)rd[population>=50000 & population<150000,.(width=w,n=.N,assigned=sum(received_fortaseg),rate=mean(received_fortaseg)),by=.(rule_year,lower=floor(population/w)*w)]))
setorder(bins,rule_year,width,lower)
bins[,`:=`(previous_rate=shift(rate),rate_change=rate-shift(rate)),by=.(rule_year,width)]
allocation_summary <- alloc[,.(n=.N,municipalities=uniqueN(cvegeo),amount_types=paste(sort(unique(amount_type)),collapse=';'),amount_missing=sum(is.na(amount_nominal)),modified_finite=sum(is.finite(amount_modified)),committed_finite=sum(is.finite(amount_committed)),accrued_finite=sum(is.finite(amount_accrued)),paid_finite=sum(is.finite(amount_paid))),by=year]
history <- dcast(alloc[,.(amount=sum(amount_nominal,na.rm=TRUE)),by=.(cvegeo,year)],cvegeo~year,value.var='amount',fill=0)
history <- merge(unique(rd[,.(cvegeo)]),history,by='cvegeo',all.x=TRUE)
for(y in as.character(2016:2020)) set(history,which(is.na(history[[y]])),y,0)
history[,pattern:=apply((.SD>0)*1L,1,paste0,collapse=''),.SDcols=as.character(2016:2020)]
history_patterns <- history[,.N,by=pattern][order(-N)]
hist_local <- merge(rd,history[,.(cvegeo,pattern)],by='cvegeo')
local_history <- hist_local[abs(running_population)<30000,.(n=.N,assigned=sum(received_fortaseg)),by=.(rule_year,above_100k,pattern)][order(rule_year,above_100k,pattern)]
transition <- dcast(rd,cvegeo~rule_year,value.var=c('above_100k','received_fortaseg','population'))
transition_counts <- transition[,.N,by=.(above_100k_2019,above_100k_2020,received_fortaseg_2019,received_fortaseg_2020)]
special_2019 <- elig[rule_year==2019,.(n=.N,assigned=sum(observed_recipient),below100k=sum(criterion_population_100k==0L)),by=.(criterion_2019_mf,criterion_2019_mpto,criterion_2019_met)][order(-n)]
eligibility_missing <- elig[,lapply(.SD,function(x)sum(is.na(x))),by=rule_year]
withdrawal_check <- data.table(rows=nrow(wd),keys=uniqueN(wd$cvegeo),years=paste(range(wd$year),collapse=':'),fixed_assignment_rows=nrow(unique(wd[,!'year'])),duplicate_keys=anyDuplicated(wd[,.(cvegeo,year)]))
z <- merge(unique(wd[,!'year']),rd[rule_year==2020],by='cvegeo')
stopifnot(nrow(z)==2457,all(z$population_fixed==z$population),all(z$running_2020==z$running_population),all(z$receipt_2020==z$received_fortaseg),all(z$allocation_2020==z$amount_nominal))
result <- list(schema=schema,counts=counts,support=support,bins=bins,allocation_summary=allocation_summary,history_patterns=history_patterns,local_history=local_history,transitions=transition_counts,special_2019=special_2019,eligibility_missing=eligibility_missing,withdrawal_check=withdrawal_check)
write_json(result,'tmp/auditorias/lotta/lotta_assignment_panel_check_2026_10_05.json',dataframe='rows',pretty=TRUE,na='null',digits=15)
for (name in c('counts','support','allocation_summary','history_patterns','transitions','special_2019','withdrawal_check')) {cat('\n',name,'\n'); print(result[[name]])}
cat('\nbins_10k\n');print(bins[width==10000])
cat('\nlocal_history\n');print(local_history)
