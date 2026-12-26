extends SceneTree
## GODOT=... tools/run_check.sh check_building_walls
## Real Free Play parcels, shipped tile arrays and downtown scenes, with no full world bake.
var failed := 0
var rider := CharacterBody3D.new()

func _initialize(): run.call_deferred()

func check(ok: bool, label: String):
	print("BUILDING_WALL ", "PASS " if ok else "FAIL ", label)
	if not ok: failed += 1

func blocked(at: Vector3, outside: Vector2) -> bool:
	var normal := Vector3(outside.x, 0, outside.y).normalized()
	rider.position = at + normal
	var hit := rider.move_and_collide(-2.0 * normal)
	return hit != null and (rider.position - at).dot(normal) >= .18

func parcels(w):
	# Read just the parcel table from the same launch snapshot as the game.
	var dir := "res://data/bootstrap"
	var header: String = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("manifest.json"))).cache.qualities.Ultra.header
	var file := FileAccess.open(dir.path_join(header), FileAccess.READ)
	file.get_32()
	var raw := file.get_buffer(file.get_length() - 4)
	var refs: Dictionary = bytes_to_var(raw.slice(4).decompress(raw.decode_u32(0), FileAccess.COMPRESSION_ZSTD))
	var boxes: Dictionary = w._bc_dec(w._bc_part(dir, refs.state._bspecs, [true]))
	var samples := []
	var focus := []
	var winding := [0, 0]
	for pieces in boxes.values():
		for e in pieces: w._index_poly(e[0])
	for k: Vector2i in boxes:
		if boxes[k].is_empty(): continue
		w._bspecs[k] = boxes[k]
		w._boxes_emit(k)
		w._commit(k)
		focus.append(Vector3(k.x * w.TILE, 0, k.y * w.TILE))
		for e in boxes[k]:
			var ring: PackedVector2Array = e[0]
			for i in ring.size():
				var a := ring[i - 1]
				var b := ring[i]
				if a.distance_to(b) < 3.0: continue
				var p := (a + b) * .5
				var normal := (b - a).orthogonal().normalized()
				if Geometry2D.is_point_in_polygon(p + normal * .1, ring): normal = -normal
				if not Geometry2D.is_point_in_polygon(p - normal, ring): continue
				# Shared party walls have no exterior approach.
				var start := p + normal
				if w.bld_grid.get(w._gcell(start), []).any(func(poly): return Geometry2D.is_point_in_polygon(start, poly)): continue
				var y: float = w.terrain.height(p.x, p.y) + 1.0
				samples.append([Vector3(p.x, y, p.y), normal])
				winding[int(Geometry2D.is_polygon_clockwise(ring))] += 1
	check(winding.min() > 500, "both windings represented by actual parcels %s" % [winding])
	w.update_colliders(focus)
	await physics_frame
	var misses := 0
	for sample in samples:
		if not blocked(sample[0], sample[1]):
			if misses < 4: print("BUILDING_WALL crossed ", sample)
			misses += 1
	check(misses == 0, "%d exterior approaches across %d tiles, %d crossed" % [samples.size(), focus.size(), misses])
	w.update_colliders([])
	await physics_frame
	check(not blocked(samples[0][0], samples[0][1]), "leaving the area releases the wall")
	w.update_colliders(focus)
	await physics_frame
	check(blocked(samples[0][0], samples[0][1]), "returning restores the wall")
	for k in w._bspecs: w._free_tile(k)

