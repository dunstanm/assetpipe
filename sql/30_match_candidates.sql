-- Find pairs of records, one from each vendor source, that might be the same
-- asset, and score them.
--
-- tier 1  both records carry the same GERS ID
-- tier 2  score at least match_accept, and no GERS conflict
-- tier 3  score at least match_review: for a person to look at
-- Anything below is dropped.
--
-- A GERS conflict is when both records are linked, to different places.
-- Overture has duplicate places and a link can be wrong, so a conflict does
-- not rule the pair out; it sends it to a person.

CREATE OR REPLACE TABLE match_candidates AS
WITH near AS (
    SELECT a.PortNumber AS port_a, a.LocNumber AS loc_a,
           b.PortNumber AS port_b, b.LocNumber AS loc_b,
           a.LocUserDef1 AS gers_a, b.LocUserDef1 AS gers_b,
           haversine_m(a.Latitude, a.Longitude, b.Latitude, b.Longitude) AS distance_m,
           name_similarity(a.name_clean, b.name_clean)                   AS s_name,
           occupancy_score(a.OccupancyCode, b.OccupancyCode)             AS s_occ
    FROM records AS a, records AS b, settings AS cfg
    WHERE a.role = 'vendor' AND b.role = 'vendor' AND a.PortNumber < b.PortNumber
      AND a.has_pos AND b.has_pos
      AND b.Latitude  BETWEEN a.Latitude  - box_dlat(cfg.match_radius_m) AND a.Latitude  + box_dlat(cfg.match_radius_m)
      AND b.Longitude BETWEEN a.Longitude - box_dlon(cfg.match_radius_m, a.Latitude)
                          AND a.Longitude + box_dlon(cfg.match_radius_m, a.Latitude)
),
scored AS (
    SELECT near.*,
           distance_score(distance_m, cfg.match_radius_m) AS s_dist,
           cfg.w_name * s_name + cfg.w_dist * distance_score(distance_m, cfg.match_radius_m) + cfg.w_occ * s_occ AS score,
           coalesce(gers_a = gers_b, false)  AS same_gers,
           coalesce(gers_a <> gers_b, false) AS gers_conflict
    FROM near, settings AS cfg
    WHERE distance_m <= cfg.match_radius_m
)
SELECT scored.*,
       CASE WHEN same_gers THEN 1
            WHEN score >= cfg.match_accept AND NOT gers_conflict THEN 2
            ELSE 3 END AS tier
FROM scored, settings AS cfg
WHERE same_gers OR score >= cfg.match_review;

-- Filled by 31_match_round.sql.
CREATE OR REPLACE TABLE matched (port_a VARCHAR, loc_a VARCHAR, port_b VARCHAR, loc_b VARCHAR);
