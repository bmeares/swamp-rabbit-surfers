# The outings of the journal. What she stumbles on counts at once, and becomes her outing when she has none; what one only
# passes by (blocks, old houses, animals, festivals) waits until she chooses it. Every outing ends the same way
# (interact/outing_end.gd) and can be done again; what she has reached stays in save.minigames.
extends Node

const DATA := "res://data/content/minigames.json"
const ZOO := "res://data/content/zoo.json"
const EVENTS = preload("res://events/events.gd")
const BRONZES = preload("res://world/main_mice.gd")
const DISCOVERY = preload("res://explore/discovery.gd")
const PARTY = preload("res://explore/party_pickup.gd")
const MOUSE_NAMES := BRONZES.MOUSE_NAMES
const MOUSE_XZ := BRONZES.MOUSE_XZ
const MOUSE_CLUES := [
	"A book lies open on the NOMA Square side of Main.",
	"Across from the Hyatt, check the far curb on the way south.",
	"Listen for the clink of coffee cups near Coffee Street.",
	"Look by the tables under the ONE City Plaza lights.",
	"Head south from the plaza and watch the west sidewalk.",
	"Cross toward the courtyard at Wells Fargo.",
	"Keep to the gallery side of the next block.",
	"Check the corner near Poinsett Plaza.",
	"Look across from the hotel near the Italian restaurant."
]
const PASS = preload("res://interact/green_pass.gd")
const ROUTE := preload("res://interact/outing_route.gd")
const RIVER := preload("res://interact/river_ride.gd")
const ENDING := preload("res://interact/outing_end.gd")
const MAIN_STREET := Rect2(35, -926, 350, 622)      # where the nine mice sit
const NEW_FRAME := "New in your camera: the %s frame"
const FOUND_BY_CHANCE := {"mouse": "mice_on_main", "chimes": "a_little_music", "garden": "community_garden", "coffee": "coffee_circuit",
	"food": "food_tour", "flyball": "drive_game"}
var outing: Node3D
var ex: Node
var ending: Control
var activities := []
var by_id := {}
var others := {}               # small adventures outside the journal that end the same way: the rabbit's race, the time trial, the trishaw
var mice: Array[Vector2] = []
var blocks: Array[Vector2] = []
var _dwell := {}
var _trolley_last := -1.0
var _trolley_distance := 0.0
var _trolley_aboard := false
var _festival_time := 0.0
var _festival_id := ""
var _mice_root: Node3D
var _settle_time := 0.0
var _zoo_dwell := {}
var _garden_stamps := -1
var _chime_wait := 0.
var _heard := false            # the keys have told her once that they are an outing

func _ready():
	var data = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	activities = data.get("activities", []) if data is Dictionary else []
	for a in activities: by_id[a.id] = a
	for a in data.get("others", []) if data is Dictionary else []: others[a.id] = a
	_load_zoo()
	ending = ENDING.new(ex)
	ex.ui.add_child(ending)

func _load_zoo():
	if not FileAccess.file_exists(ZOO): return
	var data = JSON.parse_string(FileAccess.get_file_as_string(ZOO))
	if not data is Dictionary: return
	var targets := []
	for a in data.get("animals", data.get("species", [])):
		if a is Dictionary and a.get("species_id", a.get("id", "")) != "":
			targets.append(a.get("species_id", a.get("id")))
	if not targets.is_empty() and by_id.has("zoo_visit"):
		by_id.zoo_visit.targets = targets

func state() -> Dictionary:
	var s: Dictionary = ex.st()
	if not s.get("minigames") is Dictionary: s.minigames = {}
	var g: Dictionary = s.minigames
	if not g.get("progress") is Dictionary: g.progress = {}
	if not g.get("completed") is Dictionary: g.completed = {}
	if not g.get("again") is Dictionary: g.again = {}      # finished once, and under way once more
	if not g.get("times") is Dictionary: g.times = {}      # how often, and the day of the last stamp
	if not g.get("stamped") is Dictionary: g.stamped = {}
	if not g.get("selected") is String: g.selected = ""
	if g.selected == "mchan_cleanup": g.selected = ""  # b87: retire the old pickup activity in every save mode.
	return g

