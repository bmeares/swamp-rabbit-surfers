extends Node3D
# The presents beside her door, the lantern that shows them, and the hand that opens one: kneel, hold to pull the ribbon, lift
# the lid, and up it comes in a soft light. events/christmas/christmas.gd puts this on the lot of her cottage, in the
# cottage's own meters (x along the house, z toward the street).
const PRESENT = preload("res://events/christmas/present.gd")
const GIFTS = preload("res://events/christmas/gifts.gd")
const CALENDAR = preload("res://events/christmas/calendar.gd")
const TAG = preload("res://events/christmas/tag.gd")
const LETTER = preload("res://events/christmas/letter_page.gd")
const POSES = preload("res://home/poses.gd")
const FACES = preload("res://home/face.gd")
const BODY = preload("res://content/handwork/body.gd")
const FX = preload("res://content/handwork/fx.gd")
const SOUNDS = preload("res://content/handwork/sounds.gd")
const FEEL = preload("res://player/feel_prefs.gd")
const FL := .6
const PLACES := [Vector3(1.36, FL, 2.84), Vector3(.86, FL, 2.82), Vector3(1.14, FL, 3.30), Vector3(.36, FL, 2.84), Vector3(.62, FL, 3.30), Vector3(-.13, FL, 2.84), Vector3(.12, FL, 3.32)]
const TURNS := [.10, -.14, .32, .06, -.24, .16, .20]
const LANTERN := Vector3(1.70, FL, 2.76)
const STAGE := Vector3(1.60, FL, 3.34)       # where a present is opened, in front of the pile
const KNEEL := Vector3(2.24, FL, 3.42)
const EYE := Vector3(1.96, FL + 1.10, 6.05)
const SEEN := Vector3(1.74, FL + .38, 3.36)
const NEAR := 1.45
const PULL := 1.5                            # seconds of holding until the ribbon comes off

var home: Node
var yard: Node                               # christmas.gd
var _pile := {}                              # day index -> present
var _lamp: OmniLight3D
var _twinkle: CPUParticles3D
var _job := {}
var _body: RefCounted
var _cam: Camera3D
var _cam_from: Transform3D
var _ui: CanvasLayer
var _tag: Control
var _page: Control

func _ready():
	name = "ChristmasPorch"
	var lantern := MeshInstance3D.new()
	lantern.mesh = load(PRESENT.ART + "lantern.res")
	lantern.position = LANTERN
	lantern.rotation.y = .3
	lantern.visibility_range_end = 60.0
	add_child(lantern)
	_lamp = OmniLight3D.new()
	_lamp.light_color = Color("ffc27a")
	_lamp.omni_range = 4.6
	_lamp.omni_attenuation = 1.2
	_lamp.position = Vector3(1.35, FL + 1.0, 4.15)
	add_child(_lamp)
	_twinkle = CPUParticles3D.new()          # a glint now and then, so the eye finds them from the street
	_twinkle.amount = 7
	_twinkle.lifetime = 2.6
	_twinkle.lifetime_randomness = .5
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * .15
	_twinkle.mesh = quad
	_twinkle.material_override = FX._material(FX.STAR)
	_twinkle.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_twinkle.emission_box_extents = Vector3(.62, .24, .30)
	_twinkle.position = Vector3(1.0, FL + .42, 3.10)
	_twinkle.gravity = Vector3.UP * .07
	_twinkle.initial_velocity_max = .05
	var life := Curve.new()
	for p in [Vector2(0, 0), Vector2(.35, 1), Vector2(.65, .8), Vector2(1, 0)]: life.add_point(p)
	_twinkle.scale_amount_curve = life
	_twinkle.color = Color("ffe6a6")
	_twinkle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_twinkle.visibility_range_end = 40.0
	add_child(_twinkle)
	_ui = CanvasLayer.new()
	_ui.layer = 7
	add_child(_ui)

# The boxes that are still waiting, nearest to the door the one that came first.
func stand(days: Array):
	for d in _pile.keys():
		if d not in days and (_job.is_empty() or _job.day != d):
			_pile[d].queue_free()
			_pile.erase(d)
	var place := 0
	var under: Node3D = null                 # a flat one may lie on a wide one
	for d: int in days:
		if not _pile.has(d):
			var box := PRESENT.new()
			add_child(box)
			box.wrap(d)
			_pile[d] = box
		var p: Node3D = _pile[d]
		if not _job.is_empty() and _job.day == d: continue
		if p.box == "flat" and under != null:
			p.position = under.position + Vector3(.01, PRESENT.TOP[under.box] + .062, 0)
			p.rotation.y = under.rotation.y + .22
			under = null
			continue
		p.position = PLACES[mini(place, PLACES.size() - 1)]
		p.rotation.y = TURNS[mini(place, TURNS.size() - 1)]
		if p.box == "cube": under = p
		place += 1

