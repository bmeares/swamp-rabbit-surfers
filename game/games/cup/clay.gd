extends RefCounted
## Builds one painted mesh out of soft-edged parts, quickly. Colors run from `low` at the bottom to `high` at the top of each part.
## The alpha of a color is its stuff, see clay.gdshader: 1 matte, .9 brick, .8 stone, .75 tint, .5 glossy, .25 glows.
var xf := Transform3D()
var v := PackedVector3Array()
var nn := PackedVector3Array()
var c := PackedColorArray()
var ix := PackedInt32Array()
static var _mat: ShaderMaterial
static var _box := []

static func paint() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://games/cup/clay.gdshader")
	return _mat
static func a(col: Color, alpha: float) -> Color: return Color(col, alpha)

func at(p: Vector3, yaw := 0.0, size := Vector3.ONE):
	xf = Transform3D(Basis(Vector3.UP, yaw).scaled_local(size), p)
	return self
func _v(p: Vector3, n: Vector3, col: Color):
	v.append(xf * p); nn.append((xf.basis * n).normalized()); c.append(col)

## Corners counterclockwise as seen from outside, a b at the bottom.
func quad(p: Vector3, q: Vector3, r: Vector3, s: Vector3, low: Color, high = null):
	var n := (q - p).cross(s - p).normalized()
	var k := v.size()
	var top: Color = low if high == null else high
	_v(p, n, low); _v(q, n, low); _v(r, n, top); _v(s, n, top)
	ix.append_array([k, k + 2, k + 1, k, k + 3, k + 2])

func tri(p: Vector3, q: Vector3, r: Vector3, col: Color):
	var n := (q - p).cross(r - p).normalized()
	var k := v.size()
	_v(p, n, col); _v(q, n, col); _v(r, n, col)
	ix.append_array([k, k + 2, k + 1])

## A box with soft edges: `p` is the middle of its underside.
func box(p: Vector3, size: Vector3, low: Color, high = null, soft := .06, tilt := Vector3.ZERO):
	if _box.is_empty(): _make_box()
	var h := size * .5
	soft = minf(soft, minf(h.x, minf(h.y, h.z)) * .9)
	var top: Color = low if high == null else high
	var k := v.size()
	var b := Basis.from_euler(tilt) if tilt != Vector3.ZERO else Basis()
	for q in _box[0]:
		var s: Vector3 = q[0]
		var ax: int = q[1]
		var o := s * (h - Vector3.ONE * soft)
		o[ax] = s[ax] * h[ax]
		var n := Vector3.ZERO
		n[ax] = s[ax]
		_v(b * o + p + Vector3.UP * h.y, b * n, low if s.y < 0 else top)
	for i in _box[1]: ix.append(k + i)

static func _make_box():       # 8 corners, each once for x, y and z: faces stay flat, the edges between them look round
	var pts := []
	var find := {}
	for q in 8:
		var s := Vector3(1 if q & 1 else -1, 1 if q & 2 else -1, 1 if q & 4 else -1)
		for ax in 3:
			find[[q, ax]] = pts.size()
			pts.append([s, ax])
	var idx := []
	var pos := func(i: int) -> Vector3:
		var o: Vector3 = pts[i][0] * .8
		o[pts[i][1]] = pts[i][0][pts[i][1]]
		return o
	var add := func(l: Array):      # a flat polygon in ring order, turned the right way round
		var n: Vector3 = (pos.call(l[1]) - pos.call(l[0])).cross(pos.call(l[2]) - pos.call(l[0]))
		if n.dot(pos.call(l[0])) > 0: l.reverse()
		for i in range(1, l.size() - 1): idx.append_array([l[0], l[i], l[i + 1]])
	for ax in 3:
		var u := 1 << ((ax + 1) % 3)
		var w := 1 << ((ax + 2) % 3)
		for s in [0, 1 << ax]:
			add.call([find[[s, ax]], find[[s | u, ax]], find[[s | u | w, ax]], find[[s | w, ax]]])
		for e in [0, u, w, u | w]:      # the edge along ax between the two others
			var ax1 := (ax + 1) % 3
			var ax2 := (ax + 2) % 3
			add.call([find[[e, ax1]], find[[e | (1 << ax), ax1]], find[[e | (1 << ax), ax2]], find[[e, ax2]]])
	for q in 8: add.call([find[[q, 0]], find[[q, 1]], find[[q, 2]]])
	_box = [pts, idx]

