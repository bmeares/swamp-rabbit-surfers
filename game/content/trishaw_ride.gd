extends Node3D
# Once around Unity Park in a trishaw, for somebody who does not ride by herself any more. Miss Lottie waits beside the trail
# near the Adaptive Sports Center, next to the trishaw she has borrowed. Whoever offers her a ride sits in its saddle, whatever
# she came on, and has her own wheels back afterwards. Gold arrows lead along the lawn, over Auro Bridge toward Honor Tower and
# back over Spinks Bridge; on the way Miss Lottie has something to say, and at home a thank-you. A rough ride costs nothing, it
# only changes her words. The server knows whose guest she is (there is one of her) and tells everybody, so that every screen
# shows her on that seat. The ending is the one of all outings (interact/outing_end.gd).
const PLAYER = preload("res://player/player.gd")
const CONTENT = preload("res://content/content.gd")
const VOICE = preload("res://events/christmas/voice.gd")
const ARROW = preload("res://world/market/course_arrow.res")
const NAME := "Miss Lottie"
const LOOK := {"id": "miss_lottie", "sex": "female", "age_band": "senior", "body_type": "average", "face": "round", "hair": "curls",
	"outfit_style": "cardigan", "outfit_colour": "#B4493F", "hair_colour": "#E6E1D8", "skin_colour": "#EDC3A2"}
const OFFER := "F to give Miss Lottie a ride"
# The corners of the trail around the park (data/world.json), and what she says so many metres from home.
const WAY: PackedVector2Array = [Vector2(-1222, -860), Vector2(-1210.8, -848.3), Vector2(-1188.2, -827.5), Vector2(-1152.2, -798.8),
	Vector2(-1141.9, -789.5), Vector2(-1108.1, -754.7), Vector2(-1093.5, -741.2), Vector2(-1067.4, -719.5), Vector2(-1053.9, -709.3),
	Vector2(-1040, -699.4), Vector2(-996.2, -670.2), Vector2(-1002, -664.2), Vector2(-1009.5, -658.6), Vector2(-1046.3, -638.8),
	Vector2(-1048.5, -642.4), Vector2(-1053.1, -648.6), Vector2(-1058.1, -654.5), Vector2(-1073.2, -668.7), Vector2(-1102, -696.3),
	Vector2(-1117.2, -708.7), Vector2(-1134.6, -720.4), Vector2(-1142.1, -726.2), Vector2(-1155.9, -738.9), Vector2(-1166.7, -751.1),
	Vector2(-1174.5, -762.7), Vector2(-1177.7, -768.8), Vector2(-1152.2, -798.8), Vector2(-1188.2, -827.5), Vector2(-1210.8, -848.3),
	Vector2(-1222, -860)]
const SAYS := [[48.0, "You may ring the bell, you know. It is my favorite part."],
	[175.0, "My whole family fits on this lawn. We have tried."],
	[316.0, "My husband proposed on a bridge. Not this one. He was so nervous we crossed it twice."],
	[362.0, "The view from up there is very fine. I prefer the one from this seat."],
	[448.0, "When I was nine I rode to the river before breakfast. My mother never said a word."],
	[546.0, "Slow over the bridge, please. I like to say hello to the river."]]
const RINGS := "There it is. Now it is a proper ride."
const RABBIT := "There is that rabbit. I told them it was real."
const HELLO := ["Oh, good. I brought peppermints.", "I hoped it would be you."]
const ASTRAY := "I have never been this way. Go on."
const NEARLY := "That is my spot, over there. You can let it roll."
const SMOOTH := "Smooth as butter."
const BOUNCY := "A bit bouncy. Just how I like it."
const BYE := "A little rest, then. I am in no hurry."
const PAY := 300
const ERRAND := "q_trishaw_tour"
const REACH := 4.6            # m from her or the trishaw
const CLOSE := 9.0            # m: at a stop
const BESIDE := 2.7           # m from the middle of the trail to where she stands
const CLIMB := .9             # s onto the seat, and down again
const PACE := 1.1             # m/s, back to her place
const HOME := 16.0            # m: from here she walks it
const ALONE := 60.0           # m: with nobody around she is back at her place
const OFF_WAY := 70.0         # m from the line
const APART := 7.5            # m between two arrows
const START := Vector2(-.8, 4.0)     # m: on the right of the trail, and so far along it (a roof stands right behind her place)
const VIEW := Vector3(.95, .55, 25.0)   # over the shoulder (rad, standing and riding) and down (degrees), so that she is in the picture
const ROUGH := 6              # so many jolts are a bouncy ride
const HARD_ACCEL := 4.0       # m/s^2
const HARD_TURN := 120.0      # deg/s

