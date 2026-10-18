extends RefCounted
# Registered public courtyard between AC Hotel, CAMP, Deca and Falls Tower.
# References and artist/designer attribution: docs/CHECKPOINT-b70.md.
const GEO = preload("res://world/west_end.gd")
const FLOOR := 13.5
const CORE := [Vector2(92,-183),Vector2(129,-170),Vector2(120,-143),Vector2(113,-112),Vector2(78,-110),Vector2(70,-126)]
const WEST_A := Vector2(34,-128)
const WEST_B := Vector2(81,-111.5)
const NORTH_A := Vector2(110,-198)
const NORTH_B := Vector2(105,-178.45)
const STAGE := Vector2(99.8,-138.5)
const U := Vector2(.936,.352)
const V := Vector2(.352,-.936)
const WEST_BOTTOM := 8.67
const NORTH_BOTTOM := 12.12
const STAIR_RUN := 16.0
const STAIR_COUNT := 28

static func paving_polygons() -> Array:
	return [PackedVector2Array(CORE),corridor_polygon(WEST_A,WEST_B,4.0),corridor_polygon(NORTH_A,NORTH_B,3.5)]

static func corridor_polygon(a: Vector2, b: Vector2, half: float) -> PackedVector2Array:
	var side:=(b-a).normalized().orthogonal()*half
	return PackedVector2Array([a-side,b-side,b+side,a+side])

static func corridor(p: Vector2, a: Vector2, b: Vector2, half: float) -> Vector2:
	var d:=(b-a).normalized()
	return Vector2((p-a).dot(d),absf((p-a).dot(d.orthogonal()))-half)

static func floor_y(p: Vector2) -> float:
	if p.x<29 or p.x>133 or p.y < -203 or p.y > -105: return NAN
	var west:=corridor(p,WEST_A,WEST_B,4.0)
	if west.x>=0 and west.x<=WEST_A.distance_to(WEST_B) and west.y<=0:
		if west.x<STAIR_RUN:
			return lerpf(WEST_BOTTOM,FLOOR,minf(STAIR_COUNT,1+floorf(west.x/STAIR_RUN*STAIR_COUNT))/STAIR_COUNT)
		return FLOOR
	var north:=corridor(p,NORTH_A,NORTH_B,3.5)
	if north.x>=0 and north.x<=NORTH_A.distance_to(NORTH_B) and north.y<=0:
		return lerpf(NORTH_BOTTOM,FLOOR,north.x/NORTH_A.distance_to(NORTH_B))
	if Geometry2D.is_point_in_polygon(p,PackedVector2Array(CORE)):
		var stage_delta:=p-STAGE
		if absf(stage_delta.dot(U))<=3.4 and absf(stage_delta.dot(V))<=2.1: return FLOOR+.32
		if stage_delta.dot(U)>=1.7 and stage_delta.dot(U)<=3.4 and stage_delta.dot(V)>=-2.8 and stage_delta.dot(V)<-2.1:
			return FLOOR+(.12 if stage_delta.dot(V)<-2.45 else .22)
		return FLOOR
	return NAN

