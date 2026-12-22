# Greenlink bus boarding and collision maths (content.gd bus_at / bus_dist / bus_footprints, player.gd _bus_box_out), on
# stub buses (no world): a point is beside a stopped bus within BUS_BOARD_R of its footprint edge, never boards a moving
# bus, and a rider circle inside the 2.6 x 12 m footprint is pushed out through the nearest side.
# The E key hook (content._process_body -> bus_key) needs the whole game; see check_activities.gd's bus block for the ride.
# Run: godot --headless --path game -s ../tools/check_bus.gd
extends SceneTree



var bad := 0

func ok(name: String, pass_: bool, info: String):
	print("%-9s %s  %s" % [name, "ok  " if pass_ else "FAIL", info])
	bad += int(not pass_)

func _initialize():
	var PLAYER = load("res://player/player.gd")
	var c: Node = load("res://content/content.gd").new()  # not in the tree: no _ready, only the functions
	var n := Node3D.new()
	root.add_child(n)
	await process_frame
	n.position = Vector3(100, 0, -50)
	n.rotation.y = deg_to_rad(30.0)  # heading: local -Z faces (-sin, -cos)
	var b := {"node": n, "pause": 5.0, "route": {"id": "1", "stops": [[0.0, "x"]]}, "s": 0.0, "cum": [100.0], "stop_xz": []}
	c.buses = [b]
	var side: Vector3 = n.global_transform * Vector3(1.3 + 3.0, 0.5, -3.0)  # 3 m off the door side
	var far: Vector3 = n.global_transform * Vector3(1.3 + 9.0, 0.5, 0.0)
	var inside: Vector3 = n.global_transform * Vector3(0.2, 0.5, 2.0)
	ok("under", c.bus_at(side - Vector3.UP * 6.) == null, "never board from a trail under a street bridge")
	var d_side: float = c.bus_dist(b, side)
	ok("dist", absf(d_side - 3.0) < 0.01 and c.bus_dist(b, inside) == 0.0, "3 m off the door side reads %.2f m, inside reads %.2f" % [d_side, c.bus_dist(b, inside)])
	ok("bus_at", c.bus_at(side) == b and c.bus_at(far) == null, "beside a stopped bus boards it, 9 m off does not")
	b.pause = 0.0
	ok("moving", c.bus_at(side) == null, "a moving bus cannot be boarded")
	var fp: Array = c.bus_footprints(Vector2(side.x, side.z), 0.5)
	ok("footprint", fp.size() == 1 and fp[0][2] == c.BUS_HALF and absf(fp[0][1] - n.rotation.y) < 1e-5 and c.bus_footprints(Vector2(0, 0), 0.5).is_empty(), "%d footprint(s) near, none 100 m away" % fp.size())
	# the rider circle (r 0.35) inside the footprint, then just touching it: pushed clear, out through the nearest side
	var worst := 0.0
	var pushed := true
	for pt in [Vector3(0.0, 0, 0.0), Vector3(1.0, 0, 3.0), Vector3(-1.0, 0, -5.5), Vector3(0.0, 0, 5.9), Vector3(1.25, 0, 0.0)]:
		var w: Vector3 = n.global_transform * pt
		var here := Vector2(w.x, w.z)
		var out: Vector2 = PLAYER._bus_box_out(here, 0.35, Vector2(n.position.x, n.position.z), n.rotation.y, c.BUS_HALF)
		var moved := here + out
		var after: Vector3 = Vector3(moved.x, 0.5, moved.y)
		var dd: float = c.bus_dist(b, after)
		worst = maxf(worst, dd)
		pushed = pushed and out != Vector2.ZERO and dd >= 0.35 - 0.01
	ok("push_out", pushed, "5 rider positions inside the bus end 0.35 m or more outside its footprint (largest %.2f m)" % worst)
	var free: Vector2 = PLAYER._bus_box_out(Vector2(side.x, side.z), 0.35, Vector2(n.position.x, n.position.z), n.rotation.y, c.BUS_HALF)
	ok("clear", free == Vector2.ZERO, "no push 3 m from the bus")
	print("CHECK ", "FAIL" if bad > 0 else "PASS")
	quit(1 if bad > 0 else 0)
