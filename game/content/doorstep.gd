extends Node
# Doors that answer. Almost seven thousand front doors used to lead into one and the same empty room. Now she knocks: steps, and
# mostly a voice through the door. Now and then it opens a hand's breadth, warm light falls on the porch and somebody hands her a
# cookie, flowers or a tomato, or asks a tiny favor (doorstep_favor.gd). Downtown there is a brass plate with bells beside a street
# door that is no shop (street_doors.json). After ten in the evening she leaves people in peace and reads the doormat.
# How one visit goes: doorstep_visit.gd. What there is to see: doorstep_things.gd. The words: data/content/doorsteps.json.
# The line at the bottom is there on foot, or when she has stopped right before the door on her wheels, never while she rides by.
# Every door answers once a real day, and nobody says what she has heard today already.
# Saved: save.lifestyle.doorsteps {day, doors: [ids], said: [lines], gifts, favors, dry} and first: true after the very first door.
const VISIT = preload("res://content/doorstep_visit.gd")
const FAVOR = preload("res://content/doorstep_favor.gd")
const THINGS = preload("res://content/doorstep_things.gd")
const FINDS = preload("res://explore/trail_finds.gd")
const DATA := "res://data/content/doorsteps.json"
const STREET_DOORS := "res://data/content/street_doors.json"      # made by tools/doorstep_town.py
const LATE := 22.0
const EARLY := 7.0
const REACH := Vector2(5.0, 1.8)       # m before a house and to each side: near enough on wheels, at the foot of the steps
const REACH_TOWN := Vector2(2.6, 1.4)
const STILL_S := .4
const GIFTS := 4             # a real day
const FAVORS := 2
const DRY := 3               # after so many voices in a row somebody opens
const MARKS_M := 15.0        # doormats and intercoms are put out so far around her
const SOUNDS := {"rap": preload("res://content/sounds/knock.ogg"), "steps": preload("res://content/sounds/steps_inside.ogg"),
	"door": preload("res://content/sounds/front_door.ogg"), "shut": preload("res://content/sounds/door_shut.ogg"),
	"buzz": preload("res://content/sounds/intercom.ogg"), "paper": preload("res://content/sounds/newspaper.ogg")}
const KNOCK := {"house": "F to knock", "town": "F to ring", "mat": "F to read the doormat", "sign": "F to read the sign",
	"give": "F to hand over the paper", "drop": "F to drop off the letter"}
var life: Node               # content/lifestyle.gd
var words := {}
var street_doors := {}       # downtown block -> [x, z, nx, nz] of its brass plate
var favor: Node
var visits: Array = []       # at most one for every rider
var kits: Array = []         # two sets of door, lamp, arm and things
var _still := {}             # rider -> s she has been standing
var _read := {}              # doormats and signs she has read
var _voices := {}            # rider -> where at the door their card hangs
var _players: Array = []
var _marks: Array = []       # [node, its door or {}, "house" / "town"]
var _t := 0.0
var _rng := RandomNumberGenerator.new()

func _ready():
	name = "Doorstep"
	var file = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	if file is Dictionary: words = file
	file = JSON.parse_string(FileAccess.get_file_as_string(STREET_DOORS))
	if file is Dictionary: street_doors = file.doors
	_rng.randomize()
	favor = FAVOR.new()
	favor.host = self
	add_child(favor)
	# everything there is to see, now, so that its first time costs nothing (world/pipeline_warmup.gd draws what is hidden as well)
	for i in 2: kits.append(VISIT.Kit.new(self))
	for i in 4:
		var one := AudioStreamPlayer3D.new()
		one.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
		one.unit_size = 6.0
		one.max_distance = 40.0
		add_child(one)
		_players.append(one)
	for i in 5:
		var mark: Node3D = THINGS.mat(Color(THINGS.MAT_EDGES[i])) if i < 3 else THINGS.intercom()
		THINGS.seen_until(mark, MARKS_M + 2.0)
		mark.visible = false
		add_child(mark)
		_marks.append([mark, {}, "house" if i < 3 else "town"])

# --- the day ---------------------------------------------------------------------------------------------------------------------
func today() -> Dictionary:
	var save: Dictionary = life.state()
	if not save.get("doorsteps") is Dictionary: save.doorsteps = {}
	var d: Dictionary = save.doorsteps
	var day := Time.get_date_string_from_system()
	if str(d.get("day", "")) != day: d.merge({"day": day, "doors": [], "said": [], "gifts": 0, "favors": 0, "dry": 0}, true)
	return d

