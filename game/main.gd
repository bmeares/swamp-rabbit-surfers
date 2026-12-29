# Start screen, ENet session, Rabbit Bucks economy, Unity Park time trial, Swamp Rabbit Cafe shop, HUD.
# Server (or offline/host peer 1) owns economy + trial results; clients own their rider position.
extends Node3D

const PORT = 7777
var SAVE := "user://save.json"
const SLOT_INDEX := "user://slots.json"
const PRICES = {"bike": 500, "ebike": 2000, "skates": 300, "trishaw": 800}  # ebike needs bike
const SHOP_RADIUS = 3.0     # around the cafe counter point
const COUNTER = preload("res://world/coffee_patio.gd").WINDOW
const QUIET = preload("res://world/quiet.gd")
const SAVE_FILE = preload("res://save_file.gd")
const DOOR = Vector3(1, 0, -2.2)
const PHOTO_BUCKS = 100
const PHOTO_RADIUS = 3.0
const FLY_BALL = preload("res://interact/fly_ball.gd")
var wayside := preload("res://interact/wayside.gd").new()  # trail boards, signs and fast travel: who gets the Use button
const DELIVERY_BUCKS = 150
const DELIVERY_TIME = 90.0
const BAKERY = preload("res://content/bakery.gd")
const CP_RADIUS = 8.0
const TRAVEL_RADIUS = 5.0
const TUNNEL_BUCKS = 250  # hidden pickup in the Springer St tunnel, once per save
const PLAYER = preload("res://player/player.gd")
const ENV = preload("res://world/env.gd")
const DRAW_THREAD = preload("res://world/draw_thread.gd")
const MAP = preload("res://ui/map_screen.gd")
const CONTENT = preload("res://content/content.gd")
const MENUS = preload("res://ui/menus.gd")
const PARTY_DOOR = preload("res://ui/party_door.gd")
const STARTUP_RADIUS := 48.0
const NEARBY_SCENERY_RADIUS := 160.0
const STARTUP_GROUND_TIMEOUT_MS := 60000
const STARTUP_SCENERY_TIMEOUT_MS := 12000
const COVERED_STREAM_BUDGET_MS := 24.0
# Swamp Rabbit Trail at Unity Park, looking southeast along world.json trail 10.
const FREE_START := Vector2(-1117.2,-708.7)
const FREE_FACING := Vector2(-1102.,-696.3)
const STORY_START := Vector2(211.06, -573.97)  # Main and East Washington: shops across the street, open sky; the opening's stage
const STORY_FACING := Vector2(0.7071, -0.7071)
const LANDING_RADIUS := 24.0
# b75 (Bennett: "sometimes the player is stuck floating in the air and controls do not work" after fast travel):
# the mandatory landing ring used to be waited on with no bound. A starved tile pump (a long teleport can keep the
# shared frame budget busy loading GLBs) left the ring under 1.0 forever, so teleport never reached `p.parked = was_parked`
# and the rider stayed parked: gravity and input off, hovering a metre over the destination. Both waits are now bounded
# and a watchdog always hands control back.
const TRAVEL_LANDING_TIMEOUT_MS := 15000
const TRAVEL_HARD_TIMEOUT_MS := 40000
const LoadGate = preload("res://world/load_gate.gd")
const WARMUP = preload("res://world/pipeline_warmup.gd")
const HUD = preload("res://ui/hud.gd")    # themed HUD + touch controls (it reads save / msg / hud_prompt)
const FOCUS = preload("res://world/focus.gd")
const REEDY_FIELD = preload("res://world/reedy_field.gd")
const GROUND_RAY = preload("res://world/ground_ray.gd")
const TOWER_RAMP = preload("res://world/tower_drive.gd")
const AIRPORT = preload("res://world/airport.gd")
const STARTER_BUCKS = 20  # new game: enough for a first coffee
const PLANE_RADIUS = 8.0  # F within this of a parked plane gets in

var args := OS.get_cmdline_user_args()
var check := "--check" in args        # headless test mode: see tools/check_multiplayer.sh
var dedicated := "--server" in args
var save := {"bucks": 0, "owned": [], "found": []}
var _guest_progress := preload("res://net/guest_progress.gd").new()
var econ := {}                          # server: peer -> save dict
var leaving := false                    # on the way into Party Mode: nothing here takes a button any more (ui/input_guard.gd)
var park_trial: Node3D
var trial := {}                         # server: peer -> {next, t0}
var lm := {}                            # landmark id -> Vector3 (from landmarks.json x/z)
var lmx := {}                           # landmark id -> Transform3D (position + heading)
var statues := []                       # landmark ids flagged "statue"
var fly := {}                           # server: peer -> fly ball state
var dlv := {}                           # server: peer -> delivery state
var target = null                       # client: delivery target Vector3 or null
var target_end := 0.0
var bakery := {}  # local rider's current porch, displayed by the mission guide
var arrow: Polygon2D
var trishaw: Node3D                     # once around Unity Park with Miss Lottie in the front seat (content/trishaw_ride.gd)
var clock := 0.0                        # game seconds (physics), all mini-game timing uses this
var travel: VBoxContainer
var freecam: Camera3D                   # F1 debug free-fly
var checkpoints: Array[Vector3] = []
var players := Node3D.new()
var spawner := MultiplayerSpawner.new()
var hud: Label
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
var world_ready := false
var begin_pending := false
var _slot_pending := false
var _choose_slot := false
var loading_stage := "Preparing Greenville"
var _loading_started_ms := -1
var _loading_stage_started_ms := -1
var travel_pending := false
var _travel_pump_budget := -1.0
var _travel_serial := 0  # invalidates an interrupted travel's suspended awaits
var _travel_started_ms := 0  # b75: watchdog clock for a stuck travel (see _process_body)
var community: Node3D
var world_missions: Node
var lifestyle: Node3D
var wildlife: Node3D                    # world/wildlife.gd
var zoo: Node3D                         # world/zoo.gd, builds only near Cleveland Park
var _exploration_ready := false
var _exploration_loading := false
var _connection_world_pending := false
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
	var cards := preload("res://ui/info_cards.gd").new()
	cards.main=self
	add_child(cards)
	var updater := get_node_or_null("/root/GameUpdate")
	if updater and not updater.has_node("PatchTransport"):
		var patches := preload("res://update/patcher.gd").new()
		patches.name = "PatchTransport"
		updater.add_child(patches)
	get_tree().auto_accept_quit = false  # the window's close button goes through quit_now (instant, saved)
	if ENV.first_launch_tier():  # Iris Xe class laptop: Low on the Mobile renderer, from a quick restart
		OS.set_restart_on_exit(true, OS.get_cmdline_args())
		get_tree().quit()
		return
	if DRAW_THREAD.start(self):  # the Steam Deck's first start of a version: once more, drawing on its own thread
		if updater: updater.mark_healthy()  # not a failed start
		OS.set_restart_on_exit(true, DRAW_THREAD.launch_args())
		get_tree().quit()
		return
	PARTY_DOOR.picture_back(get_viewport())
	if _party_first():
		leaving = true
		set_process(false)
		set_physics_process(false)
		add_child(players)  # so that they go with this scene
		add_child(spawner)
		PARTY_DOOR.open.call_deferred(self, NOBODY, "", 0.0)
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
	load("res://world/deck_clean.gd").clean(wj)  # b38: no cross roads / walks draped over the S Main St arch deck
	checkpoints = _trial_points(wj)
	trishaw = preload("res://content/trishaw_ride.gd").new()
	trishaw.main = self
	add_child(trishaw)
	players.name = "Players"
	add_child(players)
	spawner.name = "Spawner"
	spawner.spawn_path = ^"../Players"
	spawner.spawn_function = _spawn_player
	add_child(spawner)
	local_coop()  # Extra controllers can explicitly join from the title with Start.
	var story_coop=load("res://coop/story_session.gd").new()
	story_coop.name="StoryCoop"
	story_coop.main=self
	add_child(story_coop)
	var toys := preload("res://toys/freeplay_toys.gd").new()
	toys.name = "FreePlayToys"
	toys.main = self
	add_child(toys)
	_restore_slot_binding()
	SAVE_FILE.keep_copies(str(ProjectSettings.get_setting("application/config/version", "")))
	if FileAccess.file_exists(SAVE):
		var loaded = SAVE_FILE.read(SAVE)
		if loaded is Dictionary:
			save = loaded
			SAVE_FILE.activated(SAVE)
	if get_tree().has_meta("start_slot"):
		get_tree().remove_meta("start_slot")
		_title()
		if _choose_slot or SAVE_FILE.unreadable(SAVE) or not FileAccess.file_exists(SAVE):
			_slot_problem.call_deferred("Couldn’t open that ride. Choose another one in Game Slots.")
		else: begin.call_deferred(false)
		return
	if dedicated:
		_host(false)
	elif "--join" in args:
		_join(args[args.find("--join") + 1])
	else:
		_title()

# Interpolate every tier so 30/60 Hz simulation stays smooth on 90/120 Hz
# displays. Static world nodes opt out; their transforms never need blending.
func _apply_physics_tier(q: String):
	var tier := ENV.effective_quality(q)
	if tier == _physics_tier:
		return
	_physics_tier = tier
	var low := tier in ["Basic", "Low"] or ENV.steam_deck()
	Engine.physics_ticks_per_second = 30 if low else 60
	Engine.max_physics_steps_per_frame = 3 if low else (8 if PerfTelemetry.b39_off else 4)  # b39 PERF: a slow frame no longer spirals (each step runs every sim)
	get_tree().physics_interpolation = true
	print("PHYSICS tier=%s ticks=%d max_steps=%d interpolation=%s" % [tier,
		Engine.physics_ticks_per_second, Engine.max_physics_steps_per_frame, get_tree().physics_interpolation])

# --- session -------------------------------------------------------------------

# First launch: show the menu immediately, prepare the city, then switch to its live vista.
# Checks that call _offline() build synchronously.
func _title():
	_boot_preload()
	get_viewport().disable_3d = true
	menus = MENUS.new()
	menus.main = self
	add_child(menus)
	_title_vista()
	menus.show_title()  # interactive menu over a still while the live city prepares
	if PerfTelemetry.enabled and DisplayServer.get_name() != "headless":
		RenderingServer.frame_post_draw.connect(func(): PerfTelemetry.log_line("TITLE first_presented at_ms=%d" % Time.get_ticks_msec()), CONNECT_ONE_SHOT)
	if "--launch-smoke-test" in args: call_deferred("_launch_smoke_test")  # b36: the world builds after New Game, so the smoke test starts one

# The title's view, in the Liberty Bridge / Falls Park frame (as menu_vista.json): from the lower lawn up the Reedy, the
# falls under the curve of the bridge, the Falls Tower behind. The title shows a photograph of it, ui/loading/reedy.png
# (tools/render_postcards.gd, "tour"): the falls stand in the gap between the menu and the rider.
const TITLE_CAM := {"position_m": [-1.12, -3.12, -29.53], "look_at_m": [1.56, -1.62, 17.55], "vertical_fov_degrees": 52.0}
func _title_vista():
	if menus.vista.is_empty() and FileAccess.file_exists(menus.VISTA):
		menus.vista = JSON.parse_string(FileAccess.get_file_as_string(menus.VISTA))
	if menus.vista is Dictionary and menus.vista.has("camera"):
		for k in TITLE_CAM:
			menus.vista.camera[k] = TITLE_CAM[k]

# b47 (Bennett: the new-game card and its backdrop were slow to appear): the world's big scripts compile on a worker from
# the title on. world_builder.gd alone took 1.2 s to compile on the main thread in _start, a frozen opening card; begin
# waits for them with live frames. The task keeps each script cached across the New Game scene reload.
const BOOT_SCRIPTS := [
	"res://world/world_builder.gd", "res://world/terrain.gd", "res://content/cutscenes.gd",
	"res://content/community.gd", "res://content/lifestyle.gd", "res://content/world_missions.gd",
	"res://world/wildlife.gd", "res://world/zoo.gd", "res://explore/secrets.gd",
	"res://home/home.gd", "res://district/district.gd", "res://world/td_stage.gd", "res://world/unity_sign.gd",
]
var _boot_refs: Array = []
var _title_preloads_complete := false
var _ground_preparation: RefCounted
var _construction_cam: Camera3D

func _exit_tree():
	_drop_ground_preparation()

func _drop_ground_preparation():
	if _ground_preparation == null: return
	_ground_preparation.discard()
	_ground_preparation = null

func _enable_construction_view() -> bool:
	return not dedicated and not OS.has_feature("web") and not OS.has_feature("mobile") and DisplayServer.get_name() != "headless"

func _clear_construction_view() -> void:
	if is_instance_valid(_construction_cam):
		_construction_cam.queue_free()
	_construction_cam = null

static func _wardrobe_preload_paths() -> Array:
	var paths := []
	if ResourceLoader.exists("res://ui/bike_shop.png"):
		paths.append("res://ui/bike_shop.png")
	for build in PLAYER.wardrobe().get("builds", []):
		var path: String = build.get("glb", "")
		var town_res := "res://assets/characters/town/rider_wardrobe_%s.res" % str(build.id)
		var kit_path: String = PLAYER.KIT.RIDER % ("rider_wardrobe_" + str(build.id))
		if PLAYER.KIT.on and ResourceLoader.exists(town_res): path = town_res
		elif PLAYER.KIT.on and ResourceLoader.exists(kit_path): path = kit_path
		if path != "" and ResourceLoader.exists(path): paths.append(path)
	if ResourceLoader.exists("res://assets/v2/vehicles/bike.glb"):
		paths.append("res://assets/v2/vehicles/bike.glb")
	return paths

static func _boot_preload():
	# The wardrobe's two full rider scenes load while the title is interactive.
	# Keep their render quality and imported meshes; only move file loading off the button press.
	var wardrobe_paths: Array = [] if DisplayServer.get_name() == "headless" else _wardrobe_preload_paths()
	for p in wardrobe_paths + ([] if OS.has_feature("web") else [BOOT_SCRIPTS[0]]):
		if not ResourceLoader.has_cached(p) and LoadGate.status(p) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			LoadGate.request(p)

