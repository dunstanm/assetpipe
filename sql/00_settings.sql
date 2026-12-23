-- Every number the pipeline uses, in one row.
-- These are starting values chosen by judgement, not fitted to data.
-- Change them here; nothing else in the SQL holds a threshold.

CREATE OR REPLACE TABLE settings AS
SELECT
    -- the score: how much each kind of evidence counts (must sum to 1)
    0.5   AS w_name,
    0.3   AS w_dist,
    0.2   AS w_occ,
    -- linking a record to an Overture place
    500.0 AS link_radius_m,     -- how far to look for a candidate place
    0.75  AS link_accept,       -- minimum score to accept a link
    0.60  AS link_min_name,     -- ...and the names must agree at least this much
    -- matching records across two sources
    1000.0 AS match_radius_m,   -- only pairs this close are compared at all
    0.80  AS match_accept,      -- at or above: matched
    0.55  AS match_review,      -- at or above, below accept: a person should look
    3     AS max_review_pairs,  -- review suggestions kept per record
    -- curating
    100.0 AS coord_agree_m,     -- sources further apart than this are flagged
    -- values written to every OED row
    '4.0.0' AS oed_version,
    'AA1'   AS perils_covered,  -- OED code for "all perils"
    'EUR'   AS currency;
