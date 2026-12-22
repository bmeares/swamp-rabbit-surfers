extends RefCounted
# One visit at one front door (doorstep.gd): up the steps if she has come on wheels, three knocks, and then a voice, a hand with a
# cookie, or only a clock ticking. She is held while her hands are busy. A push on the stick lets her go at any time; then whoever
# opens finds an empty porch. Afterwards she walks back to her wheels and gets on.
# Places are written as (to her right, up, away from the door), from the floor right before the closed door.
# tick() is one physics step, frame() one picture: door, arm and camera glide between the steps.
const HANDS = preload("res://content/handwork/body.gd")
const FX = preload("res://content/handwork/fx.gd")
const STEP_OFF = preload("res://content/step_off.gd")
const SHOT = preload("res://interact/fishing/shot.gd")
const THINGS = preload("res://content/doorstep_things.gd")
const LOCO = preload("res://player/locomotion.gd")
const STAND := Vector3(-.34, 0, .66)      # as far as her arm reaches, and a little to the left: the door opens on her right
const READS := Vector3(-.60, 0, 1.02)     # beside the doormat
# The picture: from, to, degrees. Between the porch columns, so that door, hand and she herself are in it.
const AT_DOOR := [Vector3(-.12, 1.74, 3.05), Vector3(.12, 1.20, .20), 46.0]
const AT_HER := [Vector3(.34, 1.60, 3.10), Vector3(-.34, 1.24, .66), 43.0]
const AT_MAT := [Vector3(.72, 2.12, 3.35), Vector3(-.17, .88, .62), 53.0]
const FOOT := 3.3                         # m before the door the steps have ended
const DECK := 2.05                        # and here they begin
const PACE := 2.1                         # m/s
const RAPS := [.50, .66, .82]             # s after she has reached the door
const STICK := .35
const MOVED := 3.0                        # m in one step: player 1 has gone on a trip and taken her along
enum {WALK, KNOCK, WAIT, DOOR, SHOW, STAY, BACK, READ}
var host: Node
var r: Node3D
var door: Dictionary
var plan: Dictionary
var step := WALK
var t := 0.0
var sill: Transform3D
var _town := false
var _way: Array[Vector2] = []
var _start: Vector3
var _here: Vector3           # where she was a step ago
var _off: RefCounted
var _rode := false
var _hands: RefCounted
var _kit: RefCounted
var _shot: RefCounted
var _thing: Node3D           # what goes from hand to hand
var _thing_to: Vector3
var _gone := false           # she has left before the end
var _wait := 1.5
var _done := {}              # what has happened once in this step

func _init(of: Node, rider: Node3D, v: Dictionary, what: Dictionary):
	host = of
	r = rider
	door = v
	plan = what
	_town = not v.has("y")
	sill = host.sill_of(v)
	_start = r.global_position
	_here = _start
	_rode = r.mode != "walk"
	_off = STEP_OFF.new()
	_off.off(r)
	r.parked = true
	r.set_meta("brief", true)
	_wait = host._rng.randf_range(1.35, 2.0) if plan.what != "thanks" else .9
	var goal := sill * (READS if plan.what == "mat" else STAND)
	if _out(r.global_position) > DECK + .3 and not _town: _way.append(_flat(sill * Vector3(0, 0, FOOT)))
	_way.append(_flat(goal))
	_open_view()
	if _rode: _from_the_street()
	else: _look(AT_MAT if plan.what == "mat" else AT_DOOR)

static func _flat(at: Vector3) -> Vector2: return Vector2(at.x, at.z)

func _out(at: Vector3) -> float:      # m before the door
	return (at - sill.origin).dot(sill.basis.z)

func _go(to: int):
	step = to
	t = 0.0
	_done.clear()

func _once(what: String, at := 0.0) -> bool:
	if t < at or _done.has(what): return false
	_done[what] = true
	return true

