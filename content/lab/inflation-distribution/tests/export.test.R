# Offline tests for the schema 2 exporter. Run from the repo root:
#   Rscript content/lab/inflation-distribution/tests/export.test.R
# Pure-logic tests use synthetic measures. Integration tests use the saved PCE and CPI runs
# (the CPI run is accepted through the run guard: stale only for an input the exporter does not read).
suppressPackageStartupMessages({library(dplyr);library(readr);library(jsonlite);library(digest)})
source('content/lab/inflation-distribution/R/export.R')
expect_error<-function(expr,pattern) {e<-tryCatch({force(expr);NULL},error=identity);stopifnot(inherits(e,'error'),grepl(pattern,conditionMessage(e)))}
near<-function(a,b,tol=1e-12) isTRUE(all(abs(a-b)<tol))

# ---- synthetic measure: three items, 14 months, CPI-style (adjusted + unadjusted) -----------------
months<-seq(as.Date('2020-01-01'),by='month',length.out=14); labs<-month_label(months)
mk<-function(g,base=100) base*(1+g)^(seq_along(months)-1)
syn<-function(offset=0L,rule='cpi') {
  idx<-list(UA=mk(.01),UB=mk(.02),UC=mk(0),SA=mk(.01),SB=mk(.02),SH=mk(.01),UH=mk(.01))
  items<-data.frame(id=c('A','B','C','H'),code=c('A','B','C','H'),name=c('a','b','c','all'),kind=c('stratum','stratum','stratum','headline'),
    line=NA_integer_,unadjusted=c('UA','UB','UC','UH'),adjusted=c('SA','SB',NA,'SH'),stringsAsFactors=FALSE)
  list(months=labs,items=items,index=idx,weights=list(A=rep(50,14),B=rep(30,14),C=rep(20,14)),weight_total=rep(100,14),
    headline=list(id='H',unadjusted='UH',adjusted='SH'),series_rule=rule,weight_units='test',weight_offset=offset,reference_month=tail(labs,1))
}
m<-syn()
d13<-months[13]

# Exact calendar endpoints and the annualization formula, all four windows.
for(k in WINDOWS) {
  s<-slice_items(m,d13,k); a<-s$items[s$items$item=='A',]
  stopifnot(near(a$rate,1.01^12-1), near(s$items$rate[s$items$item=='C'],0))
}
stopifnot(near(index_rate(110,100,6),1.1^2-1), near(index_rate(110,100,12),0.1))

# Series type: CPI 12-month uses unadjusted for every item; 1/3/6 use adjusted where published, else unadjusted.
s12<-slice_items(m,d13,12)$items; stopifnot(all(s12$series=='unadjusted'))
s1<-slice_items(m,d13,1)$items; stopifnot(identical(s1$series[match(c('A','B','C'),s1$item)],c('adjusted','adjusted','unadjusted')))
# PCE-style single series rule always reads the adjusted column.
mp<-syn(rule='single'); mp$items$adjusted[3]<-'UC'; stopifnot(all(slice_items(mp,d13,12)$items$series=='adjusted'))

# Weights: base-period (t-k) share, renormalized over included items; offset shifts the weight month.
m2<-syn(); m2$weights$A<-c(rep(10,6),rep(50,8)); m2$weights$B<-rep(30,14); m2$weights$C<-rep(20,14)
s<-slice_items(m2,d13,6)               # base month = index 7 -> weight 50
stopifnot(near(s$items$base_weight[s$items$item=='A'],50), near(sum(s$items$weight),1))
s<-slice_items(m2,months[12],6)        # base month = index 6 -> weight 10
stopifnot(near(s$items$base_weight[s$items$item=='A'],10), near(s$items$weight[s$items$item=='A'],10/60))
s<-slice_items(m2,months[12],6,weight_offset=1L)   # weight dated t-k+1 = index 7 -> 50
stopifnot(near(s$items$base_weight[s$items$item=='A'],50))

