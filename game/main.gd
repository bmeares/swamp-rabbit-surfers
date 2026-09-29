# Start screen, ENet session, Rabbit Bucks economy, Unity Park time trial, Swamp Rabbit Cafe shop, HUD.
# Server (or offline/host peer 1) owns economy + trial results; clients own their rider position.
extends Node3D

const PORT = 7777
const SAVE = "user://save.json"
const PRICES = {"bike": 500, "ebike": 2000, "skates": 300, "trishaw": 800}  # ebike needs bike
const SHOP_RADIUS = 3.0     # around the cafe counter point
const COUNTER = Vector3(-3.2, 1, -3.6)   # swamp_rabbit_cafe.glb local (Codex manifest)
const DOOR = Vector3(1, 0, -2.2)
const PHOTO_BUCKS = 100
const PHOTO_RADIUS = 3.0
const HOME = Vector3(0, 0, 43)           # fluor_field.glb local home plate (Codex)
const BALLS = 5
const FLIGHT = 4.0                       # s per fly ball
const BALL_GAP = 1.5
const CATCH_BUCKS = 60
const DELIVERY_BUCKS = 150
const DELIVERY_TIME = 90.0
const DELIVERY_RANGE = 600.0
const CP_RADIUS = 8.0
const RIDE_START = 300     # trishaw ride score, -10 per hard event, floor 50
const RIDE_PENALTY = 10
const RIDE_FLOOR = 50
const HARD_ACCEL = 4.0     # m/s^2
const HARD_TURN = 120.0    # deg/s
const TRAVEL_RADIUS = 5.0
const TUNNEL_BUCKS = 250  # hidden pickup in the Springer St tunnel, once per save
const PLAYER = preload("res://player/player.gd")
const ENV = preload("res://world/env.gd")
const MAP = preload("res://ui/map_screen.gd")
const CONTENT = preload("res://content/content.gd")
const MENUS = preload("res://ui/menus.gd")
const WARMUP = preload("res://world/pipeline_warmup.gd")
const HUD = preload("res://ui/hud.gd")    # themed HUD + touch controls (it reads save / msg / hud_prompt)
const FOCUS = preload("res://world/focus.gd")
const GROUND_RAY = preload("res://world/ground_ray.gd")
const AIRPORT = preload("res://world/airport.gd")
const STARTER_BUCKS = 20  # new game: enough for a first coffee
const PLANE_RADIUS = 8.0  # F within this of a parked plane gets in

var args := OS.get_cmdline_user_args()
var check := "--check" in args        # headless test mode: see tools/check_multiplayer.sh
var dedicated := "--server" in args
var save := {"bucks": 0, "owned": [], "found": []}
var econ := {}                          # server: peer -> save dict
var trial := {}                         # server: peer -> {next, t0}
var lm := {}                            # landmark id -> Vector3 (from landmarks.json x/z)
var lmx := {}                           # landmark id -> Transform3D (position + heading)
var statues := []                       # landmark ids flagged "statue"
var fly := {}                           # server: peer -> fly ball state
var dlv := {}                           # server: peer -> delivery state
var balls := []                         # client: flying ball visuals
var target = null                       # client: delivery target Vector3 or null
var target_end := 0.0
var arrow: Polygon2D
var ride := {}                          # server: peer -> trishaw ride state
var passenger := Vector3.ZERO           # trail point by the Roger C. Peace center
var ride_npc: Node3D                    # the waiting passenger (NPC library); sits on the trishaw `seat` during a ride
var ride_tag: Label3D
var ride_host := 0                      # peer carrying the passenger (0: waiting); server-owned, replicated by ride_passenger
var ride_points: Array[Vector3] = []    # 4 checkpoints around Unity Park
var clock := 0.0                        # game seconds (physics), all mini-game timing uses this
var travel: VBoxContainer
var freecam: Camera3D                   # F1 debug free-fly
var checkpoints: Array[Vector3] = []
var players := Node3D.new()
var spawner := MultiplayerSpawner.new()
var hud: Label
var shop: VBoxContainer
var menu: Control
var msg := ""
var hud_prompt := ""                    # this frame's prompt / status lines for ui/hud.gd (the `hud` Label is data only)
var env: Node3D                         # world/env.gd (sun + WorldEnvironment + quality)
var map: Control                        # ui/map_screen.gd
var planes: Array[Node3D] = []          # parked planes on the KGMU apron (client-side props)
var airport: Node3D                     # scheduled KGMU traffic and approach lighting
var apron := Transform3D()              # plane spawn: KGMU apron, nose along the runway
var bars := {}                          # HUD ProgressBars: stamina, fuel
var wj := {}                            # world.json (map screen)
var content: Node3D                     # content/content.gd: NPCs, quests, restaurants, hammock, buses, photo
var menus: CanvasLayer                  # ui/menus.gd: title, loading, pause
var wildlife: Node3D                    # world/wildlife.gd
var zoo: Node3D                         # world/zoo.gd, builds only near Cleveland Park
var hour_arg := -1.0                    # debug: --hour=H
var _save_t := 0.0
var _pause_escape_frame := -1  # menus.gd marks Esc consumed while the paused tree resumes
var _boundary_return := Vector2.INF
var boundary_notice_alpha := 0.0
var boundary_notice_text := ""
var _boundary_hold := 0.0
var _boundary_probe_t := 0.0
var _boundary_ahead := false
var _airport_lena: Node3D
var _physics_tier := ""
var detail_radius_m := 150.0       # current eased fine-detail radius, read by world and crowd
var detail_radius_target_m := 150.0
var hour: float:                        # game clock (env.gd owns it); debug: --hour=H, F2 +1 h
	get: return env.hour if env else 18.5
	set(v):
		if env: env.set_hour(v)

func _ready():
	get_tree().auto_accept_quit = false  # the window's close button goes through quit_now (instant, saved)
	if ENV.first_launch_tier():  # Iris Xe class laptop: Low on the Mobile renderer, from a quick restart
		OS.set_restart_on_exit(true, OS.get_cmdline_args())
		get_tree().quit()
		return
	_apply_physics_tier(ENV.load_quality())
	for a in args:
		if a.begins_with("--hour="):
			hour_arg = float(a.trim_prefix("--hour="))
	for l in JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json")):
		lm[l.id] = Vector3(l.x, 0, l.z)
		lmx[l.id] = Transform3D(Basis(Vector3.UP, deg_to_rad(-l.heading_deg)), lm[l.id])
		if l.get("statue"):
			statues.append(l.id)
	wj = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	checkpoints = _trial_points(wj)
	_ride_setup(wj)
	players.name = "Players"
	add_child(players)
	spawner.name = "Spawner"
	spawner.spawn_path = ^"../Players"
	spawner.spawn_function = _spawn_player
	add_child(spawner)
	if FileAccess.file_exists(SAVE):
		save = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
	if dedicated:
		_host(false)
	elif "--join" in args:
		_join(args[args.find("--join") + 1])
	else:
		_title()

# Low's reduced tick cost is paired with interpolation so visible motion still
# updates on every rendered frame. Reapply when the Settings quality changes.
func _apply_physics_tier(q: String):
	var tier := ENV.effective_quality(q)
	if tier == _physics_tier:
		return
	_physics_tier = tier
	var low := tier == "Low"
	Engine.physics_ticks_per_second = 30 if low else 60
	Engine.max_physics_steps_per_frame = 3 if low else 8
	get_tree().physics_interpolation = low
	print("PHYSICS tier=%s ticks=%d max_steps=%d interpolation=%s" % [tier,
		Engine.physics_ticks_per_second, Engine.max_physics_steps_per_frame, get_tree().physics_interpolation])

# --- session -------------------------------------------------------------------

# First launch / quit to title: loading screen with a tip, build the world, then the title over the
# live world. Checks that call _offline() straight away find the world built and get no title.
func _title():
	menus = MENUS.new()
	menus.main = self
	add_child(menus)
	var l: Control = menus.show_loading()
	await get_tree().process_frame
	await get_tree().process_frame
	_start()
	await WARMUP.run(get_tree(), self)   # pipelines built behind the loading screen (world/pipeline_warmup.gd)
	l.queue_free()
	if me() == null:
		env.load_state({"season": "fall", "hour": 18.5, "frozen": true})  # title: Codex's vista, 18:30 in fall
		_title_vista()
		menus.show_title()
		env.auto_quality(get_node("World"))  # first launch: the desktop tier from a frame-time probe (env.gd)

# The title camera (polish round): Codex's deck pose (menu_vista.json: 1.75 m over the rail, 24 m from the crest) had the
# white sheets fill the frame; now 66 m downstream and 20 m up over the gorge, looking up the Reedy: the pools, the
# ledges and the cascade under the Liberty Bridge's masts and cables, the lawns either side, downtown and the river
# beyond. In the Liberty Bridge / Falls Park frame, as menu_vista.json.
const TITLE_CAM := {"position_m": [0.0, 20.0, -66.0], "look_at_m": [0.0, -4.0, 22.0], "vertical_fov_degrees": 45.0}
func _title_vista():
	if menus.vista.is_empty() and FileAccess.file_exists(menus.VISTA):
		menus.vista = JSON.parse_string(FileAccess.get_file_as_string(menus.VISTA))
	if menus.vista is Dictionary and menus.vista.has("camera"):
		for k in TITLE_CAM:
			menus.vista.camera[k] = TITLE_CAM[k]

