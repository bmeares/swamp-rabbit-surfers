extends Node3D
## One party game. A game is one script in games/play/ that extends this and fills in the parts below.
## The show (show.gd) builds it behind the curtain, lets it run and reads the points at the end.
##
##   build()                 make the place, call `guests([...])` for the starting spots, set `cam`
##   start()                 GO! has been called
##   tick(dt)                the rules, 60 times a second, only while the clock runs. Host only in an online party.
##   steer(s, a, dt)         what the stick and buttons of one guest do (default: walk and hop with A)
##   think(s, a, dt)         a CPU's decision: s.put(direction on the stick, ["a"], ...). Never read positions of the future.
##   frame(dt)               looks only, every picture, also before the start and after the end
##   points()                {seat id: number}; for a team game the team's number for each of its members
##   focus()                 where the shared camera has to look (default: everybody still in)
##   save_state()/load_state(d)   everything a friend online needs to see besides the guests (plain values, small)
const KIT := preload("res://games/kit.gd")
const AVATAR := preload("res://games/avatar.gd")
const SEAT := preload("res://games/seat.gd")
const PLAYER := preload("res://player/player.gd")

var host: Node                     # show.gd
var seats: Array = []             # seat.gd, in order
var av := {}                      # seat id -> avatar.gd
var cam: Camera3D
var fx: Node3D
var hud: CanvasLayer
var teams := false                # two teams: seat.team 0 blue, 1 gold; avatars then wear the team's color
var split := false                # each person gets an own picture: fill view(seat, camera, dt)
var clock := 90.0                 # s left; counts down while playing. INF = no clock
var time := 0.0                   # s played
var playing := false
var ended := false
var score := {}                   # seat id -> number (single players)
var team_score := [0, 0]
var remote := false               # this machine only shows what the host plays
var rng := RandomNumberGenerator.new()

func build(): pass
func start(): pass
func tick(_dt: float): pass
func frame(_dt: float): pass
func think(_s, _a, _dt: float): pass
func view(_s, _c: Camera3D, _dt: float): pass
func save_state() -> Dictionary: return {}
func load_state(_d: Dictionary): pass

func steer(s, a, dt: float):
	if s.hit("a"): a.jump()
	if s.let("a"): a.cut_jump()
	a.walk(world_dir(s.move), dt)

func points() -> Dictionary:
	var out := {}
	for s in seats: out[s.id] = team_score[s.team] if teams else score.get(s.id, 0)
	return out

func focus() -> Array:
	var out := []
	for a in av.values(): if not a.out: out.append(a.global_position)
	return out

## Stick -> world: up on the stick is away from the camera.
func world_dir(m: Vector2) -> Vector3: return Basis(Vector3.UP, deg_to_rad(cam.yaw if cam else 0.0)) * Vector3(m.x, 0, m.y)
## World -> stick, for think().
func stick_to(from: Vector3, to: Vector3) -> Vector2:
	var d := Basis(Vector3.UP, -deg_to_rad(cam.yaw if cam else 0.0)) * (to - from)
	return Vector2(d.x, d.z).limit_length(1.0)

## Put everybody on their spots, looking at `at`. Too few spots are used again, a little aside.
func guests(spots: Array, at := Vector3.ZERO):
	for i in seats.size():
		var s = seats[i]
		var a := AVATAR.new()
		add_child(a)
		a.setup(s, self)
		var p: Vector3 = spots[i % spots.size()] + Vector3(.9, 0, .5) * (i / spots.size())
		a.place(p, atan2(-(at.x - p.x), -(at.z - p.z)))
		av[s.id] = a
		if not score.has(s.id): score[s.id] = 0

func give(s, n: int, at = null):   # points, with a small +n over the head
	score[s.id] = maxi(0, score.get(s.id, 0) + n)
	if at == null: at = av[s.id].global_position + Vector3.UP * 2.4
	pop("%+d" % n, at, KIT.GOLD if n > 0 else KIT.RUST, 60)

