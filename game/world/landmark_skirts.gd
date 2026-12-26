extends RefCounted
# b36 (Bennett: "The Peace Center ground plane is floating, so the player can get stuck under it. Extend it to the
# ground; it has falling water and steps."). A landmark glb's flat plaza sits at one level while the terrain under it
# slopes away (the Peace Center: ~4 m down to the Reedy on its river side). At placement time, from the terrain:
#   - stone retaining walls on every edge the ground drops away from (solid to below the ground, a parapet where the
#     drop passes PARAPET_DROP), so nothing can get in between the slab and the terrain;
#   - per SPECS, stepped flights down to the ground (each tread a solid block to below the ground under it), with a
#     stepped cascade (RiverPlace's falls_cascade shader) between curbs, a weir basin on the plaza feeding it and a
#     pool at its foot.
# Box geometry only: every visual block has the same BoxShape3D (collision matches what is drawn). Built under the
# landmark node ("skirts", group landmark_skirt), so it stays when the glb streams out. world_builder._landmarks calls
# add(); tools/check_b36_landmark_gaps.gd checks every landmark edge.

const WALL_T := 0.6        # retaining wall thickness, outside the plaza rect
const PARAPET_DROP := 1.1  # a parapet where the plaza edge stands this far over the ground
const PARAPET_H := 0.75
const PARAPET_T := 0.35
const CHUNK := 2.0         # wall run per block (each its own depth to the ground)
const BURY := 0.4          # blocks go this far under the lowest ground beneath them
const RISE := 0.18
const TREAD := 0.42
const MAX_STEPS := 40

# rect: the glb's plaza in its own frame [x0, z0, x1, z1] (Godot m), y: its top. stairs: side x0 / x1 / z0 / z1 (the
# edge they descend from, outward), along: [from, to] on that edge, cascade: water lane width (m, centred), pool.
const SPECS := {
	"peace_center": {"rect": [-37.0, -35.0, 37.0, 35.0], "y": 0.0, "stairs": [
		# the river terrace: a broad flight down the west edge toward the Reedy, the cascade down its middle
		{"side": "x0", "along": [-3.0, 25.0], "cascade": 3.2, "pool": true},
		# the stage-house side: a plain flight down to the TD Stage lawn (td_stage.gd) behind it
		{"side": "z1", "along": [-6.0, 6.0]},
	]},
	# plain plaza slabs (the glbs' flat "plaza" colliders): retaining walls where the ground falls away, no flights
	"swamp_rabbit_cafe": {"rect": [-12.5, -12.0, 12.5, 12.0], "y": 0.12},
	"hyatt_regency": {"rect": [-35.2, -30.4, 35.2, 30.4], "y": 0.0},
	"hughes_main_library": {"rect": [-30.0, -25.0, 30.0, 25.0], "y": 0.0},
	"childrens_museum_upstate": {"rect": [-27.0, -23.0, 27.0, 21.0], "y": 0.0},
	"upcountry_history_museum": {"rect": [-25.0, -23.0, 25.0, 21.0], "y": 0.0},
	"greenville_county_museum_of_art": {"rect": [-27.5, -22.5, 27.5, 20.5], "y": 0.0},
	"sigal_music_museum": {"rect": [-16.5, -12.5, 16.5, 12.5], "y": 0.0},
	"greenville_zoo_gate": {"rect": [-14.45, -8.45, 14.45, 6.95], "y": 0.08},  # the entry platform
	"travelers_rest_depot": {"rect": [-20.2, -8.3, 20.2, 9.7], "y": 0.12},  # the depot platform
	# the playing field's outline (its "field" floor: outfield arc + the infield fan), under the barrier and stands
	"fluor_field": {"y": 0.0, "poly": [[-23.57, 38.50], [-23.02, 36.22], [-22.25, 34.01], [-66.47, -23.47], [-65.23, -26.64], [-63.85, -29.80], [-62.33, -32.95], [-60.67, -36.07], [-58.88, -39.17], [-56.95, -42.23], [-54.88, -45.25], [-52.67, -48.22], [-50.32, -51.15], [-47.84, -54.01], [-45.23, -56.82], [-42.48, -59.55], [-39.60, -62.21], [-36.59, -64.79], [-33.46, -67.29], [-30.20, -69.69], [-26.81, -72.00], [-23.31, -74.20], [-19.70, -76.30], [-15.97, -78.29], [-12.13, -80.15], [-8.19, -81.90], [-4.14, -83.52], [0.00, -85.00], [4.14, -83.52], [8.19, -81.90], [12.13, -80.15], [15.97, -78.29], [19.70, -76.30], [23.31, -74.20], [26.81, -72.00], [30.20, -69.69], [33.46, -67.29], [36.59, -64.79], [39.60, -62.21], [42.48, -59.55], [45.23, -56.82], [47.84, -54.01], [50.32, -51.15], [52.67, -48.22], [54.88, -45.25], [56.95, -42.23], [58.88, -39.17], [60.67, -36.07], [62.33, -32.95], [63.85, -29.80], [65.23, -26.64], [66.47, -23.47], [22.25, 34.01], [23.02, 36.22], [23.57, 38.50], [23.90, 40.82], [24.00, 43.17], [23.87, 45.51], [23.51, 47.83], [22.93, 50.10], [22.12, 52.30], [21.11, 54.41], [19.90, 56.42], [18.49, 58.30], [16.91, 60.03], [15.17, 61.60], [13.28, 62.99], [11.27, 64.19], [9.15, 65.19], [6.94, 65.98], [4.66, 66.54], [2.34, 66.89], [0.00, 67.00], [-2.34, 66.89], [-4.66, 66.54], [-6.94, 65.98], [-9.15, 65.19], [-11.27, 64.19], [-13.28, 62.99], [-15.17, 61.60], [-16.91, 60.03], [-18.49, 58.30], [-19.90, 56.42], [-21.11, 54.41], [-22.12, 52.30], [-22.93, 50.10], [-23.51, 47.83], [-23.87, 45.51], [-24.00, 43.17], [-23.90, 40.82]]},
}

