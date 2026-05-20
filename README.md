# twin-cities-noise-pollution-model
A PostGIS-based noise pollution propagation model for the Twin Cities metro area replicating European noise mapping standards for the Twin Cities.

## Overview
This project models combined transportation noise exposure from roads, rail, and airports across 2,380 schools and 817 census tracts. A custom distance decay function built in PostgreSQL calculates estimated noise levels at each receiver location, flagging sites that exceed the WHO 65 dB threshold for significant noise impact.

## Key Findings
- 71% of Twin Cities public schools exceed the WHO 65 dB noise threshold
- Highest exposed schools reach 80 dB — well above levels linked to learning impairment
- Clear environmental justice pattern — low income census tracts average 75 dB vs 64 dB for high income tracts
- 100% of the lowest income tracts exceed the WHO threshold

## Data Sources
- [Minnesota Geospatial Commons](https://gisdata.mn.gov) — roads, rail, airports, schools, county boundaries
- [US Census Bureau](https://www.census.gov) — census tract boundaries
- [American Community Survey](https://data.census.gov) — median household income (Table B19013)
- [Metropolitan Airports Commission](https://metroairports.org) — airport noise monitoring data

## Tools
- PostgreSQL / PostGIS

## Maps
- [StoryMap](#) — https://storymaps.arcgis.com/stories/c6af24e2def64997963a6bd6b967783f

## How to Reproduce
Run the SQL files in `/sql` in order:
1. `01_create_tables.sql`
2. `02_noise_function.sql`
3. `03_analysis_queries.sql`
4. `04_equity_analysis.sql`

