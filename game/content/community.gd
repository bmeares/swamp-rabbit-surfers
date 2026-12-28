extends Node3D
# McHan Street's community garden: six raised beds, and a table by the street where the neighbors leave what they have picked.
# At a bed X does whatever comes next, by hand: she sows, she waters, and after a little ride she picks a basketful. In fall
# and winter other things grow than in summer. The rules, the pay and the save are the server's (content/community_rules.gd).
const RULES = preload("res://content/community_rules.gd")
const POSES = preload("res://home/poses.gd")
const SOUNDS = preload("res://home/sounds.gd")
const STEP_OFF = preload("res://content/step_off.gd")
const BASKET = preload("res://explore/flower_basket.gd")
const KIT = preload("res://home/decor_kit.gd")
const FEEL = preload("res://player/feel_prefs.gd")
const FONTS = preload("res://ui/ui_fonts.gd")
const DATA = "res://data/community.json"
const SAYS := {"plant": "F to plant %s", "water": "F to water the %s", "grow": "The %s are coming up. Take a little ride.", "harvest": "F to pick the %s"}
const DID := {"water": "%s are in the ground. They look thirsty.", "grow": "Good. The sun does the rest.", "plant": "%s for the whole street."}
const WINTER := {"Tomatoes": "Collards", "Beans": "Turnips", "Sunflowers": "Pansies"}      # who has the bed in fall and winter
const FLOWERS := {"Sunflowers": "sunflower", "Pansies": "pansy"}                            # these are bunches in the basket
# What she does: the pose, how long it takes, and when the bed changes.
const WORK := {
	"plant": {"clip": "sow", "secs": 2.3, "at": 1.5, "sound": "seeds", "db": -9.0},
	"water": {"clip": "pour", "secs": 2.9, "at": 1.7, "sound": "pour", "db": -13.0},
	"harvest": {"clip": "kneel", "secs": 1.9, "at": 1.1, "sound": "snip", "db": -10.0},
}
const BED := Vector2(2.92, 1.92)
const STAND := Vector2(-311.2, 883.0)     # the table: between the beds and the street
const ROOM := 6                           # baskets on it
var main: Node
var data: Dictionary
var crops := {}                           # what grows in each bed
var built := false
var _drawn := {}
var _stand: Node3D
var _on_table := ""
var _look := 0.0
var _job := {}                            # {p, id, work, crop, t, from, to, done, wheels}
var _cam: Camera3D
var _cam_from := Transform3D.IDENTITY
var _in_hand: Node3D
var _drops: CPUParticles3D

func _ready():
	data = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	for id in ["garden_bed", "garden_stand", "crop_sown", "crop_sprouts", "basket"]: BASKET.art(id)
	for p in data.plots:
		for crop: String in [p.crop, WINTER.get(p.crop, p.crop)]:
			BASKET.art("crop_" + crop.to_lower())
			if not FLOWERS.has(crop): BASKET.art("pick_" + crop.to_lower())

func state(s: Dictionary) -> Dictionary:
	if not s.get("community") is Dictionary: s.community = {}
	if not s.community.get("table") is Array: s.community.table = []
	return RULES.state(s.community)

# What this bed is for: whatever was sown in it, and in an empty one whatever the season likes.
func _crop(p: Dictionary, s: Dictionary) -> String:
	return str(s.plots[p.id].get("crop", p.crop)) if s.plots.has(p.id) else _season(p.crop)

func _season(crop: String) -> String:
	var sky: Node = main.get("env")
	return WINTER.get(crop, crop) if sky and sky.season in ["fall", "winter"] else crop

