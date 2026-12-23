-- Onboard Overture Maps places: the open reference the vendors are checked
-- against. See overture.md.

CREATE OR REPLACE TABLE stg_overture AS
SELECT
    'overture'                      AS PortNumber,
    '1'                             AS AccNumber,
    -- A GERS ID is 36 characters and LocNumber holds 20, so rows get a short
    -- running number and the GERS ID goes in LocUserDef1.
    'OV' || lpad((row_number() OVER (ORDER BY src.gers_id))::VARCHAR, 6, '0') AS LocNumber,
    src.name                        AS LocName,
    'NL'                            AS CountryCode,        -- the extract is one Dutch area and has no country column
    src.lat                         AS Latitude,
    src.lon                         AS Longitude,
    NULL::VARCHAR                   AS StreetAddress,
    NULL::VARCHAR                   AS PostalCode,
    NULL::VARCHAR                   AS City,
    'overture'                      AS OrgOccupancyScheme,
    src.category                    AS OrgOccupancyCode,
    coalesce(m.OccupancyCode, 1000) AS OccupancyCode,
    src.gers_id                     AS LocUserDef1
FROM read_parquet('data/sources/overture_places.parquet') AS src
LEFT JOIN occupancy_map AS m
       ON m.scheme = 'overture' AND m.raw_code = lower(trim(src.category));
