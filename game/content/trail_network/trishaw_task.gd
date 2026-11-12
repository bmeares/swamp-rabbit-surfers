extends "res://content/trail_network/task.gd"
# BLUE LINE · A ride for everyone. A grandmother who can't ride a bike any more (the grandmother one of the neighbors
# wished the trail reached) goes home across the river: from the board, along the city's path over the Unity bridge,
# to the South Hudson Street trailhead, in Calin's loaned trishaw. A comfort meter rewards gentle starts and stops, slow corners, a
# slow bridge and trailhead, a bell before passing and no curb hops. The ride
# always completes; comfort becomes one to three stars.
const USERS = preload("res://content/trail_network/trail_users.gd")
const PLAYER = preload("res://player/player.gd")
# An older woman: the kit's elder body with a silver bun, glasses, a purple cardigan and a long skirt. Every part is
# named, so no seeded pick can give her a beard or a suit (2.62: the unnamed face and outfit drew a bearded man).
const PASSENGER := {"id": "trail_network_passenger", "sex": "female", "age_band": "senior", "body_type": "average", "face": "glasses", "hair": "bun",
	"outfit_style": "cardigan", "outfit_colour": "#7B5EA7", "hair_colour": "#DAD6CF", "skin_colour": "#94603D"}
const NAME := "Grandmother"
const BOARD_REACH_M := 3.6
const ARRIVE_M := 12.0
const SAMPLE := .1
const CHECKPOINT_M := 90.0      # a reload resumes the ride at the last of these
const REMARK_COOLDOWN := 6.0
const REMARKS := {"jolt": "Oof! Gently on the brakes, dear.", "swerve": "Steady! Slow down for the corners.", "hop": "My hat! No curb hops, please.",
	"slow": "Easy over this bit, please.", "rude": "Ring before we pass, love."}
const CHATS := [[.1, "The trail is the county's. This path to it is the city's. I need both to get home."],
	[.33, "My doctor says get outside every day. Riding along counts as fresh air, doesn't it?"],
	[.58, "A ramp here, a wide path there: that's the difference between staying home and going out."],
	[.82, "Nearly there. My street is just past the trailhead."]]
var length := 0.0
var users: RefCounted
var passenger: Node3D
var cart: Node3D
var _t := 0.0
var _last_speed := 0.0
var _last_heading := Vector2.ZERO
var _air := 0.0
var _remark_t := 0.0
var _bubble: Label3D
var _bubble_t := 0.0
# Ride camera: swing the chase camera off the rider's shoulder and up a little, so the
# passenger in the front seat stays in view (the player's own look input always wins).
const CAM_YAW := 1.15           # rad toward the passenger's side; the player's recentring settles it near 40°
const CAM_PITCH_DEG := 30.0
const CAM_EASE := 2.5
var _s := 0.0

func begin():
	length = ROUTES.length(ROUTES.BLUE)
	if not saved.has("comfort"): saved.comfort = RULES.new_comfort()
	if not saved.has("cp"): saved.cp = 0.0
	if not saved.has("chat"): saved.chat = 0
	if not saved.has("zones"): saved.zones = []
	saved.aboard = false   # a reload or interruption leaves the passenger waiting at the last checkpoint
	_s = float(saved.cp)
	root.add_child(PROPS.dashed_line(ROUTES.BLUE, PROPS.COLORS.blue, ground, 4.0, length))
	var end_along: Vector2 = ROUTES.tangent(ROUTES.BLUE, length)
	add(PROPS.arch("blue", "HUDSON STREET TRAILHEAD", 4.6), ROUTES.at(ROUTES.BLUE, length - 2.0), atan2(end_along.x, end_along.y))
	for zone in ROUTES.SLOW_ZONES: _slow_zone(zone)
	users = USERS.new(self, ROUTES.BLUE)
	users.stage(3, 70.0, length - 60.0)
	passenger = Node3D.new(); passenger.name = "TrishawPassenger"
	var body: Node3D = mission.content.npc_body(PASSENGER)
	passenger.add_child(body)
	_bubble = Label3D.new(); _bubble.name = "PassengerSays"; _bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bubble.position = Vector3.UP * 1.9; _bubble.width = 640.0; _bubble.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mission.content.style_tag(_bubble, 1.0, true, 44); _bubble.pixel_size = .0042; _bubble.no_depth_test = true; _bubble.visible = false
	if body.has_meta("lod1"): passenger.add_child(body.get_meta("lod1")); body.remove_meta("lod1")
	root.add_child(passenger)
	_stage_waiting()

