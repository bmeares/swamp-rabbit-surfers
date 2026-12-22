extends Node3D
# Three flower beds beside her porch, between the steps and the neighbor's lawn. Choose a packet, sow, water: the next
# morning they bloom. She cuts a bunch for a neighbor or for her table, and a morning later the bed blooms again. A bed that
# waits simply waits. What grows is in save.home.beds, extra seed packets (from letters) in save.home.seeds.
const FLOWERS = preload("res://home/flowers.gd")
const POSES = preload("res://home/poses.gd")
const SOUNDS = preload("res://home/sounds.gd")
const FEEL = preload("res://player/feel_prefs.gd")
const KIT = preload("res://home/decor_kit.gd")
const SPOTS := [Vector2(5.05, 4.7), Vector2(6.90, 4.7), Vector2(8.75, 4.7)]   # on the lot, metres
const REACH := .95
const WORDS := {"": "F: Plant some flowers", "sown": "F: Water the seeds", "cut": "F: Plant something new"}
# What she does at a bed: the pose, how long it takes, and when the bed changes.
const WORK := {
	"sow": {"clip": "sow", "secs": 2.3, "at": 1.5, "sound": "seeds", "db": -9.0},
	"water": {"clip": "pour", "secs": 2.9, "at": 1.7, "sound": "pour", "db": -13.0},
	"cut": {"clip": "kneel", "secs": 1.9, "at": 1.1, "sound": "snip", "db": -10.0},
}

var home: Node
var _beds: Array[Node3D] = []
var _drawn := ["-", "-", "-"]
var _words := ["", "", ""]
var _job := {}                           # {p, bed, kind, name, t, from, to, done}
var _cam: Camera3D
var _cam_from := Transform3D.IDENTITY
var _prop: Node3D
var _drops: CPUParticles3D

func _ready():
	name = "FlowerGarden"

# --- the save ------------------------------------------------------------------------------------------------------------
func beds() -> Array:
	var h: Dictionary = home.state()
	if not h.get("beds") is Array: h.beds = []
	while h.beds.size() < SPOTS.size(): h.beds.append({})
	return h.beds

func stage(i: int) -> String: return str(beds()[i].get("stage", ""))
func kind(i: int) -> String: return str(beds()[i].get("kind", ""))

# The packets she has: three from the start, the others as they come.
func packets() -> Array:
	var got: Array = home.state().get("seeds", [])
	return FLOWERS.KINDS.filter(func(k): return k in FLOWERS.FIRST or k in got)

func add_packet(id: String):
	var h: Dictionary = home.state()
	if not h.get("seeds") is Array: h.seeds = []
	if id in FLOWERS.KINDS and id not in h.seeds: h.seeds.append(id)

# A new morning, whether she slept, rode through the night or came back another day.
func morning():
	for b in beds():
		match str(b.get("stage", "")):
			"wet", "cut": b.stage = "bloom"
			"sown": b.stage = "wet"      # the dew has started them, and they are as thirsty as before
	draw()

# --- in the yard -----------------------------------------------------------------------------------------------------------
# home.gd builds the house again now and then: the beds stand on it.
func build(exterior: Node3D):
	if get_parent(): get_parent().remove_child(self)
	exterior.add_child(self)
	for b in _beds: b.queue_free()
	_beds.clear()
	for i in SPOTS.size():
		var at: Vector2 = SPOTS[i]
		var half := FLOWERS.BED * .5
		var low := 0.0
		for x: float in [-half.x, half.x]:
			for z: float in [-half.z, half.z]: low += home._local_ground(at.x + x, at.y + z) * .25
		var bed := Node3D.new()
		bed.name = "Bed%d" % (i + 1)
		bed.position = Vector3(at.x, low, at.y)
		add_child(bed)
		_beds.append(bed)
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = Vector3(FLOWERS.BED.x + .08, .5, FLOWERS.BED.z + .08)
		body.add_child(shape)
		bed.add_child(body)
	_drawn = ["-", "-", "-"]
	draw()

func draw():
	if _beds.is_empty(): return
	for i in SPOTS.size():
		var now := stage(i) + kind(i)
		if now == _drawn[i]: continue
		_drawn[i] = now
		_words[i] = "F: Cut a bunch of " + FLOWERS.word(kind(i)).trim_prefix("Black-eyed ").to_lower() if stage(i) == "bloom" else str(WORDS.get(stage(i), ""))
		if kind(i) == "susan" and stage(i) == "bloom": _words[i] = "F: Cut a bunch of black-eyed Susans"
		var old := _beds[i].get_node_or_null("Plants")
		if old:
			_beds[i].remove_child(old)
			old.queue_free()
		var plants: Node3D = FLOWERS.bed(kind(i), stage(i), i)
		plants.name = "Plants"
		for m in plants.find_children("*", "GeometryInstance3D", true, false): m.visibility_range_end = 75.0
		_beds[i].add_child(plants)

