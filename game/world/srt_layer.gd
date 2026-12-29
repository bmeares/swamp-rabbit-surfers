extends Node3D
# b40 ROBUST (Bennett: "riding the SRT, the trees AND the trail vanish"): a persistent, low-cost stand-in for every trail
# ribbon (the Swamp Rabbit Trail and its spurs: world.json "trail"), per 256 m streaming tile, drawn only while that tile's
# own meshes are not ready (never built yet, or still being built by the pump). So the asphalt is always there however fast
# the rider outruns the tile pump; it is never drawn together with the real ribbon (no double draw, no z-fighting).
#   - the same segments, tile assignment (segment midpoint, as _ribbons / _st), width, centre-line code, UV layout and
#     trail.gdshader material as the tile's own trail ribbon; 4 m pieces draped on surface_y(under) + Y.trail, no
#     subdivision, no colliders (Terrain3D carries the rider)
#   - left out where the tile's ribbon is left out too: truss bridges, landmark decks, the Springer St tunnel, painted crossings
#   - meshes are made a few per frame (BUILD_MS, nearest tile to the camera first; more under the loading still), so the
#     ring round the rider is there first and the whole network within a few seconds of play
#   - drawn to the tier's stream radius (where the real ribbon would be): nothing new appears in the distance
# Off on dedicated servers. A / B: -- --no-srt-layer.
const PIECE := 4.0
const BUILD_MS := 0.5
const LOAD_BUILD_MS := 6.0
const STREAM_MS := 2.0  # world_builder.STREAM_BUDGET_MS: a higher pump budget means a loading screen is up
const LIFT := 0.02  # over the ribbon's own height: its 4 m pieces are not subdivided over terrain bumps

var w: Node3D
var _segs := {}    # Vector2i tile -> Array of [a, b, u0, width, code]
var _todo: Array = []  # tiles still to mesh
var _todo_sorted_at := Vector2.INF
var nodes := {}    # Vector2i -> MeshInstance3D (only tiles with at least one piece)
var done := {}     # Vector2i -> true once meshed (with or without pieces)
var _mat: Material
var _range := 900.0
var _up := 0.22
var _kind := "trail"
var stats := {"tiles": 0, "meshed": 0, "pieces": 0, "shown": 0, "build_ms": 0.0}

static func disabled() -> bool:
	return "--no-srt-layer" in OS.get_cmdline_user_args()

func _init(world: Node3D, kind := "trail") -> void:
	w = world
	_kind = kind
	name = "srt_layer" if kind == "trail" else kind + "_layer"

func setup(roads_range: float, y_trail: float) -> void:
	_up = y_trail + LIFT
	for pass_ in w._passes:
		if pass_[0] != _kind:
			continue
		_up = float(pass_[3]) + LIFT
		var lines: Array = pass_[1]
		var ws: PackedFloat32Array = pass_[2]
		var cs: PackedFloat32Array = pass_[5]
		for li in lines.size():
			var line: PackedVector2Array = lines[li]
			var u := 0.0
			for i in line.size() - 1:
				var a := line[i]
				var b := line[i + 1]
				var k: Vector2i = w._tkey((a + b) / 2.0)
				_segs.get_or_add(k, []).append([a, b, u, ws[li], cs[li]])
				u += a.distance_to(b)
		break
	_todo = _segs.keys()
	stats.tiles = _todo.size()
	_mat = w._surf("trail" if _kind == "trail" else "streets")
	_range = minf(roads_range, float(w.tier.stream))

const NOWHERE := Vector2i(1 << 30, 0)
var _seen_built := -1
var _seen_nodes := -1
var _seen_cur := NOWHERE
var _watch_t := 0.0

func _process(dt: float) -> void:
	if not w._boot_complete:
		return
	var cam := get_viewport().get_camera_3d()
	var c: Vector2 = Vector2(cam.global_position.x, cam.global_position.z) if cam else w.stream_focus
	if not _todo.is_empty():
		_build_some(c, LOAD_BUILD_MS if w.pump_budget_ms > STREAM_MS else BUILD_MS)
	# Two hundred stand-ins, and only a finished or removed tile changes any of them; the tile being built is watched
	# in every picture, everything else when the list of tiles changed (and twice a second in any case).
	var cur: Vector2i = w._cur.k if not w._cur.is_empty() else NOWHERE
	_watch_t -= dt
	if w._built.size() == _seen_built and nodes.size() == _seen_nodes and cur == _seen_cur and _watch_t > 0.0:
		if nodes.has(cur):
			var n: MeshInstance3D = nodes[cur]
			var on: bool = not tile_ready(cur)
			if n.visible != on:
				n.visible = on
				stats.shown += 1 if on else -1
		return
	_seen_built = w._built.size(); _seen_nodes = nodes.size(); _seen_cur = cur; _watch_t = 0.5
	var shown := 0
	for k: Vector2i in nodes:
		var on: bool = not tile_ready(k)
		var n: MeshInstance3D = nodes[k]
		if n.visible != on:
			n.visible = on
		shown += int(on)
	stats.shown = shown

