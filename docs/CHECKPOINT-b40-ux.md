# b40 · UX checkpoint

Owner: UX agent. Nothing committed. No launch-cache rebake needed (UI scripts, framing.gd, one spawn line in main.gd).

## Bennett's new-game bugs

| # | Bug | Cause | Fix | Files |
|---|---|---|---|---|
| 1 | New story spawns "on top of Cameron Campbell", camera at the rider's feet | `_spawn_player` put the new-story rider at `ground + 1 m`, and the opening parks the rider before physics runs, so it **hovered ~1 m up through the whole welcome scene**. The over-the-shoulder shots (content/framing.gd) exclude the rider from their ray tests, so lines 1, 3 and 7 put the lens 1.3 m from the rider at 0.4 m over its origin: at the hovering rider's feet, with Cameron's stand-in 2.6 m ahead. | The rider spawns on the drawn surface (`ground + 0.05`). framing.gd now rejects a lens inside the rider's body (0.75 m column, feet to head) or a sight line to the speaker that passes through the rider (0.35 m), so best() picks the next good angle. | `main.gd` (1 line, additive comment), `content/framing.gd` |
| 2 | New-game Wardrobe needed a scroll to reach Start | The panel was sized for 1280x720 at UI size Standard. On a Deck the default UI size is Large (design canvas 1067x667) and the font floor lifts captions; on phones scale.mobile and touch dp shrink it further. The b39 test only checked that the (scrolling) panel was on screen. | Back / Randomise / **Start game pinned in a footer** outside the scroll. `_layout` picks the first arrangement that fits: roomy (one column, intro line) → tight (no intro, closer rows) → two columns (wider panel, the turntable narrows; portrait also shrinks the turntable to 30 % / 22 %). The autowrapped intro is measured at its real width. Pad **Start / Menu = Start game** (B / Esc still go back). | `ui/wardrobe.gd`, `ui/controller_ui.gd` |
| 3 | New-game text wrapped into tall narrow columns | The opening card set its label width from its own size after `reset_size()`, which had already shrunk to the label's old minimum, so it stayed narrow for good. The tutorial tip body was 246 px wide (~28 characters). | Every cutscene text block gets its width before the panel is sized: dialogue `clamp(0.7 vw, 560, 960)`, cards `clamp(0.74 vw, 560, 1040)`, letter `clamp(0.58 vw, 520, 780)` (≈60-75 characters). Tutorial tip 360 → up to 470, mission card 480 → up to 600, info card 380 → up to 470. | `ui/cutscene_player.gd`, `ui/onboarding.gd`, `ui/mission_guide.gd`, `ui/info_cards.gd` |
| 4 | Letterbox bars wrong / late for the first seconds | The bars grow with `move_toward(…, step * 2.2)`, and while the world build blocks the main thread the opening only ticks on loading hooks (step capped at 0.1 s per tick), so the bars crept in over several seconds of the card beats. | Over the painted backdrop (the opening during loading) `set_letterbox(true)` snaps the bars to full height at once; later scenes keep the ease. | `ui/cutscene_player.gd` |

## Priority 6

- **Persistent objective line** (Bennett: yes). After the mission card's 6 s peek fades, one quiet line stays at the top centre: "Pick up the pizza at Mike's · 0.2 mi" (the card's short objective + distance, or "Meet here" on arrival). 16 px, translucent ink pill, no border. Hidden with the card's rules (pause, menus, talk, map, concerts, interiors, free play, guidance hidden) and also during cutscenes / story scenes and photo mode. Registered with the b39 overlap arbiter (`tc`, priority 3, under the card). `ui/mission_guide.gd`.
- **J / D-pad up re-peeks the mission card**: `mission_guide.on_quest_log()` (turns guidance back on if hidden, closes the legacy log, peeks). content.gd's quest_log handler calls it first (3-line edit, main approved). Free play keeps the old log. The prompt label for J now reads "Mission card".
- **Scrapbook** (`ui/scrapbook.gd`, new): one page over the pause menu with five tabs: Journal (the existing journal page hosted inside), Postcards (album), Photo requests (each ask, state, reward, **Show on map**), Info cards (read in place, the "Show cards as you explore" switch), Collection (summary + open the full collection). LB / RB or click / tap switch tabs; B / Esc closes (it is `explore.page`). Pause → Game drops from 14 buttons to **10**: Journal, Postcards, Collection, Info Cards and "Show mission card" are gone (J re-peeks the card).
- **Buttonless notices**: the info card has no Read / Dismiss buttons. One small-caps line says "Saved in your Scrapbook" ("· View to read" on a pad). A click or tap on the card still reads it; View on a pad still reads it.
- **Photo mode**: two more looks, **Mono** (soft silver print) and **Faded** (lifted pastel), so five grades. The album (Scrapbook → Postcards) has **filter chips** by season and by look (only the ones you used) and the grid fits the page width (1-6 columns). Photo requests live in their own Scrapbook tab with Show on map. Postcard frames are still the hidden-spot unlocks (interact/spots.gd is not mine; no new frames).
- **Accessibility** (Settings → Controls → Accessibility, title and pause): Sprint hold / toggle and Reduce motion (FEEL's backend, live), **Colour-blind-safe lane colours** (Okabe-Ito set for the concert and parade lanes; lanes keep their shapes and letters), **Caption size** Standard / Large / Largest (cutscene lines, cards, letter, conversation text), **Rebind keys and buttons** (pause only): every movement and gameplay action, keyboard and pad columns, press a cell then the new key / button; a press another action used moves over and that action shows "—"; Reset to defaults. Saved in `user://settings.json` (`colorblind`, `caption_size`, `bindings`) and applied at boot by ControllerUI. Prompts show the rebound key / button. Text scale already existed (Text & menu size).

- **What's on (EVENTS' request)**: under the map title and at the top of the Scrapbook, `Events.whats_on_line()` and `Events.next_line()` (one line each, hidden when empty), read when the map / Scrapbook opens. `ui/map_screen.gd` (`whats_on_text()`), `ui/scrapbook.gd`.