var main: Node
var host := 0                 # whose guest she is (peer id), 0: she waits
var next := 0                 # what she says next on my own ride; SAYS.size(): home
var riding := false           # she is my guest
var stops: PackedVector2Array = []   # where she says it
var length := 0.0             # m, all the way round
var lady: Node3D              # herself
var cart: Node3D              # the trishaw beside her
var _course := Curve2D.new()
var _lines: Array[MultiMeshInstance3D] = []
var _place := Transform3D.IDENTITY   # hers beside the trail
var _parked := Transform3D.IDENTITY  # and that of the trishaw
var _start := Transform3D.IDENTITY   # from here we go
var _stands := Transform3D.IDENTITY  # where she is on her feet now
var _seat := 0.0              # 0 on her feet .. 1 on the seat
var _aboard := false
var _rests := false           # we stopped somewhere on the way, she and the trishaw wait there
var _last_seat := Transform3D.IDENTITY
var _mouth: Node3D            # her words stand over this
var _voice: CanvasLayer
var _before := ""             # what I came on
var _lent := false
var _jolts := 0
var _sample := {}
var _told := {}               # what she says once a ride
var _rides := 0
var _rest := 0.0              # s before she can be asked again: her thank-you comes first
var _look := 0.0
var _waved := -1.0

func _ready():
	name = "TrishawRide"
	for q in WAY: _course.add_point(q)
	length = _course.get_baked_length()
	for word in SAYS: stops.append(_course.sample_baked(word[0]))
	stops.append(WAY[0])
	var audio := get_node_or_null("/root/Audio")
	if audio: audio.bell_rung.connect(func(who: Node): if riding and who == main.me(): _once(RINGS))

static func _flat(v: Vector3) -> Vector2: return Vector2(v.x, v.z)

# --- she and her trishaw (once the world stands) -----------------------------------------------------------------------------------
func arrive():
	if is_instance_valid(lady): return
	var way := WAY[0].direction_to(WAY[1])
	var side := way.orthogonal()      # toward the building
	_place = _on_ground(WAY[0] + side * BESIDE - way * .4, -side)
	_parked = _on_ground(WAY[0] + side * (BESIDE - .35) + way * 2.1, way)
	_start = _on_ground(WAY[0] + side * START.x + way * START.y, way)
	_stands = _place
	cart = load(PLAYER.VEHICLE % "trishaw").instantiate()
	cart.name = "LottiesTrishaw"
	cart.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cart.transform = _parked
	add_child(cart)
	for m: GeometryInstance3D in cart.find_children("*", "GeometryInstance3D", true, false): m.visibility_range_end = 120.0
	lady = Node3D.new()
	lady.name = "MissLottie"
	lady.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var body: Node3D = CONTENT.npc_body(LOOK)
	lady.add_child(body)
	if body.has_meta("lod1"): lady.add_child(body.get_meta("lod1"))
	lady.transform = _place
	add_child(lady)
	_mouth = Node3D.new()
	lady.add_child(_mouth)
	_voice = VOICE.new()
	_voice.speaker = NAME
	_voice.who = _mouth
	_voice.christmas = get_node("/root/Events").christmas
	add_child(_voice)

func _on_ground(q: Vector2, facing: Vector2) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, atan2(-facing.x, -facing.y)), main.ground(q))

func _pose(clip: String):
	if main.content: main.content._clip(lady, clip)

