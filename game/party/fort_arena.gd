extends Node3D
# Static Fort Fight scenery built on every peer: sandbag cover (real colliders),
# turret stands (real colliders) with pitching-machine models, the midline and
# role-coloured station rings. The only per-frame work is posing the two guns.
const RULES:=preload("res://party/fort_rules.gd")
const ART:=preload("res://party/arena_art.gd")
const SLUGGER_COLOR:=Color("ff9a3c")
const GUNNER_COLOR:=Color("ff5a6e")
const CHARGER_COLOR:=Color("7fe07a")
const SANDBAG:=Color("c9b48a")

var game: RefCounted
var guns: Array=[{},{}]        # team -> {"yaw":Node3D,"pitch":Node3D,"steam":MeshInstance3D,"steam_mat":Material,"heat_mat":Material}
var _shown_yaw: Array=[0.0,0.0]
var _shown_pitch: Array=[0.0,0.0]

func setup(owner: RefCounted):
	game=owner;name="FortArena"
	_midline()
	for index in RULES.COVERS.size():_cover(index)
	for team in 2:
		_stand(team)
		_station_ring(game.anchor(team)-Vector3.UP*1.07,SLUGGER_COLOR,1.5,"MORTAR")
		_station_ring(game.turret.mount_point(team)+Vector3.UP*.03,GUNNER_COLOR,.95,"")

func _midline():
	var a:=Vector3(0,0,RULES.BAG_Z-RULES.HALF_WIDTH);var b:=Vector3(0,0,RULES.BAG_Z+RULES.HALF_WIDTH)
	var dashes:=14
	for index in dashes:
		if index%2==1:continue
		game._paint(a.lerp(b,float(index)/dashes),a.lerp(b,float(index+1)/dashes),Color("fff6de"),.34)
	# Cones stand up out of any turf, so the halfway line reads from every camera.
	for z in [-RULES.HALF_WIDTH,-RULES.HALF_WIDTH*.5,RULES.HALF_WIDTH*.5,RULES.HALF_WIDTH]:
		var cone: Node3D=ART.toy_model("cone",.24,Vector3(.48,.72,.48),Color("ff8a3c"))
		cone.position=game.ground(Vector3(0,0,RULES.BAG_Z+z))+Vector3.UP*.36;add_child(cone)

func _static_box(at: Vector3,size: Vector3,basis: Basis) -> StaticBody3D:
	var body:=StaticBody3D.new();var shape:=CollisionShape3D.new();var box:=BoxShape3D.new()
	box.size=size;shape.shape=box;body.add_child(shape)
	body.transform=Transform3D(basis,at);add_child(body)
	return body

func _cover(index: int):
	var length:=float(RULES.COVERS[index][2]);var floor: Vector3=game.ground(RULES.cover_local(index))
	var body:=_static_box(floor+Vector3.UP*RULES.COVER_HEIGHT*.5,Vector3(RULES.COVER_DEPTH,RULES.COVER_HEIGHT,length),game.field.basis)
	body.name="FortCover%d"%index
	# Staggered rows of squashed sandbags; one batched mesh per cover.
	var parts: Array=[];var rows:=3;var bag_h:=RULES.COVER_HEIGHT/rows
	for row in rows:
		var count:=int(ceil(length/.62))-(row%2)
		var start:=-length*.5+.31+(.31 if row%2==1 else 0.0)
		for i in count:
			var z:=start+i*.62
			if absf(z)>length*.5-.2:continue
			var mesh:=CapsuleMesh.new();mesh.radius=.3;mesh.height=.66;mesh.radial_segments=10;mesh.rings=3
			# Capsule lies along the wall: full depth across, squashed to one bag of height.
			parts.append({"mesh":mesh,"transform":Transform3D(Basis(Vector3.RIGHT,PI/2).scaled(Vector3(RULES.COVER_DEPTH/.6,bag_h*1.12/.6,.98)),Vector3(0,-RULES.COVER_HEIGHT*.5+bag_h*(row+.5),z))})
	ART._batch(body,parts,ART.mat("fabric",SANDBAG))

