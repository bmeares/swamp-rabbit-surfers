extends RefCounted
# Falls Tower, up high: the gardens, furniture and colliders of its four roofs. The building itself (walls, parapets, the
# white lift house, ducts, air units) is assets/v3/december/falls_tower.glb, made by
# assets-src/downtown/december/falls_tower.py. Both use one plan: u runs along the falls front from Main Street (0) to
# the east side (50.8), v from the plaza (0) to the falls (50.2), y is metres above the tower's origin.
#   26.11  a strip over Main Street with rails and cafe tables
#   51.43  the ninth-floor terrace: white wedge beds with little lamps, doors under grey hoods, tables, a bench
#   73.76  the main roof: a round deck for the overlook, the golden cache and the zip line
# The strip and the terrace follow the drone still 953aedd291. The deck, its lights and the telescope are ours.
# One mesh with the tower's own paint, so its lamps glow at night, and box colliders for everything a rider can hit.
const O := Vector3(-14.37, 0.0, -32.26)           # plan (0, 0)
const U := Vector3(0.9297, 0.0, 0.3685)
const V := Vector3(-0.3685, 0.0, 0.9297)
const A := O + U * 5.59 + V * 7.89                 # rear left corner of the main roof (tools/check_b35_integration.gd walks along it)
const BASE_Y := 26.11
const MID_Y := 51.43
const TOP_Y := 73.76
const LEDGE_Y := 26.42
const BAND_Y := 52.50
const CORNICE_Y := 74.80
const SPOT := Vector2(25.3, 25.0)                  # the cache and the overlook: world (51, 76.68, -87). Keep it clear.
const FALLS := Vector2(-55.0, 190.0)               # the Liberty Bridge in plan metres: where seats and telescope look

# finishes of world/court_square.gdshader
const PAINT := 1.0
const WINDOW := 4.0
const LAMP := 6.0
const METAL := 8.0

const WHITE := Color("fffaf0")
const CREAM := Color("f7e6c6")
const STONE := Color("ecdcc0")
const LILAC := Color("a9a5bd")
const STEEL := Color("463a45")
const STEEL2 := Color("66514f")
const BRASS := Color("e2aa5e")
const WOOD := Color("b98a5e")
const WOOD2 := Color("aa7b53")
const SOIL := Color("6b4f3a")
const TEAL := Color("3f7f86")
const PINK := Color("d98a86")
const LEAVES: Array[Color] = [Color("6f9a4a"), Color("8fb257"), Color("3f6b4c"), Color("a5a655"), Color("5b8a4c")]

var verts := PackedVector3Array()
var norms := PackedVector3Array()
var cols := PackedColorArray()
var uvs := PackedVector2Array()
var uv2s := PackedVector2Array()
var idx := PackedInt32Array()
var shapes: Array = []                             # [Shape3D, Transform3D]
var xf := Transform3D()                            # where the next piece stands: x to its right, y up, z the way it faces


# ---------------------------------------------------------------------------------------------- placing and drawing
func place(u: float, v: float, y: float, yaw := 0.0) -> void:
	var x := U * cos(yaw) - V * sin(yaw)
	xf = Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), O + U * u + V * v + Vector3.UP * y)

static func toward(from: Vector2, to: Vector2) -> float:   # the yaw that turns a piece's front from one plan point to another
	return atan2(to.x - from.x, to.y - from.y)

# A flat polygon. Points run counter-clockwise as seen from the side that shows.
func face(pts: Array, col: Color, kind := PAINT, light := 1.0, room := 0.0) -> void:
	var a: Vector3 = xf * (pts[0] as Vector3)
	var n := ((xf * (pts[1] as Vector3)) - a).cross((xf * (pts[2] as Vector3)) - a).normalized()
	var start := verts.size()
	var tone := Color(minf(col.r * light, 1.0), minf(col.g * light, 1.0), minf(col.b * light, 1.0))
	for i in pts.size():
		verts.append(xf * (pts[i] as Vector3))
		norms.append(n)
		cols.append(tone)
		uvs.append([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)][i] if pts.size() == 4 else Vector2(0.5, 0.5))
		uv2s.append(Vector2(kind / 16.0, room))
	for i in range(1, pts.size() - 1): idx.append_array([start, start + i + 1, start + i])

func box(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, col: Color, kind := PAINT, below := false) -> void:
	face([Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1)], col, kind)
	face([Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x1, y1, z0)], col, kind, 0.96)
	face([Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x0, y1, z0)], col, kind, 0.9)
	face([Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1)], col, kind, 0.9)
	face([Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x0, y1, z0)], col, kind, 1.05)
	if below: face([Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(x0, y0, z1)], col, kind, 0.7)

