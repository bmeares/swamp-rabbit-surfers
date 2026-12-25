extends Node3D
# Knox's flying lessons: q_jetpack_licence, q_pilot_licence, q_sightseeing_flight. Whoever takes one is lent what it needs: a
# jetpack from the stand on Tower Ramp, or the trainer, which waits at the end of the runway with its nose on the first ring.
# The rings are a line to fly along, not a circle to hunt round: the next one is gold, the one after it pale, the rest are not
# there yet. They follow the save (step and count), so they are back after a break, a crash or a retry. Nothing is timed and a
# missed ring simply waits. The way home from a flight is a line of pale rings down to the runway; they do not count.
const PROMPTS = preload("res://ui/input_prompts.gd")
const GEAR = preload("res://player/gear_visuals.gd")
const PLAYER = preload("res://player/player.gd")
const RAMP = preload("res://world/tower_drive.gd")
const GOLD := Color("f2b441")
const PALE := Color("fbe8bd")
const JETPACK := "q_jetpack_licence"
const PILOT := "q_pilot_licence"
const HOP := "q_sightseeing_flight"
const AIRPORT := "story:kgmu_flight_line"
const FALLS := "story:srt_falls_trailhead"
const FAR := 700.0           # m: nearer than this she goes by herself
const RUNWAY_10 := [Vector2(3900.0, -291.2), Vector2(5060.0, -265.0)]
const RUNWAY_01 := [Vector2(4807.4, 500.0), Vector2(4839.0, -1080.0)]
# x, height above the ground there, z
const COURSES := {
	"q_jetpack_licence:2": [Vector3(4640, 7, -560), Vector3(4690, 11, -556), Vector3(4738, 15, -543), Vector3(4781, 19, -514),
		Vector3(4808, 22, -469), Vector3(4814, 24, -417), Vector3(4796, 23, -368), Vector3(4752, 20, -340), Vector3(4703, 16, -353), Vector3(4664, 11, -390)],
	"q_jetpack_licence:3": [Vector3(-52, 17, 62), Vector3(-34, 22, 40), Vector3(-10, 26, 18), Vector3(20, 29, 8), Vector3(52, 31, 18), Vector3(70, 31, 50),
		Vector3(64, 30, 88), Vector3(40, 29, 122), Vector3(4, 28, 138), Vector3(-34, 27, 130), Vector3(-60, 23, 102), Vector3(-62, 16, 74)],
	"q_pilot_licence:0": [Vector3(4817, 24, -110), Vector3(4826, 46, -420), Vector3(4826, 64, -730), Vector3(4716, 78, -1010), Vector3(4440, 88, -1180), Vector3(4110, 92, -1230)],
	"q_pilot_licence:1": [Vector3(3000, 95, -1080), Vector3(1950, 95, -880), Vector3(960, 100, -640), Vector3(330, 105, -420), Vector3(20, 100, -40), Vector3(260, 95, 320)],
	"q_sightseeing_flight:0": [Vector3(3560, 34, -300), Vector3(1700, 90, 120), Vector3(120, 95, 330), Vector3(-560, 85, 340)],
	"q_sightseeing_flight:1": [Vector3(-960, 85, 60), Vector3(-1130, 85, -380), Vector3(-1010, 85, -790), Vector3(-560, 92, -930)],
	"land": [Vector3(1650, 88, -80), Vector3(3050, 72, -310), Vector3(3420, 52, -302), Vector3(3740, 32, -295)],
}

var content: Node
var course := ""             # the key of COURSES that stands in the sky now
var passed := 0
var _rings: Array[Node3D] = []
var _at := PackedVector3Array()
var _stand: Node3D           # the jetpack on its stand
var _look := 0.0
var _go := ""                # where the lesson takes her next
var _wear := false           # the jetpack is hers now
var _t := 0.0
var _was := Vector3.INF
var _gold: StandardMaterial3D
var _pale: StandardMaterial3D
static var _mesh := {}

func _ready():
	name = "Flight"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_gold = _paint(GOLD, .55)
	_pale = _paint(PALE, .25)

