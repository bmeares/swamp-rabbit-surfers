# Handoff (release 2.73.0 / b115 live, December 2026)

Earlier September 2026 round-v3 coordination notes (`game-v3-build`, Godot 4.7.2, `tools/check_all.sh`) are superseded and kept in git history.

## Current state
- [2.73.0 notes](CHECKPOINT-b115-release.md) (live on GitHub and `swamprabbitsurfers.com`) cover the Swamp Rabbit Trail Green Line extension across the Verdae Pedestrian Bridge, Laurel Creek Bridge, I-85 underpass and CU-ICAR to Millennium Boulevard; Laurens, Haywood, Woodruff and Pete Hollis crossings; open-channel Reedy River bridges at Westfield Street, West Blue Ridge Drive and Sulphur Springs Road; downtown plazas (ONE City Plaza, Poinsett Plaza with Il Porcellino, Camperdown), Gather GVL, South Carolina Children's Theatre, Shoeless Joe Jackson Museum, Kroc Park & Tennis Center, McPherson Park, Legacy Park, Trailblazer Park, Gateway Park TR, Furman's Place of Peace & Rose Garden, Conestee Nature Preserve, Paris Mountain's CCC Lake Placid district, 163 matched reference viewpoints, and native-focused website/route updates.
- [2.72.0 notes](CHECKPOINT-b114-release.md) (live on GitHub and `swamprabbitsurfers.com`) cover the permanent Trail flower vase cottage keepsake, warmer tomato/wildflower reactions for invented neighbors, Colors-tab Undo receipts, restored South Hudson Street (`way 421540033`) and south-abutment grading, Willard Street bridge traffic and stop-sign compliance, unlocked 25-neighborhood residential and church architecture variety, winter snow on `WebTerrain`, seamless uncached browser finale tour pre-streaming (0.32 s max gap), 3D-aware South Main bridge / TD Stage / Dogwood Lane guide routing, Tina's full trees-job closing line, desktop Map **Show all places** button, co-op `SUNK_Y` ground patch, serialized `prepare_connection_world()`, `check_web_stage.py` contract hardening, consolidated `check_online_sync.gd` / `check_save_recovery.gd` suites and Steam Deck A/B performance verification.
- [2.71.0 notes](CHECKPOINT-b113-release.md) (live on GitHub and `swamprabbitsurfers.com`) cover Greenville Cup rooftop choices and Party touch layouts, the updated cottage decorating drawer and Undo, Walt's tomato plant, pressed trail flowers and butterfly visits, two new original records and audio mix fixes, responsive map and menu layouts, character distance handoffs and seated poses, save recovery and co-op wallet synchronization, Cancer Survivors Park and Unity Park trail and river repairs, the rebuilt browser edition and the redesigned website.
- [2.70.0 notes](CHECKPOINT-b112-release.md) cover water and riding in Duck Derby, Party audio and gameplay, building contact and camera clearance and Free Play trick goals. Recheck storefront spans after changing downtown buildings or terrain.
- **Ride together** — [2.69.0 notes](CHECKPOINT-b111-release.md) cover story roles, navigation, cottage controls, Party assists, Tonight, winter, audio and release staging.
- **Engine** — Godot 4.8 stable (pinned in `.godot-version`), ABI-7 updater (`game/update/updater.gd`).
- **Base-game boundary (do not modify under ABI 7)** — `game/ui/icons.gd`, `game/ui/palette.gd`, `game/ui/ui_fonts.gd`, `game/update/`, `game/launcher/` and `game/project.godot` (except `config/version`).
- **Party Mode** — `game/party/` (and its old checks, renders and data) has been removed and replaced by `game/games/` (`show.tscn`), a standalone scene for up to 12 players on one screen, or online via room code for the six short games (Big Ball, Market Rush, Lily Pad Bump, Fort Fight, After Dark, Duck Derby). The Greenville Cup's three kart tracks (Swamp Rabbit Run, Main Street Dash, Falls Park Plunge) are local play only.
- **City, story and visuals** — See [CHECKPOINT-b110-release.md](CHECKPOINT-b110-release.md) for the 2.68.0 changes (new Party Mode, quieter story HUD, hands-on World Missions, Room to Grow play yard, errands and refreshed parks, landmarks, Travelers Rest, trees and water) and [CHECKPOINT-b107-release.md](CHECKPOINT-b107-release.md) for the 2.67.x release procedure and Steam Deck graphics pipeline.

## Checks and release workflow
- **Release gate** — `tools/smoke/run_smoke.sh` (22 headless modules, see [TEST-SUITE.md](TEST-SUITE.md)). `tools/check_all.sh` is archived at `tools/archive/check_all.sh`.
- **Party checks** — `tools/party/play_check.sh` (all 9 games and tracks at 2, 8 and 12 guests), `tools/party/net_check.sh` (online relay round-trip), `tools/party/check_cup.gd`, `tools/party/check_touch.gd` and `tools/check_party_door.gd` (title-to-party transitions).
- **Deep checks** — `tools/run_check.sh <check>` (each run uses an isolated `XDG_DATA_HOME`).
- **US English guard** — `python3 tools/check_us_locale.py`.
- **Manifest, website and hosting checks** — `python3 tools/check_december_manifest.py`, `python3 tools/check_landing_page.py` and `python3 deploy/tests/test_release_hosting.py`.
- **Browser edition** — `python3 tools/check_web_stage.py`, `python3 tools/check_web_shell.py`, `tools/run_check.sh check_web_runtime` and `bash game/web/export_web.sh`.
- **Bakes and release publishing** — See [CHECKPOINT-b107-release.md](CHECKPOINT-b107-release.md) and [deploy/RELEASES.md](../deploy/RELEASES.md). Prepared city tiles are built by `tools/bake_city_tiles.gd` (`game/world/city_tile_seed.gd`). After `tools/bake_greenville_walks.gd` or `tools/bake_civic_paths.gd`, run `godot --headless --path game -s ../tools/replant_beds.gd -- --write`.

## Open items
- Three legacy landmark catalogs and 322 manifest entries outside the four refreshed December 2026 folders still need separate review.

## Standing rules (public repository)
- Never commit private photos, personal save paths, local machine credentials, or the name of Bennett's wife.
- Lines spoken by real people are only shortened or reordered, never rewritten or invented; nothing may imply an endorsement by a real person or business.
- Use US English in all player-facing text and docs.
- Data sources and third-party licenses are recorded in [DATA_SOURCES.md](DATA_SOURCES.md) and [ATTRIBUTION.md](ATTRIBUTION.md).
- Source-only repository: large binary sources and generated bakes stay outside git; see [README.md](../README.md) and [CHECKPOINT-b107-release.md](CHECKPOINT-b107-release.md) for regeneration commands.
