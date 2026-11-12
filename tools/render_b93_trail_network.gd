extends SceneTree
# b93 Trail Network visual review in the actual Story world (software renderer):
# the board dark / partly lit / fully lit, each task's HUD and world markers,
# the trishaw ride, the race and Calin's car. Run through the isolated display:
#   python3 tools/render_b93_cup_ui.py render_b93_trail_network.gd build/b93/trail-network --display=:197
# 2.61.x: one chapter (q_ty_trail_connections, steps count, blaze, trishaw, race, board talk). --quick renders only
# the offer scene, the board mid-mission and the finish (victory card, network open, reward panel):
#   python3 tools/render_b93_cup_ui.py render_b93_trail_network.gd build/b93/trail-merge --display=:197 -- --quick
const RULES = preload("res://content/trail_network/rules.gd")
const ROUTES = preload("res://content/trail_network/routes.gd")
const Q := "q_ty_trail_connections"
const V := 94
var host: Node
var content: Node
var world: Node
var rider: Node3D
var mission: Node
var output := "/tmp/srs-b93-trail-render"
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
		if rider.cam: rider.cam.make_current()

func look(from: Vector3, at: Vector3, fov := 55.0) -> Camera3D:
	var cam := Camera3D.new(); cam.fov = fov; host.add_child(cam)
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

