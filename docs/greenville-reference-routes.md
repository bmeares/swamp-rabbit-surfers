# Greenville rider reference pass

Run from the repository root. The [route tool](../tools/refs/city_routes.py) needs only Python 3, the [view catalog](../tools/refs/city_routes.json) and tracked Godot data. It runs offline. Each view pairs a fixed game camera with a link and a short visual check. Open references in their original publication.

```bash
python3 tools/refs/city_routes.py --check
python3 tools/refs/city_routes.py --quick --list
```

## Finding a reference without a personal photo

Run `python3 tools/refs/field_guide.py` with NumPy, Shapely 2 and pyproj installed.
Open `build/greenville-reference-study/reference-finder.html` locally. It uses
street and trail lines from the game and includes parcel-scale building outlines
if the county extract exists. The guide works without that extract. External
images load only when you follow a link.

1. Search for a street or landmark. Choose one of the blue camera markers or place
   a new camera where a rider would stand and aim it across the street.
2. Read the dated reference for the feature you want to check. Try the county
   aerials for the roof and setback, then Street View or Mapillary for the
   entrance, pavement and trees. Check the direction and capture date. A
   redevelopment plan may show an idea that was never built.
3. If you have a local photo library, the guide can also copy a location search
   for a box extending roughly 50 m around the camera. Keep any private results
   outside the game, source tree and comparison directories.
4. Compare a game view with the source. Start with the road width, building line
   and silhouette. Then check doors, signs, paint and seasonal foliage. Record
   the source link and any inferred detail. Build original geometry and materials.