func begin(new_game: bool):
	var l: Control = menus.show_loading()
	await get_tree().process_frame
	await get_tree().process_frame
	if new_game:
		save = {"bucks": STARTER_BUCKS, "owned": [], "found": [], "outfit": save.get("outfit", "casual"), "free_play": free_play()}
		if FileAccess.file_exists(SAVE):  # the wardrobe's look (docs/CHECKPOINT-wardrobe.md) carries over like the outfit
			var old = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
			if old is Dictionary and old.get("appearance") is Dictionary:
				save.appearance = old.appearance
		env.load_state({})  # fall, 18:30 (DESIGN.md default)
		FileAccess.open(SAVE, FileAccess.WRITE).store_string(JSON.stringify(save))
	else:
		env.load_state(save.get("time", {}))
	menus.hide_title()
	if me() == null:
		_offline()
	# perf round: the loading screen stays until the place round the rider has streamed in (its tiles within 450 m;
	# landmark glbs keep loading on threads behind it), the world's per-frame build budget raised meanwhile; at least
	# 1 s, at most 20 s of game time
	var w: Node3D = get_node("World")
	var at := Vector2(me().global_position.x, me().global_position.z) if me() else Vector2.ZERO
	w.pump_budget_ms = 24.0
	menus.progress_src = func(): return w.ring_progress(at, 450.0, false)
	var t0 := Time.get_ticks_msec()
	var min_t := get_tree().create_timer(1.0)
	var max_t := get_tree().create_timer(20.0)
	while min_t.time_left > 0.0 or (w.ring_progress(at, 450.0, false) < 1.0 and max_t.time_left > 0.0):
		await get_tree().process_frame
	print("CONTINUE ready in %d ms (place round the rider %.0f %%)" % [Time.get_ticks_msec() - t0, 100.0 * w.ring_progress(at, 450.0, false)])
	menus.progress_src = Callable()
	var tg := Time.get_ticks_msec()   # the landmark glbs round the rider (the falls, the bridge) are on threads: give them up to 10 s, so the warm-up sees their meshes
	while w.ring_progress(at, 450.0, true) < 1.0 and Time.get_ticks_msec() - tg < 10000:
		await get_tree().process_frame
	await WARMUP.run(get_tree(), self)   # what the rider's ring added since the title's warm-up
	w.pump_budget_ms = w.STREAM_BUDGET_MS
	l.queue_free()

func to_title():
	save_time()
	var p := me()
	if p:
		p.free()
	menus.show_title()
	env.frozen = true

# The clock and season live in save.json ("time"), written on pause, title, quit and every 30 s.
func save_time():
	if env == null:
		return
	save.time = env.state()
	if econ.has(multiplayer.get_unique_id()):
		econ[multiplayer.get_unique_id()].time = save.time
	FileAccess.open(SAVE, FileAccess.WRITE).store_string(JSON.stringify(save))

func set_season(s: String):
	env.set_season(s)
	save_time()

func _notification(what):
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_now()

# Quit (menu, window close): save, then end the process at the OS level on desktop. A normal SceneTree quit frees
# every node of the streamed world, its MultiMeshes and physics shapes first, which took Bennett's laptop a long
# time. Phones, the web and headless checks quit the normal way.
func quit_now():
	save_time()
	if not OS.has_feature("mobile") and not OS.has_feature("web") and DisplayServer.get_name() != "headless":
		OS.kill(OS.get_process_id())
	get_tree().quit()

static func loading_tip() -> String:
	var t: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/tips.json")).tips
	return t.pick_random().text

func _start():
	if has_node("World"):
		return  # already built (title screen, then Continue / a check's _offline)
	var t := Time.get_ticks_msec()
	var world: Node3D = load("res://world/world_builder.gd").new()
	world.name = "World"
	world.world_json = wj  # one parse of world.json (the builder only reads it)
	world.server = dedicated
	if world.has_method("set_detail_bubble"):
		world.set_detail_bubble(Vector2(lm.liberty_bridge.x, lm.liberty_bridge.z), detail_radius_m)
	add_child(world)
	_ground_points(world.terrain)
	if dedicated:
		print("SERVER world built in %d ms, storefront colliders=%d" % [Time.get_ticks_msec() - t, world.stats.get("storefronts", 0)])
		return
	env = ENV.new()
	add_child(env)
	env.load_state(save.get("time", {}))
	if hour_arg >= 0.0:
		env.set_hour(hour_arg)
	env.changed.connect(func(): if world.season != env.season: world.apply_season(env.season))
	world.apply_season(env.season)
	if menus == null:
		menus = MENUS.new()
		menus.main = self
		add_child(menus)
	_planes(world)
	airport = AIRPORT.new()
	airport.name = "AirportTraffic"
	add_child(airport)
	airport.setup(self, world, wj, apron)
	var crowd := get_node_or_null("/root/Crowd")  # its trolley's stops get their signs (docs/CHECKPOINT-roads.md hand-off)
	if crowd and crowd.has_method("_main") and crowd._main() == self and crowd.trolley:
		world.place_trolley_stops(crowd.trolley)
	if multiplayer.is_server() or multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		content = CONTENT.new()
		content.main = self
		add_child(content)
	if not dedicated:  # ambient life (world/wildlife.gd), client-side
		wildlife = load("res://world/wildlife.gd").new()
		wildlife.main = self
		add_child(wildlife)
		zoo = load("res://world/zoo.gd").new()
		zoo.main = self
		add_child(zoo)
	for p in checkpoints:
		var ring := MeshInstance3D.new()
		ring.mesh = CylinderMesh.new()
		ring.mesh.top_radius = CP_RADIUS
		ring.mesh.bottom_radius = CP_RADIUS
		ring.mesh.height = 0.3
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.9, 0.8, 0.2, 0.5)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ring.material_override = m
		ring.position = p + Vector3.UP * 0.2
		add_child(ring)
	_hud()

# Everything placed from landmarks.json / world.json x,z gets its y from the terrain.
func _ground_points(t: Node3D):
	var w := get_node("World")
	for id in lm:
		lm[id].y = w.landmarks[id].position.y if w.landmarks.has(id) else t.height(lm[id].x, lm[id].z)  # bridge: deck height
		lmx[id].origin.y = lm[id].y
	for a in [checkpoints, ride_points]:
		for i in a.size():
			a[i].y = t.height(a[i].x, a[i].z)
	passenger.y = t.height(passenger.x, passenger.z)

# Terrain (the falls glb's surface in its footprint), or a deck / the Springer St embankment over it, plus the ribbon drawn
# there (world_builder.ground_y: trail, street, walk); under: a trail walker, who goes
# through the Springer St tunnel instead of over the road embankment above it.
func ground(xz: Vector2, under := false, lift := true) -> Vector3:  # lift false: the terrain / deck under the ribbon (crowd, cars add their own)
	var w := get_node_or_null("World")
	return Vector3(xz.x, w.ground_y(xz, under, lift) if w else 0.0, xz.y)  # world-content round: the top of the drawn surface

# KGMU: planes park on the apron nearest the airport landmark (else 120 m east of it), nose along the runway.
func _planes(world: Node3D):
	var at := Vector2(lm.kgmu_downtown_airport.x + 120, lm.kgmu_downtown_airport.z)
	var best := 1500.0
	for a in wj.get("aprons", []):
		var c := Vector2.ZERO
		for q in a:
			c += Vector2(q[0], q[1]) / a.size()
		if c.distance_to(Vector2(lm.kgmu_downtown_airport.x, lm.kgmu_downtown_airport.z)) < best:
			best = c.distance_to(Vector2(lm.kgmu_downtown_airport.x, lm.kgmu_downtown_airport.z))
			at = c
	apron = Transform3D(lmx.kgmu_downtown_airport.basis, ground(at) + Vector3.UP * 0.5)
	for i in 2:
		var pl: Node3D = PLAYER.plane_visual()
		pl.name = "plane_%d" % i
		pl.transform = apron.translated_local(Vector3(i * 16.0, -0.5, 0))
		add_child(pl)
		planes.append(pl)
	if world.hangar_parking:  # a spare plane in the hangar nearest the apron (Codex plane_parking)
		var pl: Node3D = PLAYER.plane_visual()
		pl.name = "plane_hangar"
		pl.transform = world.hangar_parking[0]
		add_child(pl)
		planes.append(pl)

