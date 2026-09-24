# Builds the tiled world headlessly and asserts every layer produced geometry; reports tile/node counts,
# collider streaming around a rider at the Liberty Bridge, and triangles within draw range of the bridge.
# Run: godot --headless --path game -s ../tools/check_world.gd
extends SceneTree

func tris(g: GeometryInstance3D) -> int:
	if g is MultiMeshInstance3D:
		return g.multimesh.mesh.get_faces().size() / 3 * g.multimesh.instance_count
	return g.mesh.get_faces().size() / 3 if g is MeshInstance3D and g.mesh else 0

# Headless (dummy renderer) MultiMesh AABBs and transforms read back empty; the builder tags each with its center.
func center(g: GeometryInstance3D) -> Vector3:
	if g is MultiMeshInstance3D:
		return g.get_meta("center")
	return g.global_transform * g.get_aabb().get_center()

func _initialize():
	var t := Time.get_ticks_msec()
	var w: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(w)  # _ready builds
	await process_frame
	var build_ms := Time.get_ticks_msec() - t
	var bad := 0
	var by_kind := {}
	var geo: Array = w.find_children("*", "GeometryInstance3D", true, false)
	for g in geo:
		var kind: String = g.name.rsplit("_", true, 2)[0] if g.get_parent().name.begins_with("tile_") else "other"
		by_kind[kind] = by_kind.get(kind, 0) + tris(g)
	for k in ["roads_residential", "roads_primary", "trail", "river", "parks", "water", "buildings"]:
		print("%-18s tris=%d" % [k, by_kind.get(k, 0)])
		bad += int(by_kind.get(k, 0) == 0)
	var glb: int = w.landmarks.values().filter(func(l): return l.get_child_count() and not l.get_child(0) is MeshInstance3D).size()
	var mmis := w.find_children("*", "MultiMeshInstance3D", true, false)
	var meshes := w.find_children("*", "MeshInstance3D", true, false)
	var shapes := 0
	for b in w.tile_bodies.values():
		shapes += b.get_child_count()
	print("build_ms=%d tiles=%d nodes_total=%d mesh_instances=%d multimesh_instances=%d tile_collider_bodies=%d shapes=%d" % [
		build_ms, w.tiles.size(), w.find_children("*", "", true, false).size(), meshes.size(), mmis.size(), w.tile_bodies.size(), shapes])
	print("landmarks=%d (glb=%d)" % [w.landmarks.size(), glb])
	print("storefront instances=%d %s" % [w.stats.get("storefronts", 0), w.stats.get("kit", [])])
	var fp: Node3D = w.landmarks.falls_park
	var lb: Node3D = w.landmarks.liberty_bridge
	var same: bool = fp.global_transform.is_equal_approx(lb.global_transform)
	print("falls_park xf == liberty_bridge xf: %s water_found=%s" % [same, w.stats.get("falls_water_found")])
	print("nature instances=%d props %s" % [w.stats.get("nature", 0), w.stats.get("props")])
	print("houses %s" % [str(w.stats.get("houses"))])
	print("mill modules %s wings per mill %s" % [str(w.stats.get("mill_modules")), w.mill_done])
	print("bridge spans %s" % [str(w.stats.get("spans"))])
	var ln: Node3D = w.landmarks.lanneau_norwood_funderburk_house
	var lglb: bool = ln.get_child_count() > 0 and not ln.get_child(0) is MeshInstance3D
	var fwd: Vector3 = -ln.global_transform.basis.z
	var to_road: Vector2 = w._road_dir(Vector2(ln.position.x, ln.position.z))
	print("lanneau_norwood_funderburk_house glb=%s heading_rot_y=%.3f front=%s road_dir=%s dot=%.2f" % [lglb, ln.rotation.y,
		Vector2(fwd.x, fwd.z).snappedf(0.01), to_road.snappedf(0.01), Vector2(fwd.x, fwd.z).dot(to_road)])
	bad += int(not lglb) + int(Vector2(fwd.x, fwd.z).dot(to_road) < 0.7) + int(w.mill_done.size() < 6) + int(str(w.stats.get("houses", "")).length() < 10)
	w.update_colliders([Vector3.ZERO])
	print("collider tiles active with a rider at the bridge: %d of %d" % [w.stats.collider_tiles_on, w.tile_bodies.size()])
	var near_on: int = w.stats.collider_tiles_on
	w.update_colliders([])
	bad += int(near_on == 0 or near_on > 16 or w.stats.collider_tiles_on != 0)
	# triangles drawn from a rider at the Liberty Bridge: within each node's visibility range and 500 m
	var cam := Vector3(0, 1.7, 0)
	var vis := 0
	var in_range := 0
	var near_kind := {}
	for g in geo:
		if not g.is_visible_in_tree():
			continue
		var d: float = cam.distance_to(center(g))
		var end: float = g.visibility_range_end if g.visibility_range_end > 0 else INF
		if d <= end:
			in_range += tris(g)
			if d <= 500:
				vis += tris(g)
				var k: String = g.name.rsplit("_", true, 2)[0] if g.get_parent().name.begins_with("tile_") else "landmark/other"
				near_kind[k] = near_kind.get(k, 0) + tris(g)
	print("tris drawn from Liberty Bridge (visibility ranges, no frustum culling): within 500 m=%d, all in range=%d, world total=%d" % [vis, in_range, geo.reduce(func(a, g): return a + tris(g), 0)])
	var top := near_kind.keys()
	top.sort_custom(func(a, b): return near_kind[a] > near_kind[b])
	print("  largest within 500 m: %s" % [str(top.slice(0, 6).map(func(k): return "%s=%d" % [k, near_kind[k]]))])
	bad += int(not same) + int(w.stats.get("nature", 0) == 0) + int(not w.stats.get("falls_water_found", false)) + int(mmis.is_empty())
	print("PASS" if bad == 0 else "FAIL")
	quit(bad)
