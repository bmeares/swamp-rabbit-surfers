# b40 BRIDGES checkpoint (2026-10-08)

Bennett's three Swamp Rabbit Trail reports from 2.19.0 on the Deck, plus an automated audit of the whole SRT. Nothing is committed.

## What was wrong

1. **Auro Bridge (Unity Park).**
   - The deck sat 0.35 m over the higher bank. Where the SRT crosses under it (14 m from its west end), the deck was only 1.5 m over the trail.
   - `_span_decks_prepare` pulled the SRT's nearest vertex onto the deck axis. That kinked the trail onto the bridge, and the ribbon was left out under the deck.
   - `ground_y` always returned the deck top inside its footprint. `recover_stuck` searches with `ground_y`, so a rider who stalled against the low slab was put on top of the deck. That was the "snap up onto the deck".
2. **"Spinks" bridge.** It is OSM's "Spinx Bridge", landmark `unity_park_bridge_west`, the trail bridge linking the west and east SRT.
   - Both deck ends were set to the higher (east) bank, 6.2 m.
   - `path_grade.fill_span_ends` then raised the ground at its west end to match. That left a 1.4 m mound (10-12 % ramps) across the west SRT junction 6 m beyond the deck end, which is what was blocking the trail.
3. **Trail sloping into the river.**
   - `path_grade.grade_trail` left everything within RIVER_HALF + 3 m (10.5 m) of a river centreline untouched. Along the Reedy (Unity: trail 9-10 m from the centreline) the trail's river-side edge kept the carved channel's bank: 2-3 m of drop within 2 m of the centreline.
   - Lines whose length profile needed no change, and lines under 30 m, never got the flat corridor across at all.

## Changes

### `tools/osm/path_grade.py` (source) and `game/data/path_grade.json` (regenerated)
- **River banks.**
  - Only the channel core (`RIVER_KEEP` = 3.5 m either side of a river centreline) and open water are off limits.
  - The trail's flat 5 m corridor and its bank are graded along rivers like anywhere else.
  - Truss-span samples and channel-core samples are "free": no pin and no terrain edit, and the bed is interpolated through. They also yield their pixels to other lines.
- **Every line gets the flat corridor across**, including links down to 4 m long; it was skipped when the profile didn't move.
- **Willard St rail-exception zone:** the natural profile stays pinned, but it is now levelled across. The Paperclip, the Falls footprint, the Springer tunnel, terrain.gd's fixed zones and road humps are unchanged.
- **Landmark decks** (`span_deck_levels`, new):
  - Each end lands on its own bank: the highest ground within 8 m outward. Tilt is capped at 5 %.
  - A trail crossing under a deck gets a bed dip of up to 0.8 m, pinned so it ramps at no more than 6.5 %. The nearer deck end comes up until there is 3.0 m from the ribbon top to the deck underside.
  - `fill_span_ends` fills each end to its own level. The span-end protect radius is now 6 m (was 9), so the Auro underpass is graded.
  - Lines along a deck are pinned at the deck top. A crossing line is never forced.
- **Result:**
  - Auro: ends at 7.744 (W) / 6.133 (E). The SRT bed under it is 3.95 (was 4.75), and the clearance check below confirms the headroom. The east side stays at bank level, so there is no hump on the eastern SRT.
  - Spinx: ends at 4.84 (W) / 6.34 (E), a 4.4 % tilt. The west junction is now 4.6 (was 5.9).
  - The file has a new key: `span_decks {id: {t: [T0, T1], cross: [...]}}`.
- **Offline cross-slope proxy** (raster, ±2 m across, every 2 m on all 80 trail lines): 4236 samples over 4 % before, 1627 after.
  - 'river' category: 1140 within 25 m of a river before, 26 after.
  - Remaining: Paperclip 356, terrain.gd zones 237, road humps 125, Falls glb 53, tunnel 19, and about 800 at junctions, connector line 79 and road crossings.

### `game/world/world_builder.gd`
I touched only these functions. None are DECKCPU's streaming/pump functions or HITCH2's.
- `_lm_xf`: the span branch.
- `span_levels` (new): reads `_pg.span_decks`, else falls back to the b39 rule.
- `_path_grade_apply`: one extra key, `span_decks`.
- `ground_y`: now a wrapper. New `near_y` parameter; with `near_y`, the nearer of the street level and the trail level under it is returned.
- `_ground_y_at` (new): the old body of `ground_y`.
- `deck_y`: new `near_y` parameter; the span branch now uses `_span_deck_top`.
- `_span_decks_prepare`: new `_span_under` list. Vertices are moved only for paths running along a deck.
- `_span_deck_top`: tilt, plus an optional lateral width.
- `span_below` (new).
- `_on_span`: optional direction, so a crossing keeps its ribbon.
- `_ribbon_emit`: the three `_on_span` calls pass the segment direction.
- `_span_footings` (new): concrete footings under the Auro's four pylon legs (`AURO_LEGS`), one drawn box with a matching `BoxShape3D` each. Called from `_landmarks`.
- Removed `Vector2(1308.6, 292.5)` from `SRT_KEEP`. That 10 x 11 m box stood on line 33's centreline (overhead + block); the aerial shows only canopy there.

