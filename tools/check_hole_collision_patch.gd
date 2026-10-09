extends SceneTree
# Isolated native HeightMapShape parity and player transitions. --baseline
# deliberately runs the old NaN-heightmap sweep to demonstrate engine warnings.
var failures := 0
class Data extends RefCounted:
	signal height_maps_changed
	signal control_maps_changed
	signal maps_edited(area)
	var holes := {Vector2i.ZERO: true}
	func get_control_hole(p: Vector3) -> bool: return holes.has(Vector2i(roundi(p.x), roundi(p.z)))
class Collision extends RefCounted:
	var rid: RID
	func get_rid() -> RID: return rid
	func get_shape_size() -> int: return 8
class T3D extends RefCounted:
	var data := Data.new()
	var collision := Collision.new()
	func get_collision(): return collision
class Terrain extends Node3D:
	var px := 1.0
	var t3d := T3D.new()
	func height(_x, _z) -> float: return 0.0
func check(ok: bool, label: String):
	print("HOLE_PATCH ", "PASS " if ok else "FAIL ", label)
	if not ok: failures += 1
func _initialize(): call_deferred("run")
func tick(n := 2):
	for i in n: await physics_frame
func ray(p: Vector3, mask: int) -> Dictionary:
	return root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 30, p + Vector3.DOWN * 30, mask))
