extends RefCounted
# Registered public courtyard between AC Hotel, CAMP, Deca and Falls Tower.
# References and artist credits are in docs/CHECKPOINT-b70.md.
# Stair light study (Beau Welling Design) and Green Giant Media aerials
# https://uli.secure-platform.com/a/gallery/rounds/136/details/8665
const GEO = preload("res://world/civic_mesh.gd")
const FLOOR := 13.5
const CORE := [Vector2(92,-183),Vector2(129,-170),Vector2(113,-105.6),Vector2(74.4,-105.6),Vector2(68.8,-119)]
const WEST_A := Vector2(34,-128)
const WEST_B := Vector2(81,-111.5)
const NORTH_A := Vector2(110,-198)
# Overlap the full width of the ramp with the top landing.
const NORTH_B := Vector2(104.75,-177.45)
const STAGE := Vector2(99.8,-138.5)
const U := Vector2(.936,.352)
const V := Vector2(.352,-.936)
const WEST_BOTTOM := 8.67
const NORTH_BOTTOM := 12.12
const FLIGHT := 14
const STAIR_COUNT := 2*FLIGHT
const APRON := 4.6
const LANDING := 3.8
const TREAD := .54
const RISE := (FLOOR-WEST_BOTTOM)/STAIR_COUNT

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
		var flight := FLIGHT if west.x >= _riser(FLIGHT) else 0
		var steps := 1+floori((west.x-_riser(flight))/TREAD)
		return WEST_BOTTOM+(flight+clampi(steps,0,FLIGHT))*RISE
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
	var solids := StaticBody3D.new()
	solids.name = "Furniture_and_guards"
	root.add_child(solids)
	var metal := SurfaceTool.new()
	var lights := SurfaceTool.new()
	metal.begin(Mesh.PRIMITIVE_TRIANGLES)
	lights.begin(Mesh.PRIMITIVE_TRIANGLES)
	var masonry:=SurfaceTool.new()
	masonry.begin(Mesh.PRIMITIVE_TRIANGLES)
	_terrace(world,root,solids,masonry,metal,lights)
	_stage(root,masonry)
	# The drone views from GuildWorks put the sails over the event court,
	# south of the little mural building. Leave the tree walk open to the sky.
	var sails := SurfaceTool.new()
	sails.begin(Mesh.PRIMITIVE_TRIANGLES)
	_canopy(sails,metal,lights)
	var fabric_mat:=GEO.material()
	fabric_mat.albedo_color=Color("f1eee2")
	fabric_mat.backlight_enabled=true
	fabric_mat.backlight=Color(.3,.29,.27)
	fabric_mat.emission_enabled=true
	fabric_mat.emission=Color("b6a4eb")
	fabric_mat.emission_energy_multiplier=0.
	emit(root,sails,"GuildWorks_fabric_shades",fabric_mat)
	_broad_entry(root,solids,metal,lights)
	_textiles(solids,masonry,metal,lights)
	_grove(root,solids,masonry,metal,lights)
	var glow:=ShaderMaterial.new()
	glow.shader=preload("res://world/camperdown_totems.gdshader")
	emit(root,lights,"Common_Thread_illuminated_bobbins",glow).visibility_range_end=145.
	support(emit(root,masonry,"Concrete_retaining_edges_and_planters",GEO.material()))
	emit(root,metal,"Shade_cables_mast_and_textile_tools",GEO.material()).visibility_range_end=180.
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
	root.set_meta("shade_sails",CANOPIES.size())
	root.set_meta("floor_y",FLOOR)

