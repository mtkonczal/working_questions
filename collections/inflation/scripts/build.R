# Run from repository root: Rscript collections/inflation/scripts/build.R
suppressPackageStartupMessages(library(tidyverse))
source("collections/_shared/R/utils.R")
source("collections/_shared/R/registry.R")
root <- "collections/inflation"
inputs <- file.path(root,"inputs")
read_input <- function(name) read_csv(file.path(inputs,name), show_col_types=FALSE)
archive <- file.path(inputs,"fred-20261118T2136Z.zip")
fred <- function(freq) read_csv(unz(archive,paste0(freq,".csv")), show_col_types=FALSE) |>
  rename(date=observation_date) |> arrange(date)
m <- fred("monthly")
q <- fred("quarterly")
stopifnot(!anyDuplicated(m$date), !anyDuplicated(q$date),
          all(diff(year(m$date)*12+month(m$date))==1))
registry <- load_registry(getwd(),"inflation")
run_id <- new_id("run")
build_id <- new_id("build")
out <- file.path(root,"work/builds",build_id)
create_immutable_dir(out)
results <- list()
stamp <- format(Sys.time(),"%Y-%m-%dT%H:%M:%SZ",tz="UTC")
emit <- function(key,type,subtitle,caption,data,date,fields) {
  id <- paste0("inflation-",key)
  path <- file.path(out,"charts",id)
  dir.create(path,recursive=TRUE)
  spec <- c(list(schema=1L,id=id,type=type,title=registry[[id]]$title_neutral,
                 subtitle=subtitle,caption=caption),fields)
  write_json_pretty(spec,file.path(path,"spec.json"))
  write_csv(data,file.path(path,"data.csv"))
  write_json_pretty(list(id=id,latest_observation=date),file.path(path,"metadata.json"))
  results[[id]] <<- list(status="built",summary=list(latest_observation=as.character(date)))
}
pct <- function(x,k) 100*(x/lag(x,k)-1)
quarterly <- m |> group_by(date=floor_date(date,"quarter")) |>
  summarise(across(c(UNRATE,FEDFUNDS,PCEPILFE,PCEPI,CPIAUCSL,CPILFESL,PCE,PCEC96),
                   ~ if(n()==3) mean(.x) else NA_real_),.groups="drop") |>
  left_join(q,by="date")
policy <- quarterly |> transmute(date,actual=FEDFUNDS,gap=NROU-UNRATE,
  core_pce=pct(PCEPILFE,4),headline_pce=pct(PCEPI,4),core_cpi=pct(CPILFESL,4),headline_cpi=pct(CPIAUCSL,4)) |>
  drop_na()
emit("policy","taylor_rule","Quarterly effective and rule-implied federal funds rates, percent.",
     "Federal Reserve Board, CBO, BEA and BLS via FRED. Mike Konczal.",policy,max(policy$date),list(data=policy))
line <- function(id,data,labels,sub,cap,suffix="%") {
  data <- filter(data,date>=as.Date("2000-01-01")) |> drop_na()
  series <- map(seq_along(labels),function(i) list(key=names(data)[i+1],label=labels[i],
                     color=c("#205871","#aa4938","#727132")[i]))
  emit(id,"line",sub,cap,data,max(data$date),list(series=series,data=data,y=list(decimals=1,suffix=suffix)))
}
spending <- quarterly |> transmute(date,across(c(PCE,PCEC96,PCEPI),~100*log(.x/lag(.x,4))))
stopifnot(max(abs(with(spending,PCE-PCEC96-PCEPI)),na.rm=TRUE)<0.1)
line("spending",spending,c("Nominal PCE","Real PCE","PCE prices"),"Four-quarter change, log points.",
     "BEA via FRED, seasonally adjusted. Mike Konczal.", " log pts")
wages <- quarterly |> transmute(date,wage=pct(ECIWAG,4), benchmark=2+100*((OPHNFB/lag(OPHNFB,40))^(1/10)-1))
line("wages",wages,c("Private wages","2% + productivity trend"),"Four-quarter wage growth and trend-based benchmark, percent.",
     "BLS via FRED, seasonally adjusted. Productivity trend spans ten years. Mike Konczal.")
table_chart <- function(key,data,date,labels,sub,cap) {
  columns <- map2(names(data)[-1],labels,~list(key=.x,label=.y,decimals=2))
  emit(key,"table",sub,cap,data,date,list(row_key=names(data)[1],row_header=names(data)[1],columns=columns,rows=data))
}
contrib <- read_input("pce-contributions-202609.csv") |>
  select(Category=row,past_1_month,past_3_months,past_6_months,past_12_months) |> mutate(across(-Category,~100*.x))
