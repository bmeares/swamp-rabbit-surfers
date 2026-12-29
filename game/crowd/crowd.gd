# Ambient population (DESIGN.md "Living city"): trail users on the SRT chains, pedestrians on the real
# sidewalks layer, cyclists on bike lanes, patio diners, families in parks. Agents are plain Dictionaries
# spawned and recycled inside a 250 m ring around the local player; within 120 m each borrows a pooled
# visual (NPC library LOD0 < 40 m, LOD1 40..120 m via visibility ranges), beyond it they are one MultiMesh
# of low-poly LOD people (crowd_lod.gd meshes + crowd_lod.gdshader: walkers, riders, dogs; shader sway, 2.5 Hz far sim). Children: traffic.gd (road cars), trolley.gd (Main St loop), pedicab.gd (Bike Taxi).
# Autoload `Crowd`; it polls main (me(), env, wj, ground, econ) like Audio does, so main needs no signals.
# ponytail: cosmetic and local to each peer (seeded per session, not synced); DESIGN.md wants the host to
# own crowds once multiplayer v2 returns.
extends Node3D

const OVERPASSES = preload("res://world/laurens_trail.gd")
const VERDAE = preload("res://world/verdae_trail.gd")
const SURVIVORS = preload("res://world/survivors_park.gd")
const ROAD_SPANS := preload("res://world/road_spans.gd")
const PLAZA = preload("res://crowd/plaza_crowd.gd")
const GEO = preload("res://crowd/geo.gd")
const CONTENT = preload("res://content/content.gd")  # static npc_body(): the NPC library dresser
const PLAYER = preload("res://player/player.gd")      # WHEEL_R, rider paths
const LOCOMOTION = preload("res://player/locomotion.gd")
const ENV = preload("res://world/env.gd")
const LOD = preload("res://crowd/crowd_lod.gd")
const LOAD_GATE = preload("res://world/load_gate.gd")
const TRANSIT_SCRIPTS := ["res://crowd/traffic.gd", "res://crowd/trolley.gd", "res://crowd/pedicab.gd"]
const TROLLEY_ASSETS := ["res://assets/v2/vehicles/trolley.glb", "res://assets/v2/vehicles/trolley_lod1.glb"]
const PEDICAB_ASSETS := ["res://assets/v2/vehicles/pedicab.glb"]
var _transit_preloads: Dictionary = {}
var _asset_preloads: Dictionary = {}

signal bell(agent: Dictionary)          # an overtaking cyclist rang ("On your left!")
signal said(text: String, at: Vector3)  # any speech bubble

const RING := 250.0
const NEAR := 64.0           # pooled node inside, instanced low-poly LOD beyond (was 120 m of capsule cards)
const NPC_RENDER_RADIUS := 100.0 # shared cutoff for mobile, Steam Deck and desktop crowds
const SPAWN_MIN := 130.0     # recycled agents reappear out of sight
# Base budget per tier; near a hotspot (Main St, Falls Park, RiverPlace/West End restaurant clusters, Unity Park) the
# sidewalk / patio / shop / park shares are multiplied up to HOT_MULT and the total is capped by MAX_AGENTS (build 3:
# was 72 / 30 with no hotspot factor).
const BUDGET := {"High": 130, "Low": 80, "Basic": 20}
const MAX_AGENTS := {"High": 300, "Low": 150, "Basic": 28}
static var MOBILE_SCALE := 0.50 if OS.has_feature("mobile") or preload("res://world/env.gd").steam_deck() else 1.0  # handheld CPU budget for Deck and phones
const NODE_CAP := {"High": 56, "Low": 28, "Basic": 4}   # pooled glb people at once; the rest are LOD instances
const HOT_MULT := 3.6
const HOT_ANCHORS := {"main_street": 380.0, "falls_park": 420.0, "peace_center": 300.0, "joel_poinsett_statue": 260.0, "unity_park": 480.0, "unity_park_playground": 260.0}
const SHARE := {"trail": 0.36, "sidewalk": 0.30, "bike": 0.08, "patio": 0.09, "park": 0.08, "shop": 0.04, "yard": 0.05}
const MIX := {"walker": 33, "jogger": 18, "cyclist": 15, "ebike": 7, "skater": 7, "dog": 15, "stroller": 3, "trishaw": 2}
const DOG_SIDEWALK := 0.14   # share of sidewalk pedestrians walking a dog
const SHOP_DOOR_R := 10.0    # m: a pedestrian may turn into a storefront door this close
const SHIRTS := [Color("#C0392B"), Color("#2E6F9E"), Color("#E0B13A"), Color("#4C8C5A"), Color("#F2EFE6"), Color("#3B3F4A"), Color("#8E5BA6"), Color("#D9793B"), Color("#5AB0A8"), Color("#B5B5B0"), Color("#7A2E3A"), Color("#4B5E9A")]
const SPEED := {"browser": [0.0, 0.0], "yarddog": [0.7, 0.9], "walker": [1.2, 1.45], "ped": [1.2, 1.45], "jogger": [2.6, 3.0], "cyclist": [5.0, 7.0], "ebike": [7.0, 7.0],
	"skater": [3.8, 4.2], "dog": [1.1, 1.3], "stroller": [1.0, 1.2], "trishaw": [3.2, 3.6], "parent": [0.8, 1.0], "kid": [1.0, 1.6]}
const LANE := {"trail": 1.2, "sidewalk": 0.35, "bike": 1.0}   # m right of the line (trail ribbon 4 m, sidewalk 1.5 m)
const LANE_FAST := 0.7                                           # wheels ride nearer the trail center
const SURF_Y := {"trail": 0.2, "sidewalk": 0.16, "bike": 0.15, "": 0.0}
const WHEELED := ["cyclist", "ebike", "trishaw", "skater"]
const SHOPPERS := ["ped", "browser"]   # types that may turn into a storefront door
const NPC_TYPES := ["walker", "ped", "dog", "stroller", "diner", "parent", "kid", "table", "browser"]
const BODIES := ["slim", "average", "athletic", "sturdy"]
const RIDER := "res://assets/v2/rider/rider_%s.glb"
const VEH := "res://assets/v2/vehicles/%s.glb"
const BREEDS = preload("res://crowd/breeds.gd")   # the dogs
const LEASH = preload("res://crowd/leash.gd")
const HEEL := Vector3(0.55, 0, -0.9)              # where a walked dog goes: ahead on the right
const PROP := "res://assets/v2/props/%s.glb"
const HANDS := Vector3(0, 1.0, -0.42)   # walker's hands, rider/NPC rest space (ponytail: eyeballed)
const CROSS_CLASSES := ["primary", "secondary", "tertiary", "residential", "unclassified", "living_street", "trunk"]
const CELL := 64.0
const HIP := 0.58            # NPC sit clip: male hip over a 0.46 m stool (assets-src/npc/README.md)
const TOWNES := [Vector2(-82.96, 13.33), Vector2(.79, .61), 2.0]   # his bench stands where five sidewalks of the map meet

var main: Node
var player: Node3D
var enabled := true
var quality := "High"
var lines := {}        # kind -> Array[line]   (trail, sidewalk, bike)
var grid := {}         # kind -> {Vector2i: PackedInt32Array [line, vertex, ...]}
var crossings := {}    # "kind:i" -> PackedFloat32Array of s where the line crosses a road
var road_grid := {}    # Vector2i -> Array of [a, b] road segments (CROSS_CLASSES)
var furniture_grid := {} # Vector2i -> Array of [XZ, half-width] for sidewalk clearance
var places := {}
var profiles := {}
var rides := {}        # data/npc/rides.json
var npc_by_id := {}
var patios := []       # [xz, patio marker?] restaurants + ambient food
var agents: Array[Dictionary] = []
var pool := {}         # visual type -> Array[Node3D] (out of the tree)
var cards: MultiMeshInstance3D   # the walker LOD MultiMesh (kept name: checks read cards.multimesh)
var far := {}          # LOD kind ("walk", "bike", "dog") -> {mmi, mm, mat, free: Array, hi, cap}
var near_list: Array[Dictionary] = []   # agents within NEAR + 20 m or holding a node: full rate
var far_list: Array[Dictionary] = []    # the rest: stepped every FAR_DT seconds in slices
var by_line := {}      # line key -> agents on it (rebuilt with the lists)
var door_grid := {}    # Vector2i -> Array of [door xz, outward xz] (storefront lobbies, read from world_builder)
var _doors_t := 0.0
var _doors_built := false
var _classify_t := 0.0
var _nodes := 0        # pooled nodes in use
var _lod_now := 0.0
var _hot_cache := {}
var bubbles := []      # [Label3D, agent or null, t_end]
var bubble_pool: Array[Label3D] = []
var traffic: Node3D
var trolley: Node3D
var pedicab: Node3D
var hello: Node          # hello.gd: the street answers her bell and nods to her
var dogs: Node           # dogs.gd: X at a dog
var rng := RandomNumberGenerator.new()
var _uid := 0
var _census_t := 0.0
var _riders: Array = []               # everybody who plays on this screen, player 1 first
var _spots := PackedVector2Array()    # and where they are
var _spots_before := PackedVector2Array()
var _census := {}                     # the count in progress: {pos, want, have, cats: kinds still to do}
var _census_who := 0                  # round which rider the last one was
var _arrival := {}                    # a place that is being filled: {who: which rider, want, have, cats, tries}
var _here := {}                       # what kinds of places lie around a spot, by 32 m cell (_around)
var _hood_cache := {}
var inst_per_frame := 2      # glb instantiations per physics frame (pool warms up over a few frames)
const INST_FRAME_US := 3000  # b39
const MID_R := 40.0          # b39: near agents beyond this step at half the physics rate
var _spawn_memo := {}  # b39: spawn candidates of the census in progress (patio, shop)
var _inst_fr := -1
var _inst_us0 := 0
var _tick := 0
var stats := {"logic_us": [], "inst_us": 0, "built": 0, "bells": 0, "waves": 0, "bell_waves": 0, "chats": 0}
var fixed := {}              # checks: {"hour", "day", "season"} override the clock
var _load_done := false
var _boot_stage := 0
var _boot_task := -1
var _boot_out := {}
var _boot_began_us := 0
var _boot_timing := {}
var _traffic_prebuilt := {}
var _prewarm_outfits: Array = []
var _prewarm_bodies: Array = []
var _prewarm_jobs: Array = []
var _prewarm_wd: Dictionary = {}
var _prewarm_helmets: Array = []
var _prewarm_templates_done := false

func _ready():
	name = "Crowd"
	rng.seed = 20260924
	hello = preload("res://crowd/hello.gd").new()
	dogs = preload("res://crowd/dogs.gd").new()
	for part: Node in [hello, dogs]:
		part.crowd = self
		add_child(part)

func _free_pool():
	# These nodes are detached between uses, so the SceneTree cannot free them.
	for available: Array in pool.values():
		for node in available:
			if is_instance_valid(node): node.free()
	pool.clear()

func _exit_tree():
	_free_pool()
	if _boot_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_boot_task)
		_boot_task = -1

func _find_main() -> Node:
	var m := get_tree().current_scene
	if m == null or not m.has_method("me"):
		m = null
		for c in get_tree().root.get_children():
			if c.has_method("me") and "wj" in c:
				m = c
				break
	if m and not m.get("dedicated") and m.get("wj") is Dictionary and not m.wj.is_empty():
		return m
	return null

func _main() -> Node:
	if _load_done and is_instance_valid(main):
		return main
	if _boot_stage > 0 and not is_instance_valid(main):
		_reset_boot_state()
	var m := main if is_instance_valid(main) else _find_main()
	if m == null:
		return null
	# Synchronous callers (tests or post-ensure_ready main.gd) finish any
	# remaining boot stages immediately without returning a half-built Crowd.
	if not _transit_ready():
		for path: String in TRANSIT_SCRIPTS:
			if not _transit_preloads.has(path):
				_transit_preloads[path] = load(path)
	if not is_instance_valid(main):
		main = m
	while not _load_done:
		if _boot_stage == 1 and _boot_task >= 0:
			WorkerThreadPool.wait_for_task_completion(_boot_task)
			_boot_task = -1
		# Synchronous stages cannot yield. An asset or script error can
		# abort a stage before it advances. Never spin forever on that stage.
		var previous_stage := _boot_stage
		_step_boot(true)
		if not _load_done and _boot_stage == previous_stage:
			push_error("Crowd setup stalled at stage %d" % previous_stage)
			return null
	return main

func _reset_boot_state():
	if _boot_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_boot_task)
		_boot_task = -1
	# Drop every reference to the previous map. Partially prepared services
	# may have been constructed without being added to the tree yet.
	clear()
	_free_pool()
	for service in [traffic,trolley,pedicab]:
		if is_instance_valid(service):
			if service.is_inside_tree(): service.queue_free()
			else: service.free()
	traffic = null
	trolley = null
	pedicab = null
	for batch in far.values():
		if is_instance_valid(batch.mmi): batch.mmi.queue_free()
	far.clear()
	cards = null
	for bubble in bubbles:
		if is_instance_valid(bubble[0]): bubble[0].queue_free()
	bubbles.clear()
	for label in bubble_pool:
		if is_instance_valid(label): label.queue_free()
	bubble_pool.clear()
	player = null
	_world = null
	_doors_built = false
	_doors_t = 0.
	_census_t = 0.
	_classify_t = 0.
	_nodes = 0
	for spatial in [crossings,furniture_grid,door_grid,_here,_hot_cache,_hood_cache,_spawn_memo,_zones]:
		spatial.clear()
	main = null
	_load_done = false
	_boot_stage = 0
	_boot_out.clear()
	_traffic_prebuilt.clear()
	_prewarm_outfits.clear()
	_prewarm_bodies.clear()
	_prewarm_jobs.clear()
	_prewarm_templates_done = false

func _transit_ready() -> bool:
	if OS.has_feature("web") or DisplayServer.get_name() == "headless": return true
	for path: String in TRANSIT_SCRIPTS:
		if _transit_preloads.has(path): continue
		if ResourceLoader.has_cached(path):
			_transit_preloads[path] = load(path)
			continue
		var status := LOAD_GATE.status(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			_transit_preloads[path] = LOAD_GATE.fetch(path)
			continue
		if status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			LOAD_GATE.request(path)
		elif status == ResourceLoader.THREAD_LOAD_FAILED:
			# Preserve the ordinary loader's useful error for a broken resource.
			_transit_preloads[path] = load(path)
			continue
		return false # one script root at once; shader workers keep spare capacity
	return true

func _assets_ready(paths: Array) -> bool:
	if OS.has_feature("web") or DisplayServer.get_name() == "headless": return true
	for path: String in paths:
		if _asset_preloads.has(path) or not ResourceLoader.exists(path): continue
		if ResourceLoader.has_cached(path):
			_asset_preloads[path] = load(path)
			continue
		var status := LOAD_GATE.status(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			_asset_preloads[path] = LOAD_GATE.fetch(path)
			continue
		if status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			LOAD_GATE.request(path)
		elif status == ResourceLoader.THREAD_LOAD_FAILED:
			_asset_preloads[path] = load(path)
			continue
		return false
	return true

func ensure_ready(host: Node):
	while is_instance_valid(host) and not host.get("dedicated") and not (_load_done and main == host):
		_step_boot()
		if _load_done and main == host:
			break
		await get_tree().process_frame

# --- data -----------------------------------------------------------------------------------------

static func _cell_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.y / CELL))

