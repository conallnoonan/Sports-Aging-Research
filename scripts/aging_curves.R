# ==============================================================================
# MLB aging curves — WAR per season and OPS
# Input : mlb_1968_2025_with_bio.csv
# Output: output/seasons_clean_with_cohort.csv
#         output/fig1_war_full_sample.png
#         output/fig2_war_<cohort>.png        (one file per cohort)
#         output/fig3_ops_full_sample.png
#         output/fig4_ops_<cohort>.png        (one file per cohort)
# Packages: tidyverse, viridisLite
# ==============================================================================

library(tidyverse)

# ---- Settings ----------------------------------------------------------------
IN_FILE <- "data/mlb_1968_2025_with_bio.csv"
OUT_DIR <- "output"
MIN_PA  <- 200   # minimum PA for a season to enter the curves
AGE_MIN <- 21
AGE_MAX <- 37    # common observation window upper bound
MIN_N   <- 30    # minimum player-seasons per age cell to plot

dir.create(OUT_DIR, showWarnings = FALSE, recursive = TRUE)

# ---- 1. Read and collapse to one row per player-season -----------------------
# Three row types in the raw file:
#   "single" — one team, one row (clean)
#   "stint"  — one row per team in a multi-team season
#   "total"  — combined row for multi-team season; WAR is the stint WAR summed
#              (inflated) and OBP/SLG/OPS are summed across stints (wrong)
#
# Fix: drop stint rows; for total rows, take WAR from the first stint
# (it's the same full-season figure on every stint row) and rebuild
# OBP (PA-weighted) and SLG (AB-weighted) from the stints.

raw <- read_csv(IN_FILE, show_col_types = FALSE) %>%
  mutate(birth_year = as.integer(substr(birth_date, 1, 4)))

stint_fix <- raw %>%
  filter(row_type == "stint") %>%
  group_by(playerID, season) %>%
  summarise(
    WAR_fix = first(WAR),
    OBP_fix = sum(OBP * PA, na.rm = TRUE) / sum(PA, na.rm = TRUE),
    SLG_fix = sum(SLG * AB, na.rm = TRUE) / sum(AB, na.rm = TRUE),
    .groups = "drop"
  )

seasons <- raw %>%
  filter(row_type != "stint") %>%
  left_join(stint_fix, by = c("playerID", "season")) %>%
  mutate(
    is_total = row_type == "total",
    WAR_s    = if_else(is_total, WAR_fix, WAR),
    OBP_s    = if_else(is_total, OBP_fix, OBP),
    SLG_s    = if_else(is_total, SLG_fix, SLG),
    OPS_s    = OBP_s + SLG_s,
    WAR600   = WAR_s / PA * 600
  ) %>%
  select(playerID, name, birth_year, season, age, team, primary_pos,
         PA, AB, G, WAR_s, WAR600, OBP_s, SLG_s, OPS_s, career_war)

stopifnot(!any(duplicated(seasons[c("playerID", "season")])))

# ---- 2. Birth-cohort variable ------------------------------------------------
# Four 10-year cohorts, 1948–1987.
#
# Lower bound 1948: players born before 1948 were ≥ 20 when the data starts
#   in 1968, so their early-career ages may be left-truncated.
#
# Upper bound 1987: a player born in 1987 turns 37 in 2024, so their age-37
#   season is observable in this dataset. Born 1988+ turns 37 in 2025 or
#   later — whether we can observe that depends on the right-censoring filter
#   below, so they are excluded from cohorts here.

cohort_breaks <- c(1947, 1957, 1967, 1977, 1987)
cohort_labels <- c("1948\u201357", "1958\u201367", "1968\u201377", "1978\u201387")

seasons <- seasons %>%
  mutate(cohort = cut(birth_year,
                      breaks = cohort_breaks,
                      labels = cohort_labels,
                      right  = TRUE))

# ---- 3. Right-censoring filter (Interpretation A) ----------------------------
# Remove players whose LAST SEASON is 2024 or 2025 AND who have not yet
# reached age 37. These are still-active players whose career arc is
# incomplete — keeping them would artificially compress late-age averages.
#
# Players who retired before 37 for any other reason (injury, performance,
# release) are retained; that early exit is a real part of the aging story,
# not a data artifact.
#
# The right_censored flag is preserved in the output CSV for auditability.

player_summary <- seasons %>%
  group_by(playerID) %>%
  summarise(
    max_age     = max(age,    na.rm = TRUE),
    last_season = max(season, na.rm = TRUE),
    .groups     = "drop"
  ) %>%
  mutate(right_censored = last_season >= 2024 & max_age < 37)

