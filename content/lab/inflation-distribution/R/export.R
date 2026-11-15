# Pure, offline transforms for the approved, frozen equal-category baskets.
# Never read value_interp. No expenditure weights, filling, or positional lags.
month_shift <- function(date, k) {
  x <- as.POSIXlt(as.Date(date)); x$mon <- x$mon + k; as.Date(x)
}
assert_unique <- function(x, keys) {
  if (anyDuplicated(x[keys])) stop('Duplicate source key: ',paste(keys,collapse=', '))
}
category_rates <- function(index, categories, months, horizons=c(1L,3L,6L,12L)) {
  assert_unique(index,c('id','date'))
  keys <- paste(index$id,index$date)
  result <- list(); counts <- list()
  for(k in horizons) {
    values <- vector('list',length(months)); missing <- vector('list',length(months))
    for(i in seq_along(months)) {
      date <- months[i]; prev <- month_shift(date,-k)
      numerator <- index$value[match(paste(categories$id,date),keys)]
      denominator <- index$value[match(paste(categories$id,prev),keys)]
      valid <- is.finite(numerator)&numerator>0&is.finite(denominator)&denominator>0
      rate <- rep(NA_real_,nrow(categories))
      # Use each category only when both exact published calendar endpoints exist.
      # The resulting equal-weight basket can vary by month and horizon; missing
      # observations are retained as NA and disclosed by the interface.
      rate[valid] <- (numerator[valid]/denominator[valid])^(12/k)-1
      if(any(!is.finite(rate[valid]))) stop('Non-finite computed index ratio')
      values[[i]] <- rate
      missing[[i]] <- sum(!valid)
    }
    result[[as.character(k)]] <- values
    counts[[as.character(k)]] <- unlist(missing)
  }
  list(rates=result,missing=counts)
}
load_verified <- function(root,collection,run_id) {
  # Both modules export load_run/verify_run_hashes. Isolate their namespaces.
  env <- new.env(parent=globalenv())
  sys.source(file.path(root,'collections/_shared/R/utils.R'),env)
  sys.source(file.path(root,'collections',collection,'R/snapshot.R'),env)
  dir <- file.path(root,'collections',collection,'data/runs',run_id)
  if(!dir.exists(dir)) stop(collection,': saved run not found: ',run_id)
  bad <- env$verify_run_hashes(dir)
  if(length(bad)) stop(collection,': hash mismatch: ',paste(bad,collapse=', '))
  run <- env$load_run(root,run_id)
  m<-run$manifest
  if(!identical(m$run_id,run_id)||isTRUE(m$rehearsal)||!identical(m$status,'complete'))
    stop(collection,': run must be complete, identified, non-rehearsal')
  if(!isTRUE(m$verification$replay_from_raw_matches)||!isTRUE(m$verification$saved_table_reloads_identically))
    stop(collection,': run verification missing/failed')
  run
}
prepare_cpi <- function(run,support) {
  basket<-readr::read_csv(file.path(support,'most_prices.csv'),show_col_types=FALSE) |> dplyr::filter(lowest==1)
  frozen<-readr::read_csv(file.path(support,'cpi_matched_rows.csv'),show_col_types=FALSE,col_types=readr::cols(.default='c'))
  # Re-run original predicates, then compare identities to approved frozen mapping.
  x<-run$cpi |> dplyr::filter(seasonal=='S',period!='M13',item_name %in% basket$item_name)
  actual<-x |> dplyr::distinct(item_name,item_code,series_id,area_code,periodicity_code)
  if(nrow(actual)!=nrow(frozen)||!setequal(do.call(paste,actual),do.call(paste,frozen))) stop('CPI category mapping needs review; matched basket changed')
  if(any(actual$area_code!='0000'|actual$periodicity_code!='R')) stop('CPI geography/periodicity changed')
  # Check actual selected metadata in retained cu.series, rather than weight comments.
  series<-read.delim(file.path(run$dir,'raw/cu.series'),colClasses='character',strip.white=TRUE,check.names=FALSE)
  names(series)<-trimws(names(series));series[]<-lapply(series,trimws)
  s<-series[match(frozen$series_id,series$series_id),]
  if(anyNA(s$series_id)||any(s$seasonal!='S'|s$area_code!='0000'|s$periodicity_code!='R')) stop('CPI frozen series metadata changed')
  categories<-data.frame(id=frozen$series_id,name=frozen$item_name,code=frozen$item_code)
  index<-data.frame(id=x$series_id,date=x$date,value=x$value)
  list(categories=categories,index=index,start='2011-01-01',structural_exclusions=setdiff(basket$item_name,frozen$item_name),original_count=nrow(basket),table_rows=nrow(frozen))
}
prepare_pce <- function(run,support) {
  basket<-readr::read_csv(file.path(support,'pce_items_lowest.csv'),show_col_types=FALSE) |> dplyr::filter(level=='Level 4')
  frozen<-readr::read_csv(file.path(support,'pce_matched_rows.csv'),show_col_types=FALSE)
  x<-run$tables |> dplyr::filter(TableId=='U20404',SeriesLabel %in% basket$LineDescription)
  actual<-x |> dplyr::distinct(SeriesCode,LineNo,SeriesLabel)
  if(nrow(actual)!=nrow(frozen)||!setequal(do.call(paste,actual),do.call(paste,frozen))) stop('PCE category mapping needs review; matched basket changed')
  assert_unique(x,c('SeriesCode','LineNo','date'))
  # Repeated table appearances of one price series must agree exactly per month.
  disagree<-x |> dplyr::group_by(SeriesCode,date) |> dplyr::summarise(n=dplyr::n_distinct(Value,na.rm=FALSE),.groups='drop') |> dplyr::filter(n!=1)
  if(nrow(disagree)) stop('PCE repeated table appearances disagree; nothing exported')
  x<-x |> dplyr::distinct(SeriesCode,date,Value)
  categories<-frozen |> dplyr::distinct(SeriesCode,SeriesLabel) |> dplyr::transmute(id=SeriesCode,name=SeriesLabel,code=SeriesCode)
  list(categories=as.data.frame(categories),index=data.frame(id=x$SeriesCode,date=x$date,value=x$Value),start='1970-01-01',structural_exclusions=setdiff(basket$LineDescription,frozen$SeriesLabel),original_count=nrow(basket),table_rows=nrow(frozen))
}
export_distribution <- function(root,cpi_run,pce_run) {
  piece<-file.path(root,'content/lab/inflation-distribution');support<-file.path(piece,'support')
  lock<-file.path(piece,'.export-lock')
  if(!dir.create(lock,showWarnings=FALSE))stop('Another Lab export is running (or stale .export-lock requires review)')
  on.exit(unlink(lock,recursive=TRUE),add=TRUE)
  # Freeze and verify every membership/mapping file; a changed mapping must be reviewed.
  sums<-read.delim(file.path(support,'SHA256SUMS'),sep=' ',header=FALSE,col.names=c('hash','file'))
  hashes<-vapply(sums$file,function(f) digest::digest(file=file.path(support,f),algo='sha256',serialize=FALSE),character(1))
  if(any(hashes!=sums$hash)) stop('Frozen basket/support hash changed')
  runs<-list(CPI=load_verified(root,'cpi',cpi_run),PCE=load_verified(root,'pce',pce_run))
  prepared<-list(CPI=prepare_cpi(runs$CPI,support),PCE=prepare_pce(runs$PCE,support))
  data<-list(schema=1,measures=list());sources<-list()
  for(measure in names(prepared)) {
    p<-prepared[[measure]];run<-runs[[measure]];ref<-as.Date(paste0(run$manifest$reference_month,'-01'))
    p$index<-p$index[!is.na(p$index$date)&p$index$date<=ref,]
    months<-seq(as.Date(p$start),ref,by='month')
    calculated<-category_rates(p$index,p$categories,months)
    data$measures[[measure]]<-list(months=format(months,'%Y-%m'),categories=p$categories,rates=calculated$rates,missing=calculated$missing)
    sources[[measure]]<-list(run_id=run$manifest$run_id,reference_month=run$manifest$reference_month,retrieved_utc=run$manifest$retrieved_utc,
      expected_categories=nrow(p$categories),original_membership_names=p$original_count,matched_table_rows=p$table_rows,
      structural_exclusions=p$structural_exclusions,source_sha256=digest::digest(file=file.path(run$dir,'SHA256SUMS'),algo='sha256',serialize=FALSE))
    for(k in names(calculated$missing)) message(measure,' ',k,'m: latest ',nrow(p$categories)-tail(calculated$missing[[k]],1),'/',nrow(p$categories),' categories available')
  }
  metadata<-list(schema=1,spec='published-only-calendar-v1',interpolation=FALSE,weighting='one equal weight per approved unique price series',
    sources=sources,support_sha256=as.list(stats::setNames(hashes,sums$file)),r_version=R.version.string,packages=as.list(vapply(c('dplyr','readr','jsonlite','digest'),function(p)as.character(packageVersion(p)),character(1))),
    code_sha256=digest::digest(file=file.path(piece,'R/export.R'),algo='sha256',serialize=FALSE),
    corrections=c('PCE 6/12-month denominators corrected from buggy 3-month lags.','Repeated identical PCE table appearances collapsed by series code after verifying values.','Calendar endpoints replace positional lags. Each slice uses categories with both exact published endpoints; coverage varies by month and horizon.','CPI uses published value only. No interpolation.'))
  # Content-addressed immutable outputs + atomic symlink swap preserve last good.
  parent<-file.path(piece,'artifacts');dir.create(parent,showWarnings=FALSE)
  stage<-tempfile('.staging-',parent);dir.create(stage);on.exit(unlink(stage,recursive=TRUE),add=TRUE)
  jsonlite::write_json(data,file.path(stage,'distribution.json'),digits=NA,auto_unbox=TRUE,na='null',dataframe='rows')
  metadata$distribution_sha256<-digest::digest(file=file.path(stage,'distribution.json'),algo='sha256',serialize=FALSE)
  jsonlite::write_json(metadata,file.path(stage,'metadata.json'),digits=NA,auto_unbox=TRUE,pretty=TRUE)
  file.copy(file.path(support,'PROVENANCE.md'),file.path(stage,'PROVENANCE.md'))
  id<-substr(digest::digest(file=file.path(stage,'metadata.json'),algo='sha256',serialize=FALSE),1,16)
  final<-file.path(parent,paste0('artifact-',id))
  if(!dir.exists(final)) { if(!file.rename(stage,final)) stop('Could not finalize artifact') }
  pointer<-file.path(piece,'data');link<-file.path(piece,'.data-next')
  if(dir.exists(pointer)&&Sys.readlink(pointer)=='') {
    if(length(list.files(pointer,all.files=TRUE,no..=TRUE))) stop('data/ must be empty or an artifact symlink')
    unlink(pointer,recursive=TRUE)
  }
  unlink(link);if(!file.symlink(file.path('artifacts',basename(final)),link)) stop('Could not stage data pointer')
  if(!file.rename(link,pointer)) stop('Could not atomically replace data pointer')
  message('LAB ARTIFACT UPDATED: ',basename(final),' (CPI ',cpi_run,'; PCE ',pce_run,'). Review and publish locally with python3 -m editor lab publish inflation-distribution')
  invisible(metadata)
}