# F: into the nearest parked plane, or out of the plane once stopped on the ground.
func _plane_use(p: Node3D) -> bool:
	if p.mode == "plane":
		if p.is_on_floor() and absf(p.speed) < 3.0:
			var parked_planes := planes.filter(func(x): return not x.visible)
			var pl: Node3D = parked_planes.front() if not parked_planes.is_empty() else null
			if pl:
				pl.global_transform = Transform3D(Basis(Vector3.UP, p.rotation.y), p.global_position + Vector3.DOWN * 0.0)
				pl.visible = true
			p.mode = "walk"
			p.rotation = Vector3(0, p.rotation.y, 0)
			p.global_position += Basis(Vector3.UP, p.rotation.y) * Vector3(-6, 1, 0)
			msg = "Out of the plane."
		else:
			msg = "Land and stop before getting out."
		return true
	for pl in planes:
		if pl.visible and _flat(pl.global_position, p.global_position) < PLANE_RADIUS:
			if "plane" not in save.owned and not free_play():
				msg = "You need a pilot licence (quest from Lena at KGMU)."
				return true
			pl.visible = false
			p.mode = "plane"
			p.global_transform = Transform3D(pl.global_basis, pl.global_position + Vector3.UP * 0.5)
			p.speed = 0.0
			p.thr = 0.0
			p.gear_down = true
			msg = "Throttle W/S, pitch Up/Down, roll A/D, yaw Q/E, gear G. F to get out when stopped."
			return true
	return false

func _on_crash():
	var p := me()
	var audio := get_node_or_null("/root/Audio")
	if audio:
		audio.play_event("plane_touchdown", null, 4.0)
	if p:
		p.global_transform = apron
		p.velocity = Vector3.ZERO
		msg = "Crashed! Towed back to KGMU. Touch down under 3 m/s with the gear down."

func _offline():
	_start()
	players.add_child(_spawn_player(1))
	hello.rpc_id(1, save)

func _host(local_player: bool):
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT)
	if err != OK:
		push_error("create_server failed: %s" % err)
		get_tree().quit(1)
		return
	multiplayer.multiplayer_peer = peer
	multiplayer.peer_connected.connect(func(id): spawner.spawn(id))
	multiplayer.peer_disconnected.connect(_on_left)
	print("SERVER listening on %d" % PORT)
	_start()
	if local_player:
		spawner.spawn(1)
		hello.rpc_id(1, save)

func _join(ip: String):
	var peer := ENetMultiplayerPeer.new()
	peer.create_client(ip, PORT)
	multiplayer.multiplayer_peer = peer
	multiplayer.connected_to_server.connect(func(): hello.rpc_id(1, save))
	multiplayer.connection_failed.connect(func(): print("CLIENT connection failed"); get_tree().quit(1))
	multiplayer.server_disconnected.connect(func(): print("CLIENT server gone"); get_tree().quit(0 if check else 1))
	_start()

func _spawn_player(id) -> Node:
	var p: CharacterBody3D = PLAYER.new()
	p.name = str(id)
	if str(id) == str(multiplayer.get_unique_id()):
		p.free_play = free_play()
	p.position = ground(Vector2(lm.unity_park.x + 8 + (int(id) % 7) * 2, lm.unity_park.z)) + Vector3.UP
	p.crashed.connect(_on_crash)
	p.plane_requested.connect(_spawn_free_plane.bind(p))
	return p

func _spawn_free_plane(p: Node3D):
	if p != me() or not free_play() or not p.can_select_vehicle(): return
	var debug_start_ms := Time.get_ticks_msec()
	var world := get_node("World")
	var at := Vector2(p.global_position.x, p.global_position.z)
	var candidates := []
	# Prefer nearby roads with room for the wing span and a clear takeoff run.
	for road in wj.get("roads", []):
		for i in range(1, road.pts.size()):
			var a := Vector2(road.pts[i - 1][0], road.pts[i - 1][1])
			var b := Vector2(road.pts[i][0], road.pts[i][1])
			var q := Geometry2D.get_closest_point_to_segment(at, a, b)
			if q.distance_squared_to(at) < 250000.0 and a.distance_to(b) > 10.0:
				candidates.append([q.distance_squared_to(at), q, (b - a).normalized()])
	# Fields are also valid: sample a deterministic spiral with several headings.
	for i in 192:
		var q := at + Vector2.from_angle(i * 2.39996) * sqrt(float(i)) * 35.0
		for angle in [0.0, PI / 4.0, PI / 2.0, PI * 0.75]:
			candidates.append([q.distance_squared_to(at) + 25.0, q, Vector2.from_angle(angle)])
	candidates.sort_custom(func(a, b): return a[0] < b[0])
	# One nearby-furniture pass for the search; scanning every city prop for each
	# candidate made a selector action take several seconds in built-up places.
	var blocking_props: Array[Vector2] = []
	for kind in world.props:
		if not ["lamp", "light", "sign", "bench", "kiosk", "stop", "bollard", "hydrant", "pole", "fence", "guardrail"].any(func(word): return String(kind).contains(word)):
			continue
		for xf: Transform3D in world.props[kind]:
			var pos := Vector2(xf.origin.x, xf.origin.z)
			if pos.distance_squared_to(at) < 400000.0:
				blocking_props.append(pos)
	for candidate in candidates:
		var q: Vector2 = candidate[1]
		var direction: Vector2 = candidate[2]
		var base_y: float = world.ground_y(q)
		var clear := is_finite(base_y)
		for forward in [-8.0, 0.0, 10.0, 25.0, 45.0, 65.0, 85.0]:
			for side in [-6.0, 0.0, 6.0]:
				var sample_: Vector2 = q + direction * forward + direction.orthogonal() * side
				if not FOCUS.contains(sample_) or not world._free_spot(sample_, false):
					clear = false
					break
				var y: float = world.ground_y(sample_)
				if not is_finite(y) or absf(y - base_y) > 0.35 + absf(forward) * 0.06:
					clear = false
					break
				var interact := get_node_or_null("/root/Interact")
				if interact and interact.swim:
					var water: Dictionary = interact.swim.water_at(sample_)
					if float(water.get("depth", 0.0)) > 0.2:
						clear = false
						break
			if not clear: break
		if not clear or not _plane_run_clear(world, q, direction, blocking_props): continue
		p.set_meta("plane_search_ms", Time.get_ticks_msec() - debug_start_ms)
		world.stream([q])  # build the near ring now; queue the far ring as on normal teleports
		world.terrain.stream(q)
		p.set_meta("plane_stream_ms", Time.get_ticks_msec() - debug_start_ms - int(p.get_meta("plane_search_ms")))
		p.mode = "plane"
		p.rotation = Vector3(0, atan2(-direction.x, -direction.y), 0)
		# The authored airplane's three tire bottoms are at model y≈0.007,
		# at local x=±1.12,z≈0 and x=0,z≈-2.75. Set the collider foot
		# against the highest sampled tire contact so the plane taxis on its
		# wheels instead of hovering above a clear but slightly sloped field.
		var right: Vector2 = direction.orthogonal()
		var gear_y: float = maxf(world.ground_y(q + direction * 2.75),
			maxf(world.ground_y(q + right * 1.12),world.ground_y(q - right * 1.12)))
		p.global_position = Vector3(q.x, gear_y + 0.02, q.y)
		p.speed = 0.0
		p.velocity = Vector3.ZERO
		p.thr = 0.0
		p.gear_down = true
		msg = "Plane ready. W adds throttle; Down lifts the nose. F exits after landing."
		return
	msg = "No clear takeoff run nearby. Try an open field or a wider road."

func _plane_run_clear(world: Node3D, start: Vector2, direction: Vector2, blocking_props: Array[Vector2]) -> bool:
	# The grade/building pass above covers the swept wing footprint. Check the
	# streamed tree index and fixed roadside furniture along the full run too.
	for along in range(-8, 91, 8):
		for side in [-6.0, 0.0, 6.0]:
			if not world.trees_near(start + direction * along + direction.orthogonal() * side, 3.2).is_empty():
				return false
	var a := start - direction * 8.0
	var b := start + direction * 90.0
	for pos in blocking_props:
		if pos.distance_squared_to(start) > 11000.0: continue
		if pos.distance_to(Geometry2D.get_closest_point_to_segment(pos, a, b)) < 7.5:
			return false
	return true

func _on_left(id):
	econ.erase(id)
	trial.erase(id)
	ride.erase(id)
	if multiplayer.is_server():
		_ride_sync()
	var p := players.get_node_or_null(str(id))
	if p:
		p.queue_free()
	if check:
		print("SERVER client left; peers seen=2")
		get_tree().quit(0)

func me() -> Node:
	return players.get_node_or_null(str(multiplayer.get_unique_id()))

# --- economy (server authoritative) --------------------------------------------

# ponytail: server trusts the client's local save on join; move saves server-side when bucks matter.
@rpc("any_peer", "call_local", "reliable")
func hello(client_save: Dictionary):
	var id := multiplayer.get_remote_sender_id()
	econ[id] = client_save.duplicate(true)  # v2 adds outfit, flags, quests, done, tips (content.gd)
	econ[id].bucks = int(client_save.get("bucks", 0))
	for k in ["owned", "found"]:
		econ[id][k] = client_save.get(k, [])
	if dedicated or check:
		print("SERVER hello from %d peers=%d" % [id, multiplayer.get_peers().size() + 1])
	set_save.rpc_id(id, econ[id], "Welcome! Ride the trail at Unity Park for Rabbit Bucks.")
	if id != 1:
		ride_passenger.rpc_id(id, ride_host)  # a late joiner sees a ride already under way

