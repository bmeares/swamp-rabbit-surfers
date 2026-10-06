# b32 progression: gear, accessories, perks, snack buffs, unlockables, collection

Status: implemented and tested locally on 2026-10-03. Nothing is committed or published.

Bennett asked for "more unlockables and perks and buffs and gear and accessories". This pass adds 32 wearable and ride-kit accessories, 8 permanent upgrades, 15 timed snack buffs sold by 7 fictional Greenville vendors, a 14-rule milestone table and a Collection screen. Every vendor, brand and item is fictional game content. Nothing implies that a real business endorses the game, and no real logos are used. The ballpark items are explicitly unaffiliated with any team.

## How it fits together

- Data: `game/data/lifestyle.json` → `progression` holds `items`, `unlock_rules`, `snacks`, `buff_rules`, `caps` and `photo_club_daily`. The vendors are `venues` rows with `kind: "vendor"`, so map search finds them. At runtime `content/lifestyle.gd` merges `progression.items` into the Reedy Rides catalogue in memory. The web build keeps the classic list.
- Logic: the new `game/content/progression.gd` (a child of Lifestyle named `Progression`) owns stats, buffs, unlock rules, the odometer, the coin magnet, the trick bonus, the Photo Club, vendor carts and the unlock toast.
- Art: the new `game/player/gear_visuals.gd` builds cheap primitive meshes (PS1/PS2 style). Worn items attach with BoneAttachment3D on head, neck or spine. Positions are authored in rider rest space, so they follow every animation. Ride kit attaches to the bike's `handlebar` bone (it steers with the bars) or the frame. Skate wheels attach to the skates' foot bones. Paint tints the vehicle atlas. Kit dyes use the rider shader's existing `outfit_tint` mask.
- Saving: equipped items live in `appearance.gear {slot: id}`. `player.normalize` keeps this key, so co-op peers see the same kit through the replicated look. Owned items live in `save.owned` like every other purchase. Progress lives in `save.progression {ridden_m, snacks, festivals, unlocked, photo_club}`.
- UI: Reedy Rides gains a **Ride kit** tab, a **Collection** button, a locked state ("Earned in play" plus the requirement) and Wear/Take off for owned accessories. The new `game/ui/collection_screen.gd` is reached from Pause → "Collection · gear, perks & keepsakes" and from Actions → the same entry. The HUD card lists active buffs with time left.

## Gear and accessories (32)

Stats apply only while the item is worn and, when it lists modes, only in those modes. Hats show on foot and tuck away under a riding helmet. Helmet add-ons show on any riding helmet or helmet outfit.

| Item | Slot | Price | Effect |
|---|---|---|---|
| Reedy River Bucket Hat | head | 45 | cosmetic |
| Saturday Market Straw Hat | head | 60 | +5% energy recovery on foot |
| Paris Mountain Beanie | head | 40 | cosmetic |
| Ballpark Sun Visor | head | earned | cosmetic (finish Step Up to the Plate) |
| Greenville Parks Explorer Hat | head | earned | +4% speed on foot (5 parks) |
| Night Ride Helmet Lamp | helmet | 120 | a working lamp after sunset |
| Swamp Rabbit Ear Helmet Cover | helmet | earned showpiece | 6 World Missions |
| Falls Spray Helmet Crest | helmet | earned showpiece | 7,000 Trick Jam |
| Peach Orchard Bandana | neck | 30 | cosmetic |
| Reedy Birding Binoculars | neck | earned | 5 wildlife species |
| Swamp Rabbit Trail Finisher Medal | neck | earned | +2% speed on every ride (10 km) |
| Volunteer Trail Daypack | back | 140 | sprinting uses 8% less energy (foot and wheels) |
| Saturday Market Sling Bag | back | 90 | +6% energy recovery |
| Reedy River Paddle | back | 260 | sprint-swimming uses 15% less energy |
| Golden Rabbit Cape | back | earned showpiece | coins come to you from 4 m (all 12 coins) |
| Swamp Rabbit Green / Upstate Peach Kit Dye | jersey | 80 each | recolours any outfit's light panels |
| Mill Village Indigo Dye | jersey | 90 | as above |
| Liberty Bridge Gold Kit Dye | jersey | earned | 1 World Mission |
| Brass Trail Bell | bell | 25 | cosmetic (bikes, trishaw) |
| Trail Beam Headlight | light | 110 | night headlight about 70% longer (18 → 31 m) |
| Market Wicker Basket | basket | 95 | +4% recovery on a bike or e-bike |
| Tall Safety Flag | flag | 60 | cosmetic |
| Fall Festival Streamers | streamers | earned | being in town for a festival |
| Swamp Rabbit Green / Peachy Keen / Mill Brick Red Paint | paint | 200 each | frame colour for bike, e-bike, cargo bike and trishaw |
| Liberty Gold Paint | paint | earned showpiece | +3% speed on bikes (42.2 km) |
| Glow Skate Wheels | wheels | 120 | +3% skate speed, glowing wheels |
| Sunset Skate Wheels | wheels | 90 | skate sprints use 6% less energy |
| Falls Blue Scooter Deck | deck | 70 | scooter deck colour |
| Trick Jam Grip Deck | deck | earned | +3% scooter speed (3,500 Trick Jam) |

