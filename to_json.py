"""
MLB Outfielders CSV → Nested JSON Converter
--------------------------------------------
Output structure per player:

{
  "Barry Bonds": {
    "bio": {
      "birth_date": null,        ← ready for biographical data merge
      "birth_city": null,
      "birth_state": null,
      "birth_country": null,
      "bats": null,
      "throws": null,
      "height_in": null,
      "weight_lbs": null
    },
    "career_summary": {
      "seasons_played": 22,
      "teams": ["PIT", "SFN"],
      "career_war": 162.4,
      "career_hr": 762,
      "career_h": 2935
    },
    "seasons": [
      {
        "season": 1986,
        "age": 21,
        "team": "PIT",
        "lg": "NL",
        "stats": { ... }
      },
      {
        "season": 2000,
        "age": 35,
        "team": ["SFN", "---"], ← multi-team season: list of stints
        "lg": "NL",
        "stats": { ... }        ← combined totals row included
      }
    ]
  }
}

Multi-team seasons:
  Baseball Reference emits one row per team stint PLUS a combined
  "2TM" / "3TM" / "4TM" totals row. We keep all stint rows AND the
  totals row so nothing is lost, and flag the season with
  "multi_team": true for easy filtering downstream.
"""

import pandas as pd
import json
import math
import sys
from collections import defaultdict

# ── helpers ───────────────────────────────────────────────────────────────────

def clean(value):
    """Convert numpy/pandas scalars to plain Python types; map NaN → None."""
    if isinstance(value, float) and math.isnan(value):
        return None
    if hasattr(value, "item"):          # numpy scalar → Python native
        return value.item()
    return value


STAT_COLS = ["G", "AB", "PA", "H", "2B", "3B", "HR",
             "R", "RBI", "BB", "SO", "BA", "OBP", "SLG", "OPS", "WAR"]

CUMULATIVE = {"G", "AB", "PA", "H", "2B", "3B", "HR", "R", "RBI", "BB", "SO"}
RATE       = {"BA", "OBP", "SLG", "OPS", "WAR"}   # keep as-is from source


def row_to_stats(row: pd.Series) -> dict:
    return {col: clean(row[col]) for col in STAT_COLS}


def bio_shell() -> dict:
    """Empty biographical block — ready for a Lahman / Baseball Reference merge."""
    return {
        "birth_date":    None,
        "birth_city":    None,
        "birth_state":   None,
        "birth_country": None,
        "bats":          None,
        "throws":        None,
        "height_in":     None,
        "weight_lbs":    None,
    }


# ── load ──────────────────────────────────────────────────────────────────────

INPUT_CSV  = "mlb_1968_2025.csv"
OUTPUT_JSON = "mlb_1968_2025.json"

print(f"Loading {INPUT_CSV} …")
df = pd.read_csv(INPUT_CSV)
print(f"  {len(df):,} rows | {df['Name'].nunique():,} unique players "
      f"| seasons {df['Season'].min()}–{df['Season'].max()}")


# ── multi-team sentinel values used by Baseball Reference ─────────────────────
TOTALS_TOKENS = {"2TM", "3TM", "4TM", "TOT"}


# ── build player dictionary ───────────────────────────────────────────────────

print("Building nested player dictionary …")

players: dict = {}