@rpc("any_peer", "call_local", "reliable")
func buy(item: String):
	var id := multiplayer.get_remote_sender_id()
	var e: Dictionary = econ.get(id, {})
	var p := players.get_node_or_null(str(id))
	var why := ""
	if e.is_empty() or p == null or _flat(p.global_position, counter()) > SHOP_RADIUS:
		why = "Visit the Swamp Rabbit Cafe to shop."
	elif item not in PRICES or item in e.owned:
		why = "Already owned."
	elif item == "ebike" and "bike" not in e.owned:
		why = "Buy the bike first."
	elif e.bucks < PRICES[item]:
		why = "Need %d Rabbit Bucks." % PRICES[item]
	else:
		e.bucks -= PRICES[item]
		e.owned.append(item)
		why = "Bought %s! Tab / Y / Mode to switch." % item
	set_save.rpc_id(id, e, why)

# The outfit as a saved value (ui/wardrobe.gd writes save.appearance; the crowd's riders read save.outfit). The Cafe's
# "Wear:" buttons are gone (the wardrobe replaced them); this setter stays for tools/check_activities.gd's wardrobe step.
@rpc("any_peer", "call_local", "reliable")
func wear(o: String):
	var id := multiplayer.get_remote_sender_id()
	if econ.has(id) and o in PLAYER.OUTFITS:
		econ[id].outfit = o
		set_save.rpc_id(id, econ[id], "Wearing: " + o)

@rpc("authority", "call_local", "reliable")
func set_save(s: Dictionary, text: String):
	save = s
	msg = text
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	f.store_string(JSON.stringify(save))
	if me():
		_apply_play(me())
		me().outfit = save.get("outfit", "casual")

# Free play / creative mode (world-content round, Bennett: "an exploration / creative mode vs the minigame mode"): Settings
# toggle, mirrored in user://settings.json ("free_play") and the save ("free_play"): every vehicle (bike, ebike, skates,
# trishaw, jetpack; the plane at KGMU without the licence) and every wardrobe look, sprint without tiring.
const FREE_MODES := ["walk", "bike", "ebike", "skates", "trishaw", "jetpack"]
func free_play() -> bool:
	if save.has("free_play"):
		return bool(save.free_play)
	var st = JSON.parse_string(FileAccess.get_file_as_string(PLAYER.SETTINGS)) if FileAccess.file_exists(PLAYER.SETTINGS) else null
	return st is Dictionary and bool(st.get("free_play", false))

func set_free_play(on: bool):
	save.free_play = on
	if econ.has(multiplayer.get_unique_id()):
		econ[multiplayer.get_unique_id()].free_play = on
	var st = JSON.parse_string(FileAccess.get_file_as_string(PLAYER.SETTINGS)) if FileAccess.file_exists(PLAYER.SETTINGS) else {}
	if not st is Dictionary:
		st = {}
	st.free_play = on
	FileAccess.open(PLAYER.SETTINGS, FileAccess.WRITE).store_string(JSON.stringify(st))
	FileAccess.open(SAVE, FileAccess.WRITE).store_string(JSON.stringify(save))
	if me():
		_apply_play(me())
	msg = "Free play: every vehicle and look unlocked." if on else "Free play off: vehicles as earned."

func _apply_play(p: Node):
	var fp := free_play()
	p.free_play = fp
	p.allowed = FREE_MODES.duplicate() if fp else ["walk"] + save.get("owned", [])

# Cafe points: the v2 glb's `counter` / `entrance` empties when placed, else v1's local offsets.
func counter() -> Vector3:
	return anchor("swamp_rabbit_cafe", "counter", lmx.swamp_rabbit_cafe * COUNTER)

func door() -> Vector3:
	return anchor("swamp_rabbit_cafe", "entrance", lmx.swamp_rabbit_cafe * DOOR)

func anchor(id: String, n: String, fallback: Vector3) -> Vector3:
	var w := get_node_or_null("World")
	return w.anchors[id][n] if w and w.anchors.has(id) and w.anchors[id].has(n) else fallback

func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func _now() -> float:
	return clock

func _award(id: int, bucks: int, text: String):
	econ[id].bucks += bucks
	set_save.rpc_id(id, econ[id], text)

# --- photo hunt: 100 bucks once per statue per save -------------------------------

func near_statue(pos: Vector3) -> String:
	for sid in statues:
		if _flat(pos, lm[sid]) < PHOTO_RADIUS:
			return sid
	return ""

# F / gamepad X / touch "Use": statue photo, trishaw passenger pickup (fast travel opens client-side).
@rpc("any_peer", "call_local", "reliable")
func use_action():
	var id := multiplayer.get_remote_sender_id()
	var p := players.get_node_or_null(str(id))
	if p == null or not econ.has(id):
		return
	var sid := near_statue(p.global_position)
	if _flat(p.global_position, passenger) < 4.0:
		_ride_start(id, p)
	elif sid == "":
		note.rpc_id(id, "Get within 3 m of a bronze statue to take its photo.")
	elif "photo:" + sid in econ[id].found:
		note.rpc_id(id, "Already photographed.")
	else:
		econ[id].found.append("photo:" + sid)
		_award(id, PHOTO_BUCKS, "Photo! +%d Rabbit Bucks (%d/%d statues)" % [PHOTO_BUCKS,
			econ[id].found.filter(func(f): return f.begins_with("photo:")).size(), statues.size()])

# --- Fly Ball at Fluor Field (Codex landing formula, field-local coords) -------------

func _outfield(pos: Vector3) -> bool:
	var l: Vector3 = lmx.fluor_field.affine_inverse() * pos
	var theta := atan2(l.x, HOME.z - l.z)
	var r := Vector2(l.x, HOME.z - l.z).length()
	return absf(theta) <= PI / 4 and r >= 45 and r <= 123 - 34 * absf(theta / (PI / 4))

func _landing() -> Vector3:
	var theta := randf_range(-PI / 4, PI / 4)
	var r := randf_range(45, 123 - 34 * absf(theta / (PI / 4)))
	return lmx.fluor_field * Vector3(r * sin(theta), 0, HOME.z - r * cos(theta))

func _fly_tick(id: int, p: Node3D, now: float):
	var f: Dictionary = fly.get(id, {})
	var inside := _outfield(p.global_position)
	if f.is_empty():
		if inside:
			fly[id] = {"n": 0, "flying": false, "at": now + 1.0}
			_notify(id, "Fly Ball! Catch %d balls: be within 2 m where each lands." % BALLS)
		return
	if f.get("done"):
		if not inside:
			fly.erase(id)  # re-arm after leaving the outfield
		return
	if not f.flying and now >= f.at:
		f.flying = true
		f.t0 = now
		f.land = _landing()
		ball.rpc_id(id, lmx.fluor_field * HOME, f.land, FLIGHT)
	elif f.flying and now - f.t0 >= FLIGHT:
		f.flying = false
		f.n += 1
		f.at = now + BALL_GAP
		if _flat(p.global_position, f.land) <= 2.0:
			_award(id, CATCH_BUCKS, "Caught %d/%d! +%d Rabbit Bucks" % [f.n, BALLS, CATCH_BUCKS])
			if id == multiplayer.get_unique_id():
				minigame_fly_catch()
			else:
				minigame_fly_catch.rpc_id(id)
		else:
			_notify(id, "Missed %d/%d" % [f.n, BALLS])
		f.done = f.n >= BALLS

@rpc("authority", "call_local", "reliable")
func minigame_fly_catch():
	var ix := get_node_or_null("/root/Interact")
	if ix and ix.get("explore") and ix.explore.get("minigames"):
		ix.explore.minigames.notify_fly_catch()

@rpc("authority", "call_local", "reliable")
func ball(from: Vector3, to: Vector3, secs: float):
	if hud == null:
		return
	var m := MeshInstance3D.new()
	m.mesh = SphereMesh.new()
	m.mesh.radius = 0.4
	m.mesh.height = 0.8
	add_child(m)
	var ring := MeshInstance3D.new()
	ring.mesh = CylinderMesh.new()
	ring.mesh.top_radius = 2.0
	ring.mesh.bottom_radius = 2.0
	ring.mesh.height = 0.1
	ring.position = to + Vector3.UP * 0.1
	add_child(ring)
	balls.append({"m": m, "ring": ring, "a": from, "b": to, "t0": _now(), "T": secs})

# --- cafe delivery: 3 in a row, 90 s each ---------------------------------------------

# Storefront modules within 600 m of the cafe door; the cafe is ~2.7 km from Main St, so fall back to
# a point just outside building footprints within 600 m. ponytail: fixed pool, recomputed per start.
func _delivery_targets() -> Array:
	var world := get_node_or_null("World")
	var out := []
	if world == null:
		return out
	for id in world.kit:
		for t: Transform3D in world.kit[id]:
			var front := t * Vector3(0, 0, -5.5)
			if _flat(front, door()) < DELIVERY_RANGE:
				out.append(front)
	if out.size() >= 3:
		return out
	for c: Vector2 in world.bld_spots:
		var v := Vector3(c.x, 0, c.y)
		if _flat(v, door()) < DELIVERY_RANGE and _flat(v, door()) > 60:
			out.append(v)
	return out

