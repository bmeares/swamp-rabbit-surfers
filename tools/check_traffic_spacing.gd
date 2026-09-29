# traffic.gd unit checks that need no world: the Intelligent Driver Model braking term and the spawn gap.
# The full 120 s run (overlaps, stand-stills, speed, cost) is tools/check_traffic.gd.
# Run: godot --headless --path game -s ../tools/check_traffic_spacing.gd
extends SceneTree

const GEO = preload("res://crowd/geo.gd")

func _initialize() -> void:
	var traffic: Node = load("res://crowd/traffic.gd").new()
	# braking term: nothing far behind a leader, stronger the closer, stronger when closing on it than when it pulls away
	var far: float = traffic.idm_int(10.0, 120.0, 0.0, 2.0, 1.2)
	var near: float = traffic.idm_int(10.0, 8.0, 0.0, 2.0, 1.2)
	var closing: float = traffic.idm_int(10.0, 8.0, 5.0, 2.0, 1.2)
	var opening: float = traffic.idm_int(10.0, 8.0, -3.0, 2.0, 1.2)
	var stopped: float = traffic.idm_int(0.0, 2.0, 0.0, 2.0, 1.2)  # standstill at exactly s0: the free-road push (A) is cancelled
	# spawns: one lane of a road takes at most one car per SPAWN_GAP, whatever the direction rolled
	traffic.roads = [{"line": GEO.line([[0.0, 0.0], [200.0, 0.0]]), "cls": "tertiary", "main": false, "art": false, "down": false}]
	traffic.inter = {0: PackedFloat32Array()}
	traffic.rng.seed = 3
	var made := 0
	for i in 40:
		if traffic._spawn(0, 100.0 + float(i % 5), Vector2(100.0, 0.0)):
			made += 1
	var per_lane_ok := true
	for a in traffic.cars:
		for b in traffic.cars:
			if not is_same(a, b) and a.dir == b.dir and absf(a.s - b.s) < traffic.SPAWN_GAP:
				per_lane_ok = false
	var end_refused: bool = not traffic._spawn(0, 195.0, Vector2(195.0, 0.0)) or traffic.cars.back().dir < 0
	var ok: bool = far < 0.05 and near > far and closing > near and opening < near and absf(stopped - traffic.IDM_A) < 0.01 and made >= 1 and made <= 2 and per_lane_ok and end_refused
	print("TRAFFIC_SPACING %s idm far=%.3f near=%.2f closing=%.2f opening=%.2f standstill=%.2f spawns=%d/40 lane-gap=%s" % ["PASS" if ok else "FAIL", far, near, closing, opening, stopped, made, per_lane_ok])
	traffic.free()
	quit(0 if ok else 1)
