# Shared neighborhood life: lazy interiors, home ownership and design, cafe,
# reading and an original concert rhythm activity. Data is shared with Three.js.
extends Node3D
const ROOM_Y := 5000.0
var main: Node
var catalog: Dictionary
var entry_grid := {}
var entries_ready := false
var inside := false
var current := {}
var room: Node3D
var outside := Transform3D.IDENTITY
var old_allowed := []
var paused_nodes := {}
var outside_event_process := Node.PROCESS_MODE_INHERIT
var layer := CanvasLayer.new()
var panel: PanelContainer
var column: VBoxContainer
var concert_time := -1.0
var hits := []
var rhythm: Label
var singer := AudioStreamPlayer.new()
var backing := AudioStreamPlayer.new()
var story_concert := ""
var active_beats: Array = []
var active_window := 0.22
var concert_duration := 0.0
var audio_latency := 0.0
var outdoor_stage: Node3D
var concert_return := {}
var concert_hidden := {}
var civic_scenery := {}
var scenery_time := 0.0
var reading := false
var actions: Node
var place_cursor := Vector2.ZERO
var guide: Node
var director: Node
var mission_music: Node
var wall_material: StandardMaterial3D
var rabbit_tokens: Node
var progression: Node  # b32: perks, worn gear stats, snack buffs, unlock rules (content/progression.gd)
var _gear_timer := 0.0

func _init():
	# Both voices are musical. Assign before entering the tree, where the
	# global audio fallback sends unclassified players to the SFX bus.
	singer.bus = "Music"
	backing.bus = "Music"

func _ready():
	_register_trick_input()
	mission_music = preload("res://audio/mission_music.gd").new()
	mission_music.main = main
	add_child(mission_music)
	catalog = JSON.parse_string(FileAccess.get_file_as_string("res://data/lifestyle.json"))
	# b32: progression items join the Reedy Rides catalogue in memory (the web build keeps the classic list).
	var known := {}
	for it in catalog.store: known[it.id] = true
	for it in catalog.get("progression", {}).get("items", []):
		if not known.has(it.id): catalog.store.append(it)
	progression = preload("res://content/progression.gd").new()
	progression.life = self
	add_child(progression)
	actions = preload("res://content/actions.gd").new()
	actions.life = self
	add_child(actions)
	rabbit_tokens = preload("res://content/rabbit_tokens.gd").new()
	rabbit_tokens.life = self
	add_child(rabbit_tokens)
	guide = preload("res://ui/mission_guide.gd").new()
	guide.main = main
	add_child(guide)
	add_child(layer)
	director = preload("res://content/story_director.gd").new()
	director.life = self
	add_child(director)
	layer.layer = 22
	add_child(singer)
	add_child(backing)
	backing.finished.connect(func():
		if story_concert != "": finish_story_concert())
	audio_latency = AudioServer.get_output_latency()

func state() -> Dictionary:
	var s: Dictionary = main.save.get_or_add("lifestyle", {})
	s.get_or_add("owned", [])
	s.get_or_add("rooms", {})
	s.get_or_add("booksRead", [])
	s.get_or_add("concerts", {})
	return s

func save():
	state()
	if main.econ.has(1): main.econ[1].lifestyle = main.save.lifestyle
	if not bool(main.get("party_session")):
		FileAccess.open(main.SAVE, FileAccess.WRITE).store_string(JSON.stringify(main.save))

func _index_entry(v: Dictionary):
	var cell := Vector2i(floori(float(v.x)/16.0),floori(float(v.z)/16.0))
	entry_grid.get_or_add(cell,[]).append(v)

# b40 HOME: every enterable building's trigger sits at its FRONT DOOR (Bennett saw "Enter ..." out in the street). An
# entry's x, z is the door on the street-facing facade and nx, nz the facade's outward normal; the prompt shows only
# inside the zone DOOR_DEPTH m out from the door (sidewalk / porch side) and DOOR_HALF m either side of it
# (tools/check_b40_doors.gd lists every trigger's distance to its facade). Entries with no facade (vendor carts) keep a
# small radius. The cottage's door is home/home.gd (near_door), same zone.
const DOOR_DEPTH := 1.5
const DOOR_HALF := 1.3
const DOOR_BACK := 0.5    # slack behind the door line: the rider's capsule stops short of the wall
const VENDOR_R := 3.0
const SNAP_R := 16.0      # a hand-placed entry (lifestyle.json) snaps to the nearest facade within this

static func in_door_zone(v: Dictionary, q: Vector2) -> bool:
	if not v.has("nx"): return false
	var n := Vector2(float(v.nx), float(v.nz))
	var rel := q - Vector2(float(v.x), float(v.z))
	var a := rel.dot(n)
	return a >= -DOOR_BACK and a <= DOOR_DEPTH and absf(rel.dot(Vector2(-n.y, n.x))) <= float(v.get("hw", DOOR_HALF))

func _door_rec(v: Dictionary, door: Vector2, n: Vector2, y = null) -> Dictionary:
	var out := v.duplicate()
	out.x = door.x
	out.z = door.y
	out.nx = n.x
	out.nz = n.y
	if y != null: out.y = float(y)
	return out

# The facade edge of footprint ring set `rings` (centroid c) that faces `face` best (long enough for a door):
# [door (edge midpoint), outward normal], or [] when none.
# b40 POLISH2: with the world given, a door whose zone would reach into a carriageway (a mass fronting straight onto a lane)
# slides along its edge, or moves to the next best edge, so the zone stays on the sidewalk side.
static func facade_edge(rings: Array, c: Vector2, face: Vector2, w: Node = null) -> Array:
	var cands := []
	for ring in rings:
		for i in ring.size() - 1:
			var a := Vector2(ring[i][0], ring[i][1])
			var b := Vector2(ring[i + 1][0], ring[i + 1][1])
			var L := a.distance_to(b)
			if L < 2.4: continue
			var n := Vector2((b - a).y, -(b - a).x) / L
			var mid := (a + b) * 0.5
			if (mid - c).dot(n) < 0.0: n = -n
			cands.append([n.dot(face) * 2.0 + minf(L, 12.0) / 24.0, a, b, n, L])
	if cands.is_empty(): return []
	cands.sort_custom(func(x, y): return x[0] > y[0])
	var top: Array = cands[0]
	if w == null or not w.has_method("in_carriageway"):
		return [(top[1] + top[2]) * 0.5, top[3]]
	for e in cands:
		var L: float = e[4]
		for t in [0.5, 0.35, 0.65, 0.2, 0.8, 0.1, 0.9]:
			if L * minf(t, 1.0 - t) < 0.8 and t != 0.5: continue  # the door stays on the facade, in from a corner
			var d: Vector2 = (e[1] as Vector2).lerp(e[2], t)
			var n: Vector2 = e[3]
			if not w.in_carriageway(d + n * 0.75) and not w.in_carriageway(d + n * DOOR_DEPTH):
				return [d, n]
	return [(top[1] + top[2]) * 0.5, top[3]]

