# b66 — Ground loading, Swamp Rabbit Legs, and cottage views

Version 2.38.0, Android 58, native ABI 4, Godot 4.8 beta 1.

The installed Pop!_OS 2.37.0 content pack matched the public signed release's
SHA-256 exactly. Falls Park's gray void was a code defect: its replacement gorge
ground was treated as optional scenery, and its origin lay outside the small
fast-travel landing circle even when the destination was inside its footprint.
The mandatory landing wait now includes replacement ground by footprint overlap.
The cold distant-start fixture reaches Falls with visible ground and collision.

Main Street has persistent asphalt coverage while detailed tiles build. Ground
meshes emit and upload before furniture and trees; street coverage hands off when
these uploads finish. Downtown detail receives work every frame, urgent tiles
have a bounded 4 ms shared allowance, and High/Ultra also use building stand-ins
while tiles build. These changes address missing surfaces and delayed buildings;
they do not promise interruption-free traversal on every machine.

Festival population waits for the finished terrain instead of baking heights on
the title/loading screen. Bridge tents and crowds therefore use the street deck.
Distant festival walkers resume from their frozen positions instead of jumping
to positions derived from elapsed calendar time.

Ground emission also reuses surface samples within each synchronous emission
slice, clearing the memo before returning or yielding. Twelve real-terrain
sidewalk strips fall from 507.8 to 371.6 ms in the comparison fixture, with
37,890 → 7,984 terrain samples and identical 9,004 triangles/UV/color/index arrays.
A separate fresh-ground check prevents retaining samples across frames. This
addresses the slow settlement exposed by the first streaming stress runs; the
20-second settlement bound and terrain-clearance tolerances stay unchanged.
The next stress run exposed two legacy 2 ms tile-pump limits inside the shared
4 ms urgent allowance. Both now allow tile work to use the remaining allowance;
maintenance and tile producers still share the same per-frame cap. A focused
production-loop probe verifies urgent, normal, nearly-spent and loading budgets.

Two generic footprints lay fully inside Furman Lake because that lake is supplied
by interact/lakes.json rather than the OSM world water array. The generator now
checks both sources and rejects ordinary footprints entirely inside open water,
more than five meters from shore. Shoreline lots, water structures and authored
landmarks remain. Exactly two records are removed (9,302 → 9,300), including
from the packed building data. The surgical cleanup is idempotent and preserves
world.json and its nine curated church-bell points byte for byte.

The map accepts controller input on touchscreen devices and owns raw joystick
state independently of co-op’s deliberate release of gameplay actions in menus.
The first full gate exposed this second conflict in the live game. Actual left/right
joystick input events pan the map with touch mode enabled; touch input switches
hints back. This reproduces the Steam Deck input conflict without claiming a new
physical Steam Deck hardware run.

Low pavement now fits the complete crossed terrain cells rather than four probes
that could miss an interior ridge. Authored zero-height plazas clear terrain by
4 cm, with their collision and furniture moved together. Hampton Station's flat
pad includes boundary cells so their interpolated grass cannot pierce the floor.
The shared framed-art backing is behind its mat: the Falls Park print previously
had differently colored surfaces at exactly Z=.008. All framed-art recipes pass
the generated-mesh overlap check.

Road paint integrates both double-yellow stripes over a pixel. Night-window
filtering integrates each pane and its stable lit state together. An isolated M1
Metal shader fixture compares each image to a four-times-resolution reference:
road linear-color RMS .0086615 → .0064739; windows .0070278 → .0061475. This
measures image fidelity, not end-to-end world flicker or a frame-rate gain.

Swamp Rabbit Legs add 5% sprint speed per pair, to 50%. Cruising speed stays the
same and Party mode keeps its equal equipment rules. Four mission gifts, three
world pickups, and three shop purchases provide ten pairs. Mission cutscenes
teach Ears, Tails, and Legs. Steve's early mission asks for a paid power-up
purchase after the song; free gifts do not satisfy it, while existing paid
purchases and older saves at the final conversation retain progress.

Reedy Rides opens Gear first, Vehicles second, with Legs first in Gear. Its pause
shortcut is prominent and usable during ordinary mission travel. Co-op saves
Tails/Legs and retains a returning guest's stronger collection. Focused Legs,
Tails, shop/mission, and co-op checks pass using isolated userdata.

Cottage windows sample one shared view of the real neighborhood, with camera
position and direction mapped back to the cottage lot. The outdoor world stays
processing-disabled; the cottage exterior stays hidden. The view caps width at
960 pixels and updates at most 30 times a second, on camera/framing/time changes.
Terrain3D follows that outdoor camera and restores its prior camera on exit.
Room and product inspection support mouse orbit, wheel zoom, middle/Shift drag
pan, reset, and touch pinch/pan. A short click still places furniture; a drag does
not. The focused inspection check and 32-check cottage module pass.

Flight Reserve has four paid, sequential tiers. Existing purchases remain tier
one: powered climb lasts 9.6 seconds and its existing level-flight benefit stays.
New tiers reduce upward-thrust burn, giving 12.5 / 15.6 / 20.8 seconds of powered
climb; level-flight consumption stays at tier one's rate. The actual purchase
path rejects skipped tiers, insufficient funds, and duplicates. Flight tests
measure consumption while gaining elevation and while cruising, verify Party
rules, and reload purchases from isolated saves.

Music=0 directly pauses regional score/story/brush voices and prevents regional
starts and crossfades. Restoring volume selects the current area's score, without
reviving canceled story tracks or applying the slider gain twice. Twelve actual
museum/church/trail regional transitions pass. The original reported bus-state
leak could not be reproduced; this voice-level guard prevents the reported area
score restart independently of that bus state. Separately, synthesized concert
vocals had incorrectly fallen back to SFX; both concert voices now route Music.

