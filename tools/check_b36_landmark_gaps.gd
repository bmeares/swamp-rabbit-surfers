extends SceneTree
# b36: no landmark slab / plaza / deck floats over the terrain with a gap a rider (0.4 m radius, 1.8 m tall) can get
# into (Bennett: "the Peace Center ground plane is floating, the player can get stuck under it"). For every placed
# landmark glb: stream it in, sample its collision tops on a 1 m grid in the landmark frame (down rays that only count
# its own colliders, the runtime skirts from landmark_skirts.gd included), and at every walkable top cell whose
# neighbour is off the landmark (and 2 m of slab behind it, no floor of its own under it), measure slab top - ground
# (surface_y) just outside and under it; a 0.45 .. 2.6 m drop with a clear horizontal ray at rider-foot height
# (ground + 0.25 m) running 2 m in under the slab is a gap. One line per landmark; exit 1 on gaps.
# Run: XDG_DATA_HOME=$(mktemp -d) godot --headless --path game --fixed-fps 60 -s res://../tools/check_b36_landmark_gaps.gd [-- --only=peace]
const STEP := 1.0
const GAP_MIN := 0.45   # below this a rider's capsule cannot wedge under the lip
const GAP_MAX := 2.6    # above this a rider rides under it upright (a floating slab on a slope still shows 0.45 .. 2.6 m somewhere)
const DEPTH := 2        # cells (m) of slab and open space behind an edge: a rider's whole capsule fits under
const FOOT := 0.25
const SKIP := {"falls_park": "brings its own gorge terrain under a terrain hole (falls_district / check_b33_geometry)", "liberty_bridge": "span over the Reedy (falls_district deck checks)", "unity_park_bridge": "span over the Reedy",
	"unity_park_bridge_west": "span over the Reedy"}
var host: Node
var w: Node
var space: PhysicsDirectSpaceState3D

func _initialize(): call_deferred("run")

func _own(n: Object, lm: Node) -> bool:
	return n is Node and (lm.is_ancestor_of(n) or (n as Node).is_in_group("landmark_skirt_of_" + str(lm.name)))

# first hit on the landmark's own colliders (others are stepped through)
func _ray_own(a: Vector3, b: Vector3, lm: Node) -> Dictionary:
	var ex: Array[RID] = []
	for i in 8:
		var q := PhysicsRayQueryParameters3D.create(a, b)
		q.exclude = ex
		var h := space.intersect_ray(q)
		if h.is_empty(): return {}
		if _own(h.collider, lm): return h
		ex.append(h.rid)
	return {}

func _bounds(lm: Node3D) -> AABB:
	var box := AABB()
	var first := true
	var inv := lm.global_transform.affine_inverse()
	var shapes: Array = lm.find_children("*", "CollisionShape3D", true, false)
	for g in get_nodes_in_group("landmark_skirt_of_" + str(lm.name)):
		shapes.append_array((g as Node).find_children("*", "CollisionShape3D", true, false))
	for cs: CollisionShape3D in shapes:
		if cs.shape == null or cs.disabled: continue
		var a: AABB = cs.shape.get_debug_mesh().get_aabb()
		a = inv * cs.global_transform * a
		box = a if first else box.merge(a)
		first = false
	return box if not first else AABB()

func _ready_lm(lm: Node3D) -> bool:  # its glb is in (landmark_skirts.gd's "skirts" are there from the start)
	return lm.find_children("*", "CollisionObject3D", true, false).any(func(b): return not str(lm.get_path_to(b)).begins_with("skirts"))

