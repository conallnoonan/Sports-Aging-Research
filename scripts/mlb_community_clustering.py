"""
MLB Outfielder Community Clustering
------------------------------------------------------
Graph structure:
  Nodes  — individual players
  Edges  — shared team-season (two players appear on the same team
            in the same season); edge weight = number of shared seasons
            (optionally scaled by playing-time overlap — see MIN_PA below)

Community detection:
  1. Leiden (preferred, if leidenalg+python-igraph installed) or
     Louvain (fallback) — fast, modularity-optimising, run across
     multiple seeds to check partition stability
  2. Girvan-Newman — bridge-removal / betweenness-centrality approach
                     (run on a WAR-representative subgraph for tractability)

Diagnostics added:
  - era-vs-community overlap check (is Louvain/Leiden just rediscovering
    chronology, since players from disjoint eras can never share an edge?)
  - modularity vs. a degree-preserving randomized null graph
  - partition stability across seeds (Adjusted Rand Index)

Visualization changes:
  - node size scaled by career WAR, edge width/alpha scaled by shared seasons
  - community-centered layout instead of one global spring layout
  - only top-N players per community labeled (by WAR), not all sampled nodes
  - top-15-per-community sampling is now WAR-ranked, not dict-insertion order
  - matplotlib colormap call updated for matplotlib >= 3.9 compatibility
"""

import itertools
import random

import numpy as np
import pandas as pd
import networkx as nx
import community as community_louvain
from networkx.algorithms.community import girvan_newman
from sklearn.metrics import adjusted_rand_score
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Patch

try:
    import igraph as ig
    import leidenalg
    HAVE_LEIDEN = True
except ImportError:
    HAVE_LEIDEN = False
    print("leidenalg/python-igraph not installed — falling back to Louvain. "
          "`pip install leidenalg python-igraph` to enable Leiden.")

# Minimum plate appearances (or innings, for pitchers) for a player-season to
# count when building edges / edge weights. Set to None to disable and use
# every player-season, as in the original script. A threshold cuts down on
# noise edges from September call-ups and replacement-level roster filler
# that otherwise inflate degree for long, unremarkable careers.
MIN_PA = 100


# ── 1. Load data ──────────────────────────────────────────────────────────────
print("Loading data...")
df = pd.read_csv("mlb_1968_2025_with_bio.csv")
print(f"  {len(df):,} player-seasons | {df['name'].nunique():,} unique players "
      f"| seasons {df['season'].min()}–{df['season'].max()}")

playing_time_col = None
for candidate in ("PA", "AB", "IP"):
    if candidate in df.columns:
        playing_time_col = candidate
        break

if MIN_PA is not None and playing_time_col is not None:
    before = len(df)
    df = df[df[playing_time_col] >= MIN_PA].copy()
    print(f"  Filtered to {playing_time_col} >= {MIN_PA}: "
          f"{before:,} -> {len(df):,} player-seasons")
elif MIN_PA is not None:
    print(f"  No playing-time column found (looked for PA/AB/IP) — "
          f"skipping the {MIN_PA}-threshold filter.")


# ── 2. Build the co-roster graph ──────────────────────────────────────────────
print("\nBuilding co-roster graph...")

G = nx.Graph()

career_war = df.groupby("name")["WAR"].sum().round(2)
for player, war in career_war.items():
    G.add_node(player, career_war=war)

# For each team-season, connect every pair of players who shared a roster.
# If a playing-time column is available, weight each shared-season edge by
# the geometric mean of the two players' playing-time share that season
# rather than a flat +1 — two everyday starters sharing a season is a
# stronger tie than a starter briefly overlapping with a bench player.
for (team, season), group in df.groupby(["team", "season"]):
    if playing_time_col is not None:
        season_max = group[playing_time_col].max()
        shares = dict(zip(group["name"], group[playing_time_col] / season_max
                           if season_max else 1.0))
    players = group["name"].tolist()
    for p1, p2 in itertools.combinations(players, 2):
        if playing_time_col is not None:
            inc = float(np.sqrt(shares.get(p1, 0) * shares.get(p2, 0)))
        else:
            inc = 1.0
        if G.has_edge(p1, p2):
            G[p1][p2]["weight"] += inc
        else:
            G.add_edge(p1, p2, weight=inc)

print(f"  Nodes (players) : {G.number_of_nodes():,}")
print(f"  Edges (pairings): {G.number_of_edges():,}")


# ── 3. Basic graph metrics ────────────────────────────────────────────────────
print("\nComputing basic graph metrics...")

degrees = dict(G.degree())
top_connected = sorted(degrees.items(), key=lambda x: x[1], reverse=True)[:10]

