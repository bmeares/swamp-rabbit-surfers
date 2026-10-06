# CHECKPOINT b33 — final visual QA for 2.12.0

Final visual QA on the Mac Mini (M1, Metal, Forward+, isolated user dir, tree synced to `~/projects/srs-b33`). I looked at
every still myself. Contact sheets, one per task, are in `build/b33-qa/`:
- `sheet_task1_night_windows.png`
- `sheet_task2_guide_arrows.png`
- `sheet_task3_victory_card.png`
- `sheet_task4_deck_ui.png`

The individual stills are in `build/b33-qa/final/`, `build/b33-qa/deck/` and `build/b33-qa/b33_mission_accomplished.png`.
Nothing was committed or exported, and `game/project.godot` was not touched.

## 1. Main St night windows: fixed

**Cause.** env.gd's night exposure is ×2.3 (LOOK `exp`). Building windows emitted about 1.7 and the kit overlay about 1.6,
so after exposure they landed near 4. That is far above `golden_hour.tres`'s glow threshold of 1.4, so AgX plus glow
turned the lit panes white. The shopfront band (`building.gdshader`, 1.0 to 3.6 m, emission about 2) became a hot strip
along the sidewalk. The kit overlay was additive, so its amber stacked on top of the lamp-lit wall and washed out to
cream. The kits' own `_emissive.png` maps are not the cause: they light only a dim shopfront cell, peaking at RGB
(57,36,17).

**Fix.** Everything stays per-window, uses no `TIME`, and changes no hashing or seeds.
- `night_windows.gdshaderinc`:
  - One `NW_GAIN = 0.22` for every consumer (building, kit overlay, Falls Tower `hero_glass`). A lit pane now peaks at
    about 0.85 after exposure, so there is no bloom.
  - Tones are more amber: about 2000 to 2600 K, and the odd cool room is dimmer.
  - New `nw_bars()`: a box-filtered centre mullion and a transom at 62% height. The bars fade out once they are thinner
    than a pixel, so there is no moiré.
- `building.gdshader`:
  - Panes get the glazing bars.
  - The shopfront is a soft wash: 35% at the sill rising to 100% under a dark transom bar at about 2.9 m, at 0.7 of the
    old level, with mullions widened from 6% to 8%.
- `windows.gdshader` (the kit overlay):
  - Switched from `blend_add` to `blend_mix`. A lit pane now replaces the wall with warm glass, its alpha set by how far
    that window has switched on, instead of adding light over the facade.
  - Sash bars added. The distance average is now a light amber tint.

**Stills** (`final/`):
- `qa_main_night` (the original framing; compare `../b33-visual/after_main_night.png`) and `qa_main_night_b` (from the
  street, both sides)
- `qa_dolly0..2`: 0.1 s apart while dollying, with an identical window pattern in every frame
- `qa_downtown_high`, `qa_downtown_high_b`, `qa_houses`
- Dusk: `qa_dusk` at **19:06** (hour 19.1) (sun -0.9°, night 0.48, windows switching on) and `qa_dusk_late` at 19:15 (hour 19.25, sun -2.7°, night 0.79)

Fall hour mapping (env.gd: `night = clamp((2 − elevation) / 6)`):

| hour | sun elevation | night |
|---|---|---|
| 18:48 | +2.7° | 0 |
| 19:00 | +0.3° | 0.28 |
| 19:06 | −0.9° | 0.48 |
| 19:12 | −2.1° | 0.69 |
| 19:24 | −4.6° | 1 |

The old 18:36 still was daylight.

`check_b33_shaders.gd` compiles and draws all four shaders on Metal (`final/shaders.png`, which shows the sash bars).

## 2. Guide arrows: fixed

The arrows run on street centre lines, so the double yellow cut through every chevron. Changes in
`ui/mission_guide.gd`:
- `_lane_offset()` moves each arrow 2.0 m right, into the travel lane, falling back to 1.4 m and then 0. It does this
  only when the chevron and its outer edge are both on the carriageway (`World.in_carriageway`). It is decided once per
  placed arrow, so nothing jitters. Trails and narrow lanes stay centred.
- The lift went from 0.14 to 0.2 m.

In `ui/guide_arrow.gdshader` the chevron is longer (1.5 m deep instead of 1.2), so it still reads as an arrow at a rider's
grazing view. Colour and calm are unchanged.