static func _index_lines(ls: Array) -> Dictionary:
	var g := {}
	for li in ls.size():
		var pts: PackedVector2Array = ls[li].pts
		for vi in pts.size() - 1:
			var c := _cell_of(pts[vi])
			if not g.has(c): g[c] = PackedInt32Array()
			g[c].append(li)
			g[c].append(vi)
	return g

static func _worker_build_boot(w: Dictionary, ms: Vector3, traffic_script: Script, res_root: String, out: Dictionary):
	var t0 := Time.get_ticks_usec()
	var pl: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/places.json"))
	var pr: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/profiles.json"))
	var npcs_by_id := {}
	for n in JSON.parse_string(FileAccess.get_file_as_string("res://data/content/npcs.json")).npcs:
		npcs_by_id[n.id] = n
	var rd := {}
	for p in ["res://data/content/rides.json", res_root.path_join("../data/npc/rides.json")]:
		if FileAccess.file_exists(p):
			rd = JSON.parse_string(FileAccess.get_file_as_string(p))
			break
	var ls := {}
	ls.trail = w.trail.map(func(l): return GEO.line(l))
	for route: Dictionary in ls.trail:
		if route.pts.size() < 2: continue
		if OVERPASSES.access(route.pts) or VERDAE.access(route.pts):
			route.lane_limit = .55
		elif OVERPASSES.haywood_line(route.pts):
			route.lane_limit = 1.25
	# This worker can start on the title, before World owns a terrain sampler.
	var spans: Dictionary = ROAD_SPANS.survey().get("spans", {})
	var near := {}
	var walks := ROAD_SPANS.fit_walks(w.get("sidewalks", []), w.roads, spans, near)
	ls.sidewalk = walks.map(func(l): return GEO.line(GEO.around(l, TOWNES)))
	for i in near: ls.sidewalk[i].span = near[i]
	ls.bike = []
	for l in pl.get("bike_lanes", []):
		ls.bike.append(GEO.line(l))
	var bl_path := res_root.path_join("../data/geo/bike_lanes.geojson")
	var bl = JSON.parse_string(FileAccess.get_file_as_string(bl_path)) if ls.bike.is_empty() and FileAccess.file_exists(bl_path) else null
	if bl is Dictionary:
		for f in bl.features:
			if f.properties.get("status") != "EXISTING" or f.properties.get("bike_type") == "SHARROW":
				continue
			var parts: Array = [f.geometry.coordinates] if f.geometry.type == "LineString" else f.geometry.coordinates
			for part in parts:
				ls.bike.append(GEO.line(part.map(func(c): return GEO.tm(c[1], c[0]))))
	var rg := {}
	var routes := ROAD_SPANS.ribbons(spans, true)
	for r in w.roads:
		if r["class"] == "cycleway":
			ls.bike.append(GEO.line(r.pts))
		if r["class"] in CROSS_CLASSES:
			var pts: Array = routes.get(ROAD_SPANS.key(r.pts[0], r.pts[-1]), r.pts)
			for i in pts.size() - 1:
				var a := Vector2(pts[i][0], pts[i][1])
				var b := Vector2(pts[i + 1][0], pts[i + 1][1])
				var dist := a.distance_to(b)
				var denom := maxf(dist, 0.01)
				var seen := {}
				for k in int(dist / 32.0) + 2:
					var c := _cell_of(a.lerp(b, minf(1.0, k * 32.0 / denom)))
					if not seen.has(c):
						seen[c] = true
						if not rg.has(c): rg[c] = []
						rg[c].append([a, b])
	var t1 := Time.get_ticks_usec()
	var gr := {}
	for kind in ls:
		gr[kind] = _index_lines(ls[kind])
	var t2 := Time.get_ticks_usec()
	var tr: Dictionary = traffic_script.build_road_graph(w.roads, ms, _index_lines, spans)
	var t3 := Time.get_ticks_usec()
	out.places = pl
	out.profiles = pr
	out.npc_by_id = npcs_by_id
	out.rides = rd
	out.lines = ls
	out.road_grid = rg
	out.grid = gr
	out.traffic = tr
	out.data_road_grid_ms = (t1 - t0) / 1000.0
	out.path_indices_ms = (t2 - t1) / 1000.0
	out.traffic_worker_ms = (t3 - t2) / 1000.0

func _step_boot(synchronous := false) -> void:
	# The autoload outlives Main on a slot change. A freed Node compares
	# equal to null. Invalidate the completed stage before the fast return.
	if _boot_stage > 0 and not is_instance_valid(main):
		_reset_boot_state()
	if _load_done:
		return
	var step_t0 := Time.get_ticks_usec()
	if _boot_stage == 0:
		var m := main if is_instance_valid(main) else _find_main()
		if m == null: return
		if not synchronous and not _transit_ready(): return
		main = m
		_boot_began_us = Time.get_ticks_usec()
		_boot_timing = {}
		quality = "Basic" if ENV.load_quality() == "Basic" else "Low" if ENV.load_quality() == "Low" or OS.has_feature("mobile") or RenderingServer.get_current_rendering_method() == "gl_compatibility" else "High"
		var traffic_script: Script = _transit_preloads.get("res://crowd/traffic.gd", load("res://crowd/traffic.gd"))
		var ms: Vector3 = main.lm.get("main_street", Vector3.ZERO)
		var res_root := ProjectSettings.globalize_path("res://")
		_boot_out = {}
		if synchronous or OS.has_feature("web"):
			_worker_build_boot(main.wj, ms, traffic_script, res_root, _boot_out)
		else:
			_boot_task = WorkerThreadPool.add_task(_worker_build_boot.bind(main.wj, ms, traffic_script, res_root, _boot_out), false, "crowd boot data")
		_boot_stage = 1
		PerfTelemetry.add(&"crowd_setup", Time.get_ticks_usec() - step_t0)
		return
	if _boot_stage == 1:
		if _boot_task >= 0:
			if not synchronous and not WorkerThreadPool.is_task_completed(_boot_task):
				return
			WorkerThreadPool.wait_for_task_completion(_boot_task)
			_boot_task = -1
		places = _boot_out.places
		profiles = _boot_out.profiles
		npc_by_id = _boot_out.npc_by_id
		rides = _boot_out.rides
		lines = _boot_out.lines
		road_grid = _boot_out.road_grid
		grid = _boot_out.grid
		_traffic_prebuilt = _boot_out.traffic
		_boot_timing.data_road_grid_ms = _boot_out.data_road_grid_ms
		_boot_timing.path_indices_ms = _boot_out.path_indices_ms
		_boot_timing.traffic_worker_ms = _boot_out.traffic_worker_ms
		_boot_out.clear()
		var p_t0 := Time.get_ticks_usec()
		patios.clear()
		for rid in places.restaurants:
			var q: Array = places.restaurants[rid]
			var patio: Vector3 = main.anchor(rid, "patio", Vector3.INF) if main.has_method("anchor") else Vector3.INF
			patios.append(_patio(Vector2(q[0], q[1])) if patio == Vector3.INF else [Vector2(patio.x, patio.z), true, 0.0])
		for f in places.get("ambient_food", []):
			patios.append(_patio(Vector2(f.xz[0], f.xz[1])))
		# Standalone diners need the ordering point. Both data sources can
		# refer to the same branch by the survey point inside its walls.
		var counters: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/street_access.json")).restaurants
		counters.merge(preload("res://world/north_town.gd").boards(), true)
		var by_site := {}
		for id in counters:
			if not places.restaurants.has(id): continue
			var src: Array = places.restaurants[id]
			# The two surveys round independently to the nearest decimetre.
			var origin := Vector2i((Vector2(src[0],src[1])*10.).round())
			for x in range(-1,2):
				for z in range(-1,2):
					by_site[origin + Vector2i(x,z)] = Vector2(counters[id][0],counters[id][1])
		for seat in patios:
			if not seat[1]: seat[0] = by_site.get(Vector2i((seat[0]*10.).round()),seat[0])
		patios = patios.filter(func(q): return not PLAZA.furnished(q[0]))
		# A private sidewalk. Keep it out of the random spawn and patio grids.
		lines.sidewalk.append(PLAZA.route())
		_boot_timing.patios_ms = (Time.get_ticks_usec() - p_t0) / 1000.0
		_boot_stage = 2
		PerfTelemetry.add(&"crowd_setup", Time.get_ticks_usec() - step_t0)
		return
	if _boot_stage == 2:
		var f_t0 := Time.get_ticks_usec()
		var kinds: Dictionary = LOD.kinds()
		var cap := {"walk": MAX_AGENTS.High * 2 + 16, "bike": MAX_AGENTS.High / 2 + 8, "dog": MAX_AGENTS.High / 2 + 8}
		for k in kinds:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.use_custom_data = true
			mm.mesh = kinds[k][0]
			mm.mesh.surface_set_material(0, kinds[k][1])
			mm.instance_count = cap[k]
			mm.visible_instance_count = 0
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.name = "far_" + k
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.custom_aabb = AABB(Vector3(-30000, -200, -30000), Vector3(60000, 1000, 60000))  # world-space instances: never frustum-cull the set
			add_child(mmi)
			far[k] = {"mmi": mmi, "mm": mm, "mat": kinds[k][1], "free": [], "hi": 0, "cap": cap[k]}
		cards = far.walk.mmi
		BREEDS.ask()
		_boot_timing.far_meshes_ms = (Time.get_ticks_usec() - f_t0) / 1000.0
		_boot_timing.rider_prewarm_ms = 0.0
		_prewarm_outfits.clear()
		_prewarm_bodies.clear()
		_prewarm_jobs.clear()
		_prewarm_templates_done = false
		if KIT.on:
			_prewarm_wd = PLAYER.wardrobe()
			_prewarm_helmets = _prewarm_wd.get("helmet_outfits", ["cycling", "skater"])
			_prewarm_outfits = RIDER_OUTFITS.filter(func(o): return o in PLAYER.ids("outfits"))
			_prewarm_bodies = ["male", "female"]
			for o in _prewarm_outfits:
				for i in 3:
					_prewarm_jobs.append([o, hash(o) + i * 7919])
			_boot_stage = 3
		else:
			_boot_stage = 4
		PerfTelemetry.add(&"crowd_setup", Time.get_ticks_usec() - step_t0)
		return
	if _boot_stage == 3:
		var r_t0 := Time.get_ticks_usec()
		if synchronous:
			KIT.prewarm_riders(_prewarm_outfits, _prewarm_wd, _prewarm_helmets)
			_prewarm_bodies.clear()
			_prewarm_jobs.clear()
			_prewarm_outfits.clear()
			_prewarm_templates_done = true
			_boot_stage = 4
		elif not _prewarm_bodies.is_empty():
			var bt: String = _prewarm_bodies[0]
			var stock_path := "res://assets/characters/town/rider_wardrobe_%s.res" % bt
			if not _assets_ready([stock_path]):
				PerfTelemetry.add(&"crowd_setup", Time.get_ticks_usec() - step_t0)
				return
			_prewarm_bodies.pop_front()
			KIT.prewarm_template(bt)
			_prewarm_templates_done = _prewarm_bodies.is_empty()
		elif not _prewarm_jobs.is_empty():
			while not _prewarm_jobs.is_empty():
				var job: Array = _prewarm_jobs.pop_front()
				KIT.prewarm_outfit_look(job[0], job[1], _prewarm_wd, _prewarm_helmets)
				if Time.get_ticks_usec() - r_t0 >= 4000:
					break
		if _prewarm_bodies.is_empty() and _prewarm_jobs.is_empty():
			_prewarm_outfits.clear()
			_prewarm_templates_done = true
			_boot_stage = 4
		_boot_timing.rider_prewarm_ms = float(_boot_timing.get("rider_prewarm_ms", 0.0)) + (Time.get_ticks_usec() - r_t0) / 1000.0
		PerfTelemetry.add(&"crowd_setup", Time.get_ticks_usec() - step_t0)
		return
	if _boot_stage == 4:
		var ts_t0 := Time.get_ticks_usec()
		traffic = _transit_preloads.get("res://crowd/traffic.gd", load("res://crowd/traffic.gd")).new()
		trolley = _transit_preloads.get("res://crowd/trolley.gd", load("res://crowd/trolley.gd")).new()
		pedicab = _transit_preloads.get("res://crowd/pedicab.gd", load("res://crowd/pedicab.gd")).new()
		_boot_timing.traffic_scripts_ms = (Time.get_ticks_usec() - ts_t0) / 1000.0
		var part_us := Time.get_ticks_usec()
		traffic.crowd = self
		add_child(traffic)
		traffic.setup(_traffic_prebuilt)
		_traffic_prebuilt = {}
		_boot_timing["traffic.gd"] = (Time.get_ticks_usec() - part_us) / 1000.0
		_boot_stage = 5
		PerfTelemetry.add(&"crowd_setup", Time.get_ticks_usec() - step_t0)
		return
	if _boot_stage == 5:
		if not synchronous and not _assets_ready(TROLLEY_ASSETS):
			PerfTelemetry.add(&"crowd_setup", Time.get_ticks_usec() - step_t0)
			return
		var part_us := Time.get_ticks_usec()
		trolley.crowd = self
		add_child(trolley)
		trolley.setup()
		_boot_timing["trolley.gd"] = (Time.get_ticks_usec() - part_us) / 1000.0
		_boot_stage = 6
		PerfTelemetry.add(&"crowd_setup", Time.get_ticks_usec() - step_t0)
		return
	if _boot_stage == 6:
		if not synchronous and not _assets_ready(PEDICAB_ASSETS):
			PerfTelemetry.add(&"crowd_setup", Time.get_ticks_usec() - step_t0)
			return
		var part_us := Time.get_ticks_usec()
		pedicab.crowd = self
		add_child(pedicab)
		pedicab.setup()
		_boot_timing["pedicab.gd"] = (Time.get_ticks_usec() - part_us) / 1000.0
		_boot_timing.total_ms = (Time.get_ticks_usec() - _boot_began_us) / 1000.0
		stats.boot_ms = _boot_timing
		print("CROWD_BOOT ", JSON.stringify(_boot_timing))
		_load_done = true
		_boot_stage = 7
		PerfTelemetry.add(&"crowd_setup", Time.get_ticks_usec() - step_t0)

func _patio(r: Vector2) -> Array:
	var best := [r, false, 0.0]
	var bd := 12.0
	var e: PackedInt32Array = grid.sidewalk.get(_cell(r), PackedInt32Array())
	for k in range(0, e.size(), 2):
		var l: Dictionary = lines.sidewalk[e[k]]
		var a: Vector2 = l.pts[e[k + 1]]
		var b: Vector2 = l.pts[e[k + 1] + 1]
		var c := Geometry2D.get_closest_point_to_segment(r, a, b)
		if a.distance_to(b) >= 4.0 and c.distance_to(r) < bd:
			bd = c.distance_to(r)
			var t := (b - a).normalized()
			best = [c + (r - c).normalized() * 1.6, true, GEO.yaw(t)]
	return best

func _cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.y / CELL))

func _index(ls: Array) -> Dictionary:
	var g := {}
	for li in ls.size():
		var pts: PackedVector2Array = ls[li].pts
		for vi in pts.size() - 1:
			var c := _cell(pts[vi])
			if not g.has(c): g[c] = PackedInt32Array()
			g[c].append(li)
			g[c].append(vi)
	return g

