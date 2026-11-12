extends SceneTree
# b93 Room to Grow stills in the actual Story world (software renderer under Xvfb):
#   python3 tools/render_b93_cup_ui.py render_b93_room_to_grow.gd build/b93/room-to-grow/stills --display=:197
# 1 yard with red and green signals and reacting children, 2 the all-green yard, 3 the loaded
# cargo bike mid-wobble, 4 a spilled kit, 5 a waving family, 6 opening day, 7 the star card,
# 8 the finished yard at the house. Evidence of layout and readability only, not frame rate.
const RULES = preload("res://content/room_to_grow/rules.gd")
const Q := "q_tima_daycare"
const BEFORE := ["q_mike_pizza", "q_community_ride", "q_ty_trail_connections", "q_steve_concert", "q_shannon_tour", "q_mary_parade"]
var host: Node
var content: Node
var world: Node
var rider: Node3D
var mission: Node
var out := ""
var cam: Camera3D

func _initialize(): call_deferred("run")
func frames(n := 3):
	for i in n: await process_frame
func until(test: Callable, seconds := 20.0) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while not test.call() and Time.get_ticks_msec() < end: await process_frame
	return test.call()
func xz(v: Vector3) -> Vector2: return Vector2(v.x, v.z)

func teleport(at: Vector2, yaw := 0.0):
	rider.velocity = Vector3.ZERO; rider.speed = 0.0
	world.terrain.stream(at); world.stream_focus = at; world.stream([at])
	rider.global_position = host.ground(at) + Vector3.UP * .3; rider.rotation.y = yaw
	await until(func(): return world.ring_progress(at, 40, false) >= .999, 60)
	world.update_colliders([rider.global_position])
	await frames(10)

func shot(name: String, settle := 30):
	await frames(settle)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("RTG_SHOT ", name)

func look(from: Vector3, at: Vector3):
	if cam == null:
		cam = Camera3D.new(); cam.fov = 62; host.add_child(cam)
	cam.global_position = from
	cam.look_at(at, Vector3.UP)
	cam.current = true

func game_camera():
	if cam: cam.current = false
	var c: Camera3D = rider.get_viewport().get_camera_3d()
	var pc = rider.get("cam")
	if pc is Camera3D: pc.current = true

func clear_ui():
	var cuts = host.cutscenes
	if cuts and cuts.active(): cuts._skip = true; await until(func(): return not cuts.active(), 10)
	var v = content.get("mission_complete")
	if is_instance_valid(v) and v.active(): v.dismiss()
	host.lifestyle.director.queue.clear()
	if is_instance_valid(host.lifestyle.director.panel): host.lifestyle.director.finish()
	if is_instance_valid(host.lifestyle.panel): host.lifestyle.close_panel()
	await frames(5)

