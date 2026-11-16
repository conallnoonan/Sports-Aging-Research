library(dplyr)
library(ggplot2)

metro <- read.csv("metro_2009_onward.csv")
## ---------------Summary---------------
# View Unique Countries within dataset
bc <- as.data.frame(unique(metro$birth_country))
print(bc)

# Number of Players within dataset
length(unique(metro$name))
# 2339 Players in data

# Filter to create separate DF for each birth country

# ---------------USA---------------
us_born <- metro %>% 
  filter(birth_country == "USA")

## Number of US born Players
length(unique(us_born$name))

## 1637 US Born Players
for (name in unique(us_born$name)) {
  print(name)
}

# ---------------PR---------------
pr_born <- metro %>% 
  filter(birth_country == "P.R.")

## Number of PR born Players
length(unique(pr_born$name))

## 70 PR Born Players
for (name in unique(pr_born$name)) {
  print(name)
}

# ---------------Germany---------------
german_born <- metro %>% 
  filter(birth_country == "Germany")

## Number of German born Players
length(unique(german_born$name))

## 4 German Born Players
for (name in unique(german_born$name)) {
  print(name)
}

# ---------------Australia---------------
aus_born <- metro %>% 
  filter(birth_country == "Australia")

## Number of Australian Born Players
length(unique(aus_born$name))

## 6 Australian Born Players
for (name in unique(aus_born$name)) {
  print(name)
}

# ---------------D.R.---------------
dr_born <- metro %>% 
  filter(birth_country == "D.R.")

## Number of DR Born Players
length(unique(dr_born$name))

## 231 DR Born Players
for(name in unique(dr_born$name)) {
  print(name)
}

# ---------------Canada---------------
can_born <- metro %>% 
  filter(birth_country == "CAN")

## Number of Canadian Born Players
length(unique(can_born$name))

## 33 Canadian Born Players
for(name in unique(can_born$name)) {
  print(name)
}

# ---------------Cuba---------------
cuba_born <- metro %>% 
  filter(birth_country == "Cuba")

## Number of Cuban Born Players
length(unique(cuba_born$name))

## 56 Cuban Born Players
for(name in unique(cuba_born$name)) {
  print(name)
}

# ---------------Venezuela---------------
ven_born <- metro %>% 
  filter(birth_country == "Venezuela")

## Number of Venezuelan Born Players
length(unique(ven_born$name))

## 196 Venezuelan Born Players
for(name in unique(ven_born$name)) {
  print(name)
}

# ---------------Japan---------------
japan_born <- metro %>% 
  filter(birth_country == "Japan")

## Number of Japanese Born Players
length(unique(japan_born$name))

## 17 Japanese Born Players
for(name in unique(japan_born$name)) {
  print(name)
}

# ---------------México---------------
mex_born <- metro %>% 
  filter(birth_country == "México")

## Number of Mexican Born Players
length(unique(mex_born$name))

## 21 Mexican Born Players
for(name in unique(mex_born$name)) {
  print(name)
}

# ---------------Italy---------------
italy_born <- metro %>% 
  filter(birth_country == "Italy")

## Number of Italian Born Players
length(unique(italy_born$name))

## 1 Italian Born Player
for(name in unique(italy_born$name)) {
  print(name)
}

# ---------------Panama---------------
pan_born <- metro %>% 
  filter(birth_country == "Panama")

## Number of Panamanian Born Players
length(unique(pan_born$name))

## 14 Panamanian Born Players
for(name in unique(pan_born$name)) {
  print(name)
}

# ---------------Curaçao---------------
cur_born <- metro %>% 
  filter(birth_country == "Curaçao")

## Number of Curaçao born players
length(unique(cur_born$name))

## 9 Curaçao born players
for(name in unique(cur_born$name)) {
  print(name)
}

# ---------------Bahamas---------------
bah_born <- metro %>% 
  filter(birth_country == "Bahamas")

## Number of Bahamian Born Players
length(unique(bah_born$name))

## 3 Bahamian Born Players
for(name in unique(bah_born$name)) {
  print(name)
}

#---------------South Korea---------------
korea_born <- metro %>% 
  filter(birth_country == "South Korea")

## Number of South Korean Born Players
length(unique(korea_born$name))

## 12 Korean Born Players
for(name in unique(korea_born$name)) {
  print(name)
}

# ---------------Aruba---------------
aruba_born <- metro %>% 
  filter(birth_country == "Aruba")

## Number of Aruba Born Players
length(unique(aruba_born$name))

## 2 Aruba Born Players
for(name in unique(aruba_born$name)) {
  print(name)
}

# ---------------Taiwan---------------
taiwan_born <- metro %>% 
  filter(birth_country == "Taiwan")

## Number of Taiwan Born Players
length(unique(taiwan_born$name))

## 5 Taiwan Born Players
for(name in unique(taiwan_born$name)) {
  print(name)
}

# ---------------Nicaragua---------------
nic_born <- metro %>% 
  filter(birth_country == "Nicaragua")

## Number of Nicaraguan Born Players
length(unique(nic_born$name))

## 2 Nicaraguan Born Players
for(name in unique(nic_born$name)) {
  print(name)
}

# ---------------Saudi Arabia---------------
saudi_born <- metro %>% 
  filter(birth_country == "Saudi Arabia")

## Number of Saudi Born Players
length(unique(saudi_born$name))

## 1 Saudi Born Player
for(name in unique(saudi_born$name)) {
  print(name)
}

# ---------------Netherlands---------------
dutch_born <- metro %>% 
  filter(birth_country == "Netherlands")

## Number of Dutch Born Players
length(unique(dutch_born$name))

## 2 Dutch Born Players
for(name in unique(dutch_born$name)) {
  print(name)
}

# ---------------Colombia---------------
colom_born <- metro %>% 
  filter(birth_country == "Colombia")

## Number of Colombian Born Players
length(unique(colom_born$name))

## 12 Colombian Born Players
for(name in unique(colom_born$name)) {
  print(name)
}

# ---------------South Africa---------------
south_af_born <- metro %>% 
  filter(birth_country == "South Africa")

## Number of South African Born Players
length(unique(south_af_born$name))

## 1 South African Born Player
for(name in unique(south_af_born$name)) {
  print(name)
}

# ---------------U.S. Virgin Islands---------------
usvi_born <- metro %>% 
  filter(birth_country == "U.S. Virgin Islands")

## Number of U.S. Virgin Islands Born Players
length(unique(usvi_born$name))

## 1 U.S. Virgin Islands Born Player
for(name in unique(usvi_born$name)) {
  print(name)
}

# ---------------West Germany---------------
wg_born <- metro %>% 
  filter(birth_country == "West Germany")

## Number of West German Born Players
length(unique(wg_born$name))

## 1 West German Born Player
for(name in unique(wg_born$name)) {
  print(name)
}

# ---------------Honduras---------------
hond_born <- metro %>% 
  filter(birth_country == "Honduras")

## Number of Honduran Born Players
length(unique(hond_born$name))

## 1 Honduran Born Player
for(name in unique(hond_born$name)) {
  print(name)
}

# ---------------Brazil---------------
brazil_born <- metro %>% 
  filter(birth_country == "Brazil") 

## Number of Brazilian Born Players
length(unique(brazil_born$name))

## 2 Brazilian Born Players
for(name in unique(brazil_born$name)) {
  print(name)
}


# ---------------Plotting---------------
library(ggplot2)

## ------USA------
us_born_plot <- us_born %>% 
  unique(name)