static func _paint(c: Color, glow: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = .55
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = glow
	m.rim_enabled = true
	m.rim = .5
	return m

# --- what is lent -----------------------------------------------------------------------------------------------------------
static func _state(save: Dictionary, id: String) -> Dictionary:
	var quests = save.get("quests", {})
	var qs = quests.get(id) if quests is Dictionary else null
	return qs if qs is Dictionary else {}

# main._apply_play
static func loans_jetpack(save: Dictionary) -> bool:
	var qs := _state(save, JETPACK)
	return not qs.is_empty() and int(qs.get("step", 0)) >= 2

# main._plane_use
static func loans_plane(save: Dictionary) -> bool:
	return not _state(save, PILOT).is_empty()

# The lesson under way, with its step: ["", -1] for none.
func lesson() -> Array:
	if not is_instance_valid(content) or not is_instance_valid(content.main) or content.main.free_play(): return ["", -1]
	if preload("res://ui/input_guard.gd").competition_active(content.main): return ["", -1]
	var sc: Node = content.main.get_node_or_null("StoryCoop")
	if sc and sc.guest() and sc.shared(): return ["", -1]
	for id in [JETPACK, PILOT, HOP]:
		var qs := _state(content.st(), id)
		if not qs.is_empty() and content.quest_reachable(content.data.quests[id]): return [id, int(qs.get("step", 0))]
	return ["", -1]

# main._plane_use and main._on_crash: a lesson begins at the end of the runway, lined up.
func runway_start():
	var now := lesson()
	if now[0] == PILOT: return _lined_up(RUNWAY_01)
	if now[0] == HOP: return _lined_up([RUNWAY_10[1], RUNWAY_10[0]])
	return null

func _lined_up(way: Array) -> Transform3D:
	var dir: Vector2 = (way[1] - way[0]).normalized()
	return Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.y)), content.main.ground(way[0]) + Vector3.UP * .3)

static func words(mode: String) -> String:
	match PROMPTS.device():
		"pad": return "Hold A to climb, lean forward to fly." if mode == "jetpack" else "RT for speed. Pull the right stick back to lift off, steer with the left."
		"touch": return "Hold Jump to climb, push forward to fly." if mode == "jetpack" else "Use the throttle for speed, then lift the nose."
	return "Hold %s to climb, W to fly." % PROMPTS.key("jump") if mode == "jetpack" else "W for speed. Up lifts the nose, A and D steer."

# content._step_begin: the airport is three miles out of town, so nobody has to ride there and back for a lesson.
func began(id: String):
	if id not in [JETPACK, PILOT, HOP]: return
	var n := int(content.st().quests[id].step)
	_wear = id == JETPACK and n == 2
	_go = AIRPORT if n == 0 else FALLS if id == JETPACK and n == 3 else ""

# As soon as she has her hands free: over there, or into the straps.
func _hand_over(p: Node3D):
	var main: Node = content.main
	if (_go == "" and not _wear) or p.parked or main.travel_pending or content._mission_resetting or content.talk.visible or ControllerUI.blocks_gameplay(): return
	if main.cutscenes and main.cutscenes.active() or lesson()[0] == "": return
	if _wear:
		main._apply_play(p)
		if p.mode != "jetpack" and not p.select_vehicle("jetpack"): return
		_wear = false
		main.msg = words("jetpack")
		return
	var at = content.place(_go)
	var falls := _go == FALLS
	_go = ""
	if not at is Vector3 or p.global_position.distance_to(at) < FAR: return
	await main.teleport(at)
	if not is_inside_tree() or not is_instance_valid(p) or lesson()[0] == "": return
	var to = _at[0] if falls and not _at.is_empty() else content.quest_destination(lesson()[0])
	if to is Vector3:
		p.rotation.y = atan2(p.global_position.x - to.x, p.global_position.z - to.z)
		p._cam_fresh = true
	main.msg = "Falls Park. Up you go!" if falls else "The downtown airport."

# --- what the guide says ------------------------------------------------------------------------------------------------------
func flying() -> bool:
	return course != "" and content.main.me() != null and content.main.me().mode in ["plane", "jetpack"]

# The next ring, the plane to take, or null: content.quest_destination.
func goal(id: String):
	var now := lesson()
	if now[0] != id: return null
	var p: Node3D = content.main.me()
	if id != JETPACK and p and p.mode != "plane": return content.main.planes[-1].global_position if not content.main.planes.is_empty() else null
	return _at[passed] if passed < _at.size() else null

func instruction(id: String) -> String:
	var p: Node3D = content.main.me()
	var sp: Dictionary = content.step(id)
	if id != JETPACK and p and p.mode != "plane": return "Climb into the plane on Tower Ramp."
	if id == JETPACK and p and p.mode != "jetpack": return "Put the jetpack on."
	if sp.type == "land_at": return "Follow the pale rings down to the runway."
	return "Fly through the rings · %d of %d" % [int(content.st().quests[id].get("n", 0)), int(sp.rings)]

# --- the rings ------------------------------------------------------------------------------------------------------------------
func _radius() -> float:
	return 5.5 if course.begins_with(JETPACK) else 17.0

func _wanted() -> String:
	var now := lesson()
	if now[0] == "": return ""
	var sp: Dictionary = content.step(now[0])
	if sp.type == "land_at": return "land"
	var key := "%s:%d" % now
	return key if sp.type == "fly_through" and COURSES.has(key) else ""

