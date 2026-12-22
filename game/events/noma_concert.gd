extends Node3D
## The calendar owns the evening shows. This node lives for a concert day,
## keeping the equipment in place between setup and the end of the set.
const CIVIC=preload("res://world/civic_walks.gd")
const PATH:="res://events/live/"
const SONG:="res://assets/v3/audio/music/noma.ogg"
const DECK:=.756
const KEYS:=[Vector2(2.56,-.53),Vector2(0.,-1.472),Vector2(-2.38,-.802)]
const YAW:=[.28,.0,-.26]
const INSTRUMENTS:=["keyboard","microphone","guitar"]
const POST:= [Vector2(-5.97,-56.4), Vector2(22.11,-49.3), Vector2(-7.93,-34.8), Vector2(28.6,-36.7)]
var live:=false
var playing:=false
var center:=CIVIC.noma_point(CIVIC.AUDIENCE)
var stage:Transform3D
var _world:Node
var _performers:Node3D
var _music:Node
var _guests:Dictionary={}
var _musicians:Array[ShaderMaterial]=[]
const FABRIC:=[Color("de6c45"),Color("eeb53d"),Color("609ab2"),Color("247964"),Color("8a5d7c"),
	Color("79a24e"),Color("bdd0bd"),Color("fff0d2"),Color("a74338"),Color("3b638e")]

func _ground(q:Vector2)->Vector3:
	var at:=CIVIC.noma_point(q)
	return Vector3(at.x,_world.ground_y(at),at.y)

func _mesh(parent:Node3D,id:String,at:Transform3D,reach:float)->MeshInstance3D:
	var mi:=MeshInstance3D.new()
	mi.mesh=load(PATH+id+".res")
	mi.name=id
	mi.transform=at
	mi.visibility_range_end=reach
	mi.visibility_range_end_margin=6.
	parent.add_child(mi)
	return mi

func _solid(at:Vector3,size:Vector3):
	var body:=StaticBody3D.new()
	var shape:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=size
	shape.shape=box
	body.transform=stage*Transform3D(Basis.IDENTITY,at)
	body.add_child(shape)
	add_child(body)

func _line(a:Vector3,b:Vector3):
	# The span's endpoints follow the two lampposts even on the slope.
	var x:=(b-a)/9.
	var frame:=Basis(x,Vector3.UP,x.cross(Vector3.UP).normalized())
	var lights:=_mesh(self,"festoon",Transform3D(frame,a),137.)
	lights.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func setup(world:Node):
	set_process(false)
	name="NomaSquare"
	_world=world
	_music=get_node_or_null("/root/Audio/Music")
	stage=Transform3D(Basis(Vector3.UP,CIVIC.NOMA_YAW),_ground(CIVIC.STAGE)+Vector3.UP*.012)
	_mesh(self,"bandstand",stage,226.)
	_solid(Vector3(0.,1.458,0.),Vector3(10.583,2.948,5.36))
	for side:float in [-1.,1.]:
		_solid(Vector3(5.85*side,.286,1.55),Vector3(1.083,.573,1.71))
	var a:=_ground(POST[0])+Vector3.UP*5.36
	var b:=_ground(POST[1])+Vector3.UP*5.36
	var c:=_ground(POST[2])+Vector3.UP*5.36
	var d:=_ground(POST[3])+Vector3.UP*5.36
	_line(a,b)
	_line(c,a)
	_line(d,b)
	_line(a,stage*Vector3(-4.76,4.43,-2.37))
	_line(b,stage*Vector3(4.76,4.43,-2.37))
	for i in 3:
		_mesh(self,INSTRUMENTS[i],_spot(i),105.)

func _spot(i:int)->Transform3D:
	var q:Vector2=KEYS[i]
	return stage*Transform3D(Basis(Vector3.UP,YAW[i]),Vector3(q.x,DECK,q.y))

func _add(id:String,pose:Transform3D):
	if not _guests.has(id): _guests[id]=[]
	_guests[id].append(pose)

func _pose(x:float,z:float,turn:float)->Transform3D:
	var p:=Vector2(x,z)
	var yaw:=atan2(x-CIVIC.STAGE.x,z-CIVIC.STAGE.y)
	return Transform3D(Basis(Vector3.UP,CIVIC.NOMA_YAW+yaw+turn),_ground(p))