# --- the offer (main.gd's prompt line and its Use button) ---------------------------------------------------------------------------
func offers(p: Node3D) -> bool:
	if host != 0 or _rest > 0.0 or not is_instance_valid(lady) or p.parked or p.mode in ["plane", "car", "jetpack"] or p.speed > 6.0: return false
	if minf(p.global_position.distance_to(lady.global_position), p.global_position.distance_to(cart.global_position)) > REACH: return false
	var content: Node = main.content
	if content == null or not content.is_free_exploration() or _engaged(multiplayer.get_unique_id()): return false
	return main.free_play() or (content.quest_completed("q_mike_pizza") and not content.first_hour.visit.due())

# In the middle of something else? A time trial that has begun by itself (interact/unity_trial.gd) is no reason to say no.
func _engaged(id: int) -> bool:
	if main._optional_trial() or not main.trial.has(id): return main.busy(id)
	var run: Dictionary = main.trial[id]
	main.trial.erase(id)
	var other: bool = main.busy(id)
	main.trial[id] = run
	return other

func use(p: Node3D) -> bool:
	if not offers(p): return false
	ask.rpc_id(1)
	return true

# Mine for now, although I do not own one (main._apply_play).
func lends(p: Node3D) -> bool: return _lent and p == main.me()

# --- who has her (server) -----------------------------------------------------------------------------------------------------------
@rpc("any_peer", "call_local", "reliable")
func ask():
	var id := multiplayer.get_remote_sender_id()
	var p: Node3D = main.players.get_node_or_null(str(id))
	var her := _flat(lady.global_position) if is_instance_valid(lady) else WAY[0]
	if host != 0 or p == null or not main.econ.has(id) or _flat(p.global_position).distance_to(her) >= 40.0: return
	main.trial.erase(id)
	takes.rpc(id)

@rpc("any_peer", "call_local", "reliable")
func brings(home: bool):
	if multiplayer.get_remote_sender_id() != host: return
	if home: main._award(host, PAY, "")
	takes.rpc(0)

@rpc("authority", "call_local", "reliable")
func takes(id: int):
	host = id
	if id == multiplayer.get_unique_id(): _set_off()
	elif riding: _give_back(main.me())

# Somewhere else now, or into another adventure (main.gd): she gets down here.
func part():
	if not riding: return
	_give_back(main.me())
	brings.rpc_id(1, false)

# --- my own ride ----------------------------------------------------------------------------------------------------------------------
func _set_off():
	var p: Node3D = main.me()
	if p == null or not is_instance_valid(lady): return
	riding = true
	_before = str(p.mode)
	_lent = "trishaw" not in p.allowed
	if _lent: p.allowed.append("trishaw")
	if _before != "trishaw" and not p.select_vehicle("trishaw"): p.mode = "trishaw"
	var from := _start if not _rests else Transform3D(Basis(Vector3.UP, cart.global_rotation.y), cart.global_position)
	p.global_transform = from.translated(Vector3.UP * .05)
	p.reset_physics_interpolation()
	p.velocity = Vector3.ZERO
	p.speed = 0.0
	p.carrying = lady          # the seat is taken (player/carry.gd)
	_sample = {}
	if not _rests:
		next = 0
		_jolts = 0
		_told = {}
		_voice.say(HELLO[mini(_rides, 1)], true)
		_rides += 1
	_rests = false
	var audio := get_node_or_null("/root/Audio")
	if audio: audio.play_event("bicycle_bell", cart.global_position, -2.0)
	_lay_arrows()

# Her own wheels again.
func _give_back(p: Node3D):
	riding = false
	var mine := _lent
	_lent = false
	for line in _lines: line.visible = false
	if p == null: return
	if p.carrying == lady: p.carrying = null
	if p.mode == "trishaw" and _before != "trishaw" and not p.select_vehicle(_before): p.mode = _before if _before in p.allowed else "walk"
	if mine: p.allowed.erase("trishaw")

