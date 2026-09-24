# Swamp Rabbit Surfers — design and stack

Open-world Greenville, SC. Walk, bike, skate or pedal a trishaw around a
stylized low-poly city; earn Rabbit Bucks in mini-games at landmarks; upgrade
your wheels. Inspiration: Thrillville (hub world + mini-games) and GTA (sandbox
city, but bikes not cars). Multiplayer from v1.

## Decisions (2026-09-24, with Bennett)

| Topic | Decision |
|---|---|
| Engine | Godot 4.7.2 (GDScript). Exports: Linux, macOS, Windows, Android, iOS (iOS built on a Mac). Web export is a bonus, not a target. |
| Art | Low-poly, flat-shaded, stylized. One shared palette atlas texture, no PBR maps. |
| World | Real street network from OpenStreetMap, hand-modeled landmarks placed at real coordinates. |
| Scale | Hubs at 1:1 (downtown + Unity Park + Fluor Field; Travelers Rest; Furman). Swamp Rabbit Trail corridors between hubs compressed 4:1. Paris Mountain reached by fast travel from Furman. |
| Multiplayer | Godot high-level multiplayer (ENet). Dedicated headless Linux server (this box has 40 cores, no GPU, fine for hosting). Clients own their rider position; server owns economy and mini-game results. `# ponytail: client-authoritative movement, add server reconciliation only if cheating matters` |
| Progression | Wheels: walk → bike → ebike. Cosmetic/alt: inline skates, trishaw (Cycling Without Age, Unity Park / Roger C. Peace Adaptive Sports Center). Currency: Rabbit Bucks from mini-games. |
| Save | Local file per player for v1; server-side later. |

## Coordinate system (both agents must agree)

- World origin: center of the Liberty Bridge, 34.84545 N, -82.40113 W. X = east, Z = south (Godot is Y-up, -Z forward), meters.
- `tools/osm/` (Python, stdlib + one Overpass fetch) turns OSM into `game/data/world.json`: roads, trail, river, building footprints, parks, plus the hub/corridor compression. A Godot `@tool` script builds the meshes from it.
- Landmarks live in `game/data/landmarks.json`: id, name, lat, lon, heading, model path. The same id names the glb.

## Landmark list (v1 priority order)

1. Rider + wheels: walking rider, bike, ebike, inline skates, trishaw (with passenger seat).
2. Liberty Bridge, Falls Park, Reedy River falls.
3. Rusty the Rabbit statue and Unity Park (playgrounds, the trail bridges).
4. Swamp Rabbit Cafe and Grocery.
5. Main St downtown: storefront blocks (modular facades), Peace Center, Hyatt, the Max Heller statue and the other bronze statues (Shoeless Joe, Joel Poinsett, Charles Townes, Sterling High, etc.).
6. Fluor Field. Sirrine Stadium.
7. Hughes Main Library, Children's Museum of the Upstate, Upcountry History Museum, Greenville County Museum of Art, Sigal Music Museum, Cultural Corridor.
8. Springer Street Tunnel under Church St (easter egg).
9. Hampton Station. Textile Crescent mills: Judson, Poe, Union Bleachery, Brandon, Woodside, Monaghan, Dunean, Mills Mill, American Spinning, Huguenot.
10. Downtown Travelers Rest (Main St strip, Trailblazer Park), Furman (bell tower, lake), Paris Mountain State Park (lake, trails).
11. Neighborhood houses (modular kit) and the Lanneau-Norwood-Funderburk House.

## Mini-games (v1)

- Trail time trial (checkpoints along the SRT).
- Cafe delivery (Swamp Rabbit Cafe → addresses, timer).
- Trishaw rides at Unity Park (pick up passenger, smooth ride score).
- Bronze statue photo hunt downtown.
- Fluor Field: catch fly balls on a bike in the outfield.

## Repository layout and ownership

```
game/                 Godot project (Claude implementer)
game/assets/models/   exported .glb from Blender (Codex)
game/data/            world.json, landmarks.json (implementer writes, Codex reads)
blender/              .blend sources (Codex)
tools/osm/            OSM → world.json (implementer)
docs/                 this file + asset spec
```

Codex writes only `blender/` and `game/assets/models/`. The implementer does
not touch those. Coordination goes through the agent mailbox
(`.claude/mailbox/game-v1/`, agents `fable` and `codex`).