# Custom deliveries (events/events_content.json): start at `from`, then visit `to` points in order.
var pending_dlv := {}  # peer -> {from: Vector3, to: Array[Vector3]}
func custom_delivery(id: int, from: Vector3, to: Array):
	pending_dlv[id] = {"from": from, "to": to}

func _net(fn: String, id: int, kind: String):
	var net := get_node_or_null("/root/Net")
	if net and net.has_method(fn):
		net.call(fn, id, kind)

func _dlv_tick(id: int, p: Node3D, now: float):
	var d: Dictionary = dlv.get(id, {})
	if d.is_empty():
		var pd: Dictionary = pending_dlv.get(id, {})
		if pd and _flat(p.global_position, pd.from) < 4.0 and pd.to.size() > 0:
			pending_dlv.erase(id)
			dlv[id] = {"n": 0, "pool": pd.to, "t0": now, "target": pd.to[0], "seq": true, "total": pd.to.size()}
			deliver_to.rpc_id(id, dlv[id].target, DELIVERY_TIME)
			_notify(id, "Delivery 1/%d: follow the arrow, %d s" % [pd.to.size(), DELIVERY_TIME])
			_net("race_started", id, "delivery")
		elif _flat(p.global_position, door()) < 2.5:
			var pool := _delivery_targets()
			if pool.size() < 3:
				return
			var net := get_node_or_null("/root/Net")
			var r := RandomNumberGenerator.new()
			r.seed = int(net.crowd_seed) if net else randi()  # racers share the same targets
			dlv[id] = {"n": 0, "pool": pool, "t0": now, "target": pool[r.randi() % pool.size()], "rng": r, "total": 3}
			deliver_to.rpc_id(id, dlv[id].target, DELIVERY_TIME)
			_notify(id, "Delivery 1/3: follow the arrow, %d s" % DELIVERY_TIME)
			_net("race_started", id, "delivery")
		return
	if _flat(p.global_position, d.target) < 4.0:
		d.n += 1
		_award(id, DELIVERY_BUCKS, "Delivered %d/%d! +%d Rabbit Bucks" % [d.n, d.total, DELIVERY_BUCKS])
		if d.n >= d.total:
			dlv.erase(id)
			deliver_to.rpc_id(id, Vector3.ZERO, -1.0)
			_net("race_finished", id, "delivery")
			return
		d.t0 = now
		d.target = d.pool[d.n] if d.get("seq") else (d.pool[d.rng.randi() % d.pool.size()] if d.has("rng") else d.pool.pick_random())
		deliver_to.rpc_id(id, d.target, DELIVERY_TIME)
	elif now - d.t0 > DELIVERY_TIME:
		dlv.erase(id)
		deliver_to.rpc_id(id, Vector3.ZERO, -1.0)
		_notify(id, "Delivery failed: out of time.")

@rpc("authority", "call_local", "reliable")
func deliver_to(pos: Vector3, secs: float):
	target = pos if secs > 0 else null
	target_end = _now() + secs

# --- trishaw ride at Unity Park ----------------------------------------------------------

# Passenger waits at the trail point nearest the Roger C. Peace center; the loop is the trail vertex
# closest to ~106 m out at 45/135/225/315 deg around Unity Park (square of side ~150 m, ~600 m round).
func _ride_setup(w: Dictionary):
	var best := INF
	var near := []
	for line in w.trail:
		for q in line:
			var v := Vector3(q[0], 0, q[1])
			if v.distance_to(lm.get("roger_c_peace_center", Vector3.ZERO)) < best:
				best = v.distance_to(lm.roger_c_peace_center)
				passenger = v
			var d := v.distance_to(lm.unity_park)
			if d > 60 and d < 170:
				near.append(v)
	ride_points.clear()
	for k in 4:
		var ang := PI / 4 + k * PI / 2
		var want: Vector3 = lm.unity_park + Vector3(sin(ang), 0, -cos(ang)) * 106.0
		var pick := want
		for v: Vector3 in near:
			if v.distance_to(want) < pick.distance_to(want) or pick == want:
				pick = v
		ride_points.append(pick)

func ride_length() -> float:
	var pts: Array = [passenger] + ride_points + [passenger]
	var L := 0.0
	for i in pts.size() - 1:
		L += _flat(pts[i], pts[i + 1])
	return L

func _ride_start(id: int, p: Node3D):
	if p.mode != "trishaw":
		note.rpc_id(id, "Switch to the trishaw (Tab / Y / Mode) to give rides.")
	elif ride.has(id) or busy(id):
		note.rpc_id(id, "Finish your current mini-game first.")
	else:
		ride[id] = {"next": 0, "events": 0, "ts": clock, "pos": p.global_position, "speed": 0.0, "yaw": p.rotation.y}
		_ride_sync()
		_notify(id, "Passenger aboard! Smooth ride through 4 checkpoints, then back here.")

# Server: tell every peer whose trishaw carries the (single) passenger NPC, so co-op clients see it seated too.
func _ride_sync():
	var id: int = ride.keys().min() if not ride.is_empty() else 0
	if id != ride_host:
		ride_passenger.rpc(id)

@rpc("authority", "call_local", "reliable")
func ride_passenger(id: int):
	ride_host = id

# 10 Hz samples of the (client-synced) rider: speed change > 4 m/s^2 or turn > 120 deg/s = hard event.
# ponytail: samples synced positions, so network jitter can add events; sample on the client if it bites.
func _ride_tick(id: int, p: Node3D, now: float):
	var r: Dictionary = ride.get(id, {})
	if r.is_empty():
		return
	if p.mode != "trishaw":
		ride.erase(id)
		_ride_sync()
		_notify(id, "Ride cancelled: passenger needs the trishaw.")
		return
	var dt: float = now - r.ts
	if dt >= 0.1:
		var spd := _flat(p.global_position, r.pos) / dt
		var turn := rad_to_deg(absf(wrapf(p.rotation.y - r.yaw, -PI, PI))) / dt
		if absf(spd - r.speed) / dt > HARD_ACCEL or turn > HARD_TURN:
			r.events += 1
		r.merge({"ts": now, "pos": p.global_position, "speed": spd, "yaw": p.rotation.y}, true)
	var goal: Vector3 = ride_points[r.next] if r.next < 4 else passenger
	if _flat(p.global_position, goal) < CP_RADIUS:
		r.next += 1
		if r.next > 4:
			ride.erase(id)
			_ride_sync()
			var score: int = max(RIDE_FLOOR, RIDE_START - RIDE_PENALTY * r.events)
			_award(id, score, "Ride complete, %d bumps: +%d Rabbit Bucks" % [r.events, score])
		else:
			_notify(id, "Checkpoint %d/4, bumps so far: %d" % [r.next, r.events])

# --- fast travel ------------------------------------------------------------------------

func hubs() -> Array:
	# The Furman asset's entrance is on its local +Z shore lawn. A world-Z
	# offset used to land on the peninsula behind the tower's enclosing model.
	var furman: Vector3 = lmx.furman_bell_tower * Vector3(0, 1, 34)
	var world := get_node_or_null("World")
	if world and world.landmarks.has("furman_bell_tower"):
		furman = world.landmarks.furman_bell_tower.global_transform * Vector3(0, 1, 34)
	# Falls Park hub: the trail under the Liberty Bridge's south side at world (-25, 66), on dry ground. The bridge's own
	# origin (0, 96) is over the deepened lower pool now (b4 playtest: spawned in the waterfall).
	return [["Downtown / Falls Park", Vector3(lm.liberty_bridge.x - 25.0, lm.liberty_bridge.y + 1.0, lm.liberty_bridge.z - 29.6)],
		["Unity Park", lm.unity_park + Vector3(8, 1, 0)],
		["Swamp Rabbit Cafe", door() + Vector3.UP],
		["Travelers Rest", lmx.travelers_rest_main_st * Vector3(0, 1, -12)],
		["Furman", furman],
		["Paris Mountain State Park", _paris_hub()]]

# landmarks.json still carries the retired corridor-compressed z for its northern entries, so the park hub is
# projected from its real lat/lon into the 1:1 world frame (the frame world.json / focus.json use).
func _paris_hub() -> Vector3:
	var m_lat := 6371000.0 * PI / 180.0
	var lat := 34.92812
	var lon := -82.36886
	var lat0 := 34.84545
	var lon0 := -82.40113
	return Vector3((lon - lon0) * m_lat * cos(deg_to_rad(lat0)), 1.0, -(lat - lat0) * m_lat)

