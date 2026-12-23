-- Small reusable pieces. Each is a plain SQL expression with a name, so it
-- can be copied into any database that has Levenshtein distance and lists.

-- Lower case, no accents, punctuation to spaces. "B.V." becomes "bv".
CREATE OR REPLACE MACRO basic_text(s) AS
    trim(regexp_replace(replace(lower(strip_accents(coalesce(s, ''))), '.', ''), '[^a-z0-9]+', ' ', 'g'));

-- A company or site name without legal-form words at either end.
-- Legal forms say what kind of company it is, not which company.
CREATE OR REPLACE MACRO clean_name(s) AS
    trim(regexp_replace(regexp_replace(basic_text(s),
        '^((bv|nv|vof|cv|gmbh|ag|kg|ltd|limited|llc|inc|corp|plc|sa|sarl|srl|spa|oy|ab|as) )+', ''),
        '( (bv|nv|vof|cv|gmbh|ag|kg|ltd|limited|llc|inc|corp|plc|sa|sarl|srl|spa|oy|ab|as))+$', ''));

-- How alike two strings are, 0 to 1, by edit distance.
CREATE OR REPLACE MACRO edit_ratio(a, b) AS
    CASE WHEN length(a) = 0 OR length(b) = 0 THEN 0.0
         ELSE 1.0 - levenshtein(a, b) / greatest(length(a), length(b))::DOUBLE END;

-- The distinct words of a cleaned name, in alphabetical order.
CREATE OR REPLACE MACRO words(s) AS
    list_sort(list_distinct(list_filter(string_split(s, ' '), lambda w: w <> '')));

-- Name similarity that ignores word order and extra words.
-- Takes two cleaned names. Split each into words, set the shared words
-- aside, and compare what is left. If one name's words are all inside the
-- other ("vopak botlek" in "vopak terminal botlek") the answer is 1.
CREATE OR REPLACE MACRO name_similarity(a, b) AS (
    WITH w AS (SELECT words(a) AS wa, words(b) AS wb),
         p AS (SELECT list_sort(list_intersect(wa, wb)) AS both_,
                      list_filter(wa, lambda x: NOT list_contains(wb, x)) AS only_a,
                      list_filter(wb, lambda x: NOT list_contains(wa, x)) AS only_b FROM w),
         s AS (SELECT len(both_) AS n_both, len(only_a) AS n_a, len(only_b) AS n_b,
                      array_to_string(both_, ' ') AS s0,
                      trim(array_to_string(both_, ' ') || ' ' || array_to_string(only_a, ' ')) AS s1,
                      trim(array_to_string(both_, ' ') || ' ' || array_to_string(only_b, ' ')) AS s2 FROM p)
    SELECT CASE
        WHEN length(s1) = 0 OR length(s2) = 0 THEN 0.0
        WHEN n_both > 0 AND (n_a = 0 OR n_b = 0) THEN 1.0
        ELSE greatest(edit_ratio(s0, s1), edit_ratio(s0, s2), edit_ratio(s1, s2))
    END FROM s
);

-- Great-circle distance in metres between two latitude/longitude points.
CREATE OR REPLACE MACRO haversine_m(lat1, lon1, lat2, lon2) AS
    2 * 6371008.8 * asin(sqrt(
        pow(sin(radians(lat2 - lat1) / 2), 2)
        + cos(radians(lat1)) * cos(radians(lat2)) * pow(sin(radians(lon2 - lon1) / 2), 2)));

-- 1 at zero metres, falling in a straight line to 0 at the radius.
CREATE OR REPLACE MACRO distance_score(d_m, radius_m) AS
    greatest(0.0, least(1.0, 1.0 - d_m / radius_m));

-- Occupancy agreement on OED codes: 1 same, 0 different, 0.5 if either is
-- 1000, the OED code for "unknown".
CREATE OR REPLACE MACRO occupancy_score(a, b) AS
    CASE WHEN a = 1000 OR b = 1000 THEN 0.5 WHEN a = b THEN 1.0 ELSE 0.0 END;

-- Usable coordinates: present and on the globe.
CREATE OR REPLACE MACRO has_position(lat, lon) AS
    lat IS NOT NULL AND lon IS NOT NULL AND abs(lat) <= 90 AND abs(lon) <= 180;

-- Half-width, in degrees, of a search box that is sure to contain every
-- point within radius_m. Used to find neighbours without comparing all pairs.
CREATE OR REPLACE MACRO box_dlat(radius_m) AS degrees(radius_m / 6371008.8) * 1.01;
CREATE OR REPLACE MACRO box_dlon(radius_m, lat) AS
    box_dlat(radius_m) / greatest(cos(radians(least(abs(lat) + box_dlat(radius_m), 89.9))), 0.01);
