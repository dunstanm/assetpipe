# assetpipe results

> The two vendor files are generated, with errors we chose. Results on them show the method works; they do not predict accuracy on real vendor files.

## What went in

| Source | Role | Records | With a known occupancy code |
|---|---|---|---|
| vendor_a | vendor | 241 | 211 |
| vendor_b | vendor | 245 | 223 |
| overture | reference | 3,033 | 690 |

## Linked to an Overture place (GERS ID)

| Source | Linked | Not linked |
|---|---|---|
| vendor_a | 199 (83%) | 42 |
| vendor_b | 206 (84%) | 39 |

## Matched across vendors

| Outcome | How | Pairs |
|---|---|---|
| matched | same GERS ID | 156 |
| matched | name, distance and occupancy | 11 |
| review | name, distance and occupancy | 9 |

## Curated file

319 assets: 167 found in both vendor files and merged, 152 found in one only.

| Data-quality flag | Assets |
|---|---|
| `single_source` | 152 |
| `no_gers` | 70 |
| `position_disagree` | 35 |
| `occupancy_unknown` | 22 |
| `needs_review` | 16 |

Checked against the Open Exposure Data 4.0.0 field list: 0 problems in 4 files.

## Against the answer key

| Stage | Measure | Result |
|---|---|---|
| link | place links carrying the correct GERS ID | 405 of 405 (100%) |
| link | true Overture places that were linked | 405 of 441 (92%) |
| link | invented assets correctly left unlinked | 45 of 45 (100%) |
| match | matched pairs that are truly the same asset (precision) | 167 of 167 (100%) |
| match | truly-same pairs that were matched (recall) | 167 of 200 (84%) |
| match | the same, leaving out records with a planted kilometre-scale coordinate error | 167 of 183 (91%) |
| match | review pairs that are truly the same asset | 2 of 9 (22%) |

How much this proves: the generated assets were drawn from Overture in the first place, and none shares a name with a neighbour, so linking is easier here than on real data. Pairs that were missed are those where one vendor gives only initials, or where a planted coordinate error puts the two records more than 1 km apart.
