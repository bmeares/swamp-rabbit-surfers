extends Node3D
# An untimed, host-authoritative opening adventure. Actual riders scout and carry
# in the ordinary world; both solo and co-op use the same rules and saved work.
const QUEST := "q_community_ride"
const PROPS = preload("res://content/ride_props.gd")
const SCOUTS := ["story:ty_trail_wayfinding", "story:calin_trail_connection"]
const ROUTE := ["story:world_unity_play_edge", "story:world_unity_splash_edge", "story:world_relay_north_return", "story:ride_meetup"]
const PERIOD := .1
const ARRIVAL_GRACE := .8
const PREPARE_SECONDS := 1.6
# Authored Unity trail frame: positive lawn points away from the river, toward
# the open Commons-side grass. Keep the saved route target on the real trail;
# every display footprint sits beside it, never across the riding corridor.
const TRAIL_ALONG := Vector3(.808736, 0, .588172)
const LAWN_SIDE := Vector3(.588172, 0, -.808736)
const SITE_YAW := -.628816
var content: Node
var _tick := 0.0
var _samples: Dictionary = {}
var _holds: Dictionary = {}
var _carriers: Dictionary = {}
var _models: Dictionary = {}
var _layout := ""
var _world: Node3D
var _presentation: Dictionary = {}
var _present_riders: Dictionary = {}
var _leader := ""
var _neighbors: Node

func _ready():
	name = "CommunityRide"
	process_physics_priority = 110
	_neighbors = preload("res://content/ride_neighbors.gd").new()
	_neighbors.ride = self; _neighbors.content = content; add_child(_neighbors)

func session() -> Node:
	return content.main.get_node_or_null("StoryCoop") if content and is_instance_valid(content.main) else null

func guest() -> bool:
	var coop := session()
	return coop != null and coop.guest()

static func complete_in(save: Dictionary) -> bool:
	return int(save.get("trail_story_version", 0)) < 92 and (QUEST in save.get("done", []) or QUEST in save.get("story_completed", []) or QUEST in save.get("coop_story_completed", []))

static func work(save: Dictionary) -> Dictionary:
	var qs: Dictionary = save.get("quests", {}).get(QUEST, {})
	if qs.is_empty(): return {}
	if not qs.get("ride_work") is Dictionary: qs.ride_work = {}
	var result: Dictionary = qs.ride_work
	for key in ["scouted", "delivered"]:
		if not result.get(key) is Array or result[key].size() != 2: result[key] = [false, false]
		for i in 2: result[key][i] = result[key][i] == true
	result.route = clampi(int(result.get("route", 0)), 0, ROUTE.size())
	# The four authored steps keep their indices. A b88 crew already on its
	# first loop has earned the ready lawn; never send it back to set up again.
	result.prepared = result.get("prepared", int(qs.get("step", 0)) >= 3) == true
	result.version = 2
	return result

func phase() -> int:
	if int(content.st().get("trail_story_version", 0)) >= 92: return -1
	if guest(): return int(session().remote.get("world_ride", {}).get("phase", -1))
	return int(content.st().get("quests", {}).get(QUEST, {}).get("step", -1))

func snapshot() -> Dictionary:
	if guest(): return session().remote.get("world_ride", {}).duplicate(true)
	var saved := work(content.st())
	var index := phase()
	# A guest keeps the finished site, but helping another host does not finish
	# their own quest. Its active work must still show its markers and supplies.
	var done := index < 0 and complete_in(content.st())
	var state := {"phase":index, "complete":done, "scouted":[true, true] if done else saved.get("scouted", [false, false]).duplicate(), "delivered":[true, true] if done else saved.get("delivered", [false, false]).duplicate(), "prepared":done or saved.get("prepared", false), "route":ROUTE.size() if done else int(saved.get("route", 0)), "cargo":{}, "leader":_leader, "preparing":0.0}
	for key in _holds:
		if str(key).ends_with(":prepare"): state.preparing = maxf(state.preparing, minf(1, float(_holds[key]) / PREPARE_SECONDS))
	for key in _carriers:
		var rider: Node3D = riders().get(str(_carriers[key]))
		if is_instance_valid(rider):
			var at := _carried_at(rider, int(key))
			state.cargo[key] = {"rider":str(_carriers[key]), "at":[at.x, at.y, at.z], "yaw":_facing(rider)}
	return state

