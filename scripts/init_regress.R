## Initial Regressions using base mlb data
library(stats)
library(readr)
library(tidyverse)
library(dplyr)
library(ggplot2)


## Read data in + eda
mlb <- read.csv("mlb_1968_2026_with_bio.csv")

summary(mlb)

ggplot(mlb, aes(x = foreign_born)) +
  geom_histogram()

## Filter for plotting
## Domestic Born
mlb_2015_25_dom <- mlb |> 
  filter(season >= 2015 & season <= 2025 & foreign_born == 0)

ggplot(mlb_2015_25_dom, aes(x = season, y = WAR)) +
  geom_point(pch = 16, col = "blue") +
  geom_smooth(method = "lm") +
  labs(x = "Season", y = "WAR") +
  ggtitle("Domestic Born MLB Player WAR, 2015-2025")

## Foreign born
mlb_2015_25_for <- mlb |> 
  filter(season >= 2015 & season <= 2025 & foreign_born == 1)

ggplot(mlb_2015_25_for, aes(x = season, y = WAR)) +
  geom_point(pch = 16, col = "red") +
  geom_smooth(method = "lm") +
  labs(x = "Season", y = "WAR") +
  ggtitle("Foreign Born MLB Player WAR, 2015-2025")


## Filtering to foreign born players
foreign <- mlb |> 
  filter(foreign_born == 1)

## Filtering to domestic players
domestic <- mlb |> 
  filter(foreign_born == 0)

## Comparisons
nrow(foreign)
nrow(domestic)

## Dataset is heavily skewed towards domestic born players

## Initial Models
mod_foreign <- lm(career_war ~ foreign_born, data = mlb)
summary(mod_foreign)
plot(mod_foreign$residuals)
