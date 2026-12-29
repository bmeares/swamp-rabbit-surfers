# Unity Park's other paved places (December 2026 round): the Auro Bridge's two landings and the picnic shelters with their floors,
# walks and planting. assets-src/december24/unity/grounds.py lays unity_grounds.glb on the terrain and writes where shelters and
# lamps stand; shelter.py makes the shelter after the two that really stand in the park. Called beside honor_plaza.gd.
extends RefCounted

const Plaza = preload("res://world/honor_plaza.gd")
const HOME := "res://assets/v3/unity/"
const PARK := Rect2(-1232, -802, 280, 230)   # no generic picnic shelter in here
const PLAY := Vector2(-975.5, -743.9)
const NEAR := 62.0
const SEATS := [Vector3(-.67, .59, -1.8), Vector3(.77, .59, -1.8), Vector3(-.67, .59, 1.7), Vector3(.77, .59, 1.7)]
const MAYBERRY_FORK := Vector2(-1073.2, -668.7)
# The dark crescent on the SC aerial. Its first edge follows the concrete
# walk, its back edge encloses the city's row of seven young serviceberries.
const MAYBERRY_BED := [
	Vector2(-1103,-662.7), Vector2(-1099.2,-665.0), Vector2(-1095.6,-666.2),
	Vector2(-1091.2,-666.9), Vector2(-1087.7,-667.1), Vector2(-1083.5,-666.8),
	Vector2(-1079.6,-666.0), Vector2(-1075.4,-664.5), Vector2(-1071.4,-662.4),
	Vector2(-1067.4,-659.6), Vector2(-1073.6,-659.2), Vector2(-1082,-659.4),
	Vector2(-1090,-659.8), Vector2(-1097.5,-660.7), Vector2(-1102.6,-661.9)]
static var _plan := {}

static func plan() -> Dictionary:
	if _plan.is_empty(): _plan = JSON.parse_string(FileAccess.get_file_as_string(HOME + "unity_grounds.json"))
	return _plan

static func keep_rings() -> Array:
	return plan().keep.map(func(ring: Array): return PackedVector2Array(ring.map(func(p: Array): return Vector2(p[0], p[1]))))

# The concrete flares along about 17 m of the asphalt, especially on the
# upstream side (SC orthophoto). The three arms run north-west, west and
# south-east. End both curves just inside their 4 m ribbons.
static func mayberry_apron(arms: Array) -> PackedVector2Array:
	var dirs := arms.duplicate()
	dirs.sort_custom(func(a: Vector2, b: Vector2): return a.y < b.y)
	var up: Vector2 = dirs[0]
	var walk: Vector2 = dirs[1]
	var down: Vector2 = dirs[2]
	var a := up * 10.8 + up.orthogonal() * 1.98
	var b := walk * 13.8 - walk.orthogonal() * 1.98
	var c := walk * 7.0 + walk.orthogonal() * 1.98
	var d := down * 6.3 - down.orthogonal() * 1.98
	var patch := PackedVector2Array([up * 10.8 - up.orthogonal() * 1.98])
	for i in 9:
		patch.append(a.bezier_interpolate(a - up * 1.95, b - walk * 3.5, b, i / 8.))
	# Cross the walk squarely so its last saw cut is a complete panel.
	patch.append(walk * 13.8 + walk.orthogonal() * 1.98)
	for i in 9:
		patch.append(c.bezier_interpolate(c - walk * 2.4, d - down * 1.8, d, i / 8.))
	patch.append(down * 6.3 + down.orthogonal() * 1.98)
	return Transform2D(0., MAYBERRY_FORK) * patch

# Looking upstream from Auro, the west bank has a second, higher line of
# boulders and shrubs just below the trail. Follow its bend from the Mayberry
# fork, stopping short of the bridge. Share the waterline garden's batches.
static func _bank_path(trails: Array) -> Curve2D:
	if trails.size() <= 17: return null
	var line: Array = trails[17]
	if line.size() < 5 or Vector2(line[-1][0], line[-1][1]).distance_to(MAYBERRY_FORK) > .5: return null
	var path := Curve2D.new()
	for i in range(1, 6):
		path.add_point(Vector2(line[-i][0], line[-i][1]))
	return path