func riders() -> Dictionary:
	var coop := session()
	if coop: return coop._riders()
	var rider: Node3D = content.main.me()
	return {str(rider.name):rider} if is_instance_valid(rider) else {}

func point(place: String) -> Vector3:
	var at = content.place(place)
	return at if at is Vector3 else Vector3.INF

func _available() -> bool:
	var peer: MultiplayerPeer = multiplayer.multiplayer_peer
	if peer and not peer is OfflineMultiplayerPeer and peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED: return false
	return content and is_instance_valid(content.main) and content.get("_world_entities_ready") == true and content.main.me() != null and not content.main.party_session and not preload("res://party/input_guard.gd").competition_active(content.main)

func _blocked() -> bool:
	if get_tree().paused or content.main.free_play(): return true
	var ui := get_node_or_null("/root/ControllerUI")
	if ui and ui.blocks_gameplay(): return true
	var cuts: Node = content.main.get("cutscenes")
	if cuts and cuts.active(): return true
	var menus: Node = content.main.get("menus")
	return menus != null and menus.get("title_ui") != null

func _physics_process(dt: float):
	if not _available():
		visible = false; _samples.clear(); _holds.clear(); _carriers.clear()
		return
	visible = true
	_tick += dt
	if _tick < PERIOD: return
	var elapsed := minf(_tick, .25); _tick = 0.0
	if not guest():
		if _blocked(): _observe_carriers(elapsed); _holds.clear()
		else: tick(elapsed)
	_sync_models(snapshot())

# Public deterministic entry used by actual-rider fixtures. Positions and dwell
# are validated here, never accepted as completion claims from a client.
func tick(dt: float):
	if guest(): return
	var index := phase()
	if index not in [0, 2, 3]: _holds.clear(); _carriers.clear(); return
	var saved := work(content.st())
	var all := riders()
	for id in _samples.keys():
		if not all.has(id): _samples.erase(id); _clear_holds(str(id))
	for key in _carriers.keys():
		if not all.has(_carriers[key]): _carriers.erase(key)
	for id in all:
		var rider: Node3D = all[id]
		var at := rider.global_position
		if not at.is_finite(): _clear_holds(str(id)); _release_cargo(str(id)); continue
		var sample: Dictionary = _samples.get(id, {"at":at, "grace":ARRIVAL_GRACE})
		var jump: bool = sample.at.distance_to(at) > maxf(4, 60.0 * dt)
		sample.at = at; sample.grace = ARRIVAL_GRACE if jump else maxf(0, float(sample.grace) - dt)
		_samples[id] = sample
		if jump:
			_clear_holds(str(id)); _release_cargo(str(id))
		if float(sample.grace) > 0 or rider.get("parked") == true or str(rider.get("mode")) in ["plane", "jetpack"]:
			_clear_holds(str(id))
			if str(rider.get("mode")) in ["plane", "jetpack"]: _release_cargo(str(id))
			continue
		if phase() != index: break
		match index:
			0:
				for i in SCOUTS.size():
					if saved.scouted[i]: continue
					if _hold(str(id) + ":scout:" + str(i), at, point(SCOUTS[i]), 5.0, dt):
						saved.scouted[i] = true; _credit(str(id), "scout")
						content.commit("Route connection checked · %d / 2" % saved.scouted.count(true))
						if saved.scouted.all(func(value): return value): content.advance(QUEST)
						break
			2:
				var carrying: Variant = _carriers.find_key(str(id))
				if carrying != null:
					_holds.erase(str(id) + ":prepare")
					if _hold(str(id) + ":drop", at, point("story:ride_meetup"), 6.0, dt):
						saved.delivered[int(carrying)] = true; _carriers.erase(carrying); _credit(str(id), "carry")
						content.commit("Banner roll delivered · %d / 2" % saved.delivered.count(true))
						_finish_preparation(saved)
				else:
					# One useful place-making job, at the same destination as the
					# banners. A third friend can ready the lawn while riders carry;
					# a solo player stops here between trips or after the deliveries.
					if not saved.prepared and _hold(str(id) + ":prepare", at, preparation_at(), 2.2, dt, PREPARE_SECONDS):
						saved.prepared = true; _credit(str(id), "welcome")
						content.commit("Welcome board ready · Your checked route is on the map and the rest area is open")
						_finish_preparation(saved)
						continue
					for i in 2:
						if saved.delivered[i] or _carriers.has(str(i)): continue
						if _hold(str(id) + ":lift:" + str(i), at, supply_at(i), 3.5, dt):
							_carriers[str(i)] = str(id); _clear_holds(str(id))
							content.main.msg = "Banner aboard · Bring it to the teal stands at the meet-up"
							break
			3:
				var next: int = int(saved.route)
				if next < ROUTE.size() and _hold(str(id) + ":lead:" + str(next), at, point(ROUTE[next]), 7.0, dt, .35):
					saved.route += 1; _leader = str(id); _credit(str(id), "lead")
					if int(saved.route) >= ROUTE.size():
						content.st().community_ride_keepsake = {"version":2, "scouted":saved.scouted.duplicate(), "delivered":saved.delivered.duplicate(), "prepared":saved.prepared, "route":saved.route}
						content.advance(QUEST)
					else: content.commit("Crew route · %d / %d stops" % [saved.route, ROUTE.size()])

