# -----Loading Libraries & Key-------
library(cancensus)
set_cancensus_api_key(myKey, install = TRUE)

# ----Initial Functions & Exploration----
  # Returns a data frame with data only
  census_data1 <- get_census(dataset='CA21', regions=list(CMA="59933"),
                          vectors=c("v_CA21_434","v_CA21_435","v_CA21_440"),
                          level='CSD', use_cache = FALSE, geo_format = NA, quiet = TRUE)
  # Returns data and geography as an sf-class data frame
  census_data2 <- get_census(dataset='CA21', regions=list(CMA="59933"),
                          vectors=c("v_CA21_434","v_CA21_435","v_CA21_440"),
                          level='CSD', use_cache = FALSE, geo_format = 'sf', quiet = TRUE)
  # Returns a SpatialPolygonsDataFrame object with data and geography
  census_data3 <- get_census(dataset='CA21', regions=list(CMA="59933"),
                          vectors=c("v_CA21_434","v_CA21_435","v_CA21_440"),
                          level='CSD', use_cache = FALSE, geo_format = 'sp', quiet = TRUE)

#-----Function to list available datasets along with metadata-----
list_census_datasets()
print(list_census_datasets(), n = 29)  

# -----Function to list Census Regions by Dataset-----
# syntax: list_census_regions("dataset")
print(list_census_regions("CA21"))
regions <- list_census_regions("CA21")
print(regions$pop[regions$name == "Vancouver"])
# Guide for "Level Variable":
# C = National
# PR = Provincial
# CMA = Census Metropolitan Area
# CA = Census Agglomeration
# CD = Census Division
# CSD = Census Subdivision
# CT = Census Tracts
# DA = Dissemination Area
# EA = Enumeration Area(1996 only)
# DB = Dissemination Block(2001 -2016)
# Regions = Named Census Region
# The regions parameter in get_census requires as input a list of region id strings 
# that correspond to that regions geoid. 
# You can combine different regions together into region lists.
list_census_regions("CA21") %>% 
  filter(level == "CMA", name %in% c("Vancouver", "Toronto"))

# -----Function to Display Available Census Variables# -----
list_census_vectors("CA21")
# Variable Characteristics
# Vector = short variable code
# Type = variables are provided as aggregates of female responses, male responses, or total responses
# Label = detailed variable name
# Units = provides information about whether the variable represents a count integer, ratio, percentage,
# or currency figure
# Parent_vector = shows the immediate hierarchical parent category for that variable where appropriate
# Aggregation: indicates how the variable should be aggregated with others, whether additive or average
# of another variable
# Details = a rough description of a variable based on its hierarchical structure.
# this is constructed by cancensus by recursively traversing the labels for every variables
# hierarchy, and facilitates searching for specific variables using key terms