func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 800)
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate(); host.SAVE = "user://b93-rtg-render.json"; root.add_child(host); await frames(2)
	host.save.free_play = false; host.save.new_slot = false; host.save.quests = {}; host.save.done = BEFORE.duplicate(); host.save.story_completed = BEFORE.duplicate()
	host.save.owned = ["bike", "scooter"]; host.save.bucks = 500; host.save.difficulty = 0; host.save.cutscenes_seen = ["pre:" + Q]
	await host.begin(false)
	await until(func(): return host.world_ready and host.me() != null and host.content != null, 300)
	if host.menus.title_ui: host.menus.hide_title()
	host.env.set_hour(15); host.env.frozen = true
	content = host.content; content.zones_enabled = false
	world = host.get_node("World"); rider = host.me(); mission = content.room_to_grow
	if host.get("tutorial"): host.tutorial = null
	content.start_quest(Q)
	await clear_ui()
	# 1-2 the yard
	await teleport(mission.yard_xz(Vector2(-6.5, 2.5)), PI * .5)
	rider.mode = "walk"
	await until(func(): return mission.beat and mission.beat.get("built") and mission.beat.kids.size() == 3 and is_instance_valid(mission.beat.tina), 30)
	await frames(30)
	var beat = mission.beat
	beat.saved.layout = {"play": [3, 0], "seat": [10, 2], "pickup": [8, 1], "garden": [2, 0]}
	beat.saved.carry = ""
	beat._refresh(true)
	beat._react({"sight": "green", "path": "wait", "quiet": "green"})
	var c: Vector3 = mission.yard_center()
	rider.global_position = mission.yard_ground(Vector2(-1.0, 6.0)); rider.rotation.y = 0.0   # south edge, facing in
	if cam: cam.current = false
	await frames(40)   # the beat's own yard view eases in behind the rider
	if is_instance_valid(beat.cam): beat.cam.current = true
	await shot("1-yard-signals", 12)
	beat.saved.layout = RULES.GOOD_LAYOUT.duplicate(true)
	beat._refresh(true)
	beat._react({"sight": "red", "path": "green", "quiet": "red"})
	await shot("2-yard-green", 14)
	# 3-5 the kit run
	mission.complete({"stars": 3, "layout": RULES.GOOD_LAYOUT.duplicate(true)})
	await clear_ui()
	await until(func(): return mission.beat_name == "kit_run", 10)
	beat = mission.beat
	await until(func(): return beat.built, 10)
	await frames(10)
	await teleport(beat._bike_xz() + Vector2(2.5, 0), 0.0)
	rider.mode = "cargo_bike"
	await frames(5)
	beat._load(rider)
	await frames(10)
	var drop: Vector2 = xz(content.place("story:rtg_play_space"))
	var dir: Vector2 = (drop - xz(rider.global_position)).normalized()
	rider.rotation.y = atan2(-dir.x, -dir.y)
	beat.saved.load.wobble = .82; beat.saved.load.lean = 1.0; beat.saved.load.streak = 2
	game_camera()
	for i in 20:
		beat._lean(1.0 / 30.0); beat._update_hud(); await process_frame
	var r: Vector3 = rider.global_position
	var side := Vector3(rider.global_basis.x)
	if cam: cam.current = false
	if rider.cam: rider.cam.current = true   # the game's own chase view
	await frames(30)
	for i in 6:   # hold the wobble (a parked rider's stack settles quickly)
		beat.saved.load.wobble = .82; beat._lean(1.0 / 30.0); beat._update_hud(); await process_frame
	await shot("3-kit-wobble", 0)
	beat.saved.load.wobble = 1.0
	beat._spill(rider)
	await frames(45)
	var kit_at: Vector2 = beat.spilled[0].xz
	look(r + Vector3(rider.global_basis.z) * 5.0 + Vector3.UP * 4.5 + side * 1.0, Vector3(kit_at.x, r.y + .4, kit_at.y))
	await shot("4-spilled-kit", 6)
	await until(func(): return beat.saved.get("families") is Array and not beat.families.is_empty(), 20)
	if not beat.families.is_empty():
		var f: Dictionary = beat.families[0]
		await teleport(f.zone_xz - dir * 10.0, rider.rotation.y)
		rider.mode = "cargo_bike"
		await until(func(): return is_instance_valid(f.parent), 10)
		var zone: Vector3 = host.ground(f.zone_xz)
		var spot: Vector3 = host.ground(f.spot)
		var toward: Vector3 = (spot - zone).normalized()
		look(zone - toward * 7.0 + Vector3.UP * 3.5, spot + Vector3.UP * 1.0)
		await shot("5-family", 20)
	# 6-7 opening day
	beat.saved.loaded = false
	mission.complete({"stars": 2})
	await clear_ui()
	await until(func(): return mission.beat_name == "opening", 10)
	beat = mission.beat
	await teleport(drop + Vector2(3, 0), 0.0)
	await until(func(): return beat.started, 20)
	await until(func(): return not beat.line_up.is_empty() and beat.kids[beat.line_up[0]].state == "asking", 20)
	beat._chosen(beat.kids[beat.line_up[0]].kind)
	await until(func(): return not beat.line_up.is_empty() and beat.kids[beat.line_up[0]].state == "asking", 20)
	var front: Node3D = beat.kids[beat.line_up[0]].node
	var rp: Vector3 = rider.global_position
	var pd := Vector3(beat.play_dir.x, 0, beat.play_dir.y)
	if is_instance_valid(beat.cam): beat.cam.current = true   # the beat's own hand-out view, as players see it
	await frames(75)
	var vc := root.get_viewport().get_camera_3d()
	var trees: Array = beat._site_trees()
	var cxz := Vector2(beat.cam.global_position.x, beat.cam.global_position.z) if is_instance_valid(beat.cam) else Vector2.ZERO
	var nearest := INF
	for t in trees: nearest = minf(nearest, (t as Vector2).distance_to(cxz))
	var w: Node = host.get_node("World")
	print("RTG_TREES site_trees=", trees.size(), " nearest_to_cam=", nearest, " tree_spots_total=", w.tree_spots.size(), " nature_ids=", w.nature.size(), " in_canopy=", preload("res://camera/canopy.gd").is_in_canopy(beat.cam.global_position))
	print("RTG_CAM current=", vc.name if vc else "none", " at=", vc.global_position.round() if vc else Vector3.ZERO, " beat_cam=", beat.cam.global_position.round() if is_instance_valid(beat.cam) else "none", " rider=", rider.global_position.round())
	await shot("6-opening", 2)
	var guard := Time.get_ticks_msec() + 90000
	while not beat._card and Time.get_ticks_msec() < guard:
		if not beat.line_up.is_empty() and beat.kids[beat.line_up[0]].state == "asking": beat._chosen(beat.kids[beat.line_up[0]].kind)
		await frames(4)
	await until(func(): return mission.hud.card_showing(), 10)
	if is_instance_valid(beat.cam): beat.cam.current = true
	await shot("7-star-card", 20)
	mission.hud._continue()
	for i in 12:   # the victory card, the chapter scene and the reward panel, as a player would close them
		await frames(20)
		await clear_ui()
	# 8 the yard left standing at the house
	await teleport(mission.yard_xz(Vector2(-14, 8)), 0.0)
	await until(func(): return is_instance_valid(mission._yard), 10)
	c = mission.yard_center()
	look(c + Vector3(-10, 7.5, 12), c)
	await shot("8-yard-at-house", 30)
	print("RTG_RENDER DONE")
	host.free(); await frames()
	quit(0)
