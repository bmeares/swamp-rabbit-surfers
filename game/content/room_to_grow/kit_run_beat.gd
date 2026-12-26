extends "res://content/room_to_grow/beat.gd"
# BEAT 2 · KIT RUN. Tina lends her cargo bike; the play kits ride stacked on its deck
# from the house to the neighborhood play space (story:rtg_play_space, by tier). Long brakes, crashes, sharp swerves and curb hops
# wobble the stack (it leans); at the top a kit bounces off and waits on the road under a golden arrow to
# be scooped back by riding over it. Slowing beside a waving family and ringing the bell hands them a flyer.
# The kits themselves tell how it goes; the HUD shows them only while one is about to fall or missing. Every ride arrives.
const STACK_KINDS := ["ball", "blocks", "paint", "books", "ball", "blocks"]
const BIKE_SPOT := Vector2(-2.0, 5.8)   # yard-local fallback: beside the fence, by the lawn
const STREET_MAX_M := 80.0              # the street out front, at most this far from the yard
const ALONG_STREET := [0.0, 5.0, -5.0, 10.0, -10.0, 16.0, -16.0]
const BUILD_M := 220.0
const BOARD_M := 12.0                   # switching to the cargo bike this close loads the kits
const USE_M := 3.0                      # Use beside the parked bike also gets you on
const SAMPLE := .1
const DECK := Vector3(0, .98, -.75)     # the cargo box on the rider's bike (player.gd _new_vehicle_detail)
const GAZE = preload("res://content/gaze.gd")
const HELPERS = preload("res://content/story_helpers.gd")
const FAMILY_SIDE := [5.0, -5.0, 7.0, -7.0, 9.0, -9.0]
# The view while she rides with the kits: from the street side of her, or her back would hide them, and never so far that the
# way ahead leaves the picture. While she rolls the ride's own recentring takes a third back; standing, it takes nothing.
const VIEW_STANDING := .6
const VIEW_SLOW := .9
const VIEW_FAST := .68
const VIEW_DOWN := .52
const REMARK_COOLDOWN := 5.0
var bike: Node3D
var stack: Node3D
var spilled: Array = []        # [{node, xz, kind}]
var families: Array = []       # [{zone, parent, kid, xz, done}]
var built := false
var _t := 0.0
var _last_speed := 0.0
var _last_heading := Vector2.ZERO
var _air := 0.0
var _remark_t := 0.0
var _wobble_t := 0.0
var _stack_count := -1
var _too_fast_hinted := false
var _arrow_t := 0.0

func begin():
	if not saved.get("load") is Dictionary: saved.load = RULES.new_load()
	if not saved.get("spilled") is Array: saved.spilled = []
	if not saved.get("waved") is Array: saved.waved = []
	if bool(saved.get("loaded", false)) or bool(saved.get("spawn_here", false)):
		# A reload (or an older save already carrying the kits) parks the loaded bike beside the rider.
		var p := rider()
		var side := Vector2(p.global_basis.x.x, p.global_basis.x.z).normalized() * 2.2
		saved.bike = [rider_xz().x + side.x, rider_xz().y + side.y]
		saved.erase("spawn_here")
	saved.loaded = false
	if not saved.get("bike") is Array:
		var at := _street_spot()
		if not at.is_finite(): at = mission.yard_xz(BIKE_SPOT)
		saved.bike = [at.x, at.y]

# Tina's bike waits out front, on dry pavement beside the street the guide's route starts from, where she sees it from the
# yard and can walk straight to it (a house can stand between). INF when no clear spot is found.
func _street_spot() -> Vector2:
	var guide = mission.content.main.lifestyle.guide if mission.content.main.get("lifestyle") else null
	var road = guide.road if guide and guide.get("road") else null
	var w: Node = mission.content.main.get_node_or_null("World")
	if road == null or not road.ready or w == null: return Vector2.INF
	var yard: Vector2 = mission.yard_xz(Vector2.ZERO)
	var near: Vector2 = road.graph.get_closest_position_in_segment(yard)
	if near.distance_to(yard) > STREET_MAX_M: return Vector2.INF
	var toward: Vector2 = (yard - near).normalized()
	var behind := Vector2.INF
	for along in ALONG_STREET:
		for off in [4.0, 5.5, 3.0, 7.0]:
			var q: Vector2 = near + toward * float(off) + toward.orthogonal() * float(along)
			if not w._poly_at(q).is_empty() or w._wet_at(q) or w.in_carriageway(q, .3): continue
			if _in_sight(yard, q): return q
			if not behind.is_finite(): behind = q
	return behind