func _travel_open_xz(requested: Vector2) -> Vector2:
	var world := get_node_or_null("World")
	if world == null: return Vector2.INF
	var q: Vector2 = world.safe_spawn(requested)
	var furman: Node3D = world.landmarks.get("furman_bell_tower")
	var furman_entry := Vector2.INF
	if furman:
		var entry: Vector3 = furman.global_transform * Vector3(0, 0, 34)
		furman_entry = Vector2(entry.x, entry.z)
		var local: Vector3 = furman.global_transform.affine_inverse() * Vector3(q.x, furman.global_position.y, q.y)
		# The landmark rect includes its open peninsula and lawn. Pins in the
		# tower/peninsula arrive at the authored entrance-side lawn instead.
		if absf(local.x) < 55.0 and local.z > -60.0 and local.z < 67.0 and world._under_landmark(q):
			q = world.safe_spawn(furman_entry)
	var clear := func(at: Vector2) -> bool:
		if not FOCUS.contains(at) or not world._poly_at(at).is_empty(): return false
		if world._under_landmark(at) and at.distance_to(furman_entry) > 1.0: return false
		var y: float = world.ground_y(at)
		return is_finite(y) and world.terrain.normal(at.x, at.y).y > 0.65
	if clear.call(q): return q
	# For arbitrary map pins inside another landmark hull, find an open point
	# beside it. A failed search refuses travel rather than placing the rider in
	# geometry. OSM building interiors were already moved by safe_spawn().
	for radius in range(4, 85, 4):
		for direction in 16:
			var candidate: Vector2 = world.safe_spawn(q + Vector2.from_angle(direction * TAU / 16.0) * radius)
			if clear.call(candidate): return candidate
	return Vector2.INF

# Nearby physical escape point for P19. Keep this local to the rider: it
# validates both a walkable collider beneath the spot and capsule clearance.
func recover_stuck() -> bool:
	var p := me()
	var world := get_node_or_null("World")
	if p == null or world == null or p.parked or p.mode == "plane":
		return false
	var from := Vector2(p.global_position.x, p.global_position.z)
	var space := get_world_3d().direct_space_state
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.36
	capsule.height = 1.8
	var shape_query := PhysicsShapeQueryParameters3D.new()
	shape_query.shape = capsule
	shape_query.collision_mask = p.collision_mask
	shape_query.exclude = [p.get_rid()]
	for radius in range(2, 33, 2):
		for angle in 16:
			var q: Vector2 = from + Vector2.from_angle(float(angle) * TAU / 16.0) * float(radius)
			if not FOCUS.contains(q) or not world._poly_at(q).is_empty() or world._under_landmark(q):
				continue
			var ground_y: float = world.ground_y(q)
			if not is_finite(ground_y) or world.terrain.normal(q.x, q.y).y < 0.65:
				continue
			var ray := PhysicsRayQueryParameters3D.create(Vector3(q.x, ground_y + 8.0, q.y), Vector3(q.x, ground_y - 8.0, q.y))
			ray.exclude = [p.get_rid()]
			var hit: Dictionary = GROUND_RAY.intersect(space, ray)
			if hit.is_empty() or hit.normal.y < 0.65 or absf(hit.position.y - ground_y) > 1.0:
				continue
			var landing: Vector3 = hit.position + Vector3.UP * 0.16
			shape_query.transform = Transform3D(Basis(), landing + Vector3.UP * 0.9)
			if not space.intersect_shape(shape_query, 1).is_empty():
				continue
			p.global_position = landing
			p.speed = 0.0
			p.velocity = Vector3.ZERO
			msg = "Moved to clear ground nearby."
			return true
	msg = "No clear ground nearby. Try moving the camera or fast travel."
	return false

func busy(id: int) -> bool:
	return trial.get(id, {"next": 0}).next > 0 or (fly.has(id) and not fly[id].get("done")) or dlv.has(id) or ride.has(id) \
		or (has_node("/root/Interact") and get_node("/root/Interact").glide.active)  # no fast travel mid-glide

func near_travel_point(pos: Vector3) -> bool:
	var world := get_node_or_null("World")
	if world:
		for t: Transform3D in world.props.get("trail_sign", []):
			if _flat(pos, t.origin) < TRAVEL_RADIUS:
				return true
	for id in lm:
		if _flat(pos, lm[id]) < TRAVEL_RADIUS:
			return true
	return false

@rpc("any_peer", "call_local", "reliable")
func fast_travel(hub: int):
	var id := multiplayer.get_remote_sender_id()
	var p := players.get_node_or_null(str(id))
	if p == null or hub < 0 or hub >= hubs().size():
		return
	if busy(id):
		note.rpc_id(id, "No fast travel during a mini-game.")
	elif not near_travel_point(p.global_position):
		note.rpc_id(id, "Fast travel from a trail sign or landmark.")
	else:
		var hp: Vector3 = hubs()[hub][1]
		var sp: Vector2 = _travel_open_xz(Vector2(hp.x, hp.z))
		if sp.is_finite():
			teleport.rpc_id(id, Vector3(sp.x, hp.y, sp.y))
			note.rpc_id(id, "Welcome to %s" % hubs()[hub][0])
		else:
			note.rpc_id(id, "No open landing near this destination.")

@rpc("authority", "call_local", "reliable")
func teleport(pos: Vector3, exact := false):
	var p := me()
	if p:
		if not FOCUS.contains(Vector2(pos.x, pos.z)):
			msg = "Greenville ends here. Choose a place inside the map boundary."
			return
		p.global_position = pos if exact else ground(Vector2(pos.x, pos.z)) + Vector3.UP  # onto the terrain unless exact
		p.speed = 0.0
		p.velocity = Vector3.ZERO

# Map (M) fast travel: anywhere, any time, except during a mini-game.
@rpc("any_peer", "call_local", "reliable")
func map_travel(xz: Vector2):
	var id := multiplayer.get_remote_sender_id()
	if players.get_node_or_null(str(id)) == null:
		return
	if not FOCUS.contains(xz):
		note.rpc_id(id, "Greenville ends here. Choose a place inside the map boundary.")
	elif busy(id):
		note.rpc_id(id, "No fast travel during a mini-game.")
	elif get_node("World").elevators.any(func(e): return Vector2(e[1].x, e[1].z).distance_to(xz) < 0.5):  # the Honor Tower top pin
		teleport.rpc_id(id, get_node("World").elevators.filter(func(e): return Vector2(e[1].x, e[1].z).distance_to(xz) < 0.5)[0][1] + Vector3.UP * 0.2, true)
		note.rpc_id(id, "Honor Tower, observation deck")
	else:  # world-content round: a business or any point inside a building lands outside its street door (never trapped)
		var at: Vector2 = _travel_open_xz(xz)
		if at.is_finite():
			teleport.rpc_id(id, Vector3(at.x, 0, at.y))
			note.rpc_id(id, "Fast travel: %d, %d" % [xz.x, xz.y])
		else:
			note.rpc_id(id, "No open landing near this map pin.")

func _travel_menu():
	travel.visible = not travel.visible
	if travel.visible and travel.get_child_count():
		travel.get_child(0).grab_focus()

# --- debug free-fly camera (F1, debug builds) ----------------------------------------------

# The bell (player.gd on the `bell` action): Audio rings it, Crowd makes way. Also from the context-sensitive Use (gamepad
# X shares Use and the bell: nothing usable -> bell) and the touch bell button (ui/touch_controls.gd).
func ring_bell_action():
	var p := me()
	var au := get_node_or_null("/root/Audio")
	if p == null or au == null or not au.has_method("ring_bell") or not au.ring_bell(p):
		return
	var cr := get_node_or_null("/root/Crowd")
	if cr and cr.has_method("bell_heard") and cr.get("player") != null:
		cr.bell_heard()

const HOTKEYS = preload("res://ui/hotkeys.gd")

# Typing in any text field (map address search...) must not fire gameplay hotkeys: see ui/hotkeys.gd.
func _input(e):
	HOTKEYS.swallow_key(get_viewport(), e)

func _unhandled_input(e):
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_F2 and OS.is_debug_build() and content:
		env.advance(1.0)  # debug: advance the clock an hour (and the day past midnight), NPCs move to their new slots
		msg = "Hour %.1f" % hour
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_F1 and OS.is_debug_build() and hud:
		if freecam:
			freecam.queue_free()
			freecam = null
			if me(): me().set_physics_process(true)
		else:
			freecam = Camera3D.new()
			freecam.far = 6000
			add_child(freecam)
			var from: Vector3 = me().global_position if me() else Vector3.ZERO
			freecam.global_position = from + Vector3(0, 120, 120)
			freecam.look_at(from)
			freecam.make_current()
			if me(): me().set_physics_process(false)  # rider parks while flying
	elif freecam and e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		freecam.rotation.y -= e.relative.x * 0.004
		freecam.rotation.x = clampf(freecam.rotation.x - e.relative.y * 0.004, -1.5, 1.5)

# WASD / arrows move, Q/E down/up, Shift x4, right-drag to look.
func _fly_cam(dt: float):
	var v := Vector3(Input.get_axis("move_left", "move_right"), 0, Input.get_axis("move_forward", "move_back"))
	v.y = float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q))
	var spd := 40.0 * (4.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0)
	freecam.global_position += freecam.global_transform.basis * v * spd * dt

# --- time trial (server authoritative) -----------------------------------------