func _keep_title_preloads():
	if OS.has_feature("web"):
		return  # Compile shared scripts on the main thread after the loading card is visible.
	if begin_pending or _connection_world_pending: return
	if _title_preloads_complete: return
	var complete := true
	# Script compilation shares preload dependencies; compile only one root script
	# at a time, with spare workers available for shader compilation.
	for script in _startup_scripts():
		var status := LoadGate.status(script)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			complete = false
			break
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			var script_resource := LoadGate.fetch(script)
			if script_resource not in _boot_refs: _boot_refs.append(script_resource)
		if status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE and not ResourceLoader.has_cached(script):
			LoadGate.request(script)
			complete = false
			break
	for path in ([] if DisplayServer.get_name() == "headless" else _wardrobe_preload_paths()):
		if LoadGate.status(path) == ResourceLoader.THREAD_LOAD_LOADED:
			var resource := LoadGate.fetch(path)
			if resource not in _boot_refs: _boot_refs.append(resource)
		elif not ResourceLoader.has_cached(path): complete = false
	if DisplayServer.get_name() != "headless" and not check and not leaving and ResourceLoader.has_cached(BOOT_SCRIPTS[0]) and ResourceLoader.has_cached(BOOT_SCRIPTS[1]):
		_begin_ground_preparation()
		var q := ENV.load_quality()
		if not _city_tiles_busy and _city_tiles_result.get("quality", "") != q:
			_prepare_city_tiles(q)
	_title_preloads_complete = complete

# Ready-made tiles of the usual places to start (city_tile_seed.gd) go into the tile cache once per version. The first
# start of a version is about 20 s shorter for it. The title begins with it; _start() waits for the rest.
var _city_tiles_busy := false
var _city_tiles_result := {}
func _prepare_city_tiles(quality: String) -> Dictionary:
	if dedicated or check or not is_inside_tree(): return {}
	while _city_tiles_busy and is_inside_tree(): await get_tree().process_frame
	if not is_inside_tree(): return {}
	if _city_tiles_result.get("quality", "") == quality: return _city_tiles_result
	_city_tiles_busy = true
	var res: Dictionary = await load("res://world/city_tile_seed.gd").run(get_tree(), quality)
	_city_tiles_busy = false
	if not is_inside_tree(): return {}
	_city_tiles_result = res
	_city_tiles_result.quality = quality
	return _city_tiles_result

func _startup_scripts() -> Array:
	# A guest's city goes up before the connection does. Story activities, interiors and aircraft come afterwards.
	if not _connection_world_pending: return BOOT_SCRIPTS
	return [BOOT_SCRIPTS[0], BOOT_SCRIPTS[1], "res://district/district.gd", "res://world/td_stage.gd", "res://world/unity_sign.gd"]

func prepare_connection_world():
	# Build the shared city before connecting. begin() adds the Story systems.
	# Serialize concurrent calls so cancelling a join during prep and retrying
	# awaits the active build instead of creating a second World node.
	while _connection_world_pending and is_inside_tree():
		await get_tree().process_frame
	if has_node("World") or not is_inside_tree(): return
	_connection_world_pending = true
	await _boot_wait()
	if is_inside_tree() and not has_node("World"):
		await _start(true)
	_connection_world_pending = false

func _boot_wait():
	if OS.has_feature("web"):
		# Web script compilation can deadlock when its preload graph is loaded on a worker.
		for p in _startup_scripts():
			_boot_refs.append(load(p))
			await get_tree().process_frame
		return
	for p in _startup_scripts():
		if LoadGate.status(p) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE and not ResourceLoader.has_cached(p):
			LoadGate.request(p)
		while LoadGate.status(p) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
		if LoadGate.status(p) == ResourceLoader.THREAD_LOAD_LOADED:
			_boot_refs.append(LoadGate.fetch(p))

# --- Party Mode (games/show.tscn), a scene of its own --------------------------------------------------------------
const NOBODY := -9                      # as in games/seat.gd: a controller's number, -1 the keyboard, -9 the mouse or a finger
var _pressed_with := NOBODY
static var _asked_for_party := true     # --party on the command line counts once: whoever leaves the party wants the title

func _party_first() -> bool:
	if dedicated or not _asked_for_party: return false
	_asked_for_party = false
	return Array(args).any(func(a): return a == "--party" or a.begins_with("--party-game="))

func begin_party(device := _pressed_with, code := ""):
	if leaving or begin_pending or _connection_world_pending or me() != null: return
	if coop and not coop.leave_all():
		_slot_problem(msg)
		return
	leaving = true
	leave_online()
	PARTY_DOOR.open(self, device, code)

# ui/party_door.gd, behind the cloth: true once no worker is busy for this scene any more.
func let_go() -> bool:
	if _city_tiles_busy: return false
	if _ground_preparation != null and not _ground_preparation.ready(): return false
	_drop_ground_preparation()
	return true

func _ground_prep_allowed() -> bool:
	return not dedicated and not OS.has_feature("web") and not OS.has_feature("mobile")

func _begin_ground_preparation():
	if _ground_preparation != null or leaving or has_node("World") or not _ground_prep_allowed(): return
	var source: Script = load(BOOT_SCRIPTS[0])
	_ground_preparation = source.start_ground_preparation(source, load(BOOT_SCRIPTS[1]))

func begin(new_game: bool, joining := false):  # b36 joining: a co-op client (net.gd _on_joined) waits for its replicated rider
	if begin_pending or leaving: return
	if SAVE_FILE.unreadable(SAVE):
		_slot_problem("This ride couldn’t be read. Choose another one in Game Slots.")
		return
	begin_pending = true
	var joining_peer := multiplayer.multiplayer_peer if joining else null
	var events := get_node_or_null("/root/Events")
	if events and not joining and events.has_method("use_calendar"):
		events.use_calendar(int(save.get("calendar_month",0)), int(save.get("calendar_year",0)), int(save.get("calendar_day",1)))
	_loading_started_ms=Time.get_ticks_msec()
	_loading_stage_started_ms=_loading_started_ms
	loading_stage="Opening loading screen"
	if ResourceLoader.has_cached(BOOT_SCRIPTS[0]) and ResourceLoader.has_cached(BOOT_SCRIPTS[1]): _begin_ground_preparation()
	get_viewport().disable_3d = true
	var l: Control = menus.show_loading()
	# b34: a new game opens with the welcome scene (content/cutscenes.gd); its first beats play over the loading screen
	if should_play_opening() and not joining and "--launch-smoke-test" not in args and "--no-opening" not in args:
		_ensure_cutscenes().start_opening()
	menus.present_loading()  # b47: on screen now (the backdrop + first card over the still), not on some later node_added
	await get_tree().process_frame
	await get_tree().process_frame
	if _join_interrupted(joining_peer, l): return
	# Wait for any cancelled join's city prep before checking whether World exists.
	while _connection_world_pending and is_inside_tree():
		if _join_interrupted(joining_peer, l): return
		await get_tree().process_frame
	# Build after the player chooses Continue / New Game so startup remains
	# interactive while the renderer and world assets initialize.
	if not has_node("World"):
		_set_loading_stage("Preparing game files")
		await _boot_wait()
		if _join_interrupted(joining_peer, l): return
		# A quick start had no time on the title to prepare the ground: the worker begins
		# before the environment is set up, and _start takes over its result.
		_begin_ground_preparation()
		_set_loading_stage("Building Greenville")
		await _start(true)
		if _join_interrupted(joining_peer, l): return
	if not _exploration_ready:
		_set_loading_stage("Meeting the neighbors" if free_play() else "Preparing Story")
		await _start_exploration(true)
	while not world_ready:
		if _join_interrupted(joining_peer, l): return
		await get_tree().process_frame
	if _join_interrupted(joining_peer, l): return
	if new_game:
		var kept_difficulty := int(save.get("difficulty", 0))  # b39: a restart keeps the chosen difficulty
		save = {"bucks": STARTER_BUCKS, "owned": [], "found": [], "outfit": save.get("outfit", "casual"), "free_play": free_play()}
		if kept_difficulty > 0: save.difficulty = kept_difficulty
		if FileAccess.file_exists(SAVE):  # the wardrobe's look (docs/CHECKPOINT-wardrobe.md) carries over like the outfit
			var old = SAVE_FILE.read(SAVE)
			if old is Dictionary and old.get("appearance") is Dictionary:
				save.appearance = old.appearance
		env.load_state({})  # fall, 18:30 (DESIGN.md default)
		SAVE_FILE.write(SAVE, save)
	else:
		env.load_state(save.get("time", {}))
	var kept_time: Dictionary = env.state()  # b40 ROBUST: the clock runs under the loading still; put the saved day + hour back below
	if content and content.has_method("prepare_world_entities") and content.get("_world_entities_ready") == false:
		_set_loading_stage("Meeting the neighbors" if free_play() else "Preparing Story")
		if content.has_method("prepare_world_entities_async"):
			await content.prepare_world_entities_async()
		else:
			content.prepare_world_entities()
	if has_node("/root/Crowd"): $"/root/Crowd".prepare()
	if lifestyle: lifestyle._prepare_entries()  # every door in town: now, not at her first step (a tenth of a second on a Steam Deck)
	if joining:
		var until := Time.get_ticks_msec() + 30000
		while me() == null and Time.get_ticks_msec() < until:
			if _join_interrupted(joining_peer, l): return
			await get_tree().process_frame
		if _join_interrupted(joining_peer, l, true): return
	menus.hide_title()
	if me() == null and not joining:
		_offline()
	# Wait for the immediate collision area; distant scenery keeps streaming during play.
	var w: Node3D = get_node("World")
	var keep_construction := is_instance_valid(_construction_cam)
	w.visible = keep_construction  # cull_mask=0 skips 3D draws while allowing incremental surface precompile
	if keep_construction:
		_construction_cam.make_current()
	var at := Vector2(me().global_position.x, me().global_position.z) if me() else Vector2.ZERO
	w.pump_budget_ms = COVERED_STREAM_BUDGET_MS
	_set_loading_stage("Preparing the ground")
	menus.progress_src = func(): return 0.7 + 0.15 * w.ring_progress(at, STARTUP_RADIUS, false)
	# Keep physics stopped until the nearby collision tiles exist.
	var rider: Node = me()
	if rider:
		rider.set_physics_process(false)
	if is_instance_valid(rider) and not joining and save.get("new_slot",false) and free_play():
		rider.select_vehicle("bike")
	await get_tree().physics_frame
	await get_tree().physics_frame  # let newly attached collision reach the physics server
	if not await _wait_startup_ring(w, at, STARTUP_RADIUS, false, STARTUP_GROUND_TIMEOUT_MS, joining_peer):
		if _join_interrupted(joining_peer, l, true): return
		_fail_startup(l, w)
		return
	_set_loading_stage("Preparing nearby scenery")
	menus.progress_src = func(): return 0.85 + 0.05 * w.ring_progress(at, NEARBY_SCENERY_RADIUS, false)
	# Nearby tile visuals include the park's canopy. Finish them under the cover
	# at the loading budget, instead of leaving them to the 2 ms play-time pump.
	if not await _wait_startup_ring(w, at, NEARBY_SCENERY_RADIUS, false, STARTUP_GROUND_TIMEOUT_MS, joining_peer):
		if _join_interrupted(joining_peer, l, true): return
		_fail_startup(l, w)
		return
	# Separate landmark interiors and distant decoration retain a bounded wait.
	if DisplayServer.get_name() != "headless":
		await _wait_startup_ring(w, at, NEARBY_SCENERY_RADIUS, true, 1500 if OS.has_feature("mobile") else STARTUP_SCENERY_TIMEOUT_MS, joining_peer)
	if _join_interrupted(joining_peer, l, true): return
	# Hand the real rider camera back before WARMUP copies its projection/cull_mask.
	if is_instance_valid(rider) and rider.cam:
		rider.cam.make_current()
	_clear_construction_view()
	# The still covers shader warm-up, but the viewport must draw its sample meshes.
	w.visible = true
	_set_loading_stage("Preparing graphics")
	var graphics := [0.0]
	menus.progress_src = func(): return 0.9 + 0.08 * graphics[0]
	var warm_abort := func() -> bool: return joining_peer != null and (not _join_alive(joining_peer) or not me())
	await WARMUP.run(get_tree(), self, func(f): graphics[0] = f, warm_abort)
	if _join_interrupted(joining_peer, l, true): return
	get_viewport().disable_3d = false
	w.pump_budget_ms = w.STREAM_BUDGET_MS
	_set_loading_stage("Finishing up")
	menus.progress_src = func(): return 0.98
	if w.has_method("trees_near"):
		# Build the initial tree spatial index and canopy lookup under the loading
		# cover so the rider camera's first canopy query does not hitch on frame 1.
		w.trees_near(at, 1.0)
		preload("res://camera/canopy.gd").warm(w)
		if is_instance_valid(rider) and rider.free_play:
			rider._trail_steering.bind(w,wj)
		if has_node("/root/Interact"): $"/root/Interact".swim.prepare()
		await get_tree().process_frame
	if map and map.has_method("warm"):
		map.warm()  # b39 UI: the map's labels / search index build under the loading still, not on first open
		await get_tree().process_frame
	if map and not map.visible and map_block_reason() == "": map.visible = true; await get_tree().process_frame; map.visible = false  # b40 ROBUST: the first open's layout + draw under the still (menus layer 10 covers the map's 8)
	if _join_interrupted(joining_peer, l, true): return
	if is_instance_valid(rider):
		if not joining and cutscenes and not cutscenes.active():
			cutscenes.face_opening_walk(rider)
		rider.set_physics_process(true)
	w.visible = true
	get_viewport().disable_3d = false
	if not joining:  # b40 ROBUST: no 0.4-1.3 h drift from the load (the season stays the calendar's)
		env.day = int(kept_time.day)
		env.set_hour(float(kept_time.hour))
	begin_pending = false
	menus.progress_src = Callable()
	l.queue_free()
	save.erase("new_slot")
	save_time()
	_finish_loading_timing("ready")
	print("GAMEPLAY ready")
	local_coop()  # Always there in play, so an extra controller's Start press can join.
	if get_tree().has_meta("coop_pending"): local_coop().restore_pending()  # b48: players who joined on the title
	if get_tree().has_meta("coop_host_look") and me():
		menus.commit_look(get_tree().get_meta("coop_host_look"))
		get_tree().remove_meta("coop_host_look")

func _set_loading_stage(text: String):
	var now:=Time.get_ticks_msec()
	if _loading_stage_started_ms>=0:
		print("STARTUP stage_done=",loading_stage," elapsed_ms=",now-_loading_stage_started_ms," total_ms=",now-_loading_started_ms)
	loading_stage = text
	_loading_stage_started_ms=now
	print("STARTUP stage=", text, " at_ms=", now)

func _finish_loading_timing(outcome: String):
	if _loading_started_ms<0: return
	var now:=Time.get_ticks_msec()
	if _loading_stage_started_ms>=0:
		print("STARTUP stage_done=",loading_stage," elapsed_ms=",now-_loading_stage_started_ms," total_ms=",now-_loading_started_ms)
	print("STARTUP complete outcome=",outcome," total_ms=",now-_loading_started_ms)
	_loading_started_ms=-1;_loading_stage_started_ms=-1

# A disconnected guest must never resume an old loading coroutine into an
# empty world. The transport identifies this invitation even across a rejoin.
func _join_alive(peer: MultiplayerPeer) -> bool:
	return multiplayer.multiplayer_peer == peer and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED

