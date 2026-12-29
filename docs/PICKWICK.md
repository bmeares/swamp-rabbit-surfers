# Pickwick Shopping Center

3219 Augusta Street, Greenville, South Carolina. The camera in the Pickwick
route looks across the lot toward the soda fountain near Mauldin Road. The
separate Augusta Street camera is about two kilometres north.

## Reference and dimensions

- [The pharmacy](https://www.thepickwick.net/) shows its own exterior, with
  white letters above a broad light canopy, red brick below the long dark
  window, and paired metal doors near the right end. [The store history](https://www.thepickwick.net/about-us)
  confirms the address and working soda fountain. The model uses the game's
  Fraunces and Source Sans type, with a small original soda display. No logo,
  photograph, or commercial artwork is included.
- Greenville County GIS [site addresses](https://www.gcgis.org/arcgis3/rest/services/GCGIA/Greenville_Base/MapServer/51)
  place 3213, 3215 and 3217 to the northwest and 3223 and 3225 to the
  southeast. The [parcel layer](https://www.gcgis.org/arcgis3/rest/services/GCGIA/Greenville_Base/MapServer/37)
  puts them on PIN 0211000600600. Its parcel address is 3223. Use 3219
  for the pharmacy tenant. [The pizza store's locator](https://littlecaesars.com/en-us/store/8880/)
  confirms 3225 beside the pharmacy. The adjacent bays are unbranded.
- County [footprints](https://www.gcgis.org/arcgis3/rest/services/GCGIA/Greenville_Base/MapServer/7)
  and [paving](https://www.gcgis.org/arcgis3/rest/services/GCGIA/Greenville_Base/MapServer/8)
  give a roughly 55.5 m row with a stepped rear and shared asphalt.
  To repeat the query, intersect each layer with the WGS84 envelope
  (-82.37996, 34.80748, -82.37914, 34.80802). Use the local game survey
  for alignment. Its southwest corner of the southeast wing is at
  (1965.2, 4187.5) in XZ, within a metre of the live footprint.
- The [city's 2024 aerial](https://citygis.greenvillesc.gov/arcgis/rest/services/CityImagery/2024_Pictometry_SP/MapServer)
  and [Augusta Road Master Plan, figure 42, PDF page 34](https://content.civicplus.com/api/assets/sc-greenville/0ac52e20-4608-433d-b60d-6cdbfb8061b9#page=34)
  show two facing rows of stalls and a canopy along the front. The game
  models just the foreground apron through to the Augusta sidewalk, leaving
  room for the existing lamps and the approach to the menu. The game door
  lies about 25.5 m from the nearest sidewalk centerline and 43 m from
  the nearest Augusta carriageway centerline. Bay widths, canopy projection,
  window dressing, rooftop equipment and parked-car selection are estimates.

## Native integration

The cached city pass registers the wall boxes, covered walk and parking
surface first. The existing survey occupancy test then skips that one
procedural shell. Live geometry uses two opaque batches and three small
labels outside the cached span. The game supplies the lettering fonts,
street material, pavement clipping, car placement checks and parking
colliders. No imported model, raster or extra data bake is needed.

The existing restaurant service point at (1972.65, 4198.46) stays on the
walk next to the paired door. The shop serves outdoors like the original
restaurant. This site had no walk-in lobby, housing door or named NPC
assignment. No road centerline, existing sidewalk, quest or schedule changes.

Run the native check with Godot from an imported project.

```bash
unset TMUX TMUX_PANE
GODOT="$PWD/build/reedy/engine/godot" bash tools/run_check.sh --timeout=420 check_pickwick -- --build-cache
```

The check moves the native collision camera to the site, compares the
door with the streamed wall and queries the restaurant index at the
board and threshold. It samples the shared 35 cm radius rider capsule
across the forecourt and along the covered walk, with ground rays and
parked vehicles enabled.