# Three trail vertices near Unity Park: south-most, middle, north-most within 400 m.
func _trial_points(w: Dictionary) -> Array[Vector3]:
	var near := []
	for line in w.trail:
		for q in line:
			var v := Vector3(q[0], 0, q[1])
			if v.distance_to(lm.unity_park) < 400:
				near.append(v)
	near.sort_custom(func(a, b): return a.z > b.z)
	if near.size() < 3:
		return [lm.unity_park + Vector3(0, 0, 150), lm.unity_park, lm.unity_park + Vector3(0, 0, -150)]
	return [near[0], near[near.size() / 2], near[-1]]

func _physics_process(dt):
	var _pt := Time.get_ticks_usec()
	_physics_process_body(dt)
	PerfTelemetry.add(&"main_phys", Time.get_ticks_usec() - _pt)

func _physics_process_body(dt):
	clock += dt
	_keep_in_focus(dt)
	if freecam:
		_fly_cam(dt)
	if not multiplayer.is_server():
		return
	var now := clock
	for p in players.get_children():
		var id := p.name.to_int()
		if econ.has(id):
			_fly_tick(id, p, now)
			_dlv_tick(id, p, now)
			_ride_tick(id, p, now)
		if econ.has(id) and "springer_tunnel" not in econ[id].found and p.global_position.distance_to(lm.springer_street_tunnel) < 2.5:
			econ[id].found.append("springer_tunnel")
			econ[id].bucks += TUNNEL_BUCKS
			set_save.rpc_id(id, econ[id], "Secret Springer St tunnel stash! +%d Rabbit Bucks" % TUNNEL_BUCKS)
		var t: Dictionary = trial.get(id, {"next": 0, "t0": 0.0})
		if p.global_position.distance_to(checkpoints[t.next]) > CP_RADIUS:
			continue
		if t.next == 0:
			t.t0 = now
			_notify(id, "Time trial started! Checkpoint 1/3")
			_net("race_started", id, "time trial")
		elif t.next < 2:
			_notify(id, "Checkpoint %d/3  %.1fs" % [t.next + 1, now - t.t0])
		t.next += 1
		if t.next == 3 and econ.has(id):
			var secs: float = now - t.t0
			var award := clampi(int(400 - secs * 2), 50, 400)
			econ[id].bucks += award
			set_save.rpc_id(id, econ[id], "Finished in %.1fs: +%d Rabbit Bucks" % [secs, award])
			_net("race_finished", id, "time trial")
			t.next = 0
		trial[id] = t

func _keep_in_focus(dt: float):
	var p := me()
	if p == null or freecam:
		boundary_notice_alpha = move_toward(boundary_notice_alpha, 0.0, dt * 2.0)
		return
	_boundary_hold = maxf(0.0, _boundary_hold - dt)
	var at := Vector2(p.global_position.x, p.global_position.z)
	var inside: bool = FOCUS.contains(at)
	_boundary_probe_t -= dt
	if _boundary_probe_t <= 0.0:
		_boundary_probe_t = 0.15
		var forward := Vector2(p.velocity.x, p.velocity.z)
		if forward.length_squared() < 0.25:
			forward = Vector2(-sin(p.rotation.y), -cos(p.rotation.y))
		else:
			forward = forward.normalized()
		var probe_m: float = clampf(absf(p.speed) * 4.0 + 180.0, 300.0, 520.0) if p.mode == "plane" else clampf(absf(p.speed) * 0.8 + 5.0, 7.0, 18.0)
		_boundary_ahead = not FOCUS.contains(at + forward * probe_m)
	var warn: bool = not inside or _boundary_ahead
	if warn:
		_boundary_hold = 3.0
		boundary_notice_text = "TURNING BACK TOWARD GREENVILLE" if p.mode == "plane" else "FOLLOW THE TRAIL BACK INTO TOWN"
	boundary_notice_alpha = move_toward(boundary_notice_alpha, 1.0 if _boundary_hold > 0.0 else 0.0, dt * (3.0 if _boundary_hold > 0.0 else 1.3))
	if inside and (p.mode != "plane" or not _boundary_ahead):
		_boundary_return = Vector2.INF
		return
	if not _boundary_return.is_finite():
		if inside:  # aircraft begin a gentle turn before reaching the map edge
			var forward := Vector2(-sin(p.rotation.y), -cos(p.rotation.y))
			_boundary_return = at - forward * 220.0
			if not FOCUS.contains(_boundary_return):
				_boundary_return = FOCUS.nearest(_boundary_return, 60.0)
		else:
			_boundary_return = FOCUS.nearest(at, 12.0)
	var direction := (_boundary_return - at).normalized()
	var heading := atan2(-direction.x, -direction.y)
	if p.mode == "plane":
		# A broad flight margin permits a banked turn without a wall in the sky.
		p.rotation.y = lerp_angle(p.rotation.y, heading, minf(1.0, dt * 0.8))
		p.rotation.z = lerp_angle(p.rotation.z, 0.0, minf(1.0, dt * 1.4))
		if at.distance_to(_boundary_return) > 450.0:
			p.global_position.x = _boundary_return.x
			p.global_position.z = _boundary_return.y
	else:
		p.rotation.y = lerp_angle(p.rotation.y, heading, minf(1.0, dt * 8.0))
		p.velocity.x = direction.x * maxf(3.0, absf(p.speed))
		p.velocity.z = direction.y * maxf(3.0, absf(p.speed))
		var back := at.move_toward(_boundary_return, maxf(4.0, absf(p.speed)) * dt)
		if at.distance_to(_boundary_return) > 30.0:
			back = _boundary_return
		p.global_position.x = back.x
		p.global_position.z = back.y
		p.global_position.y = maxf(p.global_position.y, ground(back).y + 0.6)

func _notify(id: int, text: String):
	note.rpc_id(id, text)

@rpc("authority", "call_local", "reliable")
func note(text: String):
	msg = text

# --- HUD / shop / touch ----------------------------------------------------------

func _hud():
	var ui := CanvasLayer.new()
	add_child(ui)
	hud = Label.new()
	hud.position = Vector2(16, 16)
	hud.add_theme_font_size_override("font_size", 22)
	ui.add_child(hud)
	shop = VBoxContainer.new()
	shop.position = Vector2(16, 120)
	for item in PRICES:
		var b := Button.new()
		b.name = item
		b.text = "%s  %d" % [item, PRICES[item]]
		b.pressed.connect(func(): buy.rpc_id(1, item))
		shop.add_child(b)
	ui.add_child(shop)
	travel = VBoxContainer.new()
	travel.position = Vector2(480, 200)
	travel.visible = false
	for i in hubs().size():
		var b := Button.new()
		b.text = "Travel: " + hubs()[i][0]
		b.pressed.connect(func(): fast_travel.rpc_id(1, i); travel.visible = false)
		travel.add_child(b)
	var close := Button.new()
	close.text = "Cancel"
	close.pressed.connect(func(): travel.visible = false)
	travel.add_child(close)
	ui.add_child(travel)
	for b in ["stamina", "fuel"]:
		bars[b] = ProgressBar.new()
		bars[b].max_value = 1.0
		bars[b].show_percentage = false
		bars[b].custom_minimum_size = Vector2(200, 12)
		bars[b].position = Vector2(16, 96 if b == "stamina" else 112)
		bars[b].modulate = Color("#E8C547") if b == "stamina" else Color("#5FB3E0")
		ui.add_child(bars[b])
	map = MAP.new()
	map.visible = false
	var hm = get_node("World").terrain.meta
	map.setup(wj, Rect2(hm.top_left_x_m, hm.top_left_z_m, hm.cols * hm.px_m, hm.rows * hm.px_m),
		JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json")).reduce(func(d, l): d[l.id] = l; return d, {}),
		get_node("World").elevators.map(func(e): return ["Honor Tower (top)", Vector2(e[1].x, e[1].z)]) +
		([["Fluor Field (Main St gate)", Vector2(anchor("fluor_field", "main_st_gate", Vector3.ZERO).x, anchor("fluor_field", "main_st_gate", Vector3.ZERO).z)]] if get_node("World").anchors.get("fluor_field", {}).has("main_st_gate") else []),
		content.places if content else {}, func(n): return content != null and ("park:" + n) in save.get("found", []))
	map.travel.connect(func(xz): map_travel.rpc_id(1, xz); map.visible = false)
	ui.add_child(map)
	ride_npc = Node3D.new()  # waiting trishaw passenger
	var body := CONTENT.npc_body({"id": "ride_passenger", "body_type": "average", "sex": "female", "age_band": "adult", "outfit_style": "sundress", "outfit": "ride_passenger"})
	ride_npc.add_child(body)
	if body.has_meta("lod1"):
		ride_npc.add_child(body.get_meta("lod1"))
	ride_npc.position = passenger
	add_child(ride_npc)
	ride_tag = Label3D.new()
	ride_tag.text = "Passenger (trishaw, F)"
	ride_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	ride_tag.position = passenger + Vector3.UP * 2.6
	CONTENT.style_tag(ride_tag)  # the passenger tag in the theme (content.gd)
	add_child(ride_tag)
	arrow = Polygon2D.new()
	arrow.polygon = PackedVector2Array([Vector2(0, -28), Vector2(18, 18), Vector2(0, 8), Vector2(-18, 18)])
	arrow.color = Color("#DFA63D")
	arrow.position = Vector2(640, 70)
	ui.add_child(arrow)
	hud.visible = false  # ui/hud.gd draws the HUD (and the touch controls on phones)
	add_child(HUD.new(self))