func _finish_preparation(saved: Dictionary):
	if saved.prepared and saved.delivered.all(func(value): return value): content.advance(QUEST)

func _clear_holds(id: String):
	for key in _holds.keys():
		if str(key).begins_with(id + ":"): _holds.erase(key)

func _release_cargo(id: String):
	for key in _carriers.keys():
		if _carriers[key] == id: _carriers.erase(key)

# Menus suspend objectives, but retain physical cargo ownership. Keep observing
# its position so opening the map cannot turn fast travel into a delivery.
func _observe_carriers(dt: float):
	var all := riders()
	for key in _carriers.keys():
		var id: String = _carriers[key]
		var rider: Node3D = all.get(id)
		if not is_instance_valid(rider): _carriers.erase(key); continue
		var at := rider.global_position
		var sample: Dictionary = _samples.get(id, {"at":at, "grace":ARRIVAL_GRACE})
		if not at.is_finite() or sample.at.distance_to(at) > maxf(4, 60.0 * dt):
			_carriers.erase(key); sample.grace = ARRIVAL_GRACE
		sample.at = at; _samples[id] = sample

func _hold(key: String, at: Vector3, target: Vector3, radius: float, dt: float, duration := .7) -> bool:
	if not target.is_finite() or Vector2(at.x - target.x, at.z - target.z).length() > radius or absf(at.y - target.y) > 3.5:
		_holds.erase(key); return false
	_holds[key] = float(_holds.get(key, 0)) + dt
	if float(_holds[key]) < duration: return false
	_holds.erase(key); return true

func _credit(id: String, role: String):
	var coop := session()
	if coop and coop.has_method("contribute_story"): coop.contribute_story(QUEST, id, role)
	content._objective_jingle()

func supply_at(index: int) -> Vector3:
	var at := point("story:ride_supply") + TRAIL_ALONG * ((index * 2 - 1) * 1.8) + LAWN_SIDE * 4.4
	return content.main.ground(Vector2(at.x, at.z)) if content.main.has_method("ground") else at