# s positions where line `li` of `kind` crosses a road centerline (lazy, cached).
func _crossings(kind: String, li: int) -> PackedFloat32Array:
	var key := "%s:%d" % [kind, li]
	if crossings.has(key):
		return crossings[key]
	var l: Dictionary = lines[kind][li]
	var out := PackedFloat32Array()
	for i in l.pts.size() - 1:
		var a: Vector2 = l.pts[i]
		var b: Vector2 = l.pts[i + 1]
		for s in road_grid.get(_cell(a), []) + (road_grid.get(_cell(b), []) if _cell(a) != _cell(b) else []):
			var x = Geometry2D.segment_intersects_segment(a, b, s[0], s[1])
			if x != null:
				# A road above or below the walk is not a crossing to wait for.
				if l.has("span") and is_instance_valid(_world) and not _world._bridge_probe(x).is_empty(): continue
				if kind == "trail" and (OVERPASSES.above_road(x) or VERDAE.above_road(x) or VERDAE.under_i85(x)): continue
				var sx: float = l.cum[i] + a.distance_to(x)
				if out.is_empty() or absf(out[-1] - sx) > 5.0:
					out.append(sx)
	out.sort()
	crossings[key] = out
	return out

# Neighborhood profile at p (places.json polygons, 128 m cache); {} outside all of them.
func hood(p: Vector2) -> Dictionary:
	var c := Vector2i(floori(p.x / 128.0), floori(p.y / 128.0))
	if not _hood_cache.has(c):
		_hood_cache[c] = {}
		for np in places.get("neighborhoods", []):
			if np.rings.is_empty() or Vector2(np.c[0], np.c[1]).distance_to(p) > 4000:
				continue
			if Geometry2D.is_point_in_polygon(p, ring_of(np)):
				_hood_cache[c] = profiles.get(np.key, {"display_name": np.name})
				break
	return _hood_cache[c]

# b39: a places.json polygon's outer ring as a PackedVector2Array, made once (was rebuilt with a lambda map on every hood() /
# _park_spot() call: 10-30 ms census hitches while riding into new 128 m cells; 84 neighbourhoods, 3,055 ring points).
func ring_of(poly: Dictionary) -> PackedVector2Array:
	if PerfTelemetry.b39_off:
		return PackedVector2Array(poly.rings[0].map(func(q): return Vector2(q[0], q[1])))
	var r = poly.get("_ring")
	if r == null:
		r = PackedVector2Array()
		for q in poly.rings[0]:
			r.append(Vector2(q[0], q[1]))
		poly["_ring"] = r
	return r

# --- clock ----------------------------------------------------------------------------------------

func clock() -> Dictionary:
	if not fixed.is_empty():
		return fixed
	var e = main.get("env") if main else null
	return {"hour": e.hour, "day": e.day, "season": e.season} if e else {"hour": 18.5, "day": 0, "season": "fall"}

static func _in(h: float, a: float, b: float) -> bool:
	return h >= a and h < b

# 0..1 busy-ness of a category at hour h on game day d (d % 7 in {5, 6} = weekend).
static func busy(cat: String, h: float, d: int, season: String, downtown := true) -> float:
	var wk := d % 7 in [5, 6]
	var v := 0.0
	if _in(h, 1, 5):
		v = 0.03  # near-empty
	elif cat == "trail":
		v = 1.0 if wk and _in(h, 7, 11) else (0.9 if _in(h, 17, 20) else (0.6 if _in(h, 7, 11) else (0.65 if wk and _in(h, 11, 17) else
			(0.5 if _in(h, 11, 17) else (0.3 if _in(h, 5, 7) or _in(h, 20, 22) else 0.1)))))
	elif cat == "sidewalk":
		v = (1.0 if _in(h, 17, 22) else (0.7 if _in(h, 11, 14) else (0.5 if _in(h, 7, 17) else 0.25))) * (1.0 if downtown else 0.5)
	elif cat == "patio":
		v = 1.0 if _in(h, 17, 21.5) else (0.8 if _in(h, 11.5, 14) else (0.4 if wk and _in(h, 9, 11.5) else (0.25 if _in(h, 8, 22.5) else 0.0)))
	elif cat == "park":
		v = (1.0 if wk else 0.8) if _in(h, 9, 19) else (0.3 if _in(h, 7, 9) or _in(h, 19, 20.5) else 0.0)
	elif cat == "shop":  # window shoppers / door visitors: open hours
		v = 1.0 if _in(h, 11, 19) else (0.55 if _in(h, 8, 11) or _in(h, 19, 21) else 0.05)
	elif cat == "yard":  # a few dogs out in front yards by day
		v = 1.0 if _in(h, 8, 20) else 0.15
	elif cat == "bike":
		v = 0.8 if _in(h, 7, 9) or _in(h, 16.5, 19) else (0.5 if _in(h, 9, 16.5) else (0.3 if _in(h, 19, 22) else 0.05))
	return v * {"winter": 0.55, "summer": 0.85}.get(season, 1.0)  # fewer in winter, most in spring/fall

func budget() -> int:
	return roundi(BUDGET[quality] * MOBILE_SCALE)

func max_agents() -> int:  # hard cap of agents alive at once (hotspot boost included)
	return roundi(MAX_AGENTS[quality] * MOBILE_SCALE)

const FAR_DT := 0.4   # s: agents beyond NEAR + 20 m step at 2.5 Hz (the shader dead-reckons between steps)

static func far_update_stride(ticks: int) -> int:  # legacy 30 Hz cadence (tools/check_low_cadence.gd)
	return maxi(1, roundi(float(ticks) / 30.0))

static func far_slice_stride(ticks: int) -> int:  # physics ticks between steps of a far agent (2.5 Hz)
	return maxi(1, roundi(float(ticks) * FAR_DT))

# 0..1 how much of a hotspot pos is: Main St spine, Falls Park, Peace Center, Unity Park (HOT_ANCHORS, radius falloff) and
# any dense restaurant cluster (RiverPlace, the West End, Augusta Rd ...) from places.json.
func hot(p: Vector2) -> float:
	var c := Vector2i(floori(p.x / 32.0), floori(p.y / 32.0))
	if _hot_cache.has(c):
		return _hot_cache[c]
	var h := 0.0
	if main:
		for id in HOT_ANCHORS:
			if main.lm.has(id):
				var r: float = HOT_ANCHORS[id]
				h = maxf(h, 1.0 - clampf((p.distance_to(Vector2(main.lm[id].x, main.lm[id].z)) - 0.7 * r) / (0.8 * r), 0.0, 1.0))
	var n := 0
	for q in patios:
		if q[0].distance_squared_to(p) < 32400.0:  # 180 m
			n += 1
	h = maxf(h, clampf(float(n) / 9.0, 0.0, 1.0) * 0.85)
	_hot_cache[c] = h
	return h

# --- far LOD slots ---------------------------------------------------------------------------------

# [LOD kind, local offset, scale] per visual of an agent type.
func _far_spec(a: Dictionary) -> Array:
	var hs: float = a.hs
	match a.type:
		"table": return [["walk", Vector3(-0.6, 0, 0), 0.82], ["walk", Vector3(0.6, 0, 0), 0.82]]
		"diner": return [["walk", Vector3.ZERO, 0.82]]
		"dog": return [["walk", Vector3.ZERO, hs], ["dog", HEEL, BREEDS.SIZE[a.breed]]]
		"yarddog": return [["dog", Vector3.ZERO, BREEDS.SIZE[a.breed]]]
		"kid": return [["walk", Vector3.ZERO, 0.62]]
		"trishaw": return [["bike", Vector3.ZERO, 1.1]]
		"cyclist", "ebike": return [["bike", Vector3.ZERO, hs]]
	return [["walk", Vector3.ZERO, hs]]

func _far_put(a: Dictionary):
	if not a.slots.is_empty():
		return
	for e in _far_spec(a):
		var f: Dictionary = far[e[0]]
		var slot := -1
		if not f.free.is_empty():
			slot = f.free.pop_back()
		elif f.hi < f.cap:
			slot = f.hi
			f.hi += 1
			f.mm.visible_instance_count = f.hi
		if slot < 0:
			continue
		f.mm.set_instance_color(slot, a.col)
		a.slots.append([e[0], slot, e[1], e[2], float(BREEDS.KINDS.find(a.breed)) if e[0] == "dog" else a.look])

func _far_drop(a: Dictionary):
	for s in a.slots:
		var f: Dictionary = far[s[0]]
		f.mm.set_instance_transform(s[1], Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0, -500, 0)))
		f.free.append(s[1])
	a.slots.clear()

func _far_write(a: Dictionary, y: float):
	if a.slots.is_empty():
		_far_put(a)
	var b := Basis(Vector3.UP, a.yaw)
	var spd: float = a.v if not a.hidden else 0.0
	for s in a.slots:
		var sc: float = s[3]
		f_write(far[s[0]].mm, s[1], Transform3D(b.scaled(Vector3(sc, sc, sc)), Vector3(a.xz.x, y, a.xz.y) + b * s[2]), Color(a.seed, s[4], _lod_now, spd))

static func f_write(m: MultiMesh, i: int, xf: Transform3D, custom: Color):
	m.set_instance_transform(i, xf)
	m.set_instance_custom_data(i, custom)

# --- main loop ------------------------------------------------------------------------------------

# Every 0.25 s: distance of every agent, the near / far split, per-line mates, LOD slots of the far ones.
func _classify(_pos := Vector2.INF):
	near_list.clear()
	far_list.clear()
	by_line.clear()
	for a in agents:
		a.who = _nearest(a.xz)
		var d: float = a.xz.distance_to(_spots[a.who])
		a.dp = d
		if a.node != null:
			a.node.visible = d <= NPC_RENDER_RADIUS
		if a.kind != "" and a.shop == null:
			var k: int = _line_key(a)
			if not by_line.has(k): by_line[k] = []
			by_line[k].append(a)
		if d < NEAR + 20.0 or a.node != null:
			near_list.append(a)
		else:
			far_list.append(a)
			if d > NPC_RENDER_RADIUS:
				_far_drop(a)
			elif a.slots.is_empty() and not a.hidden:
				_far_put(a)
				var y: float = a.get("gy", 0.0) + a.get("lift", 0.0)
				_far_write(a, y)

func _physics_process(dt: float):
	if not enabled:
		return
	if not _load_done or not is_instance_valid(main):
		_step_boot()
		return
	var p: Node3D = main.me()
	if p != player:
		player = p
		clear()
	if player == null:
		return
	_look_for_riders(_classify_t <= dt)      # right before the next look at everybody
	var t0 := Time.get_ticks_usec()
	var inst0: int = stats.inst_us
	var covered: bool = main.get("travel_pending") == true or main.get("begin_pending") == true
	_keep_count(dt, covered)
	var t1 := Time.get_ticks_usec()
	var pos := _spots[0]
	_lod_now = fmod(Time.get_ticks_msec() / 1000.0, 20000.0)
	for k in far:
		far[k].mat.set_shader_parameter("now", _lod_now)
	_classify_t -= dt
	if _classify_t <= 0.0:
		_classify_t = 0.25
		var tc := Time.get_ticks_usec()
		_classify(pos)
		PerfTelemetry.add(&"crowd_classify", Time.get_ticks_usec() - tc)  # b33: inside crowd_agents
	_tick += 1
	var fine_radius: float = minf(NEAR, maxf(0.0, float(main.detail_radius_m)))
	var ipf := inst_per_frame
	if not PerfTelemetry.b39_off:  # b39: one build a physics step, none once this rendered frame spent INST_FRAME_US on them
		var fr := Engine.get_process_frames()  # (a slow frame runs 2-3 physics steps: 2 builds each stacked 30+ ms "crowd_inst")
		if fr != _inst_fr:
			_inst_fr = fr
			_inst_us0 = stats.inst_us
		ipf = 1 if stats.inst_us - _inst_us0 < INST_FRAME_US else 0
		if covered and _arrival.is_empty() and stats.inst_us - _inst_us0 < COVERED_INST_US: ipf = 3  # behind the picture: whoever stands near her gets a body now
	var ctx := [fine_radius, ipf, pos]  # [fine radius, glb instantiations left this frame, player xz]
	var halve := not PerfTelemetry.b39_off
	for a in near_list:
		if not a.dead and a.dp <= NPC_RENDER_RADIUS:
			ctx[2] = _spots[a.who]
			if halve and a.dp > MID_R:
				var sdt: float = a.get("mdt", 0.0) + dt
				if (_tick + int(a.id)) % 2 != 0:
					a.mdt = sdt
					continue
				a.mdt = 0.0
				_step(a, sdt, sdt, ctx, false)
			else:
				var sdt: float = a.get("mdt", 0.0) + dt
				a.mdt = 0.0
				_step(a, sdt, sdt, ctx, false)
	var stride := far_slice_stride(Engine.physics_ticks_per_second)
	var i := _tick % stride
	while i < far_list.size():
		var a: Dictionary = far_list[i]
		i += stride
		if not a.dead and a.dp <= NPC_RENDER_RADIUS:
			ctx[2] = _spots[a.who]
			_step(a, dt * stride, dt, ctx, true)
	if not _zones.is_empty():
		_zone_sweep()
	var t2 := Time.get_ticks_usec()
	_bubble_tick(dt)
	traffic.tick(dt, pos)
	var t3 := Time.get_ticks_usec()
	if not traffic.cut_hold:  # b36: a cutscene holds the trolley and the pedicabs still too (traffic.gd cutscene_playing)
		# b36 exclusion zones: the trolley / a pedicab about to enter one holds at its edge
		if _zones.is_empty() or not (trolley.t is Dictionary and trolley.t.has("xz") and in_exclusion(trolley.t.xz, 14.0)):
			trolley.tick(dt, pos)
		if _zones.is_empty() or not pedicab.cabs.any(func(c): return in_exclusion(c.xz, 6.0) and c.get("state", "") != "ride"):
			pedicab.tick(dt, pos)
	var t4 := Time.get_ticks_usec()
	var sc: Dictionary = stats.get_or_add("sect_us", {})  # per-section time (checks: check_world's frame proxy)
	sc.census = sc.get("census", 0) + t1 - t0
	sc.agents = sc.get("agents", 0) + t2 - t1 - (stats.inst_us - inst0)
	sc.traffic = sc.get("traffic", 0) + t3 - t2
	sc.trolley_cabs = sc.get("trolley_cabs", 0) + t4 - t3
	sc.frames = sc.get("frames", 0) + 1
	PerfTelemetry.add(&"crowd_census", t1 - t0)
	PerfTelemetry.add(&"crowd_agents", t2 - t1 - (stats.inst_us - inst0))
	PerfTelemetry.add(&"crowd_inst", stats.inst_us - inst0)
	PerfTelemetry.add(&"traffic", t3 - t2)
	PerfTelemetry.add(&"trolley_cabs", t4 - t3)
	var us: int = Time.get_ticks_usec() - t0 - (stats.inst_us - inst0)
	stats.logic_us.append(us)
	if stats.logic_us.size() > 240:
		stats.logic_us.remove_at(0)

