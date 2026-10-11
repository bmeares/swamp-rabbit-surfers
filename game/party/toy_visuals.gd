extends RefCounted
# Original, low-poly playground gear. Three shared material groups per weapon,
# baked once into meshes; muzzle is -Z, no assets, collision, or imported textures.
static var _meshes := {}
static var _materials := {}
const ORANGE := Color("ff9138")
const CREAM := Color("f5eacb")
const COLORS := {"foam": Color("42bfc8"), "paint": Color("df70b2"), "pickleball": Color("88bd55")}

static func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh

static func _tube(radius: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 10
	mesh.rings = 1
	return mesh

static func _ball(radius: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 10
	mesh.rings = 4
	return mesh

static func _part(mesh: Mesh, at: Vector3, color: Color, rotation := Vector3.ZERO) -> Array:
	return [mesh, Transform3D(Basis.from_euler(rotation), at), color]

static func _parts(kind: String) -> Array:
	var c: Color = COLORS.get(kind, COLORS.foam)
	if kind == "pickleball":
		return [
			_part(_tube(.23,.045), Vector3(0,.18,-.13),c,Vector3(PI/2,0,0)),
			_part(_box(Vector3(.07,.27,.07)),Vector3(0,-.08,-.13),CREAM),
			_part(_ball(.075),Vector3(.25,.19,-.23),ORANGE),
		]
	if kind == "paint":
		return [
			_part(_box(Vector3(.26,.22,.35)),Vector3(0,.03,-.12),c),
			_part(_tube(.11,.25),Vector3(0,.23,-.06),CREAM),
			_part(_tube(.06,.20),Vector3(0,.04,-.37),CREAM,Vector3(PI/2,0,0)),
			_part(_tube(.075,.07),Vector3(0,.04,-.48),ORANGE,Vector3(PI/2,0,0)),
			_part(_box(Vector3(.09,.21,.12)),Vector3(0,-.17,0),c),
		]
	return [
		_part(_box(Vector3(.24,.19,.42)),Vector3(0,.04,-.13),c),
		_part(_tube(.065,.19),Vector3(0,.04,-.43),CREAM,Vector3(PI/2,0,0)),
		_part(_tube(.078,.075),Vector3(0,.04,-.54),ORANGE,Vector3(PI/2,0,0)),
		_part(_box(Vector3(.095,.23,.14)),Vector3(0,-.16,.02),CREAM),
		_part(_box(Vector3(.20,.10,.12)),Vector3(0,.04,.12),ORANGE),
	]

static func _bake(key: String, parts: Array) -> Array:
	if _meshes.has(key): return _meshes[key]
	var groups := {}
	for part in parts:
		var color: Color = part[2]
		if not groups.has(color):
			var tool := SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			groups[color] = tool
		groups[color].append_from(part[0], 0, part[1])
	var out := []
	for color: Color in groups:
		if not _materials.has(color):
			var material := StandardMaterial3D.new()
			material.albedo_color = color
			material.roughness = .78
			_materials[color] = material
		var mesh: ArrayMesh = groups[color].commit()
		mesh.surface_set_material(0, _materials[color])
		out.append(mesh)
	_meshes[key] = out
	return out

static func _node(key: String, parts: Array) -> Node3D:
	var root := Node3D.new()
	root.name = key
	for mesh: ArrayMesh in _bake(key, parts):
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(instance)
	return root

static func weapon(kind: String) -> Node3D:
	return _node("Toy_" + kind, _parts(kind))

static func stand(kind: String) -> Node3D:
	var c: Color = COLORS.get(kind, COLORS.foam)
	var parts := [
		_part(_box(Vector3(.74,.65,.6)),Vector3(0,.325,0),CREAM),
		_part(_box(Vector3(.77,.06,.63)),Vector3(0,.69,0),c),
		_part(_box(Vector3(.58,.24,.025)),Vector3(0,.43,-.313),c),
	]
	for part in _parts(kind):
		part[1].origin += Vector3(0,1.02,0)
		parts.append(part)
	return _node("ToyStand_" + kind, parts)
