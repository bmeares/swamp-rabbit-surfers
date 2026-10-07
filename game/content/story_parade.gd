extends Node3D
# A bounded Main Street Christmas rehearsal; outdoor world is suspended by Lifestyle.
# b39 RHYTHM: the trick show (ui/parade_track.gd) drives the crowd: `hype` (0..1, the cheer meter) sets how hard the
# spectators sway and how loud the cheer bed is, `hype_level` (0..3) how many of them wave, trick_landed() makes the
# nearby crowd hop, and cheer_burst() fires curbside confetti and a swell of cheering. perform() plays an exaggerated
# parade pose for each trick on the rider (wheelie nose-up, hop/superman/tabletop airborne, twirl double spin, skating
# backwards) with a sparkle burst and a landing ring. The street is dressed for a December night: glowing windows with
# mullions, lit shop windows, wreaths on storefronts and lamp posts, garlands with bulbs, light-wrapped street trees,
# bunting bulbs, snow caps, and a two-deep standing crowd behind the 72 spectators whose arms, bounce, jumps and signs
# are driven by the cheer level in a vertex shader (one MultiMesh, no per-frame CPU work). Everything repeated is a
# MultiMesh with a shared material; glow comes from the camera Environment.
var life: Node
var camera: Camera3D
var audience: Array[Node3D] = []
var float_node: Node3D
var elapsed := 0.0
var cheers := AudioStreamPlayer.new()
var music := AudioStreamPlayer.new()
var excitement := 0.0
var hype := 0.0
var hype_level := 0:
	set(v):
		if v != hype_level:
			hype_level = v
			_crowd_wave()
