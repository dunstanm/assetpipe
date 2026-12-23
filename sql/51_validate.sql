-- Check the OED output against the specification itself
-- (data/oed/OEDInputFields.csv). The runner stops if oed_problems has rows.

-- Every non-empty cell as (file, row, field, value).
CREATE OR REPLACE TABLE oed_cells AS
UNPIVOT (SELECT PortNumber AS file, LocNumber AS row_id, COLUMNS(*)::VARCHAR FROM oed_all)
ON COLUMNS(* EXCLUDE (file, row_id)) INTO NAME field VALUE value;

CREATE OR REPLACE TABLE oed_problems AS
WITH cols AS (SELECT column_name AS field FROM information_schema.columns WHERE table_name = 'oed_all'),
files AS (SELECT PortNumber AS file, count(*) AS n_rows FROM oed_all GROUP BY PortNumber)
-- a column that is not an OED location field
SELECT NULL AS file, NULL AS row_id, c.field, 'not an OED location field' AS problem, NULL AS value
FROM cols AS c ANTI JOIN oed_spec AS s ON lower(s.field) = lower(c.field)
UNION ALL
-- a required field with no column at all
SELECT NULL, NULL, s.field, 'required field has no column', NULL
FROM oed_spec AS s ANTI JOIN cols AS c ON lower(s.field) = lower(c.field)
WHERE s.status = 'R'
UNION ALL
-- a required field left empty in some rows
SELECT f.file, NULL, s.field, 'required field is empty in ' || (f.n_rows - count(x.value)) || ' rows', NULL
FROM files AS f
CROSS JOIN (SELECT field FROM oed_spec WHERE status = 'R') AS s
LEFT JOIN oed_cells AS x ON x.file = f.file AND lower(x.field) = lower(s.field) AND trim(x.value) <> ''
GROUP BY f.file, f.n_rows, s.field
HAVING count(x.value) < f.n_rows
UNION ALL
-- text longer than the field allows
SELECT x.file, x.row_id, x.field, 'longer than ' || s.max_length || ' characters', x.value
FROM oed_cells AS x JOIN oed_spec AS s ON lower(s.field) = lower(x.field)
WHERE s.max_length IS NOT NULL AND length(x.value) > s.max_length
UNION ALL
-- codes that are not in the OED code lists
SELECT PortNumber, LocNumber, 'OccupancyCode', 'not an OED occupancy code', OccupancyCode::VARCHAR
FROM oed_all ANTI JOIN oed_occupancy USING (OccupancyCode)
UNION ALL
SELECT o.PortNumber, o.LocNumber, 'LocPerilsCovered', 'not an OED peril code', p.code
FROM oed_all AS o, unnest(string_split(o.LocPerilsCovered, ';')) AS p(code)
WHERE trim(p.code) NOT IN (SELECT peril_code FROM oed_peril)
UNION ALL
SELECT PortNumber, LocNumber, 'CountryCode', 'not two letters', CountryCode
FROM oed_all WHERE NOT regexp_full_match(CountryCode, '[A-Z]{2}')
UNION ALL
SELECT PortNumber, LocNumber, 'Latitude/Longitude', 'outside the valid range', Latitude || ', ' || Longitude
FROM oed_all WHERE abs(Latitude) > 90 OR abs(Longitude) > 180
UNION ALL
SELECT PortNumber, LocNumber, 'LocNumber', 'used ' || count(*) || ' times in one file', NULL
FROM oed_all GROUP BY PortNumber, LocNumber HAVING count(*) > 1;