func _check(id: String) -> Array:  # [status, line]
	var lm: Node3D = w.landmarks[id]
	var xz := Vector2(lm.global_position.x, lm.global_position.z)
	await host.teleport(host.ground(xz + Vector2(0, 0)), false)
	host.me().set_physics_process(false)
	var t := Time.get_ticks_msec() + 30000
	while not _ready_lm(lm) and Time.get_ticks_msec() < t:
		w.stream_focus = xz
		w.stream([xz])
		await process_frame
	for i in 4: await physics_frame
	if not _ready_lm(lm): return ["SKIP", "no colliders after streaming"]
	var bb := _bounds(lm)
	if bb.size == Vector3.ZERO: return ["SKIP", "no collision shapes"]
	var xf := lm.global_transform
	var nx := int(ceil(bb.size.x / STEP)) + 3
	var nz := int(ceil(bb.size.z / STEP)) + 3
	var x0 := bb.position.x - STEP
	var z0 := bb.position.z - STEP
	var top := PackedFloat32Array()  # landmark-local walkable top Y per cell, NAN off the landmark
	top.resize(nx * nz)
	var who := {}  # cell -> the collider's node name (for the report)
	var yt: float = (xf * bb.end).y + 5.0
	for iz in nz:
		for ix in nx:
			var p: Vector3 = xf * Vector3(x0 + ix * STEP, 0, z0 + iz * STEP)
			var h := _ray_own(Vector3(p.x, maxf(yt, (xf * Vector3(0, bb.end.y, 0)).y + 5.0), p.z), Vector3(p.x, (xf * bb.position).y - 60.0, p.z), lm)
			top[iz * nx + ix] = h.position.y if not h.is_empty() and h.normal.y > 0.7 else NAN
			if not h.is_empty(): who[iz * nx + ix] = str(h.collider.name)
	var gaps := []
	var edges := 0
	var worst := 0.0
	for iz in range(1, nz - 1):
		for ix in range(1, nx - 1):
			var y: float = top[iz * nx + ix]
			if is_nan(y): continue
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var o: float = top[(iz + d.y) * nx + ix + d.x]
				if not is_nan(o): continue
				edges += 1
				var c := Vector3(x0 + ix * STEP, 0, z0 + iz * STEP)
				var y2: float = top[(iz - d.y * DEPTH) * nx + ix - d.x * DEPTH] if iz - d.y * DEPTH in range(nz) and ix - d.x * DEPTH in range(nx) else NAN
				if is_nan(y2) or absf(y2 - y) > 0.5: continue  # furniture / a statue / a narrow lip, not a slab a rider gets under
				var dd := Vector3(d.x, 0, d.y)
				var out: Vector3 = xf * (c + dd * 1.5)
				var in1: Vector3 = xf * (c - dd * 1.0)
				var in2: Vector3 = xf * (c - dd * float(DEPTH))
				if not _ray_own(Vector3(in1.x, y - 0.1, in1.z), Vector3(in1.x, y - 8.0, in1.z), lm).is_empty():
					continue  # a roof / canopy / upper deck over the landmark's own floor
				var g_out: float = w.surface_y(Vector2(out.x, out.z))
				var g_in: float = maxf(w.surface_y(Vector2(in1.x, in1.z)), w.surface_y(Vector2(in2.x, in2.z)))
				var gap: float = y - maxf(g_out, g_in)
				if gap < GAP_MIN or gap > GAP_MAX: continue
				if not _ray_own(Vector3(out.x, g_out + FOOT, out.z), Vector3(in2.x, g_in + FOOT, in2.z), lm).is_empty():
					continue  # a skirt / wall / step closes it
				worst = maxf(worst, gap)
				var e: Vector3 = xf * c
				gaps.append("(%.0f, %.0f) local (%.0f, %.0f) %.2f m %s" % [e.x, e.z, c.x, c.z, gap, who.get(iz * nx + ix, "")])
	if OS.get_cmdline_user_args().has("--all"):
		for gtxt in gaps: print("GAPS   ", gtxt)
	var status := "PASS" if gaps.is_empty() else "FAIL"
	return [status, "%d edge cells, %d open (worst %.2f m)%s" % [edges, gaps.size(), worst, (" e.g. " + ", ".join(gaps.slice(0, 4))) if gaps.size() else ""]]

func run():
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): only = a.trim_prefix("--only=")
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	if host.menus.title_ui: host.menus.hide_title()
	host.content.zones_enabled = false
	w = host.get_node("World")
	space = root.get_world_3d().direct_space_state
	var fails := 0
	var checked := 0
	var models := {}
	for l in JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json")) + w._extra_lms:
		models[l.id] = l
	var ids: Array = w.landmarks.keys()
	ids.sort()
	for id: String in ids:
		if only != "" and not id.contains(only): continue
		var lm: Node3D = w.landmarks[id]
		if SKIP.has(id):
			print("GAPS SKIP %s: %s" % [id, SKIP[id]])
			continue
		if not ResourceLoader.exists(str(w._model(models.get(id, {"id": id, "model": ""})))):
			continue  # an area / place without a glb
		var r: Array = await _check(id)
		print("GAPS %s %s: %s" % [r[0], id, r[1]])
		fails += int(r[0] == "FAIL")
		checked += int(r[0] != "SKIP")
	if checked < 10:  # the world did not build (a script error) or the landmarks never streamed in
		print("GAPS FAIL only %d landmark(s) checked" % checked)
		fails += 1
	print("GAPS %s (%d landmark(s) with gaps)" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(1 if fails else 0)
