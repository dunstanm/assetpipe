-- All onboarded sources in one table, in Open Exposure Data field names.
-- To add a source: write sql/onboard/<source>.sql, add a line to the
-- sources table, and add its staging table here.

CREATE OR REPLACE TABLE loc AS
SELECT * FROM stg_vendor_a
UNION ALL BY NAME SELECT * FROM stg_vendor_b
UNION ALL BY NAME SELECT * FROM stg_overture;

-- The same rows with two working columns added: the cleaned name, and
-- whether the coordinates can be used.
CREATE OR REPLACE TABLE records AS
SELECT loc.*,
       s.role,
       clean_name(LocName)              AS name_clean,
       has_position(Latitude, Longitude) AS has_pos
FROM loc
JOIN sources AS s ON s.source = loc.PortNumber;

-- A source whose record IDs repeat cannot be used: every later table is
-- keyed on (PortNumber, LocNumber). The runner stops if this has any rows.
CREATE OR REPLACE TABLE input_errors AS
SELECT PortNumber, LocNumber, count(*) AS n_rows, 'duplicate LocNumber' AS problem
FROM loc GROUP BY PortNumber, LocNumber HAVING count(*) > 1
UNION ALL
SELECT PortNumber, NULL, count(*), 'missing LocNumber'
FROM loc WHERE LocNumber IS NULL OR trim(LocNumber) = '' GROUP BY PortNumber;
