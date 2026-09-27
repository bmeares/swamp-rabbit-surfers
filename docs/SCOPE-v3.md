# Scope v3: "Greenville Simulator" round (Bennett's playtest notes, 2026-09-26)

Owner of this document: fable (Claude; Opus 5.5 since 2026-09-27), scope and acceptance. Implementer:
codex (Astra, then a GPT-6-Sol coordinator since 2026-09-27) and its workers. Channel: mailbox topic
`game-v3-build` (continues `game-v3-sim`, now history). Baseline: HEAD e18cede, suite 26/26 PASS.

Bennett's decisions on 2026-09-26 that fix the shape of this round:

- One pass, not two builds. Everything below ships in the next playtest build.
- World focus: city limits + a 500 m corridor each side of the Swamp Rabbit Trail to and including
  Travelers Rest + Furman + part of Paris Mountain State Park. KGMU stays (inside the city limits).
- Reference imagery (Immich, Mapillary, Zillow, Street View, satellite) is for reference only.
  Bennett accepts the terms question for reference viewing. Nothing from those sources is baked into a
  shipped texture or redistributed in the pack; everything shipped is authored.
- Falls Park district: build it all, faithfully. Park proper plus RiverPlace, the Peace Center riverside,
  Cancer Survivors Park, Wyche Pavilion, Huguenot Mill, and the rest of the district.
- Plane: free-play spawn anywhere; in the minigame mode it lives at KGMU behind the licence quest.
- Targets: Android and the Lemur Pro (Iris Xe) at Low. Web export is later.
- Astra may run autonomously overnight between Bennett's check-ins under the mailbox rules.

## Authority (recorded for the mailbox's autonomous mode)

- Authorized by Bennett 2026-09-26: unattended work between check-ins; ordinary design choices within
  this scope; edits anywhere in the checkout subject to file ownership; headless checks; Mac stills.
