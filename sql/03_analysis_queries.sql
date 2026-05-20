-- ============================================================
-- Insert road noise exposure for all schools
-- Spatial join: ST_DWithin 2000m
-- ============================================================
INSERT INTO school_noise_exposure 
    (school_id, source_id, source_table, variable_name, value, distance_m, exceeds_who_threshold)
SELECT 
    s.gid,
    r.gid,
    'roads_fp',
    'road_noise_db',
    ROUND(noise_at_point(s.geom, r.geom, r.base_db)::numeric, 2),
    ROUND(ST_Distance(
        ST_Transform(s.geom, 26915),
        ST_Transform(r.geom, 26915)
    )::numeric, 2),
    noise_at_point(s.geom, r.geom, r.base_db) >= 65.0
FROM schools_metro AS s
JOIN roads_fp AS r
ON ST_DWithin(
    s.geom::geography,
    r.geom::geography,
    2000
)
WHERE noise_at_point(s.geom, r.geom, r.base_db) > 0;

-- ============================================================
-- Insert rail noise exposure for all schools
-- Spatial join: ST_DWithin 2000m
-- ============================================================
INSERT INTO school_noise_exposure 
    (school_id, source_id, source_table, variable_name, value, distance_m, exceeds_who_threshold)
SELECT 
    s.gid,
    r.gid,
    'rail_metro',
    'rail_noise_db',
    ROUND(noise_at_point(s.geom, r.geom, r.base_db)::numeric, 2),
    ROUND(ST_Distance(
        ST_Transform(s.geom, 26915),
        ST_Transform(r.geom, 26915)
    )::numeric, 2),
    noise_at_point(s.geom, r.geom, r.base_db) >= 65.0
FROM schools_metro AS s
JOIN rail_metro AS r
ON ST_DWithin(
    s.geom::geography,
    r.geom::geography,
    2000
)
WHERE noise_at_point(s.geom, r.geom, r.base_db) > 0;

-- ============================================================
-- Insert airport noise exposure for all schools
-- Spatial join: ST_DWithin 2000m
-- ============================================================
INSERT INTO school_noise_exposure 
    (school_id, source_id, source_table, variable_name, value, distance_m, exceeds_who_threshold)
SELECT 
    s.gid,
    a.gid,
    'airports_metro',
    'airport_noise_db',
    ROUND(noise_at_point(s.geom, a.geom, a.base_db)::numeric, 2),
    ROUND(ST_Distance(
        ST_Transform(s.geom, 26915),
        ST_Transform(a.geom, 26915)
    )::numeric, 2),
    noise_at_point(s.geom, a.geom, a.base_db) >= 65.0
FROM schools_metro AS s
JOIN airports_metro AS a
ON ST_DWithin(
    s.geom::geography,
    a.geom::geography,
    2000
)
WHERE noise_at_point(s.geom, a.geom, a.base_db) > 0;

-- Source table check
SELECT source_table, COUNT(*) 
FROM school_noise_exposure 
GROUP BY source_table;

-- ============================================================
-- SCHOOL EXPOSURE POINTS — combined noise per school
-- Logarithmic energy summation of all sources
-- L_total = 10 * log10(SUM(10^(Li/10)))
-- ============================================================
CREATE TABLE school_exposure_points AS
WITH energy_sum AS (
    SELECT 
        school_id,
        SUM(POWER(10.0, value / 10.0)) AS total_energy
    FROM school_noise_exposure
    WHERE value > 0
    GROUP BY school_id
)
SELECT 
    s.gid AS school_id,
    s.gisname AS school_name,
    s.geom,
    ROUND((10.0 * (ln(e.total_energy) / ln(10.0)))::numeric, 2) AS combined_noise_db,
    (10.0 * (ln(e.total_energy) / ln(10.0))) >= 65.0 AS exceeds_who_threshold
FROM schools_metro AS s
JOIN energy_sum AS e ON s.gid = e.school_id;

-- Checking school levels
SELECT 
    CASE 
        WHEN combined_noise_db >= 65 THEN 'High (≥65 dB)'
        WHEN combined_noise_db >= 55 THEN 'Moderate (55-65 dB)'
        ELSE 'Low (<55 dB)'
    END AS exposure_category,
    COUNT(*) AS school_count
FROM school_exposure_points
GROUP BY 1
ORDER BY 1;

-- checking top 10 highest combined noise
SELECT school_name, combined_noise_db, exceeds_who_threshold
FROM school_exposure_points
ORDER BY combined_noise_db DESC
LIMIT 10;