func available(id: String) -> bool:
	if not by_id.has(id): return false
	if id==RIVER.ID: return RIVER.available(ex.main)
	if ex.main and ex.main.free_play(): return true
	var req = by_id[id].get("requires")
	return req == null or req == "" or req in ex.st().get("done", [])

# Still something to do in it: never finished, or begun once more.
func open(id: String) -> bool:
	var g := state()
	return not g.completed.has(id) or g.again.has(id)

func select(id: String) -> bool:
	if not available(id): return false
	if id == "zoo_visit" and by_id[id].targets.is_empty(): _load_zoo()
	if id == "zoo_visit" and by_id[id].targets.is_empty(): return false
	var g := state()
	if g.selected == id:
		_refresh_pin(id)
		return true
	end_ride(false,true)
	_chime_wait = 0.
	g.selected = id
	if id != RIVER.ID and not open(id):
		g.again[id] = true
		g.progress[id] = {}
		if id == "food_tour": g.food_businesses = {}
	_refresh_pin(id)
	_trolley_aboard = false
	_trolley_distance = 0.0
	_festival_time = 0.0
	ex.commit()
	return true

func entries() -> Array:
	var g := state()
	var out := []
	for a in activities:
		if a.id==RIVER.ID and not available(a.id): continue
		var entry: Dictionary = a.duplicate(true)
		entry.locked = not available(a.id)
		entry.selected = g.selected == a.id
		entry.done = not open(a.id)
		entry.stamped = str(g.stamped.get(a.id, ""))
		entry.times = maxi(int(g.times.get(a.id, 0)), 1 if g.completed.has(a.id) else 0)
		entry.found = a.targets.size() if entry.done else g.progress.get(a.id, {}).size()
		entry.total = a.targets.size()
		out.append(entry)
	return out

func start_ride(follow := true) -> bool:
	if not ex.bind() or not available(RIVER.ID) or is_instance_valid(outing): return false
	var guide := RIVER.new()
	if not guide.prepare(self):
		guide.free()
		return false
	outing = guide
	guide.follow = follow
	var g := state()
	# A rider may repeat the trip. Stamps already earned are never erased.
	_chime_wait = 0.
	g.selected = RIVER.ID
	ex.main.content.visiting = ""
	ex.main.add_child(guide)
	guide.depart()
	_refresh_pin(RIVER.ID)
	ex.commit()
	return true

func pass_stop(key: String):
	var g := state()
	var seen: Dictionary = g.progress.get(RIVER.ID,{})
	seen[key] = true
	g.progress[RIVER.ID] = seen
	if outing.done:
		var frame: Dictionary = ex.spots.RIVER_FRAME
		var fresh: bool = not frame.id in ex.journal().frames
		if fresh: ex.journal().frames.append(frame.id)
		end_ride(false)
		_finish(RIVER.ID, NEW_FRAME % frame.name if fresh else "")
		return
	if is_guided(RIVER.ID): _refresh_pin(RIVER.ID)
	ex.commit()

func end_ride(departed: bool, remove := false):
	if not is_instance_valid(outing): return
	var finished: bool = outing.done
	if finished or departed:
		if state().selected==RIVER.ID:
			state().selected = ""
			if is_guided(RIVER.ID): _clear_pin()
			ex.commit()
	if departed and not finished:
		ex.show_toast("Along the Reedy","Mary headed back","Meet her at the Bike Valet to ride again.")
	if departed or remove:
		outing.leave()
		outing = null

func play_key(index: int):
	if not ex or not ex.bind() or _counting("chimes") == "": return
	var colors: Array = by_id.a_little_music.targets
	if index >= 0 and index < colors.size(): note("chimes",colors[index])

# The outing something of this kind counts for right now: the chosen one, or the one it belongs to by nature.
func _counting(kind: String) -> String:
	var id: String = state().selected
	if not by_id.has(id) or by_id[id].kind != kind: id = str(FOUND_BY_CHANCE.get(kind, ""))
	return id if by_id.has(id) and available(id) and open(id) else ""

