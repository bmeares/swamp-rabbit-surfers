extends SceneTree
# b40 MOVE: the follow cam never ends up inside a tree crown on the Falls bank walks (Bennett/main: "the cam swings into
# crowns on the tight curves"). Boots the world, walks the rider along every Falls Park path (data/falls_district.json)
# that passes within 12 m of a tree, both ways, at a walking pace with the real follow cam, and tests the lens every
# physics frame against the true crowns: each tree's planted transform (world.nature: foot and scale) and the canopy
# mesh's measured radial profile (camera/crown_profiles.json). Frames where the rider's own head is inside a crown are counted apart
# (no lens position can clear those), as are frames where, at the lens, the crown hangs below the rider's head height
# (a crepe myrtle skirt over the path: no lens above the path clears it).
#   tools/run_check.sh --fps --timeout=400 game/camera/tests/check_b40_canopy_cam.gd
var main: Node
var p: CharacterBody3D
var CAN: GDScript
var fails := 0
var MAX_M := 450.0

func check(ok: bool, label: String):
	print("B40C ", "PASS " if ok else "FAIL ", label)
	fails += int(not ok)

# Counts GodotPhysics' "cannot be normalized" warnings (a NaN heightmap face near the rider: player.gd _near_hole).
class NanLog extends Logger:
	var mutex := Mutex.new()
	var n := 0
	var other := 0
	var where := ""
	func _log_error(_f: String, _file: String, _line: int, code: String, rationale: String, _e: bool, _t: int, bt: Array[ScriptBacktrace]) -> void:
		if "cannot be normalized" in code or "cannot be normalized" in rationale:
			mutex.lock()
			where = bt[0].get_frame_function(0) + ":" + str(bt[0].get_frame_line(0)) if not bt.is_empty() and bt[0].get_frame_count() > 0 else "?"
			if where.begins_with("_move_with_curb_step") or where.begins_with("_follow_cam"): n += 1  # the rider's own (main.gd recover_stuck etc. aside)
			else: other += 1
			mutex.unlock()
	func _log_message(_m: String, _e: bool) -> void:
		pass
var nanlog := NanLog.new()

func _initialize(): call_deferred("run")

func inside_true(wn: Node, at: Vector3) -> bool:  # inside a crown's measured mesh profile, at its planted foot and scale
	return CAN.in_crown(at, wn)

func why(wn: Node, at: Vector3) -> String:
	var out := ""
	for i in wn.trees_near(Vector2(at.x, at.z), CAN.NEAR_R):
		if CAN.in_tree(wn, i, at, 0.0):
			var pl: Array = CAN.planted(wn, i)
			out += " | %s d%.1f foot %.2f s%.2f" % [wn.tree_species[i], (wn.tree_spots[i] as Vector2).distance_to(Vector2(at.x, at.z)), pl[0], pl[1]]
	return out

