# Source: overture

Places from [Overture Maps](https://overturemaps.org), release 2026-11-18.0,
for one rectangle around the Port of Rotterdam
(`data/sources/overture_places.parquet`, 3,033 places). Each place has a GERS
ID, Overture's stable public identifier.

| Source column | OED field | Note |
|---|---|---|
| (file name) | `PortNumber` | `overture` |
| running number | `LocNumber` | a GERS ID is 36 characters and `LocNumber` holds 20 |
| `gers_id` | `LocUserDef1` | |
| `name` | `LocName` | |
| (none) | `CountryCode` | fixed to `NL`: the extract has no country column |
| `lat`, `lon` | `Latitude`, `Longitude` | |
| `category` | `OrgOccupancyCode` | with `OrgOccupancyScheme` = `overture` |
| `category` | `OccupancyCode` | only 12 industrial categories are mapped; the rest are 1000 |

Overture's coverage is uneven. Shops and offices are well covered; mines,
substations and farmland are not.