static func _terrace(world: Node3D, root: Node3D, solids: StaticBody3D, masonry: SurfaceTool, metal: SurfaceTool, lights: SurfaceTool):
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
	# Extend to surveyed ground, breaking the retaining wall across each
	# entrance so it cannot catch a player on the ramp.
	for i in CORE.size():
		var edge := PackedVector2Array([CORE[i],CORE[(i+1)%CORE.size()]])
		var clip := corridor_polygon(NORTH_A,NORTH_B,3.5) if i==0 else corridor_polygon(WEST_A,WEST_B,4.)
		for segment in Geometry2D.clip_polyline_with_polygon(edge,clip):
			var a: Vector2=segment[0]
			var b: Vector2=segment[-1]
			GEO.quad(masonry,at(a,world.terrain.height(a.x,a.y)-.45),at(b,world.terrain.height(b.x,b.y)-.45),at(b,FLOOR),at(a,FLOOR),Color("aaa89f"))
	# Side walls close the full rise to the deck, including the two stair
	# flights. Keep the sidewalk level across the foot of the stair.
	var d := (WEST_B-WEST_A).normalized()
	var side := d.orthogonal()*4.0
	for i in range(-1, STAIR_COUNT):
		var a := WEST_A+d*(_riser(i) if i>=0 else 0.)
		var b := WEST_A+d*_riser(i+1)
		var y := WEST_BOTTOM+(i+1)*RISE
		GEO.quad(floor_mesh,at(a-side,y),at(b-side,y),at(b+side,y),at(a+side,y),Color.WHITE)
		if i < 0: continue
		GEO.quad(masonry,at(a-side,y-RISE),at(a+side,y-RISE),at(a+side,y),at(a-side,y),Color("898780"))
		for hand: float in [-1.,1.]:
			var edge := side*hand
			GEO.quad(masonry,at(a+edge,6.5),at(b+edge,6.5),at(b+edge,y),at(a+edge,y),Color("b4afa4"))
		var toe := a-d*.012
		var strip_start := -.42 if i>=FLIGHT else -.95
		GEO.beam(lights,at(toe+side*strip_start,y-.043),at(toe+side*.95,y-.043),.032,WARM)
		if i>=FLIGHT:
			# Broad illuminated risers beside the silver handrail. Color is
			# per tread, with no extra light nodes or animation callbacks.
			var color := Color("fe6131").lerp(Color("abe95d"),float(i-FLIGHT)/(FLIGHT-1))
			color.a = .24
			var right := toe-side*.95
			var left := toe-side*.42
			GEO.quad(lights,at(left,y-RISE+.012),at(right,y-RISE+.012),at(right,y-.018),at(left,y-.018),color)
	var top := WEST_A+d*_riser(STAIR_COUNT)
	GEO.quad(floor_mesh,at(top-side,FLOOR),at(WEST_B-side,FLOOR),at(WEST_B+side,FLOOR),at(top+side,FLOOR),Color.WHITE)
	for hand: float in [-1.,1.]:
		var a := top+side*hand
		var b := WEST_B+side*hand
		GEO.quad(masonry,at(a,world.terrain.height(a.x,a.y)-.3),at(b,world.terrain.height(b.x,b.y)-.3),at(b,FLOOR),at(a,FLOOR),Color("aaa89f"))
		# End each rail where it meets the open court.
		var outside := Geometry2D.clip_polyline_with_polygon(PackedVector2Array([a,b]),polygon)
		if not outside.is_empty():
			_rail(solids,metal,a,outside[0][-1],FLOOR,FLOOR)
		var offset := side*hand*.964
		for first in [0,FLIGHT]:
			var start := WEST_A+offset+d*_riser(first)
			var end := start+d*(FLIGHT*TREAD)
			_rail(solids,metal,start,end,WEST_BOTTOM+first*RISE,WEST_BOTTOM+(first+FLIGHT)*RISE)
		_rail(solids,metal,WEST_A+offset+d*(_riser(FLIGHT)-LANDING),WEST_A+offset+d*_riser(FLIGHT),WEST_BOTTOM+FLIGHT*RISE,WEST_BOTTOM+FLIGHT*RISE)
	# Blue pin lights recall the mill-opening night sky on the real stair.
	# Keep the split handrail on the upper flight clear of the center line.
	var split := WEST_A-side*.42+d*_riser(FLIGHT)
	_rail(solids,metal,split,split+d*FLIGHT*TREAD,WEST_BOTTOM+FLIGHT*RISE,FLOOR)
	var foot := at(WEST_A-side*.964+d*APRON,WEST_BOTTOM)
	var crest := foot+at(d*FLIGHT*TREAD,FLIGHT*RISE)
	var up := Vector3.UP*1.04
	GEO.quad(lights,foot,crest,crest+up,foot+up,Color(.31,.112,.054,.63),
		[Vector2(0.,0.),Vector2(FLIGHT*TREAD,0.),Vector2(FLIGHT*TREAD,1.04),Vector2(0.,1.04)])
	GEO.beam(metal,foot+up,crest+up,.15,Color("8b5038"))
	var north_side := (NORTH_B-NORTH_A).normalized().orthogonal()*3.5
	GEO.quad(floor_mesh,at(NORTH_A-north_side,NORTH_BOTTOM),at(NORTH_B-north_side,FLOOR),at(NORTH_B+north_side,FLOOR),at(NORTH_A+north_side,NORTH_BOTTOM),Color.WHITE)
	for hand: float in [-1.,1.]:
		var a := NORTH_A+north_side*hand
		var b := NORTH_B+north_side*hand
		GEO.quad(masonry,at(a,world.terrain.height(a.x,a.y)-.3),at(b,world.terrain.height(b.x,b.y)-.3),at(b,FLOOR),at(a,NORTH_BOTTOM),Color("b7afa2"))
		_rail(solids,metal,a.lerp(b,.39),b,NORTH_BOTTOM+(FLOOR-NORTH_BOTTOM)*.39,FLOOR)
	_rail(solids,metal,CORE[2],CORE[3],FLOOR,FLOOR)
	_rail(solids,metal,CORE[2],Vector2(115.8,-116.8),FLOOR,FLOOR)
	var corner = Geometry2D.segment_intersects_segment(top-side,WEST_B-side,CORE[3],CORE[4])
	if corner!=null: _rail(solids,metal,CORE[3],corner,FLOOR,FLOOR)
	var concrete:=ShaderMaterial.new()
	concrete.shader=preload("res://world/camperdown_pavers.gdshader")
	var pavement:=emit(root,floor_mesh,"Concrete_plaza_stairs_and_Broad_entry",concrete)
	support(pavement)