# The waiting trishaw and passenger, on the lawn side of the trail: at the board,
# where the rider stepped off (`at`), or after a reload at the last checkpoint.
func _wait_point(at := -1.0) -> Dictionary:
	var s := clampf(float(saved.cp) if at < 0.0 else at - 4.0, 0.0, length - 20.0)
	var along: Vector2 = ROUTES.tangent(ROUTES.BLUE, s + 4.0)
	var side := -along.orthogonal() * (2.6 if s < 1.0 else 2.2)  # the board side of the trail
	return {"cart": ROUTES.at(ROUTES.BLUE, s + 4.0) + side * .35, "person": ROUTES.at(ROUTES.BLUE, s + 4.0) + side * 1.25, "yaw": atan2(-along.x, -along.y)}

func _stage_waiting(at := -1.0):
	var spot := _wait_point(at)
	if not is_instance_valid(cart) and ResourceLoader.exists("res://assets/v2/vehicles/trishaw.glb"):
		cart = load("res://assets/v2/vehicles/trishaw.glb").instantiate(); root.add_child(cart)
	if is_instance_valid(cart):
		cart.visible = true; cart.global_position = ground(spot.cart); cart.rotation.y = spot.yaw
	passenger.global_transform = Transform3D(Basis(Vector3.UP, spot.yaw + PI * .5), ground(spot.person))
	_clip("idle")

func _slow_zone(zone: Dictionary):
	var hit: Dictionary = ROUTES.project(ROUTES.BLUE, zone.at)
	for dir in [-1, 1]:
		var s: float = float(hit.s) - dir * float(zone.radius)
		var along: Vector2 = ROUTES.tangent(ROUTES.BLUE, s) * dir
		var right := -along.orthogonal()
		add(PROPS.slow_sign(zone.label), ROUTES.at(ROUTES.BLUE, s) + right * 2.9, atan2(-along.x, -along.y))
		for side in [-1.0, 1.0]: add(PROPS.cone(), ROUTES.at(ROUTES.BLUE, s) + right * side * 2.2)

# Her one-liners appear in a speech bubble above her seat, not in the HUD caption.
func _speak(text: String, seconds := 4.0):
	_bubble.text = text; _bubble.visible = true; _bubble_t = seconds
	if _bubble.get_parent() != passenger: passenger.add_child(_bubble)

func _frame_passenger(p: Node3D, dt: float):
	if not p.get("cam") or float(p.get("_look_idle")) < 1.0: return
	var k := clampf(dt * CAM_EASE, 0.0, 1.0)
	p.cam_yaw = lerp_angle(p.cam_yaw, CAM_YAW, k)
	p.cam_pitch = lerpf(p.cam_pitch, deg_to_rad(CAM_PITCH_DEG), k)

func _clip(name: String):
	mission.content._clip(passenger, name)