static func build(world: Node3D):
	var root:=Node3D.new()
	root.name="CamperdownPlaza"
	world.add_child(root)
	var floor_mesh:=SurfaceTool.new()
	floor_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var polygon:=PackedVector2Array(CORE)
	var indices:=Geometry2D.triangulate_polygon(polygon)
	for i in range(0,indices.size(),3):
		var parts: Array=[PackedVector2Array([polygon[indices[i]],polygon[indices[i+1]],polygon[indices[i+2]]])]
		for clip: PackedVector2Array in [corridor_polygon(WEST_A,WEST_B,4.0),corridor_polygon(NORTH_A,NORTH_B,3.5)]:
			var remaining:=[]
			for part in parts: remaining.append_array(world._subtract_walk_quad(part,clip))
			parts=remaining
		for part: PackedVector2Array in parts:
			var tris:=Geometry2D.triangulate_polygon(part)
			for j in range(0,tris.size(),3):
				var a:=at(part[tris[j]],FLOOR)
				var b:=at(part[tris[j+1]],FLOOR)
				var c:=at(part[tris[j+2]],FLOOR)
				if (b-a).cross(c-a).y<0: triangle(floor_mesh,a,c,b,Color.WHITE)
				else: triangle(floor_mesh,a,b,c,Color.WHITE)
	var masonry:=SurfaceTool.new()
	masonry.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Retaining faces extend to surveyed ground, rather than leaving a floating
	# sheet above the former sloping newspaper site.
	for i in CORE.size():
		var a: Vector2=CORE[i]
		var b: Vector2=CORE[(i+1)%CORE.size()]
		GEO.quad(masonry,at(a,world.terrain.height(a.x,a.y)),at(b,world.terrain.height(b.x,b.y)),at(b,FLOOR-.04),at(a,FLOOR-.04),Color("aaa89f"))
	var d:=(WEST_B-WEST_A).normalized()
	var side:=d.orthogonal()*4.0
	for i in STAIR_COUNT:
		var a:=WEST_A+d*(STAIR_RUN*i/STAIR_COUNT)
		var b:=WEST_A+d*(STAIR_RUN*(i+1)/STAIR_COUNT)
		var y:=lerpf(WEST_BOTTOM,FLOOR,float(i+1)/STAIR_COUNT)
		var low:=lerpf(WEST_BOTTOM,FLOOR,float(i)/STAIR_COUNT)
		GEO.quad(floor_mesh,at(a-side,y),at(b-side,y),at(b+side,y),at(a+side,y),Color.WHITE)
		GEO.quad(masonry,at(a-side,low),at(a+side,low),at(a+side,y),at(a-side,y),Color("9e9d96"))
	var top:=WEST_A+d*STAIR_RUN
	GEO.quad(floor_mesh,at(top-side,FLOOR),at(WEST_B-side,FLOOR),at(WEST_B+side,FLOOR),at(top+side,FLOOR),Color.WHITE)
	for sign_side in [-1.0,1.0]:
		var a: Vector2=top+side*sign_side
		var b: Vector2=WEST_B+side*sign_side
		GEO.quad(masonry,at(a,world.terrain.height(a.x,a.y)),at(b,world.terrain.height(b.x,b.y)),at(b,FLOOR),at(a,FLOOR),Color("aaa89f"))
	var north_side:=(NORTH_B-NORTH_A).normalized().orthogonal()*3.5
	GEO.quad(floor_mesh,at(NORTH_A-north_side,NORTH_BOTTOM),at(NORTH_B-north_side,FLOOR),at(NORTH_B+north_side,FLOOR),at(NORTH_A+north_side,NORTH_BOTTOM),Color.WHITE)
	floor_mesh.generate_normals()
	var concrete:=ShaderMaterial.new()
	concrete.shader=preload("res://world/camperdown_pavers.gdshader")
	var pavement:=emit(root,floor_mesh,"Concrete_plaza_stairs_and_Broad_entry",concrete)
	support(pavement)
	# A low timber performance deck beside CAMP's rotating mural wall.
	var wood:=SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 48:
		var lo:=-3.4+i*6.8/48
		var hi:=-3.4+(i+1)*6.8/48-.012
		var tint:=Color("998570") if i%3 else Color("897766")
		GEO.quad(wood,at(STAGE+U*lo-V*2.1,FLOOR+.32),at(STAGE+U*hi-V*2.1,FLOOR+.32),at(STAGE+U*hi+V*2.1,FLOOR+.32),at(STAGE+U*lo+V*2.1,FLOOR+.32),tint)
	for sign_side in [-1.0,1.0]:
		var edge: Vector2=STAGE+V*2.1*sign_side
		GEO.quad(masonry,at(edge-U*3.4,FLOOR),at(edge+U*3.4,FLOOR),at(edge+U*3.4,FLOOR+.32),at(edge-U*3.4,FLOOR+.32),Color("493e35"))
	for step in 2:
		var front: float=-2.8+step*.35
		var y: float=FLOOR+(.12 if step==0 else .22)
		GEO.quad(wood,at(STAGE+U*1.7+V*front,y),at(STAGE+U*3.4+V*front,y),at(STAGE+U*3.4+V*(front+.35),y),at(STAGE+U*1.7+V*(front+.35),y),Color("998570"))
	var deck:=emit(root,wood,"Small_wooden_stage",GEO.material())
	support(deck)
	# Shade sails use the building edges as anchors with a slender central mast.
	var sails:=SurfaceTool.new()
	sails.begin(Mesh.PRIMITIVE_TRIANGLES)
	var metal:=SurfaceTool.new()
	metal.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Open cable railings beside the raised approach retain the Main St view.
	for sign_side in [-1.0,1.0]:
		var a: Vector2=top+side*sign_side
		var b: Vector2=WEST_B+side*sign_side
		for i in 13:
			var q:=a.lerp(b,float(i)/12)
			GEO.beam(metal,at(q,FLOOR),at(q,FLOOR+1.05),.045,Color("a5adab"))
		for h in [.28,.52,.76,1.04]: GEO.beam(metal,at(a,FLOOR+h),at(b,FLOOR+h),.025,Color("a5adab"))
	var mast:=Vector3(98,FLOOR+9.8,-158)
	cylinder(metal,Vector3(98,FLOOR+4.9,-158),.095,.095,9.8,Color("d8d9d3"))
	var panels:=[
		[Vector3(85,FLOOR+6.2,-171),mast,Vector3(110,FLOOR+8.5,-175)],
		[Vector3(89,FLOOR+8.5,-181),Vector3(106,FLOOR+6.3,-181),mast],
		[Vector3(84,FLOOR+6.1,-164),Vector3(98,FLOOR+8.6,-158),Vector3(87,FLOOR+7.8,-150)],
		[Vector3(87,FLOOR+7.8,-150),mast,Vector3(106,FLOOR+5.5,-145)],
		[Vector3(106,FLOOR+5.5,-145),mast,Vector3(108,FLOOR+8.3,-164)],
		[Vector3(87,FLOOR+5.4,-143),Vector3(102,FLOOR+8.0,-147),Vector3(101,FLOOR+5.3,-138)],
		[Vector3(92,FLOOR+7.5,-177),Vector3(106,FLOOR+9.0,-169),Vector3(97,FLOOR+5.8,-169)],
		[Vector3(96,FLOOR+6.0,-149),Vector3(106,FLOOR+7.4,-155),Vector3(106,FLOOR+5.0,-139)]]
	for panel in panels:
		fabric(sails,panel[0],panel[1],panel[2])
		for i in 3: GEO.beam(metal,panel[i],panel[(i+1)%3],.025,Color("7c8585"))
		for a: Vector3 in panel:
			GEO.beam(metal,a,mast,.014,Color("778383"))
	var fabric_mat:=GEO.material()
	fabric_mat.albedo_color=Color("f1eee2")
	fabric_mat.backlight_enabled=true
	fabric_mat.backlight=Color(.3,.29,.27)
	fabric_mat.emission_enabled=true
	fabric_mat.emission=Color("b6a4eb")
	emit(root,sails,"GuildWorks_fabric_shades",fabric_mat)
	# Three textile totems: stainless needle, safety pin and wooden bobbin.
	var totems:=SurfaceTool.new()
	totems.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		var x:=87.5+i*1.1
		var z:=-117.5+i*.4
		cylinder(masonry,Vector3(x,FLOOR+.12,z),.48,.48,.24,Color("c6c2b6"))
		cylinder(metal,Vector3(x,FLOOR+.48,z),.15,.07,.72,Color("919999"))
		for level in 6:
			var h:=.70+level*.52
			var r:=.25+(.035 if (level+i)%2 else 0.0)
			cylinder(totems,Vector3(x,FLOOR+h+.24,z),r,r,.48,Color(float(i)/3.0,float(level)/6.0,.5),true)
			cylinder(metal,Vector3(x,FLOOR+h,z),r+.04,r*.85,.08,Color("9ca4a2"))
			cylinder(metal,Vector3(x,FLOOR+h+.48,z),r*.85,r+.04,.08,Color("9ca4a2"))
		var base:=Vector3(x,FLOOR+3.83,z)
		if i==0:  # long needle eye
			loop(metal,base+Vector3(0,.67,0),.13,.64,.035,Color("aeb8b9"))
			GEO.beam(metal,base-Vector3.UP*.18,base+Vector3.UP*.25,.06,Color("aeb8b9"))
		elif i==1:  # safety pin's two sides and curled head
			loop(metal,base+Vector3(0,.59,0),.23,.61,.045,Color("aeb8b9"))
			GEO.box(metal,base+Vector3(.13,-.02,0),Vector3(.25,.23,.14),Color("8c9897"))
		else:
			cylinder(metal,base+Vector3(0,.57,0),.08,.08,1.3,Color("674f3e"))
			cylinder(metal,base+Vector3(0,1.22,0),.14,.14,.10,Color("674f3e"))
	var glow:=ShaderMaterial.new()
	glow.shader=preload("res://world/camperdown_totems.gdshader")
	emit(root,totems,"Common_Thread_illuminated_bobbins",glow)
	# White tree planters and slender stainless plaza lights sit off the central
	# circulation route. No extra individual bulb lights or distance-time builds.
	for p: Vector2 in [Vector2(82,-119),Vector2(103,-119),Vector2(88,-141),Vector2(111,-172)]:
		GEO.box(masonry,at(p,FLOOR+.45),Vector3(1.5,.9,1.5),Color("dedbd0"))
		GEO.box(masonry,at(p,FLOOR+.92),Vector3(1.35,.08,1.35),Color("596a46"))
		cylinder(metal,at(p+Vector2(1.4,0),FLOOR+1.9),.045,.045,3.8,Color("a7afac"))
	support(emit(root,masonry,"Concrete_retaining_edges_and_planters",GEO.material()))
	support(emit(root,metal,"Shade_cables_mast_and_textile_tools",GEO.material()))
	mural(root)
	var environment: Node=world.get_parent().get("env")
	if environment:
		var update:=func():
			var night:=1.0-smoothstep(18.0,20.5,environment.hour) if environment.hour>12 else smoothstep(5.0,7.5,environment.hour)
			night=1.0-night
			glow.set_shader_parameter("night",night)
			fabric_mat.emission_energy_multiplier=night*.40
		update.call()
		environment.changed.connect(update)
	root.set_meta("stairs",STAIR_COUNT)
	root.set_meta("textile_totems",3)
	root.set_meta("shade_sails",panels.size())
	root.set_meta("floor_y",FLOOR)