print("\n  Top 10 most-connected players (most roster-mates):")
for rank, (player, deg) in enumerate(top_connected, 1):
    print(f"    {rank:>2}. {player:<25} degree={deg}")

print("\n  Computing betweenness centrality (sampled)...")
bc = nx.betweenness_centrality(G, k=200, weight="weight", normalized=True, seed=42)
top_bc = sorted(bc.items(), key=lambda x: x[1], reverse=True)[:10]

print("\n  Top 10 bridge players (highest betweenness centrality):")
for rank, (player, score) in enumerate(top_bc, 1):
    print(f"    {rank:>2}. {player:<25} betweenness={score:.4f}")


# What if we looked at connection benefits? If a player with high career WAR is connected with other high career WAR players
# do they cluster around cities/regions? Are higher WAR players attracted to cities with diaspora populations?

# ── 4. Community detection (Leiden if available, else Louvain) ───────────────
# Nix Louvain, too slow, too computationally expensive, stick with Leiden->either shrink nodes or focus years
# Intitialize partition for la.optimiser(see link sent in teams)->optimises find_partition(can specify partition location and node #)
# use diff = optimiser.optimise_partition(partition, n_iterations = 10{or decided number of iterations to optimise})
def run_louvain(graph, seed):
    return community_louvain.best_partition(graph, weight="weight", random_state=seed)

# Remember to intialize node before leiden
def run_leiden(graph, seed):
    node_list = list(graph.nodes())
    idx = {n: i for i, n in enumerate(node_list)}
    edges = [(idx[u], idx[v]) for u, v in graph.edges()]
    weights = [graph[u][v]["weight"] for u, v in graph.edges()]
    ig_graph = ig.Graph(n=len(node_list), edges=edges)
    ig_graph.es["weight"] = weights # Adjust leiden alg focus to larger-more sub clusters, account for node overcompensation
    part = leidenalg.find_partition(
        ig_graph, leidenalg.RBConfigurationVertexPartition,
        weights="weight", seed=seed,
    )
    return {node_list[i]: comm for i, comm in enumerate(part.membership)}


algo_name = "Leiden" if HAVE_LEIDEN else "Louvain"
run_algo = run_leiden if HAVE_LEIDEN else run_louvain
print(f"\nRunning {algo_name} community detection (checking stability across seeds)...")

seeds = [1, 2, 3, 4, 5]
partitions = [run_algo(G, s) for s in seeds]
partition = partitions[0]  # the partition used for everything downstream

# Partition stability: Adjusted Rand Index between the first run and each
# subsequent run. ARI = 1 means identical partitions; values near 0 mean the
# algorithm is essentially reshuffling communities randomly between runs, in
# which case the "10 largest communities" below shouldn't be over-interpreted.
node_order = list(G.nodes())
labels_by_seed = [[p[n] for n in node_order] for p in partitions]
aris = [adjusted_rand_score(labels_by_seed[0], labels_by_seed[i])
        for i in range(1, len(labels_by_seed))]
print(f"  Stability across {len(seeds)} seeds (ARI vs. seed {seeds[0]}): "
      f"{', '.join(f'{a:.3f}' for a in aris)}")
if min(aris) < 0.8:2
    print("  Note: ARI below 0.8 suggests the partition is somewhat seed-"
          "dependent — treat individual community boundaries with caution.")

community_members = {}
for player, comm_id in partition.items():
    community_members.setdefault(comm_id, []).append(player)

sorted_communities = sorted(community_members.items(),
                            key=lambda x: len(x[1]), reverse=True)

print(f"\n  Total communities found: {len(sorted_communities)}")
print("\n  10 largest communities:")
for comm_id, members in sorted_communities[:10]:
    comm_players = set(members)
    comm_df = df[df["name"].isin(comm_players)]
    era_start = comm_df["season"].min()
    era_end = comm_df["season"].max()
    top_war = comm_df.groupby("name")["WAR"].sum().nlargest(3).index.tolist()
    print(f"    Community {comm_id:>3} | {len(members):>4} players "
          f"| era {era_start}–{era_end} "
          f"| top WAR: {', '.join(top_war)}")

modularity = community_louvain.modularity(partition, G, weight="weight")
print(f"\n  {algo_name} modularity score: {modularity:.4f}  "
      f"(higher = more distinct communities; >0.3 is meaningful)")

