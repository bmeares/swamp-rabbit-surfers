extends SceneTree
var failures := 0
func _initialize(): call_deferred("run")
func check(ok: bool, label: String):
	print("STREAM_BUDGET ", "PASS " if ok else "FAIL ", label)
	if not ok: failures += 1
func run():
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
	Engine.max_fps = cap
	world.free()
	quit(1 if failures else 0)
