# Web tier terrain (game/web). Terrain3D is a GDExtension and its only web binary is single-threaded, which the
# threaded web template cannot load, so the browser build streams the same heightmap as plain meshes + HeightMapShape3D:
#   near chunks (CH_M = 256 m): 8 m grid (4 m at streets) with vertex colours (control-map layer colour lerped to the SC aerial,
#                               terrain.gd's far-field recipe) and, within COL_R of the rider, a 4 m HeightMapShape3D;
#   far regions (1024 m, the control-map region grid): a 32 m grid, 2.5 m under the real surface, shown where near chunks
#                               are not all loaded.
# Browser terrain jobs run on the main thread with a per-frame budget.
# Native runs may use workers. terrain.gd owns the node and forwards
# hole() / apply_season() / stream().
extends Node3D

const CH_M := 256.0
const CH_PX := 64           # 4 m pixels per chunk side
const REG_M := 1024.0
const NEAR_STEP := 2        # near render grid: every 2nd pixel = 8 m
const FAR_STEP := 8         # far grid: 32 m
const HYST := 200.0
const FAR_DROP := 2.5
const HOLE_DROP := 40.0     # a hole (the falls glb brings its own gorge) sinks the ground under the rect
const PER_FRAME := 2
const MAX_JOBS := 3
const EXTRA_R := 320.0      # near-chunk pre-queue radius around cutscene/tour look points
const TERRAIN_SHADER := """shader_type spatial;
render_mode cull_back;

uniform sampler2D grain_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 season_tint : source_color = vec3(1.0);
global uniform float weather_snow;

varying vec3 wn;

void vertex() {
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 base = COLOR.rgb * texture(grain_tex, UV).rgb * season_tint;
	float up = clamp(normalize(wn).y, 0.0, 1.0);
	float snow = clamp(weather_snow, 0.0, 1.0) * smoothstep(0.35, 0.85, up) * 0.82;
	ALBEDO = mix(base, vec3(0.86, 0.88, 0.92), snow);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
"""

var T                       # terrain.gd node
var near_r := 1100.0
var col_r := 520.0
var _mat: ShaderMaterial
var _chunks := {}           # Vector2i -> {node, body, col}
var _far := {}              # Vector2i region -> MeshInstance3D
var _pending := {}          # key -> true (queued or running)
var _queue: Array = []      # [kind, key, want_col]
var _running := {}          # task id -> [kind, key, want_col, out Dictionary]
var _holes := []            # [Transform3D, Vector2 half]
var _plan_at := Vector2(1e9, 1e9)
var _extra_key: Array[Vector2i] = []
var _aer_seen := false
var _lawn: ImageTexture
var _world
var _road_segments := {}  # Vector2i chunk -> packed endpoint pairs (x, z, reach)

func setup(terrain, focus: Vector2, radius: float) -> void:
	T = terrain
	near_r = clampf(radius * 0.7, 700.0, 1200.0)
	name = "WebTerrain"
	var sh := Shader.new()
	sh.code = TERRAIN_SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_mat.set_shader_parameter("grain_tex", _make_grain())
	var city = T.get_parent()
	if city and city.has_method("_surf"):
		_world = city
		_index_roads(city)
		if city.fx_quality == "Basic" and RenderingServer.get_current_rendering_method() == "gl_compatibility":
			city.child_entered_tree.connect(_tile_added)
	# blocking start: the rider must have ground the frame they appear
	stream_now(focus)

# Basic uses 64 m meadow and tree batches, measured to their centres. On
# WebGL the two tree cards draw opaque over the mesh throughout their overlap.
func _tile_added(tile: Node) -> void:
	if tile.name.begins_with("tile_"):
		tile.child_entered_tree.connect(_plant_added)

func _plant_added(node: Node) -> void:
	if not node is MultiMeshInstance3D: return
	if node.has_meta("card"):
		# Forest and legacy trees use different tiers. In town the 64 m
		# card shares its centre with LOD1. The 128 m card still overlaps
		# the smaller cells by 64 m, enough for their 45 m centre offset.
		if _world.trees_legacy or node.name.begins_with("nature_f_"): return
		var far := node.name.contains("_far_card_")
		node.visibility_range_begin = _world._cmid(_world.tier) if far else _world._vis_lod1(_world.tier)[1]
	elif node.visibility_range_end == _world.tier.ground and _world.MEADOW.has(node.get_meta("path", "")):
		# Enter at 38 m (the old 18 - 15 = 3 m missed flowers underfoot).
		node.visibility_range_end = 42.0
		node.visibility_range_end_margin = 4.0

