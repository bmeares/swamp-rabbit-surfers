# Checkpoint: core implementer, round L (2026-09-25)

State: `godot --headless --path game --quit` reports 0 script errors. `tools/check_wildlife.gd` PASS.
The full `tools/check_all.sh` was NOT re-run after the round L edits (budget stop).

## Done in round L
- Wildlife (`game/world/wildlife.gd`, created by `main._start()`): 24 birds (blue jay / cardinal / mockingbird)
  perched in willow oaks and red maples within 60 m, hopping between trees, all gone at night; the 4 nearest
  perched birds carry Audio's bird bed; mallards on the Reedy (drifting) and Furman lake; one heron per 400 m of
  river that takes off within 8 m; squirrels in parks that run up the nearest tree; dogs on leashes for NPCs with
  hash(id) % 10 == 0; butterflies over wildflowers in spring and summer by day.
  Check `tools/check_wildlife.gd` (added to check_all): spring 07:00 near Unity Park = 24 birds, 5 mallards,
  1 heron, 6 squirrels, 5 dogs; 09:00 adds 13 butterflies; 23:00 = 0 birds, crickets bed 0.30; heron flies off.
- Storefront-profile lots: the real storefront tiler runs on each lot's own street frontage
  (`world_builder._house`, "storefront_tiled" in house_counts); the storefront_brick_2f stand-in stays only
  where no frontage takes a module.
- Sibling hooks applied: Events/Net autoloads in project.godot; osm_to_world CONTENT adds events,
  events_content, lore; content.market_open() -> Events.is_active("saturday_market"); content.event() calls
  Events.step(); content.commit() hands state to the server on co-op clients; st() falls back to main.save;
  player Sync adds hold_clip; main.gd time trial and delivery call Net.race_started / race_finished; delivery
  targets are seeded from Net.crowd_seed; main.custom_delivery(id, from, to[]) for events_content deliveries;
  the old `run multiplayer` line is removed from check_all.sh (check_net.sh runs it).

## Not done (next session)
1. Crowd hooks: main.gd `_process`, before the content.use branch:
   `elif p and Input.is_action_just_pressed("use") and get_node("/root/Crowd").use(p): pass`;
   map screen call button -> `Crowd.open_phone()`; content.spawn_npcs() first loop line:
   `if n.id.begins_with("cab_") or n.id == "trolley_driver": continue`;
   osm_to_world CONTENT add ("npc", "rides"); export bike_lanes x/z into places.json.
2. Weather hooks: autoload `Weather="*res://weather/weather.gd"` before Events/Net; shader_globals
   weather_wetness / weather_fog / weather_overcast / weather_snow; env.gd _update() fog, overcast and snow
   from Weather; wetness in the road / sidewalk / trail materials (they are ORMMaterial3D today: switch them to a
   small shader, or scale albedo/roughness from env each frame); snow tint in the terrain and foliage.
3. Codex deliveries not placed yet: springer_street_tunnel glb (replace the procedural `_tunnel`, keep the coin
   and reverb), srt_truss_bridge_30m/_60m at SRT water crossings (+ thin rail colliders), trailhead_kiosk (F opens
   the map centred there), trail_gate_bollards at trail/road crossings, adaptive_sports_pavilion at
   roger_c_peace_center with spare trishaws in its bays, trishaw `seat` empty for passengers, liberty_bridge
   deck_line_a/b markers exposed to Events. Add all to tools/check_assets.gd.
4. Budget: house range is already 300 m on High (tighter than the asked 350); switch mid-century / townhouse
   LOD1s in when Codex's 5k files land (the `_kit_tiers` code picks `<module>_lod1.glb` automatically); re-run
   the estimate in check_world ("foliage tris drawn" + "non-foliage tris" lines).
5. README: playtest guide paragraph for crowds, swimming, gliding, events and co-op; known gaps.

## Exact next commands
```sh
cd /home/bmeares/projects/swamp-rabbit-surfers
godot --headless --path game --quit 2>&1 | grep -c "SCRIPT ERROR"      # expect 0
tools/check_all.sh                                                     # full suite, ~15 min
python3 tools/check_content.py
(cd game && godot --headless --path . -s ../tools/check_world.gd | grep -E "tris|PASS|FAIL")
```

## Suite state at 04:40 UTC (orchestrator run, after wind-down and before round M hooks)
osm..economy PASS; flyball FAIL (exit 1) and check_all stops there, so map/activities/ui/first_five/crowd/interact/events/weather/net/audio/wildlife are unverified. The core agent was stopped at the start of "all hooks and placements in one pass"; check for partial edits in main.gd, content.gd, env.gd, project.godot, world_builder.gd before anything else (git diff is not available for uncommitted history; compare against docs/CHECKPOINT-core.md claims). First command next session: `godot --headless --path game --quit` then `bash tools/check_all.sh`.
