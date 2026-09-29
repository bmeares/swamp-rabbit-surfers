extends Node3D
## Small, self contained Falls Park proving scene. No world builder or autoloads.

var world: Node3D
var rider: CharacterBody3D
var camera: Camera3D
var menu_layer: CanvasLayer
var hud_layer: CanvasLayer
var pause_layer: CanvasLayer
var paused := false
var playing := false
var world_ready := false
var _starting := false
var trial_started := false
var trial_time := 0.0
var trial_checkpoint := 0
var best_time := 0.0
var trial_label: Label
var trial_button: Button
var trial_rings: Array[MeshInstance3D] = []
const CHUNK_SIZE := 128.0
const CHUNK_DRAW_RADIUS := 2
const CHUNK_PRELOAD_RADIUS := 3
var _chunks: Dictionary = {}
var _chunk_colliders: Dictionary = {}
var _loaded_chunk_ids: Array[Vector2i] = []
var _stream_chunk := Vector2i(0, 0)
var _stream_direction := Vector2.ZERO
var _chunk_scenes: Dictionary = {}
var _chunk_preload_done := false
var _chunk_activation_queue: Array[Vector2i] = []
const PLAYER = preload("res://player/player.gd")
const TOUCH = preload("res://ui/touch_controls.gd")
const COMPACT_MENU = preload("res://ui/compact_menu.gd")
const RIDER_ASSET = preload("res://assets/v2/rider/rider_casual.glb")
const BIKE_ASSET = preload("res://assets/v2/vehicles/bike.glb")
const JETPACK_ASSET = preload("res://assets/v2/vehicles/jetpack.glb")
const TITLE_IMAGE = preload("res://ui/loading/unity_reedy_spring.png")

const TRIAL_POINTS := [Vector3(-52, 1.0, -32), Vector3(0, 1.0, 48), Vector3(55, 1.0, -28), Vector3(-34, 1.0, -65)]
const SAVE_PATH := "user://compact_save.json"

func _ready() -> void:
	_build_menu()
	_preload_chunk_resources()
	if "--compact-smoke" in OS.get_cmdline_user_args():
		_smoke_start()

func _preload_chunk_resources() -> void:
	# The city kit is tiny. Read one baked PackedScene per frame behind the responsive title,
	# then stream only instantiated detail around the rider.
	for x in range(-2, 3):
		for z in range(-3, 3):
			var id := Vector2i(x, z)
			var packed := load(_chunk_scene_path(id)) as PackedScene
			if packed: _chunk_scenes[id] = packed
			await get_tree().process_frame
	_chunk_preload_done = true

func _smoke_start() -> void:
	await get_tree().process_frame
	await _start_game()
	await get_tree().process_frame
	print("COMPACT_PLAY_START_OK")
	get_tree().quit()

func _build_menu() -> void:
	menu_layer = COMPACT_MENU.new()
	add_child(menu_layer)
	menu_layer.play_requested.connect(_start_game)
	menu_layer.quality_changed.connect(_apply_compact_quality)
	menu_layer.show_title()

func _apply_compact_quality(level: String) -> void:
	if world == null: return
	var backdrop := world.get_node_or_null("PersistentBackdrop")
	if backdrop == null: return
	for node in backdrop.get_children():
		if node is DirectionalLight3D:
			node.shadow_enabled = level == "High"

func _start_game() -> void:
	if playing or _starting: return
	_starting = true
	playing = true
	world_ready = false
	while not _chunk_preload_done: await get_tree().process_frame
	_build_world()
	_build_rider()
	rider.visible = false
	rider.set_physics_process(false)
	_update_chunks(rider.global_position)
	# Keep the title responsive while the first prebuilt ring arrives on worker threads.
	var center := _chunk_id(rider.global_position)
	var wait_frames := 0
	while true:
		var ready_count := 0
		var needed := 0
		for x in range(center.x - 1, center.x + 2):
			for z in range(center.y - 1, center.y + 2):
				var id := Vector2i(x, z)
				if id.x < -2 or id.x > 2 or id.y < -3 or id.y > 2: continue
				needed += 1
				if _chunks.has(id): ready_count += 1
		if ready_count >= needed: break
		if wait_frames >= 360:
			push_error("Initial compact chunk ring timed out (%d/%d loaded)" % [ready_count, needed])
			_starting = false
			_return_to_title()
			return
		wait_frames += 1
		await get_tree().process_frame
	menu_layer.visible = false
	rider.visible = true
	rider.set_physics_process(true)
	_build_hud()
	_build_pause()
	_load_best()
	world_ready = true
	_starting = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _build_world() -> void:
	_chunks.clear()
	_chunk_colliders.clear()
	_loaded_chunk_ids.clear()
	_chunk_activation_queue.clear()
	world = Node3D.new()
	world.name = "GreenvilleChunkedWorld"
	add_child(world)
	var backdrop := (load("res://world/compact_chunks/backdrop.tscn") as PackedScene).instantiate()
	backdrop.name = "PersistentBackdrop"
	world.add_child(backdrop)
	var settings: Variant = JSON.parse_string(FileAccess.get_file_as_string("user://settings.json")) if FileAccess.file_exists("user://settings.json") else {}
	_apply_compact_quality(String(settings.get("quality", "High")) if settings is Dictionary else "High")

