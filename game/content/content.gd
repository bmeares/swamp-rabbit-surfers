# v2 content from res://data/content/*.json (docs/CONTENT.md, copied there by tools/osm/osm_to_world.py) and
# res://data/places.json (Godot x/z for everything with lat/lon): NPCs + dialogue, quests + log (J),
# restaurants, hammocks, Greenlink buses, BCycle, seats (sit and watch: interact/sit.gd); photo mode is
# ui/photo_mode.gd (toggle_photo stays as its compat entry).
# ponytail: runs on the peer that is also the server (offline / host) and edits main.econ for that peer;
# remote clients get none of this until v2 multiplayer is revived (DESIGN.md: single-player first).
extends Node3D
const WALLET := preload("res://ride_wallet.gd")
const FOCUS = preload("res://world/focus.gd")
const QUIET = preload("res://world/quiet.gd")
const DIFF = preload("res://content/difficulty.gd")  # b39 story difficulty
const FIRST_RIDE = preload("res://content/first_ride.gd")  # b93: Mike's shift teaches Switch wheels
const REEDY = preload("res://content/reedy_visit.gd")
const TRAIL = preload("res://content/trail_network/rules.gd")  # 2.61.x: Ty and Calin's one chapter (and its merge)
var first_hour: Node
var _ground_diag_count := 0
var _world_entities_ready := false

func _ground_diagnostic(stage: String, at: Vector2, drawn: Vector3, terrain_y: float) -> void:
	if "--profile-ground" not in OS.get_cmdline_user_args() or _ground_diag_count >= 64:
		return
	_ground_diag_count += 1
	var camera := get_viewport().get_camera_3d()
	var t3d: Node3D = main.get_node("World").terrain.t3d
	var collision = t3d.get_collision() if t3d else null
	print("NPC_GROUND_NONFINITE stage=%s xz=%s drawn=%s terrain_y=%s inside_focus=%s camera=%s collision_radius=%s collision_shape_size=%s" % [
		stage, at, drawn, terrain_y, FOCUS.contains(at), camera.global_position if camera else Vector3.INF,
		collision.get_radius() if collision else -1, collision.get_shape_size() if collision else -1])

const WANDER = {"srt_downtown": "falls_park", "downtown": "main_street", "reedy_river": "falls_park",
	"srt_north": "trailblazer_park", "srt_furman": "furman_bell_tower", "west_end": "fluor_field",
	"mill_villages": "judson_mill", "east_side": "cultural_corridor", "village_of_west_greenville": "brandon_mill",
	"greenlink_routes": "hughes_main_library"}  # wander:<area> -> anchor landmark (ponytail: no area polygons yet)
const NPC_MESH = "res://assets/v2/npc/%s.glb"
const NPC_SHADER = preload("res://content/npc_tint.gdshader")
const TALK_R = 4.5     # m: she stops beside somebody, not on their toes
const TALK_FIRST = 3.0 # m: from here on a person comes before the door or the e-bike dock beside them
const USE_R = 6.0
const BUFF_S = 180.0      # restaurant buffs last 3 game minutes (coordinator; data "minutes" not used yet)
const RENTAL_S = 0.0    # Retained for compatibility; rentals have no expiry.
const BUS_V = 10.0
const BUS_PAUSE = 10.0  # build 3: long enough to walk up to a stopping bus and board it (was 5 s)
const BUS_HALF = Vector2(1.3, 6.05)  # footprint half width / half length (greenlink_bus.glb: 2.55 x 12 m, origin in the middle)
const BUS_BOARD_R = 4.5  # m from the bus's footprint edge: beside it is close enough to board
const PASS = preload("res://interact/green_pass.gd")
const VISITS = {  # landmark id -> [bucks, message, repeat message]
	"greenville_theatre": [15,"Picked up a playbill at Greenville Theatre.","You already picked up today’s playbill."],
	"childrens_museum_upstate": [25, "Visited the Children's Museum of the Upstate!", "Come back tomorrow for another visit."],
	"upcountry_history_museum": [25, "Visited the Upcountry History Museum!", "Come back tomorrow for another visit."],
	"greenville_county_museum_of_art": [25, "Visited the Greenville County Museum of Art!", "Come back tomorrow for another visit."],
	"sigal_music_museum": [25, "Visited the Sigal Music Museum!", "Come back tomorrow for another visit."],
	"hughes_main_library": [10, "Returned a library book.", "The book return is full until tomorrow."]}
const TRUCK_KITCHEN := {"Reedy Tacos": "mexican", "Swamp Rabbit Scoops": "ice_cream", "Mill Village Crepes": "crepe"}   # the picture on its board
const TRUCK_MENU = [
	[{"item": "Brisket taco", "price": 7, "buff": {"stat": "stamina", "amount": 30, "minutes": 10}}, {"item": "Horchata", "price": 4, "buff": {"stat": "speed", "amount": 4, "minutes": 10}}, {"item": "Elote", "price": 5, "buff": {"stat": "stamina", "amount": 20, "minutes": 10}}],
	[{"item": "Pimento cheese dog", "price": 6, "buff": {"stat": "stamina", "amount": 25, "minutes": 10}}, {"item": "Lemonade", "price": 3, "buff": {"stat": "speed", "amount": 3, "minutes": 10}}, {"item": "Fries", "price": 4, "buff": {"stat": "stamina", "amount": 15, "minutes": 10}}],
	[{"item": "Peach ice cream", "price": 5, "buff": {"stat": "speed", "amount": 5, "minutes": 10}}, {"item": "Waffle cone", "price": 6, "buff": {"stat": "stamina", "amount": 20, "minutes": 10}}, {"item": "Milkshake", "price": 6, "buff": {"stat": "stamina", "amount": 25, "minutes": 10}}],
	[{"item": "Ham crepe", "price": 7, "buff": {"stat": "stamina", "amount": 30, "minutes": 10}}, {"item": "Nutella crepe", "price": 6, "buff": {"stat": "speed", "amount": 4, "minutes": 10}}, {"item": "Iced coffee", "price": 4, "buff": {"stat": "speed", "amount": 5, "minutes": 10}}]]
# Each stand serves food by the glass or plate. Its packaged specialty
# is a separate gift in friends.gd. Rows are name, price, stat and amount.
const MARKET_RECIPES := [
	[["Peaches",3,"stamina",15], ["Boiled peanuts",4,"stamina",20], ["Sweet tea",2,"speed",3]],
	[["Honeycomb toast",5,"stamina",25], ["Biscuits with honey",4,"stamina",20], ["Honey lemonade",3,"speed",4]],
	[["Market salad",5,"stamina",25], ["Fried green tomatoes",4,"stamina",20], ["Mint iced tea",3,"speed",4]],
	[["Cinnamon roll",4,"stamina",20], ["Trail cookie",3,"speed",4], ["Iced coffee",4,"speed",5]],
	[["Dill pickle chips",4,"stamina",20], ["Pimento cheese sandwich",6,"stamina",30], ["Pickle spear",2,"speed",3]],
	[["Hibiscus lemonade",3,"speed",4], ["Lavender shortbread",4,"stamina",20], ["Butter croissant",4,"stamina",20]],
	[["Cheese board",6,"stamina",30], ["Soft pretzel",4,"stamina",20], ["Iced tea",2,"speed",3]],
	[["Blackberry toast",4,"stamina",20], ["Strawberry biscuit",5,"stamina",25], ["Berry soda",3,"speed",4]],
]
const MARKET_STALLS = ["Blue Ridge Peaches", "Upstate Honey", "Reedy Greens", "Paris Mountain Bakery", "Travelers Rest Pickles", "Mill Village Flowers", "Foothills Cheese", "Swamp Rabbit Jams"]
var market := {}          # market tent id -> counter xz
var truck_signs := {}     # food_truck_N -> its menu sign nodes (shown only while the truck is out)
var _trucks_was := []
const HAMMOCK = "res://assets/v2/props/hammock.glb"
const BUS = "res://assets/v2/vehicles/greenlink_bus.glb"
const BUS_WHEEL_R = 0.48  # Codex greenlink_bus
const BUS_BOARD = Vector3(1.9, 0.1, -4.7)  # board_point socket (curb side, front door)
static var BUS_LAMP := _glow(Color(1.0, 0.95, 0.85), 4.0)
static var BUS_CABIN := _glow(Color(1.0, 0.85, 0.6), 0.6)

