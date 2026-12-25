extends RefCounted
## One road as a row of samples, STEP metres apart: the lap itself (closed) or a shortcut (open).
## Everything a kart needs to know about the ground comes from here, so nobody ever gets stuck on a mesh.
const STEP := 2.0
var closed := true
var n := 0
var step := STEP
var length := 0.0
var p := PackedVector3Array()          # middle of the road
var f := PackedVector3Array()          # ahead, flat
var r := PackedVector3Array()          # to the right, flat
var half := PackedFloat32Array()       # half the road's width
var tilt := PackedFloat32Array()       # m up for every m to the right
var bend := PackedFloat32Array()       # 1 / radius, + = to the right
var wl := PackedFloat32Array()         # wall on the left, m from the middle
var wr := PackedFloat32Array()
var skin := PackedInt32Array()         # what it is made of: track.gd's SKIN
var line := PackedFloat32Array()       # where a good driver goes, m to the right of the middle
var s0 := 0.0                          # a shortcut leaves the lap here ...
var s1 := 0.0                          # ... and is back here

## corners: [x, z, radius, height, half width] ... a polygon with rounded corners
static func from_corners(c: Array, round_trip := true) -> RefCounted:
	var w = new()
	w.closed = round_trip
	var pts := []      # [x, z, y, half]
	var m := c.size()
	for i in m:
		var v := Vector2(c[i][0], c[i][1])
		if not round_trip and (i == 0 or i == m - 1):
			pts.append([v, c[i][3], c[i][4]])
			continue
		var a := (v - Vector2(c[(i - 1 + m) % m][0], c[(i - 1 + m) % m][1])).normalized()
		var b := (Vector2(c[(i + 1) % m][0], c[(i + 1) % m][1]) - v).normalized()
		var turn := a.angle_to(b)
		var rad: float = c[i][2]
		var t := rad * tan(absf(turn) * .5)
		var mid := v - a * t + a.orthogonal() * -signf(turn) * rad     # orthogonal() of (x, z) points to the left of travel here
		var from := v - a * t - mid
		var k := maxi(2, int(absf(turn) * rad / .7))
		for q in k + 1: pts.append([mid + from.rotated(turn * q / k), c[i][3], c[i][4]])
	# walk along it in even steps
	var cum := [0.0]
	var last := pts.size() if round_trip else pts.size() - 1
	for i in last: cum.append(cum[-1] + pts[i][0].distance_to(pts[(i + 1) % pts.size()][0]))
	w.length = cum[-1]
	w.n = int(round(w.length / STEP)) + (0 if round_trip else 1)
	var gaps: int = w.n if round_trip else w.n - 1
	w.step = w.length / gaps
	var xz := []
	var y := []
	var h := []
	var j := 0
	for i in w.n:
		var s: float = minf(i * w.step, w.length - .001)
		while j < last - 1 and cum[j + 1] <= s: j += 1
		var q: float = (s - cum[j]) / maxf(.0001, cum[j + 1] - cum[j])
		var a2: Array = pts[j]
		var b2: Array = pts[(j + 1) % pts.size()]
		xz.append(a2[0].lerp(b2[0], q)); y.append(lerpf(a2[1], b2[1], q)); h.append(lerpf(a2[2], b2[2], q))
	xz = w.soft(xz, 3); y = w.soft(y, 14); h = w.soft(h, 8)
	for i in w.n: w.p.append(Vector3(xz[i].x, y[i], xz[i].y))
	w._measure()
	w.half = PackedFloat32Array(h)
	for i in w.n:
		w.wl.append(h[i] + 2.4); w.wr.append(h[i] + 2.4)
		w.skin.append(0)
		w.line.append(0.0)
	return w

func soft(a: Array, times: int) -> Array:
	for t in times:
		var b := a.duplicate()
		for i in a.size():
			if not closed and (i == 0 or i == a.size() - 1): continue
			b[i] = (a[idx(i - 1)] + a[i] * 2.0 + a[idx(i + 1)]) * .25
		a = b
	return a

