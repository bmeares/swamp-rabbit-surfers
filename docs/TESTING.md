# Testing without touching shipped data

Checks have overwritten shipped data twice:
- b35: `tools/check_all.sh`'s osm step regenerated `game/data/*.json` and reset 258 `.import` size limits to 1024.
- b36: `tools/check_focus.py` called `focus.build()`, which rewrote `game/data/focus.json` and `data/geo/focus.geojson`.

Since b36, checks can't do that. The rules are below.

## Rules

1. **A check is read-only.** It may write only to:
   - a temp dir (`mktemp`, `/tmp/...`)
   - `build/` (stills, reports)
   - `user://` under a temporary `XDG_DATA_HOME`

   It never writes to `game/`, `data/`, an `.import` file, `project.godot`, `export_presets.cfg`, the launch caches (`game/data/bootstrap`) or the player's real `user://`.
2. **A check that needs a generator's output** runs the generator on a scratch copy and diffs the result against the shipped files. It reports differences and never copies them back. Two tools do this:
   - `tools/dry_run_build.sh`
   - `tools/check_osm_sandbox.sh`
3. **A real data build is explicit.** Every generator that rewrites shipped data refuses to run without `--write` (or `SRS_ALLOW_DATA_WRITE=1`). When it does run, it lists the files it rewrote, added or removed under game/data, data, game/assets and game/world. The gate is in `tools/srs_write_gate.py` for Python generators. `compact_launch_cache.gd` and `author_compact_corridor.gd` have the same gate (pass `-- --write`).
4. **Shipped data is the reference.** Several shipped files carry hand edits or compaction passes that a raw regeneration does not reproduce:
   - `focus.json` has the Paris Mountain connector corridor added by hand.
   - `buildings.bin` has been compacted.
   - the `.import` size limits come from the shrink pass.

   So a dry run that differs from shipped data is information, not a failure.

## The guard

`tools/with_data_guard.sh [--policy=strict|import] [--write] [--restore] -- CMD ...` works in three steps:

1. **Snapshot.** `tools/data_guard.py` hashes these files and makes reflink copies of them under `build/.data-guard/<stamp>/` (instant on this XFS disk):
   - game/data
   - data
   - every `.import` file
   - project.godot and export_presets.cfg
   - the json saves in `~/.local/share/godot/app_userdata/Swamp Rabbit Surfers`

   It also records the size and time of every file in `game/.godot/imported` and in `game/`.
2. **Run** CMD inside `bwrap` with read-only mounts, so a write fails with `Read-only file system`:
   - **strict** (the default): all of `game/` except `game/.godot`, plus `data/` and the real user dir.
   - **import**: `game/data`, `data/`, `project.godot`, `export_presets.cfg` and the user dir. The rest of `game/` stays writable so `godot --import` can import edited sources. `.import` files are hashed rather than mounted read-only, because Godot rewrites them when it reimports.

   `XDG_DATA_HOME` gets a fresh `/tmp/srs-data.*` dir if it's unset.
3. **Compare.** Any guarded file the run changed fails the run (exit 1). The output lists the files and the restore command:
   `python3 tools/data_guard.py restore build/.data-guard/<stamp> --flagged` (or name the files).
   - A change in a read-only area can't have come from the run. It's another agent's live edit, so it's reported as `changed OUTSIDE this run` and never restored.
   - The import cache counts as reset if an artifact in `game/.godot/imported` was rewritten or removed while its `.import` file and source were both unchanged. That fails the run too. To fix it, restore the `.import` files, then run `cd game && godot --headless --import`.
   - `--restore` restores the flagged files automatically, but only when the read-only mounts were active. Without them, the guard can't tell this run's writes from another agent's.

Without bwrap (the Mac), there are no read-only mounts and only the compare runs. `SRS_GUARD_NO_BWRAP=1` simulates that.