# A missing denominator is never replaced by an earlier observed row; the item drops, weights renormalize.
g<-syn(); g$index$UA[g$months=='2020-10']<-NA; g$index$SA[g$months=='2020-10']<-NA
s<-slice_items(g,d13,3); stopifnot(!'A'%in%s$items$item, near(sum(s$items$weight),1))
s<-slice_items(g,d13,1); stopifnot('A'%in%s$items$item)
# CPI: adjusted endpoint missing falls back to unadjusted when that is published.
g<-syn(); g$index$SA[g$months=='2020-10']<-NA
s<-slice_items(g,d13,3)$items; stopifnot(s$series[s$item=='A']=='unadjusted')
# Nonpositive, missing or non-finite endpoints, and missing weights, exclude the item.
g<-syn(); g$index$UC[13]<-0; stopifnot(!'C'%in%slice_items(g,d13,1)$items$item)
g<-syn(); g$weights$B[7]<-NA; stopifnot(!'B'%in%slice_items(g,d13,6)$items$item)
g<-syn(); g$weights$B[7]<-0; stopifnot(!'B'%in%slice_items(g,d13,6)$items$item)
# Months outside the grid give an empty slice rather than a positional lag.
stopifnot(nrow(slice_items(m,months[3],6)$items)==0, nrow(slice_items(m,as.Date('2022-01-01'),1)$items)==0)

# 90% floor: unavailable when covered base-period weight is below 90% of the total.
g<-syn(); g$weights$A<-rep(5,14); r<-slice_reference(g,d13,1); stopifnot(near(r$covered_weight_share,.55),!r$available)
g<-syn(); g$index$UB[13]<-NA; g$index$SB[13]<-NA; r<-slice_reference(g,d13,1); stopifnot(near(r$covered_weight_share,.70),!r$available)
r<-slice_reference(m,d13,1); stopifnot(near(r$covered_weight_share,1),r$available,r$n_items==3)
stopifnot(!slice_reference(m,months[2],12)$available, slice_reference(m,months[2],12)$n_items==0)

# Summary statistics on a hand-built slice (rates .01,.02,0 with weights .5,.3,.2).
r<-slice_reference(m,d13,12,threshold=0.1)
stopifnot(near(r$weighted_mean,.5*(1.01^12-1)+.3*(1.02^12-1)),near(r$weighted_median,1.01^12-1))
r<-slice_reference(m,d13,12,threshold=0.2); stopifnot(r$n_above==1, near(r$weight_share_above,.3))   # only B (26.8%)
stopifnot(near(weighted_median(c(1,2,3,4),c(.25,.25,.25,.25)),2), near(weighted_median(c(3,1,2),c(.2,.5,.3)),1))
stopifnot(near(weighted_trimmed_mean(c(1,2,3,4),rep(.25,4),0),2.5), near(weighted_trimmed_mean(c(1,2,3,4),rep(.25,4),.25),2.5),
          near(weighted_trimmed_mean(c(1,2,3,4),rep(.25,4),.125),2.5), near(weighted_trimmed_mean(c(1,100,3),c(.2,.2,.6),.2),3))
# Histogram: counts and weight shares reconcile, bins are [lo, hi).
h<-r$histogram; stopifnot(sum(h$count)==3, near(sum(h$weight_share),1))
# Annualized 1-month rates: A 12.7%, B 26.8%, C 0. Edges (-Inf,0,.01,Inf): C in [0,.01), A and B in [.01,Inf).
stopifnot(identical(slice_reference(syn(),d13,1,edges=c(-Inf,0,.01,Inf))$histogram$count,c(0L,1L,2L)))

# JSON round trip preserves the model exactly (nulls <-> NA).
mj<-m; mj$index$UA[2]<-NA; back<-model_from_json_list(jsonlite::fromJSON(jsonlite::toJSON(model_to_json_list(mj),digits=NA,auto_unbox=TRUE,na='null'),simplifyVector=FALSE))
stopifnot(identical(back$months,mj$months),near(back$index$UA[-2],mj$index$UA[-2]),is.na(back$index$UA[2]),
          identical(back$items$id,mj$items$id),identical(back$items$adjusted,mj$items$adjusted),back$weight_offset==mj$weight_offset)

