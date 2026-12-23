-- The result of matching: one row per pair that is matched or needs review.

CREATE OR REPLACE TABLE pairs AS
WITH matched_pairs AS (
    SELECT c.*, 'matched' AS status, CASE WHEN c.tier = 1 THEN 'gers' ELSE 'score' END AS method
    FROM match_candidates AS c
    JOIN matched AS m USING (port_a, loc_a, port_b, loc_b)
),
-- Which records are settled, and how.
done_a AS (SELECT port_a, port_b, loc_a, method FROM matched_pairs),
done_b AS (SELECT port_a, port_b, loc_b, method FROM matched_pairs),
-- Review suggestions: every other pair scoring at least match_review, except
-- those touching a record already settled by a shared GERS ID.
open_pairs AS (
    SELECT c.*, da.method AS a_done, db.method AS b_done
    FROM match_candidates AS c, settings AS cfg
    LEFT JOIN done_a AS da ON da.port_a = c.port_a AND da.port_b = c.port_b AND da.loc_a = c.loc_a
    LEFT JOIN done_b AS db ON db.port_a = c.port_a AND db.port_b = c.port_b AND db.loc_b = c.loc_b
    WHERE c.score >= cfg.match_review
      AND NOT EXISTS (SELECT 1 FROM matched AS m WHERE m.port_a = c.port_a AND m.loc_a = c.loc_a
                                                   AND m.port_b = c.port_b AND m.loc_b = c.loc_b)
      AND coalesce(da.method, '') <> 'gers' AND coalesce(db.method, '') <> 'gers'
),
ranked AS (
    SELECT open_pairs.*,
           row_number() OVER (PARTITION BY port_a, port_b, loc_a ORDER BY score DESC, distance_m, loc_b) AS rank_for_a,
           row_number() OVER (PARTITION BY port_a, port_b, loc_b ORDER BY score DESC, distance_m, loc_a) AS rank_for_b
    FROM open_pairs
),
-- Keep a suggestion if it is among the best few for each of its records that
-- still lacks a match. If both records are matched elsewhere, nothing is
-- left to decide, so it is dropped.
review_pairs AS (
    SELECT ranked.* FROM ranked, settings AS cfg
    WHERE (a_done IS NOT NULL OR rank_for_a <= cfg.max_review_pairs)
      AND (b_done IS NOT NULL OR rank_for_b <= cfg.max_review_pairs)
      AND NOT (a_done IS NOT NULL AND b_done IS NOT NULL)
)
SELECT port_a, loc_a, port_b, loc_b, status, method,
       round(score, 4) AS score, round(s_name, 4) AS s_name, round(s_dist, 4) AS s_dist, s_occ,
       round(distance_m, 1) AS distance_m, gers_conflict, gers_a, gers_b
FROM matched_pairs
UNION ALL
SELECT port_a, loc_a, port_b, loc_b, 'review', 'score',
       round(score, 4), round(s_name, 4), round(s_dist, 4), s_occ,
       round(distance_m, 1), gers_conflict, gers_a, gers_b
FROM review_pairs
ORDER BY status, score DESC, loc_a, loc_b;
