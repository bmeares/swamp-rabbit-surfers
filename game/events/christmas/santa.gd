extends Node3D
# Santa's float. On a December evening it stands at Court Square, by the big tree. Whoever wants to rides beside it down Main
# Street to the river, between the lights and the people: as slowly as he goes, and he waits for everybody. Hopping, tricks,
# waving and the bell please the street, nothing is counted. By the river he has something for her handlebar and her door, on
# later evenings a cup of cocoa. Then he drives around the block and stands there again.
# One node on the street, along its -Z. christmas.gd builds it, asks it four times a second, and hands it the key.
const VOICE = preload("res://events/christmas/voice.gd")
const STREET = preload("res://events/christmas/street.gd")
const BESIDE = preload("res://events/christmas/beside.gd")
const ARM = preload("res://events/christmas/arm.gd")
const ART := "res://events/christmas/art/"
const PARTS := ["santa_wagon", "santa_deer_0", "santa_deer_1", "santa_hat", "santa_beard", "santa_coat", "santa_sign"]
const WHEELS := ["bike", "ebike", "cargo_bike", "trishaw", "bmx", "scooter", "skates", "longboard"]
const CYCLES := ["bike", "ebike", "cargo_bike", "trishaw", "bmx"]
const START := 112.0        # m along Main Street from McBee Avenue: Court Square, between the tree and Mr. Poinsett
const END := 440.0          # on the bridge, over the Reedy
const BRIDGE := 396.0       # from here on one sees the river
const COME := 34.0          # where he comes from when somebody is already standing there
const PACE := 4.3           # m/s, a calm evening ride
const HALF := 3.45          # half the length of the wagon
const WITH := 46.0          # m: closer than this, somebody rides with him
const WARM := Color("ffc47e")
enum {ARRIVE, WAIT, ROLL, RIVER}

var christmas: Node
var main: Node
var state := WAIT
var s := START
var speed := 0.0
var voice: CanvasLayer
var street: Node3D
var _path := PackedVector2Array()
var _along := PackedFloat32Array()
var _cross := PackedFloat32Array()
var _floor := {}
var _man: Node3D
var _anim: AnimationPlayer
var _clip := ""
var _deer: Array = []
var _lamps: Array[OmniLight3D] = []
var _sign: Node3D
var _riders: Array = []
var _beside := {}           # rider -> beside.gd
var _tricks := {}           # rider -> the trick she is in
var _waves := {}            # rider -> {t, side}
var _greeted := {}          # what he said already on this evening
var _alone := 0.0
var _bell := 0.0
var _t := 0.0
var _hail := 0.0            # s he keeps waving
var _cup := {}              # rider -> the cocoa on its way
var _busy_hands := 0.0      # until then he has nothing to give

# --- the street ---------------------------------------------------------------------------------------------------------
func setup(from: float):
	name = "Santa"
	main = christmas.ev.main()
	_path = christmas.ev.main_st_path(["McBee Avenue", "falls_park"])
	_along.append(0.0)
	for i in _path.size() - 1: _along.append(_along[i] + _path[i].distance_to(_path[i + 1]))
	var box := _box(1.0)
	for street_name: String in christmas.ev._cross:
		if "Trail" in street_name: continue
		for seg: Array in christmas.ev._cross[street_name]:      # every street of the county: most are far away
			if maxf(seg[0].x, seg[1].x) < box.position.x or minf(seg[0].x, seg[1].x) > box.end.x \
				or maxf(seg[0].y, seg[1].y) < box.position.y or minf(seg[0].y, seg[1].y) > box.end.y: continue
			for i in _path.size() - 1:
				var hit = Geometry2D.segment_intersects_segment(_path[i], _path[i + 1], seg[0], seg[1])
				if hit != null: _cross.append(_along[i] + _path[i].distance_to(hit))
	s = from
	state = WAIT if is_equal_approx(from, START) else ARRIVE

func _box(more: float) -> Rect2:
	var box := Rect2(_path[0], Vector2.ZERO)
	for q in _path: box = box.expand(q)
	return box.grow(more)

func _line(at: float) -> Array:
	return christmas.ev._path_at_fast(_path, clampf(at, 0.0, _along[-1]), _along)

func forward(at: float) -> Vector2:
	return (_line(at + 2.6)[0] - _line(at - 2.6)[0]).normalized()

func across(at: float) -> Vector2:       # to the right of the float
	return -forward(at).orthogonal()