static func mural(root: Node3D):
	# Original in-game painting of the changing Greenville mural: hills, Reedy,
	# Liberty Bridge and the city lettering. No reference photo is packaged.
	var canvas:=Node3D.new()
	canvas.name="Greenville_mural_beside_stage"
	canvas.position=Vector3(99.25,FLOOR,-130.65)
	canvas.rotation.y=atan2(.936,.352)
	root.add_child(canvas)
	var art:=SurfaceTool.new()
	art.begin(Mesh.PRIMITIVE_TRIANGLES)
	GEO.quad(art,Vector3(-2.38,0,.12),Vector3(2.38,0,.12),Vector3(2.38,4.7,.12),Vector3(-2.38,4.7,.12),Color("92c7d0"))
	for layer in 4:
		var tint: Color=[Color("6078a0"),Color("42878b"),Color("80b8a5"),Color("357e88")][layer]
		for i in 24:
			var x:=-2.38+4.76*i/24
			var next:=-2.38+4.76*(i+1)/24
			var y:=1.2+layer*.32+.16*sin(x*1.7+layer)
			var ny:=1.2+layer*.32+.16*sin(next*1.7+layer)
			GEO.quad(art,Vector3(x,.02,.13+layer*.003),Vector3(next,.02,.13+layer*.003),Vector3(next,ny,.13+layer*.003),Vector3(x,y,.13+layer*.003),tint)
	# Curved pedestrian bridge motif above a pale winding river.
	for i in 30:
		var x:=-1.95+i*.13
		var next:=x+.13
		var y:=.82+.48*(1-pow(x/2,2))
		var ny:=.82+.48*(1-pow(next/2,2))
		GEO.beam(art,Vector3(x,y,.19),Vector3(next,ny,.19),.045,Color("f7e5bd"))
		if i%3==0: GEO.beam(art,Vector3(x,y,.19),Vector3(x,y+.35,.19),.018,Color("f7e5bd"))
	emit(canvas,art,"Painted_hills_river_bridge",GEO.material())
	GEO.label(canvas,"GREENVILLE",Vector3(0,3.30,.20),0,.0068,Color("fff1c6"),"Mural_city")
	GEO.label(canvas,"SOUTH CAROLINA",Vector3(0,2.86,.20),0,.0032,Color("f8eacb"),"Mural_state")
	GEO.label(canvas,"wish y'all were here",Vector3(0,.35,.20),0,.0027,Color("fff1c6"),"Mural_greeting")