-- ============================================================
-- Generate fishnet grid over seven county metro
-- 500m x 500m cells
-- ============================================================
select *
from noise_grid

DROP TABLE noise_grid;

SELECT COUNT(DISTINCT cell_id), COUNT(*) FROM noise_grid;

CREATE SEQUENCE noise_grid_seq;

CREATE TABLE noise_grid AS
SELECT 
    NEXTVAL('noise_grid_seq') AS cell_id,
    (ST_SquareGrid(0.005, geom)).geom AS cell_geom
FROM (SELECT ST_Union(geom) AS geom FROM mn_twin_cities_counties) AS metro;

-- Add columns
ALTER TABLE noise_grid
ADD COLUMN centroid_geom GEOMETRY(POINT, 4326),
ADD COLUMN combined_noise_db FLOAT,
ADD COLUMN exceeds_who_threshold BOOLEAN;

-- Calculate centroids
UPDATE noise_grid
SET centroid_geom = ST_Centroid(cell_geom);

-- Add spatial index
CREATE INDEX ON noise_grid USING GIST(centroid_geom);

-- ============================================================
-- Compute combined noise at each grid cell
-- Adding Spatial index
-- Logarithmic energy summation from roads, rail, airports
-- ============================================================
CREATE INDEX ON noise_grid USING GIST(centroid_geom);
CREATE INDEX ON roads_fp USING GIST(geom);
CREATE INDEX ON rail_metro USING GIST(geom);
CREATE INDEX ON airports_metro USING GIST(geom);

SELECT indexname 
FROM pg_indexes 
WHERE tablename IN ('noise_grid', 'roads_fp', 'rail_metro', 'airports_metro');

-- Update noise grid with airport contributions only
UPDATE noise_grid AS g
SET combined_noise_db = subq.airport_db
FROM (
    SELECT 
        g.cell_id,
        10.0 * (ln(SUM(POWER(10.0, noise_at_point(g.centroid_geom, a.geom, a.base_db) / 10.0))) / ln(10.0)) AS airport_db
    FROM noise_grid AS g
    JOIN airports_metro AS a
    ON ST_DWithin(g.centroid_geom::geography, a.geom::geography, 2000)
    WHERE noise_at_point(g.centroid_geom, a.geom, a.base_db) > 0
    GROUP BY g.cell_id
) AS subq
WHERE g.cell_id = subq.cell_id;

-- Update noise grid with rail contributions
UPDATE noise_grid AS g
SET combined_noise_db = 
    CASE 
        WHEN g.combined_noise_db IS NULL THEN subq.rail_db
        ELSE 10.0 * (ln(
            POWER(10.0, g.combined_noise_db / 10.0) + 
            POWER(10.0, subq.rail_db / 10.0)
        ) / ln(10.0))
    END
FROM (
    SELECT 
        g.cell_id,
        10.0 * (ln(SUM(POWER(10.0, noise_at_point(g.centroid_geom, r.geom, r.base_db) / 10.0))) / ln(10.0)) AS rail_db
    FROM noise_grid AS g
    JOIN rail_metro AS r
    ON ST_DWithin(g.centroid_geom::geography, r.geom::geography, 2000)
    WHERE noise_at_point(g.centroid_geom, r.geom, r.base_db) > 0
    GROUP BY g.cell_id
) AS subq
WHERE g.cell_id = subq.cell_id;

-- Step 3: Update noise grid with road contributions
UPDATE noise_grid AS g
SET combined_noise_db = 
    CASE 
        WHEN g.combined_noise_db IS NULL THEN subq.road_db
        ELSE 10.0 * (ln(
            POWER(10.0, g.combined_noise_db / 10.0) + 
            POWER(10.0, subq.road_db / 10.0)
        ) / ln(10.0))
    END
FROM (
    SELECT 
        g.cell_id,
        10.0 * (ln(SUM(POWER(10.0, noise_at_point(g.centroid_geom, r.geom, r.base_db) / 10.0))) / ln(10.0)) AS road_db
    FROM noise_grid AS g
    JOIN roads_fp AS r
    ON ST_DWithin(g.centroid_geom::geography, r.geom::geography, 2000)
    WHERE noise_at_point(g.centroid_geom, r.geom, r.base_db) > 0
    GROUP BY g.cell_id
) AS subq
WHERE g.cell_id = subq.cell_id;

CREATE TABLE noise_grid_export AS
SELECT cell_id, combined_noise_db, exceeds_who_threshold, cell_geom AS geom
FROM noise_grid;

UPDATE noise_grid
SET exceeds_who_threshold = combined_noise_db >= 65.0
WHERE combined_noise_db IS NOT NULL;