# CPI leaf rule on a synthetic weight table.
w<-data.frame(item_code=c('SEAA','SEAA01','SEAA02','SEAB','SEHC','SEHC01','SEHP01','SEEEC','SA0','SEAA','SEAA01'),
  item_name='x',date=as.Date(c(rep('2020-01-01',9),'2020-02-01','2020-02-01')),weight=c(1,.6,.3,.5,25.8,24.9,.2,.7,100,1,.6))
lv<-cpi_leaves(w); jan<-lv$item_code[lv$date=='2020-01-01']
stopifnot(setequal(jan,c('SEAA01','SEAA02','SEAB','SEHC','SEHP01')))      # class w/ strata dropped; OER class kept; SEEEC, SA0 dropped
stopifnot(setequal(lv$item_code[lv$date=='2020-02-01'],'SEAA01'))
w$weight[w$item_code%in%c('SEAA01','SEAA02')&w$date==as.Date('2020-01-01')]<-NA   # no weighted stratum -> class is a leaf again
stopifnot('SEAA'%in%cpi_leaves(w)$item_code[cpi_leaves(w)$date=='2020-01-01'])

# ---- whole-month weight gap: fall back to the latest EARLIER month with weights -------------------------
gm<-syn(); gm$weight_total[6:7]<-NA; for(i in c('A','B','C')) gm$weights[[i]][6:7]<-NA   # months 6 and 7 have no weights at all
s<-slice_reference(gm,months[12],6)          # requested weight month = idx 6 (absent) -> use idx 5, never idx 8
stopifnot(s$weight_month==labs[5], s$weight_month_requested==labs[6], s$weight_fallback, s$available, s$n_items==3)
gm$weights$A[5]<-11; gm$weights$A[8]<-999    # the earlier month is used; a later month is never looked at
s<-slice_items(gm,months[12],6); stopifnot(near(s$items$base_weight[s$items$item=='A'],11), s$ctx$weight_month==labs[5])
s<-slice_reference(gm,months[13],6,weight_offset=1L)   # requested idx 8 exists -> no fallback
stopifnot(!s$weight_fallback, s$weight_month==labs[8])
gm2<-syn(); gm2$weight_total[1:7]<-NA; for(i in c('A','B','C')) gm2$weights[[i]][1:7]<-NA   # nothing earlier to use
s<-slice_reference(gm2,months[12],6); stopifnot(!s$available,s$n_items==0,is.na(s$weight_month))
# One item missing INSIDE a month that has weights is excluded, not replaced from an earlier month.
gi<-syn(); gi$weights$B[7]<-NA; s<-slice_reference(gi,d13,6); stopifnot(!s$weight_fallback, !'B'%in%s$items$item, s$weight_month==labs[7])
# A fallback slice with prices missing at the base is still unavailable.
gp<-syn(); gp$weight_total[6]<-NA; gp$index$UA[6]<-NA; gp$index$SA[6]<-NA; gp$index$UB[6]<-NA; gp$index$SB[6]<-NA
s<-slice_reference(gp,months[12],6); stopifnot(s$weight_fallback, !s$available)

