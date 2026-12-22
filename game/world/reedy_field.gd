extends RefCounted
## The Reedy in Falls Park as heights: the bank, the top of the stones and walls on it, and the water's level, every half
## metre in the falls' own frame (landmarks.json falls_park: +x west, +y up, +z upriver; world_builder.falls is its transform).
## assets-src/landmarks/falls_2026.py writes data/falls_field.bin together with the model, so whoever asks here (riders,
## swimmers, neighbors, ducks, grass) stands on exactly what is drawn. Every height is in that frame; NAN = nothing there.
const FILE := "res://data/falls_field.bin"
static var boxes: Array[Rect2] = []   # what the model's ground covers; Terrain3D has a hole under it
static var _land := PackedFloat32Array()
static var _tops := PackedFloat32Array()
static var _river := PackedFloat32Array()
static var _g := PackedFloat32Array()   # x0 z0 step nx nz of the first two
static var _w := PackedFloat32Array()   # and of the river, which reaches past the ground at both ends
static var _c := PackedFloat32Array()   # and of the lawn's tint
static var _tint: Texture2D

static func ready() -> bool:   # reads the file once; the world builder calls it before any worker thread can ask
	if not _land.is_empty():
		return true
	var raw := FileAccess.get_file_as_bytes(FILE)
	if raw.size() < 64:
		push_error("The heights of Falls Park are missing: " + FILE)
		return false
	var head := raw.slice(0, 64).to_float32_array()
	_g = head.slice(0, 5)
	_w = head.slice(5, 10)
	_c = head.slice(10, 15)
	var at := 64 + int(head[15]) * 16
	var q := raw.slice(64, at).to_float32_array()
	boxes.clear()
	for i in range(0, q.size(), 4):
		boxes.append(Rect2(q[i], q[i + 2], q[i + 1] - q[i], q[i + 3] - q[i + 2]))
	var n := int(_g[3]) * int(_g[4]) * 4
	_tops = raw.slice(at + n, at + n * 2).to_float32_array()
	var end := at + n * 2 + int(_w[3]) * int(_w[4]) * 4
	_river = raw.slice(at + n * 2, end).to_float32_array()
	var rgb := raw.slice(end, end + int(_c[3]) * int(_c[4]) * 12).to_float32_array()
	var im := Image.create_empty(int(_c[3]), int(_c[4]), false, Image.FORMAT_RGBA8)
	for i in rgb.size() / 3:
		im.set_pixel(i % int(_c[3]), i / int(_c[3]), Color(rgb[i * 3], rgb[i * 3 + 1], rgb[i * 3 + 2]) / 2.0)
	_tint = ImageTexture.create_from_image(im)
	_land = raw.slice(at, at + n).to_float32_array()
	return true

static func paint(m: ShaderMaterial):   # the lawn's tint from the aerial picture, as the land around has it (reedy_ground.gdshader)
	if ready() and _tint:
		m.set_shader_parameter("tint_tex", _tint)
		m.set_shader_parameter("tint_box", Vector4(_c[0] - _c[2] * .5, _c[1] - _c[2] * .5, 1.0 / (_c[2] * _c[3]), 1.0 / (_c[2] * _c[4])))

static func inside(l: Vector2, margin := 0.0) -> bool:   # over the model's own ground
	for b in boxes:
		if l.x >= b.position.x - margin and l.x <= b.end.x + margin and l.y >= b.position.y - margin and l.y <= b.end.y + margin:
			return true
	return false

static func distance(l: Vector2) -> float:   # metres to the model's ground, 0 on it
	var d := INF
	for b in boxes:
		d = minf(d, l.distance_to(l.clamp(b.position, b.end)))
	return d

static func ground(l: Vector2) -> float:   # the bank, the river bed, the paving
	return _at(_land, l)

static func top(l: Vector2) -> float:   # the same with the stones and walls standing on it
	return _at(_tops, l)

static func water(l: Vector2) -> float:   # the level of the pool, chute or river here
	var i := roundi((l.x - _w[0]) / _w[2]) if not _w.is_empty() else -1
	var j := roundi((l.y - _w[1]) / _w[2]) if i >= 0 else -1
	return _river[j * int(_w[3]) + i] if i >= 0 and j >= 0 and i < int(_w[3]) and j < int(_w[4]) else NAN

static func _at(h: PackedFloat32Array, l: Vector2) -> float:   # between the four samples around; at an edge, between those that exist
	if h.is_empty() or not inside(l, 0.002):
		return NAN
	var nx := int(_g[3])
	var u := clampf((l.x - _g[0]) / _g[2], 0.0, nx - 1.001)
	var v := clampf((l.y - _g[1]) / _g[2], 0.0, _g[4] - 1.001)
	var i := int(u)
	var j := int(v)
	var k := j * nx + i
	var fu := u - i
	var fv := v - j
	var y := lerpf(lerpf(h[k], h[k + 1], fu), lerpf(h[k + nx], h[k + nx + 1], fu), fv)
	if not is_nan(y):
		return y
	var sum := 0.0
	var weight := 0.0
	for e: Array in [[k, (1.0 - fu) * (1.0 - fv)], [k + 1, fu * (1.0 - fv)], [k + nx, (1.0 - fu) * fv], [k + nx + 1, fu * fv]]:
		if not is_nan(h[e[0]]):
			sum += h[e[0]] * (e[1] + 1e-6)
			weight += e[1] + 1e-6
	return sum / weight if weight > 0.0 else NAN
