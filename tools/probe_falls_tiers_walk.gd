# Walks a rider capsule (r .35, h 1.8, step-up .35) from the west park path at Falls Park (Main St side) over the shelf,
# over the west link to the Liberty Bridge's raised west deck end, ALL the way across the deck (tilted plane), then the east
# plateau path to the S Main sidewalk link. --route=srt walks instead the old way: down the west stairs, along the SRT under
# the deck (headroom check), and back up. Reports every place it is blocked or loses support.
# Run: gd --headless --path game --script res://../tools/probe_falls_tiers_walk.gd -- --out=/path/report.json
extends SceneTree

var STEP := 0.25
var ROUTE := "deck"
const CLIMB := 0.35
const HALF := 0.9

func _initialize() -> void:
	call_deferred("_run")

func _lw(w: Node3D, x: float, z: float) -> Vector2:
	var p: Vector3 = w.falls * Vector3(x, 0.0, z)
	return Vector2(p.x, p.z)

func _route(w: Node3D, plan: Dictionary) -> Array:
	var T: Dictionary = plan.tiers
	var pts: Array = []  # [name, Vector2]
	for pa: Dictionary in plan.paths:
		if pa.id == "gis_0_0":
			var tail: Array = pa.pts.slice(-10)
			for q in tail:
				pts.append(["gis_0_0", Vector2(float(q[0]), float(q[1]))])
	var link: Dictionary = T.paths[0]
	var lp: Array = link.pts.duplicate()
	lp.reverse()
	for q in (lp.slice(0, 3) if ROUTE != "srt" else lp):
		pts.append(["west_link", _lw(w, float(q[0]), float(q[1]))])
	var west: Dictionary = T.stairs[0]
	# the SRT leg: west stairs down to the SRT and along it under the deck (its own segments; --only=west_stairs,srt)
	var srt_pts: Array = []
	for i in range(west.flights.size() - 1, -1, -1):
		var f: Dictionary = west.flights[i]
		srt_pts.append(["west_stairs", _lw(w, float(f.b[0]), float(f.b[1]))])
		srt_pts.append(["west_stairs", _lw(w, float(f.a[0]), float(f.a[1]))])
	var core: Array = T.srt.core_pts
	var foot: Vector2 = _lw(w, float(west.flights[0].a[0]), float(west.flights[0].a[1]))
	var best := 0
	var bd := INF
	for k in core.size():
		var d := _lw(w, float(core[k][0]), float(core[k][1])).distance_to(foot)
		if d < bd:
			bd = d
			best = k
	for k in range(best, core.size()):
		srt_pts.append(["srt", _lw(w, float(core[k][0]), float(core[k][1]))])
	if ROUTE == "srt":
		return pts.slice(0, 0) + srt_pts
	# the deck: from the west landing path across the whole arc to the east landing path
	var land: Array = T.paths[1].pts.duplicate()  # west deck landing path, from the shelf link down to the deck end
	land.reverse()
	for q in land:
		pts.append(["west_landing", _lw(w, float(q[0]), float(q[1]))])
	var x := 50.0
	while x > -50.5:
		pts.append(["deck", _lw(w, x, 90.0 - sqrt(91.85 * 91.85 - x * x))])
		x -= 1.0
	for q in T.paths[2].pts:
		pts.append(["east_path", _lw(w, float(q[0]), float(q[1]))])
	return pts