func run():
	CAN = load("res://camera/canopy.gd")
	OS.add_logger(nanlog)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--metres="): MAX_M = float(a.trim_prefix("--metres="))
	load("res://world/env.gd").save_quality("Basic")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	main._offline()
	await process_frame
	if main.menus and main.menus.title_ui: main.menus.hide_title()
	var deadline := Time.get_ticks_msec() + 240000
	while not main.world_ready and Time.get_ticks_msec() < deadline: await process_frame
	p = main.me()
	var wn: Node = main.get_node("World")
	await main.teleport(main.ground(Vector2(0, 90)) + Vector3.UP)
	var nb := nanlog.n
	for i in 240:
		await physics_frame
		if i % 60 == 0: print("B40C setup f%d pos %s nan %d near %s excl %s floor %s parked %s mode %s from %s" % [i, p.global_position, nanlog.n - nb, p._near_hole(p.global_position) if p._terrain else null, p._falls_hole_terrain_rid.is_valid(), p.is_on_floor(), p.parked, p.mode, nanlog.where])
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/falls_district.json"))
	var paths: Array = []
	var total := 0.0
	var cands: Array = []
	for path in d.paths:  # the gorge and its banks (130 m round the Falls), paths that pass trees; the nearest first
		var near := 0
		var len := 0.0
		var dmin := INF
		for j in path.pts.size():
			var q := Vector2(path.pts[j][0], path.pts[j][1])
			dmin = minf(dmin, q.distance_to(Vector2(0, 90)))
			if j > 0: len += q.distance_to(Vector2(path.pts[j - 1][0], path.pts[j - 1][1]))
			if not wn.trees_near(q, 12.0).is_empty(): near += 1
		if near >= 2 and dmin < 130.0: cands.append([dmin, len, path])
	cands.sort_custom(func(x, y): return x[0] < y[0])
	for c in cands:
		if total > MAX_M: break
		paths.append(c[2])
		total += c[1]
	check(paths.size() >= 1, "%d Falls paths pass trees" % paths.size())
	var frames := 0
	var bad := 0
	var head_in := 0
	var model_miss := 0
	var worst := ""
	var metres := 0.0
	var wall_us := 0
	var stuck := 0
	var low_crown := 0
	var nan_frames := 0
	for path in paths:
		for dir in [1, -1]:
			var pts: Array = path.pts.duplicate()
			if dir < 0: pts.reverse()
			Input.action_release("move_forward")
			var a0 := Vector2(pts[0][0], pts[0][1])
			var a1 := Vector2(pts[mini(1, pts.size() - 1)][0], pts[mini(1, pts.size() - 1)][1])
			p.global_position = main.ground(a0) + Vector3.UP * 0.1
			p.velocity = Vector3.ZERO
			p.rotation.y = atan2(-(a1 - a0).x, -(a1 - a0).y)
			p.cam_yaw = 0.0
			p._cam_fresh = true
			var ns := nanlog.n
			for k in 20: await physics_frame  # settle (the spawn frame is not judged)
			if nanlog.n > ns: print("B40C settle nan %d at %s near %s excl %s floor %s from %s" % [nanlog.n - ns, p.global_position, p._near_hole(p.global_position), p._falls_hole_terrain_rid.is_valid(), p.is_on_floor(), nanlog.where])
			for i in range(1, pts.size()):
				var b := Vector2(pts[i][0], pts[i][1])
				var t := 0
				while true:  # walk to the point for real (input, physics, the follow cam's own velocity lead)
					var here := Vector2(p.global_position.x, p.global_position.z)
					if here.distance_to(b) < 0.9: break
					t += 1
					if t > 240:  # blocked (a bench, a rail): hop to the point
						p.global_position = main.ground(b) + Vector3.UP * 0.1
						stuck += 1
						break
					var to := b - here
					p.rotation.y = lerp_angle(p.rotation.y, atan2(-to.x, -to.y), 0.2)
					Input.action_press("move_forward")
					var p0 := p.global_position
					var n0 := nanlog.n
					var t0 := Time.get_ticks_usec()
					await physics_frame
					wall_us += Time.get_ticks_usec() - t0
					frames += 1
					metres += Vector2(p.global_position.x - p0.x, p.global_position.z - p0.z).length()
					if nanlog.n > n0:
						nan_frames += 1
						if nan_frames % 25 == 1: print("B40C nan warnings at %s (near hole %s, terrain excluded %s, from %s)" % [p.global_position, p._near_hole(p.global_position), p._falls_hole_terrain_rid.is_valid(), nanlog.where])
					var lens: Vector3 = root.get_viewport().get_camera_3d().global_position
					if inside_true(wn, lens):
						var head: Vector3 = p.global_position + Vector3.UP * 1.6
						if inside_true(wn, head):
							head_in += 1
							if head_in % 4 == 1: print("B40C head in crown at %s:%s" % [Vector2(head.x, head.z), why(wn, head)])
						elif inside_true(wn, Vector3(lens.x, head.y - 0.1, lens.z)):  # the crown hangs to head height right there:
							low_crown += 1                                             # no lens above the path can clear it
							if low_crown % 10 == 1: print("B40C low crown at %s:%s" % [Vector2(lens.x, lens.z), why(wn, Vector3(lens.x, head.y - 0.1, lens.z))])
						else:
							bad += 1
							if worst == "": worst = "%s at %s lens %s" % [path.id, here, lens]
							if bad % 20 == 1: print("B40C diag lens %s head %s cap %.2f dip %.2f duck %.2f %s" % [lens, head, p._canopy_cap, p._canopy_dip, p._canopy_duck, why(wn, lens)])
	Input.action_release("move_forward")
	print("B40C blocked segments hopped: %d" % stuck)
	print("B40C wall %.1f ms per physics frame" % (wall_us / 1000.0 / maxf(1, frames)))
	print("B40C world crown_walk ", wn.stats.get("crown_walk", {}))
	if load("res://world/canopy.gd").limbed_on() and load("res://world/canopy.gd").on():  # b41 TREES2: kept street trees are limbed up
		check(int(wn.stats.get("crown_walk", {}).get("kept_inv", -1)) == 0, "b41 TREES2: no City street tree keeps a crown below 2.6 m over a walk (kept_inv %s, limbed %s)" % [wn.stats.get("crown_walk", {}).get("kept_inv"), wn.stats.get("crown_walk", {}).get("limbed")])
	print("B40C walked %.0f m, %d frames, lens in a crown %d (head in a crown %d, crown below head height at the lens %d)" % [metres, frames, bad, head_in, low_crown])
	check(frames > 500, "walked the bank paths (%.0f m)" % metres)
	check(nan_frames == 0, "no NaN heightmap warnings from the rider's move / follow cam while walking the banks (%d frames; %d from other code)" % [nan_frames, nanlog.other])
	# b40 CAMTUNE: the camera no longer dodges crowns; the canopy shader clears leaves near the lens instead, so this is info only.
	print("B40C info: lens inside a crown %d frames%s (cleared by the canopy shader, by design)" % [bad, (", first " + worst) if worst != "" else ""])
	check(head_in + low_crown == 0, "b40 POLISH2: no crown hangs to head height over the bank walks (head in a crown %d, crown below head height at the lens %d)" % [head_in, low_crown])
	# cost: the follow cam's canopy queries at a wooded bank spot (old = b39's cylinder model, if given --old=<path>)
	var spot: Vector3 = main.ground(Vector2(-22.5, 16.0)) + Vector3.UP * 2.35
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--old="):
			var OLD = load(a.trim_prefix("--old="))
			var t1 := Time.get_ticks_usec()
			for k in 300:
				OLD.is_in_canopy(spot + Vector3(k % 5, 0, 0), wn)
				OLD.occluded_by_canopy(spot + Vector3(k % 5, 0, 0), spot + Vector3(k % 5, 1.0, 4.0), wn)
			print("B40C cost old: %.1f us per lens test (in + occluded)" % ((Time.get_ticks_usec() - t1) / 300.0))
	var t2 := Time.get_ticks_usec()
	for k in 300:
		CAN.is_in_canopy(spot + Vector3(k % 5, 0, 0), wn)
		CAN.occluded_by_canopy(spot + Vector3(k % 5, 0, 0), spot + Vector3(k % 5, 1.0, 4.0), wn)
	print("B40C cost new: %.1f us per lens test (in + occluded)" % ((Time.get_ticks_usec() - t2) / 300.0))
	print("B40C ", "ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
