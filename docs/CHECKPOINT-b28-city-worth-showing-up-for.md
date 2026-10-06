# A City Worth Showing Up For · 2.9.0 (b28)

Published 2026-10-03 at https://bmeares.com/greenville/update/. Linux, Android and
macOS installers and content patches are live. Android version code 21; native
updater ABI 2 unchanged.

## Playable additions

Three optional neighborhood chapters open after Mike. Existing saves keep their
numeric quest steps and finale eligibility. Completed older stories surface the
new chapters through World Missions and guidance.

- Make Greenville Cleanville: twelve visible litter pickups at three Unity Park
  stops; saved cleanup progress, a carried sack, pickup feedback and a return to
  June. Earn 450 Rabbit Bucks and the Trail Flask energy recovery upgrade.
- Reedy Relay: six directed Unity Park east-bank handoffs, a forgiving
  four-minute Bronze goal, optional medals, personal bests and free retries.
  Earn 500 Rabbit Bucks and BWG Smooth-Roll Bearings. Completed practice updates
  records without replaying story rewards.
- Step Up to the Plate: ten-pitch batting practice at Fluor Field, four contacts
  to pass, visible pitch approach, timing zone, early/late feedback and hit flight.
  Keyboard, gamepad and touch controls; saved rounds, free retries and personal
  bests. Earn 500 Rabbit Bucks and the Blue Ridge helmet.

The conversations connect the neighborhood projects to the community opening.
Old concert and parade task descriptions now match the actual scoring rules.
New contacts and activities are fictional, inspired by the real Greenville
settings. Details: [neighborhood implementation](CHECKPOINT-b28-neighborhood-stories.md)
and [creative design](DESIGN-b28-city-worth-showing-up-for.md).

## Quality fixes

- Falls Park's bank strips left four outer corners uncovered next to coarse
  Terrain3D hole cells. Added visible fitted bank surfaces with matching collision.
  The confirmed failing location now supports the player.
- Fluor Field's overlapping turf geometry was rebuilt; final visual verification
  is recorded with the batting evidence.
- Long conversations now have bounded touch scrolling, a persistent Leave
  control, overflow hints and reliable controller focus. Mobile and short
  landscape layouts use the established warm cream/gold styling.
- Blocked bike wheels stop rotating. Ending an activity restores the prior ride,
  movement lock and animation state.
- Ambient event cards are suppressed during missions and scripted scenes.

The broad geometry scan was rerun and representative residuals were checked
against visible triangles and actual player contact. It found the repaired Falls
hole and several false positives caused by overlapping levels. It does **not**
certify every city surface or every building's architectural fidelity; see
[B28 geometry evidence and limitations](B28-POLISH-GEOMETRY.md).

All four launch-cache tiers were rebuilt after the geometry change and compacted
to 56,979,110 bytes. The earlier version-only rekey was superseded by this rebuild.

## Release verification

The frozen input set contains 6,660 source and asset files. Final mission
validation passed 52 neighborhood checks, 115 batting checks, 113 legacy mission
checks, 22 guidance checks, 24 layout rules and 33 gear/photo regressions. Both
desktop and forced-touch polish suites pass. All platform exports, required assets, Android signing, pack loading, small
launcher conversion and source-integrity checks passed. The signed public
manifest and all twelve download URLs verified. The existing 2.8.0 Linux launcher
downloaded its public patch and restarted healthy into 2.9.0 with its selected
save byte-for-byte unchanged. The public Android patch reconstructed to the
signed target hash. Evidence: `build/b28-qa/verification.json`,
`native-patch-upgrade.json`, public logs and restart screenshots.

APK: 31,655,402 bytes. From 2.8.0, desktop patch: 47,554,019 bytes (45.4 MiB)
instead of 439,629,764 bytes full content; Android patch: 53,674,847 bytes instead
of 261,914,598 bytes. Geometry cache and stadium asset changes make this patch
larger than the previous script-only update. Physical Android/macOS/Steam Deck testing remains unavailable; native
Linux rendering and forced-touch layouts do not substitute for device testing.

## Fluor Field batting and surface evidence

Batting synchronously reuses the authored Fluor Field stadium model in a temporary
practice view, suspending the outdoor scene. The player stays at the exterior
approach; no teleport through stands or inaccessible field spawn is needed.
Cancel, completion, stale-session cleanup and scene teardown restore the original
camera, visibility, physics state, movement lock and frozen-clock state. A
lightweight batter raises the bat to each pitch's height, grips it with connected
hands and arms, and follows through; the incoming ball, gold timing ring and
progress-bar contact band stay visible in landscape and portrait. The first three
pitches are slow. Ten pitches with four contacts pass; skill medals and personal
bests are optional. Closing during a contacted pitch saves the next pitch, so a
reload preserves the contact without repeating it. Practice never repeats money
or story advancement.

The stadium's original field had a broad ground polygon under turf tiles only
1 mm higher, plus closely spaced decorative surfaces. The source generator now
clips one turf layer to the exact field footprint at Y=0 and separates the main
dirt, diamond and chalk layers. The support collider remains exactly Y=0. A
second rendered issue survived the geometry repair: shallow-distance sampling of
high-frequency turf UVs selected coarse shared-atlas mipmaps, bleeding other
material cells into a dark jagged outfield band. Full-LOD and flat-material
comparison renders isolated this material issue. Constant center swatches on the
field's turf/dirt/diamond surfaces preserve broad mowing stripes and prevent the
atlas bleed without changing texture filtering elsewhere. The rebuilt shared
asset fixes ordinary world Fluor Field views as well as the batting scene; the
activity has no duplicate procedural field.

Final shared GLB: **13,184,152 bytes**, **144,857 visual triangles**, **4,136
collision triangles**; SHA-256
`73b9d43ac244bf5307b78546bb4a3ae1f3806322dc696207772632e7914e239e`.
The existing four PNG maps are unchanged. The generator, source blend, asset
manifest and v2 GLB were updated; frozen v1 assets and native ABI 2 inputs were
preserved. Godot imported the regenerated GLB before final rendering.

`tools/check_b28_batting.gd` passes **115 assertions** on the rendered actual host,
including real keyboard/gamepad/screen-touch hits, one-contact-per-swing, visible
followthrough/flight, UI bounds and touch targets, four-contact completion, failed
round/retry, disk mid-flight resume, persistent personal best, exact-once story
advancement, completed practice without payout, and restoration of player/camera/
clock. `tools/check_b28_fluor_surface.py` passes **six serialized-asset checks**:
flat support, clipped single-layer turf, no broad overlapping underlay, one-time
footprint coverage, no 1 mm turf layer, and zero-derivative turf UV swatches.
The independent asset validator passes GLB geometry, index, UV, dependency and
material checks. Final 1280×720 and 720×1280 batting screenshots, runtime and
import logs, surface diagnostics and asset validation live in
`build/b28-batting-qa/`. Root accepted the final clean field and portrait view.
Known renderer/resource teardown warnings occur after assertion completion;
there are no remaining gameplay script errors or failed assertions in this run.

Cleanup removed the previous local b27 release, temporary exports/staging, native
patch fixture and isolated test data after verification. Current release, QA
evidence, hosted patch bases and actual user saves were retained. Exact accounting
is in `build/b28-qa/cleanup.json`.