func spot(at: float, x := 0.0) -> Vector2:
	return (_line(at + 1.8)[0] + _line(at - 1.8)[0]) * .5 + across(at) * x

func floor_at(q: Vector2) -> Vector3:
	return main.ground(q)

func point(at: float, x := 0.0) -> Vector3:
	return floor_at(spot(at, x))

func crossing(at: float) -> bool:
	for c in _cross:
		if absf(c - at) < 8.5: return true
	return false

# Lamp posts and trees that stand where people would.
func street_things() -> Array:
	var out := []
	var w: Node = main.get_node_or_null("World")
	if w == null: return out
	var box := _box(10.0)
	for xf: Transform3D in w.props.get("lamp_post_main_st", []):
		var q := Vector2(xf.origin.x, xf.origin.z)
		if box.has_point(q) and christmas.ev.dist_to_path(_path, q) < 9.0: out.append(q)
	for q in w.tree_spots:
		if box.has_point(q) and christmas.ev.dist_to_path(_path, q) < 9.0: out.append(q)
	return out

# The height of the street under the wagon, sampled every 0.8 m.
func _height(at: float) -> float:
	var u := at / .8
	var n := floori(u)
	for i in [n, n + 1]:
		if not _floor.has(i): _floor[i] = point(i * .8).y
	return lerpf(_floor[n], _floor[n + 1], u - n)

func _place():
	var q := spot(s)
	var f := forward(s)
	var a := _height(s - 2.4)
	var b := _height(s + 2.4)
	global_transform = Transform3D(Basis.looking_at(Vector3(f.x, (b - a) / 4.8, f.y), Vector3.UP), Vector3(q.x, (a + b) * .5 + .02, q.y))

# --- the float ----------------------------------------------------------------------------------------------------------
func _ready():
	_piece("santa_wagon", self)
	for i in 2:
		var deer := _piece("santa_deer_%d" % i, self)
		deer.position = Vector3(-.48 if i == 0 else .48, .62, -2.05)
		_deer.append(deer)
	_dress()
	for d in [[Vector3(0, 3.4, -.9), 10.5], [Vector3(0, 2.7, 4.3), 6.5]]:     # over the sleigh, and over the board at the back
		var lamp := OmniLight3D.new()
		lamp.light_color = WARM
		lamp.omni_range = d[1]
		lamp.omni_attenuation = 1.2
		lamp.position = d[0]
		lamp.add_to_group("guest_lamps")  # the street lamps make room for them where a surface takes only eight (world_builder.gd _hero_lit)
		add_child(lamp)
		_lamps.append(lamp)
	var words := Label3D.new()
	words.text = "MERRY CHRISTMAS"
	_letters(words, 86, Color("8f1d26"))
	words.position = Vector3(0, .985, 3.352)
	add_child(words)
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	for d in [[Vector3(2.3, .66, HALF * 2.0), Vector3(0, .34, 0)], [Vector3(1.5, 1.6, 5.4), Vector3(0, 1.4, 0)]]:
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = d[0]
		shape.position = d[1]
		body.add_child(shape)
	add_child(body)
	voice = VOICE.new()
	voice.who = _man
	voice.christmas = christmas
	add_child(voice)
	street = STREET.new()
	street.santa = self
	street.top_level = true
	add_child(street)
	_place()
	_put_sign()

func _piece(id: String, parent: Node3D) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = load(ART + id + ".res")
	m.visibility_range_end = 260.0
	parent.add_child(m)
	return m

func _letters(label: Label3D, size: int, color: Color):
	label.font = preload("res://ui/hud_art.gd").bold()
	label.font_size = size
	label.pixel_size = .0022
	label.modulate = color
	label.outline_size = 0
	label.double_sided = false
	label.visibility_range_end = 90.0

# Santa: a figure like everybody in town, in his own coat.
func _dress():
	_man = main.content.npc_body({"id": "santa_float", "body_type": "average", "sex": "male", "age_band": "senior", "hair": "bald", "face": "round",
		"outfit_style": "business", "outfit": "santa", "outfit_colour": "#B3262E", "skin_colour": "#F0C8A6", "hair_colour": "#F5F1E8"}, false)
	_man.position = Vector3(0, .98, -.05)
	add_child(_man)
	_anim = _man.get_meta("anim") if _man.has_meta("anim") else null
	var bones: Skeleton3D = _man.find_children("*", "Skeleton3D", true, false)[0]
	for part in [["santa_hat", "head"], ["santa_beard", "head"], ["santa_coat", "spine"]]:
		var hook := BoneAttachment3D.new()
		hook.bone_name = part[1]
		bones.add_child(hook)
		var worn := _piece(part[0], hook)
		worn.transform = bones.get_bone_global_rest(bones.find_bone(part[1])).affine_inverse() * (bones.global_transform.affine_inverse() * _man.global_transform)