# The nearest building facade to q within SNAP_R: [door point on the edge, outward normal], or [].
func _snap_facade(w: Node, q: Vector2) -> Array:
	var best := SNAP_R
	var out := []
	var polys: Array = []
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			polys.append_array(w.bld_grid.get(w._gcell(q + Vector2(dx, dz) * 20.0), []))
	for i in w.dt_polys.size():
		var e: Array = w.dt_polys[i]
		if not (e[1] as Rect2).grow(SNAP_R).has_point(q): continue
		if w.dt_skip.has(w.dt_list[int(e[2])].slug): continue
		polys.append(e[0])
	var seen := {}
	for poly: PackedVector2Array in polys:
		if seen.has(poly): continue
		seen[poly] = true
		var c := Vector2.ZERO
		for v in poly: c += v
		c /= maxf(1.0, poly.size())
		for i in poly.size():
			var a := poly[i]
			var b := poly[(i + 1) % poly.size()]
			if a.distance_to(b) < 1.5: continue
			var on := Geometry2D.get_closest_point_to_segment(q, a, b)
			var d := on.distance_to(q)
			if d < best:
				var n := Vector2((b - a).y, -(b - a).x).normalized()
				if ((a + b) * 0.5 - c).dot(n) < 0.0: n = -n
				best = d
				out = [on, n]
	return out

func _prepare_entries():
	if entries_ready: return
	var w: Node = main.get_node_or_null("World")
	if w == null or not "kits" in w: return
	entries_ready = true
	# neighbourhood houses: the door is the kit's entrance marker, on the porch, facing the street
	var house_doors: Array = []
	var serial := 0
	for id in w.kits:
		if not str(id).begins_with("house_"): continue
		var md: Dictionary = w.house_catalog.get(id,{})
		if md.is_empty(): continue
		var mk: Dictionary = md.get("markers_godot_m", {})
		var ent: Array = mk.get("entrance", [0.0, 0.45, float(md.visual_bounds_godot_m[0][2]) + 3.0])
		for xf: Transform3D in w.kits[id]:
			var door: Vector3 = xf * Vector3(ent[0], ent[1], ent[2])
			var f: Vector3 = -xf.basis.z
			var n := Vector2(f.x, f.z).normalized()
			house_doors.append([Vector2(door.x, door.z), n, door.y, serial])
			serial += 1
	var named := {}
	for v in catalog.homes + catalog.venues:
		var q := Vector2(float(v.x), float(v.z))
		if v.get("kind", "") == "vendor":
			_index_entry(v)
			continue
		if v.has("door"):  # hand-placed in lifestyle.json: [x, z, nx, nz] (landmark halls with no footprint)
			_index_entry(_door_rec(v, Vector2(v.door[0], v.door[1]), Vector2(v.door[2], v.door[3]).normalized()))
			continue
		var hd: Array = []
		var hbest := 15.0
		for h in house_doors:
			if (h[0] as Vector2).distance_to(q) < hbest:
				hbest = (h[0] as Vector2).distance_to(q)
				hd = h
		if v.get("kind", "") == "home" and not hd.is_empty():
			named[hd[3]] = true
			_index_entry(_door_rec(v, hd[0], hd[1], hd[2]))
			continue
		var sn := _snap_facade(w, q)
		if not sn.is_empty(): _index_entry(_door_rec(v, sn[0], sn[1]))
		else:  # a landmark hall with no footprint (Peace Center): its plaza point, the zone opening toward the street
			var r := _door_rec(v, q, w._road_dir(q))
			r["no_facade"] = true
			_index_entry(r)
	for h in house_doors:
		if named.has(h[3]): continue
		_index_entry(_door_rec({"id":"house_%d" % h[3],"name":"Neighborhood house","kind":"visit"}, h[0], h[1], h[2]))
	# Downtown doors: the middle of the facade that faces the nearest street. Interiors are small, lazy rooms;
	# the exterior world is suspended while inside rather than rendered twice.
	for b in w.dt_list:
		if w.dt_skip.has(b.slug) or b.get("footprint",[]).is_empty(): continue
		var c := Vector2(float(b.position[0]),float(b.position[2]))
		var fe := facade_edge(b.footprint, c, w._road_dir(c), w)
		if fe.is_empty(): continue
		_index_entry(_door_rec({"id":"visit_"+str(b.slug),"name":"Downtown building","kind":"visit"}, fe[0], fe[1]))

# Every indexed trigger (checks).
func all_entries() -> Array:
	_prepare_entries()
	var out := []
	for k in entry_grid: out.append_array(entry_grid[k])
	return out

func entry(p: Node3D) -> Dictionary:
	if p == null or p.mode != "walk": return {}
	_prepare_entries()
	var q := Vector2(p.global_position.x,p.global_position.z)
	var cell := Vector2i(floori(q.x/16.0),floori(q.y/16.0))
	var nearest := {};var distance := INF
	for dx in range(-1,2):
		for dz in range(-1,2):
			for v in entry_grid.get(cell+Vector2i(dx,dz),[]):
				var d := q.distance_to(Vector2(float(v.x),float(v.z)))
				if v.has("nx"):
					if not in_door_zone(v, q): continue
					if v.has("y") and absf(p.global_position.y - float(v.y)) > 2.2: continue
				elif d > VENDOR_R: continue
				if d<distance:distance=d;nearest=v
	return nearest

