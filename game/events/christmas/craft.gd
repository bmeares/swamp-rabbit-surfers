extends RefCounted
# A small workbench for everything made for Christmas: presents and bows, garlands, the star, the sleigh. Rounded shapes with
# the color in their corners, gathered into one mesh. tools/bake_christmas.gd uses it; the game loads the finished meshes.
# Surfaces: PAINT (matte), GLOW (little lamps), METAL (bells, runners).
const PAINT := 0
const GLOW := 1
const METAL := 2

static var _materials: Array[Material] = []
var _tools: Array[SurfaceTool] = []
var _used := [false, false, false]
var frame := Transform3D.IDENTITY   # everything that follows is placed in here

func _init():
	for i in 3:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools.append(tool)

static func materials() -> Array[Material]:
	if _materials.is_empty():
		for i in 3:
			if i == GLOW:
				var lamp := ShaderMaterial.new()
				lamp.shader = load("res://events/christmas/lamp.gdshader")
				_materials.append(lamp)
				continue
			var m := StandardMaterial3D.new()
			m.vertex_color_use_as_albedo = true
			m.vertex_color_is_srgb = true
			m.roughness = .78 if i == PAINT else .34
			m.metallic = .62 if i == METAL else 0.0
			_materials.append(m)
	return _materials

func _corner(s: int, at: Vector3, normal: Vector3, color: Color, uv := Vector2.ZERO):
	_used[s] = true
	var tool := _tools[s]
	tool.set_color(color)
	tool.set_normal((frame.basis * normal).normalized())
	tool.set_uv(uv)
	tool.add_vertex(frame * at)

# Three corners, turned so that the side the normals point to is the one that is seen.
func _tri(s: int, at: Array, normals: Array, color: Color, uvs := []):
	var order := [0, 1, 2]
	var out: Vector3 = normals[0] + normals[1] + normals[2]
	if (at[1] - at[0]).cross(at[2] - at[0]).dot(out) > 0.0: order = [0, 2, 1]
	if frame.basis.determinant() < 0.0: order.reverse()
	for k: int in order: _corner(s, at[k], normals[k], color, uvs[k] if not uvs.is_empty() else Vector2.ZERO)

# A net of points with normals, row by row.
func net(rows: Array, normals: Array, color: Color, s := PAINT, uvs := []):
	for j in rows.size() - 1:
		for i in rows[j].size() - 1:
			for half in [[Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1)], [Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]]:
				var at := []; var n := []; var uv := []
				for q: Vector2i in half:
					at.append(rows[j + q.y][i + q.x])
					n.append(normals[j + q.y][i + q.x])
					if not uvs.is_empty(): uv.append(uvs[j + q.y][i + q.x])
				if (at[0] as Vector3).is_equal_approx(at[1]) or (at[1] as Vector3).is_equal_approx(at[2]) or (at[0] as Vector3).is_equal_approx(at[2]): continue
				_tri(s, at, n, color, uv)

# A box with soft edges, standing on `at` (the middle of its floor). UV in meters, for wrapping paper.
func box(at: Vector3, size: Vector3, color: Color, soft := .02, s := PAINT, turn := Basis.IDENTITY):
	var h := size * .5
	soft = minf(soft, minf(h.x, minf(h.y, h.z)) * .98)
	var middle := at + turn * (Vector3.UP * h.y)
	for face in 6:
		var a := face / 2                      # the axis this side looks along
		var way := 1.0 if face % 2 == 0 else -1.0
		var u := (a + 1) % 3
		var v := (a + 2) % 3
		var rows := []; var normals := []; var uvs := []
		for q in _stops(h[v], soft):
			var row := []; var row_n := []; var row_uv := []
			for r in _stops(h[u], soft):
				var p := Vector3.ZERO
				p[a] = h[a] * way
				p[u] = r * way                    # turned with the side, so that every side faces out
				p[v] = q
				var core := p.clamp(-h + Vector3.ONE * soft, h - Vector3.ONE * soft)
				var n := (p - core).normalized()
				row.append(middle + turn * (core + n * soft))
				row_n.append(turn * n)
				var flat := Vector2(p.x, p.z) if a == 1 else Vector2(p.z if a == 0 else p.x, -p.y)
				row_uv.append(flat + Vector2(.31 * face, .17 * face))
			rows.append(row); normals.append(row_n); uvs.append(row_uv)
		net(rows, normals, color, s, uvs)

func _stops(half: float, soft: float) -> Array:
	if soft < .0055: return [-half, -half + soft, half - soft, half]      # small parts need no round edges
	return [-half, -half + soft * .30, -half + soft, half - soft, half - soft * .30, half]

func orb(at: Vector3, size: Vector3, color: Color, s := PAINT, turn := Basis.IDENTITY, around := 14, rings := 8):
	var rows := []; var normals := []
	for j in rings + 1:
		var a := PI * j / rings
		var row := []; var row_n := []
		for i in around + 1:
			var b := -TAU * i / around
			var n := Vector3(sin(a) * cos(b), cos(a), sin(a) * sin(b))
			row.append(at + turn * (n * size))
			row_n.append(turn * (n / size).normalized())
		rows.append(row); normals.append(row_n)
	net(rows, normals, color, s)