# The painted lawn albedo (terrain_tex.bin, layer 0) divided by its own average, at 128 px: the brushwork as a multiplier
# on the vertex colours (control-map layer colour lerped to the aerial), the same idea as Terrain3D's aerial tint.
func _make_grain() -> ImageTexture:
	var im: Image = null
	if FileAccess.file_exists("res://data/terrain_tex.bin"):
		var tex: Array = T._noise_tex(T.MATS[0][0], T.MATS[0][1], T.MATS[0][2], 0)
		_lawn = tex[0]
		var src: Image = _lawn.get_image()
		if src != null and not src.is_empty():
			im = src.duplicate()
			if im.has_mipmaps():
				im.clear_mipmaps()
			im.convert(Image.FORMAT_RGBA8)
			im.resize(128, 128, Image.INTERPOLATE_BILINEAR)
			var sum := Vector3.ZERO
			for y in 128:
				for x in 128:
					var c := im.get_pixel(x, y)
					sum += Vector3(c.r, c.g, c.b)
			sum /= 128.0 * 128.0
			for y in 128:
				for x in 128:
					var c := im.get_pixel(x, y)
					im.set_pixel(x, y, Color(clampf(c.r / maxf(sum.x, 0.01), 0.0, 1.6) * 1.0, clampf(c.g / maxf(sum.y, 0.01), 0.0, 1.6) * 1.0,
						clampf(c.b / maxf(sum.z, 0.01), 0.0, 1.6) * 1.0, 1.0))
	if im == null:
		im = Image.create_empty(64, 64, false, Image.FORMAT_RGB8)
		var rng := RandomNumberGenerator.new()
		rng.seed = 90210
		for y in 64:
			for x in 64:
				var v := 0.55 + rng.randf() * 0.1
				im.set_pixel(x, y, Color(v, v, v))
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

func apply_season(season: String, _snow := 0.0) -> void:
	if _mat == null:
		return
	var c: Color = T.tint(0, season, 0.0)
	_mat.set_shader_parameter("season_tint", Color(c.r, c.g, c.b, 1.0).lerp(Color.WHITE, 0.35))

	# The trail and river shaders can use the same painted lawn even
	# without Terrain3D. Wait for the city to finish choosing a season.
	if not _world or not _lawn or _world.season == "": return
	for key in ["riverbank", "shoulder"]:
		var edge := _world._surf(key) as ShaderMaterial
		if edge:
			edge.set_shader_parameter("lawn_tex", _lawn)
			edge.set_shader_parameter("use_lawn", true)
			edge.set_shader_parameter("lawn_tint", Vector3(c.r, c.g, c.b))

func add_hole(xf: Transform3D, half: Vector2) -> void:
	_holes.append([xf, half])
	var r := Rect2(xf.origin.x - half.length(), xf.origin.z - half.length(), half.length() * 2.0, half.length() * 2.0)
	for key in _chunks.keys():
		if Rect2(Vector2(key) * CH_M, Vector2.ONE * CH_M).intersects(r):
			_request(0, key, _chunks[key].col, true)

func _exit_tree() -> void:
	for id in _running.keys():
		WorkerThreadPool.wait_for_task_completion(id)
	_running.clear()

# --- planning ---------------------------------------------------------------------------------------------

