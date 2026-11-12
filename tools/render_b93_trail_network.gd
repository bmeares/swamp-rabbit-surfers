extends SceneTree
# b93 Trail Network visual review in the actual Story world (software renderer): the offer scene, the board dark /
# with wishes / fully lit, each task's HUD and world props, the grandmother in the trishaw (close and wide), the lamp
# gates of the city link, Ty and Calin at its end, and the finale. Run through the isolated display:
#   python3 tools/render_b93_cup_ui.py render_b93_trail_network.gd build/b95/trail/render --display=:197
# 2.63 layout (q_ty_trail_connections: listen, trishaw, link, board talk). --quick renders only the offer scene, the
# board states and the finish; --portrait renders only the grandmother and the five neighbors on a plain backdrop.
const RULES = preload("res://content/trail_network/rules.gd")
const ROUTES = preload("res://content/trail_network/routes.gd")
const Q := "q_ty_trail_connections"
const V := RULES.LAYOUT_VERSION
var host: Node
var content: Node
var world: Node
var rider: Node3D
var mission: Node
var output := "/tmp/srs-b95-trail-render"
var shots: Array = []

func _initialize(): call_deferred("run")
func frames(count := 3):
	for i in count: await process_frame
func until(test: Callable, seconds := 20.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	while not test.call() and Time.get_ticks_msec() < deadline: await process_frame
	return test.call()
func xz(v: Vector3) -> Vector2: return Vector2(v.x, v.z)

func place(at: Vector2, facing: Vector2):
	for a in ["move_forward", "move_left", "move_right", "sprint", "bell"]: Input.action_release(a)
	rider.velocity = Vector3.ZERO; rider.speed = 0.0; rider.parked = false
	world.terrain.stream(at); world.stream_focus = at; world.stream([at])
	rider.global_position = host.ground(at) + Vector3.UP * .2
	rider.rotation.y = atan2(-facing.x, -facing.y)
	if rider.cam: rider._cam_fresh = true
	await until(func(): return world.ring_progress(at, 60, true) >= .999, 60)
	world.update_colliders([rider.global_position])
	for i in 20: await physics_frame
	await frames(6)

func shot(name: String, camera: Camera3D = null):
	if camera: camera.make_current()
	await frames(8); await RenderingServer.frame_post_draw
	var path := output.path_join(name + ".png")
	root.get_texture().get_image().save_png(path)
	shots.append(name)
	print("B93_RENDER shot ", name)
	if camera:
		camera.queue_free()
		if rider and rider.cam: rider.cam.make_current()

func look(from: Vector3, at: Vector3, fov := 55.0) -> Camera3D:
	var cam := Camera3D.new(); cam.fov = fov; (host if host else root).add_child(cam)
	cam.global_position = from; cam.look_at(at); return cam

func state(quests: Dictionary, done: Array, record := {}):
	host.save.quests = quests.duplicate(true)
	host.save.done = ["q_mike_pizza"] + done; host.save.story_completed = host.save.done.duplicate()
	host.save.trail_network = record.duplicate(true)
	for i in 6: await physics_frame

func board_shots(name: String):
	var site: Node3D = content.get_node("UnityDestinations").sites.trail_board
	await place(xz(site.to_global(Vector3(6, 0, -10))), Vector2(1, 0))
	await shot(name, look(site.to_global(Vector3(-2.2, 1.9, 4.2)), site.to_global(Vector3(-.2, 1.45, 0)), 48.0))

# The grandmother and the five neighbors, built exactly as the tasks build them, on a plain backdrop.
func portrait():
	var stage := Node3D.new(); root.add_child(stage)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-40, 30, 0); stage.add_child(sun)
	var env := WorldEnvironment.new(); env.environment = Environment.new(); env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("cfd8d0"); env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.environment.ambient_light_color = Color(.7, .7, .7)
	stage.add_child(env)
	var C = load("res://content/content.gd")
	var rows: Array = [load("res://content/trail_network/trishaw_task.gd").PASSENGER]
	var neighbors: Array = load("res://content/trail_network/listen_task.gd").NEIGHBORS
	for i in neighbors.size():
		var row: Dictionary = neighbors[i].look.duplicate(); row.id = "trail_neighbor_%d" % i; rows.append(row)
	for i in rows.size():
		var body: Node3D = C.npc_body(rows[i]); stage.add_child(body)
		body.position = Vector3((i - (rows.size() - 1) * .5) * .9, 0, 0); body.rotation.y = PI
	var cam := Camera3D.new(); stage.add_child(cam); cam.fov = 40
	cam.position = Vector3(0, 1.3, 5.2); cam.look_at(Vector3(0, 1.0, 0)); cam.make_current()
	await shot("00a-portrait-grandmother-and-neighbors")
	cam.position = Vector3(-(rows.size() - 1) * .45, 1.55, 1.25); cam.look_at(Vector3(-(rows.size() - 1) * .45, 1.4, 0))
	await shot("00b-portrait-grandmother-close")
	stage.queue_free(); await frames(2)