# One physics step; false when it is over.
func tick(dt: float) -> bool:
	if not is_instance_valid(r) or not _gone and not r.is_inside_tree():
		_let_go()
		return false
	if not _gone and (r.mode != "walk" or r.global_position.distance_to(_here) > MOVED or t > .1 and step != WALK and not host.get_node("/root/Crowd").hello._free(r)):
		_leave()
	t += dt
	if not _gone and _wants_out(): _leave()
	match step:
		WALK: if _walk(dt): _go(READ if plan.what == "mat" else KNOCK)
		READ: _read()
		KNOCK: _knock()
		WAIT: _listen()
		DOOR: _open(dt)
		SHOW: _show()
		STAY: if t > 1.5: _home_again()
		BACK: if _gone or _walk(dt): return end()
	if not _gone:
		r.velocity = Vector3.ZERO
		r.speed = 0.0
		_here = r.global_position
	return not (_gone and step in [STAY, BACK, WALK, KNOCK, READ]) or end()

func frame(dt: float):
	if _shot: _shot.tick(dt)
	if _kit: _kit.frame(dt)
	if _thing and _thing.visible: _thing.global_position = _thing.global_position.lerp(_thing_to, 1.0 - exp(-26.0 * dt))

func _wants_out() -> bool:
	return r._walk_stick().length() > STICK and (step in [WAIT, STAY, BACK, READ] and t > .25 or step == SHOW and t > .7)

# She walks off, or something else needs her. What is under way behind the door goes on without her.
func _leave():
	_gone = true
	_give_view()
	if _thing: _pocket()
	if step == DOOR:             # what was meant for her is hers, and the door closes again
		_bag()
		plan = {"what": "gone", "words": ""}
	if _hands: _hands.release()
	_hands = null
	if not is_instance_valid(r): return
	r.hold_clip = ""
	r.parked = false
	r.remove_meta("brief")
	_off.on()

func end() -> bool:
	if not _gone: _leave()
	_let_go()
	return false

func _let_go():
	_give_view()
	if _hands: _hands.release()
	_hands = null
	if _kit: _kit.rest()
	_kit = null
	_thing = null

func _home_again():
	_way.clear()
	if _rode:
		if _out(_start) > DECK + .3 and not _town: _way.append(_flat(sill * Vector3(0, 0, FOOT)))
		_way.append(_flat(_start))
		_from_the_street()
	_go(BACK)

# --- her feet ----------------------------------------------------------------------------------------------------------------------
func _walk(dt: float) -> bool:
	if _way.is_empty(): return true
	var here := _flat(r.global_position)
	var to := _way[0] - here
	if to.length() <= PACE * dt:
		here = _way.pop_front()
		if _way.is_empty(): r.hold_clip = ""
	else:
		here += to.normalized() * PACE * dt
		r._face(lerp_angle(r.rotation.y, atan2(-to.x, -to.y), 1.0 - exp(-12.0 * dt)))
		r.hold_clip = "motion/walk"
		if r.rider_anim and is_instance_valid(r.rider_skel): r.rider_anim.speed_scale = LOCO.cadence(r.rider_skel, "walk", PACE)
	r.global_position = Vector3(here.x, _floor(here), here.y)
	return _way.is_empty()

# The porch and its steps are part of the house, the lawn before them is the ground.
func _floor(at: Vector2) -> float:
	var out: float = _out(Vector3(at.x, 0, at.y)) - (0.0 if _town else host.leaf_of(door)[0])
	if not _town and out < 1.75: return sill.origin.y
	var ground: Vector3 = host.life.main.ground(at, false, true, r.global_position.y)
	var low := ground.y if ground.is_finite() else r.global_position.y
	return low if _town else lerpf(sill.origin.y, low, clampf((out - 1.75) / 1.25, 0.0, 1.0))

func _turn(to: Vector3, quick := 9.0):
	var way := to - r.global_position
	r._face(lerp_angle(r.rotation.y, atan2(-way.x, -way.z), 1.0 - exp(-quick * r.get_physics_process_delta_time())))

func _body() -> RefCounted:
	if _hands == null and is_instance_valid(r.rider_skel):
		_hands = HANDS.new()
		_hands.attach(r.rider_skel)
	return _hands

