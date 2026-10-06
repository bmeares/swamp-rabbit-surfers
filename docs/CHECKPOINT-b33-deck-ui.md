# b33 · Steam Deck friendly UI

Bennett asked for a Steam Deck friendly UI. On a Deck the game runs at 1280×800 on a 7" screen, with only a gamepad (Steam
Input presents an Xbox pad). Every screen is now usable with the D-pad or left stick plus A/B, with LB/RB for tabs and the right stick
for scrolling. Text is at least 18 real pixels at the Deck default size, and nothing is clipped at 16:10. Desktop and
phone keep their layouts. Not built as a release.

## What changed

| Change | Where | Why |
| --- | --- | --- |
| **Text & menu size**: Standard ×1.0, Large ×1.2, Larger ×1.32. The setting is in Pause → Display (and title Settings). It applies live and is saved as `ui_size` in `user://settings.json`. **A Deck defaults to Large.** Detection: env.gd's DMI check (Valve Jupiter/Galileo), `SteamDeck=1`, a 1280×800 Linux screen, or `--deck`. | `ui/ui_size.gd` (new), applied by `ControllerUI._ready`; Settings row in `menus._settings` | The whole 2D layer is canvas_items-stretched from 1280×720, so one `content_scale_factor` scales every screen. It multiplies the project factor, so phones keep their ×1.15. At ×1.0 on a Deck, body text was 17 px and captions 12–14 px. |
| **Readable font floor** on every open screen. Any caption below `min(15, ceil(18 / scale))` design units is lifted once when the screen opens and again every 0.5 s. It's 15 at the Deck default and never applies at 1080p and up. The map is exempt because it sizes its own labels by zoom band. | `controller_ui.readable()` | Panels built in other systems (journal, collection rows, quest panels) use 12–14 px captions. This fixes them without rewriting their files. |
| **Fit to screen.** A screen that hangs off the 16:10 canvas slides back inside. Centre-anchored bare columns grow both ways. | `controller_ui.fit()` | The restaurant menu ran off the right edge at Large: it was anchored at the centre and grew rightwards. The Bike Taxi list ran off the bottom. |
| **Themed backing for legacy button columns**: the restaurant menu, fast travel, Bike Taxi and the cafe shop now draw the menus' warm panel behind them. | `controller_ui.dress()` | They were bare buttons floating over the world. Bennett has asked for "themed, not squares". |
| **LB / RB switch tabs** in the pause menu (Game · World · Display · Sound · Controls) and in the Collection. Focus lands on the page's first control. Any container tagged `set_meta("pad_tabs", true)` gets this behaviour. | `controller_ui.cycle_tab()`; tags in `menus._open_pause_touch`, `collection_screen` | Before, a pad had to walk focus through every row to reach the tab chips. |
| **The right stick scrolls long pages** (help, lore, info cards, dialogue), whatever has focus. | `controller_ui._scroll_stick()` | Long text with a single button at the end couldn't be read on a pad: follow-focus jumped to the button. |
| Question panels (help, lore, actions, vendors) **open at the top** when their text is long. | `question_panel.gd` | The pad's first focus is the button at the bottom, which scrolled past the text. |
| **Return-to-title confirm is an in-tree panel.** D-pad reaches "Save and return", and B cancels back to the pause menu. | `menus.confirm()` / `confirm_title()`; `controller_ui` screen/back | Godot's embedded `ConfirmationDialog` never receives the pad's D-pad or B, so "Save and return" couldn't be reached on a Deck (verified standalone). |
| **Stronger focus frame**: a 2 px gold border, a 4 px spine and a faint warm wash. The ride picker uses the same frame. | `menus.make_theme`, `vehicle_selector._highlight` | A 1 px frame was hard to see on a 7" screen at arm's length. |
| **Menu navigation no longer leaks into gameplay.** D-pad up inside a menu used to toggle the quest log, and D-pad left toggled the Three Parks Loop route. | One guard each in `content/content.gd` and `interact/loop.gd` | In Godot 4.7, `Input.action_release()` doesn't clear `is_action_just_pressed` within the same frame, because `legacy_just_pressed_behavior` is off. ControllerUI's alias release couldn't stop polled hotkeys. |
| **Info cards: View reads the card** on screen. The button now says "Read · View" on a pad. | `info_cards.gd` | Read, Minimize and Dismiss were mouse/touch only (`FOCUS_NONE`). |
| **Prompts follow the last-used device** in the controls page, postcards' empty text, the photo key strip, the hide-player toggle, the ride picker and the map's close button. The dialogue's scroll hint says "Right stick for more". | `menus`, `postcards`, `photo_mode`, `vehicle_selector`, `map_screen`, `conversation` | These still keyed off "a pad is connected", the case b32 fixed for the HUD. |
| Sizes: version 12→15, HUD ride/place caps 13→15, info/buffs 14→15, chapter line and HudPillCaps 14→15, postcards frames 13→15 (thumb line 11→13 and now wraps), ride-picker hint 13→15, FPS pill 13→15, lore-note footer 13→15, collection status 14→15, map park count / pin / weather 13/14/12→15/16/14, touch-theme small caps ≥15. Hand-drawn map labels are +2 above Standard. | `ui/*` | These are below the floor and outside a screen, so the runtime floor doesn't reach them. |
| The photo-mode key strip wraps to two lines instead of running off both edges at 16:10. | `photo_mode.gd` | It was 1734 px wide on a 1280 px screen. |
| The pause **Controls** page lists LB/RB tabs, right-stick scroll and the info-card View button. | `menus.CONTROLS_PAD` | |