static func _glow(c: Color, e: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = e
	return m

var main: Node
var data := {}            # npcs, dialogue, quests (id -> quest), restaurants (id -> r), hammock_spots, tips
var story_places: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/story_places.json"))
# Hand-picked places to stand, each with what there is to look at (its _doc says how to add some for another place).
var stands: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/neighbor_spots.json"))
var places := {}
# Generated on the finished city footprint. The source addresses and bus
# centerlines stay intact, with interactions moved onto walkable frontage.
var access := {}
var _street_labels := Node3D.new()
var _npc_access := {}      # static focus membership; never run polygon/ground scans each physics tick
var _quest_access := {}
var _npc_by_id := {}
var async_init := false
var _world_entities_preparing := false
const CYCLE_SIGN = preload("res://world/market/cycle_post.res")
const TRANSIT_SIGN = preload("res://world/market/greenlink_stop.res")
const GREENLINK_STOPS = preload("res://content/greenlink_stops.gd")
var _breakfast: MeshInstance3D
var _wander_tick := 0
var _trucks_key := Vector3i(-1, -1, -1)
var _last_bus_night := -1.0
var npcs := {}            # id -> Node3D (spawned for the current hour)
var ui := CanvasLayer.new()
var talk := preload("res://ui/conversation.gd").new()
var talk_npc := ""
const NEIGHBORS = preload("res://content/neighbor_visits.gd")
var visiting := ""  # a personal Free Play destination, never a quest or a shared objective
var menu := preload("res://ui/food_counter.gd").new()
var _counter_blocks := {}
var log_panel := Label.new()
var flight: Node          # content/flight.gd: Knox's flying lessons
const SPOKEN = preload("res://content/mission_briefing.gd")
var last_pos = null
var buff_until := 0.0
var rental_until := 0.0
var rented_bike: Node3D
var sitting := false
var porch_rocker := -1
var park_swing := -1
var _seat_return_mode := ""
var _seat_return_pos := Vector3.INF
var _seat_return_yaw := 0.0
const PATIO = preload("res://world/coffee_patio.gd")
var patio: PATIO
var seat_kind := ""       # "bench" / "swing" / "porch" / "hammock" while seated (interact/sit.gd watches from it)
var seat_name := ""       # what the rider sits on, for the sit-and-watch caption
const TERRACE := preload("res://world/court_terrace.gd")
const POINSETT = preload("res://world/poinsett_plaza.gd")
var _meeting_places: Node3D
var _seat_count := -1
var _seat_anchors := -1
var _seats := []          # world.seats + landmark `seat*` empties, [position, yaw, what]
var hammock := {}         # {cloth, near} while resting
var tree_a = null         # first tree picked for a hammock
var buses := []           # {node, route, s, pause, next, len}
var stop_signs: Array[Node3D] = []
var _stop_quality := ""
var riding = null         # bus dict while aboard
var alight_next := false
var photo_cam: Camera3D
var photos := 0
var friends: Node          # b36: content/friends.gd (friendship hearts, gifts)
var photo_requests: Node   # b36: content/photo_requests.gd (photo requests, the photo album)
var community_ride: Node3D # b88: ordinary-world cooperative opening adventure and persistent meet-up
var trail_network: Node3D  # b93: content/trail_network_mission.gd (Ty and Calin's chapter tasks, the network board)
var room_to_grow: Node3D   # b93: content/room_to_grow/mission.gd (Tina's chapter: yard raising, kit run, opening day)
var greenville_welcome: Node3D   # b93: content/greenville_welcome/mission.gd (Shannon's chapter: lead the delegation stop to stop, the photo, the e-bike)
var district_finale: Node3D  # b93: district/jobs/finale.gd (Knox's finale: the crew rally, the machines, the park)

func _ready():
	name = "Content"
	add_to_group("story_state")  # b35: is_free_exploration / story_complete / active_mission_summary (UI reads these)
	for n in ["npcs", "dialogue", "quests", "restaurants", "hammock_spots", "tips", "profiles", "parks"]:
		data[n] = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/%s.json" % n))
	data.quests = _by_id(data.quests.quests)
	data.restaurants = _by_id(data.restaurants.restaurants)
	data.hammock_spots = _by_id(data.hammock_spots.hammock_spots)
	data.tips = data.tips.tips
	_npc_by_id = _by_id(data.npcs.npcs)
	places = JSON.parse_string(FileAccess.get_file_as_string("res://data/places.json"))
	access = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/street_access.json"))
	access.restaurants.merge(preload("res://world/north_town.gd").boards(), true)
	for rid in access.restaurants:
		places.restaurants[rid] = access.restaurants[rid].slice(0,2)
	# Use the same point as the docked bikes, even at stations set back
	# from the mapped center to keep the trail itself open.
	for i in places.bcycle.size():
		var dock := main.get_node("World").get_node_or_null("bcycle_%d"%i)
		if dock: places.bcycle[i].xz = [dock.position.x,dock.position.z]
	# OSM locates both counters inside the solid City massing. Serve the
	# same dishes, gifts and quests at the accessible street entrances.
	for id in TERRACE.COUNTERS:
		var q: Vector2 = TERRACE.COUNTERS[id][0]
		places.restaurants[id] = [q.x,q.y]
	for rid in places.restaurants:  # a restaurant with its own v2 landmark serves at the glb's `counter` empty
		# The café may be streamed out when the session starts. The old
		# OSM center is on the other side of the building, 25 m away.
		var fallback: Vector3 = main.lmx[PATIO.ID]*PATIO.WINDOW if rid==PATIO.ID and main.lmx.has(PATIO.ID) else Vector3.INF
		var ctr: Vector3 = main.anchor(rid, "counter", fallback)
		if ctr != Vector3.INF:
			places.restaurants[rid] = [ctr.x, ctr.z]
	var w: Node3D = main.get_node("World")
	for i in w.food_trucks.size():  # food trucks: fictional vendors with their own small menus
		var ft: Array = w.food_trucks[i]
		var rid := "food_truck_%d" % i
		places.restaurants[rid] = [ft[2].x, ft[2].z]
		data.restaurants[rid] = {"id": rid, "name": ft[0], "cuisine": "food truck", "menu": TRUCK_MENU[i % TRUCK_MENU.size()]}
	for i in w.market_tents.size():  # Saturday Market stalls: only while the tents are up
		var c3: Vector3 = w.anchors.get("market_tent_%d" % i, {}).get("counter", w.market_tents[i].global_position)
		market[("market_tent_%d" % i)] = [c3.x, c3.z]
		data.restaurants["market_tent_%d" % i] = {"id": "market_tent_%d" % i, "name": MARKET_STALLS[i % MARKET_STALLS.size()], "cuisine": "Saturday Market",
			"menu": market_menu(i)}
	if main.lmx.has(PATIO.ID): patio = PATIO.new(main.lmx[PATIO.ID])
	_index_counters()
	add_child(ui)
	talk.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	talk.position.y -= 220
	talk.custom_minimum_size.x = 560
	talk.hide()
	ui.add_child(talk)
	menu.hide()
	var counter_layer := CanvasLayer.new()
	counter_layer.layer = 7  # Above the riding HUD, below the map and pause menu.
	counter_layer.name = "Counters"
	ui.add_child(counter_layer)
	counter_layer.add_child(menu)
	_street_labels.name = "StreetLabels"
	add_child(_street_labels)
	menu.visibility_changed.connect(func(): _street_labels.visible = not menu.visible)
	log_panel.position = Vector2(18, 172)  # the top-left column under ui/hud.gd's card
	log_panel.theme_type_variation = "HudPill"
	log_panel.add_theme_font_size_override("font_size", 15)
	banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	banner.position += Vector2(-300, 90)
	banner.custom_minimum_size = Vector2(600, 0)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.autowrap_mode = TextServer.AUTOWRAP_WORD
	banner.add_theme_font_size_override("font_size", 26)
	banner.self_modulate.a = 0.0  # data only (checks read it): ui/hud.gd draws it as its title card
	banner.visible = false
	ui.add_child(banner)
	log_panel.visible = false
	ui.add_child(log_panel)
	_slot_hour = int(main.hour)
	friends = preload("res://content/friends.gd").new()  # b36 SOCIAL
	friends.content = self
	add_child(friends)
	photo_requests = preload("res://content/photo_requests.gd").new()
	photo_requests.content = self
	add_child(photo_requests)
	for extra in [preload("res://content/pizza_prop.gd"), preload("res://content/delegates.gd"), preload("res://content/gigs/parcels.gd"), preload("res://content/bus_errand.gd")]:  # b48: Mike's pizza, Shannon's Boston visitors
		var n: Node = extra.new()
		n.content = self
		add_child(n)
	flight = preload("res://content/flight.gd").new()
	flight.content = self
	add_child(flight)
	community_ride = preload("res://content/community_ride.gd").new()
	community_ride.content = self
	add_child(community_ride)
	trail_network = preload("res://content/trail_network_mission.gd").new()  # b93: Ty and Calin's played chapter
	trail_network.content = self
	add_child(trail_network)
	room_to_grow = preload("res://content/room_to_grow/mission.gd").new()  # b93: Tina's played chapter
	room_to_grow.content = self
	add_child(room_to_grow)
	greenville_welcome = preload("res://content/greenville_welcome/mission.gd").new()  # b93: Shannon's played chapter
	greenville_welcome.content = self
	add_child(greenville_welcome)
	district_finale = preload("res://district/jobs/finale.gd").new()  # b93: Knox's played finale
	district_finale.content = self
	add_child(district_finale)
	first_hour = preload("res://content/first_hour.gd").new()  # her first evening: a door that opens, the way home, the porch
	first_hour.content = self
	add_child(first_hour)
	if not async_init:
		prepare_world_entities()

func _place_stops():
	var destinations := preload("res://world/unity_destinations.gd").new()
	destinations.content = self
	add_child(destinations)
	_meeting_places = preload("res://world/meeting_places.gd").new()
	add_child(_meeting_places)
	_seat_count = -1

# Residents, quest markers and buses, made under the loading cover.
func prepare_world_entities():
	if _world_entities_ready: return
	_world_entities_ready = true
	_slot_hour = int(main.hour)
	_place_stops()
	spawn_npcs()
	_markers()
	_buses()
	_sync_stop_quality()

func prepare_world_entities_async():
	if _world_entities_ready: return
	if _world_entities_preparing:
		while _world_entities_preparing and is_inside_tree():
			await get_tree().process_frame
		return
	_world_entities_preparing = true
	_slot_hour = int(main.hour)
	_place_stops()
	await get_tree().process_frame
	if not is_inside_tree():
		_world_entities_preparing = false
		return
	await _spawn_npcs_async()
	if not is_inside_tree():
		_world_entities_preparing = false
		return
	_markers()
	await get_tree().process_frame
	if not is_inside_tree():
		_world_entities_preparing = false
		return
	await _buses_async()
	if not is_inside_tree():
		_world_entities_preparing = false
		return
	_stop_quality = ""
	_sync_stop_quality()
	_world_entities_ready = true
	_world_entities_preparing = false

static func _by_id(rows: Array) -> Dictionary:
	var d := {}
	for r in rows:
		d[r.id] = r
	return d

func st() -> Dictionary:
	var s: Dictionary = main.econ.get(multiplayer.get_unique_id(), main.save)
	for k in ["flags", "done", "tips"]:
		if not s.has(k): s[k] = []
	if not s.has("quests"): s.quests = {}
	if not is_same(s, _repaired) and data.has("quests") and data.quests is Dictionary and data.quests.has("q_mike_pizza"):
		_repaired = s
		_repair_quests(s)
	return s

# b33, once per loaded save: a mission replayed under the old "repeatable" rule (completed AND active again) is closed,
# a step index past a shortened mission (Mike's shift went from four steps to two) lands on its last step, and
# duplicate completions collapse.
var _repaired: Dictionary = {}
func _repair_quests(s: Dictionary):
	# Retire old long-distance pizza destinations, including previously latched Hard saves.
	s.get("place_tiers", {}).erase("pizza_5")
	# Keep the legacy Mary quest ID so completed chapters and dependent gigs survive.
	var mary: Dictionary = s.quests.get("q_mary_parade", {})
	if not mary.is_empty() and int(mary.get("v", 0)) < 62:
		mary.step = 1 if int(mary.get("step", 0)) >= 3 else 0
		mary.n = 0.0
		mary.elapsed = 0.0
		mary.v = 62
		for field in ["cargo", "world_route", "world_activity"]: mary.erase(field)
	# Steve's chapter is the song and the talk after it: a save from the time when a trip to the shop stood between the two
	# (its steps 1 and 2) goes on with the talk, step 1 below. The shop is the stop after the chapter (reedy_visit.gd).
	# b93: Ty's and Calin's chapter is played tasks; 2.61.x merged its two quests into one. Completed halves and rewards
	# stay, an in-progress half keeps its task, and an older layout restarts at its half's first task (trail_network/rules.gd).
	TRAIL.migrate(s)
	preload("res://content/room_to_grow/rules.gd").migrate(s)  # b93: an active Tina save lands in the matching beat
	preload("res://content/greenville_welcome/rules.gd").migrate(s)  # b93: an active Shannon save lands at the matching stop
	if "q_community_ride" not in s.get("done", []) and "q_community_ride" not in s.get("story_completed", []): s.trail_story_version = 92
	var finished: Array = s.done + s.get("story_completed", [])
	for id in s.quests.keys():
		if not data.quests.has(id): continue
		if id in finished:
			s.quests.erase(id)
			continue
		var qs: Dictionary = s.quests[id]
		var count: int = data.quests[id].steps.size()
		if int(qs.get("step", 0)) >= count:
			qs.step = count - 1
			qs.n = 0.0
			qs.erase("cargo")
	var unique: Array = []
	for id in s.done:
		if id not in unique: unique.append(id)
	if unique.size() != s.done.size(): s.done = unique
	# b35: Knox's chapter grew from five steps (build, deliver, walk route, stencil, talk) to six (timed crew ride,
	# deliver, build, bunting climb, opening night, talk). A save mid-Knox never goes backwards: finished work is kept,
	# and the new stages before it are skipped.
	var kq: Dictionary = s.quests.get(FINAL_CHAPTER, {})
	if not kq.is_empty() and int(kq.get("v", 0)) < 35:
		var old := int(kq.get("step", 0))
		kq.step = [0, 3, 3, 3, 5][clampi(old, 0, 4)]
		kq.n = 0.0
		for k in ["cargo", "world_route", "world_activity"]: kq.erase(k)
		kq.v = 35
	# b36 DISTRICT: the deliver / Commons build / bunting climb / opening-night concert steps became the Falls Park
	# Conference District build (steps 1-4; Bennett: Steve performs only in his own chapter). b35 step 0 (the ride)
	# stays; 1-3 start the district at its groundbreaking; a save at opening night (4) or at the last talk (5) goes on
	# to talk to Knox, and its district is built on the planners' pads (district.gd reads save.district_autobuild).
	if not kq.is_empty() and int(kq.get("v", 0)) < 36:
		var old36 := int(kq.get("step", 0))
		kq.step = [0, 1, 1, 1, 5, 5][clampi(old36, 0, 5)]
		kq.n = 0.0
		for k in ["cargo", "world_route", "world_activity"]: kq.erase(k)
		if old36 >= 4: s.district_autobuild = true
		kq.v = 36
	# b36 DISTRICT: a save that finished Knox before the district existed (2.14) gets it built, plus Knox's gentle "one
	# more thing to show you" tour (district.gd plays it once in free roam).
	if FINAL_CHAPTER in finished and not s.has("district") and not s.has("district_autobuild"):
		s.district_autobuild = true
		s.district_legacy = true
	# b93: Knox's finale is played as jobs (district/jobs/). Its six steps map one to one; an active save keeps its step
	# and every finished bit of the district (save.district is the source of truth).
	preload("res://district/jobs/rules.gd").migrate(s)
	_b39_cast_migrate(s)
	_b41_gift_names_migrate(s)
	# b87: these four-step walks replace litter chores without changing saved step indices or earned rewards.
	for id in ["q_world_cleanville", "q_world_springer_cleanup"]:
		if s.quests.get(id) is Dictionary: s.quests[id].erase("cleanup_count")
	var journal: Variant = s.get("minigames")
	if journal is Dictionary and journal.get("selected", "") == "mchan_cleanup": journal.selected = ""

# b39 CAST (Bennett: every mission uses the real people). The invented mission characters are gone from npcs.json; an
# old save keeps working: their missions now belong to real givers (same quest ids and step counts, so progress holds),
# friendship records with them are retired (not shown, never errors), and home keepsakes they gave stay but lose the
# invented name. Idempotent.
const RETIRED_NPCS := ["mira_sutton", "devon_pratt", "nell_calder", "kit_morales", "ellis_cho", "ravi_mercer", "june_bell", "coach_lena"]
func _b39_cast_migrate(s: Dictionary):
	var fr = s.get("friends")
	if fr is Dictionary:
		for id in RETIRED_NPCS:
			if fr.has(id):
				s.get_or_add("retired_friends", {})[id] = fr[id]
				fr.erase(id)
	var home = s.get("home")
	var gifts = home.get("gifts") if home is Dictionary else null
	if gifts is Dictionary:
		for gid in gifts:
			var info = gifts[gid]
			if info is Dictionary and str(info.get("npc", "")) in RETIRED_NPCS:
				info.erase("npc_name")
				info.npc = ""
				info.name = "Community keepsake"
				info.desc = "A keepsake from your Fall for Greenville volunteering."

# b41 GIFTS: b40 renamed the fictional the fictional first festival name to the real Fall for Greenville, but keepsakes already stored in
# a save (home.gifts[id] = {name, desc, ...}) keep the old text. Explicit old -> new table by gift id; any other stored
# name/desc that still names the old festival (e.g. the b39 retired-giver keepsake) gets the phrase swapped. Only
# touches home.gifts entries that mention it, so it is idempotent and leaves everything else alone.
const B41_OLD_PHRASE := "Community" + " Opening"  # split so the check_content guard stays quiet about this migration
const B41_GIFT_TEXT := {  # gift id -> field -> current text (friends.json); used when the stored field mentions the old phrase
	"friend_knox_white_special": {"name": "Conference District ribbon", "desc": "A piece of the ribbon Knox cut at the Falls Park Conference District, framed."},
	"friend_cameron_campbell_keepsake": {"name": "Fall for Greenville clipboard"},
	"friend_cameron_campbell_special": {"desc": "A Fall for Greenville street banner, signed by the volunteer crew."},
}
func _b41_gift_names_migrate(s: Dictionary):
	var home = s.get("home")
	var gifts = home.get("gifts") if home is Dictionary else null
	if not gifts is Dictionary: return
	for gid in gifts:
		var info = gifts[gid]
		if not info is Dictionary: continue
		for key in ["name", "desc"]:
			var t := str(info.get(key, ""))
			if not B41_OLD_PHRASE.to_lower() in t.to_lower(): continue
			var table: Dictionary = B41_GIFT_TEXT.get(str(gid), {})
			info[key] = table[key] if table.has(key) else t.replace(B41_OLD_PHRASE, "Fall for Greenville").replace(B41_OLD_PHRASE.to_lower(), "Fall for Greenville")

func commit(text: String):
	if multiplayer.is_server():
		main.set_save.rpc_id(multiplayer.get_unique_id(), st(), text)
	else:
		main.commit_guest(st(), text)

func xz(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)

func _inside(q: Vector2) -> bool:
	return FOCUS.contains(q)

# Place id (docs/CONTENT.md) -> ground point, or null for neighborhood:<x>.
func place(id: String):
	if id.begins_with("story:"):
		var p: Dictionary = story_places.get(DIFF.tier_key(main, id.trim_prefix("story:")), {})  # b39: farther on Medium / Hard
		if p.is_empty(): return null
		if p.has("landmark"):
			var world := main.get_node_or_null("World")
			if world and world.landmarks.has(p.landmark):
				var local: Array = p.get("local", [0, 0, 0])
				return world.landmarks[p.landmark].global_transform * Vector3(local[0], local[1], local[2])
		var at := Vector2(p.xz[0], p.xz[1])
		return main.ground(at, bool(p.get("underpass", false))) if _inside(at) else null
	if id.begins_with("wander:"):
		id = WANDER.get(id.trim_prefix("wander:"), "main_street")
	if main.lm.has(id):
		var at: Vector3 = main.lm[id]
		return at if _inside(xz(at)) else null
	for k in ["hammock_spots", "restaurants"]:
		if places[k].has(id):
			var q := Vector2(places[k][id][0], places[k][id][1])
			return main.ground(q) if _inside(q) else null
	var nid := norm(id.trim_prefix("park:"))
	for pk in places.get("parks", []):  # parks count as places (go_to steps, fast travel)
		if norm(pk.name) == nid or norm(pk.display) == nid:
			var q := Vector2(pk.c[0], pk.c[1])
			return main.ground(q) if _inside(q) else null
	if id.begins_with("neighborhood:"):  # a random point inside the neighborhood polygon
		var np = neighborhood(id.trim_prefix("neighborhood:"))
		if np != null:
			var q: Vector2 = _point_in(np)
			return main.ground(q) if _inside(q) else null
	return null

static func norm(s: String) -> String:
	var out := ""
	for ch in s.to_upper():
		if (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9"):
			out += ch
	return out

# neighborhood:<snake_name> -> profile polygon by profile key / aka / display name, else a plat by name
func neighborhood(name: String):
	var n := norm(name)
	var alias: String = {"EASTSIDE": "EASTSIDE", "FURMANAREA": "FURMAN", "NORTHERNCOUNTY": "TRAVELERSREST"}.get(n, n)
	for np in places.get("neighborhoods", []):
		var prof: Dictionary = data.profiles.get(np.key, {})
		if norm(np.key) == alias or norm(np.name) == alias or prof.get("aka", []).any(func(a): return norm(a) == alias):
			return np
	for pl in places.get("plats", []):
		if norm(pl.name) == alias:
			return {"name": pl.name, "rings": [], "c": pl.c}
	return null

func _point_in(np: Dictionary) -> Vector2:
	if np.rings.is_empty():
		return Vector2(np.c[0], np.c[1])
	var ring := PackedVector2Array(np.rings[0].map(func(q): return Vector2(q[0], q[1])))
	var r := Rect2(ring[0], Vector2.ZERO)
	for q in ring:
		r = r.expand(q)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(np.name) + int(main.hour)
	for i in 30:
		var q := r.position + Vector2(rng.randf(), rng.randf()) * r.size
		if Geometry2D.is_point_in_polygon(q, ring) and _inside(q):
			return q
	var centre := Vector2(np.c[0], np.c[1])
	return centre if _inside(centre) else Vector2.INF

# --- NPCs ----------------------------------------------------------------------------------

func slot(n: Dictionary) -> String:
	var evening: String = first_hour.slot(n.id) if first_hour else ""
	if evening != "": return evening
	for s in n.schedule:
		if main.hour >= s.start_hour and main.hour < s.end_hour:
			return s.place
	return n.home

# From ten in the evening until six nobody stands in the street in front of their own house. Who is out that late has a
# reason, and hours for it in npcs.json.
func at_home(n: Dictionary) -> bool:
	return (main.hour >= 22.0 or main.hour < 6.0) and not n.get("story", false) \
		and not n.schedule.any(func(s): return main.hour >= s.start_hour and main.hour < s.end_hour)

var story_standing := {}
func story_meeting(id: String) -> Vector3:
	if story_standing.has(id): return story_standing[id]
	var n := npc(id)
	var at = place(n.home)
	if at == null: return Vector3.INF
	if story_places.get(str(n.home).trim_prefix("story:"), {}).get("underpass", false):
		story_standing[id] = at
		return at
	var spot: Vector2 = main._travel_open_xz(xz(at))
	if not spot.is_finite(): return Vector3.INF
	var point: Vector3 = main.ground(spot)
	if point.is_finite(): story_standing[id] = point
	return point

var _npc_settle := false
# Spawned standing residents stood on main.ground, which is the falls pool's surface under the Liberty Bridge deck (five of
# them in the water in the title vista): once the colliders are queryable, each goes to its _walk_y footing.
func _settle_npcs():
	for id in npcs:
		var node: Node3D = npcs[id]
		if node.get_meta("sit", false) or node.has_meta("anchor_ok"):
			continue
		node.set_meta("anchor_ok", true)
		if node.has_meta("view"):  # on a hand-picked spot, which may be a deck over the water: only its height is looked up
			var foot := _footing(node.position)
			if foot.is_finite(): node.position = foot
			continue
		var q := _walk_y(xz(node.position))
		if not q.is_finite():
			continue  # retain the finite spawn point when this ground query is unavailable
		for k in 24:  # in the water: the nearest dry footing round it (rings of 2-12 m)
			if _dry(q):
				break
			q = _walk_y(xz(node.position) + Vector2.from_angle(k * 2.4) * (2.0 + k * 0.45))
			if not q.is_finite():
				break
		if not q.is_finite():
			continue
		node.position = q
		node.set_meta("anchor", q)
		node.set_meta("goal", q)
		node.set_meta("gxz", xz(q))
		node.set_meta("gy", q.y)

# b39 PERF (owned by PERF this round): the hourly respawn froze the game for 170-255 ms (every resident's glb body rebuilt,
# then a water / dry-ground search per resident). Now:
#  - a resident keeps its body (+ LOD1) across respawns while its look (_look_sig: model, outfit, colours, face, hair) is
#    the same; a changed look builds a new one;
#  - the dry-ground answers are cached per 2 m cell (static world data; cleared when the world's district state changes);
#  - the hourly respawn (spread = true) makes the new set over frames (SPAWN_STEP_US a frame) while the old residents stay,
#    then swaps them in one frame. Every other caller (story chapters, checks) still gets the whole set at once.
const SPAWN_STEP_US := 2000
var _spawn_gen := 0
func spawn_npcs(spread := false):
	_spawn_gen += 1
	if spread and is_inside_tree():
		_spawn_spread(_spawn_gen)
		return
	var st := _npc_begin()
	_npc_build_step(st, -1, false)
	_npc_swap(st)

func _npc_begin() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(main.hour * 10)
	return {"rng": rng, "taken": {}, "i": 0, "new": {}, "bodies": {}}

# Makes the next residents' nodes (off the tree, no body yet) until until_us (-1: all). prebuild: also the bodies of
# residents whose look has no current body (spread mode, so the swap itself stays cheap). true when every row is done.
func _npc_build_step(st: Dictionary, until_us: int, prebuild: bool) -> bool:
	var rows: Array = data.npcs.npcs
	while st.i < rows.size():
		var n: Dictionary = rows[st.i]
		st.i += 1
		if not npc_available(n) or at_home(n): continue
		if n.id.begins_with("cab_") or n.id == "trolley_driver":
			continue  # crowd/ drives these
		var node = _npc_node(n, st.rng, st.taken)
		if node == null:
			continue
		st.new[n.id] = node
		if prebuild and not _body_reusable(n.id, node.get_meta("look")):
			st.bodies[n.id] = _npc_parts(npc_body(n))
		if until_us >= 0 and Time.get_ticks_usec() >= until_us:
			break
	return st.i >= rows.size()

func _spawn_npcs_async():
	_spawn_gen += 1
	var gen := _spawn_gen
	var st := _npc_begin()
	while not _npc_build_step(st, Time.get_ticks_usec() + 8000, true):
		await get_tree().process_frame
		if gen != _spawn_gen or not is_inside_tree():
			for id in st.new: st.new[id].free()
			for id in st.bodies:
				for part in st.bodies[id]: part.free()
			return
	_npc_swap(st)

func _spawn_spread(gen: int):
	var st := _npc_begin()
	# Physics frames still fire at time_scale 0. Keep the current residents in
	# the photo, even if the hour changed just before the camera opened.
	while photo_cam != null or not _npc_build_step(st, Time.get_ticks_usec() + SPAWN_STEP_US, true):
		await get_tree().physics_frame
		if gen != _spawn_gen or not is_inside_tree():  # a newer respawn (or the content going away) wins
			for id in st.new: st.new[id].free()
			for id in st.bodies:
				for part in st.bodies[id]: part.free()
			return
	_npc_swap(st)

func _npc_parts(body: Node) -> Array:
	return [body] + ([body.get_meta("lod1")] if body.has_meta("lod1") else [])

func _look_sig(n: Dictionary) -> String:
	var keys := ["body_type", "sex", "age_band", "outfit_style", "outfit", "outfit_colour", "skin_colour", "hair_colour", "hair", "face", "body_scale", "badge"]
	return npc_glb(n) + "|" + JSON.stringify(keys.map(func(k): return n.get(k)))

func _body_reusable(id: String, look: String) -> bool:
	var old: Node3D = npcs.get(id)
	return is_instance_valid(old) and old.get_child_count() > 0 and old.get_meta("look", "") == look

# The new set replaces the old in one frame: kept bodies move across, new looks get theirs.
func _npc_swap(st: Dictionary):
	_npc_settle = true
	var reuse := {}
	for k in npcs:
		var old: Node3D = npcs[k]
		if not is_instance_valid(old):
			continue
		if st.new.has(k) and not st.bodies.has(k) and _body_reusable(k, st.new[k].get_meta("look")):
			var b: Node = old.get_child(0)
			var parts := [b]
			if b.has_meta("lod1") and is_instance_valid(b.get_meta("lod1")) and b.get_meta("lod1").get_parent() == old:
				parts.append(b.get_meta("lod1"))
			for part in parts:
				old.remove_child(part)
			reuse[k] = parts
		old.queue_free()
	npcs.clear()
	for id in st.new:
		var node: Node3D = st.new[id]
		var parts: Array = reuse.get(id, st.bodies.get(id, []))
		st.bodies.erase(id)
		if parts.is_empty():
			parts = _npc_parts(npc_body(data_npc(id)))
		for i in parts.size():
			node.add_child(parts[i])
			node.move_child(parts[i], i)  # body first, LOD1 second, as before (the name tag and a stool follow)
			var ap: AnimationPlayer = parts[i].get_meta("anim") if parts[i].has_meta("anim") else null
			if ap and ap.has_animation("idle"):  # as npc_body leaves it
				ap.active = true
				ap.play("idle")
		if main.cutscenes and main.cutscenes.resident_hidden(id): node.visible = false
		add_child(node)
		npcs[id] = node
	for id in st.bodies:
		for part in st.bodies[id]: part.free()

func data_npc(id: String) -> Dictionary:
	for n in data.npcs.npcs:
		if n.id == id: return n
	return {}

# A free spot for this resident where the schedule has them now: one meant for them, else one meant for nobody, else any.
# {at, yaw}, or {} where the place has no list (or it is full).
func _stand(n: Dictionary, taken: Dictionary) -> Dictionary:
	var id := slot(n)
	if id.begins_with("wander:"): id = WANDER.get(id.trim_prefix("wander:"), "main_street")
	var list: Array = stands.get(id, [])
	var first := absi(str(n.id).hash()) + (int(main.env.day) if main.env else 0)
	var best := 0
	var out := {}
	for k in list.size():
		var s: Dictionary = list[(first + k) % list.size()]
		var at := Vector3(s.at[0], s.at[1], s.at[2])
		var liking := 2 if not s.has("for") else (3 if n.id in s["for"] else 1)
		if liking > best and not taken.has(at):
			best = liking
			out = {"at": at, "yaw": atan2(at.x - float(s.look[0]), at.z - float(s.look[1]))}  # models face -Z
	if best > 0: taken[out.at] = true
	return out

# What carries someone at about this height: the bridge's deck, not the river under it. INF where nothing does.
func _footing(at: Vector3) -> Vector3:
	var rider: Node = main.me()
	var h: Dictionary = preload("res://world/ground_ray.gd").intersect(main.get_world_3d().direct_space_state,
		PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.6, at + Vector3.DOWN * 2.4, 0xFFFFFFFF, [rider.get_rid()] if rider is CollisionObject3D else []))
	return h.position if h else Vector3.INF

# One resident's node for this hour (off the tree, without its body), or null when it is not out on the map.
func _npc_node(n: Dictionary, rng: RandomNumberGenerator, taken: Dictionary):
	var at = place(slot(n))
	if at == null:
		return null  # at home in a neighborhood: off the map
	var node := Node3D.new()
	node.name = "npc_" + n.id
	node.set_meta("look", _look_sig(n))  # b39: the body (and LOD1) joins in _npc_swap, as children 0 / 1
	var l := Label3D.new()
	l.name = "NameTag"
	l.text = npc_tag_text(n)  # b33: "! New mission" / "✓ Mission complete" under a giver's name
	l.position.y = 2.2
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	node.add_child(_tag(l, 14.0))
	var spawn_xz := xz(at) + (Vector2(3, 0) if n.get("story", false) else Vector2(rng.randf_range(-6, 6), rng.randf_range(-6, 6)))
	var stand := {} if n.get("story", false) else _stand(n, taken)
	var ground: Vector3 = story_meeting(n.id) if n.get("story", false) else stand.get("at", main.ground(spawn_xz))
	if n.get("story", false) and not ground.is_finite():
		node.free()
		return null
	if not ground.is_finite():
		var terrain_y: float = main.get_node("World").terrain.height(spawn_xz.x, spawn_xz.y)
		_ground_diagnostic("spawn", spawn_xz, ground, terrain_y)
		if is_nan(terrain_y) or is_inf(terrain_y):
			node.free()
			return null
		ground = Vector3(spawn_xz.x, terrain_y, spawn_xz.y)
	# b36: a resident scheduled at a place whose centre is in the river (Rosa at Falls Park stood in the Reedy with the
	# rider beside her): snap to the World's dry spawn (safe_spawn) before the settle pass, which only looks 12 m out
	if not n.get("story", false) and stand.is_empty() and (not _clear_of_walls(spawn_xz) or not _dry_cell(spawn_xz, ground)):
		var dg := _dry_spot_cached(spawn_xz)
		if dg.is_finite():
			ground = dg
		elif _inside_building(spawn_xz):
			node.free()
			return null
	node.position = ground
	if stand:
		node.rotation.y = stand.yaw
		node.set_meta("view", stand.yaw)
	if n.get("story", false):  # b40 EVENTS: a story place may say which way its giver faces (Mary: toward S Main)
		var sp_row: Dictionary = story_places.get(str(n.get("home", "")).trim_prefix("story:"), {})
		var sp_face: Array = sp_row.get("face_xz", [])
		if sp_face.size() == 2:
			node.rotation.y = atan2(node.position.x-float(sp_face[0]),node.position.z-float(sp_face[1]))
			# Waving turns the actor as riders pass. Keep their authored stand
			# for the greeting, so a late turn cannot put us behind the counter.
			node.set_meta("greeting_axis",-node.basis.z)
	if n.id == "mary_mcgowan":
		node.add_child(preload("res://content/mary_bridge_lights.gd").new())
	node.set_meta("story", n.get("story", false))
	if n.get("story", false): node.set_meta("anchor_ok", true)
	node.set_meta("anchor", node.position)
	node.set_meta("goal", node.position)
	node.set_meta("sit", not n.get("story", false) and stand.is_empty() and places.restaurants.has(slot(n)))  # at a restaurant: seated on a stool
	if node.get_meta("sit") and slot(n) == PATIO.ID and patio:
		var place_to_sit := patio.seat_guest(taken)
		if not place_to_sit.is_empty():
			node.position = place_to_sit[0] + Vector3.DOWN * .58
			node.rotation.y = place_to_sit[1]
			node.set_meta("bench", true)
			node.set_meta("anchor", node.position)
			node.set_meta("goal", node.position)
	if not n.get("story", false) and not node.get_meta("sit") and rng.randf() < 0.35 and stand.is_empty():  # some residents take a nearby bench / picnic seat
		for seat in main.get_node("World").seats:
			if seat[0].distance_to(node.position) < 12.0 and _inside(xz(seat[0])) and not taken.has(seat[0]):
				taken[seat[0]] = true
				node.position = seat[0] + Vector3.DOWN * 0.58
				node.rotation.y = seat[1]
				node.set_meta("sit", true)
				node.set_meta("bench", true)
				break
	if not _inside(xz(node.position)):
		node.free()
		return null
	if node.get_meta("sit") and not node.get_meta("bench", false):
		var stool := MeshInstance3D.new()
		stool.mesh = preload("res://world/market/stool.res")
		stool.position = Vector3(0,0,.05)
		stool.visibility_range_end = 48.
		node.add_child(stool)
	return node

# b39: _dry / _dry_spot answers per 2 m cell (they probe static world data: water, the falls gorge, footprints).
var _dry_cache := {}
var _dry_cache_key := ""
func _dry_cache_check():
	var w: Node = main.get_node_or_null("World")
	var key := str(w.get("_district_rings").keys()) if w and w.get("_district_rings") is Dictionary else ""
	if key != _dry_cache_key:
		_dry_cache_key = key
		_dry_cache.clear()

func _dry_cell(at: Vector2, ground: Vector3) -> bool:
	_dry_cache_check()
	var k := Vector3i(floori(at.x / 2.0), floori(at.y / 2.0), 0)
	if not _dry_cache.has(k):
		_dry_cache[k] = _dry(ground)
	return _dry_cache[k]

func _dry_spot_cached(at: Vector2) -> Vector3:
	_dry_cache_check()
	var k := Vector3i(floori(at.x / 2.0), floori(at.y / 2.0), 1)
	if not _dry_cache.has(k):
		_dry_cache[k] = _dry_spot(at)
	return _dry_cache[k]

# Codex NPC glbs. v2b (re-delivery): <body_type>_<sex>.glb, child.glb (age_band child), elder.glb (senior),
# each with one `body` plus face_*/hair_*/outfit_* meshes (exactly one of each shown; npc field or seeded
# from the id) and COLOR_0 RGB masks (R outfit, G skin, B hair). v2a (current): <body_type>.glb, body
# only, R outfit mask. Fallback: a tinted capsule.
const SKIN = [Color("#F3D5BD"), Color("#E3B690"), Color("#C99064"), Color("#A06C46"), Color("#7A4A2C"), Color("#4F2F1D")]
const HAIR = [Color("#2A1D15"), Color("#4B3223"), Color("#7C5A3A"), Color("#B8925E"), Color("#B9B6B0")]
const NPC_CLIPS = ["idle", "walk", "talk", "sit", "wave"]
const WALK_V = {"child": 1.0, "senior": 0.85}  # m/s to match child.glb / elder.glb gait; adults 1.2

const KIT = preload("res://content/char_kit.gd")  # b40 CHAR: the stylised low-poly kit (behind KIT.on)

static func npc_glb(n: Dictionary) -> String:
	var ab: String = n.get("age_band", "adult")
	var nm: String = "child" if ab == "child" else ("elder" if ab == "senior" else "%s_%s" % [n.body_type, n.get("sex", "female")])
	if KIT.on and KIT.npc_path(nm) != "":
		return KIT.npc_path(nm)
	var full: String = NPC_MESH % nm
	# the Android pack drops some libraries' LOD0 (export_presets.cfg, docs/CHECKPOINT-pack.md): their LOD1 draws near too
	for p in [full, full.get_basename() + "_lod1.glb", NPC_MESH % n.body_type]:
		if ResourceLoader.exists(p):
			return p
	return ""

# Short scenes own one actor. Only streaming clients parent a second rig at distance.
static func single_body(n: Dictionary) -> Node3D:
	return npc_body(n, false)

static func npc_body(n: Dictionary, paired_lod := true) -> Node3D:
	var path := npc_glb(n)
	if KIT.is_kit(path):  # b40 CHAR kit: likeness look, merged parts, personality idle
		n = KIT.look(n)
		path = npc_glb(n)
	var col := Color(n.outfit_colour) if n.has("outfit_colour") else Color.from_hsv(float(hash(n.get("outfit", n.id)) % 1000) / 1000.0, 0.55, 0.85)
	if path == "":
		var m := MeshInstance3D.new()
		m.mesh = CapsuleMesh.new()
		m.position.y = 0.9
		m.material_override = StandardMaterial3D.new()
		m.material_override.albedo_color = col
		return m
	var lod1 := "" if not paired_lod or path.ends_with("_lod1.glb") else path.get_basename() + "_lod1.glb"  # Codex ~8k-tri version, drawn beyond 40 m
	if KIT.is_kit(path):
		var k := KIT.dress(path, n, col, [0.0, 40.0 if lod1 != "" and ResourceLoader.exists(lod1) else 120.0], SKIN, HAIR)
		if lod1 != "" and ResourceLoader.exists(lod1):
			k.set_meta("lod1", KIT.dress(lod1, n, col, [40.0, 120.0], SKIN, HAIR))
		return k
	var g := _dress(path, n, col, [0.0, 40.0 if lod1 != "" and ResourceLoader.exists(lod1) else 120.0])
	if lod1 != "" and ResourceLoader.exists(lod1):
		g.set_meta("lod1", _dress(lod1, n, col, [40.0, 120.0]))  # spawn_npcs parents it beside g
	return g

# One NPC glb: pick parts (same seed -> same choices for LOD0 and LOD1), tint, visibility range, idle.
static func _dress(path: String, n: Dictionary, col: Color, vis: Array) -> Node3D:
	var g: Node3D = load(path).instantiate()
	var shape: Array = n.get("body_scale", [1.0, 1.0, 1.0])
	g.scale = Vector3(shape[0], shape[1], shape[2])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(n.id)
	var rgb := false
	for part in ["face", "hair", "outfit"]:
		var opts := g.find_children(part + "_*", "MeshInstance3D", true, false)
		if opts.is_empty():
			continue
		rgb = true
		var want: String = part + "_" + str(n.get("outfit_style" if part == "outfit" else part, ""))
		var pick: Node = opts.filter(func(o): return o.name == want).front() if opts.any(func(o): return o.name == want) else opts[rng.randi() % opts.size()]
		for o in opts:
			o.visible = o == pick
	var side = JSON.parse_string(FileAccess.get_file_as_string(path.get_basename() + ".json")) if FileAccess.file_exists(path.get_basename() + ".json") else {}
	var skins: Array = side.get("skin_palette_srgb", []).map(func(h): return Color(h)) if side is Dictionary else []
	var hairs: Array = side.get("hair_palette_srgb", []).map(func(h): return Color(h)) if side is Dictionary else []
	if skins.is_empty(): skins = SKIN
	if hairs.is_empty(): hairs = HAIR
	var skin: Color = skins[rng.randi() % skins.size()]
	var hair: Color = hairs[-1] if n.get("age_band") == "senior" and rng.randf() < 0.7 else hairs[rng.randi() % maxi(1, hairs.size() - 1)]
	skin = Color(n.skin_colour) if n.has("skin_colour") else skin
	hair = Color(n.hair_colour) if n.has("hair_colour") else hair
	for mi: MeshInstance3D in g.find_children("*", "MeshInstance3D", true, false):
		var src := mi.get_active_material(0) as BaseMaterial3D
		var mat := ShaderMaterial.new()
		mat.shader = NPC_SHADER
		if src:
			mat.set_shader_parameter("albedo_tex", src.albedo_texture)
			mat.set_shader_parameter("normal_tex", src.normal_texture)
			mat.set_shader_parameter("orm_tex", src.roughness_texture)
		mat.set_shader_parameter("suit_recolour", mi.name == "outfit_business" and n.has("outfit_colour"))
		mat.set_shader_parameter("outfit_tint", col)
		mat.set_shader_parameter("skin_tint", skin if rgb else Color.WHITE)
		mat.set_shader_parameter("hair_tint", hair if rgb else Color.WHITE)
		mat.set_shader_parameter("hair_lift", clampf((hair.get_luminance() - 0.55) / 0.35, 0.0, 0.7) if rgb else 0.0)  # b39 CAST: no dark brows / fringe band under white hair
		mi.material_override = mat
		mi.visibility_range_begin = vis[0]
		mi.visibility_range_end = vis[1]  # ~36k visible tris each at LOD0: only nearby residents draw
	var ap: AnimationPlayer = g.find_children("*", "AnimationPlayer", true, false).front() if g.find_children("*", "AnimationPlayer", true, false) else null
	if ap:
		preload("res://content/social_animation.gd").fix_wave(ap)
		for c in ap.get_animation_list():
			ap.get_animation(c).loop_mode = Animation.LOOP_LINEAR
		ap.play("idle")
	if n.get("badge", "") != "":
		var badge := Label3D.new()
		badge.text = n.badge
		badge.font_size = 48
		badge.pixel_size = .0018
		badge.position = Vector3(0,1.22,-.24)
		badge.rotation.y = PI
		badge.outline_size = 8
		badge.modulate = Color.WHITE
		badge.visibility_range_begin = vis[0]
		badge.visibility_range_end = vis[1]
		g.add_child(badge)
	g.set_meta("anim", ap)
	return g

# World-content round (the M1's Mobile High frame was CPU bound on animation: residents all over the city and 16 buses
# posed every frame, drawn only within ~60 m): every 0.5 s a resident's AnimationPlayer runs only within ANIM_R of the
# camera, a bus's wheels / doors likewise; out of range they hold their pose (invisible at that distance anyway).
const ANIM_R := 90.0
var _anim_t := 0.0
func _anim_cull(dt: float):
	_anim_t -= dt
	if _anim_t > 0.0:
		return
	_anim_t = 0.5
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var at := cam.global_position
	for id in npcs:
		var node: Node3D = npcs[id]
		var on := node.global_position.distance_squared_to(at) < ANIM_R * ANIM_R
		for ch in node.get_children():
			var ap: AnimationPlayer = ch.get_meta("anim") if ch.has_meta("anim") else null
			if ap and ap.active != on:
				ap.active = on
	for b in buses:
		b.near = is_instance_valid(b.node) and b.node.global_position.distance_squared_to(at) < 150.0 * 150.0

func _clip(node: Node3D, c: String):
	for ch in node.get_children():
		var ap: AnimationPlayer = ch.get_meta("anim") if ch.has_meta("anim") else null  # get_meta(k, null) errors when missing
		if ap and ap.has_animation(c) and ap.current_animation != c:
			ap.play(c, 0.3)

func npc(id: String) -> Dictionary:
	if _npc_by_id.has(id):
		return _npc_by_id[id]
	for n in data.get("npcs", {}).get("npcs", []):
		if n.id == id:
			_npc_by_id[id] = n
			return n
	return {}

# Clips by state: talk in dialogue, sit at restaurants, turn and wave once at a player within 6 m (hellos.gd), walk while
# wandering (15 m around the anchor), idle for a few seconds at each goal.
# The drawn surface under a walker / bus, re-sampled once it has moved 0.6 m (world-content round: main.ground reads the
# ribbon lift and the decks now; per frame for 16 buses and every walking resident it was ~2 ms of the M1's frame).
func _ground_cached(node: Node3D, at: Vector2, walker := false, route := Vector2.ZERO) -> Vector3:
	var last: Vector2 = node.get_meta("gxz", Vector2.INF)
	if last.distance_squared_to(at) > 0.36:
		node.set_meta("gxz", at)
		node.set_meta("gy", _walk_y(at).y if walker else _bus_road_y(at,route))
	return Vector3(at.x, float(node.get_meta("gy")), at.y)

# The trail and garden continue under Academy. The two Greenlink routes
# follow its decks while routes across Church Street pass underneath.
# Require alignment and a second point along the route. On Townes a whole
# bus fits across the width of Academy while travelling below it.
func _bus_road_y(at: Vector2, route: Vector2) -> float:
	var city := main.get_node_or_null("World") if main else null
	if city and city.has_method("bridge_road_y") and route.length_squared()>.01:
		var heading := route.normalized()
		var deck: float = city.bridge_road_y(at, true, heading)
		if is_finite(deck):
			# Measure from the centre to the bumper. On North Church the
			# entire span is shorter than twice the length of a bus.
			var ahead := heading * BUS_HALF.y
			if is_finite(city.bridge_road_y(at+ahead, true, heading)) or is_finite(city.bridge_road_y(at-ahead, true, heading)):
				return deck
	return main.ground(at).y

# A schedule points at a venue, often the middle of a library or shop.
# Its roof is solid as well as dry. Use the same footprints as fast travel.
func _inside_building(at: Vector2) -> bool:
	var city := main.get_node_or_null("World")
	return city != null and city.has_method("_poly_at") and not city._poly_at(at).is_empty()

# A place to stop needs half a meter more, or a sleeve comes out of the wall.
func _clear_of_walls(at: Vector2) -> bool:
	for step_ in [Vector2.ZERO, Vector2(0.5, 0), Vector2(-0.5, 0), Vector2(0, 0.5), Vector2(0, -0.5)]:
		if _inside_building(at + step_): return false
	return true

# A resident's footing: main.ground, or a walkable collider above it within 12 m (the Liberty Bridge deck: residents
# anchored there stood in the falls pool once main.ground followed the falls surface).
func _walk_y(at: Vector2) -> Vector3:
	var g: Vector3 = main.ground(at)
	if not g.is_finite():
		var terrain_y: float = main.get_node("World").terrain.height(at.x, at.y)
		_ground_diagnostic("walk", at, g, terrain_y)
		if is_nan(terrain_y) or is_inf(terrain_y):
			return g  # defer this resident; a ray with a nonfinite endpoint is invalid
		g = Vector3(at.x, terrain_y, at.y)
	var ray_from := g + Vector3.UP * 12.0
	var ray_to := g + Vector3.UP * 0.3
	if not ray_from.is_finite() or not ray_to.is_finite() or ray_from.distance_squared_to(ray_to) < 0.000001:
		var fallback_y: float = main.get_node("World").terrain.height(at.x, at.y)
		_ground_diagnostic("degenerate_ray", at, g, fallback_y)
		if is_finite(fallback_y):
			g = Vector3(at.x, fallback_y, at.y)
			ray_from = g + Vector3.UP * 12.0
			ray_to = g + Vector3.UP * 0.3
		if not ray_from.is_finite() or not ray_to.is_finite() or ray_from.distance_squared_to(ray_to) < 0.000001:
			return g
	# Terrain3D keeps physics shapes around its proxy camera. Distant residents have
	# only analytical ground available until a rider brings collision into range.
	var terrain_camera: Camera3D = main.get_node("World").terrain.cam
	if terrain_camera and Vector2(terrain_camera.global_position.x,
			terrain_camera.global_position.z).distance_squared_to(at) > 200.0 * 200.0:
		return g
	var ss: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state if main.is_inside_tree() else null
	if ss:
		var h: Dictionary = preload("res://world/ground_ray.gd").intersect(ss,
			PhysicsRayQueryParameters3D.create(ray_from, ray_to))
		if h and h.normal.y > 0.6 and not h.collider.is_class("Terrain3D"):  # Terrain3D's collider spans the falls hole
			return h.position
	return g

# The nearest dry, building-free ground to xz (World.safe_spawn first, then rings out to 40 m with _dry's stricter
# 0.2 m wading limit; safe_spawn only avoids swimming depth). INF if none.
func _dry_spot(at: Vector2) -> Vector3:
	var w: Node = main.get_node_or_null("World")
	var start := at
	if w and w.has_method("safe_spawn"):
		var dq: Vector2 = w.safe_spawn(at)
		if dq.is_finite(): start = dq
	var g: Vector3 = main.ground(start)
	if g.is_finite() and _clear_of_walls(start) and _dry(g): return g
	for r in range(2, 41, 2):
		for d in 16:
			var q := start + Vector2.from_angle(d * TAU / 16.0 + r * 0.3) * float(r)
			if not _clear_of_walls(q): continue
			var gq: Vector3 = main.ground(q)
			if gq.is_finite() and _dry(gq): return gq
	return Vector3.INF

# Not standing in the Reedy, the falls pool or a lake (a deck over them is fine).
func _dry(q: Vector3) -> bool:
	var ix := get_node_or_null("/root/Interact")
	if ix == null or ix.get("swim") == null:
		return true
	var wa: Dictionary = ix.swim.still_water_at(xz(q)) if ix.swim.has_method("still_water_at") else ix.swim.water_at(xz(q))  # b39 fixup: the cascade / reach above the falls too
	return wa.depth < 0.2 or q.y > float(wa.surface) + 0.5

func _wander(dt: float):
	_wander_tick += 1
	var me_pos: Vector3 = main.me().global_position if main.me() else Vector3.INF
	var idx := 0
	for id in npcs:
		idx += 1
		var node: Node3D = npcs[id]
		var d2 := node.position.distance_squared_to(me_pos)
		var turn := (_wander_tick + idx) % 12 == 0
		if d2 > 14400.0 and not turn: continue  # > 120 m away: about five steps a second, at the same walking speed
		if node.has_meta("on_river_ride"): continue
		if main.cutscenes:
			if main.cutscenes.resident_hidden(id):
				node.visible = false
				continue
			if main.cutscenes.active() and main.cutscenes.actors.get(id) == node: continue
		if node.get_meta("talking", false):
			_clip(node, "sit" if node.get_meta("sit", false) else str(node.get_meta("speak_clip", "talk")))  # ui/conversation.gd
			continue
		if node.get_meta("sit", false):
			_clip(node, "sit")
			continue
		var eff_dt := dt
		if d2 > 14400.0:
			eff_dt = dt * 12.0
		elif (d2 < 36.0 or node.has_meta("hailing")) and friends and friends.hellos.attend(node, me_pos, dt):
			continue  # one wave, and a hello from one person at a time
		if node.get_meta("story", false):
			_clip(node, "idle")
			continue
		if node.has_meta("view"):  # a hand-picked spot: they stay, and turn back to the view once the rider has passed
			node.rotation.y = rotate_toward(node.rotation.y, node.get_meta("view"), 2.0 * eff_dt)
			_clip(node, "idle")
			continue
		var wait: float = node.get_meta("wait", 0.0)
		if wait > 0.0:
			node.set_meta("wait", wait - eff_dt)
			_clip(node, "idle")
			continue
		var goal: Vector3 = node.get_meta("goal")
		if xz(node.position).distance_squared_to(xz(goal)) < 0.25:
			if not node.has_meta("anchor_ok"):  # the spawn ran before the colliders were queryable: settle the anchor now
				node.set_meta("anchor_ok", true)
				node.set_meta("anchor", _walk_y(xz(node.get_meta("anchor"))))
			var a: Vector3 = node.get_meta("anchor")
			node.set_meta("wait", randf_range(2.0, 6.0))
			for k in 4:  # a goal on the anchor's level (on a bridge deck: not over its rail into the water below)
				var q := _walk_y(xz(a) + Vector2.from_angle(randf() * TAU) * randf() * 15.0)
				if q.is_finite() and absf(q.y - a.y) < 1.5 and _clear_of_walls(xz(q)) and _dry(q):
					node.set_meta("goal", q)
					break
		else:
			var d: Vector2 = xz(goal - node.position).normalized() * WALK_V.get(npc(id).get("age_band", "adult"), 1.2) * eff_dt
			# Two valid goals on different sidewalks can still cross a building.
			# Check the footprint before moving. The height cache can span
			# 60 cm and would let a walker stop on the far side of a wall.
			var to := xz(node.position) + d.limit_length(xz(goal-node.position).length())
			if _inside_building(to):
				node.set_meta("goal",node.position)
				continue
			var next_step := _ground_cached(node,to,true)
			if not next_step.is_finite() or absf(next_step.y-node.position.y)>1.45:
				node.set_meta("gxz",xz(node.position))
				node.set_meta("gy",node.position.y)
				node.set_meta("goal",node.position)
				continue
			node.position = next_step
			node.rotation.y = atan2(-d.x, -d.y)
			_clip(node, "walk")

# --- dialogue ------------------------------------------------------------------------------

# b39 CAST: chat = true skips the Accept greeting and opens the giver's own conversation (photo requests, gifts, catch-up).
# The invitation leg completes by visiting markers. Keep conversations from
# stealing the action prompt or stopping riders at every friend.
func gathering_crew(id: String) -> bool:
	if id not in ["main_st_mike", "steve_eager", "shannon_lavrine", "mary_mcgowan", "tima_belge", "ty_houck", "calin_owens"]: return false  # b95: the rally visits them where they stand (no chats meanwhile)
	var quest: Dictionary = st().get("quests", {}).get("q_knox_district", {})
	return not quest.is_empty() and int(quest.get("step", -1)) == 0

# b74 (Bennett): a conversation puts the rider on their feet at a fixed spot in front of the speaker, so the
# two-shot frames both of them and a bicycle never sits in mid-dialogue. The stand is CONVERSATION_STAND_M along
# the speaker's facing; when that is inside a building the rider stands on the speaker -> rider line instead.
const CONVERSATION_STAND_M := 2.4

func conversation_spot(n: Node3D, p: Node3D) -> Vector3:
	var at := n.global_position
	var front: Vector3 = n.get_meta("greeting_axis",-n.global_basis.z)
	front.y = 0.0
	front = front.normalized() if front.length() > 0.01 else Vector3.FORWARD
	var here := p.global_position - at
	here.y = 0.0
	here = here.normalized() if here.length() > 0.01 else -front
	if n.has_meta("view"):  # often at a railing: meet on the rider's side of it, on the level they both stand on
		var meet := _footing(at + here * CONVERSATION_STAND_M)
		return meet if absf(meet.y - at.y) < 0.7 else p.global_position
	var spot := at + front * CONVERSATION_STAND_M
	var world := main.get_node_or_null("World")
	if world:
		var q := Vector2(spot.x, spot.z)
		if not main.FOCUS.contains(q) or not world._poly_at(q).is_empty():
			spot = at + here * CONVERSATION_STAND_M
	# Mary meets riders on the riverwalk below South Main. Resolve the nearest
	# walkable surface from the speaker's height, just as we do for the rider.
	return main.ground(Vector2(spot.x, spot.z), false, true, at.y)

# Moves the rider to the stand, faces them at the speaker and puts them on foot (never a bicycle mid-dialogue).
# Returns the mode the conversation should restore. A rider who was not actually at the speaker (a scripted call)
# is only grounded, so nothing is teleported.
func stand_for_conversation(id: String) -> String:
	var p: Node3D = main.me()
	if p == null: return ""
	var prev := str(p.mode)
	var n: Node3D = npcs.get(id)
	if not is_instance_valid(n) or n.global_position.distance_to(p.global_position) > TALK_R + 1.5:
		p.ground_for_conversation()
		return prev
	var spot := conversation_spot(n, p)
	if spot.is_finite():
		var was := p.global_position
		p.global_position = spot
		if p.get("cam") and p.cam:
			p.cam.global_position += spot - was
			p._cam_fresh = true
		# Forward is local -Z, just as it is for walking and pedaling.
		p.rotation.y = atan2(spot.x - n.global_position.x, spot.z - n.global_position.z)
	p.mode = "walk"
	p.hold_clip = ""
	p.ground_for_conversation()
	if n.has_meta("view") and spot.is_finite(): p.global_position = spot  # that ground is the river's when they meet on the bridge
	return prev

func open_talk(id: String, chat := false):
	if preload("res://ui/input_guard.gd").competition_active(main): return
	if gathering_crew(id): return
	var cs = main.get("cutscenes")  # b34: a story mission's scene plays before the giver offers it (once)
	if cs and cs.pre_for(id) != "":
		var pre: String = cs.pre_for(id)
		var qid := pre.trim_prefix("pre:")
		cs.play(pre, func():
			if not is_instance_valid(self) or not npcs.has(id): return
			# b37: the scene is the offer, so the mission starts straight from it (no accept dialogue)
			if data.quests.has(qid) and quest_available(data.quests[qid]):
				if friends and friends.on_talk(id): commit("")
				start_quest(qid)
			else:
				open_talk(id))
		return
	# b37: to accept or complete a mission, skip the dialogue tree (a mission with a scene goes straight to it).
	var finishing := _finishing_quest(id)
	if finishing != "":
		var scene: bool = cs != null and cs.has_post(finishing) and data.quests[finishing].get("story", false)
		if scene:
			if friends and friends.on_talk(id): commit("")
			event("talk_to", id)
			return
		_greet(id, completed_greeting(finishing), [["Finish: " + str(data.quests[finishing].title), func():
			close_talk()
			event("talk_to", id)]])
		return
	var offers := _offered_quests(id) if not chat else []
	if not offers.is_empty() and not main.free_play():
		# b39 CAST: the eight real givers carry several gigs each, so at most three offers show at a time (story chapter
		# first, then quests.json order), plus a way into the giver's own conversation for photo requests and gifts.
		var buttons: Array = []
		for q in offers.slice(0, 3):
			buttons.append(["Accept: " + str(q.title), func():
				close_talk()
				start_quest(str(q.id)), DIFF.text(main, SPOKEN.spoken(str(q.get("intro", q.get("description", "")))), [q.id])])
		buttons.append(["Just chat", func():
			close_talk()
			open_talk(id, true)])
		_greet(id, DIFF.text(main, SPOKEN.spoken(str(offers[0].get("intro", offers[0].get("description", "")))), [offers[0].id]), buttons)
		return
	var n := npc(id)
	if talk.visible: close_talk()
	talk_npc = id
	talk.begin(self)
	npcs[id].set_meta("talking", true)
	event("talk_to", id)
	if main.free_play(): NEIGHBORS.stamp(st(), id)
	if id == visiting: guide_visit("")
	if friends:  # a chat once a game day grows the friendship
		friends.last_level_up = {}
		friends.on_talk(id)
	show_node(data.dialogue[n.dialogue_id].start)
	commit(main.msg)  # the visit, the friendship, and what they have said now

# --- b37: accept / complete without the dialogue tree ------------------------------------------------------------
# The quest this giver (or step target) completes by being talked to: the last step is a talk_to with this npc.
func _finishing_quest(id: String) -> String:
	for qid in st().quests.keys():
		if not data.quests.has(qid): continue
		var q: Dictionary = data.quests[qid]
		var i := int(st().quests[qid].step)
		if i == q.steps.size() - 1 and q.steps[i].type == "talk_to" and (q.steps[i].npc == id or id in q.steps[i].get("also", [])): return str(qid)
	return ""

# The missions this giver can hand out right now (the same availability the dialogue used), story chain first.
func _offered_quests(id: String) -> Array:
	var out: Array = []
	for q in data.quests.values():
		if not gives(q, id) or not quest_available(q): continue
		if is_chapter(str(q.id)) and next_chapter().get("id", "") != q.id: continue
		out.append(q)
	out.sort_custom(func(a: Dictionary, b: Dictionary): return bool(a.get("opening_adventure", false)) and not bool(b.get("opening_adventure", false)))
	var came_for: String = main.world_missions.tracked_id() if main.get("world_missions") else ""
	for q in out:
		if str(q.id) != came_for: continue
		out.erase(q)          # the mission that sent her here is the first one, and selected
		out.push_front(q)
		break
	return out

func completed_greeting(qid: String) -> String:
	var q: Dictionary = data.quests[qid]
	return "You did it! %s Come on, let's wrap this up." % ("“%s” is all yours." % q.title)

# A one-line greeting with explicit buttons, used where no cutscene carries the offer or the thanks.
func _greet(id: String, line: String, buttons: Array):
	var n := npc(id)
	if talk.visible: close_talk()
	talk_npc = id
	talk.begin(self)
	npcs[id].set_meta("talking", true)
	if friends:
		friends.last_level_up = {}
		if friends.on_talk(id): commit("")
	for c in talk.get_children():
		talk.remove_child(c)
		c.queue_free()
	var l := Label.new()
	l.text = "%s: %s" % [n.name, line]
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	talk.add_child(l)
	for bt in buttons:
		var b := Button.new()
		b.text = bt[0]
		b.pressed.connect(bt[1])
		if bt.size() > 2: b.focus_entered.connect(talk.about.bind(bt[2]))   # each job in its own words, as she looks through them
		talk.add_child(b)
	var bye := Button.new()
	bye.text = "Not now"
	bye.pressed.connect(close_talk)
	talk.add_child(bye)
	if friends: friends.header(id)
	talk.visible = true
	talk.change_shot()
	talk.get_child(1).grab_focus()

# The Scrapbook and the person you're talking with use the same live target.
func guide_visit(id: String) -> bool:
	if not main.free_play() or preload("res://ui/input_guard.gd").competition_active(main): return false
	if id != "":
		if not NEIGHBORS.STOPS.has(id) or not is_instance_valid(npcs.get(id)): return false
		if npcs[id].has_meta("on_river_ride"): return false
	visiting = id
	if main.lifestyle and main.lifestyle.guide:
		main.lifestyle.guide.visit_changed()
	return true

func _visit_button(text: String, action: Callable):
	var b := Button.new()
	b.text = text
	b.pressed.connect(action)
	talk.add_child(b)

func _river_invitation():
	if talk_npc!="mary_mcgowan" or not talk.visible: return
	for child in talk.get_children():
		talk.remove_child(child)
		child.queue_free()
	var line := Label.new()
	line.text = "It’s just under a mile to The Commons. Hold forward and your bike will follow the trail. You can steer anytime, or stop and I’ll wait."
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	talk.add_child(line)
	_visit_button("Let’s ride",_leave_valet.bind(true))
	_visit_button("I’ll steer myself",_leave_valet.bind(false))
	_visit_button("Maybe later",show_node.bind(data.dialogue[talk_npc].start))
	talk.change_shot()
	talk.get_child(1).grab_focus()

func _leave_valet(follow: bool):
	close_talk()
	var tour = get_node("/root/Interact").explore.minigames
	if not tour.start_ride(follow):
		tour.ex.show_toast("Along the Reedy","Meet me on the trail","Talk to me at the Bike Valet when you’re ready to ride.")

func _visit_suggestion(id: String):
	if talk_npc != id or not talk.visible: return
	for child in talk.get_children():
		talk.remove_child(child)
		child.queue_free()
	var next := NEIGHBORS.next(id)
	var l := Label.new()
	l.text = NEIGHBORS.STOPS[id].tip
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	talk.add_child(l)
	if is_instance_valid(npcs.get(next)):
		_visit_button("Visit " + npc(next).name, func():
			if guide_visit(next): close_talk())
	_visit_button("Back", show_node.bind(data.dialogue[npc(id).dialogue_id].start))
	talk.change_shot()
	talk.get_child(1).grab_focus()

# What a page of dialogue.json does once it is read.
func node_effects(node_id, node: Dictionary):
	for e in node.effects:
		if e.begins_with("give_quest:") and _quest_over(e.get_slice(":", 1)): continue  # b33: finished stays finished
		if e.begins_with("give_bucks:"):  # b33: a gift is given once ("on the house for a first-timer"), not farmed
			var gift := "gift:%s:%s" % [npc(talk_npc).dialogue_id, node_id]
			if gift in st().flags: continue
			st().flags.append(gift)
		effect(e)

func show_node(node_id):
	if friends and friends.speaks(talk_npc, node_id): return  # an invented neighbor: content/small_talk.gd has their words
	for c in talk.get_children():  # called from a child button's signal: detach, free later
		talk.remove_child(c)
		c.queue_free()
	var n := npc(talk_npc)
	if node_id == null or not data.dialogue[n.dialogue_id].nodes.has(node_id):
		close_talk()
		return
	var node: Dictionary = data.dialogue[n.dialogue_id].nodes[node_id]
	node_effects(node_id, node)
	var l := Label.new()
	var line: String = node.text
	var variant_line := false
	for variant in node.get("text_if", []):
		if dialogue_condition(variant.condition):
			line = variant.text
			variant_line = true
			break
	# b33: a node that offers or briefs only finished missions says so plainly instead of pitching them again.
	var over := node_quests(n.dialogue_id, node)
	if not variant_line and node_id == data.dialogue[n.dialogue_id].start and giver_done(talk_npc):
		line = giver_done_line(talk_npc)  # the opening of a giver whose missions are all finished
	elif not variant_line and not over.is_empty() and over.all(_quest_over):
		line = giver_done_line(talk_npc, over)
	# b35: a gig giver before the final chapter says the work waits for the story instead of pitching a locked job.
	if node_id == data.dialogue[n.dialogue_id].start and not data.quests.values().any(func(q): return q.giver == talk_npc and (quest_available(q) or st().quests.has(q.id))) \
			and data.quests.values().any(func(q): return q.giver == talk_npc and gig_locked(q)):
		# b36: gigs open after Mike's first pizza shift, whenever no story chapter is under way
		line += ("\n\nCome back when you're free: once you're not in the middle of a story chapter, I'll have a paying gig for you. Rabbit Bucks!" if gigs_open() \
			else "\n\nDo a pizza shift for Main St Mike first, then come back and see me: I'll have a paying gig for you. Rabbit Bucks!")
	if node.has("task_for"):
		var task_id: String = node.task_for
		if st().quests.has(node.get("task_also", "")): task_id = node.task_also
		line += "\n\n" + (_after_line(task_id) if quest_completed(task_id) and not st().quests.has(task_id) else preload("res://content/mission_briefing.gd").instruction(main, task_id))
	# Story briefs and responses remain available. On a casual visit the
	# greeting should make sense even if the rider has never played a chapter.
	var visiting_here: bool = node_id == data.dialogue[n.dialogue_id].start and main.free_play() and NEIGHBORS.STOPS.has(talk_npc)
	if visiting_here: line = NEIGHBORS.STOPS[talk_npc].hello
	if friends and node_id == data.dialogue[n.dialogue_id].start: line = friends.first_words(talk_npc, line)  # not the same every day
	var giver_quests: Array = data.quests.values().filter(func(q): return q.get("giver", "") == talk_npc).map(func(q): return q.id)
	l.text = DIFF.text(main, "%s: %s" % [n.name, line], giver_quests)  # b39: tiered places and rewards. b36: friendship hearts sit in the conversation header (friends.header)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	talk.add_child(l)
	var shown := choices(node)
	if visiting_here:
		_visit_button(NEIGHBORS.STOPS[talk_npc].ask, _visit_suggestion.bind(talk_npc))
		if talk_npc=="mary_mcgowan" and preload("res://interact/river_ride.gd").available(main):
			_visit_button("Ride to Unity Park", _river_invitation)
	for c in shown:
		if visiting_here and c.get("next") == "catchup": continue  # the friendship tier has its own Catch up
		if friends and friends.just_met(talk_npc) and c.get("next") == "catchup": continue  # nobody catches up with a stranger
		var b := Button.new()
		b.text = "Any work today?" if visiting_here and c.get("next") == "brief" else c.text
		b.pressed.connect(show_node.bind(c.get("next")))
		talk.add_child(b)
	if node_id == data.dialogue[n.dialogue_id].start:  # b36: catch up, gifts and photo requests (after the story choices)
		var social: Array = (main.lifestyle.valet.choices(talk_npc) if main.lifestyle else []) + (photo_requests.choices(talk_npc) if photo_requests else []) + (friends.choices(talk_npc) if friends else [])
		for c in social:
			var b := Button.new()
			b.text = c[0]
			b.pressed.connect(c[1])
			talk.add_child(b)
	if friends: friends.header(talk_npc)
	if talk.get_child_count() == 1:
		var b := Button.new()
		b.text = "Bye"
		b.pressed.connect(close_talk)
		talk.add_child(b)
	talk.visible = true
	talk.change_shot()
	talk.get_child(1).grab_focus()

func choices(node: Dictionary) -> Array:
	var shown: Array = []
	var tree: Dictionary = data.dialogue.get(npc(talk_npc).get("dialogue_id", ""), {}) if talk_npc != "" else {}
	for original in node.choices:
		var choice: Dictionary = original
		# A new assignment can replace a completed project's opening choice,
		# keeping a small, predictable set of mobile conversation buttons.
		for variant in original.get("variants", []):
			if dialogue_condition(variant.get("if", "")):
				choice = variant
				break
		if choice.has("if") and not dialogue_condition(choice["if"]): continue
		# b33: no button that would hand out a finished mission again ("Can I earn a bike?" after the bike).
		var next_node: Dictionary = tree.get("nodes", {}).get(choice.get("next", ""), {}) if choice.get("next") != null else {}
		if _gives_only_finished(next_node): continue
		shown.append(choice)
	return shown

# --- b33: finished missions in conversation --------------------------------------------------
# Bennett: "Make dialog clear that mission is over. Do same for all missions." A giver's node that offers, briefs or
# pitches only finished missions says the mission's completed_line (quests.json; a line built from the title
# otherwise); choices that would hand a finished mission out again are hidden; give_quest never restarts one.

func _quest_over(id: String) -> bool:
	return quest_completed(id) and not st().quests.has(id)

func _gives_only_finished(node: Dictionary) -> bool:
	var given: Array = []
	for e in node.get("effects", []):
		if str(e).begins_with("give_quest:"): given.append(str(e).get_slice(":", 1))
	return not given.is_empty() and given.all(_quest_over)

# The quests a dialogue node is about: the ones it gives, gates choices on (available / active), or leads straight
# to giving. Memory / flag / unlock conditions are not quest talk.
func node_quests(dialogue_id: String, node: Dictionary) -> Array:
	var out: Array = []
	var nodes: Dictionary = data.dialogue.get(dialogue_id, {}).get("nodes", {})
	for e in node.get("effects", []):
		if str(e).begins_with("give_quest:"): out.append(str(e).get_slice(":", 1))
	for c in node.get("choices", []):
		for option in [c] + c.get("variants", []):
			var cond: String = option.get("if", "")
			if cond.begins_with("available:") or cond.begins_with("active:"): out.append(cond.get_slice(":", 1))
			var nxt = option.get("next")
			if nxt != null and nodes.has(nxt):
				for e in nodes[nxt].get("effects", []):
					if str(e).begins_with("give_quest:"): out.append(str(e).get_slice(":", 1))
	var unique: Array = []
	for id in out:
		if id not in unique and data.quests.has(id): unique.append(id)
	return unique

func completed_line(id: String) -> String:
	var q: Dictionary = data.quests.get(id, {})
	if q.is_empty(): return ""
	if str(q.get("completed_line", "")) != "": return DIFF.text(main, q.completed_line)
	return "We finished “%s” together, so that mission is complete. Thanks again! Nothing more to do on it; enjoy exploring." % q.title

# What a giver says about finished missions: their own completed_line(s), or one line naming them all.
func giver_done_line(giver: String, only: Array = []) -> String:
	var ids: Array = only.duplicate()
	if ids.is_empty():
		for q in data.quests.values(): if q.giver == giver: ids.append(q.id)
	var custom: Array[String] = []
	var titles: Array[String] = []
	if only.is_empty() and ids.size() > 2:  # b39 CAST: real givers now hold several gigs each; no wall of completed lines
		var chapter_ids: Array = ids.filter(func(i): return is_chapter(str(i)))
		var lead := completed_line(chapter_ids[0]) + " " if not chapter_ids.is_empty() else ""
		return lead + "And every job I had for you is done too. Thank you, friend! Nothing more to do here; enjoy exploring."
	for id in ids:
		var q: Dictionary = data.quests.get(id, {})
		if q.is_empty(): continue
		if str(q.get("completed_line", "")) != "": custom.append(q.completed_line)
		else: titles.append("“%s”" % q.title)
	if titles.size() > 1:
		custom.append("We finished %s together, so those missions are complete. Thanks again! Nothing more to do on them; enjoy exploring." % " and ".join(titles))
	elif titles.size() == 1:
		custom.append(completed_line(ids.filter(func(i): return str(data.quests.get(i, {}).get("completed_line", "")) == "")[0]))
	return " ".join(custom)

# After a mission, "what should I do next?" points at the next story mission.
func _after_line(id: String) -> String:
	var nxt := next_mission()
	if nxt.is_empty():
		if story_complete(): return "That mission is complete. The story's done, so look for neighbors with a Rabbit Bucks gig ($ over their heads), or just explore."
		return "That mission is complete. Explore, revisit friends, and visit the World Missions board for district clubs."
	return "That mission is complete. Next up: “%s” with %s." % [nxt.title, npc(nxt.giver).get("name", nxt.giver)]

# The story mission guidance points at next (the same pick as story_marks / mission_text), or {}.
# b35: the chapter chain only, in order; World Missions are gigs after the final chapter.
func next_mission() -> Dictionary:
	return next_chapter()

func next_chapter() -> Dictionary:
	for id in STORY_CHAIN:
		var q: Dictionary = data.quests.get(id, {})
		if not q.is_empty() and quest_available(q, false): return q
	return {}

# b35: the nearest Rabbit Bucks gig a resident standing in town can hand out now (after the final chapter), or {}.
func next_gig(from := Vector3.INF) -> Dictionary:
	if not story_complete() or main.free_play(): return {}
	var best := {}
	var best_d := INF
	for q in data.quests.values():
		if not is_gig(q) or not npcs.has(q.giver) or not quest_available(q): continue
		var d: float = 0.0 if not from.is_finite() else npcs[q.giver].global_position.distance_to(from)
		if d < best_d:
			best_d = d
			best = q
	return best

# True when this NPC gives missions and every one of them is finished (map tags, prompts, checks).
func giver_done(id: String) -> bool:
	var any := false
	for q in data.quests.values():
		if not gives(q, id): continue
		any = true
		if not _quest_over(q.id): return false
	return any

# "!" over a giver with a mission to offer, "✓" once all of theirs are finished (spawn_npcs name tags).
func npc_tag_text(n: Dictionary) -> String:
	var status := ""
	if not main.free_play():
		var offers := false
		var gig := false
		for q in data.quests.values():
			if gives(q, n.id) and quest_available(q):
				offers = true
				gig = gig or is_gig(q)
		if offers and gig: status = "\n$ Rabbit Bucks gig"  # b35: gigs are low-key side jobs, chapters keep the "!"
		elif offers: status = "\n! New mission"
	if status == "" and photo_requests:  # b36: a photo request (light: shown only when no mission status is)
		var pr: Dictionary = photo_requests.for_npc(n.id)
		if not pr.is_empty(): status = "\nPhoto to deliver" if photo_requests.is_taken(pr.id) else "\nPhoto request"
	return n.name + status

func refresh_npc_tags():
	for id in npcs:
		var tag: Label3D = npcs[id].get_node_or_null("NameTag")
		if tag == null: continue
		var text := npc_tag_text(npc(id))
		if tag.text != text:
			tag.text = text
			style_tag(tag, tag.modulate.a)

# Two people can share one trail board. Respect an explicit destination,
# otherwise choose the nearer speaker. Use the same pick for the hint and action.
func nearby_speaker(p: Node3D) -> String:
	var near: String = first_hour.expected(p) if first_hour else ""
	if near != "": return near
	var distance := TALK_R * TALK_R
	var wanted: Array = st().get("quests", {}).keys().filter(func(q): return data.quests.has(q) and step(q).type == "talk_to").map(func(q): return step(q).npc)      # whom a mission sends her to comes before whoever stands beside them
	for id in npcs:
		var d: float = npcs[id].global_position.distance_squared_to(p.global_position)
		if d >= TALK_R * TALK_R or gathering_crew(id) or npcs[id].has_meta("on_river_ride"): continue
		if id == visiting or id in wanted: return id
		if d < distance:
			distance = d
			near = id
	if near != "" and distance > TALK_FIRST * TALK_FIRST and (near_restaurant(p.global_position) != "" or near_bcycle(p.global_position) != "" or _by_the_water(p) or _by_shortcut_kiosk(p)): return ""
	return near

# She stands still at the bank with a rod, or by Frank's fence: beside a neighbor she can fish as well as talk (interact/fishing/).
func _by_the_water(p: Node3D) -> bool:
	var fishing := main.get_node_or_null("Fishing")
	return fishing != null and fishing.wants_f(p)

func _by_shortcut_kiosk(p: Node3D) -> bool:
	var sc := main.get_node_or_null("ExploreSecrets/Shortcuts")
	return sc != null and sc.has_method("near_kiosk_action") and sc.near_kiosk_action(p)

var _seat_look := Vector3.INF  # where somebody stood at the last look round for a seat, how far from there none is in reach, and what was found
var _seat_free := 0.0
var _seat_found: Array = []
var _seats_known := -1
# The seat in reach of somebody who has stopped: on a plaza, in a park, beside a street or next to a bronze. A bench never calls after a rider.
func _near_plaza_seat(p: Node3D) -> Array:
	if Vector2(p.velocity.x, p.velocity.z).length_squared() > 2.25 or not is_instance_valid(_meeting_places): return []
	var here := p.global_position
	var all := seats()
	if _seats_known == all.size() and here.distance_to(_seat_look) < maxf(_seat_free, .1): return _seat_found
	var distance := 1.3*1.3
	var closest := INF
	_seat_found = []
	for seat in all:
		var d := here.distance_squared_to(seat[0])
		closest = minf(closest, d)
		if d < distance:
			distance = d
			_seat_found = seat
	_seats_known = all.size()
	_seat_look = here
	_seat_free = sqrt(closest) - 1.3
	return _seat_found

# The seat Use takes. Somebody standing closer than the bench, or waiting for her, comes first.
func _seat_offered(p: Node3D) -> Array:
	var seat := _near_plaza_seat(p)
	var who := nearby_speaker(p) if not seat.is_empty() else ""
	if who == "": return seat
	var first: bool = who == visiting or (first_hour and first_hour.expected(p) == who)
	return [] if first or npcs[who].global_position.distance_squared_to(p.global_position) < p.global_position.distance_squared_to(seat[0]) else seat

func _day_pass(stop:String)->String:
	return "%s:%d" % [stop, main.env.day if main.env else 0]

func _can_stamp(stop:String)->bool:
	var rides:Dictionary=st().get("minigames",{})
	return rides.get("selected","")==PASS.ID and (not rides.get("completed",{}).has(PASS.ID) or rides.get("again",{}).has(PASS.ID)) \
		and not rides.get("progress",{}).get(PASS.ID,{}).has(stop)

# Once today's activity is done the history prompt can use the same
# button. Keep the destination available for Cameron's library trip.
func _green_action(stop:String)->bool:
	if stop.is_empty(): return false
	if _day_pass(stop) not in st().flags or _can_stamp(stop): return true
	for id in st().quests:
		if not data.quests.has(id): continue
		var current:=step(id)
		if current.get("type","")=="go_to" and current.place==stop: return true
	return false

func _visit_green(stop:String):
	var save:=st()
	var key:=_day_pass(stop)
	var daily:bool=key not in save.flags
	var ticket:=_can_stamp(stop)
	if daily:
		save.flags.append(key)
		save.bucks+=int(VISITS[stop][0])
		# A stamp already shows the place, and the purse shows the amount.
		main.msg="" if ticket else "%s +%d Rabbit Bucks"%[VISITS[stop][1],VISITS[stop][0]]
	else:
		main.msg="" if ticket else VISITS[stop][2]
	# Claim the same-day stamp even if the visitor has already received
	# today's regular reward. One commit covers both in solo play.
	var stamped:=false
	if ticket:
		var ix:=get_node_or_null("/root/Interact")
		if ix and ix.get("explore") and ix.explore.get("minigames"):
			stamped=ix.explore.minigames.note("campus",stop)
	if daily and (not stamped or not multiplayer.is_server()): commit(main.msg)
	for qid in save.quests.keys():
		if not data.quests.has(qid): continue
		var current=step(qid)
		if current.get("type","")=="go_to" and current.place==stop: advance(qid)

# Honor Tower's elevator, both ways: [where it lets her out, whether that is the deck], or nothing
const ZIP_MAT := Vector2(-1127.6, -606.0)      # up there too (explore/shortcuts.json): beside it the zip line has the button
func _lift(p: Node3D) -> Array:
	for e in main.get_node("World").elevators:
		if p.global_position.distance_to(e[1]) < 8.0: return [e[0] + Vector3(0, 0.5, 4.0), false] if xz(p.global_position).distance_to(ZIP_MAT) > 2.5 else []
		if xz(p.global_position).distance_to(xz(e[0])) < 6.0 and p.global_position.y < e[0].y + 3.0: return [e[1] + Vector3.UP * 0.2, true]
	return []

func npc_prompt(p: Node3D) -> String:
	if talk.visible or menu.visible or p == null or sitting: return ""
	if POINSETT.can_reach(p): return "F to rub Il Porcellino’s nose for luck"
	if not p.get("parked"):
		if _chute(p,true)>=0: return "F to climb up and slide"
		var stop:=PASS.nearest(main,p.global_position)
		if _green_action(stop):
			if _can_stamp(stop): return "F to stamp your ticket"
			return "F to "+str(PASS.STOPS[stop][1]).to_lower()
		var seat := _seat_offered(p)
		if not seat.is_empty(): return "F to swing" if seat.size()>3 else "F to sit for a while"
	var lift := _lift(p)
	if not lift.is_empty(): return "F to ride the elevator %s" % ("up" if lift[1] else "down")
	var id := nearby_speaker(p)
	if id == "":
		if p.get("parked") or (p.get("speed") != null and absf(p.speed) > 3.5): return ""
		var door := near_restaurant(p.global_position)
		if door==PATIO.ID and _at_window(p) and not main.free_play():
			return "F for the café and bike counter"
		if door!="": return "F to order at %s" % data.restaurants[door].name
		var station:=near_bcycle(p.global_position)
		if not station.is_empty():
			var verb:="return" if main.save.get("bcycle_rented",false) else "rent"
			return "F to %s an e-bike  ·  %s" % [verb,station]
		if bus_at(p.global_position): return "F to get on the bus"
		return "F to rest in the hammock" if near_spot(p.global_position) != "" and hammock.is_empty() else ""
	var n := npc(id)
	var what := "talk"
	if not main.free_play():
		for q in data.quests.values():
			if gives(q, id) and quest_available(q): what = ("talk · Rabbit Bucks gig" if is_gig(q) else ("talk · final chapter" if q.id == FINAL_CHAPTER else "talk · new mission"))
		if what == "talk" and giver_done(id): what = "talk · mission complete"
	return "F to %s with %s" % [what, n.get("name", id)]

# --- b33: victory moment ----------------------------------------------------------------------
var mission_complete: CanvasLayer
func victory() -> CanvasLayer:
	if main == null: return null
	if not is_instance_valid(mission_complete):
		mission_complete = preload("res://ui/mission_complete.gd").new(main)
		add_child(mission_complete)
	return mission_complete

const VEHICLE_NAMES := {"bike": "Bike", "ebike": "E-bike", "skates": "Skates", "cargo_bike": "Cargo bike", "scooter": "Scooter",
	"trishaw": "Trishaw", "jetpack": "Jetpack", "plane": "Plane license"}
var _lore_titles := {}
func victory_entry(id: String, prize := "", first := true, extra_unlocks: Array = []) -> Dictionary:
	var q: Dictionary = data.quests.get(id, {})
	var rewards: Array[String] = []
	var add := func(text: String): if text != "" and text not in rewards: rewards.append(text)
	var half: bool = _half_credit.get(id, false)  # 2.61.x: the county half's keepsake and ear came with it
	if q.has("souvenir"): add.call(("" if not half else "Already yours · ") + "Keepsake: " + str(q.souvenir.get("name", "")))
	elif q.get("unlock"): add.call(VEHICLE_NAMES.get(q.unlock, str(q.unlock).trim_prefix("item_").trim_prefix("outfit_").trim_prefix("souvenir_").replace("_", " ").capitalize()) + " unlocked")
	if prize != "" and first: add.call(VEHICLE_NAMES.get(prize, prize.replace("_", " ").capitalize()) + " unlocked")
	var store: Array = main.lifestyle.catalog.store if main.get("lifestyle") and main.lifestyle and main.lifestyle.get("catalog") else []
	for unlock in q.get("reward_unlocks", []):
		var hits: Array = store.filter(func(item): return item.get("id", "") == unlock)
		add.call(str(hits[0].name) if not hits.is_empty() else str(q.get("district_practice", {}).get("name", str(unlock).replace("_", " ").capitalize())))
	if _lore_titles.is_empty() and FileAccess.file_exists("res://data/content/lore.json"):
		var lore = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/lore.json"))
		if lore is Dictionary:
			for c in lore.get("cards", []): _lore_titles[c.id] = c.get("title", c.id)
	var cards: Array[String] = []
	for sp in q.get("steps", []):
		for c in sp.get("lore", {}).get("cards", []):
			var title: String = _lore_titles.get(c, "")
			if title != "" and title not in cards and cards.size() < 3: cards.append(title)
	if first and id in preload("res://explore/rabbit_tails.gd").MISSION_GIFTS: add.call("Swamp Rabbit tail · +1 sprint ring")
	if first and id in preload("res://explore/rabbit_legs.gd").LEG_MISSION_GIFTS: add.call("Swamp Rabbit legs · +5% sprint speed")
	if first and id == "q_mike_pizza": add.call("Mike’s Momentum · sprint uses 15% less energy")
	if first and id == "q_shannon_tour": add.call("Shannon’s Breather · energy recovers 25% faster")
	if is_chapter(id) and first and not half: add.call("Swamp Rabbit ear · " + ("jump again in the air" if id == "q_mike_pizza" else "+1 midair hop"))  # b35: each chapter's ear (EXPLORE's rabbit_ears)
	var tier: int = _paid_tier.get(id, DIFF.level(main))
	if is_chapter(id) and first and DIFF.ear_gift(main, id, tier): add.call("Ear Keeper's gift · another Swamp Rabbit ear")  # b39
	for u_name in extra_unlocks:
		var low := str(u_name).replace("’", "'").to_lower()
		if low == "" or rewards.any(func(r): return low in r.replace("’", "'").to_lower()): continue
		add.call(str(u_name) + " unlocked")
	var nxt := next_mission()
	var next_text := ""
	if first and going_home(): next_text = first_hour.visit.next_line()  # after Mike's chapter: home, then the store
	elif first and is_chapter(id) and REEDY.due(self): next_text = REEDY.next_line(self)  # b93: the store comes first
	elif not nxt.is_empty(): next_text = "%s%s · meet %s" % ["Final chapter · " if nxt.id == FINAL_CHAPTER else "", nxt.title, npc(nxt.giver).get("name", nxt.giver)]
	elif id == FINAL_CHAPTER and story_complete() and not main.free_play(): next_text = "Rabbit Bucks gigs are open · look for $ over neighbors"
	var kicker := ""
	if id == FINAL_CHAPTER: kicker = "★  Final chapter complete  ★"
	elif is_chapter(id): kicker = preload("res://content/story_helpers.gd").thanks(main, id)
	elif is_gig(q) and not q.get("world_mission", false): kicker = "★  Gig complete  ★"
	var said: String = "%s: “%s”" % [npc(q.giver).get("name", q.giver), completed_line(id)] if q.has("giver") else ""
	if q.get("world_mission", false): said = (str(npc(q.giver).name) + ": " if str(q.outro).begins_with("“") else "") + str(q.outro)
	return {"id": id, "title": q.get("title", id), "bucks": paid_bucks(id, tier), "rewards": rewards,
		"difficulty": DIFF.name(tier) if not main.free_play() else "", "base_bucks": int(q.get("reward_bucks", 0)), "lore": cards, "kicker": kicker,
		"line": said, "next": next_text}

func dialogue_condition(condition: String) -> bool:
	var kind := condition.get_slice(":", 0)
	var value := condition.substr(kind.length() + 1)
	match kind:
		"unlocked": return value in st().get("owned", [])
		"completed": return quest_completed(value)
		"not_completed": return not quest_completed(value)
		"active": return st().quests.has(value)
		"available": return quest_available(data.quests.get(value, {}))
		"flag": return value in st().get("flags", [])
		"memory":  # "I remember ...": what she told them on an earlier day, not a minute ago
			var who := value.get_slice("=", 0)
			if friends and int(st().get("dialogue_day", {}).get(who, -1)) == friends.today(): return false
			return st().get("dialogue_memory", {}).get(who, "") == value.get_slice("=", 1)
	return false

func choose(i: int):  # checks and keyboard: pick the i-th visible choice
	(talk.get_child(i + 1) as Button).pressed.emit()

func close_talk():
	if talk.visible: talk.finish()
	talk.visible = false
	if npcs.has(talk_npc):
		npcs[talk_npc].set_meta("talking", false)
	talk_npc = ""
	if friends: friends.after_talk.call_deferred()  # b36: a best-friend moment plays once the conversation is closed

func effect(e: String):
	var s := st()
	var k := e.get_slice(":", 0)
	var v := e.substr(k.length() + 1)
	match k:
		"give_quest": start_quest(v)
		"give_bucks":
			s.bucks += int(v)
			commit("+%s Rabbit Bucks" % v)
		"set_flag":
			if v not in s.flags: s.flags.append(v)
		"remember":
			var key := v.get_slice("=", 0)
			var value := v.get_slice("=", 1)
			var memory: Dictionary = s.get_or_add("dialogue_memory", {})
			var days: Dictionary = s.get_or_add("dialogue_day", {})   # when she said so (missing in older saves: long ago)
			var now: int = friends.today() if friends else 0
			if memory.get(key, "") != value or int(days.get(key, -1)) != now:
				memory[key] = value
				days[key] = now
				commit("")
		"unlock": unlock(v)
		"teach":
			if v not in s.tips: s.tips.append(v)
			main.msg = "Tip: " + tip(v)

func unlock(thing: String):
	var s := st()
	if thing not in s.owned:
		s.owned.append(thing)
	commit("Unlocked: " + thing.replace("_", " "))

func tip(id := "") -> String:
	for t in data.tips:
		if t.id == id:
			return t.text
	return data.tips.pick_random().text

# --- quests --------------------------------------------------------------------------------

func quest_completed(id: String) -> bool:
	return id in st().get("done", []) or id in st().get("story_completed", [])

func quest_requirements(q: Dictionary) -> Array:
	var required: Array = q.get("requires_all", []).duplicate()
	if q.get("requires") and q.requires not in required: required.push_front(q.requires)
	return required

func quest_prerequisites(q: Dictionary) -> bool:
	# Existing active/completed stories are grandfathered when prerequisites grow.
	# In particular, b26 Knox saves keep their exact current step and rewards.
	if st().quests.has(q.get("id", "")) or quest_completed(q.get("id", "")): return true
	if gig_locked(q): return false
	for required in quest_requirements(q):
		if not quest_completed(required): return false
	return true

# --- b35: the story chain, the final chapter, and Rabbit Bucks gigs -----------------------------------------------
# Bennett: story order Mike -> Steve -> Shannon -> Mary -> Tina -> Knox; "After Knox White, the community missions are
# available". Every quest outside the chapter chain (side quests and World Missions) is a Rabbit Bucks gig that
# opens once the final chapter is done. In a Story slot an already started or finished gig is kept (old saves); Free
# Play has no story, so nothing is gated there.
# 2.61.x: seven chapters. Ty and Calin's two quests became one (TRAIL.QUEST, chapter 2); q_community_ride is retired and
# is only read from older saves (trail_network/rules.gd). Chapter numbers shown anywhere come from this order.
const STORY_CHAIN := ["q_mike_pizza", "q_ty_trail_connections", "q_steve_concert", "q_shannon_tour", "q_mary_parade", "q_tima_daycare", "q_knox_district"]
const FINAL_CHAPTER := "q_knox_district"

static func is_chapter(id: String) -> bool:
	return id in STORY_CHAIN

func is_gig(q: Dictionary) -> bool:
	return not q.is_empty() and not is_chapter(str(q.get("id", "")))

func story_complete() -> bool:
	return quest_completed(FINAL_CHAPTER) and not st().quests.has(FINAL_CHAPTER)

# b36 (Bennett, via DISTRICT): community missions (gigs and World Missions) open after the first story mission
# (q_mike_pizza) and can be started whenever no story chapter is under way: between chapters and after Knox. While a
# chapter is active their givers say "come back when you're free". Started or finished gigs are always kept.
const GIGS_AFTER := "q_mike_pizza"

func gigs_open() -> bool:
	return main != null and (main.free_play() or quest_completed(GIGS_AFTER))

func story_mission_active() -> bool:
	for id in STORY_CHAIN:
		if st().quests.has(id): return true
	return false

func gig_locked(q: Dictionary) -> bool:
	if not is_gig(q) or main == null or main.free_play(): return false
	if st().quests.has(q.get("id", "")) or quest_completed(q.get("id", "")): return false
	return not gigs_open() or story_mission_active()

func gig_lock_reason() -> String:
	if not gigs_open(): return "Opens after your first pizza shift with Main St Mike."
	return "Come back when you're free: finish the story chapter you're on first."

# In the middle of a task: a round, a route, both hands on something, Tina's yard. Good news that is not part of it (a trophy,
# mail, a present at the door) waits until it is done.
func in_a_task() -> bool:
	if not is_inside_tree(): return false   # on the way to the title the birds still ask once more
	if room_to_grow and room_to_grow.active(): return true
	for chapter in [trail_network, greenville_welcome, district_finale]: if chapter and chapter.at_work(): return true
	var life = main.get("lifestyle") if main else null
	if life:
		if not life.concert_return.is_empty() or float(life.concert_time) >= 0.0 or is_instance_valid(life.get("outdoor_stage")): return true
		if life.get("valet") and life.valet.active(): return true
	var wm = main.get("world_missions") if main else null
	if wm == null: return false
	if wm.arena and wm.arena.active() or wm.at_work(): return true
	for id in st().quests: if wm.step_running(id): return true
	return false

func chapter_number(id: String) -> int:
	return STORY_CHAIN.find(id) + 1

# b35 story_state API. True only in genuine free roam: a rider in the world, no story chapter under way, no mission
# round / route / concert / parade / activity panel, no ride with Mary, no cutscene or director scene, no
# conversation, no victory card, no photo mode, not inside a building, no menu or panel up. An accepted side gig does
# not count as a running mission (gigs are low-key); its active round does.
func is_free_exploration() -> bool:
	return free_roam_block() == ""

# Why the rider is not in free roam right now ("" when they are): checks and debugging read it.
func free_roam_block() -> String:
	if main == null or main.me() == null or (main.menus and main.menus.title_ui != null): return "no rider"
	if talk.visible or talk_npc != "": return "talking"
	if ControllerUI.blocks_gameplay(): return "menu or panel"
	var cs = main.get("cutscenes")
	if cs and cs.active(): return "cutscene"
	if is_instance_valid(mission_complete) and mission_complete.active(): return "victory card"
	var life = main.get("lifestyle")
	if life:
		if life.inside or not life.concert_return.is_empty() or float(life.concert_time) >= 0.0: return "inside, concert or parade"
		if life.director and (is_instance_valid(life.director.panel) or not life.director.queue.is_empty()): return "director scene"
		if is_instance_valid(life.get("outdoor_stage")): return "stage set"  # the concert and parade sets
	var wm = main.get("world_missions")
	if wm:
		if wm.arena and wm.arena.active(): return "mission round"
		if not wm.session.is_empty(): return "activity panel"
		for id in st().quests:
			if wm.step_running(id): return "route running"
	for id in st().quests:
		if is_chapter(id): return "chapter running"
	var ix = get_node_or_null("/root/Interact")
	if ix and ix.get("explore"):
		var photo = ix.explore.get("photo")
		if photo and photo.get("active"): return "photo mode"
		var games = ix.explore.get("minigames")
		if games and is_instance_valid(games.get("outing")): return "the ride with Mary"   # the other outings are free roaming: trail, cards and finds stay with her
	return ""

# {} when nothing is under way. Otherwise {id, title, giver, objective, step_text, progress (0..1, -1 unknown),
# progress_label, state "active" | "next", chapter (1..6 or 0), final, gig} (the same keys ui/mission_guide.gd uses).
func active_mission_summary() -> Dictionary:
	if main == null or main.free_play(): return {}
	var quests: Dictionary = st().get("quests", {})
	var id := ""
	if main.get("world_missions") and main.world_missions.has_method("tracked_id"): id = main.world_missions.tracked_id()
	if id != "" and not quests.has(id): id = ""
	if id == "":
		for q in STORY_CHAIN: if quests.has(q): id = q; break
	if id == "":
		for q in quests: if data.quests.has(q) and data.quests[q].get("story", false): id = q; break
	if id == "": id = active_side_quest()
	var state := "active"
	if id == "" and photo_requests:  # b36: a tracked photo request (a light quest) on the map card
		var pr: Dictionary = photo_requests.tracked_summary()
		if not pr.is_empty(): return pr
	if id == "" and going_home(): return first_hour.visit.summary()
	if id == "" and REEDY.due(self): return REEDY.summary(self)  # b93
	if id == "":
		var nxt := next_mission()
		if nxt.is_empty(): return {}
		id = nxt.id
		state = "next"
	var q: Dictionary = data.quests.get(id, {})
	if q.is_empty(): return {}
	var mb := preload("res://content/mission_briefing.gd")
	var out := {"id": id, "title": str(q.get("title", id)), "giver": str(npc(str(q.get("giver", ""))).get("name", "")) if q.get("giver") else "",
		"objective": mb.instruction(main, id), "step_text": "", "progress": -1.0, "progress_label": "", "state": state,
		"chapter": chapter_number(id), "final": id == FINAL_CHAPTER, "gig": is_gig(q)}
	if state == "active" and quests.has(id):
		var n: int = q.get("steps", []).size()
		var stp: int = int(quests[id].get("step", 0))
		out.step_text = "%sStep %d of %d" % ["Final chapter · " if id == FINAL_CHAPTER else ("Chapter %d · " % chapter_number(id) if is_chapter(id) else ""), stp + 1, n]
		out.progress = float(stp) / float(maxi(n, 1))
		var gp: Dictionary = main.world_missions.guidance_progress() if main.get("world_missions") and main.world_missions.has_method("guidance_progress") else {}
		if gp.get("visible", false):
			out.progress_label = str(gp.get("label", ""))
			out.progress = (float(stp) + clampf(float(gp.get("value", 0)) / maxf(1.0, float(gp.get("max", 1))), 0.0, 1.0)) / float(maxi(n, 1))
		if DIFF.level(main) > DIFF.EASY and not q.get("untimed", false):
			var left := maxf(0.0, DIFF.mission_seconds(main, q) - float(quests[id].get("elapsed", 0.0)))
			out.objective += " · Time left %d:%02d" % [int(left) / 60, int(left) % 60]
	elif is_chapter(id):
		out.step_text = "Final chapter" if id == FINAL_CHAPTER else "Chapter %d of %d" % [chapter_number(id), STORY_CHAIN.size()]
	return out

# b33: a completed mission is never offered again, whatever its data says ("repeatable" made Mike's pizza run
# restart from the giver, Bennett: "it should end"). include_replays is kept for callers; it no longer replays.
func quest_available(q: Dictionary, _include_replays := true) -> bool:
	if q.is_empty() or st().quests.has(q.id): return false
	if quest_completed(q.id): return false
	if main.free_play() and q.get("world_mission", false): return false
	return quest_prerequisites(q) and quest_reachable(q)

func quest_locked_reason(q: Dictionary) -> String:
	if quest_prerequisites(q): return ""
	if gig_locked(q): return gig_lock_reason()
	var missing: Array[String] = []
	for id in quest_requirements(q):
		if not quest_completed(id): missing.append(data.quests.get(id, {}).get("title", str(id)))
	return "Finish " + "; ".join(missing) + " first."

func npc_available(n: Dictionary) -> bool:
	if NEIGHBORS.STOPS.has(n.id) and main and main.free_play(): return true
	for q in data.quests.values():
		if gives(q, n.id) and (st().quests.has(q.id) or quest_completed(q.id)): return true
	if n.get("requires") and not quest_completed(n.requires): return false
	var gate: String = n.get("quest_gate", "")
	return gate.is_empty() or (data.quests.has(gate) and quest_prerequisites(data.quests[gate]))

# A quest is offered only when every required destination exists in the playable
# corridor. NPC schedules can change by hour, so any in-focus slot is reachable.
func npc_reachable(id: String) -> bool:
	if _npc_access.has(id):
		return _npc_access[id]
	var reachable := false
	for n in data.npcs.npcs:
		if n.id == id:
			if place(n.home) != null:
				reachable = true
			for s in n.schedule:
				if place(s.place) != null:
					reachable = true
			break
	_npc_access[id] = reachable
	return reachable

func quest_reachable(q: Dictionary) -> bool:
	if _quest_access.has(q.id):
		return _quest_access[q.id]
	var reachable := true
	if not npc_reachable(q.giver):
		reachable = false
	if reachable:
		for sp in q.steps:
			for key in ["place", "near", "from", "to", "business"]:
				if sp.has(key) and place(sp[key]) == null:
					reachable = false
			if sp.type == "talk_to" and not npc_reachable(sp.npc):
				reachable = false
	_quest_access[q.id] = reachable
	return reachable

func start_quest(id: String):
	var story_coop: Node=main.get_node_or_null("StoryCoop")
	if story_coop and story_coop.guest() and story_coop.shared():
		main.msg="You're helping the host's story. Your own missions wait safely until you leave the session."
		return
	var s := st()
	var q: Dictionary = data.quests.get(id, {})
	if q.get("world_mission", false) and main.free_play():
		main.msg = "World Missions use a Story save. Choose a Story slot from the title screen."
		return
	if q.is_empty() or s.quests.has(id):
		return
	if quest_completed(id):  # b33: finished missions stay finished
		main.msg = "“%s” is already complete." % q.title
		return
	if not quest_reachable(q):
		main.msg = "That quest travels beyond the current map."
		return
	if not quest_prerequisites(q):
		main.msg = quest_locked_reason(q)
		return
	s.quests[id] = {"step": 0, "n": 0.0, "v": 93, "tier": DIFF.level(main)}  # v marks the step layout; tier keeps the lowest level played for rewards.
	s["side"] = id   # the favor said yes to last is the one on the card and the map
	if id == TRAIL.QUEST:  # 2.61.x: a county half finished before the merge is not replayed
		s.quests[id].v = TRAIL.LAYOUT_VERSION
		s.quests[id].step = TRAIL.first_step(s)
	if main.world_missions: main.world_missions.on_started(q)
	_step_begin(id)
	if id == "q_steve_concert" and main.lifestyle:
		main.lifestyle.start_story_concert.call_deferred(id)
	var scened: bool = main.get("cutscenes") != null and main.cutscenes.has_pre(id)  # b34: its scene already set it up
	if q.get("story", false) and not q.get("world_mission", false) and id not in ["q_steve_concert","q_mary_parade"] and main.lifestyle and not scened:  # an errand's card has just said it
		main.lifestyle.director.enqueue(q.title, DIFF.text(main, q.get("intro", describe(q.steps[0])), [id]))
	if id == "q_mary_parade" and main.lifestyle:
		main.lifestyle.choose_bike_valet.call_deferred()
	commit("New quest: %s" % q.title)
	refresh_npc_tags()

func step(id: String) -> Dictionary:
	return data.quests[id].steps[int(st().quests[id].step)]

# b39 difficulty (content/difficulty.gd). The tier a story place resolves at is latched when a step first uses it.
var _paid_tier := {}  # quest id -> the tier its last completion was paid at (victory card)
func latch_step(sp: Dictionary, l := -1):
	for k in ["place", "from", "to", "near"]:
		if sp.get(k) is String and str(sp[k]).begins_with("story:"): DIFF.latch(main, sp[k], l)
	for c in sp.get("checkpoints", []):
		if c.get("place") is String: DIFF.latch(main, c.place, l)

# Called by DIFF.set_level before the level changes: active steps keep the places they already show, and each active
# mission remembers the lowest tier it was played at (its reward).
func on_level_change(old_level: int, new_level: int):
	var s := st()
	for id in s.get("quests", {}).keys():
		if not data.quests.has(id): continue
		var qs: Dictionary = s.quests[id]
		qs.tier = mini(int(qs.get("tier", old_level)), new_level)
		var steps: Array = data.quests[id].steps
		if int(qs.get("step", 0)) < steps.size(): latch_step(steps[int(qs.step)], old_level)

# b39: a deliver step may list waypoints, "via": [{"place", "label", "note", "min_level"}]; those at or below the tier the
# mission is played at (qs.tier, the lowest level seen) must be passed in order once the cargo is aboard.
func deliver_vias(id: String) -> Array:
	var sp := step(id)
	var qs: Dictionary = st().quests[id]
	var tier := mini(int(qs.get("tier", DIFF.level(main))), DIFF.level(main))
	return sp.get("via", []).filter(func(v): return int(v.get("min_level", 0)) <= tier)

# The place a deliver step is heading for now: the pickup, the next waypoint, or the drop.
func deliver_target(id: String) -> String:
	var sp := step(id)
	var qs: Dictionary = st().quests[id]
	if float(qs.get("n", 0.0)) == 0.0: return sp.from
	var vias := deliver_vias(id)
	var i := int(qs.get("via", 0))
	return str(vias[i].place) if i < vias.size() else sp.to

# Where that is on the ground (null beyond the map). Mike's pizza ends at the porch steps, below the bell.
func deliver_point(id: String):
	return first_hour.door.foot() if id == FIRST_RIDE.QUEST and first_hour.door.due() else place(deliver_target(id))

# After Mike's chapter the way leads to her own porch first (content/home_visit.gd).
func going_home() -> bool:
	return first_hour != null and first_hour.visit.due()

# Route guidance (road_guidance.gd) prefers the Swamp Rabbit Trail for a step marked "guide": "trail" when its
# current target is the goal being routed to.
func prefers_trail(goal: Vector2) -> bool:
	if main and main.get("lifestyle") and main.lifestyle.guide:
		var outing: Dictionary = main.lifestyle.guide.outing
		if outing.get("prefer_trail", false) and Vector2(outing.position.x, outing.position.z).distance_to(goal) < 3.0:
			return true
	for id in st().get("quests", {}):
		if not data.quests.has(id) or int(st().quests[id].get("step", 0)) >= data.quests[id].steps.size(): continue
		var sp := step(id)
		if sp.get("guide", "") != "trail": continue
		var at = place(deliver_target(id)) if sp.type == "deliver" else place(sp.get("place", ""))
		if at is Vector3 and Vector2(at.x, at.z).distance_to(goal) < 15.0: return true
	return false

# The Rabbit Bucks a quest pays if finished now (mission cards, offers).
# 2.61.x: a chapter can have a partner giver (quests.json "partner"): Ty and Calin offer, finish and befriend together.
static func givers(q: Dictionary) -> Array:
	var out: Array = [str(q.get("giver", ""))]
	if str(q.get("partner", "")) != "": out.append(str(q.partner))
	return out

static func gives(q: Dictionary, npc_id: String) -> bool:
	return q.get("giver", "") == npc_id or q.get("partner", "") == npc_id

# What the last completion of id actually paid (victory card, reward panel); the tiered base before any completion.
var _paid_bucks := {}
var _half_credit := {}
func paid_bucks(id: String, tier := -1) -> int:
	if _paid_bucks.has(id): return int(_paid_bucks[id])
	return DIFF.bucks(main, int(data.quests.get(id, {}).get("reward_bucks", 0)), tier)

func quest_reward(id: String) -> int:
	var q: Dictionary = data.quests.get(id, {})
	var qs: Dictionary = st().get("quests", {}).get(id, {})
	return DIFF.bucks(main, int(q.get("reward_bucks", 0)), mini(int(qs.get("tier", DIFF.level(main))), DIFF.level(main)))

func _step_begin(id: String):
	if not data.quests.has(id) or not quest_reachable(data.quests[id]):
		return  # legacy save with a newly out-of-focus destination
	var sp := step(id)
	var qs: Dictionary = st().quests[id]
	latch_step(sp)
	if sp.type == "deliver" and int(qs.get("cargo", 0)) > 0: qs.n = 1.0
	FIRST_RIDE.step_began(self, id)
	preload("res://content/gigs/loans.gd").began(self, id)
	if flight: flight.began(id)   # content/flight.gd: rings, and what a flying lesson lends
	if sp.type == "land_at":
		qs.l0 = main.me().landings if main.me() else 0

func _objective_jingle(won := false):
	var audio := get_node_or_null("/root/Audio")
	if audio: audio.play_event("victory_chime" if won else "quest_complete")  # b95: the victory card's chime (was fireworks at chapter ends)

func advance(id: String):
	var s := st()
	var qs: Dictionary = s.quests[id]
	_objective_jingle(int(qs.step) + 1 >= data.quests[id].steps.size())
	_mission_lore(id, int(qs.step))
	qs.step += 1
	qs.n = 0.0
	qs.erase("via")  # b39 deliver waypoints
	var q: Dictionary = data.quests[id]
	if qs.step < q.steps.size():
		_step_begin(id)
		commit("")
		return
	var first_completion: bool = id not in s.get("story_completed", [])
	var tier := mini(int(qs.get("tier", DIFF.level(main))), DIFF.level(main))  # b39: paid at the lowest level played
	var pay := DIFF.bucks(main, int(q.reward_bucks), tier)
	# 2.61.x: after a county half paid as its own quest, only the city's half is still owed (and no second ear or Ty heart).
	var half: bool = id == TRAIL.QUEST and TRAIL.county_half_paid(s)
	if half: pay = maxi(0, pay - TRAIL.county_half_pay(s))
	_half_credit[id] = half
	_paid_bucks[id] = pay
	_paid_tier[id] = tier
	s.quests.erase(id)
	if id not in s.done: s.done.append(id)
	if id not in s.get_or_add("story_completed", []): s.story_completed.append(id)
	s.bucks += pay
	if q.unlock and q.unlock not in s.owned:
		s.owned.append(q.unlock)
	var prize: String = q.get("vehicle_reward", "") if first_completion else ""
	if prize != "" and prize not in s.owned: s.owned.append(prize)
	if first_completion and is_chapter(id): REEDY.begin(self, id, prize)  # b93: the next stop is Reedy Rides
	if first_completion: first_hour.visit.begin(id)  # after Mike's chapter home comes first
	if first_completion:
		var friendships: Dictionary = s.get_or_add("friendships", {})
		for who in givers(q):
			if half and who == q.giver: continue  # the county half already grew Ty's friendship
			friendships[who] = int(friendships.get(who, 0)) + 1
			if friends: friends.on_mission(who)  # b36: hearts (the count above stays the per-giver mission tally)
	if friends: friends.on_quest_done(id)  # b36: HOME's key after q_mike_pizza
	if main.world_missions: main.world_missions.record_completion(q)
	if q.get("story", false): spawn_npcs()
	else: refresh_npc_tags()
	commit("Mission accomplished: %s! +%d Rabbit Bucks%s" % [q.title, pay, (", unlocked " + str(q.unlock).trim_prefix("item_").trim_prefix("outfit_").trim_prefix("souvenir_").replace("_", " ")) if q.unlock else ""])
	# b33: every mission ends with the victory card (ui/mission_complete.gd); a story chapter's scene follows it.
	var chapter := Callable()
	if q.get("story", false) and main.lifestyle and not q.get("world_mission", false): chapter = main.lifestyle.celebrate.bind(q, prize)   # an errand ends with its card
	if first_completion and is_chapter(id) and not half:  # b35: every story chapter hands over a Swamp Rabbit ear (idempotent)
		get_tree().call_group("rabbit_ears", "grant", id)
		if DIFF.ear_gift(main, id, tier):  # b39: Medium / Hard chapters also bring the Ear Keeper's gift
			get_tree().call_group("rabbit_ears", "gift", id)
	# Idempotent gifts also let an older save earn newly introduced rewards on a replay.
	get_tree().call_group("rabbit_tails", "mission_gift", id)
	get_tree().call_group("rabbit_legs", "mission_gift", id)
	var extra_unlocks: Array = []
	if first_completion:
		if main.lifestyle and main.lifestyle.progression: extra_unlocks = main.lifestyle.progression.evaluate_unlocks(false)
	var guide = main.lifestyle.guide if main.get("lifestyle") and main.lifestyle else null
	if guide and guide.get("lore_notes"):
		guide.lore_notes.queue.clear()
		guide.lore_notes.current = {}
		guide.lore_notes.panel.hide()
	var cs = main.get("cutscenes")  # b34: card, then the story scene (director queue), then the reward panel
	if q.get("story", false) and main.lifestyle and cs and first_completion and cs.has_post(id):
		var life = main.lifestyle
		var panel := Callable()   # the card before the scene has named the pay, the ride and the next stop
		chapter = func(): life.director.enqueue_cutscene("post:" + id, panel)
		if id == FINAL_CHAPTER and cs.has_method("wants_finale"):  # b35: post scene, then the finale tour and credits
			chapter = func(): life.director.enqueue_cutscene("post:" + id, func(): life.director.enqueue_cutscene("finale", life._show_reward.bind(q, prize)))
	var overlay := victory()
	if overlay: overlay.celebrate(victory_entry(id, prize, first_completion, extra_unlocks), chapter)
	elif chapter.is_valid(): chapter.call_deferred()


# b32: a finished step teaches its one true Greenville fact (step "lore": title, text, source, url,
# optional lore.json "cards"). The first time, ui/lore_notes.gd shows it beside the action; it is filed
# in the save ("mission_lore") for Pause → Journal → Greenville Lore, and its cards join the Lore Log.
# No Rabbit Bucks, so reward ledgers stay exact.
func _mission_lore(id: String, index: int):
	var q: Dictionary = data.quests.get(id, {})
	if q.is_empty() or index < 0 or index >= q.steps.size(): return
	var note: Dictionary = q.steps[index].get("lore", {})
	if note.is_empty(): return
	var s := st()
	var key := "%s:%d" % [id, index]
	var seen: Array = s.get_or_add("mission_lore", [])
	var first := key not in seen
	if first: seen.append(key)
	var found: Array = s.get_or_add("found", [])
	for card in note.get("cards", []):
		if "lore:" + card not in found: found.append("lore:" + card)
	var guide = main.lifestyle.guide if main.get("lifestyle") and main.lifestyle else null
	if index >= q.steps.size() - 1: return                     # the victory card names the lore cards; full text waits in the Journal
	if q.get("world_mission", false) and index > 0: return      # an errand tells one thing aloud, the rest waits in the Journal
	if first and guide and guide.get("lore_notes"):      # a sentence of it beside the action; all of it, with its source, in the Journal
		var brief := note.duplicate()
		brief.text = preload("res://ui/info_cards.gd").opening(str(note.get("text", "")), 110)
		brief.source = ""
		guide.lore_notes.show_note(brief)

# Asked every frame while a chapter needs the whole picture: the Greenville note waits its turn.
func notes_wait():
	var guide = main.lifestyle.guide if main.get("lifestyle") and main.lifestyle else null
	if guide and guide.get("lore_notes"): guide.lore_notes.wait()

static func mission_lore_entries(save: Dictionary, quests: Dictionary) -> Array:
	var out := []
	for key in save.get("mission_lore", []):
		var id: String = str(key).get_slice(":", 0)
		var i := int(str(key).get_slice(":", 1))
		var q: Dictionary = quests.get(id, {})
		if q.is_empty() or i >= q.steps.size() or not q.steps[i].has("lore"): continue
		var note: Dictionary = q.steps[i].lore.duplicate()
		note.quest = q.title
		out.append(note)
	return out

# Event-driven steps: talk_to npc, photo place, eat_at restaurant, hang_hammock near.
func event(type: String, what: String):
	var ev := get_node_or_null("/root/Events")
	if ev:
		ev.step(type, what)
	var story_coop: Node=main.get_node_or_null("StoryCoop")
	if story_coop and story_coop.guest() and story_coop.shared(): return
	for id in st().quests.keys():
		if not data.quests.has(id) or not quest_reachable(data.quests[id]):
			continue
		var sp := step(id)
		if sp.type != type:
			continue
		if type == "photo" and sp.has("species_any"): continue # Actual capture metadata owns these steps.
		var key: String = {"talk_to": "npc", "eat_at": "business", "photo": "place", "hang_hammock": "near"}[type]
		var ok: bool = sp[key] == what or (type == "talk_to" and what in sp.get("also", []))  # 2.61.x: a pair of givers
		if type in ["photo", "hang_hammock"]:  # `what` is unused; the rider must be near the place
			var at = place(sp[key])
			ok = at != null and xz(main.me().global_position).distance_to(xz(at)) < (60.0 if type == "photo" else 400.0)
			if ok and type == "photo" and _photo() and _photo().active: ok = _photo().in_frame(photo_subject(sp))
		if ok:
			advance(id)

# What a photo step wants in the picture: "look" (a landmark, or x and z) when its place is only where she stands.
func photo_subject(sp: Dictionary):
	var look = sp.get("look")
	var at = main.ground(Vector2(look[0], look[1])) if look is Array else (place(look) if look is String else null)
	return at if at != null else place(sp.place)

func photo_captured(meta: Dictionary):
	var story_coop: Node=main.get_node_or_null("StoryCoop")
	if story_coop and story_coop.guest() and story_coop.shared(): return
	var target: Dictionary = meta.get("photo_target", {})
	var id: String = target.get("quest", "")
	if id.is_empty() or not st().quests.has(id) or not data.quests.has(id): return
	if int(st().quests[id].step) != int(target.get("step", -1)): return
	var sp := step(id)
	if sp.type != "photo" or not sp.has("species_any"): return
	var at = place(sp.place)
	if not at is Vector3 or not meta.has("x") or not meta.has("z"): return
	if Vector2(float(meta.x), float(meta.z)).distance_to(xz(at)) > float(sp.get("radius", 35.0)): return
	for species in meta.get("subjects", []):
		if species in sp.species_any:
			advance(id)
			main.msg = "Wildlife postcard accepted. " + main.msg
			return

func powerup_purchased() -> bool:
	var s := st()
	if not s.get("rabbit_powerup_purchases", []).is_empty(): return true
	# Existing purchases count; free Ear Keeper gifts do not teach shopping.
	for id in s.get("rabbit_tails", []):
		if str(id).begins_with("tail_shop_"): return true
	var shop_ears: int = s.get("rabbit_ears", []).filter(func(id): return str(id).begins_with("shop_")).size()
	return shop_ears > s.get("ear_gifts", []).size()

func describe(sp: Dictionary) -> String:
	match sp.type:
		"community_ride": return community_ride.instruction() if is_instance_valid(community_ride) else str(sp.get("label", "Prepare the community ride"))
		"trail_network": return trail_network.instruction() if is_instance_valid(trail_network) and trail_network.active() else str(sp.get("label", "Trail Network task"))
		"room_to_grow": return room_to_grow.instruction() if is_instance_valid(room_to_grow) and room_to_grow.active() else str(sp.get("label", "Room to Grow"))
		"greenville_welcome": return greenville_welcome.instruction() if is_instance_valid(greenville_welcome) and greenville_welcome.active() else str(sp.get("label", "A Greenville Welcome"))
		"district_finale": return district_finale.instruction() if is_instance_valid(district_finale) and district_finale.instruction() != "" else str(sp.get("label", "The Conference District"))  # b93
		"service", "concert", "valet": return sp.label
		"go_to": return "go to " + _name(sp.place)
		"talk_to": return "talk to " + npc(sp.npc).get("name", sp.npc)
		"photo": return "photograph " + _name(sp.place) + {"touch": " · Camera button", "pad": " (RB)", "kb": " (P)"}[preload("res://ui/input_prompts.gd").device()]
		"ride_mode_distance": return "%s %s" % [sp.mode if sp.mode != "bus" else "ride the bus", preload("res://ui/units.gd").distance(sp.meters)]
		"deliver": return "deliver the %s" % sp.item.replace("_", " ")
		"eat_at": return "eat at " + _name(sp.business)
		"hang_hammock": return "hang a hammock near " + _name(sp.near)
		"fly_through": return "fly through the rings"
		"land_at": return "land at " + _name(sp.place)
	return sp.type

var _place_names := {}
func _name(id: String) -> String:
	if _place_names.is_empty():
		for landmark in JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json")):
			_place_names[landmark.id] = landmark.name
	if id.begins_with("story:"): return story_places.get(DIFF.tier_key(main, id.trim_prefix("story:")), {}).get("name", id)
	if _place_names.has(id): return _place_names[id]
	for k in ["restaurants", "hammock_spots"]:
		if data[k].has(id):
			return data[k][id].name
	return id.replace("_", " ")

var _mission_resetting := false
var _mission_rider: Node3D

func _mission_clock(p: Node3D, dt: float):
	if p != _mission_rider:
		_mission_rider = p
		if not p.knocked.is_connected(_mission_hit): p.knocked.connect(_mission_hit)
	if _mission_resetting or DIFF.level(main) == DIFF.EASY: return
	if p.parked or ControllerUI.blocks_gameplay() or (main.cutscenes and main.cutscenes.active()): return
	for id in st().quests.keys():
		var q: Dictionary = data.quests.get(id, {})
		if q.is_empty() or q.get("untimed", false): continue
		var qs: Dictionary = st().quests[id]
		qs.elapsed = float(qs.get("elapsed", 0.0)) + dt
		if float(qs.elapsed) >= DIFF.mission_seconds(main, q):
			_retry_missions([id], "Time's up")
			return

func _mission_hit(_side: float):
	if DIFF.level(main) == DIFF.EASY or _mission_resetting or st().quests.is_empty(): return
	_retry_missions(st().quests.keys().filter(func(id): return not data.quests.get(id, {}).get("untimed", false)), "Hit by a car", true)

func _retry_current(p: Node3D, world: Node) -> bool:
	return is_instance_valid(p) and main.me() == p and is_instance_valid(world) \
		and main.get_node_or_null("World") == world and DIFF.level(main) != DIFF.EASY

func _end_retry(p: Node3D, fade: CanvasLayer):
	if is_instance_valid(fade): fade.queue_free()
	if is_instance_valid(p): p.parked = false
	_mission_resetting = false

func _retry_missions(ids: Array, reason: String, wait_for_fall := false):
	if _mission_resetting: return
	_mission_resetting = true
	var p: Node3D = main.me()
	while wait_for_fall and is_instance_valid(p) and p.knock_t > 0.0:
		await get_tree().physics_frame
	if not is_instance_valid(p) or main.me() != p or DIFF.level(main) == DIFF.EASY:
		_mission_resetting = false
		return
	ids = ids.filter(func(id): return st().quests.has(id) and data.quests.has(id))
	if ids.is_empty():
		_mission_resetting = false
		return
	p.parked = true
	var fade := preload("res://ui/cutscene_player.gd").new()
	add_child(fade)
	fade.accept_input = false
	await fade.fade_to(1.0, 0.35)
	if not is_instance_valid(p) or main.me() != p or DIFF.level(main) == DIFF.EASY:
		await fade.fade_to(0.0, 0.2)
		fade.queue_free()
		if is_instance_valid(p): p.parked = false
		_mission_resetting = false
		return
	close_talk()
	if main.world_missions:
		main.world_missions.arena.cancel()
		main.world_missions._cancel_session(false)
		main.world_missions._last_route = ""
	if main.lifestyle:
		main.lifestyle.concert_time = -1.0
		main.lifestyle.end_story_concert()
		main.lifestyle.close_panel()
	# Conversation/activity cleanup releases its own parked state. Reclaim the
	# rider before moving or streaming: input must not move the focus away from
	# the landing while this retry still owns a black screen.
	p.parked = true
	p.velocity = Vector3.ZERO
	p.speed = 0.0
	p.throttle = 0.0
	for id in ids:
		var tier := int(st().quests[id].get("tier", DIFF.level(main)))
		st().quests[id] = {"step": 0, "n": 0.0, "v": 66, "tier": tier, "elapsed": 0.0}
	var giver: String = data.quests[ids[0]].get("giver", "")
	var npc_node: Node3D = npcs.get(giver)
	var at: Vector3 = npc_node.global_position if is_instance_valid(npc_node) else story_meeting(giver)
	var returned := false
	if at.is_finite():
		var front: Vector3 = -npc_node.global_basis.z if is_instance_valid(npc_node) else Vector3.FORWARD
		var spot: Vector2 = main._travel_open_xz(xz(at + front * 3.0))
		if spot.is_finite():
			var w = main.get_node("World")
			w.terrain.stream(spot)
			var previous := p.global_position
			p.global_position = main.ground(spot)
			if p.cam: p.cam.global_position += p.global_position - previous
			p._cam_fresh = true
			w.stream_focus = spot
			w.stream([spot])
			var deadline := Time.get_ticks_msec() + 30000
			while w.ring_progress(spot, 16.0, false) < 1.0:
				await get_tree().process_frame
				if not _retry_current(p, w):
					_end_retry(p, fade)
					return
				if Time.get_ticks_msec() >= deadline:
					# Retain the known safe origin if destination collision cannot
					# finish; never leave the player behind an unbounded black fade.
					var offset: Vector3 = previous - p.global_position
					p.global_position = previous
					if p.cam: p.cam.global_position += offset
					w.stream_focus = xz(previous)
					w.stream([xz(previous)])
					break
			w.update_colliders([p.global_position])
			await get_tree().physics_frame
			if not _retry_current(p, w):
				_end_retry(p, fade)
				return
			returned = xz(p.global_position).distance_to(spot) < 1.0
			p.rotation.y = atan2(p.global_position.x - at.x, p.global_position.z - at.z)
	p.ground_for_conversation()
	p.parked = true
	last_pos = xz(p.global_position)
	for id in ids: _step_begin(id)
	commit("%s. Mission restarted at the beginning.%s" % [reason, "" if returned else " Return to the mission giver to try again."])
	await fade.fade_to(0.0, 0.35)
	_end_retry(p, fade)
	if "q_steve_concert" in ids and main.lifestyle: main.lifestyle.start_story_concert.call_deferred("q_steve_concert")
	if "q_mary_parade" in ids and main.lifestyle: main.lifestyle.choose_bike_valet.call_deferred()

func _quest_tick(p: Node3D, dt: float):
	if preload("res://ui/input_guard.gd").competition_active(main): return
	var story_coop: Node=main.get_node_or_null("StoryCoop")
	if story_coop and story_coop.guest() and story_coop.shared(): return
	_mission_clock(p, dt)
	if _mission_resetting or p.knock_t > 0.0: return
	var here := xz(p.global_position)
	var moved := 0.0 if last_pos == null else minf(here.distance_to(last_pos), 60.0 * dt)  # teleports don't count
	last_pos = here
	var mode: String = "bus" if riding else p.mode
	for id in st().quests.keys():
		if not data.quests.has(id) or not quest_reachable(data.quests[id]):
			continue
		var sp := step(id)
		var qs: Dictionary = st().quests[id]
		match sp.type:
			"go_to":
				var pk = park(sp.place)
				if pk != null and in_rings(pk.rings, here) or pk == null and place(sp.place) != null and here.distance_to(xz(place(sp.place))) < float(sp.get("radius", 20.0)) \
						and (not sp.has("level") or absf(p.global_position.y - place(sp.place).y) < float(sp.level)) \
						and p.global_position.y > place(sp.place).y + float(sp.get("above", -INF)): advance(id)  # level: in the tunnel, not on the street over it; above: up on the deck
			"ride_mode_distance":
				if mode == sp.mode:
					qs.n += moved
					if qs.n >= sp.meters: advance(id)
			"deliver":
				if FIRST_RIDE.holds(self, id, mode): continue  # b93: Mike's delivery waits for the switch to the bike
				var target: String = deliver_target(id)
				var dest = place(target)
				if dest != null and here.distance_to(xz(dest)) < 12.0:
					if float(qs.get("n", 0.0)) == 0.0:
						if FIRST_RIDE.meets(self, id, dest): continue  # Mike says hello first
						qs.n = 1.0
						qs.cargo = int(sp.get("batch_size", 1))
						_objective_jingle()
						commit("")
						main.msg = "Picked up the %s." % sp.item.replace("_", " ")   # the goal line says where to
						FIRST_RIDE.picked_up(self, id)
					elif target != sp.to:  # b39: a waypoint on the way (deliver "via", by difficulty)
						qs.via = int(qs.get("via", 0)) + 1
						_objective_jingle()
						var via_note: String = deliver_vias(id)[int(qs.via) - 1].get("note", "Waypoint reached.")
						commit("")
						main.msg = via_note
					elif id != FIRST_RIDE.QUEST or not first_hour.door.due():  # Mike's pizza waits for the doorbell
						qs.cargo = maxi(0, int(qs.get("cargo", 1)) - 1)
						advance(id)
			"land_at":
				var dest = place(sp.place)
				if dest != null and p.landings > qs.get("l0", 0) and here.distance_to(xz(dest)) < 1500.0: advance(id)

func story_marks() -> Array:
	if main.lifestyle and main.lifestyle.valet.active(): return main.lifestyle.valet.marks()  # Mary's stand: nothing to point at while she is there
	var wm = main.world_missions
	if wm:  # b93: a tracked World Mission or a live arena round owns the beacon, as it owns the card; then the chapters
		var tracked_id: String = wm.tracked_id()
		if (tracked_id != "" and not is_chapter(tracked_id)) or (wm.arena != null and wm.arena.active()):
			var tracked: Array = wm.tracked_marks()
			if not tracked.is_empty() or wm.hands.here(tracked_id): return tracked  # beside the bed or the print table nothing is left to point at
	if is_instance_valid(trail_network) and trail_network.active(): return trail_network.marks()  # b93
	if is_instance_valid(room_to_grow) and room_to_grow.active(): return room_to_grow.marks()  # b93
	if is_instance_valid(greenville_welcome) and greenville_welcome.active(): return greenville_welcome.marks()  # b93
	if is_instance_valid(district_finale) and (district_finale.active() or not district_finale.current().is_empty()): return district_finale.marks()  # b93: Knox's finale
	if wm:  # a running World Mission route
		var running: Array = wm.tracked_marks()
		if not running.is_empty(): return running
	var out := []
	var s := st()
	for id in s.quests:
		if not data.quests.has(id) or not data.quests[id].get("story", false): continue
		var sp := step(id)
		var dest = null
		if sp.type == "talk_to":
			dest = npcs[sp.npc].position if npcs.has(sp.npc) else place(npc(sp.npc).home)
		elif sp.type == "deliver": dest = deliver_point(id)
		elif sp.type == "concert": dest = npcs.steve_eager.position if npcs.has("steve_eager") else story_meeting("steve_eager")
		elif sp.has("place"): dest = place(sp.place)
		if dest != null: out.append({"xz": xz(dest), "position": dest, "label": describe(sp)})
	if out.is_empty():  # b32: an accepted side quest gets the beacon too when no story step is active
		var side := active_side_quest()
		if side != "":
			var dest = quest_destination(side)
			if dest != null: out.append({"xz": xz(dest), "position": dest, "label": describe(step(side)), "own_route": flight.flying()})
	if out.is_empty() and going_home(): return first_hour.visit.marks()
	if out.is_empty() and not REEDY.due(self):
		var nxt := next_mission()  # b35: the next chapter, in story order
		if not nxt.is_empty():
			var dest = npcs[nxt.giver].position if npcs.has(nxt.giver) else story_meeting(nxt.giver)
			if dest != null and dest.is_finite(): out.append({"xz": xz(dest), "position": dest, "label": npc(nxt.giver).name})
	return out

func mission_text() -> String:
	if main.world_missions:
		var tracked: String = main.world_missions.tracked_text()
		if tracked != "": return tracked
	if main.free_play(): return "Free Play · Explore Greenville at your own pace."
	var s := st()
	for id in s.quests:
		if data.quests.has(id) and data.quests[id].get("story", false):
			var q: Dictionary = data.quests[id]
			var sp := step(id)
			var task: String = preload("res://content/mission_briefing.gd").instruction(main, id)
			return "%s · %d/%d\n%s" % [q.title, int(s.quests[id].step) + 1, q.steps.size(), task]
	var side := active_side_quest()
	if side != "":
		var sq: Dictionary = data.quests[side]
		return "%s · %d/%d\n%s" % [sq.title, int(s.quests[side].step) + 1, sq.steps.size(), preload("res://content/mission_briefing.gd").instruction(main, side)]
	if going_home(): return first_hour.visit.text()
	if REEDY.due(self): return REEDY.text(self)  # b93
	var nxt := next_mission()
	if not nxt.is_empty():
		return ("Final chapter · " if nxt.id == FINAL_CHAPTER else "") + nxt.title + "\n" + preload("res://content/mission_briefing.gd").instruction(main, nxt.id)
	# Optional gigs are discovered by approaching their NPC, not advertised on a HUD card.
	return ""


# b32: the first accepted, reachable non-story quest (Dale's mill tour, Hollis's herons...).
func active_side_quest() -> String:
	var ids: Array = st().get("quests", {}).keys()
	var last: String = str(st().get("side", ""))
	if last in ids:
		ids.erase(last)
		ids.push_front(last)
	for id in ids:
		var q: Dictionary = data.quests.get(id, {})
		if not q.is_empty() and not q.get("story", false) and quest_reachable(q): return id
	return ""

func quest_destination(id: String):
	var sp := step(id)
	var qs: Dictionary = st().quests[id]
	match sp.type:
		"talk_to": return npcs[sp.npc].position if npcs.has(sp.npc) else place(npc(sp.npc).home)
		"deliver": return deliver_point(id)
		"eat_at": return place(sp.business)
		"hang_hammock": return place(sp.near)
		"fly_through", "land_at":
			var next = flight.goal(id)
			return next if next != null else place(sp.get("near", sp.get("place", "")))
		"ride_mode_distance": return place(sp.toward) if sp.has("toward") and not riding and not (main.trishaw and main.trishaw.riding) else null   # the way it leads anyway
	return place(sp.place) if sp.has("place") else null

func quest_log() -> String:
	var s := st()
	var out := "QUESTS (%s)\n" % preload("res://ui/input_prompts.gd").key("quest_log")
	var pf := parks_found()
	out += "Parks found %d / %d (pocket %d / %d)%s\n" % [pf[0], places.parks.size(), pf[1], places.parks.filter(func(k): return k["class"] == "pocket").size(), "  Pocket Park Hunter!" if "achievement:pocket_park_hunter" in s.flags else ""]
	for id in s.quests:
		if data.quests.has(id):
			out += "- %s: %s\n" % [data.quests[id].title, describe(step(id)) if quest_reachable(data.quests[id]) else "destination beyond current map"]
	var avail: Array = data.quests.values().filter(quest_available)
	avail.sort_custom(func(a, b): return a.get("story", false) and not b.get("story", false))
	for q in avail.slice(0, 8):
		out += "  available: %s (ask %s)\n" % [q.title, npc(q.giver).get("name", q.giver)]
	return out + "done: %d / %d" % [s.done.size(), data.quests.size()]

# --- restaurants, BCycle, hammock markers ---------------------------------------------------

static func market_menu(index: int) -> Array:
	var recipes := []
	for row in MARKET_RECIPES[index % MARKET_RECIPES.size()]:
		recipes.append({"item":row[0], "price":row[1],
			"buff":{"stat":row[2], "amount":row[3], "minutes":10}})
	return recipes

func _markers():
	var boards := preload("res://world/chalk_signs.gd").new()
	boards.name = "ChalkSigns"
	add_child(boards)
	for rid in places.restaurants:
		if rid in TERRACE.COUNTERS or rid in [PATIO.ID, "passerelle_bistro"]: continue
		var place: Dictionary = data.restaurants[rid]
		var q: Array = places.restaurants[rid]
		if rid.begins_with("food_truck_"):  # its board stands beside the hatch and goes home with the truck
			var pose: Transform3D = main.get_node("World").food_trucks[int(rid.trim_prefix("food_truck_"))][1]
			var beside := pose * Vector3(2.3, 0, -1.75)
			truck_signs[rid] = [boards.easel(main.ground(Vector2(beside.x, beside.z)), pose.basis.get_euler().y + PI / 2.0, place.name, TRUCK_KITCHEN.get(place.name, ""))]
			continue
		var yaw: float = access.restaurants[rid][2] if rid in access.restaurants else 0.0
		var model: Node3D = boards.easel(main.ground(Vector2(q[0], q[1])), yaw, place.name, place.get("cuisine", ""))
		if rid == "methodical_downtown": model.name = "MethodicalCoffee"
	for i in places.bcycle.size():
		var q: Array = access.bcycle[i]
		var dock:=main.get_node_or_null("World/bcycle_%d"%i)
		if dock:
			# Bolt the bicycle disk to the end of the rack. The ride HUD
			# supplies the station name and uses the current controller binding.
			var post:=MeshInstance3D.new()
			post.mesh=CYCLE_SIGN
			post.transform=dock.transform*Transform3D(Basis.IDENTITY,Vector3(2.706,0.,.02))
			post.visibility_range_end=80.
			add_child(post)
		else:
			_sign(q, places.bcycle[i].name + " · Rent a bike", CYCLE_SIGN, 80.0, q[2])
	for hid in places.hammock_spots:
		var q: Array = access.hammocks[hid]
		boards.hammock(main.ground(Vector2(q[0], q[1])), q[2], data.hammock_spots[hid].name)

func _sign(q: Array, text: String, mesh: Mesh, range_m: float, yaw := 0.) -> MeshInstance3D:
	var at: Vector3 = main.ground(Vector2(q[0],q[1]))
	var model: MeshInstance3D
	if mesh:
		model = MeshInstance3D.new()
		model.mesh = mesh
		model.position = at
		model.rotation.y = yaw
		model.visibility_range_end = range_m
		add_child(model)
	var l := Label3D.new()
	l.text = text
	l.position = at + Vector3.UP * 2.6
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_street_labels.add_child(sign_tag(l, minf(range_m, 17.0)))
	return model

# b93 (UI review: the Unity Park BCycle plate read as a smear of tiny text in the on-foot view): a place sign's tag is a
# plate, not a name. A long "Name · what" line at the name size was 3-4 px tall and a metre wide at 12-20 m; the plate
# stacks its parts (" · " -> lines) at 1.5x the name size, so it reads from the same distance a short name does.
const SIGN_TAG_SIZE := 60
static func sign_tag(l: Label3D, r: float) -> Label3D:
	if l.text.length() > 18:
		l.text = l.text.replace(" · ", "\n")
	floating_tag(l, r)
	style_tag(l, 0.0, true, SIGN_TAG_SIZE)
	return l

# Floating Label3D tags (sign names, NPC names, bus lines, and world_builder's landmark / placeholder names via
# floating_tag) stay out of the view until the player is close and looking at them: alpha = near (full inside
# 60% of the range, 0 at the range) x facing (0 beyond ~35 deg off the view axis, full within ~18 deg), eased
# every 0.1 s. Invisible with no player (title vista, loading, stills without a rider in front of a sign).
# style_tag dresses any Label3D like the menus (ui/menus.gd): Source Sans 3 semibold small caps, cream with a soft
# warm-brown outline, on a rounded warm-brown backing card (tag_backing.gdshader: billboarded, sized to the text,
# a thin gold inner edge) that fades with the text. Other systems' labels can call CONTENT.style_tag(l) too.
const TAG_GROUP := "floating_tag"
const TAG_SIZE := 40          # font px; world height = px * TAG_PX (0.17 m caps, the old default size, crisper)
const TAG_PX := 0.0042
const TAG_PAD := Vector2(0.2, 0.11)   # backing card padding around the text, m
const MENUS = preload("res://ui/menus.gd")
const TAG_BACK = preload("res://content/tag_backing.gdshader")
const TAG_BACK_COMPAT = preload("res://content/tag_backing_compat.gdshader")
static var _tag_font: FontVariation
static var _tag_mat: ShaderMaterial
static var _tag_quad: QuadMesh
var _tag_t := 0.0

static func tag_font() -> Font:
	if _tag_font == null:
		_tag_font = MENUS._face(MENUS.SOURCE_SANS, {"wght": 620}, 2, {"smcp": 1, "c2sc": 1})  # all small caps, text unchanged
	return _tag_font

# The theme look for a Label3D (billboarded; cream text, INK outline, backing card). a: starting alpha.
static func style_tag(l: Label3D, a := 1.0, backing := true, size := TAG_SIZE) -> Label3D:
	l.font = tag_font()
	l.font_size = size
	l.pixel_size = TAG_PX
	l.outline_size = 9
	l.modulate = Color(MENUS.TEXT, a)
	l.outline_modulate = Color(MENUS.INK, a * 0.85)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.line_spacing = 2.0
	l.render_priority = 2
	l.outline_render_priority = 1
	l.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_OFF
	# b36 (FIXES): the DOF far blur (env.gd, quality 2+, beyond 600 m) smeared tags seen against the sky, since neither
	# the letters nor the card wrote depth. An opaque depth prepass gives the letters depth; the card writes it too.
	l.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	var old := l.get_node_or_null("Backing")
	if old:
		old.free()
	if backing and l.text.strip_edges() != "" and not OS.has_feature("web"):  # web: instance uniforms are capped (4096) in Compatibility
		if _tag_mat == null:
			_tag_mat = ShaderMaterial.new()
			_tag_mat.shader = TAG_BACK
			_tag_quad = QuadMesh.new()  # unit quad, sized per instance in the shader
		var sz := tag_font().get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_CENTER, -1, size) * TAG_PX
		var q := MeshInstance3D.new()
		q.name = "Backing"
		q.mesh = _tag_quad
		var compat := RenderingServer.get_current_rendering_method() == "gl_compatibility"
		q.material_override = _tag_mat
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if compat:
			# Compatibility has a small fixed instance-uniform buffer. Hundreds
			# of distant signs must not consume the player's rendering slots.
			var material := ShaderMaterial.new()
			material.shader = TAG_BACK_COMPAT
			material.set_shader_parameter("size", sz + TAG_PAD * 2.0)
			material.set_shader_parameter("fade", a)
			q.material_override = material
		else:
			q.set_instance_shader_parameter("size", sz + TAG_PAD * 2.0)
			q.set_instance_shader_parameter("fade", a)
		q.visibility_range_end = l.visibility_range_end
		q.extra_cull_margin = 1.0
		l.add_child(q)
	return l

