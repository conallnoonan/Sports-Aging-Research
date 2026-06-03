# =============================================================================
# build_csv.R
# =============================================================================
# Output columns:
#   Identity       : name
#   Bio            : birth_date, birth_city, birth_state, birth_country,
#                    bats, throws, height_in, weight_lbs, hall_of_fame
#   Career summary : seasons_played, career_ops, career_g, foreign_born
#                    career_ab, career_h, career_hr, career_rbi, career_bb
#   Season         : season, age, multi_team, team, lg, row_type
#   Stats          : G, AB, PA, H, 2B, 3B, HR, R, RBI, BB, SO,
#                    BA, OBP, SLG, OPS
#
# row_type values:
#   'single' — player spent full season with one team
#   'stint'  — one leg of a multi-team season
#   'total'  — combined season totals for a multi-team season
#
# Install requirements:
#   install.packages(c("Lahman", "dplyr", "tidyr", "readr"))
# =============================================================================

library(Lahman)
library(dplyr)
library(tidyr)
library(readr)

START_YEAR <- 1968
END_YEAR   <- 2025
OUTPUT_CSV <- "mlb_1968_2025_with_bio.csv"

# ── 1. Load Lahman tables ─────────────────────────────────────────────────────
cat("Loading Lahman tables...\n")

batting <- Lahman::Batting |> filter(yearID >= START_YEAR, yearID <= END_YEAR)
people  <- Lahman::People
hof     <- Lahman::HallOfFame

cat("  Batting rows :", nrow(batting), "\n")
cat("  People rows  :", nrow(people),  "\n")

# ── 2. Suffix display name lookup ─────────────────────────────────────────────
# Lahman People does not store suffixes (Jr., Sr., II, III, IV).
# This lookup maps playerID -> correct display name for all affected players.
SUFFIX_NAMES <- c(
  "rivasal01" = "Alfonso Rivas III",
  "wittbo02"  = "Bobby Witt Jr.",
  "edwarca01" = "Carl Edwards Jr.",
  "underdu01" = "Duane Underwood Jr.",
  "smithdw02" = "Dwight Smith Jr.",
  "younger03" = "Eric Young Jr.",
  "rodrife02" = "Fernando Rodriguez Jr.",
  "tatisfe02" = "Fernando Tatis Jr.",
  "alvarhe01" = "Henderson Alvarez III",
  "bradlja02" = "Jackie Bradley Jr.",
  "chishja01" = "Jazz Chisholm Jr.",
  "griffke02" = "Ken Griffey Jr.",
  "wadela01"  = "LaMonte Wade Jr.",
  "mcculla02" = "Lance McCullers Jr.",
  "gurrilo01" = "Lourdes Gurriel Jr.",
  "garcilu04" = "Luis García Jr.",
  "roberlu01" = "Luis Robert Jr.",
  "leitema02" = "Mark Leiter Jr.",
  "harrimi04" = "Michael Harris II",
  "wrighmi01" = "Mike Wright Jr.",
  "acunaro01" = "Ronald Acuña Jr.",
  "kazmase01" = "Sean Kazmar Jr.",
  "longsh01"  = "Shed Long Jr.",
  "souzast01" = "Steven Souza Jr.",
  "lakintr01" = "Travis Lakins Sr.",
  "stoketr01" = "Troy Stokes Jr.",
  "nunovi01"  = "Vidal Nuño III",
  "guerrvl02" = "Vladimir Guerrero Jr."
)

# ── 3. Build bio from People ──────────────────────────────────────────────────
cat("Building bio from People...\n")

hof_inducted <- hof |>
  filter(inducted == "Y", category == "Player") |>
  distinct(playerID) |>
  mutate(hall_of_fame = "HOF")

