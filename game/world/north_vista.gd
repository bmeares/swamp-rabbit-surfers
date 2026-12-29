# Sparse authored countryside beyond the north Travelers Rest survey edge.
# The clump positions are baked from the checked-in NLCD canopy raster; this
# node only decompresses a compact position list at launch. Decorative far
# trees begin beyond the aircraft return band; sparser near trees and the
# authored north edge have trunk collision because the player can reach them.
extends Node3D

var terrain: Node3D
const DATA := "res://data/north_vista_canopy.nvc"
const RING_DATA := "res://data/vista_ring.vrg"
const ROAD_FADE_DATA := "res://data/vista_road_fades.vrd"
const IMPOSTOR := "res://assets/v2/foliage/%s_impostor"
const RING_CELL := 512.0
var _ring_points := {}
var _ring_near := {}
var _ring_active := {}
var _ring_queue := []
var _ring_at := Vector2.INF
var _ring_mesh: Mesh
var _ring_roof_mesh: BoxMesh
var _ring_materials := []
var _ring_roads := {}
var _road_fade_material: ShaderMaterial
var _ring_capsule: CapsuleShape3D
var _init_stage := 0

func _ready():
	name = "NorthVista"
	if "--no-vista-ring" not in OS.get_cmdline_user_args():  # WP1 launch-cost ablation; normal play loads the ring
		_load_ring()

var _ring_decode_task := -1
var _ring_decode_out := []
var _near_detail_task := -1
var _near_detail_out := []

func _exit_tree():
	if _ring_decode_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_ring_decode_task)
		_ring_decode_task = -1
	if _near_detail_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_near_detail_task)
		_near_detail_task = -1

static func _decode_ring(out: Array):
	var points := {}
	var near := {}
	var packed := FileAccess.get_file_as_bytes(RING_DATA)
	var raw := packed.decompress_dynamic(8000000, FileAccess.COMPRESSION_DEFLATE)
	if raw.size() < 8 or raw.slice(0, 4).get_string_from_ascii() != "VRG1":
		push_error("Vista ring bake missing or invalid")
		return
	var count := raw.decode_u32(4)
	if raw.size() != 8 + count * 13:
		push_error("Vista ring record length mismatch")
		return
	for i in count:
		var q := 8 + i * 13
		var x := raw.decode_float(q)
		var z := raw.decode_float(q + 4)
		var scale := raw.decode_float(q + 8)
		var kind := int(raw[q + 12])
		if kind < 0 or kind > 4:
			push_error("Vista ring record kind invalid")
			return
		var key := Vector2i(floori(x / RING_CELL), floori(z / RING_CELL))
		if not points.has(key):
			points[key] = [PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
		points[key][kind - 3 if kind >= 3 else kind].append(Vector3(x, scale, z))
		if kind >= 3:
			near.get_or_add(key, PackedVector2Array()).append(Vector2(x, z))
	out.append([points,near,count])

func _load_ring():
	# Decode 462k countryside records away from the UI/gameplay thread.
	_ring_decode_task = WorkerThreadPool.add_task(_decode_ring.bind(_ring_decode_out),false,"vista decode")
	var quad := QuadMesh.new()
	quad.custom_aabb = AABB(Vector3(-20, 0, -20), Vector3(40, 40, 40))
	_ring_mesh = quad
	_ring_roof_mesh = BoxMesh.new()
	_ring_roof_mesh.size = Vector3.ONE
	for species in ["willow_oak_mature", "loblolly_pine_mature"]:
		var base := IMPOSTOR % species
		var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(base + ".json"))
		var material := ShaderMaterial.new()
		material.shader = load("res://world/impostor.gdshader")
		material.set_shader_parameter("albedo_tex", load(base + ".png"))
		material.set_shader_parameter("normal_tex", load(base + "_normal.png"))
		material.set_shader_parameter("frame_w", float(info.frame_width_m))
		material.set_shader_parameter("frame_h", float(info.frame_height_m))
		material.set_shader_parameter("center_h", float(info.center_height_m))
		material.set_shader_parameter("alpha_cut", float(info.get("alpha_cutoff", 0.5)))
		_ring_materials.append(material)
	_ring_materials.append(_mat(Color("#677b77"), true))
	_ring_capsule = CapsuleShape3D.new()
	_ring_capsule.radius = 0.5
	_ring_capsule.height = 8.0


