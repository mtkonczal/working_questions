suppressPackageStartupMessages({library(dplyr);library(tidyr);library(readr)})
root <- getwd()
source('collections/_shared/R/utils.R'); source('collections/_shared/R/registry.R')
for(f in c('snapshot','calc','charts')) source(file.path('collections/cpi/R',paste0(f,'.R')))
run_id <- 'run-20261110T133246Z-19a4'
run <- load_run(root,run_id); ref <- as.Date('2026-10-01')
cfg <- yaml::read_yaml('cpi/config.yml'); ctx <- make_context(run$cpi,cfg,root,ref)
mp <- ctx$support$most_prices |> filter(lowest==1)
d <- ctx$sa |> filter(date==ref)
x <- d |> filter(item_name %in% mp$item_name,!is.na(Pchange1)) |> mutate(hot=Pchange1a>cfg$breadth_threshold)
cat('Threshold monthly percent:',100*((1.03)^(1/12)-1),'\n')
cat('Rows:',nrow(x),'unique codes:',n_distinct(x$item_code),'missing weights:',sum(is.na(x$weight)),'negative weights:',sum(x$weight<0,na.rm=TRUE),'\n')
cat('Weight covered:',sum(x$weight,na.rm=TRUE),'hot weight:',sum(x$weight[x$hot],na.rm=TRUE),'ratio percent:',100*sum(x$weight[x$hot],na.rm=TRUE)/sum(x$weight,na.rm=TRUE),'\n')
cat('Exactly at threshold:',sum(x$Pchange1a==.03),'\n')
print(x |> left_join(mp |> select(item_name,category),by='item_name') |> group_by(category) |> summarise(n=n(),covered=sum(weight),hot=sum(weight[hot]),share=100*hot/covered))
cat('Matched series without change:\n');print(d |> filter(item_name %in% mp$item_name,is.na(Pchange1)) |> select(item_name,item_code,weight,value,value_published,Pchange1))
cat('Missing list names:\n');print(mp |> anti_join(d,by='item_name') |> select(item_name,weight,category),n=50)
# BLS table hierarchy: descendants follow their parent until a same/higher-level row.
lut <- read_tsv(file.path('collections/cpi/data/runs',run_id,'raw/cu.item'),show_col_types=FALSE) |> arrange(sort_sequence)
parents <- list()
for(i in seq_len(nrow(lut))) if(lut$item_code[i] %in% x$item_code && i<nrow(lut)) {
 j <- i+1L
 while(j<=nrow(lut) && lut$display_level[j]>lut$display_level[i]) {
  if(lut$item_code[j] %in% x$item_code) parents[[length(parents)+1]]<-data.frame(parent=lut$item_name[i],child=lut$item_name[j])
  j<-j+1L
 }
}
cat('Included parent/child pairs:',length(parents),'\n');if(length(parents))print(bind_rows(parents),row.names=FALSE)
cat('Top weights:\n');print(x |> arrange(desc(weight)) |> select(item_code,item_name,weight,hot,Pchange1a) |> head(12))
allmonths <- ctx$sa |> filter(item_name %in% mp$item_name,!is.na(Pchange1),date>=as.Date('2018-01-01'),date<=ref) |> group_by(date) |> summarise(n=n(),coverage=sum(weight,na.rm=TRUE),weighted_n=sum(!is.na(weight)),interpolated_n=sum(interpolated %in% TRUE))
cat('Coverage range:\n');print(allmonths |> filter(weighted_n>0) |> summarise(min=min(coverage),max=max(coverage),n_min=min(n),n_max=max(n)))
cat('Missing-weight months:\n');print(allmonths |> filter(weighted_n==0))
cat('October interpolated current-month indices:',sum(x$interpolated %in% TRUE),'\n')
write_csv(x |> select(date,series_id,item_code,item_name,weight,Pchange1,Pchange1a,hot),'collections/cpi/work/audits/weighted_breadth_2026-10_items.csv')
write_csv(allmonths,'collections/cpi/work/audits/weighted_breadth_coverage.csv')
# Classify missing current SA categories against current NSA rows and item metadata.
u <- us_series(run$cpi,'U') |> filter(date==ref)
miss <- mp |> anti_join(d,by='item_name')
cat('Missing SA names also in current NSA:',sum(miss$item_name %in% u$item_name),'of',nrow(miss),'\n')
cat('No exact match in cu.item:',sum(!miss$item_name %in% lut$item_name),'\n')
cat('Missing SA names with current NSA weights:\n')
print(miss |> inner_join(u |> select(item_name,item_code,current_weight=weight),by='item_name') |> arrange(desc(current_weight)) |> select(item_name,item_code,current_weight),n=50)
cat('Historical SA category missing this month:\n');print(ctx$sa |> filter(item_name %in% mp$item_name,!item_name %in% d$item_name) |> group_by(item_code,item_name) |> summarise(last=max(date),.groups='drop'))
cat('OER share of covered weight:',100*x$weight[x$item_code=='SEHC01']/sum(x$weight),'share of hot weight:',100*x$weight[x$item_code=='SEHC01']/sum(x$weight[x$hot]),'\n')
cat('Historical all-NA or partial-weight observations:\n');print(allmonths |> filter(weighted_n>0, weighted_n<n))
# Check table-based source timing: I rows dated October carry September RI.
asp <- read_tsv(file.path('collections/cpi/data/runs',run_id,'raw/cu.aspect'),show_col_types=FALSE,col_types=cols(.default=col_character()))
aspect <- asp |> mutate(series_id=trimws(series_id),aspect_type=trimws(aspect_type),period=trimws(period)) |> filter(series_id=='CUUR0000SEHC01',year=='2026',period=='M10',aspect_type=='I')
print(aspect)