func run():
	var PATCH: GDScript = load("res://player/hole_collision_patch.gd")
	# Deliberately non-planar: a wrong diagonal produces a different ray height.
	var heights := PackedFloat32Array([0, 2, 3, 9])
	var hm := HeightMapShape3D.new()
	hm.map_width = 2
	hm.map_depth = 2
	hm.map_data = heights
	var native := StaticBody3D.new()
	native.collision_layer = 2
	var cs := CollisionShape3D.new()
	cs.shape = hm
	native.add_child(cs)
	root.add_child(native)
	var finite := StaticBody3D.new()
	finite.collision_layer = 1
	var finite_cs := CollisionShape3D.new()
	var finite_shape := ConcavePolygonShape3D.new()
	finite_cs.shape = finite_shape
	finite.add_child(finite_cs)
	root.add_child(finite)
	var raw := {"width": 2, "depth": 2, "heights": heights}
	for xf in [Transform3D.IDENTITY, Transform3D(Basis(Vector3.UP, -PI / 2).scaled(Vector3(4, 1, 4)), Vector3(15, 3, 7))]:
		cs.transform = xf
		finite_shape.set_faces(PATCH.finite_faces(raw, xf, Rect2(-100, -100, 200, 200)))
		await tick()
		var parity := true
		var upward := true
		for local in [Vector3(-.3, 0, -.1), Vector3(-.2, 0, .3), Vector3(.1, 0, -.35), Vector3(.35, 0, .2)]:
			var at: Vector3 = xf * local
			var a := ray(at, 2)
			var b := ray(at, 1)
			parity = parity and not a.is_empty() and not b.is_empty() and absf(a.position.y - b.position.y) < 0.0001 and a.normal.distance_to(b.normal) < 0.0001
			upward = upward and not b.is_empty() and b.normal.y > 0
		check(parity, "native non-planar heightmap height/normal parity with transform %s" % xf)
		check(upward, "native winding faces up")
	var hole_raw: Dictionary = raw.duplicate(true)
	hole_raw.heights[0] = NAN
	var hole_faces: PackedVector3Array = PATCH.finite_faces(hole_raw, Transform3D.IDENTITY, Rect2(-2, -2, 4, 4))
	check(hole_faces.size() == 3, "single NaN omits only its native triangle")
	native.free()
	finite.free()
	# Actual player's hole-exception lifecycle on ordinary finite cells adjacent
	# to NaN faces, with no authored support available to hide a lost floor.
	var terrain := Terrain.new()
	root.add_child(terrain)
	var ground := StaticBody3D.new()
	var ground_cs := CollisionShape3D.new()
	var ground_shape := HeightMapShape3D.new()
	ground_shape.map_width = 9
	ground_shape.map_depth = 9
	var flat := PackedFloat32Array()
	flat.resize(81)
	flat.fill(0.0)
	flat[40] = NAN
	ground_shape.map_data = flat
	ground_cs.shape = ground_shape
	ground.add_child(ground_cs)
	root.add_child(ground)
	terrain.t3d.collision.rid = ground.get_rid()
	var p: CharacterBody3D = load("res://player/player.gd").new()
	root.add_child(p)
	p.set_physics_process(false)
	p._terrain = terrain
	p.global_position = Vector3(1.4, .05, 0)
	await tick()
	if "--baseline" in OS.get_cmdline_user_args():
		for i in 8:
			await physics_frame
			p.velocity = Vector3(-2, -1, 0)
			p.move_and_slide()
		print("HOLE_PATCH baseline finite state=", p.global_position.is_finite(), " velocity=", p.velocity.is_finite())
		quit()
		return
	for i in 10:
		await physics_frame
		p.velocity = Vector3(-1, -1, 0)
		p._falls_hole_collision_exception(1.0 / 60)
		p.move_and_slide()
	check(p.is_on_floor() and absf(p.global_position.y) < .01 and p._falls_hole_terrain_rid == ground.get_rid(), "grounded edge walk retains genuine terrain without authored support")
	var patch = p._hole_patch
	check(not p._supported_without(ground.get_rid(), p.global_position), "finite patch does not masquerade as authored support")
	var old_builds: int = patch.builds
	p._falls_hole_collision_exception(1.0 / 60)
	check(patch.builds == old_builds, "stationary cell reuses finite patch")
	var finite_query := PhysicsRayQueryParameters3D.create(Vector3(2.4, 10, 0), Vector3(2.4, -10, 0))
	finite_query.exclude = [ground.get_rid(), p.get_rid()]
	var on_patch := root.get_world_3d().direct_space_state.intersect_ray(finite_query)
	check(not on_patch.is_empty() and on_patch.collider == patch.body and on_patch.normal.is_finite(), "finite adjacent cell still supports ray with finite normal")
	var hole_query := PhysicsRayQueryParameters3D.create(Vector3(0, 10, 0), Vector3(0, -10, 0))
	hole_query.exclude = [ground.get_rid(), p.get_rid()]
	check(root.get_world_3d().direct_space_state.intersect_ray(hole_query).is_empty(), "patch never fills real hole")
	p.global_position = Vector3(2.4, 4, 0)
	p.velocity = Vector3.ZERO
	for i in 100:
		await physics_frame
		p.velocity.y -= 9.8 / 60
		p._falls_hole_collision_exception(1.0 / 60)
		p.move_and_slide()
		if p.is_on_floor(): break
	check(p.is_on_floor() and absf(p.global_position.y) < .01, "airborne landing beside hole retains finite floor")
	p.global_position = Vector3.ZERO
	p._falls_hole_collision_exception(1.0 / 60)
	check(patch.body == null and p._falls_hole_terrain_rid == ground.get_rid(), "over-hole transition removes patch without restoring NaN body")
	p.global_position = Vector3(2.4, .05, 0)
	p._falls_hole_collision_exception(1.0 / 60)
	old_builds = patch.builds
	terrain.t3d.data.height_maps_changed.emit()
	p._falls_hole_collision_exception(1.0 / 60)
	check(patch.builds == old_builds + 1, "terrain map edit rebuilds patch in same cell")
	old_builds = patch.builds
	var raised := flat.duplicate()
	for i in raised.size():
		if is_finite(raised[i]): raised[i] = 2.0
	ground_shape.map_data = raised
	p._falls_hole_collision_exception(1.0 / 60)
	await tick()
	on_patch = root.get_world_3d().direct_space_state.intersect_ray(finite_query)
	check(patch.builds == old_builds + 1 and not on_patch.is_empty() and absf(on_patch.position.y - 2.0) < .001, "native heights updated after map signal refresh actual floor without second signal")
	old_builds = patch.builds
	p._falls_hole_collision_exception(1.0 / 60)
	check(patch.builds == old_builds, "updated native height fingerprint remains reusable")
	var control_raw := {"width": 2, "depth": 2, "heights": heights}
	var control := Data.new()
	control.holes = {Vector2i(-1, -1): true}
	check(PATCH.finite_faces(control_raw, Transform3D.IDENTITY, Rect2(-2, -2, 4, 4), control).size() == 3, "finite native vertices marked as control holes omit only affected triangle")
	p.velocity = Vector3(600, 0, 0)
	old_builds = patch.builds
	p._falls_hole_collision_exception(1.0 / 60)
	check(patch.builds == old_builds + 1 and patch._key[2] == 11, "swept movement expands cached patch bounds")
	p.velocity = Vector3.ZERO
	var old_rid := ground.get_rid()
	ground.free()
	ground = StaticBody3D.new()
	ground_cs = CollisionShape3D.new()
	ground_cs.shape = ground_shape
	ground.add_child(ground_cs)
	root.add_child(ground)
	terrain.t3d.collision.rid = ground.get_rid()
	p._falls_hole_collision_exception(1.0 / 60)
	check(p._falls_hole_terrain_rid == ground.get_rid() and ground.get_rid() != old_rid and is_instance_valid(patch.body), "replaced native body adopts new RID without touching freed body")
	var finite_body = patch.body
	p.global_position = Vector3(80, 0, 0)
	p._falls_hole_collision_exception(1.0 / 60)
	check(patch.body == null and not is_instance_valid(finite_body) and not p._falls_hole_terrain_rid.is_valid(), "leaving hole neighborhood restores native collision and frees patch")
	p.global_position = Vector3(2.4, .05, 0)
	p._falls_hole_collision_exception(1.0 / 60)
	var watched = terrain.t3d.data
	terrain.t3d = null
	p._falls_hole_collision_exception(1.0 / 60)
	check(patch.body == null and patch._data == null and not watched.is_connected("height_maps_changed", patch._changed), "terrain teardown clears proxy and disconnects map watcher")
	p.free()
	ground.free()
	terrain.free()
	print("HOLE_PATCH failures: ", failures)
	quit(1 if failures else 0)
