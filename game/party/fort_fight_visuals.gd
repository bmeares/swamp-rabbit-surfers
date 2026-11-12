extends Node3D
# Fort Fight presentation on every peer. Reads host state only (events list and
# turret rows) and never mutates rules. Comic pops/explosions go through the
# pooled comic_fx node; mortar trails, the slugger's aim arc + landing ring and
# turret ball streaks share one ImmediateMesh; turret balls are one MultiMesh.
const COMIC:=preload("res://party/comic_fx.gd")
const MORTAR:=preload("res://party/fort_mortar.gd")
const WORD_COLORS:={"BONK!":Color("ffd23c"),"POW!":Color("ff5148"),"BOP!":Color("4fd8ff"),"WHAM!":Color("ff9a3c"),"CRACK!":Color("ffe27a"),"KA-BOOM!":Color("ff6a2a"),"BOOM!":Color("ff8a3c"),"CLANG!":Color("c7d3dc"),"OVERHEAT!":Color("ff4f4f"),"FORT DOWN!":Color("ff3d5a")}
const BONK_CUES:={"BONK!":"party_comic_bonk","POW!":"party_comic_pow","BOP!":"party_comic_bop"}
const EVENT_MAX_AGE:=1.1
const RIDER_POP:=.78           # rider-hit words: ~58% of the first pass, anchored over the victim's head
const ARC_STEPS:=40
const ARC_DT:=.075
const RING_SEGMENTS:=28
var game: RefCounted
var lines:=ImmediateMesh.new()
var strokes: MeshInstance3D
var trails: Array=[[],[]]
var last_seq:=0
var last_time:=-1.0
var _surface_open:=false
var _fx: Node
var _balls: MultiMeshInstance3D
var _next_fire_sound: Array=[0.0,0.0]
var _last_overheat: Array=[0,0]
var _reduced:=false
var _floor_query:=Callable(self,"_floor_y")   # built once; no per-tick Callable

func setup(owner: RefCounted):
	game=owner
	_reduced=preload("res://player/feel_prefs.gd").reduce_motion()
	strokes=MeshInstance3D.new();strokes.mesh=lines;strokes.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material:=StandardMaterial3D.new();material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;material.vertex_color_use_as_albedo=true;strokes.material_override=material;add_child(strokes)
	last_seq=int(game.party.state.get("longball",{}).get("event_seq",0))
	_fx=COMIC.ensure(game.party)
	var multimesh:=MultiMesh.new();multimesh.transform_format=MultiMesh.TRANSFORM_3D
	var sphere:=SphereMesh.new();sphere.radius=.13;sphere.height=.26;sphere.radial_segments=8;sphere.rings=4
	multimesh.mesh=sphere;multimesh.instance_count=game.turret.POOL;multimesh.visible_instance_count=0
	_balls=MultiMeshInstance3D.new();_balls.multimesh=multimesh;_balls.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ball_mat:=StandardMaterial3D.new();ball_mat.albedo_color=Color("fff6de");ball_mat.emission_enabled=true;ball_mat.emission=Color("fff6de");ball_mat.emission_energy_multiplier=.35
	_balls.material_override=ball_mat;add_child(_balls)

func _line(a: Vector3,b: Vector3,color: Color):
	if not _surface_open:
		lines.surface_begin(Mesh.PRIMITIVE_LINES);_surface_open=true
	lines.surface_set_color(color);lines.surface_add_vertex(a);lines.surface_add_vertex(b)

func _audio(cue: String,at: Variant=null,db:=0.0):
	var audio: Node=get_node_or_null("/root/Audio")
	if audio and audio.has_method("play_event"):audio.play_event(cue,at,db)

func tick(elapsed: float):
	if not is_instance_valid(game.party):return
	var state: Dictionary=game.party.state.get("longball",{})
	var dt:=clampf(elapsed-last_time,0,.1) if last_time>=0 else 0.0
	_present_events(state,elapsed)
	_turret_sounds(elapsed)
	if is_instance_valid(game.arena):game.arena.pose_guns(elapsed,dt)
	lines.clear_surfaces();_surface_open=false
	_mortar_trails(elapsed)
	_aim_guides()
	_turret_balls()
	if _surface_open:lines.surface_end();_surface_open=false
	last_time=elapsed

# --- Comic events ----------------------------------------------------------------
func _present_events(state: Dictionary,elapsed: float):
	for event: Dictionary in state.get("events",[]):
		if int(event.get("seq",0))<=last_seq:continue
		last_seq=int(event.seq)
		if elapsed-float(event.get("time",elapsed))>EVENT_MAX_AGE:continue
		present(event)