func team_point(team: int, n := 1): team_score[team] += n
func finish(): ended = true            # over before the clock says so
func others(s) -> Array: return seats.filter(func(q): return q != s and not av[q.id].out)
func rivals(s) -> Array: return seats.filter(func(q): return q != s and not av[q.id].out and (not teams or q.team != s.team))
func nearest(at: Vector3, list: Array) -> RefCounted:   # the seat whose guest stands closest
	var best = null
	for s in list: if best == null or av[s.id].global_position.distance_squared_to(at) < av[best.id].global_position.distance_squared_to(at): best = s
	return best

## People who came to watch. Cheap ones; call cheer_crowd() when something great happens.
var _crowd := []
var _crowd_t := 0.0
func crowd(spots: Array, at := Vector3.ZERO, sit := false):
	for i in spots.size():
		var r: Node3D = PLAYER.wardrobe_rider(preload("res://games/crew.gd").chance(4000 + i * 37), true, false)
		r.position = spots[i]
		r.rotation.y = atan2(-(at.x - spots[i].x), -(at.z - spots[i].z))
		add_child(r)
		for m: MeshInstance3D in r.find_children("*", "MeshInstance3D", true, false): m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var an: AnimationPlayer = r.find_children("*", "AnimationPlayer", true, false)[0]
		for c in ["idle", "sit", "wave"]: if an.has_animation(c): an.get_animation(c).loop_mode = Animation.LOOP_LINEAR
		an.play("sit" if sit else "idle")
		an.seek(randf() * 2)
		_crowd.append([an, r, "sit" if sit else "idle", r.position.y])
func cheer_crowd(secs := 2.5):
	_crowd_t = secs
	for c in _crowd: c[0].play("wave", .2)
func _crowd_frame(dt: float):
	if _crowd_t <= 0: return
	_crowd_t -= dt
	for i in _crowd.size():
		_crowd[i][1].position.y = _crowd[i][3] + absf(sin(_crowd_t * 7 + i * 1.7)) * .28 * minf(1, _crowd_t)
		if _crowd_t <= 0: _crowd[i][0].play(_crowd[i][2], .3)

# ---- things everybody sees and hears; the show also sends them to friends online
func sound(id: String, at = null, db := 0.0, pitch := 1.0): host.cue(["sound", id, at, db, pitch])
func pop(text: String, at: Vector3, c := KIT.GOLD, px := 72): host.cue(["pop", text, at, c, px])
func burst(at: Vector3, c: Color, n := 14, speed := 6.0): host.cue(["burst", at, c, n, speed])
func puff(at: Vector3, n := 6): host.cue(["puff", at, n])
func splash(at: Vector3, n := 18): host.cue(["splash", at, n])
func confetti(at: Vector3, n := 60, wide := 4.0): host.cue(["confetti", at, n, wide])
func shake(k := .25): host.cue(["shake", k])
func banner(text: String, c := KIT.GOLD, secs := 1.2): host.cue(["banner", text, c, secs])   # big, in the middle. Rarely!

# ---- light. One sun with shadow, sky colors, a little fog in the distance.
func light(sky := Color("9fd3ea"), sun := Color("fff0d2"), sun_angle := Vector3(-52, -35, 0), sun_power := 1.1, ambient := .62, horizon := Color("e9f1dc")) -> Environment:
	var l := DirectionalLight3D.new()
	l.rotation_degrees = sun_angle
	l.light_color = sun
	l.light_energy = sun_power
	l.shadow_enabled = true
	l.shadow_blur = 1.6
	l.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	l.directional_shadow_max_distance = 60
	l.shadow_opacity = .85
	add_child(l)
	var e := Environment.new()
	var m := ProceduralSkyMaterial.new()
	m.sky_top_color = sky
	m.sky_horizon_color = horizon
	m.ground_horizon_color = horizon
	m.ground_bottom_color = horizon.darkened(.2)
	m.sun_angle_max = 0
	e.background_mode = Environment.BG_SKY
	e.sky = Sky.new()
	e.sky.sky_material = m
	e.sky.radiance_size = Sky.RADIANCE_SIZE_32
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = sky.lerp(Color.WHITE, .55)
	e.ambient_light_energy = ambient
	e.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.tonemap_white = 1.9
	e.adjustment_enabled = true
	e.adjustment_saturation = 1.02
	var w := WorldEnvironment.new()
	w.environment = e
	add_child(w)
	return e
