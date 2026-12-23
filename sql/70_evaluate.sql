-- Score the run against the answer key for the generated vendors.
-- Only run when data/truth/truth.csv exists. Real data has no answer key.

CREATE OR REPLACE TABLE truth AS
SELECT * FROM read_csv('data/truth/truth.csv', header = true);

-- Pairs that really are the same asset.
CREATE OR REPLACE TABLE true_pairs AS
SELECT a.vendor AS port_a, a.record_id AS loc_a, b.vendor AS port_b, b.record_id AS loc_b,
       (a.gross_error OR b.gross_error) AS has_gross_error
FROM truth AS a JOIN truth AS b ON a.asset_id = b.asset_id AND a.vendor < b.vendor;

CREATE OR REPLACE TABLE evaluation AS
WITH judged AS (
    SELECT p.status, (t.loc_a IS NOT NULL) AS is_true
    FROM pairs AS p LEFT JOIN true_pairs AS t USING (port_a, loc_a, port_b, loc_b)
),
found AS (
    SELECT t.has_gross_error, (p.status IS NOT NULL) AS was_matched
    FROM true_pairs AS t
    LEFT JOIN pairs AS p ON p.status = 'matched'
         AND p.port_a = t.port_a AND p.loc_a = t.loc_a AND p.port_b = t.port_b AND p.loc_b = t.loc_b
),
linked AS (
    SELECT l.link_type, t.kind, (l.gers_id = t.true_gers_id) AS is_right
    FROM links AS l JOIN truth AS t ON t.vendor = l.PortNumber AND t.record_id = l.LocNumber
)
SELECT 1 AS n, 'link'  AS stage, 'place links carrying the correct GERS ID' AS measure,
       count(*) FILTER (WHERE is_right) AS value, count(*) AS out_of
FROM linked WHERE link_type = 'place'
UNION ALL
SELECT 2, 'link', 'true Overture places that were linked',
       count(*) FILTER (WHERE link_type = 'place'), count(*) FROM linked WHERE kind = 'overture_place'
UNION ALL
SELECT 3, 'link', 'invented assets correctly left unlinked',
       count(*) FILTER (WHERE link_type = 'none'), count(*) FROM linked WHERE kind <> 'overture_place'
UNION ALL
SELECT 4, 'match', 'matched pairs that are truly the same asset (precision)',
       count(*) FILTER (WHERE is_true), count(*) FROM judged WHERE status = 'matched'
UNION ALL
SELECT 5, 'match', 'truly-same pairs that were matched (recall)',
       count(*) FILTER (WHERE was_matched), count(*) FROM found
UNION ALL
SELECT 6, 'match', 'the same, leaving out records with a planted kilometre-scale coordinate error',
       count(*) FILTER (WHERE was_matched), count(*) FROM found WHERE NOT has_gross_error
UNION ALL
SELECT 7, 'match', 'review pairs that are truly the same asset',
       count(*) FILTER (WHERE is_true), count(*) FROM judged WHERE status = 'review'
ORDER BY n;