func lawn_at(along: float, away: float) -> Vector3:
	return point("story:ride_meetup") + TRAIL_ALONG * along + LAWN_SIDE * away

func preparation_at() -> Vector3:
	var at := lawn_at(-4.4, 3.2)
	return content.main.ground(Vector2(at.x, at.z)) if content.main.has_method("ground") else at

func board_at(place: String) -> Vector3:
	# The Honor Tower approach runs northwest/southeast, at an angle to the
	# riverside spine. Its own perpendicular keeps that board off its path too.
	var away := Vector3(-.64, 0, -.768) if place == "story:calin_trail_connection" else LAWN_SIDE
	return point(place) + away * 4.4

func board_yaw(place: String) -> float:
	return .694738 if place == "story:calin_trail_connection" else SITE_YAW

func _carried_at(rider: Node3D, index: int) -> Vector3:
	var bike: bool = str(rider.get("mode")) != "walk"
	return rider.global_position + Basis(Vector3.UP, _facing(rider)) * Vector3(0, 1.28 if bike else 1.0, .48 if bike else -.42) + Vector3.UP * sin(Time.get_ticks_msec() * .004 + index) * .015

func _facing(rider: Node3D) -> float:
	var visual: Node3D = rider.get("visual")
	return visual.global_rotation.y if is_instance_valid(visual) else rider.global_rotation.y

func _rider_id(rider: Node3D) -> String:
	var id: Variant = riders().find_key(rider)
	return str(id) if id != null else ""

func instruction(rider: Node3D = null) -> String:
	var state := snapshot()
	if not is_instance_valid(rider): rider = content.main.me()
	var id := _rider_id(rider)
	match int(state.get("phase", -1)):
		0: return "Check both path connections · %d / 2. Stop beside either gold route board; friends can split up." % state.scouted.count(true)
		2:
			for load in state.get("cargo", {}).values():
				if str(load.get("rider", "")) == id: return "Banner aboard · Bring it to the teal stands at the meet-up. Friends can prepare the welcome board."
			var pending := marks(rider)
			var task: String = pending[0].label if not pending.is_empty() else "Ride with your crew to the meet-up"
			return "%s · Banners %d / 2 · Welcome board %s. Stop at the marker to help." % [task, state.delivered.count(true), "ready" if state.get("prepared", false) else "to prepare"]
		3:
			var n := clampi(int(state.route), 0, ROUTE.size() - 1)
			return "Lead the park loop · %d / %d. Next: %s. Everyone can help; take your time." % [n, ROUTE.size(), content._name(ROUTE[n])]
	return "Meet Calin beside the Honor Tower path to compare the route."

func progress_label() -> String:
	var state := snapshot()
	return "Connections %d/2 · Banners %d/2 · Welcome %s" % [state.get("scouted", []).count(true), state.get("delivered", []).count(true), "ready" if state.get("prepared", false) else "to prepare"]

func marks(rider: Node3D = null) -> Array:
	var state := snapshot(); var out: Array = []
	if not is_instance_valid(rider): rider = content.main.me()
	var id := _rider_id(rider)
	var sort_nearest := false
	match int(state.get("phase", -1)):
		0:
			for i in 2:
				if not state.scouted[i]: out.append({"position":point(SCOUTS[i]), "label":"Check path connection", "near_action":"Stop beside the gold board"})
			sort_nearest = true
		2:
			var cargo: Dictionary = state.get("cargo", {})
			var carrying: bool = cargo.values().any(func(load): return str(load.get("rider", "")) == id)
			if carrying:
				out.append({"position":point("story:ride_meetup"), "label":"Deliver your banner", "near_action":"Stop to raise your banner"})
			else:
				if not state.get("prepared", false): out.append({"position":preparation_at(), "label":"Prepare the welcome board", "near_action":"Stay beside the table to prepare it"})
				for i in 2:
					if not state.delivered[i] and not cargo.has(str(i)): out.append({"position":supply_at(i), "label":"Lift a banner roll", "near_action":"Stop to lift a banner roll"})
				sort_nearest = true
				if out.is_empty(): out.append({"position":point("story:ride_meetup"), "label":"Ride with the banner carriers", "near_action":"Meet your crew here"})
		3: out.append({"position":point(ROUTE[clampi(int(state.route), 0, ROUTE.size() - 1)]), "label":"Lead the park loop", "near_action":"Pause here with the group"})
	if sort_nearest and is_instance_valid(rider): out.sort_custom(func(a, b): return rider.global_position.distance_squared_to(a.position) < rider.global_position.distance_squared_to(b.position))
	for mark in out: mark.xz = Vector2(mark.position.x, mark.position.z)
	return out