func civic_target(p: Node3D) -> String:
	if p == null or inside or main.content == null: return ""
	for id in main.content.st().quests:
		if not main.content.data.quests.has(id): continue
		if main.world_missions and main.world_missions.step_running(id): continue
		var sp: Dictionary = main.content.step(id)
		if sp.type not in ["service", "concert", "valet"]: continue
		var dest = main.content.story_meeting("steve_eager") if sp.type == "concert" else main.content.place(sp.place)
		if dest != null and Vector2(p.position.x - dest.x, p.position.z - dest.z).length() < 9.0 and absf(p.position.y - dest.y) < 5.0:
			return id
	return ""

func civic_use(id: String):
	if main.world_missions and main.world_missions.use_step(id): return
	var sp: Dictionary = main.content.step(id)
	if sp.type == "valet":
		choose_bike_valet()
		return
	if sp.type == "concert":
		start_story_concert(id)
		return
	if main.me().mode != sp.get("mode", "walk"):
		main.msg = "Switch to %s to %s." % [sp.get("mode", "walk"), sp.label.to_lower()]
		return
	show_panel(sp.label, sp.question)
	for i in sp.choices.size():
		button(sp.choices[i], func():
			if i == int(sp.correct):
				main.content.advance(id)
				close_panel()
				director.enqueue(sp.label, sp.choices[i])
			else: main.msg = "Think about the people using this space. Try again.")
	button("Come back later", close_panel)

func prompt(p: Node3D) -> String:
	var quest := civic_target(p)
	if quest != "": return main.content.step(quest).label
	if reading: return "Reading in the park · F to close your book"
	if inside: return "%s · F for room actions" % current.name
	var v := entry(p)
	if v.get("kind", "") == "vendor": return "F to buy a snack · %s" % v.name
	return "Enter %s" % v.name if not v.is_empty() else ""

func use(p: Node3D) -> bool:
	var quest := civic_target(p)
	if quest != "":
		civic_use(quest)
		return true
	if reading:
		close_book()
		return true
	if inside:
		show_actions()
		return true
	var v := entry(p)
	if v.is_empty(): return false
	if v.kind == "store":
		shop()
		return true
	if v.kind == "vendor":
		progression.open_vendor(v)
		return true
	if v.kind == "home" and v.id not in state().owned:
		show_panel(v.name, "A place to call home · %d Rabbit Bucks" % v.price)
		button("Tour this house", func(): enter(v))
		button("Buy this house", func(): buy_house(v))
		button("Back", close_panel)
	else: enter(v)
	return true

func show_panel(title: String, detail := ""):
	detail = preload("res://ui/input_prompts.gd").adapt(detail)
	close_panel()
	panel = preload("res://ui/question_panel.gd").new()
	panel.life = self
	panel.title = title
	panel.detail = detail
	layer.add_child(panel)
	column = panel.column
	if main.me(): main.me().parked = true

func button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y = 52 * (preload("res://ui/touch_scroll.gd").dp(get_viewport()) if preload("res://ui/touch_controls.gd").wanted() else 1.0)
	b.pressed.connect(action)
	column.add_child(b)
	return b

func close_panel():
	if concert_time < 0: backing.stop()
	if is_instance_valid(panel): panel.queue_free()
	panel = null
	if main and main.me() and not reading and concert_time < 0: main.me().parked = false

func buy_house(v: Dictionary):
	var s := state()
	if v.id in s.owned: return
	if int(main.save.get("bucks", 0)) < int(v.price):
		main.msg = "Save %d Rabbit Bucks to buy %s." % [v.price, v.name]
		return
	main.save.bucks -= int(v.price)
	if main.econ.has(1): main.econ[1].bucks = main.save.bucks
	s.owned.append(v.id)
	s.rooms[v.id] = {"palette": 0, "furniture": []}
	save()
	enter(v)
	main.msg = "Welcome home! F to decorate."

func box(at: Vector3, size: Vector3, color: Color, collision := false) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	m.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.8
	m.material_override = mat
	m.position = at
	room.add_child(m)
	if collision:
		var b := StaticBody3D.new()
		var c := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		c.shape = shape
		b.add_child(c)
		m.add_child(b)
	return m

func enter(v: Dictionary):
	close_panel()
	var p: Node3D = main.me()
	if p == null: return
	if not inside:
		outside = p.global_transform
		old_allowed = p.allowed.duplicate()
		for n in [main.get_node("World"), main.content, main.community, main.get_node_or_null("ExploreSecrets"), main.airport, main.zoo]:
			if n:
				paused_nodes[n] = [n.visible, n.process_mode]
				n.visible = false
				n.process_mode = Node.PROCESS_MODE_DISABLED
		var events := get_node_or_null("/root/Events")
		if events:
			outside_event_process = events.process_mode
			events.process_mode = Node.PROCESS_MODE_DISABLED
			paused_nodes[events.root3d] = [events.root3d.visible, events.root3d.process_mode]
			events.root3d.visible = false
		var crowd := get_node_or_null("/root/Crowd")
		if crowd:
			paused_nodes[crowd] = [crowd.visible, crowd.process_mode, crowd.enabled]
			crowd.enabled = false
			crowd.visible = false
			crowd.process_mode = Node.PROCESS_MODE_DISABLED
		if main.wildlife:
			paused_nodes[main.wildlife] = [main.wildlife.visible, main.wildlife.process_mode]
			main.wildlife.visible = false
			main.wildlife.process_mode = Node.PROCESS_MODE_DISABLED
	if inside and is_instance_valid(room): room.queue_free()
	inside = true
	current = v
	room = Node3D.new()
	room.position.y = ROOM_Y
	add_child(room)
	box(Vector3(0, -0.12, 0), Vector3(12, 0.24, 10), Color("ad8b63"), true)
	for at in [Vector3(-6, 1.6, 0), Vector3(6, 1.6, 0), Vector3(0, 1.6, -5), Vector3(0, 1.6, 5)]:
		var wall := box(at, Vector3(0.2, 3.2, 10) if at.x != 0 else Vector3(12, 3.2, 0.2), Color("e7dcc8"), true)
		if at.z == -5: wall_material = wall.material_override
	# Window trim, artwork, skirting and laid floorboards add detail without outdoor draw cost.
	box(Vector3(-5.85, 1.8, -1.5), Vector3(0.04, 1.5, 2.4), Color("9cbfcd"))
	for i in range(-5, 6): box(Vector3(i, 0.006, 0), Vector3(0.018, 0.012, 10), Color("806142"))
	box(Vector3(0, 0.12, -4.85), Vector3(12, 0.15, 0.06), Color("f4eee3"))
	var light := OmniLight3D.new()
	light.position = Vector3(0, 2.8, 0)
	light.omni_range = 16
	light.light_energy = 2
	light.light_color = Color("ffe6c6")
	room.add_child(light)
	if v.kind == "cafe":
		box(Vector3(0, 0.55, -3), Vector3(7, 1.1, 1.1), Color("7c583e"), true)
		for x in [-3, 0, 3]:
			box(Vector3(x, 0.7, 0), Vector3(1.3, 0.08, 1.3), Color("95714d"))
	elif v.kind == "concert":
		box(Vector3(0, 0.18, -3), Vector3(9, 0.36, 3), Color("43352e"))
		box(Vector3(0, 1.05, -2.5), Vector3(0.04, 1.7, 0.04), Color("202024"))
		for x in [-4, -2, 0, 2, 4]:
			for z in [1, 2.4, 3.8]: box(Vector3(x, 0.45, z), Vector3(0.7, 0.9, 0.7), Color("713749"))
	else: rebuild_furniture()
	p.indoors = true
	p.cam_yaw = 0.0
	p.cam_pitch = 0.0
	p._cam_fresh = true
	p.mode = "walk"
	p.allowed = ["walk"]
	p.global_position = Vector3(0, ROOM_Y + 0.1, 2.8)
	p.velocity = Vector3.ZERO
	p.parked = false
	if p.cam: p.cam.global_position = p.global_position + Vector3(0, 2.2, 4.5)
	if p.cam: p.cam.look_at(p.global_position + Vector3.UP * 1.3)
	main.msg = "%s · F for room actions" % v.name