func _physics_process(dt: float):
	if content == null or content.main == null or content.main.me() == null: return
	_look -= dt
	if _look <= 0.0:
		_look = .25
		_jetpack_stand()
		_hand_over(content.main.me())
		var want := _wanted()
		var n := 0
		if want != "" and want != "land": n = int(content.st().quests[lesson()[0]].get("n", 0))
		if want != course or (want != "land" and n != passed): _set_out(want, n)
	if course == "" or _rings.is_empty(): return
	var p: Node3D = content.main.me()
	var here: Vector3 = p.global_position + Vector3.UP * (1.0 if p.mode != "plane" else 1.5)
	if p.mode == "jetpack" and course.begins_with(JETPACK) and passed < _at.size() and here.distance_to(_at[passed]) < 160.0: p.fuel = maxf(p.fuel, .6)   # a lesson never runs dry
	_t += dt
	if passed < _rings.size():
		_rings[passed].scale = Vector3.ONE * (1.0 + .035 * sin(_t * 3.2))
		if p.mode in ["jetpack", "plane"] and _through(_was, here): _pass()
	_was = here

# From one frame to the next she went through it, or is inside it.
func _through(from: Vector3, to: Vector3) -> bool:
	var r := _radius()
	var c := _at[passed]
	if to.distance_to(c) < r * .8: return true
	if not from.is_finite() or from.distance_to(to) > 40.0: return false
	var n: Vector3 = _rings[passed].global_basis.y.normalized()
	var a := n.dot(from - c)
	var b := n.dot(to - c)
	return a * b <= 0.0 and not is_equal_approx(a, b) and from.lerp(to, a / (a - b)).distance_to(c) < r

func _pass():
	var ring := _rings[passed]
	passed += 1
	var audio := get_node_or_null("/root/Audio")
	if audio: audio.play_event("coin_pickup", null, 2.0, 1.0 + .06 * passed)
	var tw := ring.create_tween().set_parallel(true)
	tw.tween_property(ring, "scale", Vector3.ONE * 1.35, .28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.chain().tween_property(ring, "scale", Vector3.ONE * .01, .22)
	tw.chain().tween_callback(ring.hide)
	_show()
	if course == "land": return
	var id := str(lesson()[0])
	content.st().quests[id].n = passed
	if passed >= int(content.step(id).rings): content.advance(id)

func _set_out(want: String, n: int):
	for r in _rings: r.queue_free()
	_rings.clear()
	_at.clear()
	course = want
	passed = n
	_was = Vector3.INF
	if want == "": return
	for q: Vector3 in COURSES[want]: _at.append(content.main.ground(Vector2(q.x, q.z)) + Vector3.UP * q.y)
	for i in _at.size():
		var ring := MeshInstance3D.new()
		ring.mesh = _torus(_radius())
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring)
		var way := (_at[mini(i + 1, _at.size() - 1)] - _at[maxi(i - 1, 0)]).normalized()
		var side := way.cross(Vector3.UP).normalized()
		ring.global_transform = Transform3D(Basis(side, way, side.cross(way)), _at[i])
		ring.visible = false
		_rings.append(ring)
	_show()

func _show():
	for i in range(passed, _rings.size()):
		_rings[i].visible = i <= passed + 1 or course == "land"
		_rings[i].material_override = _gold if i == passed and course != "land" else _pale

# A plump ring, a bit flat like a cookie cutter, with little beads around it.
static func _torus(r: float) -> Mesh:
	if _mesh.has(r): return _mesh[r]
	var st := SurfaceTool.new()
	var body := TorusMesh.new()
	body.inner_radius = r
	body.outer_radius = r * 1.17
	body.rings = 56
	body.ring_segments = 14
	st.append_from(body, 0, Transform3D(Basis.from_scale(Vector3(1, 1.7, 1)), Vector3.ZERO))
	var bead := SphereMesh.new()
	bead.radius = r * .062
	bead.height = r * .124
	bead.radial_segments = 12
	bead.rings = 6
	for i in 12:
		var a := TAU * i / 12.0
		st.append_from(bead, 0, Transform3D(Basis(), Vector3(cos(a), 0, sin(a)) * r * 1.2))
	_mesh[r] = st.commit()
	return _mesh[r]

# --- the jetpack on Tower Ramp -----------------------------------------------------------------------------------------------------
func _jetpack_stand():
	var now := lesson()
	var due: bool = now[0] == JETPACK and int(now[1]) < 2
	if due == is_instance_valid(_stand): return
	if not due:
		_stand.queue_free()
		_stand = null
		return
	var at = content.place("story:kgmu_jetpack_stand")
	if not at is Vector3: return
	_stand = Node3D.new()
	add_child(_stand)
	_stand.global_transform = Transform3D(Basis(Vector3.UP, RAMP.YAW), at)
	for x in [-.36, .36]: GEAR.box(_stand, Vector3(.1, 1.25, .1), Vector3(x, .62, .1), Color("8a5a34"), Vector3(4, 0, 0))
	GEAR.box(_stand, Vector3(.92, .1, .12), Vector3(0, 1.24, .06), Color("a9713f"))
	GEAR.box(_stand, Vector3(1.0, .1, .7), Vector3(0, .05, .1), Color("a9713f"))
	var path: String = PLAYER.VEHICLE % "jetpack"
	if ResourceLoader.exists(path):
		var pack: Node3D = load(path).instantiate()
		_stand.add_child(pack)
		pack.position = Vector3(0, .86, -.14)