func _join_interrupted(peer: MultiplayerPeer, loading: Control, need_rider := false) -> bool:
	if not peer or (_join_alive(peer) and (not need_rider or me())): return false
	var timed_out := _join_alive(peer)
	_clear_construction_view()
	_finish_loading_timing("join interrupted")
	if multiplayer.multiplayer_peer == peer: leave_online()
	var world := get_node_or_null("World")
	if world:
		world.pump_budget_ms = world.STREAM_BUDGET_MS
		world.visible = false
	if env: env.frozen = true
	get_viewport().disable_3d = true
	begin_pending = false
	menus.progress_src = Callable()
	if is_instance_valid(loading): loading.queue_free()
	if not is_instance_valid(menus.title_ui): menus.show_title()
	if timed_out: _slot_problem("Your rider couldn’t join this time. Check the connection and try again.")
	return true

func _wait_startup_ring(world: Node, at: Vector2, radius: float, scenery: bool, timeout_ms: int, peer: MultiplayerPeer = null) -> bool:
	var started := Time.get_ticks_msec()
	var last_progress := started
	var best: float = world.ring_progress(at, radius, scenery)
	while best < 1.0:
		if peer and (not _join_alive(peer) or not me()): return false
		var now := Time.get_ticks_msec()
		# Slow drives and busy machines can still be loading collision
		# when the original minute is up. Allow real work to finish, with
		# a hard limit even if it keeps inching forward. Decoration never
		# extends the wait.
		if now - last_progress >= timeout_ms or now - started >= 3 * timeout_ms:
			push_warning("STARTUP timeout stage=%s radius=%.0f scenery=%s progress=%.3f elapsed_ms=%d" % [
				loading_stage, radius, scenery, best, now - started])
			return false
		await get_tree().process_frame
		var progress: float = world.ring_progress(at, radius, scenery)
		if progress > best:
			best = progress
			if not scenery: last_progress = Time.get_ticks_msec()
	print("STARTUP ring radius=%.0f scenery=%s elapsed_ms=%d" % [radius, scenery, Time.get_ticks_msec() - started])
	return true

func _fail_startup(loading: Control, world: Node3D):
	_clear_construction_view()
	_finish_loading_timing("failed")
	# Never uncover missing collision or save a failed spawn over the selected slot.
	if cutscenes: cutscenes.abort()
	var rider := me()
	if rider: rider.free()
	leave_online()
	world.pump_budget_ms = world.STREAM_BUDGET_MS
	world.visible = false
	get_viewport().disable_3d = true
	begin_pending = false
	menus.progress_src = Callable()
	loading.queue_free()
	menus.show_title()
	if env: env.frozen = true
	var ui: Array = menus._slot_dialog("Greenville couldn't finish loading")
	var body: VBoxContainer = ui[1]
	var label: Label = menus._label("The area near your starting point didn't finish loading. Try again from Continue, or choose Basic graphics in Settings.", "")
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(label)
	menus._footer(ui[2], ui[3], func(): ui[0].queue_free())

func to_title():
	# A failed write must leave both riders, their controls and their unsaved
	# progress in place, so the very same operation can be retried.
	if not save_time() or (coop and not coop.leave_all()):
		if menus and menus.has_method("save_problem"): menus.save_problem(msg, false)
		return
	if menus and menus.get("pause_ui"): menus.close_pause()
	_cancel_travel_transition()
	if trishaw: trishaw.part()
	leave_activity()
	var p := me()
	if p:
		p.free()
	leave_online()  # b48: quitting to the title ends an online co-op session cleanly (net.gd)
	menus.show_title()
	env.frozen = true

# A building or concert pauses the city around it. Put everything back before the
# title appears, or the next ride starts in a hidden world.
func leave_activity():
	if lifestyle == null: return
	lifestyle.actions.stop()
	lifestyle.end_story_concert()
	lifestyle.close_panel()
	if lifestyle.valet and lifestyle.valet.active(): lifestyle.valet._fold()
	if lifestyle.inside: lifestyle.leave()

# The clock and season live in save.json ("time"), written on pause, title, quit and every 30 s.
func save_time() -> bool:
	# The last world stays loaded behind the title. Its clock and location
	# belong to the old ride, even if the active slot has since been deleted.
	# A host can also replicate our rider while Back still cancels the join.
	# Only accepting the world (hiding the title) makes that position ours.
	if env == null or begin_pending or (menus and menus.title_ui) or me() == null:
		return true
	save.time = env.state()
	var rider := me()
	var pos: Vector3 = lifestyle.outside.origin if lifestyle and lifestyle.inside else rider.global_position
	if lifestyle and not lifestyle.concert_return.is_empty(): pos = lifestyle.concert_return.transform.origin
	save.position = [pos.x, pos.y, pos.z]
	save.last_ride = rider._last_ride  # tomorrow a tap of the ride button brings the same one
	if econ.has(multiplayer.get_unique_id()):
		econ[multiplayer.get_unique_id()].time = save.time
	save.time.frozen = bool(save.time.get("stopped", false))  # what a scene, a seat or the title holds for a while runs on next time
	if SAVE_FILE.write(SAVE, save): return true
	msg = "Couldn’t save this ride. Check your storage and try again."
	return false

func set_season(s: String):
	if env == null:
		save.get_or_add("time", {})["season"] = s
		return
	env.set_season(s)
	save_time()

func _notification(what):
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_now()

# Quit (menu, window close): save, then end the process at the OS level on desktop. A normal SceneTree quit frees
# every node of the streamed world, its MultiMeshes and physics shapes first, which took Bennett's laptop a long
# time. Phones, the web and headless checks quit the normal way.
func quit_now(discard := false):
	if not discard and (not save_time() or (coop and not coop.save_profiles())):
		if menus and menus.has_method("save_problem"): menus.save_problem(msg, true)
		return
	DRAW_THREAD.finish()
	if not OS.has_feature("mobile") and not OS.has_feature("web") and DisplayServer.get_name() != "headless":
		OS.kill(OS.get_process_id())
	get_tree().quit()

static func loading_tip() -> String:
	var t: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/tips.json")).tips
	return t.pick_random().text

var cutscenes: Node  # b34: content/cutscenes.gd (opening, story scenes before and after missions)
func _ensure_cutscenes() -> Node:
	if cutscenes == null:
		cutscenes = load("res://content/cutscenes.gd").new()
		cutscenes.main = self
		add_child(cutscenes)
	return cutscenes

# Match the rider's first area before terrain, cached tile replays, and landmarks choose a focus.
# New Story starts near Mike after content loads; all other unsaved riders start at Unity Park.
func _startup_focus() -> Vector2:
	var saved_position = save.get("position")
	if saved_position is Array and saved_position.size() == 3:
		var at := Vector3(float(saved_position[0]), float(saved_position[1]), float(saved_position[2]))
		if at.is_finite() and FOCUS.contains(Vector2(at.x, at.z)):
			return Vector2(at.x, at.z)
	elif save.get("new_slot", false):
		return FREE_START if free_play() else STORY_START
	return Vector2(lm.unity_park.x + 8 + (multiplayer.get_unique_id() % 7) * 2, lm.unity_park.z)

func _start(responsive := false):
	if has_node("World"):
		if not _connection_world_pending and not _exploration_ready: await _start_exploration(responsive)
		return
	if not dedicated and not _connection_world_pending: _ensure_cutscenes()
	var t := Time.get_ticks_msec()
	# Establish MSAA, GI, fog and shadow features before loading city meshes.
	# Godot's pipeline precompiler can then prepare the variants actually used
	# in play instead of invalidating its work when the environment appears.
	if not dedicated:
		env = ENV.new()
		add_child(env)
		env.load_state(save.get("time", {}))
		if hour_arg >= 0.0: env.set_hour(hour_arg)
	if responsive and _enable_construction_view():
		_clear_construction_view()
		var focus := _startup_focus()
		_construction_cam = Camera3D.new()
		_construction_cam.name = &"ConstructionView"
		_construction_cam.cull_mask = 0
		_construction_cam.position = Vector3(focus.x, 6.0, focus.y)
		add_child(_construction_cam)
		_construction_cam.make_current()
		get_viewport().disable_3d = false
	if responsive and not dedicated:
		var t0 := Time.get_ticks_msec()
		var tiles: Dictionary = await _prepare_city_tiles(str(env.quality))
		print("CITY_TILES wait_ms=", Time.get_ticks_msec() - t0, " status=", tiles.get("status", ""))
	var world: Node3D = load("res://world/world_builder.gd").new()
	world.name = "World"
	# Streets, buildings, terrain, and authored bridge geometry never move.
	# Keep their hierarchy out of interpolation while riders/cameras interpolate.
	if not PerfTelemetry.deckcpu_off:
		world.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	world.world_json = wj  # one parse of world.json (the builder only reads it)
	world.server = dedicated
	world.prepared_boot = _connection_world_pending or (responsive and _ground_prep_allowed())
	if world.prepared_boot and _ground_preparation != null:
		# The prepared terrain becomes this World's sampler; there is no second decode or duplicate raster.
		while not _ground_preparation.ready(): await get_tree().process_frame
		world.adopt_ground(_ground_preparation)
		_drop_ground_preparation()

	world.async_boot = responsive
	# Start venue streaming at the covered-loading allowance during the
	# asynchronous build/setup yields, rather than the later rider-ring wait.
	if responsive: world.pump_budget_ms=COVERED_STREAM_BUDGET_MS
	if responsive: world.stream_focus = _startup_focus()
	world.visible = not responsive or is_instance_valid(_construction_cam)  # cull_mask=0 avoids draws while allowing incremental surface precompile
	if world.has_method("set_detail_bubble"):
		world.set_detail_bubble(world.stream_focus if responsive else Vector2(lm.liberty_bridge.x, lm.liberty_bridge.z), detail_radius_m)
	add_child(world)
	print("STARTUP world_boot focus=",world.stream_focus," pump_budget_ms=",world.pump_budget_ms," season=",env.season if env else "server"," hour=",env.hour if env else -1)
	if responsive:
		await world.build()
	world.visible = true
	_ground_points(world.terrain)
	if responsive: await get_tree().process_frame
	if dedicated:
		await _start_exploration(responsive)
		world_ready = true
		print("SERVER world built in %d ms, storefront colliders=%d" % [Time.get_ticks_msec() - t, world.stats.get("storefronts", 0)])
		return
	env.changed.connect(func(): if world.season != env.season: world.apply_season(env.season))
	world.apply_season(env.season)
	if responsive: await get_tree().process_frame
	if menus == null:
		menus = MENUS.new()
		menus.main = self
		add_child(menus)
	if not _connection_world_pending: await _start_exploration(responsive)
	if not dedicated: _add_optional("res://district/district.gd")  # b36 DISTRICT: the Falls Park Conference District (node "District", group "district")
	if responsive: await get_tree().process_frame
	if not dedicated: _add_optional("res://world/td_stage.gd")  # b36 STAGE: the TD Stage (node "TdStage", groups "td_stage", "map_blockers")
	if responsive: await get_tree().process_frame
	if not dedicated: _add_optional("res://world/unity_sign.gd")  # b36 UNITY SIGN: the UNITY letters in Unity Park (node "UnitySign", group "unity_sign")
	if responsive: await get_tree().process_frame
	_hud()
	var tools := preload("res://debug/game_tools.gd").new()
	tools.main = self
	add_child(tools)
	var crowd := get_node_or_null("/root/Crowd")
	if crowd and responsive: await crowd.ensure_ready(self)
	world_ready = true

func _start_exploration(responsive := false):
	if _exploration_ready: return
	if _exploration_loading:
		while _exploration_loading: await get_tree().process_frame
		return
	var world: Node3D=get_node_or_null("World")
	if world==null:return
	_exploration_loading=true
	if not dedicated:_ensure_cutscenes()
	community = load("res://content/community.gd").new()
	community.name = "Community"
	community.main = self
	add_child(community)
	if responsive: await get_tree().process_frame
	lifestyle = load("res://content/lifestyle.gd").new()
	lifestyle.main = self
	lifestyle.name = "Lifestyle"
	add_child(lifestyle)
	if responsive: await get_tree().process_frame
	if dedicated:
		_exploration_ready=true
		_exploration_loading=false
		return
	_planes(world)
	airport = AIRPORT.new()
	airport.name = "AirportTraffic"
	add_child(airport)
	airport.setup(self, world, wj, apron)
	if responsive: await get_tree().process_frame
	var crowd := get_node_or_null("/root/Crowd")  # its trolley's stops get their signs (docs/CHECKPOINT-roads.md hand-off)
	if crowd and responsive: await crowd.ensure_ready(self)
	if crowd and crowd.has_method("_main") and crowd._main() == self and crowd.trolley:
		world.place_trolley_stops(crowd.trolley)
	if multiplayer.is_server() or multiplayer.multiplayer_peer is OfflineMultiplayerPeer or begin_pending:  # b36 begin_pending: a title co-op client builds after joining and needs content as before
		content = CONTENT.new()
		content.main = self
		content.async_init = responsive
		add_child(content)
		if responsive:
			await get_tree().process_frame
			if content.has_method("prepare_world_entities_async"):
				await content.prepare_world_entities_async()
	world_missions = load("res://content/world_missions.gd").new()
	world_missions.main = self
	add_child(world_missions)
	if responsive: await get_tree().process_frame
	if not dedicated:  # ambient life (world/wildlife.gd), client-side
		wildlife = load("res://world/wildlife.gd").new()
		wildlife.main = self
		add_child(wildlife)
		if responsive: await get_tree().process_frame
		zoo = load("res://world/zoo.gd").new()
		zoo.main = self
		add_child(zoo)
		if responsive: await get_tree().process_frame
	add_child(load("res://explore/secrets.gd").new())  # b35 EXPLORE: ears, caches, overlooks, gossip (before the HUD: its prompt joins hud_prompt)
	if not dedicated: _add_optional("res://interact/fishing/fishing.gd")  # a line in the Reedy, the lakes and the ponds (before the HUD, as above)
	if responsive: await get_tree().process_frame
	if not dedicated: _add_optional("res://home/home.gd")  # b36 HOME: the cottage to decorate (node "Home", group "home")
	if responsive: await get_tree().process_frame
	if not dedicated:
		park_trial = preload("res://interact/unity_trial.gd").new()
		add_child(park_trial)
	# A guest's World already has its HUD. Add exploration place names and
	# Miss Lottie exactly once when the player starts Story/Free Play.
	var overlay:=get_node_or_null("HUD")
	if overlay and content:
		overlay.polys.clear()
		overlay._index_places(content.places)
	if overlay:
		_setup_exploration_map()
		trishaw.arrive()
	_exploration_ready=true
	_exploration_loading=false