func late() -> bool:
	return life.main.hour >= LATE or life.main.hour < EARLY

# One line out of a list that fits the hour, the weather and the date, and that she has not heard today. Lines for this very day
# come first more often than not.
func pick(list: Array) -> String:
	var said: Array = today().said
	var plain: Array[String] = []
	var special: Array[String] = []
	var small_talk: RefCounted = life.main.content.friends.small_talk
	for l in list:
		var line: String = l if l is String else l.t
		if line in said: continue
		if l is String: plain.append(line)
		elif small_talk.fits("", l): (special if l.has("if") else plain).append(line)
	var from := special if not special.is_empty() and (plain.is_empty() or _rng.randf() < .55) else plain
	if from.is_empty(): return ""
	var line := from[_rng.randi() % from.size()]
	said.append(line)
	return line

# --- which door ------------------------------------------------------------------------------------------------------------------
# The front door she stands before; {} when it is one with a room of its own, or none.
func door_of(r: Node3D) -> Dictionary:
	var q := Vector2(r.global_position.x, r.global_position.z)
	var riding: bool = r.mode != "walk"
	if riding and _still.get(r, 0.0) < STILL_S: return {}
	var best := {}
	var least := INF
	for v: Dictionary in _around(q):
		if v.has("y") and absf(r.global_position.y - float(v.y)) > 2.2: continue
		if riding and v.kind == "visit":
			var reach := REACH if v.has("y") else REACH_TOWN
			var rel := q - Vector2(v.x, v.z)
			var out := Vector2(v.nx, v.nz)
			if rel.dot(out) < -.5 or rel.dot(out) > reach.x or absf(rel.cross(out)) > reach.y: continue
		elif not life.in_door_zone(v, q): continue
		var d := q.distance_squared_to(Vector2(v.x, v.z))
		if d < least:
			least = d
			best = v
	return best if best.get("kind", "") == "visit" and _stands(best) else {}

func _around(q: Vector2) -> Array:
	var cell := Vector2i(floori(q.x / 16.0), floori(q.y / 16.0))
	var out := []
	for dx in range(-1, 2):
		for dz in range(-1, 2): out.append_array(life.entry_grid.get(cell + Vector2i(dx, dz), []))
	return out

# What she can do there: a key of KNOCK, "" for nothing.
func offer(r: Node3D) -> String:
	if r == null: return ""
	var v := door_of(r)          # mostly there is none, and then nothing else has to be asked
	if v.is_empty() or not _may(r): return ""
	var kind := "house" if v.has("y") else "town"
	var wants: String = favor.at_door(v)
	if wants != "" or favor.asked_at(v): return wants
	if late(): return "" if _read.has(v.id) else "mat" if kind == "house" else "sign"
	return "" if v.id in today().doors else kind

func _may(r: Node3D) -> bool:
	if r.parked or r.indoors or r.afloat or r.house_view or r.knock_t > 0.0 or r.party_locked or r.hold_clip != "" or r.mode in ["plane", "jetpack", "trishaw"]: return false
	var main: Node = life.main
	if main.party_session or main.content == null or main.target != null or not main.bakery.is_empty() or main.busy(multiplayer.get_unique_id()): return false
	if main.content.free_roam_block() not in ["", "chapter running"]: return false
	return main.content.nearby_speaker(r) == "" and main.content.near_restaurant(r.global_position) == ""      # people and shops first

func prompt(r: Node3D) -> String:
	return KNOCK.get(offer(r), "")

# The same for the small card of a friend on the couch (coop/hands.gd).
func friend_offer(r: Node3D) -> Array:
	var line := prompt(r)
	return [["use", line.substr(5, 1).to_upper() + line.substr(6)]] if line != "" else []

func use(r: Node3D) -> bool:
	var what := offer(r)
	if what == "": return false
	var v := door_of(r)
	visits.append(VISIT.new(self, r, v, plan(v, what)))
	return true

func busy(r: Node3D) -> bool:
	return visits.any(func(visit): return visit.r == r)