# A board or strut between two points: four sides, square ends left open.
func rod(a: Vector3, b: Vector3, r: float, col: Color, kind := PAINT) -> void:
	var d := (b - a).normalized()
	var s := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized() * r
	var t := s.cross(d).normalized() * r
	var c := [s + t, s - t, -s - t, -s + t]
	for i in 4:
		var p: Vector3 = c[i]
		var q: Vector3 = c[(i + 1) % 4]
		face([a + q, a + p, b + p, b + q] if (q - p).cross(d).dot(p + q) < 0.0 else [a + p, a + q, b + q, b + p], col, kind)

# Rings of a turned shape, smooth all round. profile: (radius, y) from the bottom up; a last radius of 0 closes it.
func turned(x: float, z: float, profile: Array, n: int, col: Color, kind := PAINT, twist := 0.0, shaded := 0.0) -> void:
	var start := verts.size()
	var last := profile.size() - 1
	for k in profile.size():
		var q: Vector2 = profile[k]
		var slope: Vector2 = (profile[mini(k + 1, last)] as Vector2) - (profile[maxi(k - 1, 0)] as Vector2)
		var out := Vector2(slope.y, -slope.x).normalized()
		if q.x == 0.0: out = Vector2(0.0, 1.0)
		var lift := (q.y - (profile[0] as Vector2).y) / maxf((profile[last] as Vector2).y - (profile[0] as Vector2).y, 0.01)
		var tone := col.darkened(shaded * (1.0 - lift))
		for i in n:
			var t := TAU * (i + twist + 0.5 * (k % 2)) / n
			var d := Vector3(cos(t), 0.0, -sin(t))
			verts.append(xf * (Vector3(x, q.y, z) + d * q.x))
			norms.append((xf.basis * (d * out.x + Vector3.UP * out.y)).normalized())
			cols.append(tone)
			uvs.append(Vector2(float(i) / n, 1.0 - lift))
			uv2s.append(Vector2(kind / 16.0, 0.0))
	for k in last:
		for i in n:
			var a := start + k * n + i
			var b := start + k * n + (i + 1) % n
			var c := a + n
			var d2 := b + n
			if (profile[k + 1] as Vector2).x == 0.0: idx.append_array([a, c, b])
			elif k % 2 == 0: idx.append_array([a, c, b, b, c, d2])
			else: idx.append_array([a, d2, b, a, c, d2])

func disc(x: float, z: float, y: float, r: float, n: int, col: Color, kind := PAINT) -> void:
	var pts := []
	for i in n: pts.append(Vector3(x + cos(TAU * i / n) * r, y, z - sin(TAU * i / n) * r))
	face(pts, col, kind, 1.04)

func drum(x: float, z: float, y0: float, y1: float, r: float, n: int, col: Color, top: Color, kind := PAINT, foot := -1.0) -> void:
	var start := verts.size()
	for k in 2:
		for i in n:
			var t := TAU * i / n
			var d := Vector3(cos(t), 0.0, -sin(t))
			var rr := foot if k == 0 and foot > 0.0 else r
			verts.append(xf * (Vector3(x, y0 if k == 0 else y1, z) + d * rr))
			norms.append((xf.basis * d).normalized())
			cols.append(col.darkened(0.12 * (1 - k)))
			uvs.append(Vector2(float(i) / n, 1.0 - k))
			uv2s.append(Vector2(kind / 16.0, 0.0))
	for i in n:
		var a := start + i
		var b := start + (i + 1) % n
		idx.append_array([a, a + n, b, b, a + n, b + n])
	disc(x, z, y1, r, n, top, kind)

func shrub(x: float, y: float, z: float, r: float, col: Color, n := 7, kind := PAINT) -> void:
	turned(x, z, [Vector2(r, y - 0.08 * r), Vector2(r * 0.72, y + 0.58 * r), Vector2(0.0, y + 0.86 * r)], n, col, kind, fposmod(x * 3.1 + z * 1.7, 1.0), 0.2)

func ball(x: float, y: float, z: float, r: float, col: Color, n := 8, kind := PAINT) -> void:
	turned(x, z, [Vector2(r * 0.66, y - 0.66 * r), Vector2(r, y - 0.05 * r), Vector2(r * 0.72, y + 0.62 * r), Vector2(0.0, y + 0.92 * r)], n, col, kind, fposmod(x * 2.3 + z * 1.9, 1.0), 0.24)

