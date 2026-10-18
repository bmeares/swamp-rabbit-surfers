extends RefCounted
# District 356 / Field Street. Original geometry from the landscape architect's
# project photographs: https://seamonwhiteside.com/408-jackson/ . All paving
# follows the registered street surface; decorations add no blocking hulls.
const STREET := [Vector2(-676,449.5),Vector2(-650,442.7),Vector2(-609.7,432.1),Vector2(-574.9,424.3),Vector2(-556.3,420.8),Vector2(-531.4,416.7),Vector2(-524.2,417.2),Vector2(-511.3,415.6)]
const STEEL := Color("263c38")
const STONE := Color("d5c4a5")
const BRICK := Color("98583f")

static func build(world: Node3D):
	var root := Node3D.new()
	root.name = "WestEnd"
	world.add_child(root)
	var paving := SurfaceTool.new()
	paving.begin(Mesh.PRIMITIVE_TRIANGLES)
	paving.set_color(Color.WHITE)
	var furniture := SurfaceTool.new()
	furniture.begin(Mesh.PRIMITIVE_TRIANGLES)
	var length := 0.0
	for i in STREET.size()-1:
		var a: Vector2=STREET[i]
		var b: Vector2=STREET[i+1]
		var distance:=a.distance_to(b)
		var side:=(b-a).normalized().orthogonal()
		var steps:=maxi(1,ceili(distance/2.0))
		for j in steps:
			var from:=a.lerp(b,float(j)/steps)
			var to:=a.lerp(b,float(j+1)/steps)
			for band in [[-5.8,-4.1],[-4.1,4.1],[4.1,5.8]]:
				var u0:=length+distance*j/steps
				var u1:=length+distance*(j+1)/steps
				var a0:=[from+side*band[0],u0,band[0],0.0,0.0]
				var a1:=[to+side*band[0],u1,band[0],0.0,0.0]
				var a2:=[to+side*band[1],u1,band[1],0.0,0.0]
				var a3:=[from+side*band[1],u0,band[1],0.0,0.0]
				world._tri_terrain_grid(paving,a0,a1,a2,.205,false,true)
				world._tri_terrain_grid(paving,a0,a2,a3,.205,false,true)
		length+=distance
	paving.generate_normals()
	var paver_mat:=ShaderMaterial.new()
	paver_mat.shader=preload("res://world/west_end_pavers.gdshader")
	var pavement:=emit(root,paving,"District356_pavers",paver_mat,400)
	var arrays:=pavement.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	for i in vertices.size():
		var lift:=paving_lift(Vector2(vertices[i].x,vertices[i].z))
		if not is_nan(lift): vertices[i].y-=.205-lift
	arrays[Mesh.ARRAY_VERTEX]=vertices
	var graded:=ArrayMesh.new()
	graded.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var normals:=SurfaceTool.new()
	normals.create_from(graded,0)
	normals.generate_normals()
	pavement.mesh=normals.commit()
	# Cable/bulb meshes are prepared during loading. One instanced bulb draw and
	# one furniture draw, with no per-bulb lights or proximity rebuilds.
	var bulbs: Array[Vector3]=[]
	for i in 14:
		var at:=sample_street(10.0+i*11.0)
		var end:=sample_street(15.5+i*11.0)
		var side: Vector2=at.side
		var a2: Vector2=at.at+side*5.55
		var b2: Vector2=end.at-side*5.55
		var a:=Vector3(a2.x,world.ground_y(a2)+6.0,a2.y)
		var b:=Vector3(b2.x,world.ground_y(b2)+6.0,b2.y)
		for q in [a,b]: box(furniture,q-Vector3(0,3,0),Vector3(.10,6,.10),STEEL)
		for j in 24:
			var lo:=float(j)/24
			var hi:=float(j+1)/24
			var p:=a.lerp(b,lo)-Vector3.UP*(.65*4*lo*(1-lo))
			var q:=a.lerp(b,hi)-Vector3.UP*(.65*4*hi*(1-hi))
			beam(furniture,p,q,.018,STEEL)
		for j in range(1,11):
			var t:=j/11.0
			var p:=a.lerp(b,t)-Vector3.UP*(.65*4*t*(1-t)+.12)
			beam(furniture,p+Vector3.UP*.12,p,.025,STEEL)
			bulbs.append(p-Vector3.UP*.04)
	for distance in [2.5,length-3.0]:
		var entry:=sample_street(distance)
		var center: Vector2=entry.at
		var side: Vector2=entry.side
		var y: float=world.ground_y(center)
		for sign_side in [-1.0,1.0]:
			var q: Vector2=center+side*5.95*sign_side
			var gy: float=world.ground_y(q)
			box(furniture,Vector3(q.x,gy+1.45,q.y),Vector3(.85,2.9,.85),BRICK)
			box(furniture,Vector3(q.x,gy+2.94,q.y),Vector3(1.0,.16,1.0),STONE)
			beam(furniture,Vector3(q.x,gy+3,q.y),Vector3(q.x,y+5.4,q.y),.11,STEEL)
		var left:=center-side*5.95
		var right:=center+side*5.95
		beam(furniture,Vector3(left.x,y+5.4,left.y),Vector3(right.x,y+5.4,right.y),.15,STEEL)
		gateway_label(root,Vector3(center.x,y+6.0,center.y),atan2(side.y,-side.x))
	# Low planters and benches sit on the edge, outside the walking/riding lanes.
	for distance in [28.0,64.0,100.0,134.0]:
		var at:=sample_street(distance)
		var side: Vector2=at.side
		var q: Vector2=at.at+side*6.4
		var y: float=world.ground_y(q)
		box(furniture,Vector3(q.x,y+.30,q.y),Vector3(1.0,.6,1.0),BRICK)
		box(furniture,Vector3(q.x,y+.63,q.y),Vector3(.9,.09,.9),Color("52704b"))
	emit(root,furniture,"District356_gateways_cables_furniture",material(),400)
	var multi:=MultiMesh.new()
	multi.transform_format=MultiMesh.TRANSFORM_3D
	var bulb:=SphereMesh.new()
	bulb.radius=.065
	bulb.height=.13
	bulb.radial_segments=6
	bulb.rings=3
	multi.mesh=bulb
	multi.instance_count=bulbs.size()
	for i in bulbs.size(): multi.set_instance_transform(i,Transform3D(Basis.IDENTITY,bulbs[i]))
	var glow:=material()
	glow.albedo_color=Color("ffe6ad")
	glow.emission_enabled=true
	glow.emission=Color("ffd491")
	glow.emission_energy_multiplier=2.8
	var lights:=MultiMeshInstance3D.new()
	lights.name="District356_string_lights"
	lights.multimesh=multi
	lights.material_override=glow
	lights.visibility_range_end=350
	lights.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(lights)
	label(root,".408 JACKSON",Vector3(-593.2,28.4,441.0),2.91,.022,Color("c0d4df"),"408_Jackson_name")
	label(root,"BEX CAFE",Vector3(-514.6,19.4,168.7),-.335,.012,Color("f2dfb8"),"Bex_Cafe_name")
	root.set_meta("paved_length_m",length)
	root.set_meta("bulb_count",bulbs.size())
	root.set_meta("clear_lane_width_m",8.2)

