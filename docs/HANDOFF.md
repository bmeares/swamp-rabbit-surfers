# Handoff (release 2.70.0 / b112, December 2026)

Earlier September 2026 round-v3 coordination notes (`game-v3-build`, Godot 4.7.2, `tools/check_all.sh`) are superseded and kept in git history.

## Current state
- [2.70.0 notes](CHECKPOINT-b112-release.md) cover water and riding in Duck Derby, Party audio and gameplay, building contact and camera clearance, and Free Play trick goals. Recheck storefront spans after changing downtown buildings or terrain.
- **Ride together** — [2.69.0 notes](CHECKPOINT-b111-release.md) cover story roles, navigation, cottage controls, Party assists, Tonight, winter, audio and release staging.
- **Engine:** Godot 4.8 stable (pinned in `.godot-version`), ABI-7 updater (`game/update/updater.gd`).
- **Base-game boundary (do not modify under ABI 7):** `game/ui/icons.gd`, `game/ui/palette.gd`, `game/ui/ui_fonts.gd`, `game/update/`, `game/launcher/`, and `game/project.godot` (except `config/version`).
- **Party Mode:** `game/party/` (and its old checks, renders, and data) has been removed and replaced by `game/games/` (`show.tscn`), a standalone scene for up to 12 players on one screen, or online via room code for the six short games (Big Ball, Market Rush, Lily Pad Bump, Fort Fight, After Dark, Duck Derby). The Greenville Cup's three kart tracks (Swamp Rabbit Run, Main Street Dash, Falls Park Plunge) are local split-screen only.
- **City, story, and visuals:** See [CHECKPOINT-b110-release.md](CHECKPOINT-b110-release.md) for the 2.68.0 changes (new Party Mode, quieter story HUD, hands-on World Missions, Room to Grow play yard, errands, and refreshed parks/landmarks/Travelers Rest/trees/water) and [CHECKPOINT-b107-release.md](CHECKPOINT-b107-release.md) for the 2.67.x release procedure and Steam Deck graphics pipeline.

## Checks and release workflow
- **Release gate:** `tools/smoke/run_smoke.sh` (22 headless modules; see [TEST-SUITE.md](TEST-SUITE.md)). `tools/check_all.sh` is archived at `tools/archive/check_all.sh`.
- **Party checks:** `tools/party/play_check.sh` (all 9 games/tracks at 2, 8, and 12 guests), `tools/party/net_check.sh` (online relay round-trip), and `tools/check_party_door.gd` (title-to-party transitions).
- **Deep checks:** `tools/run_check.sh <check>` (each run uses an isolated `XDG_DATA_HOME`).
- **US English guard:** `python3 tools/check_us_locale.py`.
- **Website & hosting unit tests:** `python3 deploy/tests/test_release_hosting.py`.
- **Bakes and release publishing:** See [CHECKPOINT-b107-release.md](CHECKPOINT-b107-release.md) and [deploy/RELEASES.md](../deploy/RELEASES.md). Prepared city tiles are built by `tools/bake_city_tiles.gd` (`game/world/city_tile_seed.gd`), not the removed party-tile scripts. After `tools/bake_greenville_walks.gd` or `tools/bake_civic_paths.gd`, run `godot --headless --path game -s ../tools/replant_beds.gd -- --write`.

## Open items
- Browser edition (`/play/`) is older than the native downloads and lacks 2.66–2.70 features.
- Houses outside downtown and Hampton-Pinckney still use the neighborhood kit.
- Sitting at a picnic bench, the back of a skirt still dips slightly into the seat.
- `assets-src/asset_manifest.json` still needs updates for models added or rebuilt in December 2026 (new `game/games/art/`, `game/content/`, `game/assets/v3/`, and rebuilt `game/assets/v2/landmarks/`).

## Standing rules (public repository)
- Never commit private photos, personal save paths, local machine credentials, or the name of Bennett's wife.
- Lines spoken by real people are only shortened or reordered, never rewritten or invented; nothing may imply an endorsement by a real person or business.
- Use US English in all player-facing text and docs.
- Data sources and third-party licenses are recorded in [DATA_SOURCES.md](DATA_SOURCES.md) and [ATTRIBUTION.md](ATTRIBUTION.md).
- Source-only repository: large binary sources and generated bakes stay outside git; see [README.md](../README.md) and [CHECKPOINT-b107-release.md](CHECKPOINT-b107-release.md) for regeneration commands.