table_chart("contributions",contrib,"2026-09-01",c("1 month","3 months","6 months","12 months"),
 "Annualized contributions to PCE inflation, percentage points. Total row in percent.",
 "BEA, seasonally adjusted. Contributions use lagged expenditure shares and may not sum to total. Mike Konczal.")
cle <- read_input("cleveland-20261118.csv") |> rename(date=observation_date)
annual <- function(x) 100*expm1(zoo::rollapplyr(log1p(x/100),12,mean,fill=NA))
measures <- m |> left_join(cle,by="date") |> transmute(date,
 'Headline PCE'=pct(PCEPI,12),'Core PCE'=pct(PCEPILFE,12),'Dallas trimmed-mean PCE'=PCETRIM12M159SFRBDAL,
 'Headline CPI'=pct(CPIAUCSL,12),'Core CPI'=pct(CPILFESL,12),
 'Cleveland median CPI'=annual(MEDCPIM158SFRBCLE),'Cleveland trimmed-mean CPI'=annual(TRMMEANCPIM158SFRBCLE)) |>
 drop_na() |> slice_tail(n=1)
# Interactive table: 1, 3, 6 and 12-month changes, each annualized (the 12-month is the plain 12-month change), plus the monthly history
# that the chart behind each row draws. Index levels compound as (x_t / x_{t-k})^(12/k) - 1. The Cleveland and Atlanta Feds publish one-month
# annualized rates, so k of them are geometrically averaged. Six measures come from the thirteen in "Cherry-picking the wrong inflation"
# (Datawrapper aLaNO): the seven above plus the GDP deflator, non-housing core PCE services, SF Fed cyclical core PCE, NY Fed MCT and the two
# Atlanta Fed sticky-price CPIs. The Dallas, SF Fed and NY Fed series are published as one rate each, so only the 12-month column is filled.
ref_date <- measures$date
windows <- c(1,3,6,12)
from_level <- function(x,k) 100*((x/lag(x,k))^(12/k)-1)
from_rates <- function(r,k) 100*expm1(zoo::rollapplyr(log1p(r/100),k,mean,fill=NA))
# The refresh script saves each download under a new dated name; use the newest file of each kind.
newest_input <- function(pattern) { f <- sort(list.files(inputs,pattern=pattern)); stopifnot(length(f)>0); tail(f,1) }
fred_extra <- function(id) read_input(newest_input(paste0("^fred-extra-[0-9]{8}-",id,"\\.csv$"))) |> rename(date=observation_date)
# GDP deflator is quarterly: place each quarter at its last month and annualize over 1, 2 and 4 quarters (the 3, 6 and 12-month columns).
gdp <- fred_extra("GDPDEF") |> transmute(date=date %m+% months(2),
  q3=100*((GDPDEF/lag(GDPDEF,1))^4-1), q6=100*((GDPDEF/lag(GDPDEF,2))^2-1), q12=100*(GDPDEF/lag(GDPDEF,4)-1))
# SF Fed publishes the cyclical component's 12-month rate ("2026m9"); NY Fed MCT is the point estimate (4th column of the sheet, the middle of its 68% band).
sf <- read_input(newest_input("^sffed-cyclical-core-pce-[0-9]{8}\\.csv$")) |>
  transmute(date=as.Date(paste0(sub("m.*","",trimws(`Year-month`)),"-",sprintf("%02d",as.integer(sub(".*m","",`Year-month`))),"-01")),sf=`Cyclical inflation`)
mct <- read_csv(file.path(inputs,newest_input("^nyfed-mct-[0-9]{8}\\.csv$")),skip=4,col_names=FALSE,show_col_types=FALSE) |>
  transmute(date=as.Date(X2),mct=as.numeric(X4)) |> drop_na()
mc <- m |> left_join(cle,by="date") |> filter(date<=ref_date) |>
  left_join(gdp,by="date") |> left_join(sf,by="date") |> left_join(mct,by="date") |>
  left_join(fred_extra("IA001260M"),by="date") |> left_join(fred_extra("STICKCPIM159SFRBATL"),by="date") |> left_join(fred_extra("CORESTICKM159SFRBATL"),by="date")