# One agent step. sdt: simulated time since its last step (dt for near agents, several dt for far ones).
func _step(a: Dictionary, sdt: float, dt: float, ctx: Array, far_a: bool):
	if a.get("activity_held", false): return
	if a.hidden:  # inside a shop
		a.inside -= sdt
		if a.inside <= 0.0:
			_shop_exit(a)
		return
	var pos: Vector2 = ctx[2]
	if a.shop != null:
		_move_shop(a, sdt)
	elif a.kind != "":
		_move_line(a, by_line.get(_line_key(a), []) if not far_a or a.cat == "plaza" else [], sdt, pos, far_a)
	else:
		_move_free(a, sdt)
	if a.hidden:  # just went through a shop door
		return
	if a.hold != "":  # they wave to her (hello.gd)
		a.hold_t -= sdt
		if a.hold_t <= 0.0: a.hold = ""
	if a.shop == null and a.type in SHOPPERS:
		a.shop_t -= sdt
		if a.shop_t <= 0.0:
			a.shop_t = rng.randf_range(12.0, 40.0) if a.type != "browser" else rng.randf_range(30.0, 80.0)
			_try_shop(a)
	var xz: Vector2 = a.xz
	var d := xz.distance_to(pos)
	a.dp = d
	var node: Node3D = a.node
	if node != null:
		node.visible = d <= NPC_RENDER_RADIUS
	var fine_radius: float = ctx[0]
	if d < fine_radius and node == null and (ctx[1] > 0 or not pool.get(_shelf(a), []).is_empty()) and (_nodes < roundi(NODE_CAP[quality] * MOBILE_SCALE) or d < 18.0):
		if pool.get(_shelf(a), []).is_empty():
			ctx[1] -= 1
		_take(a)
		node = a.node
	elif (fine_radius < 1.0 or d >= fine_radius + 10.0) and node != null:
		_give(a)
		node = null
	# the ground under the agent: re-sampled once it has moved 0.75 m (perf round: a terrain sample per agent per
	# frame); trail: through the Springer tunnel
	if xz.distance_squared_to(a.get("gxz", Vector2.INF)) > 0.5625:
		a.gxz = xz
		var gy0 = a.get("gy")  # b40 BRIDGES: its own height, so a deck over the trail (the Auro over the SRT) never lifts it up onto it
		var surface: float = PLAZA.ONE.HEIGHT if a.cat == "plaza" and a.kind == "sidewalk" else SURF_Y[a.kind]
		# Trail 58 is on physical paving and timber at the overlook. Ease
		# out its usual 20 cm ribbon lift before the two western joints.
		if a.kind == "trail" and a.li == SURVIVORS.LEAP_TRAIL and SURVIVORS.LEAP_CORRIDOR.has_point(xz):
			surface *= 1. - smoothstep(205., 213., xz.x)
		a.gy = main.ground(xz, a.kind == "trail", a.kind == "", float(gy0) - surface if gy0 != null else NAN).y + surface
	var y: float = a.gy + a.get("lift", 0.0)  # a.gy: the drawn surface under the agent (ribbon lift incl.)
	if node:
		node.position = Vector3(xz.x, y, xz.y)
		node.rotation.y = a.yaw + a.turned
		_pose(a, dt, d)
	else:
		_far_write(a, y)

# --- how many people there are, and where -----------------------------------------------------------------------------------------
# Twice a second the crowd is counted and filled up to what the hour and the place ask for, one kind of people a step so that no
# picture pays for the whole count; new people start beyond SPAWN_MIN, where nobody sees them appear. When she arrives somewhere
# (the start of the game, a trip on the map, a way home) that would leave her alone for the first minute: then the whole place is
# filled at once, a few of each kind close to her. A picture hides it, so it may take some milliseconds a step; without one it
# takes less, and nobody appears where she is looking.
const JUMP := 120.0           # m in one step: no ride, a new place
const ELBOW := 4.0            # m round her that stay free
const CLOSE := 70.0           # m: the first ones come this near
const CLOSE_SHARE := 0.3
const COVERED_US := 4000
const OPEN_US := 1200
const COVERED_INST_US := 20000
const APART := 100.0          # m between two riders: from here on each has people of their own
const KINDS := ["sidewalk", "patio", "shop", "park", "trail", "yard", "bike"]

func _look_for_riders(again := true):
	if again or _riders.is_empty() or not is_same(_riders[0], player):
		_riders = main.local_riders() if main.has_method("local_riders") else []
		if _riders.is_empty() or not is_same(_riders[0], player): _riders = [player]
	_spots.resize(_riders.size())
	for k in _riders.size():
		if not is_instance_valid(_riders[k]): continue   # player 2 has just left: gone at the next look
		var at: Vector3 = _riders[k].global_position
		_spots[k] = Vector2(at.x, at.z)

func _nearest(xz: Vector2) -> int:
	var best := 0
	for k in range(1, _spots.size()):
		if xz.distance_squared_to(_spots[k]) < xz.distance_squared_to(_spots[best]): best = k
	return best

func _keep_count(dt: float, covered: bool):
	var known := _spots_before.size()
	_spots_before.resize(_spots.size())
	for k in _spots.size():
		if k >= known or _spots[k].distance_to(_spots_before[k]) > JUMP:
			if k == 0 or _spots[k].distance_to(_spots[0]) > APART: _arrival = {"who": k}
		_spots_before[k] = _spots[k]
	if not _arrival.is_empty():
		if covered and not main.get("world_ready"): return   # the streets themselves are not there yet
		_fill_place(COVERED_US if covered else OPEN_US, covered)
		return
	_census_t -= dt
	if _census_t <= 0.0:
		_census_t = 0.5
		_census_who = (_census_who + 1) % _spots.size()
		_begin_census(_census_who if _spots[_census_who].distance_to(_spots[0]) > APART else 0)
	elif not _census.is_empty():
		_census_part()

# Everybody at once, anywhere in the ring (checks, pictures).
func census(fill: bool):
	_look_for_riders()
	_begin_census(0)
	while not _census.is_empty(): _census_part(fill)
	if fill: _classify()

func _begin_census(who: int):
	var pos := _spots[who]
	var alone := true
	for at in _spots: alone = alone and at.distance_to(_spots[0]) <= APART
	var have := {}
	for a in agents.duplicate():
		var at: Vector2 = a.xz
		if a.parent == null and at.distance_to(_spots[_nearest(at)]) > RING + 20.0:
			despawn(a)
		elif alone or _nearest(PLAZA.CENTER if a.cat == "plaza" else at) == who:
			have.get_or_add(a.cat, []).append(a)
	_spawn_memo.clear()
	var want := targets(pos)
	if not alone:
		for cat in want: want[cat] = ceili(want[cat] * 0.5)
	# One plaza even in split-screen. Its visitors come out of the nearer
	# rider's existing sidewalk allowance, including the two on the stone.
	var cats := KINDS.duplicate()
	if alone or _nearest(PLAZA.CENTER) == who:
		want.plaza = PLAZA.visitors(self, pos, want.sidewalk)
		want.sidewalk -= want.plaza
		if want.plaza or have.has("plaza"):
			cats.push_front("plaza")
			_spawn_memo.plaza = have.get("plaza", []).duplicate()
	_census = {"pos": pos, "want": want, "have": have, "cats": cats}

func _census_part(fill := false):
	var cat: String = _census.cats.pop_back()
	var pos: Vector2 = _census.pos
	var want: int = _census.want.get(cat, 0)
	var have: Array = _census.have.get(cat, [])
	var n_have := have.size()
	if n_have > want:
		have.sort_custom(func(a, b): return a.xz.distance_squared_to(pos) > b.xz.distance_squared_to(pos))
		var extra := n_have - want
		for a in have:
			if extra <= 0: break
			if a.parent == null and a.dead == false and (fill or a.xz.distance_to(pos) > NEAR * 0.6 or (cat == "plaza" and want == 0)):
				extra -= 1 + (agents.filter(func(k): return is_same(k.parent, a)).size() if a.type == "parent" else 0)
				despawn(a)
				n_have -= 1
	var tries := 60 if fill else 8
	while n_have < want and tries > 0:
		tries -= 1
		var before := agents.size()
		spawn(cat, pos, ELBOW if fill else SPAWN_MIN)
		n_have += agents.size() - before
	if _census.cats.is_empty(): _census = {}

func _fill_place(budget_us: int, covered: bool):
	var until := Time.get_ticks_usec() + budget_us
	var who := mini(int(_arrival.who), _spots.size() - 1)
	var pos := _spots[who]
	if not _arrival.has("want"):
		_begin_census(who)   # who stayed behind goes, who is here already counts
		_arrival.want = _census.want
		_arrival.have = {}
		for cat in _census.have: _arrival.have[cat] = _census.have[cat].size()
		_arrival.cats = _census.cats
		_arrival.tries = 0
		_census = {}
		return
	while not _arrival.cats.is_empty():
		var cat: String = _arrival.cats[0]
		var have: int = _arrival.have.get(cat, 0)
		var want: int = _arrival.want.get(cat, 0)
		if have >= want or _arrival.tries >= 40:
			_arrival.cats.pop_front()
			_arrival.tries = 0
			continue
		if Time.get_ticks_usec() > until: return
		_arrival.tries += 1
		var before := agents.size()
		spawn(cat, pos, ELBOW, CLOSE if have < ceili(want * CLOSE_SHARE) and _arrival.tries <= 12 else RING)
		if not covered:
			while agents.size() > before and range(before, agents.size()).any(func(i): return _in_view(agents[i].xz)): despawn(agents[-1])
		_arrival.have[cat] = have + agents.size() - before
	_arrival = {}
	_classify()
	if covered: traffic.census(true, pos)

func _in_view(xz: Vector2) -> bool:
	if xz.distance_to(_spots[_nearest(xz)]) > NPC_RENDER_RADIUS: return false
	var at := Vector3(xz.x, 0.0, xz.y)
	for rider in _riders:
		if not is_instance_valid(rider): continue  # A pad can leave between rider refreshes.
		var cam = rider.get("cam")
		if not is_instance_valid(cam): cam = get_viewport().get_camera_3d()
		if cam == null: continue
		at.y = rider.global_position.y + 1.0
		if cam.is_position_in_frustum(at): return true
	return false

# Desired agents per category near pos: budget split by SHARE over the categories that exist here, hotspots multiplied up.
func targets(pos: Vector2) -> Dictionary:
	var c := clock()
	var h := hot(pos)
	var dt_near: bool = h > 0.25
	var avail := _around(pos)
	avail.yard = 1.0 if avail.sidewalk > 0.0 and h < 0.4 else 0.0
	var tot := 0.0
	for k in SHARE: tot += SHARE[k] * avail[k]
	var boost := {"trail": 1.0 + 0.4 * h, "sidewalk": 1.0 + (HOT_MULT - 1.0) * h, "patio": 1.0 + (HOT_MULT - 1.0) * h * 0.9,
		"park": 1.0 + 1.5 * h, "shop": 1.0 + (HOT_MULT - 1.0) * h, "bike": 1.0 + 0.8 * h, "yard": 1.0}
	if _in(c.hour, 1, 5):  # near-empty at night, hotspots included
		for k in boost: boost[k] = 1.0
	var out := {}
	var sum := 0.0
	for k in SHARE:
		var v: float = budget() * SHARE[k] * avail[k] / maxf(tot, 0.01) * busy(k, c.hour, int(c.day), c.season, dt_near) * boost[k] * (1.1 if avail.trail > 0.0 and h <= 0.25 else 1.0)
		out[k] = v
		sum += v
	var cap_scale := minf(1.0, float(max_agents()) / maxf(sum, 1.0))
	for k in out:
		out[k] = roundi(out[k] * cap_scale)
	out.yard = mini(out.yard, 6 if quality == "High" else 4)  # "a few in yards"
	return out

# Which kinds of places lie in the ring round a spot: it stays true for the next few metres.
func _around(pos: Vector2) -> Dictionary:
	_ensure_doors()
	var cell := Vector2i((pos / 32.0).floor())
	if _here.get("cell") == cell and _here.doors == door_grid.size(): return _here.avail
	var avail := {}
	for kind in ["trail", "sidewalk", "bike"]:
		avail[kind] = 1.0 if not _cells(kind, pos, 0.0).is_empty() else 0.0
	avail.patio = 1.0 if patios.any(func(q): return q[0].distance_to(pos) < RING) else 0.0
	avail.park = 1.0 if not _parks(pos).is_empty() else 0.0
	avail.shop = 1.0 if not _doors_in(pos, RING).is_empty() else 0.0
	_here = {"cell": cell, "doors": door_grid.size(), "avail": avail}
	return avail

func _cells(kind: String, pos: Vector2, rmin: float, rmax := RING) -> Array:
	var out := []
	var c0 := _cell(pos)
	var r := ceili(rmax / CELL)
	var cells: Dictionary = grid[kind]
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			var c := c0 + Vector2i(dx, dz)
			if not cells.has(c): continue
			var d := (Vector2(c) * CELL + Vector2.ONE * CELL / 2).distance_to(pos)
			if d < rmax + CELL * 0.7 and d > rmin - CELL * 0.7:
				out.append(c)
	return out

# The same during one count: every try of it asks again.
func _cells_now(kind: String, pos: Vector2, rmin: float, rmax: float) -> Array:
	var asked := [kind, rmin, rmax]
	if not _spawn_memo.has(asked): _spawn_memo[asked] = _cells(kind, pos, rmin, rmax)
	return _spawn_memo[asked]

func _parks(pos: Vector2) -> Array:
	return places.get("parks", []).filter(func(pk): return pk.has("rings") and not pk.rings.is_empty() and Vector2(pk.c[0], pk.c[1]).distance_to(pos) < RING + 300.0 \
		and _park_spot(pk, pos, 0.0) != Vector2.INF)

func _park_spot(pk: Dictionary, pos: Vector2, rmin: float, rmax := RING) -> Vector2:
	var ring := ring_of(pk)
	for i in 12:
		var q := pos + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(rmin, rmax)
		if Geometry2D.is_point_in_polygon(q, ring) and _park_ok(q):
			return q
	var c := Vector2(pk.c[0], pk.c[1])
	return c if c.distance_to(pos) < rmax and c.distance_to(pos) >= rmin and Geometry2D.is_point_in_polygon(c, ring) and _park_ok(c) else Vector2.INF

# Where people in a park may walk: on dry ground. Falls Park has a river, rocks and walls in its middle.
func _park_ok(q: Vector2) -> bool:
	if _world == null or not is_instance_valid(_world):
		_world = main.get_node_or_null("World") if main else null
	if _world == null or not _world.has_method("_in_falls"):
		return true
	return main._park_open(_world, q) if _world._in_falls(q) else not _world._in_river_water(q, 1.5)

func _agent(type: String, cat: String, xz: Vector2) -> Dictionary:
	_uid += 1
	var sp: Array = SPEED.get(type, [0.0, 0.0])
	var a := {"id": _uid, "type": type, "cat": cat, "kind": "", "li": -1, "s": 0.0, "dir": 1, "v0": rng.randf_range(sp[0], sp[1]), "v": 0.0,
		"lane": 0.0, "shift": 0.0, "pause": 0.0, "cross": -1.0, "xz": xz, "yaw": rng.randf() * TAU, "node": null, "parent": null,
		"col": SHIRTS[rng.randi() % SHIRTS.size()].lerp(Color.from_hsv(rng.randf(), 0.4, 0.8), 0.15), "turned": 0.0, "rang": {}, "hold": "", "hold_t": 0.0, "coast": false, "t": rng.randf_range(2, 6),
		"home": xz, "goal": xz, "wheel": 0.0, "aside": 0.0, "aside_dir": 0, "blocked": 0.0,
		"turn_left": 0.0, "turn_from": 0.0, "corner_left": 0.0,
		"corner_from": xz, "furniture_off": 0.0,
		"hs": rng.randf_range(0.94, 1.06), "seed": rng.randf() * TAU, "look": float(rng.randi() % 6 + 6 * (rng.randi() % 5) + 30 * (rng.randi() % 5)),
		"breed": _breed(type, rng.randi()),
		"slots": [], "dead": false, "hidden": false, "inside": 0.0, "shop": null, "shop_t": rng.randf_range(4.0, 25.0), "dp": 0.0, "who": 0}
	a.v = a.v0
	a.prof = hood(xz)
	agents.append(a)
	return a

