# Checkpoint b36 UNITY SIGN (2026-10-05)

Bennett: "Also model 'UNITY' sign in Unity Park." The reference is `docs/refs/unity_sign_ref.jpg`. It is reference only and never shipped.

## Where it is (corrected location)
- **The brief's lat/lon is wrong.** 34.8532, -82.414303 is world (-1204.7, -859.8), which is on the roof of the building complex on Welborn St, not a lawn. Bennett's Immich record for the same photo (PXL_20220928_133924134, 13:39:24 UTC) has GPS **34.85046, -82.40985**, which is world **(-797.5, -555.3)**: the S Hudson St sidewalk at Unity Park's east corner.
- **The sign shows in the SC RFA ortho at z20.** It is a coloured row (red Y at the north end, then blue, light blue and yellow, with green U at the south end) and a white pad strip on its east side. It runs from the U at world (-824.8, -557.1) to the Y at (-821.0, -567.3), about 10.8 m between the letter centres.
- **Placement:** row centre `(-822.9, -562.2)`, row axis U→Y `(0.351, -0.936)` (NNW), letters facing ESE toward Hudson St. The camera is 26 m from the sign, and the morning sun is on the faces, as in the photo. The curving park path (OSM cycleway) is 9–12 m behind the row and the Hudson St sidewalk is about 25 m in front. The sign sits on the open lawn, not on the path.
- Projection: the project TM frame (`tools/osm/osm_to_world.py project()`: tmerc lat_0 34.84545, lon_0 -82.40113, z = −northing).
- Bennett's other photos confirm the look: Immich 2023-01-29 (winter, same spot) and 2022-05-26 (night). The night photo shows the uplit base on the pad.

## Files (all new, plus one line in main)
- `game/world/unity_sign.gd`: node "UnitySign", group "unity_sign". It is built procedurally, once, within 350 m and hidden beyond 650 m.
  - **Letters:** five block capitals, 2.6 m tall, in a row about 11.4 m long. Widths and gaps are measured off the photo. Colours: U green, N light blue, I yellow, T blue, Y red. Each letter is a 0.34 m deep box-section outline (flat-shaded, 0.13 m face) around an inset lattice panel at mid-depth.
  - **Lattice:** drawn by a shader on the letter's inner polygon (alpha scissor, two-sided, no texture). It is a diagonal trellis with four quatrefoil piercings per cell. Past roughly 60 m it resolves to a solid, slightly darker panel, so it does not shimmer.
  - **Pad:** a concrete slab 0.35 m behind the letters and 1.6 m in front. It has a skirt down to the lowest ground corner (the site is flat: every sample is 6.13 m).
  - **Signs:** two dark-green "PLEASE DO NOT CLIMB" panels on stakes at the ends, with Label3D text visible within 45 m.
  - **Night:** a small fixture on the pad in front of each letter, plus shader emission that falls off with height (an uplight wash). There is one unshadowed OmniLight (range 7.5) whose energy follows `env.sun_elevation()`.
  - **Collision:** each letter as convex prisms (`decompose_polygon_in_convex`) plus a box for the pad.
  - **Cost:** 2 draw calls for the letters (frame + lattice, vertex-coloured, one shader), plus the pad, the fixtures and two small signs.
  - **API:** `photo_spot()` returns `{id, name, pos, look, radius}`. `static site()`. `static keep_ring()` returns the world xz ring for scatter keep-outs.
- `game/main.gd`: one additive line after the TD Stage spawn: `_add_optional("res://world/unity_sign.gd")`.
- `assets-src/unity_sign/check_render_unity_sign.gd` has two modes:
  - `--probe` (headless Linux): checks the ground, nearby trees and collider overlaps.
  - `--render --out=` (Mac): takes the stills.