# ---- run guard: stale only when every missing required input is one the exporter does not read ----------
mf<-function(status='stale',missing=character(),rehearsal=FALSE,flags=TRUE,id='r1') {
  nm<-c('index_sa','index_nsa','weight_1m','weight_12m','effect_1m_sa','effect_12m_nsa')
  list(run_id=id,status=status,rehearsal=rehearsal,verification=list(replay_from_raw_matches=flags,saved_table_reloads_identically=flags),
    inputs=lapply(nm,function(i) list(input=i,required=i!='weight_12m',present=!i%in%missing)))
}
stopifnot(identical(check_run_manifest(mf('complete'),'cpi','r1'),character()))
t<-suppressMessages(check_run_manifest(mf('stale','effect_12m_nsa'),'cpi','r1')); stopifnot(identical(t,'effect_12m_nsa'))
t<-suppressMessages(check_run_manifest(mf('stale',c('effect_12m_nsa','effect_1m_sa')),'cpi','r1')); stopifnot(setequal(t,c('effect_12m_nsa','effect_1m_sa')))
msgs<-character(); invisible(withCallingHandlers(check_run_manifest(mf('stale','effect_12m_nsa'),'cpi','r1'),message=function(e){msgs<<-c(msgs,conditionMessage(e));invokeRestart('muffleMessage')}))
stopifnot(any(grepl('RUN GUARD',msgs)&grepl('effect_12m_nsa',msgs)))                                    # loud, names the input
for(bad in c('index_sa','index_nsa','weight_1m')) expect_error(check_run_manifest(mf('stale',c('effect_12m_nsa',bad)),'cpi','r1'),'complete')
expect_error(check_run_manifest(mf('stale',character()),'cpi','r1'),'complete')                        # stale for no named input: refuse
expect_error(check_run_manifest(mf('failed','effect_12m_nsa'),'cpi','r1'),'complete')
expect_error(check_run_manifest(mf('stale','effect_12m_nsa'),'pce','r1'),'complete')                    # no tolerance for PCE
expect_error(check_run_manifest(mf('stale','effect_12m_nsa',rehearsal=TRUE),'cpi','r1'),'complete')
expect_error(check_run_manifest(mf('stale','effect_12m_nsa',flags=FALSE),'cpi','r1'),'verification')
expect_error(check_run_manifest(mf('stale','effect_12m_nsa',id='other'),'cpi','r1'),'complete')

# ---- integration: saved runs ------------------------------------------------------------------------
root<-normalizePath('.'); piece<-'content/lab/inflation-distribution'
pce_id<-'run-20261111T052234Z-b2e7'; cpi_id<-'run-20261110T133246Z-19a4'
pce<-load_verified(root,'pce',pce_id)
P<-prepare_pce(pce)
stopifnot(sum(P$items$kind!='headline')==177, P$months[1]=='1976-01', tail(P$months,1)==pce$manifest$reference_month)
stopifnot(all(P$weight_offset==0L), length(P$weights)==177, all(vapply(P$index,length,1L)==length(P$months)))
# PCE 6/12-month rates come from exact 6/12-month indices (not the old buggy lag 3).
ref<-as.Date(paste0(tail(P$months,1),'-01')); id<-P$items$id[1]
for(k in c(6,12)) {
  s<-slice_items(P,ref,k)$items; n<-P$index[[id]][length(P$months)]; d<-P$index[[id]][length(P$months)-k]
  stopifnot(near(s$rate[s$item==id],(n/d)^(12/k)-1,1e-14))
}
# Dallas drift fails loudly instead of changing the basket.
bad<-tidyusmacro::dallasTrimPCEcomponents; bad$bea_label[1]<-'RENAMED'
expect_error(prepare_pce(pce,bad),'do not match')
# Repeated same-code table rows must agree before collapse.
i<-which(pce$tables$TableId=='U20404'&pce$tables$SeriesCode=='DCHCRG'&pce$tables$LineNo==397)[1]
pb<-pce; pb$tables$Value[i]<-pb$tables$Value[i]+1
expect_error(prepare_pce(pb),'appearances disagree')