# ---------------------------------------------------------------------------------------------- colliders
func solid(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> void:
	var b := BoxShape3D.new()
	b.size = Vector3(x1 - x0, y1 - y0, z1 - z0)
	shapes.append([b, xf * Transform3D(Basis(), Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5))])

# A parapet along a roof edge from plan point a to b, going round rear, east, falls side, Main Street.
func edge(a: Vector2, b: Vector2, y0: float, y1: float, inside: float, outside: float) -> void:
	place(a.x, a.y, 0.0, toward(a, b))
	solid(-inside, outside, y0, y1, -outside, a.distance_to(b) + outside)

# ---------------------------------------------------------------------------------------------- the pieces
func tree(x: float, z: float, y: float, high: float, r: float, col: Color) -> void:
	rod(Vector3(x, y, z), Vector3(x + 0.05, y + high, z), 0.075, Color("7b5a41"))
	ball(x, y + high + r * 0.45, z, r, col, 9)
	ball(x - r * 0.52, y + high + r * 0.12, z + r * 0.3, r * 0.6, col.darkened(0.1), 7)
	ball(x + r * 0.5, y + high + r * 0.2, z - r * 0.25, r * 0.55, col.lightened(0.08), 7)

func tub(x: float, z: float, r: float, high: float, col: Color) -> void:
	drum(x, z, 0.0, high, r, 10, col, SOIL, PAINT, r * 0.82)
	drum(x, z, high - 0.02, high + 0.09, r * 1.07, 10, col.lightened(0.25), SOIL)
	solid(x - r * 0.9, x + r * 0.9, 0.0, high, z - r * 0.9, z + r * 0.9)

func chair(x: float, z: float, yaw: float, col: Color) -> void:
	var keep := xf
	xf = xf * Transform3D(Basis(Vector3.UP, yaw), Vector3(x, 0, z))
	box(-0.24, 0.24, 0.42, 0.49, -0.22, 0.26, col, PAINT, true)
	box(-0.24, 0.24, 0.56, 0.95, -0.27, -0.21, col)
	for s in [-1.0, 1.0]:
		face([Vector3(s * 0.21, 0.0, 0.2), Vector3(s * 0.21, 0.0, 0.15), Vector3(s * 0.21, 0.42, 0.15), Vector3(s * 0.21, 0.42, 0.2)], STEEL)
		face([Vector3(s * 0.21, 0.0, -0.22), Vector3(s * 0.21, 0.0, -0.27), Vector3(s * 0.21, 0.56, -0.27), Vector3(s * 0.21, 0.56, -0.22)], STEEL)
	xf = keep

func cafe(u: float, v: float, y: float, yaw: float, seats: int, col: Color) -> void:   # a round table and its chairs
	place(u, v, y, yaw)
	drum(0.0, 0.0, 0.70, 0.76, 0.46, 9, CREAM, WHITE)
	rod(Vector3(0, 0, 0), Vector3(0, 0.7, 0), 0.05, STEEL)
	disc(0.0, 0.0, 0.03, 0.26, 7, STEEL)
	for i in seats:
		var t := TAU * i / seats
		chair(sin(t) * 0.86, cos(t) * 0.86, t + PI + 0.2 * (i - 1), col if i % 2 == 0 else col.lightened(0.22))
	solid(-0.42, 0.42, 0.0, 0.76, -0.42, 0.42)

func bench(u: float, v: float, y: float, yaw: float) -> void:
	place(u, v, y, yaw)
	for k in 3: box(-0.95, 0.95, 0.42, 0.48, -0.2 + 0.19 * k, -0.04 + 0.19 * k, WOOD if k % 2 == 0 else WOOD2, PAINT, true)
	for k in 2: box(-0.95, 0.95, 0.60 + 0.19 * k, 0.75 + 0.19 * k, -0.29, -0.23, WOOD if k == 0 else WOOD2)
	for s in [-0.75, 0.75]:
		box(s - 0.05, s + 0.05, 0.0, 0.9, -0.24, -0.16, STEEL)
		box(s - 0.05, s + 0.05, 0.0, 0.42, 0.24, 0.32, STEEL)
	solid(-0.95, 0.95, 0.0, 0.5, -0.3, 0.36)

