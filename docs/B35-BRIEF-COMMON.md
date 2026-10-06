# b35 common rules (all four agents read this)

Project: Swamp Rabbit Surfers, Godot 4.7.2 Greenville exploration game ("A Short Hike / MySims / Animal Crossing for Greenville"). Repo /home/bmeares/projects/swamp-rabbit-surfers, game in game/. Nothing is committed; do NOT commit, do NOT git checkout/reset/stash anything.
Godot: ~/.local/bin/godot (headless only on this Linux box). Visual checks: Mac Mini via `ssh mac` (M1, Metal) — take the lock with `mkdir /tmp/srs-mac.lock` (rmdir when done; wait/poll if held), and on the Mac move `~/Library/Application Support/Godot/app_userdata/Swamp Rabbit Surfers/` aside per run (XDG_DATA_HOME is ignored there) and restore it after. On Linux every headless Godot run gets `XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX)`. Never run tools/check_all.sh while another agent is (use `mkdir /tmp/srs-checkall.lock`). Check `pgrep -fa godot` for orphans you started and kill them.
Read docs/CHECKPOINT-b34-cutscenes.md and docs/CHECKPOINT-b33-*.md for recent context as needed.

Agents running at the same time: STORY, UI, WORLD, EXPLORE. Each owns specific files (see your brief). Do not edit files owned by another agent. game/main.gd is SHARED: only small additive edits, re-read the region right before each Edit, never rewrite or reformat it. Keep every file parseable between saves (other agents are running checks).
Do NOT touch project.godot (except nothing — release agent does version), export_presets.cfg, or launch caches. Don't rebake caches; if your change needs a world cache rebake, say so in your checkpoint.

Cross-agent interfaces (implement your side; call the other side defensively with get_tree().get_first_node_in_group / call_group so it's a no-op if absent):
- EXPLORE provides a node in group "rabbit_ears" with: grant(source_id: String) -> void (idempotent; shows "You found a Swamp Rabbit ear! N/14" toast), count() -> int, max_hops() -> int.
- STORY calls get_tree().call_group("rabbit_ears", "grant", quest_id) when each story mission completes (6 story missions → 6 ears; EXPLORE places the other 8 ears in the world/store so the total is 14).
- STORY provides on its content/story node (group "story_state") : is_free_exploration() -> bool (true when no mission is actively running, no minigame, no cutscene, no conversation), story_complete() -> bool, active_mission_summary() -> Dictionary {title, giver, objective, step_text, progress} or {} if none. UI uses these for info-card gating and the map mission card.
- EXPLORE provides group "secrets" node with neighborhood_progress() -> Dictionary {neighborhood_name: [found, total]} and map_markers() -> Array of {pos: Vector3, kind: String, label: String} for revealed hints. UI's map_screen draws these if present.
- Rabbit Bucks: use the existing currency code (grep rabbit_tokens.gd / lifestyle.gd / ride_store.gd); don't create a second currency.

Quality: this is a calm, beautiful, relaxing game; fix what players notice; Greenville facts must be accurate (real places/businesses only). Steam Deck/controller, touch (mobile), and keyboard all must work for anything you add.
Finish with docs/CHECKPOINT-b35-<agent>.md: what changed (files), how verified (headless + Mac stills paths), anything needing cache rebake, open issues. Your final message: short summary + checkpoint path.
