extends RefCounted
# b35 EXPLORE: shared looks for secrets: the distance glint (glint.gdshader), the light shaft (beam.gdshader), the
# golden ear pickup and the golden cache coin. Primitive meshes only (PS1/PS2 kit), no lights, no shadows.
const GOLD := Color("ffd34d")
static var _mats := {}

static func _shader_mat(path: String, tint: Color, extra := {}) -> ShaderMaterial:
	var key := "%s|%s|%s" % [path, tint.to_html(), str(extra)]
	if _mats.has(key): return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = load(path)
	m.set_shader_parameter("tint", tint)
	for k in extra: m.set_shader_parameter(k, extra[k])
	_mats[key] = m
	return m

static func gold_mat(glow := 0.6) -> StandardMaterial3D:
	var key := "gold|%.2f" % glow
	if _mats.has(key): return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = GOLD
	m.metallic = 0.55
	m.roughness = 0.3
	m.emission_enabled = true
	m.emission = Color("b5761a")
	m.emission_energy_multiplier = glow
	_mats[key] = m
	return m

static func flat_mat(c: Color, glow := 0.0) -> StandardMaterial3D:
	var key := "flat|%s|%.2f" % [c.to_html(), glow]
	if _mats.has(key): return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.85
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	_mats[key] = m
	return m

# The twinkling star; range_end m is how far it is drawn.
static func star(parent: Node3D, at: Vector3, tint := Color(1.0, 0.82, 0.38), range_end := 450.0, size := 0.7) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var mi := MeshInstance3D.new()
	mi.name = "Glint"
	mi.mesh = q
	mi.material_override = _shader_mat("res://explore/glint.gdshader", tint, {"base_size": size})
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at
	mi.visibility_range_end = range_end
	mi.extra_cull_margin = 8.0
	parent.add_child(mi)
	return mi

static func beam(parent: Node3D, at: Vector3, tint := Color(1.0, 0.8, 0.35), height := 26.0, range_end := 600.0) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = 0.55
	c.bottom_radius = 0.3
	c.height = height
	c.radial_segments = 10
	c.rings = 1
	c.cap_top = false
	c.cap_bottom = false
	var mi := MeshInstance3D.new()
	mi.name = "Beam"
	mi.mesh = c
	mi.material_override = _shader_mat("res://explore/beam.gdshader", tint)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at + Vector3.UP * height * 0.5
	mi.visibility_range_end = range_end
	parent.add_child(mi)
	return mi

static func _part(parent: Node3D, mesh: Mesh, at: Vector3, mat: Material, rot := Vector3.ZERO, scale := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	mi.rotation_degrees = rot
	mi.scale = scale
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

# A long golden rabbit ear (a stretched sphere with a warm inner face), ~0.7 m tall.
static func ear_mesh(parent: Node3D, at := Vector3.ZERO, scale := 1.0, glow := 0.7) -> Node3D:
	var n := Node3D.new()
	n.position = at
	n.scale = Vector3.ONE * scale
	parent.add_child(n)
	var s := SphereMesh.new()
	s.radius = 0.5
	s.height = 1.0
	s.radial_segments = 12
	s.rings = 6
	# One gold rabbit head with paired ears; shared by world pickups, cart and store.
	var gold := gold_mat(glow)
	var pink := flat_mat(Color("ffb07a"), 0.5)
	var dark := flat_mat(Color("513c28"))
	_part(n, s, Vector3.ZERO, gold, Vector3.ZERO, Vector3(0.42, 0.36, 0.30)).name = "RabbitHead"
	for side: float in [-1.0, 1.0]:
		_part(n, s, Vector3(side * 0.11, 0.38, 0), gold, Vector3(0, 0, -side * 0.14), Vector3(0.17, 0.60, 0.12)).name = "RabbitEarLeft" if side < 0 else "RabbitEarRight"
		_part(n, s, Vector3(side * 0.11, 0.39, -0.055), pink, Vector3(0, 0, -side * 0.14), Vector3(0.08, 0.44, 0.035))
		_part(n, s, Vector3(side * 0.085, 0.035, -0.137), dark, Vector3.ZERO, Vector3(0.036, 0.045, 0.024))
		_part(n, s, Vector3(side * 0.047, -0.067, -0.145), gold, Vector3.ZERO, Vector3(0.105, 0.088, 0.085))
	_part(n, s, Vector3(0, -0.033, -0.197), pink, Vector3.ZERO, Vector3(0.047, 0.035, 0.025))
	return n

# The golden cache: a fat coin with a rabbit relief and a small pile under it.
static func cache_mesh(parent: Node3D, at := Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.position = at
	parent.add_child(n)
	var c := CylinderMesh.new()
	c.top_radius = 0.55
	c.bottom_radius = 0.55
	c.height = 0.14
	c.radial_segments = 18
	c.rings = 1
	_part(n, c, Vector3.ZERO, gold_mat(0.9), Vector3(90, 0, 0))
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	s.radial_segments = 8
	s.rings = 4
	for side in [-1.0, 1.0]:
		for part in [[Vector3(0, -0.09, 0.08), Vector3(0.24, 0.26, 0.04)], [Vector3(0, 0.13, 0.08), Vector3(0.15, 0.15, 0.04)],
				[Vector3(-0.08, 0.32, 0.08), Vector3(0.055, 0.16, 0.04)], [Vector3(0.08, 0.32, 0.08), Vector3(0.055, 0.16, 0.04)]]:
			_part(n, s, part[0] * Vector3(1, 1, side), flat_mat(Color("fff2bb"), 0.3), Vector3.ZERO, part[1])
	return n
