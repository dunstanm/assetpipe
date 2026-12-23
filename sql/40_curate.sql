-- Curate: turn the vendor records into one list of assets ("entities").
-- A matched pair becomes one entity. Every other record is its own entity.
-- Review pairs are NOT merged; both sides are kept and flagged.

-- This version merges two vendor sources. With three or more, one record
-- could be matched to a record in each of the others, and grouping those
-- needs a further step. The runner stops if that happens.
CREATE OR REPLACE TABLE curate_errors AS
SELECT port, loc, count(*) AS n_matches
FROM (SELECT port_a AS port, loc_a AS loc FROM pairs WHERE status = 'matched'
      UNION ALL
      SELECT port_b, loc_b FROM pairs WHERE status = 'matched')
GROUP BY port, loc HAVING count(*) > 1;

-- Which records belong to which entity.
CREATE OR REPLACE TABLE entity_members AS
WITH m AS (SELECT * FROM pairs WHERE status = 'matched'),
anchor AS (
    -- A matched record is filed under its pair's first record; any other
    -- record under itself.
    SELECT r.PortNumber, r.LocNumber,
           coalesce(ma.port_a, mb.port_a, r.PortNumber) AS anchor_port,
           coalesce(ma.loc_a,  mb.loc_a,  r.LocNumber)  AS anchor_loc
    FROM records AS r
    LEFT JOIN m AS ma ON ma.port_a = r.PortNumber AND ma.loc_a = r.LocNumber
    LEFT JOIN m AS mb ON mb.port_b = r.PortNumber AND mb.loc_b = r.LocNumber
    WHERE r.role = 'vendor'
)
SELECT 'E' || lpad((dense_rank() OVER (ORDER BY anchor_port, anchor_loc))::VARCHAR, 6, '0') AS entity_id,
       PortNumber, LocNumber
FROM anchor;

-- One row per entity.
--   name, address, coordinates: from the member whose source has the best
--     (lowest) priority. Nothing is averaged or corrected.
--   occupancy: the best-priority member that has a known code.
--   GERS ID:   the best-priority member that has one.
CREATE OR REPLACE TABLE curated AS
WITH mem AS (
    SELECT e.entity_id, r.*, s.priority,
           row_number() OVER (PARTITION BY e.entity_id ORDER BY s.priority, r.LocNumber) AS rk
    FROM entity_members AS e
    JOIN records AS r USING (PortNumber, LocNumber)
    JOIN sources AS s ON s.source = r.PortNumber
),
lead_ AS (SELECT * FROM mem WHERE rk = 1),
agg AS (
    SELECT m.entity_id,
           count(*) AS n_sources,
           string_agg(m.PortNumber || ':' || m.LocNumber, ';' ORDER BY m.rk) AS members,
           arg_min(m.OccupancyCode,      m.rk) FILTER (WHERE m.OccupancyCode <> 1000)   AS occ_code,
           arg_min(m.OrgOccupancyScheme, m.rk) FILTER (WHERE m.OccupancyCode <> 1000)   AS occ_scheme,
           arg_min(m.OrgOccupancyCode,   m.rk) FILTER (WHERE m.OccupancyCode <> 1000)   AS occ_word,
           count(DISTINCT m.OccupancyCode)     FILTER (WHERE m.OccupancyCode <> 1000)   AS n_occ_codes,
           string_agg(m.PortNumber || '=' || m.OccupancyCode, ', ' ORDER BY m.rk)       AS occ_by_source,
           arg_min(m.LocUserDef1, m.rk)        FILTER (WHERE m.LocUserDef1 IS NOT NULL) AS gers_id,
           max(haversine_m(l.Latitude, l.Longitude, m.Latitude, m.Longitude))           AS position_spread_m
    FROM mem AS m JOIN lead_ AS l USING (entity_id)
    GROUP BY m.entity_id
),
how AS (
    SELECT e.entity_id, p.method, p.score
    FROM pairs AS p
    JOIN entity_members AS e ON e.PortNumber = p.port_a AND e.LocNumber = p.loc_a
    WHERE p.status = 'matched'
),
in_review AS (
    SELECT DISTINCT e.entity_id
    FROM pairs AS p
    JOIN entity_members AS e
      ON (e.PortNumber = p.port_a AND e.LocNumber = p.loc_a) OR (e.PortNumber = p.port_b AND e.LocNumber = p.loc_b)
    WHERE p.status = 'review'
)
SELECT l.entity_id,
       l.LocName, l.CountryCode, l.Latitude, l.Longitude, l.StreetAddress, l.PostalCode, l.City,
       a.occ_scheme               AS OrgOccupancyScheme,
       a.occ_word                 AS OrgOccupancyCode,
       coalesce(a.occ_code, 1000) AS OccupancyCode,
       a.gers_id, a.members, a.n_sources, a.occ_by_source,
       h.method                   AS match_method,
       h.score                    AS match_score,
       round(a.position_spread_m, 1) AS position_spread_m,
       array_to_string(list_filter([
           CASE WHEN a.n_sources = 1 THEN 'single_source' END,
           CASE WHEN rv.entity_id IS NOT NULL THEN 'needs_review' END,
           CASE WHEN a.position_spread_m > cfg.coord_agree_m THEN 'position_disagree' END,
           CASE WHEN a.n_occ_codes > 1 THEN 'occupancy_conflict' END,
           CASE WHEN a.occ_code IS NULL THEN 'occupancy_unknown' END,
           CASE WHEN a.gers_id IS NULL THEN 'no_gers' END,
           CASE WHEN NOT l.has_pos THEN 'no_position' END
       ], lambda f: f IS NOT NULL), ';') AS flags
FROM lead_ AS l
JOIN agg AS a USING (entity_id)
LEFT JOIN how AS h USING (entity_id)
LEFT JOIN in_review AS rv USING (entity_id),
settings AS cfg
ORDER BY l.entity_id;

-- The data-quality list: one row per entity per thing worth a look.
CREATE OR REPLACE TABLE quality AS
SELECT entity_id, 'needs_review' AS check_name, members,
       'a possible match in the other source was not merged; see pairs.csv' AS detail
FROM curated WHERE list_contains(string_split(flags, ';'), 'needs_review')
UNION ALL
SELECT entity_id, 'position_disagree', members,
       'sources are ' || position_spread_m || ' m apart'
FROM curated WHERE list_contains(string_split(flags, ';'), 'position_disagree')
UNION ALL
SELECT entity_id, 'occupancy_conflict', members, 'occupancy codes differ: ' || occ_by_source
FROM curated WHERE list_contains(string_split(flags, ';'), 'occupancy_conflict')
UNION ALL
SELECT entity_id, 'no_gers', members, 'no Overture place could be linked'
FROM curated WHERE list_contains(string_split(flags, ';'), 'no_gers')
ORDER BY check_name, entity_id;