var burst_at := -10.0
var burst_strength := 0.0
var confetti: Array[CPUParticles3D] = []
var _anims: Array = []      # AnimationPlayer or null, per audience member
var _base_y := PackedFloat32Array()
var _cheer_db := -16.0
var crowd_mat: ShaderMaterial    # the standing rows' shader (hype, level, burst uniforms)
var crowd_rows: MultiMeshInstance3D
var sparkle: CPUParticles3D
var land_ring: MeshInstance3D
var _ring_t := 9.0
var pose_kind := ""
var pose_t := 0.0
var pose_dur := 1.0
var _base_clip := ""
const CROWD_SHADER := """
shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform float hype = 0.0;
uniform float level = 0.0;
uniform float burst = 0.0;
uniform float since = 9.0;
uniform float rider_z = 0.0;
uniform float reach = 14.0;
varying vec3 col;
const vec3 SHIRTS[8] = vec3[8](vec3(.80,.16,.18), vec3(.13,.45,.30), vec3(.95,.78,.30), vec3(.20,.35,.70),
	vec3(.92,.92,.88), vec3(.55,.25,.55), vec3(.95,.50,.25), vec3(.25,.60,.75));
void vertex() {
	float part = floor(COLOR.r * 4.0 + .5);  // 0 body, 1 head, 2 left arm, 3 right arm, 4 sign
	float ph = INSTANCE_CUSTOM.b * 6.2832;
	vec3 shirt = SHIRTS[int(INSTANCE_CUSTOM.r * 7.99)];
	vec3 skin = mix(vec3(.96,.80,.66), vec3(.33,.21,.14), INSTANCE_CUSTOM.g);
	float raise = clamp(level * .9 - INSTANCE_CUSTOM.b * 2.2, 0.0, 1.0);  // more arms go up as the cheer climbs
	float wave = .5 + .5 * sin(TIME * (3.0 + 3.0 * hype) + ph * 3.0);
	if (part > 1.5 && part < 3.5) {
		float side = part < 2.5 ? -1.0 : 1.0;
		vec3 pivot = vec3(.27 * side, 1.37, 0.0);
		float a = side * raise * (2.2 + .6 * wave);
		vec3 v = VERTEX - pivot;
		VERTEX = pivot + vec3(v.x * cos(a) - v.y * sin(a), v.x * sin(a) + v.y * cos(a), v.z);
	}
	if (part > 3.5) {  // hand-held signs pop up at ROARING
		float show = clamp((level - 2.4) * 2.0, 0.0, 1.0) * INSTANCE_CUSTOM.a;
		VERTEX = vec3(0.0, 1.6, 0.0) + (VERTEX - vec3(0.0, 1.6, 0.0)) * show;
		VERTEX.y += sin(TIME * 4.0 + ph) * .1 * show;
	}
	float bounce = max(0.0, sin(TIME * 6.5 + ph * 4.0)) * (.04 + .14 * hype) * step(.5, level);
	float d = abs((MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).z - rider_z);
	float jump = max(0.0, sin(since * 9.0 - d * .18 - ph * .3)) * .4 * burst * clamp(1.0 - since / 1.4, 0.0, 1.0) * step(d, reach);
	VERTEX.y += bounce + jump;
	col = part < .5 ? shirt : part < 1.5 ? skin : part < 3.5 ? shirt * .85 : (INSTANCE_CUSTOM.r > .5 ? vec3(.95,.93,.85) : vec3(.85,.15,.2));
}
void fragment() { ALBEDO = col; ROUGHNESS = .9; }
"""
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
			life.box(Vector3(side*6.4,1.63,z),Vector3(.22,.07,12),Color("f4f7fa"))  # snow along the barrier top
		var extras: Array = life.main.content.data.npcs.npcs.filter(func(n): return not n.get("story", false))  # no doubles of story people
		for i in 36:
			var n: Dictionary = extras[(i*7+side+100)%extras.size()]
			var body: Node3D=life.main.content.npc_body(n)
			if body.has_meta("lod1"):
				var low: Node3D=body.get_meta("lod1");body.free();body=low
			for mesh in body.find_children("*","MeshInstance3D",true,false):
				mesh.visibility_range_begin=0;mesh.visibility_range_end=0
			body.position=Vector3(side*(7.2+(i%2)*1.3),.2,23-i*3.4)
			body.rotation.y=side*PI/2
			add_child(body);audience.append(body)
			var ap: AnimationPlayer=body.get_meta("anim") if body.has_meta("anim") else null
			_anims.append(ap);_base_y.append(body.position.y)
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
	_build_dressing()
	_build_crowd_rows()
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
	# soft bloom on the lit windows, bulbs and shop fronts (mobile-renderer glow; one full-screen pass)
	environment.glow_enabled=true;environment.glow_intensity=.7;environment.glow_bloom=0.0;environment.glow_hdr_threshold=.82
	environment.glow_blend_mode=Environment.GLOW_BLEND_MODE_SOFTLIGHT
	camera.environment=environment;camera.make_current()
	_build_sparkle()
	cheers.stream=load("res://assets/v2/audio/crowd_stadium.ogg");cheers.stream.loop=true;cheers.bus="SFX" if AudioServer.get_bus_index("SFX")>=0 else "Master";cheers.volume_db=-14;add_child(cheers);cheers.play()
	_build_confetti()
	# b39: the Christmas parade track (brass, glockenspiel, sleigh bells; b37 AUDIO) now that the show has no timing grid
	var song := "res://assets/v3/audio/music/holiday_parade.ogg"
	music.stream=load(song if ResourceLoader.exists(song) else "res://assets/v3/audio/missions/parade_roll.ogg");music.stream.loop=true;music.bus="Music";music.volume_db=-8;add_child(music);music.play()
func _process(dt):
	if is_queued_for_deletion() or life.concert_return.is_empty(): return
	elapsed+=dt
	var p=life.main.me()
	if not p:return
	var z:=20.0-minf(110,elapsed*1.7)
	p.global_position=global_position+Vector3(-2,.22,z)
	p.rotation.y=0
	p._animate(dt)
	_pose_tick(p, dt)
	float_node.position=Vector3(1,0,z-8)
	var portrait: bool = get_viewport().get_visible_rect().size.y > get_viewport().get_visible_rect().size.x
	camera.global_position=global_position+(Vector3(0,5.2,z+13) if portrait else Vector3(5,4.2,z+8))
	camera.look_at(p.global_position+Vector3(1 if portrait else 0,1,-4))
	excitement=maxf(0,excitement-dt)
	var since := elapsed-burst_at
	var swell := burst_strength*clampf(1.0-since/2.5,0.0,1.0)
	var want := lerpf(-18.0,-7.0,hype)+6.0*swell+(2.0 if excitement>0 else 0.0)
	_cheer_db = lerpf(_cheer_db,want,minf(1.0,dt*4.0))
	cheers.volume_db=_cheer_db
	var sway := .02+.06*hype
	var pz: float = p.global_position.z-global_position.z
	for i in audience.size():
		var b:=audience[i]
		b.rotation.z=sin(elapsed*(2.0+2.0*hype)+i)*sway
		# hops ripple outward from the rider after a trick (and along the whole street on a cheer burst)
		var lift := 0.0
		if since<1.4:
			var d:=absf(b.position.z-pz)
			if d<14.0+40.0*burst_strength:
				lift=maxf(0.0,sin(since*9.0-d*.18))*(.22+.18*burst_strength)*(1.0-since/1.4)
		if hype_level>=2: lift=maxf(lift,maxf(0.0,sin(elapsed*7.0+i*1.7))*.06*(hype_level-1))
		b.position.y=_base_y[i]+lift
	if crowd_mat:
		crowd_mat.set_shader_parameter("hype",hype);crowd_mat.set_shader_parameter("level",float(hype_level))
		crowd_mat.set_shader_parameter("since",since);crowd_mat.set_shader_parameter("burst",maxf(burst_strength,.5) if since<1.4 else 0.0)
		crowd_mat.set_shader_parameter("rider_z",p.global_position.z);crowd_mat.set_shader_parameter("reach",14.0+40.0*burst_strength)
	if _ring_t<.45:
		_ring_t+=dt
		var k:=_ring_t/.45
		land_ring.scale=Vector3.ONE*(.4+2.6*k);land_ring.transparency=k;land_ring.visible=k<1.0
	for c in confetti: c.position.z=pz-7.0  # ahead of the rider: the side camera sits ~8 m behind, so no quad fills the lens

