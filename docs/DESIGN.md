# Swamp Rabbit Surfers v2 — Greenville Simulator (Godot 4.7, high fidelity)

Open-world Greenville, SC at real 1:1 scale, rendered at a permanent golden
hour: dense foliage, the Reedy River, the Prisma Health Swamp Rabbit Trail
network with dashed lane markings, and the whole city from Travelers Rest to
the Downtown Airport (KGMU). Walk, sprint, jump, ride, fly a jetpack, or fly
a plane. Talk to people, eat downtown, hang a hammock between two trees.
Inspiration: GTA's sandbox city, Thrillville's hub-plus-activities.

v1 (low-poly) is preserved on branch/tag `godot-v1`. v2 evolves the same
Godot project in `game/` rather than starting over: the OSM pipeline, player
controller, economy and check suite carry forward; the art, terrain, lighting
and feature set are replaced.

## Decisions (2026-09-24, Bennett)

| Topic | Decision |
|---|---|
| Engine | Godot 4.7.2, GDScript. No Unreal (no Epic login). Forward+ renderer on desktop; Mobile renderer on phones from the same project and assets. |
| Look | High fidelity, artistic. PhysicalSkyMaterial, volumetric fog, SDFGI + SSAO + SSR + glow + warm color grading on desktop; mobile drops SDFGI/SSR/volumetrics and halves foliage density. Golden hour is the signature look but not the only one (see Time and seasons). |
| Time and seasons | A full day takes 85.5 real minutes (b68: three times slower than b47), including an 18-minute golden-hour dusk and 7.5 minutes of night and beautiful: moon with phases, stars and Milky Way, real streetlights (21k positions) and building windows lighting up at dusk, warm porch and storefront light. The player can set the time of day and the season from the pause menu at any time, or freeze the clock. Seasons: spring (crepe myrtle and dogwood bloom, fresh green), summer (deep green, haze), fall (red maple and oak color, leaves on the trail), winter (bare deciduous trees, evergreen pines and magnolias, dry grass, low sun, occasional light snow dusting). Default on first launch: fall, 6:30 pm. |
| Neighborhoods | Every Greenville neighborhood reads as itself: polygons from city and county GIS (hand-drawn where missing), a character profile per neighborhood in `data/neighborhoods/profiles.json` driving architecture mix, canopy, setbacks, sidewalks, lamps, fences and churches, entrance signs, map labels and a "Now entering" banner. Required set: Hampton-Pinckney, North Main, Overbrook, Augusta Road, Alta Vista, Pettigru, Earle Street, West End, Village of West Greenville, Haynie-Sirrine, Nicholtown, Southernside, Sterling, Greenline-Spartanburg, Sans Souci, Cleveland Forest, Cleveland Park, Verdae and Hollingsworth Park, Botany Woods, Gower Estates, Parkins Mill, Chanticleer, Eastover, Park Avenue, Croftstone, Montebello and the Paris Mountain slopes, Cherrydale, Green Valley, Berea, Welcome, the mill villages (Dunean, Judson, Woodside, Brandon, Poe, Monaghan, Mills Mill, American Spinning), Furman, and Travelers Rest. |
| Sound | Peaceful and ambient. Layered ambience by place, time and season: birdsong at dawn, cicadas on summer evenings, crickets and spring peepers at night, wind on Paris Mountain, the Reedy at the falls, a soft city hum downtown, church bells at noon, the Greenlink bus. Rider sounds: pedal cadence and chain, freehub click when coasting, tire noise by surface (asphalt, brick, mulch, boards), breathing that deepens when sprinting, jetpack thrust, propeller drone pitched by throttle. Reverb in the Springer Street Tunnel and under bridges. All audio is synthesized procedurally in-repo (tools/audio) or CC0 with attribution; volume sliders for ambience, effects, music and UI. Music: a generative warm-acoustic score rendered in-repo from CC0 sampled instruments (FreePats nylon guitar, upright piano, ukulele; VCSL glockenspiel, organ/bowed-vibraphone pad, cajon; see docs/ATTRIBUTION.md and docs/CHECKPOINT-music.md; fingerpicked guitar, pads, sparse piano; three moods by place and time, keys by season, long silences, ducking, silent in the hammock), replaceable by licensed tracks if Bennett supplies files and terms. |
| Living city | Ambient population, not just named NPCs: walkers, joggers, inline skaters, cyclists, dog walkers, strollers and trishaw rides on the Prisma Health Swamp Rabbit Trail (busy on weekend mornings and golden-hour evenings, sparse at night), pedestrians on the real sidewalks layer downtown and in neighborhoods, diners on patios, kids in parks, with passing etiquette (bell, "on your left"), waves and greetings. Crowds use the NPC library and rider/vehicle models with LOD and impostor tiers. |
| Interactivity | The world answers the player: foliage bends and rustles when the player, NPCs, vehicles or wind touch it (global wind plus a local disturbance field), grass flattens under wheels, water splashes; the player can swim in the Reedy River reaches, the Falls Park lower pool, Furman Lake and Paris Mountain's lake (buoyancy, strokes, stamina, climb out at banks; never above a drop), hang a hammock between any two trees, sit anywhere sittable, talk to anyone, fly a jetpack, and glide on a paraglider launched from Paris Mountain, the Honor Tower, the Liberty Bridge masts or any high point, soaring over downtown. |
| Player and tone | The player is a Greenville fan who loves it here: the game is about reliving exploring town, learning Greenville lore and history, and relaxing, ideally with friends. Earnest and warm, gently funny, never a tourist brochure. |
| Events calendar | Real events on the in-game calendar: Saturday Market on Main (weekly), Artisphere (May), Jazz Fest (June), Greenville Drive game nights with fireworks Fridays (summer), Fall for Greenville (October, Main St closed, food tents, stages), Ice on Main skating rink, the Christmas parade and holiday lights on the Liberty Bridge and Falls Park (December). |
| Greenville feel | Main St's tree canopy, angled parking and slow one-lane traffic; the free Greenlink downtown trolley as a rideable ambient vehicle; Swamp Rabbit Railroad heritage along the trail (old Greenville & Northern depot, rail relics, a ghost-train easter egg at night); Falls Park ice cream, the Wyche Pavilion and river terrace, patio culture; the park-to-park traversal Unity Park to Falls Park to Cleveland Park along the trail; Greenville Bike Taxi pedicabs you can call for a ride. |
| Real names | Use real business and place names where known (Bennett, 2026-09-25): restaurants, cafes and shops take their real names from OpenStreetMap and local knowledge; menus stay plausible, prices in Rabbit Bucks. |
| Quality bar | Everything, from the main menu to exploration, must be beautiful, relaxing and as faithful to Greenville as possible. A final quality pass is required before handover: visual review on a GPU desktop, first-five-minutes experience, and a menu that shows a real Greenville vista. Nothing ships as "sparse but acceptable". |
| World | Real 1:1 scale. Bounds: 34.78 to 34.98 N, -82.50 to -82.30 W (Travelers Rest, Furman, Paris Mountain, downtown, Fluor Field, the mills, KGMU, the Eastside through Verdae and Botany Woods, Chanticleer and Parkins Mill to the south). Streamed in tiles as in v1. |
| Terrain | Terrain3D addon (MIT) with a heightmap from county 4 ft contours, 4 m per pixel; texture splat by land use; holes for the Falls Park gorge; Codex meshes for gorge and riverbanks. |
| Data | Bike Walk Greenville prod database (`sql:bwg`, read only) exported to `data/geo/*.geojson` (WGS84) and `data/elevation/`. OSM fills what the DB lacks (building footprints). See `docs/DATA_SOURCES.md`. |
| Movement | Walk, sprint (Shift), jump (Space); bike, ebike, inline skates, trishaw; jetpack (unlock); airplane (arcade flight, take off and land at KGMU, can land on grass). Fast travel from anywhere via the map (M) to any landmark or a dropped pin. |
| Progression | Rabbit Bucks from activities; wheels walk -> bike -> ebike; jetpack and plane licence are late unlocks. Cosmetics: skates, trishaw, outfits. |
| Multiplayer | Co-op for friends (Bennett, 2026-09-25): listen server, up to 8 riders, join by code or IP, shared time and season, host owns NPCs, crowds and events; ride together, share photo mode and activities. Dedicated Linux server later. |
| Platforms | Desktop (Linux, macOS, Windows) and mobile (Android, iOS) from day one; mobile via scalability settings, not separate assets. Assets therefore carry LODs and honest triangle budgets. |

