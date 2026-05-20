--Distance Decay Function
CREATE OR REPLACE FUNCTION noise_at_point(
    receiver    GEOMETRY,
    source_geom GEOMETRY,
    base_db     FLOAT
)
RETURNS FLOAT AS $$
DECLARE
    dist_m FLOAT;
BEGIN
    dist_m := ST_Distance(
        ST_Transform(receiver, 26915),
        ST_Transform(source_geom, 26915)
    );

    dist_m := GREATEST(dist_m, 1.0);

    IF dist_m > 2000 THEN
        RETURN 0.0;
    END IF;

    RETURN base_db - (10.0 * (ln(dist_m) / ln(10.0)));
END;
$$ LANGUAGE plpgsql IMMUTABLE;