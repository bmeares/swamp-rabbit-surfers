# Trolley stop placement (for the world_builder.gd owner)

`trolley_stop.glb` / `trolley_stop_lod1.glb` live in `game/assets/v2/vehicles/`, not `props/`, so `_prop_node()` will not find them. They share the `trolley_*` atlas. The origin is the post base; -Z faces the road. Markers: `sign`, `light` (lantern, `_emissive` at night), `board_point` (1.2 m toward the road).

The stops are computed at runtime in `game/crowd/trolley.gd` `setup()`: one every 300 m along the Main St out-and-back line, named after the nearest landmark. `trolley.stop_points()` returns `[kerb_xz: Vector2, road_forward: Vector2, name: String]` per stop. The kerb point is 5.0 m right of the centreline, on the trolley's door side. The world builds before the crowd, so call this once the crowd is set up. For example, in `main.gd`, right after the Crowd node's setup returns: `world.place_trolley_stops(get_node("/root/Crowd").trolley)`.

Add this to world_builder.gd:

```gdscript
const TROLLEY_STOP := "res://assets/v2/vehicles/trolley_stop%s.glb"
const TROLLEY_GEO = preload("res://crowd/geo.gd")

# Heritage TROLLEY STOP signs at the crowd trolley's real stops (crowd/trolley.gd stop_points()).
func place_trolley_stops(trolley: Node) -> void:
	if server or not _has(TROLLEY_STOP % ""):
		return
	for sp in trolley.stop_points():
		var xf := _facing_xf(sp[0], -TROLLEY_GEO.right(sp[1]))  # sign front (-Z) looks from the kerb to the road
		var node := Node3D.new()
		node.name = "trolley_stop_%s" % str(sp[2]).to_snake_case()
		node.transform = xf
		add_child(node)
		for suf in ["", "_lod1"]:
			var inst: Node3D = load(TROLLEY_STOP % suf).instantiate()
			for m: GeometryInstance3D in inst.find_children("*", "GeometryInstance3D", true, false):
				m.visibility_range_begin = 0.0 if suf == "" else 60.0
				m.visibility_range_end = 60.0 if suf == "" else 250.0
			node.add_child(inst)
			_dress("trolley_stop", xf, inst, TROLLEY_STOP % suf)  # night emissive + marker anchors
		var body := StaticBody3D.new()  # post collider
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.06
		cap.height = 2.9
		cs.shape = cap
		cs.position.y = 1.45
		body.add_child(cs)
		node.add_child(body)
```

The kerb is on the `+GEO.right(f)` side, the same side as the trolley's lane offset and its front door (+X).

Expected result: about 18 stops, one sign 5 m off the centreline at each, facing the road. The trolley's front door (curb side, +X) stops beside each sign.

If the owner would rather have the trolley place its own signs, that is a ten-line addition to `trolley.gd setup()` using the same loop. Ask the coordinator first, since the placement was assigned to world_builder.