# The breed there are fewest of just now, so that all six are about; the dog keeps it for good, near and far.
func _breed(type: String, start: int) -> String:
	if type not in ["dog", "yarddog"]: return ""
	var count := {}
	for a in agents: count[a.breed] = count.get(a.breed, 0) + 1
	var best := ""
	for i in BREEDS.KINDS.size():
		var kind: String = BREEDS.KINDS[(start + i) % BREEDS.KINDS.size()]
		if best == "" or count.get(kind, 0) < count.get(best, 0): best = kind
	return best

func spawn(cat: String, pos: Vector2, rmin: float, rmax := RING):
	if cat == "plaza":
		PLAZA.spawn(self, pos, rmin, rmax)
	elif cat in ["trail", "sidewalk", "bike"]:
		var cells := _cells_now(cat, pos, rmin, rmax)
		if cells.is_empty():
			return
		for i in (14 if cat == "sidewalk" else 6):  # rejection sampling: sidewalk density by neighborhood profile
			var ent: PackedInt32Array = grid[cat][cells[rng.randi() % cells.size()]]
			var k := (rng.randi() % (ent.size() / 2)) * 2
			var l: Dictionary = lines[cat][ent[k]]
			# Tiny two-point corner fragments make a pedestrian pace and snap-turn
			# every few metres. Spawn on a route with a real walking destination.
			if cat == "sidewalk" and l.len < 15.0:
				continue
			var s: float = l.cum[ent[k + 1]] + rng.randf() * (l.cum[ent[k + 1] + 1] - l.cum[ent[k + 1]])
			var xz := GEO.at(l, s)
			if xz.distance_to(pos) > rmax or xz.distance_to(pos) < rmin:
				continue
			if cat == "sidewalk" and rng.randf() > {"both": 1.0, "one": 0.6, "none": 0.0}.get(hood(xz).get("sidewalks", "one"), 0.6):
				continue
			var type := ("dog" if rng.randf() < DOG_SIDEWALK else "ped") if cat == "sidewalk" else ("cyclist" if cat == "bike" else _pick_trail())
			var floor_y := NAN
			var span_dir := 0
			if l.has("span"):
				span_dir = 1 if rng.randf() < 0.5 else -1
				var f := GEO.tangent(l, s) * span_dir
				var step := _span_step(l, xz, f, LANE.sidewalk)
				if step.x == -INF: continue
				floor_y = step.x
				if is_finite(floor_y):
					xz += GEO.right(f) * step.y
					if xz.distance_to(pos) > rmax or xz.distance_to(pos) < rmin: continue
				type = "ped" # a dog at heel needs another 55 cm beyond the walker
			var a := _agent(type, cat, xz)
			if is_finite(floor_y):
				a.gxz = xz
				a.gy = floor_y
			a.kind = cat
			a.li = ent[k]
			a.s = s
			a.dir = span_dir if span_dir else (1 if rng.randf() < 0.5 else -1)
			a.lane = LANE[cat] * (LANE_FAST / LANE.trail if cat == "trail" and type in WHEELED else 1.0)
			return
	elif cat == "shop":  # a window shopper: 1.7 m off a storefront door, facing the glass
		var doors: Array
		if _spawn_memo.has("shop") and _spawn_memo.shop_r == rmax:
			doors = _spawn_memo.shop
		else:  # b39: once a census (each try re-filtered every door against every agent: 5-11 ms census hitches)
			var taken: Array = agents.filter(func(o): return o.type == "browser").map(func(o): return o.home)
			doors = _doors_in(pos, rmax).filter(func(q): return q[0].distance_to(pos) >= rmin and not taken.any(func(h): return h.distance_squared_to(q[0]) < 9.0))
			_spawn_memo.shop = doors
			_spawn_memo.shop_r = rmax
		if doors.is_empty(): return
		var q: Array = doors[rng.randi() % doors.size()]
		var side := Vector2(-q[1].y, q[1].x)
		var at: Vector2 = q[0] + q[1] * 1.7 + side * rng.randf_range(-2.2, 2.2)
		var a := _agent("browser", cat, at)
		a.yaw = GEO.yaw(-q[1])
		a.home = at
		if _spawn_memo.has("shop"):
			_spawn_memo.shop = doors.filter(func(d): return at.distance_squared_to(d[0]) >= 9.0)
		a.v0 = 0.0
		a.v = 0.0
	elif cat == "yard":  # a dog out in a front yard: off the sidewalk, on open ground
		var cells := _cells_now("sidewalk", pos, rmin, rmax)
		if cells.is_empty(): return
		for i in 10:
			var ent: PackedInt32Array = grid.sidewalk[cells[rng.randi() % cells.size()]]
			var k := (rng.randi() % (ent.size() / 2)) * 2
			var l: Dictionary = lines.sidewalk[ent[k]]
			if l.len < 12.0: continue
			var s: float = l.cum[ent[k + 1]] + rng.randf() * (l.cum[ent[k + 1] + 1] - l.cum[ent[k + 1]])
			var f := GEO.tangent(l, s)
			var at := GEO.at(l, s) + GEO.right(f) * (1.0 if rng.randf() < 0.5 else -1.0) * rng.randf_range(5.0, 10.0)
			if at.distance_to(pos) > rmax or at.distance_to(pos) < rmin or hot(at) > 0.4 or not _yard_ok(at):
				continue
			var a := _agent("yarddog", cat, at)
			a.v0 = 0.8
			a.v = 0.0
			a.pause = rng.randf_range(1.0, 6.0)
			return
	elif cat == "patio":
		var near: Array
		if _spawn_memo.has("patio") and _spawn_memo.patio_r == rmax:
			near = _spawn_memo.patio
		else:  # b39: once a census, the set tables as a lookup (was every patio x every agent per try: 7-17 ms hitches)
			var set_at := {}
			for o in agents:
				if o.type == "table":
					set_at[o.home] = true
			near = patios.filter(func(q): return q[0].distance_to(pos) < rmax and q[0].distance_to(pos) >= rmin and not (q[1] and set_at.has(q[0])))
			_spawn_memo.patio = near
			_spawn_memo.patio_r = rmax
		if near.is_empty(): return
		var q: Array = near[rng.randi() % near.size()]
		if q[1] and _spawn_memo.has("patio"):
			near.erase(q)
		# a table set seats two (one agent, one pooled visual); no set: one diner on a stool near the door
		var at: Vector2 = q[0]
		if not q[1]:
			var offset := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(3.0, 7.0)
			for side in 4:
				at = q[0] + offset
				if _yard_ok(at): break
				if side == 3: return
				offset = offset.orthogonal()
		var a := _agent("table" if q[1] else "diner", cat, at)
		if q[1]: a.yaw = q[2]
		a.v0 = 0.0
		a.v = 0.0
	elif cat == "park":
		if not _spawn_memo.has("parks"): _spawn_memo.parks = _parks(pos)
		var pks: Array = _spawn_memo.parks
		if pks.is_empty(): return
		var at := Vector2.INF
		var pg: Vector3 = main.lm.get("unity_park_playground", Vector3.INF)  # playgrounds draw families
		if pg != Vector3.INF and Vector2(pg.x, pg.z).distance_to(pos) < rmax and Vector2(pg.x, pg.z).distance_to(pos) >= rmin and rng.randf() < 0.6:
			at = Vector2(pg.x, pg.z) + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(2, 14)
		else:
			at = _park_spot(pks[rng.randi() % pks.size()], pos, rmin, rmax)
		if at == Vector2.INF: return
		if rng.randf() < 0.4:  # a dog walker strolling the park
			_agent("dog", cat, at)
			return
		var par := _agent("parent", cat, at)
		for i in 1 + rng.randi() % 2:
			var beside := at + Vector2(rng.randf_range(-3, 3), rng.randf_range(-3, 3))
			var kid := _agent("kid", cat, beside if _park_ok(beside) else at)
			kid.parent = par

func _pick_trail() -> String:  # the type furthest below its MIX share (exact mix, no dice streaks)
	var n := {}
	var tot := 1
	for a in agents:
		if a.cat == "trail":
			n[a.type] = n.get(a.type, 0) + 1
			tot += 1
	var best := "walker"
	var gap := -INF
	for t in MIX:
		var g: float = MIX[t] / 100.0 * tot - n.get(t, 0)
		if g > gap:
			gap = g
			best = t
	return best

# --- b36: exclusion zones (DISTRICT: "no NPCs walking through Knox's meeting") ------------------------------------------
# set_exclusion_zone(id, center, radius, active): while active, no ambient agent is spawned inside, anyone inside or about
# to step in leaves (despawned, from the far tier too), and traffic, the trolley and the pedicabs keep out (traffic.gd
# treats the zone as a closed street and hides any car still in it). exclusion_zones(): id -> {center, radius}.
var _zones := {}
func set_exclusion_zone(id: String, center: Vector2, radius: float, active: bool) -> void:
	if active: _zones[id] = {"center": center, "radius": radius}
	else: _zones.erase(id)
	if traffic: traffic._census_t = 0.0  # the closed-street sweep runs now
	if _zones.is_empty() and traffic:
		for car in traffic.cars:
			if car.node != null and not car.dead and not traffic.cut_hold: car.node.visible = true
	if not _zones.is_empty(): _zone_sweep()

func exclusion_zones() -> Dictionary:
	return _zones.duplicate(true)

func in_exclusion(xz: Vector2, pad := 0.0) -> bool:
	for z in _zones.values():
		if xz.distance_squared_to(z.center) < (float(z.radius) + pad) * (float(z.radius) + pad): return true
	return false

func _zone_sweep() -> void:
	var gone := []
	for a in agents:
		if a.dead or a.parent != null: continue
		var ahead: Vector2 = a.xz + Vector2.from_angle(-float(a.yaw) - PI * 0.5) * 3.0 if a.get("v", 0.0) > 0.05 else a.xz
		if in_exclusion(a.xz, 2.0) or in_exclusion(ahead, 0.0) or in_exclusion(a.get("goal", a.xz), 0.0):
			gone.append(a)
	for a in gone: despawn(a)

func despawn(a: Dictionary):
	if a.dead:
		return
	a.dead = true
	if a.node:
		_give(a)
	_far_drop(a)
	for b in bubbles:
		if is_same(b[1], a): b[1] = null
	for i in agents.size():  # by identity (Array.erase compares Dictionaries field by field)
		if is_same(agents[i], a):
			agents.remove_at(i)
			break
	for k in agents.filter(func(k): return is_same(k.parent, a)):
		despawn(k)

func clear():
	for a in agents.duplicate():
		despawn(a)
	near_list.clear()
	far_list.clear()
	by_line.clear()
	if hello: hello.clear()
	if dogs: dogs.clear()
	_spots_before.clear()
	_arrival = {}
	_census = {}

# --- movement -------------------------------------------------------------------------------------

var _world: Node3D  # main's World (trail gates), bound on first use

# Under the loading curtain (main.begin): the table below takes 15 to 35 ms on a Steam Deck, and it was made at the first
# step of the first walker who came near.
func prepare():
	if not is_instance_valid(_world): _world = main.get_node_or_null("World") if is_instance_valid(main) else null
	_ensure_furniture()
	if not is_instance_valid(main) or DisplayServer.get_name() == "headless": return
	for type: String in FIRST_PEOPLE:
		var kept: Array = pool.get_or_add(type, [])
		while kept.size() < FIRST_PEOPLE[type]:
			var n := build(type)
			add_child(n)  # (its first time in the scene costs as much as making it)
			remove_child(n)
			kept.append(n)
	for breed: String in BREEDS.KINDS:
		var kept: Array = pool.get_or_add(_kennel(breed), [])
		if kept.is_empty():
			kept.append(build("yarddog", breed))
			add_child(kept[0])
			remove_child(kept[0])

# The first people of a ride, made while the loading picture is up. Each one made on the way costs a picture: 10 to 15 ms
# on a Steam Deck, some fifteen times in the first minute downtown.
const FIRST_PEOPLE := {"ped": 5, "walker": 3, "browser": 3, "diner": 3, "table": 1, "parent": 1, "kid": 1, "dog": 1, "stroller": 1,
	"jogger": 1, "cyclist": 2, "ebike": 1, "skater": 1}

func _ensure_furniture():
	if not furniture_grid.is_empty() or _world == null or not "props" in _world or _world.props.is_empty():
		return
	# The builder keeps prop transforms even while their streamed meshes are
	# absent. Index the fixed poles and planters once; a pedestrian only probes
	# its neighbouring 64 m cells while walking.
	var widths := {"lamp_post": 0.15, "lamp_post_main_st": 0.15, "lamp_post_cobra": 0.15,
		"traffic_signal": 0.18, "stop_sign": 0.16, "gallery_sign": 0.3,
		"sidewalk_planter": 0.55, "fire_hydrant": 0.23, "bike_rack": 0.6,
		"trash_can": 0.35, "trail_sign": 0.25}
	for id in widths:
		for xf: Transform3D in _world.props.get(id, []):
			var q := Vector2(xf.origin.x, xf.origin.z)
			furniture_grid.get_or_add(_cell(q), []).append([q, widths[id]])
	# Keep an empty-but-initialized sentinel if this map has no furniture.
	if furniture_grid.is_empty(): furniture_grid[Vector2i(2147483647, 2147483647)] = []

func _furniture_offset(a: Dictionary, at: Vector2, f: Vector2, off: float, dt: float) -> float:
	_ensure_furniture()
	var right := GEO.right(f)
	var target := 0.0
	var nearest := INF
	# Ahead by at most 2.2 m, laterally by lane + shift and up to 1.2 m
	# clearance. Visit the intersecting cells in the original x/z order.
	var lane: float = a.lane + a.shift
	var reach := Vector2.ONE * (absf(lane) + 3.5)
	# A repeated vertex has no tangent. Preserve the full lookup for it.
	var lo := _cell(at - reach) if f != Vector2.ZERO else _cell(at) - Vector2i.ONE
	var hi := _cell(at + reach) if f != Vector2.ZERO else _cell(at) + Vector2i.ONE
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			for entry in furniture_grid.get(Vector2i(x, z), []):
				var rel: Vector2 = entry[0] - at
				var ahead := rel.dot(f)
				if ahead < -0.9 or ahead > 2.2: continue
				var lateral := rel.dot(right)
				var clear: float = float(entry[1]) + 0.6 # 0.4 m gap plus 0.2 m person radius
				if absf(lateral - lane) >= clear or absf(ahead) >= nearest: continue
				var left := lateral - clear
				var right_off := lateral + clear
				var chosen := left if absf(left - off) <= absf(right_off - off) + 0.01 else right_off
				target = clampf(chosen, -0.7, 0.7) - off
				nearest = absf(ahead)
	a.furniture_off = move_toward(float(a.furniture_off), target, dt * 1.8)
	return a.furniture_off