func note(kind: String, key: String) -> bool:
	var id := _counting(kind)
	if id == "": return false
	var g := state()
	var a: Dictionary = by_id[id]
	if not key in a.targets: return false
	var found: Dictionary = g.progress.get(id, {})
	if found.has(key): return false
	var by_chance: bool = g.selected == ""
	if by_chance: g.selected = id        # no route on the ground for it: she has found it without one
	found[key] = true
	g.progress[id] = found
	if found.size() >= a.targets.size():
		_finish(id, NEW_FRAME % PASS.FRAME.name if kind == "campus" and PASS.keep(ex) else "")
		return true
	if kind == "campus":
		PASS.stamp(self,key,found)
	elif kind == "chimes":
		# A single pass can play several notes per frame. Save a partial
		# phrase once the rider pauses, without eight toasts or reroutes.
		_chime_wait = .82
		return true
	elif kind == "mouse":
		var next: Array = a.targets.filter(func(t): return not found.has(t))
		var clue: String = MOUSE_CLUES[a.targets.find(next[0])]
		if by_chance: ex.show_toast("Mice on Main   %d / 9" % found.size(),"You found a bronze mouse","There are nine along Main Street. " + clue,6.)
		else: ex.show_toast("Mice on Main   %d / 9" % found.size(),MOUSE_NAMES[a.targets.find(key)],clue,5.)
	else:
		ex.show_toast(a.name, "%d / %d" % [found.size(), a.targets.size()], a.hint)
	if is_guided(id):
		_refresh_pin(id)
	ex.commit()
	return true

# The last one: the outing leaves the map, the stamp gets its day, and the ending comes up (interact/outing_end.gd).
func _finish(id: String, extra := ""):
	var g := state()
	var a: Dictionary = by_id[id]
	var first: bool = not g.completed.has(id)
	g.times[id] = int(g.times.get(id, 0 if first else 1)) + 1
	g.completed[id] = true
	g.again.erase(id)
	g.stamped[id] = short_day()
	_chime_wait = 0.
	if is_guided(id): _clear_pin()
	if g.selected == id: g.selected = ""
	ex.commit()
	if first and id == "mice_on_main":
		var secrets := get_tree().get_first_node_in_group("secrets")
		var prize: int = secrets.pay_for_mice() if secrets else 0
		if prize > 0: extra = "+%d Rabbit Bucks" % prize
	_celebrate(a, first, extra, select.bind(id) if id != RIVER.ID else Callable(), "F to go again")

# The end of something that is not in the journal (`others`). The first time it brings its thing for her shelf, too.
func adventure(id: String, extra := "", again := Callable(), offer := "F to go again", words := ""):
	var g := state()
	var first: bool = not g.times.has(id)
	g.times[id] = int(g.times.get(id, 0)) + 1
	g.stamped[id] = short_day()
	ex.commit()
	_celebrate(others[id], first, extra, again, offer, words)

# words: what they say first, before the sentence of the outing itself.
func _celebrate(a: Dictionary, first: bool, extra: String, again: Callable, offer: String, words := ""):
	var g := state()
	var end: Dictionary = a.end
	var gift := {}
	if first:
		gift = {"name": end.gift}
		get_tree().call_group("home", "grant_item", "souvenir_" + a.id, {"id": "souvenir_" + a.id, "name": end.gift, "desc": end.about,
			"kind": "shelf", "color": "c8a060", "souvenir": true})
	ending.finish({"kind": a.kind, "kicker": end.kicker, "title": a.name, "picture": "res://ui/guide/%s.png" % a.get("picture", a.kind), "who": end.who,
		"says": ("%s %s" % [words, end.says if first else end.again]).strip_edges(), "gift": gift, "extra": extra, "count": g.times[a.id], "day": g.stamped[a.id], "again": again, "offer": offer})

# "Dec 22", for a stamp.
func short_day() -> String:
	var words: PackedStringArray = str(ex.when().short).split(" ")
	return "%s %s" % [words[1], words[2]] if words.size() == 3 else ""

func notify_animal(species_id: String):
	# WP12 habitats expose species_id metadata on zoo_animal nodes; observations happen here.
	if by_id.has("zoo_visit") and by_id.zoo_visit.targets.is_empty(): _load_zoo()
	note("zoo", species_id)

func notify_purchase(rid: String, item_name: String):
	var drink := item_name.to_lower()
	var is_coffee := ["coffee", "latte", "cold brew", "cappuccino", "espresso"].any(func(word): return drink.contains(word))
	if is_coffee:
		get_tree().call_group("coffee", "take", item_name)
		if rid in by_id.coffee_circuit.targets: note("coffee", rid)
	else:
		var g := state()
		var used: Dictionary = g.get("food_businesses", {})
		if used.has(rid): return
		var found: Dictionary = g.progress.get("food_tour", {})
		var key := "meal_%d" % [found.size() + 1]
		used[rid] = true
		g.food_businesses = used
		if note("food", key): ex.commit()
		else: used.erase(rid)

