extends Node3D
# b40 EVENTS: Mary's Christmas trick parade on the REAL Main St (it ran on a bounded set at y = 5000 until 2.18). The rider
# rolls north with Santa's float along the last stretch of the real Poinsettia Christmas Parade route, from Court Square
# (McBee Ave) past Washington and Coffee St to the finish at North St, in the evening. The outdoor world stays up (lifestyle
# hides it for scenes; build() brings World back), Main St is closed for the run (Events.hold_closure: no cars, parked cars,
# buses or trolley), the spectators and a two-to-three-deep standing crowd line the real sidewalks behind the real kerb
# (clear of lamp posts and street trees), wreaths hang on the real lamp posts, bunting with bulbs crosses the street and the
# street trees are wrapped in lights. The rider is carried along the route (physics off), so nothing can block them or let
# them fall out of it; the route position follows the trick show's own clock (ui/parade_track.gd DURATION), so the finish
# line is reached as the show ends. The hour is set to evening for the run and put back afterwards.
# b39 RHYTHM (unchanged): `hype` (0..1, the cheer meter) sets how hard the spectators sway and how loud the cheer bed is,
# `hype_level` (0..3) how many of them wave, trick_landed() makes the nearby crowd hop, cheer_burst() fires curbside
# confetti and a swell of cheering, perform() plays the exaggerated pose for each trick.
const EVENTS_PATH := ["McBee Avenue", "North Street"]   # the run: Court Square to the finish at North St
const CLOSE_PATH := ["Broad Street", "Beattie Place"]    # the closure, a block beyond both ends
const EVENING := {"winter": 18.6, "fall": 19.4, "spring": 20.2, "summer": 20.8}
const TRACK := preload("res://ui/parade_track.gd")
const PARADE_AUDIO := "res://assets/audio/parade/%s.ogg"   # b40: tools/audio/b40_parade_audio.py
var sting := AudioStreamPlayer.new()
var _sting_at := -10.0
var life: Node
var camera: Camera3D
var audience: Array[Node3D] = []
var float_node: Node3D
var stage: Node3D                 # top-level holder: everything placed in world coordinates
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
var _aud_s := PackedFloat32Array()   # each spectator's distance along the route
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
var route := PackedVector2Array()
var route_len := 0.0
var route_s := 0.0                # the rider's distance along the route
var _hour_back := -1.0
var _ev: Node
var _w: Node
var _lamps: Array = []            # Main St lamp transforms along the route
var _trees: Array = []            # street trees along the route (Vector2)
const CROWD_SHADER := """
shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform float hype = 0.0;
uniform float level = 0.0;
uniform float burst = 0.0;
uniform float since = 9.0;
uniform vec2 rider_xz = vec2(0.0);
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
	vec4 o = MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	float d = distance(o.xz, rider_xz);
	float jump = max(0.0, sin(since * 9.0 - d * .18 - ph * .3)) * .4 * burst * clamp(1.0 - since / 1.4, 0.0, 1.0) * step(d, reach);
	VERTEX.y += bounce + jump;
	col = part < .5 ? shirt : part < 1.5 ? skin : part < 3.5 ? shirt * .85 : (INSTANCE_CUSTOM.r > .5 ? vec3(.95,.93,.85) : vec3(.85,.15,.2));
}
void fragment() { ALBEDO = col; ROUGHNESS = .9; }
"""

# --- the route -------------------------------------------------------------------------------------------------------
func _ground(q: Vector2) -> Vector3:
	var m: Node = life.main if life else null
	if m and m.has_method("ground") and m.has_node("World"): return m.ground(q)
	return Vector3(q.x, 0.0, q.y)

func _at(s: float) -> Array:  # [xz, unit direction] along the route
	return _ev.path_at(route, clampf(s, 0.0, route_len))

func _heading(d: Vector2) -> float:  # -Z looks along d
	return atan2(-d.x, -d.y)

func _hw(q: Vector2) -> float:
	return _ev.kerb_hw(q) if _ev and _ev.has_method("kerb_hw") else 8.5