# ---- the rider's parade tricks ----------------------------------------------------------------------------------------
func perform(kind: String, dur: float):
	var p=life.main.me()
	if not p or not p.visual: return
	p.stop_trick()
	if pose_kind=="": _base_clip=p.hold_clip
	pose_kind=kind;pose_t=0.0;pose_dur=maxf(.3,dur)
	var clip: String = {"superman":"fly","twirl":"wave","tabletop":"jump","hop":"jump"}.get(kind,"")
	if clip!="" and p.rider_anim and p.rider_anim.has_animation(clip): p.hold_clip=clip
	else: p.hold_clip=_base_clip
	_spark(p)

func _pose_tick(p, dt: float):
	if pose_kind=="" or not p.visual: return
	pose_t+=dt
	var t:=clampf(pose_t/pose_dur,0.0,1.0)
	var e:=sin(t*PI)
	var hold:=smoothstep(0.0,.18,t)*(1.0-smoothstep(.82,1.0,t))
	var b:=Basis.IDENTITY
	var pivot:=Vector3.ZERO
	var y:=0.0
	match pose_kind:
		"wheelie": b=Basis(Vector3.RIGHT,.85*hold);pivot=Vector3(0,0,.55);y=.05*hold
		"hop": y=1.25*e;b=Basis(Vector3.RIGHT,.28*sin(t*TAU))
		"superman": y=1.4*e;b=Basis(Vector3.RIGHT,-.5*hold);pivot=Vector3(0,.4,.3)
		"tabletop": y=1.2*e;b=Basis(Vector3.FORWARD,1.05*e);pivot=Vector3(0,.5,0)
		"twirl": y=.35*e;b=Basis(Vector3.UP,TAU*2.0*smoothstep(0.0,1.0,t))
		"backwards": b=Basis(Vector3.UP,PI*hold)*Basis(Vector3.RIGHT,-.12*hold)
	p.visual.transform=Transform3D(b,pivot-b*pivot+Vector3(0,y,0))
	if t>=1.0:
		p.visual.transform=Transform3D.IDENTITY
		p.hold_clip=_base_clip
		pose_kind=""
		_spark(p)
		land_ring.global_position=p.global_position+Vector3(0,.05,0);_ring_t=0.0

func _spark(p):
	sparkle.global_position=p.global_position+Vector3(0,1.0,0)
	sparkle.restart()

func _exit_tree():
	var p=life.main.me() if life and life.main else null
	if p and p.visual and pose_kind!="": p.visual.transform=Transform3D.IDENTITY

func trick_landed(big: bool):
	excitement=2.0
	if big: cheer_burst(1)
	elif elapsed-burst_at>1.4: burst_at=elapsed;burst_strength=0.0

func cheer_burst(level: int):
	burst_at=elapsed
	burst_strength=clampf(.4+.2*level,0.0,1.0)
	for c in confetti: c.restart()

