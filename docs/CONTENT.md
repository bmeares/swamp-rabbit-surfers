# Content data (NPCs, dialogue, activities)

Plain JSON, validated by `python3 tools/check_content.py` (prints ALL OK). NPCs are fictional; businesses and places use real names.
Generated files: re-run `tools/content/build_parks.py` / `build_restaurants.py` after a data/geo re-export.
**Place id** = a `game/data/landmarks.json` id, a hammock spot id, or a restaurant id. Schedules/homes may
also use `wander:<area>` (roam that area) or `neighborhood:<name>` (flavor only, no coordinates).

## data/npc/npcs.json  `{body_types: [4 strings], npcs: [...]}`
- `id`, `name`, `pronouns`, `sex` (male/female: picks `<body_type>_<sex>.glb`; child and senior age bands use child/elder.glb),
  optional `face` (oval/round/angular), `hair` (crop/curls/ponytail/bob/long/bald/cap), `outfit_style`
  (casual/cycling/hoodie/business/sundress/uniform), else seeded from the id,
  `age_band` (child/teen/young_adult/adult/senior), `body_type` (one of body_types),
  `outfit` (free text for the model picker), `home` (place id or neighborhood:), `personality`, `greetings` [3],
  `dialogue_id` (key in dialogue.json).
- `schedule`: `[{start_hour, end_hour, place}]`, hours 0..24, local game clock. Outside every slot: at `home`.

## data/npc/dialogue.json  `{<dialogue_id>: {start, nodes: {<node_id>: node}}}`
- node: `{text, choices: [{text, next, if?}] (0..3), effects: [string]}`. `next: null` or no choices = end.
- `if` (optional) hides a choice unless the condition holds; only form used: `unlocked:<thing>`.
- effects, applied when the node is shown: `give_quest:<quest_id>`, `give_bucks:<int>`, `set_flag:<name>`,
  `unlock:<thing>` (bike, ebike, skates, jetpack, plane, outfit_*, item_*), `teach:<tip_id>`.

## data/activities/quests.json  `{quests: [...]}`
- `id`, `giver` (npc id), `title`, `description`, `reward_bucks`, `unlock` (thing or null), `requires` (quest id or null).
- `steps`, done in order, each `{type, ...}`:
  `go_to {place}`, `talk_to {npc}`, `photo {place}`, `ride_mode_distance {mode: walk|bike|ebike|skates|trishaw|bus, meters}`,
  `deliver {from, to, item}`, `eat_at {business}` (restaurant id), `hang_hammock {near}`, `fly_through {rings, near}`
  (spawn a ring course around that place), `land_at {place}` (always kgmu_downtown_airport).
- Main arc: q_first_wheels (bike) -> q_ebike_upgrade (ebike) -> q_jetpack_licence (jetpack) -> q_pilot_licence (plane)
  -> q_sightseeing_flight. Quest ids appear in the giver's dialogue via give_quest.

## data/activities/restaurants.json  `{restaurants: [...]}` (generated from restaurants.geojson, one per OSM eatery)
- `id` (name slug, `_2`.. for chains), `name` (real), `kind` restaurant|cafe|bar|bakery|ice_cream, `osm`, `area`, `street` (null),
  `cuisine`, `price_tier` 1..3, `lat`, `lon`, `approx: false` (OSM point), `blurb` (hand-written or null), `generic` (true = menu by cuisine),
  `menu`: 3 x `{item, price (Rabbit Bucks 2..32), buff: {stat: stamina|speed, amount, minutes}}`.
  stamina amount = points restored; speed amount = percent bonus for `minutes` of game time.

## data/activities/hammock_spots.json  `{hammock_spots: [...]}`
- `id`, `name`, `lat`, `lon`, `approx: true`, `near` (landmark id or null), `rest_text` (shown while resting).

## data/activities/tips.json  `{tips: [{id, text}]}`
- Loading screen and `teach:` effects. Facts only; add a tip only if you can cite it.

## data/neighborhoods/profiles.json  `{<UPPER CASE NAME>: profile}`
- Lookup rule: normalize with `re.sub("[^A-Z0-9]", "", s.upper())` and match a key or any entry of the profile's `aka` list.
  Look up a polygon's `iconic` value (neighborhoods.geojson) or `name` (neighborhoods_manual.geojson, boundaries.geojson).