func _stand(team: int):
	var size:=RULES.STAND_SIZE;var floor: Vector3=game.turret.base(team)
	var body:=_static_box(floor+Vector3.UP*size.y*.5,size,game.field.basis)
	body.name="TurretStand%d"%team
	var color: Color=game.TEAM_COLORS[team]
	var wood: Array=[ART._part(ART._box(Vector3(size.x,.16,size.z)),Vector3(0,size.y*.5-.08,0))]
	for x in [-1,1]:
		for z in [-1,1]:wood.append(ART._part(ART._box(Vector3(.2,size.y-.16,.2)),Vector3(x*(size.x*.5-.12),-.08,z*(size.z*.5-.12))))
	wood.append(ART._part(ART._box(Vector3(size.x-.3,.1,.1)),Vector3(0,-.1,size.z*.5-.12)))
	wood.append(ART._part(ART._box(Vector3(size.x-.3,.1,.1)),Vector3(0,-.1,-size.z*.5+.12)))
	ART._batch(body,wood,ART.mat("wood",Color("b98a52")))
	ART._batch(body,[ART._part(ART._box(Vector3(size.x+.04,.08,size.z+.04)),Vector3(0,size.y*.5-.2,0))],ART.mat("plastic",color))
	_gun(team)

func _gun(team: int):
	var color: Color=game.TEAM_COLORS[team]
	var root:=Node3D.new();root.name="TurretGun%d"%team;add_child(root)
	root.global_transform=Transform3D(Basis.looking_at(game.forward(team),Vector3.UP),game.turret.stand_top(team))
	var post:=CylinderMesh.new();post.top_radius=.12;post.bottom_radius=.2;post.height=game.turret.PIVOT_HEIGHT;post.radial_segments=10
	ART._batch(root,[ART._part(post,Vector3.UP*game.turret.PIVOT_HEIGHT*.5)],ART.mat("metal",Color("4b5560")))
	var yaw:=Node3D.new();yaw.position=Vector3.UP*game.turret.PIVOT_HEIGHT;root.add_child(yaw)
	var pitch:=Node3D.new();yaw.add_child(pitch)
	# Body: a boxy pitching machine with twin wheels, a barrel and a ball hopper.
	ART._batch(pitch,[ART._part(ART._box(Vector3(.62,.42,.7)),Vector3(0,0,.05))],ART.mat("plastic",color))
	var wheel:=CylinderMesh.new();wheel.top_radius=.24;wheel.bottom_radius=.24;wheel.height=.12;wheel.radial_segments=14
	ART._batch(pitch,[ART._part(wheel,Vector3(-.36,.02,-.2)),ART._part(wheel,Vector3(.36,.02,-.2))],ART.mat("rubber",Color("3a3f47")))
	var barrel:=CylinderMesh.new();barrel.top_radius=.12;barrel.bottom_radius=.15;barrel.height=1.15;barrel.radial_segments=12
	ART._batch(pitch,[ART._part(barrel,Vector3(0,.02,-.75),Vector3.ONE,Vector3(-PI/2,0,0))],ART.mat("metal",Color("d7dde2")))
	var muzzle:=TorusMesh.new();muzzle.inner_radius=.11;muzzle.outer_radius=.19;muzzle.rings=14;muzzle.ring_segments=6
	ART._batch(pitch,[ART._part(muzzle,Vector3(0,.02,-1.3),Vector3.ONE,Vector3(PI/2,0,0))],ART.mat("plastic",color))
	var hopper:=CylinderMesh.new();hopper.top_radius=.34;hopper.bottom_radius=.16;hopper.height=.42;hopper.radial_segments=10
	ART._batch(pitch,[ART._part(hopper,Vector3(0,.42,.18))],ART.mat("metal",Color("c6ced4")))
	var balls: Array=[]
	for i in 5:balls.append(ART._part(ART._sphere(.11),Vector3(cos(i*1.26)*.17,.62+(.06 if i%2==0 else 0.0),.18+sin(i*1.26)*.17)))
	ART._batch(pitch,balls,ART.mat("plastic",Color("fff6de")))
	var grips: Array=[ART._part(ART._box(Vector3(.9,.06,.06)),Vector3(0,-.05,.44)),ART._part(ART._box(Vector3(.06,.06,.2)),Vector3(-.42,-.05,.38)),ART._part(ART._box(Vector3(.06,.06,.2)),Vector3(.42,-.05,.38))]
	ART._batch(pitch,grips,ART.mat("rubber",Color("e65775")))
	# Heat glows on the barrel shroud; steam is one pooled translucent puff.
	var shroud:=CylinderMesh.new();shroud.top_radius=.15;shroud.bottom_radius=.15;shroud.height=.3;shroud.radial_segments=10
	var heat_mat:=StandardMaterial3D.new();heat_mat.albedo_color=Color("404850");heat_mat.emission_enabled=true;heat_mat.emission=Color("ff5a1e");heat_mat.emission_energy_multiplier=0.0
	var shroud_node:=MeshInstance3D.new();shroud_node.mesh=shroud;shroud_node.material_override=heat_mat;shroud_node.rotation.x=-PI/2;shroud_node.position=Vector3(0,.02,-.35);pitch.add_child(shroud_node)
	var puff:=SphereMesh.new();puff.radius=.35;puff.height=.7;puff.radial_segments=8;puff.rings=4
	var steam_mat:=StandardMaterial3D.new();steam_mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;steam_mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;steam_mat.albedo_color=Color(1,1,1,.0)
	var steam:=MeshInstance3D.new();steam.mesh=puff;steam.material_override=steam_mat;steam.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;steam.visible=false;pitch.add_child(steam)
	guns[team]={"root":root,"yaw":yaw,"pitch":pitch,"steam":steam,"steam_mat":steam_mat,"heat_mat":heat_mat}