static func tag_alpha(l: Label3D, a: float):
	l.modulate.a = a
	l.outline_modulate.a = a * 0.85
	var b := l.get_node_or_null("Backing") as MeshInstance3D
	if b:
		if b.material_override is ShaderMaterial and b.material_override.shader == TAG_BACK_COMPAT:
			b.material_override.set_shader_parameter("fade", a)
		else:
			b.set_instance_shader_parameter("fade", a)

static func floating_tag(l: Label3D, r: float) -> Label3D:
	l.visibility_range_end = r
	style_tag(l, 0.0)
	l.no_depth_test = false
	l.set_meta("tag_r", r)
	l.add_to_group(TAG_GROUP)
	return l

func _tag(l: Label3D, r: float) -> Label3D:
	return floating_tag(l, r)

func _fade_tags(dt: float):
	_tag_t -= dt
	if not QUIET.due(_tag_t):
		return
	_tag_t = 0.1
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var at := cam.global_position
	var fw := -cam.global_transform.basis.z
	var cs = main.get("cutscenes")
	var scene_up: bool = sitting or talk.visible or (cs != null and cs.active())  # the conversation already identifies the speaker
	var rider: Node3D = main.me()
	for l: Label3D in get_tree().get_nodes_in_group(TAG_GROUP):
		var to: Vector3 = l.global_position - at
		if to.length_squared() > 3600.0 and l.modulate.a == 0.0: continue  # out of sight, as nearly all of them are
		var r: float = l.get_meta(&"tag_r", 24.0)
		var d := to.length()
		var want := 0.0
		if d < r and d > 0.01 and not scene_up:
			want = (1.0 - smoothstep(r * 0.6, r, d)) * smoothstep(0.82, 0.95, fw.dot(to / d))
			# Close enough to talk: the button at the bottom has the name, and the tag leaves the face free.
			if want > 0.0 and l.name == &"NameTag" and rider and l.get_parent().global_position.distance_squared_to(rider.global_position) < TALK_R * TALK_R: want = 0.0
		if want == 0.0 and l.modulate.a == 0.0:
			continue
		tag_alpha(l, 0.0 if scene_up else move_toward(l.modulate.a, want, 0.34))

