extends RefCounted
# One cached vertex-colored mesh per prop, authored in meters. Event furniture
# sits beside the paths: no new collision can catch a rider or change the city.
const TEAL := Color("277f7b")
const CREAM := Color("f4e6bd")
const GOLD := Color("e8b855")
const WOOD := Color("996e44")
const DARK := Color("253f40")
static var meshes: Dictionary = {}
static var material: StandardMaterial3D

static func _part(st: SurfaceTool, mesh: PrimitiveMesh, at: Vector3, color: Color, rotation := Vector3.ZERO):
	var a := mesh.get_mesh_arrays()
	var basis := Basis.from_euler(rotation)
	var indices: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var vertices: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	for i in (indices if not indices.is_empty() else range(vertices.size())):
		st.set_color(color)
		st.set_normal(basis * normals[i])
		st.add_vertex(at + basis * vertices[i])

static func _box(st: SurfaceTool, size: Vector3, at: Vector3, color: Color, rotation := Vector3.ZERO):
	var mesh := BoxMesh.new(); mesh.size = size
	_part(st, mesh, at, color, rotation)

static func _tube(st: SurfaceTool, radius: float, length: float, at: Vector3, color: Color, rotation := Vector3.ZERO):
	var mesh := CylinderMesh.new(); mesh.top_radius = radius; mesh.bottom_radius = radius
	mesh.height = length; mesh.radial_segments = 12; mesh.rings = 1
	_part(st, mesh, at, color, rotation)

static func _pennant(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color):
	for points in [[a, b, c], [c, b, a]]:
		var normal: Vector3 = (points[1] - points[0]).cross(points[2] - points[0]).normalized()
		for point in points:
			st.set_color(color); st.set_normal(normal); st.add_vertex(point)

static func model(kind: String) -> Node3D:
	if not meshes.has(kind):
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
		match kind:
			"board":
				for x in [-.46, .46]:
					for z in [-.28, .28]: _box(st, Vector3(.075, 1.35, .075), Vector3(x, .65, z), WOOD, Vector3(z * .45, 0, 0))
				_box(st, Vector3(1.08, .72, .075), Vector3(0, 1.03, 0), DARK)
				for x in [-.51, .51]: _box(st, Vector3(.04, .72, .09), Vector3(x, 1.03, 0), CREAM)
				for y in [.69, 1.37]: _box(st, Vector3(1.08, .04, .09), Vector3(0, y, 0), CREAM)
				# Large quiet direction arrow, readable without floating instruction text.
				for side in [-1, 1]:
					_box(st, Vector3(.48, .10, .012), Vector3(-.04, 1.04, side * .047), GOLD)
					_pennant(st, Vector3(.35, 1.04, side * .048), Vector3(.12, 1.26, side * .048), Vector3(.12, .82, side * .048), GOLD)
				_box(st, Vector3(.86, .055, .55), Vector3(0, .27, 0), WOOD)
			"roll":
				_tube(st, .13, 2.25, Vector3.ZERO, CREAM, Vector3(0, 0, PI / 2))
				for x in [-.84, .84]:
					_tube(st, .143, .07, Vector3(x, 0, 0), TEAL, Vector3(0, 0, PI / 2))
					_box(st, Vector3(.09, .075, .07), Vector3(x, .14, 0), GOLD)
				for x in [-1.18, 1.18]: _tube(st, .045, .16, Vector3(x, 0, 0), WOOD, Vector3(0, 0, PI / 2))
			"cradle":
				for x in [-.8, .8]:
					_box(st, Vector3(.14, .66, .14), Vector3(x, .33, 0), WOOD)
					_box(st, Vector3(.3, .08, .75), Vector3(x, .08, 0), DARK)
					_box(st, Vector3(.24, .08, .5), Vector3(x, .68, 0), TEAL)
				_box(st, Vector3(1.6, .07, .12), Vector3(0, .4, 0), WOOD)
			"welcome":
				for x in [-2.2, 2.2]:
					_tube(st, .08, 3.3, Vector3(x, 1.65, 0), WOOD)
					_box(st, Vector3(.55, .15, .55), Vector3(x, .075, 0), DARK)
					_tube(st, .12, .14, Vector3(x, 3.29, 0), GOLD)
				_box(st, Vector3(4.28, .68, .035), Vector3(0, 2.72, 0), TEAL)
				for y in [2.42, 3.02]: _box(st, Vector3(4.28, .025, .05), Vector3(0, y, 0), CREAM)
				for i in 12:
					var x := -2.1 + i * .35
					var y := 2.26 - .25 * (1.0 - pow(x / 2.1, 2))
					_pennant(st, Vector3(x, y, .01), Vector3(x + .27, y, .01), Vector3(x + .135, y - .36, .01), GOLD if i % 2 == 0 else CREAM)
			"bench":
				for x in [-.65, .65]:
					_box(st, Vector3(.12, .5, .55), Vector3(x, .25, 0), DARK)
					_box(st, Vector3(.10, .90, .08), Vector3(x, .5, .22), DARK)
				for z in [-.19, -.04, .11]: _box(st, Vector3(1.65, .055, .12), Vector3(0, .53, z), WOOD)
				for y in [.72, .88]: _box(st, Vector3(1.65, .12, .055), Vector3(0, y, .22), WOOD)
		st.index(); meshes[kind] = st.commit()
	if material == null:
		material = StandardMaterial3D.new(); material.vertex_color_use_as_albedo = true; material.vertex_color_is_srgb = true; material.roughness = .88
	var node := MeshInstance3D.new(); node.name = "Ride_" + kind
	node.mesh = meshes[kind]; node.material_override = material
	node.visibility_range_end = 170.0; node.visibility_range_end_margin = 20.0
	return node

static func caption(parent: Node3D, text: String, at: Vector3, width := 2.8):
	# Label3D reads from +Z. Give each side its own outward face, safely in
	# front of the cloth, so the reverse never shows mirrored or hidden text.
	for side in [-1, 1]:
		var label := Label3D.new(); label.name = "RideCaptionFront" if side == 1 else "RideCaptionBack"; label.text = text
		label.font_size = 64; label.pixel_size = width / maxf(1, text.length() * 37)
		label.modulate = CREAM; label.outline_size = 2; label.outline_modulate = DARK
		label.no_depth_test = false; label.shaded = false; label.double_sided = false
		label.position = Vector3(at.x, at.y, absf(at.z) * side); label.rotation.y = PI if side == -1 else 0.0
		label.visibility_range_end = 75; label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(label)