func leave():
	concert_time = -1
	close_panel()
	inside = false
	if room: room.queue_free()
	for n in paused_nodes:
		if is_instance_valid(n):
			n.visible = paused_nodes[n][0]
			n.process_mode = paused_nodes[n][1]
			if n == get_node_or_null("/root/Crowd") and paused_nodes[n].size() > 2:
				n.enabled = paused_nodes[n][2]
	paused_nodes.clear()
	var events := get_node_or_null("/root/Events")
	if events: events.process_mode = outside_event_process
	var p: Node3D = main.me()
	p.indoors = false
	p._cam_fresh = true
	p.allowed = old_allowed
	p.global_transform = outside
	p.velocity = Vector3.ZERO
	p.parked = false
	if p.cam: p.cam.global_position = p.global_position + Vector3(0, 2.2, 4.5)
	main.msg = "Back outside."

func show_actions():
	show_panel(current.name, "Your home" if current.id in state().owned else "Look around")
	if current.kind == "home":
		if current.id in state().owned: button("Interior design", decorate)
		else: button("Buy · %d Rabbit Bucks" % current.price, func(): buy_house(current))
	elif current.kind == "cafe":
		button("Talk to the barista", func(): show_panel("Your barista", "Welcome to %s! Coffee and a pastry? Take a seat and enjoy the neighborhood." % current.name); button("Order", show_actions))
		for k in ["coffee", "pastry"]:
			var it: Dictionary = catalog[k]
			button("%s · %d Rabbit Bucks" % [it.item, it.price], func(): order(it))
	elif current.kind == "store":
		button("Vehicles & accessories", shop)
	elif current.kind == "concert": button("Sing a concert", start_concert)
	button("Walk around", close_panel)
	button("Leave building", leave)

func store_entry() -> Dictionary:
	for v in catalog.venues:
		if v.id == "rabbit_store": return v
	return {}

func shop():
	if main.content and main.world_missions:
		var before: int = main.save.get("owned", []).size()
		main.world_missions._repair_keepsakes()
		if main.save.get("owned", []).size() != before: save()
	var new_ride := ""
	if main.content and main.content.REEDY.due(main.content):  # b93: the after-chapter errand is done; show its ride
		new_ride = main.content.REEDY.visited(main.content)
		save()
	if is_instance_valid(panel) and panel.name == "ReedyRides":
		panel.refresh()
		return
	close_panel()
	panel = preload("res://ui/ride_store.gd").new()
	panel.life = self
	if new_ride != "": panel.focus_vehicle(new_ride)
	layer.add_child(panel)
	if main.me(): main.me().parked = true

func buy_item(it: Dictionary):
	if main.me() == null: return
	purchase_item.rpc_id(1, str(it.get("id", "")))

@rpc("any_peer", "call_local", "reliable")
func purchase_item(item_id: String):
	if not multiplayer.is_server(): return
	var peer := multiplayer.get_remote_sender_id()
	if peer == 0: peer = multiplayer.get_unique_id()
	if main.players.get_node_or_null(str(peer)) == null or not main.econ.has(peer): return
	var matches: Array = catalog.store.filter(func(row): return row.id == item_id)
	if matches.is_empty(): return
	var item: Dictionary = matches[0]
	var account: Dictionary = main.econ[peer]
	var owned: Array = account.get_or_add("owned", [])
	if item_id not in owned:
		var locked: String = progression.lock_reason(item, account)
		if locked != "":
			main.note.rpc_id(peer, locked)
			return
		if int(account.get("bucks", 0)) < int(item.price):
			main.note.rpc_id(peer, "Not enough Rabbit Bucks.")
			return
		account.bucks = int(account.get("bucks", 0)) - int(item.price)
		owned.append(item_id)
	if item.kind == "accessory":
		_wear(account, item, true)
	elif item.kind not in ["vehicle", "perk", "upgrade"]:
		var look: Dictionary = main.PLAYER.normalize(account.get("appearance", {}))
		look[item.kind] = item.value
		account.appearance = main.PLAYER.normalize(look)
		account.outfit = look.outfit
	purchase_received.rpc_id(peer, account, item_id)

@rpc("authority", "call_local", "reliable")
func purchase_received(account: Dictionary, item_id: String):
	main.set_save(account, "Added to your Greenville collection.")
	var p: Node = main.me()
	if p == null: return
	var matches: Array = catalog.store.filter(func(row): return row.id == item_id)
	if matches.is_empty(): return
	var item: Dictionary = matches[0]
	if inside:
		old_allowed = p.allowed.duplicate()
		p.allowed = ["walk"]
	if item.kind not in ["vehicle", "perk", "upgrade"]:
		p.appearance = main.PLAYER.normalize(account.get("appearance", {}))
		p._build_visual()
	apply_gear()
	progression.evaluate_unlocks()
	if is_instance_valid(panel) and panel.has_method("refresh"): panel.refresh()