# For the few walks near overpasses, resolve the centreline before applying
# lane / furniture avoidance. Return (feet height, lateral step). NAN leaves
# ordinary ground sampling alone, -INF is a dead end at a low soffit or pier.
func _span_step(l: Dictionary, at: Vector2, f: Vector2, off: float) -> Vector2:
	var ordinary := Vector2(NAN, off)
	if not is_instance_valid(_world): _world = main.get_node_or_null("World")
	if not _world: return ordinary
	var hit: Array = _world._bridge_probe(at, 1., false, 1. if l.span == "" else .001)
	if hit.is_empty(): return ordinary
	var rec: Array = _world._osm_bridge_lines[hit[0]]
	# Use the builder's original survey key even where a rendered deck
	# extends onto an approach. A route may encounter several bridges.
	if rec[12] == "": return ordinary
	var pts: PackedVector2Array = rec[0]
	var top: float = _world._bridge_deck_y(rec, hit[1], at) + _world.Y.roads
	var walk: float = (rec[10].x if hit[2] > 0. else rec[10].y) - .25 # parapet
	if (l.span != "" and walk > 0. and absf(f.dot(pts[0].direction_to(pts[-1]))) > .8
			and absf(hit[3] - rec[4] - walk * .5) < .1):
		var room := maxf(0., walk * .5 - .34) # body radius plus a little slack on bends
		return Vector2(top + .10, clampf(off, -room, room))
	var q := at + GEO.right(f) * off
	var foot: float = _world.ground_y(q, false, false) + SURF_Y.sidewalk
	if top - .02 - rec[11] - foot < 2.25: return Vector2(-INF, 0.)
	# Under Church the survey climbs an abutment. Stop before a >35% grade.
	for p: Vector2 in [q - f * .6, q + f * .6]:
		if absf(_world.terrain.height(p.x, p.y) + SURF_Y.sidewalk - foot) > .21:
			return Vector2(-INF, 0.)
	# A 1.1 x 1.4 m column has a .89 m corner radius. Leave .3 m for the body.
	for pier in rec[8]:
		for col in pier.cols:
			if q.distance_squared_to(Vector2(col[0], col[1])) < 1.44: return Vector2(-INF, 0.)
	return Vector2(foot, off)

func _next_sidewalk(a: Dictionary, end: Vector2, incoming: Vector2) -> bool:
	var seen := {}
	var c := _cell(end)
	var best := -INF
	var next_li := -1
	var next_dir := 1
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var entries: PackedInt32Array = grid.sidewalk.get(c + Vector2i(dx, dz), PackedInt32Array())
			for i in range(0, entries.size(), 2):
				var li: int = entries[i]
				if li == a.li or seen.has(li): continue
				seen[li] = true
				var l: Dictionary = lines.sidewalk[li]
				if l.len < 3.0 or (l.has("span") and a.type == "dog"): continue
				for d in [1, -1]:
					var s: float = 0.0 if d == 1 else l.len
					var q: Vector2 = GEO.at(l, s)
					if q.distance_to(end) > 0.22: continue
					var out: Vector2 = GEO.tangent(l, s) * d
					if l.has("span") and _span_step(l, q, out, a.lane + a.furniture_off).x == -INF: continue
					var alignment := incoming.dot(out)
					if alignment < -0.15: continue # backtracking is the dead-end fallback
					var score: float = alignment * 3.0 + minf(l.len, 50.0) / 50.0
					if score > best:
						best = score
						next_li = li
						next_dir = d
	if next_li < 0: return false
	a.li = next_li
	a.dir = next_dir
	a.s = 0.0 if next_dir == 1 else lines.sidewalk[next_li].len
	a.corner_from = a.xz
	a.corner_left = 0.4
	a.erase("cxs") # road-crossing arclengths belong to the previous line
	a.rang.clear()
	return true

func _turn_back(a: Dictionary):
	a.turn_from = a.yaw
	a.turn_left = 0.4
	a.v = 0.

func _move_line(a: Dictionary, mates: Array, dt: float, ppos: Vector2, far := false):  # far: beyond NEAR + 20 m, unseen: no passing, bells or furniture avoidance
	if _world == null or not is_instance_valid(_world):
		_world = main.get_node_or_null("World")
	var l: Dictionary = lines[a.kind][a.li]
	if a.kind == "sidewalk" and a.turn_left > 0.0:
		a.turn_left = maxf(0.0, float(a.turn_left) - dt)
		a.yaw = lerp_angle(float(a.turn_from), float(a.turn_from) + PI, 1.0 - float(a.turn_left) / 0.4)
		a.v = 0.0
		if a.turn_left <= 0.0:
			a.dir = -a.dir
			a.lane = -a.lane # preserve the physical side of the walk on reversal
			a.furniture_off = -a.furniture_off
			a.rang.clear()
		return
	var target: float = a.v0
	var pass_ := 0.0
	var start: float = a.s
	var dir: int = a.dir
	var circuit: bool = a.cat == "plaza"
	for b: Dictionary in mates:  # same line: overtake slower same-direction agents on their left, ring first on wheels
		var ahead: float = (float(b.s) - start) * dir
		if circuit:
			if is_same(b, a) or b.dir != dir: continue
			# Even a small difference in pace catches up on a circuit.
			if fposmod(ahead, l.len) < 2.5: target = minf(target, b.v)
			continue
		if ahead > 0.0 and ahead < 12.0 and b.dir == dir and b.v < a.v0 - 0.3:
			pass_ = -1.4 - a.lane + b.lane - 0.4 if a.kind == "trail" else 0.0
			if a.type in ["cyclist", "ebike"] and not a.rang.has(b.id) and ahead < 10.0:
				a.rang[b.id] = true
				stats.bells += 1
				say(a, "On your left!")
				_audio("bicycle_bell", Vector3(a.xz.x, main.ground(a.xz).y + 1.0, a.xz.y))
				bell.emit(a)
			if a.kind != "trail" and ahead < 2.5:
				target = minf(target, b.v)  # sidewalks, bike lanes: no room to pass, follow
	# Sidewalk/bike-lane pedestrians keep their own route and pace around players (check_b52_crowd_avoid).
	# Trail users on the 4 m Swamp Rabbit Trail smoothly step toward the edge or slow early when a rider
	# approaches, so joggers and walkers neither clip through a bike nor jump abruptly.
	if a.kind == "trail" and not far:
		target = _trail_yield(a, l, dt, ppos, target)
	else:
		a.aside = 0.0
		a.aside_dir = 0
	a.shift = move_toward(a.shift, pass_, dt * 1.2)
	if a.pause > 0.0:
		a.pause -= dt
		target = 0.0
	elif a.hold != "":
		target = 0.0
	else:  # road crossings: stop 1..3 s once per crossing
		if not a.has("cxs"):
			a.cxs = _crossings(a.kind, a.li)
		for sx in a.cxs:
			var ahead: float = (sx - a.s) * a.dir
			if ahead > 0.0 and ahead < 1.5 and absf(a.cross - sx) > 0.1:
				a.cross = sx
				a.pause = rng.randf_range(1.0, 3.0)
	a.v = move_toward(a.v, target, dt * (2.5 if a.type in WHEELED else 3.0))
	a.s += a.v * a.dir * dt
	if a.s < 0.0 or a.s > l.len:
		if a.cat == "plaza":
			a.s = wrapf(a.s, 0., l.len)
		elif a.kind == "sidewalk":
			a.s = clampf(a.s, 0.0, l.len)
			var end: Vector2 = GEO.at(l, a.s)
			var incoming: Vector2 = GEO.tangent(l, a.s) * a.dir
			if _next_sidewalk(a, end, incoming):
				l = lines.sidewalk[a.li]
			else: # a genuine dead end: turn in place over 0.4 s, then walk back
				_turn_back(a)
				return
		else:
			a.s = clampf(a.s, 0.0, l.len)
			a.dir = -a.dir
			a.rang.clear()
	var path := GEO.frame(l, a.s)
	var f: Vector2 = path.x * a.dir
	var at := path.origin
	var off: float = a.lane + a.shift + float(a.aside)
	if a.kind == "trail" and _world and "trail_gates" in _world and not _world.trail_gates.is_empty():
		off *= clampf((_world.gate_dist(at) - 1.0) / 5.0, 0.0, 1.0)  # bollard gates at road crossings: single file through the passage
	# Keep passing cyclists inside the Haywood rails and narrow access paths.
	if l.has("lane_limit"): off = clampf(off, -l.lane_limit, l.lane_limit)
	# The open-trail dodge would take a walker through a boardwalk rail.
	# Keep the surveyed line and the usual passing lanes between guards.
	if a.kind == "trail" and a.li == SURVIVORS.LEAP_TRAIL and SURVIVORS.LEAP_CORRIDOR.has_point(at):
		off = lerpf(off, clampf(off, -LANE.trail, LANE.trail), smoothstep(214., 222., at.x))
	# The plaza circuit already clears the fixed furniture on both sides.
	if a.kind == "sidewalk" and not far and a.cat != "plaza":
		off += _furniture_offset(a, at, f, off, dt)
	if l.has("span"):
		var step := _span_step(l, at, f, off)
		if step.x == -INF:
			a.s = clampf(a.s - a.v * a.dir * dt, 0., l.len)
			_turn_back(a)
			return
		off = step.y
		if is_finite(step.x):
			a.gy = step.x
			a.gxz = at + GEO.right(f) * off
	var next_xz: Vector2 = at + GEO.right(f) * off
	if a.kind == "sidewalk" and PLAZA.MAIN.has_point(at):
		next_xz = PLAZA.main_walk(at, f, off, a.type == "dog")
	if a.kind == "sidewalk" and a.corner_left > 0.0:
		a.corner_left = maxf(0.0, float(a.corner_left) - dt)
		a.xz = a.corner_from.lerp(next_xz, 1.0 - float(a.corner_left) / 0.4)
	else:
		a.xz = next_xz
	a.yaw = lerp_angle(a.yaw, GEO.yaw(f), clampf(dt / 0.4, 0.0, 1.0)) if a.kind == "sidewalk" else GEO.yaw(f)
	a.t -= dt
	if a.t < 0.0:  # cyclists alternate pedaling and coasting
		a.t = rng.randf_range(2, 6)
		a.coast = rng.randf() < 0.35

func _trail_yield(a: Dictionary, l: Dictionary, dt: float, ppos: Vector2, target: float) -> float:
	var axz: Vector2 = a.xz
	var best_xz := ppos
	var best_v := Vector2.ZERO
	var best_d2: float = axz.distance_squared_to(ppos)
	for rider in _riders:
		if not is_instance_valid(rider): continue
		var rxz := Vector2(rider.global_position.x, rider.global_position.z)
		var d2: float = axz.distance_squared_to(rxz)
		if d2 <= best_d2 + 0.01:
			best_d2 = d2
			best_xz = rxz
			var vel = rider.get("velocity")
			best_v = Vector2(vel.x, vel.z) if vel is Vector3 else Vector2.ZERO
	if best_d2 > 169.0:  # > 13 m away: smoothly return to lane
		a.aside = move_toward(float(a.aside), 0.0, dt * 1.1)
		if absf(float(a.aside)) < 0.05: a.aside_dir = 0
		return target
	var path := GEO.frame(l, a.s)
	var f: Vector2 = path.x * a.dir
	var right := GEO.right(f)
	var rel: Vector2 = best_xz - axz
	var along: float = rel.dot(f)
	var lat: float = rel.dot(right)
	var closing: float = maxf(0.0, float(a.v) - best_v.dot(f))
	var look: float = clampf(4.8 + closing * 0.7, 5.2, 11.5)
	var at := path.origin
	var base_off: float = float(a.lane) + float(a.shift)
	var rider_off: float = (best_xz - at).dot(right)
	if along > -1.3 and along < look and (absf(rider_off - base_off) < 1.45 or absf(lat) < 1.35):
		var side_dir: int = int(a.aside_dir)
		if side_dir == 0:
			# Step toward the outer edge away from the rider, latching the side so they never wobble.
			side_dir = 1 if rider_off <= base_off + 0.2 else -1
			a.aside_dir = side_dir
		var clear_off: float = clampf(rider_off + float(side_dir) * 1.5, -1.85, 1.85)
		var want_aside: float = clampf(clear_off - base_off, -1.85 - base_off, 1.85 - base_off)
		a.aside = move_toward(float(a.aside), want_aside, dt * 2.2)
		if along > 0.15 and along < 3.6 and absf(lat) < 1.15:
			target = minf(target, clampf((along - 1.35) * 0.85, 0.0, target))
	else:
		a.aside = move_toward(float(a.aside), 0.0, dt * 1.1)
		if absf(float(a.aside)) < 0.05: a.aside_dir = 0
	return target

func _move_free(a: Dictionary, dt: float):
	if a.type in ["diner", "table", "browser"]:
		return
	if a.hold != "":
		return
	var anchor: Vector2 = a.parent.xz if a.parent else a.home
	if a.pause > 0.0:
		a.pause -= dt
		a.v = 0.0
		if a.pause <= 0.0:
			var to_there := anchor + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(1.0, 7.0 if a.parent else (3.0 if a.type == "yarddog" else 15.0))
			a.goal = to_there if a.cat != "park" or _park_ok(to_there) and _park_ok(a.xz.lerp(to_there, 0.5)) else a.xz  # not across a river: they look again after the next pause
		return
	var to: Vector2 = a.goal - a.xz
	if to.length() < 0.4:
		a.pause = rng.randf_range(1.0, 3.0) if a.parent else rng.randf_range(3.0, 8.0) * (2.0 if a.type == "yarddog" else 1.0)
		return
	a.v = a.v0
	a.xz += to.normalized() * minf(to.length(), a.v * dt)
	a.yaw = GEO.yaw(to.normalized())

# --- shops: storefront doors (world_builder.lobbies, read only) ----------------------------------------------

# Door positions of the walk-in storefront lobbies: [door xz, outward xz], indexed on the 64 m grid (retried every 5 s
# until the world has built them; the focused check harness has no World, doors stay empty there).
func _ensure_doors():
	if _doors_built:
		return
	if _world == null or not is_instance_valid(_world):
		_world = main.get_node_or_null("World") if main else null
	if _world == null or not "lobbies" in _world or _world.lobbies.is_empty():
		return
	_doors_built = true
	for L in _world.lobbies:  # [xf, size, ex, zf]: the door is at (ex, 0, zf) of the module, facing its -Z
		var xf: Transform3D = L[0]
		var wp: Vector3 = xf * Vector3(float(L[2]), 0.0, float(L[3]))
		var n3: Vector3 = xf.basis * Vector3(0, 0, -1)
		var d := [Vector2(wp.x, wp.z), Vector2(n3.x, n3.z).normalized()]
		door_grid.get_or_add(_cell(d[0]), []).append(d)

func add_door(xz: Vector2, outward: Vector2):  # checks / other builders
	door_grid.get_or_add(_cell(xz), []).append([xz, outward.normalized()])

func _doors_in(p: Vector2, r: float) -> Array:
	_ensure_doors()
	var out := []
	var c0 := _cell(p)
	var rc := ceili(r / CELL)
	for dx in range(-rc, rc + 1):
		for dz in range(-rc, rc + 1):
			for d in door_grid.get(c0 + Vector2i(dx, dz), []):
				if d[0].distance_squared_to(p) < r * r:
					out.append(d)
	return out