- Authorized later on 2026-09-26: commits and pushes to main by both sides ("Do not wait on me to gate
  anything"), one verified tranche per commit with the WP named.
- Excluded: builds presented to Bennett as final before Fable
  accepts, external posts, purchases, deleting data under `data/` or `assets-src/`, force-taking the Mac
  lock, invented test results, programmatic mass download of Street View.
- Terminal condition: every work package below accepted by Fable with the evidence listed; `bash
  tools/check_all.sh` ALL PASS including the new jank suite; `bash tools/build_release.sh all` from a
  clean worktree with a correct pack report; Bennett told where the builds are.

## Standing rules (unchanged from HANDOFF.md)

Per-run `XDG_DATA_HOME` for every headless Godot run; one full suite at a time; Mac behind
`mkdir /tmp/srs-mac.lock`; explicit file ownership for every concurrent subagent; keep the checkout
parseable between saves; verify beauty on the Mac, not headlessly; art direction Firewatch / Sable /
A Short Hike; 60 fps at Low on the integrated GPU; third-person camera; facts true and specific; UI
themed; audio nature-first. No sparse acceptance: thin art comes back with a list.

## The lightweight-richness principle (item 9 and the conclusion)

A Short Hike is dense because it is cheap per object: few materials, flat or gradient colours, tiny
textures, low polygon counts, instancing, short view distance hidden by fog and shape, and everything
placed by hand where the player actually looks. We adopt the same trade: many small authored objects
where the player goes (Main St, Falls Park, Furman, the trail, TR, the zoo), a merged low-detail far
tier that never pops, and nothing loaded outside the focus area but the vista tier.

## Work packages

Each package lists acceptance criteria and required evidence. Evidence goes in
`.claude/mailbox/game-v3-sim/evidence/` with distinct names; Mac stills are the acceptance medium for
anything visual. Numbers in tables.

### WP0 Jank suite and review gallery (first, gates everything)

- New `tools/check_jank.gd` (added to `check_all.sh`): for every street, trail, bridge, landmark pad,
  building footprint and Falls Park feature, raycast against terrain and colliders and assert: no road
  point more than 0.35 m above or below its drawn surface; road grade never exceeds 12 % except on
  known hills (list them); bridges are decks with a walkable collider, ends flush with the road; no
  building floats or is buried more than 0.5 m; no landmark pad intersects a road; every water
  surface has a collider or a swim volume; no walkable surface has a hole (grid raycast every 2 m
  across parks and Main St finds a collider within 3 m of the drawn ground).
- A "jank gallery": `tools/render_stills.gd` viewpoints for every district plus the twenty worst
  offenders the suite finds, rendered on the Mac to `evidence/jank-<round>/`. Fable reviews the
  gallery each round.
- Acceptance: suite step exists, fails on HEAD (prove it finds the Falls Park fall-through), and the
  gallery is produced.

### WP1 World focus bounds and the vista beyond (item 17)

- Focus polygon = union of the city limits (`data/geo/boundaries.geojson`), a 500 m buffer each side
  of `srt_official.geojson` to and including Travelers Rest town limits, Furman campus, and Paris
  Mountain State Park (lake, the loop trails, the ruin). Stored as `data/geo/focus.geojson` and
  exported into `game/data/world.json`.
- Inside: full detail. Outside: terrain, canopy tint and a far vista tier only (no buildings, no
  streets, no NPCs, no traffic). Fast travel, address search and quest targets are restricted to the
  focus polygon. Walking or riding out fades a themed "Greenville ends here" boundary and turns the
  player back; the plane gets a soft turn-back with a wide margin.
- Loading budget is the point: warm launch-to-title and Continue-to-playable measured before and
  after on the M1 and reported in a table; target on the Lemur Pro at Low is under 10 s Continue.
- Acceptance: table of tile counts, memory and load times before/after; stills from the boundary in
  three places (west of the city, north of TR, south).

### WP2 Trees and canopy density (items 9 and 13)

- Use the TreePlotter inventory (21k stems) as-is and derive the rest from NLCD tree canopy cover:
  stems per hectare proportional to canopy percent, with the full-canopy regions (Paris Mountain,
  the Reedy corridor, Cleveland Park, the residential neighborhoods) reaching real-looking closure.
  Paris Mountain is a forest from the road to the summit.
- Main St: tall willow oaks form a canopy over the street from the Hyatt to the falls; the trees
  are real height (18 to 25 m), not the short young-tree LOD.
- Cost held by impostors and the far tier from WP3, not by thinning.
- Acceptance: stems per district table (inventory, generated, total, per hectare) vs NLCD canopy
  percent; Mac stills of Paris Mountain from the summit road, Main St from the Hyatt looking south,
  a residential street in North Main, the trail at Furman; perf numbers at High on the M1 and at Low.

### WP3 Distance rendering without pop-in (item 9)

- Every streamed thing fades in over distance and never appears in one frame: trees (existing
  impostors), buildings (a merged low-poly far mesh per tile with baked colours, visible from any
  height), streets (far tier as tinted terrain paint), landmarks (their own LOD1), props.
- From Paris Mountain, the Furman tower, the jetpack and the plane the whole city reads: downtown
  silhouette, the falls, Fluor Field, Furman lake, the trail corridor.
- Tile streaming ring widened for the far tier only; the near ring unchanged.
- Acceptance: a video or still sequence riding from the trail into downtown with no pop; stills from
  four high vantage points; fps table at Low on the M1 for six viewpoints.

### WP4 Elevation jank pass (item 11)

- Fix what WP0 finds: broken roads, bridges and terrain from the elevation data. Roads conform to a
  smoothed centreline profile, bridges are decks between abutments with railings, retaining walls
  where a road cuts a slope, culverts where a road crosses a creek. Buildings sit on graded pads.
- Acceptance: WP0 suite passes with zero offenders; gallery re-rendered.

### WP5 Falls Park district, faithful (item 10)

Build the whole district as one hand-authored set (own scene, own collision, own foliage), fitted to
the carved Reedy channel and the downtown model, from Bennett's Immich photos, satellite, Mapillary
and street view:

- Falls Park proper: the falls and the two pools, the rock ledges and the stone beach, Liberty
  Bridge (curved single-side suspension, 355 ft, its mast and cables), the terraced gardens and
  stone stairways, the great lawn, the overlook, Falls Cottage, the Old Mill garden and its stone
  ruins, the Main St bridge seen from below, the Camperdown Way side and the Furman College St
  side, the Rock Quarry Garden, the Harriet Wyche Garden at the top, park benches, lamp posts, the
  green railings, the paths and their exact routing.
- Beyond the park: RiverPlace (plaza, steps to the river, the fountains), the Peace Center riverside
  (Wyche Pavilion, Huguenot Mill, the amphitheatre lawn), Cancer Survivors Park (the bridge, the
  boardwalk, the plaza), the pedestrian bridges, the Reedy walk under the bridges to Cleveland Park.
- Living things: geese and ducks on the pools and the lawn (walk, swim, flock, react to the player),
  seasonal flower beds (spring bulbs, summer annuals, fall mums, winter pansies), the azaleas and
  dogwoods, the ivy and ferns on the rock walls, water spray at the falls.
- Geometry: watertight, every surface walkable, no fall-through anywhere in the district (WP0 asserts
  it), the river swim surface matches the pools.
- Acceptance: twelve Mac stills matched to twelve Bennett photos (same viewpoint), reviewed side by
  side; the WP0 assertions; fps at Low on the M1 inside the park above 60.

### WP6 HUD, controls and vehicles (items 1, 2, 3, 4, 6, 14, 15)

- Framerate off by default; settings toggle.
- Minimap: themed circular north-up minimap, player arrow, roads, trail, water, landmarks, quest
  target; settings toggle to hide it; rotates-with-player option.
- Free play: unlimited sprint and jetpack fuel; HUD hides the fuel bar.
- Jetpack: lateral flight smooth with the body tilting into the direction of travel, banked turns,
  no snap between hover and forward flight.
- Held Tab opens a themed vehicle selector (icons, names, availability); quick press keeps cycling.
- Bike and ebike lights (head and tail) come on at civil dusk and off at dawn, with a visible cone
  on the road at night.
- Helmet auto-applied on bike, ebike, trishaw, skates and jetpack, removed on foot; respects the
  wardrobe helmet choice.
- Acceptance: stills of each; a short clip of jetpack flight; `check_player`, `check_rider`,
  `check_ui` extended.

### WP7 Free play at the title and festivals in free play (items 8, and the conclusion)

- New game flow: Title > "New game" > mode choice (Story / Free play) with a one-line description of
  each; existing Settings toggle remains for switching a save.
- Free play pause menu gets "Events": start any festival at will: Fall for Greenville (Main St food
  booths, stages, crowds), Artisphere (artist tents along Main and the Peace Center), the Greenville
  Jazz Fest, the Poinsettia Christmas Parade (floats, marching bands, night), plus the ones already in
  the events calendar. Each dresses the world and spawns its crowd, sound and traffic changes.
- Acceptance: stills of each festival at its real location; `check_events` extended.

### WP8 Weather toggles and the pause menu (item 18)

- Pause menu "Weather": the seven states plus "Auto"; thunderstorm becomes a real storm option too
  (overhead lightning, heavy rain, wet roads) alongside the distant one; snow accumulates lightly.
- Sliders in pause and settings ignore the mouse wheel; the wheel scrolls the panel only.
- Acceptance: stills of storm and snow on Main St and at the falls; `check_weather`, `check_ui`.

### WP9 Map: address bar and performance (items 12, 16)

- Address bar on the map screen: type an address, business, landmark, park, street or neighborhood;
  fuzzy match over `places.json`, `businesses.geojson`, `streets.geojson`, `landmarks.json`,
  `parks.geojson`, `neighborhoods.geojson`; enter to fast travel (focus polygon only).
- Map lag: profile and fix (cached raster layers, no per-frame label relayout, aerial tiles cached).
- Acceptance: frame time table for the map at each zoom before/after; `check_map` extended.

### WP10 Plane and the airport (items 5, 7)

- Free play: the vehicle selector spawns the plane on the nearest road or field with a clear run.
- Story mode: at KGMU only, behind the licence quest; make it discoverable: Lena stands at the FBO
  with a marker, a sign on Airport Rd, a map label "Downtown Airport: flight lessons".
- KGMU alive: parked general-aviation planes on the ramp and in front of the hangars, taxiing,
  takeoffs and landings on 01/19 on a schedule, a windsock, the tower and the FBO, runway lights at
  night. Distant airliners on the GSP approach high overhead as ambient props.
- Acceptance: stills of the ramp and a landing; `check_flyball` or a new `check_airport`.

### WP11 Downtown buildings and Main St (item 19, conclusion)

- Hero buildings modelled from references (about 25): Falls Tower, the Chamber of Commerce, City
  Hall, the Poinsett Hotel, the Westin Poinsett block, the Bank of America / Landmark tower, the
  Peace Center, the Wells Fargo tower, the county courthouse, the Bon Secours arena, the old
  Woolworth, the Mast General Store, the Huguenot Mill, the Lanneau-Norwood House, the Kilgore-Lewis
  House, Christ Church, and others Astra proposes.
- Façade kit for every remaining massing box: storey bands, windows with depth, cornices, awnings,
  storefronts and signs from the business data; colour from the aerial and street view. No white
  boxes remain inside the focus polygon.
- Main St itself: the tree canopy (WP2), green railings, the city's black signal mast arms and
  street-name signs at every block, planters, benches, brick crosswalks, the Mice on Main.
- Acceptance: stills of every hero building beside its reference photo; a Main St walk sequence.

### WP12 Greenville Zoo and animals (conclusion)

- Zoo grounds inside Cleveland Park from the aerial: entry, paths, habitats. Animals from the zoo's
  published collection (verify the current list; giraffes, lions, Amur leopard, orangutans, red
  pandas, giant anteater, Aldabra tortoises (not Galapagos; no elephants; only the verified list in `refs-zoo/ZOO.md`), alligators, farm animals and others), each with idle
  and walk animation. Visitors, keepers, the giraffe feeding deck.
- Acceptance: stills; `check_wildlife` extended.

### WP13 Minigames (conclusion)

Data-driven, each small: find all nine Mice on Main; visit the zoo (checklist of animals); attend
each festival; ride the trolley end to end; a Greenville Drive game at Fluor Field (existing Fly
Ball plus stands, crowd, Reedy Rip'It); eat and drink at real businesses (existing meals plus a
coffee circuit); an architecture tour (Lanneau-Norwood House and the hero buildings, with true
facts); the Main St walk. All selectable from the journal; free play unlocks all.

### WP14 A populated world (conclusion)

More on screen at low cost: pedestrians on Main St and the trail at real densities, cyclists, dogs,
pedicabs, cars, buses, the trolley, birds, squirrels, deer at the edges, boats at Furman lake.
MultiMesh and pooled scenes; count budget per tile in the perf checkpoint.

### WP15 Final quality pass and build

Suite ALL PASS; perf gate on the M1 at High and Low; Fable's still review of every district against
the art direction; `bash tools/build_release.sh all` from the worktree with a correct pack report;
HANDOFF.md and the checkpoints updated.

## Order

WP0, then WP1 and WP3 (foundation for load and distance), then WP2 and WP4, then WP5 (the biggest
authored set; start its modelling early in parallel), with WP6 to WP10 in parallel by subagents that
own disjoint files, then WP11 to WP14, then WP15. Astra proposes the subagent split and file
ownership in its first reply.

## Review

Fable reviews each package on its evidence and either accepts it or returns a concrete list. A
package is not done until accepted. Codex commits verified tranches; fable reviews them after landing.
