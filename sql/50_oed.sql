-- Write everything in Open Exposure Data location-file form (version 4.0.0).
-- One table holds every file; PortNumber says which file a row belongs to:
-- one per onboarded source, plus 'curated'.
--
-- Where our data does not fit an OED field:
--   LocName holds 20 characters, so it is cut and the full name is kept in
--     LocUserDef2.
--   A GERS ID is 36 characters and BuildingID holds 20, so it goes in
--     LocUserDef1.
-- LocUserDef3 to 5 carry, for curated rows, where the row came from.

CREATE OR REPLACE TABLE oed_all AS
SELECT r.PortNumber, r.AccNumber, r.LocNumber,
       left(r.LocName, 20)    AS LocName,
       r.CountryCode,
       round(r.Latitude, 6)   AS Latitude,
       round(r.Longitude, 6)  AS Longitude,
       r.StreetAddress, r.PostalCode, r.City,
       r.OrgOccupancyScheme, r.OrgOccupancyCode, r.OccupancyCode,
       r.LocUserDef1,                           -- GERS ID
       r.LocName              AS LocUserDef2,   -- full name
       NULL::VARCHAR          AS LocUserDef3,
       NULL::VARCHAR          AS LocUserDef4,
       NULL::VARCHAR          AS LocUserDef5,
       cfg.perils_covered     AS LocPerilsCovered,
       cfg.currency           AS LocCurrency,
       cfg.oed_version        AS OEDVersion
FROM records AS r, settings AS cfg
UNION ALL
SELECT 'curated', '1', c.entity_id,
       left(c.LocName, 20),
       c.CountryCode,
       round(c.Latitude, 6), round(c.Longitude, 6),
       c.StreetAddress, c.PostalCode, c.City,
       c.OrgOccupancyScheme, c.OrgOccupancyCode, c.OccupancyCode,
       c.gers_id,                               -- LocUserDef1: GERS ID
       c.LocName,                               -- LocUserDef2: full name
       c.members,                               -- LocUserDef3: source records merged into this row
       CASE WHEN c.match_method IS NOT NULL
            THEN c.match_method || ' ' || c.match_score END,   -- LocUserDef4: how they were matched
       nullif(c.flags, ''),                     -- LocUserDef5: data-quality flags
       cfg.perils_covered, cfg.currency, cfg.oed_version
FROM curated AS c, settings AS cfg;