## Permanent upgrades (8, under Reedy Rides → Gear)

These sit beside the six classic perks, which are unchanged. The classic Trail Flask (×1.2), Smooth-Roll Bearings (×0.8) and Flight Reserve (×0.8) are the base that the new values multiply.

| Upgrade | Price | Effect |
|---|---|---|
| Reedy River Swim Fins | 500 | sprint-swimming uses 30% less energy |
| Rabbit Coin Magnet | 750 | hidden rabbit coins come to you from 6 m instead of 1.65 m; the host validates the claim and never pays twice |
| Trick Jam Board Wax | 600 | +10% of every point banked in a Trick Jam |
| Paris Mountain Climber's Lungs | 650 | on-foot sprint uses 20% less energy |
| Springer Street Spring Soles | 350 | jump and wheel hop 15% higher |
| Upstate Foodie Punch Card | earned | snack and restaurant buffs last 50% longer (try 5 different snacks) |
| Upstate Photo Club Pass | earned | +15 Rabbit Bucks per new postcard, up to 10 a day (10 postcards) |
| Second Wind | earned | +10% energy recovery everywhere (3 World Missions) |

Caps: speed +15%, endurance and walk endurance 45%, swim 60%, jump 35%, tricks 30%, fuel 35%, recovery +100%. Gear speed is held at ×1 during a Trick Jam, which has its own speed cap. The cheaper-fast-travel and wider-photo-radius ideas were not used: fast travel is free, and photo framing lives in `ui/photo_mode.gd`, which this pass does not own.

## Snack buffs (15, from 7 fictional carts)

| Vendor (location) | Snack · price · effect |
|---|---|
| Reedy Peach Cart (Falls Park overlook path) | Peach Slush 6 · +6% speed 4 min; Fried Peach Hand Pie 7 · refills 20% energy, +40% recovery 4 min |
| Trailside Boiled Peanut Stand (Swamp Rabbit Trail) | Cajun Boiled Peanuts 5 · −20% sprint drain 5 min; Salted 4 · −12% 5 min |
| Main Street Sweet Tea Wagon | Sweet Tea in a Mason Jar 3 · +30% recovery 5 min; Half Tea, Half Lemonade 4 · +4% speed 5 min |
| Unity Shaved Ice Trike | Blue Ridge Snowball 5 · −35% swim drain 5 min; Lemon Ice 4 · +12% jump 4 min |
| Ballpark Snack Shack (Fluor Field approach) | Kettle Corn 5 · +15% Trick Jam points 5 min; Pimento Cheese Dog 6 · refills 30%, +35% recovery 4 min |
| Cleveland Park Pop Cart | Muscadine Ice Pop 4 · +15% jump 4 min; Watermelon Mint Pop 4 · −25% swim drain 4 min |
| Hampton Station Coffee Trike | Cold Brew Tonic 5 · +7% speed 3 min; Blue Ridge Double Espresso 5 · jetpack fuel lasts 20% longer 4 min; Oatmeal Trail Cookie 3 · coin magnet 4 m 5 min |

Stacking rules (`buff_rules`):
- You can have one buff per kind. Buying the same kind again keeps the stronger effect and restarts the timer; it never shortens it.
- Different kinds stack, up to three at once. A fourth replaces the buff closest to running out.
- Restaurant and cafe buffs (content.gd) are separate and stack on top.

Timers run on the game clock, so they pause with the pause menu. The HUD card shows each buff as "Name · effect · m:ss", restaurant treats included. A cart is a cheap box model with a billboard sign and is built only within 150 m. Walking up to one shows "Buy a snack" on the prompt pill.

## Unlock rules (`progression.unlock_rules`)

Milestones: 1, 3 and 6 World Missions; Step Up to the Plate finished; a Trick Jam best of 3,500 and of 7,000 (read from `world_mission_arena` records, so any future trick round counts); 10 km and 42.2 km ridden on wheels (a new odometer that ignores teleports); 5 parks discovered; 5 wildlife species photographed; 10 postcards; being in town for a festival (Events `FESTIVALS`); all 12 rabbit coins; 5 different snacks.

Rewards are the items whose `unlock` names the rule. Rules are evaluated every 2 s and after purchases and snacks. A met rule is recorded in `progression.unlocked`. Items already owned are skipped, so nothing is granted twice. Nothing is ever removed, so old saves keep everything they own. An old save that already meets a rule is granted its reward on first load ("old-save repair"). Earned items cannot be bought. The store and the Collection both show "Earn it: <rule> · progress". A short "Unlocked!" toast appears below the mission guide; it waits while a menu is open. Worn gear that the slot does not own, for example gear carried over from the settings mirror into a new slot, is taken off.

## Collection screen