func porch_chair(u: float, v: float, y: float, yaw: float, col: Color) -> void:       # the wide wooden chair of every porch here
	place(u, v, y, yaw)
	face([Vector3(-0.3, 0.36, 0.42), Vector3(0.3, 0.36, 0.42), Vector3(0.3, 0.22, -0.26), Vector3(-0.3, 0.22, -0.26)], col, PAINT, 1.04)
	face([Vector3(-0.3, 0.24, 0.42), Vector3(0.3, 0.24, 0.42), Vector3(0.3, 0.36, 0.42), Vector3(-0.3, 0.36, 0.42)], col)
	for k in 5:                 # the fan of back boards
		var x := (k - 2) * 0.125
		var h := 1.06 - 0.045 * absf(k - 2) * absf(k - 2)
		var p := [Vector3(x - 0.055, 0.22, -0.22), Vector3(x + 0.055, 0.22, -0.22), Vector3(x * 1.12 + 0.058, h, -0.6), Vector3(x * 1.12 - 0.058, h, -0.6)]
		face(p, col if k % 2 == 0 else col.lightened(0.08))
		face([p[1], p[0], p[3], p[2]], col, PAINT, 0.8)
	for s in [-1.0, 1.0]:
		box(s * 0.4 - 0.09, s * 0.4 + 0.09, 0.56, 0.61, -0.46, 0.5, col.lightened(0.06), PAINT, true)
		box(s * 0.36 - 0.045, s * 0.36 + 0.045, 0.0, 0.56, 0.3, 0.4, col)
		face([Vector3(s * 0.36, 0.0, -0.3), Vector3(s * 0.36, 0.0, -0.5), Vector3(s * 0.36, 0.56, -0.5), Vector3(s * 0.36, 0.56, -0.38)], col, PAINT, 0.85)
	solid(-0.45, 0.45, 0.0, 0.6, -0.55, 0.45)

# A wedge bed as on the real terrace: white walls, warm earth, round shrubs that get smaller toward the tip, two lamps.
func bed(y: float, tip: Vector2, wide_a: Vector2, wide_b: Vector2, count: int, seed: int) -> void:
	place(0.0, 0.0, y)
	var c := [tip, wide_a, wide_b]
	if (wide_a - tip).cross(wide_b - tip) > 0.0: c = [tip, wide_b, wide_a]      # counter-clockwise as seen from above
	var inner := []
	for i in 3:
		var p: Vector2 = c[i]
		var back := (p - (c[(i + 2) % 3] as Vector2)).normalized()
		var ahead := ((c[(i + 1) % 3] as Vector2) - p).normalized()
		var turn := absf(back.cross(ahead))
		inner.append(p + (ahead - back) * 0.2 / maxf(turn, 0.12))
	var pt := func(q: Vector2, h: float) -> Vector3: return Vector3(q.x, h, q.y)
	for i in 3:
		var j := (i + 1) % 3
		face([pt.call(c[i], 0.0), pt.call(c[j], 0.0), pt.call(c[j], 0.5), pt.call(c[i], 0.5)], WHITE, PAINT, 0.97)
		face([pt.call(c[i], 0.5), pt.call(c[j], 0.5), pt.call(inner[j], 0.5), pt.call(inner[i], 0.5)], WHITE, PAINT, 1.0)
	face([pt.call(inner[0], 0.42), pt.call(inner[1], 0.42), pt.call(inner[2], 0.42)], SOIL)
	var hull := ConvexPolygonShape3D.new()
	var pts := PackedVector3Array()
	for q in c: pts.append_array([pt.call(q, 0.0), pt.call(q, 0.5)])
	hull.points = pts
	shapes.append([hull, xf])
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for i in count:
		var t := 1.0 - (i + 0.62) / (count + 0.7)
		var a := tip.lerp(wide_a, t)
		var b := tip.lerp(wide_b, t)
		var w := a.distance_to(b)
		for k in (2 if w > 1.9 else 1):
			var q := a.lerp(b, (0.29 + 0.43 * k) if w > 1.9 else 0.5) + Vector2(rng.randf_range(-0.14, 0.14), rng.randf_range(-0.06, 0.06))
			var r := clampf(w * (0.27 if w > 1.9 else 0.4), 0.26, 0.82) * rng.randf_range(0.9, 1.12)
			shrub(q.x, 0.5, q.y, r, LEAVES[(i * 2 + k + seed) % LEAVES.size()])
	for t in [0.42, 0.8]:
		var q := tip.lerp(wide_a.lerp(wide_b, 0.86), t)
		box(q.x - 0.05, q.x + 0.05, 0.4, 0.86, q.y - 0.05, q.y + 0.05, WHITE)
		box(q.x - 0.075, q.x + 0.075, 0.86, 1.02, q.y - 0.075, q.y + 0.075, Color("ffdf9c"), LAMP)
		box(q.x - 0.1, q.x + 0.1, 1.02, 1.06, q.y - 0.1, q.y + 0.1, WHITE)

