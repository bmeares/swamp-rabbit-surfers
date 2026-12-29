extends SceneTree
## Isolated headless Godot 4 verification for Cleveland Park Zoo Entry Playground.
## Requires NO global project import or edits to existing world files.
##
## Run:
##   unset TMUX TMUX_PANE
##   XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s ../tools/check_cleveland_play.gd

const CP = preload("res://world/cleveland_play.gd")

var checks := 0
var failures := 0


func check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", msg)
	else:
		print("PASS: ", msg)


class MockTerrain extends Node:
	var img: Image
	var px: float = 4.0
	var origin: Vector2 = Vector2(1240.0, -280.0)

	func _init():
		img = Image.create(80, 80, false, Image.FORMAT_RF)
		img.fill(Color(-18.75, 0.0, 0.0))

	func sample(wp: Vector2) -> float:
		var q := (wp - origin) / px
		var i := clampi(roundi(q.x), 0, img.get_width() - 1)
		var j := clampi(roundi(q.y), 0, img.get_height() - 1)
		return img.get_pixel(i, j).r


class MockWorld extends Node3D:
	var server := false
	var seats: Array = []
	var pool_marks: Array = []
	var collider_records: Array = []

	func _collide(shape: Shape3D, xf: Transform3D) -> void:
		collider_records.append([shape, xf])

	func _pool_mark(pos: Vector3) -> void:
		pool_marks.append(pos)


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	# 1. Frame round-trip math
	var p_local := Vector2(-26.8, -3.6)
	var p_world := CP.world_xy(p_local)
	var p_back := CP.plan_xy(p_world)
	check(p_back.distance_to(p_local) < 1e-4, "local<->world transform round-trip accurate")

	# 2. Plan, keep_rings, replaces, floor_y
	var d := CP.plan()
	check(not d.is_empty(), "cleveland_play_plan.json loaded cleanly")
	var rings := CP.keep_rings()
	check(rings.size() == 5, "5 keep_rings returned")
	check(CP.replaces(Vector2(1325.2, -105.2)), "replaces old SW Shelter #30")
	check(CP.replaces(Vector2(1423.0, -195.4)), "replaces old NE Shelter #29")
	check(not CP.replaces(Vector2(1176.1, -20.6)), "does not replace Greenville Zoo Gate")
	var y_tower := CP.floor_y(CP.world_xy(Vector2(-26.8, -3.6)))
	check(is_finite(y_tower) and absf(y_tower - (-18.92 + 0.045)) < 0.005, "floor_y at SW tower pad = %.3f" % y_tower)
	var y_trail := CP.floor_y(CP.world_xy(Vector2(-10.0, 23.0)))
	check(is_nan(y_trail), "floor_y outside pads (on Swamp Rabbit Trail) returns NAN")

	# 3. Terrain grading check on MockTerrain
	var mock_t := MockTerrain.new()
	CP.grade(mock_t)
	var g_sw := mock_t.sample(CP.world_xy(Vector2(-25.5, 0.0)))
	var g_ne := mock_t.sample(CP.world_xy(Vector2(35.0, -4.2)))
	var g_srt := mock_t.sample(CP.world_xy(Vector2(0.0, 22.0)))
	var g_road := mock_t.sample(CP.world_xy(Vector2(0.0, -21.0)))
	check(absf(g_sw - (-18.92)) < 0.02, "grade() levels SW play lobe (y=%.3f)" % g_sw)
	check(absf(g_ne - (-18.54)) < 0.02, "grade() levels NE play lobe (y=%.3f)" % g_ne)
	check(absf(g_srt - (-18.75)) < 1e-4, "grade() leaves Swamp Rabbit Trail untouched (y=%.3f)" % g_srt)
	check(absf(g_road - (-18.75)) < 1e-4, "grade() leaves Cleveland Park Drive untouched (y=%.3f)" % g_road)
	mock_t.free()

	# 4. Instantiate full scene via add() into MockWorld (tests GLTFDocument loading, materials, LODs, colliders, lights, seats)
	var mw := MockWorld.new()
	root.add_child(mw)
	var site := CP.add(mw)
	await process_frame

	check(site != null and site.name == "ClevelandParkPlayground", "site root instantiated")
	var grounds := site.get_node_or_null("cleveland_play_grounds")
	var equip := site.get_node_or_null("cleveland_play_equip")
	var sh_sw := site.get_node_or_null("shelter_sw")
	var sh_ne := site.get_node_or_null("shelter_ne")
	check(grounds != null, "cleveland_play_grounds.glb loaded into scene tree")
	check(equip != null, "cleveland_play_equip.glb loaded into scene tree")
	check(sh_sw != null and sh_ne != null, "both 30'x45' picnic shelters instantiated")

	var meshes := site.find_children("*", "MeshInstance3D", true, false)
	check(meshes.size() >= 14, "expected >= 14 near/far MeshInstance3D nodes (got %d)" % meshes.size())

	var max_equip_y := -1e9
	var all_styled := true
	for m: MeshInstance3D in meshes:
		if m.material_override == null:
			all_styled = false
		if m.name == "cp_equip_gloss":
			var aabb := m.get_aabb()
			max_equip_y = maxf(max_equip_y, aabb.end.y)
	check(all_styled, "every MeshInstance3D received styled ShaderMaterial or PBR StandardMaterial3D")
	check(max_equip_y >= 8.15 and max_equip_y <= 8.55, "27-ft tower AABB crest in Godot = %.2f m" % max_equip_y)

	check(mw.collider_records.size() >= 100, "world_builder._collide() received %d colliders" % mw.collider_records.size())
	var bad_col := 0
	for rec in mw.collider_records:
		var shape: Shape3D = rec[0]
		if shape is BoxShape3D:
			var s: Vector3 = shape.size
			if not (s.is_finite() and s.x > 0.0 and s.y > 0.0 and s.z > 0.0):
				bad_col += 1
		elif shape is CylinderShape3D:
			if not (is_finite(shape.radius) and is_finite(shape.height) and shape.radius > 0.0 and shape.height > 0.0):
				bad_col += 1
	check(bad_col == 0, "all collision shapes have finite positive extents")
	check(mw.pool_marks.size() == 16, "16 night light pool markers registered (got %d)" % mw.pool_marks.size())
	check(mw.seats.size() == 17, "17 seating anchors registered (got %d)" % mw.seats.size())

	# 5. Also test StaticBody3D fallback path (standalone Node3D without _collide)
	var standalone_host := Node3D.new()
	root.add_child(standalone_host)
	var standalone_site := CP.build_standalone(standalone_host)
	var body := standalone_site.get_node_or_null("ClevelandPlayCollision")
	check(body is StaticBody3D and body.get_child_count() == mw.collider_records.size(), "standalone StaticBody3D fallback builds %d CollisionShape3Ds" % (body.get_child_count() if body else 0))

	mw.queue_free()
	standalone_host.queue_free()
	await process_frame
	print("\nCLEVELAND PLAY GODOT CHECK: %d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)
