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
tab <- measures |> select(-date) |> pivot_longer(everything(),names_to="Measure",values_to="rate")
table_chart("measures",tab,measures$date,format(measures$date,"%b %Y"),"Change over the same twelve months, percent.",
 "BEA, BLS and the Dallas and Cleveland Feds via FRED. Mike Konczal.")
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
