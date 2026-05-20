-----------------------
--Equity Analysis
-----------------------
DROP TABLE census_tracts_metro;

CREATE TABLE census_tracts_metro AS
SELECT DISTINCT ON (ct.geoid) ct.*
FROM census_tracts2025 AS ct
JOIN mn_twin_cities_counties AS c
ON ST_Intersects(ct.geom, c.geom);

SELECT COUNT(*) FROM census_tracts_metro;

CREATE TABLE residential_noise_exposure (
    exposure_id     SERIAL PRIMARY KEY,
    tract_id        VARCHAR(50) REFERENCES census_tracts_metro(geoid),
    source_id       INT,
    source_table    VARCHAR(50),
    variable_name   VARCHAR(50),
    value           FLOAT,
    distance_m      FLOAT,
    exceeds_who_threshold BOOLEAN
);

INSERT INTO residential_noise_exposure
    (tract_id, source_id, source_table, variable_name, value, distance_m, exceeds_who_threshold)
SELECT 
    ct.geoid,
    r.gid,
    'roads_fp',
    'road_noise_db',
    ROUND(noise_at_point(ST_Centroid(ct.geom), r.geom, r.base_db)::numeric, 2),
    ROUND(ST_Distance(
        ST_Transform(ST_Centroid(ct.geom), 26915),
        ST_Transform(r.geom, 26915)
    )::numeric, 2),
    noise_at_point(ST_Centroid(ct.geom), r.geom, r.base_db) >= 65.0
FROM census_tracts_metro AS ct
JOIN roads_fp AS r
ON ST_DWithin(
    ST_Centroid(ct.geom)::geography,
    r.geom::geography,
    2000
)
WHERE noise_at_point(ST_Centroid(ct.geom), r.geom, r.base_db) > 0;

INSERT INTO residential_noise_exposure
    (tract_id, source_id, source_table, variable_name, value, distance_m, exceeds_who_threshold)
SELECT 
    ct.geoid,
    r.gid,
    'rail_metro',
    'rail_noise_db',
    ROUND(noise_at_point(ST_Centroid(ct.geom), r.geom, r.base_db)::numeric, 2),
    ROUND(ST_Distance(
        ST_Transform(ST_Centroid(ct.geom), 26915),
        ST_Transform(r.geom, 26915)
    )::numeric, 2),
    noise_at_point(ST_Centroid(ct.geom), r.geom, r.base_db) >= 65.0
FROM census_tracts_metro AS ct
JOIN rail_metro AS r
ON ST_DWithin(
    ST_Centroid(ct.geom)::geography,
    r.geom::geography,
    2000
)
WHERE noise_at_point(ST_Centroid(ct.geom), r.geom, r.base_db) > 0;

INSERT INTO residential_noise_exposure
    (tract_id, source_id, source_table, variable_name, value, distance_m, exceeds_who_threshold)
SELECT 
    ct.geoid,
    a.gid,
    'airports_metro',
    'airport_noise_db',
    ROUND(noise_at_point(ST_Centroid(ct.geom), a.geom, a.base_db)::numeric, 2),
    ROUND(ST_Distance(
        ST_Transform(ST_Centroid(ct.geom), 26915),
        ST_Transform(a.geom, 26915)
    )::numeric, 2),
    noise_at_point(ST_Centroid(ct.geom), a.geom, a.base_db) >= 65.0
FROM census_tracts_metro AS ct
JOIN airports_metro AS a
ON ST_DWithin(
    ST_Centroid(ct.geom)::geography,
    a.geom::geography,
    2000
)
WHERE noise_at_point(ST_Centroid(ct.geom), a.geom, a.base_db) > 0;

CREATE TABLE residential_exposure_points AS
WITH energy_sum AS (
    SELECT 
        tract_id,
        SUM(POWER(10.0, value / 10.0)) AS total_energy
    FROM residential_noise_exposure
    WHERE value > 0
    GROUP BY tract_id
)
SELECT 
    ct.geoid AS tract_id,
    ct.name AS tract_name,
    ct.geom,
    ROUND((10.0 * (ln(e.total_energy) / ln(10.0)))::numeric, 2) AS combined_noise_db,
    (10.0 * (ln(e.total_energy) / ln(10.0))) >= 65.0 AS exceeds_who_threshold
FROM census_tracts_metro AS ct
JOIN energy_sum AS e ON ct.geoid = e.tract_id;


Select *
from equity_income_brackets

-- Equity analysis: noise exposure by median household income
CREATE TABLE equity_noise AS
SELECT 
    r.tract_id,
    r.combined_noise_db,
    r.exceeds_who_threshold,
    h.median_incom,
    h.census_name
FROM residential_exposure_points AS r
JOIN hhincome_2025 AS h ON r.tract_id = h.geoid::varchar
ORDER BY combined_noise_db DESC


-- Noise exposure by income bracket
CREATE TABLE equity_income_brackets AS
SELECT 
    CASE 
        WHEN h.median_incom < 30000 THEN 'Low (<$30k)'
        WHEN h.median_incom < 60000 THEN 'Lower Middle ($30k-$60k)'
        WHEN h.median_incom < 100000 THEN 'Middle ($60k-$100k)'
        ELSE 'High (>$100k)'
    END AS income_bracket,
    ROUND(AVG(r.combined_noise_db)::numeric, 2) AS avg_noise_db,
    COUNT(*) AS tract_count,
    SUM(CASE WHEN r.exceeds_who_threshold THEN 1 ELSE 0 END) AS tracts_exceeding_who
FROM residential_exposure_points AS r
JOIN hhincome_2025 AS h ON r.tract_id = h.geoid::varchar
GROUP BY 1
ORDER BY avg_noise_db DESC;