static func _stage(root: Node3D, masonry: SurfaceTool):
	# A low timber performance deck beside CAMP's rotating mural wall.
	var wood:=SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 48:
		var lo:=-3.4+i*6.8/48
		var hi:=-3.4+(i+1)*6.8/48
		var tint:=Color("bc8c64") if i%3 else Color("9c7153")
		GEO.quad(wood,at(STAGE+U*lo-V*2.1,FLOOR+.32),at(STAGE+U*hi-V*2.1,FLOOR+.32),at(STAGE+U*hi+V*2.1,FLOOR+.32),at(STAGE+U*lo+V*2.1,FLOOR+.32),tint)
	for sign_side in [-1.0,1.0]:
		var edge: Vector2=STAGE+V*2.1*sign_side
		GEO.quad(masonry,at(edge-U*3.4,FLOOR),at(edge+U*3.4,FLOOR),at(edge+U*3.4,FLOOR+.32),at(edge-U*3.4,FLOOR+.32),Color("493e35"))
		var end: Vector2=STAGE+U*3.4*sign_side
		GEO.quad(masonry,at(end-V*2.1,FLOOR),at(end+V*2.1,FLOOR),at(end+V*2.1,FLOOR+.32),at(end-V*2.1,FLOOR+.32),Color("664633"))
	for step in 2:
		var front: float=-2.8+step*.35
		var y: float=FLOOR+(.12 if step==0 else .22)
		var left := STAGE+U*1.7+V*front
		var right := left+U*1.7
		GEO.quad(masonry,at(left,FLOOR),at(right,FLOOR),at(right,y),at(left,y),Color("75533d"))
		GEO.quad(wood,at(STAGE+U*1.7+V*front,y),at(STAGE+U*3.4+V*front,y),at(STAGE+U*3.4+V*(front+.35),y),at(STAGE+U*1.7+V*(front+.35),y),Color("998570"))
	var deck:=emit(root,wood,"Small_wooden_stage",GEO.material())
	support(deck)

