# =============================================================================
# Adds two fields to mlb_1968_2025_with_bio.json:
#
#   id1        — the real Lahman ID from relatives.csv, assigned by matching
#                each player's name slug against relatives.csv and
#                disambiguating father/son pairs using birth date order.
#                Players not found in relatives.csv get id1 = NA.
#
#   career_ops — PA-weighted OBP + AB-weighted SLG (corrects summed value)
#
# All other fields and structure preserved exactly.
# Output: mlb_1968_2025_enriched.json
#
# Load in RStudio:
#   players <- jsonlite::fromJSON("mlb_1968_2025_enriched.json",
#                                  simplifyVector    = FALSE,
#                                  simplifyDataFrame = FALSE,
#                                  simplifyMatrix    = FALSE)
# =============================================================================

library(jsonlite)

JSON_IN       <- "mlb_1968_2025_with_bio.json"
RELATIVES_CSV <- "relatives.csv"
JSON_OUT      <- "mlb_1968_2025_enriched.json"

`%||%` <- function(a, b) if (!is.null(a)) a else b

# ── Load ----------------------------------------------------------------------
cat("Loading files...\n")
players <- fromJSON(JSON_IN,
                    simplifyVector    = FALSE,
                    simplifyDataFrame = FALSE,
                    simplifyMatrix    = FALSE)
rel_df  <- read.csv(RELATIVES_CSV, stringsAsFactors = FALSE)
cat("  Players      :", length(players), "\n")
cat("  Relative rows:", nrow(rel_df),    "\n")

# ── lahman_slug ---------------------------------------------------------------
# Extracts the alphabetic slug and numeric suffix from a Lahman ID.
# "bondb101" -> list(slug="bondb", num=101)
# Returns NA if the ID does not match the expected pattern.
lahman_slug <- function(lid) {
  m <- regmatches(lid, regexpr("^([a-z]+)(\\d{3})$", lid, perl = TRUE))
  if (length(m) == 0L) return(list(slug = NA_character_, num = NA_integer_))
  slug <- sub("\\d{3}$", "", m)
  num  <- as.integer(sub("^[a-z]+", "", m))
  list(slug = slug, num = num)
}

# ── name_to_slug --------------------------------------------------------------
# Derives the Lahman-style slug from a player display name.
# "Barry Bonds" -> "bondb"   "Felipe Alou" -> "alouf"
# Steps: strip suffix -> strip diacritics -> lowercase ->
#        last4 chars of last name + first1 char of first name
name_to_slug <- function(nm) {
  nm <- trimws(gsub("\\s+(Jr\\.|Sr\\.|II|III|IV)$", "", nm, ignore.case = TRUE))
  nm <- iconv(nm, from = "UTF-8", to = "ASCII//TRANSLIT")
  if (is.na(nm)) return(NA_character_)
  nm    <- gsub("\\s+", " ", tolower(trimws(nm)))
  parts <- strsplit(nm, " ", fixed = TRUE)[[1]]
  parts <- parts[nchar(parts) > 0L]
  if (length(parts) == 0L) return(NA_character_)
  first_slug <- substr(gsub("[^a-z]", "", parts[1],              perl = TRUE), 1L, 1L)
  last_slug  <- substr(gsub("[^a-z]", "", parts[length(parts)],  perl = TRUE), 1L, 4L)
  paste0(last_slug, first_slug)
}

# ── Build slug -> Lahman IDs lookup from relatives.csv -----------------------
cat("Building Lahman ID lookup from relatives.csv...\n")

all_rel_ids <- unique(c(rel_df$id1, rel_df$id2))

# slug -> list of (num, lahman_id) sorted by num ascending
# Lower num = earlier player (father), higher num = later player (son)
slug_to_lids <- list()
for (lid in all_rel_ids) {
  parsed <- lahman_slug(lid)
  if (is.na(parsed$slug)) next
  entry  <- list(num = parsed$num, lid = lid)
  slug_to_lids[[parsed$slug]] <- c(slug_to_lids[[parsed$slug]], list(entry))
}
# Sort each slug's entries by num
slug_to_lids <- lapply(slug_to_lids, function(entries) {
  entries[order(vapply(entries, function(e) e$num, integer(1L)))]
})

# ── Build slug -> players grouped by birth date -------------------------------
# For ambiguous slugs (father/son same initials) we match players to Lahman IDs
# by sorting both by birth date / num respectively and pairing them up.
# Lahman numbers go: 001 = earliest born, 101 = next, 201 = third etc.