- `display_name`, `era`, `character`, `architecture_mix` {style: weight, sums to 1; styles incl. townhouse_row, mixed_use}, `lot_setback_m`, `typical_lot_width_m`,
  `canopy` {species: {tree: weight, sums to 1}, density low|medium|high, age young|medium|mature}, `sidewalks` both|one|none,
  `lamp` main_st|cobra|none, `street_trees_in_verge`, `notable_places` (snake_case = place id, else free text), `church_count_hint` 0..3,
  `entry_sign`, `banner` [2 lines, "Now entering ..."], `resident_lines` [3].
## data/activities/parks.json  `{templates: [12 x "{name}: ..."], parks: {<exact parks.geojson name>: {display_name, blurb, reward_hint}}}`
- Generated: `python3 tools/content/build_parks.py` after a re-export (keys = exact geojson `name`). `blurb` <= 30 words or null; `reward_hint` pocket|neighborhood|community|regional|null. Name not in `parks` or blurb null:
  pick a template (e.g. hash of the name mod 12) and fill `{name}` with a title-cased name.
## data/activities/lore.json  `{source_notes: [...], cards: [...]}` (60..100 cards)
- `id`, `key` + `kind` (landmark id | neighborhood profile key | exact park name), `title`, `one_liner`, `detail` (<= 60 words),
  `source_note` (one of source_notes). Show the one_liner on discovery, the detail in the journal.

## data/events/events_content.json  `{events: [...]}` (ids match the DESIGN.md events calendar)
- `id`, `display_name`, `when {months [1..12], rule, start_hour, end_hour}`; rules: every_saturday, one_weekend,
  home_games_fireworks_fridays, daily_season, nightly_season, one_evening_early_month, dec_31. `place`, `blurb` (<= 30 words),
  `npc_lines` [3], `activities` [2 x `{name, type (a quest step type + its fields), reward_bucks}`].

## data/npc/rides.json  pedicab (Greenville Bike Taxi) and downtown trolley lines
- `pedicab.drivers` [6 x `{npc, pickup [3], dropoff [3]}`]; `trolley {npc, boarding [], stop_calls [], alighting []}`.
  Drivers are NPCs in npcs.json using the shared `pedicab_driver` / `trolley_driver` dialogue trees.

Coordinates are WGS84; convert with `data/geo/frame.json` like every other layer. Bounds 34.78..34.98, -82.50..-82.30.
## data/events/events.json  `{calendar, events: [...]}` (rules, placement, props; read by game/events/events.gd)
- Calendar: game day 0 = the 1st of the first-launch month (`user://calendar.json`), one game day per calendar day, season from the month.
- `id` (= events_content.json id: display_name, blurb, npc_lines, activities merge in), `banner` (HUD line), `source_note`.
- `when` (all given keys must hold): `months` [1..12], `weekdays` [0 = Sun..6], `nth_weekend {month, n}` (Fri..Sun around the n-th
  Saturday), `nth_weekday {month, weekday, n}`, `dates` [["MM-DD","MM-DD"]] (inclusive, may wrap the year), `hours` [start, end)
  (start > end runs past midnight; the small hours count as the evening before).
- `place`: `{main_st: [end, end]}` (landmark id or cross-street name; the real Main St road graph between them) or `{point: landmark, offset: [x, z] m}`.
  `road_closed` (Main St closed to ambient traffic: `Events.is_road_closed(xz)`), `crowd {density 0..1, width_m | radius_m, hum?}` (`Events.crowd_at(xz)`),
  `marker {at, label}` (map pin while active).
- `props`: `{kind, at, ...}`; kinds stage, food_tent, booth_tent, barrier, ice_rink, parade_float, marcher, string_lights, wreath,
  stadium_lights, fireworks (res://assets/v2/props/events/<kind>.glb, else a labeled placeholder box). `at`: along (spacing_m | count,
  lateral_m, sides 1|2), ends, point (place, offset, height_m), around (count, radius_m), line (landmark long axis: length_m, count, up_m), arc (landmark-local rail arc: radius_m, centre [x, z], count, up_m; ends at the glb deck_line_a/b),
  trees (radius_m, max), trees_along (main_st, max), lamps (Main St lamp posts, max), parade (count, gap_m, lateral_m).
  Optional per prop: `when` (sub-window, e.g. Friday fireworks), `night_only`.
- `attend` (the brief's "when attended" reward, once per event per year): `{name, type, bucks, text}` with type visit (place, offset,
  radius_m, secs), use_props (kind, count: F at N distinct props), lap (a full lap on the ice rink in skates mode); optional `when`, `night_only`.
