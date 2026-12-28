extends SceneTree

func check_effect_pool() -> bool:
	var layer := Node3D.new()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	var pool := preload("res://web/web_effect_pool.gd").new(layer, SphereMesh.new(), material)
	var ok := layer.get_child_count() == 0
	for count in [3, 1, 0, 2]:
		for i in count:
			pool.set_instance_transform(i, Transform3D(Basis(), Vector3(i + 1, count, 0)))
			pool.set_instance_color(i, Color.RED if i == 0 else Color.BLUE)
		pool.visible_instance_count = count
		ok = ok and layer.get_child_count() == 3
		for i in 3:
			var particle := layer.get_child(i) as MeshInstance3D
			ok = ok and particle.visible == (i < count)
			if not particle.visible: continue
			var surface := particle.material_override as StandardMaterial3D
			ok = ok and particle.position == Vector3(i + 1, count, 0)
			ok = ok and surface.albedo_color == (Color.RED if i == 0 else Color.BLUE)
			ok = ok and not surface.vertex_color_use_as_albedo
	ok = ok and material.vertex_color_use_as_albedo
	layer.free()
	return ok

class Field:
	const FAR_COL := [Color.BLACK, Color.RED, Color.GREEN, Color.BLUE]
	var _aer_ready := false
	var origin := Vector2(0, -20000)
	var reads := {}
	var px := 4.0
	var samples := 0

	func _base_height(x: float, z: float) -> float:
		samples += 1
		return x * .125 + z * .25

	func _ctl_blob(loc: Vector2i) -> PackedByteArray:
		reads[loc] = reads.get(loc, 0) + 1
		if loc == Vector2i.ZERO: return PackedByteArray()
		var data := PackedInt32Array()
		data.resize(256 * 256)
		data.fill(((loc.x & 1) + 2 * (loc.y & 1)) << 27)
		return data.to_byte_array().compress(FileAccess.COMPRESSION_DEFLATE)

func _initialize():
	var terrain := preload("res://web/web_terrain.gd").new()
	var field := Field.new()
	terrain.T = field
	var ok := check_effect_pool()
	print("WEB EFFECT POOL ", "PASS" if ok else "FAIL")
	# Each mesh ends on two region boundaries. The corner in region (0,0) has no control map.
	for step in [2, 8]:
		field.reads.clear()
		var edge: float = step * 4.0 * 32
		var colors := terrain._colors(-Vector2.ONE * edge, edge, 32, step, 4.0, 0 if step == 2 else 1)
		ok = ok and field.reads.size() == 4 and field.reads.values().all(func(n): return n == 1)
		for y in 33:
			for x in 33:
				var id := int(x < 32) + 2 * int(y < 32)
				ok = ok and colors[y * 33 + x] == Field.FAR_COL[id]
	var holes := [
		[Transform3D(Basis(Vector3.UP, .7), Vector3(64, 0, 64)), Vector2(12, 20)],
		[Transform3D(Basis(), Vector3(-8, 0, 0)), Vector2(4, 4)],
		[Transform3D(Basis(), Vector3(3000, 0, 3000)), Vector2(30, 30)],
	]
	ok = ok and terrain._mesh_holes(Vector2.ZERO, 256, 4, holes).size() == 2
	for kind in [0, 1]:
		field.samples = 0
		var out := {}
		terrain._job(kind, Vector2i.ZERO, true, holes, out)
		ok = ok and field.samples == (67 * 67 if kind == 0 else 35 * 35)
		ok = ok and out.v.size() == 33 * 33 and out.i.size() == 32 * 32 * 6
		var center := 8 if kind == 0 else 2
		ok = ok and out.v[center * 33 + center].y == 24.0 - terrain.HOLE_DROP - kind * terrain.FAR_DROP
		if kind == 0:
			ok = ok and out.h[16 * 65 + 16] == (24.0 - terrain.HOLE_DROP) / field.px
			ok = ok and out.n[0].x < -.9  # cutout at x = -4 affects the border normal
		else:
			ok = ok and not out.has("h")
	terrain.free()
	print("WEB TERRAIN EDGES ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)