# b36: an optional system's script that fails to compile (an agent mid-edit, a bad patch) must not abort _start before the
# HUD: it is skipped with a warning.
func _add_optional(path: String) -> Node:
	var sc = load(path) if ResourceLoader.exists(path) else null
	if not (sc is Script) or not sc.can_instantiate():
		push_warning("skipped %s: it does not compile" % path)
		return null
	var n: Node = sc.new()
	add_child(n)
	return n

func _launch_smoke_test():
	# Exercise the selected slot, including its spawn and calendar, without
	# erasing the save or skipping straight from load to engine shutdown.
	await begin(not FileAccess.file_exists(SAVE))
	var tree := get_tree()
	for i in 60: await tree.physics_frame
	var world: Node = get_node("World")
	var okay: bool = world_ready and not begin_pending and me() != null and world.visible and not get_viewport().disable_3d
	print("NATIVE_LAUNCH_SMOKE ", JSON.stringify({"okay": okay, "msec": Time.get_ticks_msec(), "cache": world.bc_stats, "position": [me().global_position.x, me().global_position.y, me().global_position.z] if me() else []}))
	# Stop producing frames and stream requests before the native renderer
	# and Terrain3D are torn down. Let the scene drain its outstanding jobs
	# while the RenderingServer is still running.
	tree.paused = true
	tree.root.disable_3d = true
	for child in tree.root.get_children():
		child.process_mode = Node.PROCESS_MODE_DISABLED
	await tree.process_frame
	var result := 0 if okay else 1
	tree.create_timer(.35,true).timeout.connect(tree.quit.bind(result))
	tree.call_deferred("unload_current_scene")

# Everything placed from landmarks.json / world.json x,z gets its y from the terrain.
func _ground_points(t: Node3D):
	var w := get_node("World")
	for id in lm:
		lm[id].y = w.landmarks[id].position.y if w.landmarks.has(id) else t.height(lm[id].x, lm[id].z)  # bridge: deck height
		if w.falls != null and id in ["falls_park", "liberty_bridge"]:
			lm[id].y = w.falls.origin.y  # both hang in the park's own frame, also while their models are not loaded yet: fast travel and photo targets count from there
		lmx[id].origin.y = lm[id].y
	for i in checkpoints.size(): checkpoints[i].y = t.height(checkpoints[i].x, checkpoints[i].z)

# Terrain (the falls glb's surface in its footprint), or a deck / the Springer St embankment over it, plus the ribbon drawn
# there (world_builder.ground_y: trail, street, walk); under: a trail walker, who goes
# through the Springer St tunnel instead of over the road embankment above it.
func outdoor_ground(xz: Vector2, under := false, lift := true, near_y := NAN) -> Vector3:
	var w := get_node_or_null("World")
	return Vector3(xz.x, w.ground_y(xz, under, lift, near_y) if w else 0.0, xz.y)  # world-content round: the top of the drawn surface

func ground(xz: Vector2, under := false, lift := true, near_y := NAN) -> Vector3:  # lift false: the terrain / deck under the ribbon (crowd, cars add their own); near_y: the caller's height (b40: the nearer of a deck and the trail under it)
	if lifestyle and lifestyle.inside:
		return Vector3(xz.x, lifestyle.ROOM_Y, xz.y)
	return outdoor_ground(xz, under, lift, near_y)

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

	# Keep the two original starts and hangar index stable. A student coming
	# from Lena's lesson can walk around the terminal to a fourth trainer.
	if world.kgmu_counts.get("terminal",0)>0:
		var plane:Node3D=PLAYER.plane_visual()
		plane.name="plane_tower"
		plane.transform=Transform3D(Basis(Vector3.UP,TOWER_RAMP.YAW-PI),
			ground(TOWER_RAMP.world(TOWER_RAMP.STAND)))
		add_child(plane)
		planes.append(plane)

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
			var fl = content.flight if content else null
			if "plane" not in save.owned and not free_play() and not (fl and fl.loans_plane(save)):
				msg = "You need a pilot license first. Ask Knox."
				return true
			pl.visible = false
			p.mode = "plane"
			var lined_up = fl.runway_start() if fl else null   # a flying lesson begins on the runway
			p.global_transform = lined_up if lined_up != null else Transform3D(pl.global_basis, pl.global_position + Vector3.UP * 0.5)
			p._cam_fresh = true
			p.speed = 0.0
			p.thr = 0.0
			p.gear_down = true
			msg = fl.words("plane") if fl else preload("res://content/flight.gd").words("plane")
			return true
	return false

func _on_crash():
	var p := me()
	var audio := get_node_or_null("/root/Audio")
	if audio:
		audio.play_event("plane_touchdown", null, 4.0)
	if p:
		var lined_up = content.flight.runway_start() if content else null
		p.global_transform = lined_up if lined_up != null else apron
		p.velocity = Vector3.ZERO
		p.thr = 0.0
		p._cam_fresh = true
		msg = "That was a bump! Try again: nose a little up, wheels down, nice and slow."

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
	if not prepare_online_profile():
		printerr("Cannot join with an unreadable saved ride.")
		get_tree().quit(1)
		return
	var peer := ENetMultiplayerPeer.new()
	peer.create_client(ip, PORT)
	multiplayer.multiplayer_peer = peer
	multiplayer.connected_to_server.connect(join_profile)
	multiplayer.connection_failed.connect(func(): print("CLIENT connection failed"); get_tree().quit(1))
	multiplayer.server_disconnected.connect(func(): print("CLIENT server gone"); get_tree().quit(0 if check else 1))
	_start()

func online_spawn_data(id: int) -> Dictionary:
	var data: Dictionary={"id":id}
	if not multiplayer.is_server():return data
	# Spawn data comes from the server. A joining peer's own save must not
	# send their rider to an unrelated old position or the Unity Park fallback.
	var host: Node3D=players.get_node_or_null("1")
	if is_instance_valid(host):
		data.position=local_coop()._beside_spot(id,[])
		data.rotation=Vector3(0,host.rotation.y,0)
	return data

func _spawn_player(data) -> Node:
	var id: int=int(data.get("id",0)) if data is Dictionary else int(data)
	var p: CharacterBody3D = PLAYER.new()
	p.name = str(id)
	if str(id) == str(multiplayer.get_unique_id()):
		p.free_play = free_play()
	p.position = ground(Vector2(lm.unity_park.x + 8 + (int(id) % 7) * 2, lm.unity_park.z)) + Vector3.UP
	if str(id) == str(multiplayer.get_unique_id()):
		p._last_ride = str(save.get("last_ride", "bike"))
		var saved_position = save.get("position")
		if saved_position is Array and saved_position.size() == 3:
			var at := Vector3(float(saved_position[0]), float(saved_position[1]), float(saved_position[2]))
			if at.is_finite() and FOCUS.contains(Vector2(at.x, at.z)):
				var support: Vector3 = ground(Vector2(at.x, at.z), false, true, at.y)
				p.position = at if at.y >= support.y - 0.2 and at.y < support.y + 60 else support + Vector3.UP
		elif save.get("new_slot", false) and free_play():
			p.position = ground(FREE_START) + Vector3.UP * .05
			var direction := FREE_FACING - FREE_START
			p.rotation.y = atan2(-direction.x,-direction.y)
		elif save.get("new_slot", false) and not free_play() and content:
			p.position = ground(STORY_START) + Vector3.UP * .05
			p.rotation.y = atan2(-STORY_FACING.x, -STORY_FACING.y)
	if data is Dictionary and data.get("position") is Vector3 and data.position.is_finite() and FOCUS.contains(Vector2(data.position.x,data.position.z)):
		p.position=data.position
		if data.get("rotation") is Vector3 and data.rotation.is_finite():p.rotation=data.rotation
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
	_cancel_travel_game(id)
	var p := players.get_node_or_null(str(id))
	if p:
		p.queue_free()
	if check:
		print("SERVER client left; peers seen=2")
		get_tree().quit(0)

# b48 LOCAL CO-OP (coop/coop.gd): extra riders on this instance, each on its own pad, in split views or one shared view.
# Created on first use (Pause / title "Add player"); never online (net co-op keeps one rider per instance).
var coop: Node
func local_coop() -> Node:
	if coop == null:
		coop = load("res://coop/coop.gd").new()
		coop.name = "LocalCoop"
		coop.main = self
		add_child(coop)
	return coop

# Every rider this instance drives: player 1 first, then local co-op riders (map markers, checks).
func local_riders() -> Array:
	var out := []
	if me(): out.append(me())
	if coop: out.append_array(coop.riders())
	return out

# b48: end an online co-op session (Pause > Leave co-op, quit to title). The host keeps riding solo (its rider is "1" online
# and offline); a guest's rider is named by its peer id, so a guest leaves through the title (to_title calls this).
func leave_online() -> bool:
	var net := get_node_or_null("/root/Net")
	var peer := multiplayer.multiplayer_peer
	if peer == null or peer is OfflineMultiplayerPeer: return false
	var was_host := multiplayer.is_server()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()  # first: the old peer's disconnect signals never reach net.gd
	peer.close()
	for r in players.get_children():
		if r.name != "1" or not was_host: r.queue_free()
	for id in econ.keys():
		if id != 1: econ.erase(id)
	trial.clear()
	trishaw.takes(0)
	if net:
		net.room = ""
		net.code = ""
		net.status = "You left the co-op session."
		if not was_host and net.has_method("ev") and net.ev(): net.ev().forced = null
	msg = "You left the co-op session. Riding solo." if was_host else ""
	print("NET left co-op (host=%s)" % was_host)
	return true

# Everybody asks who the rider is, a hundred times in every picture: one answer holds for the picture, as long as the
# rider is there and the connection is the same.
var _me: Node = null
var _me_frame := -1
var _me_peer: MultiplayerPeer = null
func me() -> Node:
	if not is_inside_tree() or multiplayer == null: return null
	var peer: MultiplayerPeer = multiplayer.multiplayer_peer
	if peer == _me_peer and _me_frame == Engine.get_process_frames() and is_instance_valid(_me) and _me.get_parent() == players: return _me
	if peer == null or peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED: return null
	_me = players.get_node_or_null(str(multiplayer.get_unique_id()))
	_me_peer = peer
	_me_frame = Engine.get_process_frames()
	return _me

# --- economy (server authoritative) --------------------------------------------

func join_profile():
	_guest_progress.begin(multiplayer.multiplayer_peer, SAVE, save)
	hello.rpc_id(1, save)

func reserve_order(order: String, price: int) -> bool:
	if multiplayer.is_server(): return true
	sync_guest_progress()
	if _guest_progress.reserve(multiplayer.multiplayer_peer, SAVE, save, order, price): return true
	msg = "Waiting for the shop to confirm your order." if _guest_progress.reserved(multiplayer.multiplayer_peer, SAVE) > 0 else "Not enough Rabbit Bucks."
	return false

func sync_guest_progress():
	if multiplayer.is_server() or multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED: return
	var changes := _guest_progress.outgoing(multiplayer.multiplayer_peer, SAVE, save)
	if not changes.is_empty(): personal_progress.rpc_id(1, changes)

const SAVE_FAILED := "The game can’t save right now. Your disk may be full."

func commit_guest(s: Dictionary, text: String):
	save = s
	if text != "": msg = text
	if not SAVE_FILE.write(SAVE, save): msg = SAVE_FAILED
	sync_guest_progress()

@rpc("any_peer", "call_remote", "reliable")
func personal_progress(changes: Dictionary):
	if not multiplayer.is_server(): return
	var id := multiplayer.get_remote_sender_id()
	if id > 1 and econ.has(id):
		_guest_progress.apply_personal(econ[id], changes)

# Only the initial greeting seeds this guest's account. Later personal commits
# must never replace a confirmed order while its reply is still in flight.
@rpc("any_peer", "call_local", "reliable")
func hello(client_save: Dictionary):
	if not multiplayer.is_server(): return
	var id := multiplayer.get_remote_sender_id()
	if id != 1 and econ.has(id): return
	econ[id] = client_save.duplicate(true)
	econ[id].erase(_guest_progress.ADJUSTMENT)
	econ[id].erase(_guest_progress.LOOK_VERSION)
	econ[id].bucks = int(client_save.get("bucks", 0))
	for k in ["owned", "found"]:
		econ[id][k] = client_save.get(k, [])
	preload("res://content/free_play_unlocks.gd").grant(econ[id])  # Free Play: every ride, perk, hop, ring and shortcut
	if dedicated or check:
		print("SERVER hello from %d peers=%d" % [id, multiplayer.get_peers().size() + 1])
	var welcome := "Ride the trail at Unity Park for Rabbit Bucks." if bool(client_save.get("free_play", false)) \
		else "Welcome back to Greenville." if "opening" in client_save.get("cutscenes_seen", []) else "Welcome to Greenville."
	set_save.rpc_id(id, econ[id], welcome)
	if id != 1:
		trishaw.takes.rpc_id(id, trishaw.host)  # a late joiner sees a ride already under way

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
		preload("res://ride_wallet.gd").adjust(self, e, -int(PRICES[item]))
		e.owned.append(item)
		why = "Bought %s! Tab / Y / Mode to switch." % item
	set_save.rpc_id(id, e, why, "ride/" + item)

# The outfit as a saved value (ui/wardrobe.gd writes save.appearance; the crowd's riders read save.outfit). The Cafe's
# "Wear:" buttons are gone (the wardrobe replaced them); this setter stays for tools/check_activities.gd's wardrobe step.
@rpc("any_peer", "call_local", "reliable")
func wear(o: String):
	var id := multiplayer.get_remote_sender_id()
	if econ.has(id) and o in PLAYER.OUTFITS:
		econ[id].outfit = o
		set_save.rpc_id(id, econ[id], "Wearing: " + o)

@rpc("authority", "call_local", "reliable")
func set_save(s: Dictionary, text: String, receipt := ""):
	if not receipt.is_empty(): _guest_progress.settle(receipt)
	if preload("res://explore/party_pickup.gd").suspended(self) or SAVE_FILE.unreadable(SAVE): return
	if not multiplayer.is_server():
		s = _guest_progress.receive(multiplayer.multiplayer_peer, SAVE, save, s)
	save = s
	# A hidden rabbit found in the middle of a task: the coin, its sound and the count are enough.
	if not (text.contains("idden rabbit") and content and content.in_a_task()): msg = text
	if not SAVE_FILE.write(SAVE, save): msg = SAVE_FAILED
	if me():
		_apply_play(me())
		me().outfit = save.get("outfit", "casual")