func near(p: Node3D) -> int:
	if _beds.is_empty() or not home.has_key() or not home.on_ground(p) or p.get("parked") or not _job.is_empty(): return -1
	var l: Vector3 = home.lot_xf.affine_inverse() * p.global_position
	if l.x < 3.0 or l.x > 11.0 or l.z < 3.0 or l.z > 7.0 or absf(l.y) > 3.0: return -1
	var best := -1
	var least := REACH
	for i in SPOTS.size():
		var gap := Vector2(maxf(absf(l.x - SPOTS[i].x) - FLOWERS.BED.x * .5, 0), maxf(absf(l.z - SPOTS[i].y) - FLOWERS.BED.z * .5, 0)).length()
		if gap < least:
			least = gap
			best = i
	return best

func words(p: Node3D) -> String:
	var i := near(p)
	return _words[i] if i >= 0 else ""

func use(p: Node3D) -> bool:
	var i := near(p)
	if i < 0: return not _job.is_empty()
	match stage(i):
		"sown": _begin(p, i, "water")
		"bloom": _begin(p, i, "cut")
		"wet": return false
		_: _choose(i)
	return true

func _choose(i: int):
	var life = home.main.lifestyle
	life.close_panel()
	var page: Control = preload("res://home/seed_packets.gd").new()
	page.garden = self
	page.bed = i
	life.panel = page
	life.layer.add_child(page)
	if home.main.me(): home.main.me().parked = true

func sow(i: int, id: String):
	home.main.lifestyle.close_panel()
	var p: Node3D = home.main.me()
	if p: _begin(p, i, "sow", id)

# --- the work ---------------------------------------------------------------------------------------------------------------
func _begin(p: Node3D, i: int, work: String, id := ""):
	if p.get("mode") != "walk": p.select_vehicle("walk")
	POSES.install(p)
	var local: Vector3 = home.lot_xf.affine_inverse() * p.global_position
	var bed: Vector2 = SPOTS[i]
	# On the side she came from, at the rim, looking in.
	var side := Vector3(0, 0, 1)
	if absf(local.x - bed.x) > FLOWERS.BED.x * .5 and absf(local.z - bed.y) < FLOWERS.BED.z * .5: side = Vector3(signf(local.x - bed.x), 0, 0)
	elif local.z < bed.y: side = Vector3(0, 0, -1)
	var stand := Vector3(clampf(local.x, bed.x - .45, bed.x + .45), 0, clampf(local.z, bed.y - .2, bed.y + .2))
	if side.x != 0.0: stand.x = bed.x + side.x * (FLOWERS.BED.x * .5 + .34)
	else: stand.z = bed.y + side.z * (FLOWERS.BED.z * .5 + .34)
	stand.y = home._local_ground(stand.x, stand.z)
	var to: Transform3D = home.lot_xf * Transform3D(Basis.looking_at(-side, Vector3.UP), stand)
	_job = {"p": p, "bed": i, "work": work, "id": id, "t": -.40, "from": p.global_transform, "to": to, "done": false}
	p.parked = true
	p.velocity = Vector3.ZERO
	p.speed = 0.0
	home.main.msg = ""
	_open_eye(i, side)
	match work:
		"water": _hold(_can(), Vector3(-.04, .98, -.46))
		_: _drop_prop()

func _open_eye(i: int, side: Vector3):
	var now := get_viewport().get_camera_3d()
	if now == null: return
	_cam_from = now.global_transform
	_cam = Camera3D.new()
	_cam.name = "GardenCam"
	_cam.fov = 50.0
	_cam.far = 4000.0
	get_tree().root.add_child(_cam)
	# From across the bed, past the next one and toward the porch: her face, the flowers and her house in one picture.
	var bed: Vector3 = _beds[i].position
	var at := bed + Vector3(0, .62, 0) + side * .30
	var from := at + ((Vector3.RIGHT if side.x == 0.0 else Vector3.BACK) - side * .75).normalized() * 3.1 + Vector3.UP * .85
	from.y = maxf(from.y, home._local_ground(from.x, from.z) + 1.45)   # the sidewalk lies higher than the lawn
	_job.eye = home.lot_xf * Transform3D(Basis.looking_at(at - from, Vector3.UP), from)
	_cam.global_transform = _cam_from
	_cam.make_current()