func tick(dt: float):
	users.step(dt)
	if _bubble_t > 0.0:
		_bubble_t -= dt
		if _bubble_t <= 0.0: _bubble.visible = false
	var p := rider()
	if not bool(saved.aboard):
		if _can_board(p): _board(p)
		return
	if str(p.mode) != "trishaw":
		_dismount("Hop back on the trishaw when you're ready. I'll wait.")
		return
	clock(dt)
	passenger.global_transform = p.global_transform * Transform3D(Basis(), PLAYER.trishaw_seat() + Vector3.DOWN * .5452)  # as player/carry.gd seats a rider
	_remark_t -= dt
	_frame_passenger(p, dt)
	_air = _air + dt if not p.grounded() else 0.0
	var hit: Dictionary = ROUTES.project(ROUTES.BLUE, rider_xz(), maxf(0.0, _s - 25.0), _s + 45.0)
	if float(hit.off) < 15.0: _s = maxf(_s, float(hit.s))
	if _s - float(saved.cp) >= CHECKPOINT_M: saved.cp = floorf(_s / CHECKPOINT_M) * CHECKPOINT_M
	_chat()
	for crossing in users.detect(rider_xz(), heading(), flat_speed(), mission.bell_age(), dt):
		if crossing.fault == "": users.react(crossing, "Thanks!")
		else:
			users.react(crossing, "Whoa!")
			_discomfort("rude", RULES.comfort_hit(saved.comfort, "rude", RULES.RUDE_PASS_COST, float(saved.seconds)))
	_zones()
	_t += dt
	if _t >= SAMPLE:
		var speed := flat_speed(); var dir := heading()
		var accel := (speed - _last_speed) / _t
		var turn: float = absf(_last_heading.angle_to(dir)) / _t if _last_heading != Vector2.ZERO else 0.0
		var kind: String = RULES.comfort_sample(saved.comfort, accel, turn * speed, _air > .25, float(saved.seconds), _t)
		if kind != "": _discomfort(kind, true)
		_last_speed = speed; _last_heading = dir; _t = 0.0
	if rider_xz().distance_to(ROUTES.BLUE[-1]) < ARRIVE_M and flat_speed() < 2.5: _arrive()

func _zones():
	var here := rider_xz()
	for i in ROUTES.SLOW_ZONES.size():
		var zone: Dictionary = ROUTES.SLOW_ZONES[i]
		if here.distance_to(zone.at) > float(zone.radius): continue
		if float(i) not in saved.zones and flat_speed() > RULES.SLOW_SPEED:
			saved.zones.append(float(i))
			_discomfort("slow", RULES.comfort_hit(saved.comfort, "slow", RULES.SLOW_COST, float(saved.seconds)))

func _discomfort(kind: String, charged: bool):
	if not charged: return
	mission.sound("party_bump", null, -8.0)
	PROPS.pop_text(root, passenger.global_position + Vector3.UP * 1.7, "-comfort", Color("e0604a"), 40)
	if _remark_t <= 0.0:
		_remark_t = REMARK_COOLDOWN
		_speak(REMARKS[kind], 3.0)

func _chat():
	var i := int(saved.chat)
	if i >= CHATS.size() or _s / length < float(CHATS[i][0]): return
	saved.chat = i + 1
	if _remark_t < 2.0: _remark_t = 2.0
	_speak(CHATS[i][1], 5.0)

# Only a rider on the trishaw, or on foot beside it, at ground level, picks her up:
# never a jetpack, plane or bus passing overhead.
const BOARD_MODES := ["trishaw", "walk"]
const BOARD_HEIGHT_M := 1.5
func _can_board(p: Node3D) -> bool:
	if str(p.mode) not in BOARD_MODES or mission.content.get("riding") != null or p.get("parked") == true: return false
	var at := passenger.global_position
	return rider_xz().distance_to(Vector2(at.x, at.z)) < BOARD_REACH_M and absf(p.global_position.y - at.y) < BOARD_HEIGHT_M

func _board(p: Node3D):
	if not saved.has("prev_mode"): saved.prev_mode = str(p.mode) if str(p.mode) not in ["trishaw", "plane", "jetpack", "walk"] else "bike"
	if "trishaw" not in p.allowed: p.allowed.append("trishaw")
	var at: Vector3 = cart.global_position if is_instance_valid(cart) else p.global_position
	var yaw: float = cart.rotation.y if is_instance_valid(cart) else p.rotation.y
	p.global_position = at + Vector3.UP * .05
	p.rotation.y = yaw
	p.velocity = Vector3.ZERO; p.speed = 0.0
	p.mode = "trishaw"
	if is_instance_valid(cart): cart.visible = false
	saved.aboard = true
	_clip("sit")
	_last_speed = 0.0; _last_heading = Vector2.ZERO
	mission.sound("bicycle_bell")
	if float(saved.cp) < 1.0:
		mission.hud.clear_captions()  # the ride starts now: older lines from the trail give way
		_speak("My grandson wishes the trail reached my street. Until it does, this path gets me home. To Hudson Street, please!", 5.5)
		mission.say("Calin", "Smooth starts, slow corners and the bridge, and a bell before you pass. Comfort is the score.", 5.5)
	else:
		_speak("Off we go again. Nice and easy.", 3.0)
	save_now()

