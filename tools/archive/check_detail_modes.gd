# P143 central bubble target rule: only actual transit or fast wheels contracts
# the local detail radius. A parked camera, bench or photo rider stays at 150 m.
extends SceneTree

const MAIN = preload("res://main.gd")

func _initialize() -> void:
	var cases := [
		["walk_camera_parked", "walk", 0.0, false, 150.0],
		["walk_on_foot", "walk", 1.5, false, 150.0],
		["slow_bike", "bike", 5.9, false, 150.0],
		["fast_bike", "bike", 6.0, false, 80.0],
		["fast_ebike", "ebike", 8.0, false, 80.0],
		["bus_passenger", "walk", 0.0, true, 80.0],
		["taxi_passenger", "walk", 0.0, true, 80.0],
		["plane", "plane", 0.0, false, 0.0],
		["jetpack", "jetpack", 0.0, false, 0.0],
	]
	var failures := 0
	for row in cases:
		var actual: float = MAIN.detail_target_for(row[1], row[2], row[3])
		var ok: bool = absf(actual - float(row[4])) < 0.001
		failures += int(not ok)
		print("DETAIL_MODE %s case=%s radius=%.0f expected=%.0f" % ["PASS" if ok else "FAIL", row[0], actual, row[4]])
	print("DETAIL_MODE_RESULT failures=%d cases=%d" % [failures, cases.size()])
	quit(0 if failures == 0 else 1)
