extends RefCounted
## A race track: the lap, its shortcuts, what lies on them, and the land around. Built once from the plan of trail.gd, main.gd or falls.gd.
const WAY := preload("res://games/cup/way.gd")
enum {ASPHALT, PLANK, PAVER, DIRT, STONE, DECK}      # what a road is made of. PLANK and DECK stand free: no land below them
const FREE := [PLANK, DECK]
const G := 24.0
var main: WAY
var ways: Array = []        # [0] the lap, then the shortcuts
var ramps := []             # {way, s, len, high, x, wide}
var launch := {}            # spring ramp on the lap, with a building between the lip and the landing
var gaps := []              # {way, s, len}: no road here
var pads := []              # {way, s, x}: boost
var crates := []            # {way, s, x, pos, back}
var water := -INF           # where the river's surface is
var plan := {}
var side_kind := []         # per way: [left kinds, right kinds]

const SCALE := 1.09          # the plans are drawn a little smaller than they are built
static func _grow(q):
	if q is Vector2: return q * SCALE
	if q is Array:
		if q.size() == 5 and q[0] is int or q.size() == 5 and q[0] is float: return [q[0] * SCALE, q[1] * SCALE, q[2], q[3], q[4]]
		return q.map(_grow)
	if q is Dictionary:
		var d := {}
		for k in q: d[k] = _grow(q[k]) if k != "row" else q[k]
		return d
	return q

func _init(q: Dictionary):
	q = _grow(q)
	plan = q
	water = q.get("water", -INF)
	main = WAY.from_corners(q.corners)
	# the lap starts where the plan says
	var st := main.search(Vector3(q.start.x, 0, q.start.y))
	_turn_to(st[0])
	ways.append(main)
	for c in q.get("cuts", []):
		var w: WAY = WAY.from_corners(c.corners, false)
		var a := main.search(w.p[0])
		var b := main.search(w.p[w.n - 1])
		w.s0 = (a[0] + a[1]) * main.step
		w.s1 = (b[0] + b[1]) * main.step
		for i in w.n:       # its ends lie on the lap's own surface
			for e in [a, b]:
				var k: float = clampf(1.0 - (i if e == a else w.n - 1 - i) * w.step / 12.0, 0, 1)
				if k <= 0: continue
				var on := main.find(w.p[i], e[0])
				w.p[i].y = lerpf(w.p[i].y, main.spot((on[0] + on[1]) * main.step, on[2]).y + .02, smoothstep(0, .6, k))
			w.skin[i] = c.get("skin", DIRT)
			w.wl[i] = w.half[i] + c.get("verge", 1.0); w.wr[i] = w.wl[i]
		w.find_line(1.4)
		ways.append(w)
	for z in q.get("skins", []): _each(z[0], z[1], func(w, i): w.skin[i] = z[2])
	for w in ways:
		for i in w.n: if w.skin[i] in FREE: w.wl[i] = w.half[i] + .15; w.wr[i] = w.half[i] + .15
	for w in ways:      # the inside of a hairpin keeps a real island
		for i in w.n:
			var room := 1.0 / maxf(.0001, absf(w.bend[i])) - 2.4
			if w.bend[i] < 0: w.wl[i] = minf(w.wl[i], maxf(w.half[i] + .5, room))
			else: w.wr[i] = minf(w.wr[i], maxf(w.half[i] + .5, room))
		w.wl = PackedFloat32Array(w.soft(Array(w.wl), 2)); w.wr = PackedFloat32Array(w.soft(Array(w.wr), 2))
	for z in q.get("verge", []): _each(z[0], z[1], func(w, i): (w.wl if z[2] < 0 else w.wr)[i] = w.half[i] + z[3])
	main.find_line()
	for z in q.get("ramps", []): ramps.append(_place(z, {"len": z.len, "high": z.high, "wide": z.get("wide", 99.0)}))
	if q.has("launch"):
		launch = _place(q.launch, q.launch)
		launch.lip = launch.s + launch.len
		launch.mid = launch.lip + launch.reach
		launch.frame = Transform3D(Basis(Vector3.UP, main.yaw(launch.mid)), main.spot(launch.mid))
		ramps.append(launch)
		if launch.get("crate", false):
			var apex: float = launch.high + launch.lift * launch.lift / (2.0 * G)
			var p := main.spot(launch.mid, -1.0)
			p.y = main.spot(launch.lip).y + apex + .6
			crates.append({"way": 0, "s": launch.mid, "x": -1.0, "pos": p, "back": 0.0})
	for z in q.get("gaps", []): gaps.append(_place(z, {"len": z.len}))
	for z in q.get("pads", []): pads.append(_place(z, {}))
	for z in q.get("crates", []):
		var c := _place(z, {})
		for x in z.get("row", [0.0]):
			var d := {"way": c.way, "s": c.s, "x": x * (ways[c.way].at(ways[c.way].half, int(c.s / ways[c.way].step), 0) - 1.4), "back": 0.0}
			d.pos = ways[d.way].spot(d.s, d.x, .95)
			crates.append(d)
	for w in ways: side_kind.append([_sides(w, -1), _sides(w, 1)])