func _route_points():
	_ev = get_node_or_null("/root/Events")
	if _ev and _ev.has_method("main_st_path"):
		route = _ev.main_st_path(EVENTS_PATH)
	if route.size() < 2:  # no road graph (stand-alone): a straight 340 m street north from Court Square
		route = PackedVector2Array([Vector2(149, -462), Vector2(270, -780)])
	route_len = 0.0
	for i in route.size() - 1: route_len += route[i].distance_to(route[i + 1])

# Where lifestyle puts the rider right after build(): this node's position + (-2, .22, 20). Keep that on the route start.
func start_transform() -> Transform3D:
	var a := _at(0.0)
	var q: Vector2 = a[0] + a[1].orthogonal() * 1.8
	return Transform3D(Basis(Vector3.UP, _heading(a[1])), _ground(q) + Vector3.UP * 0.02)

func build():
	_route_points()
	var m: Node = life.main
	_w = m.get_node_or_null("World")
	# The outdoor world stays: lifestyle hid it for the scene, bring it back (it restores the rest on exit).
	if _w and life.concert_hidden.has(_w):
		_w.visible = life.concert_hidden[_w][0]
		_w.process_mode = life.concert_hidden[_w][1]
		life.concert_hidden.erase(_w)
	if _ev and _ev.has_method("hold_closure"):
		_ev.hold_closure("story_parade", _ev.main_st_path(CLOSE_PATH))
	if m.env:
		_hour_back = m.env.hour
		m.env.set_hour(EVENING.get(m.env.season, 19.4))
	position = start_transform().origin - Vector3(-2, .22, 20)
	stage = Node3D.new()
	stage.name = "ParadeStreet"
	stage.top_level = true
	add_child(stage)
	_collect_street()
	_build_audience()
	_build_dressing()
	_build_crowd_rows()
	float_node = Node3D.new()
	float_node.top_level = true
	add_child(float_node)
	var old_room = life.room
	life.room = float_node
	life.box(Vector3(0,.5,0),Vector3(3,1,5),Color("b33436"))
	life.box(Vector3(0,1.1,0),Vector3(3.2,.3,5.2),Color("e2bd60"))
	for x in [-1.45,1.45]:
		for z in [-1.6,1.6]:life.box(Vector3(x,.3,z),Vector3(.4,.6,.7),Color("252e36"))
	var santa: Node3D=m.content.npc_body({"id":"parade_santa","body_type":"average","sex":"male","age_band":"senior","hair":"long","outfit_style":"business","outfit_colour":"#E53137","skin_colour":"#F7D9C4","hair_colour":"#FFFFFF"})
	if santa.has_meta("lod1"): santa.get_meta("lod1").free()
	santa.position=Vector3(0,1.25,0);santa.rotation.y=PI;float_node.add_child(santa)
	var santa_anim: AnimationPlayer = santa.get_meta("anim") if santa.has_meta("anim") else null
	if santa_anim and santa_anim.has_animation("wave"): santa_anim.play("wave")
	var hat:=MeshInstance3D.new();hat.mesh=CylinderMesh.new();hat.mesh.top_radius=0;hat.mesh.bottom_radius=.2;hat.mesh.height=.55
	hat.position=Vector3(0,1.95,0);hat.material_override=StandardMaterial3D.new();hat.material_override.albedo_color=Color("df253b");santa.add_child(hat)
	var pom:=MeshInstance3D.new();pom.mesh=SphereMesh.new();pom.mesh.radius=.08;pom.mesh.height=.16;pom.position=Vector3(0,2.25,0)
	pom.material_override=StandardMaterial3D.new();pom.material_override.albedo_color=Color.WHITE;santa.add_child(pom)
	var beard:=MeshInstance3D.new();beard.mesh=SphereMesh.new();beard.mesh.radius=.14;beard.mesh.height=.35;beard.position=Vector3(0,1.46,-.15);beard.material_override=pom.material_override;santa.add_child(beard)
	var sign:=Label3D.new();sign.text="BIKE WALK GREENVILLE\nSafe streets for everyone · Santa’s parade";sign.position=Vector3(0,1,2.7);sign.font_size=40;sign.pixel_size=.005;float_node.add_child(sign)
	life.room=old_room
	if m.env and m.env.season == "winter":  # snow only when it is winter in the world
		var snow:=CPUParticles3D.new();snow.amount=160;snow.lifetime=7;snow.preprocess=7;snow.local_coords=false
		snow.emission_shape=CPUParticles3D.EMISSION_SHAPE_BOX;snow.emission_box_extents=Vector3(14,1,22);snow.position=Vector3(0,9,-10)
		snow.direction=Vector3(.15,-1,.12);snow.spread=12;snow.initial_velocity_min=.7;snow.initial_velocity_max=1.3;snow.gravity=Vector3(0,-.15,0)
		snow.mesh=QuadMesh.new();snow.mesh.size=Vector2(.09,.09)
		var snow_mat:=StandardMaterial3D.new();snow_mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;snow_mat.albedo_color=Color.WHITE;snow_mat.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED;snow.mesh.material=snow_mat
		float_node.add_child(snow)
	camera=Camera3D.new();camera.fov=60;camera.top_level=true;add_child(camera)
	var pc: Camera3D = m.me().cam if m.me() and "cam" in m.me() and m.me().cam else null
	if pc:
		camera.far = pc.far; camera.near = pc.near; camera.attributes = pc.attributes; camera.cull_mask = pc.cull_mask
	camera.make_current()
	_build_sparkle()
	# b40: a Christmas street crowd (claps, kids' woo!s, sleigh bells, a distant drumline), not the ballpark bed with its organ
	cheers.stream=load(PARADE_AUDIO % "parade_street_cheer" if ResourceLoader.exists(PARADE_AUDIO % "parade_street_cheer") else "res://assets/v2/audio/parade_crowd_cheer.ogg");cheers.stream.loop=true
	cheers.bus="SFX" if AudioServer.get_bus_index("SFX")>=0 else "Master";cheers.volume_db=-14;add_child(cheers);cheers.play()
	sting.bus=cheers.bus;sting.volume_db=-12;add_child(sting)
	_build_confetti()
	# b39: the Christmas parade track (brass, glockenspiel, sleigh bells; b37 AUDIO) now that the show has no timing grid
	var song := "res://assets/v3/audio/music/holiday_parade.ogg"
	music.stream=load(song if ResourceLoader.exists(song) else "res://assets/v3/audio/missions/parade_roll.ogg");music.stream.loop=true;music.bus="Music";music.volume_db=-8;add_child(music);music.play()
	_place_rider(0.0)

