## Merging Census Data onto MLB bio data JSON object

## LIBRARIES + SOURCE KEY------

library(ggplot2)
library(dplyr)
library(tidyverse)
library(kableExtra)
library(tidycensus)
library(jsonlite)
source("CensusAPIKey.R")
mlb <- read_json("mlb_1968_2025_with_bio.json")
census_api_key(key = myKey, install = TRUE)

acs_vars_2005 <- load_variables(year = 2005, dataset = "acs1")

acs_vars_2005 %>% filter(grepl("TOTAL POPULATION", concept,
                                ignore.case = TRUE)) %>% 
  pull(concept) %>% unique()

pop_2005 <- get_acs(
  geography = "state",
  table = "B01003_001",
  year = 2005,
  survey = "acs1"
)