# Open ground for a yard dog: not in a building/plaza polygon, not under a landmark, not on a street (world_builder's own tests).
func _yard_ok(q: Vector2) -> bool:
	if _world == null or not is_instance_valid(_world):
		_world = main.get_node_or_null("World") if main else null
	if _world == null:
		return true
	for m in ["_poly_at", "_under_landmark", "_on_street"]:
		if not _world.has_method(m):
			return true
	return _world._poly_at(q).is_empty() and not _world._under_landmark(q) and not _world._on_street(q)

func _try_shop(a: Dictionary):
	if a.kind == "sidewalk" and lines.sidewalk[a.li].has("span") and is_instance_valid(_world):
		if not _world._bridge_probe(a.xz, 2., false, SHOP_DOOR_R).is_empty(): return
	if not _doors_built:
		_ensure_doors()
	var best: Array = []
	var bd := SHOP_DOOR_R * SHOP_DOOR_R
	var c0 := _cell(a.xz)
	var fwd: Vector2 = GEO.tangent(lines[a.kind][a.li], a.s) * a.dir if a.kind == "sidewalk" else Vector2.from_angle(-a.yaw + PI / 2.0)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for d in door_grid.get(c0 + Vector2i(dx, dz), []):
				var dd: float = d[0].distance_squared_to(a.xz)
				if dd < bd and (a.kind != "sidewalk" or (d[0] - a.xz).dot(fwd) > -3.0) and (a.type == "browser" or rng.randf() < 0.6):
					bd = dd
					best = d
	if best.is_empty():
		return
	var back: Vector2 = a.home if a.kind == "" else a.xz
	a.shop = {"door": best[0], "out": best[1], "phase": "go", "back": back}
	a.hold = ""
	a.pause = 0.0

func _move_shop(a: Dictionary, dt: float):
	var sh: Dictionary = a.shop
	var tgt: Vector2 = sh.door if sh.phase == "go" else sh.back
	if sh.phase == "back" and a.kind == "sidewalk":  # the lane point where it left the walk (a.s did not move)
		var l: Dictionary = lines.sidewalk[a.li]
		var f: Vector2 = GEO.tangent(l, a.s) * a.dir
		tgt = GEO.at(l, a.s) + GEO.right(f) * (a.lane + a.shift)
	var to: Vector2 = tgt - a.xz
	var L: float = to.length()
	var v := 1.3
	a.v = v
	var step := v * dt
	if L <= maxf(0.3, step):
		a.xz = tgt
		a.v = 0.0
		if sh.phase == "go":  # through the door: gone for a while
			a.hidden = true
			a.inside = rng.randf_range(12.0, 70.0)
			if a.node: _give(a)
			_far_drop(a)
		else:
			a.shop = null
			a.shop_t = rng.randf_range(20.0, 60.0)
	else:
		a.xz += to / L * step
		a.yaw = lerp_angle(a.yaw, GEO.yaw(to / L), clampf(dt / 0.3, 0.0, 1.0))

func _shop_exit(a: Dictionary):  # steps back out of the door, then walks to its lane
	a.hidden = false
	a.shop.phase = "back"
	a.xz = a.shop.door + a.shop.out * 0.3
	a.yaw = GEO.yaw(a.shop.out)
	stats.shop_visits = stats.get("shop_visits", 0) + 1

func _unhandled_input(e: InputEvent):
	if preload("res://ui/input_guard.gd").competition_active(main): return
	if e.is_action_pressed("call_taxi") and not e.is_echo() and player and pedicab:  # C / D-pad down (T is co-op chat)
		pedicab.toggle_phone()

# Audio.ring_bell tells the street, whoever has rung. People do not dodge or stop for it, but somebody may answer.
func bell_heard(rider: Node3D = null):
	if rider == null: rider = player
	if hello and rider: hello.heard(rider)

# --- bubbles --------------------------------------------------------------------------------------

func say(a, text: String, at := Vector3.INF, secs := 3.0):
	var l: Label3D = bubble_pool.pop_back() if not bubble_pool.is_empty() else Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = 40
	l.pixel_size = 0.006
	l.outline_size = 10
	l.no_depth_test = false
	l.visibility_range_end = 60.0
	if not l.is_inside_tree(): add_child(l)
	l.visible = true
	var pos: Vector3 = at if at != Vector3.INF else Vector3(a.xz.x, main.ground(a.xz).y + 2.3, a.xz.y)
	l.global_position = pos
	bubbles.append([l, a, secs])
	said.emit(text, pos)

func _bubble_tick(dt: float):
	for b in bubbles.duplicate():
		b[2] -= dt
		if b[1] is Dictionary and b[1].node:
			b[0].global_position = b[1].node.global_position + Vector3.UP * 2.3
		if b[2] <= 0.0:
			b[0].visible = false
			bubble_pool.append(b[0])
			bubbles.erase(b)

func _audio(ev: String, at: Vector3, pitch := 1.0):
	var au := get_node_or_null("/root/Audio")
	if au: au.play_event(ev, at, 0.0, pitch)

# --- visuals --------------------------------------------------------------------------------------

func _take(a: Dictionary):
	var t0 := Time.get_ticks_usec()
	var shelf := _shelf(a)
	var arr: Array = pool.get(shelf, [])
	var tint: Color = a.col if shelf == "fountain" else Color.TRANSPARENT
	var n: Node3D = arr.pop_back() if not arr.is_empty() else build(a.type, a.breed, tint)
	if a.type == "dog": _lead(n, a.breed)
	if not n.is_inside_tree(): add_child(n)
	a.node = n
	_nodes += 1
	_far_drop(a)
	a.lift = n.get_meta("lift", 0.0)
	stats.inst_us += Time.get_ticks_usec() - t0

func _give(a: Dictionary):
	var n: Node3D = a.node
	a.node = null
	_nodes -= 1
	remove_child(n)
	if a.type == "dog":
		var dog: Node3D = n.get_meta("dog")
		n.remove_child(dog)
		pool.get_or_add(_kennel(a.breed), []).append(dog)
	pool.get_or_add(_shelf(a), []).append(n)

# Where a body waits until somebody needs it. Dogs wait by themselves, each breed in its own place: whoever walks one gets the
# same breed back.
static func _kennel(breed: String) -> String: return "kennel of " + breed
static func _shelf(a: Dictionary) -> String:
	if a.type == "diner" and a.get("cat") == "plaza": return "fountain"
	return _kennel(a.breed) if a.type == "yarddog" else a.type

func _lead(n: Node3D, breed: String):
	var there: Array = pool.get(_kennel(breed), [])
	var dog: Node3D = there.pop_back() if not there.is_empty() else build("yarddog", breed)
	dog.transform = Transform3D(Basis(), HEEL)
	n.add_child(dog)
	n.set_meta("dog", dog)
	n.get_meta("leash").dye(BREEDS.DYE[breed])

func _npc(n: Dictionary) -> Node3D:  # NPC library body + LOD1, one node; meta aps
	var root := Node3D.new()
	var body := CONTENT.npc_body(n)
	root.add_child(body)
	var aps := [body.get_meta("anim") if body.has_meta("anim") else null]
	if body.has_meta("lod1"):
		root.add_child(body.get_meta("lod1"))
		aps.append(body.get_meta("lod1").get_meta("anim"))
	root.set_meta("aps", aps.filter(func(x): return x != null))
	return root

static func _ranges(n: Node, a: float, b: float):
	for m: GeometryInstance3D in n.find_children("*", "GeometryInstance3D", true, false):
		m.visibility_range_begin = a
		m.visibility_range_end = b

const KIT = preload("res://content/char_kit.gd")  # b40 CHAR stylised character kit (behind KIT.on)
const CYCLIST = preload("res://crowd/cyclist.gd")
const RIDER_OUTFITS := ["casual", "cycling", "furman", "jogger", "skater"]  # build(): PLAYER.OUTFITS + the jogger/skater types
func _rider(outfit: String) -> Node3D:  # rider base outfit (+ LOD1), clips looped as player.gd does
	var root := Node3D.new()
	var aps := []
	if KIT.on and outfit in PLAYER.ids("outfits"):
		for r: Node3D in KIT.crowd_rider(outfit, rng.randi(), PLAYER.wardrobe(), PLAYER.wardrobe().get("helmet_outfits", ["cycling", "skater"])):
			if r.find_children("*", "MeshInstance3D", true, false).any(func(m): return m.visibility_range_begin > 0.0):
				_ranges(r, 40.0, NEAR + 10.0)
			root.add_child(r)
			var ap: AnimationPlayer = r.find_children("*", "AnimationPlayer", true, false).front() if r.find_children("*", "AnimationPlayer", true, false) else null
			if ap:
				for c in ap.get_animation_list():
					var lm := Animation.LOOP_NONE if c == "jump" else Animation.LOOP_LINEAR
					if ap.get_animation(c).loop_mode != lm: ap.get_animation(c).loop_mode = lm
				aps.append(ap)
		if root.get_child_count() > 0:
			root.set_meta("aps", aps)
			return root
	for suf in ["", "_lod1"]:
		if not ResourceLoader.exists(RIDER % (outfit + suf)): continue
		var r: Node3D = load(RIDER % (outfit + suf)).instantiate()
		_ranges(r, 0.0 if suf == "" else 40.0, 40.0 if suf == "" else NEAR + 10.0)
		root.add_child(r)
		var ap: AnimationPlayer = r.find_children("*", "AnimationPlayer", true, false).front() if r.find_children("*", "AnimationPlayer", true, false) else null
		if ap:
			for c in ap.get_animation_list():
				ap.get_animation(c).loop_mode = Animation.LOOP_NONE if c == "jump" else Animation.LOOP_LINEAR
			aps.append(ap)
	root.set_meta("aps", aps)
	return root

# Role NPCs (npcs.json outfit_style: biketaxi, trolley, barista, gardener, furman; content.gd dresses them in those NPC
# library outfits): the rider outfit a crowd vehicle's named driver wears. Rider glbs: casual, cycling, furman, jogger,
# skater; the Bike Taxi drivers ride in the cycling kit (no rider_biketaxi).
const RIDER_FOR_STYLE := {"biketaxi": "cycling", "furman": "furman", "runner": "jogger", "cycling": "cycling"}
func rider_outfit(npc_id: String, fallback := "casual") -> String:
	var st: String = str(npc_by_id.get(npc_id, {}).get("outfit_style", ""))
	var o: String = st if st != "" and ResourceLoader.exists(RIDER % st) else RIDER_FOR_STYLE.get(st, fallback)
	return o if ResourceLoader.exists(RIDER % o) else fallback

func npc_dict(style: String, age := "adult") -> Dictionary:
	_uid += 1
	return pick_look({"id": "crowd_%d" % _uid, "body_type": BODIES[rng.randi() % 4], "sex": "male" if rng.randf() < 0.5 else "female",
		"age_band": age, "outfit_style": style, "outfit": "crowd_%d" % _uid})

# b35 (Bennett: "women NPCs must never have beards"): content._dress picks face/hair at random from the glb when the
# dict has none, so a male-rig NPC could come out in a sundress with a bob and a beard. Generated people get an explicit
# look: the beard face only on male adults with short hair in trousers; the sundress and long/bob/bun/ponytail styles
# never with a beard. Deterministic from the id (LOD0/LOD1 agree). Also used by zoo.gd / airport.gd.
const HAIR_F := ["bob", "long", "ponytail", "bun", "curls", "afro", "crop", "cap"]
const HAIR_M := ["crop", "crop", "curls", "afro", "bald", "cap", "long"]
const SHORT_HAIR := ["crop", "curls", "afro", "bald", "cap"]
static func pick_look(n: Dictionary) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = hash(str(n.get("id", "")) + "|look")
	var male: bool = n.get("sex", "female") == "male" and n.get("age_band", "adult") not in ["child", "senior"]
	if n.get("outfit_style", "") == "sundress" and n.get("sex", "female") == "male":
		n.outfit_style = "casual"
	if not n.has("hair"):
		var hs: Array = HAIR_M if n.get("sex", "female") == "male" else HAIR_F
		n.hair = hs[r.randi() % hs.size()]
	if not n.has("face"):
		var fs := ["oval", "round", "angular", "glasses"]
		if male and n.hair in SHORT_HAIR:
			fs.append("beard")
		elif not male and n.get("age_band", "adult") != "senior":
			fs.append("freckles")
		n.face = fs[r.randi() % fs.size()]
	elif n.face == "beard" and not (male and n.get("hair", "crop") in SHORT_HAIR and n.get("outfit_style", "") != "sundress"):
		n.face = "oval"
	return n