# Lamp posts and street trees along the route (from the built world), for the wreaths, the light wraps and crowd gaps.
func _collect_street():
	var near := func(q: Vector2, pad: float) -> bool:
		return _ev.dist_to_path(route, q) < _hw(q) + pad if _ev else false
	if _w and "props" in _w:
		for xf: Transform3D in _w.props.get("lamp_post_main_st", []):
			var q := Vector2(xf.origin.x, xf.origin.z)
			if near.call(q, 3.0): _lamps.append(xf)
	if _w and "tree_spots" in _w:
		for q in _w.tree_spots:
			if near.call(q, 2.5) and _ev.dist_to_path(route, q) > 3.0: _trees.append(q)

func _clear_of_street_things(q: Vector2, r: float) -> bool:
	for xf: Transform3D in _lamps:
		if Vector2(xf.origin.x, xf.origin.z).distance_to(q) < r: return false
	for t in _trees:
		if t.distance_to(q) < r + .35: return false
	return true

func _build_audience():
	var extras: Array = life.main.content.data.npcs.npcs.filter(func(n): return not n.get("story", false))  # no doubles of story people
	for i in 72:
		var side := -1.0 if i % 2 == 0 else 1.0
		var s := (float(i / 2) + .5) * (route_len + 30.0) / 36.0 - 10.0
		var a := _at(s)
		var across: Vector2 = a[1].orthogonal() * side
		var q: Vector2 = a[0] + across * (_hw(a[0]) + .7)
		for k in 6:  # step along the curb until clear of a lamp post or a tree
			if _clear_of_street_things(q, .7): break
			q += a[1] * .9
		var n: Dictionary = extras[(i*7+int(side)+100)%extras.size()]
		var body: Node3D=life.main.content.npc_body(n)
		if body.has_meta("lod1"):
			var low: Node3D=body.get_meta("lod1");body.free();body=low
		for mesh in body.find_children("*","MeshInstance3D",true,false):
			mesh.visibility_range_begin=0;mesh.visibility_range_end=0
		body.position=_ground(q)+Vector3.UP*.02
		body.rotation.y=_heading(-across)
		stage.add_child(body);audience.append(body)
		var ap: AnimationPlayer=body.get_meta("anim") if body.has_meta("anim") else null
		_anims.append(ap);_base_y.append(body.position.y);_aud_s.append(s)
		if ap:
			if i%5==0 and ap.has_animation("wave"):ap.play("wave")
			else: ap.pause()

