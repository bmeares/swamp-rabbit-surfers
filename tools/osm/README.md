# tools/osm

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
