# b33: the road guidance arrows stay calm (Bennett: "the blue direction arrows keep glitching and moving, fix them to
# be smooth and calm"). Drives ui/mission_guide.gd's arrow tick and content/road_guidance.gd with a moving player
# (walk with a sideways wobble, a fast ride, a detour off the route and back) at 60 fps, against a stub ground, and
# checks frame to frame: an arrow on an unchanged route never moves or turns, any glide after a re-route is bounded per
# frame, opacity only fades (no pops), and the route is not re-solved while the player stays on it (no flip-flop).
# Headless: XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s ../tools/check_b33_guide.gd
extends SceneTree

class StubMain extends Node:
	func ground(xz: Vector2, _under := false, _lift := true, _near_y := NAN) -> Vector3:
		return Vector3(xz.x, 3.0 * sin(xz.x * 0.01) + 2.0 * cos(xz.y * 0.013), xz.y)

var fails := 0
func check(ok: bool, what: String):
	print(("PASS " if ok else "FAIL ") + what)
	if not ok: fails += 1

func _initialize():
	var stub := StubMain.new()
	root.add_child(stub)
	var guide = load("res://ui/mission_guide.gd").new()
	guide.main = stub
	guide._build_road_arrows()
	var road = guide.road
	var start := Vector2(36, -210)
	var goal := Vector2(-321, 905)
	guide.target = Vector3(goal.x, 0, goal.y)
	for i in 600:
		road.update(start, goal, 0.016)
		if road.ready: break
		await process_frame
	check(road.ready and road.path.size() > 2, "route solved (%d nodes, %.0f m)" % [road.path.size(), road.length()])
	await process_frame  # the deferred add_child of the arrows
	var dt := 1.0 / 60.0
	var t := 0.0
	var s: float = road.progress
	var prev := {}  # arrow dict -> [pos, rot, a]
	var stats := {"still_max": 0.0, "turn_max": 0.0, "glide_max": 0.0, "alpha_step_max": 0.0, "frames": 0, "shown_max": 0}
	# [name, speed along the route m/s, sideways offset to reach m, seconds]: the detour walks 45 m off and waits there
	var phases := [["walk", 6.0, 0.0, 28.0], ["ride", 18.0, 0.0, 12.0], ["detour", 0.0, 45.0, 9.0], ["back", 6.0, 0.0, 12.0],
		["wrong_turn", 2.0, 160.0, 20.0], ["onward", 8.0, 0.0, 20.0]]
	var vers := []
	var off := 0.0
	var pos := Vector2.INF
	for ph in phases:
		var v0: int = road.reroutes
		var n := int(ph[3] / dt)
		var took_new := false
		for f in n:
			t += dt
			s += ph[1] * dt
			var smp: Array = road.sample(s, 0.0)
			var side: Vector2 = (smp[1] as Vector2).orthogonal()
			off = move_toward(off, 0.0 if took_new else ph[2], 12.0 * dt)  # step off the route (and back) at a jog
			var want_at: Vector2 = smp[0] + side * (off + 3.0 * sin(t * 0.7))
			pos = want_at if pos == Vector2.INF else pos.move_toward(want_at, 25.0 * dt)  # the player never teleports
			var at := pos
			var ver_before: int = road.version
			road.update(at, goal, dt)
			guide._tick_arrows(dt, at)
			var rerouted: bool = road.version != ver_before
			if rerouted:  # the player takes the new route from where they stand
				s = road.progress
				off = 0.0
				took_new = true
			var cur := {}
			for ar in guide.arrows:
				var a3: Vector3 = ar.pos
				var q: Quaternion = ar.rot
				if prev.has(ar.id):
					var p0: Array = prev[ar.id]
					var dp: float = a3.distance_to(p0[0])
					var dang: float = q.angle_to(p0[1])
					stats.alpha_step_max = maxf(stats.alpha_step_max, absf(float(ar.a) - float(p0[2])))
					if ar.ver == p0[3] and not rerouted and (p0[0] as Vector3).distance_to(p0[4]) < 1e-3:  # was settled
						stats.still_max = maxf(stats.still_max, dp)
						stats.turn_max = maxf(stats.turn_max, dang)
					else:
						stats.glide_max = maxf(stats.glide_max, dp)
				cur[ar.id] = [a3, q, float(ar.a), ar.ver, ar.tpos]
			prev = cur
			stats.frames += 1
			stats.shown_max = maxi(stats.shown_max, guide.road_arrows.multimesh.visible_instance_count)
			if rerouted: vers.append([ph[0], snappedf(t, 0.01)])
		print("B33 GUIDE phase %s: reroutes %d, progress %.0f / %.0f m, off route %.1f m, arrows %d" % [ph[0], road.reroutes - v0, road.progress, road.length(), road.off_route, guide.road_arrows.multimesh.visible_instance_count])
		if ph[0] == "wrong_turn":
			check(road.reroutes - v0 <= 2, "a wrong turn re-solves the route at most twice (%d)" % (road.reroutes - v0))
		if ph[0] in ["walk", "ride", "back", "onward"]:
			check(road.reroutes == v0, "%s on the route (sideways wobble 3 m): no re-route" % ph[0])
	print("B33 GUIDE stats ", stats, " reroutes at ", vers)
	check(stats.still_max < 0.001, "an arrow on an unchanged route never moves (max %.4f m/frame)" % stats.still_max)
	check(stats.turn_max < 0.003, "an arrow on an unchanged route never turns (max %.4f rad/frame, float noise)" % stats.turn_max)
	check(stats.glide_max < 0.8, "re-route glides bounded (max %.2f m/frame)" % stats.glide_max)
	check(stats.alpha_step_max <= 1.8 * dt + 1e-4, "arrows fade, never pop (max opacity step %.3f/frame)" % stats.alpha_step_max)
	check(stats.shown_max >= 6, "arrows shown along the route (max %d)" % stats.shown_max)
	check(road.reroutes <= 4, "route not flip-flopping (%d solves in total incl. the first)" % road.reroutes)

	# Regression: goal at a different elevation than the route end (e.g. Furman bell tower / Falls overlook)
	# must still latch Final approach when the rider reaches the route end at route-end height.
	road.path = PackedVector2Array([Vector2(0.0, 0.0), Vector2(40.0, 0.0), Vector2(80.0, 0.0)])
	road.path_ids = PackedInt64Array([0, 1, 2])
	road.cum = PackedFloat32Array([0.0, 40.0, 80.0])
	road._path_y = PackedFloat32Array([10.0, 10.0, 10.0])
	road.destination = Vector2(200.0, 0.0)
	road._goal_y = 22.0
	road.current_index = 1
	road.lawn = false
	road._final = false
	var hi_aim: Vector2 = road.update(Vector2(78.0, 0.0), Vector2(200.0, 0.0), 0.016, 10.2, 22.0)
	check(road._final and hi_aim.distance_to(Vector2(200.0, 0.0)) < 0.1, "elevated goal past route end latches final approach when rider is at route-end height")

	# Regression: South Main bridge rider (7.3 m above an underpass route end) must NOT prematurely latch final approach.
	road.current_index = 1
	road._final = false
	road._path_y = PackedFloat32Array([9.2, 9.2, 1.9])
	road.destination = Vector2(85.0, 0.0)
	road._goal_y = 1.9
	var bridge_aim: Vector2 = road.update(Vector2(78.0, 0.0), Vector2(85.0, 0.0), 0.016, 9.2, 1.9)
	check(not road._final and bridge_aim.distance_to(Vector2(85.0, 0.0)) > 1.0, "rider 7.3 m above route end does not prematurely latch final approach")

	# Regression: sloped lawn paths skip vertical rejection so progress does not snap backward.
	road.path = PackedVector2Array([Vector2(0.0, 0.0), Vector2(20.0, 0.0), Vector2(40.0, 0.0)])
	road.path_ids = PackedInt64Array()
	road.cum = PackedFloat32Array([0.0, 20.0, 40.0])
	road._path_y = PackedFloat32Array([0.0, 6.0, 12.0])
	road.lawn = true
	road.current_index = 1
	road._project(Vector2(30.0, 0.0), false, 0.0)
	check(road.current_index == 1 and road.progress >= 29.0, "sloped lawn path keeps forward progress without height rejection")

	# Regression: long straightened lawn shortcut (> 40 m segment + right-angle turn) must advance past the corner cleanly.
	road.path = PackedVector2Array([Vector2(0.0, 0.0), Vector2(90.0, 0.0), Vector2(90.0, 60.0)])
	road.path_ids = PackedInt64Array()
	road.cum = PackedFloat32Array([0.0, 90.0, 150.0])
	road._path_y = PackedFloat32Array([0.0, 0.0, 0.0])
	road.lawn = true
	road.current_index = 0
	road.progress = 85.0
	var corner_ok := true
	for past in [2.0, 5.0, 10.0, 15.0]:
		road._project(Vector2(90.0, past), false, 0.0)
		if road.current_index != 1 or absf(road.progress - (90.0 + past)) > 0.5:
			corner_ok = false
	check(corner_ok, "long (>40 m) lawn shortcut advances cleanly past right-angle corner without stalling")

	# Regression: Japanese Dogwood Lane under South Main bridge resolves with under-bridge height & chevron flag.
	var jdl_id: int = road.names.find("Japanese Dogwood Lane")
	var jdl_pt := -1
	for pid in road._under_pts:
		if (road.points[pid] as Vector2).distance_to(Vector2(-3.5, -72.3)) < 25.0:
			jdl_pt = pid
			break
	check(jdl_id >= 0 and road._under_ids.has(jdl_id) and jdl_pt >= 0,
		"Japanese Dogwood Lane under South Main bridge is flagged for under-bridge height resolution")

	guide.road.shutdown()
	guide.road_arrows.queue_free()
	guide.free()
	print("B33 GUIDE %s (%d fails)" % ["OK" if fails == 0 else "FAILED", fails])
	quit(1 if fails else 0)
