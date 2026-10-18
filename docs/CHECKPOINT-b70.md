# b70 / 2.41.0 — West End, Camperdown and bike valet controls

Adds .408 Jackson, The Custom House / Bex Cafe, District 356, and Camperdown
Plaza details. Bike valet gets direct controller movement and a new HUD; its
volunteer wears a tee and cap instead of the barista apron. ABI remains 4;
Android version code is 61.

## West End

`assets-src/downtown/build_west_end.py --write` builds three original facade
skins over the registered City massings: `dt_m0571_p0485` (.408),
`dt_m0510_p0151` (Custom House) and `dt_m0488_p0145` (its adjoining lower wing).
Existing footprints, courtyard outline, original roofs and collision stay in
place. Facades use the existing persistent hero pipeline and masonry shader,
including the distant and detail-bubble paths. The builder changes only its
three manifest records and models. The source-only asset policy is retained.

.408 has six levels, red brick, dark corner panels, paired glazing, metal
balconies, shopfront canopies and pale coping. Custom House has brick bays,
stone bands, upper arched balcony openings, projecting sills, a covered retail
front, and the Bex name. Its lower adjoining wing uses gray wall panels.

District 356 follows Field Street from Markley toward the stadium's eastern
entrance. It has running-bond brick paving, pale bands, two gateways, planters,
catenary cables and 140 instanced warm bulbs. Paving follows the exact terrain
triangles and clears the existing asphalt and sidewalks. Its walkable visual
lift is shared with riders/NPCs and tapers into the existing street at the ends.
Street decorations add no blocking hulls or per-bulb point lights.

References (study only; no downloaded photos are packaged):