# --- the place -------------------------------------------------------------------------------------------------------------
func _build():
	for p in data.plots:
		var at := Vector2(p.xz[0], p.xz[1])
		var bed := _thing("garden_bed", KIT.materials()[0], 130.0)
		bed.position = main.ground(at)
		bed.position.y = 0.0
		for corner: Vector2 in [Vector2(-.5, -.5), Vector2(.5, -.5), Vector2(-.5, .5), Vector2(.5, .5)]: bed.position.y += main.ground(at + corner * BED).y * .25
		add_child(bed)
		_solid(bed, Vector3(BED.x, .72, BED.y))
		var plants := _thing("crop_sown", BASKET.soft(), 90.0)
		bed.add_child(plants)
		crops[p.id] = plants
		_drawn[p.id] = "-"
	_stand = _thing("garden_stand", KIT.materials()[0], 130.0)
	_stand.position = main.ground(STAND)
	add_child(_stand)
	_solid(_stand, Vector3(2.0, 1.7, .8))
	for side: float in [-1.0, 1.0]:
		var words := Label3D.new()
		words.text = data.name.replace(" Community", "\nCommunity")
		words.font = FONTS.heading()
		words.font_size = 60
		words.line_spacing = -14.0
		words.pixel_size = .0024
		words.modulate = Color("fbf1da")
		words.outline_size = 0
		words.position = Vector3(0, 1.625, side * .030)
		words.rotation.y = PI if side < 0.0 else 0.0
		words.double_sided = false
		words.visibility_range_end = 45.0
		_stand.add_child(words)
	built = true
	_draw()

static func _thing(id: String, paint: Material, seen: float) -> MeshInstance3D: return BASKET._thing(id, paint, seen)

static func _solid(on: Node3D, size: Vector3):
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	on.add_child(body)

# A basketful of it, for her hands and for the table.
static func _basketful(crop: String) -> Node3D:
	if FLOWERS.has(crop):
		var stems := []
		for i in BASKET.FULL: stems.append(FLOWERS[crop])
		return BASKET.build(stems)
	var basket := BASKET._thing("basket", KIT.materials()[0])
	basket.add_child(BASKET._thing("pick_" + crop.to_lower(), BASKET.soft()))
	return basket

