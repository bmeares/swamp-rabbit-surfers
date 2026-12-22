extends Node3D
## A small modelling kit for painted timber, metalwork and rounded forms.
## Static parts share one MultiMesh per shape per block, including their shadows.
const UP = Vector3.UP
const X = Vector3.RIGHT
const Z = Vector3.BACK
static var shapes := {}
var batches := {}
var finish_type := 1.0
var origin := Transform3D.IDENTITY

static func _shape(kind: String) -> Mesh:
	if shapes.has(kind): return shapes[kind]
	if kind == "leaves":
		shapes[kind] = spray()
		return shapes[kind]
	var mesh: PrimitiveMesh
	match kind:
		"box": mesh = BoxMesh.new()
		"ring":
			var ring := TorusMesh.new()
			ring.outer_radius = 1.0
			ring.inner_radius = 0.84
			ring.rings = 40
			ring.ring_segments = 8
			mesh = ring
		"pipe", "cone":
			var pipe := CylinderMesh.new()
			pipe.radial_segments = 7
			pipe.rings = 0
			pipe.height = 1.0
			pipe.bottom_radius = 1.0
			pipe.top_radius = 1.0 if kind == "pipe" else 0.07
			mesh = pipe
		_:
			var ball := SphereMesh.new()
			ball.radius = 1.0
			ball.height = 2.0
			ball.radial_segments = 16 if kind == "round" else 6
			ball.rings = 9 if kind == "round" else 3
			mesh = ball
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://sunday/paint.gdshader")
	mesh.material = mat
	shapes[kind] = mesh
	return mesh

func part(kind: String, p: Vector3, size: Vector3, paint, rot := Basis.IDENTITY):
	var xf := origin * Transform3D(rot.scaled_local(size), p)
	var key := Vector3i(floori(xf.origin.x/16), floori(xf.origin.z/16), 0)
	if not batches.has(key): batches[key] = {}
	var cell: Dictionary = batches[key]
	if not cell.has(kind): cell[kind] = []
	var color := Color(paint) if paint is String else Color(paint)
	color.a = finish_type
	cell[kind].append([xf, color])

func ball(p, size, paint, rot := Basis.IDENTITY):
	part("round", p, size, paint, rot)

func puff(p, size, paint, rot := Basis.IDENTITY):
	part("bud", p, size, paint, rot)

func box(p, size, paint, rot := Basis.IDENTITY):
	part("box", p, size, paint, rot)

func rod(a: Vector3, b: Vector3, radius: float, paint, taper := false):
	part("cone" if taper else "pipe", (a+b)*0.5, Vector3(radius,a.distance_to(b),radius),paint,Basis(Quaternion(UP,a.direction_to(b))))

func beam(a: Vector3, b: Vector3, width: float, height: float, paint):
	part("box", (a+b)*0.5, Vector3(width,height,a.distance_to(b)),paint,Basis.looking_at(a.direction_to(b),UP))

func finish():
	for cell in batches.values():
		for kind in cell:
			var entries: Array = cell[kind]
			var m := MultiMesh.new()
			m.mesh = _shape(kind)
			m.transform_format = MultiMesh.TRANSFORM_3D
			m.use_colors = true
			m.instance_count = entries.size()
			for i in entries.size():
				m.set_instance_transform(i, entries[i][0])
				m.set_instance_color(i, entries[i][1])
			var model := MultiMeshInstance3D.new()
			model.multimesh = m
			model.name = kind
			add_child(model)
	batches.clear()

## Follow a spline with a continuous oval section. Transport the previous
## cross section along the tangent so cuffs and curls don't twist at bends.
func sweep(points: Array, widths: Array, paint, depth := 1., steps := 3, sides := 10):
	var centers := PackedVector3Array()
	var radii := PackedFloat32Array()
	var last := points.size()-1
	for j in last:
		var start: Vector3 = points[j]
		for i in steps:
			var u := float(i)/steps
			centers.append(start.cubic_interpolate(points[j+1],points[maxi(j-1,0)],points[mini(j+2,last)],u))
			radii.append(lerpf(widths[j],widths[j+1],u))
	centers.append(points[last])
	radii.append(widths[last])
	var rows := []
	var normal := Z
	for j in centers.size():
		var axis := centers[maxi(0,j-1)].direction_to(centers[mini(j+1,centers.size()-1)])
		if absf(normal.dot(axis))>.999: normal = X
		var across := axis.cross(normal).normalized()
		normal = across.cross(axis)
		rows.append([0,radii[j],radii[j]*depth,0,0,Transform3D(Basis(across,axis,normal),centers[j])])
	return sew(rows,paint,sides)

## Elliptical cross sections [height, width, depth, fore/aft, sideways].
## Adjacent sections share normals, with a small rolled edge at cuffs and hems.
func sew(sections: Array, paint, count := 24):
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tint := Color(paint) if paint is String else Color(paint)
	for j in sections.size():
		var row: Array = sections[j]
		for i in count:
			var a := TAU*i/count
			tool.set_color(tint)
			tool.set_smooth_group(0)
			var pos := Vector3(cos(a)*row[1]+(row[4] if row.size()>4 else 0),row[0],sin(a)*row[2]+row[3])
			if row.size()>5: pos = row[5]*pos
			tool.add_vertex(pos)
			if j>0:
				var k := (j-1)*count
				var next := (i+1)%count
				for ix in [i,next,i+count,next,next+count,i+count]: tool.add_index(k+ix)
	tool.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = .81
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	tool.set_material(mat)
	var item := MeshInstance3D.new()
	item.mesh = tool.commit()
	add_child(item)
	return item

func shade(p: Vector3, width: float, depth: float):
	var item := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(width,depth)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://sunday/contact.gdshader")
	mesh.material = mat
	item.mesh = mesh
	item.position = p
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(item)
	return item

# A reusable, airy spray. Each leaf folds around its midrib. Soft normals
# follow the cluster envelope so little facets don't sparkle at a distance.
static func spray() -> Mesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 412
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 64:
		var a := i*2.4
		var h := rng.randf_range(-.72,.89)
		var dir := Vector3(cos(a),0,sin(a))
		var mid := dir*sqrt(1-h*h)*rng.randf_range(.29,1.0)+UP*h
		var spine := (dir+UP*rng.randf_range(-1,.8)).normalized()*rng.randf_range(.23,.45)
		var wing := dir.cross(UP)*rng.randf_range(.13,.26)
		var start := i*5
		for p in [mid-spine,mid+wing,mid+spine,mid-wing,mid+UP*.08]:
			tool.set_normal((mid+UP*.67).normalized())
			tool.add_vertex(p)
		for j in 4:
			for ix in [j,(j+1)%4,4]: tool.add_index(start+ix)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://sunday/leaves.gdshader")
	tool.set_material(mat)
	return tool.commit()