# Free play / creative mode (world-content round, Bennett: "an exploration / creative mode vs the minigame mode"): Settings
# toggle, mirrored in user://settings.json ("free_play") and the save ("free_play"): every vehicle (bike, ebike, skates,
# trishaw, jetpack; the plane at KGMU without the licence) and every wardrobe look, sprint without tiring.
const FREE_MODES := ["cargo_bike", "scooter", "walk", "bike", "ebike", "skates", "bmx", "longboard", "trishaw", "jetpack"]
func should_play_opening() -> bool:
	return bool(save.get("new_slot", false)) and not free_play()

func free_play() -> bool:
	if save.has("free_play"):
		return bool(save.free_play)
	var st = JSON.parse_string(FileAccess.get_file_as_string(PLAYER.SETTINGS)) if FileAccess.file_exists(PLAYER.SETTINGS) else null
	return st is Dictionary and bool(st.get("free_play", false))

func set_free_play(on: bool):
	# A slot's mode is chosen at creation and never changed during play.
	if me() or FileAccess.file_exists(SAVE): return
	save.free_play = on

# The index is only a shortcut to the chosen ride. If it was lost, a single
# numbered save is unambiguous. In a household with several riders, Continue
# must ask whose ride it is before it can write anything or join a host.
func _restore_slot_binding():
	var indexed := FileAccess.file_exists(SLOT_INDEX)
	var index = SAVE_FILE.read(SLOT_INDEX) if indexed else null
	var active = index.get("active") if index is Dictionary else null
	if (active is float or active is int) and active >= 1 and active <= 6 and int(active) == active:
		SAVE = "user://slot_%d.json" % int(active)
		if FileAccess.file_exists(SAVE): return
	var files: Array[String] = []
	for i in range(1, 7):
		var path := "user://slot_%d.json" % i
		if FileAccess.file_exists(path): files.append(path)
	if not files.is_empty():
		SAVE = files[0]
		_choose_slot = files.size() > 1
	elif indexed and SAVE == "user://save.json":
		# A deleted last ride leaves the old pre-slots backup untouched.
		SAVE = "user://slot_1.json"

# Preserve the original bytes and bind the numbered copy before the first
# online write. A preview followed by Back and Join must use Continue's ride.
func _migrate_legacy() -> bool:
	if SAVE != "user://save.json" or FileAccess.file_exists(SLOT_INDEX): return true
	var path := "user://slot_1.json"
	if not FileAccess.file_exists(path):
		if not FileAccess.file_exists(SAVE): return true
		if SAVE_FILE.read(SAVE) == null or SAVE_FILE.unreadable(SAVE): return false
		var temp := path + ".migrating"
		if DirAccess.copy_absolute(SAVE, temp) != OK: return false
		if FileAccess.get_file_as_bytes(temp) != FileAccess.get_file_as_bytes(SAVE) or DirAccess.rename_absolute(temp, path) != OK:
			DirAccess.remove_absolute(temp)
			return false
	var existing = SAVE_FILE.read(path)
	if not existing is Dictionary: return false
	if not SAVE_FILE.write(SLOT_INDEX, {"active": 1, "legacy_migrated": true}): return false
	SAVE = path
	if not me():
		save = existing
		econ.clear()
	SAVE_FILE.activated(SAVE)
	return true

func prepare_online_profile() -> bool:
	if _choose_slot or SAVE_FILE.unreadable(SAVE) or not _migrate_legacy(): return false
	if FileAccess.file_exists(SAVE) and SAVE_FILE.read(SAVE) == null: return false
	if coop and not coop.save_profiles(): return false
	return true

func slots() -> Array:
	_migrate_legacy()
	var result := []
	for i in range(1, 7):
		var path := "user://slot_%d.json" % i
		var occupied := FileAccess.file_exists(path)
		var value = SAVE_FILE.read(path) if occupied else null
		result.append({"id": i, "exists": occupied, "data": value if value is Dictionary else {}, "unreadable": occupied and value == null})
	return result

func delete_slot(id: int) -> bool:
	# No deletion while a ride is starting or already underway.
	if id < 1 or id > 6 or _slot_pending or begin_pending or me() != null or menus == null or menus.title_ui == null: return false
	if coop and coop.slot_player(id) > 0: return false
	var path := "user://slot_%d.json" % id
	if not FileAccess.file_exists(path): return false
	var current := clampi(int(SAVE.trim_prefix("user://slot_").trim_suffix(".json")), 1, 6)
	var next := current
	var fallback := {"bucks": 0, "owned": [], "found": []}
	if current == id:
		next = id  # now empty, if no other ride is available
		for other in range(1, 7):
			if other == id or (coop and coop.slot_player(other) > 0): continue
			var remaining := "user://slot_%d.json" % other
			if not FileAccess.file_exists(remaining): continue
			var loaded = SAVE_FILE.read(remaining)
			if loaded is Dictionary:
				next = other
				fallback = loaded
				break
	var remaining_count := 0
	for other in range(1, 7):
		if other != id and FileAccess.file_exists("user://slot_%d.json" % other):
			remaining_count += 1
	var still_choose := _choose_slot and remaining_count > 1
	var had_index := FileAccess.file_exists(SLOT_INDEX)
	var prev_index = SAVE_FILE.read(SLOT_INDEX) if had_index else null
	var next_index := {"legacy_migrated": true} if still_choose else {"active": next, "legacy_migrated": true}
	# Resolve Continue before deleting anything. Even the last deletion needs
	# an index so the original, untouched legacy save isn't reimported.
	if not SAVE_FILE.write(SLOT_INDEX, next_index): return false
	if DirAccess.remove_absolute(path) != OK:
		if not had_index: DirAccess.remove_absolute(SLOT_INDEX)
		elif prev_index is Dictionary: SAVE_FILE.write(SLOT_INDEX, prev_index)
		else: SAVE_FILE.write(SLOT_INDEX, {"legacy_migrated": true} if _choose_slot else {"active": current, "legacy_migrated": true})
		return false
	preload("res://ui/slot_info.gd").delete_thumb(path)
	if current == id:
		econ.clear()
		SAVE = "user://slot_%d.json" % next
		save = fallback
		SAVE_FILE.activated(SAVE)
	# With no other ride left to pick, Continue and online play use this one.
	if _choose_slot:
		_choose_slot = range(1, 7).map(func(i): return "user://slot_%d.json" % i).any(func(other): return other != SAVE and FileAccess.file_exists(other))
	return true

func create_slot(id: int, mode: String, difficulty := 0, look := {}) -> bool:
	if id < 1 or id > 6 or _slot_pending or begin_pending or mode not in ["story", "free"]: return false
	var path := "user://slot_%d.json" % id
	if FileAccess.file_exists(path): return false
	var fresh := {"bucks": STARTER_BUCKS, "owned": [], "found": [], "outfit": "casual", "free_play": mode == "free", "schema": 2, "new_slot": true,
		"began": int(Time.get_unix_time_from_system())}      # the photo from the café is older or younger than that (sunday/keepsake.gd)
	if mode == "free":
		var seasons := preload("res://ui/season_picker.gd")
		var start: String = seasons.starting_season()
		var first: Dictionary = seasons.first_day(start)
		fresh["calendar_month"] = first.month
		fresh["calendar_year"] = first.year
		fresh["time"] = {"season":start, "hour":10.25, "day":first.day, "frozen":false}
	else: load("res://content/first_hour.gd").new_story(fresh)  # October, golden light
	preload("res://content/free_play_unlocks.gd").grant(fresh)  # a no-op for Story
	if mode == "story" and difficulty > 0: fresh["difficulty"] = clampi(difficulty, 0, 2)  # b39 content/difficulty.gd; absent = Easy
	if not look.is_empty():
		fresh.appearance = PLAYER.normalize(look)
		fresh.outfit = fresh.appearance.outfit
	if not SAVE_FILE.write(path, fresh): return false
	preload("res://ui/slot_info.gd").delete_thumb(path)
	return true

func select_slot(id: int, mode := "", difficulty := 0):
	if id < 1 or id > 6 or begin_pending or _slot_pending: return  # already on its way: a second press must not start the loading over
	if coop and coop.slot_player(id) > 0:
		_slot_problem("Player %d is using this slot. Choose another ride or have them leave first." % coop.slot_player(id))
		return
	if coop and not coop.save_profiles():
		_slot_problem(msg)
		return
	var path := "user://slot_%d.json" % id
	if mode != "" and not create_slot(id, mode, difficulty):
		_slot_problem("Couldn’t create this ride. Check your free space or pick another slot.")
		return
	if not FileAccess.file_exists(path):
		_slot_problem("This slot is empty. Pick another ride or start a new one.")
		return
	var selected = SAVE_FILE.read(path)
	if not selected is Dictionary:
		_slot_problem("This slot could not be read. Its file has been preserved.")
		return
	if not SAVE_FILE.write(SLOT_INDEX, {"active": id, "legacy_migrated": true}):
		_slot_problem("Couldn’t select this ride. Your slot is safe. Check your free space and try again.")
		return
	_choose_slot = false
	if not has_node("World") and not begin_pending and (coop == null or not coop.active()):
		SAVE = path
		save = selected
		SAVE_FILE.activated(SAVE)
		econ.clear()
		get_tree().paused = false
		_slot_pending = true
		_begin_selected_slot.call_deferred()
		return
	var tree := get_tree()
	var was_paused := tree.paused
	_slot_pending = true
	tree.set_meta("start_slot", true)
	tree.paused = false
	if tree.current_scene == null or tree.reload_current_scene() != OK:
		# The index and slot are already safely on disk. Let the player retry
		# without a stale start request or a permanent double-tap guard.
		tree.remove_meta("start_slot")
		tree.paused = was_paused
		_slot_pending = false
		_slot_problem("Your ride is saved. Couldn’t load it this time. Please try again.")

func _begin_selected_slot():
	_slot_pending = false
	begin(false)

func _slot_problem(detail: String):
	msg = detail
	if menus and menus.title_ui: menus.slot_problem(detail)

func _apply_play(p: Node):
	var fp := free_play()
	p.free_play = fp
	p.allowed = FREE_MODES.duplicate() if fp else ["walk"] + save.get("owned", [])
	if save.get("bcycle_rented", false) and "ebike" not in p.allowed: p.allowed.append("ebike")
	if CONTENT.FIRST_RIDE.bike_lent(save) and "bike" not in p.allowed: p.allowed.append("bike")  # b93: Mike lends it with the pizza
	if not fp and preload("res://content/trail_network_mission.gd").loans_trishaw(save) and "trishaw" not in p.allowed: p.allowed.append("trishaw")  # b93: Calin's Blue Line ride
	if not fp and preload("res://content/room_to_grow/rules.gd").loans_cargo_bike(save) and "cargo_bike" not in p.allowed: p.allowed.append("cargo_bike")  # b93: Tina's kit run
	if not fp and preload("res://content/greenville_welcome/rules.gd").loans_ebike(save) and "ebike" not in p.allowed: p.allowed.append("ebike")  # b93: Shannon's e-bike for the trolley dash
	if trishaw and trishaw.lends(p) and "trishaw" not in p.allowed: p.allowed.append("trishaw")
	if not fp and preload("res://content/flight.gd").loans_jetpack(save) and "jetpack" not in p.allowed: p.allowed.append("jetpack")  # Knox's flying lesson
	if not fp and preload("res://content/gigs/loans.gd").skates(save) and "skates" not in p.allowed: p.allowed.append("skates")  # Mike's, for Skate School
	if fp and int(p.get("coop_index")) > 0: preload("res://content/free_play_unlocks.gd").apply_rider(self, p)  # local co-op guests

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
	if preload("res://explore/party_pickup.gd").suspended(self): return
	econ[id].bucks += bucks
	set_save.rpc_id(id, econ[id], text)

# --- photo hunt: 100 bucks once per statue per save -------------------------------

var _statue_look := Vector3.INF  # after a look round from here no statue is in reach before _statue_free metres are gone
var _statue_free := 0.0
func near_statue(pos: Vector3) -> String:
	if statues.is_empty() or _flat(pos, _statue_look) < _statue_free: return ""
	var closest := INF
	for sid in statues:
		var d := _flat(pos, lm[sid])
		if d < PHOTO_RADIUS:
			return sid
		closest = minf(closest, d)
	_statue_look = pos
	_statue_free = closest - PHOTO_RADIUS
	return ""

# F / gamepad X / touch "Use": statue photo (fast travel opens client-side).
@rpc("any_peer", "call_local", "reliable")
func use_action():
	var id := multiplayer.get_remote_sender_id()
	var p := players.get_node_or_null(str(id))
	if p == null or not econ.has(id):
		return
	var sid := near_statue(p.global_position)
	if sid == "":
		note.rpc_id(id, "Get within 10 ft of a bronze statue to take its photo.")
	elif "photo:" + sid in econ[id].found:
		note.rpc_id(id, "Already photographed.")
	else:
		econ[id].found.append("photo:" + sid)
		_award(id, PHOTO_BUCKS, "Photo! +%d Rabbit Bucks (%d/%d statues)" % [PHOTO_BUCKS,
			econ[id].found.filter(func(f): return f.begins_with("photo:")).size(), statues.size()])

# --- Fly Ball at Fluor Field: interact/fly_ball.gd ---------------------------------------

@rpc("authority", "call_local", "reliable")
func minigame_fly_catch():
	var ix := get_node_or_null("/root/Interact")
	if ix and ix.get("explore") and ix.explore.get("minigames"):
		ix.explore.minigames.notify_fly_catch()

@rpc("authority", "call_local", "reliable")
func ball(from: Vector3, to: Vector3, secs: float):
	if hud: add_child(FLY_BALL.new(from, to, secs))

# --- café bread runs and timed event deliveries ---------------------------------------------

# Taking a bread bag is deliberate. Walking up for coffee, stopping for a
# photo, and finishing a race at the door must not start a delivery.
func at_bakery(p:Node3D) -> bool:
	return p!=null and not p.parked and not p.indoors and (
		_flat(p.global_position,counter())<=SHOP_RADIUS or _flat(p.global_position,door())<2.5)

func bakery_available(id:int) -> bool:
	return not travel_pending and not busy(id) and not pending_dlv.has(id) and _travel_allowed(id)

func bakery_timed() -> bool:
	return not multiplayer.multiplayer_peer is OfflineMultiplayerPeer

@rpc("any_peer","call_local","reliable")
func bakery_run(cancel:bool):
	if not multiplayer.is_server(): return
	var id:=multiplayer.get_remote_sender_id()
	if cancel:
		if not dlv.get(id,{}).get("bakery",false): return
		_net("race_left",id,"delivery")
		dlv.erase(id)
		deliver_to.rpc_id(id,Vector3.ZERO,-1.)
		_notify(id,"Bag returned. Thanks for helping out!")
		return
	var p:=players.get_node_or_null(str(id))
	if not econ.has(id) or not at_bakery(p) or not bakery_available(id):
		if econ.has(id): _notify(id,"Come back to the café window when you're free.")
		return
	var timed:=bakery_timed()
	var number:=int(econ[id].get("bakery_loops",0))
	var net:=get_node_or_null("/root/Net")
	if timed: number=int(net.crowd_seed) if net else 0
	var d:=BAKERY.plan(get_node("World").bakery_stops,number)
	if d.is_empty():
		_notify(id,"No loaves waiting just now.")
		return
	d.timed=timed
	d.t0=clock
	dlv[id]=d
	_next_porch(id,d)
	if timed: _net("race_started",id,"delivery")

