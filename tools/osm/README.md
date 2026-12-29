# tools/osm

## Rebuilding the release map

Run from the repository root with the archived map inputs in place. The
release uses the full-scale road network with a curated building catalog.
Some older copies of that catalog still use compressed coordinates north of
the city. The alignment step recognizes complete rings in the original
`cache/overpass_v2.json` extract and puts them in the road survey's frame.
It keeps their order and tags each moved building with its OpenStreetMap way.
The visit catalog ties a saved porch to that way even when another building
now stands at the old coordinates.

For a read-only check, run
`python3 tools/osm/align_footprints.py --visits game/data/content/door_ids_272.json`.
It compares tagged rings with the survey, checks migrated visits and verifies
that the binary matches the line-oriented catalog. To migrate an older copy,
keep a backup of both `game/data/buildings.json` and `game/data/buildings.bin`,
then add `--write`. The migration uses
[Greenville County building codes](https://www.gcgis.org/website/Docs/databasedesign_dist.pdf#page=37)
and height estimates only for a unique parcel match covering at least 70% of
each outline. Explicit building types and heights take priority.

After moving lots, rebuild the surrounding layers in order.

```sh
python3 tools/bake_residential.py --write
python3 tools/build_corridor_buildings.py --write
python3 tools/build_parking.py --corridors --write
python3 tools/build_arterial_trees.py --write
python3 tools/check_residential.py
python3 tools/check_corridor_parking.py
```

After changing the accepted path grades or a crossing in `crossings/`, run
`python3 tools/osm/road_spans.py --write`. Run it again without `--write` to
check the overlay. If a road moved in plan, also run
`python3 tools/build_story_routes.py --write` so directions follow the new
approaches. In Godot, use `tools/check_city_crossings.gd` for clearance above
and below the decks, `tools/check_world.gd` for trail grades, and
`tools/check_residential.gd` for door continuity. Regenerate prepared city
data, static detail and startup caches after the source checks pass.

## Extracting a new map

v2 (default, `--scale-1to1`): 1:1 over 34.80..34.98 N, -82.50..-82.33 W in the TM frame of `data/geo/frame.json`
(pyproj), buildings everywhere + aeroway runways/aprons (KGMU 01/19; a 1525 x 30 m strip at 10 deg if OSM has none),
cache `cache/overpass_v2.json`. County layers from tools/bwg win where present: `buildings.geojson` (OSM only where no
county footprint covers the OSM centroid), `srt_official.geojson` as the trail, `duke_lighting.geojson` as lamp posts.
Also converts `data/elevation/heightmap_4m.png` to `game/data/heightmap_4m.bin` (zlib float16, meters above the
Liberty Bridge ground; Godot's PNG loader is 8-bit) and fetches `data/geo/restaurants.geojson`.

v1 (`--v1`):
`python3 tools/osm/osm_to_world.py` fetches one Overpass extract (bbox 34.83..34.98 N, -82.46..-82.38 E), caches it in `cache/overpass.json` (delete to refetch), writes `game/data/world.json`. Offline with no cache it copies `fixture_world.json`.

Compression (true z in meters, north negative, origin Liberty Bridge, X east / Z south; X is never compressed):
1. z >= -3000 (downtown, Unity Park, Fluor Field, everything south): 1:1.
2. -3000..-7700 (trail corridor downtown -> Furman): 4:1, becomes -3000..-4175.
3. -7700..-9900 (Furman hub): 1:1, becomes -4175..-6375.
4. -9900..-12400 (corridor Furman -> Travelers Rest): 4:1, becomes -6375..-7000; north of -12400 (Travelers Rest and beyond) 1:1.
5. Buildings are fetched only inside the three hub boxes (`HUBS`); landmarks use the same `project()` so they line up.