static func _textiles(solids: StaticBody3D, masonry: SurfaceTool, metal: SurfaceTool, lights: SurfaceTool):
	# Three textile totems: stainless needle, safety pin and wooden bobbin.
	for i in 3:
		var x:=87.5+i*.96
		var z:=-117.5+i*.36-(.5 if i==1 else 0.)
		GEO.block(solids,Vector3(x,FLOOR+1.96,z),Vector3(.52,3.74,.52))
		cylinder(masonry,Vector3(x,FLOOR+.12,z),.48,.48,.24,Color("c6c2b6"))
		cylinder(metal,Vector3(x,FLOOR+.48,z),.15,.07,.72,Color("919999"))
		for level in 6:
			var h:=.70+level*.52
			var r:=.25+(.035 if (level+i)%2 else 0.0)
			cylinder(lights,Vector3(x,FLOOR+h+.24,z),r,r,.48,Color(float(i)/3.0,float(level)/6.0,.5),true)
			cylinder(metal,Vector3(x,FLOOR+h,z),r+.04,r*.85,.08,Color("9ca4a2"))
			cylinder(metal,Vector3(x,FLOOR+h+.48,z),r*.85,r+.04,.08,Color("9ca4a2"))
		var base:=Vector3(x,FLOOR+3.83,z)
		if i==0:  # long needle eye
			loop(metal,base+Vector3(0,.67,0),.13,.64,.035,Color("aeb8b9"))
			GEO.beam(metal,base-Vector3.UP*.18,base+Vector3.UP*.25,.09,STEEL)
		elif i==1:  # safety pin's two sides and curled head
			var curl := base+Vector3(0,.61,0)
			var tether := base+Vector3(.50,-3.,.38)
			loop(metal,tether,.22,.21,.056,STEEL)
			GEO.beam(metal,tether+Vector3(.22,0,0),curl+Vector3(.67,0,0),.061,STEEL)
			for j in 12:
				var a := PI*j/12
				var b := PI*(j+1)/12
				GEO.beam(metal,curl+Vector3(.34+.33*cos(a),.47*sin(a),0),curl+Vector3(.34+.33*cos(b),.47*sin(b),0),.061,STEEL)
			GEO.beam(metal,tether-Vector3(.22,0,0),base-Vector3.UP*3.,.056,STEEL)
			GEO.beam(metal,curl,base,.08,STEEL)
			GEO.box(metal,base+Vector3(.05,-.02,0),Vector3(.25,.23,.14),Color("8c9897"))
		else:
			cylinder(metal,base+Vector3(0,.57,0),.08,.08,1.3,Color("674f3e"))
			cylinder(metal,base+Vector3(0,1.22,0),.14,.14,.10,Color("674f3e"))

static func _ridge(x: float, layer: int) -> float:
	return .02 if layer<0 else 1.2+layer*.32+.16*sin(x*1.7+layer)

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
	GEO.quad(art,Vector3(-2.38,0,.12),Vector3(2.38,0,.12),Vector3(2.38,4.7,.12),Vector3(-2.38,4.7,.12),Color("143e59"))
	for layer in 4:
		var tint: Color=[Color("084656"),Color("209d91"),Color("75c6a4"),Color("5374ac")][layer]
		for i in 24:
			var x:=-2.38+4.76*i/24
			var next:=-2.38+4.76*(i+1)/24
			# Adjacent bands share their edges. The tallest ridge used to
			# cover the three lower layers from this side of the wall.
			GEO.quad(art,Vector3(x,_ridge(x,layer-1),.13),Vector3(next,_ridge(next,layer-1),.13),
				Vector3(next,_ridge(next,layer),.13),Vector3(x,_ridge(x,layer),.13),tint)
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
	for child in canvas.get_children():
		if child is Label3D:
			child.visibility_range_end=90.
			child.shaded=false

static func at(p: Vector2, y: float) -> Vector3: return Vector3(p.x,y,p.y)

static func emit(root: Node3D, st: SurfaceTool, title: String, mat: Material) -> MeshInstance3D:
	st.generate_normals()
	st.index()
	var mesh:=MeshInstance3D.new()
	mesh.name=title
	mesh.mesh=st.commit()
	mesh.material_override=mat
	mesh.visibility_range_end=260.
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
	const SIDES := 12
	for i in SIDES:
		var a:=TAU*i/SIDES
		var b:=TAU*(i+1)/SIDES
		var p:=center+Vector3(cos(a)*bottom,-height*.5,sin(a)*bottom)
		var q:=center+Vector3(cos(b)*bottom,-height*.5,sin(b)*bottom)
		var r:=center+Vector3(cos(b)*top,height*.5,sin(b)*top)
		var s:=center+Vector3(cos(a)*top,height*.5,sin(a)*top)
		GEO.quad(st,p,s,r,q,tint,[Vector2(float(i)/SIDES,0),Vector2(float(i)/SIDES,1),Vector2(float(i+1)/SIDES,1),Vector2(float(i+1)/SIDES,0)] if textile else [])
		triangle(st,center+Vector3.UP*height*.5,s,r,tint)
		triangle(st,center-Vector3.UP*height*.5,q,p,tint)