func _station_lena():
	if airport == null or content == null or not content.npcs.has("lena_sorensen"):
		return
	var lena: Node3D = content.npcs.lena_sorensen
	if lena == _airport_lena or content.slot(content.npc("lena_sorensen")) != "kgmu_downtown_airport":
		return
	_airport_lena = lena
	lena.position = airport.fbo
	lena.set_meta("anchor_ok", true)
	lena.set_meta("anchor", lena.position)
	lena.set_meta("goal", lena.position)
	lena.set_meta("gxz", Vector2(lena.position.x, lena.position.z))
	lena.set_meta("gy", lena.position.y)

static func detail_target_for(mode: String, speed: float, riding_transit: bool) -> float:
	if mode in ["plane", "jetpack"]: return 0.0
	if riding_transit or (mode in ["bike", "ebike", "skates", "trishaw"] and absf(speed) >= 6.0): return 80.0
	return 150.0

func _update_detail_budget(dt: float) -> void:
	var p := me()
	detail_radius_target_m = 150.0
	if p:
		var riding_transit: bool = content != null and content.riding is Dictionary and not content.riding.is_empty()
		var crowd := get_node_or_null("/root/Crowd")
		if crowd and crowd.pedicab and crowd.pedicab.job.get("state") == "ride": riding_transit = true
		detail_radius_target_m = detail_target_for(p.mode, p.speed, riding_transit)
	# About 95% of the change settles within one second; a speed threshold
	# cannot hard-pop the edge of the detail bubble.
	detail_radius_m = lerpf(detail_radius_m, detail_radius_target_m, 1.0 - exp(-3.0 * maxf(dt, 0.0)))
	if absf(detail_radius_m - detail_radius_target_m) < 0.1:
		detail_radius_m = detail_radius_target_m
	var world := get_node_or_null("World")
	if world and world.has_method("set_detail_bubble"):
		var center := Vector2(p.global_position.x, p.global_position.z) if p else Vector2(lm.liberty_bridge.x, lm.liberty_bridge.z)
		world.set_detail_bubble(center, detail_radius_m)

func _process(_dt: float):
	var _pt := Time.get_ticks_usec()
	_process_body(_dt)
	PerfTelemetry.add(&"main", Time.get_ticks_usec() - _pt)

func _process_body(_dt: float):
	if env and env.quality != _physics_tier:
		_apply_physics_tier(env.quality)
	_station_lena()
	_update_detail_budget(_dt)
	if check and not dedicated and me() and multiplayer.get_peers().size() + 1 == 2 and "bucks" in save and msg != "":
		print("CLIENT peers=2 own_player_spawned=true bucks=%d" % save.bucks)
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		get_tree().quit(0)
		check = false
	if hud == null:
		return
	var p := me()
	var extra := ""
	var world := get_node("World")
	var cam: Camera3D = p.cam if p and p.cam else (menus.title_cam if menus.title_cam else null)
	world.apply_night(env.night, cam.global_position if cam else (p.global_position if p else lm.liberty_bridge))
	_save_t += _dt
	if _save_t > 30.0 and p:
		_save_t = 0.0
		save_time()
	if Input.is_action_just_pressed("pause") and _pause_escape_frame != Engine.get_process_frames():
		menus.toggle_pause()
	var ix := get_node_or_null("/root/Interact")
	var photo: bool = ix != null and ix.get("explore") != null and ix.explore.photo != null and ix.explore.photo.active
	hud.get_parent().visible = p != null and menus.title_ui == null and not photo
	if Input.is_action_just_pressed("map") and not photo:
		map.visible = not map.visible
	if p and photo:
		pass  # photo mode owns F (and M) while it is up
	elif p and Input.is_action_just_pressed("hammock") and content and content.hammock_key(p):
		pass  # H: hammock on demand (content.gd)
	elif p and Input.is_action_just_pressed("use") and _plane_use(p):
		pass
	elif p and Input.is_action_just_pressed("use") and not get_node("World").near_kiosk(p.global_position).is_empty():
		map.open_at(get_node("World").near_kiosk(p.global_position)[1])  # trailhead kiosk: the trail map, centred here
	elif p and Input.is_action_just_pressed("use") and has_node("/root/Crowd") and get_node("/root/Crowd").use(p):
		pass  # trolley / Bike Taxi (crowd/)
	elif p and Input.is_action_just_pressed("use") and content and content.use(p):
		pass
	elif p and Input.is_action_just_pressed("use"):
		if near_statue(p.global_position) != "" or _flat(p.global_position, passenger) < 4.0:
			use_action.rpc_id(1)
		elif near_travel_point(p.global_position):
			_travel_menu()
		elif p.mode in ["bike", "ebike", "skates", "trishaw"]:  # nothing to use on wheels: gamepad X / F rings the bell
			ring_bell_action()
		elif content:
			content.tree_use(p)
	if p and near_statue(p.global_position) != "" and "photo:" + near_statue(p.global_position) not in save.get("found", []):
		extra = "\nPhoto op! Press F / X / Use"
	elif p and _flat(p.global_position, passenger) < 4.0:
		extra = "\nPassenger waiting: F to pick up (trishaw only)"
	elif p and not get_node("World").near_kiosk(p.global_position).is_empty():
		extra = "\n%s trailhead: F for the trail map" % get_node("World").near_kiosk(p.global_position)[2]
	elif p and near_travel_point(p.global_position):
		extra = "\nF: fast travel"
	elif p and p.mode != "plane" and planes.any(func(pl): return pl.visible and _flat(pl.global_position, p.global_position) < PLANE_RADIUS):
		extra = "\nF: fly the plane"
	if p and p.mode == "plane":
		extra += "\nPlane: %d km/h  throttle %d%%  alt %d m  gear %s" % [p.speed * 3.6, p.thr * 100, p.global_position.y - ground(Vector2(p.global_position.x, p.global_position.z)).y, "down" if p.gear_down else "up"]
	bars.stamina.visible = p != null and p.mode in PLAYER.SPRINT_MODES
	bars.fuel.visible = p != null and p.mode == "jetpack" and not p.free_play
	if p:
		bars.stamina.value = p.stamina
		bars.fuel.value = p.fuel
	arrow.visible = p != null and target != null
	if arrow.visible:
		var local: Vector3 = p.global_transform.basis.inverse() * (target - p.global_position)
		arrow.rotation = atan2(local.x, -local.z)
		extra += "\nDelivery: %d m, %d s left" % [_flat(p.global_position, target), maxf(0, target_end - _now())]
	for bl in balls.duplicate():
		var u := clampf((_now() - bl.t0) / bl.T, 0, 1)
		bl.m.position = bl.a.lerp(bl.b, u) + Vector3.UP * (1 + 120 * u * (1 - u))  # apex ~31 m
		if u >= 1:
			bl.m.queue_free()
			bl.ring.queue_free()
			balls.erase(bl)
	hud_prompt = extra
	hud.text = "Rabbit Bucks: %d   Mode: %s\n%s%s" % [save.bucks, p.mode if p else "-", msg, extra]
	if ride_npc:  # aboard: pelvis on the trishaw `seat` (female sit hip 0.5452 m), else waiting on the trail
		var rp: Node = players.get_node_or_null(str(ride_host)) if ride_host else null  # any peer's trishaw, not just mine
		var aboard: bool = rp != null and rp.mode == "trishaw" and rp.visual != null
		ride_npc.global_transform = rp.visual.global_transform * Transform3D(Basis(), PLAYER.trishaw_seat() + Vector3.DOWN * 0.5452) \
			if aboard else Transform3D(Basis(), passenger)
		ride_tag.visible = not aboard
		for ch in ride_npc.get_children():
			var ap: AnimationPlayer = ch.get_meta("anim") if ch.has_meta("anim") else null
			var c := "sit" if aboard else "idle"
			if ap and ap.has_animation(c) and ap.current_animation != c:
				ap.play(c, 0.3)
	var coin := get_node_or_null("World/springer_street_tunnel/pickup")
	if coin:
		coin.visible = "springer_tunnel" not in save.get("found", [])
		coin.rotation.y += _dt * 3
	shop.visible = p != null and _flat(p.global_position, counter()) < SHOP_RADIUS
	if shop.visible and Input.is_action_just_pressed("interact") and not shop.get_viewport().gui_get_focus_owner():
		for b: Button in shop.get_children():  # E / gamepad A focuses the shop; A (ui_accept) then buys
			if not b.disabled:
				b.grab_focus()
				break
	for b in shop.get_children():
		b.disabled = b.name in save.owned or (b.name == "ebike" and "bike" not in save.owned)