func _put_sign():
	_sign = Node3D.new()
	_sign.top_level = true
	add_child(_sign)
	_piece("santa_sign", _sign)
	var way := across(START + 4.6) * -1.0 - forward(START) * .9
	_sign.global_transform = Transform3D(Basis(Vector3.UP, atan2(way.x, way.y)), point(START + 4.6, 5.0))
	for d in [["RIDE WITH", 58, .985, "5d4636"], ["SANTA", 118, .835, "9d222c"], ["down Main Street\nto the river", 48, .585, "5d4636"]]:
		var line := Label3D.new()
		line.text = d[0]
		_letters(line, d[1], Color(d[3]))
		line.line_spacing = -6
		line.transform = Transform3D(Basis(Vector3.RIGHT, -.16), Vector3(0, d[2], .222 - (float(d[2]) - .40) * .160))
		_sign.add_child(line)

func _play(clip: String):
	if _clip == clip or _anim == null or not _anim.has_animation(clip): return
	_clip = clip
	_anim.play(clip, .3)

# --- who rides along ------------------------------------------------------------------------------------------------------
func rolling() -> bool:
	return state == ROLL

func busy() -> bool:         # somebody is with him: he does not go home because it is late
	return state in [ROLL, RIVER]

func done() -> bool:         # the ride is over, or went on without anybody
	return state == RIVER or (state == ROLL and _alone > 8.0)

func _local(r: Node3D) -> Vector3:
	return global_transform.affine_inverse() * r.global_position

func _at_float(r: Node3D, reach: float) -> bool:
	var here := _local(r)
	return absf(here.y) < 3.0 and maxf(absf(here.x) - 1.12, 0.0) < reach and maxf(absf(here.z) - HALF, 0.0) < reach

func words(r: Node3D) -> String:
	if r.get("parked") == true: return ""
	match state:
		WAIT:
			if _at_float(r, 4.6): return "F: Ride with Santa"
		ROLL:
			if not _greeted.has("waved") and s > START + 14.0 and _at_float(r, 9.0): return "F: Wave"
		RIVER:
			if _busy_hands < _t and _at_float(r, 6.0) and not _cup.has(r): return "F: Take the garland" if _brings_garland(r) else ("F: Take a cup of cocoa" if not _greeted.has(r) else "")
	return ""

func use(r: Node3D) -> bool:
	if r.get("parked") == true: return false
	match state:
		WAIT:
			if not _at_float(r, 4.6): return false
			_set_off(r)
			return true
		ROLL:
			if not _at_float(r, 14.0): return false
			_wave(r)
			return true
		RIVER:
			if words(r) == "": return false
			if _brings_garland(r): _give(r)
			else: _pour(r)
			return true
	return false

func _set_off(r: Node3D):
	if r.mode not in WHEELS and r.select_vehicle("bike"): r.speed = 0.0
	state = ROLL
	_alone = 0.0
	_hail = 3.0
	street.gather(0.0, END + 30.0)
	christmas.bells(_man.global_position, -9.0)
	_music(true)
	voice.say("Stay close. The reindeer are wood, so I could use the company.", true)
	voice.say("Hop, wave, ring your bell. Nobody keeps score tonight.")

func _music(on: bool):
	var music := get_node_or_null("/root/Audio/Music")
	if music == null: return
	if on: music.play("holiday_parade", {"priority": 40, "fade": 2.5})
	else: music.stop("holiday_parade", 5.0)

func _wave(r: Node3D):
	if _waves.has(r): return
	_greeted.waved = true
	_waves[r] = {"t": 0.0, "side": 1.0 if _local(r).x > 0.0 else -1.0}
	if r.mode not in CYCLES + ["scooter"] and r.hold_clip == "" and absf(r.speed) < .6:
		r.hold_clip = "wave"
		_waves[r].clip = true
	street.cheer(.7)
	_hail = 1.8