# --- at the door --------------------------------------------------------------------------------------------------------------------
func _read():
	if _once("view"): _look(AT_MAT)
	if _once("say", .3): host.say(r, sill * Vector3(0, 0, .48), plan.words, .62)
	_turn(sill.origin)
	var body := _body()
	if body: body.lean = .22 if t < 1.6 else 0.0
	if t > 2.6: _home_again()

func _knock():
	if _once("view"): _look(AT_DOOR)
	_turn(sill * Vector3(STAND.x + .05, 0, 0))
	var body := _body()
	var at := Vector3(.10, 1.20, .10)
	if _town:
		at = Vector3(.02, 1.36, .10)
		if t > .45 and t < .65: at.z = .035
		if _once("bell", .55):
			host.sound("buzz", sill * at)
			r.rumble.give("bell")
	else:
		for i in RAPS.size():
			at.z -= .070 * maxf(0.0, 1.0 - absf(t - RAPS[i]) / .055)
			if _once("rap%d" % i, RAPS[i]):
				host.sound("rap", sill * at, 0.0, [1.0, .96, 1.03][i])
				r.rumble.give("bell", .8)
	if body: body.reach("L", sill * at, -sill.basis.z)      # "L" is the hand on her right
	if t < (.9 if _town else 1.0): return
	if body: body.rest()
	_kit = host.kit() if not _town else null
	if _kit: _kit.take(sill, host.leaf_of(door)[1], hash(str(door.id)))
	elif plan.what in ["gift", "ask", "thanks"]:      # every pair of hands is busy at other doors
		_bag()
		plan = {"what": "voice", "words": plan.words if plan.what != "ask" else host.pick(host.words.voice)}
	_go(WAIT)

func _listen():
	if not _gone: _turn(sill * Vector3(.08, 0, 0))
	if plan.what != "nobody" and not _town:
		if _once("steps", .2): host.sound("steps", sill * Vector3(0, .4, -.6))
		if _kit: _kit.light = clampf((t - .35) / .5, 0.0, .65)
	if t < _wait: return
	if plan.what in ["gift", "ask", "thanks"]:
		_go(DOOR)
		return
	_say()
	_go(STAY)

# --- a hand's breadth ----------------------------------------------------------------------------------------------------------------
func _open(dt: float):
	if _once("latch"):
		host.sound("door", sill * Vector3(0, 1.0, 0))
		if _gone: plan = {"what": "gone", "words": host.pick(host.words.gone)}
	var goal := 1.0 if t < _shut_at() else 0.0
	_kit.open = move_toward(_kit.open, goal, dt / (.55 if goal > 0.0 else .40))
	_kit.light = move_toward(_kit.light, .65 + .35 * goal if goal > 0.0 else 0.0, dt * 2.5)
	if _once("say", .45): _say()
	if _once("shut", _shut_at() + .34): host.sound("shut", sill * Vector3(0, 1.0, 0))
	if plan.what == "gone":
		if t > 2.6: _go(STAY)
		return
	if not _gone: _turn(sill * Vector3(.30, 0, 0))
	var from := 0.0
	if plan.has("back"):         # first what she has brought goes in
		_hand_in()
		from = 1.45
	if plan.what == "ask" and plan.favor.kind == "paper":      # nothing to give: the hand points at the grass
		_kit.reach = clampf((t - .55) / .35, 0.0, 1.0) * clampf((2.7 - t) / .35, 0.0, 1.0)
		_kit.toward = .05 + (.20 * sin((t - .9) * 5.0) if t > .9 else 0.0)
	else:
		_hand_out(from)
	if t < _shut_at() + .5: return
	if _gone:
		_go(STAY)
		return
	_kit.rest_arm()
	if plan.has("favor"): host.favor.begin(plan.favor, r)
	_go(SHOW if _thing else STAY)

func _shut_at() -> float:
	return 2.2 if plan.what == "gone" else 2.9 if plan.what == "ask" else 2.65 + (1.45 if plan.has("back") else 0.0)