# The one she takes next: what lies on top first, then the oldest.
func next() -> int:
	var best := -1
	for d: int in _pile:
		if best < 0 or _pile[d].position.y > _pile[best].position.y + .05 or (absf(_pile[d].position.y - _pile[best].position.y) <= .05 and d < best): best = d
	return best

func light(night: float):
	if not _twinkle.is_inside_tree(): return      # on the way out of the game
	_lamp.light_energy = lerpf(.25, .55, night)
	_twinkle.emitting = not _pile.is_empty() and _job.is_empty()

func busy() -> bool: return not _job.is_empty()

# On foot the boards in front of the boxes and the door; on wheels the front walk as well, as for the door itself.
func near(p: Node3D) -> bool:
	if _pile.is_empty() or p == null or not home.on_ground(p): return false
	var at: Vector3 = home.lot_xf.affine_inverse() * p.global_position
	if absf(at.y - FL) > 1.4: return false
	if at.z > 2.4 and at.z < 4.7 and at.x > .1 and at.x < 3.2 and Vector2(at.x - STAGE.x, at.z - STAGE.z).length() < NEAR: return true
	return p.get("mode") != "walk" and home.at_door(p)

func words(p: Node3D) -> String:
	if _job.is_empty(): return ("F: Open the present" if _pile.size() == 1 else "F: Open a present") if near(p) else ""
	if _job.p != p: return ""
	match str(_job.step):
		"come", "pull": return "F: Hold to pull the ribbon"
		"loose", "lid": return "F: Lift the lid"
		"gift": return "F: Read the letter" if _job.t > .8 else " "
	return " "

func use(p: Node3D) -> bool:
	if _job.is_empty():
		if not near(p): return false
		_begin(p)
		return true
	if _job.p != p: return false
	match str(_job.step):
		"lid": _to("lift")
		"gift": if _job.t > .8: _read()
	return true

# --- by hand ----------------------------------------------------------------------------------------------------------
func _begin(p: Node3D):
	var d := next()
	if p.get("mode") != "walk": p.select_vehicle("walk")
	POSES.install(p)
	var box: Node3D = _pile[d]
	var way := STAGE - KNEEL
	way.y = 0.0
	var to: Transform3D = home.lot_xf * Transform3D(Basis.looking_at(way.normalized(), Vector3.UP), KNEEL)
	_job = {"p": p, "day": d, "box": box, "step": "come", "t": 0.0, "pull": 0.0, "from": p.global_transform, "to": to, "box_from": box.transform,
		"far": p.global_position.distance_to(to.origin) > 1.9, "shine": 0.0}
	p.parked = true
	p.velocity = Vector3.ZERO
	if "speed" in p: p.speed = 0.0
	home.main.msg = ""
	_twinkle.emitting = false
	if _job.far: home._fade_to(1.0, .18)
	_open_eye()

# The picture is one for both when they share it. On a divided screen each keeps their own view.
func _open_eye():
	var coop = home.main.get("coop")
	var now := get_viewport().get_camera_3d()
	if now == null or (coop and coop.split_active()): return
	_cam_from = now.global_transform
	_cam = Camera3D.new()
	_cam.name = "PresentCam"
	_cam.fov = 41.0
	_cam.far = 4000.0
	get_tree().root.add_child(_cam)
	_job.eye = home.lot_xf * Transform3D(Basis.looking_at(SEEN - EYE, Vector3.UP), EYE)
	_job.fov = now.fov
	_cam.global_transform = _cam_from
	_cam.make_current()

func _to(step: String):
	_job.step = step
	_job.t = 0.0

func _held(p: Node) -> bool:
	return Input.is_action_pressed("use") if p == home.main.me() else p._ip("use")

func _input(e: InputEvent):
	if _job.is_empty() or not str(_job.get("step", "")) in ["come", "pull", "lid"] or ControllerUI.blocks_gameplay(): return
	if not e.is_pressed() or e.is_echo(): return
	if e.is_action_pressed("ui_cancel") or (e is InputEventJoypadButton and e.button_index == JOY_BUTTON_B):
		_end(true)
		get_viewport().set_input_as_handled()

