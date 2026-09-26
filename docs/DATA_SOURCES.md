# Data sources

Everything in `data/geo/` and `data/elevation/` comes from the Bike Walk Greenville prod database
(`sql:bwg`, PostGIS; trail counters from `sql:sra`), read in a `READ ONLY` session, clipped to the world bounds 34.78..34.98 N,
-82.50..-82.30 W, written as WGS84 GeoJSON. Rows counted 2026-09-24.

## Regenerate

```sh
python3 tools/bwg/export_layers.py          # all layers (~1 min); or name layers: ... parks neighborhoods
python3 tools/bwg/export_elevation.py       # heightmap + srt_profile + frame.json (~85 s, ~3.4 GB RAM)
python3 tools/bwg/export_canopy.py          # NLCD 2021 tree canopy + land cover from MRLC's WCS (~5 s, 3 MB, no key)
tools/bwg/check.sh                          # offline asserts; prints ALL OK
```

A harmless meerschaum `flet` traceback prints on stderr first. Needs numpy, scipy, shapely, pyproj, Pillow.
`neighborhoods_manual.geojson` is hand-drawn data, not generated: edit it directly.

## Layers

| Game feature | Source table(s) | File | Rows | Notes / gotchas |
|---|---|---|---|---|
| SRT time trials | `SRT.segments` (4326) | srt_segments | 14 | `owner`/`segment` split as `projects/srt.yaml`; `line` Green/Blue/Orange/Gold. **Z is all 0**, use the heightmap |
| Official SRT | `gcgis."PRISMA Health Swamp Rabbit Trail"` (6570) | srt_official | 265 | `name`, `section`, `location` |
| Trails | `city.Trails`, `city.ApprovedTrails` (3361) | trails | 598 | `source` tells them apart |
| Roads | `county.TRA_STREETCL` (6570), `city.Streets` (3361) | streets | 20,199 | `speed_mph`, `road_class`, `one_way` FT/TF/B (county), `surface`/`width_ft` (city). **No lane count anywhere.** City rows duplicate county ones: filter on `source` |
| Paths, tunnels | `MapLayers.osm_paths` (4326) | osm_paths | 27,217 | `highway`, `tunnel`, `street`, OSM `tags` |
| Shortcuts | `CUSTOM_PATHS` in bwg `plugins/map-layers.py` | custom_paths | 1 | |
| Bike lanes | `city.BicycleInfrastructure` (3361) | bike_lanes | 917 | `status`, `bike_type`; city limits only |
| Sidewalks | `county.sidewalks` (6570), `city."Sidewalks"` (3361) | sidewalks | 15,552 | overlap inside the city (not deduped) |
| Greenlink | `transit.route_shapes`, `transit.stops` (4326) | transit_routes, transit_stops | 37, 907 | official `color`; stops list `routes` |
| Bike parking | `BikeParking.parking_locations`, `.repair_stations` | bike_parking | 249 | `kind` rack/repair_station |
| Street lights | `duke.lighting` (lat/lon; raw Duke lighting-map API, bwg `plugins/duke.py`) | duke_lighting | 24,503 | **Primary.** Deduped on (pole_id, light_id) (overlapping fetch tiles stored ~5% twice). `lighting_type` (8% filled) street-light/parking-lot/residential-area/REVENUE LIGHT, `duke_owned`, `status`. **No fixture, lamp, wattage, height or mount fields exist** |
| Street lights (legacy) | `Ped.lighting` | - (removed) | - | Ped copy of duke.lighting cut to the county outline, duplicates kept. Layer and file removed; use duke_lighting |
| Parking | `county.PLN_PARKING`, `Parking.parking_facilities_greenville` | parking | 6,906 | county 880 = lot, 881 = other (undocumented); garages have `name`, `height_ft` |
| BCycle | `BCycle.stations` | bcycle_stations | 14 | locations only |
| Trail counters | `sql:sra` (Swamp Rabbit Analytics): `sites`, `satellites` (device lat/lon/heading), `satellite_site_intervals` (open interval = deployed), `classifications_hourly_deduped` | trail_counters | 7 | one point per current site at the mean of its devices; `heading` = circular mean, `headings` per counter; `install_date` = start of current deployment (2026-06-29 is the earliest record, so read it as 'on or before'); `daily_avg` = mean daily cyclists+pedestrians over the last 30 days (`days_counted`), null if none. No raw counts or device ids |
| Landmarks, businesses | `LANDMARKS`, `BIKE_BUSINESSES` in `plugins/map-layers.py` | landmarks, businesses | 1, 1 | **No landmark or restaurant table in the DB**: use OSM |
| Boundaries | `Boundaries.boundaries`, `city.CityLimits`, `city.SpecialEmphasisNeighborhoods` | boundaries | 21 | `kind` municipality/city_limits/neighborhood |
| Neighborhoods | `city.SpecialEmphasisNeighborhoods`, `county.CAD_SUBDIV` (plats dissolved per name), Travelers Rest from `Boundaries.boundaries` | neighborhoods | 1,344 | 16 neighborhood, 1,327 subdivision, 1 municipality. `iconic` = the game name when the polygon IS that place |
| Neighborhoods (manual) | hand-drawn from street bounds | neighborhoods_manual | 11 | `approx: true`, 5-8 vertices, each checked to contain its namesake street |
| Historic districts | none | - | - | **missing**: no table; Pettigru, Hampton-Pinckney, Earle St, Park Ave are manual `kind: historic_district` |
| Parks (Park Finder) | `county.POI_PARK` + `city.Parks` (all polygons) | parks | 85 | one feature per park, largest polygon; `owner` city/county/state/other, `area_ha`, `park_class` pocket <0.6 / neighborhood <4 / community <20 / regional ha, amenity booleans, `aka` = folded source names. Names are engine keys: keep stable |
| Zoning | `county.ZON_ZONING`, `city.Zoning` | zoning | 10,129 | `zoning`, `source` |
| Buildings | `county.PLN_BUILD_P`, named `city.BuildingFootprints` | buildings | 102,137 | `height_ft`, `base_elev_ft`, `top_elev_ft`. **55.3 MB**. Parcels skipped (owner names) |
| Water | `county.PLN_HYDRO_L`, `county.PLN_HYDRO_P` | water | 10,909 | `kind` line/area, `name` |
| Airport, rail | `county.TRA_AIRPORT`, `county.TRA_RAILROAD` | airport, railroads | 2, 726 | |
| Trees, canopy | **not in the DB**: USFS NLCD Tree Canopy Cover 2021 (v2021-4, CONUS, 30 m, percent) from MRLC's public WCS | nlcd_tcc_2021.tif (+ nlcd_2021.json) | 939x1065 px | `tools/bwg/export_canopy.py`. Public domain (U.S. Government work). WCS 2.0.1 `GetCoverage` of `mrlc_download__nlcd_tcc_conus_2021_v2021-4`, native EPSG:5070, subset snapped to the 30 m grid over the game frame's road extent (TM x -12.5..12 km, z -17.5..11 km); exact URLs in nlcd_2021.json. GeoServer omits the GeoTIFF tiepoints: the json records the grid. Mean 39.9 %, Paris Mountain 77 % |
| Land cover | NLCD 2021 Land Cover (MRLC/USGS, 30 m, classes 11..95), same WCS request pattern | nlcd_landcover_2021.tif | 939x1065 px | `mrlc_download__NLCD_2021_Land_Cover_L48`. Public domain. Classes drive the splat (developed = lawn, grass/pasture = meadow, barren = dirt) and the forest species mix (41 deciduous, 42 evergreen, 43 mixed, 90 woody wetland) |
| Woods, scrub, lawns (edges) | OpenStreetMap via Overpass: `natural=wood/scrub/heath/grassland/bare_rock/scree/wetland`, `landuse=forest/meadow/grass/farmland/orchard/cemetery/recreation_ground/village_green`, `leisure=golf_course/pitch` (ways + multipolygon relations) | tools/osm/cache/landcover_overpass.json | 3,287 elements (1,892 wood, 1,400 lawn, 211 scrub, 133 meadow polygons) | ODbL. `osm_to_world.py landcover_polys()`; bbox 34.745..35.004 N, -82.54..-82.269 W. Only a parsed JSON answer is cached (busy Overpass servers answer HTML) |
| Street / park trees | City of Greenville tree inventory, PlanIT Geo TreePlotter Community Engagement Map (https://cem.pg-cloud.com/GreenvilleSC). Config `https://cem.pg-cloud.com/customers/GreenvilleSC/tree_map_config.json` (field + code lookups), points from Mapbox vector tiles `https://cem.pg-cloud.com/customers/GreenvilleSC/trees/{z}/{x}/{y}.pbf` (layer `trees`, z15, 750 tiles over the road extent) | tree_inventory.geojson (+ tree_inventory_config.json) | 24,584 points (config: 24,598), 21,382 Alive | `tools/bwg/export_trees.py` (stdlib MVT reader, tiles cached in tools/bwg/cache/trees_z15/). Per point: common name (240 species), DBH **class** (0-3 in .. 36+ in; dbh_cm = class midpoint), land use, status (Alive / Dead / Removed / Stump / Proposed Site S-M-L). **No height, no condition, no scientific name, no tree id** in the public tiles; source_id = hash of position + codes. City limits only. **Terms: none published** (no license or terms on the page, its configs or its JS bundle, checked 2026-09-25; the page says it "provides real-time access to our city's tree data"). Used only to place trees in the game; ask the City of Greenville (Urban Forestry) before redistributing the raw file |
| Tree species map | hand-written rules in `osm_to_world.py TREE_RULES` | tree_species_map.json | 241 names | inventory common name -> form (broadleaf large, ornamental, broadleaf evergreen, conifer) -> one of the six v2 foliage tree models, + the DBH size rule. `python3 tools/osm/osm_to_world.py --trees-only` |
| Canopy (TreePlotter canopy map) | `canopy_map_config.json` layers + `.../canopy/{z}/{x}/{y}.pbf` | - (not used) | - | Urban tree canopy 2023 **aggregated to council districts / neighborhoods** (29.9..41.0 %): coarser than NLCD's 30 m cells, so canopy_8m stays NLCD + OSM |
| Canopy raster (game) | TCC + NLCD class + OSM woods, reprojected to the game frame | game/data/canopy_8m.bin/.json, world.json `canopy` | 3063x3562 px, 8 m | `osm_to_world.py canopy_raster()`: zlib uint8 [rows][cols][2] = canopy % (>= 62 inside OSM woods, >= 35 in scrub, 0 on water), NLCD class with 90 = riparian (within 40 m of the Reedy or a county stream, canopy >= 25 %). Godot `Image.FORMAT_RG8`. For the tree scatter (docs/CHECKPOINT-terrain.md) |
| Terrain | `county."TOP_CONTOUR"` (6570, 4 ft) + `county.TOP_SPOT_X` | elevation/heightmap_4m.png/.json | 4578x5549 | 26.7 MB |
| SRT elevation | srt_segments draped on the heightmap | elevation/srt_profile.json | 2,567 | `[distance_m, elevation_m]` every 10 m, Travelers Rest to Falls Park, 25.7 km |
| Game frame | - | geo/frame.json | - | TM centered on the Liberty Bridge; Godot X east, Y up, Z south, meters |

## Gotchas

- Both projected SRIDs are **feet** (3361, 6570). Feet sources get a 1 ft `ST_SimplifyPreserveTopology`.
- `tiger.*` tables exist but are empty; no census CDPs (Berea, Welcome are manual). `brokenspoke` has no polygons.
- County plat `WOODSIDE MILLS` sits 8 km from Woodside Mill, so Woodside is manual.
- Parks: a county park takes its overlapping city polygon's name only when either name's first word is
  in the other ("Greenville Zoo" stays itself inside Cleveland Park). `amenities` come from county text; no restroom data.
- Heightmap 234.09..623.01 m (mean 301.0); Liberty Bridge 275.5, Main St 295.7, Paris Mountain 623.0 at
  34.9417, -82.4113. Hilltops show flat terraces (linear between contours).
- Heightmap grid = game TM frame: pixel (col,row) center X = top_left_x_m + (col+0.5)*4,
  Z = top_left_z_m + (row+0.5)*4. Terrain3D imports the PNG16 with range min_m..max_m (`vertical_scale_m` 388.925).
- Skipped by design: crashes, walk-audit/community reports, parcels.
- NLCD rasters are 30 m and 2021: new subdivisions cleared since then still read as forest, and 30 m cells soften
  edges (OSM woods sharpen them where mapped). The Terrain3D control map, river channel and landmark pads are made from
  these by `tools/osm/osm_to_world.py` (docs/CHECKPOINT-terrain.md), not stored here.

## City of Greenville Downtown Design District model (added 2026-09-26)

| source | file | what | used as |
|---|---|---|---|
| City of Greenville, Downtown Design District (Design Review Board base models, supplied by Bennett 2026-09-25) | `~/Downloads/downtown/3d/Downtown Design District - Comprehensive Model.skp` (77 MB) and `... - Base Model.skp` (19 MB), SketchUp 2025 (25.0.660), georeferenced (UTM 17N grid, origin 34.848536716 N, -82.406601906 W, Z = elevation m) | BUILDINGS massing group (140,022 visible tris, one white material, tags ExistingBuildings / Layer0), TOPOGRAPHY SURFACE, TREES, contours, DRB grid | `game/assets/v2/downtown/` (1,695 structures, 1,635 placed), via `assets-src/downtown` (docs/CHECKPOINT-downtown.md) |

Terms: the accompanying PDFs ("Sketchup Modeling Instructions.pdf", "Revit Conversion Instructions - Standard Sites.pdf",
"2024-04-08_GVL_Downtown_Map-1.pdf") are modelling / submission instructions and a district map; none states a licence
or use restriction. The models are the city's public base files for design-review submissions ("Download the city's
pre-geolocated SKP base file"); attribute "City of Greenville, SC" and ask the city before any redistribution of the
.skp files themselves (not in the repo; only derived, restyled meshes are). Read with the SketchUp C API (SDK 2025 DLLs
redistributed by RedHaloStudio/Sketchup_Importer 0.27.0, run under Wine); the DLLs are not committed.

## Aerial imagery, interim (added 2026-09-26)

Bennett has asked the city for high-quality aerial imagery; until it arrives the satellite layer is the one the Bike
Walk Greenville app uses. `tools/bwg/export_aerial.py` (docs/CHECKPOINT-aerial.md).

| source | request | what | output |
|---|---|---|---|
| South Carolina RFA orthoimagery via Swamp Rabbit Analytics' tile cache | `https://api.swamprabbitanalytics.com/tiles/sc/{z}/{y}/{x}` (**y before x**; 256 px Web Mercator JPEG, maxzoom 20; 404 = no tile). Zoom 16 x 17741..17792, y 25956..26015 (3,120 tiles, the whole canopy_8m road extent); zoom 18 x 71050..71082, y 103953..103982 (990 tiles, the core: lat 34.835..34.865, lon -82.425..-82.385). At most 8 concurrent requests, retry with backoff | leaf-off (late-winter) colour ortho, ~0.5 m/px at z18 | `game/data/aerial_8m.png/.json` (3063 x 3562, 8 m, the canopy_8m grid), `game/data/aerial_2m_core.png/.json` (1832 x 1668, 2 m), both graded; ungraded copies `assets-src/aerial/*_raw.png` |
| USGS floor via the same cache | `https://api.swamprabbitanalytics.com/tiles/usgs/{z}/{y}/{x}` (maxzoom 16) | used only where SC has no tile | none needed on 2026-09-26 (0 gaps) |

Every tile is cached under `assets-src/aerial/tiles/{sc,usgs}/{z}/{y}/{x}.jpg` (gitignored, 104 MB, 4,110 tiles), so a
rerun makes no requests. Attribution the game must show: **"Imagery: SC RFA via Swamp Rabbit Analytics"**.
Gotchas: the flight is leaf-off (bare grey-brown woods, dormant tan lawns, blue haze), so the graded rasters paint the
canopy summer green from canopy_8m and nudge dormant grass green; the raw copies are the unpainted truth. Tall
downtown buildings lean (not a true ortho): register against low-rise streets only.