static func loop(st: SurfaceTool, center: Vector3, rx: float, ry: float, thickness: float, tint: Color):
	for i in 24:
		var a:=TAU*i/24
		var b:=TAU*(i+1)/24
		GEO.beam(st,center+Vector3(sin(a)*rx,cos(a)*ry,0),center+Vector3(sin(b)*rx,cos(b)*ry,0),thickness,tint)


const WARM := Color(1.,.75,.43,.1)
const STEEL := Color("768084")
const LIME := Color("eae7db")

# Distances to the leading edges of the treads. There is a landing after
# tread 14. Keep the analytic floor and physics on the same stations.
static func _riser(i: int) -> float:
	return APRON+TREAD*i+(LANDING if i>=FLIGHT else 0.)

static func _rail(solids: StaticBody3D, st: SurfaceTool, a: Vector2, b: Vector2, y: float, h: float):
	var low := at(a,y)
	var high := at(b,h)
	# One sloping collision box per rail run, independent of the wire mesh.
	var axis := low.direction_to(high)
	var side := axis.cross(Vector3.UP).normalized()
	var guard := GEO.block(solids,low.lerp(high,.5)+Vector3.UP*.53,Vector3(low.distance_to(high),1.08,.082))
	guard.basis = Basis(axis,side.cross(axis),side)
	var n := ceili(a.distance_to(b)/2.1)
	for i in n+1:
		var q := low.lerp(high,i/float(n))
		GEO.beam(st,q,q+Vector3.UP*1.08,.068,STEEL)
	for z: float in [.28,.53,.78,1.08]:
		GEO.beam(st,low+Vector3.UP*z,high+Vector3.UP*z,.065 if z>1. else .023,STEEL)

# Each sail stretches between alternating high and low points. Neighboring
# corners share a tension line, with daylight between the hems.
const MAST := Vector2(85.2,-121.)
const CANOPIES := [
	[Vector3(70,8,-124),Vector3(77,6,-132),Vector3(84,10,-123),Vector3(79,7,-116)],
	[Vector3(77,6,-132),Vector3(86,10,-140),Vector3(92,7,-132),Vector3(84,10,-123)],
	[Vector3(84,10,-123),Vector3(92,7,-132),Vector3(100,11,-124),Vector3(93,6,-118)],
	[Vector3(84,10,-123),Vector3(93,6,-118),Vector3(86,9,-109),Vector3(79,7,-116)],
	[Vector3(70,8,-124),Vector3(79,7,-116),Vector3(72,10,-109),Vector3(64,6,-117)],
	[Vector3(79,7,-116),Vector3(86,9,-109),Vector3(80,6,-103),Vector3(72,10,-109)],
	[Vector3(93,6,-118),Vector3(100,11,-124),Vector3(106,7,-116),Vector3(98,10,-109)],
	[Vector3(86,9,-109),Vector3(93,6,-118),Vector3(98,10,-109),Vector3(92,6,-103)]]