# As wide as she is: past a house corner a thin line of sight is not yet a way.
func _in_sight(from: Vector2, to: Vector2) -> bool:
	var way := PhysicsShapeQueryParameters3D.new()
	var body := SphereShape3D.new(); body.radius = .6
	way.shape = body; way.exclude = [rider().get_rid()]
	way.transform.origin = ground(from) + Vector3.UP * 1.4
	way.motion = ground(to) + Vector3.UP * 1.4 - way.transform.origin
	return root.get_world_3d().direct_space_state.cast_motion(way)[0] > .99

func _build():
	built = true
	bike = PROPS.cargo_bike(); root.add_child(bike)
	_park_bike(Vector2(float(saved.bike[0]), float(saved.bike[1])))
	for entry in saved.spilled: _lay_kit(str(entry.kind), Vector2(float(entry.xz[0]), float(entry.xz[1])), false)
	if not saved.get("intro", false):
		saved.intro = true
		say("Take my cargo bike. Gentle on the brakes and corners.", 4.0)

func _drop() -> Vector2:
	var at = mission.content.place(str(step.get("to", "story:daycare_main")))
	return Vector2(at.x, at.z) if at is Vector3 else Vector2.INF

# --- per frame -----------------------------------------------------------------------------------
func tick(dt: float):
	var p := rider()
	if "cargo_bike" not in p.allowed: p.allowed.append("cargo_bike")   # Tina's loan (main._apply_play keeps it too)
	if not built:
		if rider_xz().distance_to(_bike_xz()) < BUILD_M or bool(saved.loaded): _build()
		else: return
	_remark_t -= dt
	_sync_stack(p)
	_point(dt)
	if not bool(saved.loaded):
		if str(p.mode) == "cargo_bike" and rider_xz().distance_to(_bike_xz()) < BOARD_M: _load(p)
		_families(dt)
		return
	mission.content.notes_wait()   # both eyes on the kits
	if str(p.mode) != "cargo_bike":
		_unload(p)
		return
	# The cargo bike's bell: player.gd rings B only on other wheels and main.gd's Use only on those too, so the
	# beat rings it (Audio accepts the cargo bike); the touch bell button already works.
	if Input.is_action_just_pressed("bell"): ring()
	saved.seconds = float(saved.seconds) + dt
	_air = _air + dt if not p.grounded() else _air
	_t += dt
	if _t >= SAMPLE: _sample(p)
	_scoop()
	if not spilled.is_empty():
		for friend in HELPERS.friends(mission.content.main): _scoop(friend)
	_families(dt)
	_lean(dt)
	var side := lerpf(VIEW_STANDING, VIEW_SLOW, smoothstep(.3, 2.5, flat_speed()))
	GAZE.toward(p, p.rotation.y - lerpf(side, VIEW_FAST, smoothstep(3.0, 9.0, flat_speed())), VIEW_DOWN, dt, 2.5)
	mission.hud.show_load(int(saved.load.aboard), float(saved.load.wobble), dt)
	var drop := _drop()
	if drop.is_finite() and rider_xz().distance_to(drop) < RULES.ARRIVE_M and flat_speed() < 3.5: _arrive()

func _bike_xz() -> Vector2:
	return Vector2(float(saved.bike[0]), float(saved.bike[1]))

func _park_bike(at: Vector2):
	saved.bike = [at.x, at.y]
	bike.visible = true
	bike.global_position = ground(at)
	var drop := _drop()
	bike.rotation.y = facing_yaw(at, drop) if drop.is_finite() else 0.0
	_stack_count = -1

# The arrow over a kit on the road.
func _point(dt: float):
	_arrow_t += dt
	for kit in spilled:
		if not is_instance_valid(kit.node): continue
		var arrow: Node3D = kit.node.get_node("arrow")
		arrow.position.y = .95 + .12 * sin(_arrow_t * 4.0)
		arrow.rotation.y += dt * 1.6

func _load(p: Node3D):
	saved.loaded = true
	var at := _bike_xz()
	p.global_position = ground(at) + Vector3.UP * .05
	p.rotation.y = bike.rotation.y
	p.velocity = Vector3.ZERO; p.speed = 0.0
	p.reset_physics_interpolation()
	bike.visible = false
	_last_speed = 0.0; _last_heading = Vector2.ZERO; _air = 0.0; _t = 0.0
	_stack_count = -1
	mission.sound("bicycle_bell")
	mission.tell()
	save_now()