func _load_road_fades():
	var packed := FileAccess.get_file_as_bytes(ROAD_FADE_DATA)
	var raw := packed.decompress_dynamic(100000, FileAccess.COMPRESSION_DEFLATE)
	if raw.size() < 8 or raw.slice(0, 4).get_string_from_ascii() != "VRD1":
		push_error("Vista road fade bake missing or invalid")
		return
	var count := raw.decode_u32(4)
	if raw.size() != 8 + count * 20:
		push_error("Vista road fade record length mismatch")
		return
	for i in count:
		var q := 8 + i * 20
		var x := raw.decode_float(q)
		var z := raw.decode_float(q + 4)
		var key := Vector2i(floori(x / RING_CELL), floori(z / RING_CELL))
		_ring_roads.get_or_add(key, []).append([Vector2(x, z), Vector2(raw.decode_float(q + 8), raw.decode_float(q + 12)), raw.decode_float(q + 16)])
		if not _ring_points.has(key):
			_ring_points[key] = [PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
	_road_fade_material = ShaderMaterial.new()
	_road_fade_material.shader = load("res://world/vista_road.gdshader")
	print("VISTA_RING road_fades=%d" % count)

func _process(_delta: float):
	var _pt := Time.get_ticks_usec()
	_process_body(_delta)
	PerfTelemetry.add(&"north_vista", Time.get_ticks_usec() - _pt)

func _process_body(_delta: float):
	if _init_stage < 6:
		match _init_stage:
			0: _forest_edges()
			1: _far_ground()
			2: _canopy()
			3:
				if OS.has_feature("web"):
					_near_ground_detail()
				else:
					if _near_detail_task < 0:
						_near_detail_task = WorkerThreadPool.add_task(_build_near_ground_arrays.bind(terrain, _near_detail_out), false, "north_vista near detail")
						return
					if not WorkerThreadPool.is_task_completed(_near_detail_task):
						return
					WorkerThreadPool.wait_for_task_completion(_near_detail_task)
					_near_detail_task = -1
					_finish_near_ground_detail()
			4: _farms()
			5: _load_road_fades()
		_init_stage += 1
		return
	if _ring_decode_task >= 0 and WorkerThreadPool.is_task_completed(_ring_decode_task):
		WorkerThreadPool.wait_for_task_completion(_ring_decode_task)
		_ring_decode_task = -1
		if not _ring_decode_out.is_empty():
			var data: Array = _ring_decode_out[0]
			for key in data[0]: _ring_points[key] = data[0][key]
			_ring_near = data[1]
			_ring_at = Vector2.INF
			print("VISTA_RING worker_records=",data[2]," sectors=",_ring_points.size())
		_ring_decode_out.clear()
	# Road fades can already have registered empty sectors. Do not
	# activate them until the worker has supplied their trees and trunks.
	if _ring_decode_task >= 0 or _ring_points.is_empty():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var here := Vector2(cam.global_position.x, cam.global_position.z)
	if here.distance_to(_ring_at) > 96.0:
		_ring_at = here
		_ring_queue.clear()
		for key in _ring_points:
			var center := (Vector2(key) + Vector2.ONE * 0.5) * RING_CELL
			if center.distance_to(here) < 1950.0 and not _ring_active.has(key):
				_ring_queue.append(key)
		_ring_queue.sort_custom(func(a, b): return ((Vector2(a) + Vector2.ONE * 0.5) * RING_CELL).distance_squared_to(here) < ((Vector2(b) + Vector2.ONE * 0.5) * RING_CELL).distance_squared_to(here))
		for key in _ring_active.keys():
			var center := (Vector2(key) + Vector2.ONE * 0.5) * RING_CELL
			if center.distance_to(here) > 2250.0:
				_ring_active[key].queue_free()
				_ring_active.erase(key)
	if not _ring_queue.is_empty():
		_build_ring_sector(_ring_queue.pop_front())

func _build_ring_sector(key: Vector2i):
	if _ring_active.has(key):
		return
	var sector := Node3D.new()
	sector.name = "vista_ring_%d_%d" % [key.x, key.y]
	add_child(sector)
	_ring_active[key] = sector
	for kind in 3:
		var points: PackedVector3Array = _ring_points[key][kind]
		if points.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _ring_roof_mesh if kind == 2 else _ring_mesh
		var count := points.size()
		mm.instance_count = count
		var buf := PackedFloat32Array()
		buf.resize(count * 12)
		if kind == 2:
			for i in count:
				var pt: Vector3 = points[i]
				var y: float = terrain.height(pt.x, pt.z)
				var base := i * 12
				buf[base] = 9.0 + 3.0 * sin(pt.x * 0.07)
				buf[base + 3] = pt.x
				buf[base + 5] = pt.y
				buf[base + 7] = y + pt.y * 0.5
				buf[base + 10] = 8.0 + 3.0 * sin(pt.z * 0.07)
				buf[base + 11] = pt.z
		else:
			for i in count:
				var pt: Vector3 = points[i]
				var y: float = terrain.height(pt.x, pt.z)
				var s := pt.y
				var base := i * 12
				buf[base] = s
				buf[base + 3] = pt.x
				buf[base + 5] = s
				buf[base + 7] = y
				buf[base + 10] = s
				buf[base + 11] = pt.z
		mm.buffer = buf
		var node := MultiMeshInstance3D.new()
		node.name = "vista_%s_%d_%d" % [["broadleaf", "pine", "roof"][kind], key.x, key.y]
		node.multimesh = mm
		node.material_override = _ring_materials[kind]
		node.visibility_range_end = 2200.0
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sector.add_child(node)
	if _ring_near.has(key):
		var body := StaticBody3D.new()
		body.name = "vista_ring_trunks"
		sector.add_child(body)
		for p: Vector2 in _ring_near[key]:
			var trunk := CollisionShape3D.new()
			trunk.shape = _ring_capsule
			trunk.position = Vector3(p.x, terrain.height(p.x, p.y) + 4.0, p.y)
			body.add_child(trunk)
	if _ring_roads.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for road in _ring_roads[key]:
			var start: Vector2 = road[0]
			var direction: Vector2 = road[1]
			var side := direction.orthogonal() * float(road[2]) * 0.5
			for j in 15:
				var a := start + direction * (j * 10.0)
				var b := start + direction * ((j + 1) * 10.0)
				var alpha_a := 0.88 * (1.0 - smoothstep(0.0, 15.0, float(j)))
				var alpha_b := 0.88 * (1.0 - smoothstep(0.0, 15.0, float(j + 1)))
				for entry in [[a - side, alpha_a], [b - side, alpha_b], [b + side, alpha_b],
						[a - side, alpha_a], [b + side, alpha_b], [a + side, alpha_a]]:
					var p: Vector2 = entry[0]
					st.set_color(Color(0.20, 0.24, 0.27, float(entry[1])))
					st.add_vertex(Vector3(p.x, terrain.height(p.x, p.y) + 0.045, p.y))
		var fade := MeshInstance3D.new()
		fade.name = "vista_road_fades_%d_%d" % [key.x, key.y]
		fade.mesh = st.commit()
		fade.material_override = _road_fade_material
		fade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sector.add_child(fade)

func _mat(col: Color, unshaded := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

func _far_ground():
	# Terrain3D can stream only through its north -16 region. Continue with one
	# cheap mesh from that exact edge to the NLCD raster's north end.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x0 := -7600.0
	var z0 := -16384.0
	var step := 80.0
	var nx := 61
	var nz := 15
	for j in nz + 1:
		for i in nx + 1:
			var x := x0 + i * step
			var z := z0 - j * step
			var field := sin(x / 235.0 + z / 445.0) * sin(x / 390.0 - z / 280.0)
			st.set_color(Color("#688451").lerp(Color("#4c6d48"), clampf(0.5 + field * 0.45, 0.0, 1.0)))
			st.add_vertex(Vector3(x, terrain._north_vista_height(x, z) - 0.08, z))
	for j in nz:
		for i in nx:
			var a := j * (nx + 1) + i
			for v in [a, a + 1, a + nx + 2, a, a + nx + 2, a + nx + 1]:
				st.add_index(v)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "north_far_ground"
	mi.mesh = st.commit()
	var material := _mat(Color.WHITE)
	material.vertex_color_use_as_albedo = true
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _ridges():
	# Three value bands give the Blue Ridge Escarpment its stepped, hazy skyline.
	# This is stylized distant silhouette art, not claimed as a survey of peaks.
	for band in [
		[-15980.0, 90.0, Color("#58706b"), 0.0],
		[-16180.0, 112.0, Color("#71909a"), 0.9],
		[-16380.0, 142.0, Color("#9ab3ba"), 1.8],
	]:
		var z: float = band[0]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 181:
			var x := -9700.0 + i * 50.0
			var broad := sin(x / 310.0 + band[3]) * 17.0 + sin(x / 137.0 - band[3]) * 10.0
			var escarpment := 19.0 * exp(-pow((x + 5520.0) / 260.0, 2.0))
			var table := 15.0 * exp(-pow((x + 4250.0) / 330.0, 4.0))
			var top := float(band[1]) + broad + escarpment + table
			st.set_color(band[2])
			st.add_vertex(Vector3(x, top, z))
			st.add_vertex(Vector3(x, -20.0, z))
		for i in 180:
			var a := i * 2
			for v in [a, a + 2, a + 3, a, a + 3, a + 1]:
				st.add_index(v)
		var mi := MeshInstance3D.new()
		mi.name = "blue_ridge_band_%d" % int(-z)
		mi.mesh = st.commit()
		var material := ShaderMaterial.new()
		material.shader = load("res://world/north_ridge.gdshader")
		mi.material_override = material
		# A zero-thickness, kilometer-wide strip has an unstable frustum bound.
		mi.custom_aabb = AABB(Vector3(-9700.0, -30.0, z - 32.0), Vector3(9000.0, 450.0, 64.0))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

func _canopy():
	var packed := FileAccess.get_file_as_bytes(DATA)
	var raw := packed.decompress_dynamic(1000000, FileAccess.COMPRESSION_DEFLATE)
	if raw.size() < 8 or raw.slice(0, 4).get_string_from_ascii() != "NVC1":
		push_error("North vista canopy bake missing or invalid")
		return
	var n := raw.decode_u32(4)
	if raw.size() != 8 + n * 13:
		push_error("North vista canopy bake length mismatch")
		return
	var xf := [PackedFloat32Array(), PackedFloat32Array()]
	var counts := [0, 0]
	for i in n:
		var q := 8 + i * 13
		var x := raw.decode_float(q)
		var z := raw.decode_float(q + 4)
		# The nearer tree line is an authored, grounded forest edge. The distant
		# NLCD impostors start behind it, where their missing trunks are unseen.
		if z > -15900.0 and x > -6400.0 and x < -4300.0:
			continue
		var scale := raw.decode_float(q + 8)
		var species := int(raw[q + 12])
		var y: float = terrain.height(x, z)
		var b: PackedFloat32Array = xf[species]
		var idx: int = b.size()
		b.resize(idx + 12)
		b[idx] = scale
		b[idx + 3] = x
		b[idx + 5] = scale
		b[idx + 7] = y
		b[idx + 10] = scale
		b[idx + 11] = z
		counts[species] += 1
	for species in 2:
		var id := "willow_oak_mature" if species == 0 else "loblolly_pine_mature"
		var base := IMPOSTOR % id
		var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(base + ".json"))
		var mesh := QuadMesh.new()
		mesh.custom_aabb = AABB(Vector3(-20, 0, -20), Vector3(40, 40, 40))
		var material := ShaderMaterial.new()
		material.shader = load("res://world/impostor.gdshader")
		material.set_shader_parameter("albedo_tex", load(base + ".png"))
		material.set_shader_parameter("normal_tex", load(base + "_normal.png"))
		material.set_shader_parameter("frame_w", float(info.frame_width_m))
		material.set_shader_parameter("frame_h", float(info.frame_height_m))
		material.set_shader_parameter("center_h", float(info.center_height_m))
		material.set_shader_parameter("alpha_cut", float(info.get("alpha_cutoff", 0.5)))
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = counts[species]
		if counts[species] > 0:
			mm.buffer = xf[species]
		var mi := MultiMeshInstance3D.new()
		mi.name = "nlcd_north_%s" % id
		mi.multimesh = mm
		mi.material_override = material
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	print("NORTH_VISTA NLCD canopy clumps=%d" % n)

func _north_crown_shape(variant: int) -> ArrayMesh:
	# Several low-poly lobes form one irregular canopy mesh per variant. The
	# silhouette reads as joined branches rather than a repeated oval.
	var base := SphereMesh.new()
	base.radius = 1.0
	base.height = 2.0
	base.radial_segments = 7
	base.rings = 3
	var layouts := [
		[[Vector3(-0.43, -0.12, 0.0), Vector3(0.69, 0.62, 0.63)], [Vector3(0.35, -0.06, 0.0), Vector3(0.74, 0.70, 0.66)], [Vector3(-0.05, 0.32, 0.20), Vector3(0.62, 0.58, 0.57)], [Vector3(0.65, -0.25, -0.14), Vector3(0.47, 0.46, 0.47)]],
		[[Vector3(-0.52, -0.20, 0.12), Vector3(0.61, 0.55, 0.61)], [Vector3(0.15, 0.18, -0.17), Vector3(0.70, 0.77, 0.65)], [Vector3(0.66, -0.14, 0.22), Vector3(0.52, 0.55, 0.51)], [Vector3(-0.12, -0.34, -0.43), Vector3(0.52, 0.43, 0.47)]],
		[[Vector3(-0.60, -0.24, 0.0), Vector3(0.56, 0.48, 0.57)], [Vector3(-0.04, 0.16, 0.09), Vector3(0.69, 0.68, 0.65)], [Vector3(0.58, -0.14, 0.0), Vector3(0.67, 0.54, 0.59)], [Vector3(0.17, -0.29, -0.42), Vector3(0.52, 0.40, 0.45)]],
	]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for lobe in layouts[variant]:
		st.append_from(base, 0, Transform3D(Basis().scaled(lobe[1]), lobe[0]))
	return st.commit()

func _forest_edges():
	# Continuous overlapping crowns on both sides of a curved pasture opening.
	# Two MultiMeshes replace hundreds of separate trees at the playable edge.
	var rng := RandomNumberGenerator.new()
	rng.seed = 270926
	var placement: Array[Vector2] = []
	for row in 6:
		for ix in 132:
			var x := -6200.0 + ix * 13.0 + rng.randf_range(-7.0, 7.0)
			var z := -15495.0 - row * 20.0 + rng.randf_range(-12.0, 12.0)
			var clearing := 95.0 + 18.0 * sin((z + 15550.0) / 75.0)
			if absf(x + 5200.0) < clearing:
				continue
			# A few gaps and denser copses keep the distant edge from reading as
			# a repeated hedge of identical balls.
			if rng.randf() < 0.12 + 0.12 * sin(ix * 0.17 + row):
				continue
			placement.append(Vector2(x, z))
	# The east pasture shoulder rises toward the viewer and hides the ordinary
	# rows; a second staggered line crowns that rise without closing the field.
	for row in 2:
		for ix in 42:
			var x := -5040.0 + ix * 13.0 + rng.randf_range(-4.0, 4.0)
			var z := -15465.0 - row * 19.0 + rng.randf_range(-8.0, 8.0)
			placement.append(Vector2(x, z))
	var deciduous: Array[Vector2] = []
	var conifers: Array[Vector2] = []
	for p in placement:
		if rng.randf() < 0.28:
			conifers.append(p)
		else:
			deciduous.append(p)
	var trunks_body := StaticBody3D.new()
	trunks_body.name = "north_forest_trunk_collision"
	add_child(trunks_body)
	var oak_shape := CapsuleShape3D.new()
	oak_shape.radius = 0.5
	oak_shape.height = 8.0
	var pine_shape := CapsuleShape3D.new()
	pine_shape.radius = 0.8
	pine_shape.height = 8.0
	for p in deciduous:
		var trunk := CollisionShape3D.new()
		trunk.shape = oak_shape
		trunk.position = Vector3(p.x, terrain.height(p.x, p.y) + 4.0, p.y)
		trunks_body.add_child(trunk)
	for p in conifers:
		var trunk := CollisionShape3D.new()
		trunk.shape = pine_shape
		trunk.position = Vector3(p.x, terrain.height(p.x, p.y) + 4.0, p.y)
		trunks_body.add_child(trunk)
	var crown_groups := [[], [], []]
	for i in deciduous.size():
		var x := deciduous[i].x
		var z := deciduous[i].y
		var y: float = terrain.height(x, z)
		var height := rng.randf_range(13.0, 27.0)
		var width := rng.randf_range(7.0, 15.5)
		var trunk_height := height * 0.34
		var crown_height := height * 0.75
		crown_groups[i % 3].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(width, crown_height * 0.5, width)),
			Vector3(x, y + trunk_height + crown_height * 0.5, z)))
	for variant in 3:
		var crowns := MultiMesh.new()
		crowns.transform_format = MultiMesh.TRANSFORM_3D
		crowns.mesh = _north_crown_shape(variant)
		crowns.instance_count = crown_groups[variant].size()
		for i in crown_groups[variant].size():
			crowns.set_instance_transform(i, crown_groups[variant][i])
		var crown_node := MultiMeshInstance3D.new()
		crown_node.name = "north_closed_canopy_%d" % variant
		crown_node.multimesh = crowns
		crown_node.material_override = _mat(Color("#3e6046").lerp(Color("#547553"), float(variant) * 0.18))
		crown_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(crown_node)
	var trunk_spots: Array[Vector2] = []
	for i in deciduous.size():
		if i % 4 == 0 and deciduous[i].y > -15565.0:
			trunk_spots.append(deciduous[i])
	var trunks := MultiMesh.new()
	trunks.transform_format = MultiMesh.TRANSFORM_3D
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.20
	trunk_mesh.bottom_radius = 0.36
	trunk_mesh.height = 1.0
	trunk_mesh.radial_segments = 5
	trunks.mesh = trunk_mesh
	trunks.instance_count = trunk_spots.size()
	for i in trunk_spots.size():
		var x := trunk_spots[i].x
		var z := trunk_spots[i].y
		var y: float = terrain.height(x, z)
		trunks.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(1.0, 8.0, 1.0)), Vector3(x, y + 4.0, z)))
	var trunk_node := MultiMeshInstance3D.new()
	trunk_node.name = "north_forest_trunks"
	trunk_node.multimesh = trunks
	trunk_node.material_override = _mat(Color("#494e3f"))
	trunk_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(trunk_node)
	var pines := MultiMesh.new()
	pines.transform_format = MultiMesh.TRANSFORM_3D
	var cone := CylinderMesh.new()
	cone.top_radius = 0.05
	cone.bottom_radius = 1.0
	cone.height = 2.0
	cone.radial_segments = 7
	pines.mesh = cone
	pines.instance_count = conifers.size()
	for i in conifers.size():
		var x := conifers[i].x
		var z := conifers[i].y
		var h := rng.randf_range(19.0, 30.0)
		var w := rng.randf_range(4.0, 6.5)
		var y: float = terrain.height(x, z)
		pines.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(w, h * 0.5, w)), Vector3(x, y + h * 0.62, z)))
	var pine_node := MultiMeshInstance3D.new()
	pine_node.name = "north_forest_pines"
	pine_node.multimesh = pines
	pine_node.material_override = _mat(Color("#315244"))
	pine_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pine_node)
	var shrubs := MultiMesh.new()
	shrubs.transform_format = MultiMesh.TRANSFORM_3D
	var shrub_mesh := SphereMesh.new()
	shrub_mesh.radial_segments = 6
	shrub_mesh.rings = 3
	shrubs.mesh = shrub_mesh
	shrubs.instance_count = placement.size()
	for i in placement.size():
		var x := placement[i].x + rng.randf_range(-2.0, 2.0)
		var z := placement[i].y + rng.randf_range(1.0, 4.0)
		var y: float = terrain.height(x, z)
		var h := rng.randf_range(2.8, 7.0)
		shrubs.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(rng.randf_range(7.0, 12.0), h, rng.randf_range(4.0, 8.0))), Vector3(x, y + h * 0.45, z)))
	var understory := MultiMeshInstance3D.new()
	understory.name = "north_canopy_understory"
	understory.multimesh = shrubs
	understory.material_override = _mat(Color("#2d4b37"))
	understory.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(understory)