# Main St hands off once its ground uploads finish, without waiting for trees
# and furniture in the same tile. The trail retains its original tile handoff.
func tile_ready(k: Vector2i) -> bool:
	if not w._built.has(k): return false
	if w._cur.is_empty() or w._cur.k != k: return true
	if _kind == "trail": return false
	if w._cur.get("main_st_surface_ready", false): return true
	var pending: Array = w._cur.items
	for i in range(int(w._cur.i), pending.size()):
		var method: String = pending[i].get_method()
		if method in ["_ribbon_emit", "_polys_emit", "_water_emit", "_marks_emit", "_tile_surface_commit"] or method.begins_with("_cm_") or method.begins_with("_cache_"):
			return false
	# Later furniture uploads must not bring the stand-in back over the road.
	w._cur.main_st_surface_ready = true
	return true

# Is the trail of the segment whose midpoint is in tile k drawn (its tile or this stand-in)?
func covers(k: Vector2i) -> bool:
	return tile_ready(k) or done.has(k)

# Mesh tiles nearest c first, within budget_ms (sync: all of them, for checks).
func build_all() -> void:
	_build_some(w.stream_focus, -1.0)

func _build_some(c: Vector2, budget_ms: float) -> void:
	var t0 := Time.get_ticks_usec()
	if _todo_sorted_at == Vector2.INF or c.distance_to(_todo_sorted_at) > 64.0:
		_todo_sorted_at = c
		_todo.sort_custom(func(a: Vector2i, b: Vector2i): return w._tile_dist(a, [c]) > w._tile_dist(b, [c]))  # nearest last (pop_back)
	while not _todo.is_empty():
		var k: Vector2i = _todo.pop_back()
		_mesh_tile(k)
		if budget_ms >= 0.0 and Time.get_ticks_usec() - t0 > budget_ms * 1000.0:
			break
	stats.build_ms += (Time.get_ticks_usec() - t0) / 1000.0

func _mesh_tile(k: Vector2i) -> void:
	done[k] = true
	stats.meshed += 1
	var up := _up
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var under := _kind == "trail"
	var clip: bool = under and (not w.trail_bridges.is_empty() or not w._span_geo.is_empty())
	var xing: bool = under and not w._trail_x.is_empty()
	for s: Array in _segs.get(k, []):
		var a: Vector2 = s[0]
		var b: Vector2 = s[1]
		var L := a.distance_to(b)
		if L < 0.01:
			continue
		var hw: float = s[3] * 0.5
		var side: Vector2 = (b - a).orthogonal().normalized() * hw  # left of the direction (v = 1 on the left, as _ribbon_emit)
		var fitted_near: bool = under and w._near_trail_deck(a,b)
		var n := ceili(L / (.5 if fitted_near else PIECE))
		var ya := 0.0
		for i in n + 1:
			var t := float(i) / n
			var q := a.lerp(b, t)
			var y: float = w.surface_y(q, under) + up
			var site: Dictionary = w._overpass_at(q) if under else w.OVERPASSES.NONE
			if not site.is_empty():
				var approach: float = w.OVERPASSES.end_lift(site, q, w.Y.trail)
				if approach >= 0.: y += approach - w.Y.trail
			elif fitted_near and w.CLEVELAND_CROSSINGS.PARK.has_point(q):
				var approach: float = w.CLEVELAND_CROSSINGS.end_lift(q)
				if approach >= 0.: y += approach - w.Y.trail
			if i > 0:
				var mid := a.lerp(b, (float(i) - 0.5) / n)
				var fitted_deck: bool = fitted_near and not is_nan(w._trail_deck_y(mid))
				var skip: bool = fitted_deck or (clip and (w._on_bridge(mid) >= 0 or w._on_span(mid, 3.5, b - a))) or (under and w.in_tunnel(mid)) or (xing and w._trail_x_core(mid))
				if not skip:
					var p0 := a.lerp(b, float(i - 1) / n)
					var u0: float = s[2] + L * float(i - 1) / n
					var u1: float = s[2] + L * t
					var r0 := Vector3(p0.x - side.x, ya, p0.y - side.y)
					var l0 := Vector3(p0.x + side.x, ya, p0.y + side.y)
					var r1 := Vector3(q.x - side.x, y, q.y - side.y)
					var l1 := Vector3(q.x + side.x, y, q.y + side.y)
					for v in [[r0, u0, 0.0], [l1, u1, 1.0], [r1, u1, 0.0], [r0, u0, 0.0], [l0, u0, 1.0], [l1, u1, 1.0]]:
						verts.append(v[0])
						uvs.append(Vector2(v[1], v[2]))
						uv2s.append(Vector2(s[4], s[3]))
					stats.pieces += 1
			ya = y
	if verts.is_empty():
		return
	# up-facing winding (Godot: clockwise front faces seen from above)
	var cr := (verts[1] - verts[0]).cross(verts[2] - verts[0])
	if cr.y > 0.0:
		for i in range(0, verts.size(), 3):
			var tv := verts[i + 1]; verts[i + 1] = verts[i + 2]; verts[i + 2] = tv
			var tu := uvs[i + 1]; uvs[i + 1] = uvs[i + 2]; uvs[i + 2] = tu
			var t2 := uv2s[i + 1]; uv2s[i + 1] = uv2s[i + 2]; uv2s[i + 2] = t2
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	normals.fill(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	if not under:
		var colors := PackedColorArray()
		colors.resize(verts.size())
		colors.fill(w._street_col(_kind))
		arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.name = "%s_%d_%d" % ["srt" if under else _kind, k.x, k.y]
	mi.mesh = mesh
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = _range
	mi.visible = not tile_ready(k)
	add_child(mi)
	nodes[k] = mi
