# Data notice

The code in this repository is licensed under Apache-2.0 (see `LICENSE`).
**The data files are not.** They come from other publishers and keep their
own terms.

## Overture Maps

Files: `data/sources/overture_places.parquet`, and everything derived from it:
`data/sources/vendor_*.csv`, `data/truth/truth.csv` and `data/out/`.

© Overture Maps Foundation, release 2026-11-18.0, https://overturemaps.org

Only the places theme is included. Overture's licensing page,
https://docs.overturemaps.org/attribution/ (checked 2026-12-24), lists the
places sources as: Meta, Microsoft and other contributors under CDLA
Permissive 2.0; Foursquare under Apache 2.0 (Copyright 2024 Foursquare Labs,
Inc., transformed to the Overture schema); AllThePlaces under CC0 1.0. No
OpenStreetMap (ODbL) data is included: that applies to other Overture themes,
which this repository does not use.

The vendor files are generated from Overture places with deliberate errors
added. They are not real vendor data and describe no real vendor.

## Open Exposure Data

Files: `data/oed/*.csv`, copied unchanged from
https://github.com/OasisLMF/ODS_OpenExposureData (version 4.0.0, commit
`07fc27a`, 2026-09-08). Oasis publishes the OED schema and data under CC0.