# Bennett 2026-10-03: no parked food trucks all day; each comes out on an occasional evening
# (about 2 in 5, staggered per truck, 17:00-21:30). Festivals bring their own trucks (events/).
func food_truck_out(i: int) -> bool:
	if main.env == null or main.hour < 17.0 or main.hour >= 21.5: return false
	return posmod(int(main.env.day) * 7 + i * 3, 5) < 2

func _sync_food_trucks():
	var w: Node = main.get_node_or_null("World")
	if w == null: return
	var key := Vector3i(int(main.env.day) if main.env else -1, int(floor(main.hour * 2.0)), w.food_trucks.size())
	if key == _trucks_key and not _trucks_was.is_empty(): return
	_trucks_key = key
	var out := []
	for i in w.food_trucks.size(): out.append(food_truck_out(i))
	if out == _trucks_was: return
	_trucks_was = out
	for i in out.size():
		var node: Node = w.get_node_or_null("food_truck_%d" % i)
		if node:
			node.visible = out[i]
			for b: StaticBody3D in node.find_children("*", "StaticBody3D", true, false): b.collision_layer = 1 if out[i] else 0
		for n in truck_signs.get("food_truck_%d" % i, []):
			if is_instance_valid(n): n.visible = out[i]

# The hint and Use both check the same few doors, including mobile vendors.
# A tent's shorter reach matters when stalls are next to one another.
func _index_counters():
	_counter_blocks.clear()
	for rid in places.restaurants:
		var truck := int(str(rid).trim_prefix("food_truck_")) if str(rid).begins_with("food_truck_") else -1
		_index_door(rid, places.restaurants[rid], USE_R, truck)
	for rid in market:
		_index_door(rid, market[rid], 3.0, -1, true)