Stills (`final/`): `qa_arrows0..2` and `qa_arrows_high` by day, and `qa_night_arrows0..2` and `qa_night_arrows_high` at
night. They show calm cyan chevrons every 10 m in the right-hand lane and clear of the paint, readable both day and night.

Notes:
- Through traffic now drives over the arrows, so a car can briefly cover one.
- The old `arrows_top` shot was empty because of a bug in the render script: the route heads +z, and the camera looked
  −z, behind the rider. It is replaced by `arrows_high` (12 m up, looking along the route).

`tools/check_b33_guide.gd`: OK, 0 fails.

## 3. Victory card: fixed, shippable

`b33_mission_accomplished.png` (1280×800) shows the card over the game. It is themed (warm ink, gold rules, Fraunces
title, reward chips) and readable at Deck size. Fixes in `ui/mission_complete.gd`:
- **Confetti moved behind the card.** It used to rain over the giver's thanks line.
- **The card is near-opaque** (0.88 → 0.97) and the scrim went from 0.35 to 0.5. The dialogue box under it showed through
  before.
- **The card sits higher** (`offset_bottom` −90 → −190), so it clears the dialogue box at 16:10.
- **Several lore cards share one chip** ("3 lore cards · Two Lanes and a Canopy + 2 more"). Before, they took two chip
  rows.

## 4. Deck UI: 23 screens reviewed

Fixed:
- **Journal (clipped).** The two-column wildlife grid needs about 510 design units. At the Deck's Large size the page is
  about 450 wide, and a ScrollContainer with horizontal scrolling off takes its content's minimum width, so the whole
  Missions page ran off the right edge. It is now one column when the page is narrow, and the World/Side summary line
  wraps (`ui/journal.gd`).
- **Pause (overlapping text).** The mission-guide card stayed frozen on screen behind the translucent pause menu,
  overlapping its tab row: `_process` stops on pause, so its "hide while paused" test never ran. It now hides on
  `NOTIFICATION_PAUSED` (`ui/mission_guide.gd`).
- **Photo-mode key strip.** It wrapped mid-binding ("… Y" / "GRID"). The words inside each binding are now joined with
  no-break spaces (`ui/photo_mode.gd`).
- **Check gap closed.** `tools/check_b33_deck_ui.gd` exempted text inside ScrollContainers from its clip test, which is
  how the journal passed. A new assertion fails any ScrollContainer that extends off the 16:10 screen. It reproduced the
  journal bug before the fix and passes after: 174 assertions, 0 failures.

Every screen shows a gold focus frame on the focused control. Text is at or above the floor.

Not changed (minor, owners elsewhere):
- Actions shows two "Close" buttons: `content/actions.gd` adds one, and the shared panel adds another.
- Info Cards lists "Unity Park" twice (data).
- World Missions rows all begin "More stories to finish ·".
- The map's overview zoom has label collisions around "You are here", Fluor Field and Falls Park. The labels are
  readable but crowded.
- Game updates is a bare screen with no themed panel. It is readable and focused.
- Title Settings shows "Touch look sensitivity" on a Deck.

## 5. Checks (after all changes)

| check | where | result |
|---|---|---|
| `check_b33_guide.gd` | Linux headless, isolated XDG, timeout | OK, 0 fails |
| `check_b33_missions.gd` | Linux headless, and Mac `--render` | 90 / 0 (both) |
| `check_b33_deck_ui.gd` | Linux headless, and Mac `--render` | 174 / 0 (both) |
| `check_b33_shaders.gd` | Mac Metal | all four compile and draw, no shader errors |
| 600-frame boot (`--quit-after 600`) | Linux headless, isolated XDG | exit 0, 0 script errors |

## Files

- Shaders: `game/world/night_windows.gdshaderinc`, `game/world/windows.gdshader`, `game/world/building.gdshader`,
  `game/ui/guide_arrow.gdshader`
- UI: `game/ui/mission_guide.gd`, `game/ui/mission_complete.gd`, `game/ui/journal.gd`, `game/ui/photo_mode.gd`
- Tools: `tools/render_b33_visual.gd` (Main St second angle, real dusk hours, night arrow pass, debug line,
  `arrows_high`) and `tools/check_b33_deck_ui.gd` (scroll-extent assertion and `--audit` widest-control print)

Mac lock: taken at 13:01 PDT and released once the captures were done.