func _crowd_wave():  # more of the curb waves as the hype climbs: every 5th, 4th, 3rd, then every other spectator
	var every: int = [5,4,3,2][clampi(hype_level,0,3)]
	for i in _anims.size():
		var ap: AnimationPlayer=_anims[i]
		if ap==null or not ap.has_animation("wave"):continue
		if i%every==0:
			if not ap.is_playing():ap.play("wave");ap.seek(fmod(i*.37,1.0),true)
		elif ap.is_playing():ap.pause()

func _build_sparkle():
	sparkle=CPUParticles3D.new()
	sparkle.amount=40;sparkle.lifetime=.7;sparkle.one_shot=true;sparkle.explosiveness=1.0;sparkle.emitting=false
	var q:=QuadMesh.new();q.size=Vector2(.16,.16)
	var m:=StandardMaterial3D.new();m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;m.vertex_color_use_as_albedo=true
	m.billboard_mode=BaseMaterial3D.BILLBOARD_PARTICLES;m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;m.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
	var dot:=GradientTexture2D.new();dot.width=32;dot.height=32;dot.fill=GradientTexture2D.FILL_RADIAL
	dot.fill_from=Vector2(.5,.5);dot.fill_to=Vector2(1.0,.5)
	var dg:=Gradient.new();dg.colors=PackedColorArray([Color(1,1,1,1),Color(1,1,1,0)]);dot.gradient=dg
	m.albedo_texture=dot  # soft round glints, not squares
	q.material=m;sparkle.mesh=q
	sparkle.emission_shape=CPUParticles3D.EMISSION_SHAPE_SPHERE;sparkle.emission_sphere_radius=.5
	sparkle.direction=Vector3.UP;sparkle.spread=180;sparkle.initial_velocity_min=2.0;sparkle.initial_velocity_max=4.5
	sparkle.gravity=Vector3(0,-3,0);sparkle.damping_min=3;sparkle.damping_max=5
	sparkle.scale_amount_min=.6;sparkle.scale_amount_max=1.4
	var g:=Gradient.new();g.colors=PackedColorArray([Color(1,.95,.7,1),Color(1,.75,.3,0)]);sparkle.color_ramp=g
	add_child(sparkle)
	land_ring=MeshInstance3D.new()
	var tor:=TorusMesh.new();tor.inner_radius=.45;tor.outer_radius=.5;tor.rings=24;tor.ring_segments=4
	var rm:=StandardMaterial3D.new();rm.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;rm.albedo_color=Color(1,.95,.72)
	rm.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;rm.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
	tor.material=rm;land_ring.mesh=tor;land_ring.visible=false;add_child(land_ring)

static func _mm(parent: Node, mesh: Mesh, xf: Array, colors: Array = []) -> MultiMeshInstance3D:
	var mi:=MultiMeshInstance3D.new()
	var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_colors=not colors.is_empty()
	mm.mesh=mesh;mm.instance_count=xf.size()
	for i in xf.size():
		mm.set_instance_transform(i,xf[i])
		if not colors.is_empty(): mm.set_instance_color(i,colors[i])
	mi.multimesh=mm;parent.add_child(mi)
	return mi

static func _unlit(vertex_colors := true, c := Color.WHITE) -> StandardMaterial3D:
	var m:=StandardMaterial3D.new();m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo=vertex_colors;m.albedo_color=c
	return m

