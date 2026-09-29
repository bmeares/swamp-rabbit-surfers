extends SceneTree

const WORLD := preload("res://world/world_builder.gd")

func _initialize() -> void:
	var world := WORLD.new()
	world._later.clear()
	world._built.clear()
	world._glbs.clear()
	world.dt_tiles.clear()
	for _i in 10:
		world.stream([Vector2(12.0, 24.0)])
	var stationary_plans: int = int(world.stream_plan_metrics.replans)
	var stationary_candidates: int = int(world.stream_plan_metrics.candidate_checks)
	world.stream([Vector2(100.0, 24.0)]) # same 128 m planning cell
	var same_cell_plans: int = int(world.stream_plan_metrics.replans)
	var same_cell_candidates: int = int(world.stream_plan_metrics.candidate_checks)
	world.stream([Vector2(140.0, 24.0)]) # crossed the 128 m planning boundary
	var moved_plans: int = int(world.stream_plan_metrics.replans)
	world.stream([Vector2(140.0, 24.0)], -1.0) # explicit sync requests still force replanning
	var forced_plans: int = int(world.stream_plan_metrics.replans)
	assert(stationary_plans == 1, "stationary focus plans once")
	assert(same_cell_plans == 1 and stationary_candidates == same_cell_candidates, "same planning cell reuses queue")
	assert(moved_plans == 2, "focus movement across a cell replans")
	assert(forced_plans == 3, "synchronous callers force a fresh plan")
	var m: Dictionary = world.stream_plan_metrics
	print("STREAM_REPLAN_PASS calls=%d plans=%d skips=%d candidates=%d" % [int(m.calls), int(m.replans), int(m.skips), int(m.candidate_checks)])
	world.free()
	quit()