cat(sprintf(
  "Right-censored players removed: %d of %d total players (%.1f%%)\n",
  sum(player_summary$right_censored),
  nrow(player_summary),
  100 * mean(player_summary$right_censored)
))

seasons <- seasons %>%
  left_join(
    player_summary %>% select(playerID, max_age, last_season, right_censored),
    by = "playerID"
  ) %>%
  filter(!right_censored)

write_csv(seasons, file.path(OUT_DIR, "seasons_clean_with_cohort.csv"))

# ---- 4. Analysis sample ------------------------------------------------------
# Full sample: PA filter + age window, all birth years
# Cohort sample: further restricted to the four defined cohorts

q  <- seasons %>% filter(PA >= MIN_PA, between(age, AGE_MIN, AGE_MAX))
qc <- q %>% filter(!is.na(cohort))

cat(sprintf("Full sample:   %d player-seasons, %d players\n",
            nrow(q), n_distinct(q$playerID)))
cat(sprintf("Cohort sample: %d player-seasons, %d players\n",
            nrow(qc), n_distinct(qc$playerID)))
print(
  qc %>%
    group_by(cohort) %>%
    summarise(players = n_distinct(playerID), obs = n(), .groups = "drop")
)

# ---- 5. Curve computation helper ---------------------------------------------
# Returns mean of `metric`, player-season count, and unique player count per
# age (and any additional grouping variables passed via ...).
# Defaults to WAR_s so existing calls in Sections 7–8 need no changes.
# Cells below MIN_N player-seasons are dropped.

age_curve <- function(data, ..., metric = "WAR_s") {
  data %>%
    group_by(..., age) %>%
    summarise(
      mean      = mean(.data[[metric]], na.rm = TRUE),
      n_seasons = n(),
      n_players = n_distinct(playerID),
      .groups   = "drop"
    ) %>%
    filter(n_seasons >= MIN_N)
}

# ---- 6. Shared theme ---------------------------------------------------------
theme_set(
  theme_classic(base_size = 11) +
    theme(
      strip.background = element_blank(),
      strip.text       = element_text(face = "bold"),
      legend.position  = "right"
    )
)

cohort_cols <- setNames(
  viridisLite::viridis(4, end = 0.85),
  cohort_labels
)

# ---- 7. Figure 1: WAR per season, full sample --------------------------------
full     <- age_curve(q)
peak_age <- full$age[which.max(full$mean)]

fig1 <- ggplot(full, aes(age, mean)) +
  geom_line(color = "#1f4e79", linewidth = 0.7) +
  geom_point(aes(size = n_players), color = "#1f4e79") +
  geom_vline(xintercept = peak_age, linetype = "dotted", color = "grey40") +
  annotate("text",
           x     = peak_age,
           y     = -Inf,
           label = paste("peak: age", peak_age),
           hjust = -0.1, vjust = -0.5,
           size  = 3, color = "grey30") +
  scale_size_continuous(
    name   = "Players",
    range  = c(1.5, 5),
    breaks = c(100, 300, 500, 700)
  ) +
  scale_x_continuous(breaks = seq(AGE_MIN, AGE_MAX, by = 2)) +
  labs(
    x        = "Age",
    y        = "WAR per season",
    title    = sprintf(
      "WAR per season \u2014 full sample (PA \u2265 %d, ages %d\u2013%d)",
      MIN_PA, AGE_MIN, AGE_MAX),
    subtitle = sprintf(
      "Age cells with fewer than %d player-seasons omitted",
      MIN_N)
  )

ggsave(file.path(OUT_DIR, "fig1_war_full_sample.png"), fig1,
       width = 10, height = 5.5, dpi = 160)

# ---- 8. Figures 2a–2d: WAR per season, one plot per birth cohort -------------
# Computed once across all cohorts so the y-axis range is shared and the plots
# are directly visually comparable when placed side by side.
by_cohort <- age_curve(qc, cohort)

y_shared <- range(by_cohort$mean, na.rm = TRUE) * c(0.95, 1.05)