## Verification
- `--check-only` is clean on unity_sign.gd. main.gd reports only the usual autoload identifier (PerfTelemetry).
- Headless probe: `built=true`, pad top 6.25 over flat ground at 6.13, **no overlapping colliders**, **no tree in the footprint**. Nearest trees: a young willow oak about 5 m past the Y end (local x 10.9), and one 11 m in front. Result: `probe OK`.
- **Mac stills** (Metal, 1600x1200, fall), in `build/b36-unity-sign/v3/` (v1/v2 are earlier passes):
  - 01: morning (09:39 EDT) from the reference camera position.
  - 02: morning, near (the closest match to the photo's look).
  - 03: lattice close-up.
  - 04: overview showing the path behind and the Hudson St sidewalk.
  - 05: night from the reference position.
  - 06: night close (uplights and glow).
- v1 → v3 tuning: vertex colours converted sRGB→linear (v1 was pastel); flat normals (v1 looked like inflated tubes); night emission and omni light reduced.
- The Mac lock was taken and released. User data was isolated by `tools/mac_isolated_run.sh` and restored. The Mac copy is `~/projects/srs-b36-unity`. No Godot processes were left running.

## Hooks for FIXES (world_builder keep-out + launch-cache rebake)
- **Scatter clutters the lawn.** The procedural scatter puts trees, a large shrub and grass tufts on the lawn between the sign and Hudson St. In still 01, a tree trunk stands at the photo's camera spot and a shrub sits right in front of the letters. In reality this lawn is open.
- **Request:** add the sign's keep ring to the landmark keep-outs (`lm_keep`), so trees, groundcover and props stay off it. Then include it in the final launch-cache rebake.
  ```gdscript
  var us = load("res://world/unity_sign.gd")
  if us: lm_keep.append(us.keep_ring())   # pad + the open lawn east to the Hudson St sidewalk
  ```
  The ring is about (-828.8,-555.1), (-822.6,-571.4), (-800.2,-563.0), (-806.3,-546.7): the row ±3 m along it, and from 3 m behind to 21 m in front.
- No roads, lamps or buildings needed clearing.

## Hooks for DISTRICT (SOCIAL photo requests in content)
- Suggest a photo request: **"UNITY sign"**, "Snap the colourful UNITY letters at Unity Park". The location is `get_tree().get_first_node_in_group("unity_sign").photo_spot()`: pos/look/radius 14 m, or the fixed xz (-822.9, -562.2), radius 14. The lawn in front, toward Hudson St, is the natural photo spot, and it is especially pretty at night when the letters are uplit.

## Open issues
- The reference-angle stills (01/05) are blocked by scatter until FIXES applies the keep ring. Still 02 shows the sign as it should read.
- The lattice is a stylised trellis-and-quatrefoil, not the exact fretwork in the photo.
- At night the letters read bright overall: the ambient light plus the omni light. This could be toned down further if Bennett wants it subtler.

## Night illumination (Bennett: "Illuminate the UNITY sign at night"): PAUSED 2026-10-05, code done, stills not taken
- **Done in `game/world/unity_sign.gd`; `--check-only` is clean on it and on the render tool.**
  - The shader now reads `global uniform float night`, the same env.gd value the street lamps and windows use. It fades in at dusk and out at dawn with no per-frame code. The fixtures and the one existing unshadowed omni light follow `env.night` too.
  - Each letter glows in its own colour:
    - an LED-strip glow on the box section's inner walls that bleeds onto the face ring toward the inner edge (frame UV.x: 0 outer, 1 inner);
    - a softly backlit lattice (0.32);
    - the base uplight wash (0.55, falling off with height).
  - Nothing animates, so there is no flicker. No new lights.
- **Not verified:** the Mac night render (v4) was killed for the pause before it produced any stills. The Mac lock was released and app_userdata was restored by `mac_isolated_run.sh` (status 143, original=1). No Godot processes of mine are left, local or Mac.
- **Next steps:**
  1. Take the Mac lock. Rsync `game/world/unity_sign.gd` and `assets-src/unity_sign/` to `mac:projects/srs-b36-unity/`.
  2. Rerun the `--render` wrapper command (see "Verification") into `build/b36-unity-sign/v4/`. New shots: 05a dusk, 05 night ref angle, 06 night close, 07 about 60 m from Hudson St, 08 about 60 m across the lawn, 09 night lattice close-up.
  3. Tune the shader constants against the stills: inviting, no bloom blow-out. If it's too hot, lower `1.15` (edge) and `0.32` (lattice) in `SHADER`.
  4. Update this section with the results.

## Wrap-up (2026-10-05 evening, W-STILLS)
- **Night glow tuned and shot.** v4 (first pass) read slightly pastel and hot on the light-blue N and the red Y. In `unity_sign.gd` `SHADER` I lowered the edge strip `1.15 -> 0.92`, the lattice backlight `0.32 -> 0.27` and the base wash `0.55 -> 0.45`, re-shot as v5. Each letter now reads in its own saturated colour, with no bloom blow-out. The pad fixtures are still bright white lamps, which is fine.
- **Best stills (`build/b36-unity-sign/v5/`):** `06_unity_sign_night_close.png` (hero), `09_unity_sign_night_lattice_close.png`, `05a_unity_sign_dusk_ref_angle.png`, `07_unity_sign_night_60m_hudson.png` (reads clearly at about 60 m). v4 is in `v4/` for comparison.
- **Still open (FIXES):** the scatter keep-ring hook is not applied. A tree trunk and a shrub still block the reference angle (05, 05a, 08). The sign is legible at about 60 m but is partly hidden by trees in 08.
