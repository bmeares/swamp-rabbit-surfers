# Road / sidewalk seams around a few centres: raised sidewalk triangles inside a carriageway polygon (must be 0), sidewalks
# floating over the terrain, crosswalk height over the road under it. Run from game/:
#   godot --headless --path . -s ../tools/probe_path_seams.gd -- [--at=x,z;x,z] [--report=PATH]
extends SceneTree

var world: Node3D
var report := {}

func _tris(mesh: MeshInstance3D, rect: Rect2) -> Array:
	var out := []
	var box: AABB = mesh.global_transform * mesh.mesh.get_aabb()
	if not rect.intersects(Rect2(box.position.x, box.position.z, box.size.x, box.size.z)):
		return out
	for s in mesh.mesh.get_surface_count():
		var arr: Array = mesh.mesh.surface_get_arrays(s)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var ix = arr[Mesh.ARRAY_INDEX]
		var has_ix: bool = ix != null and ix.size() > 0
		var n: int = ix.size() if has_ix else vs.size()
		for i in range(0, n - 2, 3):
			var a: Vector3 = mesh.global_transform * vs[ix[i] if has_ix else i]
			var b: Vector3 = mesh.global_transform * vs[ix[i + 1] if has_ix else i + 1]
			var c: Vector3 = mesh.global_transform * vs[ix[i + 2] if has_ix else i + 2]
			var ctr := (Vector2(a.x, a.z) + Vector2(b.x, b.z) + Vector2(c.x, c.z)) / 3.0
			if rect.has_point(ctr):
				out.append([a, b, c])
	return out

func _in_road(p: Vector2) -> float:  # how deep p sits inside a registered carriageway polygon (m), 0 when outside
	var best := 0.0
	for id: int in world._walk_road_grid.get(world._gcell(p), []):
		var rec: Array = world._walk_road_polys[id]
		var poly: PackedVector2Array = rec[0]
		if rec[1].has_point(p) and Geometry2D.is_point_in_polygon(p, poly):
			var d := INF
			for i in poly.size():
				d = minf(d, p.distance_to(Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()])))
			best = maxf(best, d)
	return best

func _one(c: Vector2) -> Dictionary:
	world.terrain.cam.global_position = Vector3(c.x, world.ground_y(c) + 3.0, c.y)
	world.terrain.stream(c)
	world.stream([c], -1.0)
	world.update_colliders([world.terrain.cam.global_position])
	return {}

func _initialize() -> void:
	world = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	world.set_physics_process(false)
	var centres := [Vector2(213, -593), Vector2(-238, -421), Vector2(1100, -300)]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--at="):
			centres = []
			for part in arg.trim_prefix("--at=").split(";"):
				var v := part.split(",")
				centres.append(Vector2(float(v[0]), float(v[1])))
	var bad_at := []
	var total := {"walk_tris": 0, "walk_in_road": 0, "worst_depth_m": 0.0, "floating": 0, "worst_float_m": 0.0, "crosswalk_tris": 0, "crosswalk_max_over_road_m": 0.0}
	for c: Vector2 in centres:
		_one(c)
		for f in 6:
			await physics_frame
		var rect := Rect2(c - Vector2.ONE * 120.0, Vector2.ONE * 240.0)
		var tris := []
		for m: MeshInstance3D in world.find_children("*", "MeshInstance3D", true, false):
			if m.mesh and m.name.begins_with("streets"):
				tris.append_array(_tris(m, rect))
		for t in tris:
			var ctr := (Vector2(t[0].x, t[0].z) + Vector2(t[1].x, t[1].z) + Vector2(t[2].x, t[2].z)) / 3.0
			var y: float = (t[0].y + t[1].y + t[2].y) / 3.0
			var over: float = y - world.terrain.height(ctr.x, ctr.y)
			if not (world._bridge_probe(ctr, 1.0) as Array).is_empty():
				continue  # the deck's own ribbon (profile + Y.roads, not the terrain + 0.16 of a walk)
			if over > 0.11 and over < 0.26:  # a raised walk (Y.sidewalk 0.16, Main St's 0.17, + 0.055 inside the Falls district)
				total.walk_tris += 1
				var depth := _in_road(ctr)
				if depth > 0.05:
					total.walk_in_road += 1
					total.worst_depth_m = maxf(total.worst_depth_m, depth)
					if bad_at.size() < 14:
						bad_at.append("in_road (%.1f,%.1f) depth %.2f y %.3f" % [ctr.x, ctr.y, depth, y])
				if over > 0.25:
					total.floating += 1
					total.worst_float_m = maxf(total.worst_float_m, over)
					if bad_at.size() < 14:
						bad_at.append("floating (%.1f,%.1f) over %.3f" % [ctr.x, ctr.y, over])
			elif over > 0.045 and over < 0.075:  # crosswalk ribbons (Y.roads + 3 cm)
				total.crosswalk_tris += 1
				total.crosswalk_max_over_road_m = maxf(total.crosswalk_max_over_road_m, over - float(world.Y.roads))
	report = total
	print("PATH_SEAMS ", total)
	for l in bad_at:
		print("PATH_SEAMS   ", l)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			var f := FileAccess.open(arg.trim_prefix("--report="), FileAccess.WRITE)
			if f:
				f.store_string(JSON.stringify(total, "\t"))
	var ok: bool = int(total.walk_in_road) == 0
	print("PASS" if ok else "FAIL")
	quit(0 if ok else 1)