# The December dressing: all repeated pieces are MultiMeshes sharing one material each.
func _build_dressing():
	var bulb:=SphereMesh.new();bulb.radial_segments=8;bulb.rings=4;bulb.radius=.11;bulb.height=.22;bulb.material=_unlit()
	var big_bulb:=SphereMesh.new();big_bulb.radial_segments=8;big_bulb.rings=4;big_bulb.radius=.24;big_bulb.height=.48;big_bulb.material=_unlit(false,Color(1,.9,.62))
	var lamps:=[];var bxf:=[];var bcol:=[]
	var wreath:=TorusMesh.new();wreath.inner_radius=.2;wreath.outer_radius=.4;wreath.rings=12;wreath.ring_segments=6
	var wm:=StandardMaterial3D.new();wm.albedo_color=Color("1f5a35");wm.roughness=.9;wreath.material=wm
	var bow:=BoxMesh.new();bow.size=Vector3(.06,.16,.22);bow.material=_unlit(false,Color("d8283a"))
	var wxf:=[];var bowxf:=[]
	var garland:=BoxMesh.new();garland.size=Vector3(.22,.22,1.0);var gm:=StandardMaterial3D.new();gm.albedo_color=Color("24603a");gm.roughness=.95;garland.material=gm
	var gxf:=[]
	var mull:=BoxMesh.new();mull.size=Vector3(.05,1.0,1.0);var mm_mat:=StandardMaterial3D.new();mm_mat.albedo_color=Color("2a2320");mull.material=mm_mat
	var mxf:=[]
	var shop:=BoxMesh.new();shop.size=Vector3(.04,2.3,7.6);shop.material=_unlit()
	var sxf:=[];var scol:=[]
	var cone:=CylinderMesh.new();cone.top_radius=0.0;cone.bottom_radius=.95;cone.height=3.4;cone.radial_segments=8;cone.rings=1
	var cm:=StandardMaterial3D.new();cm.albedo_color=Color("1d4a33");cm.roughness=.95;cone.material=cm
	var txf:=[]
	var palette:=[Color(1,.38,.36),Color(.42,.95,.62),Color(1,.86,.5),Color(.5,.78,1),Color(1,.95,.85)]
	for side in [-1,1]:
		for i in 10:
			var z:=25.0-i*13
			var face:=Basis(Vector3.FORWARD,PI*.5)  # torus ring turned to face the street
			lamps.append(Transform3D(Basis(),Vector3(side*8.1,4,z)))
			wxf.append(Transform3D(face,Vector3(side*8.1,3.05,z)))  # lamp-post wreath
			bowxf.append(Transform3D(Basis(),Vector3(side*8.1,2.7,z)))
			wxf.append(Transform3D(face,Vector3(side*11.75,3.85,z)))           # storefront wreath over the shop window
			bowxf.append(Transform3D(Basis(),Vector3(side*11.68,3.5,z)))
			for g in 10:  # garland along the awning edge, with bulbs
				var gz:=z-4.5+g
				gxf.append(Transform3D(Basis(Vector3.RIGHT,.25*sin(g*1.3)),Vector3(side*11.4,3.38-.06*sin(g*PI/9.0*9.0),gz)))
				bxf.append(Transform3D(Basis(),Vector3(side*11.28,3.28,gz+.5)));bcol.append(palette[(g+i)%palette.size()])
			# lit display window: warm interior glow behind the glass
			sxf.append(Transform3D(Basis(),Vector3(side*11.8,1.7,z)));scol.append(Color(1,.84,.55) if (i+side)%3 else Color(1,.72,.62))
			# a light-wrapped street tree between storefront pairs
			var tz:=z-6.5
			txf.append(Transform3D(Basis(),Vector3(side*10.9,1.9,tz)))
			for k in 18:
				var a:=k*2.4;var h:=.35+k*.16;var r:=.92*(1.0-(h-.2)/3.4)+.05
				bxf.append(Transform3D(Basis(),Vector3(side*10.9+cos(a)*r,.2+h,tz+sin(a)*r)));bcol.append(Color(1,.92,.7) if k%3 else palette[k%palette.size()])
	# window mullions (a cross on every upper window)
	for side in [-1,1]:
		for block in 10:
			for floor_height in [4.7,6.7]:
				for offset in [-4,-1.4,1.4,4]:
					var at:=Vector3(side*11.79,floor_height,25-block*13+offset)
					mxf.append(Transform3D(Basis().scaled(Vector3(1,1.5,.06)),at))
					mxf.append(Transform3D(Basis().scaled(Vector3(1,.06,1.35)),at))
	# bunting strings across the street every 15 m, with bigger bulbs
	var line:=BoxMesh.new();line.size=Vector3(20,.03,.03);var lm:=StandardMaterial3D.new();lm.albedo_color=Color("1a1a1a");line.material=lm
	var lxf:=[]
	for zi in 8:
		var z:=18.0-zi*15.0
		lxf.append(Transform3D(Basis(),Vector3(0,7.95,z)))  # high over the street: the side camera rides at ~4.2 m
		for x in range(-10,11):
			bxf.append(Transform3D(Basis().scaled(Vector3.ONE*1.2),Vector3(x,7.85-(1.0-absf(x)/10.0)*.35,z)));bcol.append(palette[posmod(x+zi,3)])
	_mm(self,big_bulb,lamps)
	_mm(self,bulb,bxf,bcol)
	_mm(self,wreath,wxf)
	_mm(self,bow,bowxf)
	_mm(self,garland,gxf)
	_mm(self,mull,mxf)
	_mm(self,shop,sxf,scol)
	_mm(self,cone,txf)
	_mm(self,line,lxf)