func _process(dt: float):
	if _job.is_empty(): return
	var p = _job.p                           # without a type: at the title screen she is gone already
	if not is_instance_valid(p) or not is_visible_in_tree() or home.main.get("travel_pending") or (home.main.cutscenes and home.main.cutscenes.active()):
		_end(true)
		return
	p.parked = true
	p.velocity = Vector3.ZERO
	var hud: Node = home.main.get_node_or_null("HUD")
	if hud: hud._idle = 0.0                  # the line with the key stays while she kneels here
	if _job.step != "read" and ControllerUI.blocks_gameplay(): return
	_job.t += dt
	var t: float = _job.t
	var box = _job.get("box")
	if not is_instance_valid(box):
		_end(true)
		return
	match str(_job.step):
		"come": _come(p, box, t)
		"pull": _pull(p, box, dt)
		"loose": if t > .5: _to("lid")
		"lift":
			_job.shine = smoothstep(.15, .8, t)
			box.shine(_job.shine)
			if t < dt * 1.5: _lift(p, box)
			elif t > .42: _body.rest()
			if t > .62: _reveal(p, box)
		"gift": _float(t)
		"read": _float(t + 9.0)
		"stand":                             # her face to the house: the game's own camera then takes over close to this one
			box.shine((1.0 - smoothstep(0.0, .4, t)) * float(_job.shine))
			if t > .35:
				p.hold_clip = ""
				var turned: Basis = home.lot_xf.basis * Basis.looking_at(Vector3(-.30, 0, -1).normalized(), Vector3.UP)
				p.global_basis = _job.to.basis.orthonormalized().slerp(turned.orthonormalized(), smoothstep(.35, .80, t))
			if t > .85: _end()

func _come(p: Node3D, box: Node3D, t: float):
	var secs := .55
	var k := smoothstep(0.0, secs, t)
	if _job.far:
		if t < .2: return
		if not _job.get("there", false):
			_job.there = true
			p.global_transform = _job.to
			p.reset_physics_interpolation()
			home._fade_to(0.0, .28)
		k = 1.0
	else: p.global_transform = _job.from.interpolate_with(_job.to, k)
	box.transform = _job.box_from.interpolate_with(Transform3D(Basis(Vector3.UP, .10), STAGE), k)
	box.position.y += sin(k * PI) * .10
	if is_instance_valid(_cam):
		var e := 1.0 if FEEL.reduce_motion() or _job.far else smoothstep(0.0, .85, t)
		_cam.global_transform = _cam_from.interpolate_with(_job.eye, e)
		_cam.fov = lerpf(_job.fov, 41.0, e)
	if t > .15 and p.hold_clip != "home/kneel": p.hold_clip = "home/kneel"
	if t < .85: return
	_body = BODY.new()
	_body.pace = 4.0
	_body.attach(p.rider_skel)
	_to("pull")

func _pull(p: Node3D, box: Node3D, dt: float):
	var k: float = _job.pull
	var held := _held(p)
	if held:
		if k == 0.0 or _job.get("let", true): SOUNDS.play(box, "press", box.top(), -6.0, 1.25)
		k = minf(1.0, k + dt / PULL + (.06 if _job.get("let", true) else 0.0))   # who taps instead of holding gets there too
		_job.pull = k
	_job.let = not held
	var knot: Vector3 = box.top()
	var toward: Vector3 = (_job.to.origin - knot).slide(Vector3.UP).normalized()
	var side := toward.cross(Vector3.UP)
	var give := smoothstep(0.0, 1.0, k)
	var hand := knot + toward * lerpf(.11, .34, give) + Vector3.UP * lerpf(.045, .20, give) - side * lerpf(.02, .15, give)
	hand += Vector3.UP * .006 * sin(Time.get_ticks_msec() * .031) * (1.0 if held else 0.0)
	_body.reach("R", hand, (knot - hand).normalized())
	_body.reach("L", knot - Vector3.UP * .05 + side * -.17 + toward * .05, (Vector3.DOWN - toward * .4).normalized())
	box.pull(k, hand)
	if k < 1.0: return
	box.untie()
	SOUNDS.play(box, "peel", knot)
	if p.rumble: p.rumble.give("bell", 2.0)
	_body.rest("R")
	_to("loose")

func _lift(p: Node3D, box: Node3D):
	box.lift_lid()
	SOUNDS.play(box, "take", box.top())
	var knot: Vector3 = box.top()
	var toward: Vector3 = (_job.to.origin - knot).slide(Vector3.UP).normalized()
	var side := toward.cross(Vector3.UP)
	for hand in ["L", "R"]: _body.reach(hand, knot + side * (-.18 if hand == "L" else .18) + toward * .08 + Vector3.UP * .12, (Vector3.UP * .3 - toward).normalized())

# From here on it is hers, also if the game is closed in the next second.
func _reveal(p: Node3D, box: Node3D):
	_to("gift")
	var letter: Dictionary = yard.take(_job.day)
	_job.letter = letter
	var gift: Node3D = GIFTS.model(home, letter)
	add_child(gift)
	_job.gift = gift
	_job.size = float(gift.get_meta("size", 1.0))
	_job.rise = PRESENT.TOP[box.box]
	gift.position = STAGE + Vector3.UP * .1
	gift.scale = Vector3.ONE * .05
	_float(0.0)
	FX.stars(self, box.top() + Vector3.UP * .12)
	SOUNDS.play(box, "ready", box.top(), 1.0)
	yard.bells(box.top())
	if p.rumble: p.rumble.give("find", 1.4)
	FACES.wear(p, "happy")
	_tag = TAG.new()
	_ui.add_child(_tag)
	_tag.show_words(str(letter.name), str(letter.line), Color(PRESENT.PAPERS[_job.day].ribbon), yard.room_of(p))