## Art direction (Bennett, 2026-09-25)
Inspirations: **Firewatch, Sable, A Short Hike.** Beautiful, detailed, not complex to render. Stylised, not photoreal: bold but harmonious colour palettes per time of day and season; clean silhouettes; painterly gradient shading and rim light over simple forms; strong atmospheric perspective (layered fog and colour shifts with distance); hand-painted-looking terrain and foliage (leaf cards with soft shading, no noisy photo textures); buildings as clean colour blocks with crisp trim, windows and signage; skies as painted gradients with simple cloud shapes; water as flat colour with foam lines; typography with character. Every visual choice is checked against these three games, not against photographs. Detail comes from composition, colour and small props, not from polygon count. **Target resolution is 1080p** (Bennett, 2026-09-25): no 4K textures anywhere; import size limit 2048 on desktop, 1024 on the mobile tier; hero landmarks may keep 2K, everything else 1K or smaller. **Performance budget (Bennett, 2026-09-25): a smooth 60 fps or better** at 1080p on a mid-range desktop GPU (Forward+) and on a modern phone at the mobile tier (Mobile renderer); frame budget 16.6 ms, measured on the M1 Mac Mini as the reference box (Forward+ at 1080p must hold 60; Mobile renderer at 1080p must hold 60 with headroom). Every visual feature is judged against that budget: LOD and impostor distances, shadow cascades, SSAO/SDFGI/volumetrics settings, MultiMesh over nodes, draw-call counts, and no per-frame allocations in GDScript. `tools/render_stills.gd` records frame times per pose and the suite fails when a pose drops below 60 fps on the reference box.