for name, player_df in df.groupby("Name"):

    player_df = player_df.sort_values("Season")

    # ── seasons ──────────────────────────────────────────────────────────────
    seasons = []

    for season_num, season_df in player_df.groupby("Season"):

        teams_this_season = season_df["Team"].tolist()
        is_multi = len(teams_this_season) > 1

        if is_multi:
            # Separate stint rows from the combined totals row
            stint_rows  = season_df[~season_df["Team"].isin(TOTALS_TOKENS)]
            totals_rows = season_df[ season_df["Team"].isin(TOTALS_TOKENS)]

            stints = [
                {
                    "team": clean(r["Team"]),
                    "lg":   clean(r["Lg"]),
                    "stats": row_to_stats(r),
                }
                for _, r in stint_rows.iterrows()
            ]

            # Use the totals row for season-level stats if present,
            # otherwise sum cumulative cols and average rate stats
            if not totals_rows.empty:
                season_stats = row_to_stats(totals_rows.iloc[0])
            else:
                season_stats = {}
                for col in STAT_COLS:
                    if col in CUMULATIVE:
                        season_stats[col] = clean(stint_rows[col].sum())
                    else:
                        # weighted average by PA for rate stats
                        pa = stint_rows["PA"].sum()
                        if pa > 0:
                            season_stats[col] = clean(
                                (stint_rows[col] * stint_rows["PA"]).sum() / pa
                            )
                        else:
                            season_stats[col] = None

            age = clean(season_df["Age"].iloc[0])

            seasons.append({
                "season":     int(season_num),
                "age":        age,
                "multi_team": True,
                "stints":     stints,
                "stats":      season_stats,   # combined season totals
            })

        else:
            # Single-team season — straightforward
            row = season_df.iloc[0]
            seasons.append({
                "season":     int(season_num),
                "age":        clean(row["Age"]),
                "multi_team": False,
                "team":       clean(row["Team"]),
                "lg":         clean(row["Lg"]),
                "stats":      row_to_stats(row),
            })

    # ── career summary ────────────────────────────────────────────────────────
    all_teams = sorted(set(
        t for t in player_df["Team"].tolist()
        if t not in TOTALS_TOKENS
    ))

    # For career totals use only single-team rows OR totals rows, never stints
    # alongside their totals (that would double-count).
    # Strategy: for each season keep whichever row has the highest PA.
    summary_rows = []
    for _, sg in player_df.groupby("Season"):
        summary_rows.append(sg.loc[sg["PA"].idxmax()])
    summary_df = pd.DataFrame(summary_rows)

    career_summary = {
        "seasons_played": int(player_df["Season"].nunique()),
        "teams":          all_teams,
        "career_ops":     round(float(summary_df["OPS"].sum()), 3),
        "career_war":     round(float(summary_df["WAR"].sum()), 3),
        "career_g":       int(summary_df["G"].sum()),
        "career_ab":      int(summary_df["AB"].sum()),
        "career_h":       int(summary_df["H"].sum()),
        "career_hr":      int(summary_df["HR"].sum()),
        "career_rbi":     int(summary_df["RBI"].sum()),
        "career_bb":      int(summary_df["BB"].sum()),
    }

    players[name] = {
        "bio":            bio_shell(),
        "career_summary": career_summary,
        "seasons":        seasons,
    }

print(f"  Built entries for {len(players):,} players")


# ── write JSON ────────────────────────────────────────────────────────────────

print(f"Writing {OUTPUT_JSON} …")
with open(OUTPUT_JSON, "w", encoding="utf-8") as f:
    json.dump(players, f, indent=2, ensure_ascii=False)

import os
size_mb = os.path.getsize(OUTPUT_JSON) / 1_048_576
print(f"  Done — {size_mb:.1f} MB")


# ── quick sanity check ────────────────────────────────────────────────────────

print("\nSanity check — Barry Bonds:")
bonds = players.get("Barry Bonds", {})
print(f"  Career WAR   : {bonds['career_summary']['career_war']}")
print(f"  Career OPS   : {bonds['career_summary']['career_ops']}")
print(f"  Career HR    : {bonds['career_summary']['career_hr']}")
print(f"  Seasons      : {bonds['career_summary']['seasons_played']}")
print(f"  Teams        : {bonds['career_summary']['teams']}")
print(f"  Bio (empty)  : {bonds['bio']}")
print(f"\n  First season : {json.dumps(bonds['seasons'][0], indent=4)}")

# Find a player with a multi-team season for verification
multi_example = next(
    (n for n, p in players.items()
     if any(s["multi_team"] for s in p["seasons"])),
    None
)
if multi_example:
    multi_season = next(s for s in players[multi_example]["seasons"] if s["multi_team"])
    print(f"\nSanity check — multi-team season ({multi_example}, {multi_season['season']}):")
    print(json.dumps(multi_season, indent=4))
