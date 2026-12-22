# b48 local co-op (implementer E) — checkpoint

Bennett 2026-10-10: several controllers on one device. Split screen by default, Shared camera as an option.

## How it plays

- **Join:** Pause → Game → **Add player** (or the title's **Local co-op**, before Continue / New Game). On another
  controller press **A**; that controller picks **Guest** or one of the game slots with its D-pad / stick and presses
  **A** again (B cancels). A rider appears beside player 1. The panel lists everyone with a **Remove** button; a joined
  player's **View** button in that panel also leaves. Leaving goes back to one view.
- **Devices:** player 1 keeps keyboard, mouse, touch and pad 0 (the Deck's built-in controls). Players 2–4 each own
  one pad. Project actions already listen to device 0 only; a rebind (device −1) is narrowed to pad 0 while co-op is on
  and widened again after. Each extra player reads runtime actions `p2_jump`, `p2_move_forward`, … bound to its own
  device (`coop.gd _make_actions`). `project.godot` and the autoload list are untouched.
- **Limits:** 2 players on the Steam Deck and phones, 4 on desktop (`coop.gd max_players`).
- **Views:** split screen by default (2: side by side; 3: player 1 left, 2 and 3 stacked right; 4: quadrants).
  Settings → Display → **Local co-op: shared camera** (also in the join panel) uses one view that frames everyone
  instead. With the shared camera, riders more than 17 m from player 1, on another level or behind a house each get a
  view of their own until they are within 10 m again. Nobody is called back or moved (since 2.67).
- **Calm rule:** player 1 talks to people, starts missions and uses the menus and map. While a conversation, cutscene,
  menu, the map, photo mode or the cottage interior is up, the screen is player 1's full view and every rider waits
  (the co-op views show "Player 1 has the floor. Back in a moment.").
- **Rewards:** the party shares. Whatever Rabbit Bucks, Swamp Rabbit ears and friendship points player 1's save
  gains while others are joined also go into each joined game slot (saved every 30 s, on leave and on quit).
  Friendship levels and their gifts are granted the next time that slot plays (friends.gd grants every level reached
  in order). A guest's earnings show for the session only. The vehicles are player 1's (`main._apply_play`).
- **Fast travel / map travel / teleports:** when player 1 moves more than 40 m in one tick, everyone comes along.
- **Online:** local co-op is off while online. "Add player" is greyed with "(offline only)". Going online with local
  players drops them with a short message.
- **Leave co-op (online, agent D's open item):** `main.leave_online()` swaps to the offline peer, then closes the old
  one (net.gd's disconnect handlers never fire), frees the other peers' riders and clears Net's room / code. Quit to
  title always calls it. Pause → **Leave co-op** (online only, with a confirm): the host keeps riding solo; a guest
  saves and returns to the title (its rider is named by its peer id).

## Architecture

- `game/coop/coop.gd` (node `Main/LocalCoop`, created by `main.local_coop()` on first use; PROCESS_MODE_ALWAYS).
  Co-op riders are `player.gd` instances named `Local2..4` under it, with `coop_index` and `input_prefix`. They are
  **not** under `Players`, so `me()`, the MultiplayerSpawner, `econ` and every online loop are unchanged. Their
  `Sync` node is freed; authority is this instance. Group `coop_riders`; meta `coop_color`.
- **Cameras:** player 1's real camera stays the root viewport's current camera (world streaming, the moon, labels,
  canopy). In split mode the root viewport's 3D is off and a mirror camera copies it (interpolated pose) into player 1's
  SubViewport. Each extra player's camera lives in its own SubViewport. All views share the World3D; sound stays on
  player 1's camera.
- **Split preset:** each view renders at 0.85× the single view's 3D scale with 1.5× the mesh LOD threshold. SDFGI,
  SSR, volumetric fog and the 4-split / far sun shadows (capped at 120 m, 2 splits) are off while split, then restored
  (a quality change while split is re-cut).
- **HUD:** `hud.gd set_area()` puts player 1's HUD (card, minimap, clock, prompts) in player 1's view;
  `ui_layout.gd _view()` places transient panels inside it; `mission_guide.gd` aims its edge pointer through
  `coop.p1_view()`. Each extra view has a pill (Player N · Guest/Slot · Rabbit Bucks) and a note line. Riders have a
  colored P1–P4 tag. The minimap and the full map draw co-op riders as colored dots.
- **Input isolation:** `coop._input` consumes every event from a joined pad (their actions are already updated in
  Input), so raw button reads in menus or mini-games never see player 2. `controller_ui.gd` also ignores pads listed
  in `Engine.get_meta("coop_pads")`. A pad that presses the same button as pad 0 within 120 ms (the Deck seen
  twice, Steam virtual pad plus raw device) never starts a join.
- **Stuck recovery:** `main.recover_stuck(rider)` takes the co-op rider; its ground ray skips riders, so nobody is
  "recovered" onto someone's head. Riders spawn and hop on a clear spot (capsule test): a rider that appears inside
  another body for even one tick made player 1 stand on it and ride along when it moved (platform carry).

## World streaming in split mode (agent C finished; hooks added here)

- Tiles and tile colliders already stream around every `collide_focus` rider (`world_builder._focus`,
  `update_colliders`), so co-op riders are covered.
- **Fine-detail bubble:** `world_builder.set_detail_bubble_extra(points)` + `detail_bubble_points()`; main.gd passes
  split riders more than 60 m from player 1.
- **Terrain3D collision follows one camera** (player 1's proxy, about 64 m). A co-op rider more than 46 m away gets
  its own 33 × 33 m `HeightMapShape3D` patch from `terrain.height()` (holes kept as NaN for the gorge), rebuilt every
  7 m (`coop._ground_patch`). Also a guard: a rider falling fast more than 6 m under the ground is put back on it.
- **Still open (only matters far apart):** Terrain3D's clipmap (render LOD) and region streaming centre on player 1
  only. Regions load within 3 km, so far riders keep their ground, but a rider a long way off sees coarser terrain
  LODs under the roads. A proper fix needs Terrain3D's clipmap per view (it supports one camera) or a leash. Not done.

## Files

New: `game/coop/coop.gd`, `tools/check_b48_local_coop.gd`, `tools/render_b48_coop.gd`, this doc.
Changed: `game/main.gd` (local_coop, local_riders, leave_online, recover_stuck(rider), pending restore after
GAMEPLAY ready, to_title / quit_now hooks, detail bubble extra), `game/player/player.gd` (per-player input helpers,
coop_index authority, camera / touch / mouse / canopy only for player 1, recover_stuck(self)), `game/ui/hud.gd`
(set_area / view_size), `game/ui/ui_layout.gd` (_view), `game/ui/menus.gd` (Pause Add player + Leave co-op, title
Local co-op, Display setting), `game/ui/controller_ui.gd` (join panel screen, co-op pads ignored), `game/ui/minimap.gd`
(dots), `game/ui/mission_guide.gd` (edge pointer in split), `game/world/world_builder.gd` (detail bubble extra).

## Tests

`XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX) godot --headless --path game -s ../tools/check_b48_local_coop.gd -- --cam`
→ `LOCAL_COOP PASS`. It covers the Pause join via simulated device-1 presses, guest, independent movement per device,
two SubViewports with their own current cameras on one World3D, side-by-side halves, the HUD in player 1's half,
the map going full screen, travel bringing riders along, the shared camera, dividing and meeting again, three views plus slot
rewards, leaving, released actions and pads, and single-player pad 0 before and after.

Mac stills and fps: `tools/render_b48_coop.gd` (results below).

## Results (Mac Mini M1, Metal, 1920 × 1080, vsync off)

Stills: `/mnt/data_pool/srs-b48-coop/run2/` (`Ultra_split2`, `High_split4`, `Ultra_shared2`, `deck800_split2`, ...),
`coop_fps.json` beside them. The first run (`run1/`) was under a Falls Park pavilion and before the guide pointer fix.

| layout | Ultra fps (avg / p95 ms) | High fps (avg / p95 ms) |
|---|---|---|
| single view | 18.5 (54.1 / 56.9) | 74.4 (13.4 / 16.7) |
| 2-way split | 46.7 (21.4 / 24.0) | 76.1 (13.1 / 16.3) |
| shared camera, 2 riders | 17.8 (56.2 / 58.3) | 70.0 (14.3 / 17.5) |
| 4-way split | 28.4 (35.3 / 38.6) | 42.3 (23.6 / 29.1) |
| 1280 × 800 (Deck size), Ultra | single 29.3 · 2-way split 43.4 | |

Desktop Ultra on the M1 is bound by SDFGI, SSR and volumetric fog, and the split preset turns those off. So a 2-way split
runs faster than one Ultra view, and at High 2-way costs about the same as one view. The shared camera keeps every
effect, so it costs the same as one view. 4-way costs about 1.75× at High. The Deck's Ultra already has no SDFGI
(single view about 47 fps there), so expect its 2-way split around 40-47 fps. To confirm on the Deck.

## On the real Deck (to check)

- Which device id the external pad gets under Steam Input. The built-in controls should be pad 0. If Steam orders the
  external pad first, the external pad drives player 1. Steam's controller order fixes it.
- 2-way split at 1280 × 800: HUD fit in the 638 px half (card, minimap, clock), text size, the P2 pill.
- Frame rate at Ultra split. The split preset drops SDFGI, SSR, volumetric fog and far shadows, and each view renders
  at 0.85 × the Deck's FSR 75 %. If it drops under about 35 fps, lower SPLIT_SCALE in coop.gd to 0.75.
- The Deck pad being seen twice: a join from the Deck's own A press should be ignored (120 ms mirror rule).