func _unload(p: Node3D):
	saved.loaded = false
	_park_bike(rider_xz() + Vector2(p.global_basis.x.x, p.global_basis.x.z).normalized() * 1.6)
	mission.hud.hide_load()
	mission.tell()
	save_now()

# --- the stack on the deck -----------------------------------------------------------------------
func _sync_stack(p: Node3D):
	var n := int(saved.load.aboard)
	var parent: Node3D = p.visual if bool(saved.loaded) else bike   # it leans and falls over with the bike
	if not is_instance_valid(parent): return
	if n == _stack_count and is_instance_valid(stack) and stack.get_parent() == parent: return
	_stack_count = n
	if is_instance_valid(stack): stack.queue_free()
	stack = PROPS.stack(STACK_KINDS.slice(0, n))
	parent.add_child(stack)
	stack.position = DECK

func _lean(dt: float):
	if not is_instance_valid(stack): return
	_wobble_t += dt * (6.0 + float(saved.load.wobble) * 10.0)
	var w := float(saved.load.wobble)
	var lean := deg_to_rad(RULES.LEAN_MAX_DEG) * w
	stack.rotation.z = -float(saved.load.lean) * lean + sin(_wobble_t) * lean * .45
	stack.rotation.x = cos(_wobble_t * .7) * lean * .3

func _sample(p: Node3D):
	var speed := flat_speed(); var dir := heading()
	var accel := (speed - _last_speed) / _t
	var turn: float = _last_heading.angle_to(dir) / _t if _last_heading != Vector2.ZERO and speed > 1.0 else 0.0
	var landed := 0.0
	if p.grounded() and _air > 0.0:
		landed = _air; _air = 0.0
	var event: String = RULES.ride_sample(saved.load, accel, turn * speed, speed, landed, _t, mission.level())
	_last_speed = speed; _last_heading = dir; _t = 0.0
	match event:
		"spill": _spill(p)
		"jolt":
			if _remark_t <= 0.0:
				_remark_t = REMARK_COOLDOWN
				mission.sound("party_bump", null, -9.0)
		"streak":
			mission.sound("coin_pickup", null, -5.0, 1.0 + .08 * int(saved.load.streak))

func _spill(p: Node3D):
	var kind: String = STACK_KINDS[clampi(int(saved.load.aboard), 0, STACK_KINDS.size() - 1)]
	var side := Vector2(p.global_basis.x.x, p.global_basis.x.z).normalized() * (1.0 if float(saved.load.lean) >= 0.0 else -1.0)
	var at := rider_xz() + side * 2.4 - heading() * 1.5
	saved.spilled.append({"kind": kind, "xz": [at.x, at.y]})
	_lay_kit(kind, at, true, p.global_position + Vector3.UP * 1.3)
	if not saved.get("scoop_told", false):
		saved.scoop_told = true
		mission.content.main.msg = "Ride over it to scoop it up."
	mission.sound("party_bump", null, -2.0)
	if _remark_t <= 2.0: _remark_t = 2.0
	_stack_count = -1
	save_now()

func _lay_kit(kind: String, at: Vector2, bounce: bool, from := Vector3.ZERO):
	var node := Node3D.new(); node.name = "SpilledKit"
	var crate: Node3D = PROPS.kit(kind); node.add_child(crate); crate.rotation = Vector3(.25, .8, .15)
	var arrow: Node3D = PROPS.tip_arrow(); node.add_child(arrow); arrow.name = "arrow"; arrow.position.y = .95; arrow.scale = Vector3.ONE * .7
	root.add_child(node)
	var rest: Vector3 = ground(at) + Vector3.UP * .05
	spilled.append({"node": node, "xz": at, "kind": kind})
	if not bounce:
		node.global_position = rest
		return
	node.global_position = from
	var tween := node.create_tween()
	tween.tween_method(_arc.bind(node, from, rest, 1.4, 0.0), 0.0, 1.0, .55)
	tween.tween_property(node, "global_position", rest + Vector3.UP * .35, .12).set_ease(Tween.EASE_OUT)
	tween.tween_property(node, "global_position", rest, .12).set_ease(Tween.EASE_IN)