func trough(u: float, v: float, y: float, long: float, wide: float, seed: int) -> void:
	place(u, v, y)
	box(-long * 0.5, long * 0.5, 0.0, 0.5, -wide * 0.5, wide * 0.5, WHITE)
	face([Vector3(-long * 0.5 + 0.1, 0.515, wide * 0.5 - 0.1), Vector3(long * 0.5 - 0.1, 0.515, wide * 0.5 - 0.1), Vector3(long * 0.5 - 0.1, 0.515, -wide * 0.5 + 0.1), Vector3(-long * 0.5 + 0.1, 0.515, -wide * 0.5 + 0.1)], SOIL)
	solid(-long * 0.5, long * 0.5, 0.0, 0.5, -wide * 0.5, wide * 0.5)
	var along_x := long > wide
	var n := maxi(2, roundi(maxf(long, wide) / 0.95))
	for i in n:
		var t := (i + 0.5) / n - 0.5
		shrub(t * long if along_x else 0.0, 0.54, 0.0 if along_x else t * wide, minf(long, wide) * (0.46 + 0.08 * ((i + seed) % 3)), LEAVES[(i + seed) % LEAVES.size()])

func door(u: float, v: float, y: float, yaw: float, hood: bool) -> void:              # a glazed door, its lamp and a grey hood
	place(u, v, y, yaw)
	box(-0.62, 0.62, 0.0, 2.42, -0.3, 0.14, STEEL2)
	face([Vector3(-0.44, 0.22, 0.15), Vector3(0.44, 0.22, 0.15), Vector3(0.44, 2.22, 0.15), Vector3(-0.44, 2.22, 0.15)], Color("4c6a7a"), WINDOW, 1.0, 0.3)
	box(0.3, 0.36, 0.9, 1.4, 0.15, 0.22, BRASS)
	face([Vector3(-0.62, 0.02, 1.0), Vector3(0.62, 0.02, 1.0), Vector3(0.62, 0.02, 0.14), Vector3(-0.62, 0.02, 0.14)], STEEL2, PAINT, 1.2)
	if hood:
		box(-0.95, 0.95, 2.56, 2.74, 0.0, 1.15, LILAC, PAINT, true)
		face([Vector3(-0.3, 2.55, 0.35), Vector3(0.3, 2.55, 0.35), Vector3(0.3, 2.55, 0.65), Vector3(-0.3, 2.55, 0.65)], Color("ffe7b4"), LAMP)

func rail(u: float, v0: float, v1: float, y: float) -> void:                           # the dark rail along Main Street
	place(u, 0.0, y)
	var n := roundi((v1 - v0) / 1.9)
	for h in [0.98, 0.52]: rod(Vector3(0, h, v0), Vector3(0, h, v1), 0.035 if h > 0.9 else 0.022, STEEL)
	for i in n + 1:
		var v := lerpf(v0, v1, float(i) / n)
		rod(Vector3(0, 0.0, v), Vector3(0, 0.98, v), 0.028, STEEL)
	solid(-0.06, 0.06, 0.0, 0.98, v0, v1)

func telescope(u: float, v: float, y: float) -> void:                                  # a big round pair of glasses on a post
	place(u, v, y, toward(Vector2(u, v), FALLS))
	drum(0, 0, 0.0, 0.1, 0.34, 9, STEEL, STEEL2)
	drum(0, 0, 0.1, 1.12, 0.09, 7, TEAL, TEAL, PAINT, 0.13)
	ball(0, 1.24, 0, 0.17, BRASS, 8, METAL)
	var stand := xf
	xf = xf * Transform3D(Basis(Vector3.RIGHT, PI * 0.5 + 0.13), Vector3(0, 1.42, -0.32))   # its y axis now looks ahead and a little down
	for s in [-0.135, 0.135]:
		turned(s, 0.0, [Vector2(0.075, -0.06), Vector2(0.085, 0.02), Vector2(0.13, 0.12), Vector2(0.135, 0.58), Vector2(0.16, 0.6), Vector2(0.16, 0.7)], 8, TEAL)
		disc(s, 0.0, 0.69, 0.155, 8, Color("8fc4d6"), METAL)
	xf = stand
	solid(-0.3, 0.3, 0.0, 1.5, -0.3, 0.3)