# Turned on a lathe around Y: [[radius, height], ...] from the bottom up. A repeated point makes a hard edge.
func lathe(at: Vector3, profile: Array, color: Color, s := PAINT, turn := Basis.IDENTITY, around := 18):
	var rows := []; var normals := []; var uvs := []
	var wide := 0.0
	for ring in profile: wide = maxf(wide, float(ring[0]))
	for j in range(profile.size() - 1, -1, -1):
		var here := Vector2(profile[j][0], profile[j][1])
		var under := here; var over := here
		for k in range(j - 1, -1, -1):
			under = Vector2(profile[k][0], profile[k][1])
			if not under.is_equal_approx(here): break
		for k in range(j + 1, profile.size()):
			over = Vector2(profile[k][0], profile[k][1])
			if not over.is_equal_approx(here): break
		if j > 0 and here.is_equal_approx(Vector2(profile[j - 1][0], profile[j - 1][1])): under = here
		if j < profile.size() - 1 and here.is_equal_approx(Vector2(profile[j + 1][0], profile[j + 1][1])): over = here
		var along := (over - under).normalized()
		var row := []; var row_n := []; var row_uv := []
		for i in around + 1:
			var b := -TAU * i / around
			row.append(at + turn * Vector3(here.x * cos(b), here.y, here.x * sin(b)))
			row_n.append(turn * Vector3(along.y * cos(b), -along.x, along.y * sin(b)).normalized())
			row_uv.append(Vector2(-b * wide, -here.y))
		rows.append(row); normals.append(row_n); uvs.append(row_uv)
	net(rows, normals, color, s, uvs)

# Along a curve through `points`: wide × thick, both may be one number or a list. `side` is the direction of the width at the
# start (it is carried along the curve). Ribbons, runners, ropes, garlands.
func trail(points: Array, wide, thick, color: Color, s := PAINT, side := Vector3.BACK, steps := 5, around := 8, closed := false):
	var centers := []; var w := []; var t := []
	var last := points.size() - 1
	for j in last:
		for i in steps:
			var u := float(i) / steps
			var before: Vector3 = points[j - 1] if j > 0 else (points[last - 1] if closed else points[0])
			var after: Vector3 = points[j + 2] if j + 2 <= last else (points[1] if closed else points[last])
			centers.append((points[j] as Vector3).cubic_interpolate(points[j + 1], before, after, u))
			w.append(lerpf(wide[j], wide[j + 1], u) if wide is Array else float(wide))
			t.append(lerpf(thick[j], thick[j + 1], u) if thick is Array else float(thick))
	centers.append(points[last])
	w.append(float(wide[last]) if wide is Array else float(wide))
	t.append(float(thick[last]) if thick is Array else float(thick))
	var rows := []; var normals := []
	var across := side
	for j in centers.size():
		var along: Vector3 = (centers[mini(j + 1, centers.size() - 1)] - centers[maxi(j - 1, 0)]).normalized()
		across = (across - along * across.dot(along)).normalized()
		var up := across.cross(along)
		var row := []; var row_n := []
		for i in around + 1:
			var b := TAU * i / around
			row.append(centers[j] + across * cos(b) * w[j] * .5 + up * sin(b) * t[j] * .5)
			row_n.append((across * cos(b) / maxf(w[j], .001) + up * sin(b) / maxf(t[j], .001)).normalized())
		rows.append(row); normals.append(row_n)
	net(rows, normals, color, s)

# A flat shape with a soft rim: cookies, stars, signs. The outline runs around the middle, in X and Y; it faces +Z.
func plate(outline: PackedVector2Array, thick: float, color: Color, s := PAINT, soft := .3, back := true):
	var count := outline.size()
	var area := 0.0
	for i in count: area += outline[i].cross(outline[(i + 1) % count])
	if area < 0.0: outline.reverse()
	var out := []
	for i in count:
		var along := (outline[(i + 1) % count] - outline[(i - 1 + count) % count]).normalized()
		out.append(Vector3(along.y, -along.x, 0))
	var rows := []; var normals := []
	for step in [[-.5, soft, -1.0], [-.5 + soft * .5, 0.0, -.25], [.5 - soft * .5, 0.0, .25], [.5, soft, 1.0]]:
		var row := []; var row_n := []
		for i in count + 1:
			var k := i % count
			var p := outline[k]
			row.append(Vector3(p.x, p.y, step[0] * thick) - out[k] * float(step[1]) * thick)
			row_n.append((out[k] * (1.0 - absf(step[2]) * .5) + Vector3(0, 0, step[2])).normalized())
		rows.append(row); normals.append(row_n)
	net(rows, normals, color, s)
	var cut := Geometry2D.triangulate_polygon(outline)
	for i in range(0, cut.size(), 3):
		for side in ([1.0, -1.0] if back else [1.0]):
			var at := []
			for k in 3:
				var p := outline[cut[i + k]]
				at.append(Vector3(p.x, p.y, thick * .5 * side) - out[cut[i + k]] * soft * thick)
			_tri(s, at, [Vector3.BACK * side, Vector3.BACK * side, Vector3.BACK * side], color)

func mesh() -> ArrayMesh:
	var m := ArrayMesh.new()
	for s in 3:
		if not _used[s]: continue
		_tools[s].index()
		_tools[s].commit(m)
		m.surface_set_material(m.get_surface_count() - 1, materials()[s])
		m.surface_set_name(m.get_surface_count() - 1, ["paint", "glow", "metal"][s])
	return m