static func _canopy(st: SurfaceTool, steel: SurfaceTool, glow: SurfaceTool):
	var foot := at(MAST,FLOOR)
	var head := foot+Vector3.UP*12.6
	cylinder(steel,foot+Vector3.UP*6.3,.21,.11,12.6,LIME)
	for height: float in [.19,4.5,9.2,12.5]:
		cylinder(steel,foot+Vector3.UP*height,.29,.27,.24,LIME)
	for i in 5:
		var radial := Vector3.RIGHT.rotated(Vector3.UP,i*TAU/5)
		var light := foot+Vector3.UP*4.6+radial*.46
		GEO.beam(steel,foot+Vector3.UP*4.4,light,.12,STEEL)
		GEO.box(steel,light,Vector3(.27,.23,.27),LIME)
		GEO.box(glow,light+Vector3.UP*.125,Vector3(.23,.035,.23),WARM)
	var anchors := {}
	for panel: Array in CANOPIES:
		var center: Vector3 = (panel[0]+panel[1]+panel[2]+panel[3])*.25
		var points := PackedVector3Array()
		for p: Vector3 in panel:
			var tie := p+Vector3.UP*FLOOR
			var tip := p.lerp(center,.075)+Vector3.UP*FLOOR
			points.append(tip)
			GEO.beam(steel,tie,tip,.054,STEEL)
			if anchors.has(p): continue
			anchors[p]=true
			GEO.beam(steel,tie,head,.025,STEEL)
			if p.x<80.:
				GEO.beam(steel,tie,Vector3(68.,FLOOR+12.,-123.),.027,STEEL)
			elif p.z > -119.:
				GEO.beam(steel,tie,Vector3(73.,FLOOR+13.,-96.),.027,STEEL)
			else:
				GEO.beam(steel,tie,Vector3(134.,FLOOR+14.,-138.),.025,STEEL)
		const N := 6
		for i in N:
			for j in N:
				var u := float(i)/N
				var v := float(j)/N
				var p := _sail(points,u,v)
				var q := _sail(points,u+1./N,v)
				var r := _sail(points,u+1./N,v+1./N)
				var s := _sail(points,u,v+1./N)
				GEO.quad(st,p,q,r,s,Color.WHITE)
				if i == 0: GEO.beam(steel,p,s,.026,STEEL)
				if j == 0: GEO.beam(steel,p,q,.026,STEEL)
				if i == N-1: GEO.beam(steel,q,r,.026,STEEL)
				if j == N-1: GEO.beam(steel,s,r,.026,STEEL)

static func _sail(c: PackedVector3Array, u: float, v: float) -> Vector3:
	# Bow all four edges inward. Bilinear interpolation preserves the twist.
	var s := u+(1.-2.*u)*v*(1.-v)*.49
	var t := v+(1.-2.*v)*u*(1.-u)*.49
	return c[0].lerp(c[1],s).lerp(c[3].lerp(c[2],s),t)

# The SC RFA ortho and GuildWorks' straight-down photograph show a grid of
# fifteen tree wells. Omit the center one for a crossing to the CAMP counter.
const GROVE := Vector2(97.,-157.)
const ALONG := Vector2(-.087,.996)
const ACROSS := Vector2(.996,.087)
const Canopy = preload("res://world/canopy.gd")
const TREE = preload("res://assets/v2/foliage/canopy/willow_oak_limbed_young_lod1.glb")
const TABLE = preload("res://world/market/one_table.res")

static func _grove_point(column: int, row: float) -> Vector2:
	return GROVE+ACROSS*(column*4.35)+ALONG*(row*6.2)

# Sit markers and table bases use the same transforms in a fresh or baked plaza.
static func _tables() -> Array[Transform3D]:
	var tables: Array[Transform3D] = []
	for column in [-1,1]:
		for row: float in [-1.5,-.5,.5,1.5]:
			var angle := -.087+.34*sin(row*4.+column)
			tables.append(Transform3D(Basis(Vector3.UP,angle),at(_grove_point(column,row),FLOOR)))
	return tables

static func add_seats(seats: Array):
	for table: Transform3D in _tables():
		for direction: float in [1.,-1.]:
			var hip := table*Vector3(0,.513,direction*.837)
			seats.append([hip,table.basis.get_euler().y+(PI if direction<0. else 0.),"Camperdown Plaza"])