func _audience():
	# Two crescents of folding chairs with a center aisle, plus two groups
	# of families behind them. Keep the through walk along x=0 free.
	var rng:=RandomNumberGenerator.new()
	rng.seed=4106
	for row in 4:
		for j in 12:
			var dx:=1.92+1.034*(j%6)
			var x:=11.69+dx*(-1 if j<6 else 1)+.142*sin(2.2*row)
			var z:=-43.16-row*1.387+.0264*dx*dx
			var pose:=_pose(x,z,rng.randf_range(-.112,.112))
			_add("green_chair",pose)
			if (row*12+j) in [3,14,20,35,36,42,46,47]: continue
			pose.origin.y+=.34
			_add("seated_"+str((row*3+j*5+(j/6)+row/2)%6),pose)
	for row in 3:
		for j in 12:
			var dx:=1.98+1.129*(j%6)
			var x:=11.69+dx*(-1 if j<6 else 1)+rng.randf_range(-.224,.224)
			var z:=-50.68-row*1.612+dx*dx*.0182+rng.randf_range(-.237,.237)
			var kid:bool=(j+row*2)%4==1
			var id:=("kid_"+str(rng.randi_range(0,1))) if kid else ("person_"+str((j+2*row+j/6)%6))
			_add(id,_pose(x,z,rng.randf_range(-.31,.31)))
	for j in 8:
		var x:=2.312+rng.randf_range(-.15,.21)
		var z:=-41.3-j*1.529
		_add("person_"+str((5*j)%6),_pose(x,z,rng.randf_range(-.37,.37)))
	for id in _guests:
		var row:Array=_guests[id]
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_custom_data=id!="green_chair"
		mm.mesh=load(PATH+id+".res")
		mm.instance_count=row.size()
		for j in row.size():
			mm.set_instance_transform(j,row[j])
			if mm.use_custom_data:
				var color:Color=FABRIC[rng.randi_range(0,FABRIC.size()-1)].srgb_to_linear()
				color.a=.5
				mm.set_instance_custom_data(j,color)
		var group:=MultiMeshInstance3D.new()
		group.name=id
		group.multimesh=mm
		group.visibility_range_end=83.
		group.visibility_range_end_margin=7.
		_performers.add_child(group)

func _company():
	_performers=Node3D.new()
	_performers.name="EveningSet"
	add_child(_performers)
	_audience()
	for i in 3:
		var player:=_mesh(_performers,"singer_"+str(i),_spot(i),107.)
		var mat: ShaderMaterial=player.mesh.surface_get_material(0).duplicate()
		player.material_override=mat
		_musicians.append(mat)
	for x:float in [-2.26,2.26]:
		var light:=OmniLight3D.new()
		light.position=stage*Vector3(x,3.336,-2.764)
		light.light_color=Color("ffe2b7")
		light.omni_range=6.4
		light.light_energy=.8
		light.omni_attenuation=1.05
		light.distance_fade_enabled=true
		light.distance_fade_begin=46.
		light.distance_fade_length=16.
		_performers.add_child(light)

func _process(_dt:float):
	if not is_instance_valid(_music): return
	var seconds:float=_music.song_time(SONG)
	for material in _musicians: material.set_shader_parameter("song_seconds",seconds)

func _stop():
	set_process(false)
	for material in _musicians: material.set_shader_parameter("song_seconds",-1.)
	if playing and is_instance_valid(_music):
		_music.stop(SONG,1.6)
	playing=false

func _exit_tree():
	_stop()

func listen(show:bool,at:Vector3):
	live=show
	var distance:=center.distance_to(Vector2(at.x,at.z))
	if live and distance<136. and _performers==null:
		_company()
	if _performers!=null: _performers.visible=show
	var nearby:=live and distance<(40. if playing else 31.) and absf(at.y-stage.origin.y)<10.
	if nearby and not playing and is_instance_valid(_music):
		playing=_music.play(SONG,{"priority":12,"loop":true,"fade":1.65,"db":-7.})
		set_process(playing)
	elif not nearby and playing:
		_stop()
