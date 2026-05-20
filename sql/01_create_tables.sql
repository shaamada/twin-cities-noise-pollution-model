-- Clip rail to seven county metro boundary
CREATE TABLE rail_metro AS
SELECT 
    r.gid,
    ST_Intersection(
        ST_Transform(ST_SetSRID(r.geom, 26915), 4326), 
        ST_Union(c.geom)
    ) AS geom
FROM rail_tracks AS r
JOIN mn_twin_cities_counties AS c
ON ST_Intersects(
    ST_Transform(ST_SetSRID(r.geom, 26915), 4326), 
    c.geom
)
GROUP BY r.gid, r.geom;

-- Clip airports to seven county metro boundary
CREATE TABLE airports_metro AS
SELECT a.gid, a.faaid, a.airportnam, a.city, a.geom
FROM airports_fp as a
JOIN mn_twin_cities_counties AS c
ON ST_Within(a.geom, c.geom);

-- Clip schools to seven county metro boundary
CREATE TABLE schools_metro AS
SELECT s.gid, s.schnumber, s.gisname, 
    ST_Transform(ST_SetSRID(s.geom, 3857), 4326) AS geom
FROM schools_fp AS s
JOIN mn_twin_cities_counties AS c
ON ST_Intersects(
    ST_Transform(ST_SetSRID(s.geom, 3857), 4326),
    c.geom
);

-- Adding base_db column to roads dataset
alter table roads_fp
add base_db int

-- Adding db to type of road. Sourced from US Department of Trans. 
UPDATE roads_fp
SET base_db = CASE funname
    WHEN 'highway'   THEN 80.0
    WHEN 'primary'   THEN 74.0
    WHEN 'secondary' THEN 69.0
    WHEN 'local'     THEN 63.0
END;

-- Add data_type column to rail_metro. Differentiate between heavy freight and light rail. Ad base_db column to rail_metro
ALTER TABLE rail_metro
ADD COLUMN data_type VARCHAR(50),
ADD COLUMN base_db FLOAT;

-- Setting rail_transport to intial tracks & Assigning db to transport rail
UPDATE rail_metro
SET data_type = 'rail_transport',
    base_db = 83.0;

-- Inserting LRT to rail metro and segmenting it at the same time
INSERT INTO rail_metro (geom, data_type, base_db)
SELECT 
    (ST_Dump(ST_Segmentize(geom, 0.001))).geom,
    'public_transit',
    72.0
FROM lrt;

-- updating db for airports using MAC reports
-- Add base_db column to airports_metro
ALTER TABLE airports_metro
ADD COLUMN base_db FLOAT;

UPDATE airports_metro
SET base_db = 68.0
WHERE airportnam = 'Minneapolis/St. Paul International';


UPDATE airports_metro
SET base_db = 70.0
WHERE airportnam = 'Saint Paul Downtown Airport';

UPDATE airports_metro
SET base_db = 65.0
WHERE airportnam NOT IN ('Minneapolis/St. Paul International', 'Saint Paul Downtown Airport');