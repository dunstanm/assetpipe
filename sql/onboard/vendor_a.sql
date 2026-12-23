-- Onboard vendor_a: map its columns to Open Exposure Data location fields.
-- See vendor_a.md for the mapping in words.

CREATE OR REPLACE TABLE stg_vendor_a AS
SELECT
    'vendor_a'                     AS PortNumber,         -- the source this row came from
    '1'                            AS AccNumber,
    src.record_id                  AS LocNumber,
    src.name                       AS LocName,
    upper(src.country)             AS CountryCode,
    src.lat                        AS Latitude,
    src.lon                        AS Longitude,
    src.address                    AS StreetAddress,
    src.postcode                   AS PostalCode,
    src.city                       AS City,
    'vendor_a'                     AS OrgOccupancyScheme,
    src.asset_type                 AS OrgOccupancyCode,   -- the vendor's own word, kept as written
    coalesce(m.OccupancyCode, 1000) AS OccupancyCode,
    NULL::VARCHAR                  AS LocUserDef1         -- GERS ID, filled in by the link step
FROM read_csv('data/sources/vendor_a.csv', header = true,
              columns = {'vendor': 'VARCHAR', 'record_id': 'VARCHAR', 'name': 'VARCHAR', 'owner': 'VARCHAR',
                         'asset_type': 'VARCHAR', 'address': 'VARCHAR', 'postcode': 'VARCHAR', 'city': 'VARCHAR',
                         'country': 'VARCHAR', 'lat': 'DOUBLE', 'lon': 'DOUBLE'}) AS src
LEFT JOIN occupancy_map AS m
       ON m.scheme = 'vendor_a' AND m.raw_code = lower(trim(src.asset_type));