## Upright, round, `p` the middle of its foot. A list of [radius, height] makes any turned shape.
func turned(p: Vector3, prof: Array, seg: int, low: Color, high = null, b := Basis()):
	var top: Color = low if high == null else high
	var y0: float = prof[0][1]
	var y1: float = prof[-1][1]
	var k := v.size()
	for j in prof.size():
		var before: Array = prof[maxi(0, j - 1)]
		var after: Array = prof[mini(prof.size() - 1, j + 1)]
		var d := Vector2(after[0] - before[0], after[1] - before[1]).normalized()
		var col: Color = low.lerp(top, (prof[j][1] - y0) / maxf(.001, y1 - y0)) if prof[j].size() < 3 else prof[j][2]
		for i in seg + 1:
			var w := TAU * i / seg
			_v(p + b * Vector3(cos(w) * prof[j][0], prof[j][1], sin(w) * prof[j][0]), b * Vector3(cos(w) * d.y, -d.x, sin(w) * d.y), col)
	for j in prof.size() - 1:
		for i in seg:
			var q := k + j * (seg + 1) + i
			ix.append_array([q, q + 1, q + seg + 1, q + 1, q + seg + 2, q + seg + 1])

func pole(p: Vector3, r: float, h: float, low: Color, high = null, r1 := -1.0, seg := 8, b := Basis()):
	var e := r if r1 < 0 else r1
	var s := minf(minf(r, e) * .4, h * .2)
	turned(p, [[0, 0], [r - s, 0], [r, s], [e, h - s], [e - s, h], [0, h]] if e > .02 else [[0, 0], [r, 0], [0, h]], seg, low, high, b)

func ball(p: Vector3, r: Vector3, low: Color, high = null, seg := 10, rings := 6):
	var top: Color = low if high == null else high
	var k := v.size()
	for j in rings + 1:
		var w := PI * j / rings
		for i in seg + 1:
			var u := TAU * i / seg
			var n := Vector3(cos(u) * sin(w), -cos(w), sin(u) * sin(w))
			_v(p + n * r, n / r, low.lerp(top, j / float(rings)))
	for j in rings:
		for i in seg:
			var q := k + j * (seg + 1) + i
			ix.append_array([q, q + 1, q + seg + 1, q + 1, q + seg + 2, q + seg + 1])

## A stick from a to b.
func stick(from: Vector3, to: Vector3, r: float, col: Color, seg := 6, high = null):
	var d := to - from
	var y := d.normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < .9 else Vector3.RIGHT).normalized()
	turned(from, [[0, 0], [r, 0], [r, d.length()], [0, d.length()]], seg, col, high, Basis(x, y, x.cross(y)))

## Pulls a cross-section [[out, up], ...] along a row of [place, direction out]. `col` is one color or a Callable(i) -> [low, high].
func pull(row: Array, prof: Array, col, closed_ends := true):
	var y0 := INF
	var y1 := -INF
	for q in prof: y0 = minf(y0, q[1]); y1 = maxf(y1, q[1])
	var flip := false
	if row.size() > 1: flip = (row[1][0] - row[0][0]).cross(Vector3.UP).dot(row[0][1]) < 0       # the outside is on the left
	for i in row.size() - 1:
		var cc: Array = col.call(i) if col is Callable else [col, col]
		var k := v.size()
		for e in 2:
			var o: Array = row[i + e]
			for j in prof.size():
				var b: Array = prof[maxi(0, j - 1)]
				var f: Array = prof[mini(prof.size() - 1, j + 1)]
				var d := Vector2(f[0] - b[0], f[1] - b[1]).normalized()
				_v(o[0] + o[1] * prof[j][0] + Vector3.UP * prof[j][1], o[1] * -d.y + Vector3.UP * d.x, cc[0].lerp(cc[1], (prof[j][1] - y0) / maxf(.001, y1 - y0)))
		var m := prof.size()
		for j in m - 1:
			var t := [k + j, k + m + j, k + j + 1, k + j + 1, k + m + j, k + m + j + 1]
			if flip: t.reverse()
			ix.append_array(t)
	if closed_ends:
		for e in [0, row.size() - 1]:
			var o: Array = row[e]
			var cc: Array = col.call(mini(e, row.size() - 2)) if col is Callable else [col, col]
			var k := v.size()
			var n: Vector3 = (row[0][0] - row[1][0]).normalized() * (1.0 if e == 0 else -1.0)
			for q in prof: _v(o[0] + o[1] * q[0] + Vector3.UP * q[1], n, cc[0])
			for j in range(1, prof.size() - 1): ix.append_array([k, k + j, k + j + 1] if flip != (e == 0) else [k, k + j + 1, k + j])

func mesh(material = null) -> ArrayMesh:
	var m := ArrayMesh.new()
	if v.is_empty(): return m
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v; arr[Mesh.ARRAY_NORMAL] = nn; arr[Mesh.ARRAY_COLOR] = c; arr[Mesh.ARRAY_INDEX] = ix
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, paint() if material == null else material)
	return m