func _index_door(rid: String, entry: Array, radius: float, truck: int, stall := false):
	var q := Vector2(entry[0], entry[1])
	var min_cell := Vector2i(((q - Vector2.ONE * radius) / 16.).floor())
	var max_cell := Vector2i(((q + Vector2.ONE * radius) / 16.).floor())
	var door := {"at": q, "id": rid, "truck": truck, "stall": stall, "reach_sq": radius * radius}
	for i in range(min_cell.x, max_cell.x + 1):
		for j in range(min_cell.y, max_cell.y + 1):
			_counter_blocks.get_or_add(Vector2i(i,j), []).append(door)

func near_restaurant(pos: Vector3) -> String:
	var at := xz(pos)
	var cell := Vector2i((at / 16.).floor())
	if not _counter_blocks.has(cell): return ""
	var found := ""
	var best := INF
	var tents_open = null
	for door in _counter_blocks[cell]:
		var d := at.distance_squared_to(door.at)
		if d >= best or d >= door.reach_sq: continue
		if door.truck >= 0 and not food_truck_out(door.truck): continue
		if door.stall:
			if tents_open == null:
				var world := main.get_node_or_null("World")
				tents_open = world and world.market_tents.any(func(t): return t.visible)
			if not tents_open: continue
		best = d
		found = door.id
	return found