# Modularity vs. a degree-preserving randomized null graph. If a randomized
# graph with the same degree sequence scores nearly as high, the modularity
# above reflects graph density/structure rather than a meaningful signal.
print("  Building a degree-preserving random null graph for comparison...")
G_random = G.copy()
n_swaps = min(5 * G_random.number_of_edges(), 20000)
try:
    nx.double_edge_swap(G_random, nswap=n_swaps, max_tries=n_swaps * 10, seed=42)
    # double_edge_swap rewires edges without carrying the "weight" attribute
    # onto newly created edges, so any swapped-in edge needs a default before
    # it's used for weighted community detection. Use the mean of the
    # original graph's weights as a neutral fill value.
    mean_weight = np.mean([w for _, _, w in G.edges(data="weight")])
    missing = 0
    for u, v, data in G_random.edges(data=True):
        if "weight" not in data:
            data["weight"] = mean_weight
            missing += 1
    if missing:
        print(f"  Backfilled weight on {missing:,} rewired edges "
              f"(default={mean_weight:.3f})")
    random_partition = run_algo(G_random, seeds[0])
    random_modularity = community_louvain.modularity(random_partition, G_random, weight="weight")
    print(f"  Random-null modularity: {random_modularity:.4f}  "
          f"(observed {modularity:.4f} is "
          f"{'well above' if modularity > random_modularity + 0.1 else 'close to'} this)")
except nx.NetworkXError as e:
    print(f"  Skipped random-null comparison ({e})")

# Era diagnostic: is community structure mostly just chronology? Compare mean
# season-gap between same-community pairs vs. different-community pairs on a
# random sample of node pairs (full pairwise comparison is O(n^2)).
print("  Checking whether communities mostly reflect era...")
season_by_player = df.groupby("name")["season"].mean()
sample_players = random.Random(42).sample(node_order, min(2000, len(node_order)))
same_comm_gaps, diff_comm_gaps = [], []
for p1, p2 in itertools.islice(itertools.combinations(sample_players, 2), 200000):
    if p1 not in season_by_player or p2 not in season_by_player:
        continue
    gap = abs(season_by_player[p1] - season_by_player[p2])
    (same_comm_gaps if partition[p1] == partition[p2] else diff_comm_gaps).append(gap)
if same_comm_gaps and diff_comm_gaps:
    print(f"  Mean season gap within communities: {np.mean(same_comm_gaps):.1f} yrs "
          f"| across communities: {np.mean(diff_comm_gaps):.1f} yrs")
    print("  (if these are close, communities aren't just era buckets; "
          "if within << across, era is likely the dominant driver)")


# ── 5. Girvan-Newman on a subgraph ────────────────────────────────────────────
# GN is O(m²n) — run it only on a tractable subgraph. Sample by career WAR
# rather than dict/list insertion order so the subgraph represents the
# decade's core players instead of an arbitrary slice.

def extract_subgraph(graph, num_nodes=100):
    """Largest connected component, capped at num_nodes by career WAR."""
    largest_cc = max(nx.connected_components(graph), key=len)
    subgraph = graph.subgraph(largest_cc)
    if len(subgraph) > num_nodes:
        ranked = sorted(subgraph.nodes(),
                         key=lambda n: graph.nodes[n].get("career_war", 0),
                         reverse=True)
        subgraph = subgraph.subgraph(ranked[:num_nodes])
    return subgraph

print("\nRunning Girvan-Newman on 2005-2009 subgraph...")

decade_players = df[df["season"].between(2005, 2009)]["name"].unique()
subG = G.subgraph(decade_players).copy()

if len(subG.nodes) > 500 or len(subG.edges) > 5000:
    print("  Subgraph too large for Girvan-Newman — capping to top-200 by career WAR...")
    subG = extract_subgraph(subG, num_nodes=200)

print(f"  Subgraph: {subG.number_of_nodes()} nodes, {subG.number_of_edges()} edges")

gn_communities = girvan_newman(subG)

target_k = 5
gn_result = None
for communities in itertools.islice(gn_communities, target_k - 1):
    gn_result = communities

if gn_result is None:
    raise RuntimeError(
        f"Girvan-Newman did not reach {target_k} communities — the subgraph "
        f"(nodes={subG.number_of_nodes()}, edges={subG.number_of_edges()}) "
        "may have fewer components than expected after edge removal, or be empty."
    )

gn_communities_list = sorted(gn_result, key=len, reverse=True)

print(f"\n  Girvan-Newman at k={target_k} communities (2000–2009 subgraph):")
for i, comm in enumerate(gn_communities_list):
    comm_df = df[df["name"].isin(comm) & df["season"].between(2000, 2009)]
    top_war = comm_df.groupby("name")["WAR"].sum().nlargest(3).index.tolist()
    top_teams = comm_df["team"].value_counts().head(3).index.tolist()
    print(f"    GN Community {i+1}: {len(comm):>4} players "
          f"| top WAR: {', '.join(top_war)} "
          f"| dominant teams: {', '.join(top_teams)}")


# ── 6. Visualise communities (top 6 communities, top 15 players by WAR each) ─
print("\nGenerating visualisation...")

