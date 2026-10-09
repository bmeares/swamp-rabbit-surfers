# Church Street viaduct and Fall for Greenville — 2026-10-08

The final native review accepts the Church Street crest, lane paint, continuous white sidewalks and streetlight clearance, plus persistent festival attendance across near, far, reverse and return camera views. The final images are in `build/downtown-polish-20261008/native-final/`; the earlier `native/` images are intermediate results and retain visible defects.

## References

- The existing DJI contact sheet `.claude/mailbox/game-v3-build/evidence/refs-video/sheets/dji/98ff9e9f78.jpg` (`parks/Cancer Survivors Park/2025-10-23/DJI_0006 Church St.MP4`) shows the elevated four-lane street, pale sidewalk and downtown viaduct alignment. It was inspected as reference; protected original video was not decoded again.
- [SCDOT Church Street Bridge project FAQ](https://churchstbridgerehab.net/faq.aspx) describes the rehabilitated deck, lighting and wider nine-foot sidewalk. The game's clear walk width is 2.75 m. The two wide game sidewalks follow the user's request; these are authored dimensions, not a claim that both real sidewalks are identical.
- [SCDOT project update, April 2025](https://churchstbridgerehab.com/pdf/Greenville_Church_St_Bridge_PIM_Handout_Update_Apr2025_UPDATE.pdf) identifies the wider sidewalk, railings and bridge lighting.
- [Official Fall for Greenville experience page](https://www.fallforgreenville.net/experience) links the festival vendor/stage map. Existing game definitions already supplied food trucks and three concert stages; Fall for Greenville's harvest-themed seasonal decorations conflicted with this food/music identity.
- `docs/REVIEW-downtown-geometry-20261002.md` supplied the prior district geometry review and reference/evidence conventions.

## Changes and diagnosis

The retained OSM Church Street deck is approximately 407.2 m long. Its baked profile previously interpolated directly between the two street elevations. The authored profile preserves both endpoints and their tangents, adding a smooth six-metre crest over the full span. Carriageway width is 17 m, with 2.75 m clear white walks plus outside parapets. Pier tops are recomputed from the same profile.

Native longitudinal inspection exposed repeated dark transverse sidewalk bands. Bridge boxes had reversed front-face winding, and their concrete corners shared smooth normals. The box helper now emits Godot's clockwise outward faces with flat normals. Walk strips share exact profile endpoints instead of overlapping tilted boxes, removing exposed internal/end-cap artifacts. The regression checks upward top normals and exact endpoint heights.

The bridge's negative ribbon code previously selected the deck profile but also suppressed road paint. Church Street now uses code `-2`: the builder retains its profile flag, while the road shader draws two lanes in each direction, double yellow centre lines, dashed white dividers and white edges. Viaduct photo grain is reduced to 18% to keep cracks from dominating the broad deck.

Terrain-mounted streetlights are rejected where their pole/arm footprint intersects an overhead slab. Crosswalk paint uses a six-centimetre separation from the underlying road and intersection patches; final native views show asphalt and clear white crossing paint following the user's Main Street surface request.

Festival crowds now retain an explicit AABB covering the whole route and shader displacement margin. This addresses a rendering/culling risk when walker transforms move or freeze. Nearby cast replacements only hide a batched original when replacement geometry exists. The tests and sampled native camera changes do not establish that every possible historical disappearance had the same cause.

Fall for Greenville's seasonal harvest display, corn stalks, pumpkins and mums are removed. Food tent roofs/valances are white. Existing food trucks and three concert stages remain. The independent pumpkin-season event retains its own decorations.

## Validation and evidence

`tools/check_church_festival.gd` passes **25 checks**, recorded in `build/downtown-polish-20261008/church-festival-check.log`. It checks both road joins, the continuous crest, four-lane/sidewalk widths, maximum grade (approximately 7.3%), all 15 pier tops, streetlight exclusion, correct bridge front faces/flat normals, exact walk endpoints, festival prop definitions and empty harvest decorations. A synthetic street route exercises walker transforms at 0, 4, 120 and 300 seconds with cameras near both route ends and beyond the freeze distance; all agents remain inside the declared crowd bounds.

`tools/render_church_festival.gd` produced seven inspected native views:

- `church_side.png` and `church_longitudinal.png`: continuous crest, white walks/parapets, matching supports and visible four-lane paint; earlier sidewalk stripes are absent.
- `crosswalk.png`: asphalt and crossing paint remain visually separate.
- `festival_near.png` and `festival_far.png`: white vendor tents, food trucks, persistent attendance and active closure without parked cars in the vendor rows.
- `festival_turn.png` and `festival_return.png`: attendance persists after looking down the route from the reverse side and returning to the original view; walking transforms advance rather than disappearing.

The successful final log is `build/downtown-polish-20261008/church-festival-render-final.log`. It has no script/shader errors and records all seven views. Neutral lighting, a 1280×800 viewport and Godot's Compatibility renderer through GLES 3.2/llvmpipe were used on an isolated X server. A secondary shader swatch, `build/downtown-polish-20261008/church-lane-paint.png`, confirms the four-lane paint and reduced asphalt grain independently of skyline occlusion.

Reproduce the native review with an available real X display:

```sh
DISPLAY=:97 LIBGL_ALWAYS_SOFTWARE=1 XDG_DATA_HOME=/tmp/srs-church-render \
  godot --path game --rendering-method gl_compatibility --resolution 1280x800 \
  -s ../tools/render_church_festival.gd
```

The minimal review host disables gameplay autoload processing, uses the actual world ground query, activates the real festival closure and explicitly updates the real event crowd. These captures are native render/placement evidence, not a full gameplay session or hardware performance result. The final process exits successfully; an existing abrupt-review teardown warning reports retained ObjectDB instances. Steam Deck/mobile runtime performance remains outside this evidence.

## Isolated streaming follow-up

The earlier full suite (`build/smoke/20261008-210442/main.log`) completed the 4,728 m route without below-ground samples but reached only 75% ring completion after its 20-second settling limit. The unchanged isolated command, `tools/smoke/run_smoke.sh --only=stream --no-reload`, passed all three streaming checks: 4,728 m in 30 seconds, 1,289 frames (43.0 fps headless), no below-ground samples, and 100% ring completion after 19.1 seconds of settling. Its process exited successfully; evidence is in `build/smoke/20261008-212541/main.log` and `summary.txt`.

The 0.9-second remaining margin is small. No other Godot process was running during the isolated route and settling interval. Late settling still recorded tile pump work of roughly 26–32 ms and walk collider flush work of roughly 26–31 ms. Neither log records queue lengths or the active tile, so those counts cannot be reconstructed from logged metrics. Ring completion counts completed tiles and excludes an active tile; it does not measure GLB completion. The isolated pass demonstrates eventual progress but does not establish why the earlier full suite missed its deadline: prior module state, queued work and resource contention remain possible. No source changes, timeout increases or threshold reductions were made. A final full suite without concurrent native rendering or baking remains the release check.

## Focused HUD capacity review

`tools/render_hud_capacity.gd` calls the actual production `_draw_hops` and `_draw_gauges` methods without constructing a world or running HUD initialization. `build/downtown-polish-20261008/hud-capacity.png` shows hop capacities 1, 3, 8 and 15 at full, partly spent and fully spent states (capacity 1 has no intermediate integer state), plus tail capacities 1, 3, 4 and 11 at full, partially spent upper layer and near empty. The single-hop ribbon renders a circular backdrop even though its straight sections have duplicate vertices. The native Compatibility run reports no triangulation, script or drawing errors and exits successfully; log: `build/downtown-polish-20261008/hud-capacity.log`. Spent ears and heads have a continuous uniform-alpha silhouette without overlapping darker regions. Tail overlays expose the earlier layer as the top ring empties, while all capacities stay within three radii. No production HUD changes were made. This verifies software GLES rendering, not every rendering backend.