static func at(p: Vector2, y: float) -> Vector3: return Vector3(p.x,y,p.y)

static func emit(root: Node3D, st: SurfaceTool, title: String, mat: Material) -> MeshInstance3D:
	st.generate_normals()
	var mesh:=MeshInstance3D.new()
	mesh.name=title
	mesh.mesh=st.commit()
	mesh.material_override=mat
	mesh.visibility_range_end=550
	root.add_child(mesh)
	return mesh

static func support(mesh: MeshInstance3D):
	var body:=StaticBody3D.new()
	body.name="Walkable_support"
	var shape:=CollisionShape3D.new()
	shape.shape=mesh.mesh.create_trimesh_shape()
	shape.shape.backface_collision=true
	body.add_child(shape)
	mesh.add_child(body)

static func triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color):
	var normal:=(b-a).cross(c-a).normalized()
	for p in [a,c,b]:
		st.set_normal(normal)
		st.set_color(tint)
		st.set_uv(Vector2(p.x,p.z))
		st.add_vertex(p)

static func cylinder(st: SurfaceTool, center: Vector3, bottom: float, top: float, height: float, tint: Color, textile:=false):
	for i in 20:
		var a:=TAU*i/20
		var b:=TAU*(i+1)/20
		var p:=center+Vector3(cos(a)*bottom,-height*.5,sin(a)*bottom)
		var q:=center+Vector3(cos(b)*bottom,-height*.5,sin(b)*bottom)
		var r:=center+Vector3(cos(b)*top,height*.5,sin(b)*top)
		var s:=center+Vector3(cos(a)*top,height*.5,sin(a)*top)
		GEO.quad(st,p,s,r,q,tint,[Vector2(float(i)/20,0),Vector2(float(i)/20,1),Vector2(float(i+1)/20,1),Vector2(float(i+1)/20,0)] if textile else [])
		triangle(st,center+Vector3.UP*height*.5,s,r,tint)
		triangle(st,center-Vector3.UP*height*.5,q,p,tint)

static func loop(st: SurfaceTool, center: Vector3, rx: float, ry: float, thickness: float, tint: Color):
	for i in 40:
		var a:=TAU*i/40
		var b:=TAU*(i+1)/40
		GEO.beam(st,center+Vector3(sin(a)*rx,cos(a)*ry,0),center+Vector3(sin(b)*rx,cos(b)*ry,0),thickness,tint)

static func fabric(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3):
	const N:=10
	for i in N:
		for j in N-i:
			var p:=sail_point(a,b,c,float(i)/N,float(j)/N)
			var q:=sail_point(a,b,c,float(i+1)/N,float(j)/N)
			var r:=sail_point(a,b,c,float(i)/N,float(j+1)/N)
			triangle(st,p,q,r,Color.WHITE)
			if i+j<N-1:
				var s:=sail_point(a,b,c,float(i+1)/N,float(j+1)/N)
				triangle(st,q,s,r,Color.WHITE)

static func sail_point(a: Vector3, b: Vector3, c: Vector3, u: float, v: float) -> Vector3:
	var w:=1.0-u-v
	# Curved fabric edges and a shallow suspended centre, not flat triangles.
	var p:=a*w+b*u+c*v
	return p-Vector3.UP*(2.0*(u*v+v*w+w*u))