func _ride(p: Node3D, dt: float):
	if p.mode != "trishaw":        # she got off somewhere: Miss Lottie takes it kindly
		_voice.say(BYE, true)
		p.move_and_collide(p.global_basis.x * -1.2)
		part()
		return
	_feel(p, dt)
	if main.lifestyle and main.lifestyle.guide and main.lifestyle.guide.get("lore_notes"): main.lifestyle.guide.lore_notes.wait()   # her words first
	if p.get("cam") and p._look_idle > 1.0:      # her own look round goes first
		p.cam_yaw = lerp_angle(p.cam_yaw, lerpf(VIEW.x, VIEW.y, clampf(absf(p.speed) / 5.0, 0.0, 1.0)), clampf(dt * 2.5, 0.0, 1.0))
		p.cam_pitch = lerpf(p.cam_pitch, deg_to_rad(VIEW.z), clampf(dt * 2.5, 0.0, 1.0))
	var here := _flat(p.global_position)
	for i in range(next, SAYS.size()):      # whoever cuts a corner goes on from there
		if here.distance_to(stops[i]) > CLOSE: continue
		_voice.say(SAYS[i][1])
		next = i + 1
		_show_arrows()
		return
	if next > 1 and here.distance_to(WAY[0]) < 26.0:
		_once(NEARLY, true)      # now, whatever else she wanted to say
		if here.distance_to(WAY[0]) < 12.0 and absf(p.speed) < 3.2: _thanks()
	elif here.distance_to(_course.get_closest_point(here)) > OFF_WAY: _once(ASTRAY)
	elif next > 0 and _voice.quiet() and _rabbit_runs(): _once(RABBIT)

func _rabbit_runs() -> bool:
	var sec := main.get_node_or_null("ExploreSecrets")
	return sec != null and sec.first.phase in ["lead", "sit"]

func _once(words: String, at_once := false):
	if _told.has(words): return
	_told[words] = true
	_voice.say(words, at_once)

func _thanks():
	var words := SMOOTH if _jolts < ROUGH else BOUNCY
	_rest = 4.0
	brings.rpc_id(1, true)
	var c: Node = main.content      # Shannon's errand is this very ride
	if c and c.st().get("quests", {}).has(ERRAND) and c.step(ERRAND).get("mode", "") == "trishaw": c.advance(ERRAND)
	var ex: Node = get_node("/root/Interact").get("explore")
	if ex and ex.minigames: ex.minigames.adventure("trishaw_ride", "+%d Rabbit Bucks" % PAY, ask_again, "F to take her around again", words)

func ask_again():
	if host == 0: ask.rpc_id(1)

# Ten times a second: a sudden stop or a sharp corner is a jolt for whoever sits in front.
func _feel(p: Node3D, dt: float):
	_sample.t = float(_sample.get("t", 0.0)) + dt
	if _sample.t < .1: return
	var speed := Vector2(p.velocity.x, p.velocity.z).length()
	if _sample.has("speed"):
		var turn: float = rad_to_deg(absf(wrapf(p.rotation.y - _sample.yaw, -PI, PI))) / _sample.t
		if absf(speed - _sample.speed) / _sample.t > HARD_ACCEL or turn > HARD_TURN: _jolts += 1
	_sample = {"t": 0.0, "speed": speed, "yaw": p.rotation.y}