func _place_rider(dt: float):
	var p=life.main.me()
	if not p: return
	var a := _at(route_s)
	var dir: Vector2 = a[1]
	var left: Vector2 = dir.orthogonal()  # Vector2.orthogonal() is the left-hand side in xz
	var q: Vector2 = a[0] + left * 1.8
	p.global_position=_ground(q)+Vector3.UP*.02
	p.rotation.y=_heading(dir)
	if dt > 0.0: p._animate(dt)
	# Santa's float rolls 9 m ahead, on the other half of the street
	var f := _at(route_s + 9.0)
	var fq: Vector2 = f[0] - left * 1.4
	float_node.global_transform = Transform3D(Basis(Vector3.UP, _heading(f[1])), _ground(fq))  # the float runs along its -Z
	var portrait: bool = get_viewport().get_visible_rect().size.y > get_viewport().get_visible_rect().size.x
	var fwd := Vector3(dir.x, 0, dir.y)
	var right := Vector3(-left.x, 0, -left.y)
	# behind and above, over the middle of the street (a side camera on the real street ran into curb trees and signal arms)
	var eye: Vector3 = p.global_position + (fwd * -13.0 + Vector3.UP * 5.2 if portrait else right * 2.4 + fwd * -9.0 + Vector3.UP * 4.4)
	camera.global_position = eye
	camera.look_at(p.global_position + Vector3.UP + fwd * 6.0 + right * 1.2)

func _process(dt):
	if is_queued_for_deletion() or life.concert_return.is_empty(): return
	elapsed+=dt
	var p=life.main.me()
	if not p:return
	var track_t: float = life.panel.elapsed if is_instance_valid(life.panel) and "elapsed" in life.panel else elapsed
	route_s = clampf(track_t / TRACK.DURATION, 0.0, 1.0) * route_len
	_place_rider(dt)
	_pose_tick(p, dt)
	excitement=maxf(0,excitement-dt)
	var since := elapsed-burst_at
	var swell := burst_strength*clampf(1.0-since/2.5,0.0,1.0)
	var want := lerpf(-18.0,-7.0,hype)+6.0*swell+(2.0 if excitement>0 else 0.0)
	_cheer_db = lerpf(_cheer_db,want,minf(1.0,dt*4.0))
	cheers.volume_db=_cheer_db
	var sway := .02+.06*hype
	for i in audience.size():
		var b:=audience[i]
		b.rotation.z=sin(elapsed*(2.0+2.0*hype)+i)*sway
		# hops ripple outward from the rider after a trick (and along the whole street on a cheer burst)
		var lift := 0.0
		if since<1.4:
			var d:=absf(_aud_s[i]-route_s)
			if d<14.0+40.0*burst_strength:
				lift=maxf(0.0,sin(since*9.0-d*.18))*(.22+.18*burst_strength)*(1.0-since/1.4)
		if hype_level>=2: lift=maxf(lift,maxf(0.0,sin(elapsed*7.0+i*1.7))*.06*(hype_level-1))
		b.position.y=_base_y[i]+lift
	if crowd_mat:
		crowd_mat.set_shader_parameter("hype",hype);crowd_mat.set_shader_parameter("level",float(hype_level))
		crowd_mat.set_shader_parameter("since",since);crowd_mat.set_shader_parameter("burst",maxf(burst_strength,.5) if since<1.4 else 0.0)
		crowd_mat.set_shader_parameter("rider_xz",Vector2(p.global_position.x,p.global_position.z));crowd_mat.set_shader_parameter("reach",14.0+40.0*burst_strength)
	if _ring_t<.45:
		_ring_t+=dt
		var k:=_ring_t/.45
		land_ring.scale=Vector3.ONE*(.4+2.6*k);land_ring.transparency=k;land_ring.visible=k<1.0
	# curbside confetti 7 m ahead of the rider: the side camera sits ~8 m behind, so no quad fills the lens
	var c7 := _at(route_s + 7.0)
	for j in confetti.size():
		var side := -1.0 if j == 0 else 1.0
		var cq: Vector2 = c7[0] - c7[1].orthogonal() * side * (_hw(c7[0]) - .4)  # side -1 = left kerb, firing right (local +X)
		confetti[j].global_transform = Transform3D(Basis(Vector3.UP, _heading(c7[1])), _ground(cq) + Vector3.UP * 1.4)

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
	if _ev and is_instance_valid(_ev) and _ev.has_method("release_closure"): _ev.release_closure("story_parade")
	if _hour_back >= 0.0 and life and life.main and life.main.env:
		life.main.env.set_hour(_hour_back)
		_hour_back = -1.0