# Out comes an arm with something on its palm; she takes it, and it is hers.
func _hand_out(from: float):
	var u := t - from
	if u < .5: return
	if _once("thing", from + .5) and _thing == null: _kit.hold(plan.gift.thing if plan.has("gift") else "letter")
	_kit.reach = smoothstep(.5, .95, u) * (1.0 - smoothstep(1.85, 2.25, u))
	if _gone: return
	var body := _body()
	if _thing == null:
		if body and u > .85: body.reach("L", _kit.palm() + Vector3.UP * .05, -sill.basis.z)
		if u > 1.35:
			_thing = _kit.give()
			_thing_to = _thing.global_position
			r.rumble.give("find")
		return
	_carry(minf(1.0, (u - 1.35) / .5))

# u: 0 where the other hand let go of it, 1 before her chest.
func _carry(u: float):
	var chest := r.global_transform * Vector3(0, 1.10, -.34)
	var from: Vector3 = _kit.palm_out
	var at := from.lerp(chest, smoothstep(0.0, 1.0, u))
	_thing_to = at
	var body := _body()
	if body == null: return
	body.reach("L", at + r.global_basis.x * .055 + Vector3.DOWN * .035, -r.global_basis.z)
	if u > .5: body.reach("R", at - r.global_basis.x * .055 + Vector3.DOWN * .035, -r.global_basis.z)

func _hand_in():
	if _once("brought", 0.0): _kit.hold(plan.back)
	if t > 1.4: return
	_kit.reach = smoothstep(.45, .8, t) * (1.0 - smoothstep(1.05, 1.4, t))
	var body := _body()
	if t < .85:
		_kit.lay(r.global_transform * Vector3(0, 1.08, -.36), smoothstep(.55, .85, t))
		if body: body.reach("L", _kit.thing_at() + Vector3.DOWN * .02, -r.global_basis.z)
	elif _once("over"):
		r.rumble.give("find")
		if body: body.rest()

# She turns round and shows it to us.
func _show():
	var eye: Vector3 = _shot.cam.global_position if _shot and is_instance_valid(_shot.cam) else sill * Vector3(1.4, 1.5, 3.0)
	_turn(eye, 8.0)
	_carry(1.0)
	if _once("look", .05): _look(AT_HER)
	if _once("mine", .45):
		FX.hearts(host, r.global_position + Vector3.UP * 1.75, 4)
		host.hush(r)
		_bag()
	if t < 1.7: return
	_pocket()
	_home_again()

func _bag():
	if plan.has("gift"): host.put_in_bag(plan.gift)
	plan.erase("gift")

func _pocket():
	if _thing: _thing.visible = false
	_thing = null
	if _hands: _hands.rest()

# --- the picture --------------------------------------------------------------------------------------------------------------------
# A view of her own, but not in a picture she shares, and not in the street doors downtown: there is a wall and nothing else.
func _open_view():
	if _town: return
	var main: Node = host.life.main
	if main.coop and main.coop.active() and not main.coop.split_active(): return
	var fishing := main.get_node_or_null("Fishing")
	var own: Dictionary = fishing.own_picture(r) if fishing else {}
	if own.is_empty() or own.now == null: return
	_shot = SHOT.new()
	_shot.begin(r, own.where, own.now)

func _look(at: Array):
	if _shot == null: return
	var head := r.global_position + Vector3.UP * 1.5
	var ray := PhysicsRayQueryParameters3D.create(head, sill * (at[0] as Vector3))
	ray.exclude = [r.get_rid()]
	var hit := r.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or head.distance_to(hit.position) > 1.5: _shot.aim(sill * (at[0] as Vector3), sill * (at[1] as Vector3), at[2])

# The whole porch, from behind her: up the steps, and back to her wheels.
func _from_the_street():
	var here := sill.affine_inverse() * _start
	_look([Vector3(-1.5 if here.x > 0.0 else 1.5, 2.25, maxf(6.2, here.z + 2.6)), Vector3(-.1, 1.0, 1.6), 50.0])