func _next_porch(id:int,d:Dictionary):
	receive_bag.rpc_id(id,d.target,d.streets[d.n],d.n+1,d.timed)

func _refresh_bag():
	if lifestyle and lifestyle.guide: lifestyle.guide.refresh_destination()
	if me(): me().show_bread_bag(0 if bakery.is_empty() else 4-int(bakery.stop))

@rpc("authority","call_local","reliable")
func receive_bag(pos:Vector3,street:String,stop:int,timed:bool):
	bakery={"street":street,"stop":stop,"timed":timed}
	target=pos
	target_end=clock+DELIVERY_TIME if timed else 0.
	_refresh_bag()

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
		return
	if d.get("timed",true) and now - d.t0 > DELIVERY_TIME:
		_net("race_left",id,"delivery")
		dlv.erase(id)
		deliver_to.rpc_id(id, Vector3.ZERO, -1.)
		_notify(id, "Time's up. You can pick up another bag." if d.get("bakery") else "Delivery time ran out.")
		return
	if _flat(p.global_position,d.target)>=4.: return
	if d.get("bakery") and (absf(p.global_position.y-d.target.y)>3. or p.indoors or p.parked): return
	d.n+=1
	var last:bool=d.n>=d.total
	var words:="Delivered %d of %d!  +%d Rabbit Bucks" % [d.n,d.total,DELIVERY_BUCKS]
	if d.get("bakery"):
		if last:
			econ[id].bakery_loops=int(econ[id].get("bakery_loops",0))+1
		words=["Still warm!","Just in time for lunch!","All three loaves delivered!"][d.n-1]+"  +%d Rabbit Bucks"%DELIVERY_BUCKS
	_award(id,DELIVERY_BUCKS,words)
	if last:
		dlv.erase(id)
		deliver_to.rpc_id(id,Vector3.ZERO,-1.)
		if d.get("timed",true): _net("race_finished",id,"delivery")
		return
	d.t0=now
	d.target=d.pool[d.n]
	if d.get("bakery"): _next_porch(id,d)
	else: deliver_to.rpc_id(id,d.target,DELIVERY_TIME)

@rpc("authority", "call_local", "reliable")
func deliver_to(pos: Vector3, secs: float):
	target = pos if secs > 0 else null
	target_end = _now() + secs
	if not bakery.is_empty():
		bakery.clear()
		_refresh_bag()

# --- fast travel ------------------------------------------------------------------------

