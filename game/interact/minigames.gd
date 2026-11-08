# Selectable journal activities. The selected activity alone collects progress; completion is durable in save.minigames.
extends Node

const DATA := "res://data/content/minigames.json"
const ZOO := "res://data/content/zoo.json"
const EVENTS = preload("res://events/events.gd")
# VisitGreenvilleSC's Mice on Main hunt names the nine and bounds them from
# Hyatt Regency to Westin Poinsett: https://www.visitgreenvillesc.com/mice-on-main/
const MOUSE_NAMES := ["Father Marvin", "Mother Maggie", "Marvin Jr.", "Marcley", "Millie", "Mitch", "Melissa", "Aunt Mifflin", "Uncle Miles"]
const WESTIN_XZ := Vector2(78.4,-393.4)  # Westin Poinsett hero anchor; official hunt ends here.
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
var _zoo_dwell := {}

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
	if ex.main and ex.main.free_play(): return true
	var req = by_id[id].get("requires")
	return req == null or req == "" or req in ex.st().get("done", [])

func select(id: String) -> bool:
	if not available(id): return false
	if id == "zoo_visit" and by_id[id].targets.is_empty(): _load_zoo()
	if id == "zoo_visit" and by_id[id].targets.is_empty(): return false
	var g := state()
	g.selected = id
	_trolley_aboard = false
	_trolley_distance = 0.0
	_festival_time = 0.0
	ex.commit()
	return true

func entries() -> Array:
	var g := state()
	var out := []
	for a in activities:
		var entry: Dictionary = a.duplicate(true)
		entry.locked = not available(a.id)
		entry.selected = g.selected == a.id
		entry.done = g.completed.has(a.id)
		entry.found = g.progress.get(a.id, {}).size()
		entry.total = a.targets.size()
		out.append(entry)
	return out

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
		ex.show_toast("Activity complete", a.name, "Find another adventure in your journal.")
	else:
		ex.show_toast(a.name, "%d / %d" % [found.size(), a.targets.size()], a.hint)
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
			ex.commit()

func notify_fly_catch():
	var found: Dictionary = state().progress.get("drive_game", {})
	note("flyball", "catch_%d" % [found.size() + 1])

func _process(dt: float):
	if not ex.bind(): return
	_street_points()  # the public-art mice exist in the world before an activity is selected
	var g := state()
	var id: String = g.selected
	if id == "" or g.completed.has(id) or not available(id): return
	var p: Node3D = ex.rider()
	if p == null: return
	if id in ["mice_on_main", "main_st_walk"]: _street_tick(id, p)
	elif id == "zoo_visit": _zoo_tick(p, dt)
	elif id == "architecture_tour": _architecture_tick(p, dt)
	elif id == "festival_passport": _festival_tick(p, dt)
	elif id == "trolley_end_to_end": _trolley_tick(dt)

func _street_points():
	if not mice.is_empty(): return
	var ev: Node = get_node_or_null("/root/Events")
	if ev == null: return
	var path: PackedVector2Array = ev.main_st_path(["hyatt_regency", "peace_center"])
	if path.size() < 2: return
	var westin_s := 0.0
	var best := INF
	var walked := 0.0
	for i in range(1,path.size()):
		var a: Vector2 = path[i-1]
		var b: Vector2 = path[i]
		var closest := Geometry2D.get_closest_point_to_segment(WESTIN_XZ,a,b)
		var d := closest.distance_squared_to(WESTIN_XZ)
		if d < best:
			best = d
			westin_s = walked + a.distance_to(closest)
		walked += a.distance_to(b)
	if westin_s < 100.0: return
	for i in 9:
		var block: Array = EVENTS.path_at(path, (i + 0.5) * walked / 9.0)
		blocks.append(block[0])
		var at: Array = EVENTS.path_at(path, (i + 0.5) * westin_s / 9.0)
		mice.append(at[0] + Vector2(-at[1].y, at[1].x) * (5.5 if i % 2 == 0 else -5.5))
	_make_mice()

func _mouse_part(parent: Node3D, shape: Mesh, at: Vector3, mat: Material):
	var m := MeshInstance3D.new()
	m.mesh = shape
	m.position = at
	m.material_override = mat
	parent.add_child(m)

func _make_mice():
	if _mice_root or not ex.main: return
	_mice_root = Node3D.new()
	_mice_root.name = "MiceOnMain"
	ex.main.add_child(_mice_root)
	var bronze := StandardMaterial3D.new()
	bronze.albedo_color = Color("#8B6540")
	bronze.metallic = 0.72
	bronze.roughness = 0.34
	var dark := bronze.duplicate()
	dark.albedo_color = Color("#4A382B")
	var body := SphereMesh.new()
	body.radius = 0.17
	body.height = 0.23
	var head := SphereMesh.new()
	head.radius = 0.1
	head.height = 0.16
	var ear := SphereMesh.new()
	ear.radius = 0.048
	ear.height = 0.018
	var tail := CylinderMesh.new()
	tail.top_radius = 0.009
	tail.bottom_radius = 0.014
	tail.height = 0.36
	for i in mice.size():
		var q: Vector2 = mice[i]
		var n := Node3D.new()
		n.name = "Mouse_%d" % [i+1]
		n.set_meta("mouse_name", MOUSE_NAMES[i])
		n.position = ex.main.ground(q) + Vector3.UP * 0.19
		n.rotation.y = i * 1.18
		_mice_root.add_child(n)
		_mouse_part(n, body, Vector3.ZERO, bronze)
		_mouse_part(n, head, Vector3(0,0.075,-0.12), bronze)
		for side in [-1.0,1.0]:
			_mouse_part(n, ear, Vector3(side*0.07,0.17,-0.10), bronze)
			_mouse_part(n, head, Vector3(side*0.06,0.10,-0.2), dark)
		var t := Node3D.new()
		t.position = Vector3(0,-0.01,0.26)
		t.rotation.x = PI/2.0 + 0.4
		n.add_child(t)
		_mouse_part(t, tail, Vector3.ZERO, bronze)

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

func cancel():
	_trolley_aboard = false
	_trolley_distance = 0.0
	_festival_time = 0.0
	_dwell.clear()
	_zoo_dwell.clear()
	# Travel can begin before Explore's first process frame, or after leaving the world.
	if ex == null or not ex.bind(): return
	state().selected = ""
	ex.commit()