func _grass():
	# Small opaque blades break up the coarse survey texture in the first metres
	# beyond the playable edge. A single MultiMesh keeps the foreground cheap.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for blade in 3:
		var a := blade * TAU / 3.0
		var side := Vector3(cos(a), 0.0, sin(a))
		for v in [-side * 0.10, Vector3.UP * 0.20 + side * 0.03, side * 0.10]:
			st.add_vertex(v)
	st.generate_normals()
	var mesh := st.commit()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = 8500
	var rng := RandomNumberGenerator.new()
	rng.seed = 15370
	for i in mm.instance_count:
		var x := rng.randf_range(-5500.0, -4900.0)
		var z := rng.randf_range(-15700.0, -15100.0)
		var y: float = terrain.height(x, z)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.7, 1.5))
		mm.set_instance_transform(i, Transform3D(basis, Vector3(x, y + 0.22, z)))
	var mi := MultiMeshInstance3D.new()
	mi.name = "north_pasture_grass"
	mi.multimesh = mm
	mi.material_override = _mat(Color("#75954e"))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

static func _build_near_ground_arrays(t: Node3D, out: Array):
	var nx := 150
	var nz := 162
	var step: float = float(t.px)
	var x0: float = floorf((-5500.0 - t.origin.x) / step) * step + t.origin.x
	var z0: float = floorf((-15748.0 - t.origin.y) / step) * step + t.origin.y
	var stride := nx + 1
	var vcount := stride * (nz + 1)
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var norms := PackedVector3Array()
	verts.resize(vcount)
	uvs.resize(vcount)
	norms.resize(vcount)
	var idx := 0
	for j in nz + 1:
		var z := z0 + j * step
		for i in stride:
			var x := x0 + i * step
			verts[idx] = Vector3(x, t.height(x, z) + 0.025, z)
			uvs[idx] = Vector2(x, z) * 0.25
			idx += 1
	var inv_2s := 1.0 / (2.0 * step)
	for j in nz + 1:
		var jm := maxi(0, j - 1) * stride
		var jp := mini(nz, j + 1) * stride
		var jr := j * stride
		for i in stride:
			var im := maxi(0, i - 1)
			var ip := mini(nx, i + 1)
			var dx := (verts[jr + ip].y - verts[jr + im].y) * inv_2s
			var dz := (verts[jp + i].y - verts[jm + i].y) * inv_2s
			norms[jr + i] = Vector3(-dx, 1.0, -dz).normalized()
	var indices := PackedInt32Array()
	indices.resize(nx * nz * 6)
	var w := 0
	for j in nz:
		var row := j * stride
		for i in nx:
			var a := row + i
			var b := a + 1
			var c := a + stride
			var d := c + 1
			indices[w] = a; indices[w + 1] = b; indices[w + 2] = d
			indices[w + 3] = a; indices[w + 4] = d; indices[w + 5] = c
			w += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	out.append(arrays)