func _add_prop(kind: String, at: Vector3, key: String, yaw := 0.0) -> Node3D:
	var node := PROPS.model(kind); _world.add_child(node); node.position = _floor(at) if kind != "roll" else at; node.rotation.y = yaw
	_models[key] = node
	return node

func _floor(at: Vector3) -> Vector3:
	var exclude: Array[RID] = []
	for rider in riders().values():
		if rider is CollisionObject3D: exclude.append(rider.get_rid())
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.5, at - Vector3.UP * 2.0, 1, exclude)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.position if not hit.is_empty() and hit.normal.y > .6 else at

func _sync_models(state: Dictionary):
	_presentation = state
	_present_riders = riders()
	var at: Vector3 = content.main.me().global_position
	var near: bool = Vector2(at.x + 1120, at.z + 750).length() < 420
	var p := int(state.get("phase", -1)); var done: bool = state.get("complete", false)
	var prepared: bool = state.get("prepared", false)
	var want := "%d:%s:%s:%s" % [p, done, str(state.get("scouted", [])), prepared] if near and (p >= 0 or done) else ""
	if want != _layout:
		_layout = want; _models.clear()
		if is_instance_valid(_world): _world.queue_free()
		_world = null
		if want == "": return
		_world = Node3D.new(); _world.name = "CommunityRideFurniture"; add_child(_world)
		for i in 2:
			_add_prop("board", board_at(SCOUTS[i]), "scout" + str(i), board_yaw(SCOUTS[i]))
		if p >= 2 or done:
			var table := _add_prop("welcome_table", lawn_at(-4.4, 4.4), "table", SITE_YAW)
			PROPS.caption(table, "UNITY PARK LOOP" if prepared else "WELCOME BOARD", Vector3(0, 1.43, .05), 1.6)
			PROPS.caption(table, "SPINKS · HONOR TOWER" if prepared else "STOP HERE TO PREPARE", Vector3(0, 1.26, .05), 1.65)
			if not prepared:
				var label := Label3D.new(); label.name = "PreparingWelcome"
				label.font_size = 48; label.pixel_size = .008; label.outline_size = 8
				label.modulate = PROPS.CREAM; label.outline_modulate = PROPS.DARK
				label.billboard = BaseMaterial3D.BILLBOARD_ENABLED; label.position = Vector3(0, 2.0, 0)
				label.visibility_range_end = 24.0
				table.add_child(label); _models.prepare_status = label
			var plaque := _add_prop("route_map", lawn_at(-4.4, 4.4), "map", SITE_YAW)
			plaque.visible = prepared
			if prepared:
				for i in 2: _add_prop("bench", lawn_at((i * 2 - 1) * 4.4, 7.7), "bench" + str(i), SITE_YAW + (-PI / 2 if i == 0 else PI / 2))
			if p == 2:
				for i in 2: _add_prop("cradle", supply_at(i), "cradle" + str(i), SITE_YAW)
				for i in 2: _add_prop("cradle", lawn_at((i * 2 - 1) * 1.8, 4.4), "receiving" + str(i), SITE_YAW)
				for i in 2: _add_prop("banner_half" + str(i), lawn_at(0, 10.4), "raised" + str(i), SITE_YAW)
			var banner := _add_prop("welcome", lawn_at(0, 10.4), "welcome", SITE_YAW)
			PROPS.caption(banner, "RIDE TOGETHER", Vector3(0, 2.72, .038), 3.65)
			banner.visible = p >= 3 or done
			if p == 2:
				for i in 2: _add_prop("roll", supply_at(i) + Vector3.UP * .86, "roll" + str(i), SITE_YAW)
			if p == 3 or done:
				for i in ROUTE.size() - 1: _add_prop("board", board_at(ROUTE[i]), "route" + str(i), SITE_YAW)
				_gathering(done)
			if done:
				PROPS.caption(table, "MADE POSSIBLE BY YOUR CREW", Vector3(0, 1.10, .05), 1.6)
	if not is_instance_valid(_world): return
	var status: Label3D = _models.get("prepare_status")
	if is_instance_valid(status):
		var amount := float(state.get("preparing", 0.0))
		status.text = "Preparing welcome · %d%%" % roundi(amount * 100) if amount > 0 else "Stop here to prepare"
	for i in 2:
		var raised: Node3D = _models.get("raised" + str(i))
		if is_instance_valid(raised): raised.visible = state.delivered[i]
		var model: Node3D = _models.get("roll" + str(i))
		if not is_instance_valid(model): continue
		model.visible = not state.delivered[i]
		var cargo: Dictionary = state.get("cargo", {}).get(str(i), {})
		if cargo.is_empty():
			model.position = supply_at(i) + Vector3.UP * .86; model.rotation = Vector3(0, SITE_YAW, 0)
		else:
			var rider: Node3D = riders().get(str(cargo.get("rider", "")))
			var pos: Array = cargo.get("at", [])
			if rider:
				model.position = _carried_at(rider, i); model.rotation.y = _facing(rider)
			elif pos.size() == 3:
				model.position = Vector3(pos[0], pos[1], pos[2]); model.rotation.y = float(cargo.get("yaw", 0))