func _scoop(friend: Node3D = null):
	var here := rider_xz() if not friend else Vector2(friend.global_position.x, friend.global_position.z)
	for i in range(spilled.size() - 1, -1, -1):
		var kit: Dictionary = spilled[i]
		if here.distance_to(kit.xz) > RULES.SCOOP_M: continue
		if friend and absf(friend.global_position.y - ground(kit.xz).y) > 2.5: continue
		if is_instance_valid(kit.node): kit.node.queue_free()
		spilled.remove_at(i)
		for j in saved.spilled.size():
			if Vector2(float(saved.spilled[j].xz[0]), float(saved.spilled[j].xz[1])).distance_to(kit.xz) < .05:
				saved.spilled.remove_at(j); break
		RULES.scoop(saved.load)
		_stack_count = -1
		mission.sound("party_pickup")
		if friend:
			HELPERS.credit(mission.content.main, friend, RULES.QUEST, "Kit rescued · %d/%d aboard" % [saved.load.aboard, RULES.KITS])
			save_now()

func friend_guide(p: Node3D) -> Dictionary:
	if not saved.loaded: return {}
	var here := Vector2(p.global_position.x, p.global_position.z)
	var best := INF
	var job := {}
	for kit in spilled:
		var d := here.distance_squared_to(kit.xz)
		if d >= best: continue
		best = d
		job = {"objective": "Ride over the dropped kit", "at": ground(kit.xz)}
	if not job.is_empty(): return job
	for f in families:
		if f.done: continue
		var d := here.distance_squared_to(f.zone_xz)
		if d >= best: continue
		best = d
		job = {"objective": "Slow down · X to hand out a flyer", "at": ground(f.zone_xz)}
	return job

func friend_action(p: Node3D, press: bool) -> String:
	if not saved.loaded or mission.blocked(): return ""
	var here := Vector2(p.global_position.x, p.global_position.z)
	for i in families.size():
		var f: Dictionary = families[i]
		if f.done or here.distance_to(f.zone_xz) > RULES.WAVE_ZONE_M or absf(p.global_position.y - ground(f.zone_xz).y) > 2.5: continue
		if press:
			var v := Vector2(p.velocity.x, p.velocity.z)
			if v.length() > RULES.WAVE_SPEED:
				mission.content.main.coop.say_to(p, "Slow down to hand out a flyer")
			else:
				_hand_flyer(i, p)
				HELPERS.credit(mission.content.main, p, RULES.QUEST, "Flyer delivered · %d/%d families" % [saved.load.flyers, families.size()])
				save_now()
		return "Hand out a flyer"
	return ""

# --- families along the route (optional flyer beats) ----------------------------------------------
func _families(_dt: float):
	if not saved.get("families") is Array: _plan_families()
	if not saved.get("families") is Array: return
	if families.is_empty() and not saved.families.is_empty(): _stage_families()
	var here := rider_xz()
	for i in families.size():
		var f: Dictionary = families[i]
		if f.done or here.distance_to(f.zone_xz) > RULES.WAVE_ZONE_M: continue
		if not bool(saved.loaded): continue
		if RULES.wave_ok(flat_speed(), mission.bell_age()): _hand_flyer(i)
		elif not _too_fast_hinted and flat_speed() > RULES.WAVE_SPEED:
			_too_fast_hinted = true
			say("A family's waving! Slow down and ring your bell.", 4.0)

# Three spots along the guide's route to the daycare, on dry pavement beside the street.
func _plan_families():
	var guide = mission.content.main.lifestyle.guide if mission.content.main.get("lifestyle") else null
	var road = guide.road if guide and guide.get("road") else null
	var drop := _drop()
	if road == null or not road.ready or road.path.size() < 2 or not drop.is_finite() or road.destination.distance_to(drop) > 30.0: return
	var total: float = road.length()
	if total < 150.0:
		saved.families = []
		return
	var w: Node = mission.content.main.get_node_or_null("World")
	var out: Array = []
	for f in RULES.FAMILY_AT:
		var s: float = road.progress + (total - road.progress) * float(f)
		var sample: Array = road.sample(s, 6.0)
		var on: Vector2 = sample[0]; var along: Vector2 = sample[1]
		for off in FAMILY_SIDE:
			var spot: Vector2 = on + along.orthogonal() * float(off)
			if w and (not w._poly_at(spot).is_empty() or w._wet_at(spot) or w.in_carriageway(spot, .4)): continue
			out.append({"zone": [on.x, on.y], "spot": [spot.x, spot.y]})
			break
	saved.families = out