The aerial year selector keeps the same 240 m square centered halfway between the
camera and its target. Open two years in separate tabs to see what changed. The
[city's 2026 aerial](https://citygis.greenvillesc.gov/arcgis/rest/services/CityImagery/2026_Pictometry_SP/MapServer)
covers the central area. Outside it, including Travelers Rest, the guide starts
with 2024. [Greenville County's imagery archive](https://www.gcgis.org/arcgisim/rest/services/Imagery)
supplies the earlier views back to 1997. Aerials show roof lines and lot layouts.
Use the [county oblique viewer](https://www.gcgis.org/Apps/ObliqueViewer/Help.aspx)
to check the walls and the number of floors from different directions.

For example, use `one_cover` for the full span of the ONE City Plaza canopy
and `one_rill` for its water feature and paving. The street grid and storefronts
help align pictures taken from different sides of the square.

Near Poinsett Plaza, compare `poinsett` and `porcellino` to see how far the
boar sits back from the sidewalk. Look toward the granite marker in `spring`
to place the basin and the arch. At Camperdown, use `camp_steps` to find the
entrance from Main Street, then turn toward the sails in `camp_sails`. In
Unity Park the `rusty` view checks which side of the statue faces the water.

In Travelers Rest, compare the long roof in the `sunrift` aerial with the
gable in the shop photo linked from `sunrift_corner`. At `tr_brewhouse`,
`tr_post_office` and `tr_pink_mamas`, open the photo links under the aerial.
Use the windows and canopies to work out which end of a long building faces
Main Street. At Furman, `duke_library` and `vaughn` show the same plaza from
different distances.

Farther out, start with an intersection like `haywood` or `verdae`. Match the
median and the number of approaches before checking the overhead wires and
signs. In the mill villages, try `woodside` and `monaghan` for roof heights,
setbacks and spacing. One photo of a porch can guide a neighborhood model
without implying that every house on the block has the same porch.

On Wade Hampton Boulevard, `wade_coffee` and `clock_drive` face two roadside
buildings. Check the storefront relative to the sign and curb. Try `stone_exit`
to see how the two carriageways of I-385 pass over Laurens Road at East Stone.
The city's aerial shows the road alignment. The [federal bridge inventory](https://www.fhwa.dot.gov/bridge/nbi/2024/delimited/SC24.txt)
lists the span lengths and clearance under South Carolina structure 3877.
The in-game deck elevation and supports are fitted to the game's terrain.

For a crossing, look at both levels. `townes` follows the street below Academy.
`duncan`, `cedar` and `mcdaniel` follow the trail under three different roads.
At Woodland Way, follow the bridge from `woodland_bank` to `woodland_river`
and check where the abutments meet each bank. At Haywood Mall, follow
`mall_stop`, `mall_walk` and `mall_entry` from the bus shelter across the
parking lanes. At Greenville Memorial, use `memorial` for the skyline and
`memorial_entry` for the drop-off lanes and doors.

On the trail, start with `cafe_lawn` and trace the curved walk from the
Coffee Bar out to the bend. In `linky_garden` and `linky_greenway`, find the
brick landing where two paths meet the greenway. Follow the upper trail
to `river_fork` and compare it with the riverbank in `river_low`. At Cleveland
Park, use `cleveland_twins` and `cleveland_bank` to separate the two Reedy
crossings. Look downstream in `creek_mouth` for the smaller tributary.

On the Green Line, compare `laurens_top` and `haywood_srt` with
`woodruff_over`. The first two crossings use steel trusses. The old railway
crossing at Woodruff uses deep green plate girders. Check the road widths
and the underside of each deck in `haywood_under` and `woodruff_under`.
Farther south, follow `verdae_bridge` and `verdae_top` over Verdae Boulevard,
`laurel_creek_srt` across Laurel Creek, `i85_laurel_srt` beneath I-85, and
`millennium_srt` past `cu_icar_campus` to Millennium Boulevard.

Across the wider city, compare `gather_gvl`, `sc_childrens_theatre`, and
`shoeless_joe_museum` in the West End against the 2026 city aerials; check
`westfield_bridge`, `west_blue_ridge_bridge`, and `sulphur_springs_bridge` for
clear Reedy River channels beneath the road spans; and inspect the parks and
campus landmarks at `mcpherson_park`, `legacy_park`, `trailblazer_park`,
`furman_place_of_peace`, `furman_rose_garden`, `conestee_preserve`,
`paris_mountain_bathhouse`, `paris_mountain_dam`, `kroc_park_srt_fields`,
`kroc_tennis_center`, and `gateway_park_tr`.

## Matching a photo you already have

1. Open **Compare a local photo** and choose a JPEG, PNG or WebP file under
   **Reference photo**. Image files stay in this tab. The guide can read
   [GPS fields](https://exiftool.org/TagNames/GPS.html) from a JPEG.
2. If **Place camera at photo** appears, choose it to position the camera.
   The guide uses the image direction only if it is tagged as true north.
   Check the bearing against a street or building corner. If the location
   is missing, place the camera on the map and aim it at a second point.
3. Some JPEGs record the [35 mm equivalent focal length](https://www.cipa.jp/std/documents/e/DCG-X001-2018_E.pdf#page=16).
   If the guide offers an angle, select it after setting the camera position.
   The estimate accounts for the photo's proportions and how it fits the 3:2
   game capture. If you change **Fill the frame**, apply the updated angle.
   A crop or a phone's digital zoom can make the estimate inaccurate.
4. Under **Match this view in Godot**, open **Adjust the camera**. Set the eye
   and aim heights above their respective ground levels. Adjust the vertical
   [field of view](https://docs.godotengine.org/en/stable/classes/class_camera3d.html)
   until the near and far corners line up. Use **Apply to a custom camera**,
   then open **Set up a new view** and use **Copy capture command**. **Copy camera**
   copies just the pose.
5. Run it from the repository root. Pick the resulting PNG under **Game
   capture** and slide the divider across the two images. Check the horizon
   and roofline before using the match to estimate widths or setbacks.
   **Fill the frame** can crop the edges when aspect ratios differ.

The local files are held in memory until cleared or the tab closes. The
camera command and external map links include the chosen coordinates.
Avoid sharing them for private locations.

## Capturing matched views

On a graphical desktop with the game assets available, use the 16-view sample
for a quick check. The scratch profile keeps the run away from real saves.
Choose a new output directory for each version.

```bash
out="$PWD/build/city-qa/after"
mkdir -p "$out"
python3 tools/refs/city_routes.py --quick --list > "$out/review.md"
looks=$(python3 tools/refs/city_routes.py --quick) && (
    export XDG_DATA_HOME="$out/data" XDG_CONFIG_HOME="$out/config" XDG_CACHE_HOME="$out/cache"
    SRS_SEASON_DATE=2026-07-14@14 godot --path game --windowed --resolution 1080x720 -s ../tools/render_stills.gd -- \
        --quality=High --output-size=1080x720 --only=none --out="$out" \
        --today=2026-07-14 --wait-for-city --city-radius=520 --clear-foreground --look="$looks"
)
```

Remove `--quick` from both calls for the full set, or replace it with IDs
such as `pendleton east_eighth center earle laurens` or `one_cover poinsett porcellino camp_steps camp_sails`. The harness writes
`look_<id>.png` in clear summer weather at 14:00. It waits for local streets and
buildings to finish loading. Set both dates so the game calendar and real-date holiday decorations agree. Keep renderer, quality, resolution and aspect
ratio fixed between runs.

`--clear-foreground` hides trail collectibles and people within three metres
of the lens for the captured frame. Omit it to include everything a rider
would see. The camera and street geometry stay the same in either mode.

After capturing both builds, create the draggable comparison with the command below.
Keep both folders next to the guide. It uses relative paths to the game images.

```bash
python3 tools/refs/field_guide.py --before build/city-qa/before \
    --after build/city-qa/after --out build/city-qa/reference-finder.html
```

By default the guide links to files relative to its location. Add `--embed`
to include the game captures in a single larger HTML file that works offline
even after you move it. The builder reads only the named game captures in
those two directories. Keep your reference photos separate.

## Reading a pair

- Both triples are Godot `[x, y, z]` in metres. X runs east and Z south from the Liberty Bridge origin. Y is height above local ground at each endpoint. FOV is in degrees. The cameras are chosen for a rider's view and do not reconstruct the photographer's exact position.
- `site` targets a named feature or address in the game index. `junction` and `street` identify the intersection or corridor shown. `context` is broader visual evidence. In particular, the City View homes do not identify East 8th, and the north trail photos do not establish exact trail markers. `historical` and `map` support only the stated historical or layout checks. The Rebecca Street approach still needs current street photography.
- A suffix such as `survey:132` is a one-based PDF page, including covers. Use the PDF viewer's page counter if the link opens at the cover. Plan dates are publication years. Image dates are given only when known. Use existing conditions and the indicated panel, leaving proposed streetscapes out of the comparison.
- Validation checks all IDs, camera bounds, distances to named road or trail segments, indexed targets and quick coverage. Eyes must be within 8 m of a street centerline (including sidewalks) or 2 m of the trail. Targets must be within 1 m of their named index point or within 20 m of the corridor. Close views marked `detail` require a site reference and may aim between 2 and 10 m away. These checks cannot establish visibility, current building appearance or link availability.