func _dismount(line: String):
	saved.aboard = false
	_stage_waiting(_s)  # she waits right where you stopped
	_speak(line, 3.5)

func _arrive():
	saved.aboard = false
	var p := rider()
	passenger.global_transform = Transform3D(Basis(Vector3.UP, p.rotation.y + PI * .5), ground(rider_xz() + Vector2(1.6, 0).rotated(-p.rotation.y)))
	_clip("wave")
	_restore_ride(p)
	var comfort := float(saved.comfort.comfort)
	var stars: int = RULES.stars(comfort)
	mission.sound("party_cup")
	PROPS.pop_text(root, passenger.global_position + Vector3.UP * 2.3, "%d / 3 stars" % stars, PROPS.COLORS.gold, 72)
	var result := {"comfort": roundi(comfort), "stars": stars, "jolts": int(saved.comfort.jolts), "swerves": int(saved.comfort.swerves), "hops": int(saved.comfort.hops),
		"slow_misses": int(saved.comfort.slow_misses), "rude": int(saved.comfort.rude), "seconds": float(saved.seconds)}
	mission.complete(result)
	mission.say(NAME, ["Well, we made it! Next time, a little gentler.", "That was a lovely ride. Thank you!", "Smooth as the Reedy on a calm day. Thank you, dear!"][stars - 1], 4.5)
	mission.say("Calin", "Thanks for getting her home. Now ride our link back to the board; Ty and I will meet you there.", 5.5)

# The loaned trishaw goes back from every local rider (co-op seats too); their own wheels return.
func _restore_ride(p: Node3D):
	var owned: Array = mission.content.st().get("owned", [])
	if "trishaw" in owned: return
	var everyone: Array = [p]
	var main: Node = mission.content.main
	if main.has_method("local_riders"):
		for other in main.local_riders():
			if is_instance_valid(other) and other not in everyone: everyone.append(other)
	for rider_node in everyone:
		var back := str(saved.get("prev_mode", "bike")) if rider_node == p else "bike"
		if back not in rider_node.allowed: back = "bike" if "bike" in rider_node.allowed else "walk"
		if str(rider_node.mode) == "trishaw": rider_node.mode = back
		rider_node.allowed.erase("trishaw")

func on_blocked(blocked: bool):
	if blocked: _t = 0.0; _last_heading = Vector2.ZERO

func instruction() -> String:
	if not bool(saved.aboard): return "Walk or ride the trishaw to her"
	if _inside_any_zone(): return "Slow zone: ease off"
	return "Ride smoothly to Hudson Street"

func _inside_any_zone() -> bool:
	for zone in ROUTES.SLOW_ZONES:
		if rider_xz().distance_to(zone.at) < float(zone.radius): return true
	return false

func marks() -> Array:
	if not bool(saved.aboard): return [mark(Vector2(passenger.global_position.x, passenger.global_position.z), NAME, "Ride up to the trishaw")]
	var ahead := minf(length, _s + 60.0)
	if length - _s < 70.0: return [mark(ROUTES.BLUE[-1], "Hudson Street trailhead", "Stop gently")]
	return [mark(ROUTES.at(ROUTES.BLUE, ahead), "Hudson Street trailhead", "Follow the blue dashes")]

func progress() -> Dictionary:
	var comfort := float(saved.comfort.comfort)
	return {"visible": true, "value": comfort, "max": RULES.COMFORT_START, "label": "Comfort %d · %d / 3 stars" % [roundi(comfort), RULES.stars(comfort)]}

func end():
	var p := rider()
	if is_instance_valid(p): _restore_ride(p)
	if users: users.clear()