func notify_fly_catch():
	var found: Dictionary = state().progress.get("drive_game", {})
	note("flyball", "catch_%d" % [found.size() + 1])

func _process(dt: float):
	if not ex.bind(): return
	if not ex.main.get("world_ready"): return
	_street_points()  # the public art exists before an outing is selected
	var riders := PARTY.riders(ex.main)
	_settle_time -= dt
	if _settle_time <= 0.:
		_settle_time = .36
		for rider in riders: _settle_mice(rider)
	var g := state()
	var id: String = g.selected
	if _chime_wait > 0.:
		_chime_wait -= dt
		if _chime_wait <= 0.:
			var tune: Dictionary = by_id.a_little_music
			var played: int = g.progress.get(tune.id, {}).size()
			if is_guided(tune.id): _refresh_pin(tune.id)
			elif not _heard: ex.show_toast(tune.name, "%d / %d" % [played, tune.targets.size()], tune.hint)
			_heard = true
			ex.commit()
	if id == "community_garden" and _garden_stamps != g.progress.get(id,{}).size():
		_garden_stamps = g.progress.get(id,{}).size()
		if is_guided(id): _refresh_pin(id)
	var p: Node3D = ex.rider()
	if p == null: return
	if not ex.photo.active and not ex.main.travel_pending:
		for rider in riders:
			if rider.mode == "plane" or rider.get("indoors"): continue
			if MAIN_STREET.has_point(Vector2(rider.global_position.x, rider.global_position.z)) and _counting("mouse") != "":
				_street_tick("mice_on_main", rider)
	if id == "" or not open(id) or not available(id): return
	if id == "main_st_walk": _street_tick(id, p)
	elif id == "zoo_visit": _zoo_tick(p, dt)
	elif id == "architecture_tour": _architecture_tick(p, dt)
	elif id == "festival_passport": _festival_tick(p, dt)
	elif id == "trolley_end_to_end": _trolley_tick(dt)

func _street_points():
	if not mice.is_empty():
		if is_instance_valid(_mice_root) and _mice_root.get_parent() == ex.main.get_node_or_null("World"): return
		# Interact survives a return to title. The previous city's statues do not.
		mice.clear()
		blocks.clear()
		_mice_root = null
	var ev: Node = get_node_or_null("/root/Events")
	if ev == null: return
	var path: PackedVector2Array = ev.main_st_path(["hyatt_regency", "peace_center"])
	if path.size() < 2: return
	var walked: float = EVENTS.path_len(path)
	for i in MOUSE_XZ.size():
		var block: Array = EVENTS.path_at(path, (i + 0.5) * walked / MOUSE_XZ.size())
		blocks.append(block[0])
		mice.append(MOUSE_XZ[i])
	_mice_root=ex.main.get_node_or_null("World/MiceOnMain")


# Detailed curb surfaces arrive with the streamed block.
func _settle_mice(p:Node3D):
	if not p or not is_instance_valid(_mice_root) or (ex.main.lifestyle and ex.main.lifestyle.inside): return
	var here := Vector2(p.global_position.x,p.global_position.z)
	if not MAIN_STREET.has_point(here): return
	for i in mice.size():
		if here.distance_squared_to(mice[i]) <= 82.*82.:
			var n: MeshInstance3D = _mice_root.get_child(i)
			var y:float = BRONZES.point(_mice_root.get_parent(),mice[i],n).y
			if not is_equal_approx(n.position.y,y): n.position.y = y

func route_stop(id:String) -> Dictionary:
	if not ex or not ex.bind() or not ex.main.content: return {}
	_street_points()
	return ROUTE.next(self,id)

func guide():
	if not ex or not ex.main or not ex.main.free_play(): return null
	var life = ex.main.lifestyle
	return life.guide if life else null

func is_guided(id:String) -> bool:
	var g = guide()
	return g != null and g.outing.get("id","") == id