func update(p: Vector2, extra: Array = []) -> void:
	_poll()
	# spawn / teleport / a fast ride: the ground under the rider must exist this frame, not when the worker gets to it
	var under := Vector2i((p / CH_M).floor())
	if not (_chunks.has(under) and _chunks[under].col):
		stream_now(p, 48.0, extra)
	if not _aer_seen and T._aer_ready:
		_aer_seen = true
		for key in _chunks.keys():
			_request(0, key, _chunks[key].col, true)
		for loc in _far.keys():
			_request(1, loc, false, true)
	var extra_key: Array[Vector2i] = []
	for pt in extra:
		if pt is Vector2:
			extra_key.append(Vector2i((pt / CH_M).floor()))
	if p.distance_to(_plan_at) >= 48.0 or extra_key != _extra_key:
		_extra_key = extra_key
		_plan(p, extra)
	if OS.has_feature("web"):
		var started := Time.get_ticks_usec()
		var done := 0
		while not _queue.is_empty() and done < PER_FRAME:
			var j: Array = _queue.pop_front()
			var out := {}
			_job(j[0], j[1], j[2], _holes.duplicate(), out)
			_pending.erase("%d/%d/%d" % [j[0], j[1].x, j[1].y])
			_apply(j[0], j[1], j[2], out)
			done += 1
			if Time.get_ticks_usec() - started >= 4000:
				break
		return
	while _running.size() < MAX_JOBS and not _queue.is_empty():
		var j: Array = _queue.pop_front()
		var out := {}
		var id := WorkerThreadPool.add_task(_job.bind(j[0], j[1], j[2], _holes.duplicate(), out), false, "web terrain")
		_running[id] = [j[0], j[1], j[2], out]

func _plan(p: Vector2, extra: Array = []) -> void:
	_plan_at = p
	var lo := Vector2i(((p - Vector2.ONE * near_r) / CH_M).floor())
	var hi := Vector2i(((p + Vector2.ONE * near_r) / CH_M).floor())
	var want: Array = []
	var extra_want: Array = []
	var extra_seen := {}
	for pt in extra:
		if not pt is Vector2:
			continue
		var ep: Vector2 = pt
		var elo := Vector2i(((ep - Vector2.ONE * EXTRA_R) / CH_M).floor())
		var ehi := Vector2i(((ep + Vector2.ONE * EXTRA_R) / CH_M).floor())
		for j in range(elo.y, ehi.y + 1):
			for i in range(elo.x, ehi.x + 1):
				var key := Vector2i(i, j)
				if extra_seen.has(key):
					continue
				var r := Rect2(Vector2(key) * CH_M, Vector2.ONE * CH_M)
				var de := ep.distance_to(ep.clamp(r.position, r.end))
				if de < EXTRA_R:
					extra_seen[key] = true
					extra_want.append([de, key])
	for j in range(lo.y, hi.y + 1):
		for i in range(lo.x, hi.x + 1):
			var key := Vector2i(i, j)
			if extra_seen.has(key):
				continue
			var r := Rect2(Vector2(key) * CH_M, Vector2.ONE * CH_M)
			var d := p.distance_to(p.clamp(r.position, r.end))
			if d < near_r:
				want.append([d, key])
	want.sort()
	for e in want:
		var key: Vector2i = e[1]
		var col: bool = e[0] < col_r
		if not _chunks.has(key):
			_request(0, key, col, false)
		elif col and not _chunks[key].col:
			_request(0, key, true, true)
	# Push extra look-point chunks in reverse distance order so nearest tour chunks build first.
	extra_want.sort()
	for idx in range(extra_want.size() - 1, -1, -1):
		var key: Vector2i = extra_want[idx][1]
		if not _chunks.has(key) or not _chunks[key].col:
			_request(0, key, true, true)
	for key in _chunks.keys():
		var r := Rect2(Vector2(key) * CH_M, Vector2.ONE * CH_M)
		var keep := p.distance_to(p.clamp(r.position, r.end)) <= near_r + HYST
		if not keep:
			for pt in extra:
				if pt is Vector2:
					var ep: Vector2 = pt
					if ep.distance_to(ep.clamp(r.position, r.end)) <= EXTRA_R + HYST:
						keep = true
						break
		if not keep:
			_free_chunk(key)
	# far regions
	var far_r: float = T.FAR_END
	var flo := Vector2i(((p - Vector2.ONE * far_r) / REG_M).floor())
	var fhi := Vector2i(((p + Vector2.ONE * far_r) / REG_M).floor())
	for j in range(flo.y, fhi.y + 1):
		for i in range(flo.x, fhi.x + 1):
			var loc := Vector2i(i, j)
			if not _far.has(loc):
				_request(1, loc, false, false)
	for loc in _far.keys():
		var r := Rect2(Vector2(loc) * REG_M, Vector2.ONE * REG_M)
		if p.distance_to(p.clamp(r.position, r.end)) > far_r + 2.0 * HYST:
			_far[loc].queue_free()
			_far.erase(loc)
	_far_visibility()

