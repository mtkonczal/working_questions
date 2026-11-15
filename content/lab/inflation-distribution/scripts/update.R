#!/usr/bin/env Rscript
# OFFLINE. Explicit run ids; on a one-collection update retain the other last-good id.
suppressPackageStartupMessages({library(dplyr);library(readr);library(jsonlite);library(digest)})
a<-commandArgs(TRUE)
arg<-function(key) {i<-which(a==key);if(length(i)!=1||i==length(a))return(NULL);a[i+1]}
root<-normalizePath(getwd());piece<-file.path(root,'content/lab/inflation-distribution')
if(!dir.exists(piece)) stop('Run from Working Questions repository root')
source(file.path(piece,'R/export.R'))
cpi<-arg('--cpi-run');pce<-arg('--pce-run');collection<-arg('--collection');run<-arg('--run-id')
if(!is.null(collection)) {
 if(!collection %in% c('cpi','pce')||is.null(run))stop('--collection cpi|pce requires --run-id')
 oldfile<-file.path(piece,'data/metadata.json')
 if(!file.exists(oldfile))stop('LAB UPDATE FAILED: initialize with explicit --cpi-run and --pce-run first; prior artifacts untouched')
 old<-fromJSON(oldfile,simplifyVector=FALSE)
 cpi<-if(collection=='cpi')run else old$sources$CPI$run_id
 pce<-if(collection=='pce')run else old$sources$PCE$run_id
}
if(is.null(cpi)||is.null(pce))stop('Supply --cpi-run RUN --pce-run RUN, or --collection cpi|pce --run-id RUN')
tryCatch(export_distribution(root,cpi,pce),error=function(e){message('LAB UPDATE FAILED; last-good artifacts preserved: ',conditionMessage(e));quit(status=1)})