# b32 accessories: one item per slot, saved in appearance.gear and replicated with the look.
func _wear(account: Dictionary, item: Dictionary, on: bool):
	var look: Dictionary = main.PLAYER.saved_look(account)
	var gear: Dictionary = look.get("gear", {}).duplicate()
	if on: gear[str(item.slot)] = item.id
	elif gear.get(str(item.slot), "") == item.id: gear.erase(str(item.slot))
	look.gear = gear
	account.appearance = main.PLAYER.normalize(look)

func equip_item(it: Dictionary, on: bool):
	if main.me() == null: return
	set_equipped.rpc_id(1, str(it.get("id", "")), on)

@rpc("any_peer", "call_local", "reliable")
func set_equipped(item_id: String, on: bool):
	if not multiplayer.is_server(): return
	var peer := multiplayer.get_remote_sender_id()
	if peer == 0: peer = multiplayer.get_unique_id()
	if main.players.get_node_or_null(str(peer)) == null or not main.econ.has(peer): return
	var item: Dictionary = progression.item(item_id)
	if item.get("kind", "") != "accessory": return
	var account: Dictionary = main.econ[peer]
	if item_id not in account.get("owned", []) and not bool(account.get("free_play", false)):
		main.note.rpc_id(peer, "Add %s to your collection first." % item.name)
		return
	_wear(account, item, on)
	equip_received.rpc_id(peer, account, ("Wearing " if on else "Took off ") + str(item.name))

@rpc("authority", "call_local", "reliable")
func equip_received(account: Dictionary, text: String):
	main.set_save(account, text)
	var p: Node = main.me()
	if p == null: return
	p.appearance = main.PLAYER.normalize(account.get("appearance", {}))
	p._build_visual()
	apply_gear()
	if is_instance_valid(panel) and panel.has_method("refresh"): panel.refresh()

func open_collection(tab := ""):
	close_panel()
	panel = preload("res://ui/collection_screen.gd").new()
	panel.life = self
	if tab != "": panel.tab = tab
	layer.add_child(panel)
	if main.me(): main.me().parked = true

func rebuild_furniture():
	for c in room.get_children():
		if c.is_in_group("home_furniture"): c.queue_free()
	var layout: Dictionary = state().rooms.get(current.id, {"palette": 0, "furniture": []})
	if wall_material: wall_material.albedo_color = Color(catalog.palettes[int(layout.palette) % catalog.palettes.size()])
	for f in layout.furniture:
		for it in catalog.furniture:
			if it.id != f.item: continue
			var sz := Vector3(it.size[0], it.size[1], it.size[2])
			var m := box(Vector3(f.x, sz.y / 2, f.z), sz, Color(it.color), it.id != "rug")
			m.add_to_group("home_furniture")
			m.rotation.y = float(f.get("rotation", 0))
			var path := "res://assets/v3/interiors/%s.glb" % it.id
			if ResourceLoader.exists(path):
				var visual: Node3D = load(path).instantiate()
				m.mesh = null
				visual.position.y = -sz.y / 2
				m.add_child(visual)


func decorate():
	show_panel("Interior design", "Place items near where you stand. Up to 30 pieces per home.")
	button("Paint walls", func(): var r: Dictionary = state().rooms[current.id]; r.palette = (int(r.palette) + 1) % catalog.palettes.size(); save(); rebuild_furniture())
	for it in catalog.furniture:
		button("%s · %d Rabbit Bucks" % [it.name, it.price], func(): add_furniture(it))
	button("Rotate last item", rotate_last)
	button("Remove last item (refund)", remove_last)
	button("Back", show_actions)

func add_furniture(it: Dictionary):
	var r: Dictionary = state().rooms[current.id]
	if r.furniture.size() >= 30 or int(main.save.bucks) < int(it.price):
		main.msg = "Not enough Rabbit Bucks, or the room has 30 pieces."
		return
	var at: Vector3 = main.me().global_position - room.global_position
	var placed := {"item": it.id, "x": clampf(at.x, -5.7 + float(it.size[0]) / 2, 5.7 - float(it.size[0]) / 2), "z": clampf(at.z - 1.5, -4.7 + float(it.size[2]) / 2, 4.7 - float(it.size[2]) / 2), "rotation": 0.0}
	if not placement_clear(placed, r.furniture):
		main.msg = "That space is occupied. Walk to a clear spot before placing furniture."
		return
	r.furniture.append(placed)
	main.save.bucks -= int(it.price)
	if main.econ.has(1): main.econ[1].bucks = main.save.bucks
	save()
	rebuild_furniture()

func furniture_bounds(f: Dictionary) -> Rect2:
	var it: Dictionary = {}
	for item in catalog.furniture:
		if item.id == f.item: it = item; break
	if it.is_empty(): return Rect2()
	var sz := Vector2(float(it.size[0]), float(it.size[2]))
	if absi(roundi(float(f.get("rotation", 0)) / (PI / 2))) % 2 == 1: sz = Vector2(sz.y, sz.x)
	return Rect2(Vector2(f.x, f.z) - sz / 2, sz)

func placement_clear(f: Dictionary, others: Array) -> bool:
	var bounds := furniture_bounds(f)
	if not Rect2(-5.8, -4.8, 11.6, 9.6).encloses(bounds): return false
	if f.item == "rug": return true
	for other in others:
		if other.item != "rug" and bounds.grow(.08).intersects(furniture_bounds(other)): return false
	return true

func rotate_last():
	var r: Dictionary = state().rooms[current.id]
	if r.furniture.is_empty(): return
	var f: Dictionary = r.furniture.back().duplicate()
	f.rotation = float(f.get("rotation", 0)) + PI / 2
	if not placement_clear(f, r.furniture.slice(0, r.furniture.size() - 1)):
		main.msg = "Leave more space around this piece before rotating it."
		return
	r.furniture[-1] = f
	save()
	rebuild_furniture()