func vent(u: float, v: float) -> void:                                                  # a mushroom of an exhaust
	place(u, v, TOP_Y)
	drum(0, 0, 0.0, 0.5, 0.26, 8, LILAC, LILAC)
	turned(0, 0, [Vector2(0.34, 0.42), Vector2(0.5, 0.52), Vector2(0.4, 0.74), Vector2(0.0, 0.88)], 8, Color("c9c4d4"), METAL)
	solid(-0.4, 0.4, 0.0, 0.8, -0.4, 0.4)

# ---------------------------------------------------------------------------------------------- the four roofs
static func front_top(u: float) -> float: return 40.94 - (u - 5.59) * 0.03849           # the falls side of the main block
static func front_mid(u: float) -> float: return 50.19 - (u - 3.05) * 0.03749           # and of the terrace

func parapets() -> void:
	var t := [Vector2(5.59, 7.89), Vector2(50.8, 7.89), Vector2(50.8, 39.20), Vector2(5.59, 40.94)]
	for i in 4: edge(t[i], t[(i + 1) % 4], TOP_Y, CORNICE_Y, 0.45, 0.7)
	var m := [Vector2(3.05, 0.0), Vector2(50.8, 0.0), Vector2(50.8, 48.40), Vector2(3.05, 50.19)]
	for i in 4: edge(m[i], m[(i + 1) % 4], MID_Y, BAND_Y, 0.35, 0.46)
	place(0.0, 0.0, BASE_Y)
	solid(-0.5, 0.32, 0.0, LEDGE_Y - BASE_Y, -0.4, 50.7)
	# what stands on the main roof in the glb: the lift house, two groups of air units, the ducts
	place(0.0, 0.0, TOP_Y)
	solid(23.75, 32.65, 0.0, 2.98, 33.45, 38.95)
	for u in [14.4, 42.6]:
		solid(u - 4.0, u - 2.0, 0.0, 1.78, 15.15, 21.55)
		solid(u + 2.0, u + 4.0, 0.0, 1.78, 15.15, 21.55)
		solid(u - 3.1, u + 3.1, 0.0, 1.78, 22.5, 24.5)
	solid(18.9, 23.8, 0.0, 2.07, 35.0, 36.52)
	solid(32.6, 38.5, 0.0, 1.8, 34.7, 35.7)
	solid(37.5, 38.5, 0.0, 1.8, 24.6, 35.0)

func main_street_strip() -> void:
	var piers := [[0.0, 1.7], [9.4, 10.8], [19.4, 21.3], [27.6, 29.5], [37.9, 39.4], [48.7, 50.3]]
	for i in piers.size():
		place(0.0, 0.0, LEDGE_Y)
		box(-0.42, 0.5, 0.0, 0.42, float(piers[i][0]) + 0.1, float(piers[i][1]) - 0.1, STONE)       # the white block over every brick pier
		solid(-0.42, 0.5, 0.0, 0.42, float(piers[i][0]) + 0.1, float(piers[i][1]) - 0.1)
		if i > 0: rail(0.46, float(piers[i - 1][1]) + 0.05, float(piers[i][0]) - 0.05, BASE_Y)
	for t in [[4.2, 0.3, 3, TEAL], [7.6, 1.1, 2, PINK], [14.6, 0.7, 3, TEAL], [24.3, 0.2, 3, PINK], [33.2, 1.0, 2, TEAL], [36.0, 0.4, 3, TEAL], [43.6, 0.6, 3, PINK]]:
		cafe(1.42, t[0], BASE_Y, t[1], t[2], t[3])
	for v in [11.9, 28.6, 39.9, 47.6]:
		place(1.15, v, BASE_Y)
		tub(0, 0, 0.36, 0.5, Color("b8705c"))
		shrub(0, 0.56, 0, 0.42, LEAVES[int(v) % LEAVES.size()])

# Big flagstones, every second one a shade off, so that a wide floor does not look poured.
func flags(u0: float, u1: float, v0: float, v1: float, y: float, step: float, col: Color) -> void:
	place(0.0, 0.0, y)
	var nu := roundi((u1 - u0) / step)
	var nv := maxi(1, roundi((v1 - v0) / step))
	for i in nu:
		for j in nv:
			if (i + j) % 2 == 1: continue
			var a := Vector2(lerpf(u0, u1, float(i) / nu), lerpf(v0, v1, float(j) / nv))
			var b := Vector2(lerpf(u0, u1, float(i + 1) / nu), lerpf(v0, v1, float(j + 1) / nv))
			face([Vector3(a.x, 0.03, b.y), Vector3(b.x, 0.03, b.y), Vector3(b.x, 0.03, a.y), Vector3(a.x, 0.03, a.y)], col, PAINT, 1.0 + 0.035 * ((i * 3 + j * 5) % 3))

