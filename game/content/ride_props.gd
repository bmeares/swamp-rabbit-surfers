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

# Worn, hand-planed edges: a flat face on every side, and between them a band whose normals run from one face to the next.
const EDGE_M := .05
static var _planed: Array = []       # [corner signs, normals], three to a triangle, the same for every box
static func _box(st: SurfaceTool, size: Vector3, at: Vector3, color: Color, rotation := Vector3.ZERO):
	var half := size * .5
	var edge := minf(EDGE_M, minf(half.x, minf(half.y, half.z)) * .55)
	if edge < .006:
		var mesh := BoxMesh.new(); mesh.size = size
		_part(st, mesh, at, color, rotation)
		return
	if _planed.is_empty(): _planed = _plane()
	var basis := Basis.from_euler(rotation)
	var core := half - Vector3.ONE * edge
	var corners: PackedVector3Array = _planed[0]
	var normals: PackedVector3Array = _planed[1]
	st.set_color(color)
	for i in corners.size():
		st.set_normal(basis * normals[i])
		st.add_vertex(at + basis * (core * corners[i] + normals[i] * edge))

static func _plane() -> Array:
	var corners := PackedVector3Array()
	var normals := PackedVector3Array()
	var out := func(s: Vector3, axis: int) -> Vector3:
		var n := Vector3.ZERO; n[axis] = s[axis]
		return n
	var face := func(three: Array):      # each: [corner, the axis of the side it belongs to]
		var n := three.map(func(c): return out.call(c[0], c[1]))
		var v := range(3).map(func(i): return three[i][0] + n[i] * .5)
		var flip: bool = (v[1] - v[0]).cross(v[2] - v[0]).dot(n[0] + n[1] + n[2]) > 0.0
		for i in ([0, 2, 1] if flip else [0, 1, 2]):
			corners.append(three[i][0]); normals.append(n[i])
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for a in [-1.0, 1.0]:
			var q := []
			for uv in [[-1.0, -1.0], [1.0, -1.0], [1.0, 1.0], [-1.0, 1.0]]:
				var s := Vector3.ZERO; s[axis] = a; s[u] = uv[0]; s[v] = uv[1]
				q.append([s, axis])
			face.call([q[0], q[1], q[2]]); face.call([q[0], q[2], q[3]])
			for b in [-1.0, 1.0]:                    # the edge between the sides across `axis` and across `u`
				var s0 := Vector3.ZERO; s0[axis] = a; s0[u] = b; s0[v] = -1.0
				var s1 := s0; s1[v] = 1.0
				face.call([[s0, axis], [s1, axis], [s1, u]]); face.call([[s0, axis], [s1, u], [s0, u]])
	for x in [-1.0, 1.0]:
		for y in [-1.0, 1.0]:
			for z in [-1.0, 1.0]:
				var s := Vector3(x, y, z)
				face.call([[s, 0], [s, 1], [s, 2]])
	return [corners, normals]

static func _tube(st: SurfaceTool, radius: float, length: float, at: Vector3, color: Color, rotation := Vector3.ZERO):
	var mesh := CylinderMesh.new(); mesh.top_radius = radius; mesh.bottom_radius = radius
	mesh.height = length; mesh.radial_segments = 12; mesh.rings = 1
	_part(st, mesh, at, color, rotation)

static func _pennant(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color):
	for points in [[a, b, c], [c, b, a]]:
		var normal: Vector3 = (points[2] - points[0]).cross(points[1] - points[0]).normalized()   # clockwise is the front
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
			"banner_half0", "banner_half1":
				# Each delivered load raises its own half immediately. Both share
				# the completed banner's footprint and use one cached surface.
				var side := -1.0 if kind == "banner_half0" else 1.0
				_tube(st, .08, 3.3, Vector3(side * 2.2, 1.65, 0), WOOD)
				_box(st, Vector3(.55, .15, .55), Vector3(side * 2.2, .075, 0), DARK)
				_tube(st, .12, .14, Vector3(side * 2.2, 3.29, 0), GOLD)
				_box(st, Vector3(2.08, .68, .035), Vector3(side * 1.1, 2.72, 0), TEAL)
				for y in [2.42, 3.02]: _box(st, Vector3(2.08, .025, .05), Vector3(side * 1.1, y, 0), CREAM)
				for i in 6:
					var x := side * (i * .35 + .1)
					_pennant(st, Vector3(x, 2.24, .01), Vector3(x + side * .27, 2.24, .01), Vector3(x + side * .135, 1.88, .01), GOLD if i % 2 == 0 else CREAM)
			"welcome_table":
				for x in [-.72, .72]:
					for z in [-.30, .30]: _box(st, Vector3(.085, .80, .085), Vector3(x, .40, z), WOOD)
				_box(st, Vector3(1.90, .07, .86), Vector3(0, .82, 0), WOOD)
				_box(st, Vector3(1.83, .54, .075), Vector3(0, 1.29, 0), DARK)
				for x in [-.88, .88]: _box(st, Vector3(.045, .54, .09), Vector3(x, 1.29, 0), CREAM)
				for y in [1.02, 1.56]: _box(st, Vector3(1.83, .045, .09), Vector3(0, y, 0), CREAM)
				for x in [-.71, .71]: _box(st, Vector3(.05, .35, .05), Vector3(x, .96, 0), WOOD)
				# The map is already here. The crew publishes it and opens the
				# rest area; no additional item or invented errand is needed.
				_box(st, Vector3(1.10, .012, .60), Vector3(-.14, .863, 0), CREAM)
				for z in [-.20, .17]: _tube(st, .045, .28, Vector3(.65, 1.00, z), TEAL)
			"route_map":
				# A physical loop on the tabletop with the checked approaches
				# meeting it. Coordinates live only within this removable prop.
				for z in [-.19, .19]: _box(st, Vector3(.70, .013, .025), Vector3(-.14, .877, z), TEAL)
				for x in [-.49, .21]: _box(st, Vector3(.025, .013, .38), Vector3(x, .877, 0), TEAL)
				_box(st, Vector3(.20, .013, .025), Vector3(-.59, .877, .05), TEAL)
				for at in [Vector3(-.49, .892, -.19), Vector3(.21, .892, -.19), Vector3(.21, .892, .19), Vector3(-.49, .892, .19)]:
					_tube(st, .046, .025, at, GOLD)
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