Tabs: Gear · Ride kit · Perks · Keepsakes (World Mission souvenirs) · Milestones. Each row has a drawn state dot: gold for yours, a ring for locked, cream for in the store. The detail card has the description, a progress bar for locked items, a live model (the same mannequin or prop as the store) and an action: Wear / Take off, or Visit Reedy Rides.

Controls work with mouse, touch (drag to scroll, tap to select, tap again to toggle wear) and pad. On a pad, ControllerUI chains the focus: the D-pad moves, A selects (A on a focused owned accessory toggles it) and B closes. Portrait phones stack the detail card under the list.

## Economy

Earn rates: 20 starting bucks; story and World Missions pay 16,840 in total across 42 quests (World Missions pay 450–750 each); 12 coins × 200; statue photos 100; deliveries 150; the time trial 50–400; the Springer tunnel 250; museums 25 a day; concerts 8 per note.

New prices sit inside the existing bands:
- Snacks cost 3–7, the same as truck and market food (2–7).
- Cosmetics cost 25–200, like helmets (60–110) and outfits (75–180).
- Useful worn gear costs 90–260.
- Upgrades cost 350–750, like the classic perks (300–900).

Everything new that can be bought costs 5,055 in total: 21 accessories at 2,205 and 5 upgrades at 2,850. That is roughly the World Mission line plus coins. The 14 earned items are rewards only. Effects stay small (2–8% per worn item) so the relaxed pacing holds.

## Files

New: `game/content/progression.gd`, `game/player/gear_visuals.gd`, `game/ui/collection_screen.gd`, `tools/check_b32_progression.gd`, this doc.

Edited:
- `game/data/lifestyle.json`: `progression` block and 7 vendor venues.
- `game/content/lifestyle.gd`: catalogue merge, vendor use/prompt, lock checks in `purchase_item`, `_wear` / `equip_item` / `set_equipped` / `equip_received` RPCs, `open_collection`, `apply_gear` → progression.
- `game/content/actions.gd`: Collection entry.
- `game/player/player.gd`: `gear_speed` / `gear_jump` / `gear_walk_endurance` hooks, `normalize` keeps `gear`, `apply_look` adds the hat tuck, kit dye and accessories, and re-applies the riding helmet without stacking it; `_build_visual` adds ride kit and the scooter deck colour; the helmet lamp follows the bike-light day/night switch.
- `game/ui/ride_store.gd`: tabs, lock state, Wear/Take off, Collection button.
- `game/ui/gear_preview.gd`: new prop previews and a shared `build()` for item models.
- `game/ui/hud.gd`: buff rows only.
- `game/ui/menus.gd`: one pause entry.

Not touched: `restaurants.json`. The new buffs come from fictional carts, not real restaurants.

## Tests

`tools/check_b32_progression.gd` covers the following:
- data integrity
- purchases with no double charge
- earned-only items refused
- wearing and taking off
- gear stats, plus real stamina drain and walking speed through `player._drive`
- swim refund
- legacy perk composition
- buff timing, stacking, overflow and expiry, the Foodie card on snacks and restaurants, and the HUD rows
- unlocks granted once, the odometer, festival, Photo Club, trick bonus and Trick Jam speed hold
- old-save repair, save/load survival and stripping unowned gear
- the coin magnet at a real Unity coin, refused without a source and never paid twice
- the vendor cart, prompt and menu
- the store tabs and locked showpiece
- collection navigation with simulated joypad events (D-pad, A toggle, A on tab, B close), the pause entry and the toast

Results:
- headless: 105 passes, 0 failures
- rendered: 108 passes, 0 failures (it adds the 1280×800 and 720×1280 fit checks)
- `check_b27_gear_photo.gd`: 33 passes, 0 failures
- `check_b26_store_shortcut.gd`: 15 passes, 0 failures

The two existing headless `p.cam` null errors in `lifestyle.enter`/`leave` (seen in the b26 log) are now guarded. Off-tree store mannequins no longer log `get_node()` errors from the bike lights.

Stills (1280×800 unless noted) are in `build/b32-qa/`: `rider-gear-walk.png`, `rider-gear-walk-back.png`, `rider-gear-bike.png`, `rider-gear-bike-back.png`, `store-ride-kit.png`, `store-gear-upgrade.png`, `collection-gear.png`, `collection-perks.png`, `collection-milestones.png`, `unlock-toast.png`, `collection-portrait.png` (720×1280).

## Known limits and optional hooks

- `content.gd buy()` (read-only here): restaurant purchases do not count toward "5 different snacks". A one-line hook after a successful buy would let them count: `main.lifestyle.progression.on_food(rid, it)`. The Foodie card already stretches restaurant buffs by watching `content.buff_until`.
- The wardrobe's Randomise (`ui/wardrobe.gd`) builds a fresh look and drops worn gear and helmet colour, as it already did for helmet colour. Re-wear from the Collection.
- Swim endurance is a refund of `swim.gd`'s fixed drain, made from progression. A `gear_swim` multiplier in `interact/swim.gd` would be cleaner if that file's owner wants one.
- The web build (`web3/`) ignores `progression`. The new vendor venues appear in its venue list but sell nothing there.