# Back to the camera that follows her. On foot it stays before her as it is: behind her is the house.
func _give_view():
	if _shot == null: return
	_shot.end()
	_shot = null
	if not _rode and is_instance_valid(r): r._cam_home = 0.0

func _say():
	host.say(r, sill * Vector3(.50 if _kit else .10, 0, .30), plan.words)

# Door, lamp, arm and things of one visit. open, light, reach and toward say how it should be, frame() gets it there.
class Kit extends RefCounted:
	const THINGS = preload("res://content/doorstep_things.gd")
	const TO_HER := -.45
	var busy := false
	var open := 0.0              # 0 to 1
	var light := 0.0
	var reach := 0.0
	var toward := TO_HER         # rad, which way the arm points
	var palm_out := Vector3.ZERO      # where the thing was when she took it
	var _now := [0.0, 0.0, 0.0, TO_HER]
	var _root := Node3D.new()
	var _door: MeshInstance3D
	var _lamp: OmniLight3D
	var _arm: Node3D
	var _palm: Node3D
	var _things := {}
	var _held: Node3D
	var _lies := false           # on the palm; else on the way there

	func _init(host: Node):
		_door = THINGS.door()
		_lamp = THINGS.lamp()
		_arm = THINGS.arm(Color(THINGS.SWEATERS[0]), Color(THINGS.SKINS[0]))
		_palm = _arm.get_node("Palm")
		for part: Node3D in [_door, _lamp, _arm]: _root.add_child(part)
		_lamp.position = Vector3(.42, 1.45, .40)
		for what in ["cookie", "cookie_star", "tomato", "letter", "paper"]: _thing_of(what)
		_root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_root.visible = false
		host.add_child(_root)

	func _thing_of(what: String) -> Node3D:
		if not _things.has(what):
			_things[what] = THINGS.thing(what)
			_things[what].visible = false
			_root.add_child(_things[what])
		return _things[what]

	func take(sill: Transform3D, paint: String, who: int):
		busy = true
		_root.global_transform = sill
		_door.material_override.set_shader_parameter("paint", Color(paint))
		THINGS.dress(_arm, Color(THINGS.SWEATERS[absi(who) % THINGS.SWEATERS.size()]), Color(THINGS.SKINS[absi(who / 7) % THINGS.SKINS.size()]))
		open = 0.0
		light = 0.0
		reach = 0.0
		toward = TO_HER
		_now = [0.0, 0.0, 0.0, TO_HER]
		_place()
		_root.visible = true

	func frame(dt: float):
		var u := 1.0 - exp(-26.0 * dt)
		var to := [open, light, reach, toward]
		for i in 4: _now[i] = lerpf(_now[i], to[i], u)
		_place()

	func _place():
		var gap := smoothstep(0.0, 1.0, _now[0])
		_door.material_override.set_shader_parameter("ajar", gap * THINGS.OPEN)
		_door.material_override.set_shader_parameter("lamp", _now[1])
		_lamp.light_energy = 1.5 * maxf(0.0, _now[1] - .35) * gap
		_lamp.visible = _lamp.light_energy > .01
		_arm.visible = _now[2] > .02
		_arm.position = Vector3(.43, 1.10, -.50 + .52 * _now[2])
		_arm.rotation.y = _now[3]
		if _held and _lies: _held.global_position = palm()

	func rest():
		busy = false
		_root.visible = false
		rest_arm()
		for what in _things: _things[what].visible = false

	func rest_arm():
		reach = 0.0
		if _held: _held.visible = false
		_held = null

	func palm() -> Vector3: return _palm.global_position

	func hold(what: String):
		_held = _thing_of(what)
		_held.visible = true
		_lies = true
		_place()

	func give() -> Node3D:
		var thing := _held
		palm_out = palm()
		_held = null
		return thing

	# From her hand (u 0) onto the palm (u 1).
	func lay(from: Vector3, u: float):
		_lies = u >= 1.0
		if _held: _held.global_position = from.lerp(palm(), u)

	func thing_at() -> Vector3: return _held.global_position if _held else palm()