# Saturday Market: Saturdays (game day % 7 == 5) 8:00-12:00
func market_open() -> bool:  # Events autoload owns the calendar (saturday_market)
	var ev := get_node_or_null("/root/Events")
	return ev.is_active("saturday_market") if ev else (main.env != null and main.env.day % 7 == 5 and main.hour >= 8.0 and main.hour < 12.0)

# The café has always sold these four rides. Offer them at the window
# alongside food and gifts, only within the server's purchase radius.
const RIDES := {
	"bike":["City bike","A basket, a bell and a comfortable ride on the trail."],
	"ebike":["Reedy River e-bike","A little help on the hills."],
	"skates":["Parade skates","Cruise down Main Street on eight wheels."],
	"trishaw":["Unity Park trishaw","Bring a passenger along for the ride."],
}

func _at_window(p: Node3D) -> bool:
	return p != null and not p.parked and not p.indoors and main._flat(p.global_position, main.counter()) <= main.SHOP_RADIUS

func _ride_stock() -> Array:
	var results := []
	var owned: Array = st().get("owned",[])
	for id: String in RIDES:
		if id not in owned:
			results.append({"ride":id,"title":RIDES[id][0],"description":RIDES[id][1],"price":main.PRICES[id],
				"pending":WALLET.pending(main, "ride/" + id), "locked":id == "ebike" and "bike" not in owned})
	return results