func _sting(id: String, db: float):  # a light sleigh-bell / brass sting, never more than one every 1.5 s
	if elapsed - _sting_at < 1.5 or not ResourceLoader.exists(PARADE_AUDIO % id): return
	_sting_at = elapsed
	sting.stream = load(PARADE_AUDIO % id)
	sting.volume_db = db
	sting.play()

func trick_landed(big: bool):
	excitement=2.0
	if big: _sting("parade_sting_bells", -13.0)
	if big: cheer_burst(1)
	elif elapsed-burst_at>1.4: burst_at=elapsed;burst_strength=0.0

func cheer_burst(level: int):
	burst_at=elapsed
	burst_strength=clampf(.4+.2*level,0.0,1.0)
	_sting_at = -10.0
	_sting("parade_sting_brass", -12.0)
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

# The December dressing on the real street: all repeated pieces are MultiMeshes sharing one material each.
func _build_dressing():
	var bulb:=SphereMesh.new();bulb.radial_segments=8;bulb.rings=4;bulb.radius=.11;bulb.height=.22;bulb.material=_unlit()
	var wreath:=TorusMesh.new();wreath.inner_radius=.2;wreath.outer_radius=.4;wreath.rings=12;wreath.ring_segments=6
	var wm:=StandardMaterial3D.new();wm.albedo_color=Color("1f5a35");wm.roughness=.9;wreath.material=wm
	var bow:=BoxMesh.new();bow.size=Vector3(.06,.16,.22);bow.material=_unlit(false,Color("d8283a"))
	var bxf:=[];var bcol:=[];var wxf:=[];var bowxf:=[]
	var palette:=[Color(1,.38,.36),Color(.42,.95,.62),Color(1,.86,.5),Color(.5,.78,1),Color(1,.95,.85)]
	# wreaths with bows on the real Main St lamp posts, turned to face the street
	for xf: Transform3D in _lamps:
		var q := Vector2(xf.origin.x, xf.origin.z)
		var c: Vector2 = Geometry2D.get_closest_point_to_segment(q, route[0], route[route.size() - 1])
		for i in route.size() - 1:
			var ci := Geometry2D.get_closest_point_to_segment(q, route[i], route[i + 1])
			if ci.distance_to(q) < c.distance_to(q): c = ci
		var to_st: Vector2 = (c - q).normalized()
		var at: Vector3 = xf.origin + Vector3(to_st.x, 0, to_st.y) * .2 + Vector3.UP * 3.05
		var face := Basis(Vector3.UP, _heading(to_st)) * Basis(Vector3.RIGHT, PI * .5)
		wxf.append(Transform3D(face, at))
		bowxf.append(Transform3D(Basis(Vector3.UP, _heading(to_st)), at + Vector3.DOWN * .35 + Vector3(to_st.x, 0, to_st.y) * .05))
	# light-wrapped street trees: a spiral of bulbs round the trunk and the lower crown
	for t in _trees:
		var g := _ground(t)
		for k in 22:
			var a:=k*2.4;var h:=.4+k*.17;var r:=.38+.5*clampf((h-1.6)/2.0,0.0,1.0)
			bxf.append(Transform3D(Basis(),g+Vector3(cos(a)*r,h,sin(a)*r)));bcol.append(Color(1,.92,.7) if k%3 else palette[k%palette.size()])
	# bunting strings with bulbs across the street every 30 m, high over the street (the side camera rides at ~4.2 m)
	var line:=BoxMesh.new();line.size=Vector3(1,.03,.03);var lm:=StandardMaterial3D.new();lm.albedo_color=Color("1a1a1a");line.material=lm
	var lxf:=[]
	var zi := 0
	var s := 6.0
	while s < route_len + 20.0:
		var a := _at(s)
		var hw := _hw(a[0])
		var across: Vector2 = a[1].orthogonal()
		var base := _ground(a[0]).y + 7.9
		var span := hw * 2.0
		lxf.append(Transform3D(Basis(Vector3.UP, _heading(a[1])) * Basis.from_scale(Vector3(span, 1, 1)), Vector3(a[0].x, base, a[0].y)))
		var n := int(span)
		for x in n + 1:
			var t := float(x) / n * 2.0 - 1.0
			var qq: Vector2 = a[0] + across * t * hw
			bxf.append(Transform3D(Basis().scaled(Vector3.ONE*1.2),Vector3(qq.x, base - .1 - (1.0-absf(t))*.35, qq.y)));bcol.append(palette[posmod(x+zi,3)])
		zi += 1
		s += 30.0
	_mm(stage,bulb,bxf,bcol)
	_mm(stage,wreath,wxf)
	_mm(stage,bow,bowxf)
	_mm(stage,line,lxf)