# Landmark-local rects that the flights (and a little lawn at their feet) cover: world_builder adds them to its
# tree / prop keep rings so no scattered tree stands on a step. Terrain-free (the full KEEP_RUN, not the built run).
const KEEP_RUN := 12.5
static func keep_rects(id: String) -> Array:
	var spec: Dictionary = SPECS.get(id, {})
	var out := []
	if spec.is_empty(): return out
	var b := new()
	b._spec = spec
	for st: Dictionary in spec.get("stairs", []):
		out.append(b._band(st.side, float(st.along[0]) - 1.5, float(st.along[1]) + 1.5, -0.5, KEEP_RUN))
	return out

static func add(wb: Node3D, lm: Dictionary, node: Node3D) -> Node3D:
	var spec: Dictionary = SPECS.get(lm.id, {})
	if spec.is_empty() or wb.get("terrain") == null:
		return null
	var b := new()
	b._wb = wb
	b._xf = node.transform
	b._spec = spec
	if lm.id == "fluor_field":
		b._scoreboard()
	return b._build(node)

var _wb: Node3D
var _xf: Transform3D
var _spec: Dictionary
var _boxes := []   # [centre (local), size, kind, (yaw)] kind: "stone" | "tread" | "rim" | "model" (already drawn in glb)
var _water := []   # [PackedVector3Array quad (local), uv0 Vector4 (u0, v0, u1, v1)]
var _pool := []    # quads of still water (local)
var report := {}

func _g(x: float, z: float) -> float:  # ground under a landmark-local point, in the landmark frame (Y)
	var p: Vector3 = _xf * Vector3(x, 0, z)
	return _wb.terrain.height(p.x, p.z) - _xf.origin.y

func _gmin(x0: float, z0: float, x1: float, z1: float) -> Vector2:  # (min, max) ground over a local rect
	var lo := INF
	var hi := -INF
	var nx := maxi(1, ceili(absf(x1 - x0) / 1.0))
	var nz := maxi(1, ceili(absf(z1 - z0) / 1.0))
	for i in nx + 1:
		for j in nz + 1:
			var h := _g(lerpf(x0, x1, float(i) / nx), lerpf(z0, z1, float(j) / nz))
			lo = minf(lo, h)
			hi = maxf(hi, h)
	return Vector2(lo, hi)

# local point from (t along the edge, s outward from it) for an edge; and the box for a band on it
func _side_frame(side: String) -> Array:  # [origin fn args]: edge coordinate, outward sign, axis ("x" edges run along z)
	var r: Array = _spec.rect
	match side:
		"x0": return [r[0], -1.0, "x"]
		"x1": return [r[2], 1.0, "x"]
		"z0": return [r[1], -1.0, "z"]
		_: return [r[3], 1.0, "z"]