func _buy_ride(id: String) -> bool:
	if not RIDES.has(id) or not _at_window(main.me()): return false
	if not main.reserve_order("ride/" + id, int(main.PRICES[id])): return false
	main.buy.rpc_id(1,id)
	return true

func open_menu(rid: String):
	if not data.restaurants.has(rid): return
	if not multiplayer.is_server() and not main._guest_progress.updated.is_connected(_refresh_counter):
		main._guest_progress.updated.connect(_refresh_counter)
	var gifts: Array = friends.shop_gifts(rid) if friends else []
	var bag: Dictionary = friends.bag() if friends else {}
	var stock := _ride_stock() if rid == PATIO.ID and _at_window(main.me()) else []
	var job := {}
	if rid==PATIO.ID and main.at_bakery(main.me()):
		var cancel:bool=not main.bakery.is_empty()
		if cancel or main.bakery_available(multiplayer.get_unique_id()):
			job={"job":true,"pay":main.DELIVERY_BUCKS,"cancel":cancel,"timed":main.bakery_timed(),
				"hint":"Keep what you’ve earned." if cancel else
					"Earn %d Rabbit Bucks per stop."%main.DELIVERY_BUCKS}
	menu.open(data.restaurants[rid], gifts, bag, WALLET.available(main, st()), _order_at.bind(rid), stock, _buy_ride,job,_take_bag)

func _refresh_counter():
	if is_instance_valid(menu) and menu.visible:
		menu.update_balance(WALLET.available(main, st()), _ride_stock())

func _take_bag(cancel:bool) -> bool:
	if not main.at_bakery(main.me()): return false
	main.bakery_run.rpc_id(1,cancel)
	return true

func _order_at(index: int, gift_id: String, rid: String) -> bool:
	if not gift_id.is_empty(): return friends != null and friends.buy_gift(gift_id)
	return buy(rid,index)

# stamina: restore amount points (of 100) now + double regen; speed: +amount% top speed; both BUFF_S.
func buy(rid: String, i: int) -> bool:
	var s := st()
	var it: Dictionary = data.restaurants[rid].menu[i]
	var p: Node3D = main.me()
	if WALLET.available(main, s) < it.price:
		main.msg = "Need %d Rabbit Bucks." % it.price
		return false
	WALLET.adjust(main, s, -int(it.price))
	if it.buff.stat == "speed":
		p.speed_mult = 1.0 + it.buff.amount / 100.0
	else:
		p.stamina = minf(1.0, p.stamina + it.buff.amount / 100.0)
		p.regen_mult = 2.0
	buff_until = main.clock + BUFF_S
	var perk := "+%d%% top speed" % it.buff.amount if it.buff.stat=="speed" else "Double stamina recovery"
	commit("%s  ·  %s for 3 minutes" % [it.item, perk])
	event("eat_at", rid)
	if main.lifestyle and main.lifestyle.progression: main.lifestyle.progression.on_food(rid, String(it.item))
	var ix := get_node_or_null("/root/Interact")
	if ix and ix.get("explore") and ix.explore.get("minigames"):
		ix.explore.minigames.notify_purchase(rid, String(it.item))
	return true

func near_bcycle(pos: Vector3) -> String:
	for b in places.bcycle:
		if xz(pos).distance_to(Vector2(b.xz[0], b.xz[1])) < USE_R:
			return b.name
	return ""

func rent(p: Node3D):
	rental_until = 0.0
	if main.save.get("bcycle_rented", false):
		main.save.bcycle_rented = false
		if is_instance_valid(rented_bike): rented_bike.visible = true
		rented_bike = null
		main._apply_play(p)
		if p.mode not in p.allowed: p.mode = "walk"
		main.save_time()
		main.msg = "BCycle returned. Thanks for riding!"
		return
	main.save.bcycle_rented = true
	for dock in main.get_node("World").bcycle_docks:
		if dock[0].distance_to(xz(p.global_position)) < USE_R + 2.0:
			for bike in dock[1]:
				if bike.visible:
					bike.visible = false
					rented_bike = bike
					break
			break
	main._apply_play(p)
	p.mode = "ebike"
	main.save_time()
	main.msg = "BCycle e-bike rented · No time limit. Return at any station."

# --- hammock -------------------------------------------------------------------------------

func nearest_tree(pos: Vector3, r: float):
	var best = null
	var w := main.get_node("World")
	for i in (w.trees_near(xz(pos), r) if w.has_method("trees_near") else range(w.tree_spots.size())):  # 64 m grid (perf round)
		var t: Vector2 = w.tree_spots[i]
		if t.distance_to(xz(pos)) < r and (best == null or t.distance_to(xz(pos)) < best.distance_to(xz(pos))):
			best = t
	return best

func near_spot(pos: Vector3) -> String:
	for hid in places.hammock_spots:
		if xz(pos).distance_to(Vector2(places.hammock_spots[hid][0], places.hammock_spots[hid][1])) < 10.0:
			return hid
	return ""

func tree_use(p: Node3D) -> bool:
	if preload("res://ui/input_guard.gd").competition_active(main): return false
	var t = nearest_tree(p.global_position, 2.5)
	if t == null:
		return false
	var ia := get_node_or_null("/root/Interact")
	if ia and ia.enabled and ia.world and ia.touch and tree_a == null:  # interact/: shake the tree (leaves, squirrel, a nut once a day)
		ia.touch.shake(main.get_node("World").tree_spots.find(t))
	if tree_a == null or tree_a == t:
		tree_a = t
		main.msg = "Hammock: now F at a second tree 10 to 20 ft away."
	elif tree_a.distance_to(t) >= 3.0 and tree_a.distance_to(t) <= 6.0:
		hang(p, tree_a, t, "")
		tree_a = null
	else:
		main.msg = "Those trees are %s apart; the hammock needs 10 to 20 ft." % preload("res://ui/units.gd").feet(tree_a.distance_to(t))
		tree_a = t
	return true

# Everything sittable: world.seats (benches, picnic tables, park and porch swings: world_builder SEAT_MARKS) plus the
# `seat*` empties of placed landmarks (world.anchors, e.g. Sirrine Stadium's home and away seats). Trailhead kiosks
# carry only a read_point (no bench) in the Codex catalog.
func seats() -> Array:
	var wb: Node3D = main.get_node("World")
	if _seat_count != wb.seats.size() or _seat_anchors != wb.anchors.size():
		_seat_anchors = wb.anchors.size()
		_seat_count = wb.seats.size()
		_seats.clear()
		if patio: _seats.append_array(patio.riders)
		if is_instance_valid(_meeting_places): _seats.append_array(_meeting_places.seats)
		for seat in wb.seats:
			_seats.append([seat[0], seat[1], "bench"])
		for id in wb.anchors:
			for k in wb.anchors[id]:
				if String(k).begins_with("seat"):
					var yaw: float = main.lmx[id].basis.get_euler().y if main.lmx.has(id) else 0.0
					_seats.append([wb.anchors[id][k], yaw, _name(id)])
	return _seats

# Up from any seat (bench, patio, hammock): interact/sit.gd calls this on any key; F comes here through use().
func stand_up(p: Node3D):
	if is_instance_valid(_breakfast): _breakfast.hide()
	if not hammock.is_empty():
		get_up(p)
	if park_swing>=0:
		if is_instance_valid(_meeting_places):
			_meeting_places.logan.swing(p,park_swing,0.)
			_meeting_places.logan.stop()
		park_swing = -1
	if porch_rocker>=0:
		var cottage := main.get_node_or_null("Home")
		if cottage: cottage.stop_rocking()
		porch_rocker = -1
		p.global_basis = Basis(Vector3.UP,p.global_basis.get_euler().y)
	sitting = false
	seat_kind = ""
	seat_name = ""
	p.parked = false
	p.hold_clip = ""
	# Stand back on the sidewalk alongside the chair. A bicycle or a cargo
	# trailer must not reappear wedged between a tabletop and the seat back.
	if _seat_return_pos.is_finite() and p.global_position.distance_squared_to(_seat_return_pos)<4.:
		p.global_position = _seat_return_pos
		p.rotation.y = _seat_return_yaw
		if p.mode=="walk" and _seat_return_mode!="": p.mode = _seat_return_mode
		p.reset_physics_interpolation()
	_seat_return_mode = ""
	_seat_return_pos = Vector3.INF

func hang(p: Node3D, a: Vector2, b: Vector2, text: String):
	# Codex hammock.glb: spans local X, attach_a/b at (-+2, 1.1, 0), origin = lowest cloth point. Root 0.65 m up
	# (anchors at 1.75 m on the trunks), X scaled to the pair distance / 4, rider root at local (0, -0.29, 0)
	# yawed +90 deg. Fallback: a cloth box.
	var mid: Vector3 = main.ground((a + b) / 2)
	var yaw := -(b - a).angle()
	var cloth: Node3D
	if ResourceLoader.exists(HAMMOCK):
		cloth = load(HAMMOCK).instantiate()
		cloth.scale.x = a.distance_to(b) / 4.0  # ponytail: cloth-colonly scales with it (non-uniform physics scale)
	else:
		cloth = MeshInstance3D.new()
		cloth.mesh = BoxMesh.new()
		cloth.mesh.size = Vector3(a.distance_to(b), 0.05, 1.0)
		cloth.material_override = StandardMaterial3D.new()
		cloth.material_override.albedo_color = Color("#D9B78C")
	cloth.position = mid + Vector3.UP * 0.65
	cloth.rotation.y = yaw
	add_child(cloth)
	p.parked = true
	p.velocity = Vector3.ZERO
	p.global_position = cloth.position + Vector3.DOWN * 0.29
	p.rotation.y = yaw + PI / 2
	p.hold_clip = "lie"
	p.stamina = 1.0
	hammock = {"cloth": cloth}
	seat_kind = "hammock"
	seat_name = "hammock"
	_street_labels.visible = false   # its own name plate hung before the lens
	main.msg = text if text else tip()
	event("hang_hammock", "")

# H (input action `hammock`, touch button): the hammock on demand. Packs up if one is out; else hangs one between the
# best tree pair (3 to 6 m apart, both within HAMMOCK_R of the rider), else pitches a free-standing two-post hammock
# in front of the rider on flat ground. Rest = hang() (one hour passes, tip, hang_hammock event).
const HAMMOCK_R := 15.0
var _got_up_frame := -10

func hammock_key(p: Node3D) -> bool:
	if not hammock.is_empty():
		get_up(p)
		return true
	if Engine.get_process_frames() - _got_up_frame < 3:
		return true  # the same H that stood the rider up (interact/sit.gd) must not pitch a fresh one
	if p.mode != "walk" or (p.get("parked") and not sitting) or riding:
		return false
	if sitting:
		return false
	var pair: Array = _best_tree_pair(p.global_position)
	if not pair.is_empty():
		hang(p, pair[0], pair[1], "")
		return true
	var f := Vector2(-p.global_basis.z.x, -p.global_basis.z.z).normalized()
	var side := Vector2(-f.y, f.x)
	var c: Vector2 = xz(p.global_position) + f * 2.5
	var a: Vector2 = c - side * 2.0
	var b: Vector2 = c + side * 2.0
	var wb: Node3D = main.get_node("World")
	var ya: float = main.ground(a).y
	var yb: float = main.ground(b).y
	var yc: float = main.ground(c).y
	if absf(ya - yb) > 0.6 or absf(ya - yc) > 0.6 or not wb._poly_at(c).is_empty():
		main.msg = "No flat spot for a hammock here."
		return true
	hang(p, a, b, "")
	if not hammock.is_empty():
		_add_hammock_posts(hammock.cloth, ya - main.ground(c).y)
	return true

# Playtest: hammock controls (touch button) show only next to trees: a valid pair within HAMMOCK_SHOW_R of the rider,
# or a hammock already up (to pack it). H still works anywhere (free-standing fallback) but nothing prompts for it.
# Cached 0.3 s so the touch layer can poll it every frame.
const HAMMOCK_SHOW_R := 6.0
var _hnear_t := -1.0
var _hnear := false
func hammock_near(p: Node3D) -> bool:
	if not hammock.is_empty():
		return true
	if p == null or p.get("mode") != "walk" or sitting or riding or p.get("parked") or main == null:
		return false
	var now := Time.get_ticks_msec() / 1000.0
	if now - _hnear_t > 0.3:
		_hnear_t = now
		_hnear = not _best_tree_pair(p.global_position, HAMMOCK_SHOW_R).is_empty()
	return _hnear

func _best_tree_pair(pos: Vector3, reach := HAMMOCK_R) -> Array:
	var wb: Node3D = main.get_node("World")
	var here := xz(pos)
	var ids: Array = []
	for i in (wb.trees_near(here, reach) if wb.has_method("trees_near") else range(wb.tree_spots.size())):
		if wb.tree_spots[i].distance_to(here) < reach:
			ids.append(wb.tree_spots[i])
	var best := []
	var best_d := INF
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var d: float = ids[i].distance_to(ids[j])
			if d < 3.0 or d > 6.0:
				continue
			var md: float = ((ids[i] + ids[j]) / 2.0).distance_to(here)
			if md < best_d and absf(main.ground(ids[i]).y - main.ground(ids[j]).y) < 1.2:
				best_d = md
				best = [ids[i], ids[j]]
	return best

func _add_hammock_posts(cloth: Node3D, _drop: float) -> void:
	# hammock.glb spans local X with its attach points at (+-2, 1.1, 0) and the cloth root 0.65 m up.
	for sx in [-2.0, 2.0]:
		var post: Node3D = preload("res://content/gigs/parcels.gd").model("post")
		post.position = Vector3(sx, 0, 0)
		if sx < 0.0: post.rotation.y = PI   # both lean outwards
		cloth.add_child(post)

func get_up(p: Node3D):
	_got_up_frame = Engine.get_process_frames()
	hammock.cloth.queue_free()
	hammock = {}
	_street_labels.visible = not menu.visible
	seat_kind = ""
	p.parked = false
	p.hold_clip = ""
	p.global_position += Vector3(1.5, 0.8, 0)

# --- buses ---------------------------------------------------------------------------------

func _bus_bone_cache(skel: Skeleton3D) -> Dictionary:
	var cache := {"wheels": [], "steer": [], "doors": []}
	if skel == null: return cache
	for group in [["wheels", ["wheel_front_L", "wheel_front_R", "wheel_rear_L", "wheel_rear_R"]],
			["steer", ["steer_front_L", "steer_front_R"]],
			["doors", ["door_front", "door_rear"]]]:
		for bone: String in group[1]:
			var i := skel.find_bone(bone)
			if i >= 0:
				cache[group[0]].append([i, skel.get_bone_rest(i).basis.get_rotation_quaternion()])
	return cache

func _bus_build_route_head(r: Dictionary) -> Dictionary:
	var pts := PackedVector2Array()
	pts.resize(r.pts.size())
	for i in r.pts.size():
		pts[i] = Vector2(r.pts[i][0], r.pts[i][1])
	var cum := PackedFloat32Array([0.0])
	for i in pts.size() - 1:
		cum.append(cum[i] + pts[i].distance_to(pts[i + 1]))
	var node := Node3D.new()
	node.name = "bus_" + r.id
	var skel: Skeleton3D = null
	if ResourceLoader.exists(BUS):  # Codex greenlink_bus.glb: wheel_*/steer_front_*/door_* bones
		var g: Node3D = load(BUS).instantiate()
		node.add_child(g)
		var sk := g.find_children("*", "Skeleton3D", true, false)
		skel = sk.front() if sk else null
	else:
		var m := MeshInstance3D.new()  # box bus fallback
		m.mesh = BoxMesh.new()
		m.mesh.size = Vector3(2.6, 3.2, 12.0)
		m.position.y = 1.7
		m.material_override = StandardMaterial3D.new()
		m.material_override.albedo_color = Color(r.color)
		node.add_child(m)
	add_child(node)
	var lights := Node3D.new()  # headlights + cabin glow, night only (emissive placeholders until Codex's map)
	lights.name = "night_lights"
	lights.visible = false
	for x in [-0.9, 0.9]:
		var hl := MeshInstance3D.new()
		hl.mesh = SphereMesh.new()
		hl.mesh.radius = 0.14
		hl.mesh.height = 0.28
		hl.position = Vector3(x, 0.85, -6.6)
		hl.material_override = BUS_LAMP
		lights.add_child(hl)
	var cabin := MeshInstance3D.new()
	cabin.mesh = BoxMesh.new()
	cabin.mesh.size = Vector3(2.3, 0.9, 10.5)
	cabin.position = Vector3(0, 2.0, -0.4)
	cabin.material_override = BUS_CABIN
	lights.add_child(cabin)
	node.add_child(lights)
	var em := []  # Codex bus emissive (head/tail lights, destination sign): driven by env.night
	if skel and TexAlias.exists(BUS.get_basename() + "_emissive.png"):
		for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			var src := mi.get_active_material(0) as BaseMaterial3D
			if src and mi.get_parent() != lights:
				var m: BaseMaterial3D = src.duplicate()
				m.set_meta("base_e", src.emission_energy_multiplier if src.emission_enabled else 2.0)
				m.emission_enabled = true
				m.emission_texture = TexAlias.tex(BUS.get_basename() + "_emissive.png")
				m.emission_energy_multiplier = 0.0
				mi.material_override = m
				em.append(m)
		lights.queue_free()  # no placeholder spheres
		lights = Node3D.new()
		node.add_child(lights)
	return {"node": node, "route": r, "pts": pts, "cum": cum, "s": 0.0, "pause": 0.0, "next": 0, "skel": skel, "bones": _bus_bone_cache(skel), "stop_xz": [], "steer": 0.0, "door_angle": 0.0, "lights": lights, "em": em, "vis_t": 99.0}

func _bus_add_stop(entry: Dictionary, stop_idx: int) -> void:
	var r: Dictionary = entry.route
	var pts: PackedVector2Array = entry.pts
	var cum: PackedFloat32Array = entry.cum
	var s: Array = r.stops[stop_idx]
	# Shared stops use one curbside sign with the route colors and stop ID.
	var stop_at: Array = _pt(pts, cum, s[0])
	var stop_i := clampi(cum.bsearch(float(s[0])) - 1, 0, pts.size() - 2)
	var along: Vector2 = (pts[stop_i + 1] - pts[stop_i]).normalized()
	var side := Vector2(-along.y, along.x)
	var curb := Vector2(stop_at[0], stop_at[1]) + side * 5.5
	var key := "%s_%d" % [r.id, stop_idx]
	var row: Array = access.stops.get(key, [])
	# Multiple routes serving the same curb use a single plate. Each trip
	# keeps its own timetable and can be joined at this physical stop.
	var shared := row.size() == 1
	if shared: row = access.stops[row[0]]
	var at := Vector2(row[0],row[1]) if row else curb
	if at.distance_squared_to(curb) > 64.:
		entry.get_or_add("terminal_bays",{})[stop_idx] = curb
	if not shared:
		_bus_stop_sign(r.id, stop_idx, main.ground(at), -side, row[3] if row else [r.id])
	entry.stop_xz.append(at)

func _buses():
	for r in places.routes:
		var entry := _bus_build_route_head(r)
		for stop_idx in r.stops.size():
			_bus_add_stop(entry, stop_idx)
		buses.append(entry)

func _buses_async():
	var slice_us := Time.get_ticks_usec() + 10000
	for r in places.routes:
		if not is_inside_tree(): return
		var entry := _bus_build_route_head(r)
		buses.append(entry)
		for stop_idx in r.stops.size():
			_bus_add_stop(entry, stop_idx)
			if Time.get_ticks_usec() >= slice_us:
				await get_tree().process_frame
				if not is_inside_tree(): return
				slice_us = Time.get_ticks_usec() + 10000
		if Time.get_ticks_usec() >= slice_us:
			await get_tree().process_frame
			if not is_inside_tree(): return
			slice_us = Time.get_ticks_usec() + 10000

func _bus_stop_sign(route_id: String, stop_idx: int, at: Vector3, toward_road: Vector2, routes: Array) -> void:
	var sign := GREENLINK_STOPS.build_stop(main, route_id, stop_idx, at, toward_road, routes)
	add_child(sign)
	stop_signs.append(sign)

func _sync_stop_quality() -> void:
	var tier: String = main.env.quality if main.env else main.ENV.load_quality()
	if tier == _stop_quality: return
	_stop_quality = tier
	# At 720p the 0.6 m plate is only a few pixels high at 120 m; the
	# lettering stops being legible much sooner. Keep both fully visible near
	# the rider, and restore the uncapped range when quality changes live.
	var ranges := GREENLINK_STOPS.apply_quality(stop_signs, tier)
	print("CONTENT bus stops tier=%s roots=%d physical_range=%.0fm text_range=%.0fm" % [
		tier, stop_signs.size(), float(ranges.parts_range), float(ranges.text_range)])

func _pt(pts: PackedVector2Array, cum: PackedFloat32Array, s: float) -> Array:
	var i := clampi(cum.bsearch(s) - 1, 0, pts.size() - 2)
	var u := clampf((s - cum[i]) / maxf(cum[i + 1] - cum[i], 0.001), 0, 1)
	var v := pts[i].lerp(pts[i + 1], u)
	return [v.x, v.y]

# Closed streets pause service outside the crowd, including visible and occupied buses.
const SERVICE_CLOSURE = preload("res://crowd/service_closure.gd")
const BUS_SPAN_PAD := 7.0   # m: route sampled every 5 m, so pad the closed spans
var _bus_ev_hooked := false

func _bus_events() -> Node:  # by the main loop, so a stub content outside the tree (checks) finds it too
	var ml := Engine.get_main_loop()
	return (ml as SceneTree).root.get_node_or_null("Events") if ml is SceneTree else null

func _bus_closure_hook():
	if _bus_ev_hooked:
		return
	var ev := _bus_events()
	if ev != null and ev.has_signal("closure_changed"):
		_bus_ev_hooked = true
		ev.closure_changed.connect(func(_p): _bus_recompute_closures())
		_bus_recompute_closures()

func _bus_recompute_closures():
	var ev := _bus_events()
	var shut: bool = ev != null and "closed" in ev and not ev.closed.is_empty()
	for b in buses:
		var spans := []
		if shut:
			var s0 := -1.0
			var s := 0.0
			var end: float = b.cum[-1]
			while s <= end + 5.0:
				var q := _pt(b.pts, b.cum, minf(s, end))
				var now: bool = ev.is_road_closed(Vector2(q[0], q[1]), ev.CLOSE_MARGIN + BUS_SPAN_PAD)
				if now and s0 < 0.0:
					s0 = s
				elif not now and s0 >= 0.0:
					spans.append([s0, s])
					s0 = -1.0
				s += 5.0
			if s0 >= 0.0:
				spans.append([s0, end + 1.0])
		b["spans"] = spans
		_bus_apply_closure(b,0.0)

func bus_span_at(b: Dictionary, s: float) -> bool:
	for sp in b.get("spans", []):
		if s >= sp[0] and s <= sp[1]:
			return true
	return false

func bus_stop_closed(b: Dictionary, stop_idx: int) -> bool:  # This stop has no service until its closed street reopens.
	return bus_span_at(b, float(b.route.stops[stop_idx][0]))

func _bus_hold_valid(at: Vector2) -> bool:
	if not main.ground(at).is_finite(): return false
	var world := main.get_node_or_null("World")
	if world and world.has_method("_free_spot"):
		for offset in [Vector2.ZERO,Vector2(7,0),Vector2(-7,0),Vector2(0,7),Vector2(0,-7),Vector2(5,5),Vector2(5,-5),Vector2(-5,5),Vector2(-5,-5)]:
			if not world._free_spot(at+offset,false): return false
	return true

func _bus_apply_closure(b: Dictionary, distance: float) -> bool:
	var was_held: bool = b.get("closure_held",false)
	var decision: Dictionary = SERVICE_CLOSURE.advance(b.s,distance,b.cum[-1],b.get("spans",[]),was_held)
	b.closure_held = decision.held
	if decision.held:
		if not is_equal_approx(b.s,float(decision.s)): b.next = SERVICE_CLOSURE.next_stop(b.route.stops,decision.s)
		b.s = decision.s
		b.pause = BUS_PAUSE # Opens doors and honors an already requested alight.
		var q := _pt(b.pts,b.cum,b.s)
		var at := Vector2(q[0],q[1])
		if decision.off_route:
			var existing: Vector2=b.get("closure_xz",Vector2.INF)
			var events := _bus_events()
			if existing.is_finite() and (events==null or not events.is_road_closed(existing,17.0)): at=existing
			else: at = SERVICE_CLOSURE.safe_point(events,at,17.0,_bus_hold_valid,b.get("stop_xz",[]))
			if not at.is_finite(): at = Vector2(b.node.position.x,b.node.position.z)
		b.closure_xz = at
		b.node.position = _ground_cached(b.node,at)
		if not was_held and riding == b: main.msg = "Bus service paused for a closed street. You can get off here; service resumes when it reopens."
	elif was_held:
		b.erase("closure_xz")
		b.pause = 0.0
		if riding == b: main.msg = "The street is open. Bus service is resuming."
	return decision.held

func _bus_tick(step_dt: float):
	_bus_closure_hook()
	var who: Node3D = main.me()
	var rider_pos: Vector3 = who.global_position if who else Vector3.INF
	var companion: Node = who.get("river_ride") if who else null
	var lights_on: bool = main.env != null and main.env.night > 0.2
	for b in buses:
		# Farther than 250 m from the rider a bus drives in five steps a second instead of thirty.
		var dt: float = step_dt + float(b.get("vis_t", 0.0))
		if dt < 0.2 and b != riding and rider_pos.is_finite() and b.node.position.distance_squared_to(rider_pos) > 62500.0:
			b.vis_t = dt
			continue
		b.vis_t = 0.0
		var stops: Array = b.route.stops
		b.node.visible = true
		var distance: float=BUS_V*dt if b.pause<=0.0 else 0.0
		if b.next<stops.size() and float(stops[b.next][0])>b.s: distance=minf(distance,float(stops[b.next][0])-b.s)
		var held := _bus_apply_closure(b,distance)
		if not held and distance>0. and companion and companion.hold_bus(b.node):
			# Pause before the crosswalk, with doors shut and the stop
			# sequence intact. A bus already crossing always clears first.
			continue
		if held:
			pass
		elif b.pause > 0.0:
			b.pause = maxf(0.0,b.pause-dt)
		else:
			b.s += BUS_V * dt
			if b.next < stops.size() and b.s >= stops[b.next][0]:
				b.s = stops[b.next][0]
				b.pause = BUS_PAUSE
				b.next += 1
			if b.s >= b.cum[-1]:
				b.s = 0.0
				b.next = 0
		# The single hinged panel has a real front-jamb pivot. Keep its swing
		# shallow and ease it in/out so it stays visually attached at stops.
		b.door_angle = move_toward(float(b.door_angle), 0.65 if b.pause > 0.5 else 0.0, dt * 1.8)
		b.steer = steer_angle(b)
		if b.skel and b.get("near", true):  # wheels / doors only where someone can see them (_anim_cull)
			_bus_pose(b)
		if b.lights.visible != lights_on:
			b.lights.visible = lights_on
		var q := _pt(b.pts, b.cum, b.s)
		var ahead := _pt(b.pts, b.cum, minf(b.s + 3.0, b.cum[-1]))
		var dx: float = ahead[0] - q[0]
		var dz: float = ahead[1] - q[1]
		b.node.position = _ground_cached(b.node,b.get("closure_xz",Vector2(q[0],q[1])),false,Vector2(dx,dz))
		if dx * dx + dz * dz > 0.01:
			b.node.rotation.y = atan2(-dx, -dz)