static func sample_street(distance: float) -> Dictionary:
	for i in STREET.size()-1:
		var a: Vector2=STREET[i]
		var b: Vector2=STREET[i+1]
		var segment:=a.distance_to(b)
		if distance<=segment or i==STREET.size()-2:
			return {"at":a.lerp(b,clampf(distance/segment,0,1)),"side":(b-a).normalized().orthogonal()}
		distance-=segment
	return {}

static func paving_lift(p: Vector2) -> float:
	if p.x < -683 or p.x > -505 or p.y < 408 or p.y > 456: return NAN
	var total:=0.0
	for i in STREET.size()-1: total+=STREET[i].distance_to(STREET[i+1])
	var station:=0.0
	for i in STREET.size()-1:
		var a: Vector2=STREET[i]
		var b: Vector2=STREET[i+1]
		var ab:=b-a
		var t: float=(p-a).dot(ab)/ab.length_squared()
		if t>=-.0001 and t<=1.0001 and p.distance_to(a+ab*t)<=5.801:
			var along:=station+clampf(t,0,1)*ab.length()
			return .025+.18*smoothstep(0,3,minf(along,total-along))
		station+=ab.length()
	return NAN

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

static func gateway_label(root: Node3D, at: Vector3, yaw: float):
	# Each approach sees a front face; a double-sided label mirrors its back.
	var normal := Basis(Vector3.UP,yaw) * Vector3.BACK
	for side in [1.0,-1.0]:
		label(root,"DISTRICT 356",at+normal*.015*side,yaw+(PI if side<0 else 0.0),.022,Color("b5d3bf"),"District356_gateway")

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