func build(type: String, breed := "dog", fountain_colour := Color.TRANSPARENT) -> Node3D:
	stats.built += 1
	var n: Node3D
	var styles := {"walker": ["casual", "hoodie", "sundress"], "ped": ["casual", "business", "sundress", "hoodie"], "dog": ["casual", "hoodie"],
		"stroller": ["casual", "sundress"], "diner": ["casual", "business", "sundress"], "parent": ["casual", "hoodie", "sundress"], "kid": ["casual", "hoodie"], "browser": ["casual", "business", "sundress", "hoodie"]}
	if type == "table" and ResourceLoader.exists(PROP % "patio_table_set"):  # Codex set: two seat markers at Y 0.48
		n = Node3D.new()
		var aps := []
		var ts: Node3D = load(PROP % "patio_table_set").instantiate()
		_ranges(ts, 0.0, 40.0)
		n.add_child(ts)
		if ResourceLoader.exists(PROP % "patio_table_set_lod1"):
			var t1: Node3D = load(PROP % "patio_table_set_lod1").instantiate()
			_ranges(t1, 40.0, NEAR + 10.0)
			n.add_child(t1)
		for seat: Node3D in ts.find_children("seat*", "Node3D", true, false).slice(0, 2):
			var nd := npc_dict(["casual", "business", "sundress"][rng.randi() % 3])
			var dn := _npc(nd)
			var hip: float = 0.58 if nd.sex == "male" else 0.5452
			dn.transform = seat.transform  # oriented marker: diner faces the table
			dn.position.y = seat.position.y - hip
			n.add_child(dn)
			aps.append_array(dn.get_meta("aps"))
		n.set_meta("aps", aps)
		n.set_meta("clip", "sit")
		return n
	if type == "yarddog":  # a dog on its own in a yard
		n = BREEDS.visual(breed, NEAR + 10.0)
		n.set_meta("dog", n)
		n.set_meta("aps", [])
		return n
	if type in NPC_TYPES:
		var age := "child" if type == "kid" else ("senior" if type in ["walker", "ped", "diner"] and rng.randf() < 0.15 else "adult")
		# The fountain step needs the trouser outfits. The long skirt hangs through its stone cap.
		var fountain := type == "diner" and fountain_colour.a > 0.
		if fountain: styles.diner = ["casual", "business", "hoodie"]
		var nd := npc_dict(styles[type][rng.randi() % styles[type].size()], age)
		if fountain: nd.outfit_colour = fountain_colour
		n = _npc(nd)
		var hip: float = {"child": 0.3551, "senior": 0.5655}.get(age, 0.58 if nd.sex == "male" else 0.5452)
		if type == "diner":
			n.set_meta("lift", HIP - hip)
			n.set_meta("clip", "sit")
			if fountain:
				PLAZA.sit(n, hip)
				return n
			var stool := MeshInstance3D.new()
			stool.mesh = preload("res://world/market/stool.res")
			stool.position = Vector3(0,hip-HIP,.05)
			n.add_child(stool)
	else:
		var outfit: String = "cycling" if type in ["cyclist", "ebike", "trishaw"] and rng.randf() < 0.7 else PLAYER.OUTFITS[rng.randi() % PLAYER.OUTFITS.size()]
		if type in ["jogger", "skater"] and ResourceLoader.exists(RIDER % type):
			outfit = type  # Codex rider_jogger / rider_skater outfits
		if KIT.on and type in ["cyclist","ebike"]: outfit = "cycling"
		n = _rider(outfit)
		var mode: String = {"cyclist": "bike", "ebike": "ebike", "skater": "skates", "trishaw": "trishaw"}.get(type, "")
		for ch in n.get_children():
			ch.position = PLAYER.MODES.get(mode, PLAYER.MODES.walk).offset
		var livery := rng.randi() if mode in ["bike","ebike"] else 0
		if not KIT.on and mode=="bike" and ResourceLoader.exists(VEH % "road_bike") and livery%2==0:
			mode = "road_bike"  # same wheel/crank contract, drop bars
		if mode != "" and ResourceLoader.exists(VEH % mode):
			var v: Node3D = load(VEH % mode).instantiate()
			_ranges(v, 0.0, (40.0 if ResourceLoader.exists(VEH % (mode + "_lod1")) else NEAR + 10.0))
			n.add_child(v)
			var rigs := []  # [skeleton, [[wheel bone, radius]], crank, handlebar (-1 unless it carries wheel_front)] per LOD
			for veh in [v] + ([load(VEH % (mode + "_lod1")).instantiate()] if ResourceLoader.exists(VEH % (mode + "_lod1")) else []):
				if veh != v:  # Codex LOD1 (0114): its own Skeleton3D, bone indices rebound below
					_ranges(veh, 40.0, NEAR + 10.0)
					n.add_child(veh)
					if KIT.on and type in ["cyclist","ebike"]: CYCLIST.distant(veh,livery)
				var sk: Skeleton3D = veh.find_children("*", "Skeleton3D", true, false).front() if veh.find_children("*", "Skeleton3D", true, false) else null
				if sk:
					rigs.append(_vehicle_rig(sk))
			if not rigs.is_empty():
				n.set_meta("vrigs", rigs)
				if KIT.on and type in ["cyclist","ebike"]:
					var fit := CYCLIST.new()
					if not fit.fit(n,v,rigs[0][0],type=="ebike",livery): fit.free()
				if KIT.on and type=="trishaw": _fit_three_wheeler(n,rigs[0][0])
				if type == "skater": _fit_skater(n, rigs)
		if type == "trishaw":  # two NPC passengers side by side on the bench, pelvis at the trishaw `seat` height
			var sits := []
			var st: Vector3 = PLAYER.trishaw_seat()
			for x in [-0.27, 0.27]:
				var nd := npc_dict(["casual", "sundress", "business"][rng.randi() % 3])
				var pn := _npc(nd)
				pn.position = Vector3(st.x + x, st.y - (0.58 if nd.sex == "male" else 0.5452), st.z)
				n.add_child(pn)
				sits.append_array(pn.get_meta("aps"))
			for ap in sits:
				ap.play("sit")
	if type == "dog":  # the dog itself comes with whoever gets this body (_lead)
		var leash := LEASH.new()
		n.add_child(leash)
		n.set_meta("leash", leash)
	if type == "stroller" and ResourceLoader.exists(PROP % "stroller"):  # pushed: push_handle at the walker's hands
		for suf in ["", "_lod1"]:
			if not ResourceLoader.exists(PROP % ("stroller" + suf)): continue
			var st: Node3D = load(PROP % ("stroller" + suf)).instantiate()
			_ranges(st, 0.0 if suf == "" else 40.0, 40.0 if suf == "" else NEAR + 10.0)
			for body in st.find_children("*", "CollisionObject3D", true, false):
				body.free()  # crowds carry no physics bodies
			var h: Node3D = st.find_child("push_handle", true, false)
			st.position = Vector3(0, 0, HANDS.z - (h.position.z if h else 0.4))
			n.add_child(st)
	elif type == "stroller":  # placeholder boxes
		n.add_child(_box(Vector3(0.55, 0.45, 0.8), Vector3(0, 0.55, -0.75), Color("#2F3A45")))
	return n

static func _box(size: Vector3, at: Vector3, c: Color, cyl := false) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	if cyl:
		m.mesh = CylinderMesh.new()
		m.mesh.top_radius = size.x * 0.6
		m.mesh.bottom_radius = size.x * 0.5
		m.mesh.height = size.y
	else:
		m.mesh = BoxMesh.new()
		m.mesh.size = size
	m.position = at
	m.material_override = StandardMaterial3D.new()
	m.material_override.albedo_color = c
	m.visibility_range_end = NEAR + 10.0
	return m

const LEASH_NEAR := 30.0     # m: from here on nobody sees the leash move
const KIND_ID := {"trail": 1, "sidewalk": 2, "bike": 3}

# Install on each rider LOD once, when the pooled visual is built. Like the player,
# the single skate model follows the full-detail rider after its skeleton updates.
# Keeping the connection on that skeleton also stops updates while the pool is detached.
static func _vehicle_rig(sk: Skeleton3D) -> Array:
	var wheels: Array = []
	for bone in PLAYER.WHEEL_R:
		var i := sk.find_bone(bone)
		if i >= 0: wheels.append([i,PLAYER.WHEEL_R[bone]])
	var h := sk.find_bone("handlebar")
	var wf := sk.find_bone("wheel_front")
	return [sk,wheels,sk.find_bone("crank"), h if wf>=0 and sk.get_bone_parent(wf)==h else -1]

static func _fit_three_wheeler(driver: Node3D, rig: Skeleton3D):
	var fit := CYCLIST.new()
	if not fit.fit_controls(driver,rig): fit.free()

func _fit_skater(n: Node3D, rigs: Array):
	var riders := []
	for ap: AnimationPlayer in n.get_meta("aps", []):
		var bones := ap.get_node(ap.root_node).find_children("*", "Skeleton3D", true, false)
		if bones.is_empty(): continue
		var rider: Skeleton3D = bones[0]
		LOCOMOTION.install(ap, rider)
		riders.append(rider)
	for i in mini(riders.size(), rigs.size()):
		var rider: Skeleton3D = riders[i]
		var skates: Skeleton3D = rigs[i][0]
		var follow := _sync_skater_feet.bind(rider, skates)
		if not rider.skeleton_updated.is_connected(follow): rider.skeleton_updated.connect(follow)
	n.set_meta("skate_riders", riders)

func _sync_skater_feet(rider: Skeleton3D, skates: Skeleton3D):
	if is_instance_valid(rider) and is_instance_valid(skates) and rider.is_inside_tree() and skates.is_inside_tree():
		PLAYER.sync_skate_feet(rider, skates)

static func _line_key(a: Dictionary) -> int:
	return KIND_ID.get(a.kind, 0) << 24 | int(a.li)

# d: the agent's distance to the player. Wheels, crank and bars are posed on the LOD the player sees (LOD0 < 40 m,
# LOD1 beyond), not beyond 70 m (perf round: every bike's bones on both LODs each frame).
func _pose(a: Dictionary, dt: float, d := 0.0):
	var n: Node3D = a.node
	var moving: bool = a.v > 0.25
	var clip: String = n.get_meta("clip", "")
	if clip == "":
		match a.type:
			"jogger": clip = "run" if moving else "idle"
			"skater": clip = "motion/skate" if moving else "motion/skate_stand"
			"cyclist", "ebike", "trishaw": clip = "coast" if not moving or a.coast else "pedal"
			_: clip = "walk" if moving else "idle"
	if a.hold != "": clip = a.hold
	var players: Array = n.get_meta("aps")
	for ap: AnimationPlayer in players:
		if a.type == "skater":
			if moving and a.hold == "" and a.v > PLAYER.MODES.skates.speed * 1.12: clip = "motion/skate_sprint"
			ap.speed_scale = clampf(a.v / (PLAYER.SKATE_SPRINT_REF if clip == "motion/skate_sprint" else PLAYER.SKATE_REF), 0.55, 1.35) if clip in ["motion/skate", "motion/skate_sprint"] else 1.0
		if ap.current_animation != clip and ap.has_animation(clip):
			ap.play(clip, 0.3)
	if n.has_meta("dog"):
		var dog: Node3D = n.get_meta("dog")
		a.still = 0.0 if moving else a.get("still", 0.0) + dt
		if dog != n and not dog.has_meta("petted"): dog.rotation.y = rotate_toward(dog.rotation.y, 0.0, dt * 4.0)
		BREEDS.act(dog, a.v if moving else 0.0, BREEDS.waits(a.still) if dog != n else BREEDS.YARD[absi(hash(a.goal)) % BREEDS.YARD.size()], d)
		if dog != n and d < LEASH_NEAR: n.get_meta("leash").hold(n, dog)
	if n.has_meta("vrigs"):  # wheels spin on bone-local Y, crank follows the 1 s pedal clip, handlebar steers (player.gd)
		a.wheel += a.v * dt
		var yr: float = wrapf(a.yaw - a.get("yaw_last", a.yaw), -PI, PI) / maxf(dt, 1e-4)
		a.yaw_last = a.yaw
		a.bar = lerpf(a.get("bar", 0.0), clampf(atan2(1.05 * yr, maxf(a.v, 1.0)), -0.6, 0.6), clampf(dt * 8.0, 0.0, 1.0))
		var ap: AnimationPlayer = players[0] if not players.is_empty() else null
		var ph: float = TAU * ap.current_animation_position if ap and ap.current_animation == "pedal" else PI / 2
		var rigs: Array = n.get_meta("vrigs")
		if n.has_meta("touring_fit"):
			var fit: SkeletonModifier3D = n.get_meta("touring_fit")
			var close := d<CYCLIST.REACH
			if fit.active!=close: fit.active = close
		if d > 70.0:
			rigs = []
		elif rigs.size() > 1:
			rigs = [rigs[0] if d < 40.0 else rigs[1]]
		for rig in rigs:
			var sk: Skeleton3D = rig[0]
			for w in rig[1]:
				sk.set_bone_pose_rotation(w[0], sk.get_bone_rest(w[0]).basis.get_rotation_quaternion() * Quaternion(Vector3.UP, -a.wheel / w[1]))
			if rig[2] >= 0:
				sk.set_bone_pose_rotation(rig[2], sk.get_bone_rest(rig[2]).basis.get_rotation_quaternion() * Quaternion(Vector3.UP, -ph))
			if rig[3] >= 0:
				sk.set_bone_pose_rotation(rig[3], sk.get_bone_rest(rig[3]).basis.get_rotation_quaternion() * Quaternion(Vector3.UP, a.bar))

# --- API for main / checks ------------------------------------------------------------------------

# F: trolley (Greenlink boarding via content.board), the Bike Taxi, a dog. true = handled.
func use(p: Node3D) -> bool:
	if main == null or (main.get("content") and main.content.riding != null):
		return false
	return pedicab.use(p) or trolley.use(p) or dogs.use(p)

func open_phone():  # map screen's Bike Taxi call button
	if pedicab: pedicab.toggle_phone()

# World-content round ("collision with NPCs and cars broken"): how far a rider circle (xz, radius r) must move to clear
# the crowd agents near it (a 0.3 m person, 0.45 m on wheels / a dog 0.3 m), the cars (their 4.6 x 1.9 m box), the
# trolley (10 x 2.6 m) and the Bike Taxis (2.2 x 1.2 m). player.gd applies it after its move each physics frame.
const CAR_HALF := Vector2(0.95, 2.3)
const TROLLEY_HALF := Vector2(1.3, 5.0)
const CAB_HALF := Vector2(0.6, 1.1)
func push_out(xz: Vector2, r: float, y := 0.0) -> Vector2:
	var out := Vector2.ZERO
	var contact = preload("res://player/vehicle_contact.gd")
	for a in agents:
		if a.type == "table" or a.hidden or a.cat == "plaza":
			continue
		if not contact.overlaps_height(y, float(a.get("gy", y)) + float(a.get("lift", 0.0)), 1.8): continue
		var ar: float = 0.45 if a.type in WHEELED else 0.3
		var d: Vector2 = xz + out - a.xz
		var L := d.length()
		if L < r + ar and L > 1e-4:
			out += d / L * (r + ar - L)
	if traffic:
		for car in traffic.cars:
			if car.dead or car.xz.distance_squared_to(xz) > 64.0: continue
			var bounds: Vector3 = traffic.contact_bounds(car)
			if not contact.overlaps_height(y, traffic._gy(car, 1.0), bounds.y): continue
			out += _box_out(xz + out, r, car.xz, car.yaw, Vector2(bounds.x,bounds.z))
	if trolley and trolley.get("t") is Dictionary and trolley.t.has("xz"):
		var tn = trolley.t.get("node")
		if tn is Node3D and is_instance_valid(tn) and contact.overlaps_height(y, tn.global_position.y, contact.TROLLEY_TOP):
			out += _box_out(xz + out, r, trolley.t.xz, tn.rotation.y, TROLLEY_HALF)
	if pedicab:
		for cab in pedicab.cabs:
			var cn = cab.get("node")
			if cn is Node3D and is_instance_valid(cn) and cab.has("xz") and contact.overlaps_height(y, cn.global_position.y, 1.8):
				out += _box_out(xz + out, r, cab.xz, cn.rotation.y, CAB_HALF)
	return out

# The push that takes a circle out of an oriented box (yaw: GEO.yaw convention, its forward along local +Y of half).
static func _box_out(p: Vector2, r: float, c: Vector2, yaw: float, half: Vector2) -> Vector2:
	var d := p - c
	if d.length_squared() > (half.length() + r) * (half.length() + r):
		return Vector2.ZERO
	var fw := Vector2(-sin(yaw), -cos(yaw))  # GEO.yaw(f) = atan2(-f.x, -f.y)
	var rt := Vector2(-fw.y, fw.x)
	var l := Vector2(d.dot(rt), d.dot(fw))
	var q := Vector2(clampf(l.x, -half.x, half.x), clampf(l.y, -half.y, half.y))
	var e := l - q
	if e.length_squared() > 1e-8:
		var L := e.length()
		return (rt * e.x + fw * e.y) / L * maxf(0.0, r - L) if L < r else Vector2.ZERO
	# centre inside the box: out through the nearest side
	var px := half.x - absf(l.x) + r
	var py := half.y - absf(l.y) + r
	return rt * signf(l.x if l.x != 0.0 else 1.0) * px if px < py else fw * signf(l.y if l.y != 0.0 else 1.0) * py

func player_xz() -> Vector2:
	return Vector2(player.global_position.x, player.global_position.z) if player else Vector2.INF

func counts() -> Dictionary:
	var c := {}
	for a in agents:
		c[a.type] = c.get(a.type, 0) + 1
	return c

func logic_ms() -> Vector2:  # average, max over the last 240 physics frames
	var s := 0
	var mx := 0
	for u in stats.logic_us:
		s += u
		mx = maxi(mx, u)
	return Vector2(s / 1000.0 / maxf(1, stats.logic_us.size()), mx / 1000.0)
