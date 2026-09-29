# Focused live movement check for the Low/High sidewalk turn and furniture fix.
extends SceneTree

const GEO = preload("res://crowd/geo.gd")
const CROWD = preload("res://crowd/crowd.gd")

class Stub extends Node3D:
	func ground(xz: Vector2, _under := false, _lift := true) -> Vector3:
		return Vector3(xz.x, 0.0, xz.y)

func _initialize():
	call_deferred("run")

func run():
	var ticks := 30
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--ticks="): ticks = int(arg.trim_prefix("--ticks="))
	Engine.physics_ticks_per_second = ticks
	var c: Node3D = CROWD.new()
	var m := Stub.new()
	root.add_child(m)
	root.add_child(c)
	c.main = m
	c.lines = {"sidewalk": [
		GEO.line(PackedVector2Array([Vector2(-20, 0), Vector2(0, 0)])),
		GEO.line(PackedVector2Array([Vector2(0, 0), Vector2(20, 0)]))]}
	c.grid = {"sidewalk": c._index(c.lines.sidewalk)}
	c.furniture_grid = {c._cell(Vector2(5, 0.35)): [[Vector2(5, 0.35), 0.15]]}
	var a: Dictionary = c._agent("ped", "sidewalk", Vector2(-5, -0.35))
	a.kind = "sidewalk"; a.li = 0; a.s = 15.0; a.dir = 1; a.v0 = 1.3; a.v = 1.3; a.lane = 0.35
	a.xz = GEO.at(c.lines.sidewalk[0], a.s) + GEO.right(Vector2.RIGHT) * a.lane
	a.yaw = GEO.yaw(Vector2.RIGHT)
	var prior: Vector2 = a.xz
	var prior_yaw: float = a.yaw
	var max_step := 0.0
	var max_yaw := 0.0
	var min_clear := INF
	var switched := false
	var turned := false
	for i in 25 * ticks:
		c._move_line(a, [], 1.0 / float(ticks), Vector2(999, 999))
		max_step = maxf(max_step, a.xz.distance_to(prior))
		max_yaw = maxf(max_yaw, absf(wrapf(a.yaw - prior_yaw, -PI, PI)))
		if a.xz.x > 3.0 and a.xz.x < 7.0:
			min_clear = minf(min_clear, a.xz.distance_to(Vector2(5, 0.35)) - 0.15 - 0.2)
		switched = switched or a.li == 1
		turned = turned or a.turn_left > 0.0
		prior = a.xz; prior_yaw = a.yaw
	var good := switched and turned and max_step < 0.3 and max_yaw < 0.35 and min_clear >= 0.39
	print("CROWD_ROUTE %s ticks=%d connected=%s dead_end_turn=%s max_step=%.3f max_yaw=%.3f furniture_gap=%.3f" % [
		"PASS" if good else "FAIL", ticks, switched, turned, max_step, max_yaw, min_clear])
	quit(0 if good else 1)