func _band(side: String, t0: float, t1: float, s0: float, s1: float) -> Rect2:  # local xz rect
	var f := _side_frame(side)
	var e: float = f[0]
	var a: float = e + f[1] * s0
	var c: float = e + f[1] * s1
	if f[2] == "x":
		return Rect2(Vector2(minf(a, c), minf(t0, t1)), Vector2(absf(c - a), absf(t1 - t0)))
	return Rect2(Vector2(minf(t0, t1), minf(a, c)), Vector2(absf(t1 - t0), absf(c - a)))

func _block(r: Rect2, top: float, kind: String, bottom := NAN) -> float:  # solid from top to below the ground under r
	var g := _gmin(r.position.x, r.position.y, r.end.x, r.end.y)
	var bot: float = (g.x - BURY) if is_nan(bottom) else bottom
	if top - bot < 0.02:
		return g.x
	_boxes.append([Vector3(r.get_center().x, (top + bot) * 0.5, r.get_center().y), Vector3(r.size.x, top - bot, r.size.y), kind])
	return g.x

func _build(node: Node3D) -> Node3D:
	var y: float = _spec.y
	if _spec.has("poly"):
		_poly_walls(_spec.poly, y)
	if _spec.has("rect"):
		_rect_walls(y)
	if _boxes.is_empty():
		return null
	var root := Node3D.new()
	root.name = "skirts"
	root.add_to_group("landmark_skirt")
	node.add_child(root)
	_emit(root, node.name)
	print("LANDMARK_SKIRTS %s %s" % [node.name, report])
	return root

# The video board stands beyond the field barrier. Its three brick piers and steel
# uprights are visual only in assets-src/build_sunday_fluor.py, outfield().
func _scoreboard():
	var center := Vector2(30.66475, -70.69297)
	var stride := Vector2(7.96080, 5.63608)
	var yaw := -stride.angle()
	for i in range(-1, 2):
		var p := center + stride * i
		# The visible perimeter turf is at y=0, just above the physical terrain.
		var bottom := minf(0.0, _g(p.x, p.y)) - BURY
		_boxes.append([Vector3(p.x, (bottom + 5.) * .5, p.y), Vector3(1.28, 5. - bottom, 1.30), "model", yaw])
		_boxes.append([Vector3(p.x, 12.2, p.y), Vector3(.49, 14.4, .61), "model", yaw])

# Walls along an outline (a non-rectangular floor: Fluor Field's): one block per CHUNK m of each edge, turned to it,
# overlapping the next by WALL_T at the vertices so no wedge opens on the outside of a bend.
func _poly_walls(poly: Array, y: float):
	var pts := PackedVector2Array()
	for q: Array in poly:
		pts.append(Vector2(q[0], q[1]))
	var area := 0.0
	for i in pts.size():
		area += pts[i].cross(pts[(i + 1) % pts.size()])
	var walls := 0
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		var ln := a.distance_to(b)
		if ln < 0.01:
			continue
		var d := (b - a) / ln
		var n := Vector2(d.y, -d.x) if area > 0.0 else Vector2(-d.y, d.x)  # outward
		var yaw := atan2(-d.y, d.x)
		var t := -WALL_T * 0.5
		while t < ln + WALL_T * 0.5 - 0.01:
			var t1 := minf(t + CHUNK, ln + WALL_T * 0.5)
			var lo := INF
			var lo_out := INF
			for k in 5:
				var q := a + d * lerpf(t, t1, k / 4.0)
				for sv: float in [0.0, WALL_T]:
					var w := q + n * sv
					lo = minf(lo, _g(w.x, w.y))
				var o := q + n * (WALL_T + 0.8)
				lo_out = minf(lo_out, _g(o.x, o.y))
			if y - lo > 0.06:
				var mid := a + d * (t + t1) * 0.5 + n * WALL_T * 0.5
				var bot := lo - BURY
				_boxes.append([Vector3(mid.x, (y + bot) * 0.5, mid.y), Vector3(t1 - t, y - bot, WALL_T), "stone", yaw])
				walls += 1
				if y - lo_out > PARAPET_DROP:
					var pm := a + d * (t + t1) * 0.5 + n * (WALL_T - PARAPET_T * 0.5)
					_boxes.append([Vector3(pm.x, y + PARAPET_H * 0.5, pm.y), Vector3(t1 - t, PARAPET_H, PARAPET_T), "stone", yaw])
			t = t1
	report.poly_walls = walls