func hubs() -> Array:
	# The Furman asset's entrance is on its local +Z shore lawn. A world-Z
	# offset used to land on the peninsula behind the tower's enclosing model.
	var furman: Vector3 = lmx.furman_bell_tower * Vector3(0, 1, 34)
	var world := get_node_or_null("World")
	if world and world.landmarks.has("furman_bell_tower"):
		furman = world.landmarks.furman_bell_tower.global_transform * Vector3(0, 1, 34)
	# Falls Park hub: the trail at the brick overlook above the falls, at world (-25, 67), a metre over the ground. The
	# bridge's own origin (0, 96) lies in the river (b4 playtest: spawned in the waterfall).
	return [["Downtown / Falls Park", lm.liberty_bridge + Vector3(-25.1, 2.4, -28.7)],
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

# Map travel picks its landing before the destination streams in. Test the
# player capsule at teleport's one-metre drop height against nearby upright
# boxes in the same tile records used by _cols_emit, including porch roofs.
func _map_box_overlap(world: Node, at: Vector2) -> bool:
	var center := ground(at) + Vector3.UP * 1.9
	var lo: Vector2i = world._tkey(at - Vector2.ONE * 16.0)
	var hi: Vector2i = world._tkey(at + Vector2.ONE * 16.0)
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			var cols = world._cols.get(Vector2i(x, z))
			if cols == null: continue
			for i in cols.shapes.size():
				var shape = world._cols_shapes[cols.shapes[i]]
				if not shape is BoxShape3D: continue
				var xf: Transform3D = world._col_transform(cols.columns, i)
				if xf.origin.distance_squared_to(center) > 256.0: continue
				if absf(xf.basis.y.normalized().y) < .999: continue
				var local := xf.affine_inverse() * center
				var gap: Vector3 = (local.abs() - shape.size * .5) * xf.basis.get_scale().abs()
				gap.y -= .55  # half the straight section of the 1.8 m capsule
				if gap.max(Vector3.ZERO).length_squared() < .37 * .37: return true
	return false

func _travel_open_xz(requested: Vector2, map_pin := false) -> Vector2:
	var world := get_node_or_null("World")
	if world == null: return Vector2.INF
	var safe := func(at: Vector2) -> Vector2: return at if world._in_falls(at) else world.safe_spawn(at)
	var q: Vector2 = safe.call(requested)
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
		if not FOCUS.contains(at): return false
		if world.falls != null and REEDY_FIELD.distance(world._falls_at(at)) < 20.0 and not _park_open(world, at): return false
		if world._in_falls(at): return true
		if not world._poly_at(at).is_empty() or world._under_landmark(at) and at.distance_to(furman_entry) > 1.0: return false
		if map_pin:
			for i in 8:
				var edge := at + Vector2.from_angle(i * TAU / 8.0) * .4
				if not world._poly_at(edge).is_empty(): return false
			if _map_box_overlap(world, at): return false
		return is_finite(world.ground_y(at)) and world.terrain.normal(at.x, at.y).y > 0.65
	if clear.call(q): return q
	# For arbitrary map pins inside another landmark hull, find an open point
	# beside it. A failed search refuses travel rather than placing the rider in
	# geometry. OSM building interiors were already moved by safe_spawn().
	for radius in range(4, 85, 4):
		for direction in 16:
			var candidate: Vector2 = safe.call(q + Vector2.from_angle(direction * TAU / 16.0) * radius)
			if clear.call(candidate): return candidate
	return Vector2.INF

# Falls Park is a landmark to be in, and the Liberty Bridge's frame spans its lawns, so the rules for buildings do not
# fit there: any level, dry ground will do, off the stones and walls. The land beside it may slope as its lanes do, but
# not like the rocks above the river.
func _park_open(world: Node, at: Vector2) -> bool:
	var l: Vector2 = world._falls_at(at)
	var y: float = world.ground_y(at)
	var slope := 0.4 if world._in_falls(at) else 0.7
	return not REEDY_FIELD.top(l) - REEDY_FIELD.ground(l) > 0.1 and is_nan(REEDY_FIELD.water(l)) \
		and range(8).all(func(k): return absf(world.ground_y(at + Vector2.from_angle(k * TAU / 8.0)) - y) < slope)

# Nearby physical escape point for P19. Keep this local to the rider: it
# validates both a walkable collider beneath the spot and capsule clearance.
func recover_stuck(rider: Node = null) -> bool:  # b48: a local co-op rider passes itself
	var p: Node = rider if rider else me()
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
	var riders: Array[RID] = []  # b48: never onto another rider's head (local co-op riders, online peers)
	for r in local_riders() + players.get_children():
		if r is CollisionObject3D: riders.append(r.get_rid())
	var self_only: Array[RID] = [p.get_rid()]  # the capsule must still see the other riders
	var near_hole: Array[RID] = [p.get_rid(),RID()]
	for radius in range(2, 33, 2):
		for angle in 16:
			var q: Vector2 = from + Vector2.from_angle(float(angle) * TAU / 16.0) * float(radius)
			if not FOCUS.contains(q) or (not _park_open(world, q) if world._in_falls(q) else not world._poly_at(q).is_empty() or world._under_landmark(q)):
				continue
			var ground_y: float = world.ground_y(q, false, true, p.global_position.y)  # b40: never up onto a deck overhead
			if not is_finite(ground_y) or world.terrain.normal(q.x, q.y).y < 0.65:
				continue
			var ray := PhysicsRayQueryParameters3D.create(Vector3(q.x, ground_y + 8.0, q.y), Vector3(q.x, ground_y - 8.0, q.y))
			ray.exclude = riders
			var hit: Dictionary = GROUND_RAY.intersect(space, ray)
			if hit.is_empty() or hit.normal.y < 0.65 or absf(hit.position.y - ground_y) > 1.0:
				continue
			var landing: Vector3 = hit.position + Vector3.UP * 0.16
			shape_query.transform = Transform3D(Basis(), landing + Vector3.UP * 0.9)
			# The support ray already skips Terrain3D's NaN heightmap cells
			# beside the falls. Use that same surface for the clearance test.
			near_hole[1] = preload("res://camera/passive_cam.gd").hole_terrain_rid(
				world.terrain, landing, landing + Vector3.UP * capsule.height)
			shape_query.exclude = near_hole if near_hole[1].is_valid() else self_only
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
	return trial.get(id, {"next": 0}).next > 0 or (fly.has(id) and not fly[id].get("done")) or dlv.has(id) or (trishaw and trishaw.host == id) \
		or (has_node("/root/Interact") and get_node("/root/Interact").glide.active)  # shared activity-busy state (travel has its own story-only rule)

func _travel_allowed(id: int) -> bool:
	var account: Dictionary = econ.get(id, save if id == multiplayer.get_unique_id() else {})
	var quests: Dictionary = account.get("quests", {})
	for quest in quests:
		if CONTENT.is_chapter(str(quest)): return false
	# b75: only an active story chapter blocks a trip. The b44 rule is that fast travel is allowed during a mini-game
	# and cancels its local/server state (_cancel_travel_game). The old busy(id) check here also covered trial, fly-ball,
	# delivery, trishaw and glide, which contradicted that rule and failed check_b9_travel's mini-game assertions.
	return true

func _cancel_travel_game(id: int):
	_net("race_left",id,"delivery")
	_net("race_left",id,"time trial")
	trial.erase(id)
	fly.erase(id)
	dlv.erase(id)
	pending_dlv.erase(id)
	if trishaw and trishaw.host == id: trishaw.takes.rpc(0)

# The mill's surveyed center is inside the masonry. Keep that point
# for discovery and put the travel prompt on the public river walk.
const MILL_WALK := Vector3(-118.519,0.,-272.614)

func near_travel_point(pos: Vector3) -> bool:
	if lm.has("huguenot_mill") and _flat(pos,MILL_WALK)<TRAVEL_RADIUS: return true
	# Keep discovery at the mill centers. The travel prompts belong on
	# the approaches where safe_spawn lands a rider beside the masonry.
	if lm.has("brandon_mill") and _flat(pos, Vector3(-2753.76, 0, 136.80)) < TRAVEL_RADIUS: return true
	if lm.has("woodside_mill") and _flat(pos, Vector3(-2478.97, 0, -794.59)) < TRAVEL_RADIUS: return true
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
	if id == 0: id = multiplayer.get_unique_id()
	var p := players.get_node_or_null(str(id))
	if p == null or hub < 0 or hub >= hubs().size():
		return
	if not _travel_allowed(id):
		note.rpc_id(id, "Finish or leave the active mission before fast travel.")
	else:
		var hp: Vector3 = hubs()[hub][1]
		var sp: Vector2 = _travel_open_xz(Vector2(hp.x, hp.z))
		if sp.is_finite():
			_cancel_travel_game(id)
			teleport.rpc_id(id, Vector3(sp.x, hp.y, sp.y))
			note.rpc_id(id, "Welcome to %s" % hubs()[hub][0])
		else:
			note.rpc_id(id, "No open landing near this destination.")

# This dedicated store shortcut is available away from trail signs as well.
@rpc("any_peer", "call_local", "reliable")
func visit_reedy_rides():
	var id := multiplayer.get_remote_sender_id()
	if id == 0: id = multiplayer.get_unique_id()
	if players.get_node_or_null(str(id)) == null: return
	if not _travel_allowed(id):
		note.rpc_id(id, "Finish or leave the mini-game before visiting Reedy Rides.")
		return
	_cancel_travel_game(id)
	_arrive_reedy_rides.rpc_id(id)

@rpc("authority", "call_local", "reliable")
func _arrive_reedy_rides():
	if travel_pending or me() == null or lifestyle == null: return
	var destination: Dictionary = lifestyle.store_entry()
	if destination.is_empty(): return
	await teleport(Vector3(float(destination.x), 0, float(destination.z)))
	var p := me()
	if not is_instance_valid(p): return
	p.stop_trick()
	p.mode = "walk"
	p.hold_clip = ""
	p.parked = false
	lifestyle.shop()
	msg = "Welcome to Reedy Rides."

# Earned neighborhood activities share the streaming-safe travel path.
@rpc("any_peer", "call_local", "reliable")
func visit_world_activity(quest_id: String, activity_index: int):
	if not multiplayer.is_server() or world_missions == null: return
	var id := multiplayer.get_remote_sender_id()
	if id == 0: id = multiplayer.get_unique_id()
	if players.get_node_or_null(str(id)) == null or not econ.has(id): return
	if not world_missions.district_allowed(quest_id, econ[id]):
		note.rpc_id(id, "Complete this neighborhood project to unlock its activity area.")
		return
	if not world_missions.district_destination(quest_id, activity_index).is_finite(): return
	if not _travel_allowed(id):
		note.rpc_id(id, "Finish or leave the active mission before fast travel.")
		return
	_cancel_travel_game(id)
	_arrive_world_activity.rpc_id(id, quest_id, activity_index)

@rpc("authority", "call_local", "reliable")
func _arrive_world_activity(quest_id: String, activity_index: int):
	if travel_pending or me() == null or lifestyle == null or world_missions == null: return
	var destination: Vector3 = world_missions.district_destination(quest_id, activity_index)
	if not destination.is_finite(): return
	await teleport(destination)
	var p := me()
	if not is_instance_valid(p): return
	p.stop_trick(); p.mode = "walk"; p.hold_clip = ""; p.parked = false
	world_missions.open_district_activity(quest_id, activity_index)

# Release camera and passenger owners before taking the parked-state snapshot.
# This does not change quests or gate story-scripted teleports.
func _release_travel_activities(p: Node3D):
	# Release both sides of a local ride before teleport snapshots parked.
	# Otherwise a passenger arrives still parked, or gets pulled back to the
	# old carrier on the next physics tick. A traveling pilot leaves riders here.
	var carry = preload("res://player/carry.gd")
	if typeof(p.carried_by) == TYPE_OBJECT: carry.release(p)
	if p == me() and trishaw: trishaw.part()
	if is_instance_valid(p.carrying): carry.release(p.carrying)
	else: p.carrying = null
	var ix := get_node_or_null("/root/Interact")
	if ix and ix.swim: ix.swim.release(p)  # out of the river first, or she arrives still parked
	var ex = ix.get("explore") if ix else null
	if ex and ex.bind(): ex.photo.exit(true)
	if lifestyle:
		if not lifestyle.concert_return.is_empty() or lifestyle.concert_time >= 0: lifestyle.end_story_concert()
		lifestyle.actions.stop()
		if lifestyle.doorstep: lifestyle.doorstep.let_go(p)
		if lifestyle.reading: lifestyle.close_book()
		if is_instance_valid(lifestyle.panel): lifestyle.close_panel()
	if content:
		if content.sitting or not content.hammock.is_empty():
			if ex and ex.bind(): ex.sit.stand_up()
			else: content.stand_up(p)
		if content.riding: content.alight(p)
	var net := get_node_or_null("/root/Net")
	if net and typeof(net.riding_with) == TYPE_OBJECT: net.hop_off()
	var crowd := get_node_or_null("/root/Crowd")
	if crowd: crowd.dogs.let_go(p)
	if has_node("Fishing"): $Fishing.let_go(p)
	var porch = get_node("/root/Events").christmas.porch
	if is_instance_valid(porch): porch.let_go(p)
	var taxi = crowd.get("pedicab") if crowd else null
	if taxi and taxi.job.get("state", "") == "ride":
		taxi._finish_ride(taxi.job.cab, true, true)
	if lifestyle and lifestyle.inside: lifestyle.leave()
	if p.get("_passive"): p._passive.release()

@rpc("authority", "call_local", "reliable")
func teleport(pos: Vector3, exact := false):
	var p := me()
	if p == null or travel_pending: return
	if not FOCUS.contains(Vector2(pos.x, pos.z)):
		msg = "Greenville ends here. Choose a place inside the map boundary."
		return
	_release_travel_activities(p)
	travel_pending = true
	_travel_started_ms = Time.get_ticks_msec()
	_travel_serial += 1
	var ticket := _travel_serial
	var ix := get_node_or_null("/root/Interact")
	if ix:
		if ix.glide.active: ix.glide.land()
		if ix.get("explore") and ix.explore.get("minigames"):
			ix.explore.minigames.cancel(true)
	if world_missions and world_missions.arena and world_missions.arena.active(): world_missions.arena.cancel()
	target = null
	if not bakery.is_empty():
		bakery.clear()
		_refresh_bag()
	get_tree().call_group("fly_balls", "queue_free")
	var was_parked: bool = p.parked
	p.parked = true
	var w := get_node("World")
	await menus.travel_cover(true)
	if not _travel_current(ticket, p, w):
		_cancel_travel_transition(ticket, p, was_parked)
		return
	was_parked = _still_held(p, was_parked)
	var q := Vector2(pos.x, pos.z)
	w.terrain.stream(q)
	var previous: Vector3 = p.global_position
	p.global_position = pos if exact else ground(q) + Vector3.UP
	if p.cam: p.cam.global_position += p.global_position - previous
	p._cam_fresh = true
	p.speed = 0.0
	p.velocity = Vector3.ZERO
	_travel_pump_budget = w.pump_budget_ms
	w.pump_budget_ms = maxf(w.pump_budget_ms, 16.0)
	w.stream_focus = q
	w.stream([q])
	# Give nearby collision work a larger frame budget under the travel cover.
	# Only hold the cover for the immediate landing area. The normal stream pump
	# continues filling the outer scenery ring after control returns.
	# Bounded (b75): a starved tile pump must never strand the rider parked above the destination.
	var landing_start := Time.get_ticks_msec()
	while w.ring_progress(q, LANDING_RADIUS, false) < 1.0:
		if Time.get_ticks_msec() - landing_start >= TRAVEL_LANDING_TIMEOUT_MS:
			push_warning("TRAVEL landing ring timed out after %d ms (progress %.3f at %s); releasing the rider" % [Time.get_ticks_msec() - landing_start, w.ring_progress(q, LANDING_RADIUS, false), q])
			break
		await get_tree().process_frame
		if not _travel_current(ticket, p, w):
			_cancel_travel_transition(ticket, p, was_parked)
			return
		was_parked = _still_held(p, was_parked)
	# Fill the nearby canopy under the cover too, including neighboring tiles.
	# The collision-only landing ring can finish while the park is still bare.
	var nearby_start := Time.get_ticks_msec()
	while w.ring_progress(q, NEARBY_SCENERY_RADIUS, false) < 1.0 and Time.get_ticks_msec() - nearby_start < STARTUP_GROUND_TIMEOUT_MS:
		await get_tree().process_frame
		if not _travel_current(ticket, p, w):
			_cancel_travel_transition(ticket, p, was_parked)
			return
		was_parked = _still_held(p, was_parked)
	if w.ring_progress(q, NEARBY_SCENERY_RADIUS, false) < 1.0:
		push_warning("TRAVEL nearby scenery timed out after %d ms" % (Time.get_ticks_msec() - nearby_start))
	# Optional landmark visuals must not hold a trip forever on a failed load.
	var scenery_start := Time.get_ticks_msec()
	while w.ring_progress(q, LANDING_RADIUS, true) < 1.0 and Time.get_ticks_msec() - scenery_start < 1500:
		await get_tree().process_frame
		if not _travel_current(ticket, p, w):
			_cancel_travel_transition(ticket, p, was_parked)
			return
		was_parked = _still_held(p, was_parked)
	w.update_colliders([p.global_position])
	await get_tree().physics_frame
	if not _travel_current(ticket, p, w):
		_cancel_travel_transition(ticket, p, was_parked)
		return
	was_parked = _still_held(p, was_parked)
	await menus.travel_cover(false)
	if not _travel_current(ticket, p, w):
		_cancel_travel_transition(ticket, p, was_parked)
		return
	was_parked = _still_held(p, was_parked)
	p.parked = was_parked or (cutscenes != null and cutscenes.active())      # a scene that began on the way keeps her
	_restore_travel_budget()
	travel_pending = false

# Whoever held her when the trip began (the print table, the valet's evening) may let go of her on the way. She stays held
# until she is there, since the ground is not ready before that, and can walk when she arrives.
func _still_held(p: Node3D, was_parked: bool) -> bool:
	var held: bool = was_parked and p.parked
	p.parked = true
	return held

func _restore_travel_budget():
	var world := get_node_or_null("World")
	if world and _travel_pump_budget >= 0.0: world.pump_budget_ms = _travel_pump_budget
	_travel_pump_budget = -1.0

func _travel_current(ticket: int, p, world) -> bool:
	return ticket == _travel_serial and travel_pending and is_instance_valid(p) and p == me() \
		and is_instance_valid(world) and world == get_node_or_null("World")

func _cancel_travel_transition(ticket := -1, p = null, was_parked := false):
	if ticket != -1 and ticket != _travel_serial: return
	_travel_serial += 1
	_restore_travel_budget()
	travel_pending = false
	if is_instance_valid(p): p.parked = was_parked and p.parked
	if is_instance_valid(menus) and is_instance_valid(menus._travel_cover): menus._travel_cover.hide()

# Free-play travel ends the current mini-game before moving.
@rpc("any_peer", "call_local", "reliable")
func map_travel(xz: Vector2):
	var id := multiplayer.get_remote_sender_id()
	if id == 0: id = multiplayer.get_unique_id()
	if players.get_node_or_null(str(id)) == null:
		return
	if not FOCUS.contains(xz):
		note.rpc_id(id, "Greenville ends here. Choose a place inside the map boundary.")
	elif not _travel_allowed(id):
		note.rpc_id(id, "Finish or leave the active mission before fast travel.")
	elif get_node("World").elevators.any(func(e): return Vector2(e[1].x, e[1].z).distance_to(xz) < 0.5):  # the Honor Tower top pin
		_cancel_travel_game(id)
		teleport.rpc_id(id, get_node("World").elevators.filter(func(e): return Vector2(e[1].x, e[1].z).distance_to(xz) < 0.5)[0][1] + Vector3.UP * 0.2, true)
		note.rpc_id(id, "Honor Tower, observation deck")
	else:  # world-content round: a business or any point inside a building lands outside its street door (never trapped)
		var at: Vector2 = _travel_open_xz(xz, true)
		if at.is_finite():
			_cancel_travel_game(id)
			teleport.rpc_id(id, Vector3(at.x, 0, at.y))
		else:
			note.rpc_id(id, "No open landing near this map pin.")

func _travel_menu():
	if not _travel_allowed(multiplayer.get_unique_id()):
		travel.hide()
		return
	travel.visible = not travel.visible
	if travel.visible and travel.get_child_count():
		travel.get_child(0).grab_focus()

# --- debug free-fly camera (F1, debug builds) ----------------------------------------------

# The bell (player.gd on the `bell` action): Audio rings it and tells the street. Also from the context-sensitive Use (gamepad
# X shares Use and the bell: nothing usable -> bell) and the touch bell button (ui/touch_controls.gd).
func ring_bell_action():
	var p := me()
	var au := get_node_or_null("/root/Audio")
	if p == null or au == null or not au.has_method("ring_bell") or not au.ring_bell(p):
		return
	if p.rumble: p.rumble.give("bell")

const HOTKEYS = preload("res://ui/hotkeys.gd")

# Typing in any text field (map address search...) must not fire gameplay hotkeys: see ui/hotkeys.gd.
func _input(e):
	if e.is_pressed():  # who opens Party Mode is its first guest
		if e is InputEventJoypadButton: _pressed_with = e.device
		elif e is InputEventKey: _pressed_with = -1
		elif e is InputEventMouseButton or e is InputEventScreenTouch: _pressed_with = NOBODY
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

# A passing rider in solo Free Play can keep riding toward Falls Park.
# The host-authoritative multiplayer start and story rules stay unchanged.
func _optional_trial() -> bool:
	return not (coop and coop.active()) and bool(save.get("free_play",false)) and multiplayer.multiplayer_peer is OfflineMultiplayerPeer

func _can_start_trial(rider: Node3D) -> bool:
	if not _optional_trial() or not rider.mode in PLAYER.ROLLING.CYCLES or absf(rider.speed)>2.8: return false
	if rider.global_position.distance_squared_to(checkpoints[0])>CP_RADIUS*CP_RADIUS: return false
	return not busy(multiplayer.get_unique_id()) and content and content.is_free_exploration()

func _can_end_trial(rider: Node3D) -> bool:
	if trial.is_empty() or not _optional_trial() or absf(rider.speed)>.45: return false
	return int(trial.get(multiplayer.get_unique_id(),{}).get("next",0))>0

func _trial_start(id: int, now: float):
	trial[id] = {"next":1,"t0":now}
	_notify(id, "Follow the gold arrows to The Commons" if _optional_trial() else "Time trial started! Checkpoint 1/3")
	_net("race_started", id, "time trial")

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
		if travel_pending and p == me(): continue
		var id := p.name.to_int()
		if econ.has(id):
			FLY_BALL.tick(self, id, p, now)
			_dlv_tick(id, p, now)
		var stash_by: Node = p  # b52 COLLECT: a local co-op rider finds the stash for player 1's save too
		if p == me() and coop:
			for r in coop.riders():
				if r.global_position.distance_to(lm.springer_street_tunnel) < 2.5: stash_by = r
		if econ.has(id) and "springer_tunnel" not in econ[id].found and stash_by.global_position.distance_to(lm.springer_street_tunnel) < 2.5:
			econ[id].found.append("springer_tunnel")
			econ[id].bucks += TUNNEL_BUCKS
			set_save.rpc_id(id, econ[id], "Secret Springer St tunnel stash! +%d Rabbit Bucks" % TUNNEL_BUCKS)
			if stash_by != p: preload("res://explore/party_pickup.gd").announce(self, stash_by, "the Springer St tunnel stash")  # b52 COLLECT
		var t: Dictionary = trial.get(id, {"next": 0, "t0": 0.0})
		if p.global_position.distance_to(checkpoints[t.next]) > CP_RADIUS:
			if t.next > 0 and not _optional_trial() and preload("res://interact/unity_trial.gd").left_behind(self, t.next, p.global_position):
				_net("race_left", id, "time trial")
				trial.erase(id)
			continue
		if t.next == 0:
			if not _optional_trial() and not (content and content.in_a_task()): _trial_start(id,now)
			continue
		elif t.next < 2:
			_notify(id, "The Commons  ·  %.1f s" % (now-t.t0) if _optional_trial() else "Checkpoint %d/3  %.1fs" % [t.next + 1, now - t.t0])
		t.next += 1
		if t.next == 3 and econ.has(id):
			var secs: float = now - t.t0
			var award := clampi(int(400 - secs * 2), 50, 400)
			econ[id].bucks += award
			var score := preload("res://interact/unity_trial.gd").result(econ[id],secs,award)
			var card: bool = _optional_trial() and is_instance_valid(park_trial) and park_trial.finish(score)
			set_save.rpc_id(id, econ[id], "" if card else score)
			_net("race_finished", id, "time trial")
			t.next = 0
		trial[id] = t

func _keep_in_focus(dt: float):
	var p := me()
	if p == null or freecam or (lifestyle and lifestyle.inside):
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
	if not _connection_world_pending: _setup_exploration_map()
	if not _connection_world_pending: trishaw.arrive()
	arrow = Polygon2D.new()
	arrow.polygon = PackedVector2Array([Vector2(0, -28), Vector2(18, 18), Vector2(0, 8), Vector2(-18, 18)])
	arrow.color = Color("#DFA63D")
	arrow.position = Vector2(640, 70)
	ui.add_child(arrow)
	hud.visible = false  # ui/hud.gd draws the HUD (and the touch controls on phones)
	add_child(HUD.new(self))

func _setup_exploration_map():
	if is_instance_valid(map): return
	map = MAP.new()
	map.visible = false
	var hm = get_node("World").terrain.meta
	map.setup(wj, Rect2(hm.top_left_x_m, hm.top_left_z_m, hm.cols * hm.px_m, hm.rows * hm.px_m),
		JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json")).reduce(func(d, l): d[l.id] = l; return d, {}),
		get_node("World").elevators.map(func(e): return ["Honor Tower (top)", Vector2(e[1].x, e[1].z)]) +
		([["Fluor Field (Main St gate)", Vector2(anchor("fluor_field", "main_st_gate", Vector3.ZERO).x, anchor("fluor_field", "main_st_gate", Vector3.ZERO).z)]] if get_node("World").anchors.get("fluor_field", {}).has("main_st_gate") else []),
		content.places if content else JSON.parse_string(FileAccess.get_file_as_string("res://data/places.json")), func(n): return content != null and ("park:" + n) in save.get("found", []))
	map.travel.connect(func(xz): map_travel.rpc_id(1, xz); map.visible = false)
	map.visibility_changed.connect(_map_shown)  # b36 STAGE: any path that opens the map (pause menu, minimap tap) honours map_blockers
	add_child(map)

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
		if world.has_method("set_detail_bubble_extra"):  # b48: a split-screen co-op rider far from player 1 gets its own
			var extra := []
			if coop and coop.split_active():
				for r in coop.riders():
					var x := Vector2(r.global_position.x, r.global_position.z)
					if x.distance_to(center) > 60.0: extra.append(x)
			world.set_detail_bubble_extra(extra)

# b36 STAGE: LB is also "map". A screen that uses the shoulders itself (the concert's encore, ...) joins group
# "shoulder_capture" with is_capturing_shoulder_input(); a story stage (concert / parade) never opens the map either.
func _shoulder_captured() -> bool:
	if lifestyle and not lifestyle.concert_return.is_empty(): return true
	for n in get_tree().get_nodes_in_group("shoulder_capture"):
		if n.has_method("is_capturing_shoulder_input") and n.is_capturing_shoulder_input(): return true
	return false

# b36 STAGE: group "map_blockers", map_blocked() -> String: "" = allowed, else the toast (Steve's mission: no map at all).
func map_block_reason() -> String:
	for n in get_tree().get_nodes_in_group("map_blockers"):
		if n.has_method("map_blocked"):
			var why: String = n.map_blocked()
			if why != "": return why
	return ""

func _map_shown() -> void:
	if map == null or not map.visible: return
	var why := map_block_reason()
	if why == "": return
	map.visible = false
	msg = why

func _process(_dt: float):
	var _pt := Time.get_ticks_usec()
	_process_body(_dt)
	PerfTelemetry.add(&"main", Time.get_ticks_usec() - _pt)
	_clear_left_blocks()

# City blocks she has left are taken apart a few pieces at a time. The city's own share for it (world_builder.gd: half a
# millisecond in every sixth picture) clears 300 pieces a second, and one trip across town leaves 20,000. After an evening
# of trips they filled the memory. So while any wait, every picture takes a little more of them, the quiet ones most.
const CLEAR_MS := 0.6
func _clear_left_blocks():
	var city := get_node_or_null("World")
	var waiting = city.get("_zombies") if city else null
	if waiting: city._free_step(CLEAR_MS * QUIET.share())

# What Use would do here is a question to two dozen places. Ten times a second is plenty, and in every picture right
# after she pressed it, when she changed what she rides, or when she suddenly stands somewhere else.
var _prompt_t := 0.0
var _prompt_hot := 0
var _prompt_at := Vector3.INF
var _prompt_who: Node = null
var _prompt_mode := ""
var _prompt_photo := false
var _prompt_extra := ""
var _taxi_prompt := ""
func _prompt_due(dt: float, p: Node, photo: bool) -> bool:
	_prompt_t -= dt
	if Input.is_action_just_pressed(&"use"): _prompt_hot = 6
	if _prompt_hot <= 0 and p == _prompt_who and photo == _prompt_photo and (p == null or (p.mode == _prompt_mode
			and p.global_position.distance_squared_to(_prompt_at) < 9.0)) and not QUIET.due(_prompt_t): return false
	_prompt_hot = maxi(0, _prompt_hot - 1)
	_prompt_t = 0.1
	_prompt_who = p
	_prompt_photo = photo
	if p:
		_prompt_mode = p.mode
		_prompt_at = p.global_position
	return true

func _process_body(_dt: float):
	if menus and menus.title_ui and not world_ready: _keep_title_preloads()
	if env and env.quality != _physics_tier:
		_apply_physics_tier(env.quality)
	_station_lena()
	_update_detail_budget(_dt)
	if travel_pending and _travel_started_ms > 0 and Time.get_ticks_msec() - _travel_started_ms >= TRAVEL_HARD_TIMEOUT_MS:
		# b75: last-resort watchdog. If any travel await never resumes, the rider is parked with gravity and input off
		# (they read as "floating in the air, controls do not work"). Hand control back and invalidate the trip.
		push_warning("TRAVEL watchdog: releasing the rider after %d ms" % (Time.get_ticks_msec() - _travel_started_ms))
		msg = "Fast travel took too long; you stayed put."
		_cancel_travel_transition(-1, me(), false)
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
	if _save_t > 30.0 and p and not begin_pending:
		_save_t = 0.0
		save_time()
	if begin_pending:
		hud.get_parent().visible = false
		hud_prompt = ""
		return
	if cutscenes and cutscenes.active():  # b34: a scene owns the screen and input (hold Esc / B skips it)
		hud.get_parent().visible = false
		hud_prompt = ""
		return
	if Input.is_action_just_pressed("pause") and _pause_escape_frame != Engine.get_process_frames():
		menus.toggle_pause()
	var ix := get_node_or_null("/root/Interact")
	var photo: bool = ix != null and ix.get("explore") != null and ix.explore.photo != null and ix.explore.photo.active
	hud.get_parent().visible = p != null and menus.title_ui == null and not photo
	if p and not photo and Input.is_action_just_pressed("toggle_view") and not ControllerUI.blocks_gameplay() and not p.parked and not p.indoors and p.mode != "plane":
		var feel = preload("res://player/feel_prefs.gd")
		feel.set_first_person(not feel.first_person())
		msg = "First-person view" if feel.first_person() else "Third-person view"
	if map and Input.is_action_just_pressed("map") and not photo and (map.visible or not ControllerUI.blocks_gameplay()) and not (map.visible and map.manages_pad_focus()) and not _shoulder_captured() and int(map.get_meta("closed_frame", -9)) < Engine.get_process_frames() - 1:  # controller map: LB zooms, B closes; b36: not the press that just closed it
		map.visible = not map.visible
	var wm: Node = get("world_missions")
	var hands_full: bool = p != null and p.parked and wm != null and wm.at_work()   # at the print table or the bells: the D-pad is theirs
	if p and not photo and not hands_full and Input.is_action_just_pressed("read_book") and not ControllerUI.blocks_gameplay() and lifestyle and not (content and is_instance_valid(content.room_to_grow) and content.room_to_grow.owns_dpad()):
		lifestyle.open_actions()
	var ask := _prompt_due(_dt, p, photo)
	var street_crowd:=get_node_or_null("/root/Crowd")
	var taxi:Node=street_crowd.get("pedicab") if street_crowd else null
	if ask: _taxi_prompt = taxi.prompt(p) if p and taxi and not photo else ""
	var taxi_prompt := _taxi_prompt
	if p and photo:
		pass  # photo mode owns F (and M) while it is up
	elif p and coop and coop.hands and coop.hands.has_her(p):
		pass  # the seat of a friend's trishaw (coop/hands.gd)
	elif p and not hands_full and Input.is_action_just_pressed("hammock") and not ControllerUI.blocks_gameplay() and lifestyle:
		lifestyle.open_actions()
	elif p and lifestyle and lifestyle.actions.active != "" and Input.is_action_just_pressed("use"):
		lifestyle.actions.stop()
	elif p and has_node("Fishing") and $Fishing.busy(p):
		pass  # both hands are on the rod, and so is every button (interact/fishing/)
	elif p and street_crowd and street_crowd.dogs.busy(p):
		pass  # both hands are on the dog (crowd/dogs.gd)
	elif taxi_prompt!="" and Input.is_action_just_pressed("use") and not ControllerUI.blocks_gameplay() and taxi.use(p):
		taxi_prompt=taxi.prompt(p)
	elif p and Input.is_action_just_pressed("use") and not ControllerUI.blocks_gameplay() and world_missions and world_missions.arena_use(p):
		pass  # a build round owns Use: place / pick up (content/mission_arena.gd)
	elif p and Input.is_action_just_pressed("use") and not ControllerUI.blocks_gameplay() and content and content.first_hour.use(p):
		pass  # the first evening: a doorbell, a letter, the rocking chair (content/first_hour.gd)
	elif p and Input.is_action_just_pressed("use") and not ControllerUI.blocks_gameplay() and get_node("/root/Events").christmas.use(p):
		pass  # a present on her porch, Santa's float (events/christmas/christmas.gd)
	elif p and Input.is_action_just_pressed("use") and not ControllerUI.blocks_gameplay() and has_node("Home") and $Home.use(p):
		pass  # b36 HOME: the cottage door, the Cottage Catalog, Decorate (home/home.gd)
	elif p and Input.is_action_just_pressed("use") and not ControllerUI.blocks_gameplay() and has_node("District") and $District.use(p):
		pass  # b36 DISTRICT: the "Future home" sign opens Build the District (district/district.gd)
	elif p and Input.is_action_just_pressed("use") and not ControllerUI.blocks_gameplay() and lifestyle and lifestyle.use(p):
		pass
	elif p and Input.is_action_just_pressed("use") and not ControllerUI.blocks_gameplay() and community and community.use(p):
		pass
	elif p and Input.is_action_just_pressed("use") and not ControllerUI.blocks_gameplay() and _plane_use(p):
		pass
	elif p and map and Input.is_action_just_pressed("use") and not ControllerUI.blocks_gameplay() and not wayside.board(self, p).is_empty() and (content == null or content.nearby_speaker(p) == ""):
		map.open_at(wayside.board(self, p)[1])  # trailhead kiosk: the trail map, centred here (people first, as the pill says)
	elif p and Input.is_action_just_pressed("use") and not ControllerUI.blocks_gameplay() and has_node("/root/Crowd") and get_node("/root/Crowd").use(p):
		pass  # trolley / Bike Taxi (crowd/)
	elif p and Input.is_action_just_pressed("use") and not ControllerUI.blocks_gameplay() and content and content.use(p):
		pass
	elif p and Input.is_action_just_pressed("use") and not ControllerUI.blocks_gameplay() and has_node("FreePlayToys") and $FreePlayToys.use(p):
		pass  # borrow a playground toy, or give it back
	elif p and Input.is_action_just_pressed("use") and not ControllerUI.blocks_gameplay():
		if _can_start_trial(p):
			_trial_start(multiplayer.get_unique_id(),clock)
		elif _can_end_trial(p):
			trial.erase(multiplayer.get_unique_id())
			msg = "Time trial ended"
		elif near_statue(p.global_position) != "":
			use_action.rpc_id(1)
		elif trishaw.use(p):
			pass
		elif wayside.travel(self, p):
			_travel_menu()
		elif has_node("/root/Events/Lore") and get_node("/root/Events/Lore").read_nearby():
			pass
		elif has_node("Fishing") and $Fishing.use(p):
			pass  # she casts a line, or borrows a rod for it
		elif has_node("ExploreSecrets") and $ExploreSecrets.prompt != "":
			pass  # it has its own line up and answers to it (explore/secrets.gd)
		elif p.mode in ["bike", "ebike", "skates", "trishaw"]:  # nothing to use on wheels: gamepad X / F rings the bell
			ring_bell_action()
		elif content:
			content.tree_use(p)
	if not ask:
		extra = _prompt_extra
	elif taxi_prompt!="":
		extra="\n"+taxi_prompt
	elif p:
		var near_st := near_statue(p.global_position)
		if _can_start_trial(p):
			extra = "\nF: Start the Unity Park time trial"
		elif _can_end_trial(p):
			extra = "\nF: End time trial"
		elif near_st != "" and not p.parked and "photo:" + near_st not in save.get("found", []):
			extra = "\nPhoto op! Press F / X / Use"
		elif trishaw.offers(p):
			extra = "\n" + trishaw.OFFER
		else:
			var kiosk: Array = wayside.board(self, p)
			if not kiosk.is_empty():
				extra = "\n%s trailhead: F for the trail map" % kiosk[2]
			elif wayside.travel(self, p):
				extra = "\nF: fast travel"
			elif p.mode != "plane":
				for pl in planes:
					if pl.visible and _flat(pl.global_position, p.global_position) < PLANE_RADIUS:
						extra = "\nF: fly the plane"
						break
		if not photo:
			if content:
				var pr: String = content.npc_prompt(p)
				if pr != "": extra = "\n" + pr
			if street_crowd:
				var pr: String = street_crowd.dogs.prompt(p)
				if pr != "": extra = "\n" + pr
				elif street_crowd.dogs.busy(p): extra = ""  # nothing else to press while she strokes one
			if community:
				var pr: String = community.prompt(p)
				if pr != "": extra = "\n" + pr
			if lifestyle:
				var pr: String = lifestyle.prompt(p)
				if pr != "": extra = "\n" + pr
			var home_n := get_node_or_null("Home")
			if home_n:
				var pr: String = home_n.prompt(p)
				if pr != "": extra = "\n" + pr  # b36 HOME (inside the cottage it replaces lifestyle's "room actions" line)
			var gift_line: String = get_node("/root/Events").christmas.prompt(p)
			if gift_line != "": extra = "\n" + gift_line
			var dist_n := get_node_or_null("District")
			if dist_n:
				var pr: String = dist_n.prompt(p)
				if pr != "": extra = "\n" + pr  # b36 DISTRICT
			if content:
				var pr: String = content.first_hour.prompt(p)
				if pr != "": extra = "\n" + pr
			if world_missions:
				var pr: String = world_missions.arena_prompt()
				if pr != "": extra = "\n" + pr
	_prompt_extra = extra
	if p and p.mode == "plane":
		extra += "\n%d mph, %s up%s" % [p.speed * 2.236936, preload("res://ui/units.gd").feet(p.global_position.y - ground(Vector2(p.global_position.x, p.global_position.z)).y), "" if p.gear_down else ", wheels in"]
	bars.stamina.visible = p != null and p.mode in PLAYER.SPRINT_MODES
	bars.fuel.visible = p != null and p.mode == "jetpack" and not p.free_play
	if p:
		bars.stamina.value = p.stamina
		bars.fuel.value = p.fuel
	arrow.visible = p != null and target != null and bakery.is_empty()
	if arrow.visible:
		var local: Vector3 = p.global_transform.basis.inverse() * (target - p.global_position)
		arrow.rotation = atan2(local.x, -local.z)
		extra += "\nDelivery: %s, %d s left" % [preload("res://ui/units.gd").distance(_flat(p.global_position, target)), maxf(0, target_end - _now())]
	if is_instance_valid(park_trial) and not park_trial.line.is_empty() and not photo:
		extra += "\n" + park_trial.line
	if p and coop and coop.hands: extra = coop.hands.her_line(p, extra)
	hud_prompt = extra
	hud.text = "Rabbit Bucks: %d   Mode: %s\n%s%s" % [save.bucks, p.mode if p else "-", msg, extra]
	var coin := get_node_or_null("World/springer_street_tunnel/pickup")
	if coin:
		coin.visible = not preload("res://explore/party_pickup.gd").suspended(self) and "springer_tunnel" not in save.get("found", [])
		coin.rotation.y += _dt * 3