- [Landscape architect: .408 / District 356](https://seamonwhiteside.com/408-jackson/)
- [Apartment owner gallery](https://www.408jackson.com/gallery/)
- [Bex's address](https://bex.cafe/contact/)
- [Custom House identification above Bex](https://upstatebusinessjournal.com/business-news/west-end-hotel-and-residential-development-remains-a-work-in-progress/)
- [Custom House exterior photographs](https://www.palmettopark.com/greenville/the-custom-house)

## Camperdown

An authored concrete terrace fills the public space between AC Hotel, CAMP,
Deca and Falls Tower. Its height matches the existing courtyard retail bases,
with a stepped Main Street approach, raised connecting walk and Broad Street
ramp. Rendered surfaces, collision and `World.surface_y` use the same heights;
the underlying river/trail surface remains independent. Legacy mapped surfaces are
clipped out of these paving polygons, including their collider extraction.
The overlapping approach/core polygons are subtracted before triangulation
so the new terrace has one rendered surface per point. Procedural vegetation
is excluded from the public paving. Planters, collidable retaining faces and approach
railings finish the edges.

The small timber stage has two approach treads. Eight suspended fabric sails
and their mast/cable array span the courtyard. Three textile totems have
stacked patterned bobbins and needle, safety-pin and wooden-bobbin tops.
Emissive patterns change color slowly at night; fabric has restrained evening
uplighting. These are batched meshes, with no per-pattern point lights.

The mural is an original in-game interpretation of Camperdown's changing
Greenville mural wall beside the timber deck: city lettering, hills, Reedy
River and Liberty Bridge motifs. It does not package a photograph or claim to
reproduce the currently rotating mural pixel for pixel. Placement is fitted
to the small surveyed CAMP-side building. This is a modeled interpretation
from public photographs and existing footprints, not a new survey.

References and original artists/designers:

- [Plaza owner: history and gallery](https://www.camperdowngreenville.com/about/)
- [GuildWorks: fabric shade structure](https://www.guildworks.com/portfolio/camperdown)
- [The Common Thread: Yuri Tsuzuki, Vivian Beer, Deedee Morrison](https://www.yuritsuzuki.com/camperdown)
- [Deedee Morrison: textile totem forms, dimensions and lighting](https://www.deedeemorrisonsculpture.com/commonthreadgreenville)
- [Unilock: concrete plank paving and contrasting bands](https://commercial.unilock.com/projects/urban-plazas/camperdown-plaza/)
- [VisitGreenvilleSC: rotating mural wall and 2024 commission](https://www.visitgreenvillesc.com/camperdown-mural-contest-2024/)

## Bike valet

The coop/menu router clears polled gameplay actions while the valet modal is
open. It previously left the valet's `Input.get_vector` at zero for the stick.
The panel now owns raw left-stick and D-pad events through the modal's
`pad_input` contract. Movement repeats while held, uses a dead zone, cancels
automatic routes on manual input, and clears on disconnect/focus loss. B/Start are accepted directly from any
controller, independently of the gameplay seat bindings. Leaving clears the
B/Start gameplay aliases and marks the consumed pause frame before restoring
the rider, so the same press cannot trigger gear, dive or Pause.
Keyboard and touch movement remain available.

A starts/interacts, Y walks to the suggested task, B leaves. Contextual button
labels identify collect/park/return actions. The objective, carried ticket,
queues, feedback and movement prompt remain visible. A container layout fits
the Deck's Large UI without focus navigation taking over the movement stick.

The initial isolated Deck run passes stick movement with controller device 7,
A/Y/B actions and viewport containment at 1066.7 × 666.7 design pixels
(1280 × 800 display). Player save/settings JSON fingerprints are unchanged.
Screenshots and run evidence: `build/b70-review/deck-shots/` and
`build/b70-review/deck-review-driver.log`. That first visual review exposed
asphalt/grass protrusions through District 356; the final terrain-grid paving
replaces that initial approximation.

## Rebuilding and validation

Generate the three skins, import with the pinned Godot, then run:

```
godot --headless --path game -s res://../tools/bake_hero_massing_cull.gd -- --write --only=408_jackson,custom_house,custom_house_wing
godot --headless --path game -s res://../tools/bake_prepared_city.gd -- --write
python3 tools/bake_launch_cache.py --write
```

The targeted cull option preserves all unrelated hero records. Its generator
now requires the normal explicit write gate. Prepared city scenes and all
four launch-cache qualities must be rebuilt after the world/content changes.

Smoke regressions exercise the real valet modal input path after gameplay
aliases are cleared, dead zone, manual route cancellation, D-pad release and
disconnect. Geometry checks cover persistent West End skins, District 356
clearance, Camperdown features and actual downward physics rays against the
registered terrace, stage, staircase and northern ramp heights.

Final source passes **21 smoke modules in 244 seconds**, including 45 rhythm
assertions and 27 geometry assertions. Evidence:
`build/b70-review/smoke-release-final.log` and `build/smoke/20261018-134237/`.
The legacy-walk regression emits zero triangles over the authored courtyard;
actual physics rays match the terrace, stage, stairs and ramp.

Final isolated Deck captures cover the corrected courtyard in daylight and at
21:00, plus a complete controller input/layout probe. The illuminated textile
forms are visible at night; A starts, a device-7 stick moves, Y routes and
collects, and B exits. `WEST_END_REVIEW_PASS`, `VALET_CONTROLLER_PASS` and
`VALET_LAYOUT_PASS` all appear without GDScript errors. All 14 real player
JSON files retain their pre-test hashes. Evidence:
`build/b70-review/deck-campus-evidence/stdout.log` and
`build/b70-review/deck-campus-shots/`. The earlier West End review covers
.408, Bex and District 356 at near/far and day/night views.

At Ultra, 1280 × 800 / Auto resolution, the final Camperdown captures report
27–32 FPS. These are sampled view counters from the official Godot runtime
with an external review driver, not a sustained native gameplay benchmark.

All four final launch-cache tiers rebuild and compact successfully: Basic
18.44, Low 20.50, High 25.25 and Ultra 25.07 MiB before shared compaction;
52,503,725 compressed bytes afterward. All 51 bootstrap source fingerprints
match. The six new prepared scenes leave all older scene records and unrelated
hero cull records unchanged. Evidence: `build/b70-review/cache-bake-publish.log`.

Linux, macOS universal, Windows and signed Android exports pass their asset,
resource-pack, signature/alignment and archive checks. The Linux executable
smoke check also passes. Android version is 2.41.0 (61). Evidence:
`build/b70-review/build-release-publish.log` and `build/b70-qa/`.

The final exit regression covers nonzero-device Start, release of pending
gear/dive/pause actions, restoration of the rider and a closed Pause menu.
All 45 rhythm assertions pass after this fix. The panel accepts raw Back/Start independently of gameplay seat bindings,
as it accepts A/Y. The fixture cleans up a failed modal before subsequent
modules, so one input failure cannot pause unrelated tests.

Small launchers pass, including the macOS release-engine check. The Android
launcher is 31,589,450 bytes and Linux bootstrap pack is 4,524,488 bytes.
All final SHA256SUMS entries pass. Evidence:
`build/b70-review/launchers-publish.log` and
`build/b70-review/checksums-final.log`.

Published **2.41.0** on the signed ABI-4 stable channel on 2026-10-18 at
<https://bmeares.com/greenville/>. Each native content platform has patches from
all seven compatible releases. The patch from 2.40.0 is 43,193,459 bytes on
desktop and 49,499,720 bytes on Android. Legacy ABI-2/ABI-3 content remains on
its compatible version with current installer links. Evidence:
`build/b70-review/publish-final.log`.

HTTPS verification passes every published content pack, compatible delta patch
and all four installers, including signatures, byte counts and SHA-256 hashes.
Landing-page links/icon and legacy channels also pass. Evidence:
`build/b70-review/public-verification-final.log`.

The Deck has the signed 2.41.0 installer and verified active content. Steam is
back in Gaming Mode; shortcut 3952275896, artwork and controller identity are
preserved. All 14 player save/settings JSON files match the hashes from before
the review, installation and final native smoke check. Evidence:
`build/b70-review/deck-install-final.log` and
`build/b70-review/player-preservation-final.log`.

The actual installed executable passes isolated native startup:
`NATIVE_LAUNCH_SMOKE okay=true`, 41,393 ms, exit 0, no GDScript errors.
Known engine exit resource-leak diagnostics remain. Player JSON fingerprints
are unchanged afterward. Evidence:
`build/b70-review/deck-installed-smoke-final.log`.