func remove_last():
	var r: Dictionary = state().rooms[current.id]
	if r.furniture.is_empty(): return
	var last: Dictionary = r.furniture.pop_back()
	for it in catalog.furniture:
		if it.id == last.item: main.save.bucks += int(it.price)
	if main.econ.has(1): main.econ[1].bucks = main.save.bucks
	save()
	rebuild_furniture()

func order(it: Dictionary):
	if int(main.save.bucks) < int(it.price): main.msg = "Not enough Rabbit Bucks."; return
	main.save.bucks -= int(it.price)
	if main.econ.has(1): main.econ[1].bucks = main.save.bucks
	var p: Node3D = main.me()
	if it.buff.stat == "speed": p.speed_mult = 1 + float(it.buff.amount) / 100
	else:
		p.regen_mult = 2.0
		p.stamina = minf(1.0, p.stamina + float(it.buff.amount) / 100)
	main.content.buff_until = main.clock + 180
	save()
	main.msg = "%s · enjoy!" % it.item
	close_panel()

func open_actions():
	if main.content.sitting or not main.content.hammock.is_empty(): main.content.stand_up(main.me())
	actions.open()

func read_book():
	actions.start(actions.ITEMS.filter(func(it): return it[3]=="book")[0])

func toggle_book():
	open_actions()

func close_book():
	reading = false
	actions.stop()
	close_panel()

func start_story_concert(id: String):
	if main.me() == null or not concert_return.is_empty(): return
	if not main.content.st().quests.has(id) or main.content.step(id).type != "concert": return
	story_concert = id
	var au := get_node_or_null("/root/Audio")
	if au: au.solo_music = true  # Steve's song only: no wind, river, traffic or crowd over it
	active_beats = catalog.steve_concert.beats
	active_window = float(catalog.steve_concert.window)
	concert_duration = float(catalog.steve_concert.duration)
	if inside: leave()
	actions.stop()
	main.content.close_talk()
	var p: Node3D = main.me()
	concert_return = {"transform":p.global_transform, "mode":p.mode, "parked":p.parked, "hold_clip":p.hold_clip, "frozen":main.env.frozen}
	main.env.frozen = true
	for node in [main.get_node("World"), main.content, main.community, main.wildlife, get_node_or_null("/root/Crowd")]:
		if node:
			concert_hidden[node] = [node.visible, node.process_mode]
			node.visible = false
			node.process_mode = Node.PROCESS_MODE_DISABLED
	outdoor_stage = preload("res://content/story_concert.gd").new()
	outdoor_stage.life = self
	add_child(outdoor_stage)
	outdoor_stage.build()
	p.mode = "walk"
	var spot: Transform3D = outdoor_stage.player_transform()  # b36 STAGE: on the TD Stage deck (story_concert.gd)
	p.global_position = spot.origin
	p.rotation.y = spot.basis.get_euler().y
	p.velocity = Vector3.ZERO
	p.speed = 0
	p.hold_clip = "idle"
	close_panel()
	panel = preload("res://ui/concert_track.gd").new()
	panel.life = self
	layer.add_child(panel)
	p.parked = true
	backing.stream = load("res://assets/v3/audio/greenville.ogg")
	hits = []
	concert_time = 0.0
	backing.play()

func end_story_concert():
	var au := get_node_or_null("/root/Audio")
	if au: au.solo_music = false
	concert_time = -1
	story_concert = ""
	backing.stop()
	if concert_return.is_empty(): return
	var p = main.me()
	if p:
		p.stop_trick()
		p.set_physics_process(concert_return.get("physics",true))
		p.physics_interpolation_mode = concert_return.get("interpolation",Node.PHYSICS_INTERPOLATION_MODE_INHERIT)
		p.mode = concert_return.mode
		p.global_transform = concert_return.transform
		p.velocity = Vector3.ZERO
		p.speed = 0
		p.hold_clip = concert_return.hold_clip
		p.parked = concert_return.parked
		p.reset_physics_interpolation()
		if p.cam: p.cam.make_current()
	for node in concert_hidden:
		if is_instance_valid(node):
			node.visible = concert_hidden[node][0]
			node.process_mode = concert_hidden[node][1]
	concert_hidden.clear()
	main.env.frozen = concert_return.frozen
	concert_return.clear()
	if is_instance_valid(outdoor_stage):
		outdoor_stage.set_process(false)
		outdoor_stage.queue_free()
	outdoor_stage = null

func start_concert():
	story_concert = ""
	active_beats = catalog.concert.beats
	active_window = float(catalog.concert.window)
	concert_duration = float(active_beats.back()) + 1.0
	if Time.get_unix_time_from_system() - float(state().concerts.get(current.id, 0)) < catalog.concert.repeat_cooldown:
		main.msg = "Take a short break before your next concert."
		return
	show_panel("Sing at %s" % current.name, "Press Sing when the cue turns gold. Eight beats; earn tips for good timing.")
	rhythm = Label.new()
	rhythm.text = "Get ready…"
	column.add_child(rhythm)
	button("Sing ♪", sing)
	button("Cancel", func(): concert_time = -1; close_panel())
	hits = []
	concert_time = 0

func sing():
	if concert_time < 0: return
	for i in active_beats.size():
		if i not in hits and absf(concert_time - float(active_beats[i])) <= active_window:
			hits.append(i)
			if story_concert != "": return
			var wav := AudioStreamWAV.new()
			wav.format = AudioStreamWAV.FORMAT_16_BITS
			wav.mix_rate = 22050
			var bytes := PackedByteArray()
			bytes.resize(6615 * 2)
			for j in 6615:
				var t := float(j) / 22050
				var note := 220.0 * pow(2.0, float([0, 2, 4, 7, 9, 7, 4, 0][i]) / 12)
				var sample := (sin(TAU * note * t) + 0.2 * sin(TAU * note * 2 * t)) * 10000 * sin(PI * float(j) / 6615)
				bytes.encode_s16(j * 2, int(sample))
			wav.data = bytes
			singer.stream = wav
			singer.play()
			return