TOP_COMMUNITIES = 6
PLAYERS_PER_COMMUNITY = 15
LABELS_PER_COMMUNITY = 5

sample_nodes = []
community_of_sample = {}
for comm_id, members in sorted_communities[:TOP_COMMUNITIES]:
    ranked_members = sorted(members, key=lambda n: career_war.get(n, 0), reverse=True)
    top_members = ranked_members[:PLAYERS_PER_COMMUNITY]
    sample_nodes.extend(top_members)
    for n in top_members:
        community_of_sample[n] = comm_id

vis_G = G.subgraph(sample_nodes).copy()
unique_comms = sorted({community_of_sample[n] for n in vis_G.nodes()})

# Community-centered layout: place each community's cluster center on a
# circle, then spring-layout each community's nodes locally around its
# center. This keeps communities visually separated instead of relying on a
# single global spring layout to (imperfectly) push them apart.
n_comms = len(unique_comms)
cluster_centers = {
    comm_id: (3.0 * np.cos(2 * np.pi * i / n_comms), 3.0 * np.sin(2 * np.pi * i / n_comms))
    for i, comm_id in enumerate(unique_comms)
}

vis_pos = {}
for comm_id in unique_comms:
    comm_nodes = [n for n in vis_G.nodes() if community_of_sample[n] == comm_id]
    comm_subG = vis_G.subgraph(comm_nodes)
    local_pos = nx.spring_layout(comm_subG, seed=42, k=0.5)
    cx, cy = cluster_centers[comm_id]
    for n, (x, y) in local_pos.items():
        vis_pos[n] = (x + cx, y + cy)

colormap = matplotlib.colormaps.get_cmap("tab10")
comm_colours = {c: colormap(i / max(len(unique_comms) - 1, 1)) for i, c in enumerate(unique_comms)}
node_colours = [comm_colours[community_of_sample[n]] for n in vis_G.nodes()]

# Node size scaled by career WAR (min size floor so low-WAR players stay visible)
war_values = np.array([max(career_war.get(n, 0), 0) for n in vis_G.nodes()])
node_sizes = 80 + 400 * (war_values / war_values.max() if war_values.max() > 0 else war_values)

# Edge width/alpha scaled by shared-season weight
edge_weights = np.array([vis_G[u][v]["weight"] for u, v in vis_G.edges()])
max_w = edge_weights.max() if len(edge_weights) else 1
edge_widths = 0.5 + 3.0 * (edge_weights / max_w)
edge_alphas = 0.15 + 0.5 * (edge_weights / max_w)

fig, ax = plt.subplots(figsize=(14, 10))

nx.draw_networkx_edges(vis_G, vis_pos, alpha=edge_alphas.tolist(),
                        width=edge_widths.tolist(), ax=ax)
nx.draw_networkx_nodes(vis_G, vis_pos, node_color=node_colours,
                        node_size=node_sizes.tolist(), alpha=0.9, ax=ax)

# Label only the top-N players per community by WAR, not every sampled node
label_nodes = []
for comm_id, members in sorted_communities[:TOP_COMMUNITIES]:
    ranked_members = sorted(members, key=lambda n: career_war.get(n, 0), reverse=True)
    label_nodes.extend(ranked_members[:LABELS_PER_COMMUNITY])
label_dict = {n: n for n in label_nodes if n in vis_G}
nx.draw_networkx_labels(vis_G, vis_pos, labels=label_dict, font_size=7, ax=ax)

# Legend: report the community's season range as descriptive info, without
# implying the community IS an era — that's a hypothesis to check (see the
# era-vs-community diagnostic printed above), not a given.
legend_labels = []
for comm_id, color in comm_colours.items():
    comm_players = [n for n in vis_G.nodes() if community_of_sample[n] == comm_id]
    comm_df = df[df["name"].isin(comm_players)]
    era_start, era_end = comm_df["season"].min(), comm_df["season"].max()
    legend_labels.append((f"Community {comm_id} (players active {era_start}–{era_end})", color))

legend_handles = [Patch(facecolor=color, edgecolor="black", label=label)
                  for label, color in legend_labels]
ax.legend(handles=legend_handles, loc="best", fontsize=9, title="Communities")

ax.set_title(f"MLB Co-Roster Communities ({algo_name})\n"
             f"Top {TOP_COMMUNITIES} communities · top {PLAYERS_PER_COMMUNITY} players by career WAR each · "
             f"node size = WAR · edge width = shared seasons",
             fontsize=13, fontweight="bold")
ax.axis("off")
plt.tight_layout()
plt.savefig("mlb_communities.png", dpi=150)
plt.close()
print("  Saved → mlb_communities.png")

print("\nDone.")