func _refresh_pin(id:String):
	var g = guide()
	if not g: return
	var stop := route_stop(id)
	if not stop.is_empty():
		ex.main.content.visiting = ""
	g.set_outing(stop)

func toggle_pin(id:String):
	if id!=state().selected: return
	if is_guided(id): _clear_pin()
	else: _refresh_pin(id)

func _clear_pin():
	var g = guide()
	if g and not g.outing.is_empty(): g.set_outing({})

func _street_tick(id: String, p: Node3D):
	_street_points()
	var points := mice if id == "mice_on_main" else blocks
	if id == "main_st_walk" and p.mode != "walk": return
	for i in points.size():
		if Vector2(p.global_position.x, p.global_position.z).distance_to(points[i]) < (2.5 if id == "mice_on_main" else 12.0):
			if id == "main_st_walk":
				note("walk", "block_%d" % [i + 1])
			elif note("mouse", "mouse_%d" % [i + 1]) and open(id) and is_instance_valid(_mice_root):
				# The last mouse already has the outing's celebration.
				DISCOVERY.mouse(ex.world, _mice_root.get_child(i).global_position)

func _architecture_tick(p: Node3D, dt: float):
	for key in by_id.architecture_tour.targets:
		if not ex.main.lm.has(key): continue
		var near: bool = p.global_position.distance_to(ex.main.lm[key]) < 22.0
		_dwell[key] = minf(float(_dwell.get(key, 0.0)) + dt, 2.0) if near else 0.0
		if _dwell[key] >= 2.0: note("architecture", key)

func _festival_tick(p: Node3D, dt: float):
	var ev: Node = get_node_or_null("/root/Events")
	if ev == null: return
	var nearby := ""
	for id in ev.active:
		for prop in ev.props.get(id, []):
			if p.global_position.distance_to(prop.global_position) < 24.0:
				nearby = id
				break
		if nearby != "": break
	if nearby != _festival_id:
		_festival_id = nearby
		_festival_time = 0.0
	if nearby != "":
		_festival_time += dt
		if _festival_time >= 2.0: note("festival", nearby)

func _zoo_tick(p: Node3D, dt: float):
	for n in get_tree().get_nodes_in_group("zoo_animal"):
		if not n is Node3D or not n.has_meta("species_id"): continue
		var species_id: String = str(n.get_meta("species_id"))
		var close: bool = p.global_position.distance_to(n.global_position) < 8.0
		_zoo_dwell[species_id] = minf(float(_zoo_dwell.get(species_id,0.0)) + dt,1.5) if close else 0.0
		if _zoo_dwell[species_id] >= 1.5: notify_animal(species_id)

func _trolley_tick(dt: float):
	var content: Node = ex.main.get("content")
	var crowd: Node = get_node_or_null("/root/Crowd")
	if content == null or crowd == null or crowd.trolley == null or content.riding != crowd.trolley.t:
		_trolley_aboard = false
		_trolley_distance = 0.0
		return
	var t: Dictionary = crowd.trolley.t
	var length: float = crowd.trolley.line.get("len", 0.0)
	if length <= 0.0: return
	if not _trolley_aboard:
		_trolley_aboard = true
		_trolley_last = t.s
		return
	var delta: float = fposmod(float(t.s) - _trolley_last, length)
	_trolley_last = t.s
	if delta < 30.0: _trolley_distance += delta
	if _trolley_distance >= length * 0.5: note("trolley", "end_to_end")

func cancel(for_travel := false):
	end_ride(false,true)
	_chime_wait = 0.
	_trolley_aboard = false
	_trolley_distance = 0.0
	_festival_time = 0.0
	_dwell.clear()
	_zoo_dwell.clear()
	# Travel can begin before Explore's first process frame, or after leaving the world.
	if ex == null or not ex.bind(): return
	# A journal outing is a list of stops. Travelling to a stop in Free
	# Play should keep the selection, including the choice to hide the pin.
	# Timed observations and trolley distance always start over on arrival.
	var g := state()
	if for_travel and is_guided("trail_flowers"):
		# The flowers have their own progress in trail_finds. A selected
		# journal activity can be empty or still tracking other finds.
		return
	if for_travel and ex.main.free_play() and by_id.has(g.selected):
		if is_guided(g.selected): _refresh_pin(g.selected)
	else:
		g.selected = ""
		_clear_pin()
	ex.commit()