func _finish_near_ground_detail():
	if _near_detail_out.is_empty(): return
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _near_detail_out[0])
	_near_detail_out.clear()
	var mi := MeshInstance3D.new()
	mi.name = "north_pasture_detail"
	mi.mesh = mesh
	var material := _mat(Color("#d8e8cf"))
	material.albedo_texture = terrain._noise_tex(Color("#7C8A44"), 0.08, 0.92, 0)[0]
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _near_ground_detail():
	# Match Terrain3D's four-metre grid and diagonal exactly: coarser overlay
	# triangles float over its saddles and leave dark wedges at eye level.
	_near_detail_out.clear()
	_build_near_ground_arrays(terrain, _near_detail_out)
	_finish_near_ground_detail()

func _farms():
	for farm in [[-5220.0, -15640.0, Color("#a94e3c")], [-4950.0, -15780.0, Color("#ddd2b5")]]:
		var at := Vector3(farm[0], terrain.height(farm[0], farm[1]), farm[1])
		var body := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(18.0, 7.0, 12.0)
		body.mesh = box
		body.position = at + Vector3.UP * 3.5
		body.material_override = _mat(farm[2])
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(body)
		var roof := MeshInstance3D.new()
		var top := PrismMesh.new()
		top.size = Vector3(20.0, 4.0, 14.0)
		roof.mesh = top
		roof.position = at + Vector3.UP * 9.0
		roof.material_override = _mat(Color("#5d584b"))
		roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(roof)
	# A small silo and machine shed make the near red barn read as a farm.
	var sy: float = terrain.height(-5238.0, -15643.0)
	var silo := MeshInstance3D.new()
	silo.name = "north_farm_silo"
	var barrel := CylinderMesh.new()
	barrel.top_radius = 2.5
	barrel.bottom_radius = 2.5
	barrel.height = 12.0
	barrel.radial_segments = 8
	silo.mesh = barrel
	silo.position = Vector3(-5238.0, sy + 6.0, -15643.0)
	silo.material_override = _mat(Color("#b9b3a2"))
	add_child(silo)
	var silo_top := MeshInstance3D.new()
	var cap := CylinderMesh.new()
	cap.top_radius = 0.05
	cap.bottom_radius = 2.8
	cap.height = 2.8
	cap.radial_segments = 8
	silo_top.mesh = cap
	silo_top.position = Vector3(-5238.0, sy + 13.4, -15643.0)
	silo_top.material_override = _mat(Color("#665f58"))
	add_child(silo_top)
	var shed := MeshInstance3D.new()
	var shed_box := BoxMesh.new()
	shed_box.size = Vector3(9.0, 4.0, 7.0)
	shed.mesh = shed_box
	shed.position = Vector3(-5199.0, terrain.height(-5199.0, -15651.0) + 2.0, -15651.0)
	shed.material_override = _mat(Color("#aba997"))
	add_child(shed)
	# The track follows the same height source as the field and stays decorative.
	var lane := SurfaceTool.new()
	lane.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 72:
		var z := -15370.0 - i * 4.0
		var x := -5200.0 - i * 0.36
		for cross in 5:
			var px := x - 2.0 + float(cross)
			lane.add_vertex(Vector3(px, terrain.height(px, z) + 0.06, z))
	for i in 71:
		for cross in 4:
			var a := i * 5 + cross
			for v in [a, a + 5, a + 6, a, a + 6, a + 1]:
				lane.add_index(v)
	lane.generate_normals()
	var lane_node := MeshInstance3D.new()
	lane_node.name = "north_farm_lane"
	lane_node.mesh = lane.commit()
	lane_node.material_override = _mat(Color("#8f8e70"))
	lane_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lane_node)
	# Field rails frame the near end of the pasture while keeping the farm lane
	# open. They are close enough to read as rails from the boundary camera.
	var fence_points: Array[Vector2] = []
	for side in 2:
		for i in 8:
			var x := (-5250.0 if side == 0 else -5185.0) + i * 5.0
			var z := -15396.0 - 0.055 * absf(x + 5200.0)
			fence_points.append(Vector2(x, z))
	var posts := MultiMesh.new()
	posts.transform_format = MultiMesh.TRANSFORM_3D
	var post_mesh := BoxMesh.new()
	post_mesh.size = Vector3(0.25, 1.7, 0.25)
	posts.mesh = post_mesh
	posts.instance_count = fence_points.size()
	for i in fence_points.size():
		var x := fence_points[i].x
		var z := fence_points[i].y
		var y: float = terrain.height(x, z)
		posts.set_instance_transform(i, Transform3D(Basis(), Vector3(x, y + 0.85, z)))
	var fence := MultiMeshInstance3D.new()
	fence.name = "north_farm_fence"
	fence.multimesh = posts
	fence.material_override = _mat(Color("#8c8261"))
	fence.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fence)
	var rails := MultiMesh.new()
	rails.transform_format = MultiMesh.TRANSFORM_3D
	var rail_mesh := BoxMesh.new()
	rail_mesh.size = Vector3(5.12, 0.20, 0.20)
	rails.mesh = rail_mesh
	rails.instance_count = 28
	for i in 14:
		var side := 0 if i < 7 else 1
		var j := i if side == 0 else i - 7
		var x := (-5250.0 if side == 0 else -5185.0) + (j + 0.5) * 5.0
		var z := -15396.0 - 0.055 * absf(x + 5200.0)
		var y: float = terrain.height(x, z)
		for level in 2:
			rails.set_instance_transform(i * 2 + level, Transform3D(Basis(), Vector3(x, y + 0.58 + level * 0.57, z)))
	var rail_node := MultiMeshInstance3D.new()
	rail_node.name = "north_farm_fence_rails"
	rail_node.multimesh = rails
	rail_node.material_override = _mat(Color("#8c8261"))
	rail_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rail_node)