func terrace() -> void:
	flags(3.6, 50.4, 41.5, 48.0, MID_Y, 2.35, Color("cbbb9d"))
	flags(3.6, 50.4, 0.6, 7.7, MID_Y, 2.35, Color("cbbb9d"))
	bed(MID_Y, Vector2(20.4, 41.25), Vector2(7.9, 41.75), Vector2(7.9, 44.7), 8, 1)
	bed(MID_Y, Vector2(12.6, 48.95), Vector2(22.4, 48.6), Vector2(22.4, 45.7), 6, 2)
	bed(MID_Y, Vector2(48.4, 40.2), Vector2(35.6, 40.65), Vector2(35.6, 43.5), 8, 3)
	bed(MID_Y, Vector2(38.2, 47.95), Vector2(47.7, 47.7), Vector2(47.7, 45.0), 6, 4)
	place(0.0, 0.0, MID_Y)
	tree(20.6, 47.3, 0.42, 2.1, 0.95, LEAVES[1])
	tree(44.9, 46.75, 0.42, 2.3, 1.05, LEAVES[0])
	place(9.5, 47.2, MID_Y)
	tub(0, 0, 0.72, 0.62, STONE)
	tree(0, 0, 0.6, 1.9, 1.05, LEAVES[4])
	for u in [22.25, 34.15]: door(u, front_top(u) + 0.02, MID_Y, 0.0, true)
	door(48.0, front_top(48.0) + 0.02, MID_Y, 0.0, false)
	cafe(26.1, 46.5, MID_Y, 0.3, 3, TEAL)
	cafe(29.7, 46.1, MID_Y, 1.0, 3, PINK)
	cafe(6.3, 45.6, MID_Y, 0.8, 3, TEAL)
	cafe(33.6, 46.9, MID_Y, 0.2, 2, TEAL)
	bench(29.4, 42.0, MID_Y, 0.0)
	place(24.4, 42.3, MID_Y)
	drum(0, 0, 0.0, 0.82, 0.29, 9, STEEL2, STEEL)
	turned(0, 0, [Vector2(0.32, 0.82), Vector2(0.27, 0.95), Vector2(0.0, 1.0)], 9, STEEL)
	solid(-0.28, 0.28, 0.0, 0.95, -0.28, 0.28)
	# the walk over Main Street and the plaza side
	trough(4.45, 2.2, MID_Y, 1.1, 3.2, 2)
	for q in [[11.0, 0], [18.6, 1], [37.4, 3], [45.0, 4]]: trough(q[0], 1.0, MID_Y, 4.6, 1.0, q[1])
	door(12.2, 7.86, MID_Y, PI, true)
	door(41.4, 7.86, MID_Y, PI, false)
	cafe(28.2, 3.2, MID_Y, 0.4, 3, PINK)