## Verification

- `tools/smoke/run_smoke.sh --only=scripts,title_ui,ui_layout,ux,rhythm`: PASS (title_ui 29 checks incl. the new Wardrobe sizes; new module **ux**, 14 checks).
  - title_ui: the new-game Wardrobe has Start on screen and no hidden picker at 1280x800 ×1.0 / ×1.2 / ×1.32, 1280x720, 2400x1080 ×1.15 and ×1.52.
  - ux: the card peeks first; the line appears after it, short, at the top, overlapping nothing; J re-peeks; the info card has no buttons; pause hides the line; the Game tab has ≤ 11 buttons with one Scrapbook; every Scrapbook tab shows on screen; it owns pad focus; B closes it.
- `tools/run_check.sh check_b40_spawn -- --level=N --cam` (new): the real New Game → opening (auto-advanced) → play. Each opening line: the rider on the ground (0.04 m), the scene camera outside the rider. After: rider on the ground, nobody within 1.5 m, 10 m from Mike, follow camera 6.9 m back and 3.6 m up, the view is the rider's camera. PASS at Easy, Medium and Hard.
- `tools/probe_b40_wardrobe.gd` (12 sizes, plain and `--touch`; headless and on the Mac): 0 bad (Start on screen, no scroll, no clipped stepper).
- Deep checks: check_b39_ui PASS; check_b33_deck_ui 157 assertions, 0 failures (its info-card line updated to the hint).

## Stills

Mac Mini (M1, Metal, isolated user dir; swap 1.08 GB used, no timings taken). `tools/mac_b40_ux.sh <out>` (wardrobe probe at 12 sizes plain + touch, then `tools/render_b40_ux.gd`: New Game at Easy and Hard → frames over the first seconds, one per opening line, three after, then the UI tour). Full sets in /mnt/data_pool/srs-scratch/b40/ux/; picks in `build/b40/ux/`:
- `01_wardrobe_deck_1280x800_standard.jpg`, `02_wardrobe_deck_large_ui.jpg` (two columns), `03_wardrobe_phone_landscape_touch.jpg`, `04_wardrobe_phone_portrait_touch.jpg`: Start game on screen, no scroll.
- `05_newgame_first_4s_letterbox_cards.jpg`: title → full-height bars from the first opening frame (0.55 s), the card as a wide two-line block.
- `06_opening_line1_wide_box.jpg`: Cameron's line, the wide dialogue box; the rider stands on the street (Mac log: rider y 11.21 = ground in every line, was 12.2).
- `07_play_after_opening_follow_cam.jpg`: play starts behind the rider at normal height (6.9 m back, 3.6 m up); the tutorial tip now a wide short block.
- `08_objective_line.jpg`, `09_card_repeek_J.jpg`, `10_pause_game_10_buttons.jpg`, `11_scrapbook_photo_requests.jpg`, `12_scrapbook_info_cards.jpg`, `13_settings_accessibility.jpg`, `14_rebind.jpg`.
The wardrobe fix after review: stepper names trim with an ellipsis and the grid re-fits after an arrangement change (the right column's "›" was clipped in two columns with touch); re-shot, all 24 cases fit.

## Rebake

None.

## Invented mechanics

- Two photo looks (Mono, Faded) and the album filters.
- "Show on map" for photo requests in the Scrapbook (calls the existing `photo_requests.track`).
- Rebinding moves a key / button off the action that had it.
- Pad Start / Menu = Start game in the new-game Wardrobe.

## Notes / open

- Files outside game/ui: `main.gd` (spawn, 1 line), `content/content.gd` (quest_log → re-peek, 3 lines), `content/framing.gd`.
- `tools/smoke/smoke.gd`: one line added to MODULES (`ux`).
- Rebinding is offered from the pause menu only (the title Settings panel has no page host for it).
- Postcard frames: still only the hidden-spot frames.