func _turn_to(k: int):       # sample k becomes sample 0
	for name in ["p", "f", "r", "half", "tilt", "bend", "wl", "wr", "skin", "line"]:
		var a = main.get(name)
		main.set(name, a.slice(k) + a.slice(0, k))

func _place(z: Dictionary, more: Dictionary) -> Dictionary:     # {"at": Vector2 near the road, "way": 0}
	var w: WAY = ways[z.get("way", 0)]
	var q := w.search(Vector3(z.at.x, z.get("y", 0.0), z.at.y))
	var d := {"way": z.get("way", 0), "s": (q[0] + q[1]) * w.step, "x": z.get("x", 0.0)}
	d.merge(more)
	return d

func _each(a, b, what: Callable, way := 0):      # every sample from near a to near b, in the direction of the lap
	var w: WAY = ways[way]
	var i: int = w.search(Vector3(a.x, 0, a.y))[0]
	var e: int = w.search(Vector3(b.x, 0, b.y))[0]
	for k in w.n:
		what.call(w, i)
		if i == e: return
		i = w.idx(i + 1)

func _sides(w: WAY, side: int) -> Array:
	var out := []
	var usual: String = plan.get("wall", "fence")
	for i in w.n:
		var k := usual
		if w != main: k = plan.get("cut_wall", "none")
		elif w.bend[i] * side < -1.0 / 34.0: k = "tube"      # outside of a corner
		if w.skin[i] in FREE: k = "rail"
		out.append(k)
	if w == main:
		out = _spread(out, "tube", 4)
		for z in plan.get("walls", []):
			if z[2] == side or z[2] == 0: _each(z[0], z[1], func(_w, i): out[i] = z[3])
	for i in w.n:       # open where another road comes in
		var at := w.p[i] + w.r[i] * side * (w.wl if side < 0 else w.wr)[i]
		for o in ways: if o != w and _inside(o, at, .9): out[i] = ""
	return out

func _spread(a: Array, kind: String, times: int) -> Array:
	for t in times:
		var b := a.duplicate()
		for i in a.size(): if a[i] != kind and a[i] != "rail" and (a[posmod(i - 1, a.size())] == kind or a[(i + 1) % a.size()] == kind): b[i] = kind
		a = b
	return a

func _inside(o: WAY, at: Vector3, more := 0.0) -> bool:
	var q := o.search(at)
	if not o.closed and (o.p[0].distance_to(at) < .5 or q[0] == 0 and q[1] <= 0 or q[0] == o.n - 2 and q[1] >= 1): return false
	return absf(q[2]) < o.half[q[0]] + more and absf(o.p[q[0]].y - at.y) < 3.0

# ---- what a kart asks
func over_gap(way: int, s: float) -> bool:
	for g in gaps: if g.way == way and s > g.s and s < g.s + g.len: return true
	return false

## Height of the road (with its ramps) at sample i, part t, x to the right. -INF: a hole.
func surface(way: int, i: int, t: float, x: float) -> float:
	var w: WAY = ways[way]
	var j := w.idx(i + 1)
	var h := lerpf(w.half[i], w.half[j], t)
	var y := lerpf(w.p[i].y, w.p[j].y, t) + clampf(x, -h, h) * lerpf(w.tilt[i], w.tilt[j], t)
	if absf(x) > h: y -= minf(.1, (absf(x) - h) * .1)
	var s := (i + t) * w.step
	if over_gap(way, s): return -INF
	for m in ramps:
		if m.way != way or s < m.s or absf(x - m.x) > m.wide: continue
		if m.has("roof"): y += launch_height(s, x)
		elif s <= m.s + m.len: y += ramp_at((s - m.s) / m.len) * m.high
	return y
static func ramp_at(t: float) -> float: return t * t * (1.6 - .6 * t)

## Same profile for wheels and mesh. The short back slope lets a reversing kart roll over the lip.
const SHOULDER := 1.35
const BACK := 3.5
func launch_height(s: float, x: float) -> float:
	var d: float = s - launch.lip
	if d > BACK or s < launch.s: return 0.0
	var top := ramp_at((s - launch.s) / launch.len) if d <= 0 else 1.0 - d / BACK
	return launch.high * top * clampf((launch.wide - absf(x - launch.x)) / SHOULDER, 0, 1)

## Keep trees and street furniture out of the roof and its wings.
func beside_roof(p: Vector3) -> bool:
	if launch.is_empty(): return false
	var local: Vector3 = launch.frame.inverse() * p
	return absf(local.z) < launch.depth * .5 + 4.0 and absf(local.x) < 19.0

func lap_s(way: int, i: int, t: float) -> float:       # how far along the lap
	var w: WAY = ways[way]
	var s := (i + t) * w.step
	if way == 0: return s
	var end: float = w.s1 if w.s1 > w.s0 else w.s1 + main.length
	return fposmod(lerpf(w.s0, end, clampf(s / w.length, 0, 1)), main.length)