func _process(dt: float):
	if _job.is_empty(): return
	var p: Node3D = _job.p
	if not is_instance_valid(p) or not is_visible_in_tree() or home.main.get("travel_pending") or (home.main.cutscenes and home.main.cutscenes.active()):
		_end(true)
		return
	_job.t += dt
	var t: float = _job.t
	var work: Dictionary = WORK[_job.work]
	p.parked = true
	p.velocity = Vector3.ZERO
	p.global_transform = _job.from.interpolate_with(_job.to, smoothstep(-.40, 0.0, t))
	if t > 0.0 and p.hold_clip != "home/" + work.clip and not _job.done:
		p.hold_clip = "home/" + work.clip
		SOUNDS.play(self, work.sound, work.db)
	if is_instance_valid(_cam):
		var k := 1.0 if FEEL.reduce_motion() else smoothstep(-.40, .55, t)
		_cam.global_transform = _cam_from.interpolate_with(_job.eye, k)
	if is_instance_valid(_drops): _drops.emitting = t > .35 and t < float(work.secs) - .6
	if is_instance_valid(_prop) and _job.work == "water": _prop.rotation.x = -.62 * smoothstep(.1, .5, t) * (1.0 - smoothstep(float(work.secs) - .5, float(work.secs) - .1, t))
	if t >= float(work.at) and not _job.done:
		_job.done = true
		_change()
	if t >= float(work.secs) + float(_job.get("after", 0.0)): _end()

func _change():
	var b: Dictionary = beds()[_job.bed]
	match _job.work:
		"sow":
			b.kind = _job.id
			b.stage = "sown"
			home.main.msg = "%s, all tucked in. They would love some water." % FLOWERS.word(_job.id)
		"water":
			b.stage = "wet"
			home.main.msg = "Good. They'll be in bloom by morning."
		"cut":
			b.stage = "cut"
			home.state().bunch = b.kind
			var friends := get_tree().get_first_node_in_group("friends")
			if friends: friends.add_gift("wildflowers")
			SOUNDS.play(self, "snip", -13.0, 1.08)
			home.main.msg = "A fresh bunch. Give it to a neighbor, or put it in a vase at home."
			_job.after = 1.5
			_job.p.hold_clip = "home/hold"
			_hold(FLOWERS.bunch(b.kind, false), Vector3(.0, 1.04, -.33))
	draw()
	var plants: Node3D = _beds[_job.bed].get_node("Plants")
	if _job.work == "water" and not FEEL.reduce_motion():   # the first green comes up while she watches
		plants.scale = Vector3(1, .72, 1)
		create_tween().tween_property(plants, "scale", Vector3.ONE, .7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	home.commit("")

func _end(broken := false):
	var p = _job.p
	_job = {}
	_drop_prop()
	if is_instance_valid(p):
		p.hold_clip = ""
		p.parked = false
		p.reset_physics_interpolation()
	if is_instance_valid(_cam):
		if not broken and is_instance_valid(p) and p.get("cam") and _cam.current:
			p.cam.global_transform = _cam.global_transform   # the follow camera eases on from here
			p.cam.make_current()
		_cam.queue_free()
	_cam = null

func _exit_tree():
	if not _job.is_empty(): _end(true)

# --- in her hands -------------------------------------------------------------------------------------------------------------
func _hold(thing: Node3D, at: Vector3):
	_drop_prop()
	_prop = thing
	_prop.position = at
	_job.p.add_child(_prop)

func _drop_prop():
	if is_instance_valid(_prop): _prop.queue_free()
	_prop = null
	_drops = null

func _can() -> Node3D:
	var k := KIT.new()
	var zinc := Color("7fa3a0")
	k.cyl(Vector3(0, 0, 0), .088, .17, zinc, 14, 0, Basis(), .080)
	k.cyl(Vector3(0, .086, 0), .074, .004, Color("37504f"), 14)
	k.cyl(Vector3(0, .020, -.165), .017, .23, zinc.lightened(.08), 9, 0, Basis(Vector3.RIGHT, -.95), .012)
	k.cyl(Vector3(0, .096, -.272), .016, .035, zinc.lightened(.16), 12, 0, Basis(Vector3.RIGHT, -.95), .036)
	for i in 7:   # the handle, over the top to the back
		var a := -.25 + i * .33
		k.cyl(Vector3(0, .06 + sin(a) * .115, .015 + cos(a) * .115 - .02), .011, .046, zinc.darkened(.12), 7, 0, Basis(Vector3.RIGHT, -a))
	var can: Node3D = k.finish()
	_drops = CPUParticles3D.new()
	_drops.position = Vector3(0, .105, -.292)
	_drops.amount = 34
	_drops.lifetime = .55
	_drops.emitting = false
	_drops.local_coords = false
	_drops.direction = Vector3(0, .1, -1)
	_drops.spread = 13.0
	_drops.initial_velocity_min = .5
	_drops.initial_velocity_max = .9
	_drops.gravity = Vector3(0, -7.0, 0)
	var drop := SphereMesh.new()
	drop.radius = .010
	drop.height = .032
	drop.radial_segments = 6
	drop.rings = 3
	var water := StandardMaterial3D.new()
	water.albedo_color = Color("bfe4ee")
	water.roughness = .15
	drop.material = water
	_drops.mesh = drop
	can.add_child(_drops)
	return can