func _draw():
	var s := state(main.save)
	for p in data.plots:
		var k: String = RULES.stage(s, p.id, data)
		var plants: MeshInstance3D = crops[p.id]
		if k == "grow":      # she can see that they have grown while she was away
			plants.scale = Vector3.ONE * lerpf(.55, 1.0, clampf((s.elapsed - s.plots[p.id].watered) / float(data.grow_seconds), 0.0, 1.0))
			plants.position.y = .31 * (1.0 - plants.scale.y)
		var now := k + _crop(p, s)
		if now == _drawn[p.id]: continue
		var first: bool = _drawn[p.id] == "-"
		_drawn[p.id] = now
		plants.visible = k != "plant"
		if k == "plant": continue
		plants.mesh = BASKET.art({"water": "crop_sown", "grow": "crop_sprouts"}.get(k, "crop_" + _crop(p, s).to_lower()))
		if k == "grow": continue
		plants.position.y = 0.0
		plants.scale = Vector3.ONE
		if k == "harvest" and not first and not FEEL.reduce_motion():
			plants.scale = Vector3(1, .4, 1)
			create_tween().tween_property(plants, "scale", Vector3.ONE, .7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _job.is_empty(): _lay_table(s)

# What she has picked lately. Before that the neighbors have been here.
func _lay_table(s: Dictionary):
	var there: Array = s.table.slice(-ROOM)
	for p in data.plots.slice(1, 3):
		if there.size() < 2: there.append(_season(p.crop))
	var now := str(there)
	if now == _on_table: return
	_on_table = now
	for old in _stand.find_children("Basket*", "", false, false):
		_stand.remove_child(old)
		old.queue_free()
	for i in there.size():
		var b := _basketful(str(there[i]))
		b.name = "Basket%d" % i
		b.position = Vector3(-.60 + .60 * (i % 3), .803, -.17 + .34 * (i / 3))
		b.rotation.y = i * 1.3
		_stand.add_child(b)

func _process(dt: float):
	# Server advances each rider's garden only during active play; pause stops this node.
	if multiplayer.is_server():
		for id in main.econ:
			if main.players.has_node(str(id)):
				var s := state(main.econ[id])
				s.elapsed += dt
	if not _job.is_empty(): _work(dt)
	var player: Node = main.me()
	if player == null: return
	var near: bool = Vector2(player.position.x, player.position.z).distance_to(Vector2(data.center[0], data.center[1])) < 180
	if near and not built: _build()
	visible = near
	if not near or not built: return
	if not multiplayer.is_server(): state(main.save).elapsed += dt  # client display prediction, server validates harvest
	_look -= dt
	if _look > 0.0: return
	_look = .25
	_draw()

# --- at a bed ----------------------------------------------------------------------------------------------------------------
func target(player: Node) -> Dictionary:
	if player.mode != "walk" and (player.mode not in main.PLAYER.ROLLING.CYCLES or absf(player.speed) > 1.2): return {}
	var best := float(data.radius)
	var found := {}
	for p in data.plots:
		var at := Vector2(p.xz[0], p.xz[1])
		var distance := Vector2(player.position.x, player.position.z).distance_to(at)
		if distance < best and absf(player.position.y - main.ground(at).y) < 3.0:  # the ground last: she is far away nearly always
			best = distance
			found = p
	return found

func prompt(player: Node) -> String:
	if not _job.is_empty() or player.get("parked"): return ""
	var p := target(player)
	if p.is_empty(): return ""
	var s := state(main.save)
	return SAYS[RULES.stage(s, p.id, data)] % _crop(p, s).to_lower()

func use(player: Node) -> bool:
	if not _job.is_empty(): return true
	if player.get("parked"): return false
	var p := target(player)
	if p.is_empty(): return false
	var s := state(main.save)
	var k: String = RULES.stage(s, p.id, data)
	if k != "grow": _begin(player, p, k, _crop(p, s))
	return true

@rpc("any_peer", "call_local", "reliable")
func request(id: String):
	if not multiplayer.is_server(): return
	var peer := multiplayer.get_remote_sender_id()
	if peer == 0: peer = multiplayer.get_unique_id()
	var player: Node = main.players.get_node_or_null(str(peer))
	if player == null or player.mode != "walk" or not main.econ.has(peer): return
	var targets: Array = data.plots
	var hits: Array = targets.filter(func(p): return p.id == id)
	if hits.is_empty(): return
	var xz := Vector2(hits[0].xz[0], hits[0].xz[1])
	var pos: Vector3 = main.outdoor_ground(xz) if main.has_method("outdoor_ground") else main.ground(xz)
	if Vector2(player.position.x - pos.x, player.position.z - pos.z).length() >= data.radius or absf(player.position.y - pos.y) >= 3.0: return
	var s := state(main.econ[peer])
	var crop := _crop(hits[0], s)
	var result: Dictionary = RULES.act(s, id, data)
	if result.is_empty(): return
	var next: String = RULES.stage(s, id, data)
	if next == "water": s.plots[id].crop = crop      # it stays what it is, whatever the season does
	if result.get("kind") == "garden": s.table = s.table.slice(-ROOM + 1) + [crop]
	main._award(peer, int(result.bucks), DID[next].replace("%s", crop))
	if result.get("kind") == "garden": _picked.rpc_id(peer, id)

# The outing belongs to whoever picked (interact/minigames.gd): her own card, her own journal.
@rpc("authority", "call_local", "reliable")
func _picked(id: String):
	var ix := get_node_or_null("/root/Interact")
	if ix and ix.get("explore") and ix.explore.get("minigames") and ix.explore.bind(): ix.explore.minigames.note("garden", id)

# --- by hand -------------------------------------------------------------------------------------------------------------------
func _begin(p: Node3D, plot: Dictionary, work: String, crop: String):
	var bed: Vector3 = crops[plot.id].get_parent().position
	var local := p.global_position - bed
	# On the side she came from, at the rim, looking in.
	var side := Vector3(0, 0, 1.0 if local.z >= 0.0 else -1.0)
	if absf(local.x) - BED.x * .5 > absf(local.z) - BED.y * .5: side = Vector3(signf(local.x), 0, 0)
	var stand := Vector3(clampf(local.x, -1.0, 1.0), 0, clampf(local.z, -.5, .5))
	if side.x != 0.0: stand.x = side.x * (BED.x * .5 + .30)
	else: stand.z = side.z * (BED.y * .5 + .30)
	stand += bed
	stand.y = main.ground(Vector2(stand.x, stand.z)).y
	_job = {"p": p, "id": plot.id, "work": work, "crop": crop, "t": -.40, "from": p.global_transform, "to": Transform3D(Basis.looking_at(-side, Vector3.UP), stand),
		"done": false, "wheels": null}
	if p.mode != "walk":      # her wheels wait behind her, clear of her heels, and there she takes them again
		var back: Vector3 = p.global_position + side * maxf(0.0, 1.15 - (p.global_position - stand).dot(side))
		p.global_position = Vector3(back.x, main.ground(Vector2(back.x, back.z)).y + .02, back.z)
		_job.wheels = STEP_OFF.new()
		_job.back = p.global_transform
		_job.wheels.off(p)
		p.global_transform = _job.from
	POSES.install(p)
	p.parked = true
	p.velocity = Vector3.ZERO
	p.speed = 0.0
	main.msg = ""
	_open_eye(Vector3(stand.x, bed.y, stand.z), side)
	if work == "water":
		var maker: Node = load("res://home/flower_beds.gd").new()      # her own can, as in the front yard
		_hold(maker._can(), Vector3(-.04, .98, -.46))
		_drops = maker._drops
		maker.free()

# From across the bed: her face, what she does, and the street or the houses behind her. On whichever side there is room.
func _open_eye(her: Vector3, side: Vector3):
	var now := get_viewport().get_camera_3d()
	if now == null: return
	_cam_from = now.global_transform
	var at := her - side * .55 + Vector3.UP * .74
	var space := get_world_3d().direct_space_state
	for along: float in [1.0, -1.0]:
		var from := at + (side.cross(Vector3.UP) * along - side * .80).normalized() * 3.3 + Vector3.UP * .95
		from.y = maxf(from.y, main.ground(Vector2(from.x, from.z)).y + 1.3)
		_job.eye = Transform3D(Basis.looking_at(at - from, Vector3.UP), from)
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * .3, from, 1, [_job.p.get_rid()])).is_empty(): break
	_cam = Camera3D.new()
	_cam.name = "GardenCam"
	_cam.fov = 50.0
	_cam.far = 4000.0
	get_tree().root.add_child(_cam)
	_cam.global_transform = _cam_from
	_cam.make_current()