### Other files
- `game/world/srt_layer.gd`: one `_on_span` call passes the direction.
- `game/main.gd`: `ground(xz, under, lift, near_y := NAN)` passes it through. `recover_stuck` passes the rider's height, so it never lands a rider on a deck overhead.
- `game/crowd/crowd.gd:561` (main OK'd this): trail and street agents pass their own previous height (NAN at spawn).

### New tools
- `tools/check_b40_srt_bridges.gd`: the audit. It rides every SRT line every 2 m and checks:
  - overhead: a collider within 0.3-3 m above the ribbon;
  - block: a 1.2 x 1.4 m box at rider height;
  - snap: `ground_y` for trail walkers and riders more than 1 m above the ribbon;
  - buried: terrain over the trail bed;
  - cross-slope over 4 %, by zone.

  It takes `--near=x,z,r` for an area. The full run takes about 12 min.
- `tools/probe_b40_bridges.gd`: heights, stacked hits and nearby footprints at points.
- `tools/render_b40_bridges.gd`: the stills.

## Verification
- Headless load of `main.tscn` after every save: no script or parse errors.
- `check_b40_srt_bridges`:
  - Unity (`--near=-1100,-700,250`): PASS. No overhead, block, snap or buried; 8 cross-slope samples, at the line 13 junction.
  - S Main (`--near=-40,-30,120`): PASS.
  - (1304, 289) after the `SRT_KEEP` fix: PASS.
  - Full SRT, before the `SRT_KEEP` fix: FAIL on the open issues below only. 19935 samples; snap 0.
- `check_b38_bridges`: PASS.
- `check_b40_srt_buildings`: PASS.
- `check_b40_srt_stream` (High, 30 m/s): PASS.
- `run_smoke.sh --only=stream,boot` (fresh XDG on data_pool): PASS. Boot 75.5 s; stream 4728 m in 30 s at 46.5 fps headless.
- Probe of the Auro crossing after the change:
  - The deck collider is 3.47 m over the ribbon top, so about 3.1 m clear under its 0.35 m slab.
  - Deck end tops are flush with the terrain.
  - The Spinx west end sits at +0.02 over the ground; the junction is level (4.58-4.92).

## Stills (Mac M1, Metal, High, 15:00; swap 255 MB of 1 GB)
- Location: `build/b40/bridges/`, as `pair_<name>.jpg` (left = before = the 2.19.0 Mac copy, right = after) plus the full-size `before_*` / `after_*`.
  - `auro_under_s`, `auro_under_n`: the SRT now runs straight under a higher deck, with a footing at the west pylon.
  - `auro_side`: the old kink onto the bridge is gone.
  - `river_edge_along`, `river_edge_across`: the trail is level, with a shoulder and a grass bank down to the water. The old tilted edge and its railing are gone.
  - `spinx_srt_n`, `spinx_side`: the Spinx junction.
- Mac copies: `~/projects/srs-b40-bridges{,-before}`. Delete them when b40 closes.
- **Art approval needed:**
  - The raised Auro: a grassy abutment slope beside the trail at the west pylon.
  - The pylon footings.
  - The river banks: the trail-side water is narrower where the bench was filled.

  None of this is behind a flag. Rolling back means restoring `/mnt/data_pool/srs-scratch/b40/bridges/path_grade.before.json`, which puts back the old flat decks and terrain. The code's fallback rule only matches the old placement with that file.

## Rebake needed
These changed: `game/data/path_grade.json` (in CACHE_DATA), `game/world/world_builder.gd`, `srt_layer.gd`, `main.gd` and `crowd.gd`. The tile-cache hash changes, so the launch caches must be rebaked.

## Open issues (found by the audit, not fixed)
- **Buried trail.** The terrain collider is 0.3-1.6 m over the trail bed `surface_y(p, under)` reports, which is a downtown-model walk collider (`gis_walk_walks_collision`) under the raster. Places:
  - line 42 at (738, 520), 16 samples;
  - line 58 at (181, 530) and (239, 399);
  - lines 50 and 53 at (314-324, 454-466).

  Riders ride on the terrain there, and the ribbon is probably drawn under it. Owner: whoever owns those dt models and their decks.
- **Hampton Station** (`hampton_station` landmark, `hall_0` collider) comes within 0.6 m of line 77's centreline at (-1271.3, -2275.7).
- **Small tile collider**: about 0.8 m tall, ~1.5 m off the centreline at (-196.8, -323.7), line 27. A prop, kerb or kiosk.
- **Paperclip** (line 34): terrain walls beside the switchbacks, cross-slopes up to 100 %. These were left as osm_to_world walled them.
- **terrain.gd runtime-graded zones**: 14-55 % cross-slope on lines 4-7 by the park42 ridge, and on line 28 under S Main / RiverPlace. These need a terrain.gd change; HITCH2 is in terrain.gd now.
- Willard St line 75 at about (-1445, -1065) still measures up to 90 % in game. It is inside terrain.gd's park42 fixed zone, so path_grade can't reach it.
- Crowd agents with no previous height (the frame they spawn) use the fallback: a deck walker exactly over the Auro crossing can dip for about 3 m.

## Invented mechanics
None. The Auro footings are an inferred real detail: the photo shows the pylons standing on riprap.