# --- four times a second ----------------------------------------------------------------------------------------------------
func look(riders: Array, night: float):
	_riders = riders
	_lamps[0].light_energy = lerpf(.3, 2.5, night)
	_lamps[1].light_energy = lerpf(.1, 1.1, night)
	street.look(riders)
	if state == WAIT: street.gather(0.0, START + 40.0)
	var near := INF
	for r: Node3D in riders:
		var d := r.global_position.distance_to(global_position)
		near = minf(near, d)
		if state == ROLL and d < WITH: _join(r)
	if state == WAIT and near < 11.0 and not _greeted.has("hello"):
		_greeted.hello = true
		_hail = 3.0
		voice.say("Evening. I have a street, a sleigh and nobody to ride with.")
	if state in [WAIT, ARRIVE]:
		_bell -= .25
		if near < 80.0 and _bell <= 0.0:
			_bell = 13.0
			christmas.bells(global_position + Vector3.UP * 2.0, -17.0)
	if state == ROLL: _on_the_way(near)
	_turn_to(riders)
	_play("wave" if _hail > 0.0 or (state == WAIT and near < 26.0) or (state == ROLL and fmod(_t, 9.0) < 5.4) else "idle")

func _join(r: Node3D):
	if _beside.has(r) or r.get("river_ride") != null or r.mode not in CYCLES: return
	var b := BESIDE.new()
	b.santa = self
	b.guide = self
	b.rider = r
	b.lane = 1 if _beside.values().any(func(o): return signf(_local(o.rider).x) == signf(_local(r).x)) else 0
	add_child(b)
	r.river_ride = b
	_beside[r] = b

func part(r):
	var b = _beside.get(r)
	if is_instance_valid(r) and is_instance_valid(b) and r.river_ride == b: r.river_ride = null
	if is_instance_valid(b): b.queue_free()
	_beside.erase(r)

# His few words between the square and the river.
func _on_the_way(near: float):
	if _alone > 0.0 or not voice.quiet(): return
	var far: float = s - START
	for d in [[62.0, "people", "They come out for the reindeer. I am with the reindeer."], [126.0, "broad", "We may cross Broad Street without looking. Look anyway."],
			[196.0, "bell", "Good bell. The reindeer have asked for one." if _greeted.has("rang") else "Does that bell work? Go on, the whole street is awake."],
			[262.0, "river", "Smell that? River, pine and somebody's kettle corn."]]:
		if far > d[0] and far < d[0] + 40.0 and not _greeted.has(d[1]):
			_greeted[d[1]] = true
			voice.say(d[2])
			return
	if near > 19.0 and not _greeted.has("slow"):
		_greeted.slow = true
		voice.say("Take your time. I only work evenings.")

func _turn_to(riders: Array):
	var to := 0.0
	var best := 13.0
	for r: Node3D in riders:
		var here := _local(r) - _man.position
		if here.length() < best and (state != ROLL or fmod(_t, 14.0) < 6.0 or _hail > 0.0):
			best = here.length()
			to = clampf(atan2(-here.x, -here.z), -2.3, 2.3)
	if best >= 13.0 and state == ROLL: to = 1.0 if fmod(_t, 14.0) < 10.0 else -1.0
	_man.set_meta("to", to)

# --- every frame ------------------------------------------------------------------------------------------------------------
func _physics_process(dt: float):
	var want := 0.0
	match state:
		ARRIVE: want = minf(PACE, sqrt(maxf(0.0, 1.6 * (START - s))))
		ROLL: want = minf(_pace(dt), sqrt(maxf(0.0, 1.6 * (END - s))))
	speed = move_toward(speed, want, dt * (1.1 if want > speed else 1.9))
	if speed > .001:
		s += speed * dt
		_place()
	if state == ARRIVE and START - s < .12: state = WAIT
	if state == ROLL and END - s < .15: _arrive()

# He goes as fast as the last of them, and stops for somebody who stops, or who stands in front of the reindeer.
func _pace(dt: float) -> float:
	var behind := -INF
	var blocked := false
	for r in _riders:
		if not is_instance_valid(r): continue
		var here := _local(r)
		if here.length_squared() < WITH * WITH: behind = maxf(behind, here.z)
		if absf(here.x) < 1.7 and -here.z > HALF - .4 and -here.z < HALF + 4.5: blocked = true
	if behind == -INF:
		_alone += dt
		return PACE if _alone > 7.0 else 0.0     # she has turned off: he waits a little, then goes on by himself
	_alone = 0.0
	if blocked or main.cutscenes.active(): return 0.0
	return PACE * clampf(1.0 - (behind - 8.0) / 12.0, 0.0, 1.0)