func _far_visibility() -> void:
	for loc in _far.keys():
		var covered := true
		for j in 4:
			for i in 4:
				var c = _chunks.get(Vector2i(loc.x * 4 + i, loc.y * 4 + j))
				if c == null or c.get("mesh") == null:
					covered = false
		_far[loc].visible = not covered

func _request(kind: int, key: Vector2i, want_col: bool, force: bool) -> void:
	var id := "%d/%d/%d" % [kind, key.x, key.y]
	if _pending.has(id):
		if force:
			for idx in _queue.size():
				var e: Array = _queue[idx]
				if e[0] == kind and e[1] == key:
					_queue.remove_at(idx)
					_queue.push_front([kind, key, e[2] or want_col])
					break
		return
	_pending[id] = true
	if force:
		_queue.push_front([kind, key, want_col])
	else:
		_queue.append([kind, key, want_col])

# Blocking build of everything within r of p (start of the game, teleports): the collider must exist before the rider.
func stream_now(p: Vector2, r := 260.0, extra: Array = []) -> void:
	_plan(p, extra)
	var lo := Vector2i(((p - Vector2.ONE * r) / CH_M).floor())
	var hi := Vector2i(((p + Vector2.ONE * r) / CH_M).floor())
	for j in range(lo.y, hi.y + 1):
		for i in range(lo.x, hi.x + 1):
			var key := Vector2i(i, j)
			if _chunks.has(key) and _chunks[key].col:
				continue
			var out := {}
			_job(0, key, true, _holes, out)
			_apply(0, key, true, out)
			_pending.erase("0/%d/%d" % [key.x, key.y])
	var keep := []
	for e in _queue:
		if e[0] == 0 and e[2] and _chunks.has(e[1]) and _chunks[e[1]].col:
			_pending.erase("0/%d/%d" % [e[1].x, e[1].y])
		else:
			keep.append(e)
	_queue = keep

# --- main thread: finish jobs ----------------------------------------------------------------------------

func _poll() -> void:
	var done := 0
	for id in _running.keys():
		if done >= PER_FRAME:
			break
		if not WorkerThreadPool.is_task_completed(id):
			continue
		WorkerThreadPool.wait_for_task_completion(id)
		var j: Array = _running[id]
		_running.erase(id)
		_pending.erase("%d/%d/%d" % [j[0], j[1].x, j[1].y])
		_apply(j[0], j[1], j[2], j[3])
		done += 1

func _apply(kind: int, key: Vector2i, want_col: bool, out: Dictionary) -> void:
	if out.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = out.v
	arrays[Mesh.ARRAY_NORMAL] = out.n
	arrays[Mesh.ARRAY_COLOR] = out.c
	arrays[Mesh.ARRAY_TEX_UV] = out.uv
	arrays[Mesh.ARRAY_INDEX] = out.i
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if kind == 1:
		var fm: MeshInstance3D = _far.get(key)
		if fm == null:
			fm = MeshInstance3D.new()
			fm.name = "far_%d_%d" % [key.x, key.y]
			fm.position = Vector3(key.x * REG_M, 0, key.y * REG_M)
			fm.material_override = _mat
			fm.visibility_range_end = T.FAR_END
			fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(fm)
			_far[key] = fm
		fm.mesh = mesh
		return
	var c: Dictionary = _chunks.get(key, {})
	if c.is_empty():
		var node := Node3D.new()
		node.name = "chunk_%d_%d" % [key.x, key.y]
		node.position = Vector3(key.x * CH_M, 0, key.y * CH_M)
		add_child(node)
		var mi := MeshInstance3D.new()
		mi.name = "mesh"
		mi.material_override = _mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(mi)
		c = {"node": node, "mi": mi, "col": false, "mesh": null, "body": null}
		_chunks[key] = c
	c.mi.mesh = mesh
	c.mesh = mesh
	if want_col and out.has("h"):
		if c.body == null:
			var body := StaticBody3D.new()
			body.name = "col"
			body.position = Vector3(CH_M * 0.5, 0, CH_M * 0.5)
			var cs := CollisionShape3D.new()
			var shape := HeightMapShape3D.new()
			shape.map_width = CH_PX + 1
			shape.map_depth = CH_PX + 1
			cs.shape = shape
			cs.scale = Vector3.ONE * T.px
			body.add_child(cs)
			c.node.add_child(body)
			c.body = body
		(c.body.get_child(0).shape as HeightMapShape3D).map_data = out.h
		c.col = true
	_far_visibility()

