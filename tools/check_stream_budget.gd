extends SceneTree
var failures := 0
func _initialize(): call_deferred("run")
func check(ok: bool, label: String):
	print("STREAM_BUDGET ", "PASS " if ok else "FAIL ", label)
	if not ok: failures += 1
func run():
	var quiet: GDScript = load("res://world/quiet.gd")
	quiet.off = true  # the plain allowance first, without the split into quiet and busy pictures
	var world: Node = load("res://../tools/stream_budget_fixture.gd").new()
	world._boot_complete = true
	world._stream_t = 999.0
	world._lobby_t = 999.0
	var cap := Engine.max_fps
	Engine.max_fps = 120
	world._hurry_left = 1
	world._process(0.0)
	check(world.received > 3.0 and world.received <= 4.0, "production urgent frame offers tiles the unused 4 ms shared allowance")
	world._hurry_left = 0
	world._process(0.0)
	check(world.received > 0.0 and world.received <= 2.0, "normal 120 fps streaming retains its 2 ms frame cap")
	world._hurry_left = 1
	check(is_equal_approx(world._tile_pump_allowance(1.25), 1.25), "maintenance consuming the frame reduces urgent tile work to its actual remainder")
	check(is_zero_approx(world._tile_pump_allowance(-0.25)), "spent frame allowance never requests extra tile work")
	world._hurry_left = 0
	Engine.max_fps = 60
	world._process(0.0)
	check(is_equal_approx(world.received, 2.0), "normal 60 fps tile work retains its original 2 ms request")
	world.pump_budget_ms = 24.0
	world._hurry_left = 1
	check(is_equal_approx(world._tile_pump_allowance(19.5), 19.5), "covered loading screens retain their larger explicit allowance")
	# A picture that carries a step of the world leaves most tile work to the next one without a step.
	quiet.off = false
	world.pump_budget_ms = world.STREAM_BUDGET_MS
	world._hurry_left = 1
	quiet._frame = Engine.get_process_frames(); quiet._quiet = true; quiet._run = 0; quiet._calm = 0.5
	var calm: float = world._stream_frame_budget(0.01)
	quiet._quiet = false; quiet._run = 1
	var busy: float = world._stream_frame_budget(0.01)
	check(calm > 5.0 and calm <= 8.0 and busy > 1.0 and busy < 2.5 and is_equal_approx(calm + busy, 8.0), "quiet pictures take %.1f ms of tile work, pictures with a step %.1f ms" % [calm, busy])
	quiet._calm = 0.0
	check(is_equal_approx(world._stream_frame_budget(0.01), 4.0), "at 30 pictures a second every picture keeps the usual 4 ms")
	quiet._calm = 0.5; quiet._run = 1
	check(not quiet.due(-0.01) and quiet.due(-0.2) and not quiet.due(0.1), "work that is due waits for a quiet picture, but not for long")
	world.pump_budget_ms = 24.0
	check(is_equal_approx(world._stream_frame_budget(0.01), 24.0), "loading screens are not split")
	Engine.max_fps = cap
	world.free()
	quit(1 if failures else 0)
