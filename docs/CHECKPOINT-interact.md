# Checkpoint: interactivity (game/interact/), 2026-09-25

## Done (uncommitted)
- `Interact` autoload (`game/interact/interact.gd`, registered in project.godot [autoload]). Inert under
  `--headless` unless a check sets `Interact.enabled = true`. It drives the rider through `parked` + `hold_clip`.
- field.gd + foliage_wind_disturb.gdshader: a 64x64 RGF disturbance field over 48 m that decays in 1.5 s, and a
  gusting season wind. Shader globals: `interact_disturb`, `interact_disturb_origin`, `interact_disturb_size`,
  `interact_wind`. The shader is swapped in at runtime on all `world.foliage_mats`; groundcover gets `flatten=1`.
  Rustle events are emitted.
- swim.gd: Reedy reaches, the Falls lower pool with a pushback current at the lip, world.json lakes, and Furman
  Lake (from `lakes.json`, drawn here). Wheels are parked at the bank and returned on exit. Also: dive, the
  climb_out clip, drips, splash and a ring decal. Codex clips are used, with the water plane at rider Y 0.
- glide.gd: launch points (Honor Tower deck, Liberty Bridge mast base, Paris Mtn summit, a 20 m drop within 30 m,
  G while falling more than 6 m). Thermals, ridge lift, flare. Uses Codex `paraglider_swamp_rabbit.glb` (rider root
  at seat + 0.12) and its LOD1. Map and travel menu are closed while gliding.
- loop.gd: Three Parks Loop (A* over trail lines, 2.2 mi). R toggles the dashed route line and map overlay. HUD
  shows distance and ETA for walk, bike and ebike. 50-buck checkpoints are paid in order only. 11 trail_sign
  wayfinding signs.
- touch.gd: F on a trunk shakes the tree: field pulse, leaves or blossoms, a grey_squirrel, and an acorn/pecan
  once per game day (`save.shaken`). Seats are read from `seat*` empties in gazebo/picnic_shelter (none exist yet).
- tools/check_interact.gd; the `run interact` line is appended to tools/check_all.sh.

## Last check run (run3)
shader, field, swim and lip passed. Earlier, run2 also passed glide, loop and shake. In run3, glide, loop and
shake did not complete: `res://world/wildlife.gd` (not ours) fails to parse at lines 290 and 375 (types of
`away` and `col` cannot be inferred), so main._start aborts at main.gd:206 before content and the HUD/map exist.

## Hooks for the core implementer
1. Permanent shader swap in world_builder._wind_mat:
   `m.shader = load("res://interact/foliage_wind_disturb.gdshader")`
   `m.set_shader_parameter("flatten", 1.0 if ["grass_cluster", "fern_cluster", "wildflowers", "river_cane"].any(func(g): return path.get_file().begins_with(g)) else 0.0)`
2. Server-side fast-travel block, main.busy(): `or (has_node("/root/Interact") and get_node("/root/Interact").glide.active)`
3. Audio: add `rustle` and `splash` events (synth.py + EVENT_DB). Until then play_event returns null.
4. Crowds and ambient cars: `add_to_group("disturbers")`, plus optional `set_meta("disturb_r", m)`.
5. Joined clients: add an any_peer award rpc on main (Interact.award only pays when econ has this peer).
6. The river has no carved channel: the terrain sits at the water surface, so a swimmer's body clips it.
   Carve about 1.5 m inside the 14 m river ribbon.
7. world.json water has no Furman Lake. Add BWG water.geojson named lakes to the OSM pipeline, then drop lakes.json.
8. Tree F also picks a hammock tree (content.tree_use). Consider calling `Interact.touch.shake(i)` from there instead.
9. Pre-existing issue: move_and_slide near Falls Park logs "Vector3 cannot be normalized" at player.gd:230, with
   Interact disabled too (falls collider).

## Next commands
`godot --headless --path game --quit` (0 script errors now)
`godot --headless --path game -s ../tools/check_interact.gd` (after wildlife.gd parses)
