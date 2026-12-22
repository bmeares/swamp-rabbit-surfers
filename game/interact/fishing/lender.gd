extends Node3D
# Frank Duckett's rods. They lean on a piece of fence by the water, with a note, wherever he thought somebody might stop.
# Whoever borrows one has it from then on; he does not count them.
const TACKLE = preload("res://interact/fishing/tackle.gd")
const HUD = preload("res://ui/hud.gd")
const REACH := 3.4
const FAR_M := 130.0
const NOTE := {"name": "A note on the fence", "line": "", "letter": "Borrow it. Bring it back whenever.\nFrank", "go": "Thanks, Frank", "new": false}
# where the fence stands and which way the water lies from it
const PLACES := [
	{"at": Vector2(-1113.9, -710.3), "to": Vector2(-1108.2, -717.0)},      # Unity Park, near the start of Free Play
	{"at": Vector2(-12.6, 121.5), "to": Vector2(-3.0, 119.0)},             # Falls Park, the lower lawn at the big pool
	{"at": Vector2(-199.0, -353.6), "to": Vector2(-190.0, -357.0)},        # beside the trail at Linky Stone Park
	{"at": Vector2(-1841.5, -2602.4), "to": Vector2(-1833.0, -2597.0)},    # a minute from the Swamp Rabbit Cafe
	{"at": Vector2(-3549.0, -9133.4), "to": Vector2(-3549.5, -9122.0)},    # Furman Lake, where he fishes himself
]
# His own rod lies in a forked stick at Furman Lake, with a line in the water. Nobody has ever seen it move much.
const HIS := Vector2(-3550.9, -9130.7)
const HIS_FLOAT := Vector3(-3551.6, 26.98, -9124.6)
var fishing: Node
var _stands: Array = []        # {node, rods}
var _near := {}
var _t := 0.0
var _his: Node3D               # his rod
var _float: MeshInstance3D
var _dip := 6.0                # s until the float moves

func _ready():
	name = "FrankRods"
	for place in PLACES: _build(place)
	_build_his()
	_show_rods()

func _build(place: Dictionary):
	var n := Node3D.new()
	var way: Vector2 = place.to - place.at
	var ground: Vector3 = fishing.main.ground(place.at)
	add_child(n)
	n.global_position = ground
	n.rotation.y = atan2(-way.x, -way.y)
	n.add_child(TACKLE.piece("stand"))
	var note := TACKLE.piece("note")
	note.position = Vector3(-.36, .50, .115)
	n.add_child(note)
	var rods := []
	for k in 2:
		var rod := TACKLE.piece("rod")
		rod.position = Vector3(.10 - k * .30, .0, .40)
		rod.rotation = Vector3(-.40, 0, .07 - k * .16)
		n.add_child(rod)
		rods.append(rod)
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false): m.visibility_range_end = FAR_M
	var rail := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(1.96, .82, .14)
	shape.position.y = .41
	rail.add_child(shape)
	n.add_child(rail)
	_stands.append({"node": n, "rods": rods})

func _build_his():
	_his = Node3D.new()
	add_child(_his)
	_his.global_position = fishing.main.ground(HIS)
	_his.rotation.y = atan2(HIS.x - HIS_FLOAT.x, HIS.y - HIS_FLOAT.z)
	var stick := TACKLE.piece("fork")
	stick.position = Vector3(0, 0, -.18)
	_his.add_child(stick)
	var rod := TACKLE.piece("rod")
	rod.position = Vector3(0, .06, .62)
	rod.rotation.x = -1.02
	rod.set_instance_shader_parameter("bend", .05)
	rod.set_instance_shader_parameter("way", Vector3.FORWARD)
	_his.add_child(rod)
	_float = TACKLE.piece("float")
	_float.top_level = true
	_float.scale = Vector3.ONE * TACKLE.FLOAT_M * 1.3
	_his.add_child(_float)
	_float.global_position = HIS_FLOAT
	var line := TACKLE.thread_mesh()
	line.top_level = true
	_his.add_child(line)
	var tip: Vector3 = TACKLE.tip_of(rod, .05, Vector3.FORWARD)
	line.global_position = tip
	line.set_instance_shader_parameter("start", Vector3.ZERO)
	line.set_instance_shader_parameter("end", HIS_FLOAT + Vector3.UP * TACKLE.FLOAT_M * 1.3 * 1.22 - tip)
	line.set_instance_shader_parameter("sag", .35)
	for m: MeshInstance3D in _his.find_children("*", "MeshInstance3D", true, false): m.visibility_range_end = FAR_M

# It rides on the small waves, and now and then it nods.
func _bob_his(dt: float):
	_dip -= dt
	if _dip < -.5: _dip = randf_range(5.0, 14.0)
	var t := Time.get_ticks_msec() * .001
	_float.global_position = HIS_FLOAT + Vector3.UP * (.012 * sin(t * 1.9) - (.05 * sin(-_dip * TAU) if _dip < 0.0 else 0.0))

# The rod that comes with his letter, for the letter's page (home/home.gd letter_gift).
static func in_the_mail() -> Dictionary:
	var parcel := Node3D.new()
	var rod := TACKLE.piece("rod")
	rod.basis = Basis(Vector3.BACK, -.80) * Basis(Vector3.UP, .7)
	rod.position = -(rod.basis * Vector3(0, .40, 0))      # the cork, the reel and the first two rings; the tip is far out of the picture
	parcel.add_child(rod)
	return {"model": parcel, "camera": Vector3(0, .1, 1.35), "target": Vector3.ZERO, "fov": 38.0, "wall": false}

func _show_rods():
	var hers: bool = fishing.has_rod()
	for s in _stands: s.rods[0].visible = not hers

func near(p: Node3D) -> Dictionary:
	for s in _stands: if s.node.global_position.distance_to(p.global_position) < REACH: return s
	return {}

func _process(dt: float):
	var me: Node3D = fishing.main.me()
	if me and me.global_position.distance_squared_to(HIS_FLOAT) < 3600.0: _bob_his(dt)
	_t -= dt
	if _t <= 0.0:
		_t = .25
		_near.clear()
		if fishing.main.me() == null or fishing.main.menus == null or fishing.main.menus.title_ui != null: return
		_show_rods()
		if fishing.has_rod(): return
		for r in fishing.main.local_riders():
			var s := near(r)
			if not s.is_empty() and fishing.why_not(r) == "" and not fishing.water.spot(r).is_empty(): _near[r] = s
	if _near.is_empty() or ControllerUI.blocks_gameplay(): return
	var main: Node = fishing.main
	if offered(main.me()) and not HUD.is_prompt(main.hud_prompt): main.hud_prompt += "\nF to borrow a fishing rod"
	if main.coop == null: return
	for m in main.coop.members:
		if is_instance_valid(m.rider) and offered(m.rider) and m.rider._ijp("use"): borrow(m.rider)

func offered(p: Node) -> bool:
	return _near.has(p) and not fishing.has_rod()

func borrow(p: Node) -> bool:
	if not offered(p): return false
	var rod: MeshInstance3D = _near[p].rods[0]
	var from := rod.global_transform
	if not fishing.start(p, NOTE.merged({"rod": from})): return false
	fishing.give_rod()
	_near.clear()
	_show_rods()
	return true