func _free_chunk(key: Vector2i) -> void:
	var c: Dictionary = _chunks.get(key, {})
	if not c.is_empty():
		c.node.queue_free()
	_chunks.erase(key)

# Build before the first blocking terrain job. The city's packed street index
# isn't available until later in startup. Workers only read these segments.
func _index_roads(city) -> void:
	var data: Dictionary = city.world_json
	if data.is_empty():
		data = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	var roads: Array = data.get("roads", [])
	# Native software Vulkan shares this terrain. Refine the drive without
	# adding a road to the city data used by vehicles or navigation.
	if not OS.has_feature("web"):
		roads = roads + [preload("res://world/memorial_hospital.gd").terrain_strip()]
		roads.append_array(preload("res://world/spinning_yard.gd").terrain_strips())
	for road in roads:
		if not city.ROAD_W.has(road["class"]): continue
		var radius: float = road.get("width_m", city.ROAD_W[road["class"]]) * 0.5
		if road.get("name") in city.MAIN: radius = 8.5
		# Include the cell's half diagonal plus room for joins at bends.
		var reach: float = radius + NEAR_STEP * T.px
		var pad: Vector2 = Vector2.ONE * (reach + NEAR_STEP * T.px)
		var pts: Array = road.pts
		for i in range(1, pts.size()):
			var a := Vector2(pts[i-1][0], pts[i-1][1])
			var b := Vector2(pts[i][0], pts[i][1])
			# A neighbouring cell can split an edge on this chunk's border.
			var lo := Vector2i(((a.min(b) - pad) / CH_M).floor())
			var hi := Vector2i(((a.max(b) + pad) / CH_M).floor())
			for y in range(lo.y, hi.y + 1):
				for x in range(lo.x, hi.x + 1):
					var key := Vector2i(x, y)
					if not _road_segments.has(key): _road_segments[key] = PackedVector3Array()
					var pairs: PackedVector3Array = _road_segments[key]
					pairs.append(Vector3(a.x, a.y, reach))
					pairs.append(Vector3(b.x, b.y, reach))

# --- worker: numbers only ---------------------------------------------------------------------------------

# A one-cell border makes both jobs choose identical edge midpoints when
# the road runs alongside or across a chunk boundary.
func _road_cells(segments: PackedVector3Array, org: Vector2, g: int, sp: float) -> PackedByteArray:
	var cells := PackedByteArray()
	cells.resize((g + 2) * (g + 2))
	var start := org - Vector2.ONE * sp * 0.5
	for s in range(0, segments.size(), 2):
		var a := Vector2(segments[s].x, segments[s].y)
		var b := Vector2(segments[s+1].x, segments[s+1].y)
		var radius := segments[s].z
		var lo := Vector2i(((a.min(b) - Vector2.ONE * radius - start) / sp).ceil()).max(Vector2i.ZERO)
		var hi := Vector2i(((a.max(b) + Vector2.ONE * radius - start) / sp).floor()).min(Vector2i.ONE * (g + 1))
		for j in range(lo.y, hi.y + 1):
			for i in range(lo.x, hi.x + 1):
				var k := j * (g + 2) + i
				if cells[k]: continue
				var p := start + Vector2(i, j) * sp
				if p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, a, b)) <= radius * radius:
					cells[k] = 1
	return cells