func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): output = arg.trim_prefix("--out=")
	if DisplayServer.get_name() == "headless": quit(77); return
	DirAccess.make_dir_recursive_absolute(output)
	root.size = Vector2i(1280, 800)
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
	await shot("00-offer-scene")
	host.cutscenes._skip = true
	await until(func(): return not host.cutscenes.active(), 20)
	if host.lifestyle.director.panel: host.lifestyle.director.finish()
	await frames(20)
	# The board as the scoreboard.
	await state({}, [])
	await board_shots("01-board-dark")
	await state({Q: {"step": 2, "n": 0.0, "v": V}}, [], {"lines": ["green", "orange"]})
	await board_shots("02-board-county-half-lit")
	await state({}, [Q])
	if not quick: await board_shots("03-board-all-lit")
	if quick:
		await finale()
		return
	# Green: the count stretch, people ahead, HUD counter.
	await state({Q: {"step": 0, "n": 0.0, "v": V}}, [])
	var along: Vector2 = ROUTES.tangent(ROUTES.COUNT, 30.0)
	await place(ROUTES.at(ROUTES.COUNT, 24.0), along)
	await until(func(): return mission.task_name == "count" and mission.task.users.users.size() >= 6, 30)
	var task = mission.task
	task.saved.count = 4; task.saved.streak = 3; task.saved.best = 3
	var person: Dictionary = task.users.users[0]
	person.s = 38.0; task.users._place(person)
	task.users.react({"fault": "", "user": person, "agent": {}, "at": (person.node as Node3D).global_position}, "+2  Thanks!")
	mission.hud.pulse_meter()
	await frames(10)
	await shot("04-green-count-hud")
	var other: Dictionary = task.users.users[1]
	other.s = 40.0; task.users._place(other)
	task.users.react({"fault": "too fast", "user": other, "agent": {}, "at": (other.node as Node3D).global_position}, "Whoa!")
	mission.hud.pulse_meter(Color("ff6a52"))
	await frames(10)
	await shot("04b-green-buzz-whoa")
	await shot("05-green-count-overview", look(host.ground(ROUTES.at(ROUTES.COUNT, 10.0)) + Vector3(-14, 16, 14), host.ground(ROUTES.at(ROUTES.COUNT, 60.0))))
	# Orange: the chooser at the first stake, then the planted spur from above.
	await state({Q: {"step": 1, "n": 0.0, "v": V}}, [], {"lines": ["green"]})
	var leg: Vector2 = (ROUTES.ORANGE[1] - ROUTES.ORANGE[0]).normalized()
	await place(ROUTES.ORANGE[0] + leg * 6.0, leg)
	await until(func(): return mission.task_name == "blaze", 20)
	for i in 30: await physics_frame
	await place(ROUTES.ORANGE[1] - leg * 3.0, leg)
	await until(func(): return mission.hud.choosing(), 10)
	for i in 50: await physics_frame
	await shot("06-orange-choice-hud")
	mission.hud.wobble(); await frames(2)
	await shot("07-orange-choice-wobble")
	mission.task.on_choice("straight")
	mission.task.saved.planted = 3; mission.pop_post(3)
	await frames(20)
	await shot("08-orange-blazes-overview", look(host.ground(ROUTES.ORANGE[2]) + Vector3(18, 22, -16), host.ground(ROUTES.ORANGE[2]), 60.0))
	# Blue: the trishaw ride.
	await state({Q: {"step": 2, "n": 0.0, "v": V}}, [], {"lines": ["green", "orange"]})
	await place(ROUTES.BLUE[0] + Vector2(-2, -6), ROUTES.tangent(ROUTES.BLUE, 2.0))
	await until(func(): return mission.task_name == "trishaw", 20)
	task = mission.task
	await shot("09-blue-pickup-hud")
	await place(xz(task.passenger.global_position) + Vector2(-1.5, 0), (xz(task.passenger.global_position) - xz(rider.global_position)).normalized())
	await until(func(): return bool(task.saved.get("aboard", false)), 10)
	Input.action_press("move_forward", .6)
	for i in 150: await physics_frame
	task._speak("My doctor says get outside every day. Riding along counts as fresh air, doesn't it?", 8.0)
	for i in 20: await physics_frame
	Input.action_release("move_forward")
	print("B93_RENDER passenger offset ", rider.global_transform.affine_inverse() * task.passenger.global_position)
	await shot("10-blue-trishaw-ride")
	var side: Vector3 = rider.global_basis.x
	await shot("10b-blue-passenger-side", look(rider.global_position + side * 3.6 + Vector3.UP * 1.6 - rider.global_basis.z * 1.0, rider.global_position + Vector3.UP * 1.0 - rider.global_basis.z * .8, 50.0))
	var zone: Dictionary = ROUTES.SLOW_ZONES[0]
	var hit: float = float(ROUTES.project(ROUTES.BLUE, zone.at).s) - float(zone.radius) - 9.0
	await place(ROUTES.at(ROUTES.BLUE, hit), ROUTES.tangent(ROUTES.BLUE, hit))
	await shot("11-blue-slow-zone")
	# Gold: countdown, race strip, hoop and Calin's car.
	await state({Q: {"step": 3, "n": 0.0, "v": V}}, [], {"lines": ["green", "orange", "blue"]})
	rider.mode = "bike"
	await place(ROUTES.GOLD[0] + Vector2(-3, -2), ROUTES.tangent(ROUTES.GOLD, 2.0))
	await until(func(): return mission.task_name == "race" and mission.task.phase == "count", 20)
	await frames(10)
	await shot("12-gold-countdown")
	await until(func(): return mission.task.phase == "run", 10)
	var s: float = ROUTES.GOLD_CHECKPOINTS[0] * ROUTES.length(ROUTES.GOLD) - 22.0
	await place(ROUTES.at(ROUTES.GOLD, s), ROUTES.tangent(ROUTES.GOLD, s))
	mission.task._s = s; mission.task.race.rival = .31
	for i in 30: await physics_frame
	await shot("13-gold-race-hud")
	var car: Node3D = mission.task._car
	await place(xz(car.global_position) + Vector2(12, 8), (xz(car.global_position) - xz(rider.global_position)).normalized())
	await shot("14-gold-calin-car", look(car.global_position + Vector3(7, 4, 8), car.global_position + Vector3.UP))
	await finale()

# Finale: one talk at the board, both collaborators and the network flourish, then the standard reward panel.
func finale():
	await state({Q: {"step": 4, "n": 0.0, "v": V}}, [], {"lines": ["green", "orange", "blue", "gold"]})
	var calin: Node3D = content.npcs.calin_owens
	await place(xz(content.conversation_spot(calin, rider)), (xz(calin.global_position) - xz(content.conversation_spot(calin, rider))).normalized())
	content.open_talk("calin_owens")
	var victory = content.get("mission_complete")
	await until(func(): return is_instance_valid(victory) and victory.active(), 10)
	await frames(30)
	await shot("15-finale-victory-card")
	victory.dismiss()
	await until(func(): return host.cutscenes.active(), 20)
	for i in 200: await physics_frame
	await shot("16-finale-network-open")
	host.cutscenes._skip = true
	await until(func(): return is_instance_valid(host.lifestyle.panel) and host.lifestyle.panel.find_child("ReedyRidesButton", true, false) != null, 30)
	await frames(30)
	await shot("17-finale-reward-panel")
	print("B93_RENDER done ", shots.size())
	host.free(); await frames()
	quit()
