# b36 common rules (all four agents read this)

Project: Swamp Rabbit Surfers, Godot 4.7.2 Greenville exploration game ("A Short Hike / MySims / Animal Crossing for Greenville"). Repo /home/bmeares/projects/swamp-rabbit-surfers, game in game/. Nothing is committed; do NOT commit, do NOT git checkout/reset/stash anything.
Godot: ~/.local/bin/godot (headless only on this Linux box). Visual checks: Mac Mini via `ssh mac` (M1, Metal) — take the lock with `mkdir /tmp/srs-mac.lock` (rmdir when done; wait/poll if held), and on the Mac move `~/Library/Application Support/Godot/app_userdata/Swamp Rabbit Surfers/` aside per run (XDG_DATA_HOME is ignored there) and restore it after. On Linux every headless Godot run gets `XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX)`. Never run tools/check_all.sh while another agent is (use `mkdir /tmp/srs-checkall.lock`). Check `pgrep -fa godot` for orphans you started and kill them.
Read docs/CHECKPOINT-b34-cutscenes.md and docs/CHECKPOINT-b33-*.md for recent context as needed.

Agents running at the same time: HOME, SOCIAL, SEASONS, FIXES. Each owns specific files (see your brief). Do not edit files owned by another agent. game/main.gd is SHARED: only small additive edits, re-read the region right before each Edit, never rewrite or reformat it. Keep every file parseable between saves (other agents are running checks).
Do NOT touch project.godot or export_presets.cfg (release agent does versions). Do NOT run tools/check_all.sh's osm step or anything that regenerates game/data/*.json or resets .import files — b35's check run clobbered shipped data (FIXES is making the suite safe; until FIXES's checkpoint says so, run individual checks only). Only FIXES may rebake launch caches.

Context: 2.14.0 (b35) just shipped. Read docs/CHECKPOINT-b35-integration.md and docs/CHECKPOINT-b35-release.md first; others b35 checkpoints as needed. Existing systems to reuse, not duplicate: Rabbit Bucks currency (rabbit_tokens.gd / lifestyle.gd / ride_store.gd), story_state group (is_free_exploration, story_complete, active_mission_summary), rabbit_ears + secrets groups (game/explore/), photo_mode.gd, journal.gd, collection_screen.gd (Secrets tab), events.gd calendar, festival closures.

Ownership this round:
- HOME: new game/home/* (+ its own data json there), game/ui/ride_store.gd (to add a furniture/decor section if useful), new UI files under game/home/.
- SOCIAL: game/content/* (all of it), game/data/content/*.json, data/activities/*, data/npc/*, game/ui/conversation.gd, journal.gd, photo_mode.gd, postcards.gd, mission_complete.gd, cutscene_player.gd.
- SEASONS: game/events/*, game/explore/* (shortcut gates live here), game/interact/*, game/weather/*.
- FIXES: game/world/*, game/crowd/*, game/debug/*, tools/*, assets-src/*, game/assets/* character/building glbs + import cache, launch caches, game/ui/* other than the files listed above (hud, map_screen, collection_screen, menus, info_cards, etc.), game/player/*.
Anything you need in another owner's file: call it defensively via groups, and put the exact hook request in your checkpoint under "Hooks for <OWNER>". game/main.gd is shared: tiny additive edits, re-read before each Edit.
Collection screen is FIXES-owned: HOME/SOCIAL/SEASONS expose data via a group method `collection_sections() -> Array[{title, rows:[{label, value, done}]}]` on a node in group "collection_provider"; FIXES renders every provider as a tab/section.

Quality: calm, beautiful, relaxing; real Greenville facts only (no impersonating real private people; real public figures already in the game are fine); keyboard + controller/Deck + touch for everything; Steam Deck perf. Mac stills for every visual change.
Finish with docs/CHECKPOINT-b36-<agent>.md (changes, verification, stills paths, hooks, open issues). Final message: short summary + checkpoint path.

## Resume wave (after the 2026-10-05 pause)
Every b36 agent paused with an interim checkpoint (docs/CHECKPOINT-b36-*.md). Cross-agent leftovers are in docs/B36-PENDING-HOOKS.md. Resumed agents take over the same ownership as their predecessor, with these changes:
- DISTRICT now owns all of game/content/*, game/data/content/*.json, data/activities/*, data/npc/* (SOCIAL is done) except concert files. That includes applying the name-tag blur fix and the ice rink move from B36-PENDING-HOOKS.md.
- STAGE owns game/world/td_stage.gd, game/ui/concert_track.gd, game/content/story_concert.gd.
- CAMERA owns game/camera/* and the camera functions in player.gd.
- WARDROBE owns gear_visuals.gd, wardrobe/gear_preview UI, the rider/wardrobe glbs and the NPC builder plus NPC glbs.
- FIXES owns everything else in game/world, crowd, debug, tools, ui (other than the above and the HOME/SOCIAL UI files), the rest of player.gd, and the launch-cache rebake, which is the LAST thing it does, after main says all other model and world changes are final.
- Mac: always take `mkdir /tmp/srs-mac.lock` (on this Linux box) before using `ssh mac`; release promptly; batch your stills into one session. The Mac has no `timeout` command; use `gtimeout` if installed, or a background kill.
- Check every file you touch with `godot --headless --check-only` immediately after each save. A parse error in a file main.gd loads breaks everyone.

## Wrap-up wave (Sonnet, 2026-10-05 evening)
Bennett: "Wrap up the remaining work ... and push update." Finish only what's listed in your brief; no new features; keep changes small and safe. TESTSAFE's guard is live: generators need `--write` (or SRS_ALLOW_DATA_WRITE=1) and check_all.sh mounts game/ read-only. Don't run check_all.sh (the integration agent does). Run your own individual checks with a temp XDG_DATA_HOME. Ownership for this wave:
- W-WORLD: game/world/* (except td_stage.gd, unity_sign.gd), game/crowd/*, assets-src/* checks, the shortcut tree clearings via world_builder keep-outs.
- W-UI: game/ui/* (hud, map_screen, collection_screen, menus, touch_controls, controller_ui, etc.) and game/player/gear_visuals.gd plus the jetpack mount (wherever it lives in game/player).
- W-SEASONS: game/events/*, game/explore/*, game/interact/*, game/weather/*.
- W-STILLS: game/world/unity_sign.gd, game/camera/*, and Mac stills only for UNITY, camera and wardrobe.
- W-DISTRICT (later): game/district/*, game/content/*, content JSON.
