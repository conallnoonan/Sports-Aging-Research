"""
MLB Outfielder Community Clustering — Baseline Script
------------------------------------------------------
Graph structure:
  Nodes  — individual players
  Edges  — shared team-season (two players appear on the same team
            in the same season); edge weight = number of shared seasons

Community detection:
  1. Louvain   — fast, modularity-optimising (good for large graphs)
  2. Girvan-Newman — bridge-removal / betweenness-centrality approach
                     (run on a subgraph for tractability)
"""

import pandas as pd
import networkx as nx
import community as community_louvain
from networkx.algorithms.community import girvan_newman
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import matplotlib.cm as cm
import itertools

# ── 1. Load data ──────────────────────────────────────────────────────────────
print("Loading data...")
df = pd.read_csv("mlb_outfielders_1968_2025.csv")
print(f"  {len(df):,} player-seasons | {df['Name'].nunique():,} unique players "
      f"| seasons {df['Season'].min()}–{df['Season'].max()}")


# ── 2. Build the co-roster graph ──────────────────────────────────────────────
print("\nBuilding co-roster graph...")

G = nx.Graph()

# Add all players as nodes (with career WAR as an attribute)
career_war = df.groupby("Name")["WAR"].sum().round(2)
for player, war in career_war.items():
    G.add_node(player, career_war=war)

# For each team-season, connect every pair of players who shared a roster
for (team, season), group in df.groupby(["Team", "Season"]):
    players = group["Name"].tolist()
    for p1, p2 in itertools.combinations(players, 2):
        if G.has_edge(p1, p2):
            G[p1][p2]["weight"] += 1        # increment shared seasons
        else:
            G.add_edge(p1, p2, weight=1)

print(f"  Nodes (players) : {G.number_of_nodes():,}")
print(f"  Edges (pairings): {G.number_of_edges():,}")


# ── 3. Basic graph metrics ────────────────────────────────────────────────────
print("\nComputing basic graph metrics...")

degrees = dict(G.degree())
top_connected = sorted(degrees.items(), key=lambda x: x[1], reverse=True)[:10]

print("\n  Top 10 most-connected players (most roster-mates):")
for rank, (player, deg) in enumerate(top_connected, 1):
    print(f"    {rank:>2}. {player:<25} degree={deg}")

# Betweenness centrality (sampled for speed on large graphs)
print("\n  Computing betweenness centrality (sampled)...")
bc = nx.betweenness_centrality(G, k=200, weight="weight", normalized=True, seed=42)
top_bc = sorted(bc.items(), key=lambda x: x[1], reverse=True)[:10]

print("\n  Top 10 bridge players (highest betweenness centrality):")
for rank, (player, score) in enumerate(top_bc, 1):
    print(f"    {rank:>2}. {player:<25} betweenness={score:.4f}")


# ── 4. Louvain community detection ────────────────────────────────────────────
print("\nRunning Louvain community detection...")

partition = community_louvain.best_partition(G, weight="weight", random_state=42)

# Summarise communities
community_members = {}
for player, comm_id in partition.items():
    community_members.setdefault(comm_id, []).append(player)

# Sort communities by size
sorted_communities = sorted(community_members.items(),
                            key=lambda x: len(x[1]), reverse=True)

print(f"\n  Total communities found: {len(sorted_communities)}")
print("\n  10 largest communities:")
for comm_id, members in sorted_communities[:10]:
    # Find the era this community belongs to
    comm_players   = set(members)
    comm_df        = df[df["Name"].isin(comm_players)]
    era_start      = comm_df["Season"].min()
    era_end        = comm_df["Season"].max()
    top_war        = comm_df.groupby("Name")["WAR"].sum().nlargest(3).index.tolist()
    print(f"    Community {comm_id:>3} | {len(members):>4} players "
          f"| era {era_start}–{era_end} "
          f"| top WAR: {', '.join(top_war)}")

modularity = community_louvain.modularity(partition, G, weight="weight")
print(f"\n  Louvain modularity score: {modularity:.4f}  "
      f"(higher = more distinct communities; >0.3 is meaningful)")


# ── 5. Girvan-Newman on a subgraph ────────────────────────────────────────────
# GN is O(m²n) — run it only on a tractable subgraph.
# Here we take the 2000s decade as a representative slice.
print("\nRunning Girvan-Newman on 2000–2009 subgraph...")

decade_players = df[df["Season"].between(2000, 2009)]["Name"].unique()
subG = G.subgraph(decade_players).copy()

print(f"  Subgraph: {subG.number_of_nodes()} nodes, {subG.number_of_edges()} edges")

# Girvan-Newman yields a generator; each next() call removes one edge
gn_communities = girvan_newman(subG)

# Pull the first split (2 communities) and the 5-community level
target_k = 5
gn_result = None
for communities in itertools.islice(gn_communities, target_k - 1):
    gn_result = communities               # keep the last yielded level

gn_communities_list = sorted(gn_result, key=len, reverse=True)

print(f"\n  Girvan-Newman at k={target_k} communities (2000–2009 subgraph):")
for i, comm in enumerate(gn_communities_list):
    comm_df  = df[df["Name"].isin(comm) & df["Season"].between(2000, 2009)]
    top_war  = comm_df.groupby("Name")["WAR"].sum().nlargest(3).index.tolist()
    top_teams = comm_df["Team"].value_counts().head(3).index.tolist()
    print(f"    GN Community {i+1}: {len(comm):>4} players "
          f"| top WAR: {', '.join(top_war)} "
          f"| dominant teams: {', '.join(top_teams)}")


# ── 6. Visualise Louvain communities (top 6 communities, 15 players each) ────
print("\nGenerating visualisation...")

# Sample a manageable subgraph for plotting
sample_nodes = []
for _, members in sorted_communities[:6]:
    sample_nodes.extend(members[:15])

vis_G   = G.subgraph(sample_nodes).copy()
vis_pos = nx.spring_layout(vis_G, seed=42, k=0.6)

# Map community id → colour
unique_comms = list({partition[n] for n in vis_G.nodes()})
colour_map   = cm.get_cmap("tab10", len(unique_comms))
comm_colours = {c: colour_map(i) for i, c in enumerate(unique_comms)}
node_colours = [comm_colours[partition[n]] for n in vis_G.nodes()]

fig, ax = plt.subplots(figsize=(14, 10))
nx.draw_networkx_nodes(vis_G, vis_pos, node_color=node_colours,
                       node_size=200, alpha=0.9, ax=ax)
nx.draw_networkx_edges(vis_G, vis_pos, alpha=0.2, width=0.8, ax=ax)
nx.draw_networkx_labels(vis_G, vis_pos, font_size=6, ax=ax)

ax.set_title("MLB Outfielder Co-Roster Communities (Louvain)\n"
             "Top 6 communities · 15 players each · 1968–2025",
             fontsize=13, fontweight="bold")
ax.axis("off")
plt.tight_layout()
plt.savefig("mlb_communities.png", dpi=150)
plt.close()
print("  Saved → mlb_communities.png")

print("\nDone.")