func scenery_tick():
	if not main.me() or not main.content or inside: return
	var completed: Array = main.content.st().get("story_completed", [])
	# b93: the Alta Vista play yard itself stands in the player's own layout (content/room_to_grow/mission.gd).
	var projects := [["rtg_play_space", "q_tima_daycare", "PLAY SPACE · Room to Grow"], ["conference_bowater", "q_knox_district", "FALLS PARK CONFERENCE DISTRICT"], ["mikes_pizza", "", "BELLADINA’S PIZZERIA"], ["store", "", "REEDY RIDES"]]
	for project in projects:
		var at: Vector3 = Vector3(store_entry().x, 0, store_entry().z) if project[0] == "store" else main.content.place("story:" + project[0])
		if project[0] == "store": at = main.ground(Vector2(at.x, at.z))
		var near: bool = main.me().position.distance_squared_to(at) < 160.0 * 160.0
		if civic_scenery.has(project[0]): civic_scenery[project[0]].visible = near; continue
		if not near or (project[1] != "" and project[1] not in completed): continue
		var g := Node3D.new()
		g.position = at
		add_child(g)
		civic_scenery[project[0]] = g
		var old := room
		room = g
		if project[1] != "":
			box(Vector3(0, .15, 0), Vector3(6, .3, 4), Color("aab59e"))
			for x in [-2, 2]: box(Vector3(x, .5, -1), Vector3(1.4, 1, .6), Color("be9a69"))
		var sign := Label3D.new()
		sign.text = project[2]
		sign.position = Vector3(0, 2.5, 0)
		sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		g.add_child(sign)
		room = old

func _process(dt):
	if preload("res://party/input_guard.gd").competition_active(main): return
	_gear_timer -= dt
	if _gear_timer <= 0:
		_gear_timer = 0.5
		apply_gear()
	scenery_time -= dt
	if scenery_time <= 0:
		scenery_time = 1.0
		scenery_tick()
	# Valet owns the backing loop without running the concert note clock.
	if is_instance_valid(panel) and panel.name == "BikeValet":
		backing.stream_paused = get_tree().paused
		return
	if concert_time < 0 or get_tree().paused:
		backing.stream_paused = true
		return
	backing.stream_paused = false
	concert_time += dt
	if story_concert != "" and backing.playing:
		concert_time = maxf(0.0, backing.get_playback_position() + AudioServer.get_time_since_last_mix() - audio_latency)
	var near := false
	for b in active_beats: if absf(concert_time - float(b)) <= active_window: near = true
	if is_instance_valid(rhythm):
		rhythm.text = ("SING ♪" if near else "Wait for the next beat") + " · %d / %d" % [hits.size(), active_beats.size()]
		rhythm.modulate = Color("e4bc75") if near else Color.WHITE
	if concert_time >= concert_duration:
		if story_concert != "":
			finish_story_concert()
			return
		var reward := hits.size() * int(catalog.concert.reward_per_hit)
		main.save.bucks += reward
		if main.econ.has(1): main.econ[1].bucks = main.save.bucks
		state().concerts[current.id] = Time.get_unix_time_from_system()
		save()
		concert_time = -1
		show_panel("Encore!", "%d / 8 notes · %d Rabbit Bucks in tips" % [hits.size(), reward])
		button("Back", show_actions)

func finish_story_concert():
	if story_concert == "": return
	var quest := story_concert
	var count: int = panel.notes.size() if is_instance_valid(panel) and panel.name == "ConcertTrack" else active_beats.size()
	var score := hits.size()
	var ratio: float = preload("res://ui/concert_track.gd").goal_ratio(main)  # b39: DIFF.concert_pass_ratio (.40 Easy)
	var passed: bool = score >= ceili(count * ratio)
	end_story_concert()
	if passed and main.content.st().quests.has(quest) and main.content.step(quest).type == "concert": main.content.advance(quest)
	var after := "Go talk to Steve."  # b36: Steve performs only in his own chapter (Knox's opening night is gone)
	show_panel("Encore!" if passed else "Let’s rehearse again", "%d / %d cues. %s" % [score, count, after if passed else "Hit %d%% of notes to finish the mission." % roundi(ratio * 100.0)])
	button("Back outside", close_panel)
	if not passed: button("Try again", func(): close_panel(); start_story_concert(quest))