func _rect_walls(y: float):
	var r: Array = _spec.rect
	var openings := {}  # side -> [[t0, t1]] where a flight (and its cheek walls) replaces the wall
	for st: Dictionary in _spec.get("stairs", []):
		openings[st.side] = openings.get(st.side, []) + [[st.along[0] - 0.5, st.along[1] + 0.5]]
		_stairs(st, y)
	var walls := 0
	for side in ["x0", "x1", "z0", "z1"]:
		var f := _side_frame(side)
		var runs := [[(r[1] if f[2] == "x" else r[0]) - WALL_T, (r[3] if f[2] == "x" else r[2]) + WALL_T]]  # past both corners
		for o: Array in openings.get(side, []):
			var cut := []
			for ru: Array in runs:
				if o[1] <= ru[0] or o[0] >= ru[1]:
					cut.append(ru)
					continue
				if o[0] > ru[0]: cut.append([ru[0], o[0]])
				if o[1] < ru[1]: cut.append([o[1], ru[1]])
			runs = cut
		for ru: Array in runs:
			var t: float = ru[0]
			while t < ru[1] - 0.01:
				var t1 := minf(t + CHUNK, ru[1])
				var band := _band(side, t, t1, 0.0, WALL_T)
				var g := _gmin(band.position.x, band.position.y, band.end.x, band.end.y)
				if y - g.x > 0.06:  # the ground drops away somewhere under this run: a wall to below it
					_block(band, y, "stone")
					walls += 1
					var beyond := _band(side, t, t1, WALL_T, WALL_T + 1.0)
					if y - _gmin(beyond.position.x, beyond.position.y, beyond.end.x, beyond.end.y).x > PARAPET_DROP:
						var pb := _band(side, t, t1, WALL_T - PARAPET_T, WALL_T)
						_boxes.append([_center3(pb, y + PARAPET_H * 0.5), _size3(pb, PARAPET_H), "stone"])
				t = t1
	report.walls = walls

func _center3(r: Rect2, cy: float) -> Vector3: return Vector3(r.get_center().x, cy, r.get_center().y)
func _size3(r: Rect2, h: float) -> Vector3: return Vector3(r.size.x, h, r.size.y)

func _stairs(st: Dictionary, y: float):
	var a: Array = st.along
	var cw: float = st.get("cascade", 0.0)
	var mid: float = (a[0] + a[1]) * 0.5
	var n := 0
	var s := 0.0
	var top := y
	# cheek walls at both ends of the flight: plaza level, solid to the ground, as long as the flight
	while n < MAX_STEPS:
		top = y - float(n + 1) * RISE
		var band := _band(st.side, a[0], a[1], s, s + TREAD)
		var g := _gmin(band.position.x, band.position.y, band.end.x, band.end.y)
		if top <= g.x + 0.04:
			break  # the ground has come up to meet the flight
		_block(band, top, "tread")
		if cw > 0.0:  # stone curbs either side of the water lane on every tread
			for sg: float in [-1.0, 1.0]:
				var c0: float = mid + sg * cw * 0.5
				var cb := _band(st.side, c0, c0 + sg * 0.22, s, s + TREAD)
				_boxes.append([_center3(cb, top + 0.09), _size3(cb, 0.18), "rim"])
			_cascade_step(st, mid, cw, s, top, n)
		s += TREAD
		n += 1
	var run := s
	for t0: float in [a[0] - 0.5, a[1]]:  # cheeks: plaza level at the top, stepping down with the flight to the ground
		var k := 0
		var s0 := 0.0
		while s0 < run - 0.01:
			var s1 := minf(s0 + TREAD * 3.0, run)
			var ch := _band(st.side, t0, t0 + 0.5, s0, s1)
			_block(ch, y - float(k) * RISE * 3.0 + 0.45, "stone")
			s0 = s1
			k += 1
	report["stair_" + st.side] = {"steps": n, "run_m": snappedf(run, 0.01), "bottom_y": snappedf(y - n * RISE, 0.01)}
	if cw > 0.0:
		# the source: water spilling from a low stone weir wall at the plaza edge, across the lip, into the lane
		var ww := _band(st.side, mid - cw * 0.5 - 0.3, mid + cw * 0.5 + 0.3, -0.9, -0.3)
		_block(ww, y + 0.9, "rim")
		_water.append([_vface(st.side, mid, cw, -0.28, y + 0.78, y + 0.03), Vector4(0, -1.0, 1, -0.65)])
		_water.append([_flat(_band(st.side, mid - cw * 0.5, mid + cw * 0.5, -0.28, 0.03), y + 0.03), Vector4(0, -0.65, 1, 0.0)])
		if st.get("pool", false):  # the pool at its foot (open on the flight side: the last fall lands in it)
			var last := y - float(n) * RISE
			var pb := _band(st.side, mid - cw * 0.5 - 1.4, mid + cw * 0.5 + 1.4, run, run + 3.6)
			var g := _gmin(pb.position.x, pb.position.y, pb.end.x, pb.end.y)
			var water_y := minf(g.y + 0.35, last - 0.06)
			var floor_y := water_y - 0.33
			_block(pb, floor_y, "tread")
			_rim_basin(pb, floor_y, water_y + 0.12, 0.3, st.side)
			_pool.append(_flat(pb.grow(-0.3), water_y))
			_water.append([_vface(st.side, mid, cw, run + 0.02, last + 0.03, water_y), Vector4(0, n, 1, n + 0.35)])
			report.pool_water_y = snappedf(water_y, 0.01)