# Streamed fallback terrain samples every other grid point for display, but
# keeps the fine grid for collision. Follow its two visible triangles too.
static func _display_height(terrain, p: Vector2) -> float:
	if not terrain._web: return terrain.height(p.x, p.y)
	var step: float = terrain.px * terrain._web.NEAR_STEP
	var nw := (p / step).floor() * step
	var t := (p - nw) / step
	var side := nw + (Vector2.RIGHT if t.x > t.y else Vector2.DOWN) * step
	return terrain.height(nw.x, nw.y) * (1. - maxf(t.x, t.y)) \
		+ terrain.height(side.x, side.y) * absf(t.x - t.y) \
		+ terrain.height(nw.x + step, nw.y + step) * minf(t.x, t.y)

static func auro_bank(terrain, trails: Array, groups: Dictionary, small: bool):
	var path := _bank_path(trails)
	if not path: return
	var rng := RandomNumberGenerator.new()
	rng.seed = 7413
	var s := 1.1
	while s < 36.5:
		var p := path.sample_baked(s)
		var along := (path.sample_baked(s + .4) - path.sample_baked(s - .4)).normalized()
		var out := along.orthogonal()
		# The lip moves in and out by more than a metre. Find it on the
		# graded ground, keeping the full 4 m of pavement clear.
		var top: float = terrain.height(p.x, p.y) - .22
		var lo := 2.9
		var hi := 4.5
		for i in 5:
			var d := (lo + hi) * .5
			var q := p + out * d
			if terrain.height(q.x, q.y) > top: lo = d
			else: hi = d
		if cos(.73 * s) < .84:
			var stone := p + out * (hi + rng.randf_range(.16, .65))
			var size := rng.randf_range(.74, 1.27)
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size, size * .78, size))
			var foot := stone + out * .45
			var y := _display_height(terrain, stone)
			var slope := atan2(y - _display_height(terrain, foot), .45)
			basis = basis.rotated(Vector3(along.x, 0, along.y), -slope)
			groups.river_stone.append(Transform3D(basis, Vector3(stone.x, y, stone.y)))
		# Breaks in the shrubs let the river show through. Thin only the
		# fine planting on mobile, keeping the boulders in the same places.
		var shrub := sin(s * .69) + rng.randf_range(-.68, .68) > -.25
		var root := p + out * maxf(3.1 if shrub else 3.25, lo - .27) + along * .38
		var scale := rng.randf_range(.61, .76) if shrub else rng.randf_range(.68, 1.)
		var plant := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(scale, scale * 1.83, scale))
		if shrub or not small:
			var group: Array = groups.winterberry if shrub else groups.switchgrass
			group.append(Transform3D(plant, Vector3(root.x, _display_height(terrain, root), root.y)))
		s += rng.randf_range(.72, 1.47)
	if small: return
	# Low tufts along the path side of the bed, below the inventory trees.
	for i in range(1, 8):
		for j in 3:
			var q: Vector2 = MAYBERRY_BED[i].lerp(MAYBERRY_BED[i + 1], (j + rng.randf()) / 3.)
			q.y += rng.randf_range(.85, 1.7)
			var tuft := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(.61, .85))
			groups.switchgrass.append(Transform3D(tuft, Vector3(q.x, _display_height(terrain, q) + .04, q.y)))

