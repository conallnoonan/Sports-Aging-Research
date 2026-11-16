# ============================================================
# metro_merge.R
#
# Joins the metro population dataset (built by build_metro_population.R)
# onto the player-season stats dataset (built by build_csv.R).
#
# Join key: team + season (stats side) <-> teamID + year (metro side).
#
# COVERAGE NOTE:
# metro_population.csv only covers 2009-2024, while the stats dataset
# spans 1968-2025. Rows outside 2009-2024 will legitimately have NA
# metro population/lag values -- that's expected, not a bug. Rows with
# row_type == "total" (combined multi-team season summaries) will also
# always be NA, since a season split across two cities doesn't
# correspond to a single metro area.
#
# Output: mlb_with_metro_population.csv
# ============================================================

library(dplyr)
library(readr)

STATS_CSV  <- "mlb_1968_2025_with_bio.csv"
METRO_CSV  <- "metro_population.csv"
OUTPUT_CSV <- "mlb_with_metro_population.csv"

# ── 1. Load both datasets ────────────────────────────────────────────────────
cat("Loading datasets...\n")

stats <- read_csv(STATS_CSV, show_col_types = FALSE)
metro <- read_csv(METRO_CSV, show_col_types = FALSE)

cat("  Stats rows:", nrow(stats), "\n")
cat("  Metro rows:", nrow(metro), "\n")

metro_year_min <- min(metro$year)
metro_year_max <- max(metro$year)

cat("  Metro coverage:", metro_year_min, "-", metro_year_max, "\n")

# ── 2. Join ───────────────────────────────────────────────────────────────────
cat("Joining metro population onto stats...\n")

merged <- stats %>%
  left_join(
    metro %>%
      select(teamID, year, city, country, metro_population, metro_population_lag3avg),
    by = c("team" = "teamID", "season" = "year")
  )

# ── 3. Sanity checks ──────────────────────────────────────────────────────────
# A plain left_join will leave plenty of NAs for perfectly expected reasons
# (pre-2009/post-2024 seasons, "total" rows). The check below separates
# those out so a genuine crosswalk gap -- an in-range team code that
# metro_population.csv simply doesn't have -- doesn't get lost in the noise.
cat("\nSanity checks:\n")

n_total     <- nrow(merged)
n_matched   <- sum(!is.na(merged$metro_population))
n_unmatched <- n_total - n_matched

cat("  Total rows           :", n_total,   "\n")
cat("  Matched (has metro)   :", n_matched, "\n")
cat("  Unmatched (NA metro)  :", n_unmatched, "\n")

unmatched <- merged %>% filter(is.na(metro_population))

out_of_range <- unmatched %>%
  filter(season < metro_year_min | season > metro_year_max)

total_rows <- unmatched %>%
  filter(row_type == "total", season >= metro_year_min, season <= metro_year_max)

# Anything left after removing the two expected categories above is a real
# gap: an in-range, non-"total" row whose team code has no crosswalk entry
# at all in metro_population.csv.
unexplained <- unmatched %>%
  filter(
    season >= metro_year_min, season <= metro_year_max,
    row_type != "total"
  )

cat("\n  Unmatched breakdown:\n")
cat("    Out of metro's year range (", metro_year_min, "-", metro_year_max, "):",
    nrow(out_of_range), "(expected)\n")
cat("    'total' row_type within range                :", nrow(total_rows),
    "(expected -- no single metro applies)\n")
cat("    UNEXPLAINED (in-range, non-total, no match)   :", nrow(unexplained), "\n")

if (nrow(unexplained) > 0) {
  gap_teams <- unexplained %>% distinct(team) %>% arrange(team)
  cat("\n  WARNING: the following team codes fall inside metro_population's covered\n")
  cat("  range but have no crosswalk entry -- likely a team code missing from\n")
  cat("  build_metro_population.R's team_crosswalk (e.g. a rebrand/relocation not\n")
  cat("  yet added, such as a mid-range team rename):\n")
  print(gap_teams)
}

# ── 4. Write output ───────────────────────────────────────────────────────────
cat("\nWriting", OUTPUT_CSV, "...\n")
write_csv(merged, OUTPUT_CSV, na = "")
cat("  Done —", nrow(merged), "rows x", ncol(merged), "columns\n")