# --- every frame ------------------------------------------------------------------------------------------------------------------------
func _process(dt: float):
	_rest -= dt
	if host != 0 and multiplayer.is_server() and main.players.get_node_or_null(str(host)) == null: takes.rpc(0)
	if not is_instance_valid(lady): return
	var driver: Node3D = main.players.get_node_or_null(str(host)) if host else null
	if riding and driver: _ride(driver, dt)
	if driver and (host == 0 or driver.mode != "trishaw" or driver.get("visual") == null): driver = null
	cart.visible = driver == null
	if driver:
		_aboard = true
		_last_seat = driver.visual.global_transform * Transform3D(Basis(), PLAYER.trishaw_seat() + Vector3.DOWN * .5452)
		cart.global_transform = driver.visual.global_transform
	elif _aboard:              # she gets down beside it, and near home it goes back to its place
		_aboard = false
		if _seat > .5: _stands = _on_ground(_flat(_last_seat * Vector3(1.15, 0, .3)), _flat(-_last_seat.basis.z))
		_rests = not _near_home()
		if not _rests: cart.transform = _parked
	if driver == null and _seat <= 0.0:
		_at_ease(dt)
		return
	_seat = move_toward(_seat, 1.0 if driver else 0.0, dt / maxf(CLIMB, _stands.origin.distance_to(_last_seat.origin) / 3.0))
	var u := smoothstep(0.0, 1.0, _seat)
	var at := _stands.interpolate_with(_last_seat, u)
	at.origin.y += sin(u * PI) * .30
	lady.global_transform = at
	_mouth.position.y = lerpf(-.36, -.86, u)
	_pose("sit" if _seat > .45 else "walk")

func _at_home() -> bool: return _stands.origin.distance_squared_to(_place.origin) < .01
func _near_home() -> bool: return _stands.origin.distance_to(_place.origin) < HOME

# On her feet: back to her place when it is not far, and anywhere else she waits until somebody goes on with her, or until
# nobody is left to see how she gets home.
func _at_ease(dt: float):
	if not _at_home() and _near_home():
		var to := _flat(_place.origin - _stands.origin)
		var step := minf(PACE * dt, to.length())
		_stands = _place if to.length() < .05 else _on_ground(_flat(_stands.origin) + to.normalized() * step, to)
		lady.transform = Transform3D(lady.basis.orthonormalized().slerp(_stands.basis, 1.0 - exp(-6.0 * dt)), _stands.origin)
		_pose("walk" if not _at_home() else "idle")
		return
	_look -= dt
	if _look > 0.0: return
	_look = .25
	var p: Node3D = main.me()
	if p == null: return
	var to := p.global_position - lady.global_position
	if to.length() > ALONE and not _at_home():
		_stands = _place
		cart.transform = _parked
		_rests = false
	# She turns to whoever comes along, and waves once.
	var near := to.length() < 14.0
	_waved = -1.0 if to.length() > 40.0 else _waved + .25 if _waved >= 0.0 else 0.0 if near else -1.0
	var face := Basis(Vector3.UP, atan2(-to.x, -to.z)) if near else _stands.basis
	lady.transform = Transform3D(lady.basis.orthonormalized().slerp(face, .35), _stands.origin)
	_pose("wave" if _waved >= 0.0 and _waved < 2.2 else "idle")

# --- the gold line ----------------------------------------------------------------------------------------------------------------------
# In pieces from word to word: the one she is on and the next. They are laid a few at a time, while she climbs in.
func _lay_arrows():
	if not _lines.is_empty():
		_show_arrows()
		return
	var from := 0.0
	for i in SAYS.size() + 1:
		var to: float = SAYS[i][0] if i < SAYS.size() else length
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = ARROW
		batch.instance_count = maxi(1, roundi((to - from) / APART))
		batch.visible_instance_count = 0
		var line := MultiMeshInstance3D.new()
		line.multimesh = batch
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		line.visible = false
		add_child(line)
		_lines.append(line)
		var box := AABB(main.ground(_course.sample_baked(from)), Vector3.ZERO)
		for k in batch.instance_count:
			var s := from + (k + .5) * (to - from) / batch.instance_count
			var at: Vector3 = main.ground(_course.sample_baked(s), true)
			var ahead: Vector3 = main.ground(_course.sample_baked(s + .7), true)
			batch.set_instance_transform(k, Transform3D(Basis.looking_at(at.direction_to(ahead)).scaled(Vector3.ONE * 1.46), at + Vector3.UP * .143))
			box = box.expand(at)
			if k % 5 == 4: await get_tree().process_frame
		batch.visible_instance_count = -1
		line.custom_aabb = box.grow(2.0)
		_show_arrows()
		from = to

func _show_arrows():
	for i in _lines.size(): _lines[i].visible = riding and (i == next or i == next + 1)
