extends Node3D
# A bounded Main Street Christmas rehearsal; outdoor world is suspended by Lifestyle.
var life: Node
var camera: Camera3D
var audience: Array[Node3D] = []
var float_node: Node3D
var elapsed := 0.0
var cheers := AudioStreamPlayer.new()
var music := AudioStreamPlayer.new()
var excitement := 0.0
func build():
	position = Vector3(0,5000,0)
	var old_room = life.room
	life.room = self
	life.box(Vector3(0,-.15,-36),Vector3(30,.3,155),Color("323d45"),true)
	for side in [-1,1]:
		life.box(Vector3(side*10,.1,-36),Vector3(8,.2,155),Color("d6d7ce"),true)
		for i in 10:
			var z := 25.0-i*13
			# Main Street's paired brick storefronts, display windows and snowy cornices.
			life.box(Vector3(side*15,4,z),Vector3(6,8,11.8),Color("9a624c") if i%2==0 else Color("7f8c7d"))
			life.box(Vector3(side*11.9,1.7,z),Vector3(.15,2.5,8),Color("183d49"))
			life.box(Vector3(side*11.7,3.2,z),Vector3(.6,.25,10),Color("faf4dd"))
			life.box(Vector3(side*15,8.05,z),Vector3(6.2,.2,12),Color("f3f6f3"))
			life.box(Vector3(side*6.4,.8,z),Vector3(.12,1.6,12),Color("cfb377"))
			life.box(Vector3(side*8.1,2,z),Vector3(.12,4,.12),Color("253c3c"))
			var bulb := MeshInstance3D.new()
			bulb.mesh=SphereMesh.new();bulb.mesh.radial_segments=8;bulb.mesh.rings=4;bulb.mesh.radius=.22;bulb.mesh.height=.44
			bulb.position=Vector3(side*8.1,4,z)
			var mat:=StandardMaterial3D.new();mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;mat.albedo_color=Color("ffe1a0")
			bulb.material_override=mat;add_child(bulb)
		for i in 36:
			var n: Dictionary = life.main.content.data.npcs.npcs[(i*7+side+100)%life.main.content.data.npcs.npcs.size()]
			var body: Node3D=life.main.content.npc_body(n)
			if body.has_meta("lod1"):
				var low: Node3D=body.get_meta("lod1");body.free();body=low
			for mesh in body.find_children("*","MeshInstance3D",true,false):
				mesh.visibility_range_begin=0;mesh.visibility_range_end=0
			body.position=Vector3(side*(7.2+(i%2)*1.3),.2,23-i*3.4)
			body.rotation.y=side*PI/2
			add_child(body);audience.append(body)
			var ap: AnimationPlayer=body.get_meta("anim") if body.has_meta("anim") else null
			if ap:
				if i%5==0 and ap.has_animation("wave"):ap.play("wave")
				else: ap.pause()
	var windows := MultiMeshInstance3D.new()
	windows.multimesh = MultiMesh.new()
	windows.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	windows.multimesh.use_colors = true
	var pane := BoxMesh.new(); pane.size = Vector3(.18,1.5,1.35)
	var glass := StandardMaterial3D.new(); glass.vertex_color_use_as_albedo = true
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pane.material = glass
	windows.multimesh.mesh = pane
	windows.multimesh.instance_count = 160
	var window_index := 0
	for side in [-1,1]:
		for block in 10:
			for floor_height in [4.7,6.7]:
				for offset in [-4,-1.4,1.4,4]:
					windows.multimesh.set_instance_transform(window_index,Transform3D(Basis(),Vector3(side*11.9,floor_height,25-block*13+offset)))
					windows.multimesh.set_instance_color(window_index,Color("ffe0a0") if window_index%4 else Color("426179"))
					window_index+=1
	add_child(windows)
	for z in [18,-12,-42,-72]:
		for x in range(-10,11):
			var bulb := MeshInstance3D.new();bulb.mesh=SphereMesh.new();bulb.mesh.radial_segments=8;bulb.mesh.rings=4;bulb.mesh.radius=.12;bulb.mesh.height=.24
			bulb.position=Vector3(x,6+absf(x)*.08,z)
			var mat:=StandardMaterial3D.new();mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color=[Color("ff615b"),Color("67e8a2"),Color("ffe194")][posmod(x,3)]
			bulb.material_override=mat;add_child(bulb)
	float_node=Node3D.new();add_child(float_node);life.room=float_node
	life.box(Vector3(0,.5,0),Vector3(3,1,5),Color("b33436"))
	life.box(Vector3(0,1.1,0),Vector3(3.2,.3,5.2),Color("e2bd60"))
	for x in [-1.45,1.45]:
		for z in [-1.6,1.6]:life.box(Vector3(x,.3,z),Vector3(.4,.6,.7),Color("252e36"))
	var santa: Node3D=life.main.content.npc_body({"id":"parade_santa","body_type":"average","sex":"male","age_band":"senior","hair":"long","outfit_style":"business","outfit_colour":"#E53137","skin_colour":"#F7D9C4","hair_colour":"#FFFFFF"})
	if santa.has_meta("lod1"): santa.get_meta("lod1").free()
	santa.position=Vector3(0,1.25,0);santa.rotation.y=PI;float_node.add_child(santa)
	var santa_anim: AnimationPlayer = santa.get_meta("anim")
	if santa_anim and santa_anim.has_animation("wave"): santa_anim.play("wave")
	var hat:=MeshInstance3D.new();hat.mesh=CylinderMesh.new();hat.mesh.top_radius=0;hat.mesh.bottom_radius=.2;hat.mesh.height=.55
	hat.position=Vector3(0,1.95,0);hat.material_override=StandardMaterial3D.new();hat.material_override.albedo_color=Color("df253b");santa.add_child(hat)
	var pom:=MeshInstance3D.new();pom.mesh=SphereMesh.new();pom.mesh.radius=.08;pom.mesh.height=.16;pom.position=Vector3(0,2.25,0)
	pom.material_override=StandardMaterial3D.new();pom.material_override.albedo_color=Color.WHITE;santa.add_child(pom)
	var beard:=MeshInstance3D.new();beard.mesh=SphereMesh.new();beard.mesh.radius=.14;beard.mesh.height=.35;beard.position=Vector3(0,1.46,-.15);beard.material_override=pom.material_override;santa.add_child(beard)
	var sign:=Label3D.new();sign.text="BIKE WALK GREENVILLE\nSafe streets for everyone · Santa’s parade";sign.position=Vector3(0,1,2.7);sign.font_size=40;sign.pixel_size=.005;float_node.add_child(sign)
	life.room=old_room
	var snow:=CPUParticles3D.new();snow.amount=200;snow.lifetime=9;snow.preprocess=9
	snow.emission_shape=CPUParticles3D.EMISSION_SHAPE_BOX;snow.emission_box_extents=Vector3(12,1,65);snow.position=Vector3(0,10,-35)
	snow.direction=Vector3(.15,-1,.12);snow.spread=12;snow.initial_velocity_min=.7;snow.initial_velocity_max=1.3;snow.gravity=Vector3(0,-.15,0)
	snow.mesh=QuadMesh.new();snow.mesh.size=Vector2(.09,.09)
	var snow_mat:=StandardMaterial3D.new();snow_mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;snow_mat.albedo_color=Color.WHITE;snow_mat.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED;snow.mesh.material=snow_mat
	add_child(snow)
	camera=Camera3D.new();camera.fov=60;add_child(camera)
	var environment:=Environment.new();environment.background_mode=Environment.BG_COLOR;environment.background_color=Color("182a40")
	environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;environment.ambient_light_color=Color("d5e4ff");environment.ambient_light_energy=1.1
	camera.environment=environment;camera.make_current()
	cheers.stream=load("res://assets/v2/audio/crowd_stadium.ogg");cheers.stream.loop=true;cheers.bus="SFX" if AudioServer.get_bus_index("SFX")>=0 else "Master";cheers.volume_db=-14;add_child(cheers);cheers.play()
	music.stream=load("res://assets/v3/audio/missions/parade_roll.ogg");music.stream.loop=true;music.bus="Music";music.volume_db=-8;add_child(music);music.play()
func _process(dt):
	if is_queued_for_deletion() or life.concert_return.is_empty(): return
	elapsed+=dt
	var p=life.main.me()
	if not p:return
	var z:=20.0-minf(110,elapsed*1.7)
	p.global_position=global_position+Vector3(-2,.22,z)
	p.rotation.y=0
	p._animate(dt)
	float_node.position=Vector3(1,0,z-8)
	var portrait: bool = get_viewport().get_visible_rect().size.y > get_viewport().get_visible_rect().size.x
	camera.global_position=global_position+(Vector3(0,5.2,z+13) if portrait else Vector3(5,4.2,z+8))
	camera.look_at(p.global_position+Vector3(1 if portrait else 0,1,-4))
	excitement=maxf(0,excitement-dt)
	cheers.volume_db=-9 if excitement>0 else -16
	for i in audience.size():audience[i].rotation.z=sin(elapsed*2+i)*(.05 if excitement>0 else .02)
