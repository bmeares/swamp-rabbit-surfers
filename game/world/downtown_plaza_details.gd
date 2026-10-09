# Original procedural street furniture, based on ONE/Civitas and Scout's references.
# No photographs are packaged. All elevations use the registered pedestrian surface.
extends RefCounted
static func build(world: Node3D):
	var root := Node3D.new()
	root.name = "Downtown_plaza_landmarks"
	world.add_child(root)
	var yellow := Color("f4cb19")
	var steel := Color("293339")
	var stone := Color("b9b6ab")
	for p: Vector2 in [Vector2(148,-701),Vector2(157,-709),Vector2(154,-720),Vector2(161,-732),Vector2(158,-741),Vector2(158,-735),Vector2(169,-698),Vector2(171,-714)]:
		var at := Vector3(p.x,world.ground_y(p,false,false),p.y)
		cylinder(root,at+Vector3(0,.76,0),.65,.07,yellow)
		cylinder(root,at+Vector3(0,.37,0),.055,.70,steel)
		cylinder(root,at+Vector3(0,.04,0),.28,.06,steel)
		for a in [0.0,2.1,4.2]:
			var c := at+Vector3(cos(a)*1.12,0,sin(a)*1.12)
			var chair := Node3D.new()
			chair.position=c
			chair.rotation.y=-a+PI/2
			root.add_child(chair)
			box(chair,Vector3(0,.46,0),Vector3(.43,.055,.43),yellow)
			box(chair,Vector3(0,.72,.20),Vector3(.43,.48,.04),yellow)
			for x in [-.17,.17]:
				for z in [-.17,.17]: box(chair,Vector3(x,.22,z),Vector3(.025,.44,.025),yellow)
	# Small flush fountain along the Laurens pedestrian corridor; jets have no
	# blocking colliders and the central route stays open.
	var fountain := Vector2(148,-713)
	var fy: float=world.ground_y(fountain,false,false)
	cylinder(root,Vector3(fountain.x,fy+.025,fountain.y),3.0,.05,stone)
	for i in 9:
		var a:=i*TAU/9
		var p:=Vector3(fountain.x+cos(a)*1.8,fy+.08,fountain.y+sin(a)*1.8)
		cylinder(root,p,.09,.06,steel)
		var mat:=StandardMaterial3D.new()
		mat.albedo_color=Color(.64,.86,.94,.68)
		mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.roughness=.18
		var jet:=MeshInstance3D.new()
		var mesh:=CylinderMesh.new()
		mesh.top_radius=.025
		mesh.bottom_radius=.065
		mesh.height=1.1+.3*sin(i*1.7)
		mesh.radial_segments=8
		jet.mesh=mesh
		jet.material_override=mat
		jet.position=p+Vector3(0,mesh.height*.5,0)
		jet.visibility_range_end=220
		root.add_child(jet)
	# Civitas' distinctive bowed mesh canopy over the Laurens corridor.
	var canopy_root:=Node3D.new()
	var cp:=Vector2(151,-722)
	canopy_root.position=Vector3(cp.x,world.ground_y(cp,false,false),cp.y)
	canopy_root.rotation.y=-.36
	root.add_child(canopy_root)
	for x in [-5.0,5.0]:
		for z in [-10.0,0.0,10.0]:
			cylinder(canopy_root,Vector3(x,2.7,z),.07,5.4,steel)
	for i in 31:
		var x:float=-5+i/3.0
		var y:float=5.4+1.3*(1-pow(x/5,2))
		box(canopy_root,Vector3(x,y,0),Vector3(.035,.04,23),Color("899398"))
	for z in [-11.5,0.0,11.5]:
		for i in 20:
			var x:float=-4.75+i*.5
			var y:float=5.4+1.3*(1-pow(x/5,2))
			box(canopy_root,Vector3(x,y,z),Vector3(.55,.10,.10),steel)
	# Slender planted trees, warm/cool bulbs wrapped as helices on each trunk.
	for p: Vector2 in [Vector2(145,-710),Vector2(158,-748),Vector2(151,-725),Vector2(222,-697)]:
		var y: float=world.ground_y(p,false,false)
		cylinder(root,Vector3(p.x,y+.13,p.y),1.5,.26,stone)
		cylinder(root,Vector3(p.x,y+.28,p.y),1.3,.08,Color("473c2c"))
		cylinder(root,Vector3(p.x,y+2.9,p.y),.13,5.6,Color("60513e"))
		for o: Vector3 in [Vector3(0,6.0,0),Vector3(.8,5.5,.3),Vector3(-.9,5.6,-.2)]:
			var canopy:=MeshInstance3D.new()
			var sphere:=SphereMesh.new()
			sphere.radius=1.5
			sphere.height=2.6
			sphere.radial_segments=12
			sphere.rings=6
			canopy.mesh=sphere
			canopy.material_override=material(Color("547044"))
			canopy.position=Vector3(p.x,y,p.y)+o
			canopy.visibility_range_end=240
			root.add_child(canopy)
		var lights:=MultiMeshInstance3D.new()
		var multi:=MultiMesh.new()
		multi.transform_format=MultiMesh.TRANSFORM_3D
		var bulb:=SphereMesh.new()
		bulb.radius=.045
		bulb.height=.09
		bulb.radial_segments=6
		bulb.rings=3
		multi.mesh=bulb
		multi.instance_count=72
		var light_color := Color("ed6dab") if p.x < 150 else (Color("74d2ec") if p.x < 200 else Color("edca66"))
		var glow:=material(light_color)
		glow.emission_enabled=true
		glow.emission=light_color
		glow.emission_energy_multiplier=2.0
		lights.material_override=glow
		for i in 72:
			var a:=i*.62
			multi.set_instance_transform(i,Transform3D(Basis.IDENTITY,Vector3(p.x+cos(a)*.16,y+.55+i*.052,p.y+sin(a)*.16)))
		lights.multimesh=multi
		lights.visibility_range_end=220
		root.add_child(lights)
	# 2 N Main: Scout's is a small walk-up service window, not a freestanding
	# doughnut truck. Pink infill, black surround, open counter and ring sign.
	var scout:=Node3D.new()
	scout.name="Scouts_Doughnuts_service_window"
	var sp:=Vector2(181.55,-605.37)
	scout.position=Vector3(sp.x,world.ground_y(sp,false,false),sp.y)
	scout.rotation.y=-.36
	root.add_child(scout)
	box(scout,Vector3(0,1.6,0),Vector3(2.4,2.5,.12),Color("2a2a2c"))
	box(scout,Vector3(0,1.7,.08),Vector3(2.15,2.15,.07),Color("f5b6bd"))
	box(scout,Vector3(0,1.55,.14),Vector3(1.9,.95,.08),Color("55404a"))
	box(scout,Vector3(0,1.08,.39),Vector3(2.25,.09,.65),Color("ac7d53"))
	var sign:=Label3D.new()
	sign.text="SCOUT’S\nDOUGHNUTS"
	sign.font_size=48
	sign.pixel_size=.007
	sign.modulate=Color("fff0dd")
	sign.position=Vector3(0,2.5,.18)
	sign.visibility_range_end=150
	scout.add_child(sign)
	var ring:=MeshInstance3D.new()
	var doughnut:=TorusMesh.new()
	doughnut.inner_radius=.15
	doughnut.outer_radius=.23
	doughnut.rings=16
	doughnut.ring_segments=8
	ring.mesh=doughnut
	ring.rotation.x=PI/2
	ring.position=Vector3(.78,2.5,.24)
	var pink:=material(Color("f591b1"))
	pink.emission_enabled=true
	pink.emission=Color("f591b1")
	pink.emission_energy_multiplier=2.0
	ring.material_override=pink
	scout.add_child(ring)
	batch_primitives(root)