func _rim_basin(r: Rect2, floor_y: float, rim_y: float, t: float, open_side: String):  # rim blocks round r but the open side
	var bot: float = _gmin(r.position.x, r.position.y, r.end.x, r.end.y).x - BURY
	var rims := {"z_lo": Rect2(r.position, Vector2(r.size.x, t)), "z_hi": Rect2(Vector2(r.position.x, r.end.y - t), Vector2(r.size.x, t)),
		"x_lo": Rect2(Vector2(r.position.x, r.position.y + t), Vector2(t, r.size.y - 2 * t)), "x_hi": Rect2(Vector2(r.end.x - t, r.position.y + t), Vector2(t, r.size.y - 2 * t))}
	var near: String = {"x0": "x_hi", "x1": "x_lo", "z0": "z_hi", "z1": "z_lo"}[open_side]  # the flight's side of the pool
	for k in rims:
		if k != near:
			_block(rims[k], rim_y, "rim", minf(bot, floor_y - 0.1))

func _flat(r: Rect2, h: float) -> PackedVector3Array:
	return PackedVector3Array([Vector3(r.position.x, h, r.position.y), Vector3(r.end.x, h, r.position.y), Vector3(r.end.x, h, r.end.y), Vector3(r.position.x, h, r.end.y)])

func _local(side: String, t: float, s: float, h: float) -> Vector3:
	var f := _side_frame(side)
	var e: float = f[0] + f[1] * s
	return Vector3(e, h, t) if f[2] == "x" else Vector3(t, h, e)

func _vface(side: String, mid: float, cw: float, s: float, y_top: float, y_bot: float) -> PackedVector3Array:
	return PackedVector3Array([_local(side, mid - cw * 0.5, s, y_top), _local(side, mid + cw * 0.5, s, y_top),
		_local(side, mid + cw * 0.5, s, y_bot), _local(side, mid - cw * 0.5, s, y_bot)])

func _cascade_step(st: Dictionary, mid: float, cw: float, s: float, top: float, n: int):
	# the fall off riser n (lip at top + RISE) and the tread it lands on, 3 cm clear of the stone (RiverPlace's UVs)
	_water.append([_vface(st.side, mid, cw, s + 0.03, top + RISE + 0.03, top + 0.03), Vector4(0, n, 1, n + 0.35)])
	var tb := _band(st.side, mid - cw * 0.5, mid + cw * 0.5, s + 0.03, s + TREAD + 0.03)
	_water.append([_flat(tb, top + 0.03), Vector4(0, n + 0.35, 1, n + 1.0)])

# ---- meshes + colliders --------------------------------------------------------------------------------------------
static var _mats := {}
static func _mat(kind: String) -> Material:
	if _mats.has(kind):
		return _mats[kind]
	var m: Material
	match kind:
		"water":
			m = ShaderMaterial.new()
			m.shader = load("res://world/falls_cascade.gdshader")
			m.render_priority = 2
		"pool":
			var sm := StandardMaterial3D.new()
			sm.albedo_color = Color(0.36, 0.58, 0.6, 0.86)
			sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			sm.roughness = 0.12
			sm.metallic_specular = 0.8
			m = sm
		_:
			var sm := StandardMaterial3D.new()
			var tex := "res://assets/v3/concrete_riverplace.png" if kind == "tread" else "res://assets/v3/falls_stone_course.png"
			sm.albedo_color = Color(0.93, 0.9, 0.84) if kind == "tread" else (Color(0.86, 0.83, 0.76) if kind == "rim" else Color(1, 1, 1))
			if ResourceLoader.exists(tex):
				sm.albedo_texture = load(tex)
			sm.roughness = 0.96
			sm.uv1_triplanar = true
			sm.uv1_world_triplanar = true
			sm.uv1_scale = Vector3.ONE * (1.0 / 3.0 if kind == "tread" else 1.0 / 1.6)
			m = sm
	_mats[kind] = m
	return m

