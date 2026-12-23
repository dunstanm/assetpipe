# How assetpipe works

> The two vendor files are generated, with errors we chose. Results on them show the method works; they do not predict accuracy on real vendor files.

## The idea

A bank or insurer buys lists of company assets (plants, terminals,
warehouses) from several vendors. The lists overlap, disagree and use
different layouts. This pipeline puts every list into one standard layout,
finds the records that describe the same asset, and writes one merged list
with the disagreements marked.

It is built to sit beside the physrisk hazard pipeline: one small "onboarding"
file per source, one standard output.

Terms:

- **OED** (Open Exposure Data): a standard layout for lists of insured or
  owned property, published by Oasis. Its location file has one row per site.
- **Occupancy code**: OED's number for what a site is used for. 1150 is
  general industrial, 1122 a warehouse, 1000 unknown.
- **Overture Maps**: a free, open map of places, buildings and addresses.
- **GERS ID**: Overture's stable identifier for a place.
- **physrisk**: open-source software that estimates climate damage to assets.
  It reads OED occupancy codes to choose its damage curves.
- **DuckDB**: a small database that runs on a laptop and is driven by SQL.

## The steps

```
onboard ─► link ─► match ─► curate ─► write OED ─► hand to physrisk
```

### Onboard: `sql/onboard/<source>.sql`

One SELECT per source that renames its columns to OED field names. The
vendor's own type word is kept in `OrgOccupancyCode` and translated to an OED
`OccupancyCode` by `data/mappings/occupancy_map.csv`. A word that is not in
the mapping becomes 1000, unknown.

`sql/10_records.sql` stacks the sources into one table. The run stops if a
source repeats a record ID, because every later table is keyed on it.

**Can go wrong.** A type word missing from the mapping is treated as unknown,
which weakens matching for that record without any error. The report shows
how many records per source have a known code.

### The score

Linking and matching compare two records with one formula:

```
score = 0.5 × name + 0.3 × distance + 0.2 × occupancy
```

Each part runs from 0 to 1 and is written out beside the score, so any score
can be recomputed by hand.

- **name**: both names are cleaned (lower case, accents and punctuation
  removed, legal forms such as BV, GmbH, Ltd dropped from either end). They
  are split into words, the shared words are set aside, and what is left is
  compared by edit distance. Word order and extra words do not matter:
  "Vopak Terminal Botlek B.V." against "VOPAK BOTLEK" scores 1.
- **distance**: 1 at zero metres, falling in a straight line to 0 at the
  search radius.
- **occupancy**: 1 if the OED codes are the same, 0 if different, 0.5 if
  either is unknown.

**Known weaknesses.** A short name wholly inside a longer one scores 1
("Shell" against "Shell Pernis Refinery"); distance and occupancy are what
stop that deciding a match by itself. Initials score near 0 ("EPB" against
"Euro Piping").

**Finding candidates.** Only records inside a small search box around each
other are compared, then the true distance decides. This is called blocking
and is what keeps the work from growing with every possible pair.

### Link: `sql/20_link.sql`

For each vendor record, the best-scoring Overture place within 500 m is
accepted if its score is at least 0.75 and its name part at least 0.6. The
name floor stops a record being linked to a neighbour merely because it is
close. The record then carries that place's GERS ID.

**Can go wrong.** An asset Overture does not have cannot be linked however
good the vendor's data. Overture also contains duplicate places, so two
records for one asset can get different IDs; matching allows for this.

### Match: `sql/30_match_candidates.sql`, `31_match_round.sql`, `32_pairs.sql`

Pairs of records, one from each vendor, within 1 km:

1. **Same GERS ID**: matched.
2. **Score 0.80 or more**, and not linked to two different places: matched.
3. **Score 0.55 or more**: review, for a person.
4. Below that: no pair.

A record can be matched only once. `31_match_round.sql` accepts every pair
that is the best remaining choice for both of its records, and is run again
until it adds nothing. That gives the same answer as sorting all pairs from
best to worst and taking each one whose records are still free; a test checks
this. It is the one place the runner loops, because SQL has no loop of its
own. In a database with stored procedures it would be a `WHILE`.

Each record without a match keeps at most its three best review suggestions.

**Can go wrong.** A record with a gross coordinate error will not match,
because its counterpart is outside the 1 km radius. Duplicates inside one
vendor's file are not looked for.

### Curate: `sql/40_curate.sql`

A matched pair becomes one asset. Every other record is its own asset.
Review pairs are not merged.

For a merged asset, the name, address and coordinates come from the source
with the better priority (set in the `sources` table). The occupancy code and
GERS ID come from the best-priority source that has one. Nothing is averaged
or corrected.

Each asset gets flags, also listed row by row in `quality.csv`:

| Flag | Meaning |
|---|---|
| `single_source` | found in one vendor file only |
| `needs_review` | a possible match was not merged; see `pairs.csv` |
| `position_disagree` | the two sources are more than 100 m apart |
| `occupancy_conflict` | the two sources give different occupancy codes |
| `occupancy_unknown` | no source gives a known occupancy code |
| `no_gers` | no Overture place could be linked |

### Write OED: `sql/50_oed.sql`, `sql/51_validate.sql`

Writes one OED location file per source and one curated file, then checks
them against the OED field list itself (`data/oed/OEDInputFields.csv`):
unknown columns, required fields missing or empty, text too long for its
field, and codes not in the OED lists. The run stops if anything is found.

`assetpipe check` repeats the check with Oasis's own validator.

### Hand to physrisk: `sql/60_physrisk.sql`

physrisk's asset input needs an id, a latitude, a longitude and an OED
occupancy code, so the hand-off is four columns of the curated file.
`assetpipe check` passes the file to physrisk and confirms it builds an asset
object for every row. physrisk chooses the asset class from the occupancy
code.

No hazard or loss calculation is run here.

## Settings

All in `sql/00_settings.sql`:

| Setting | Value | Used by |
|---|---|---|
| `w_name`, `w_dist`, `w_occ` | 0.5, 0.3, 0.2 | the score |
| `link_radius_m` | 500 | link |
| `link_accept`, `link_min_name` | 0.75, 0.60 | link |
| `match_radius_m` | 1000 | match |
| `match_accept`, `match_review` | 0.80, 0.55 | match |
| `max_review_pairs` | 3 | match |
| `coord_agree_m` | 100 | curate |
| `oed_version`, `perils_covered`, `currency` | 4.0.0, AA1, EUR | write OED |

They are starting values chosen by judgement, not fitted to data.

## What comes next

1. Run it on a real vendor sample and retune the settings.
2. A real public register as a third source, which needs the grouping step
   for three or more sources.
3. Check vendor coordinates against Overture addresses, and write the result
   to OED's `GeocodeQuality` and `AddressMatch` fields.
4. Recognise initials and abbreviations in names.
5. Run a physrisk hazard calculation on the curated file.