static func _grove(root: Node3D, solids: StaticBody3D, stone: SurfaceTool, steel: SurfaceTool, lights: SurfaceTool):
	var trees: Array[Transform3D] = []
	var details := SurfaceTool.new()
	details.begin(Mesh.PRIMITIVE_TRIANGLES)
	for col in [-1,0,1]:
		for row in range(-2,3):
			var p := _grove_point(col,row)
			if col==0 and row==0: continue
			_planter(stone,details,p)
			trees.append(_tree(p,trees.size()))
	# Two uplighted planted edges beside the textile installation.
	for p: Vector2 in [Vector2(79.,-122.3),Vector2(91.9,-113.),Vector2(84.2,-140.),Vector2(101.9,-114.9)]:
		_planter(stone,details,p)
		trees.append(_tree(p,trees.size()))
	for p: Vector2 in [Vector2(82.3,-117.8),Vector2(89.8,-113.),Vector2(90.2,-164.),Vector2(90.6,-153.),Vector2(104.6,-171.)]:
		var foot := at(p,FLOOR)
		GEO.block(solids,foot+Vector3.UP*1.85,Vector3(.13,3.7,.13))
		GEO.beam(steel,foot,foot+Vector3.UP*3.7,.12,STEEL)
		GEO.beam(lights,foot+Vector3.UP*3.7,foot+Vector3.UP*4.72,.14,WARM)
		GEO.box(steel,foot+Vector3.UP*4.75,Vector3(.16,.06,.16),STEEL)
	var tree := TREE.instantiate()
	var leaf: MeshInstance3D = tree.find_children("*","MeshInstance3D",true,false)[0]
	var foliage := GEO.batch(root,"Plaza_grove",leaf.mesh,trees,170.)
	foliage.material_override = Canopy.material(TREE.resource_path,Canopy.season)
	tree.free()
	emit(root,details,"Flowering_tree_wells",GEO.material()).visibility_range_end=86.
	var tables := _tables()
	var mint := StandardMaterial3D.new()
	mint.albedo_color = Color("75cfac")
	mint.roughness = .51
	GEO.batch(root,"Terrace_cafe",TABLE,tables,94.).material_override = mint
	for table in tables:
		GEO.block(solids,table.origin+Vector3.UP*.37,Vector3(.51,.74,.51))
	GEO.block(solids,at(MAST,FLOOR+1.6),Vector3(.38,3.2,.38))

static func _tree(p: Vector2, index: int) -> Transform3D:
	var scale := .49+.042*sin(index*7.8)
	return Transform3D(Basis(Vector3.UP,index*2.399).scaled(Vector3(.53,scale,.53)),at(p,FLOOR+.66))

static func _planter(stone: SurfaceTool, details: SurfaceTool, p: Vector2):
	var base := at(p,FLOOR)
	GEO.box(stone,base+Vector3.UP*.07,Vector3(1.18,.14,1.18),Color("847d70"))
	GEO.box(stone,base+Vector3.UP*.44,Vector3(1.44,.68,1.44),LIME)
	GEO.box(details,base+Vector3.UP*.79,Vector3(1.31,.04,1.31),Color("4e6632"))
	for i in 10:
		var out := Vector3.RIGHT.rotated(Vector3.UP,i*TAU/10.)
		var plant := base+out*.54+Vector3.UP*.80
		var bud := plant+out*.17+Vector3.UP*(.17+sin(i*3.7)*.07)
		GEO.beam(details,plant-out*.19,bud,.19,Color("70953a") if i%2 else Color("497536"))
		if i%3:
			GEO.box(details,bud+Vector3.UP*.081,Vector3(.13,.11,.14),Color("ffbd47") if i%2 else Color("e56360"))

# Weathered-steel name wall, pale river line and recessed path lighting at
# Broad Street, as seen from the drop-off in the plaza owner's photographs.
static func _broad_entry(root: Node3D, solids: StaticBody3D, metal: SurfaceTool, lights: SurfaceTool):
	var axis: Vector2 = (CORE[1]-CORE[0]).normalized()
	var center: Vector2 = CORE[0]+axis*5.+axis.orthogonal()*.035
	var a := at(center-axis*4.,FLOOR-.1)
	var b := at(center+axis*4.,FLOOR-.1)
	GEO.quad(metal,a,b,b-Vector3.UP*1.17,a-Vector3.UP*1.17,Color("914d36"))
	GEO.beam(metal,a,b,.118,LIME)
	_rail(solids,metal,center-axis*4.,center+axis*4.,FLOOR,FLOOR)
	var front := at(axis.orthogonal(),0.)
	var last := a+front*.048-Vector3.UP*.81
	for i in range(1,49):
		var t := i/48.
		var drop := .81+.145*sin(t*16.)+.08*sin(t*29.)
		var next := a.lerp(b,t)+front*.048-Vector3.UP*drop
		GEO.beam(lights,last,next,.064,WARM)
		last = next
	GEO.label(root,"C A M P E R D O W N",a.lerp(b,.5)+front*.067-Vector3.UP*.37,atan2(front.x,front.z),.0048,LIME,"Broad_name_wall")
	var sign := root.get_node("Broad_name_wall") as Label3D
	sign.shaded = false
	sign.visibility_range_end = 80.