# Restore the skipped survey knots along streets. Use the same NW-SE
# diagonal as terrain.height() in all four subcells, including NE and SW.
# On the transition to grass only the edges touching a split cell need
# midpoints. Both cells share the same vertex on each such edge.
func _road_grid(cells: PackedByteArray, g: int, hs: PackedFloat32Array, fine: int, px: float,
		v: PackedVector3Array, nrm: PackedVector3Array, uv: PackedVector2Array, cols: PackedColorArray) -> PackedInt32Array:
	var mid := PackedInt32Array()
	mid.resize(hs.size())
	var midpoint := func(k: int, a: int, b: int) -> int:
		if mid[k]: return mid[k]
		mid[k] = v.size()
		var p := (v[a] + v[b]) * 0.5
		p.y = hs[k]
		v.append(p)
		nrm.append(Vector3(hs[k-1] - hs[k+1], 2.0 * px, hs[k-fine] - hs[k+fine]).normalized())
		uv.append((uv[a] + uv[b]) * 0.5)
		cols.append(cols[a].lerp(cols[b], 0.5))
		return mid[k]

	var idx := PackedInt32Array()
	var stride := g + 1
	var row := g + 2
	for j in g:
		for i in g:
			var cell := (j + 1) * row + i + 1
			var nw := j * stride + i
			var ne := nw + 1
			var sw := nw + stride
			var se := sw + 1
			var split := cells[cell] != 0
			if not (split or cells[cell-1] or cells[cell+1] or cells[cell-row] or cells[cell+row]):
				idx.append_array(PackedInt32Array([nw,ne,se, nw,se,sw]))
				continue
			# hs includes one extra sample on all sides for normals.
			var at := (j * 2 + 2) * fine + i * 2 + 2
			var center: int = midpoint.call(at, nw, se)
			var north: int = midpoint.call(at-fine, nw, ne) if split or cells[cell-row] else 0
			var east: int = midpoint.call(at+1, ne, se) if split or cells[cell+1] else 0
			var south: int = midpoint.call(at+fine, sw, se) if split or cells[cell+row] else 0
			var west: int = midpoint.call(at-1, nw, sw) if split or cells[cell-1] else 0
			_road_half(idx, nw, ne, se, north, east, center)
			_road_half(idx, se, sw, nw, south, west, center)
	return idx

# A coarse triangle a-b-c with a midpoint m on its diagonal a-c.
# Only newly appended vertices can be midpoints, so zero means unsplit.
func _road_half(idx: PackedInt32Array, a: int, b: int, c: int, ab: int, bc: int, m: int) -> void:
	if ab and bc:
		idx.append_array(PackedInt32Array([a,ab,m, ab,b,bc, ab,bc,m, m,bc,c]))
	elif ab:
		idx.append_array(PackedInt32Array([a,ab,m, ab,b,m, b,c,m]))
	elif bc:
		idx.append_array(PackedInt32Array([a,b,m, b,bc,m, bc,c,m]))
	else:
		idx.append_array(PackedInt32Array([a,b,m, b,c,m]))

func _job(kind: int, key: Vector2i, want_col: bool, holes: Array, out: Dictionary) -> void:
	var px: float = T.px
	var size_m := REG_M if kind == 1 else CH_M
	var step_px := FAR_STEP if kind == 1 else NEAR_STEP
	var org := Vector2(key) * size_m
	var n_px := int(size_m / px)         # pixels per side
	var g := n_px / step_px              # render cells per side
	var stride := g + 1
	# Near meshes need every heightmap pixel for their collider. A far mesh
	# needs just its render grid plus the same one-sample border for normals.
	var sample_px := 1 if kind == 0 else step_px
	var sample_m := sample_px * px
	var grid_step := step_px / sample_px
	var fine := n_px / sample_px + 3
	var cuts := _mesh_holes(org, size_m, sample_m, holes)
	var hs := PackedFloat32Array()
	hs.resize(fine * fine)
	for j in fine:
		var z := org.y + (j - 1) * sample_m
		for i in fine:
			var x := org.x + (i - 1) * sample_m
			hs[j * fine + i] = _h(x, z, cuts)
	var sink := FAR_DROP if kind == 1 else 0.0
	var cols := _colors(org, size_m, g, step_px, px, kind)
	var v := PackedVector3Array(); v.resize(stride * stride)
	var nrm := PackedVector3Array(); nrm.resize(stride * stride)
	var uv := PackedVector2Array(); uv.resize(stride * stride)
	var sp := step_px * px
	for j in stride:
		for i in stride:
			var x := i * sp
			var z := j * sp
			var at := (j * grid_step + 1) * fine + i * grid_step + 1
			var h := hs[at] - sink
			nrm[j * stride + i] = Vector3(hs[at - 1] - hs[at + 1], 2.0 * sample_m, hs[at - fine] - hs[at + fine]).normalized()
			v[j * stride + i] = Vector3(x, h, z)
			uv[j * stride + i] = Vector2(org.x + x, org.y + z) * 0.25  # match the trail and riverbank lawn
	var idx: PackedInt32Array
	if kind == 0 and grid_step == 2 and _road_segments.has(key):
		var cells := _road_cells(_road_segments[key], org, g, sp)
		idx = _road_grid(cells, g, hs, fine, px, v, nrm, uv, cols)
	else:
		idx.resize(g * g * 6)
		var k := 0
		for j in g:
			for i in g:
				var a := j * stride + i
				# the height() diagonal: nw-ne-se and nw-se-sw
				idx[k] = a; idx[k + 1] = a + 1; idx[k + 2] = a + stride + 1
				idx[k + 3] = a; idx[k + 4] = a + stride + 1; idx[k + 5] = a + stride
				k += 6
	out.v = v; out.n = nrm; out.c = cols; out.uv = uv; out.i = idx
	if kind == 0 and want_col:
		var m := PackedFloat32Array(); m.resize((CH_PX + 1) * (CH_PX + 1))
		for j in CH_PX + 1:
			for i in CH_PX + 1:
				m[j * (CH_PX + 1) + i] = hs[(j + 1) * fine + i + 1] / px  # the shape is scaled by px
		out.h = m