# Wheels spin on local Y by -distance / radius; doors (local Y hinge, + opens outward) open while stopped.
func _bus_pose(b: Dictionary):
	var sk: Skeleton3D = b.skel
	var bones: Dictionary = b.get("bones", {})
	if bones.is_empty():
		bones = _bus_bone_cache(sk)
		b.bones = bones
	var q_wheel := Quaternion(Vector3.UP, -b.s / BUS_WHEEL_R)
	for entry in bones.wheels:
		sk.set_bone_pose_rotation(entry[0], entry[1] * q_wheel)
	var q_steer := Quaternion(Vector3.UP, b.steer)
	for entry in bones.steer:
		sk.set_bone_pose_rotation(entry[0], entry[1] * q_steer)
	var q_door := Quaternion(Vector3.UP, float(b.door_angle))  # closed for the last 0.5 s before departure
	for entry in bones.doors:
		sk.set_bone_pose_rotation(entry[0], entry[1] * q_door)

# Front-wheel angle from path curvature: heading change over the next 8 m, bicycle model with a 6 m
# wheelbase, clamped to 35 degrees. Positive = left (local Y).
func steer_angle(b: Dictionary) -> float:
	var q0 := _pt(b.pts, b.cum, b.s)
	var q1 := _pt(b.pts, b.cum, minf(b.s + 4.0, b.cum[-1]))
	var q2 := _pt(b.pts, b.cum, minf(b.s + 8.0, b.cum[-1]))
	var h1 := atan2(q1[0] - q0[0], -(q1[1] - q0[1]))
	var h2 := atan2(q2[0] - q1[0], -(q2[1] - q1[1]))
	var k := wrapf(h1 - h2, -PI, PI) / 4.0  # rad per m, positive turning left (heading measured clockwise)
	return clampf(atan(6.0 * k), -deg_to_rad(35.0), deg_to_rad(35.0))

func bus_at(pos: Vector3):
	var best = null
	var bd := BUS_BOARD_R
	for b in buses:
		if b.pause > 0.0 and b.node.visible:
			if absf(pos.y-b.node.global_position.y)>2.0: continue
			var d := bus_dist(b, pos)
			if d < bd:
				bd = d
				best = b
	return best

# Metres from a point to the edge of a bus's footprint (0 inside it).
func bus_dist(b: Dictionary, pos: Vector3) -> float:
	var l: Vector3 = b.node.global_transform.affine_inverse() * pos
	return Vector2(maxf(absf(l.x) - BUS_HALF.x, 0.0), maxf(absf(l.z) - BUS_HALF.y, 0.0)).length()

# Bus footprints within `r` m of a point, for the rider's collision (player.gd _bus_push): [[centre xz, yaw, half]].
# The buses are streamed visuals with no physics body, like the crowd's cars (Crowd.push_out has no bus in it).
func bus_footprints(at: Vector2, r: float) -> Array:
	var out := []
	for b in buses:
		var n: Node3D = b.node
		var c := Vector2(n.position.x, n.position.z)
		if n.visible and c.distance_to(at) < r + BUS_HALF.length():
			out.append([c, n.rotation.y, BUS_HALF, n.global_position.y])
	return out

# Greenlink stop within `r` m: [bus route dict, stop index, stop xz] or [].
func stop_near(pos: Vector3, r: float) -> Array:
	var here := xz(pos)
	var best := r*r
	var result := []
	for b in buses:
		var sx: Array = b.get("stop_xz", [])
		for i in sx.size():
			var d: float = sx[i].distance_squared_to(here)
			if d < best:
				best = d
				result = [b,i,sx[i]]
		# The transfer center's pole can be several bays from the bus.
		for i in b.get("terminal_bays", {}):
			var d: float = b.terminal_bays[i].distance_squared_to(here)
			if d < best:
				best = d
				result = [b,i,sx[i]]
	return result

# E (interact): beside a stopped bus or at a Greenlink stop, get on; aboard, get off (now at a stop, else at the next one).
# true = handled. F does the same through use().
func bus_key(p: Node3D) -> bool:
	if talk.visible or menu.visible or (_photo() and _photo().active):
		return false
	if riding:
		if riding.pause > 0.0:
			alight(p)
		else:
			alight_next = true
			main.msg = "Getting off at the next stop."
		return true
	if not hammock.is_empty() or sitting or p.get("parked") or p.mode != "walk":
		return false
	var b = bus_at(p.global_position)
	if b:
		board(p, b)
		return true
	var st := stop_near(p.global_position, 9.0)
	if st.is_empty():
		return false
	var sb: Dictionary = st[0]
	if bus_stop_closed(sb, st[1]):
		var ev := _bus_events()
		var what: String = ev.closure_name(st[2]) if ev != null and ev.has_method("closure_name") else ""
		main.msg = "Greenlink %s stop. Service paused: the street is closed%s. Buses wait outside until it reopens." % [sb.route.id, (" for " + what) if what != "" else ""]
		return true
	var held_route := false
	var eta := INF  # seconds until the nearest bus of this route reaches the stop
	var stop_s: float = float(sb.route.stops[st[1]][0])
	for o in buses:
		if o.route.id == sb.route.id:
			if o.get("closure_held",false):
				held_route = true
				continue
			var d: float = stop_s - o.s
			if d < 0.0:
				d += o.cum[-1]
			eta = minf(eta, d / BUS_V + maxf(0.0, o.pause))
	main.msg = "Greenlink %s stop. %s" % [sb.route.id, ("Next bus in about %d s. Walk up to it when it stops." % int(eta)) if eta < INF else "Service paused until the street reopens." if held_route else "No bus running."]
	return true

func board(p: Node3D, b: Dictionary) -> bool:
	if b.get("closure_held",false):
		main.msg = "Service paused for a closed street. Please wait until it reopens."
		return false
	riding = b
	alight_next = false
	p.parked = true
	p.visual.visible = false
	main.msg = "Aboard Greenlink %s %s. You can get off at any stop." % [b.route.id, b.route.name]
	return true

func alight(p: Node3D):
	p.global_position = riding.node.global_transform * (BUS_BOARD + Vector3(0.8, 0.9, 0))
	p.parked = false
	p.visual.visible = true
	riding = null
	main.msg = "Off the bus."

# --- photo mode (ui/photo_mode.gd; this is the compat entry events / checks use) ----------------------------

func _photo() -> Node:
	var ix := get_node_or_null("/root/Interact")
	return ix.explore.photo if ix and ix.get("explore") and ix.explore.photo else null

# First call: into photo mode. Second: a legacy snapshot to user://photos (quests, events and the shutter sound count
# `photos`), then out with the HUD back at once. The P key goes straight to photo mode, where Enter saves a postcard.
func toggle_photo(_p: Node3D):
	var ph := _photo()
	if ph == null:
		return
	if not ph.active:
		ph.enter()
	else:
		await snap()
		ph.exit(true)

func _hud(on: bool):
	for c in main.get_children():
		if c is CanvasLayer:
			c.visible = on

# Saves user://photos/photo_<timestamp>.png; headless has no framebuffer, so a 64x36 placeholder there.
func snap() -> String:
	await get_tree().process_frame  # not frame_post_draw: it never fires on the headless dummy renderer
	var img: Image = get_viewport().get_texture().get_image() if DisplayServer.get_name() != "headless" else null
	if img == null or img.is_empty():
		img = Image.create_empty(64, 36, false, Image.FORMAT_RGB8)
		img.fill(Color("#E0A030"))
	DirAccess.make_dir_recursive_absolute("user://photos")
	var path := "user://photos/photo_%s_%03d.png" % [Time.get_datetime_string_from_system().replace(":", ""), Time.get_ticks_msec() % 1000]
	img.save_png(path)
	photos += 1
	main.msg = "Photo saved: " + path
	event("photo", "")
	return path

# --- playground slides: step onto a slide top marker and ride down to its bottom marker ---------

const Chute = preload("res://interact/playground_slide.gd")
var sliding := {}

func _chute(p: Node3D, climb: bool) -> int:
	if p.get("mode") != "walk" or p.get("parked") or not sliding.is_empty(): return -1
	if not main.lmx.has("unity_park_playground"): return -1
	var play: Transform3D = main.lmx.unity_park_playground
	if p.global_position.distance_squared_to(play.origin)>384.: return -1
	return Chute.at_top(p,main.get_node("World").slides,climb)

const Logan = preload("res://world/logan_park.gd")
func _slide_tick(p: Node3D, dt: float):
	if sliding.is_empty():
		if p.mode=="walk" and not p.parked and p.global_position.distance_squared_to(Logan.BASE)<178.:
			var top := Logan.frame()*(Logan.TOWER+Logan.slide(0.))
			var near := p.global_position-top
			if absf(near.y)<.31 and near.length_squared()<.44:
				sliding = {"logan":true,"t":0.,"from":p.global_position}
				p.parked = true
				p.velocity = Vector3.ZERO
				p.speed = 0.
				p.chute_phase = -1.
				p.hold_clip = "motion/slide"
				p.rotation.y = Logan.YAW
				return
		var index := _chute(p,false)
		if index >= 0:
			sliding = Chute.start(p,main.get_node("World").slides[index],index)
		return
	if sliding.has("logan"):
		# Match the curved bed, then ease onto the mulch with enough
		# clearance for the rider to turn around and climb the stairs.
		sliding.t += dt
		var t := smoothstep(.14,1.59,sliding.t)
		var at := Logan.TOWER+Logan.slide(t)-Vector3.UP*.545
		var direction := Logan.slide(t+.002)-Logan.slide(t-.002)
		p.rotation.y = Logan.YAW+atan2(-direction.x,-direction.z)
		var landing := smoothstep(1.405,1.795,sliding.t)
		at += Vector3.FORWARD*.864*landing
		at.y = lerpf(at.y,.062,landing)
		p.global_position = sliding.from.lerp(Logan.frame()*at,smoothstep(0.,.212,sliding.t))
		if landing>=1.:
			p.parked = false
			p.hold_clip = ""
			sliding = {}
		return
	if Chute.advance(p,sliding,dt): sliding = {}

# --- per frame -------------------------------------------------------------------------------

# F: returns true when content handled it (main falls back to the v1 uses otherwise).
func use(p: Node3D) -> bool:
	if preload("res://ui/input_guard.gd").competition_active(main): return false
	if talk.visible or menu.visible:
		return true
	if _photo() and _photo().active:
		return true  # F does nothing in photo mode
	if not sliding.is_empty(): return true
	if riding:
		if riding.pause > 0.0: alight(p)
		else:
			alight_next = true
			main.msg = "Getting off at the next stop."
		return true
	if not hammock.is_empty():
		get_up(p)
		return true
	var wb: Node3D = main.get_node("World")
	if sitting:  # get up from a bench / picnic seat
		stand_up(p)
		return true
	if POINSETT.can_reach(p):
		POINSETT.rub(wb)
		main.msg = "A little Greenville luck for the road!"
		return true
	var index := _chute(p,true)
	if index>=0:
		sliding=Chute.start(p,wb.slides[index],index)
		return true
	var visit:=PASS.nearest(main,p.global_position)
	if _green_action(visit):
		_visit_green(visit)
		return true
	var cottage := main.get_node_or_null("Home")
	var porch: Array = cottage.porch_seat(p) if cottage else []
	var closest := _seat_offered(p) if porch.is_empty() else porch
	for seat in ([closest] if not closest.is_empty() else []):
		if seat[0].distance_to(p.global_position) < 1.3:
			_seat_return_pos = p.global_position
			_seat_return_yaw = p.rotation.y
			_seat_return_mode = p.mode
			if p.mode != "walk": p.mode = "walk"
			p.speed = 0.
			p.throttle = 0.
			sitting = true
			porch_rocker = -1 if porch.is_empty() else int(porch[3])
			park_swing = int(seat[3]) if porch.is_empty() and seat.size()>3 else -1
			seat_kind = "swing" if park_swing>=0 else ("bench" if porch_rocker<0 else "porch")
			seat_name = seat[2]
			p.parked = true
			p.hold_clip = "motion/swing" if park_swing>=0 else "sit"
			p.velocity = Vector3.ZERO
			p.global_position = seat[0] + Vector3.DOWN * 0.58  # rider hip on the seat marker
			p.rotation.y = seat[1]
			p.reset_physics_interpolation()
			if seat_name == PATIO.NAME:
				if not is_instance_valid(_breakfast):
					_breakfast = MeshInstance3D.new()
					_breakfast.mesh = preload("res://world/market/patio_breakfast.res")
					add_child(_breakfast)
				_breakfast.global_transform = patio.place_setting(p.global_position)
				_breakfast.show()
			p.regen_mult = maxf(p.regen_mult, 3. if seat_name == PATIO.NAME else 2.)
			main.msg = "Stay a while. Move to stand up."
			return true
	var lift := _lift(p)
	if not lift.is_empty():
		if lift[1]: p.mode = "walk"
		p.global_position = lift[0]
		p.velocity = Vector3.ZERO
		p.reset_physics_interpolation()
		p._cam_fresh = true
		main.msg = "98 feet over the Reedy." if lift[1] else ""
		return true
	var speaker := nearby_speaker(p)
	if speaker != "":
		open_talk(speaker)
		return true
	var rid := near_restaurant(p.global_position)
	if rid != "":
		open_menu(rid)
		return true
	var b = bus_at(p.global_position)
	if b:
		board(p, b)
		return true
	if near_bcycle(p.global_position) != "":
		rent(p)
		return true
	var hid := near_spot(p.global_position)
	if hid != "":
		var c := Vector2(places.hammock_spots[hid][0], places.hammock_spots[hid][1])
		var span := Vector2(2.2, 0.0)
		var q: Array = access.hammocks.get(hid, [])
		if q.size() >= 2:
			var sign_at := Vector2(float(q[0]), float(q[1]))
			if minf((c - span).distance_to(sign_at), (c + span).distance_to(sign_at)) < 1.6:
				var d := (sign_at - c).normalized() if sign_at.distance_to(c) > 0.1 else Vector2.RIGHT
				c += Vector2(d.y, -d.x) * 1.8
		p.mode = "walk"
		hang(p, c - span, c + span, data.hammock_spots[hid].rest_text)
		_add_hammock_posts(hammock.cloth, 0.0)
		return true
	return false

var _slot_hour := -1
var _bus_dt := 0.0
var _market_was := false
var bells_rung := 0

func _physics_process(dt):
	var _pt := Time.get_ticks_usec()
	_physics_process_body(dt)
	PerfTelemetry.add(&"content_phys", Time.get_ticks_usec() - _pt)

func _physics_process_body(dt):
	if not _world_entities_ready: return
	_sync_stop_quality()
	# schedules change on the hour. b48: never under a story scene: the respawn frees every resident, and a scene's
	# speaker is often the resident itself (content/cutscenes.gd _cast), so the camera framed a freed node mid-scene.
	if int(main.hour) != _slot_hour and not (main.cutscenes and main.cutscenes.active()):
		_slot_hour = int(main.hour)
		spawn_npcs(true)  # b39: over frames
		if _slot_hour == 12 and main.me():  # noon: the bells within 800 m are counted; audio.gd rings the nearest church itself
			for b in main.get_node("World").bells:
				if b.distance_to(main.me().global_position) < 800.0:
					bells_rung += 1
	_bus_dt += dt
	if _bus_dt >= (0.1 if main.env and main.env.quality in ["Basic", "Low"] and not riding else 0.0):
		_bus_tick(_bus_dt)
		_bus_dt = 0.0
	if _npc_settle:  # the physics frame after a spawn: residents onto the deck / ground under them (title included)
		_npc_settle = false
		_settle_npcs()
	var p: Node3D = main.me()
	if p == null:
		return
	if dt > 0.0:  # a zero-length walking step would reset the resident's facing
		_wander(dt)
	var competitive := preload("res://ui/input_guard.gd").competition_active(main)
	if riding and not competitive:
		p.global_position = riding.node.global_position + Vector3.UP * 1.5
		if alight_next and riding.pause > 0.0:
			alight(p)
		elif p.cam:
			p.cam.global_position = p.cam.global_position.lerp(riding.node.global_transform * Vector3(0, 5.6, 16.5), clampf(dt * 3, 0, 1))
			p.cam.look_at(riding.node.global_position + Vector3.UP * 2.6)   # low enough to see along the street under the crowns
	if not competitive and not hammock.is_empty() and p.cam:  # camera drifts around the hammock
		var o: Vector3 = hammock.cloth.global_position
		p.cam.global_position = o + Vector3(sin(main.clock * 0.1) * 6, 3, cos(main.clock * 0.1) * 6)
		p.cam.look_at(o)
	if not competitive and buff_until > 0.0 and main.clock > buff_until:
		p.speed_mult = 1.0
		p.regen_mult = 1.0
		buff_until = 0.0
		main.msg = "Buff wore off."
	if not competitive: _slide_tick(p, dt)
	_sync_food_trucks()
	var open := market_open()
	if open != _market_was:
		_market_was = open
		main.get_node("World").set_market(open)
	var bus_night: float = main.env.night if main.env else 0.0
	if absf(bus_night - _last_bus_night) > 0.002:
		_last_bus_night = bus_night
		for b in buses:
			for m: BaseMaterial3D in b.get("em", []):
				m.emission_energy_multiplier = float(m.get_meta("base_e", 1.0)) * bus_night
	_quest_tick(p, dt)

var _zone_t := 0.0
var zones_enabled := true  # checks with exact bucks ledgers turn the discovery zones off
var seen_nb := {}       # neighborhoods entered this session
var banner := Label.new()
var _banner_until := 0.0
const PARK_BUCKS = {"pocket": 150, "neighborhood": 100, "community": 60, "regional": 40}

func park(id: String):
	var nid := norm(id.trim_prefix("park:"))
	for pk in places.get("parks", []):
		if norm(pk.name) == nid or norm(pk.display) == nid:
			return pk
	return null

func show_banner(title: String, line: String):
	banner.text = "%s\n%s" % [title, line]
	banner.visible = true
	var h: Node = main.get_node_or_null("HUD")
	if h:
		h.show_card(title, line)
	_banner_until = main.clock + 6.0

static func in_rings(rings: Array, p: Vector2) -> bool:
	for ring in rings:
		if Geometry2D.is_point_in_polygon(p, PackedVector2Array(ring.map(func(q): return Vector2(q[0], q[1])))):
			return true
	return false

static func _in_cached_rings(entry: Dictionary, p: Vector2) -> bool:
	var cached = entry.get("_packed_rings")
	if cached == null:
		cached = []
		for ring in entry.get("rings", []):
			if ring.is_empty(): continue
			var pts := PackedVector2Array()
			pts.resize(ring.size())
			var r := Rect2(Vector2(ring[0][0], ring[0][1]), Vector2.ZERO)
			for i in ring.size():
				var v := Vector2(ring[i][0], ring[i][1])
				pts[i] = v
				r = r.expand(v)
			cached.append([pts, r])
		entry["_packed_rings"] = cached
	for item in cached:
		if (item[1] as Rect2).has_point(p) and Geometry2D.is_point_in_polygon(p, item[0]):
			return true
	return false

static func _near_park(entry: Dictionary, p: Vector2, pad := 60.0) -> bool:
	if _in_cached_rings(entry, p): return true
	for item in entry.get("_packed_rings", []):
		if not (item[1] as Rect2).grow(pad).has_point(p): continue
		var pts: PackedVector2Array = item[0]
		var n := pts.size()
		for i in n:
			if Geometry2D.get_closest_point_to_segment(p, pts[i], pts[(i + 1) % n]).distance_to(p) <= pad:
				return true
	return false

func parks_found() -> Array:
	var f: Array = st().get("found", []).filter(func(x): return x.begins_with("park:"))
	var pocket: int = places.parks.filter(func(k): return k["class"] == "pocket" and ("park:" + k.name) in f).size()
	return [f.size(), pocket]

# Once a second: "Now entering" per neighborhood per session; Park Finder per park per save.
func zones(p: Node3D, parks_only := false):  # b52 COLLECT: parks_only for a local co-op rider (Park Finder only)
	if preload("res://ui/input_guard.gd").competition_active(main): return
	var here := xz(p.global_position)
	var busy_task := in_a_task()
	for np in places.get("neighborhoods", []):
		if parks_only or busy_task: break
		if not seen_nb.has(np.name) and _in_cached_rings(np, here):
			seen_nb[np.name] = true
			var b: Array = data.profiles.get(np.key, {}).get("banner", ["Now entering " + np.name, ""])
			_soon.append(show_banner.bind(b[0], b[1] if b.size() > 1 else ""))
			break
	var s := st()
	for pk in places.get("parks", []):
		if ("park:" + pk.name) in s.found or not _in_cached_rings(pk, here):
			continue
		s.found.append("park:" + pk.name)
		var bucks: int = PARK_BUCKS.get(pk["class"], 60)
		s.bucks += bucks
		var pf := parks_found()
		var total_pocket: int = places.parks.filter(func(k): return k["class"] == "pocket").size()
		var badge: bool = pf[1] == total_pocket and "achievement:pocket_park_hunter" not in s.flags
		if badge: s.flags.append("achievement:pocket_park_hunter")
		# The card, the chime, the reward line and the saved file one after another, in pictures with time for them: all in
		# one, every park she found stopped her ride for a moment on a Steam Deck. While in_a_task(), save immediately and
		# tell her once the task is over.
		var q_out: Array[Callable] = _park_soon if busy_task else _soon
		if busy_task: commit("")
		q_out.append(_park_deferred.bind(q_out, pk, pf[0], bucks, badge))
		event("go_to_park", pk.name)
		if parks_only: preload("res://explore/party_pickup.gd").announce(main, p, pk.display)  # b52 COLLECT
		break

# Small pieces of one event, one in each quiet picture.
var _soon: Array[Callable] = []
var _park_soon: Array[Callable] = []  # park discoveries recorded during in_a_task(), announced once free

func _park_deferred(q_out: Array[Callable], pk: Dictionary, count: int, bucks: int, badge: bool):
	var p: Node3D = main.me()
	if p != null and not (main.get("travel_pending") == true) and _near_park(pk, xz(p.global_position)):
		show_banner(pk.display, pk.blurb)
		q_out.push_front(_park_reward.bind(pk.display, count, bucks, badge))
		q_out.push_front(_park_chime)
	else:
		_park_reward(pk.display, count, bucks, badge)

func _park_chime():
	var audio := get_node_or_null("/root/Audio")
	if audio:
		audio.play_event("park_discovered")
	else:
		_fanfare()

func _park_reward(title: String, count: int, bucks: int, badge: bool):
	var notice := "%s   ·   +%d Rabbit Bucks" % ["Pocket Park Hunter" if badge else title, bucks]
	var ui := main.get_node_or_null("HUD")
	if ui and ui.has_method("park_reward"):
		notice = ui.park_reward(title, places.parks.size(), count, bucks, badge)
	commit(notice)

# A short rising chime (generated, no audio asset). ponytail: Codex / audio pass may replace it.
var _chime: AudioStreamPlayer
func _fanfare():
	if _chime == null:
		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.mix_rate = 22050
		var data_b := PackedByteArray()
		for note in [523.25, 659.25, 783.99]:
			for i in 4410:
				var v := sin(TAU * note * i / 22050.0) * 0.25 * (1.0 - i / 4410.0)
				data_b.append_array(PackedByteArray([0, 0]))
				data_b.encode_s16(data_b.size() - 2, int(v * 32767))
		wav.data = data_b
		_chime = AudioStreamPlayer.new()
		_chime.stream = wav
		add_child(_chime)
	_chime.play()
	fanfares += 1
var fanfares := 0

func _process(_dt):
	var _pt := Time.get_ticks_usec()
	_process_body(_dt)
	PerfTelemetry.add(&"content", Time.get_ticks_usec() - _pt)

func _process_body(_dt):
	if not _world_entities_ready: return
	var p: Node3D = main.me()
	if p == null:
		return
	_anim_cull(_dt)
	_fade_tags(_dt)
	var traveling: bool = main.get("travel_pending") == true
	if not traveling and not _soon.is_empty() and QUIET.due(0.0): _soon.pop_front().call()
	elif not traveling and not _park_soon.is_empty() and not in_a_task() and not (is_instance_valid(mission_complete) and mission_complete.active()) and not (main.cutscenes and main.cutscenes.active()) and QUIET.due(0.0):
		_park_soon.pop_front().call()
	if preload("res://ui/input_guard.gd").competition_active(main): return
	if not ControllerUI.blocks_gameplay() and Input.is_action_just_pressed("interact"):
		bus_key(p)  # E: board / get off a Greenlink bus
	# Keep park notes and hidden spot rewards on the same side of a travel
	# transition, even when nearby scenery needs several seconds to load.
	_zone_t = 0.0 if traveling else _zone_t - _dt
	if _zone_t <= 0.0 and zones_enabled and not traveling:
		_zone_t = 1.0
		zones(p)
		if main.get("coop"):  # b52 COLLECT: local co-op riders find parks for the party too
			for r in main.coop.riders(): zones(r, true)
	if banner.visible and main.clock > _banner_until:
		banner.visible = false
	if Input.is_action_just_pressed("quest_log") and (log_panel.visible or not ControllerUI.blocks_gameplay()) and not (is_instance_valid(room_to_grow) and room_to_grow.owns_dpad()) and not (p.parked and main.world_missions and main.world_missions.at_work()):  # b33: D-pad up inside a menu is navigation; b93: opening day's kit chooser owns the D-pad
		# b40 UX: in a story J / D-pad up re-peeks the mission card (ui/mission_guide.gd); free play keeps the log
		if log_panel.visible or not (main.lifestyle and main.lifestyle.guide and main.lifestyle.guide.on_quest_log()):
			log_panel.visible = not log_panel.visible
	if log_panel.visible:
		log_panel.text = quest_log()
