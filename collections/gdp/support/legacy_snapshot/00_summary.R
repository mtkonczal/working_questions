library(tidyverse)
library(lubridate)
library(janitor)
library(scales)
library(glue)
library(ggrepel)
library(viridis)
library(ggridges)
library(gt)
library(tidyusmacro)


# Generate 100 dates, starting from the maximum date in the input vector and going back X months at a time
generate_dates <- function(dates, X) {
  max_date <- max(dates)
  generated_dates <- seq(
    max_date,
    length.out = 100,
    by = paste0("-", X, " months")
  )
  return(generated_dates)
}

## 1.  Pull NIPA data and isolate the real-GDP %-change series -------------
nipa <- getNIPAFiles() %>%
  clean_names()

# saveRDS(nipa, "nipaQ.rds")

title_g1_overview <- "GDP Slowed in 2025"
g2_title_components <- "Slower GDP Number Driven by Consumption"


source("01_real_gdp.R")
source("02_contribute_rgdp.R")
source("03_contribute_investment.R")


source("05_compare_2024_2025.R")
source("06_supply_demand_goods.R")

#source("03_pce_spending.R")
#source("04_pce_cpi_comparison.R")
