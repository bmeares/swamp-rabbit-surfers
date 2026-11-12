extends SceneTree
# b93 A Greenville Welcome stills in the actual Story world (software renderer under Xvfb):
#   python3 tools/render_b93_cup_ui.py render_b93_greenville_welcome.gd build/b93/greenville-welcome/stills --display=:197
# 1 the group following with a stray and its thought bubble, 2 a pointing question with lit candidates,
# 3 the pennant chase with the delegates on the Liberty Bridge, 4 the group photo's viewfinder with ready
# chips, 5 the e-bike dash with the bags and the trolley, 6 the star card. Layout and readability evidence only.
const RULES = preload("res://content/greenville_welcome/rules.gd")
const Q := "q_shannon_tour"
const BEFORE := ["q_mike_pizza", "q_community_ride", "q_ty_trail_connections", "q_steve_concert"]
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
	var notes = host.lifestyle.guide.get("lore_notes") if host.lifestyle.guide else null
	await frames(5)

func face(at: Vector2):
	var d := at - xz(rider.global_position)
	rider.rotation.y = atan2(-d.x, -d.y)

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
	# 1 the group following, a stray at the selfie railing with its thought bubble
	await teleport(RULES.WALK[0] + Vector2(0, -6), PI)
	await until(func(): return mission.beat_name == "walk" and mission.beat.group.size() == 6, 20)
	var beat = mission.beat
	beat.saved.started = true
	var d: Dictionary = RULES.DISTRACTIONS[0]
	await teleport(d.near + Vector2(-1.5, -3.0), 0.0)
	face(RULES.WALK[2])
	for a in beat.group: a.global_position = rider.global_position + Vector3(randf_range(-2, 2), 0, randf_range(2, 4))
	await frames(40)
	beat.tour.fired = []
	for role in beat.roles: role.state = "follow"
	beat._distractions()
	await until(func(): return beat.roles.any(func(r): return str(r.state) == "stray"), 10)
	var si := -1
	for i in beat.roles.size(): if str(beat.roles[i].state) == "stray": si = i
	if si >= 0:
		beat.group[si].global_position = beat.roles[si].spot
		beat.roles[si].t = 0.0
	beat.tour.together = .7
	await frames(20)
	var r: Vector3 = rider.global_position
	var sp: Vector3 = beat.group[si].global_position if si >= 0 else r
	var across := (sp - r).normalized().cross(Vector3.UP)
	look(r - (sp - r).normalized() * 5.0 + across * 3.0 + Vector3.UP * 3.0, (r + sp) * .5 + Vector3.UP * 1.4)
	await shot("1-walk-stray", 10)
	# 2 a question at the first stop: lit candidates, the reticle on the right one
	for i in beat.roles.size(): if str(beat.roles[i].state) == "stray": beat._call_back(i, true)
	await teleport(RULES.STOPS[0], 0.0)
	await until(func(): return not beat.beacons.is_empty(), 10)
	face(RULES.LANDMARKS.falls.xz)
	game_camera()
	await frames(90)
	await shot("2-walk-question", 5)
	# 3 the pennants: two in the air, the delegates on the bridge rail
	mission.complete({"stars": 3, "together": .9, "wrong": 0, "calls": 2, "self_returns": 0, "seconds": 80.0})
	await clear_ui()
	await until(func(): return mission.beat_name == "pennants", 10)
	beat = mission.beat
	await teleport(RULES.FIELD + Vector2(-2, 10), PI)
	beat.state.clock = RULES.release_at(1) + 5.0
	for i in 2: beat.state.list[i].state = "fly"
	beat.state.list[0].t = RULES.flight_s(1) * .45; beat.state.list[1].t = RULES.flight_s(1) * .2
	await frames(10)
	var fa: Vector3 = beat._flag_at(0)
	await teleport(Vector2(fa.x, fa.z) + Vector2(-2.5, 6.0), 0.0)
	face(Vector2(fa.x, fa.z))
	beat.state.list[0].t = RULES.flight_s(1) * .4; beat.state.list[1].t = RULES.flight_s(1) * .15
	game_camera()
	await frames(50)
	beat.state.list[0].t = RULES.flight_s(1) * .4; beat.state.list[1].t = RULES.flight_s(1) * .15
	beat._cheer_t = 0.0
	await frames(3)
	await shot("3-pennants", 2)
	# 4 the group photo's viewfinder
	for i in beat.state.list.size(): RULES.catch(beat.state, i)
	await until(func(): return mission.beat_name == "photo", 20)
	await clear_ui()
	beat = mission.beat
	await until(func(): return not mission.traveling, 60)
	await teleport(xz(beat.spot) + Vector2(-.3, .2), 0.0)
	rider.mode = "walk"
	await until(func(): return beat.framing_now, 10)
	beat.fix_one(2)
	await frames(40)
	beat.state.t = RULES.blink_period(1) - .2   # caught mid-blink
	await shot("4-photo-viewfinder", 2)
	# 5 the e-bike dash: the bags aboard, the trolley ahead, the delegates waving at its door
	beat.state.t = .2
	beat.fix_one(0); beat.fix_one(5)
	await frames(40)
	beat.state.t = .2
	print("GW_DEBUG before snap framing=", beat.framing_now, " snapping=", beat._snapping, " traveling=", mission.traveling)
	beat.snap()
	await until(func(): return mission.beat_name == "ebike", 90)
	print("GW_DEBUG after snap beat=", mission.beat_name, " snapping=", beat._snapping, " done=", beat._done)
	await clear_ui()
	beat = mission.beat
	await frames(20)
	rider.mode = "ebike"
	beat._mount(rider)
	beat._grab_bags(rider)
	beat.dash.clock = 31.0; beat.dash.boost = 2.0
	var tr: Vector3 = beat._trolley_at
	var along := Vector2(-sin(beat._trolley_yaw), -cos(beat._trolley_yaw))
	await teleport(xz(tr) - along * 22.0 + beat._sidewalk * 1.2, beat._trolley_yaw)
	await frames(60)
	game_camera()
	await frames(40)
	await shot("5-ebike-trolley", 5)
	# 6 the star card
	await teleport(xz(tr) - along * 6.0 + beat._sidewalk * 1.2, beat._trolley_yaw)
	beat._arrive()
	await until(func(): return mission.hud.card_showing(), 10)
	await shot("6-star-card", 20)
	print("GW_RENDER DONE")
	host.free(); await frames()
	quit(0)