func _chunk_scene_path(id: Vector2i) -> String:
	return "res://world/compact_chunks/chunk_%d_%d.tscn" % [id.x, id.y]

func _request_chunk(_id: Vector2i) -> void:
	pass

func _poll_chunk_loads() -> void:
	pass

func _update_chunks(player_position: Vector3) -> void:
	_poll_chunk_loads()
	var next := _chunk_id(player_position)
	var velocity: Vector3 = rider.velocity
	var delta := Vector2(velocity.x, velocity.z)
	if delta.length_squared() > 0.01: _stream_direction = delta.normalized()
	_stream_chunk = next
	var ahead_center := next
	if _stream_direction.length_squared() > 0.01:
		ahead_center += Vector2i(roundi(_stream_direction.x), roundi(_stream_direction.y))
	var desired: Array[Vector2i] = []
	var collision_ready: Array[Vector2i] = []
	for x in range(-2, 3):
		for z in range(-3, 3):
			var id := Vector2i(x, z)
			var player_distance := id.distance_to(next)
			var ahead_distance := id.distance_to(ahead_center)
			if player_distance <= CHUNK_DRAW_RADIUS: desired.append(id)
			if player_distance <= CHUNK_PRELOAD_RADIUS or ahead_distance <= CHUNK_PRELOAD_RADIUS:
				collision_ready.append(id)
	for id in _chunks.keys():
		_chunks[id].visible = id in desired
		if id not in collision_ready:
			_chunks[id].queue_free()
			_chunks.erase(id)
			_chunk_colliders.erase(id)
	for id in collision_ready:
		if not _chunks.has(id) and not _chunk_scenes.has(id): _request_chunk(id)
		if id not in _chunks and _chunk_scenes.has(id) and id not in _chunk_activation_queue:
			_chunk_activation_queue.append(id)
	# Bound node activation to two small prebuilt scenes per frame.
	for _i in mini(2, _chunk_activation_queue.size()):
		var id: Vector2i = _chunk_activation_queue.pop_front()
		if id not in collision_ready or not _chunk_scenes.has(id): continue
		var chunk := (_chunk_scenes[id] as PackedScene).instantiate() as Node3D
		chunk.name = "Chunk_%d_%d" % [id.x, id.y]
		chunk.set_meta("chunk_id", id)
		world.add_child(chunk)
		chunk.visible = id in desired
		_chunks[id] = chunk
	_loaded_chunk_ids.clear()
	for active_id in _chunks.keys(): _loaded_chunk_ids.append(active_id)

func _chunk_id(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / CHUNK_SIZE), floori(at.z / CHUNK_SIZE))

func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.9
	return m

func _build_rider() -> void:
	rider = PLAYER.new()
	rider.name = str(multiplayer.get_unique_id())
	rider.allowed = ["walk", "bike", "ebike", "jetpack"]
	rider.position = Vector3(-34, 1.2, -65)
	world.add_child(rider)

func _build_hud() -> void:
	hud_layer = CanvasLayer.new()
	hud_layer.name = "PlayHUD"
	add_child(hud_layer)
	var info := Label.new()
	info.name = "ModeLabel"
	info.text = "WALK  •  TAB changes movement"
	info.add_theme_font_size_override("font_size", 18)
	info.position = Vector2(20, 18)
	hud_layer.add_child(info)
	var district := Label.new()
	district.name = "DistrictLabel"
	district.position = Vector2(20, 44)
	district.add_theme_font_size_override("font_size", 14)
	district.add_theme_color_override("font_color", Color("#d4dfc7"))
	hud_layer.add_child(district)
	trial_label = Label.new()
	trial_label.position = Vector2(20, 66)
	trial_label.add_theme_font_size_override("font_size", 16)
	trial_label.text = "Optional loop: start at any time"
	hud_layer.add_child(trial_label)
	trial_button = Button.new()
	trial_button.text = "START TIME TRIAL"
	trial_button.position = Vector2(20, 98)
	trial_button.size = Vector2(190, 42)
	trial_button.pressed.connect(_start_trial)
	hud_layer.add_child(trial_button)
	if TOUCH.wanted():
		var touch_ui: Control = TOUCH.new()
		hud_layer.add_child(touch_ui)
	for p in TRIAL_POINTS:
		var ring := MeshInstance3D.new()
		var mesh := TorusMesh.new()
		mesh.inner_radius = 2.0
		mesh.outer_radius = 2.35
		mesh.rings = 8
		mesh.ring_segments = 16
		ring.mesh = mesh
		ring.position = p
		ring.material_override = _mat(Color("#f0cb63"))
		ring.visible = false
		world.add_child(ring)
		trial_rings.append(ring)

