# b35 INTEGRATION checkpoint

Owner: the integration agent. It ran alone after STORY, UI, WORLD and EXPLORE.
- Nothing is committed.
- project.godot, export_presets.cfg and the launch caches were not touched.
- No new cache rebake is needed. WORLD's rebake request for parked cars still stands (see CHECKPOINT-b35-world.md).

## What changed

### 1. Actions → "Wave hello" uses the baked wave
- `game/content/actions.gd`, `make_clip`: when the rider has a `wave` clip, the action sets `hold_clip = "wave"` and
  returns early.
  - This is WORLD's one-line fix.
  - The old procedural swing of both arms is no longer used for the wave. It made the arm look detached.
  - The other actions (dance, stretch, and so on) are unchanged.
- Mac stills: `build/b35-integration/01_wave_hello_a.png` and `01_wave_hello_b.png`. They show a one-arm wave with the
  arm attached.

### 2. Knox's crew scenes and the finale: nobody overlaps
Cause, seen in `knox_pre_06`:
- The resident Knox stood at his own spot, which was inside the arc of stand-ins.
- He was also playing the `wave` clip that residents play within 6 m of the player. That was the arm sticking out of
  Mary's head.
- In the Welcome home scene, the arc could also land on S Main St's asphalt.

Fix: `game/content/cutscenes.gd`.
- `_cast` splits into two cases:
  - Small scenes (4 or fewer actors) use the old code.
  - `_cast_crew` handles more than 4 actors.
- In `_cast_crew`, every crew member is a stand-in, with the giver in the middle.
- Slots are 1.6 m apart on a 4.2 m arc.
- The arc faces the most open direction. It tries the rider's heading first, then turns 45° at a time.
- Each slot passes `_slot_ok`:
  - The ground is within 1.2 m of the rider's height.
  - It is off every carriageway (`in_carriageway`, with a 0.6 m margin).
  - A 0.35 m capsule placed there touches nothing, so there is no car, wall, bench or lamp post in the way.
- If a slot fails, nearby radii and angles are tried, with a 1.25 m gap kept from everyone already placed.
- Residents with the crew's ids, and any other resident within about 8 m, are hidden for the scene. `_close()` shows
  them again.
- Finale splash pad: each kid now runs on its own ring, `r = 1.4 + 0.7·i`. Before, kids shared rings and ran in
  opposite directions straight through each other.

Verified:
- `check_b35_story` asserts every pair is at least 1.2 m apart, no resident still shows, and nobody stands in a
  street. This holds for the pre scene (now also played headless) and the post scene: 7 actors, closest pair 1.60 m.
- It also checks that the hidden residents come back afterwards.
- Mac stills cover every line of both scenes and every finale shot:
  - `build/b35-integration/story/knox_pre_00..11.png`
  - `build/b35-integration/story/knox_post_00..06.png`
  - `build/b35-integration/story/finale_01..11_*.png`
  - Contact sheets: `build/b35-integration/sheet_knox_pre.jpg`, `sheet_knox_post.jpg` and `sheet_finale.jpg`
  - The post scene now stands on a lawn, not in the street.

### 3. Ears in Reedy Rides; the Collection's Secrets tab
- `game/ui/ride_store.gd`:
  - The Gear tab now starts with a "Swamp Rabbit ear" item (when the `rabbit_ears` node exists).
  - Its price is `next_price()`, so 300, then 600, then 900. It shows how many ears you have and states the rule.
  - Buy calls `get_tree().call_group("rabbit_ears", "buy")`. These are the same three ears as the Ear Keeper's Cart,
    so buying in either place counts against both.
  - It shows "Sold out" after the third.
  - The preview is the gold ear mesh.
- `game/ui/collection_screen.gd`: a new **Secrets** tab, which you can reach with LB/RB, tap or the D-pad. It shows:
  - an ears row (`3 / 14 · 4 hops in a row`, with a progress bar and the rule);
  - the 6 story ears and the 3 shop ears;
  - every cache, stash and hidden ear from `secrets.collection()`. These stay "???" until revealed. Each row shows what
    is needed to reach it (for example "5 midair hops" or "Jetpack"), its value, and the neighbourhood's
    `found / total` from `neighborhood_progress()`;
  - an Explorer's log row from `secrets.extras()`: overlooks, golden rabbit streak, race wins and best time, and the
    Mice prize.
- The summary line adds `ears N / 14 · secrets f / t`.
- Mac stills: `build/b35-integration/03_store_ear.png` and `03_collection_secrets.png`.

### 4. The overlook prompt takes priority over lore
- `game/events/lore.gd`: a new `explore_busy()` check. While the `secrets` node has a prompt (an overlook, the cart or
  the race) or a view pan is running, the lore prompt clears and F does nothing in lore.
- Verified headless at the Liberty Bridge overlook:
  - With EXPLORE disabled, the bridge offers "A Bridge Held From One Side".
  - With it enabled, the lore prompt is empty.
  - F starts the pan and does not open the card.
  - There is no lore prompt during the pan.

