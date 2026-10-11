extends SceneTree
# b52 (Bennett: "passing pedestrians on the right, the NPCs move in front of the player"): a sidewalk walker steps away
# from a rider's predicted line (crowd.gd _yield_riders), keeps right when the rider comes straight at it, never steps
# back across the rider's line, and keeps >= 0.8 m of separation. Unit-level: a straight 200 m sidewalk, no world.
# Run: XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s res://../tools/check_b52_crowd_avoid.gd
const GEO := preload("res://crowd/geo.gd")
var failures := 0
func check(ok: bool, label: String):
	print("AVOID ", "PASS " if ok else "FAIL ", label)
	failures += int(not ok)

func _initialize(): call_deferred("run")

func walker(c: Node) -> Dictionary:
	return {"id": 1, "type": "ped", "cat": "sidewalk", "kind": "sidewalk", "li": 0, "s": 60.0, "dir": 1, "v0": 1.4, "v": 1.4,
		"lane": 0.35, "shift": 0.0, "pause": 0.0, "cross": -1.0, "xz": Vector2(0.35, -60.0), "yaw": 0.0, "aside": 0.0,
		"aside_dir": 0, "turn_left": 0.0, "corner_left": 0.0, "corner_from": Vector2.ZERO, "furniture_off": 0.0, "rang": {},
		"hold": "", "t": 3.0, "coast": false, "cxs": PackedFloat32Array(), "dead": false}

# The walker heads north (-z) along x = 0 at lane +0.35 (right = +x). The rider rides a straight line x = rx at speed v
# (v < 0: northbound from behind, v > 0: southbound head-on), starting `gap` m away along the walk.
func run_case(c: Node, label: String, rx_off: float, v: float, expect_side: int):
	var a := walker(c)
	var dt := 1.0 / 60.0
	var rx: float = a.xz.x + rx_off
	var rz: float = a.xz.y - 22.0 if v > 0.0 else a.xz.y + 22.0
	var start_side := signf(a.xz.x - rx)
	var min_d := INF
	var crossed := false
	var x0: float = a.xz.x
	var x_ext := x0
	for i in 60 * 6:
		c._rp = PackedVector2Array([Vector2(rx, rz)])
		c._rv = PackedVector2Array([Vector2(0.0, v)])
		c._move_line(a, [], dt, Vector2(rx, rz), false)
		rz += v * dt
		var d: float = a.xz.distance_to(Vector2(rx, rz))
		min_d = minf(min_d, d)
		if absf(a.xz.y - rz) < 3.0 and start_side != 0.0 and signf(a.xz.x - rx) != start_side: crossed = true
		if absf(a.xz.y - rz) < 3.0 and absf(a.xz.x - x0) > absf(x_ext - x0): x_ext = a.xz.x
	var moved := x_ext - x0
	print("AVOID   %s: min sep %.2f m, lateral move %+.2f m (rider line x=%.2f)" % [label, min_d, moved, rx])
	check(min_d > 0.8, label + ": separation stays above 0.8 m")
	check(not crossed, label + ": never crosses the rider's line")
	check(moved * expect_side > 0.15, label + ": eases to the side away from the rider")

func run():
	var c: Node = load("res://crowd/crowd.gd").new()
	c.main = Node.new()
	c.lines = {"sidewalk": [GEO.line([Vector2(0, 0), Vector2(0, -200)])]}
	c.enabled = false
	root.add_child(c.main)
	root.add_child(c)
	await process_frame
	var bike := 7.0
	run_case(c, "head-on, rider passes on its right", 0.6, bike, -1)
	run_case(c, "head-on, rider passes on its left", -0.6, bike, 1)
	run_case(c, "head-on, straight at it", 0.0, bike, 1)
	run_case(c, "overtaken on its right", 0.6, -bike, -1)
	run_case(c, "overtaken on its left", -0.6, -bike, 1)
	run_case(c, "skates head-on on its right", 0.4, 4.0, -1)
	print("AVOID ", "OK" if failures == 0 else "FAILED %d" % failures)
	quit(1 if failures else 0)
