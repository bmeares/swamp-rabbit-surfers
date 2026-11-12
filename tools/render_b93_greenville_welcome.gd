extends SceneTree
# A Greenville Welcome stills in the actual Story world (software renderer under Xvfb; 2.62 one-rule tour):
#   python3 tools/render_b93_cup_ui.py render_b93_greenville_welcome.gd build/b93/welcome-simplify/stills --display=:197
# 1 the start (the delegation waiting by the Main Street bridge), 2 a leg in Falls Park (the gold line, the
# delegation following, the group indicator), 3 a stop (the delegation gathered, one line), 4 the photo stop
# (the line of delegates, the spot, the one-press prompt), 5 the e-bike leg on Main Street, 6 the star card.
# Layout and readability evidence only.
const RULES = preload("res://content/greenville_welcome/rules.gd")
const Q := "q_shannon_tour"
const BEFORE := ["q_mike_pizza", "q_ty_trail_connections", "q_steve_concert"]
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
	await until(func(): return world.ring_progress(at, 60, true) >= .98, 90)
	world.update_colliders([rider.global_position])
	await frames(10)

func shot(name: String, settle := 30):
	await frames(settle)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("GW_SHOT ", name)

func look(from: Vector3, at: Vector3):
	if cam == null:
		cam = Camera3D.new(); cam.fov = 62; host.add_child(cam)
	cam.global_position = from
	cam.look_at(at, Vector3.UP)
	cam.current = true

func game_camera():
	if cam: cam.current = false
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

func face(at: Vector2):
	var d := at - xz(rider.global_position)
	rider.rotation.y = atan2(-d.x, -d.y)

func tour():
	return mission.tour

# Puts the group at their places along the current leg behind `s` (the head), as the tour would.
func group_at(s: float):
	var t = tour()
	t.s_group = s
	for i in t.group.size():
		var back: float = float(i / 2) * t.SLOT_GAP
		var p := RULES.point_at(t.leg_pts, maxf(s - back, 0.0))
		var dir := RULES.dir_at(t.leg_pts, maxf(s - back, 0.0))
		var side: Vector2 = Vector2(-dir.y, dir.x) * (t.SLOT_SIDE if i % 2 == 0 else -t.SLOT_SIDE)
		t.group[i].global_position = t.footing(host.ground(p + side))
		t.group[i].rotation.y = atan2(-dir.x, -dir.y)

func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 800)
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate(); host.SAVE = "user://b93-gw-render.json"; root.add_child(host); await frames(2)
	host.save.free_play = false; host.save.new_slot = false; host.save.quests = {}; host.save.done = BEFORE.duplicate(); host.save.story_completed = BEFORE.duplicate()
	host.save.owned = ["bike", "scooter"]; host.save.bucks = 500; host.save.difficulty = 1; host.save.cutscenes_seen = ["pre:" + Q]
	await host.begin(false)
	await until(func(): return host.world_ready and host.me() != null and host.content != null, 300)
	if host.menus.title_ui: host.menus.hide_title()
	host.env.set_hour(15.5); host.env.frozen = true
	content = host.content; content.zones_enabled = false
	world = host.get_node("World"); rider = host.me(); mission = content.greenville_welcome
	if host.get("tutorial"): host.tutorial = null
	content.start_quest(Q)
	await clear_ui()
	rider.mode = "walk"
	# 1 the start: the delegation waits by the Main Street bridge, the beacon over them
	await teleport(RULES.point_at(RULES.leg(1), 16.0), 0.0)
	await until(func(): return tour() != null and tour().group.size() == 6, 20)
	var t = tour()
	face(RULES.STOPS[0].xz)
	game_camera()
	await frames(60)
	await shot("1-start", 5)
	# 2 a leg in Falls Park: the gold line, the delegation a little behind, the indicator
	t.gw.at = 1; t.gw.done = true
	content.st().quests[Q].step = 1   # as if the falls were reached (their card filed)
	content.st().get_or_add("mission_lore", []).append(Q + ":0")
	await teleport(RULES.STOPS[1].xz, 0.0)
	t._start_lead()
	var s_me := 30.0
	var me := RULES.point_at(t.leg_pts, s_me)
	await teleport(me, 0.0)
	face(RULES.point_at(t.leg_pts, s_me + 8.0))
	group_at(s_me - 9.0)
	await frames(30)
	group_at(s_me - 9.0)
	t.gap = 20.0
	var back := RULES.point_at(t.leg_pts, s_me - 22.0)
	look(host.ground(back) + Vector3(0, 6.5, 0) + Vector3(-4, 0, 0), host.ground(RULES.point_at(t.leg_pts, s_me + 4.0)) + Vector3.UP * 1.0)
	await shot("2-walk-leg", 4)
	game_camera()
	face(RULES.point_at(t.leg_pts, s_me + 8.0))
	await frames(20)
	await shot("2b-walk-leg-player-view", 4)
	# 3 a stop: the delegation gathered below the Liberty Bridge, one line
	await teleport(RULES.STOPS[2].xz + Vector2(-2, 4), 0.0)
	t.s_group = t.leg_len
	for i in t.group.size(): t.group[i].global_position = t.footing(t._gather_spot(2, i))
	t._arrive(2)
	await clear_ui()
	face(RULES.STOPS[2].look)
	await frames(60)
	var gat: Vector3 = host.ground(RULES.STOPS[2].xz)
	look(gat + Vector3(-9, 4.5, 9), gat + Vector3(0, 1.2, 0))
	await shot("3-stop", 4)
	game_camera()
	# 4 the photo stop: the line of delegates, the spot, one press
	await clear_ui()
	t.gw.at = RULES.PHOTO; t.gw.done = false
	content.st().quests[Q].step = 3
	await teleport(RULES.STOPS[RULES.PHOTO].xz + Vector2(.3, .2), 0.0)
	t.phase = "wait"
	for i in t.group.size(): t.group[i].global_position = t.footing(t._gather_spot(RULES.PHOTO, i))
	await until(func(): return t.phase == "press", 10)
	face(RULES.PHOTO_LINE)
	await frames(80)
	await shot("4-photo", 4)
	# 5 the e-bike leg on Main Street: the gold line on the road
	t.snap()
	await until(func(): return t.phase == "mount", 20)
	await clear_ui()
	await frames(20)
	await shot("5a-ebike-card", 4)
	rider.mode = "ebike"; host._apply_play(rider)
	await frames(10)
	var s2 := 70.0
	await teleport(RULES.point_at(t.leg_pts, s2), 0.0)
	face(RULES.point_at(t.leg_pts, s2 + 10.0))
	game_camera()
	await frames(60)
	await shot("5-ebike-leg", 4)
	# 6 the star card
	t.gw.sum = 210.0; t.gw.time = 240.0; t.gw.seconds = 281.0
	t.gw.at = RULES.LAST; t.gw.done = true
	t._show_card()
	await until(func(): return mission.hud.card_showing(), 10)
	await shot("6-star-card", 20)
	print("GW_RENDER DONE")
	host.free(); await frames()
	quit(0)