func _process(dt: float):
	_t += dt
	_hail -= dt
	for i in 2:
		var a := s * 1.35 + i * PI
		_deer[i].position.y = .62 + .055 * (1.0 + sin(a))
		_deer[i].rotation.x = .035 * cos(a)
	_man.rotation.y = lerp_angle(_man.rotation.y, float(_man.get_meta("to", 0.0)), minf(1.0, dt * 2.6))
	for r in _waves.keys(): _swing(r, dt)
	for r in _cup.keys(): _sip(r, dt)
	if state == ROLL: _listen()

# Bells and tricks along the way.
func _listen():
	for r in _riders:
		if not is_instance_valid(r) or not _at_float(r, 24.0): continue
		var trick := str(r.trick_kind)
		if trick != _tricks.get(r, ""):
			_tricks[r] = trick
			if trick != "": _delight("trick", "Do that where the reindeer cannot see it. They get ideas.")
		elif trick == "" and r.velocity.y > 2.4 and _tricks.get("hop %d" % r.get_instance_id(), 0.0) < _t:
			_tricks["hop %d" % r.get_instance_id()] = _t + 1.2
			_delight("hop", "Lovely. I gave that up when they built chimneys.")
		if r._ijp("bell") and r.mode != "walk" and not ControllerUI.blocks_gameplay() and _bell < _t:
			_bell = _t + 1.1
			get_tree().create_timer(.42).timeout.connect(func():
				christmas.bells(global_position + Vector3.UP * 2.2, -8.0)
				street.cheer(.6))
			_greeted.rang = true
			_hail = 1.6

func _delight(kind: String, line: String):
	street.cheer(1.0)
	_hail = 1.6
	if not _greeted.has(kind) and voice.quiet():
		_greeted[kind] = true
		voice.say(line)
	if _tricks.get("sound", 0.0) < _t:
		_tricks.sound = _t + 5.0
		christmas.sound("res://assets/audio/parade/parade_street_cheer.ogg", global_position + Vector3.UP, -14.0)

func _swing(r, dt: float):
	var w: Dictionary = _waves[r]
	w.t += dt
	if not is_instance_valid(r) or w.t > 1.7:
		_waves.erase(r)
		if is_instance_valid(r):
			ARM.lift(r, 0.0, w.side, Vector3.ZERO, true)
			if w.has("clip") and r.hold_clip == "wave": r.hold_clip = ""
		return
	if w.has("clip"): return
	var k := smoothstep(0.0, .28, w.t) * (1.0 - smoothstep(1.35, 1.7, w.t))
	ARM.lift(r, k, w.side, Vector3(w.side * (.46 + .10 * sin(w.t * 13.0)), 1.98, -.18), true)

# --- by the river -----------------------------------------------------------------------------------------------------------
func _arrive():
	state = RIVER
	speed = 0.0
	_music(false)
	_greeted.erase("waved")
	var first: bool = not christmas.book().get("santa", false)
	voice.say("The river. This is as far as the reindeer go." if first else "The river again. It never gets old. I should know.")
	if _alone > 0.0: return
	voice.say("I kept something back for you." if first else "Cocoa? It is still hot. I know a few chimneys.")

func _brings_garland(r: Node3D) -> bool:
	return r == main.me() and not christmas.book().get("santa", false)

# The garland comes off the sleigh and winds itself around her handlebar and her luggage rack.
func _give(r: Node3D):
	christmas.book().santa = true
	_busy_hands = _t + 7.0
	voice.say("Hold still. This one is for your bike.", true)
	var gift := _piece("bike_garland", self)
	gift.top_level = true
	var from := _man.global_transform * Vector3(0, 1.1, -.55)
	var on_bike: bool = r.mode in CYCLES
	_hail = 2.0
	var tw := gift.create_tween()
	tw.tween_method(func(k: float):
		if not is_instance_valid(r): return
		var to: Transform3D = r.visual.global_transform if on_bike else r.global_transform.translated_local(Vector3(0, .2, -.2))
		var at := from.lerp(to * Vector3(0, 1.03, -.45), k) + Vector3.UP * sin(k * PI) * .9
		var b := Basis(Vector3.UP, (1.0 - k) * 5.0) * to.basis.orthonormalized()
		gift.global_transform = Transform3D(b, at - b * Vector3(0, 1.03, -.45)), 0.0, 1.0, 1.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func():
		christmas.keep_garland()
		christmas.bells(r.global_position + Vector3.UP, -10.0)
		street.cheer(1.0)
		gift.queue_free()
		voice.say("The bells are for your door. They were too loud for the sleigh.")
		voice.say(_goodbye()))