func cached_wall(w):
	var zip := ZIPReader.new()
	if zip.open("res://data/performance/city_tiles.bin") != OK:
		check(false, "open shipped tile seed")
		return
	var entry := ""
	for path in zip.get_files():
		if path.ends_with("_buildings.arr"):
			entry = path
			break
	if entry.is_empty():
		check(false, "tile seed contains a building mesh")
		zip.close()
		return
	var file := FileAccess.open("user://" + entry, FileAccess.WRITE)
	file.store_buffer(zip.read_file(entry))
	file.close()
	zip.close()
	var k := Vector2i(int(entry.get_slice("_", 0)), int(entry.get_slice("_", 1)))
	var mesh: Mesh = w._cache_read("user://" + entry)
	var at: Vector2 = Vector2(k) * w.TILE
	var focus := [Vector3(at.x, 0, at.y)]
	w._mesh_node("buildings", k, mesh, Color.WHITE, true)
	check(w._collide_more, "streamed walls schedule a physics pass immediately")
	w.update_colliders(focus, true)
	var cs: CollisionShape3D = w.tile_bodies[k].get_child(0)
	check(cs.shape is ConcavePolygonShape3D and cs.shape.backface_collision, "cached walls have two-sided contact")
	var bounds := mesh.get_aabb().grow(1.0)
	var a := Vector2(bounds.position.x, bounds.position.z)
	var b := Vector2(bounds.end.x, bounds.end.z)
	var ring := PackedVector2Array([a, Vector2(a.x, b.y), b, Vector2(b.x, a.y)])
	w.set_district_cleared(ring, true, ["buildings"])
	check(cs.shape == null, "clearing a whole cached block removes its shape")
	w.set_district_cleared(ring, false, ["buildings"])
	check(cs.shape is ConcavePolygonShape3D and cs.shape.backface_collision, "restoring a whole block rebuilds its two-sided shape")
	w._free_tile(k)

func downtown(w):
	w._dt_load()
	w.dt_root = Node3D.new()
	w.add_child(w.dt_root)
	var key := Vector2i(1, -3)
	var wall := Vector3(297.0263, 21.36777, -661.8461)
	var normal := Vector2(-.334067, .942549)
	var far: Node3D = w._dt_far(key, true)
	var near: Node3D = w._dt_near(key, far, false)
	w.dt_shown[key] = ["near", near]
	# A second rider in another district is crossing a pedestrian way under
	# a building's upper floors. The footprint spans the path at this point.
	var passage := Vector3(102.7597, 7.390362, 542.0449)
	var davenport := Vector3(526.15, 19.34, -416.2)
	var jackson := Vector3(-550.2, 23.39, 451.26)
	var slope := Vector3(1088.285, 9.53, -1017.104)
	w.update_colliders([passage, wall, davenport, jackson, slope])
	await physics_frame
	check(blocked(wall, normal), "survey wall already solid while the far mesh covers pending models")
	check(blocked(davenport, Vector2(.341, -.94)), "Davenport's courtyard wall stops the rider")
	check(blocked(jackson, Vector2(-.951, .309)), "408 Jackson has a street-level facade")
	check(blocked(slope, Vector2(-.157, -.988)), "contact follows the high side of a hillside block")
	rider.position = passage - Vector3.FORWARD
	check(rider.move_and_collide(2.0 * Vector3.FORWARD) == null, "pedestrian way under dt_p0067_p0546 stays open")
	w.update_colliders([passage])
	await physics_frame
	check(not blocked(wall, normal), "the last departing rider releases the downtown wall")
	w.dt_skip["dt_p0303_m0674"] = "main_st_storefronts"
	w.update_colliders([wall])
	await physics_frame
	check(not blocked(wall, normal), "a replacement storefront never inherits the original survey wall")
	w.dt_skip.erase("dt_p0303_m0674")
	w.update_colliders([wall])
	w._dt_fill(-1)
	await physics_frame
	check(blocked(wall, normal), "dt_p0303_m0674 recessed corner stays solid after the near models arrive")
	var lot := PackedVector2Array([Vector2(280,-700),Vector2(330,-700),Vector2(330,-650),Vector2(280,-650)])
	w.set_district_cleared(lot, true, ["buildings"])
	await physics_frame
	check(not blocked(wall, normal), "a cleared district leaves no invisible wall")
	w.set_district_cleared(lot, false, ["buildings"])
	w.update_colliders([wall])
	await physics_frame
	check(blocked(wall, normal), "reopening the district restores contact")

func run():
	for n in root.get_children(): n.process_mode = Node.PROCESS_MODE_DISABLED
	var w = load("res://world/world_builder.gd").new()
	w.async_boot = true
	root.add_child(w)
	w.set_process(false)
	w.set_physics_process(false)
	w.terrain = load("res://world/terrain.gd").new(true)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = .35
	capsule.height = 1.8
	shape.shape = capsule
	rider.add_child(shape)
	root.add_child(rider)
	await parcels(w)
	cached_wall(w)
	await downtown(w)
	w.terrain.free()
	w.free()
	rider.free()
	quit(1 if failed else 0)