bio <- people |>
  select(playerID, nameFirst, nameLast,
                birthYear, birthMonth, birthDay,
                birthCity, birthState, birthCountry,
                bats, throws, height, weight) |>
  mutate(
    name = ifelse(
      playerID %in% names(SUFFIX_NAMES),
      SUFFIX_NAMES[playerID],
      trimws(paste(
        ifelse(is.na(nameFirst), "", nameFirst),
        ifelse(is.na(nameLast),  "", nameLast)
      ))
    ),
    birth_date = dplyr::case_when(
      !is.na(birthYear) & !is.na(birthMonth) & !is.na(birthDay) ~
        sprintf("%04d-%02d-%02d", as.integer(birthYear),
                as.integer(birthMonth),
                as.integer(birthDay)),
      !is.na(birthYear) & !is.na(birthMonth) ~
        sprintf("%04d-%02d", as.integer(birthYear),
                as.integer(birthMonth)),
      !is.na(birthYear) ~ as.character(as.integer(birthYear)),
      TRUE ~ NA_character_
    ),
    birth_city    = birthCity,
    birth_state   = birthState,
    birth_country = birthCountry,
    height_in     = as.integer(height),
    weight_lbs    = as.integer(weight),
    # 0 = born in USA, 1 = born abroad, NA = birth country unknown
    # Note: Puerto Rico ("P.R.") is treated as foreign-born (= 1) since
    # Lahman stores it separately from "USA". Adjust if your research
    # treats PR as domestic.
    foreign_born  = dplyr::case_when(
      is.na(birthCountry)      ~ NA_integer_,
      birthCountry == "USA"    ~ 0L,
      TRUE                     ~ 1L
    )
  ) |>
  left_join(hof_inducted, by = "playerID") |>
  select(playerID, name, birth_date, birth_city, birth_state,
                birth_country, foreign_born, bats, throws,
                height_in, weight_lbs, hall_of_fame)

# ── 4. Compute season-level stats ─────────────────────────────────────────────
cat("Computing season stats...\n")

stats <- batting |>
  mutate(
    PA  = AB + BB + coalesce(HBP, 0L) + coalesce(SF, 0L),
    TB  = H  + coalesce(X2B, 0L) +
      2L * coalesce(X3B, 0L) +
      3L * coalesce(HR,  0L),
    BA  = ifelse(AB > 0, round(H / AB, 3), NA_real_),
    OBP = ifelse(
      (AB + BB + coalesce(HBP, 0L) + coalesce(SF, 0L)) > 0,
      round(
        (H + BB + coalesce(HBP, 0L)) /
          (AB + BB + coalesce(HBP, 0L) + coalesce(SF, 0L)), 3),
      NA_real_
    ),
    SLG = ifelse(AB > 0, round(TB / AB, 3), NA_real_),
    OPS = ifelse(!is.na(OBP) & !is.na(SLG),
                 round(OBP + SLG, 3), NA_real_)
  ) |>
  rename(
    season = yearID,
    team   = teamID,
    lg     = lgID,
    `2B`   = X2B,
    `3B`   = X3B
  ) |>
  left_join(bio, by = "playerID") |>
  left_join(people |> select(playerID, birthYear), by = "playerID") |>
  mutate(
    age = ifelse(!is.na(birthYear),
                 as.integer(season - birthYear),
                 NA_integer_)
  )

# ── 5. Build row_type and multi-team flags ────────────────────────────────────
cat("Building row types...\n")

stint_counts <- stats |>
  group_by(playerID, season) |>
  summarise(n_stints = n(), .groups = "drop")

stats <- stats |>
  left_join(stint_counts, by = c("playerID", "season")) |>
  mutate(multi_team = n_stints > 1)

single_rows <- stats |>
  filter(!multi_team) |>
  mutate(row_type = "single") |>
  select(-n_stints)

stint_rows <- stats |>
  filter(multi_team) |>
  mutate(row_type = "stint") |>
  select(-n_stints)

total_rows <- stint_rows |>
  group_by(
    playerID, name, season,
    birth_date, birth_city, birth_state, birth_country, foreign_born,
    bats, throws, height_in, weight_lbs, hall_of_fame, birthYear
  ) |>
  summarise(
    age   = first(age),
    team  = "TOTAL",
    lg    = NA_character_,
    G     = sum(G,    na.rm = TRUE),
    AB    = sum(AB,   na.rm = TRUE),
    PA    = sum(PA,   na.rm = TRUE),
    H     = sum(H,    na.rm = TRUE),
    `2B`  = sum(`2B`, na.rm = TRUE),
    `3B`  = sum(`3B`, na.rm = TRUE),
    HR    = sum(HR,   na.rm = TRUE),
    R     = sum(R,    na.rm = TRUE),
    RBI   = sum(RBI,  na.rm = TRUE),
    BB    = sum(BB,   na.rm = TRUE),
    SO    = sum(SO,   na.rm = TRUE),
    OBP   = ifelse(
      sum(PA, na.rm = TRUE) > 0,
      round(sum(OBP * PA, na.rm = TRUE) /
              sum(PA,       na.rm = TRUE), 3),
      NA_real_),
    SLG   = ifelse(
      sum(AB, na.rm = TRUE) > 0,
      round(sum(SLG * AB, na.rm = TRUE) /
              sum(AB,       na.rm = TRUE), 3),
      NA_real_),
    .groups = "drop"
  ) |>
  mutate(
    BA         = ifelse(AB > 0, round(H / AB, 3), NA_real_),
    OPS        = ifelse(!is.na(OBP) & !is.na(SLG),
                        round(OBP + SLG, 3), NA_real_),
    multi_team = TRUE,
    row_type   = "total"
  )