func _build_pause() -> void:
	pause_layer = null

func _physics_process(dt: float) -> void:
	if not playing or rider == null: return
	_update_chunks(rider.global_position)
	if not world_ready: return
	var player_mode := String(rider.mode).to_upper()
	get_node("PlayHUD/ModeLabel").text = "%s  •  TAB changes movement" % player_mode
	get_node("PlayHUD/DistrictLabel").text = _district_at(rider.global_position)
	if trial_started:
		trial_time += dt
		trial_label.text = "TRIAL  %0.1fs  •  checkpoint %d/%d" % [trial_time, trial_checkpoint + 1, TRIAL_POINTS.size()]
		if rider.global_position.distance_to(TRIAL_POINTS[trial_checkpoint]) < 5.0:
			trial_checkpoint += 1
			if trial_checkpoint >= TRIAL_POINTS.size(): _finish_trial()

func _district_at(position: Vector3) -> String:
	if position.x < -176.0: return "SWAMP RABBIT TRAIL"
	if position.x > 144.0 and position.z < -176.0: return "RIVERSIDE PARK"
	if position.z < -128.0: return "DOWNTOWN GREENVILLE"
	if position.x > 112.0: return "GREENVILLE NEIGHBORHOOD"
	if absf(position.x) < 112.0 and absf(position.z) < 112.0: return "FALLS PARK"
	return "GREENVILLE TRAIL LOOP"

func _process(_dt: float) -> void:
	if not playing or paused: return
	if Input.is_action_just_pressed("pause"):
		_toggle_pause()

func _toggle_pause() -> void:
	if not playing: return
	paused = not paused
	get_tree().paused = paused
	if paused:
		menu_layer.visible = true
		menu_layer.show_pause(Callable(self, "_toggle_pause"), Callable(self, "_return_to_title"), Callable(self, "_restart"))
	else:
		menu_layer.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if paused else Input.MOUSE_MODE_CAPTURED

func _restart() -> void:
	get_tree().paused = false
	paused = false
	if menu_layer: menu_layer.visible = false
	rider.global_position = Vector3(-34, 1.2, -65)
	rider.velocity = Vector3.ZERO
	rider.speed = 0.0
	rider.mode = "walk"
	_cancel_trial()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _return_to_title() -> void:
	get_tree().paused = false
	paused = false
	playing = false
	_starting = false
	world_ready = false
	if world: world.queue_free()
	if hud_layer: hud_layer.queue_free()
	if menu_layer: menu_layer.queue_free()
	world = null
	rider = null
	_build_menu()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _start_trial() -> void:
	trial_started = true
	trial_time = 0.0
	trial_checkpoint = 0
	trial_button.visible = false
	for ring in trial_rings: ring.visible = true
	trial_label.text = "Ride through each gold ring and return to the start."

func _finish_trial() -> void:
	trial_started = false
	for ring in trial_rings: ring.visible = false
	if best_time <= 0.0 or trial_time < best_time:
		best_time = trial_time
		FileAccess.open(SAVE_PATH, FileAccess.WRITE).store_string(JSON.stringify({"best": best_time}))
	trial_label.text = "LOOP COMPLETE  %0.1fs  •  best %0.1fs" % [trial_time, best_time]
	trial_button.text = "RETRY TIME TRIAL"
	trial_button.visible = true

func _cancel_trial() -> void:
	trial_started = false
	trial_time = 0.0
	trial_checkpoint = 0
	trial_button.visible = true
	trial_button.text = "START TIME TRIAL"
	trial_label.text = "Best: %s" % ("%0.1fs" % best_time if best_time > 0.0 else "none yet")
	for ring in trial_rings: ring.visible = false

func _load_best() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		var d = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
		if d is Dictionary: best_time = float(d.get("best", 0.0))