func _stage_families():
	for i in saved.families.size():
		var row: Dictionary = saved.families[i]
		var zone := Vector2(float(row.zone[0]), float(row.zone[1])); var spot := Vector2(float(row.spot[0]), float(row.spot[1]))
		var ring: MeshInstance3D = PROPS.wave_ring(ground, zone); root.add_child(ring)
		var entry := {"zone_xz": zone, "spot": spot, "ring": ring, "done": float(i) in saved.waved or i in saved.waved, "parent": null}
		families.append(entry)
		ring.visible = not entry.done
		var yaw := facing_yaw(spot, zone)
		person(PROPS.PARENT_ROWS[i % PROPS.PARENT_ROWS.size()], ground(spot), yaw, _got_parent.bind(entry), "wave")
		var side := (zone - spot).normalized().orthogonal() * .9
		person(PROPS.KID_ROWS[(i + 1) % PROPS.KID_ROWS.size()], ground(spot + side), yaw, Callable(), "wave")

func _got_parent(node: Node3D, entry: Dictionary):
	entry.parent = node

# A thrown thing's path: from -> to with a hop of `height`, spinning `spin` radians.
func _arc(t: float, node: Node3D, from: Vector3, to: Vector3, height: float, spin: float):
	if not is_instance_valid(node): return
	node.global_position = from.lerp(to, t) + Vector3.UP * sin(t * PI) * height
	if spin != 0.0: node.rotation.y = t * spin

func _hand_flyer(i: int, friend: Node3D = null):
	var f: Dictionary = families[i]
	f.done = true
	saved.waved.append(i)
	saved.load.flyers = int(saved.load.flyers) + 1
	if is_instance_valid(f.ring): f.ring.visible = false
	var paper: MeshInstance3D = PROPS.flyer(); root.add_child(paper)
	var from: Vector3 = (friend if friend else rider()).global_position + Vector3.UP * 1.4
	var to: Vector3 = ground(f.spot) + Vector3.UP * 1.3
	paper.global_position = from
	var tween := paper.create_tween()
	tween.tween_method(_arc.bind(paper, from, to, 1.2, 9.0), 0.0, 1.0, .6)
	tween.tween_callback(paper.queue_free)
	mission.sound("party_pickup", null, -2.0, 1.2)
	if is_instance_valid(f.parent): PROPS.hop(f.parent, true)

# --- the end of the ride ------------------------------------------------------------------------
func _arrive():
	var load: Dictionary = saved.load
	var result := {"stars": RULES.kit_stars(load), "aboard": int(load.aboard), "spills": int(load.spills), "scooped": int(load.scooped),
		"flyers": int(load.flyers), "best_streak": int(load.best_streak), "seconds": snappedf(float(saved.seconds), .1), "causes": load.get("causes", {})}
	mission.sound("party_cup")
	if is_instance_valid(stack): stack.queue_free()
	saved.loaded = false
	mission.complete(result)

func _near_family() -> bool:
	for f in families:
		if not f.done and rider_xz().distance_to(f.zone_xz) < RULES.WAVE_ZONE_M * 1.6: return true
	return false

func ring():
	var host: Node = mission.content.main
	if host.has_method("ring_bell_action"): host.ring_bell_action()

func use(p: Node3D) -> bool:
	if bool(saved.loaded) and str(p.mode) == "cargo_bike":
		if not _near_family(): return false   # Use stays free for the rest of the city
		ring()
		return true
	if bool(saved.loaded) or not built or rider_xz().distance_to(_bike_xz()) > USE_M: return false
	p.mode = "cargo_bike"
	_load(p)
	return true

func prompt() -> String:
	if bool(saved.loaded):
		return "F: ring the bell" if _near_family() else ""
	if not built or rider_xz().distance_to(_bike_xz()) > USE_M: return ""
	return "F: ride Tina's cargo bike"

# One line per state (the mission card collapses to it; a changing line would keep re-opening the card).
func instruction() -> String:
	return "Hop on Tina's cargo bike" if not bool(saved.loaded) else "Ride the kits to the play space"

func marks() -> Array:
	if not bool(saved.loaded): return [mark(_bike_xz(), "Tina's cargo bike", "Right here")]
	var drop := _drop()
	return [mark(drop, "Play space", "Stop here")] if drop.is_finite() else []

func progress() -> Dictionary:
	return {"visible": false}

func on_blocked(blocked: bool):
	if blocked: _t = 0.0; _last_heading = Vector2.ZERO

func end():
	if is_instance_valid(stack): stack.queue_free()
	mission.hud.hide_load()