First person accepts unbuttoned mouse motion and captures the hidden pointer for
continuous turning. Gameplay hides the cursor; maps, pause menus, shops and the
design editor release it. Touch-emulated pointer motion is ignored, and third
person retains right-drag orbit. The focused real-input fixture passes.

The beta's standalone check-only autoload compilation issue is already tracked
upstream (#78587 / #111515, proposed fix #110295). A separate five-line reduction
reproduces the dangling-function shutdown diagnostic when a lambda compiles
before the failing autoload access in the same function. Normal scene execution
exits cleanly. An attachable reproduction and issue draft are under
build/b66-review/gdscript-repro; nothing was posted upstream. No gameplay crash
or new beta-only regression is established by this diagnostic.

First person retains the full body and vehicle. Only its owning camera excludes
face/hair/headwear; six local owners use distinct layers 14–19, leaving the photo
mode layer 20 untouched. Split views restore other owners' head bits, and remote
riders keep ordinary layers. Third person restores original masks. The camera
uses a smoothed eye point from the animated head, including the skating crouch.
Both body builds pass actual downward handlebar/feet projection checks, visibility
and restoration checks, and remote/split-owner isolation.

Skating crowd members use the player's procedural skating library on both rider
detail levels. Their boots follow the animated feet with the player's fitting
transform immediately after skeleton updates, including after pooled visuals
are reused. Standing skaters use the same crouched stance as the player.

The final full release gate passes all 21 modules in 250 seconds, including
separate-process save reload (build/smoke/20261017-223803). Its 4.7 km / 30 second
streaming stress ends with all nearby tiles loaded after 10.4 seconds, within
the unchanged 20-second settlement bound. Previous runs stopped at 80% after
20 seconds. The test never puts the rider below the sampled ground.

Native M1 Metal inspection passes the real-world arrival/input/shop/festival/
Hampton checks. Screenshots confirm the lake's two generic buildings are absent
while its Bell Tower remains. The cottage review confirms five live window panes,
the actual neighboring houses, editor orbit/zoom/pan, product rotation, reset and
outside-world restoration. Native first-person captures show handlebars and feet.
These probes run inside a copied release app with isolated, restored userdata.
All 29 native body checks and 14 native skater checks pass. The initial native
skater probe crash was a fixture reading intentionally excluded legacy LOD1;
it now checks all available legacy rigs and requires both current-kit LODs.
The actual shipped kit passes three pooling cycles with fitted boots. No game
source or payload was changed to resolve that fixture assumption.

All four platform exports pass their required-resource checks. Android signing,
asset checks and pack loading pass; Windows pack loading instantiates 242 scene
roots successfully. macOS verifies the official arm64/x86_64 release engine and
sealed Terrain3D layout; Linux passes the exported startup check. Small launchers
build successfully (Android 31,589,450 bytes; Linux bootstrap 4,524,488 bytes).
The installed b65 Linux launcher mounts signed 2.38 content and completes the
native launch smoke in 45.3 seconds. All 901 recorded game-source hashes remain
unchanged through export.

The export preflight caught a stale prepared-city source fingerprint after the
scheduler change. Rebuilding its 22 prepared scenes produced identical output
hashes; only the WorldBuilder input fingerprint changed. Launch caches were then
rebuilt from that final manifest. The launch-cache baker now checks prepared-city
freshness before spending time on its four tiers, preventing this ordering error.

One M1 Metal release-engine comparison at Low / native 1280×800 / cap 120 reports
normal riding 100.4 FPS / p99 15.58 ms (b65: 109.7 / 14.20), and fast riding 107.4 /
16.39 (b65: 111.8 / 15.85). Neither moving phase has a frame over 33.3 ms; fast-route
maximum falls 74.10→29.61 ms, normal maximum 25.27→24.46 ms. Average FPS is 4–8%
lower; this is a mixed result, not a blanket throughput improvement. The same
route, frame timing fixture and release engine are used. The timing pack has the
final game code/assets; its prepared-city input fingerprint predates the export
preflight refresh, whose 22 generated outputs are byte-identical. Loading and
screenshot readbacks are outside measured phases. Results are single runs and
do not establish hitch-free traversal everywhere. The Pop!_OS user's game was
active, so no competing RTX 5060 benchmark was started. All Mac userdata restored
and the hardware lock released after the complete timing report was saved.

Published source commit `7418552` as version **2.38.0** on `stable-abi4.json`.
Public HTTPS verification passes signatures and exact sizes/SHA-256 for all
19 files: four installers, three content packs and 12 patches. The landing page
has the current version, notes, installer links and icon. The updater test
reconstructs all 12 published patches from 2.34.0–2.37.0 exactly; older ABI
channels retain their versions and point to the new installers.

From 2.37.0, desktop patches are 42,356,209 bytes against 458,444,696-byte full
packs; Android's patch is 48,644,525 against 277,128,516 bytes. Public content
SHA-256 values:

- android: `1e18fcfecef7843d809a7d4a43aca66faac3906315356d156d60ae67f1c220a4`
- linux: `b49b0d937d0d82b3440f5528c45acf05a4644652c303436d62cd63f8ab4cd6cf`
- macos: `b49b0d937d0d82b3440f5528c45acf05a4644652c303436d62cd63f8ab4cd6cf`

Public verification logs are under `build/b66-review/{public-verify,patches-verify}.log`.
The source and publication record are committed and pushed to `origin/main`.
