suppressPackageStartupMessages({library(dplyr);library(readr);library(jsonlite);library(digest)})
source('content/lab/inflation-distribution/R/export.R')
expect_error<-function(expr,pattern) {e<-tryCatch({force(expr);NULL},error=identity);stopifnot(inherits(e,'error'),grepl(pattern,conditionMessage(e)))}
# Index-ratio baseline with exact calendar endpoints and all intended horizons.
dates<-seq(as.Date('2019-01-01'),as.Date('2021-01-01'),by='month')
x<-data.frame(id='a',date=dates,value=100*1.01^(seq_along(dates)-1))
categories<-data.frame(id='a')
r<-category_rates(x,categories,as.Date('2021-01-01'))
for(k in c(1,3,6,12))stopifnot(abs(r$rates[[as.character(k)]][[1]]-(1.01^12-1))<1e-12)
# A missing denominator is never replaced by an earlier observed row.
gap<-x[x$date!=as.Date('2020-10-01'),]
r<-category_rates(gap,categories,as.Date('2021-01-01'))
stopifnot(is.na(r$rates[['3']][[1]]),r$missing[['3']]==1,r$missing[['1']]==0)
# A missing numerator, or nonpositive published value, invalidates its category.
r<-category_rates(x,categories,as.Date('2021-02-01'));stopifnot(all(vapply(r$missing,function(z)z==1,logical(1))))
x$value[nrow(x)]<-0;r<-category_rates(x,categories,as.Date('2021-01-01'));stopifnot(r$missing[['1']]==1)
expect_error(category_rates(rbind(x,x[1,]),categories,dates[13]),'Duplicate')
# Full source evidence: unique approved CPI geography and verified PCE repeats.
root<-normalizePath('.')
cpi<-load_verified(root,'cpi','run-20261110T000531Z-b23d')
pce<-load_verified(root,'pce','run-20261111T052234Z-b2e7')
support<-'content/lab/inflation-distribution/support'
c<-prepare_cpi(cpi,support);p<-prepare_pce(pce,support)
stopifnot(nrow(c$categories)==140,nrow(p$categories)==126,length(c$structural_exclusions)==39,length(p$structural_exclusions)==5)
# Interpolated columns have no influence on this published-only transformation.
cpi$cpi$value_interp<-pi
stopifnot(identical(prepare_cpi(cpi,support)$index,c$index))
# Unexpected source membership drift fails instead of changing the basket.
bad<-cpi;bad$cpi$item_name[bad$cpi$series_id==c$categories$id[1]]<-'RENAMED'
expect_error(prepare_cpi(bad,support),'mapping needs review')
# Repeated same-code table rows must agree before collapse.
i<-which(pce$tables$TableId=='U20404'&pce$tables$SeriesCode=='DCHCRG'&pce$tables$LineNo==397)[1]
pce$tables$Value[i]<-pce$tables$Value[i]+1
expect_error(prepare_pce(pce,support),'appearances disagree')
# PCE 6/12-month rates derive from exact 6/12-month indices, not buggy lag3.
ref<-as.Date('2026-09-01');r<-category_rates(p$index,p$categories,ref)
for(k in c(6,12)) {
 id<-p$categories$id[1];n<-p$index$value[p$index$id==id&p$index$date==ref];d<-p$index$value[p$index$id==id&p$index$date==month_shift(ref,-k)]
 stopifnot(abs(r$rates[[as.character(k)]][[1]][1]-((n/d)^(12/k)-1))<1e-14)
}
# Last-good pointer stays intact on verification failure.
pointer<-Sys.readlink('content/lab/inflation-distribution/data')
expect_error(export_distribution(root,'run-does-not-exist','run-20261111T052234Z-b2e7'),'not found')
stopifnot(identical(Sys.readlink('content/lab/inflation-distribution/data'),pointer))
cat('Published-only/calendar ratios, fixed baskets/geography, duplicate consistency, mapping drift, PCE corrected lags and last-good preservation passed.\n')