func _float(t: float):
	var gift = _job.get("gift")
	if not is_instance_valid(gift): return
	var up := smoothstep(0.0, .7, t)
	var pop := 1.0 + .16 * sin(minf(t / .7, 1.0) * PI)
	gift.scale = Vector3.ONE * maxf(.05, up * pop * float(_job.size))
	var sway := 0.0 if FEEL.reduce_motion() else 1.0
	gift.position = STAGE + Vector3.UP * (float(_job.rise) + lerpf(-.10, .22, up) + .012 * sin(t * 2.1) * sway)
	gift.rotation.y = .35 + .55 * sin(t * .8) * sway if not gift.has_meta("cookie") else .12 + .38 * sin(t * .9) * sway

func _read():
	_to("read")
	var life = home.main.lifestyle
	if _tag: _tag.leave()
	_tag = null
	life.close_panel()
	_page = LETTER.new()
	_page.letter = _job.letter
	_page.day = CALENDAR.words(CALENDAR.DAYS[_job.day])
	_page.satin = Color(PRESENT.PAPERS[_job.day].ground).lerp(Color("a9212c"), .85)
	_page.folded = life.close_panel
	life.panel = _page
	life.layer.add_child(_page)
	_page.tree_exited.connect(_folded, CONNECT_ONE_SHOT)
	SOUNDS.play(self, "take", null, -4.0, 1.2)

func _folded():
	_page = null
	if _job.is_empty() or not is_inside_tree(): return
	var p = _job.p
	if not is_instance_valid(p):
		_end(true)
		return
	var gift = _job.get("gift")
	_to("stand")
	if _body: _body.rest()
	if is_instance_valid(gift):
		var away := create_tween()
		if gift.has_meta("cookie"):          # three bites
			for bite in 3:
				away.tween_callback(func():
					if not is_instance_valid(gift): return
					FX.burst(self, gift.global_position + Vector3.UP * .1, FX.DOT, ["b8763d", "e6bd7a", "fff3df"], 9, 1.0, .035, -5.0, .5)
					SOUNDS.play(self, "snip", gift.global_position, -4.0, .72 + bite * .06))
				away.tween_property(gift, "scale", gift.scale * [.72, .42, .02][bite], .10)
				away.tween_interval(.09)
		elif str(_job.letter.gift) == "bobble_hat":
			var head: Vector3 = to_local(p.global_position) + Vector3.UP * 1.05
			away.tween_property(gift, "position", head, .30).set_trans(Tween.TRANS_SINE)
			away.tween_callback(func(): GIFTS.wear_hat(home))
		else: away.tween_property(gift, "scale", Vector3.ONE * .01, .28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		away.tween_callback(gift.queue_free)
	_job.after = str(_job.letter.get("after", ["Good to the last crumb.", "Gone. The letter stays.", "Crumbs are part of it.", "You could have shared. Nobody saw a thing."][int(_job.day) % 4]))

# A trip takes her away this very moment (main.gd).
func let_go(p: Node3D):
	if _job.get("p") == p: _end(true)

func _end(broken := false):
	var p = _job.p
	var job := _job
	_job = {}
	if _tag: _tag.queue_free()
	_tag = null
	if is_instance_valid(job.get("gift")) and broken: job.gift.queue_free()
	if _body: _body.release()
	_body = null
	if is_instance_valid(p):
		FACES.wear(p, "")
		p.hold_clip = ""
		p.parked = false
		p.reset_physics_interpolation()
	if is_instance_valid(_cam):
		if not broken and is_instance_valid(p) and p.get("cam") and _cam.current:
			p.cam.global_transform = _cam.global_transform      # the follow camera eases on from here
			p.cam.make_current()
		_cam.queue_free()
	_cam = null
	var box = job.get("box")
	if job.has("letter"):                    # an emptied box folds away, the ribbon with it
		_pile.erase(job.day)
		if is_instance_valid(box):
			box.shine(0.0)
			var gone := create_tween()
			gone.tween_property(box, "scale", Vector3(1.05, .02, 1.05), .22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
			gone.tween_callback(box.queue_free)
		home.main.msg = str(job.get("after", ""))
	elif is_instance_valid(box):         # she got up before it was open: the bow is as good as new
		_pile.erase(job.day)
		box.queue_free()
	if is_instance_valid(yard): yard.look()

func _exit_tree():
	if not _job.is_empty(): _end(true)