func _emit(root: Node3D, id: String):
	var far: float = float(_wb.RANGE.landmarks) if _wb.get("RANGE") != null else 1500.0
	var sts := {}
	var body := StaticBody3D.new()
	body.name = "skirts_collision"
	root.add_child(body)
	for bx in _boxes:
		var c: Vector3 = bx[0]
		var sz: Vector3 = bx[1]
		var kind: String = bx[2]
		var yaw: float = bx[3] if bx.size() > 3 else 0.0
		if kind != "model":
			if not sts.has(kind):
				sts[kind] = SurfaceTool.new()
				sts[kind].begin(Mesh.PRIMITIVE_TRIANGLES)
			_box_faces(sts[kind], c, sz, yaw)
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = sz
		cs.shape = sh
		cs.position = c
		cs.rotation.y = yaw
		body.add_child(cs)
	if not _water.is_empty():
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for wq in _water:
			var q: PackedVector3Array = wq[0]
			var uv: Vector4 = wq[1]
			var uvs := [Vector2(uv.x, uv.y), Vector2(uv.z, uv.y), Vector2(uv.z, uv.w), Vector2(uv.x, uv.w)]
			for i in [0, 1, 2, 0, 2, 3]:
				st.set_uv(uvs[i])
				st.add_vertex(q[i])
		sts["water"] = st
	if not _pool.is_empty():
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for q: PackedVector3Array in _pool:
			_quad(st, q, Vector3.UP)
		sts["pool"] = st
	for kind in sts:
		var st: SurfaceTool = sts[kind]
		if kind == "water":
			st.generate_normals()
		var mi := MeshInstance3D.new()
		mi.name = "skirts_" + kind
		mi.mesh = st.commit()
		mi.material_override = _mat(kind)
		mi.visibility_range_end = far
		if kind in ["water", "pool"]:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	report.blocks = _boxes.size()

static func _box_faces(st: SurfaceTool, c: Vector3, s: Vector3, yaw := 0.0):
	var h := s * 0.5
	var bs := Basis(Vector3.UP, yaw)
	# +Y, -Y, +X, -X, +Z, -Z (_quad winds each to face out)
	var faces := [
		[Vector3.UP, [Vector3(-1, 1, -1), Vector3(1, 1, -1), Vector3(1, 1, 1), Vector3(-1, 1, 1)]],
		[Vector3.DOWN, [Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, -1, -1), Vector3(-1, -1, -1)]],
		[Vector3.RIGHT, [Vector3(1, 1, 1), Vector3(1, 1, -1), Vector3(1, -1, -1), Vector3(1, -1, 1)]],
		[Vector3.LEFT, [Vector3(-1, 1, -1), Vector3(-1, 1, 1), Vector3(-1, -1, 1), Vector3(-1, -1, -1)]],
		[Vector3.BACK, [Vector3(-1, 1, 1), Vector3(1, 1, 1), Vector3(1, -1, 1), Vector3(-1, -1, 1)]],
		[Vector3.FORWARD, [Vector3(1, 1, -1), Vector3(-1, 1, -1), Vector3(-1, -1, -1), Vector3(1, -1, -1)]],
	]
	for f in faces:
		var q := PackedVector3Array()
		for v: Vector3 in f[1]:
			q.append(c + bs * (v * h))
		_quad(st, q, bs * f[0])

static func _quad(st: SurfaceTool, q: PackedVector3Array, n: Vector3):  # front face toward n (Godot: clockwise from the front)
	var order := [0, 1, 2, 0, 2, 3] if (q[1] - q[0]).cross(q[2] - q[0]).dot(n) < 0.0 else [0, 2, 1, 0, 3, 2]
	for i in order:
		st.set_normal(n)
		st.add_vertex(q[i])
