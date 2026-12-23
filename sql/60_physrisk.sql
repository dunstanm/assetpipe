-- Hand-off to physrisk. Its asset input uses Open Exposure Data ideas
-- directly: an id, a position and an OED occupancy code are enough for it
-- to choose damage curves. Rows without a usable position are left out,
-- because physrisk needs one.

CREATE OR REPLACE VIEW physrisk_assets AS
SELECT LocNumber     AS id,
       Latitude      AS latitude,
       Longitude     AS longitude,
       OccupancyCode AS occupancy_code
FROM oed_all
WHERE PortNumber = 'curated' AND has_position(Latitude, Longitude)
ORDER BY LocNumber;