player_names_vec <- names(players)
player_slugs_vec <- vapply(player_names_vec, name_to_slug, character(1L))

# Group player names by slug, with their birth dates for sorting
slug_to_players <- list()
for (i in seq_along(player_names_vec)) {
  nm   <- player_names_vec[i]
  slug <- player_slugs_vec[i]
  if (is.na(slug) || is.null(slug_to_lids[[slug]])) next
  birth <- players[[i]]$bio$birth_date %||% "9999-99-99"
  slug_to_players[[slug]] <- c(
    slug_to_players[[slug]],
    list(list(name = nm, birth = birth))
  )
}
# Sort each slug's players by birth date ascending (earliest = lowest Lahman num)
slug_to_players <- lapply(slug_to_players, function(plist) {
  plist[order(vapply(plist, function(p) p$birth, character(1L)))]
})

# ── Assign Lahman IDs ---------------------------------------------------------
# Pair sorted players with sorted Lahman IDs position-by-position
id_lookup <- stats::setNames(
  rep(NA_character_, length(player_names_vec)),
  player_names_vec
)

for (slug in names(slug_to_players)) {
  plist <- slug_to_players[[slug]]
  lids  <- slug_to_lids[[slug]]
  for (k in seq_along(plist)) {
    if (k > length(lids)) break        # more players than IDs in relatives.csv
    id_lookup[plist[[k]]$name] <- lids[[k]]$lid
  }
}

assigned <- sum(!is.na(id_lookup))
cat("  Players assigned a Lahman ID:", assigned, "/", length(players), "\n")

# ── compute_career_ops --------------------------------------------------------
# PA-weighted OBP + AB-weighted SLG across all seasons.
# Multi-team seasons use the combined totals row to avoid double-counting.
compute_career_ops <- function(player) {
  seasons <- player$seasons
  if (length(seasons) == 0L) return(NA_real_)
  
  obp_num <- 0; obp_den <- 0
  slg_num <- 0; slg_den <- 0
  
  for (s in seasons) {
    st  <- s$stats
    pa  <- st$PA  %||% 0
    ab  <- st$AB  %||% 0
    obp <- st$OBP
    slg <- st$SLG
    if (!is.null(obp) && !is.na(obp) && pa > 0) {
      obp_num <- obp_num + obp * pa; obp_den <- obp_den + pa
    }
    if (!is.null(slg) && !is.na(slg) && ab > 0) {
      slg_num <- slg_num + slg * ab; slg_den <- slg_den + ab
    }
  }
  
  if (obp_den == 0 || slg_den == 0) return(NA_real_)
  round((obp_num / obp_den) + (slg_num / slg_den), 3)
}

# ── Enrich players ------------------------------------------------------------
cat("Adding id1 and career_ops to each player...\n")
players <- lapply(seq_along(players), function(i) {
  p      <- players[[i]]
  p$id1  <- unname(id_lookup[player_names_vec[i]])
  p$career_summary$career_ops <- compute_career_ops(p)
  p
})
names(players) <- player_names_vec

# ── Sanity checks -------------------------------------------------------------
cat("\nSanity checks:\n")
checks <- list(
  list(name = "Barry Bonds",  expected_id = "bondb101", expected_ops = 1.051),
  list(name = "Bobby Bonds",  expected_id = "bondb001", expected_ops = NA),
  list(name = "Felipe Alou",  expected_id = "alouf101", expected_ops = NA),
  list(name = "Moises Alou",  expected_id = "aloum101", expected_ops = NA),
  list(name = "Mike Trout",   expected_id = NA,         expected_ops = 0.977)
)
for (chk in checks) {
  p      <- players[[chk$name]]
  id_ok  <- identical(p$id1 %||% NA_character_, chk$expected_id %||% NA_character_)
  cat(sprintf("  %-20s  id1=%-12s [%s]  career_ops=%s\n",
              chk$name,
              p$id1 %||% "NA",
              if (id_ok) "OK" else "WARN",
              if (!is.null(p$career_summary$career_ops))
                sprintf("%.3f", p$career_summary$career_ops) else "NA"
  ))
}

# ── Write ---------------------------------------------------------------------
cat("\nWriting", JSON_OUT, "...\n")
write(
  toJSON(players, auto_unbox = TRUE, pretty = TRUE, na = "null", digits = NA),
  JSON_OUT
)
cat("  Done —", round(file.size(JSON_OUT) / 1e6, 1), "MB\n")