# The Falls Park cutouts cover only a few chunks. Test the entire sampling
# area in each cutout's local space before walking thousands of grid points.
func _mesh_holes(org: Vector2, size_m: float, margin: float, holes: Array) -> Array:
	var cuts := []
	var width := size_m + margin * 2
	var area := AABB(Vector3(org.x - margin, 0, org.y - margin), Vector3(width, 0, width))
	for e in holes:
		var inv := (e[0] as Transform3D).affine_inverse()
		var bounds := inv * area
		var half: Vector2 = e[1]
		if bounds.end.x >= -half.x and bounds.position.x <= half.x and bounds.end.z >= -half.y and bounds.position.z <= half.y:
			cuts.append([inv, half])
	return cuts

func _h(x: float, z: float, cuts: Array) -> float:
	var h: float = T._base_height(x, z)
	for e in cuts:
		var l: Vector3 = e[0] * Vector3(x, 0, z)
		if absf(l.x) <= e[1].x and absf(l.z) <= e[1].y:
			return h - HOLE_DROP
	return h

# Vertex colours: the control map's base layer colour lerped toward the aerial (terrain.gd _far_mesh's recipe).
func _colors(org: Vector2, size_m: float, g: int, step_px: int, px: float, kind: int) -> PackedColorArray:
	var stride := g + 1
	var cols := PackedColorArray(); cols.resize(stride * stride)
	var rs := int(REG_M / px)
	# The inclusive right edge returns to the neighboring region on every row.
	# Decode each of the up to four touched regions only once per mesh job.
	var regions := {}
	var raw := PackedByteArray()
	var raw_loc := Vector2i(1 << 30, 0)
	var have_aer: bool = T._aer_ready
	var north: float = T.origin.y
	for j in stride:
		for i in stride:
			var x := org.x + i * step_px * px
			var z := org.y + j * step_px * px
			var loc := Vector2i(floori(x / REG_M), floori(z / REG_M))
			if loc != raw_loc:
				raw_loc = loc
				if not regions.has(loc):
					var blob: PackedByteArray = T._ctl_blob(loc)
					regions[loc] = blob.decompress(rs * rs * 4, FileAccess.COMPRESSION_DEFLATE) if not blob.is_empty() else PackedByteArray()
				raw = regions[loc]
			var id := 0
			if not raw.is_empty():
				var px_i := clampi(int((x - loc.x * REG_M) / px), 0, rs - 1)
				var pz_i := clampi(int((z - loc.y * REG_M) / px), 0, rs - 1)
				id = clampi(raw.decode_u32((pz_i * rs + px_i) * 4) >> 27 & 0x1F, 0, T.FAR_COL.size() - 1)
			var c: Color = T.FAR_COL[id]
			if have_aer:
				c = c.lerp(T.aerial_far_fine(x, z), T.AERIAL_FAR_K)
			if z < north:
				c = c.lerp(T.FAR_COL[1], clampf((north - z) / 180.0, 0.0, 1.0) * 0.85)
			cols[j * stride + i] = c
	return cols