func _process(dt: float):
	if not visible or not is_instance_valid(_world): return
	for key in _presentation.get("cargo", {}):
		var node: Node3D = _models.get("roll" + str(key))
		var rider: Node3D = _present_riders.get(str(_presentation.cargo[key].get("rider", "")))
		if is_instance_valid(node) and is_instance_valid(rider):
			node.position = node.position.lerp(_carried_at(rider, int(key)), 1.0 - exp(-25.0 * dt))
			node.rotation.y = lerp_angle(node.rotation.y, _facing(rider), 1.0 - exp(-25.0 * dt))

func _gathering(people := true):
	for i in 3:
		if people:
			var row := {"id":"ride_neighbor_%d" % i, "body_type":["average", "slim", "athletic"][i], "sex":["female", "male", "female"][i], "outfit_style":"cycling", "outfit_colour":["#277f7b", "#e8b855", "#c66c4b"][i], "hair":"short", "skin":"medium"}
			var resident: Node3D = content.npc_body(row)
			_world.add_child(resident); resident.position = _floor(lawn_at(-1.6 + i * 1.6, 7.9))
			resident.rotation.y = SITE_YAW + PI + (i - 1) * .25
			resident.set_meta("community_display", "neighbor")
			var lod: Node3D = resident.get_meta("lod1") if resident.has_meta("lod1") else null
			if is_instance_valid(lod):
				_world.add_child(lod); lod.transform = resident.transform; resident.remove_meta("lod1")
		if ResourceLoader.exists("res://assets/v2/vehicles/bike.glb"):
			var bike: Node3D = preload("res://player/touring.gd").parked("bike", Color(["#277f7b", "#e8b855", "#c66c4b"][i]))
			_world.add_child(bike); bike.position = _floor(lawn_at(2.8 + i * .95, 5.3))
			bike.rotation = Vector3(0, SITE_YAW + PI, -.06)
			bike.set_meta("community_display", "bike")
