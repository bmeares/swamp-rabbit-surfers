# Selectable journal activities. The selected activity alone collects progress; completion is durable in save.minigames.
extends Node

const DATA := "res://data/content/minigames.json"
const ZOO := "res://data/content/zoo.json"
const EVENTS = preload("res://events/events.gd")
const BRONZES = preload("res://world/main_mice.gd")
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
var outing: Node3D
var ex: Node
var activities := []
var by_id := {}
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

func _ready():
	var data = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	activities = data.get("activities", []) if data is Dictionary else []
	for a in activities: by_id[a.id] = a
	_load_zoo()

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
	if not g.get("selected") is String: g.selected = ""
	if g.selected == "mchan_cleanup": g.selected = ""  # b87: retire the old pickup activity in every save mode.
	return g

func available(id: String) -> bool:
	if not by_id.has(id): return false
	if id==RIVER.ID: return RIVER.available(ex.main)
	if ex.main and ex.main.free_play(): return true
	var req = by_id[id].get("requires")
	return req == null or req == "" or req in ex.st().get("done", [])

func select(id: String) -> bool:
	if not available(id) or (id!=RIVER.ID and state().completed.has(id)): return false
	if id == "zoo_visit" and by_id[id].targets.is_empty(): _load_zoo()
	if id == "zoo_visit" and by_id[id].targets.is_empty(): return false
	var g := state()
	if g.selected == id:
		_refresh_pin(id)
		return true
	end_ride(false,true)
	_chime_wait = 0.
	g.selected = id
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
		entry.done = g.completed.has(a.id)
		entry.found = g.progress.get(a.id, {}).size()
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
		g.completed[RIVER.ID] = true
		var frames: Array = ex.journal().frames
		if not ex.spots.RIVER_FRAME.id in frames: frames.append(ex.spots.RIVER_FRAME.id)
		end_ride(false)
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
	if not ex or not ex.bind() or state().selected != "a_little_music": return
	var colors: Array = by_id.a_little_music.targets
	if index >= 0 and index < colors.size(): note("chimes",colors[index])

func note(kind: String, key: String) -> bool:
	var g := state()
	var id: String = g.selected
	if id == "" or not by_id.has(id) or not available(id) or g.completed.has(id): return false
	var a: Dictionary = by_id[id]
	if a.kind != kind or not key in a.targets: return false
	var found: Dictionary = g.progress.get(id, {})
	if found.has(key): return false
	found[key] = true
	g.progress[id] = found
	if found.size() >= a.targets.size() and not a.targets.is_empty():
		g.completed[id] = true
		_chime_wait = 0.
		if kind=="campus": PASS.stamp(self,key,found,true)
		else: ex.show_toast("Activity complete", a.name, "Find another adventure in your journal.")
	elif kind=="campus":
		PASS.stamp(self,key,found,false)
	elif kind == "chimes":
		# A single pass can play several notes per frame. Save a partial
		# phrase once the rider pauses, without eight toasts or reroutes.
		_chime_wait = .82
		return true
	else:
		if kind == "mouse":
			var i: int = a.targets.find(key)
			var next: Array = a.targets.filter(func(t): return not found.has(t))
			ex.show_toast("Mice on Main   %d / 9" % found.size(),MOUSE_NAMES[i],MOUSE_CLUES[a.targets.find(next[0])],5.)
		else:
			ex.show_toast(a.name, "%d / %d" % [found.size(), a.targets.size()], a.hint)
	if is_guided(id):
		_refresh_pin(id)
	ex.commit()
	if g.completed.has(id):
		get_tree().call_group("secrets", "activity_complete", id)  # b35: the Mice on Main prize (explore/secrets.gd)
	return true

func notify_animal(species_id: String):
	# WP12 habitats expose species_id metadata on zoo_animal nodes; observations happen here.
	if by_id.has("zoo_visit") and by_id.zoo_visit.targets.is_empty(): _load_zoo()
	note("zoo", species_id)

func notify_purchase(rid: String, item_name: String):
	var drink := item_name.to_lower()
	var is_coffee := ["coffee", "latte", "cold brew", "cappuccino", "espresso"].any(func(word): return drink.contains(word))
	if rid in by_id.coffee_circuit.targets and is_coffee:
		note("coffee", rid)
	elif is_coffee:
		return
	else:
		var g := state()
		var used: Dictionary = g.get("food_businesses", {})
		if used.has(rid): return
		var found: Dictionary = g.progress.get("food_tour", {})
		var key := "meal_%d" % [found.size() + 1]
		if note("food", key):
			used[rid] = true
			g.food_businesses = used
			if is_guided("food_tour"): _refresh_pin("food_tour")
			ex.commit()

func notify_fly_catch():
	var found: Dictionary = state().progress.get("drive_game", {})
	note("flyball", "catch_%d" % [found.size() + 1])

func _process(dt: float):
	if not ex.bind(): return
	if not ex.main.get("world_ready"): return
	_street_points()  # the public art exists before an outing is selected
	_settle_time -= dt
	if _settle_time <= 0.:
		_settle_time = .36
		_settle_mice(ex.rider())
	var g := state()
	var id: String = g.selected
	if _chime_wait > 0.:
		_chime_wait -= dt
		if _chime_wait <= 0. and id == "a_little_music":
			if is_guided(id): _refresh_pin(id)
			ex.commit()
	if id == "community_garden" and _garden_stamps != g.progress.get(id,{}).size():
		_garden_stamps = g.progress.get(id,{}).size()
		if is_guided(id): _refresh_pin(id)
	if id == "" or g.completed.has(id) or not available(id): return
	var p: Node3D = ex.rider()
	if p == null: return
	if id in ["mice_on_main", "main_st_walk"]: _street_tick(id, p)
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
	if here.x < 35.0 or here.x > 385. or here.y < -926. or here.y > -304.: return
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
	if not ex or not ex.main or not ex.main.free_play() or ex.main.get("party_session"): return null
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
			note("mouse" if id == "mice_on_main" else "walk", ("mouse_%d" if id == "mice_on_main" else "block_%d") % [i + 1])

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
	if for_travel and ex.main.free_play() and by_id.has(g.selected):
		if is_guided(g.selected): _refresh_pin(g.selected)
	else:
		g.selected = ""
		_clear_pin()
	ex.commit()