for (coh in cohort_labels) {
  
  coh_data <- by_cohort %>% filter(cohort == coh)
  peak_age <- coh_data$age[which.max(coh_data$mean)]
  
  fig <- ggplot(coh_data, aes(age, mean)) +
    geom_line(color = cohort_cols[coh], linewidth = 0.7) +
    geom_point(aes(size = n_players), color = cohort_cols[coh]) +
    geom_vline(xintercept = peak_age, linetype = "dotted", color = "grey40") +
    annotate("text",
             x     = peak_age,
             y     = -Inf,
             label = paste("peak: age", peak_age),
             hjust = -0.1, vjust = -0.5,
             size  = 3, color = "grey30") +
    scale_size_continuous(
      name   = "Players",
      range  = c(1.5, 5),
      breaks = c(50, 150, 300, 450)
    ) +
    scale_x_continuous(breaks = seq(AGE_MIN, AGE_MAX, by = 2)) +
    scale_y_continuous(limits = y_shared) +
    labs(
      x        = "Age",
      y        = "WAR per season",
      title    = sprintf("WAR per season \u2014 birth cohort %s", coh),
      subtitle = sprintf(
        "Point size = players at that age  |  cells with < %d player-seasons omitted",
        MIN_N)
    )
  
  # File name: strip the en-dash so it's shell-safe (e.g. fig2_war_1948_57.png)
  safe_coh <- gsub("\u2013", "_", coh)
  ggsave(file.path(OUT_DIR, sprintf("fig2_war_%s.png", safe_coh)), fig,
         width = 10, height = 5.5, dpi = 160)
  
  cat(sprintf("  Saved fig2_war_%s.png  (peak age %d, %d obs)\n",
              safe_coh, peak_age, nrow(coh_data)))
}

# ---- 9. Figure 3: OPS, full sample -------------------------------------------
full_ops <- age_curve(q, metric = "OPS_s")
peak_ops <- full_ops$age[which.max(full_ops$mean)]

fig3 <- ggplot(full_ops, aes(age, mean)) +
  geom_line(color = "#7b2d8b", linewidth = 0.7) +
  geom_point(aes(size = n_players), color = "#7b2d8b") +
  geom_vline(xintercept = peak_ops, linetype = "dotted", color = "grey40") +
  annotate("text",
           x     = peak_ops,
           y     = -Inf,
           label = paste("peak: age", peak_ops),
           hjust = -0.1, vjust = -0.5,
           size  = 3, color = "grey30") +
  scale_size_continuous(
    name   = "Players",
    range  = c(1.5, 5),
    breaks = c(100, 300, 500, 700)
  ) +
  scale_x_continuous(breaks = seq(AGE_MIN, AGE_MAX, by = 2)) +
  labs(
    x        = "Age",
    y        = "OPS",
    title    = sprintf(
      "OPS — full sample (PA ≥ %d, ages %d–%d)",
      MIN_PA, AGE_MIN, AGE_MAX),
    subtitle = sprintf(
      "Age cells with fewer than %d player-seasons omitted",
      MIN_N)
  )

ggsave(file.path(OUT_DIR, "fig3_ops_full_sample.png"), fig3,
       width = 10, height = 5.5, dpi = 160)

# ---- 10. Figures 4a–4d: OPS, one plot per birth cohort -----------------------
by_cohort_ops <- age_curve(qc, cohort, metric = "OPS_s")

y_shared_ops <- range(by_cohort_ops$mean, na.rm = TRUE) * c(0.98, 1.02)

for (coh in cohort_labels) {

  coh_data <- by_cohort_ops %>% filter(cohort == coh)
  peak_age <- coh_data$age[which.max(coh_data$mean)]

  fig <- ggplot(coh_data, aes(age, mean)) +
    geom_line(color = cohort_cols[coh], linewidth = 0.7) +
    geom_point(aes(size = n_players), color = cohort_cols[coh]) +
    geom_vline(xintercept = peak_age, linetype = "dotted", color = "grey40") +
    annotate("text",
             x     = peak_age,
             y     = -Inf,
             label = paste("peak: age", peak_age),
             hjust = -0.1, vjust = -0.5,
             size  = 3, color = "grey30") +
    scale_size_continuous(
      name   = "Players",
      range  = c(1.5, 5),
      breaks = c(50, 150, 300, 450)
    ) +
    scale_x_continuous(breaks = seq(AGE_MIN, AGE_MAX, by = 2)) +
    scale_y_continuous(limits = y_shared_ops) +
    labs(
      x        = "Age",
      y        = "OPS",
      title    = sprintf("OPS — birth cohort %s", coh),
      subtitle = sprintf(
        "Age cells with fewer than %d player-seasons omitted",
        MIN_N)
    )

  safe_coh <- gsub("–", "_", coh)
  ggsave(file.path(OUT_DIR, sprintf("fig4_ops_%s.png", safe_coh)), fig,
         width = 10, height = 5.5, dpi = 160)

  cat(sprintf("  Saved fig4_ops_%s.png  (peak age %d, %d obs)\n",
              safe_coh, peak_age, nrow(coh_data)))
}

cat("Done. Files written to", normalizePath(OUT_DIR), "\n")