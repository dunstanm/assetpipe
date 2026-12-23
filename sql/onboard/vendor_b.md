# Source: vendor_b

A generated stand-in for a commercial asset list (`data/sources/vendor_b.csv`).
It is not real vendor data.

| Source column | OED field | Note |
|---|---|---|
| (file name) | `PortNumber` | the source label, `vendor_b` |
| `record_id` | `LocNumber` | must be unique in the file |
| `name` | `LocName` | full name here; shortened only when the OED file is written |
| `country` | `CountryCode` | |
| `lat`, `lon` | `Latitude`, `Longitude` | |
| `address`, `postcode`, `city` | `StreetAddress`, `PostalCode`, `City` | |
| `asset_type` | `OrgOccupancyCode` | the vendor's own word, with `OrgOccupancyScheme` = `vendor_b` |
| `asset_type` | `OccupancyCode` | translated by `data/mappings/occupancy_map.csv`; 1000 if not listed |
| `owner` | not used | empty in the sample |
