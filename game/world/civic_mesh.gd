extends RefCounted
## Small civic landmarks share a triangle batch per finish and simple,
## independent collision hulls. All arguments are local to the owning node.

const STEEL := Color("263c38")

static func material() -> StandardMaterial3D:
	var mat:=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.roughness=.85
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	return mat

static func emit(root: Node3D, st: SurfaceTool, title: String, mat: Material, distance: float) -> MeshInstance3D:
	var node:=MeshInstance3D.new()
	node.name=title
	node.mesh=st.commit()
	node.material_override=mat
	node.visibility_range_end=distance
	root.add_child(node)
	return node

static func quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color, uvs: Array=[]):
	var normal:=(b-a).cross(c-a).normalized()
	var vertices:=[a,b,c,d]
	for i in [0,2,1,0,3,2]:
		st.set_normal(normal)
		st.set_color(tint)
		st.set_uv(uvs[i] if not uvs.is_empty() else Vector2.ZERO)
		st.add_vertex(vertices[i])

static func box(st: SurfaceTool, at: Vector3, size: Vector3, tint: Color):
	var x:=Vector3(size.x*.5,0,0)
	var y:=Vector3(0,size.y*.5,0)
	var z:=Vector3(0,0,size.z*.5)
	quad(st,at-x-y-z,at+x-y-z,at+x+y-z,at-x+y-z,tint)
	quad(st,at+x-y+z,at-x-y+z,at-x+y+z,at+x+y+z,tint)
	quad(st,at-x-y+z,at-x-y-z,at-x+y-z,at-x+y+z,tint)
	quad(st,at+x-y-z,at+x-y+z,at+x+y+z,at+x+y-z,tint)
	quad(st,at-x+y-z,at+x+y-z,at+x+y+z,at-x+y+z,tint)
	quad(st,at-x-y+z,at+x-y+z,at+x-y-z,at-x-y-z,tint)

static func beam(st: SurfaceTool, a: Vector3, b: Vector3, width: float, tint: Color):
	var along:=(b-a).normalized()
	var across:=along.cross(Vector3.UP)
	if across.length_squared()<.01: across=Vector3.RIGHT
	across=across.normalized()*width*.5
	var up:=along.cross(across).normalized()*width*.5
	quad(st,a-across-up,b-across-up,b+across-up,a+across-up,tint)
	quad(st,a+across+up,b+across+up,b-across+up,a-across+up,tint)
	quad(st,a-across+up,b-across+up,b-across-up,a-across-up,tint)
	quad(st,a+across-up,b+across-up,b+across+up,a+across+up,tint)

static func label(root: Node3D, title: String, at: Vector3, yaw: float, pixel: float, tint: Color, node_name: String):
	var sign:=Label3D.new()
	sign.name=node_name
	sign.text=title
	sign.font_size=88
	sign.pixel_size=pixel
	sign.position=at
	sign.rotation.y=yaw
	sign.modulate=tint
	sign.outline_size=5
	sign.outline_modulate=Color("263431")
	sign.shaded=true
	sign.visibility_range_end=350
	sign.double_sided=false
	root.add_child(sign)

static func batch(root: Node3D, title: String, model: Mesh, transforms: Array[Transform3D], reach: float) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = model
	mm.instance_count = transforms.size()
	for i in transforms.size(): mm.set_instance_transform(i,transforms[i])
	var node := MultiMeshInstance3D.new()
	node.name = title
	node.multimesh = mm
	node.visibility_range_end = reach
	root.add_child(node)
	return node

static func block(body: StaticBody3D, center: Vector3, size: Vector3, x_axis := Vector3.RIGHT) -> CollisionShape3D:
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.transform = Transform3D(Basis(x_axis,Vector3.UP,x_axis.cross(Vector3.UP)), center)
	body.add_child(cs)
	return cs

static func round_body(body: StaticBody3D, c: Vector3, radius: float, height: float):
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = c + Vector3.UP*height*.5
	body.add_child(cs)

# A filled top, with an optional vertical rim below it.
static func disk(st: SurfaceTool, c: Vector3, radius: float, lo: float, hi: float, top: Color, side: Color, steps := 32, axis := Vector3.RIGHT):
	var side_axis := axis.cross(Vector3.UP)
	var origin := c + Vector3.UP*hi
	for i in steps:
		var x := (axis*cos(TAU*i/steps)+side_axis*sin(TAU*i/steps))*radius
		var z := (axis*cos(TAU*(i+1)/steps)+side_axis*sin(TAU*(i+1)/steps))*radius
		if hi > lo:
			quad(st,c+x+Vector3.UP*lo,origin+x,origin+z,c+z+Vector3.UP*lo,side)
		st.set_color(top)
		st.set_normal(Vector3.UP)
		for v in [origin,origin+x,origin+z]: st.add_vertex(v)
