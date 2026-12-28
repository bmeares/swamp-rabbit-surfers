extends SceneTree
## tools/run_check.sh --fps --timeout=450 check_opening_walk -- --cam --quality=Basic
## Add --advance for the full dialogue, --resume to Continue before moving,
## --pad for the left stick, or --hard for Hard guidance.

var args := OS.get_cmdline_user_args()
var failures := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, what: String):
	if not ok: failures += 1
	print("OPENING ", "PASS " if ok else "FAIL ", what)

func xz(pos: Vector3) -> Vector2:
	return Vector2(pos.x, pos.z)

func ready_to_walk() -> bool:
	var deadline := Time.get_ticks_msec() + 200000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		var host := current_scene
		if not host or not host.cutscenes: continue
		var cs: Node = host.cutscenes
		if cs.active() and cs.phase in ["cards", "world"]:
			if "--advance" in args: cs.view.advanced.emit()
			else: cs.view.skipped.emit()
		if host.world_ready and not host.begin_pending and host.me() and not cs.active():
			for i in Engine.physics_ticks_per_second: await physics_frame
			return true
	return false

func run():
	for path in ["user://save.json", "user://slots.json", "user://slot_1.json"]:
		if FileAccess.file_exists(path):
			printerr("Use tools/run_check.sh with an empty data directory.")
			quit(2)
			return
	var host: Node = load("res://main.tscn").instantiate()
	root.add_child(host)
	current_scene = host
	for i in 3: await process_frame
	current_scene.menus.start_new_game(1, "story", 2 if "--hard" in args else 0, {})
	if not await ready_to_walk():
		check(false, "Story reached the handoff")
		quit(1)
		return
	var first_yaw: float = current_scene.me().rotation.y
	check("opening" in current_scene.cutscenes.played, "played the opening")
	if "--resume" in args:
		current_scene.to_title()
		await process_frame
		current_scene.menus._continue_game()
		if not await ready_to_walk():
			check(false, "Continue loaded the ride")
			quit(1)
			return
		check("opening" not in current_scene.cutscenes.played, "Continue avoids replaying the opening")
		check(absf(angle_difference(current_scene.me().rotation.y, first_yaw)) < 0.01, "Continue kept the opening heading")
	await walk(current_scene)
	current_scene.queue_free()
	for i in 4: await process_frame
	print("OPENING failures=", failures)
	quit(int(failures > 0))

func forward(down: bool):
	if "--pad" in args:
		var stick := InputEventJoypadMotion.new()
		stick.axis = JOY_AXIS_LEFT_Y
		stick.axis_value = -1.0 if down else 0.0
		Input.parse_input_event(stick)
	else:
		var key := InputEventKey.new()
		key.physical_keycode = KEY_W
		key.keycode = KEY_W
		key.pressed = down
		Input.parse_input_event(key)
	Input.flush_buffered_events()

func walk(host: Node):
	var p: CharacterBody3D = host.me()
	var world := host.get_node("World")
	var guide: Node = host.lifestyle.guide
	var first_ride = host.content.FIRST_RIDE
	var start := p.global_position
	var at := xz(start)
	var ahead := -xz(p.global_basis.z)
	check(at.distance_to(host.STORY_START) < 0.1 and p.mode == "walk" and not p.parked, "on foot at the opening corner")
	var pickup: bool = host.save.get("quests", {}).has(first_ride.QUEST) and not first_ride.bike_lent(host.save)
	check(pickup, "Mike still has the pizza")
	check(not root.get_node("Crowd").exclusion_zones().has("cutscene"), "released the cutscene crowd exclusion")
	if not pickup: return
	check(guide.road_arrows.visible and not guide.arrows.is_empty(), "the blue arrows are visible")
	if not guide.arrows.is_empty():
		var delta := absf(rad_to_deg(ahead.angle_to(xz(guide.arrows[0].pos) - at)))
		check(delta < 15.0, "first arrow %.2f degrees ahead" % delta)
	var trees: PackedInt32Array = world.trees_near(at, 12.0)
	var nearest := INF
	var rise := 0.0
	var slowest := INF
	var fastest := 0.0
	var safe := true
	var distance := 0.0
	var last := at
	var hz := Engine.physics_ticks_per_second
	forward(true)
	check(Input.get_action_strength("move_forward") > 0.99, "left stick up" if "--pad" in args else "W held")
	for i in 3 * hz:
		await physics_frame
		var here := xz(p.global_position)
		distance = here.distance_to(at)
		for id in trees: nearest = minf(nearest, here.distance_to(world.tree_spots[id]))
		rise = maxf(rise, absf(p.global_position.y - start.y))
		var speed := here.distance_to(last) * hz
		if i > hz * 0.5: slowest = minf(slowest, speed)
		fastest = maxf(fastest, speed)
		if p.knock_t > 0.0 or (distance <= 10.0 and world.in_carriageway(here)): safe = false
		last = here
		if distance >= 10.2: break
	forward(false)
	check(distance >= 10.0 and rise < 0.5, "%.2f m walked with %.2f m of height change" % [distance, rise])
	check(slowest > 3.0 and fastest < 6.0, "steady walking speed after acceleration (%.2f–%.2f m/s)" % [slowest, fastest])
	check(safe, "no knockdown and outside traffic lanes for the first 10 m")
	check(nearest > 1.0 and nearest < 2.0, "passed the street tree at %.2f m" % nearest)
	var oven := xz(host.content.quest_destination(first_ride.QUEST))
	var gain := at.distance_to(oven) - last.distance_to(oven)
	check(gain > 9.0, "%.2f m closer to Mike" % gain)
