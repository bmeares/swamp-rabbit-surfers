extends SceneTree
const PRELOAD = preload("res://party/lobby_preload.gd")
var checks := 0
var failures := 0
func _initialize(): call_deferred("run")
func check(ok: bool, label: String):
	checks += 1
	if not ok: failures += 1
	print("B88_LOBBY_PRELOAD ", "PASS " if ok else "FAIL ", label)
func drain(loader: RefCounted, retain := true):
	var deadline := Time.get_ticks_msec() + 10000
	while not loader.idle() and Time.get_ticks_msec() < deadline:
		loader.poll(false, retain)
		await process_frame
func temp_scene(name: String) -> String:
	var scene := PackedScene.new()
	var node := Node3D.new(); node.name = name
	scene.pack(node); node.free()
	var path := "user://" + name + ".tscn"
	ResourceSaver.save(scene, path)
	return path
func run():
	var profile := ProjectSettings.globalize_path("user://")
	if not (profile.begins_with("/tmp/") or "/build/" in profile): quit(2); return
	for node in root.get_children(): node.process_mode = Node.PROCESS_MODE_DISABLED
	var landmarks: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json"))
	var paths := PRELOAD.landmark_paths(landmarks, PRELOAD.ROUTES.start_xz("unity"))
	var world: Node = load("res://world/world_builder.gd").new()
	var expected: Array[String] = []
	for landmark: Dictionary in landmarks:
		if bool(landmark.get("hidden", false)) or Vector2(landmark.x, landmark.z).distance_to(PRELOAD.ROUTES.start_xz("unity")) > PRELOAD.RADIUS: continue
		var path: String = world._model(landmark)
		if path != "" and ResourceLoader.exists(path) and path not in expected: expected.append(path)
	var sorted := paths.duplicate(); sorted.sort(); expected.sort()
	check(sorted == expected and paths.size() > 10, "preloaded scenes exactly match the city's authored model precedence and radius")
	check("res://assets/v3/falls_core.glb" in paths and "res://assets/v2/landmarks/unity_park_playground.glb" in paths, "Falls v3 and Unity landmark detail are retained")
	world.free()
	var first := temp_scene("PreloadFirst")
	var second := temp_scene("PreloadSecond")
	var loader := PRELOAD.new(); loader.pending.assign([first, second])
	loader.poll(true, true)
	check(loader.current == first and loader.pending.size() == 1, "only one optional scene read can be in flight")
	await drain(loader)
	check(loader.idle() and loader.completed == [first] and loader.resources.size() == 1, "immediate Start drops unrequested work and reuses the in-flight scene")
	check(loader.resources[0] is PackedScene and root.get_node_or_null("PreloadFirst") == null, "prefetch retains an immutable scene without instantiating it")
	loader.poll(false, false)
	check(loader.resources.is_empty(), "World handoff releases optional references")
	loader.pending.assign([second, first]); loader.poll(true, true)
	await drain(loader, false)
	check(loader.idle() and loader.resources.is_empty() and loader.completed == [first, second], "cancel drains the single outstanding read and releases its memory")
	var fixture := GDScript.new()
	fixture.source_code = """extends "res://main.gd"
func _ready(): set_process(false); set_physics_process(false)
func _party_seed_applicable(quality: String) -> bool: return quality == "Ultra"
func _run_party_seed(_quality: String) -> Dictionary: return {"status":"ready"}
"""
	if fixture.reload() != OK: quit(2); return
	load("res://world/env.gd").save_quality("Ultra")
	var host: Node = fixture.new(); root.add_child(host)
	var save_before: Dictionary = host.save.duplicate(true)
	host.party_session = true
	await host._preseed_party_lobby()
	check(host._party_lobby_preload != null and host._party_lobby_preload.pending.size() + host._party_lobby_preload.completed.size() > 0, "actual Main schedules resources during an eligible Party lobby")
	paused = true
	var deadline := Time.get_ticks_msec() + 10000
	while (not host._party_lobby_preload.idle() or not host._party_preloads_complete) and Time.get_ticks_msec() < deadline: await process_frame
	check(host._party_lobby_preload.completed.size() > 10 and host._party_preloads_complete and paused, "actual paused lobby completes landmark and required script preloads")
	check(host.process_mode == Node.PROCESS_MODE_INHERIT and not host.has_node("World") and host.save == save_before, "paused preload never enables gameplay processing or mutates the save")
	paused = false
	host._party_preloads_complete = true
	host.party_session = false
	check(not host._title_preloads_complete and host._startup_scripts() == host.BOOT_SCRIPTS, "Party completion does not mark the later Story preload complete")
	host._party_lobby_frame()
	check(host._party_lobby_preload == null and not host.has_node("World") and host.env == null and host.save == save_before, "canceling Party creates no city or environment and changes no save")
	deadline = Time.get_ticks_msec() + 15000
	while host._party_ground_preparation != null and Time.get_ticks_msec() < deadline: await process_frame
	check(not process_frame.is_connected(host._party_lobby_frame), "cancel disconnects the temporary paused-frame callback")
	# Cancel with an actual outstanding immutable read. The completion callback
	# must drain it without retaining the resource or resurrecting Party mode.
	host.party_session = true
	await host._preseed_party_lobby()
	host._party_lobby_preload.pending.assign([temp_scene("PreloadLate")])
	host._party_lobby_preload.poll(true, true)
	host.party_session = false
	deadline = Time.get_ticks_msec() + 10000
	while (host._party_lobby_preload != null or host._party_ground_preparation != null) and Time.get_ticks_msec() < deadline: await process_frame
	check(host._party_lobby_preload == null and host._party_ground_preparation == null and not process_frame.is_connected(host._party_lobby_frame) and not host.party_session and host.save == save_before, "late completion after cancel drains and disconnects without changing Story context")
	load("res://world/env.gd").save_quality("Low")
	host.party_session = true
	await host._preseed_party_lobby()
	check(host._party_lobby_preload == null, "other graphics tiers retain their ordinary startup path")
	host.players.free(); host.spawner.free(); host.free()
	print("B88_LOBBY_PRELOAD_RESULT checks=", checks, " failures=", failures)
	quit(int(failures > 0))