func _goodbye() -> String:
	var today: Dictionary = christmas.CALENDAR.today()
	if today.month == 12 and today.day == 24: return "Now I have a long night. Merry Christmas."
	if today.month == 12 and today.day > 25: return "Christmas is over. I just like the street."
	return "Merry Christmas. Same time tomorrow, if you like."

# A cup of cocoa: it comes over from the sleigh, she drinks, and it goes back.
func _pour(r: Node3D):
	_greeted[r] = true
	var cup := _piece("cocoa", self)
	cup.top_level = true
	var steam := CPUParticles3D.new()
	steam.amount = 9
	steam.lifetime = 1.3
	steam.mesh = QuadMesh.new()
	steam.mesh.size = Vector2(.05, .05)
	steam.mesh.material = christmas.steam()
	steam.direction = Vector3.UP
	steam.spread = 14.0
	steam.initial_velocity_min = .10
	steam.initial_velocity_max = .20
	steam.gravity = Vector3(0, .12, 0)
	steam.scale_amount_min = .7
	steam.scale_amount_max = 1.7
	steam.position.y = .10
	cup.add_child(steam)
	_cup[r] = {"node": cup, "t": 0.0, "from": _man.global_transform * Vector3(0, 1.05, -.5), "side": 1.0 if _local(r).x > 0.0 else -1.0}

func _sip(r, dt: float):
	var c: Dictionary = _cup[r]
	c.t += dt
	if not is_instance_valid(r) or c.t > 5.4 or r.global_position.distance_to(c.node.global_position) > 14.0:
		c.node.queue_free()
		_cup.erase(r)
		if is_instance_valid(r): ARM.lift(r, 0.0, c.side, Vector3.ZERO, false)
		return
	if c.t > 3.0 and not c.has("said"):
		c.said = true
		voice.say(_goodbye())
	var over := smoothstep(0.0, .9, c.t) * (1.0 - smoothstep(4.5, 5.4, c.t))
	var drink := smoothstep(1.3, 1.8, c.t) * (1.0 - smoothstep(3.2, 3.8, c.t))
	var to: Transform3D = r.visual.global_transform
	var mouth := _mouth(r)          # in her own meters, whether she sits or stands
	var hold := (mouth + Vector3(c.side * .15, -.26, -.10)).lerp(mouth + Vector3(0, -.067, -.148), drink)      # the foot of the cup: tilted, its rim is at her mouth
	var rides: bool = r.mode in CYCLES
	if not rides:                   # on foot she keeps it in her hand to warm it
		drink = 0.0
		hold = _hand(r, c.side)
	var at := (c.from as Vector3).lerp(to * hold, over) + Vector3.UP * sin(over * PI) * .35 * (1.0 if c.t < 1.0 or c.t > 4.4 else 0.0)
	c.node.global_transform = Transform3D((to.basis.orthonormalized() * Basis(Vector3.RIGHT, drink * .7)).scaled(Vector3.ONE * 1.55), at)
	if rides: ARM.lift(r, smoothstep(.55, .95, c.t) * (1.0 - smoothstep(4.4, 4.9, c.t)), c.side, hold + Vector3(c.side * .10, .055, .01 + drink * .035), false)

func _hand(r: Node3D, side: float) -> Vector3:
	var bones: Skeleton3D = r.get("rider_skel")
	var i := bones.find_bone("hand.L" if side > 0.0 else "hand.R") if is_instance_valid(bones) else -1
	if i < 0: return Vector3(side * .3, .8, -.1)
	return r.visual.global_transform.affine_inverse() * (bones.global_transform * bones.get_bone_global_pose(i).origin) + Vector3(0, -.02, -.07)

func _mouth(r: Node3D) -> Vector3:
	var bones: Skeleton3D = r.get("rider_skel")
	var i := bones.find_bone("head") if is_instance_valid(bones) else -1
	if i < 0: return Vector3(0, 1.5, -.35)
	var moved := bones.global_transform * bones.get_bone_global_pose(i) * bones.get_bone_global_rest(i).affine_inverse()
	return r.visual.global_transform.affine_inverse() * (moved * Vector3(0, 1.575, -.27))

# --- good night -------------------------------------------------------------------------------------------------------------
func _exit_tree():
	for r in _beside.keys(): part(r)
	for r in _waves.keys() + _cup.keys():
		if is_instance_valid(r):
			ARM.lift(r, 0.0, 1.0, Vector3.ZERO, true)
			if r.hold_clip == "wave": r.hold_clip = ""
	if state == ROLL: _music(false)