static func batch_primitives(root: Node3D):
	# Repeated chairs, canopy slats and trunks share draw calls on mobile.
	var groups: Dictionary={}
	for node: MeshInstance3D in root.find_children("*","MeshInstance3D",true,false):
		var mesh: Mesh=node.mesh
		var shape: String=""
		if mesh is BoxMesh: shape="box:"+str(mesh.size)
		elif mesh is CylinderMesh: shape="cylinder:%s:%s:%s" % [mesh.top_radius,mesh.bottom_radius,mesh.height]
		elif mesh is SphereMesh: shape="sphere:%s:%s" % [mesh.radius,mesh.height]
		else: continue
		var mat: StandardMaterial3D=node.material_override
		var key:=shape+":"+str(mat.albedo_color)+":"+str(mat.transparency)+":"+str(mat.emission_enabled)+":"+str(mat.emission)
		if not groups.has(key): groups[key]=[]
		groups[key].append(node)
	for key: String in groups:
		var nodes: Array=groups[key]
		if nodes.size()<2: continue
		var multi:=MultiMesh.new()
		multi.transform_format=MultiMesh.TRANSFORM_3D
		multi.mesh=nodes[0].mesh
		multi.instance_count=nodes.size()
		var batch:=MultiMeshInstance3D.new()
		batch.name="plaza_batch_%d" % root.get_child_count()
		batch.multimesh=multi
		batch.material_override=nodes[0].material_override
		batch.visibility_range_end=240
		root.add_child(batch)
		for i in nodes.size():
			multi.set_instance_transform(i,root.global_transform.affine_inverse()*nodes[i].global_transform)
			nodes[i].free()
static func material(c: Color) -> StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.albedo_color=c
	m.roughness=.75
	return m
static func box(root: Node3D, at: Vector3, size: Vector3, c: Color):
	var n:=MeshInstance3D.new()
	var mesh:=BoxMesh.new()
	mesh.size=size
	n.mesh=mesh
	n.material_override=material(c)
	n.position=at
	n.visibility_range_end=240
	root.add_child(n)
static func cylinder(root: Node3D, at: Vector3, radius: float, height: float, c: Color):
	var n:=MeshInstance3D.new()
	var mesh:=CylinderMesh.new()
	mesh.top_radius=radius
	mesh.bottom_radius=radius
	mesh.height=height
	mesh.radial_segments=16
	n.mesh=mesh
	n.material_override=material(c)
	n.position=at
	n.visibility_range_end=240
	root.add_child(n)
