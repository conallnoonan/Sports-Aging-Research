"""
MLB JSON → CSV Flattener
-------------------------
Converts the nested mlb_1968_2025_with_bio.json back to a flat CSV
where each row is one player-season, with bio fields repeated on every row.

Multi-team seasons:
  Each stint becomes its own row (team-level granularity).
  A combined totals row is also written with team = "TOTAL" so
  season-level aggregations remain easy without double-counting.

Output columns:
  Identity       : name
  Bio            : birth_date, birth_city, birth_state, birth_country,
                   bats, throws, height_in, weight_lbs, hall_of_fame
  Career summary : career_war, career_hr, career_h, career_g,
                   career_ab, career_rbi, career_bb, seasons_played
  Season         : season, age, multi_team, team, lg
  Stats          : G, AB, PA, H, 2B, 3B, HR, R, RBI, BB, SO,
                   BA, OBP, SLG, OPS, WAR
  Row type       : row_type  ('single' | 'stint' | 'total')
"""

import json
import pandas as pd

# ── config ────────────────────────────────────────────────────────────────────

JSON_IN  = "mlb_1968_2025_with_bio.json"
CSV_OUT  = "mlb_1968_2025_with_bio.csv"

STAT_COLS = ["G", "AB", "PA", "H", "2B", "3B", "HR",
             "R", "RBI", "BB", "SO", "BA", "OBP", "SLG", "OPS", "WAR"]

BIO_COLS = ["birth_date", "birth_city", "birth_state", "birth_country",
            "bats", "throws", "height_in", "weight_lbs", "hall_of_fame"]

CAREER_COLS = ["seasons_played", "career_war", "career_ops", "career_g", "career_ab",
               "career_h", "career_hr", "career_rbi", "career_bb"]


# ── load ──────────────────────────────────────────────────────────────────────

print(f"Loading {JSON_IN} …")
with open(JSON_IN, encoding="utf-8") as f:
    data = json.load(f)
print(f"  {len(data):,} players loaded")


# ── flatten ───────────────────────────────────────────────────────────────────

print("Flattening to rows …")
rows = []

for name, player in data.items():

    bio     = player.get("bio", {})
    career  = player.get("career_summary", {})
    seasons = player.get("seasons", [])

    # Fields repeated on every row for this player
    base = {"name": name}

    for col in BIO_COLS:
        base[col] = bio.get(col)

    for col in CAREER_COLS:
        base[col] = career.get(col)

    for season in seasons:
        season_base = {
            **base,
            "season":     season["season"],
            "age":        season.get("age"),
            "multi_team": season.get("multi_team", False),
        }

        if not season.get("multi_team"):
            # ── single-team season: one row ───────────────────────────────
            row = {
                **season_base,
                "team":     season.get("team"),
                "lg":       season.get("lg"),
                "row_type": "single",
            }
            for col in STAT_COLS:
                row[col] = season.get("stats", {}).get(col)
            rows.append(row)

        else:
            # ── multi-team season: one row per stint + one totals row ─────
            for stint in season.get("stints", []):
                row = {
                    **season_base,
                    "team":     stint.get("team"),
                    "lg":       stint.get("lg"),
                    "row_type": "stint",
                }
                for col in STAT_COLS:
                    row[col] = stint.get("stats", {}).get(col)
                rows.append(row)

            # Combined season totals row
            totals_row = {
                **season_base,
                "team":     "TOTAL",
                "lg":       None,
                "row_type": "total",
            }
            for col in STAT_COLS:
                totals_row[col] = season.get("stats", {}).get(col)
            rows.append(totals_row)


# ── build dataframe ───────────────────────────────────────────────────────────

print("Building DataFrame …")
df = pd.DataFrame(rows)

# Enforce sensible column order
col_order = (
    ["name"]
    + BIO_COLS
    + CAREER_COLS
    + ["season", "age", "multi_team", "team", "lg", "row_type"]
    + STAT_COLS
)
df = df[col_order]

# Tidy dtypes
int_cols = ["season", "G", "AB", "PA", "H", "2B", "3B", "HR", "R", "BB",
            "height_in", "weight_lbs", "career_g", "career_ab",
            "career_h", "career_hr", "career_rbi", "career_bb", "seasons_played"]
for col in int_cols:
    df[col] = pd.to_numeric(df[col], errors="coerce").astype("Int64")

float_cols = ["age", "RBI", "SO", "BA", "OBP", "SLG", "OPS", "WAR",
              "career_war"]
for col in float_cols:
    df[col] = pd.to_numeric(df[col], errors="coerce")


# ── write ─────────────────────────────────────────────────────────────────────

print(f"Writing {CSV_OUT} …")
df.to_csv(CSV_OUT, index=False)

import os
size_mb = os.path.getsize(CSV_OUT) / 1_048_576
print(f"  Done — {len(df):,} rows × {len(df.columns)} columns — {size_mb:.1f} MB")


# ── sanity checks ─────────────────────────────────────────────────────────────

print("\nSanity checks:")

print("\n  Row type counts:")
print(df["row_type"].value_counts().to_string())

print("\n  Birth country distribution (top 10):")
print(df.drop_duplicates("name")["birth_country"].value_counts().head(10).to_string())

print("\n  Barry Bonds — first 3 rows:")
bonds = df[df["name"] == "Barry Bonds"].head(3)
print(bonds[["name", "birth_country", "season", "team", "HR", "WAR", "hall_of_fame"]].to_string(index=False))

print("\n  Multi-team season example (Aaron Guiel 2006):")
guiel = df[(df["name"] == "Aaron Guiel") & (df["season"] == 2006)]
print(guiel[["name", "season", "team", "row_type", "G", "HR", "WAR"]].to_string(index=False))
