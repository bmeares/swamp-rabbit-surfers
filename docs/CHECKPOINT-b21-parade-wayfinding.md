# 2.5.0 / b21 — Christmas parade, wayfinding and mobile story polish

Native content release for the existing ABI-2 (2.4) launcher. The native engine, bootstrap loader, public key and initial project/input/autoload contract are unchanged. Versions: 2.5.0, Android versionCode 14. No save slot or quest ID was renamed. Preserve the substantial pre-existing uncommitted work; no commit was requested.

## Story and UI

- Lore cards and their interaction prompts now yield during Story guidance / active quests, including the separate Vardry McBee and Liberty Bridge overlay. The mobile compass yields while the mission panel is visible.
- Mission navigation, travel/delivery status, flying altitude/speed, hammock messages, landing feedback and wildlife help use feet/miles/mph. World coordinates, physics and authored distance objectives remain in metres internally.
- The shared civic question panel uses almost the full phone width, wraps both questions and buttons, bounds its height to the viewport, supports finger drag/inertia with the existing touch-scroll component, follows controller focus, and keeps Close outside the scrolling area. Tour and daycare choices fit in the portrait visual check.
- Riding-helmet products attach the actual colored helmet mesh, hide the duplicate rider LOD, and use a closer preview camera. All three helmet colors are checked against the selected catalogue value.
- Shannon: fair skin, blonde bob, short/heavy build, hot-pink suit. Steve: fair skin, long white hair, tall/slim. Knox: older fair-skinned man, white hair, navy suit. Tina: fair skin, brown bob, navy suit. Mary: fair skin, brown bob, tall/slim, BWG cycling kit and badge. Explicit colors and proportions apply to both NPC LODs. Business suits contain fixed atlas swatches, so a scoped shader option recolors the jacket/trousers as well as the shirt.
- Short skippable camera sequences accompany story acceptances, civic choices and chapter rewards; conversation cameras and the concert remain. The director defers while another modal owns input, locks movement, raycasts camera positions, and restores the previous camera/parked state. Continue and controller Back can skip.

## Alta Vista and street guidance

Tina's first daycare is now a fictional daycare at an existing modeled Victorian house in Alta Vista, world XZ `(694.1, 729.6)`. `daycare_mchan` remains the internal save key. The second downtown daycare remains. A physics check verifies support and a clear standing capsule at the new entrance; `houses.log` records the nearby modeled houses considered.

`tools/build_story_routes.py` compiles the connected central-city road/trail network from `world.json`: 30,147 points / 31,035 edges. It connects shared survey vertices, not arbitrary planar crossings, and excludes freeway/trunk classes. Loading/building the AStar graph happens on a worker. Moving players recalculate at most once per second after moving eight metres; changed destinations recalculate immediately. Guidance points to the next road segment, displays upcoming street changes and route distance, and draws a cyan route with arrowheads on the map. The gold destination beacon remains for the final approach.

Coverage is the connected network within 4,000 world metres of downtown, not an online turn-by-turn/navigation service. Roads are treated as bidirectional walking/cycling guidance; this is not lane-aware traffic navigation. Distant/unconnected endpoints explicitly fall back to beacon guidance. No speculative connections across rivers, underpasses or buildings are added. The graph contains trails only where they share network vertices.

## Mary's Christmas trick parade

Accepting Mary's mission opens a bike/skates choice and transitions to a bounded, stylized Main Street Christmas rehearsal. It includes 72 spectators, waving audience members, Santa on the BWG float, snowy storefronts, string lights, falling snow, Parade Roll music and the existing crowd-stadium cheering bed. Windows are batched, snow uses small billboard particles, and most crowd skeletons hold a static pose. The large outdoor world/NPC/community/wildlife/crowd systems are hidden and suspended during the rehearsal.

Eighteen upcoming cues move toward a gold timing ring. Bike riders do wheelies; skaters alternate twirls and backward skating. Ten correct cues pass. Cues score once; wrong tricks do not score. Keyboard: Space for wheelie/twirl, K for backwards. Controller: A / X. Touch: labeled buttons without keyboard glyphs. The compact track leaves the procession visible. Failed rehearsals offer retry, and leaving restores the outdoor world without progress.

Passing unlocks **Actions → Tricks** around Greenville. Wheelies require a bike/e-bike/cargo bike; twirls and backwards require skates. Tricks animate the rider/vehicle visual without altering collision geometry; world movement continues. Completed saves also have these abilities and can replay the rehearsal from Actions → Tricks. Replay does not repeatedly pay chapter rewards.

The quest retains four step indexes. Old service steps 0–2 now all enter the parade; success advances to the existing step 3, talking to Mary. The player transform/mode/physics state and frozen-time setting are saved/restored. Save serialization continues to record the real outdoor position while a temporary scene is active. A discovered one-frame exit race (queued stage moving the restored player) is fixed by disabling stage processing before deletion.

## Evidence and release boundaries

Evidence is in `build/b21-qa/`:

- `polish-final.log`: helmet visibility/colors, both NPC LOD styles/proportions, feet/miles, lore suppression, connected routes, cinematic skip/natural completion and input/camera restoration, Alta Vista physics support/clearance — PASS.
- `parade-final.log`: mobile viewport bounds/wrapping/touch drag/reachable Close; crowd and scene isolation; cue deduplication/wrong input; passing/failing/cancellation; persistent trick unlock and actual visual rotation; old quest indexes; replay for completed saves; repeated-scene orphan count does not increase — PASS.
- `regression-b20.log`: all 19 store previews, duplicate ownership charge, conversation cameras, dense 382-note concert, natural song-end pass/fail and restoration — PASS.
- `content.log`: content validation — ALL OK. `web-story.log`: 84/84 browser story checks. The browser data adapter retains its older civic-question parade; the native scene is not implemented or deployed on the browser site in this release.
- `updater.log`: signed download, cancellation, boot override, failed-boot recovery, signature/ABI/hash rejection, ZIP content and nonblocking server timeout — PASS.
- PNGs: `helmet-store-deck`, `daycare-portrait`, `parade-portrait`, `parade-deck`, `story-npcs`. These use software OpenGL and Basic quality, not physical phone/Deck performance acceptance.
- `cache-rekey.log`: all eight geometry cache files rekeyed for 2.5.0 with unchanged bytes and verified geometry inputs. No terrain rebuild or geometry cache invalidation was needed.

Linux is exercised here; Android and macOS hardware testing remains pending. The software OpenGL world renderer still logs the previously documented 4,096 instance-uniform limit. Headless teardown also reports existing world/streaming RID/orphan cleanup warnings; the repeated parade test checks that rehearsals do not grow detached nodes. These are not claims of clean hardware rendering or a new terrain quality pass.

Next polish priorities: physical phone/Deck playthroughs through each chapter, authored character gestures/facial reactions instead of generic staging, and a route-by-route accessibility audit around bridge approaches and doorstep final legs. The new parade street is a stylized performance set, not a survey reconstruction of every Main Street facade.

### Publication and subsequent release

2.5.0 was published to the signed stable feed. All six public installer/content URLs returned HTTP 200 with matching lengths (`public-downloads.json`). An actual old 2.4 Linux launcher downloaded the public 439,093,752-byte pack, restarted into the 2.5.0 title and cleared its trial marker (`public-launcher.json`, `public-restart-title.png`). See [the b22 follow-up](CHECKPOINT-b22-patches-rhythm.md) for patch support, deeper rhythm mechanics, responsive cutscene footer and subsequent wayfinding/geometry work.