func _input(event):
	if preload("res://party/input_guard.gd").competition_active(main): return
	if is_instance_valid(panel) and panel.name == "ConcertTrack" and event is InputEventJoypadButton and event.button_index in [JOY_BUTTON_A,JOY_BUTTON_B,JOY_BUTTON_X,JOY_BUTTON_Y]: return
	if (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel")) and is_instance_valid(panel):
		end_story_concert()
		reading = false
		if main.me(): main.me().hold_clip = ""
		close_panel()
		main._pause_escape_frame = Engine.get_process_frames()
		get_viewport().set_input_as_handled()

func celebrate(q: Dictionary, prize: String):
	director.enqueue(q.title + " · Chapter complete", q.get("outro", "Your work made a difference. A stronger friendship, and a new ride waiting at Reedy Rides." if prize != "" else "Your work made a difference. Greenville is growing with you."), func(): _show_reward(q,prize))

func _show_reward(q: Dictionary, prize: String):
	if not main.me() or concert_time >= 0: return
	if q.get("final", false):  # b35: after the finale and credits, back to free roam with the gigs open
		show_panel("The story is complete!", "%s\n+%d Rabbit Bucks · Friendship with %s grew.\nRabbit Bucks gigs are open now: look for $ over neighbors' heads, or just explore." % [q.title, q.reward_bucks, main.content.npc(q.giver).name])
	else: show_panel("Chapter complete!", "%s\n+%d Rabbit Bucks · Friendship with %s grew." % [q.title, q.reward_bucks, main.content.npc(q.giver).name])
	if not q.get("reward_unlocks", []).is_empty():
		var names: Array[String] = []
		for id in q.reward_unlocks:
			var matches: Array = catalog.store.filter(func(item): return item.id == id)
			names.append(str(matches[0].name) if not matches.is_empty() else str(q.get("district_practice", {}).get("name", id.replace("_", " ").capitalize())))
		var extras := Label.new()
		extras.text = "Also unlocked · " + ", ".join(names)
		extras.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(extras)
		if q.has("district_practice"): button("Visit your new district club", main.world_missions._show_districts)
	if q.has("souvenir"):
		var souvenir := Label.new()
		souvenir.text = "★ " + q.souvenir.name + " collected!\n" + q.souvenir.description
		souvenir.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(souvenir)
		button("Browse World Missions", main.world_missions.open_board)
	if prize != "":
		var award := Label.new()
		award.text = "★  " + prize.replace("_", " ").capitalize() + " unlocked!  ★"
		award.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		award.add_theme_font_size_override("font_size", 28)
		award.modulate = Color("ffda81", 0)
		column.add_child(award)
		var tween := create_tween()
		tween.tween_property(award, "modulate:a", 1.0, 0.5)
		tween.tween_property(award, "self_modulate", Color("ffffff"), 0.5).from(Color("fff0a0"))
	# b93: the default next step is the trip to Reedy Rides (content/reedy_visit.gd); riding there instead leaves the
	# guidance pointing at its door.
	var reedy := button("Go to Reedy Rides" + (" · see your new %s" % str(main.content.VEHICLE_NAMES.get(prize, prize)).to_lower() if prize != "" else ""), go_to_reedy_rides)
	reedy.name = "ReedyRidesButton"
	button("Ride there myself" if main.content.REEDY.due(main.content) else "Next adventure", close_panel)
	reedy.grab_focus()
	ControllerUI.focus_screen(panel)

func go_to_reedy_rides():
	close_panel()
	if main._travel_allowed(multiplayer.get_unique_id()):
		main.visit_reedy_rides.rpc_id(1)  # the shared store trip: arrival at the door opens the store (lifestyle.shop)
		return
	shop()  # an accepted gig or World Mission keeps the rider here: the store opens in place, as Pause's shortcut does
	main.msg = "Reedy Rides is open right here. Your mission keeps you in place, so no trip this time."

# Mary's old quest key remains stable for saved chapters; the playable task is now bike valet.
func choose_bike_valet():
	main.content.close_talk()
	start_bike_valet()

func start_bike_valet(_legacy_festival := ""):
	if main.me() == null or not concert_return.is_empty(): return
	if not main.content.st().quests.has("q_mary_parade") or main.content.step("q_mary_parade").type != "valet": return
	if inside: leave()
	actions.stop()
	main.content.close_talk()
	close_panel()
	var p = main.me()
	concert_return = {"transform":p.global_transform,"mode":p.mode,"parked":p.parked,"hold_clip":p.hold_clip,"frozen":main.env.frozen,"physics":p.is_physics_processing(),"interpolation":p.physics_interpolation_mode}
	main.env.frozen = true
	for node in [main.get_node("World"), main.content, main.community, main.wildlife, get_node_or_null("/root/Crowd")]:
		if node:
			concert_hidden[node] = [node.visible,node.process_mode]
			node.visible = false
			node.process_mode = Node.PROCESS_MODE_DISABLED
	p.mode = "walk"
	p.parked = true
	p.hold_clip = "idle"
	p.velocity = Vector3.ZERO
	p.set_physics_process(false)
	panel = preload("res://ui/bike_valet.gd").new()
	panel.life = self
	# Reuse the shared backing player so the ambient/mission score yields to it.
	backing.stream = load("res://assets/v3/audio/missions/parade_roll.ogg").duplicate()
	backing.stream.loop = true
	backing.volume_db = 0.0
	backing.stream_paused = false
	backing.play()
	layer.add_child(panel)

func finish_bike_valet(passed: bool, returned: int, mistakes: int):
	var valet = panel if is_instance_valid(panel) and panel.name == "BikeValet" else null
	var points: int = int(valet.score) if valet else 0
	var stars: int = valet.stars() if valet else (2 if passed else 0)
	var best_streak: int = int(valet.rules.best_combo) if valet else 0
	var record := false
	if passed:
		var key: String = "valet:%d" % preload("res://content/difficulty.gd").level(main) if valet else "festival"
		var best: Dictionary = main.content.st().get_or_add("valet_best", {})
		record = points > int(best.get(key, 0))
		best[key] = maxi(int(best.get(key,0)),points)
	end_story_concert()
	close_panel()
	if passed:
		var s: Dictionary = main.content.st()
		if "bwg_tricks" not in s.flags: s.flags.append("bwg_tricks")
		if s.quests.has("q_mary_parade") and main.content.step("q_mary_parade").type == "valet": main.content.advance("q_mary_parade")
		main.content.commit("")
	var rating: String = "★".repeat(stars) + "☆".repeat(3 - stars)
	var mary: String = ["", "Mary: \"We got through the rush together. Thank you!\"", "Mary: \"Smooth! The line never backed up.\"", "Mary: \"Valet legend! Want a permanent vest?\""][clampi(stars, 0, 3)]
	var summary := "%s   %d bikes returned · %d points · best streak %d · %d mix-ups/walkouts.%s\n\n" % [rating, returned, points, best_streak, mistakes, "  New best!" if record else ""]
	show_panel("Bike valet complete!" if passed else "Another shift?", summary + (mary + " Talk to Mary for your reward. She also showed you the town's riding tricks: Actions → Tricks." if passed else "Tag bikes as they arrive and hand back the bike that matches each claim tag. Retries are free and a shift takes about a minute."))
	if not passed: button("Try again", choose_bike_valet)
	button("Back to Falls Park", close_panel)
	ControllerUI.focus_screen(panel)

# Registered in content code so installed small launchers receive the binding too.
func _register_trick_input():
	if InputMap.has_action("trick"): return
	InputMap.add_action("trick")
	var key := InputEventKey.new(); key.physical_keycode = KEY_K
	InputMap.action_add_event("trick", key)
	var pad := InputEventJoypadButton.new(); pad.button_index = JOY_BUTTON_RIGHT_STICK; pad.device = -1
	InputMap.action_add_event("trick", pad)

func quick_trick() -> bool:
	if preload("res://party/input_guard.gd").competition_active(main): return false
	var p: Node = main.me()
	if p == null or p.parked or inside or main.travel_pending or get_tree().paused or ControllerUI.blocks_gameplay(): return false
	if is_instance_valid(panel) or (main.content and (main.content.talk.visible or main.content.menu.visible or main.content.photo_cam != null)): return false
	if main.map and main.map.visible: return false
	if main.menus.title_ui or main.menus.pause_ui: return false
	var kind := "twirl" if p.mode == "skates" else "wheelie"
	var item := ["Trick", "Tricks", "coast", kind]
	if actions.reason(item) != "": return false
	return p.start_trick(kind)

func apply_gear():
	var p: Node = main.me()
	if p == null: return
	progression.apply(p)  # legacy perks (flask, bearings, flight reserve) plus b32 upgrades, worn gear and snacks