func present(event: Dictionary):
	if not is_instance_valid(_fx):_fx=COMIC.ensure(game.party)
	if not is_instance_valid(_fx):return
	var at: Vector3=game._vec(event.at);var word:=str(event.get("word",""));var team:=int(event.get("team",0))
	var team_color: Color=game.TEAM_COLORS[clampi(team,0,1)]
	match str(event.kind):
		"bonk":
			_victim_pop(event,at,word,WORD_COLORS.get(word,Color("ffd23c")),RIDER_POP)
			_audio(BONK_CUES.get(word,"party_comic_bonk"),at);_audio("party_knockdown",at,-4)
		"smash":
			_fx.pop(at,word,WORD_COLORS.get(word,Color("ff9a3c")),1.1)
			_audio("party_comic_pow" if word=="WHAM!" else "party_comic_bop",at,-3)
		"boom":
			var radius:=float(game.party.state.get("longball",{}).get("boom_radius",MORTAR.BLOCK_RADIUS))
			var ground: Vector3=at-Vector3.UP*1.4
			_fx.explode(ground,radius,Color("ff7a2a"))
			_fx.pop(at+Vector3.UP*.4,word,WORD_COLORS.get(word,Color("ff8a3c")),1.6 if word=="KA-BOOM!" else 1.15)
			_audio("party_explosion",ground)
		"splash":_fx.pop(at,"+1",team_color,.45);_audio("party_knockdown",at,-6)
		"tag":_fx.pop(at+Vector3.UP*1.2,"DIRECT HIT +3",team_color,.6);_audio("party_knockdown",at,-4)
		"block":_fx.pop(at+Vector3.UP*.4,"+1",team_color,.55)
		"pow":
			_victim_pop(event,at,"POW!",WORD_COLORS["POW!"],RIDER_POP)
			_audio("party_comic_pow",at);_audio("party_knockdown",at,-4)
		"fort_down":
			_fx.explode(at-Vector3.UP*1.6,4.5,Color("ff3d5a"))
			_fx.pop(at+Vector3.UP*1.2,"FORT DOWN!",WORD_COLORS["FORT DOWN!"],2.3)
			_audio("party_fort_down")
		"overheat":_fx.pop(at,"OVERHEAT!",WORD_COLORS["OVERHEAT!"],.8);_audio("party_turret_overheat",at)
		"clang":_fx.pop(at+Vector3.UP*.8,"CLANG!",WORD_COLORS["CLANG!"],.6);_audio("party_bat_hit",at)
		"rebuild":_fx.pop(at,"REBUILT!",team_color,1.0)

## Rider-hit words follow the victim's capsule so they stay over the right head.
func _victim_pop(event: Dictionary,at: Vector3,word: String,color: Color,size: float):
	var victim: Node3D=game.party._riders().get(str(event.get("victim","")))
	if is_instance_valid(victim) and _fx.has_method("pop_on"):_fx.pop_on(victim,Vector3.UP*2.4,word,color,size)
	else:_fx.pop(at,word,color,size)

func _turret_sounds(elapsed: float):
	for team in 2:
		var row: Dictionary=game.turret.row(team)
		if row.is_empty():continue
		var firing: bool=str(row.get("gunner",""))!="" and elapsed<float(row.get("fire_until",-99)) and elapsed>=float(row.get("locked_until",-99))
		if firing and elapsed>=float(_next_fire_sound[team]):
			_next_fire_sound[team]=elapsed+1.0/game.turret.FIRE_RATE
			_audio("party_turret_fire",game.turret.muzzle(team,float(row.yaw),float(row.pitch)),-4)

# --- Lines -------------------------------------------------------------------------
func _mortar_trails(elapsed: float):
	for team in 2:
		var body: RigidBody3D=game.toys().body(game.bag_id(team));var phase: String=str(game._team_row(team).get("phase","ready"));var color: Color=game.TEAM_COLORS[team]
		if is_instance_valid(body) and phase=="flight":
			if elapsed!=last_time:
				trails[team].append(body.global_position)
				while trails[team].size()>10:trails[team].pop_front()
			for index in range(1,trails[team].size()):_line(trails[team][index-1],trails[team][index],color)
		else:trails[team].clear()

## Each team's first local slugger sees the dashed launch arc and a splash ring
## on the predicted landing point, so lofted shots over the wall are aimable.
func _aim_guides():
	var shown: Dictionary={}
	for rider in game.party.main.local_riders():
		if not is_instance_valid(rider):continue
		var id: String=game.party._id(rider)
		if not game.party.state.get("roster",{}).has(id):continue
		var team:=int(game.team_of(id))
		if shown.has(team) or game.role_of(id,rider)!="slugger" or str(game._team_row(team).get("phase","ready"))!="ready":continue
		shown[team]=true
		_arc(team,game.launch_velocity(team,game.local_aim(rider)))

func _arc(team: int,velocity: Vector3):
	var color: Color=game.TEAM_COLORS[team].lerp(Color.WHITE,.28)
	var at: Vector3=game.anchor(team);var gravity: float=game.gravity();var previous:=at
	# Two terrain queries per guide: the tee floor (cached anchor) and the landing point.
	var tee_floor: float=at.y-1.12
	var landing: Vector3=MORTAR.predict_landing(at,velocity,gravity,tee_floor,_floor_query)
	for index in range(1,ARC_STEPS):
		var t:=index*ARC_DT
		var next:=at+velocity*t-Vector3.UP*gravity*t*t*.5
		if next.y<lerpf(tee_floor,landing.y,clampf(t*velocity.length()/maxf(1.0,at.distance_to(landing)),0,1))+.08:break
		if index%2==1:_line(previous,next,color)
		previous=next
	var ring_color:=Color("ff9a3c")
	for index in RING_SEGMENTS:
		var a:=index*TAU/RING_SEGMENTS;var b:=(index+1)*TAU/RING_SEGMENTS
		var r: float=MORTAR.BLOCK_RADIUS
		_line(landing+Vector3(cos(a)*r,.08,sin(a)*r),landing+Vector3(cos(b)*r,.08,sin(b)*r),ring_color)
	_line(landing+Vector3(-.4,.08,0),landing+Vector3(.4,.08,0),ring_color);_line(landing+Vector3(0,.08,-.4),landing+Vector3(0,.08,.4),ring_color)

func _floor_y(at: Vector3) -> float: return game.ground(game.field.affine_inverse()*at).y

func _turret_balls():
	var multimesh: MultiMesh=_balls.multimesh;var shown:=0
	for ball: Dictionary in game.turret.balls:
		if not ball.live:continue
		multimesh.set_instance_transform(shown,Transform3D(Basis.IDENTITY,ball.at));shown+=1
		var streak: Vector3=ball.vel.normalized()*.9
		_line(ball.at-streak,ball.at,Color(1,.97,.85))
	multimesh.visible_instance_count=shown