func idx(i: int) -> int: return posmod(i, n) if closed and n > 0 else clampi(i, 0, maxi(0, n - 1))

func _measure():
	f.resize(n); r.resize(n); bend.resize(n); tilt.resize(n)
	for i in n:
		var d := p[idx(i + 1)] - p[idx(i - 1)]
		d.y = 0
		f[i] = d.normalized()
		r[i] = Vector3(-f[i].z, 0, f[i].x)
	var b := []
	for i in n: b.append(f[idx(i - 1)].signed_angle_to(f[idx(i + 1)], Vector3.DOWN) / (step * (2.0 if closed or (i > 0 and i < n - 1) else 1.0)))
	b = soft(b, 3)
	for i in n: bend[i] = b[i]
	var t := []
	for i in n: t.append(clampf(-b[i] * 1.5, -.13, .13))
	t = soft(t, 8)
	for i in n: tilt[i] = t[i]

## Where is `at`? Starts looking at sample i (karts move less than one sample per tick). Returns [i, part of the way to i + 1, m to the right].
func find(at: Vector3, i: int) -> Array:
	var tries := 0
	while tries < 40:
		tries += 1
		var a := f[i].dot(at - p[i])
		if a < 0:
			if not closed and i == 0: return [0, 0.0, r[0].dot(at - p[0])]
			i = idx(i - 1)
			continue
		var j := idx(i + 1)
		var b := f[j].dot(at - p[j])
		if not closed and i >= n - 1: return [n - 2, 1.0, r[n - 1].dot(at - p[n - 1])]
		if b >= 0:
			if not closed and j >= n - 1: return [n - 2, 1.0, r[n - 1].dot(at - p[n - 1])]
			i = j
			continue
		var t := a / (a - b)
		return [i, t, r[i].lerp(r[j], t).normalized().dot(at - p[i].lerp(p[j], t))]
	return search(at)

func search(at: Vector3, from := 0, count := -1) -> Array:     # the slow way: looks at every sample
	var best := from
	var d := INF
	for k in (n if count < 0 else count):
		var i := idx(from + k)
		var q := Vector2(p[i].x - at.x, p[i].z - at.z).length_squared() + absf(p[i].y - at.y) * 2.0
		if q < d: d = q; best = i
	var a := f[best].dot(at - p[best])
	if a < 0 and (closed or best > 0): best = idx(best - 1)
	var j := idx(best + 1)
	var a2 := f[best].dot(at - p[best])
	var b2 := f[j].dot(at - p[j])
	var t := clampf(a2 / maxf(.0001, a2 - b2), 0, 1)
	return [best, t, r[best].lerp(r[j], t).normalized().dot(at - p[best].lerp(p[j], t))]

func spot(s: float, x := 0.0, up := 0.0) -> Vector3:
	var q := s / step
	var i := int(floor(q))
	var t := q - i
	if not closed and i >= n - 1: i = n - 2; t = 1.0
	i = idx(i)
	var j := idx(i + 1)
	var right := r[i].lerp(r[j], t).normalized()
	return p[i].lerp(p[j], t) + right * x + Vector3.UP * (x * lerpf(tilt[i], tilt[j], t) + up)
func ahead(s: float) -> Vector3:
	var i := idx(int(floor(s / step)))
	return f[i].lerp(f[idx(i + 1)], s / step - floor(s / step)).normalized()
func yaw(s: float) -> float:
	var d := ahead(s)
	return atan2(-d.x, -d.z)
func at(a: PackedFloat32Array, i: int, t: float) -> float: return lerpf(a[i], a[idx(i + 1)], t)

## The line a good driver takes: a rubber band inside the road, pulled tight.
func find_line(free := 1.7):
	var q := PackedVector3Array(p)
	for turn in 90:
		for i in n:
			if not closed and (i == 0 or i == n - 1): continue
			var want := (q[idx(i - 2)] + q[idx(i + 2)] + q[idx(i - 1)] + q[idx(i + 1)]) * .25
			var m := half[i] - free
			line[i] = clampf(r[i].dot(want - p[i]), -m, m)
			q[i] = p[i] + r[i] * line[i]