### 5. The Falls Tower: one collider and a real roof
Findings from `tools/probe_b35_tower.gd`:
- The tower is drawn by the downtown near tile.
- `_dt_add` did call `create_trimesh_collision()`, but the collider was a child of the LOD0 mesh. On desktop the
  detail bubble frees that mesh, so the collider went with it, and the only collider was EXPLORE's runtime copy.
- Where the LOD0 mesh is kept, the two colliders would have doubled up.

Fix:
- `game/world/world_builder.gd`, `_dt_add` (tower only):
  - The trimesh StaticBody moves onto the instance root, keeping its transform. It is named `falls_tower_collision` and
    put in the group of the same name, so it survives the detail-bubble free on every renderer.
  - The roof dressing is added after the LOD meshes.
- `game/explore/secrets.gd`, `_tower`: EXPLORE's runtime collider is now only a fallback, used when no
  `falls_tower_collision` node exists. Verified: exactly 1 tower collider, and EXPLORE's copy is absent.
- New `game/world/falls_tower_roof.gd`, built in the glb's own frame from its three roof quads:
  - top 73.76 m, middle step 56.0 m, podium 19.5 m;
  - a grey membrane laid in panels;
  - a 1.05 m parapet with a coping;
  - a stair penthouse with a door and landing;
  - an elevator overrun with an antenna and a red aviation beacon;
  - three HVAC units with fans, a duct run on legs, a louvred cooling tower and exhaust stacks;
  - a paver path to a timber roof terrace around the cache and overlook spot: planters with shrubs, two small trees and
    two benches facing the view;
  - membranes, parapets and a few units on the lower steps.
- Cost: one vertex-coloured mesh (3654 triangles, one draw call), one tiny emissive bead and 32 box colliders.
- The cache spot is still open roof (a ray hits at 76.68). The cache is still collected by standing on it, and the
  overlook still offers its view.
- Mac stills: `build/b35-integration/05_falls_tower_roof_terrace.png`, `05_falls_tower_roof_from_above.png` and
  `05_falls_tower_roof_penthouse.png`.

### 6. The race rabbit: two ears, sitting on the ground, and a hop
`game/explore/race.gd`:
- The ears are splayed in a V, with pink inner ears. This also applies to the golden rabbit of the day, which shares
  `rabbit_parts`.
- The race rabbit casts real shadows, and also has a soft radial blob shadow that shrinks as it rises. The blob works
  without shadow maps on mobile and web.
- Each frame, one ray down puts it on the real trail surface.
- The hop has a squash at take-off and landing, a stretch in the air, and the nose pitches up and then down.
- Headless: the lowest point between hops is 0.000 m above the surface, and the hop peaks at 0.34–0.45 m.
- Mac stills: `build/b35-integration/06_race_rabbit_side.png`, `06_race_rabbit_front.png` and
  `06_race_rabbit_hop_0..2.png`.

### 7. Ear wording states the real rule
- Mike's post-scene line now reads: "Each ear gives you one more hop in midair: press Jump again while you're in the
  air. Find them all and you can chain up to 15 hops."
- Steve's line: "Every Swamp Rabbit ear adds one more midair hop, up to 15."
- These are in both `cutscenes.json` copies, which are still byte-identical, and in `tools/content/patch_b35_story.py`
  so a re-run keeps them.
- The victory card chip reads "Swamp Rabbit ear · +1 midair hop" (`content.gd`).
- The store and Collection text say the same thing.

### 8. World Missions stay gated behind Knox
- This was left as STORY built it: `is_gig` is true for everything outside the chain.
- `check_b35_story` still asserts that World Missions are locked before Knox.
- `check_activities` now finishes the story first, because First Wheels is a gig now.

## Checks

| check | result |
|---|---|
| new `tools/check_b35_integration.gd` (items 1, 3, 4, 5, 6; `-- --render --out=` for stills) | 30 / 0, Linux and Mac |
| `check_b35_story` (adds a crew-spacing check for pre and post, and residents restored) | 73 / 0 headless; 72 / 0 with `--render` on the Mac |
| `check_b35_explore` | 57 / 0 |
| `check_b35_ui` | 0 failures |
| `check_b24_guidance` | rewritten for the peek card (see below) |

Fixes to the UI check:
- `check_b35_ui` failed once EXPLORE's real `secrets` node was live, because its stub lost the group lookup.
- The stub now takes the group while it runs.

Retired and updated checks:
- `tools/check_b22_gameplay.gd` is deleted. It was untracked and a strict subset of check_b24_guidance.
- `check_b24_guidance.gd` now asserts:
  - the card peeks in and then fades out;
  - `peek()` brings it back;
  - a changed objective peeks the card;
  - a text refresh does not;
  - a pickup peeks it once;
  - a modal hides the card and the arrows.

`tools/check_all.sh`: run in full. The run continued past failures so every step reported (a scratch copy without
`exit 1`). It is very stale against the uncommitted work since b2x.

The suite has its usual side effects. They are in the working tree, and the release agent should know about them:
- the osm step rewrites `game/data/*.json`;
- `tools/texture_imports.py` rewrote 258 `.import` files after WORLD's glb re-exports.