func main_roof() -> void:
	flags(6.2, 50.2, 8.6, 38.6, TOP_Y, 7.4, Color("d8c59c"))
	# a round deck of boards, a compass in the middle: the cache lies there and the overlook starts there
	place(SPOT.x, SPOT.y, TOP_Y)
	var r := 5.2
	disc(0, 0, 0.03, r + 0.12, 28, Color("7d5a40"))
	var n := 18
	for k in n:
		var z0 := -r + 2.0 * r * k / n + 0.025
		var z1 := -r + 2.0 * r * (k + 1) / n - 0.025
		var x0 := sqrt(maxf(r * r - z0 * z0, 0.0))
		var x1 := sqrt(maxf(r * r - z1 * z1, 0.0))
		face([Vector3(-x1, 0.055, z1), Vector3(x1, 0.055, z1), Vector3(x0, 0.055, z0), Vector3(-x0, 0.055, z0)], [WOOD, WOOD2, Color("c1946a")][(k * 2 + k / 3) % 3])
	var north := atan2(-U.z, -V.z)      # world north is -Z
	for i in 8:
		var a := north + TAU * i / 8.0
		var out := 1.15 if i % 2 == 0 else 0.6
		var p := Vector3(sin(a) * out, 0.075, cos(a) * out)
		for s in [-1.0, 1.0]:
			var q := Vector3(sin(a + s * TAU / 16.0) * 0.24, 0.075, cos(a + s * TAU / 16.0) * 0.24)
			var c := (Color("c8553d") if s < 0.0 else Color("e4826a")) if i == 0 else (BRASS if s < 0.0 else CREAM)
			face([Vector3(0, 0.075, 0), q, p] if s < 0.0 else [Vector3(0, 0.075, 0), p, q], c)
	for t in [[14.0, 0], [168.0, 1], [218.0, 2], [322.0, 3]]:           # tubs beside and behind; the way to the falls stays open
		var a := deg_to_rad(t[0])
		place(SPOT.x + cos(a) * 6.15, SPOT.y + sin(a) * 6.15, TOP_Y)
		tub(0, 0, 0.72, 0.62, [Color("b8705c"), Color("5f8f92"), Color("b8705c"), Color("5f8f92")][t[1]])
		if t[1] < 2:
			shrub(0.12, 0.68, 0.1, 0.62, LEAVES[t[1] * 2])
			shrub(-0.38, 0.66, -0.22, 0.4, PINK if t[1] == 0 else Color("f3dcc0"))
		else: tree(0, 0, 0.6, 1.8, 0.95, LEAVES[t[1] - 1])
	for q in [[22.3, 28.2, TEAL], [24.2, 29.0, Color("e0a458")], [27.4, 28.6, PINK]]:
		porch_chair(q[0], q[1], TOP_Y + 0.05, toward(Vector2(q[0], q[1]), FALLS), q[2])
	telescope(12.4, 38.75, TOP_Y)
	bench(9.2, 38.2, TOP_Y, toward(Vector2(9.2, 38.2), FALLS))
	for q in [[24.0, 13.0], [33.2, 12.4], [11.5, 34.6], [44.8, 33.2]]: vent(q[0], q[1])
	# the lift house door, toward the deck
	door(28.1, 33.43, TOP_Y, PI, true)
	# strings of small lamps between four poles
	var poles: Array[Vector3] = []
	for i in 4:
		var a := TAU * (i + 0.5) / 4.0
		place(SPOT.x + cos(a) * 5.75, SPOT.y + sin(a) * 5.75, TOP_Y)
		rod(Vector3.ZERO, Vector3(0, 3.5, 0), 0.055, STEEL2)
		ball(0, 3.56, 0, 0.1, BRASS, 6, METAL)
		poles.append(Vector3(SPOT.x + cos(a) * 5.75, 3.45, SPOT.y + sin(a) * 5.75))
	place(0.0, 0.0, TOP_Y)
	for i in 4:
		var a := poles[i]
		var b := poles[(i + 1) % 4]
		var last := a
		for k in range(1, 9):
			var s := k / 8.0
			var q := a.lerp(b, s) + Vector3.DOWN * 0.55 * 4.0 * s * (1.0 - s)
			rod(last, q, 0.012, STEEL)
			if k < 8: turned(q.x, q.z, [Vector2(0.03, q.y - 0.02), Vector2(0.075, q.y - 0.12), Vector2(0.0, q.y - 0.2)], 5, Color("ffdf9c"), LAMP)
			last = q
	# the thin mast behind the grey bay, as in the photographs
	rod(Vector3(31.2, 2.98, 38.0), Vector3(31.2, 8.1, 38.0), 0.06, LILAC)

# ---------------------------------------------------------------------------------------------- into the world
func build_mesh() -> ArrayMesh:
	parapets()
	main_street_strip()
	terrace()
	main_roof()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func build_into(parent: Node3D) -> void:
	var roof := MeshInstance3D.new()
	roof.name = "falls_tower_roof"
	roof.mesh = build_mesh()
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://world/court_square.gdshader")
	roof.material_override = paint
	roof.set_meta("emissive", true)                 # its windows light themselves: no city window grid on top
	roof.visibility_range_end = 900.0
	parent.add_child(roof)
	var lamp := MeshInstance3D.new()                # the red light on the mast
	lamp.name = "falls_tower_beacon"
	var bead := SphereMesh.new()
	bead.radius = 0.2
	bead.height = 0.4
	bead.radial_segments = 8
	bead.rings = 4
	lamp.mesh = bead
	var red := StandardMaterial3D.new()
	red.albedo_color = Color("ff3b2f")
	red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lamp.material_override = red
	lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lamp.position = O + U * 31.2 + V * 38.0 + Vector3.UP * (TOP_Y + 8.25)
	parent.add_child(lamp)
	var body := StaticBody3D.new()
	body.name = "falls_tower_roof_collision"
	for s in shapes:
		var c := CollisionShape3D.new()
		c.shape = s[0]
		c.transform = s[1]
		body.add_child(c)
	parent.add_child(body)

static func build(parent: Node3D) -> void:
	new().build_into(parent)