## Screens audited (all at 1280×800, Large, simulated pad)

Title, title Settings, Game Slots, mode choice, Pause (all five tabs), the return-to-title confirm, Journal, Postcards,
Wardrobe, Game updates, Reedy Rides store, Collection, Actions, World Missions board, Mission help, Info Cards library,
snack vendor, conversation, restaurant menu, fast travel, Bike Taxi, map (controller layout), ride picker, photo
mode and the HUD. Each one has to: open as a controller screen, have a focused control inside it, move focus with the
D-pad, close with B, show no text under 18 px, and keep text on screen.

Not changed, and why: the concert and parade tracks own all four face buttons (B is a lane, and Back is handled there).
Mission-guide and lore-note close buttons are mouse/touch only, but both overlays are non-modal and auto-hide. The
guide is also reachable from Pause → "Minimize / expand mission guidance". The map keeps the b31 controller layout.

## Requests for other owners (not changed)

- **VISUAL, `ui/mission_guide.gd`**: the guide's title line ("Hot Pizza, Cool Ride") and step line ("Left in 0.2 mi ·
  Unity P…") are 14 design px, which is 16.8 px on a Deck at Large. Suggest 15+. The runtime floor only covers modal
  screens.
- **MISSIONS, `ui/journal.gd`**: the source has captions at 12–14 px. The runtime floor lifts them to 15 on a Deck, so they pass, but
  raising them in source would keep the layout stable. The zoo action's locked reason exists only as a `tooltip_text`,
  which is hover-only. Put it in the row text instead.
- **MISSIONS, `content/content.gd`**: the restaurant menu and the Bike Taxi list (crowd) are bare columns. They are now
  dressed and fitted at runtime. Wrapping them in a PanelContainer in source would be cleaner.

## Edits in others' files (surgical, one line each)

- `game/content/content.gd`: quest-log toggle `and (log_panel.visible or not ControllerUI.blocks_gameplay())`.
- `game/interact/loop.gd`: route toggle `and not ControllerUI.blocks_gameplay()`.

## Verification

- **New:** `tools/check_b33_deck_ui.gd` runs headless at 1280×800, Large, with a simulated pad: **150 assertions, 0 failures**. It
  covers the per-screen contract above for 22 screens, plus: the Deck default scale, no quest-log leak, RB/LB pause
  tabs with focus landing in the page, LB not opening the map, the size option rescaling live, the confirm panel's D-pad
  and B, the Collection's RB tab, a right-stick scroll, View reading an info card, the HUD text floor, the map hint
  bar and B, the ride picker frame and B, and the photo key strip and B. Run `-- --audit` to list every label's px size, and
  `-- --only=a,b` for a subset. `-- --render` saves stills to `build/b33-qa/`.
- **Regressions** (same tree): `check_b31_map_pad` 23/0, `check_b32_progression` 105/0, `check_b32_lore` 49/0,
  `check_b30_games` 62/0.
- **Stills: not yet taken.** The Mac's `/tmp/srs-mac.lock` has been held by another session since 08:23 Mac time, which was
  more than 55 minutes at the time of writing, with no Godot running. It wasn't broken. To capture them, take the lock, sync `game/` and `tools/`, then run:
  `tools/mac_isolated_run.sh ~/godot/Godot.app/Contents/MacOS/Godot --path game -s res://../tools/check_b33_deck_ui.gd -- --render`.
  That writes `build/b33-qa/*.png` for every screen (title, pause, confirm, collection, store, conversation, restaurant,
  bike_taxi, map, photo, ...). There was no physical Deck test either, because the Deck is off the LAN.