What I fixed:
- **presets**: FILTER is the shipped native filter. The Web preset is skipped as a non-native target. `explore/` and
  `.gdshaderinc` are included. Now **PASS**.
- **env**: the 12 GB Ultra gate was lifted in env.gd before b35, so the check now asserts that tiers are honoured.
  Now **PASS**.
- **rider**: the wardrobe count is now 17 glb clips, including b35's `wave`. Before, it counted the runtime `motion/`
  and `water/` libraries too. Now **PASS**.
- **crowd**: the ControllerUI error is fixed. The stub has `menus`, `lifestyle`, `map`, `travel`, `menu` and `shop`,
  and StubContent has `log_panel`.
  - The run is now error-free, but **shops** still fails.
  - Cause: agents more than 100 m away no longer step (`NPC_RENDER_RADIUS`, added before b35), so people in distant
    shops never come out.
- **activities**:
  - The check now hides the title screen. The title owned F through ControllerUI, so June's dialogue never opened.
  - It finishes the story before the First Wheels gig.
  - dialogue, quest, parks and photo now pass.
- **map**: the check now hides the title. **travel** and **bands** still fail. The tap point near KGMU falls outside
  `FOCUS`, so no pin is set, and the label counts per band have drifted. Neither comes from b35.

Still failing, and not caused by b35:
- **terrain**: `check_terrain.gd:64` frees a locked object.
- **assets**: the abandoned `game/web_demo/project.godot` causes an import warning.
- **world**: `check_world.gd:57` reads a missing `center` meta, and night lamps index 0.
- **world_mobile**: the static and resident peak is 933 / 1152 MB against an 800 / 1000 budget.
- **player**:
  - The vehicle picker no longer has 7 entries.
  - The free-play plane request and the strafe asserts fail.
  - b35 changed only the on-foot midair hop branch.
- **camera**: `title_ui` on a null `menus` in a harness without menus. This hits net.gd, story_director.gd and
  rabbit_tokens.gd.
- **economy**, **ui**, **first_five**, **interact** and **net**:
  - The title-first loading flow (the world builds after New Game) leaves `world_ready` and `content` unset.
  - first_five also hits the known PerfTelemetry `-s` compile error.
  - The first_five co-op friend process was left orphaned after the 1 h timeout. I killed it.
- **events**: "0 Fall food trucks with readable event menus". Food trucks are evening-only since 2026-10-03.
- **activities** hammock, bus and bcycle:
  - The hammock time skip does not happen under a frozen environment.
  - The bus steering result is flaky (35° in one run, 0° in the next).
  - BCycle rentals have no time limit now.
- **jank**: 18 286 offenders, mostly `building_buried_over_0.5m`. docs/HANDOFF.md says check_all deliberately keeps a
  failing jank step.
- **check_falls_benches** (not in check_all): the same 3 items as before.

## Mac (M1, Metal)
- The lock was taken and released.
- The user dir was moved aside and restored each run (`tools/mac_isolated_run.sh` through `~/srs-b35-int.sh`).
- The tree was rsynced to `~/projects/swamp-rabbit-surfers`, followed by `--import`.
- All stills are in `build/b35-integration/` (also on the Mac in `~/srs-b35-int/` and `~/srs-b35-int-story/`).
- In the integration stills the HUD stays up, because main.gd re-shows it every frame. The pill on the tower shots is
  the overlook prompt.

## Files
- **Game:**
  - `game/content/actions.gd`
  - `game/content/cutscenes.gd`
  - `game/content/content.gd` (chip text)
  - `game/ui/ride_store.gd`
  - `game/ui/collection_screen.gd`
  - `game/events/lore.gd`
  - `game/explore/race.gd`
  - `game/explore/secrets.gd` (`_tower` fallback)
  - `game/world/world_builder.gd` (`_dt_add`, tower only)
  - new `game/world/falls_tower_roof.gd`
- **Data:** `data/activities/cutscenes.json` and `game/data/content/cutscenes.json` (two lines),
  `tools/content/patch_b35_story.py`.
- **Tools:**
  - new `tools/check_b35_integration.gd` and `tools/probe_b35_tower.gd`
  - `tools/check_b35_story.gd`, `check_b35_ui.gd`, `check_b24_guidance.gd`
  - `tools/b35_parse.gd` (now also compiles the integration scripts)
  - `tools/check_presets.gd`, `check_env.gd`, `check_rider.gd`, `check_crowd.gd`, `check_activities.gd`, `check_map.gd`
  - deleted `tools/check_b22_gameplay.gd`

## Open
- The check_all failures listed above need a dedicated suite-repair pass. Most of them come from the title-first
  loading flow and from harness stubs that no longer match main.gd.
- The roof's HVAC units read as near-white in strong sun. That is plausible for rooftop units, but they could go a
  shade darker.
- The cutscene crew's slot test sees only colliders and carriageways. A moving car on a nearby street can still pass
  behind the crew in a wide shot (the cars are not stopped for scenes).