func _work(dt: float):
	var p = _job.p
	if not is_instance_valid(p) or not visible or main.get("travel_pending") or (main.cutscenes and main.cutscenes.active()):
		_end(true)
		return
	_job.t += dt
	var t: float = _job.t
	var work: Dictionary = WORK[_job.work]
	p.parked = true
	p.velocity = Vector3.ZERO
	p.global_transform = _job.from.interpolate_with(_job.to, smoothstep(-.40, 0.0, t))
	if t > 0.0 and not _job.done and p.hold_clip != "home/" + work.clip:
		p.hold_clip = "home/" + work.clip
		SOUNDS.play(self, work.sound, work.db)
	if is_instance_valid(_cam): _cam.global_transform = _cam_from.interpolate_with(_job.eye, 1.0 if FEEL.reduce_motion() else smoothstep(-.40, .55, t))
	if is_instance_valid(_drops):
		_drops.emitting = t > .35 and t < float(work.secs) - .6
		_in_hand.rotation.x = -.62 * smoothstep(.1, .5, t) * (1.0 - smoothstep(float(work.secs) - .5, float(work.secs) - .1, t))
	if t >= float(work.at) and not _job.done:
		_job.done = true
		request.rpc_id(1, _job.id)
		if _job.work == "harvest":      # up she gets with a full basket
			_job.after = 1.7
			p.hold_clip = "home/basket"
			_hold(_basketful(_job.crop), Vector3(0, .905, -.40))
			SOUNDS.play(self, "snip", -13.0, 1.08)
		_look = 0.0
	if t >= float(work.secs) + float(_job.get("after", 0.0)): _end()

func _hold(thing: Node3D, at: Vector3):
	_put_down()
	_in_hand = thing
	_in_hand.position = at
	_job.p.add_child(_in_hand)

func _put_down():
	if is_instance_valid(_in_hand): _in_hand.queue_free()
	_in_hand = null
	_drops = null

func _end(broken := false):
	var p = _job.p
	var wheels = _job.wheels
	var back: Transform3D = _job.get("back", Transform3D())
	_job = {}
	_put_down()
	if is_instance_valid(p):
		p.hold_clip = ""
		p.parked = false
		if wheels:
			p.global_transform = back
			wheels.on()
		p.reset_physics_interpolation()
	if is_instance_valid(_cam):
		if not broken and is_instance_valid(p) and p.get("cam") and _cam.current:
			p.cam.global_transform = _cam.global_transform   # the follow camera eases on from here
			p.cam.make_current()
		_cam.queue_free()
	_cam = null
	_look = 0.0

func _exit_tree():
	if not _job.is_empty(): _end(true)
