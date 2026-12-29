extends SceneTree
# tools/run_check.sh check_web_road_drape
# Compare emitted street faces with the streamed terrain, including the
# north leg of Vance at East 8th and two other residential neighborhoods.
const STREETS := ["North Vance Street", "East 8th Street", "Rebecca Street", "Landwood Avenue"]

var stream := preload("res://web/web_terrain.gd").new()
var chunks := {}
var failed := false
var edges := {}

func _initialize():
	run.call_deferred()

func run():
	var world = load("res://world/world_builder.gd").new()
	world.world_json = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	load("res://world/deck_clean.gd").clean(world.world_json)
	world.terrain = load("res://world/terrain.gd").new(true)
	world.prepare_ground_raster(false)
	stream.T = world.terrain
	stream._index_roads(world)
	var faces := street_faces(world)
	var minimum := INF
	var error := 0.0
	var samples := 0
	for k in range(0, faces.size(), 3):
		var a := faces[k]
		var b := faces[k+1]
		var c := faces[k+2]
		# Interior samples catch ridges a vertex-only test misses.
		var center := (a + b + c) / 3.0
		for q: Vector3 in [center, center.lerp(a, 0.5), center.lerp(b, 0.5), center.lerp(c, 0.5)]:
			var h := mesh_height(Vector2(q.x, q.z))
			minimum = minf(minimum, q.y - h)
			error = maxf(error, absf(h - world.terrain.height(q.x, q.z)))
			samples += 1
	print("CHECK %d road probes, min gap %.5f m, max terrain error %.5f m" % [samples, minimum, error])
	if samples == 0 or minimum < 0.02 or error > 0.001: failed = true
	var checked := 0
	for key: Vector2i in edges:
		for axis in 2:
			var neighbor := key + (Vector2i.RIGHT if axis == 0 else Vector2i.DOWN)
			if not edges.has(neighbor): continue
			checked += 1
			if edges[key][axis+2] != edges[neighbor][axis]:
				push_error("Mismatched terrain edge %s to %s" % [key, neighbor])
				failed = true
	print("CHECK %d shared chunk edges" % checked)
	if checked == 0: failed = true
	stream.free()
	world.terrain.free()
	world.free()
	quit(1 if failed else 0)

func street_faces(world) -> PackedVector3Array:
	var roads: Array = world.world_json.roads.filter(func(r): return r.get("name") in STREETS)
	world._ribbons("roads_residential", roads.map(func(r): return r.pts), world.ROAD_W.residential, world.Y.roads, world.COL.road)
	var ids := PackedInt32Array()
	for i in roads.size():
		for j in world._passes[0][1][i].size() - 1:
			ids.append(i)
			ids.append(j)
	var next: Array = world._ribbon_emit(0, ids)
	while not next.is_empty(): next = next[0].call()
	var faces := PackedVector3Array()
	for item in world.sts.values():
		var mesh: Mesh = item[0].commit()
		if mesh:
			faces.append_array(mesh.get_faces())
	return faces

func mesh_height(p: Vector2) -> float:
	var key := Vector2i((p / stream.CH_M).floor())
	var q := p - Vector2(key) * stream.CH_M
	if not chunks.has(key):
		var out := {}
		stream._job(0, key, key.x % 2 == 0, [], out)
		# Check the entire shared edge, including transitions back to 8 m.
		edges[key] = [{},{},{},{}]
		for v: Vector3 in out.v:
			if v.x == 0: edges[key][0][v.z] = v.y
			if v.z == 0: edges[key][1][v.x] = v.y
			if v.x == stream.CH_M: edges[key][2][v.z] = v.y
			if v.z == stream.CH_M: edges[key][3][v.x] = v.y
		var grid := {}
		var area := 0.0
		for i in range(0, out.i.size(), 3):
			var a: Vector3 = out.v[out.i[i]]
			var b: Vector3 = out.v[out.i[i+1]]
			var c: Vector3 = out.v[out.i[i+2]]
			var twice := (c - a).cross(b - a).y
			if twice <= 0: failed = true
			area += twice * 0.5
			var center := (a + b + c) / 3.0
			# Neither coarse nor refined triangles cross an 8 m cell edge.
			var cell := Vector2i(Vector2(center.x, center.z) / 8.0)
			grid.get_or_add(cell, []).append([a, b, c])
		if area != stream.CH_M * stream.CH_M: failed = true
		chunks[key] = grid
	for face in chunks[key].get(Vector2i(q / 8.0), []):
		var hit = Geometry3D.segment_intersects_triangle(Vector3(q.x, 400, q.y), Vector3(q.x, -100, q.y), face[0], face[1], face[2])
		if hit != null: return hit.y
	return INF