only12 <- function(x) function(k) if(k==12) x else rep(NA_real_,nrow(mc))
hist_src <- list(
 'Headline PCE'=function(k) from_level(mc$PCEPI,k), 'Core PCE'=function(k) from_level(mc$PCEPILFE,k),
 'Headline CPI'=function(k) from_level(mc$CPIAUCSL,k), 'Core CPI'=function(k) from_level(mc$CPILFESL,k),
 'Non-housing core PCE services'=function(k) from_level(mc$IA001260M,k),
 'Cleveland median CPI'=function(k) from_rates(mc$MEDCPIM158SFRBCLE,k),
 'Dallas trimmed-mean PCE'=only12(mc$PCETRIM12M159SFRBDAL),
 'Cleveland trimmed-mean CPI'=function(k) from_rates(mc$TRMMEANCPIM158SFRBCLE,k),
 'Implicit GDP price deflator'=function(k) switch(as.character(k),"1"=rep(NA_real_,nrow(mc)),"3"=mc$q3,"6"=mc$q6,"12"=mc$q12),
 'SF Fed cyclical core PCE'=only12(mc$sf),
 'NY Fed multivariate core trend PCE'=only12(mc$mct),
 'Atlanta sticky-price CPI'=function(k) from_rates(mc$STICKCPIM159SFRBATL,k),
 'Atlanta core sticky-price CPI'=function(k) from_rates(mc$CORESTICKM159SFRBATL,k))
# Rows on when the table loads; the rest sit in the Measures menu (Mike, 2026-11-30).
shown <- c('Headline PCE','Core PCE','Headline CPI','Core CPI','Non-housing core PCE services','Cleveland median CPI','Dallas trimmed-mean PCE')
stopifnot(setequal(names(hist_src)[names(hist_src) %in% names(measures)],setdiff(names(measures),"date")), all(shown %in% names(hist_src)))
since <- mc$date>=as.Date("2015-01-01")
# The 2% line is the Fed's PCE inflation goal. It stays on the three PCE rows the table started with and is not drawn for any added measure (Mike, 2026-11-30).
pce_based <- c('Headline PCE','Core PCE','Dallas trimmed-mean PCE')
history <- list(dates=format(mc$date[since]),windows=windows,
  series=map(hist_src,function(f) setNames(map(windows,function(k) round(f(k)[since],3)),windows)),
  ref=setNames(as.list(rep(2,length(pce_based))),pce_based),
  bridge=list('Implicit GDP price deflator'),    # quarterly: draw a line between quarter-end points
  notes=list(
   'Dallas trimmed-mean PCE'="The Dallas Fed publishes the 12-month rate only.",
   'SF Fed cyclical core PCE'="The SF Fed publishes the 12-month rate only.",
   'NY Fed multivariate core trend PCE'="The NY Fed publishes one trend estimate, shown in the 12-month column.",
   'Implicit GDP price deflator'="Quarterly, so there is no 1-month column. The 3 and 6-month columns annualize one and two quarters."))
tab <- imap_dfr(hist_src,function(f,nm) {
  v <- map_dbl(windows,~f(.x)[mc$date==ref_date]); names(v) <- paste0("m",windows); as_tibble_row(c(Measure=nm,as.list(v))) }) |>
  mutate(across(-Measure,as.numeric),show=Measure %in% shown)
orig <- intersect(names(hist_src),names(measures))
stopifnot(abs(tab$m12[match(orig,tab$Measure)]-unlist(measures[1,orig]))<1e-9)
emit("measures","table","Percent change over the past 1, 3, 6 and 12 months, annualized.",
 "BEA, BLS and the Federal Reserve Banks of Atlanta, Cleveland, Dallas, New York and San Francisco. Mike Konczal.",tab,ref_date,
 list(row_key="Measure",row_header="Measure",
      columns=map(windows,~list(key=paste0("m",.x),label=paste(.x,if(.x==1)"month" else "months"),decimals=2,window=.x)),
      rows=tab,history=history))
dist <- read_input("distribution-202605.csv")
stopifnot(nrow(dist)==177,abs(sum(dist$weight)-1)<1e-8)
emit("distribution","source_figure","One-month PCE component price changes, annualized percent. Point area reflects expenditure weight.",
     "BEA detailed PCE tables, May 2026. Dallas Fed trim replication. Mike Konczal.",dist,"2026-05-01",
     list(image=jsonlite::base64_enc(readBin(file.path(inputs,"distribution-202605.png"),"raw",1e7))))
run <- file.path(root,"data/runs",run_id)
create_immutable_dir(run)
files <- list.files(inputs,full.names=TRUE)
retrieved <- "2026-11-18T21:36:00Z"
write_json_pretty(list(status="complete",reference_month="2026-09",retrieved_utc=retrieved,
  inputs_sha256=as.list(setNames(vapply(files,sha256_file,""),basename(files)))),file.path(run,"manifest.json"))
stopifnot(setequal(names(results),names(registry)))
write_json_pretty(list(build_id=build_id,run_id=run_id,reference_month="2026-09",built_at=stamp,
 retrieved_utc=retrieved,run_status="complete",results=results),file.path(out,"manifest.json"))
files <- list.files(out,recursive=TRUE)
writeLines(paste(vapply(file.path(out,files),sha256_file,""),files),file.path(out,"SHA256SUMS"))
print(tail(policy,1)); print(tail(drop_na(wages),1)); print(tail(drop_na(spending),1)); print(tab)
