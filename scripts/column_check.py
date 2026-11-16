"""
Run this first to see exactly what columns batting_stats_bref() returns.
This tells us the correct position column name to use in Baseball.py.
"""
from pybaseball import batting_stats_bref

print("Fetching 2008 BRef batting stats...")
df = batting_stats_bref(2008)

print(f"\nShape: {df.shape}")
print(f"\nAll columns ({len(df.columns)}):")
for i, col in enumerate(df.columns):
    print(f"  {i:>3}. {col!r}")

print("\nFirst row sample:")
print(df.head(1).to_string())