# Two standing rows behind the spectators on both curbs: one MultiMesh, colours and motion in CROWD_SHADER.
func _build_crowd_rows():
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var parts:=[]
	var body:=CapsuleMesh.new();body.radius=.21;body.height=1.15;body.radial_segments=8;body.rings=2
	parts.append([body,Transform3D(Basis(),Vector3(0,.78,0)),0.0])
	var head:=SphereMesh.new();head.radius=.14;head.height=.28;head.radial_segments=8;head.rings=4
	parts.append([head,Transform3D(Basis(),Vector3(0,1.56,0)),.25])
	for side in [-1,1]:
		var arm:=BoxMesh.new();arm.size=Vector3(.09,.56,.1)
		parts.append([arm,Transform3D(Basis(),Vector3(.27*side,1.1,0)),.5 if side<0 else .75])
	var board:=BoxMesh.new();board.size=Vector3(.62,.42,.05)
	parts.append([board,Transform3D(Basis(),Vector3(0,2.05,0)),1.0])
	var stick:=BoxMesh.new();stick.size=Vector3(.03,.6,.03)
	parts.append([stick,Transform3D(Basis(),Vector3(0,1.7,0)),1.0])
	for part in parts:
		var arr: Array=part[0].get_mesh_arrays()
		var verts: PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array=arr[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array=arr[Mesh.ARRAY_INDEX]
		var xf: Transform3D=part[1]
		var tag:=Color(float(part[2]),0,0)
		for j in idx:
			st.set_color(tag);st.set_normal(xf.basis*norms[j]);st.add_vertex(xf*verts[j])
	var mesh:=st.commit()
	crowd_mat=ShaderMaterial.new()
	var sh:=Shader.new();sh.code=CROWD_SHADER;crowd_mat.shader=sh
	mesh.surface_set_material(0,crowd_mat)
	var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_custom_data=true;mm.mesh=mesh
	var rng:=RandomNumberGenerator.new();rng.seed=1225
	var xfs:=[];var data:=[]
	for side in [-1,1]:
		for row in 2:
			var z:=24.0
			while z>-96.0:
				if row==1 and absf(fposmod(z-18.5+6.5,13.0)-6.5)<1.1:  # leave room for the street trees
					z-=1.2;continue
				var x: float = side*(9.5+row*1.05+rng.randf_range(-.15,.15))
				var sc:=rng.randf_range(.88,1.08)
				xfs.append(Transform3D(Basis(Vector3.UP,side*PI*.5+rng.randf_range(-.3,.3)).scaled(Vector3.ONE*sc),Vector3(x,.2,z)))
				data.append(Color(rng.randf(),rng.randf(),rng.randf(),1.0 if rng.randf()<.18 else 0.0))
				z-=rng.randf_range(.95,1.35)
	mm.instance_count=xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i,xfs[i]);mm.set_instance_custom_data(i,data[i])
	crowd_rows=MultiMeshInstance3D.new();crowd_rows.multimesh=mm;add_child(crowd_rows)

func _build_confetti():
	var grad:=Gradient.new()
	grad.offsets=PackedFloat32Array([0.0,.2,.4,.6,.8,1.0])
	grad.colors=PackedColorArray([Color("ff5a5f"),Color("ffd166"),Color("5fd39a"),Color("7cc8ff"),Color("f59ad6"),Color("fff4dc")])
	var mesh:=QuadMesh.new();mesh.size=Vector2(.22,.14)
	var mat:=StandardMaterial3D.new();mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;mat.vertex_color_use_as_albedo=true
	mat.billboard_mode=BaseMaterial3D.BILLBOARD_PARTICLES;mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mesh.material=mat
	for side in [-1,1]:
		var c:=CPUParticles3D.new()
		c.amount=150;c.lifetime=3.0;c.one_shot=true;c.explosiveness=.85;c.emitting=false
		c.mesh=mesh;c.position=Vector3(side*6.8,1.4,0)
		c.emission_shape=CPUParticles3D.EMISSION_SHAPE_BOX;c.emission_box_extents=Vector3(.4,.2,5)
		c.direction=Vector3(-side*.55,1,-.25);c.spread=24;c.initial_velocity_min=5.0;c.initial_velocity_max=8.0
		c.gravity=Vector3(0,-4.5,0);c.damping_min=1.5;c.damping_max=2.5
		c.angle_min=0;c.angle_max=360;c.angular_velocity_min=-360;c.angular_velocity_max=360
		c.color_initial_ramp=grad
		add_child(c);confetti.append(c)