func _station_ring(at: Vector3,color: Color,radius: float,caption: String):
	var ring:=TorusMesh.new();ring.inner_radius=radius;ring.outer_radius=radius+.1;ring.rings=28;ring.ring_segments=4
	var node:=MeshInstance3D.new();node.mesh=ring;node.position=at;node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material:=StandardMaterial3D.new();material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;material.albedo_color=color;node.material_override=material
	add_child(node)
	if caption=="":return
	var label:=Label3D.new();label.text=caption;label.billboard=BaseMaterial3D.BILLBOARD_ENABLED;label.font_size=40;label.pixel_size=.012;label.outline_size=10
	label.modulate=color.lightened(.25);label.outline_modulate=Color("1b1420");label.position=at+Vector3.UP*2.6;label.visibility_range_end=45
	add_child(label)

## Per-frame: aim each gun (local gunner's own look, others' replicated facing) and show heat.
func pose_guns(elapsed: float,dt: float):
	var turret: RefCounted=game.turret
	for team in 2:
		var gun: Dictionary=guns[team]
		if gun.is_empty():continue
		var row: Dictionary=turret.row(team)
		var target_yaw:=float(row.get("yaw",0));var target_pitch:=float(row.get("pitch",0))
		var gunner: Node3D=game.party._riders().get(str(row.get("gunner","")))
		if is_instance_valid(gunner):
			if gunner.is_multiplayer_authority() and not gunner.has_meta("bot_aim"):
				var angles: Array=turret.solve(team,game.local_aim(gunner));target_yaw=angles[0];target_pitch=angles[1]
			else:target_yaw=turret.solve(team,-gunner.global_basis.z)[0]
		var blend:=1.0-exp(-14.0*maxf(dt,0.0))
		_shown_yaw[team]=lerp_angle(float(_shown_yaw[team]),target_yaw,blend);_shown_pitch[team]=lerpf(float(_shown_pitch[team]),target_pitch,blend)
		gun.yaw.rotation.y=float(_shown_yaw[team])
		gun.pitch.rotation.x=float(_shown_pitch[team])
		var heat:=float(row.get("heat",0));var locked: bool=elapsed<float(row.get("locked_until",-99))
		gun.heat_mat.emission_energy_multiplier=heat*2.4
		gun.steam.visible=locked
		if locked:
			var t:=fposmod(elapsed*1.7,1.0)
			gun.steam.position=Vector3(0,.3+t*.9,-.3);gun.steam.scale=Vector3.ONE*(.6+t*.9)
			gun.steam_mat.albedo_color=Color(1,1,1,.55*(1.0-t))
