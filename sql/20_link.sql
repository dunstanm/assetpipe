-- Link each vendor record to an Overture place, which gives it a GERS ID.
--
-- For every vendor record, look at the Overture places within link_radius_m
-- and score each on name, distance and occupancy. The best-scoring place is
-- accepted if its score is at least link_accept AND its name part is at
-- least link_min_name. The name floor stops a record being linked to a
-- neighbour merely because it is close.

CREATE OR REPLACE TABLE link_candidates AS
WITH near AS (
    SELECT v.PortNumber, v.LocNumber,
           o.LocUserDef1 AS gers_id, o.LocName AS place_name,
           haversine_m(v.Latitude, v.Longitude, o.Latitude, o.Longitude) AS distance_m,
           name_similarity(v.name_clean, o.name_clean)                   AS s_name,
           occupancy_score(v.OccupancyCode, o.OccupancyCode)             AS s_occ
    FROM records AS v, records AS o, settings AS cfg
    WHERE v.role = 'vendor' AND o.role = 'reference' AND v.has_pos AND o.has_pos
      -- search box first, so only neighbours are compared ("blocking")
      AND o.Latitude  BETWEEN v.Latitude  - box_dlat(cfg.link_radius_m) AND v.Latitude  + box_dlat(cfg.link_radius_m)
      AND o.Longitude BETWEEN v.Longitude - box_dlon(cfg.link_radius_m, v.Latitude)
                          AND v.Longitude + box_dlon(cfg.link_radius_m, v.Latitude)
)
SELECT near.*,
       distance_score(distance_m, cfg.link_radius_m) AS s_dist,
       cfg.w_name * s_name + cfg.w_dist * distance_score(distance_m, cfg.link_radius_m) + cfg.w_occ * s_occ AS score
FROM near, settings AS cfg
WHERE distance_m <= cfg.link_radius_m;

-- One row per vendor record: its link, or 'none'.
CREATE OR REPLACE TABLE links AS
WITH best AS (
    SELECT * FROM link_candidates
    QUALIFY row_number() OVER (PARTITION BY PortNumber, LocNumber ORDER BY score DESC, distance_m, gers_id) = 1
),
accepted AS (
    SELECT best.* FROM best, settings AS cfg
    WHERE score >= cfg.link_accept AND s_name >= cfg.link_min_name
)
SELECT r.PortNumber, r.LocNumber,
       CASE WHEN a.gers_id IS NOT NULL THEN 'place' ELSE 'none' END AS link_type,
       a.gers_id, a.place_name,
       round(a.score, 4) AS score, round(a.s_name, 4) AS s_name, round(a.s_dist, 4) AS s_dist, a.s_occ,
       round(a.distance_m, 1) AS distance_m
FROM records AS r
LEFT JOIN accepted AS a USING (PortNumber, LocNumber)
WHERE r.role = 'vendor';

-- Write the GERS ID back onto the vendor rows.
UPDATE records SET LocUserDef1 = l.gers_id
FROM links AS l
WHERE records.PortNumber = l.PortNumber AND records.LocNumber = l.LocNumber AND records.role = 'vendor';
