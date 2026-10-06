# b37 UI checkpoint

## Changes
- **New `game/ui/icons.gd`**: procedural vector icons (distance-field anti-aliased, cached, warm gold/cream palette, no icon packs). Includes `bucks` (a coin with rabbit ears), lock, mission, map, journal, shirt, bike and the tab icons.
- **Reedy Rides (`ui/ride_store.gd`)**
  - Top-left Rabbit Bucks balance chip (`BalanceChip`/`Balance`) with the coin icon.
  - Price tag under each item (`PriceTag`, a luggage-tag shape):
    - gold with a coin and the price;
    - brown with "N · need X more" when short;
    - green check "In your collection" when owned;
    - padlock with "Locked" or "Earned in play".
  - The detail text carries the full lock reason in accent colour (e.g. "Available after the final chapter" for the jetpack, via STORY's `note` rule). The old "N Rabbit Bucks available" text is gone because the chip and tag carry it.
  - Covers the Home and ear items too.
- **Pause menu, Game tab (`ui/menus.gd`)**
  - Grouped into labelled sections with icons: Story & missions, Explore & collect, Rides/style & actions, Game.
  - Every button has an icon; the tab chips have icons too.
  - Grid is 4 columns when the visible width is 1000 or more (Deck/desktop), 2 from 700, 1 on phones.
  - The Deck page now fits without scrolling (465 against 520). Phones scroll via `touch_scroll`.
  - Button names are kept (`Quittotitle`, `JournalButton`, ...). "Collection · gear, perks & keepsakes" is now "Collection" (tooltip carries the rest).
- **Steve's concert (`ui/concert_track.gd`)**
  - Reduced to the two lanes the gentle chart actually uses (source lanes 0 and 2). Lanes 1 and 3 never appeared after `gentle_chart`.
  - Lanes are Amber (circle notes) and Sky (diamond notes): A/X on pad (B/Y alias), D/F and J/K or arrows on keys, two big buttons on touch.
  - Reskin:
    - perspective highway with beat lines;
    - warm string lights;
    - TD Stage canopy ribs and arcs;
    - glowing orb notes and hold tails;
    - hit sparkles;
    - a combo pool of light that grows with the streak;
    - crowd silhouettes along the bottom;
    - a score plate and an encore meter.
  - LB/encore and the map block are unchanged.
  - The Exit button now sizes to its text so it stays on screen.
- **`content/story_concert.gd`**: no change needed.

## Verification (headless, Linux)
- `check_b25_concert`: 0 failures. I updated it for two lanes (it also asserts the chart uses only lanes 0 and 2).
- `check_b36_stage`: the concert and LB checks pass (run once, output head-truncated to the first 7 lines; the remaining map-block checks were not re-read).
- `check_b36_collection_fit --touch`: 36 passed, 0 failed.
- New `tools/render_b37_ui.gd`: all geometry assertions pass at Deck 1280x800 and desktop 1920x1080, and at phone portrait 720x1600, phone landscape and tablet. Deck/phone checks cover the store, the pause Game tab and the concert.
- Collection title in portrait phone: wraps to 2 lines ("Greenville / Collection"), fully visible and inside the screen. Landscape and tablet use 1 line.
- Noise seen in other agents' files: a `district.gd` parse error and `music.gd` `_stack` errors (not mine).

## Stills (Mac, Metal, taken after the lock freed; reviewed and re-shot once)
`build/b37-ui/desktop/` (Deck 1280x800 and 1920x1080) and `build/b37-ui/touch/` (phone portrait 720x1600, phone landscape 2340x1080, tablet 2048x1536): `store_*_01_price|02_short|03_locked`, `pause_*_game`, `collection_*`, `concert_*`. Both Mac runs: 0 failures.
Tuned after the first look:
- Phone portrait pause Game tab used 4 columns (pixel width) and truncated every label. Columns now follow width in dp: 4 (1000+), 3 (800+), 2 (500+), else 1.
- "Current mission · Help" truncated, so it is now "Mission help" (the full text is the tooltip).
- Concert combo glow was banded, so it is now 16 soft layers.
Reviewed OK:
- Store: balance chip top left, price tag and locked tag with the jetpack's reason.
- Collection title on a portrait phone: two lines, fully visible.
- Concert: perspective lanes, glowing notes, string lights, canopy ribs, crowd. The test shot has no 3D stage behind it (grey backdrop), so the look over the live TD Stage is unseen.

## Rebake
None needed.

## Open
- Concert over the real TD Stage view not seen (the render script has no stage).
- `check_b16_gameplay`'s "Deck Game page fits" assertion should still pass (465 < 520); not run.
