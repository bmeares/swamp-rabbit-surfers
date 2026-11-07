extends RefCounted
# Original playground gear, baked once per style. Textured shells, grips, vents,
# safety muzzles and fixings stay in a small shared set of draw calls.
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
	var out := [
		_part(_box(Vector3(.25,.22,.43)),Vector3(0,.04,-.12),c),
		_part(_tube(.09,.30),Vector3(0,.04,-.42),CREAM,Vector3(PI/2,0,0)),
		_part(_tube(.107,.085),Vector3(0,.04,-.60),ORANGE,Vector3(PI/2,0,0)),
		_part(_tube(.065,.09),Vector3(0,.04,-.646),Color("263d4b"),Vector3(PI/2,0,0)),
		_part(_box(Vector3(.10,.26,.14)),Vector3(0,-.17,.025),Color("263d4b"),Vector3(-.18,0,0)),
		_part(_box(Vector3(.23,.11,.14)),Vector3(0,.04,.16),ORANGE),
		_part(_box(Vector3(.18,.06,.34)),Vector3(0,.18,-.12),CREAM),
		_part(_box(Vector3(.04,.065,.055)),Vector3(0,.24,-.265),ORANGE),
		_part(_box(Vector3(.11,.035,.045)),Vector3(0,.24,.015),Color("263d4b")),
		_part(_box(Vector3(.035,.15,.035)),Vector3(0,-.16,-.15),CREAM),
		_part(_box(Vector3(.04,.035,.18)),Vector3(0,-.235,-.08),CREAM),
		_part(_box(Vector3(.025,.09,.028)),Vector3(0,-.12,-.085),ORANGE,Vector3(.3,0,0)),
		_part(_tube(.095,.25),Vector3(0,-.10,-.30),c,Vector3(PI/2,0,0)),
	]
	for side in [-1,1]:
		out.append(_part(_box(Vector3(.018,.135,.29)),Vector3(side*.133,.035,-.10),c.lightened(.25)))
		for vent in 4:
			out.append(_part(_box(Vector3(.025,.065,.018)),Vector3(side*.145,.06,-.21+vent*.048),Color("263d4b"),Vector3(.2,0,0)))
		for z in [-.27,.04]:
			out.append(_part(_tube(.022,.022),Vector3(side*.148,-.023,z),CREAM,Vector3(0,0,PI/2)))
	for band in 4:
		out.append(_part(_box(Vector3(.108,.016,.145)),Vector3(0,-.10-band*.043,.034),CREAM))
	for ring in 3:
		out.append(_part(_tube(.097,.018),Vector3(0,.04,-.43-ring*.05),ORANGE,Vector3(PI/2,0,0)))
	return out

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
			var material: StandardMaterial3D = preload("res://party/arena_art.gd").mat("rubber" if color==Color("263d4b") else "plastic",color)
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
	var root:=_node("Toy_" + kind, _parts(kind))
	root.set_script(preload("res://party/toy_weapon_pose.gd"))
	return root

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
