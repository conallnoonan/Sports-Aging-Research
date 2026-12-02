# Sports-Aging-Research

**The Baseball Aging Curve Project** — a life-course study of MLB position-player performance, 1968–2025.

This repository builds a player-season panel of Major League Baseball position players from the Lahman database and Baseball-Reference WAR. It adds biographical, All-Star, family-relationship, and metro-population context to that panel. It then estimates age–performance curves by birth cohort and studies the network structure of shared rosters.

> Research project advised by Dr. Hyungmin Cha, Department of Sociology, University of Washington.

---

## Table of Contents

- [Research Questions](#research-questions)
- [Repository Structure](#repository-structure)
- [Data Sources](#data-sources)
- [Getting Started](#getting-started)
- [Pipeline](#pipeline)
- [Datasets](#datasets)
- [Analysis](#analysis)
- [Figures](#figures)
- [Known Issues & Notes](#known-issues--notes)
- [Contributors](#contributors)
- [License](#license)
- [Acknowledgments](#acknowledgments)

---

## Research Questions

1. What is the typical shape of an MLB position player's performance curve (WAR, OPS) across ages 21–37?
2. Do aging curves differ across birth cohorts (1948–57, 1958–67, 1968–77, 1978–87)?
3. Do aging curves differ for foreign-born players, and does the size of a player's home metro area matter?
4. How do co-roster networks and family ties among players shape career trajectories?

---

## Repository Structure

```
Sports-Aging-Research/
├── data/                               # Built datasets (CSV + JSON)
│   ├── mlb_1968_2025.csv / .json       # Base player-season stats
│   ├── mlb_1968_2025_with_bio.csv / .json
│   ├── mlb_1968_2026_with_bio.csv      # Latest build_csv.R output (END_YEAR = 2026)
│   ├── mlb_1968_2025_enriched.json
│   ├── mlb_1968_2025_relatives.json    # Player JSON with Retrosheet-style id1
│   ├── relatives.csv                   # Family ties (id1 / relation / id2)
│   ├── relatives_network.csv / .json   # Player-keyed relatives network
│   ├── metro_population.csv            # Team metro population, 2009–2024
│   ├── metro_2009_onward.csv
│   ├── mlb_with_metro_population.csv   # Stats + metro population
│   └── seasons_clean_with_cohort.csv   # Aging-curve analysis sample
├── scripts/
│   ├── build_csv.R                     # Main dataset builder
│   ├── to_json.py                      # CSV → nested JSON keyed by player
│   ├── add_relatives_id.R              # Adds Retrosheet-style id1 to player JSON
│   ├── relatives_network.R             # Builds relatives network JSON
│   ├── json_to_csv.py                  # Flattens relatives network to CSV
│   ├── metro.R                         # Builds team metro-population dataset
│   ├── metro_merge.R                   # Joins metro population onto stats
│   ├── can_census.R                    # Statistics Canada census exploration
│   ├── census_merge.R                  # U.S. ACS exploration
│   ├── aging_curves.R                  # WAR / OPS aging curves by cohort
│   ├── init_regress.R                  # Initial EDA + regressions
│   ├── birth_countries.R               # Birth-country breakdowns
│   ├── plot_ops.R                      # OPS-by-age plotting snippets
│   ├── distribution_test.ipynb         # OPS / WAR distribution checks
│   ├── mlb_community_clustering.py     # Co-roster network community detection
│   ├── query.py                        # DuckDB queries over the player JSON
│   └── column_check.py                 # pybaseball column inspection helper
├── output/                             # aging_curves.R outputs
├── visualizations/                     # Saved figures
└── README.md
```

---

## Data Sources

| Source | Accessed via | Used for |
|---|---|---|
| [Lahman Baseball Database](https://www.seanlahman.com/baseball-archive/statistics/) | `Lahman` R package | `Batting`, `People`, `Appearances`, `HallOfFame`, `AllstarFull` |
| [Baseball-Reference WAR](https://www.baseball-reference.com/) | `war_daily_bat.txt`, `war_daily_pitch.txt` (fetched at run time) | Season WAR, bridged to Lahman via `bbrefID` |
| Retrosheet-style relatives list | `data/relatives.csv` | Family ties between players |
| U.S. Census Bureau ACS 5-Year | `tidycensus` | U.S. team metro (CBSA) population |
| Statistics Canada | `cansim`, `cancensus` | Toronto CMA population |
| Baseball-Reference batting (via `pybaseball`) | `column_check.py` | Column inspection only |

---

## Getting Started

### Requirements

**R** (≥ 4.x):

```r
install.packages(c(
  "Lahman", "dplyr", "tidyr", "readr", "tidyverse", "jsonlite",
  "ggplot2", "viridisLite", "tidycensus", "cansim", "cancensus", "kableExtra"
))
```

**Python** (≥ 3.x):

```bash
pip install pandas numpy networkx python-louvain leidenalg python-igraph \
            scikit-learn matplotlib scipy duckdb pybaseball
```

### API keys

The metro-population scripts need a **U.S. Census API key** and, for `can_census.R`, a **CensusMapper API key**. Get your own keys and set them locally; for example, set the U.S. key as an environment variable:

```bash
export CENSUS_API_KEY="your-key-here"
```

Never commit keys to the repository.

### Quick start

```bash
git clone https://github.com/conallnoonan/Sports-Aging-Research.git
cd Sports-Aging-Research
Rscript scripts/build_csv.R
Rscript scripts/aging_curves.R
```

---

## Pipeline

```
Lahman + BRef WAR ──► build_csv.R ──► mlb_1968_20XX_with_bio.csv
                                         │
          ┌──────────────────────────────┼───────────────────────────────┐
          ▼                              ▼                               ▼
     to_json.py                   metro.R ─► metro_merge.R          aging_curves.R
          │                              │                               │
          ▼                              ▼                               ▼
  add_relatives_id.R          mlb_with_metro_population.csv     output/ figures +
          │                                                    seasons_clean_with_cohort.csv
          ▼
  relatives_network.R ─► json_to_csv.py ─► relatives_network.csv
```

### 1. `build_csv.R` — main dataset

- Loads the Lahman tables for `START_YEAR`–`END_YEAR`.
- **Drops pitchers.** A player-season is kept when games at non-pitching positions (C, 1B, 2B, 3B, SS, LF, CF, RF, OF, DH) exceed games pitched, so two-way players are handled correctly. Lahman `Appearances` runs through 2021. For 2022 and later, every batting row is kept, because under the universal DH pitchers rarely bat.
- Assigns `primary_pos` as the position with the most games played (C, 1B, 2B, 3B, SS, OF, DH).
- Fetches Baseball-Reference WAR and bridges it to Lahman `playerID` through `bbrefID`. The string `"NULL"` is read as missing.
- Builds the `all_star` flag from `AllstarFull` (one flag per player-season).
- Adds biographical fields, `foreign_born`, Hall of Fame status, and career summaries.

### 2. `to_json.py` — nested JSON

Converts the CSV into a JSON object keyed by player name. Each player has `bio`, `career_summary`, and a `seasons` array.

### 3. Relatives network

| Script | Input | Output |
|---|---|---|
| `add_relatives_id.R` | `mlb_1968_2025_with_bio.json`, `relatives.csv` | `mlb_1968_2025_relatives.json` |
| `relatives_network.R` | `mlb_1968_2025_relatives.json`, `relatives.csv` | `relatives_network.json` |
| `json_to_csv.py` | `relatives_network.json` | `relatives_network.csv` (one row per tie) |

`id1` is a Retrosheet-style ID made of 4 letters of the last name, 1 letter of the first name, and a 3-digit number (for example `bondb101`). Ambiguous IDs, such as a father and son with the same initials, are numbered by birth date.

### 4. Metro population

- **`metro.R`** builds `metro_population.csv`, the team metro population for **2009–2024**. It also computes a **3-year lagged average** (the mean of t−1, t−2, and t−3) to smooth noise in the ACS estimates.
  - U.S. metros come from ACS 5-Year estimates, which only go back to 2009.
  - Toronto comes from Statistics Canada CMA estimates. Montréal (1998–2004) is excluded because it falls entirely before 2009.
- **`metro_merge.R`** joins the population data onto player-seasons by `team` + `season` ↔ `teamID` + `year` and writes `mlb_with_metro_population.csv`.

---

## Datasets

### `mlb_1968_20XX_with_bio.csv`

Each row is a player-season-team, and `row_type` says which kind:

| `row_type` | Meaning |
|---|---|
| `single` | The player spent the full season with one team |
| `stint` | One team's part of a multi-team season |
| `total` | Combined totals for a multi-team season |

| Group | Columns |
|---|---|
| Identity | `playerID`, `name` |
| Bio | `birth_date`, `birth_city`, `birth_state`, `birth_country`, `bats`, `throws`, `height_in`, `weight_lbs`, `hall_of_fame`, `foreign_born` |
| Career summary | `seasons_played`, `career_war`, `career_ops`, `career_g`, `career_ab`, `career_h`, `career_hr`, `career_rbi`, `career_bb` |
| Season | `season`, `age`, `multi_team`, `team`, `lg`, `row_type`, `primary_pos`, `all_star` |
| Stats | `G`, `AB`, `PA`, `H`, `2B`, `3B`, `HR`, `R`, `RBI`, `BB`, `SO`, `BA`, `OBP`, `SLG`, `OPS`, `WAR` |

### `metro_population.csv`

`teamID`, `city`, `country`, `year`, `metro_population`, `metro_population_lag3avg`

### `relatives_network.csv`

One row per family tie. Columns: player identity (`name`, `id1`), bio fields, career summary fields, and tie fields (`tie_lahman_id`, `tie_name`, `relation`).

### `seasons_clean_with_cohort.csv`

One row per player-season with stint rows collapsed, plus a birth `cohort` column. See [Aging curves](#aging-curves-aging_curvesr).

---

## Analysis

### Aging curves (`aging_curves.R`)

- **Collapsing to player-seasons:** stint rows are dropped. For `total` rows, WAR is taken from a single stint, OBP is rebuilt weighted by PA, and SLG is rebuilt weighted by AB.
- **Sample:** seasons with at least 200 PA, ages 21–37, and at least 30 player-seasons per age cell.
- **Birth cohorts:** 1948–57, 1958–67, 1968–77, and 1978–87.
- **Outputs:** mean WAR and OPS by age, for the full sample and for each cohort.

### Co-roster community clustering (`mlb_community_clustering.py`)

- **Graph:** players are nodes, and an edge joins two players who shared a team-season. Edge weight is the number of shared seasons, with a minimum of 100 PA.
- **Community detection:** Louvain, or Leiden if `leidenalg` is installed, run across several seeds. Girvan–Newman is run on a WAR-ranked subgraph.
- **Diagnostics:** an era-vs-community overlap check, modularity compared with a degree-preserving random null graph, and partition stability measured by the Adjusted Rand Index.
- **Output:** `mlb_communities.png`, with node size scaled by career WAR.

### Exploratory work

- `init_regress.R`: WAR trends for domestic- and foreign-born players, 2015–2025
- `birth_countries.R`: player counts by birth country
- `distribution_test.ipynb`: OPS and WAR distributions, skew and kurtosis, Q–Q plots
- `query.py`: DuckDB SQL over the nested player JSON

---

## Figures

| File | Description |
|---|---|
| `fig1_war_full_sample.png` | WAR per season by age, full sample |
| `fig2_war_<cohort>.png` | WAR per season by age, one figure per birth cohort |
| `fig2_war_by_cohort.png` | WAR aging curves, all cohorts overlaid |
| `fig3_ops_full_sample.png` | OPS by age, full sample |
| `fig4_ops_<cohort>.png` | OPS by age, one figure per birth cohort |
| `mlb_communities.png` | Co-roster network communities |

---

## Known Issues & Notes

- **Working directories:** most scripts read and write bare filenames such as `mlb_1968_2025_with_bio.csv`, so they expect to run from inside `data/`. `aging_curves.R` instead expects to run from the repository root (`data/…`, `output/`).
- **File years:** `build_csv.R` currently uses `END_YEAR = 2026` and writes `mlb_1968_2026_with_bio.csv`. Downstream scripts still read `mlb_1968_2025_with_bio.csv`.
- **Metro coverage:** metro population exists only for 2009–2024. Rows outside that window, and all `total` rows, have `NA` metro values by design.
- **Stint rows:** to avoid double-counting multi-team seasons, keep `single` and `total` rows and drop `stint` rows.
- **Run time:** `build_csv.R` downloads the Baseball-Reference WAR files on every run.
- **Pseudoreplication:** collapse to one row per player before running any career-level regression.

---

## Contributors

- **Conall Noonan** — Research Assistant, University of Washington
- **Dr. Hyungmin Cha** — Faculty Advisor, Department of Sociology, University of Washington

---

## License

The code in this repository is released under the [MIT License](LICENSE).

The Lahman Baseball Database is licensed separately under CC BY-SA 3.0.

---

## Acknowledgments

- Sean Lahman and contributors to the Lahman Baseball Database
- Baseball-Reference for WAR data
- Retrosheet
- U.S. Census Bureau and Statistics Canada for population estimates
