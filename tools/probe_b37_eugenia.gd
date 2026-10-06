extends SceneTree
# b37: the Eugenia Duke Bridge's walking line: a physics ray down every 0.5 m from 30 m before A to 30 m past B, along the
# centreline and 1.4 m either side. Prints the collider hit height, the drop between samples (a step > 4 cm or a gap) and
# what was hit. Run (headless): godot --headless --path game -s res://../tools/probe_b37_eugenia.gd
const A := Vector2(-79.5, -104.1)
const B := Vector2(-34.9, -88.6)
var host: Node
func _initialize(): call_deferred("run")
func hit_y(w: Node, x: float, z: float) -> Array:
	var sp: PhysicsDirectSpaceState3D = w.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 7.0, z), Vector3(x, -20.0, z))
	q.collision_mask = 0xFFFFFFFF
	var r: Dictionary = load("res://world/ground_ray.gd").intersect(sp, q)
	if r.is_empty(): return [NAN, "none"]
	var c: Object = r.collider
	return [float(r.position.y), str(c.name) + "/" + str(c.get_parent().name if c is Node and c.get_parent() else "")]
func run():
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	var w = host.get_node("World")
	var mid := (A + B) * 0.5
	w.stream_focus = mid
	w.stream([mid])
	for i in 400: await process_frame
	await host.teleport(host.ground(mid) + Vector3.UP * 0.5)
	host.me().set_physics_process(false)
	for i in 90: await physics_frame
	var fd: Node = null
	for c in w.get_children():
		if c.get("bench_profiles") != null: fd = c
	if fd:
		for pf in fd.bench_profiles:
			var P: PackedVector2Array = pf.P
			var near := []
			for k in P.size():
				if P[k].distance_to(A) < 26.0 or P[k].distance_to(B) < 26.0:
					near.append("(%.1f,%.1f h%.2f)" % [P[k].x, P[k].y, pf.h[k]])
			if near.size() > 0: print("EUG_PROF id=", pf.id, " kind=", pf.kind, " hw=", pf.hw, " n=", near.size(), " ", " ".join(near.slice(0, 40, 3)))
	var d := (B - A).normalized()
	var n := Vector2(-d.y, d.x)
	var blen := A.distance_to(B)
	# the walking line: gis_272_0's last 30 m, the bridge, gis_19_0's first 30 m
	var line := PackedVector2Array()
	if fd:
		for pf in fd.bench_profiles:
			var P: PackedVector2Array = pf.P
			if pf.id == "gis_272_0":
				var acc := 0.0
				var pts := []
				for k in range(P.size() - 1, -1, -1):
					if k < P.size() - 1: acc += P[k].distance_to(P[k + 1])
					if acc > 30.0: break
					pts.push_front(P[k])
				line.append_array(PackedVector2Array(pts))
		line.append(A)
		line.append(B)
		for pf in fd.bench_profiles:
			var P: PackedVector2Array = pf.P
			if pf.id == "gis_19_0":
				var acc := 0.0
				for k in P.size():
					if k > 0: acc += P[k].distance_to(P[k - 1])
					if acc > 30.0: break
					line.append(P[k])
	var worst := 0.0
	var bad := 0
	for off in [0.0, -1.2, 1.2]:
		var prev := NAN
		var acc2 := 0.0
		for i in line.size() - 1:
			var a: Vector2 = line[i]
			var b: Vector2 = line[i + 1]
			var seg := a.distance_to(b)
			if seg < 0.01: continue
			var dd := (b - a) / seg
			var nn := Vector2(-dd.y, dd.x)
			var s := 0.0
			while s < seg:
				var p: Vector2 = a + dd * s + nn * off
				var h := hit_y(w, p.x, p.y)
				var y: float = h[0]
				var step := absf(y - prev) if not is_nan(prev) and not is_nan(y) else 0.0
				if (step > 0.04 and step < 1.5) or is_nan(y):
					bad += 1
					print("EUG_STEP off=%.1f at (%.1f,%.1f) acc=%.1f y=%.3f prev=%.3f step=%.3f hit=%s" % [off, p.x, p.y, acc2 + s, y, prev, step, h[1]])
				if step < 1.5: worst = maxf(worst, step)
				if off == 0.0 and (fmod(acc2 + s, 4.0) < 0.5 or (acc2 + s > 16.0 and acc2 + s < 26.0)): print("EUG_LINE acc=%.1f (%.1f,%.1f) y=%.3f hit=%s" % [acc2 + s, p.x, p.y, y, h[1]])
				prev = y
				s += 0.5
			acc2 += seg
	for endn in ["A", "B"]:
		print("EUG_GRID end ", endn, " rows s (m from the end, outward +), cols off -7..7 step 1.75 (y/tag)")
		var base: Vector2 = A if endn == "A" else B
		var out: Vector2 = -d if endn == "A" else d
		var side := Vector2(-out.y, out.x)
		for so in range(-4, 24, 2):
			var row := ""
			for oo in range(-4, 5):
				var q: Vector2 = base + out * float(so) + side * float(oo) * 1.75
				var h := hit_y(w, q.x, q.y)
				var tag := "T"
				var nm: String = h[1]
				if nm.begins_with("gis_walk"): tag = "W"
				elif nm.begins_with("Eugenia_bank"): tag = "L"
				elif nm.begins_with("Eugenia_Duke_bridge"): tag = "F"
				elif not nm.begins_with("Terrain"): tag = "?"
				row += "%6.2f%s " % [float(h[0]), tag]
			print("EUG_ROW %3d %s" % [so, row])
	for so2 in [-1.0, -0.2, 0.2, 1.0, 2.0]:
		var rowv := ""
		for oi in range(-12, 13, 2):
			var q: Vector2 = B + d * float(so2) + n * float(oi) * 0.25
			var hh := hit_y(w, q.x, q.y)
			rowv += "%.3f%s " % [float(hh[0]), String(hh[1]).substr(0, 1)]
		print("EUG_BFINE s=", so2, " ", rowv)
	print("EUG_SUMMARY worst_step=%.3f bad=%d blen=%.1f" % [worst, bad, blen])
	quit(0)