Snapshots of failed runs are kept in `build/.data-guard/` (it's gitignored). Delete them when you're done.

## tools/check_all.sh

- Takes `/tmp/srs-checkall.lock` itself. Set `SRS_CHECKALL_LOCKED=1` if you already hold it. Never run two suites at once.
- Snapshots once, then runs every step through `with_data_guard.sh --no-snapshot`. The `assets` step uses `--policy=import` and every other step uses `strict`. It compares at the end, and also on an early exit or an interrupt.
- Prints `== data_guard: PASS` or `== data_guard: FAIL (snapshot kept in ...)`. `SRS_CHECK_RESTORE=1` restores what the suite changed.
- Unsets `SRS_ALLOW_DATA_WRITE`, so no generator can write even if your shell exported it.
- The osm step is opt-in (`SRS_CHECK_OSM=1`) and runs on a scratch copy.
- check_assets runs `dedupe_textures.py` / `texture_imports.py` with `--check` only.
- Other options: `SRS_CHECK_CONTINUE=1`, `SRS_CHECK_ONLY="a b"`, `SRS_KNOWN_FAIL` (default `jank`).

## A single check

```sh
tools/with_data_guard.sh -- sh -c 'cd game && godot --headless --path . -s ../tools/check_ui.gd'
tools/with_data_guard.sh -- python3 tools/check_focus.py
```

If you run a Godot check directly instead, always give it its own user dir: `XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX)`. Many checks back up, overwrite and "restore" `user://save.json` and `settings.json`, and the game itself saves as it plays. The real user dir still holds fixtures from old unisolated runs, such as `b28_*_fixture.json` and `lifestyle_test.json`. On the Mac, use `tools/mac_isolated_run.sh`.

## A real data build

```sh
python3 tools/osm/osm_to_world.py --write                 # or: SRS_ALLOW_DATA_WRITE=1 python3 tools/osm/osm_to_world.py
tools/with_data_guard.sh --write -- python3 tools/bake_launch_cache.py   # lists every guarded file it changed
tools/dry_run_build.sh tools/build_parking.py              # first: what WOULD change (scratch copy, repo untouched)
tools/dry_run_build.sh --with=game/assets/v2/landmarks tools/osm/path_grade.py
```

Before a real build:
- Check that no other agent owns the files it writes.
- Diff the result.
- Never run a whole-world regeneration (`osm_to_world.py`) over shipped data unless main asks for one, because it drops the hand passes listed in rule 4.

These generators are gated: they need `--write` or `SRS_ALLOW_DATA_WRITE=1`.

- **World and geo:** `tools/osm/osm_to_world.py` and `tools/osm/path_grade.py`. Inside these, `focus.build()` writes only when called with `write=True`.
- **Places and routes:** `build_parking.py`, `build_story_routes.py`, `build_map_focus_mask.py`, `build_falls_district.py`, `build_tree_points.py`, `bake_landmark_bounds.py`, `trail_paint.py`.
- **Missions and story content:** `build_world_missions.py`, `build_b27_activities.py`, `build_b30_games.py`, `build_b32_lore.py`, `content/build_parks.py`, `content/build_restaurants.py`, `content/patch_b33_missions.py`, `content/patch_b35_story.py`. Re-running one of these old patchers would overwrite the content team's live edits.
- **Launch caches:** `bake_launch_cache.py` (which passes the gate on to `compact_launch_cache.gd`), `rekey_launch_cache.py`, `compact_launch_cache.gd`.
- **Textures and imports:** `texture_imports.py` and `dedupe_textures.py`, unless run with `--check`. Also `textures/build_textures.py` and `textures/aerial_palette.py`.
- **County layers:** `bwg/export_{aerial,canopy,elevation,layers,trees}.py`, `bwg/handoff_world_builder.py`, `fetch_aerial_z17.py`.
- **Audio:** `audio/{synth,music_synth,import_field,build_mission_music,build_concert_chart}.py`.
- **Scenes:** `author_compact_corridor.gd`.