# Standing rows behind the spectators on both curbs, on the real sidewalk: one MultiMesh, colours and motion in CROWD_SHADER.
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
	var rows := 3 if not OS.has_feature("mobile") and preload("res://world/env.gd").load_quality() in ["High", "Ultra"] else 2  # ~1800 / ~1200 figures
	for side in [-1.0,1.0]:
		for row in rows:
			var s := -14.0
			while s < route_len + 18.0:
				var a := _at(s)
				var across: Vector2 = a[1].orthogonal() * side
				var q: Vector2 = a[0] + across * (_hw(a[0]) + 1.55 + row * 1.0 + rng.randf_range(-.15,.15))
				if s < -.1 or s > route_len + .1:  # past the ends: carry on straight
					q += a[1] * (s - clampf(s, 0.0, route_len))
				if _clear_of_street_things(q, .55):
					var sc:=rng.randf_range(.88,1.08)
					xfs.append(Transform3D(Basis(Vector3.UP,_heading(-across)+rng.randf_range(-.3,.3)).scaled(Vector3.ONE*sc),_ground(q)+Vector3.UP*.02))
					data.append(Color(rng.randf(),rng.randf(),rng.randf(),1.0 if rng.randf()<.18 else 0.0))
				s += rng.randf_range(.95,1.35)
	mm.instance_count=xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i,xfs[i]);mm.set_instance_custom_data(i,data[i])
	crowd_rows=MultiMeshInstance3D.new();crowd_rows.multimesh=mm;crowd_rows.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;stage.add_child(crowd_rows)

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
		c.mesh=mesh;c.top_level=true;c.local_coords=false
		c.emission_shape=CPUParticles3D.EMISSION_SHAPE_BOX;c.emission_box_extents=Vector3(.4,.2,5)
		c.direction=Vector3(-side*.55,1,-.25);c.spread=24;c.initial_velocity_min=5.0;c.initial_velocity_max=8.0
		c.gravity=Vector3(0,-4.5,0);c.damping_min=1.5;c.damping_max=2.5
		c.angle_min=0;c.angle_max=360;c.angular_velocity_min=-360;c.angular_velocity_max=360
		c.color_initial_ramp=grad
		add_child(c);confetti.append(c)