# The same shredded bark as the landing beds. Clip to the ground triangles
# so the narrow strip at the crest stays on the bank even through the bend.
static func add_mulch(w: Node3D, trails: Array):
	if w.server: return
	var path := _bank_path(trails)
	if not path: return
	var bank := PackedVector2Array()
	for i in 8:
		var s := 1. + i * 5.
		var p := path.sample_baked(s)
		var out := (path.sample_baked(s + .4) - path.sample_baked(s - .4)).normalized().orthogonal()
		bank.insert(0, p + out * 2.58)
		bank.append(p + out * 3.87)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color("594942"))
	for bed: PackedVector2Array in [bank, PackedVector2Array(MAYBERRY_BED)]:
		var ids := Geometry2D.triangulate_polygon(bed)
		for i in range(0, ids.size(), 3):
			var tri := []
			for j in 3:
				tri.append([bed[ids[i+j]], 0., 0., 1., 0.]) # park_grounds kind 1, mulch
			w._tri_terrain_grid(st, tri[0], tri[1], tri[2], .04, false, true)
	st.generate_normals()
	st.index()
	var arrays := st.commit_to_arrays()
	if w.terrain._web:
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in verts.size():
			verts[i].y = _display_height(w.terrain, Vector2(verts[i].x, verts[i].z)) + .04
		arrays[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var patch := MeshInstance3D.new()
	patch.name = "auro_mulch"
	patch.mesh = mesh
	patch.material_override = Plaza.paint()
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	patch.visibility_range_end = 240.
	w.add_child(patch)

# The drawn approaches meet the trail 20 cm above the terrain collider.
# Bring the collision mesh down to the terrain at each trail opening
# over its last few metres. Keep the original paving and bridge ends.
# Each pair marks the ends of a trailing edge in unity_grounds.glb.
const TRAIL_EDGES := {
	"spinx_floor": [
		[Vector2(-1183.70,-773.44), Vector2(-1180.85,-775.95)],
		[Vector2(-1175.87,-761.35), Vector2(-1172.71,-763.49)],
		[Vector2(-1149.24,-793.57), Vector2(-1146.49,-796.62)],
		[Vector2(-1157.36,-800.48), Vector2(-1154.73,-803.76)],
	],
	"auro_floor": [
		[Vector2(-1070.84,-642.28), Vector2(-1072.72,-638.53)],
		[Vector2(-995.82,-667.63), Vector2(-999.18,-669.87)],
		[Vector2(-1004.23,-648.28), Vector2(-1001.04,-650.68)],
	],
}

static func _trail_support(w: Node3D, grounds: Node3D):
	var paving := PackedVector3Array()
	for key in TRAIL_EDGES:
		var body := grounds.get_node(key) as StaticBody3D
		for shape: CollisionShape3D in body.find_children("*", "CollisionShape3D", true, false):
			var slab := shape.shape as ConcavePolygonShape3D
			var faces := slab.get_faces()
			var xf := body.transform * shape.transform
			paving.append_array(xf * faces)
			for i in faces.size():
				var v := xf * faces[i]
				var q := Vector2(v.x, v.z)
				var dist := INF
				for edge in TRAIL_EDGES[key]:
					dist = minf(dist, q.distance_to(Geometry2D.get_closest_point_to_segment(q, edge[0], edge[1])))
				if dist < 3.6:
					var bed: float = w.terrain.height(q.x, q.y)
					faces[i].y -= maxf(0., v.y - bed + .01) * (1. - smoothstep(.15, 3.6, dist))
			var support := slab.duplicate() as ConcavePolygonShape3D
			support.set_faces(faces)
			shape.shape = support
	var top := TriangleMesh.new()
	top.create_from_faces(paving)
	w._unity_paving = top

static func add(w: Node3D):
	if w.server: return
	var grounds: Node3D = load(HOME + "unity_grounds.glb").instantiate()
	grounds.name = "unity_grounds"
	_show(grounds, NEAR, 260.0)
	_trail_support(w, grounds)
	# The last metres of the walk round the playground lie in the frame of market/unity_walk.res and share its material.
	var join := grounds.get_node("play_walk_join") as MeshInstance3D
	join.material_override = load("res://world/market/unity_walk.res").surface_get_material(0)
	join.position = Vector3(PLAY.x, w.terrain.height(PLAY.x, PLAY.y), PLAY.y)
	w.add_child(grounds)
	var model: PackedScene = load(HOME + "unity_shelter.glb")
	for s: Array in plan().shelters:
		var shelter: Node3D = model.instantiate()
		shelter.name = "unity_shelter"
		_show(shelter, 60.0, 420.0)
		shelter.transform = Transform3D(Basis(Vector3.UP, s[3]), Vector3(s[0], s[1], s[2]))
		w.add_child(shelter)
		for q: Vector3 in SEATS: w.seats.append([shelter.transform * q, s[3] + (PI / 2 if q.x > 0 else -PI / 2)])
		w._pool_mark(shelter.transform * Vector3(-.1, 2.3, 0))
	Plaza.lamps(w, "unity_lamps", plan().lamps)

# "x" is drawn near, "x_far" beyond; whatever has no far version (the floors) stays all the way.
static func _show(node: Node3D, near: float, far: float):
	for m: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		m.material_override = Plaza.paint()
		if m.name.ends_with("_far"):
			m.visibility_range_begin = near
			m.visibility_range_end = far
		elif node.has_node(NodePath(m.name + "_far")):
			m.visibility_range_end = near
		else:
			m.visibility_range_end = 600.0
			if m.name.ends_with("landings") or m.name.begins_with("play_"):  m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