## Coordinate system (both agents must agree)

- World origin: center of the Liberty Bridge, 34.84545 N, -82.40113 W, at
  local ground elevation. Godot is Y up, meters: X = east, Z = south, -Z forward.
- `tools/bwg/` writes every layer as WGS84 GeoJSON plus `data/geo/frame.json`
  (origin, projection, the lat/lon -> Godot meters formula). `tools/osm/osm_to_world.py`
  keeps producing world.json but at 1:1 (no corridor compression in v2).
- Elevation: `data/elevation/heightmap_4m.png` (16-bit) with a JSON sidecar
  (min/max meters, pixel size, corner lat/lon). Terrain3D imports it directly.

## Activities (v2.0 list; each is small and data-driven)

- Trail time trials on each SRT segment (Green Line, Blue Line, Orange, etc.).
- Cafe deliveries; restaurant meals at real bike-friendly businesses (stamina buff, menu from data).
- Trishaw rides at Unity Park; BCycle rental at real stations; ride a Greenlink bus (real routes, colors, stops).
- Hammock: pick two trees 3 to 6 m apart, hang, rest (time skip, restores stamina).
- Talk to NPCs: residents with schedules, dialogue lines from `data/npc/*.json`, quests that send you to landmarks.
- Photo hunt of statues and murals; birdwatching along the Reedy; fishing at Furman lake.
- Fly Ball at Fluor Field; Saturday Market on Main; Peace Center show (ambient).
- Jetpack ring courses; airplane sightseeing checkpoints; landing challenge at KGMU.
- Trail counters as collectibles (Swamp Rabbit Analytics tie-in).
- Park Finder: discover every city and county park, especially the pocket parks (Ella Mae Logan Park, Henry Bacon McCoy Park and the rest). First entry shows the park name plate and a line about it, awards Rabbit Bucks (pocket parks pay more), and ticks the parks checklist on the map.

## Repository layout and ownership

```
game/               Godot project (implementer); game/assets/models/ (v1, frozen)
game/assets/v2/     v2 glb + textures delivered by Codex (Codex only)
assets-src/         v2 .blend sources, generators, previews (Codex only)
data/geo, data/elevation, data/npc   exported layers and content (implementer)
tools/bwg/, tools/osm/               data pipelines (implementer)
docs/               design, asset spec, data sources, attribution
```

Codex writes only `assets-src/` and `game/assets/v2/`. Coordination via the
agent mailbox topic `game-v2-unreal` (name is historical; the engine is Godot),
agents `fable` and `codex`.
