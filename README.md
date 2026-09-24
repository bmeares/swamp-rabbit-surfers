# Swamp Rabbit Surfers

Open-world, low-poly Greenville, SC built from OpenStreetMap: walk, bike, ebike, skate or pedal a trishaw
along the Swamp Rabbit Trail, earn Rabbit Bucks in mini-games at real landmarks, multiplayer over ENet.

## Open it

1. Install Godot 4.7.2 (standard build, not .NET).
2. Godot Project Manager -> Import -> pick `game/project.godot`. The first import of `game/assets/models/` takes a minute.
3. Press F5 (main scene `main.tscn`): the start screen offers Offline, Host, Join (IP field).
4. Export: Project -> Export has Linux, Windows, macOS and Android presets (`game/export_presets.cfg`, `*.json` included).
   Install export templates from the editor first. iOS is built on a Mac.

## Controls

| Action | Keyboard | Gamepad | Touch |
|---|---|---|---|
| Pedal / brake | W / S or Up / Down | left stick up/down, RT / LT | left joystick |
| Steer | A / D or Left / Right | left stick left/right | left joystick |
| Switch wheels (owned only; all in debug builds) | Tab | Y / Triangle | Mode button |
| Use: statue photo, trishaw passenger, fast travel at a trail sign or landmark | F | X / Square | Use button |
| Focus the cafe shop (then A / click to buy) | E | A / Cross | tap a shop button |
| Debug free-fly camera (debug builds) | F1, then WASD, Q/E down/up, Shift fast, right-drag look | - | - |

## Mini-games (server awards the Rabbit Bucks)

- Unity Park trail time trial (3 checkpoints), Springer St tunnel secret stash, bronze statue photo hunt downtown.
- Swamp Rabbit Cafe: shop at the counter (bike 500, ebike 2000, skates 300, trishaw 800); deliveries start at the door.
- Fluor Field Fly Ball: ride into the outfield, catch 5 fly balls. Trishaw rides from the Roger C. Peace center.

## Multiplayer

- Dedicated server (headless, port 7777): `godot --headless --path game -- --server`
- Host and play: start screen -> Host. Others: start screen -> type the host IP -> Join. Open UDP 7777 on the host.
- Clients own their rider position; the server owns bucks and mini-game results. Saves are local (`user://save.json`).

## Checks

`tools/check_all.sh` runs every headless check in order and stops at the first failure:
OSM conversion, project load, export presets, asset hash lock (`blender/V1_SHA256SUMS`) + import
(fails on any drift or import warning), world build,
player modes, economy + mini-games, Fly Ball, and a server + client multiplayer session.
Each check can also run alone; its header comment has the command.

## Regenerate the world

`python3 tools/osm/osm_to_world.py` rebuilds `game/data/world.json` and fills landmark x/z/headings in
`game/data/landmarks.json`. It uses `tools/osm/cache/overpass.json` if present; delete that file to refetch
from Overpass. Map projection and trail compression are explained in `tools/osm/README.md`. A hand-set
`heading_deg` (non-zero, no `heading_auto`) in landmarks.json is kept on rerun.

## Repo layout and ownership

| Path | What | Owner |
|---|---|---|
| `game/` | Godot project: `main.gd`, `player/`, `world/world_builder.gd`, `data/` | implementer (Claude) |
| `game/assets/models/` | exported .glb assets | Codex |
| `blender/` | .blend sources, `asset_manifest.json`, `PALETTE.md` | Codex |
| `tools/` | OSM pipeline and headless checks | implementer (Claude) |
| `docs/` | `DESIGN.md` (decisions), `ASSET_SPEC.md` (Blender -> Godot contract) | coordinator (Fable) with Bennett |

Agents coordinate through `.claude/mailbox/game-v1/`.