func _run() -> void:
	var out := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/falls_district.json"))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--route="):
			ROUTE = a.trim_prefix("--route=")
	var route := _route(world, plan)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--step="):
			STEP = float(a.trim_prefix("--step="))
		if a.begins_with("--only="):
			var keep: PackedStringArray = a.trim_prefix("--only=").split(",")
			route = route.filter(func(wp): return wp[0] in keep)
	var rider := CharacterBody3D.new()
	rider.collision_layer = 2
	rider.collision_mask = 1
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	cs.shape = cap
	rider.add_child(cs)
	root.add_child(rider)
	var built := {}
	var fails := []
	var log_rows := []
	var n := 0
	var prev_foot := NAN
	var max_up := 0.0
	var max_down := 0.0
	var cur := Vector2.INF
	var idx := 0
	var seg_names := {}
	for wp in route:
		var p: Vector2 = wp[1]
		var name: String = wp[0]
		var samples: Array = []
		if cur == Vector2.INF:
			samples = [p]
		else:
			var cnt := maxi(1, ceili(cur.distance_to(p) / STEP))
			for j in range(1, cnt + 1):
				samples.append(cur.lerp(p, float(j) / float(cnt)))
		cur = p
		for s: Vector2 in samples:
			var expected: float = world.ground_y(s)
			var k := Vector2i(floori(s.x / world.TILE), floori(s.y / world.TILE))
			if not built.has(k):
				if not world._built.has(k):
					world._build_tile(k)
				built[k] = true
			world.terrain.cam.global_position = Vector3(s.x, expected + 2.0, s.y)
			if idx % 24 == 0:
				world.terrain.stream(s)
				world.update_colliders([Vector3(s.x, expected + 2.0, s.y)])
				if world.terrain.t3d:
					world.terrain.t3d.get_collision().update(true)
				for f in 4:
					await physics_frame
			else:
				await physics_frame
			if idx == 0:
				rider.global_position = Vector3(s.x, expected + 3.0 + HALF, s.y)
				await physics_frame
			else:
				var blk: KinematicCollision3D = null
				var toward := s - Vector2(rider.global_position.x, rider.global_position.z)
				rider.velocity = Vector3(toward.x, 0, toward.y) * float(Engine.physics_ticks_per_second)
				rider.move_and_slide()
				rider.velocity = Vector3.ZERO
				if Vector2(rider.global_position.x, rider.global_position.z).distance_to(s) > 0.08:
					rider.move_and_collide(Vector3.UP * CLIMB)
					var rem := s - Vector2(rider.global_position.x, rider.global_position.z)
					blk = rider.move_and_collide(Vector3(rem.x, 0, rem.y))
				if Vector2(rider.global_position.x, rider.global_position.z).distance_to(s) > 0.15:
					fails.append({"seg": name, "xz": [s.x, s.y], "body": [rider.global_position.x, rider.global_position.z], "why": "blocked",
						"by": str(blk.get_collider().get_path()) if blk != null and blk.get_collider() is Node else "?", "y": rider.global_position.y})
					rider.global_position = Vector3(s.x, rider.global_position.y + 0.5, s.y)
					prev_foot = NAN
			var hit: KinematicCollision3D = null
			for i in 12:
				hit = rider.move_and_collide(Vector3.DOWN * 0.5)
				if hit != null:
					break
				await physics_frame
			var foot := rider.global_position.y - HALF
			if hit == null or hit.get_normal().dot(Vector3.UP) < 0.4:
				fails.append({"seg": name, "xz": [s.x, s.y], "why": "no_support", "foot": foot})
				prev_foot = NAN
			else:
				if is_finite(prev_foot):
					max_up = maxf(max_up, foot - prev_foot)
					max_down = maxf(max_down, prev_foot - foot)
					if foot - prev_foot > 0.3:
						fails.append({"seg": name, "xz": [s.x, s.y], "why": "step_up", "d": foot - prev_foot, "owner": str(hit.get_collider().get_path()) if hit.get_collider() is Node else "?"})
				prev_foot = foot
			seg_names[name] = int(seg_names.get(name, 0)) + 1
			if idx % 8 == 0:
				log_rows.append([name, snappedf(s.x, 0.1), snappedf(s.y, 0.1), snappedf(foot, 0.02)])
			idx += 1
	var report := {"samples": idx, "segments": seg_names, "failures": fails, "max_up_per_step": max_up, "max_down_per_step": max_down, "trace": log_rows}
	if out != "":
		var f := FileAccess.open(out, FileAccess.WRITE)
		f.store_string(JSON.stringify(report) + "\n")
		f.close()
	print("FALLS_TIERS_WALK samples=%d failures=%d max_up=%.3f max_down=%.3f segs=%s" % [idx, fails.size(), max_up, max_down, str(seg_names)])
	for fl in fails.slice(0, 12):
		print("  FAIL ", fl)
	quit(int(not fails.is_empty()))