# CPI run 19a4 is 'stale' only for effect_12m_nsa, which the exporter does not read: accepted by the run guard, loudly.
cpi<-suppressMessages(load_verified(root,'cpi',cpi_id))
stopifnot(identical(cpi$tolerated_inputs,'effect_12m_nsa'), identical(cpi$manifest$status,'stale'))
C<-prepare_cpi(cpi)
stopifnot(C$months[1]=='2011-03', tail(C$months,1)==cpi$manifest$reference_month, C$weight_offset==CPI_WEIGHT_OFFSET)
cv<-weight_coverage(C); cv<-cv[is.finite(cv$total),]
stopifnot(cv$month[1]=='2012-03', all(cv$leaf_weight<=cv$total+0.05), all(cv$remainder_share<=0.05))
# value_interp has no influence.
c2<-cpi; c2$cpi$value_interp<-pi; stopifnot(identical(prepare_cpi(c2)$index,C$index))
# Semiannual / M13 rows cannot leak in: shuffling their values changes nothing.
c3<-cpi; c3$cpi$value[c3$cpi$period=='M13'|!grepl('^M',c3$cpi$period)]<-1; stopifnot(identical(prepare_cpi(c3)$index,C$index))
# The October 2025 gap: prices are never bridged, but the weight month falls back to the latest earlier month with weights.
r<-slice_reference(C,as.Date('2026-09-01'),12); stopifnot(r$available,r$weight_fallback,r$weight_month=='2025-09',r$weight_month_requested=='2025-10',r$n_items>150)
r<-slice_reference(C,as.Date('2026-10-01'),12); stopifnot(!r$available,r$weight_month=='2025-09',r$weight_month_requested=='2025-11',r$covered_weight_share<0.9)  # prices missing at 2025-10
r<-slice_reference(C,as.Date('2026-10-01'),1); stopifnot(r$available,r$n_items>150,!r$weight_fallback)
r<-slice_reference(C,as.Date('2025-11-01'),1); stopifnot(!r$available)   # 2025-10 prices are almost entirely unpublished
# Slices recomputed from a JSON artifact equal slices from memory (what the page will rely on).
tmp<-tempfile(); dir.create(tmp); jsonlite::write_json(list(schema=SCHEMA_VERSION,measures=list(CPI=model_to_json_list(C))),file.path(tmp,'distribution.json'),digits=NA,auto_unbox=TRUE,na='null')
back<-read_artifact(tmp)$CPI
for(k in WINDOWS) { a<-slice_reference(C,as.Date('2026-08-01'),k); b<-slice_reference(back,as.Date('2026-08-01'),k)
  stopifnot(identical(a$n_items,b$n_items),near(a$weighted_mean,b$weighted_mean,1e-13),identical(a$histogram,b$histogram)) }

# ---- last-good pointer and CLI-visible behaviour of the exporter ------------------------------------
pointer<-Sys.readlink(file.path(piece,'data'))
expect_error(export_distribution(root,'run-does-not-exist',pce_id),'not found')
stopifnot(identical(Sys.readlink(file.path(piece,'data')),pointer), !dir.exists(file.path(piece,'.export-lock')))
# Full export into a scratch copy of the piece (never the real data pointer), through the real run guard.
scratch<-file.path(tempdir(),'piece'); dir.create(file.path(scratch,'artifacts'),recursive=TRUE)
file.copy(file.path(piece,'R'),scratch,recursive=TRUE); file.copy(file.path(piece,'support'),scratch,recursive=TRUE)
meta<-suppressMessages(export_distribution(root,cpi_id,pce_id,piece=scratch))
stopifnot(identical(unlist(meta$sources$CPI$tolerated_missing_inputs),'effect_12m_nsa'), identical(meta$sources$CPI$manifest_status,'stale'), length(meta$sources$PCE$tolerated_missing_inputs)==0)
art<-file.path(scratch,'data'); stopifnot(nzchar(Sys.readlink(art)),file.exists(file.path(art,'distribution.json')),meta$schema==2)
j<-fromJSON(file.path(art,'distribution.json'),simplifyVector=FALSE); stopifnot(j$schema==2,setequal(names(j$measures),c('CPI','PCE')))
stopifnot(!'rates'%in%names(j$measures$CPI))     # no precomputed rates in the artifact
exp<-read_artifact(art); a<-slice_reference(C,as.Date('2026-08-01'),3); b<-slice_reference(exp$CPI,as.Date('2026-08-01'),3)
stopifnot(near(a$weighted_mean,b$weighted_mean,1e-13), near(slice_reference(P,ref,12)$trimmed_mean,slice_reference(exp$PCE,ref,12)$trimmed_mean,1e-13))
cat('Schema 2 exporter tests passed: calendar endpoints, series type, base weights, 90% floor, statistics, histogram, leaf rule, PCE mapping, saved-run integration, round trip, last-good pointer.\n')