# A trip or a scene takes her away this very moment (main.gd).
func let_go(r: Node3D):
	for visit in visits.duplicate():
		if visit.r != r: continue
		visits.erase(visit)
		visit.end()

# --- what happens -----------------------------------------------------------------------------------------------------------------
# {what: "mat" / "voice" / "nobody" / "gift" / "ask" / "thanks", words, gift: {id, thing}, ...}
func plan(v: Dictionary, what: String) -> Dictionary:
	if what in ["mat", "sign"]:
		_read[v.id] = true
		var list: Array = words.get(what + "s", [])
		return {"what": "mat", "words": str(list[absi(hash(str(v.id))) % list.size()])}      # every door keeps its own
	var day := today()
	if what in ["give", "drop"]:
		day.favors = int(day.favors) + 1
		if v.id not in day.doors: day.doors.append(v.id)
		var thanks := {"what": "thanks", "words": pick(words[favor.kind].thanks), "gift": _gift(), "back": favor.kind}
		favor.end()
		return thanks
	day.doors.append(v.id)
	if what == "town": return {"what": "voice", "words": pick(words.town)}
	var roll := _rng.randf()
	var dry := int(day.dry)
	day.dry = 0
	if not life.state().doorsteps.get("first", false):
		life.state().doorsteps.first = true
		day.gifts = int(day.gifts) + 1
		return {"what": "gift", "words": str(words.first), "gift": {"id": "cookie", "thing": "cookie"}}
	if roll < .14 and int(day.favors) < FAVORS and favor.look_for(v): return {"what": "ask", "words": pick(words[favor.found.kind].ask), "favor": favor.found}
	if (roll < .42 or dry >= DRY) and int(day.gifts) < GIFTS:
		day.gifts = int(day.gifts) + 1
		var gift := _gift()
		return {"what": "gift", "words": pick(words.gifts[gift.id if gift.id != "yard_flowers" else "flowers"]), "gift": gift}
	day.dry = dry + 1
	var line := pick(words.voice) if roll < .92 else ""
	return {"what": "voice", "words": line} if line != "" else {"what": "nobody", "words": pick(words.nobody)}

func _gift() -> Dictionary:
	var month: int = get_node("/root/Events").date().month
	var out := ["cookie", "yard_flowers"]
	if month in [6, 7, 8, 9, 10]: out.append("tomato")
	var id: String = out[_rng.randi() % out.size()]
	var grows: Array = FINDS.GROWS.get(life.main.env.season, FINDS.GROWS.summer)
	return {"id": id, "thing": "cookie_star" if id == "cookie" and month == 12 else grows[0] if id == "yard_flowers" else id}

# --- step by step ------------------------------------------------------------------------------------------------------------------
func _process(dt: float):
	for visit in visits: visit.frame(dt)

func _physics_process(dt: float):
	for i in range(visits.size() - 1, -1, -1):
		if not visits[i].tick(dt): visits.remove_at(i)
	_t -= dt
	if _t > 0.0 or not life.entries_ready or life.inside: return
	_t = .25
	var riders := _riders()
	for r in _still.keys():
		if not is_instance_valid(r) or r not in riders: _still.erase(r)
	for r in riders:
		_still[r] = _still.get(r, 0.0) + .25 if Vector2(r.velocity.x, r.velocity.z).length() < .4 else 0.0
	_put_out(riders)

func _riders() -> Array:
	return ([life.main.me()] + (life.main.coop.riders() if life.main.coop else [])).filter(func(r): return r != null)

# Doormats before the houses around her, an intercom on the walls downtown.
func _put_out(riders: Array):
	var near := []
	for r in riders:
		if r.mode == "plane" or absf(r.speed) > 9.0: continue
		var q := Vector2(r.global_position.x, r.global_position.z)
		for v: Dictionary in _around(q):
			var d := q.distance_to(Vector2(v.x, v.z))
			if v.kind == "visit" and d < MARKS_M and _stands(v): near.append([d, v])
	near.sort_custom(func(a, b): return a[0] < b[0])
	for m in _marks:
		if not m[1].is_empty() and not near.any(func(n): return n[1].id == m[1].id):
			m[1].erase("wall")
			m[1] = {}
			m[0].visible = false
	for n in near:
		var v: Dictionary = n[1]
		if _marks.any(func(m): return m[1].get("id", "") == v.id): continue
		for m in _marks:
			if not m[1].is_empty() or m[2] != ("house" if v.has("y") else "town"): continue
			m[1] = v
			m[0].global_transform = _mark_at(v)
			m[0].reset_physics_interpolation()
			m[0].visible = true
			break

