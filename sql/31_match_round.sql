-- One round of one-to-one matching. Run this statement again and again
-- until it adds no rows (the runner does that).
--
-- A record may be matched only once. In each round, look at the tier 1 and
-- tier 2 pairs whose two records are both still free, and accept every pair
-- that is the best remaining choice for BOTH of its records. "Best" means
-- lower tier first, then higher score, then shorter distance.
--
-- Repeating this gives exactly the same answer as sorting all pairs from
-- best to worst and taking each one whose records are still free, which is
-- how it would be written as a loop.

INSERT INTO matched
WITH free AS (
    SELECT c.* FROM match_candidates AS c
    WHERE c.tier <= 2
      AND NOT EXISTS (SELECT 1 FROM matched AS m
                      WHERE m.port_b = c.port_b AND m.port_a = c.port_a AND m.loc_a = c.loc_a)
      AND NOT EXISTS (SELECT 1 FROM matched AS m
                      WHERE m.port_a = c.port_a AND m.port_b = c.port_b AND m.loc_b = c.loc_b)
),
ranked AS (
    SELECT free.*,
           row_number() OVER (PARTITION BY port_a, port_b, loc_a ORDER BY tier, score DESC, distance_m, loc_b) AS rank_for_a,
           row_number() OVER (PARTITION BY port_a, port_b, loc_b ORDER BY tier, score DESC, distance_m, loc_a) AS rank_for_b
    FROM free
)
SELECT port_a, loc_a, port_b, loc_b FROM ranked WHERE rank_for_a = 1 AND rank_for_b = 1;
