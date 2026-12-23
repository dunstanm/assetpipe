-- Lookup tables the pipeline reads. Paths are relative to the repo root.

-- Which sources exist. A 'vendor' source is one we want to check and merge.
-- A 'reference' source is the open data we check against. When two vendor
-- records are merged, the one with the lower priority number supplies the
-- name, address and coordinates.
CREATE OR REPLACE TABLE sources AS
SELECT * FROM (VALUES
    ('vendor_a', 'vendor',    1),
    ('vendor_b', 'vendor',    2),
    ('overture', 'reference', 99)
) AS t(source, role, priority);

-- Each source's own type words, translated to OED occupancy codes.
-- A word that is not in the file becomes 1000, the OED code for "unknown".
CREATE OR REPLACE TABLE occupancy_map AS
SELECT scheme, lower(trim(raw_code)) AS raw_code, OccupancyCode
FROM read_csv('data/mappings/occupancy_map.csv', header = true,
              columns = {'scheme': 'VARCHAR', 'raw_code': 'VARCHAR', 'OccupancyCode': 'INTEGER', 'oed_name': 'VARCHAR'});

-- The Open Exposure Data specification, as published by Oasis (version 4.0.0).
CREATE OR REPLACE TABLE oed_spec AS
SELECT row_number() OVER () AS position,
       "Input Field Name"      AS field,
       "Property field status" AS status,        -- R required, CR conditionally required, O optional
       "Data Type"             AS data_type,
       TRY_CAST(regexp_extract("Data Type", '\((\d+)\)', 1) AS INTEGER) AS max_length
FROM read_csv('data/oed/OEDInputFields.csv', header = true, all_varchar = true)
WHERE list_contains(string_split("File Name", '; '), 'Loc');

CREATE OR REPLACE TABLE oed_occupancy AS
SELECT TRY_CAST("OED Code" AS INTEGER) AS OccupancyCode, "Name" AS name
FROM read_csv('data/oed/OccupancyValues.csv', header = true, all_varchar = true)
WHERE TRY_CAST("OED Code" AS INTEGER) IS NOT NULL;

CREATE OR REPLACE TABLE oed_peril AS
SELECT "Input format abbreviation" AS peril_code
FROM read_csv('data/oed/PerilValues.csv', header = true, all_varchar = true);