func _mark_at(v: Dictionary) -> Transform3D:
	var sill := sill_of(v)
	if v.has("y"): return sill * Transform3D(Basis(), Vector3(0, .005, leaf_of(v)[0] + .20))
	return sill * Transform3D(Basis(), Vector3(0, 1.38, 0.0))

# On the floor right before the closed door, x to the right of whoever faces it, z out of the house.
func sill_of(v: Dictionary) -> Transform3D:
	var out := Vector3(v.nx, 0, v.nz)
	var basis := Basis(Vector3.UP.cross(out), Vector3.UP, out)
	if v.has("y"): return Transform3D(basis, Vector3(v.x, v.y, v.z) - out * leaf_of(v)[0])
	return Transform3D(basis, v.wall)

# Downtown is built up around her as she goes: a street door is there once the wall it is painted on can be touched and seen, and
# v.wall is where. A house (it has a y) always stands.
func _stands(v: Dictionary) -> bool:
	if v.has("y") or v.has("wall"): return true
	var out := Vector3(v.nx, 0, v.nz)
	var foot: Vector3 = life.main.ground(Vector2(v.x, v.z) + Vector2(v.nx, v.nz) * .9)
	if not foot.is_finite(): return false
	var at := Vector3(v.x, foot.y, v.z)
	var ray := PhysicsRayQueryParameters3D.create(at + out * 1.6 + Vector3.UP * 1.3, at - out * 1.2 + Vector3.UP * 1.3, 1)
	for r in _riders(): ray.exclude += [r.get_rid()]
	var hit: Dictionary = life.main.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or not _drawn(hit.collider, str(v.id).trim_prefix("visit_")): return false
	v.wall = Vector3(hit.position.x, at.y, hit.position.z)
	return true

# world_builder.gd puts up the hulls of a tile first and shows its fine meshes when the last one is there. Until then the plain
# mesh of a block stands in for it, but not always up close.
func _drawn(hull: Node, block: String) -> bool:
	var tile: Node = hull.get_parent().get_parent()
	if not tile.get_children().any(func(n): return str(n.name).begins_with("detail_") and not n.visible): return true
	return tile.find_children("*%s_lod1*" % block, "MeshInstance3D", true, false).any(func(m): return m.visibility_range_begin <= 0.0)

func leaf_of(v: Dictionary) -> Array:
	return words.get("leaf", {}).get(str(v.get("kit", "")), [.28, "7a2d1c"])

func kit() -> RefCounted:
	for k in kits:
		if not k.busy: return k
	return null

# The card with the words hangs at the door, and stays there when she walks on.
func say(r: Node3D, at: Vector3, line: String, tall := 1.95):
	if line == "": return
	if not is_instance_valid(_voices.get(r)):
		_voices[r] = Node3D.new()
		add_child(_voices[r])
	_voices[r].global_position = at
	if get_node("/root/Crowd").hello.say_over(r, _voices[r], line, tall): return
	tell(r, line)      # a post in the way, or somebody else is talking

# In half a picture the card of the gift needs the place of the words.
func hush(r: Node3D):
	if life.main.coop and life.main.coop.split_active(): life.main.content.friends.hellos.hush(r)

# The line at the bottom of the picture of whoever it is for.
func tell(r: Node3D, line: String):
	if r == life.main.me(): life.main.msg = line
	else: life.main.coop.say_to(r, line, 4.0)

func put_in_bag(gift: Dictionary):
	var friends: Node = life.main.content.friends
	friends.add_gift(gift.id)
	if gift.id == "yard_flowers" and life.main.has_node("Home"): life.main.get_node("Home").state().bunch = gift.thing      # for the vase on her table
	friends._toast("From a front door · Friendship gift", friends.gift_name(gift.id))
	life.main.content.commit("")

func sound(which: String, at: Vector3, db := 0.0, pitch := 1.0):
	var one: AudioStreamPlayer3D = _players.pop_front()
	_players.append(one)
	one.stream = SOUNDS[which]
	one.volume_db = db
	one.pitch_scale = pitch
	one.global_position = at
	one.play()
