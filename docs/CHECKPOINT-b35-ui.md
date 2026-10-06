# b35 · UI: minimal, contextual HUD (A Short Hike spirit)

Owner: UI agent. Nothing committed. No cache rebake needed (UI scripts only).

## What changed

| Request | Change | Files |
| --- | --- | --- |
| 1. Mission card | Removed the Help / Minimize / Hide buttons and the minimize dot. The HUD card is now a non-interactive **peek**: it fades in for `PEEK_S` = 6 s when a mission starts or its step changes, then fades out over 0.8 s. It stays up while you stand at the goal ("Meet here"). The road arrows, beacon and edge arrow are unchanged. Restyled in the menus theme: warm ink, gold border, shadow, small-caps title. `peek()` brings it back. `mission_summary()` is the fallback data source. | `game/ui/mission_guide.gd` |
| 1. Map mission card | New `ui/map_overlay.gd`, added by `map_screen.setup()`. It shows a themed card at the top left **whenever the map is open**: kicker ("Current mission" / "Next story mission"), title (Fraunces), "From <giver>", objective, step line ("Chapter 1 · Step 1 of 2") and a progress bar. Data comes from STORY's `story_state.active_mission_summary()`, else from `mission_guide.mission_summary()`. It is display-only, so mouse, touch and the Deck map controls are unchanged. It fades while the pointer is under it, and hides during the pad search keyboard. | `game/ui/map_overlay.gd` (new), `game/ui/map_screen.gd` (3 lines + 1 var) |
| 1. Secrets on map | The same overlay reads EXPLORE's `"secrets"` group. `map_markers()` are drawn as small dark discs with a gold "?", and the label shows on hover. `neighborhood_progress()` shows a "SECRETS 2/5" or "ALL 5 SECRETS FOUND" pill under a neighbourhood name while the mouse, the last tap or the controller reticle is on it. It polls once a second while the map is open and does nothing when the group is absent. | `game/ui/map_overlay.gd` |
| 2. Info cards | New `InfoCards.free_exploration(main)`. It uses `story_state.is_free_exploration()` when present, plus local checks: no pause, title, map, cutscene, talk, photo, mini-game (`main.busy`), arena, lifestyle panel, inside or concert. When STORY's API is absent, any active quest also blocks. A card that arrives while suppressed is **dropped** (it is still saved in the library). A card that is showing when a mission or scene starts is dismissed, so nothing piles up afterwards. The Minimize button and the persistent ⓘ dot are gone. A card fades out after 9 s, and Read · View (pad) and Dismiss remain. Restyled to match. `minimized` is kept as an inert var for old checks. | `game/ui/info_cards.gd` |
| 3. Stamina | Already behaved as asked. The arc shows while sprinting or below 99.5 %, and fades about 0.8 s after it fills, the same on touch. Verified, logic unchanged. The legacy main.gd bars stay invisible (`modulate.a = 0`). | `game/ui/hud.gd` (verified) |
| 4. Visit Reedy Rides | The pause button calls the new `menus.open_store()`. It exits photo mode and opens `lifestyle.shop()` where you stand, with no teleport. It is refused mid mini-game or arena, like before. The Collection's "Visit Reedy Rides" opens the store in place too. `main.visit_reedy_rides` and map fast travel are untouched. The pause button "Minimize / expand mission guidance" became **"Show mission card"**: it re-enables guidance if hidden, then peeks. | `game/ui/menus.gd`, `game/ui/collection_screen.gd` |
| 5. HUD polish | The top-left card (bucks, ride, place, buffs) fades out 6 s after its last change and comes back on any change. It stays up while it carries live status rows (plane gauges, delivery). `hud.wake_card()` is available to other systems. The touch compass now only shows while a delivery target exists. The minimap is still the player's setting. | `game/ui/hud.gd` |

`game/content/road_guidance.gd`: no change needed.

## Verification

- **New `tools/check_b35_ui.gd`** (headless, real `main.tscn`, 1280×800): **25 PASS, 0 FAIL**. It covers: no buttons or dot; the card is hidden in free roam; the HUD card fades and returns; an info card shows in free roam; the stamina arc shows while recovering and is gone once full; a chapter start peeks the card; a mission blocks free exploration; an info card is dropped in a mission; the peek fades; the map card is visible with the title, giver, objective and step from STORY's API; the overlay fills the map and the card is 280–330 px wide; secrets markers and progress are read; hovering a neighbourhood or a marker works; the pause store button opens Reedy Rides with 0 m of movement.
  `XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s ../tools/check_b35_ui.gd` (`-- --render [--touch]` for stills).
- Regressions: `check_b33_deck_ui` **174/0**, `check_b31_map_pad` **23/0**, `check_b33_guide` all PASS.
- **Mac stills** (M1, Metal, mobile renderer, 1280×800, isolated user dir), in `build/b35-ui/`:
  `01_free_roam_info_card`, `02_free_roam_clean_hud`, `03_sprint_arc_showing`, `04_mission_peek`,
  `05_mission_play_clean`, `06_map_mission_card`, `06b_map_secrets_hover`, `06c_map_hint_marker`,
  `07_store_from_menu`, plus `touch_*` versions of each (`--touch` layout).

## Notes and open items

- STORY's `is_free_exploration()` counts accepted side **gigs** as free exploration. Info cards therefore show during a gig unless its round or route is running. The map card still shows the gig.
- The old `tools/check_b22_gameplay.gd` and `check_b24_guidance.gd` assert the removed minimize/dot behaviour, and will fail by design. Neither is in `check_all.sh`.
- In free roam with no mission, the guide still points the edge arrow and road arrows at the next story giver. This is existing behaviour, left on as gentle guidance.
- The secrets markers were verified with a stub `"secrets"` node, because EXPLORE's node was not in the tree at the time. The keys are matched to map neighbourhood names case-insensitively.
- The stamina arc position (beside the rider) is unchanged from b32. In the stills it sits over the scene and is small. Bennett may want it larger.