cat("  Single rows:", nrow(single_rows), "\n")
cat("  Stint rows :", nrow(stint_rows),  "\n")
cat("  Total rows :", nrow(total_rows),  "\n")

# ── 6. Combine all rows ───────────────────────────────────────────────────────
all_rows <- bind_rows(single_rows, stint_rows, total_rows) |>
  arrange(name, season, row_type)

# ── 7. Career summaries ───────────────────────────────────────────────────────
cat("Computing career summaries...\n")

for_career <- all_rows |> filter(row_type %in% c("single", "total"))

career_ops_df <- for_career |>
  group_by(playerID) |>
  summarise(
    career_ops = {
      obp_num <- sum(OBP * PA, na.rm = TRUE)
      obp_den <- sum(ifelse(!is.na(OBP), PA, 0L), na.rm = TRUE)
      slg_num <- sum(SLG * AB, na.rm = TRUE)
      slg_den <- sum(ifelse(!is.na(SLG), AB, 0L), na.rm = TRUE)
      if (obp_den > 0 && slg_den > 0)
        round((obp_num / obp_den) + (slg_num / slg_den), 3)
      else NA_real_
    },
    .groups = "drop"
  )

career_summary <- for_career |>
  group_by(playerID) |>
  summarise(
    seasons_played = n_distinct(season),
    career_g       = sum(G,   na.rm = TRUE),
    career_ab      = sum(AB,  na.rm = TRUE),
    career_h       = sum(H,   na.rm = TRUE),
    career_hr      = sum(HR,  na.rm = TRUE),
    career_rbi     = sum(RBI, na.rm = TRUE),
    career_bb      = sum(BB,  na.rm = TRUE),
    .groups = "drop"
  ) |>
  left_join(career_ops_df, by = "playerID")

# ── 8. Final join and column order ────────────────────────────────────────────
cat("Building final output...\n")

final <- all_rows |>
  left_join(career_summary, by = "playerID") |>
  select(
    name,
    birth_date, birth_city, birth_state, birth_country, foreign_born,
    bats, throws, height_in, weight_lbs, hall_of_fame,
    seasons_played, career_ops,
    career_g, career_ab, career_h, career_hr, career_rbi, career_bb,
    season, age, multi_team, team, lg, row_type,
    G, AB, PA, H, `2B`, `3B`, HR, R, RBI, BB, SO,
    BA, OBP, SLG, OPS
  ) |>
  arrange(name, season, row_type)

# ── 9. Sanity checks ──────────────────────────────────────────────────────────
cat("\nSanity checks:\n")

cat("  Row type counts:\n")
print(table(final$row_type))

cat("\n  Season range  :", min(final$season), "-", max(final$season), "\n")
cat("  Unique players:", n_distinct(final$name), "\n")

cat("\n  Barry Bonds:\n")
bb <- final |> filter(name == "Barry Bonds") |> slice(1)
cat("    seasons_played:", bb$seasons_played, "\n")
cat("    career_ops    :", bb$career_ops,     "\n")
cat("    career_hr     :", bb$career_hr,      "\n")
cat("    birth_country :", bb$birth_country,  "\n")
cat("    foreign_born  :", bb$foreign_born,   "\n")

cat("\n  Foreign born distribution:\n")
print(table(final |> distinct(name, foreign_born) |> pull(foreign_born),
            useNA = "ifany"))

cat("\n  Suffix players present:\n")
for (nm in c("Ken Griffey Jr.", "Vladimir Guerrero Jr.", "Fernando Tatis Jr.")) {
  n <- sum(final$name == nm, na.rm = TRUE)
  cat("   ", nm, ":", n, "rows\n")
}

cat("\n  Multi-team example (Aaron Boone 2003):\n")
print(
  final |>
    filter(name == "Aaron Boone", season == 2003) |>
    select(name, season, team, row_type, G, AB, H, OPS)
)

# ── 10. Write ─────────────────────────────────────────────────────────────────
cat("\nWriting", OUTPUT_CSV, "...\n")
write_csv(final, OUTPUT_CSV, na = "")
cat("  Done —", nrow(final), "rows x", ncol(final), "columns\n")
cat("  File size:", round(file.size(OUTPUT_CSV) / 1e6, 1), "MB\n")