func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): output = arg.trim_prefix("--out=")
	if DisplayServer.get_name() == "headless": quit(77); return
	DirAccess.make_dir_recursive_absolute(output)
	root.size = Vector2i(1280, 800)
	if "--portrait" in OS.get_cmdline_user_args():
		await portrait(); quit(); return
	load("res://world/env.gd").save_quality("High")
	host = load("res://main.tscn").instantiate(); host.SAVE = "user://b93-trail-render.json"; root.add_child(host); await frames(2)
	host.save.free_play = false; host.save.new_slot = false; host.save.quests = {}; host.save.done = ["q_mike_pizza"]; host.save.story_completed = ["q_mike_pizza"]; host.save.owned = ["bike"]; host.save.bucks = 400; host.save.difficulty = 0
	var quick := "--quick" in OS.get_cmdline_user_args()
	await host.begin(false)
	await until(func(): return host.world_ready and host.me() != null and host.content != null, 400)
	if host.menus.title_ui: host.menus.hide_title()
	host.env.set_hour(15.5); host.env.frozen = true
	content = host.content; content.zones_enabled = false
	world = host.get_node("World"); rider = host.me(); mission = content.trail_network
	rider.mode = "bike"
	# The offer: the pair's board scene, as every chapter giver's scene.
	host.save.cutscenes_seen = []
	await state({}, [])
	var ty: Node3D = content.npcs.ty_houck
	await place(xz(content.conversation_spot(ty, rider)), (xz(ty.global_position) - xz(content.conversation_spot(ty, rider))).normalized())
	content.open_talk("ty_houck")
	await until(func(): return host.cutscenes.active(), 20)
	for i in 160: await physics_frame
	await shot("01-offer-scene")
	host.cutscenes._skip = true
	await until(func(): return not host.cutscenes.active(), 20)
	if host.lifestyle.director.panel: host.lifestyle.director.finish()
	await frames(20)
	# The board as the scoreboard: dark, then the county's half with five dotted wishes, then the whole network.
	await state({}, [])
	await board_shots("02-board-dark")
	await state({Q: {"step": 1, "n": 0.0, "v": V}}, [], {"lines": ["green"]})
	await board_shots("03-board-county-and-wishes")
	if quick:
		await finale(); return
	# Green: the neighbors along the county's trail.
	await state({Q: {"step": 0, "n": 0.0, "v": V, "tn": {"listen": {"heard": [0.0, 1.0]}}}}, [])
	var along: Vector2 = ROUTES.tangent(ROUTES.GREEN, 60.0)
	await place(ROUTES.at(ROUTES.GREEN, 60.0), along)
	await until(func(): return mission.task_name == "listen" and mission.task.people.all(func(p): return is_instance_valid(p.node)), 30)
	var task = mission.task
	for i in 30: await physics_frame
	await shot("04-green-listen-hud")
	task._hear(2)
	for i in 40: await physics_frame
	await shot("05-green-third-wish")
	var n2: Vector2 = task.people[2].at
	var out: Vector2 = task.people[2].out
	await shot("06-green-neighbor-close", look(host.ground(n2 - (task.people[2].face as Vector2) * -5.0 + along * 3.0) + Vector3.UP * 2.0, host.ground(n2) + Vector3.UP * 1.1, 50.0))
	var c2: Vector2 = n2 + out * 8.0
	var o3 := Vector3(out.x, 0, out.y); var a3 := Vector3(along.x, 0, along.y)
	await shot("07-green-wish-link-above", look(host.ground(c2) - o3 * 15.0 - a3 * 9.0 + Vector3.UP * 11.0, host.ground(c2) + Vector3.UP * .5, 55.0))
	task._hear(3)
	await place(ROUTES.at(ROUTES.GREEN, 150.0), ROUTES.tangent(ROUTES.GREEN, 150.0))
	for i in 30: await physics_frame
	var c3: Vector2 = task.people[3].at
	await shot("08-green-fourth-neighbor-and-next", look(host.ground(c3) - o3 * 9.0 - a3 * 12.0 + Vector3.UP * 7.0, host.ground(ROUTES.at(ROUTES.GREEN, 185.0)) + Vector3.UP * 1.0, 60.0))
	# Blue: the grandmother waiting, then aboard, close and wide.
	await state({Q: {"step": 1, "n": 0.0, "v": V}}, [], {"lines": ["green"]})
	await place(ROUTES.BLUE[0] + Vector2(-2, -6), ROUTES.tangent(ROUTES.BLUE, 2.0))
	await until(func(): return mission.task_name == "trishaw", 20)
	task = mission.task
	await shot("09-blue-grandmother-waiting")
	var gm: Vector3 = task.passenger.global_position
	var front: Vector3 = -task.passenger.global_basis.z
	await shot("09b-blue-grandmother-waiting-close", look(gm + front * 2.3 + Vector3.UP * 1.55, gm + Vector3.UP * 1.25, 45.0))
	rider.mode = "walk"  # she boards from the trishaw or from someone on foot beside it
	await place(xz(task.passenger.global_position) + Vector2(-1.5, 0), (xz(task.passenger.global_position) - xz(rider.global_position)).normalized())
	await until(func(): return bool(task.saved.get("aboard", false)), 10)
	for i in 30: await physics_frame
	await shot("10-blue-boarding-line")
	Input.action_press("move_forward", .6)
	for i in 150: await physics_frame
	task._speak(task.CHATS[0][1], 8.0)
	for i in 20: await physics_frame
	Input.action_release("move_forward")
	await shot("11-blue-trishaw-ride")
	var side: Vector3 = rider.global_basis.x
	await shot("12-blue-grandmother-side", look(rider.global_position + side * 3.6 + Vector3.UP * 1.6 - rider.global_basis.z * 1.0, rider.global_position + Vector3.UP * 1.0 - rider.global_basis.z * .8, 50.0))
	var seat: Vector3 = task.passenger.global_position
	task._bubble.visible = false
	await shot("13-blue-grandmother-close", look(seat - rider.global_basis.z * 2.2 + side * 1.2 + Vector3.UP * 1.45, seat + Vector3.UP * .85, 42.0))
	# Gold: the city link's lamp gates, dark then lit, and Ty and Calin at its end.
	await state({Q: {"step": 2, "n": 0.0, "v": V}}, [], {"lines": ["green", "blue"]})
	rider.mode = "bike"
	await place(ROUTES.GOLD[0] + Vector2(-3, -2), ROUTES.tangent(ROUTES.GOLD, 2.0))
	await until(func(): return mission.task_name == "link" and bool(mission.task.saved.get("started", false)), 20)
	task = mission.task
	for i in 30: await physics_frame
	await shot("14-gold-link-start")
	var s: float = float(task.spots[3]) - 14.0
	await place(ROUTES.at(ROUTES.GOLD, s), ROUTES.tangent(ROUTES.GOLD, s))
	task._s = float(task.spots[2]) + 1.0; task._light(3, false)
	for i in 30: await physics_frame
	await shot("15-gold-lamps-ahead")
	var gate: Vector2 = ROUTES.at(ROUTES.GOLD, float(task.spots[2]))
	await shot("16-gold-lamp-gate-lit", look(host.ground(gate) + Vector3(0, 2.2, 0) + Vector3(ROUTES.tangent(ROUTES.GOLD, float(task.spots[2])).x, 0, ROUTES.tangent(ROUTES.GOLD, float(task.spots[2])).y) * -9.0, host.ground(gate) + Vector3.UP * 2.0, 55.0))
	var end_s: float = ROUTES.length(ROUTES.GOLD) - 26.0
	await place(ROUTES.at(ROUTES.GOLD, end_s), ROUTES.tangent(ROUTES.GOLD, end_s))
	task._s = end_s; task._light(task.gates.size(), false)
	for i in 30: await physics_frame
	await shot("17-gold-ty-and-calin-at-the-end")
	await finale()

# Finale: one talk at the board, both collaborators and the network flourish, then the standard reward panel.
func finale():
	await state({Q: {"step": 3, "n": 0.0, "v": V}}, [], {"lines": ["green", "blue", "gold"]})
	var calin: Node3D = content.npcs.calin_owens
	await place(xz(content.conversation_spot(calin, rider)), (xz(calin.global_position) - xz(content.conversation_spot(calin, rider))).normalized())
	content.open_talk("calin_owens")
	var victory = content.get("mission_complete")
	await until(func(): return is_instance_valid(victory) and victory.active(), 10)
	await frames(30)
	await shot("18-finale-victory-card")
	victory.dismiss()
	await until(func(): return host.cutscenes.active(), 20)
	for i in 200: await physics_frame
	await shot("19-finale-network-open")
	host.cutscenes._skip = true
	await until(func(): return is_instance_valid(host.lifestyle.panel) and host.lifestyle.panel.find_child("ReedyRidesButton", true, false) != null, 30)
	await frames(30)
	await shot("20-finale-reward-panel")
	await board_shots("21-board-all-lit")
	print("B93_RENDER done ", shots.size())
	host.free(); await frames()
	quit()
