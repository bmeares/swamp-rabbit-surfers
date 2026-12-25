extends RefCounted
# Soft shapes for the missions' own things, drawn into a SurfaceTool with vertex colors: turned (lathe), bent (pipe) and
# cut from a board (slab). Smooth where the thing is round, a worn edge where it is not.

# A triangle, facing the way its normals point.
static func _face(st: SurfaceTool, v: Array, n: Array, color: Color):
	var flip: bool = (v[1] - v[0]).cross(v[2] - v[0]).dot(n[0] + n[1] + n[2]) > 0.0
	st.set_color(color)
	for i in ([0, 2, 1] if flip else [0, 1, 2]):
		st.set_normal(n[i]); st.add_vertex(v[i])

static func _quad(st: SurfaceTool, v: Array, n: Array, color: Color):
	for t in [[0, 1, 2], [0, 2, 3]]:
		var three: Array = t.map(func(i): return v[i])
		if (three[1] - three[0]).cross(three[2] - three[0]).length_squared() > 1e-14: _face(st, three, t.map(func(i): return n[i]), color)

# Turned on a lathe round the y axis: `profile` is [radius, height] from one end to the other. A bend sharper than about
# 50 degrees stays an edge.
static func lathe(st: SurfaceTool, profile: Array, at: Vector3, color: Color, rotation := Vector3.ZERO, sides := 14):
	var basis := Basis.from_euler(rotation)
	var up: bool = profile[-1][1] >= profile[0][1]
	var across: Array = []             # each piece's own normal, in the plane of radius and height
	for i in profile.size() - 1:
		var d := Vector2(profile[i + 1][0] - profile[i][0], profile[i + 1][1] - profile[i][1]).normalized()
		across.append(Vector2(d.y, -d.x) if up else Vector2(-d.y, d.x))
	for i in across.size():
		var ends := [across[i], across[i]]
		if i > 0 and across[i].dot(across[i - 1]) > .64: ends[0] = (across[i] + across[i - 1]).normalized()
		if i < across.size() - 1 and across[i].dot(across[i + 1]) > .64: ends[1] = (across[i] + across[i + 1]).normalized()
		for k in sides:
			var v := []
			var n := []
			for c in [[0, 0], [0, 1], [1, 1], [1, 0]]:
				var turn: float = TAU * (k + c[1]) / sides
				var out := Vector3(cos(turn), 0, sin(turn))
				v.append(at + basis * (out * float(profile[i + c[0]][0]) + Vector3.UP * float(profile[i + c[0]][1])))
				n.append(basis * (out * ends[c[0]].x + Vector3.UP * ends[c[0]].y))
			_quad(st, v, n, color)

static func ball(st: SurfaceTool, radius: float, at: Vector3, color: Color, stretch := 1.0, sides := 14, rings := 8):
	var profile := []
	for i in rings + 1:
		var a := -PI * .5 + PI * i / rings
		profile.append([maxf(0.0, cos(a)) * radius, sin(a) * radius * stretch])
	lathe(st, profile, at, color, Vector3.ZERO, sides)

# A bent pipe through `path`, with round ends.
static func pipe(st: SurfaceTool, path: Array, radius: float, color: Color, sides := 10):
	var rings: Array = []             # [center, side, up, radius, how far the normal leans along the pipe, along]
	var side := Vector3.ZERO
	for i in path.size():
		var along: Vector3 = (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		if side == Vector3.ZERO: side = along.cross(Vector3.RIGHT if absf(along.x) < .8 else Vector3.UP)
		side = (side - along * side.dot(along)).normalized()
		var up := along.cross(side)
		if i == 0:
			for a in [90.0, 60.0, 30.0]: rings.append([path[i] - along * radius * sin(deg_to_rad(a)), side, up, radius * cos(deg_to_rad(a)), -sin(deg_to_rad(a)), along])
		rings.append([path[i], side, up, radius, 0.0, along])
		if i == path.size() - 1:
			for a in [30.0, 60.0, 90.0]: rings.append([path[i] + along * radius * sin(deg_to_rad(a)), side, up, radius * cos(deg_to_rad(a)), sin(deg_to_rad(a)), along])
	for i in rings.size() - 1:
		for k in sides:
			var v := []
			var n := []
			for c in [[0, 0], [0, 1], [1, 1], [1, 0]]:
				var r: Array = rings[i + c[0]]
				var turn: float = TAU * (k + c[1]) / sides
				var out: Vector3 = r[1] * cos(turn) + r[2] * sin(turn)
				v.append(r[0] + out * r[3])
				n.append((out * sqrt(1.0 - r[4] * r[4]) + r[5] * r[4]).normalized())
			_quad(st, v, n, color)

# Sawn from a board: `outline` (x, y; around a point inside it) and `depth` along z, the edges broken by `edge`.
static func slab(st: SurfaceTool, outline: PackedVector2Array, depth: float, at: Vector3, color: Color, rotation := Vector3.ZERO, edge := .012, round_side := false):
	var basis := Basis.from_euler(rotation)
	edge = minf(edge, depth * .4)
	var ccw := outline.duplicate()
	if Geometry2D.is_polygon_clockwise(ccw): ccw.reverse()
	var count := ccw.size()
	var outs := PackedVector2Array()          # the outward normal of each side
	for i in count: outs.append((ccw[(i + 1) % count] - ccw[i]).normalized())
	for i in count: outs[i] = Vector2(outs[i].y, -outs[i].x)
	var inner := PackedVector2Array()
	for i in count:
		var m := outs[(i - 1 + count) % count] + outs[i]
		inner.append(ccw[i] - m / maxf(.6, m.length_squared()) * 2.0 * edge)
	var place := func(p: Vector2, z: float) -> Vector3: return at + basis * Vector3(p.x, p.y, z)
	var front := Geometry2D.triangulate_polygon(inner)
	for s in [-1.0, 1.0]:
		var n: Vector3 = basis * Vector3(0, 0, s)
		for i in range(0, front.size(), 3):
			_face(st, range(3).map(func(k): return place.call(inner[front[i + k]], s * depth * .5)), [n, n, n], color)
	for i in count:
		var j := (i + 1) % count
		var na := outs[i]
		var nb := outs[i]
		if outs[i].dot(outs[(i - 1 + count) % count]) > (.64 if round_side else .93): na = (outs[i] + outs[(i - 1 + count) % count]).normalized()
		if outs[i].dot(outs[j]) > (.64 if round_side else .93): nb = (outs[i] + outs[j]).normalized()
		var a3: Vector3 = basis * Vector3(na.x, na.y, 0)
		var b3: Vector3 = basis * Vector3(nb.x, nb.y, 0)
		var deep := depth * .5 - edge
		_quad(st, [place.call(ccw[i], -deep), place.call(ccw[j], -deep), place.call(ccw[j], deep), place.call(ccw[i], deep)], [a3, b3, b3, a3], color)
		for s in [-1.0, 1.0]:
			var z: Vector3 = basis * Vector3(0, 0, s)
			_quad(st, [place.call(ccw[i], s * deep), place.call(ccw[j], s * deep), place.call(inner[j], s * depth * .5), place.call(inner[i], s * depth * .5)], [a3, b3, z, z], color)

# Outlines for slab().
static func rounded(size: Vector2, corner := .08, steps := 4) -> PackedVector2Array:
	var out := PackedVector2Array()
	corner = minf(corner, minf(size.x, size.y) * .5)
	for q in 4:
		var c: Vector2 = [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)][q] * (size * .5 - Vector2.ONE * corner)
		for i in steps + 1: out.append(c + Vector2.from_angle(PI * .5 * (q + float(i) / steps)) * corner)
	return out

static func picket(width: float, height: float) -> PackedVector2Array:
	var w := width * .5
	return PackedVector2Array([Vector2(-w, 0), Vector2(w, 0), Vector2(w, height - width * .75), Vector2(w * .55, height - width * .2), Vector2(0, height), Vector2(-w * .55, height - width * .2), Vector2(-w, height - width * .75)])

# Flat below, round above: a mailbox seen from its door.
static func arched(width: float, height: float, steps := 8) -> PackedVector2Array:
	var r := width * .5
	var out := PackedVector2Array([Vector2(-r, 0), Vector2(r, 0)])
	for i in steps + 1: out.append(Vector2(0, height - r) + Vector2.from_angle(PI * i / steps) * r)
	return out

# A block with generously rounded edges and corners (a cab, an engine hood, a counterweight). `taper` (x, z) narrows the
# top: 0 none, .2 a fifth.
static func brick(st: SurfaceTool, size: Vector3, at: Vector3, color: Color, rotation := Vector3.ZERO, radius := .15, taper := Vector2.ZERO):
	var basis := Basis.from_euler(rotation)
	var half := size * .5
	radius = minf(radius, minf(half.x, minf(half.y, half.z)) * .98)
	var core := half - Vector3.ONE * radius
	var grid := [[-1.0, -1.0], [-1.0, -.4142], [-1.0, 0.0], [1.0, 0.0], [1.0, .4142], [1.0, 1.0]]      # [which corner, how far the normal leans]
	for axis in 3:
		var u := (axis + 1) % 3
		var w := (axis + 2) % 3
		for s in [-1.0, 1.0]:
			for i in 5:
				for k in 5:
					var v := []
					var n := []
					for c in [[0, 0], [1, 0], [1, 1], [0, 1]]:
						var gu: Array = grid[i + c[0]]
						var gw: Array = grid[k + c[1]]
						var out := Vector3.ZERO
						out[axis] = s; out[u] = gu[1]; out[w] = gw[1]
						out = out.normalized()
						var p := Vector3.ZERO
						p[axis] = s * core[axis]; p[u] = gu[0] * core[u]; p[w] = gw[0] * core[w]
						p += out * radius
						var up := (p.y / size.y + .5)
						p.x *= 1.0 - taper.x * up; p.z *= 1.0 - taper.y * up
						v.append(at + basis * p); n.append(basis * out)
					_quad(st, v, n, color)

# A straight bar between two points, with a round section.
static func bar(st: SurfaceTool, a: Vector3, b: Vector3, radius: float, color: Color, sides := 8):
	pipe(st, [a, b], radius, color, sides)

# A caterpillar track seen from the side, its middle at `at`: a rubber belt with cleats, sprockets and rollers inside.
static func track(st: SurfaceTool, at: Vector3, width: float, height: float, length: float, belt: Color, steel: Color):
	var r := height * .5
	var flat := length * .5 - r
	var loop := PackedVector2Array()
	for i in 9: loop.append(Vector2(flat, 0) + Vector2.from_angle(-PI * .5 + PI * i / 8.0) * r)
	for i in 9: loop.append(Vector2(-flat, 0) + Vector2.from_angle(PI * .5 + PI * i / 8.0) * r)
	slab(st, loop, width, at, belt, Vector3(0, PI * .5, 0), .06, true)
	var around := PI * r * 2.0 + flat * 4.0
	var cleats := int(around / .42)
	for i in cleats:
		var s := around * i / cleats
		var p := Vector2.ZERO
		var turn := 0.0
		if s < flat * 2.0: p = Vector2(-flat + s, r)
		elif s < flat * 2.0 + PI * r:
			turn = -(s - flat * 2.0) / r
			p = Vector2(flat, 0) + Vector2.from_angle(PI * .5 + turn) * r
		elif s < flat * 4.0 + PI * r:
			turn = PI
			p = Vector2(flat - (s - flat * 2.0 - PI * r), -r)
		else:
			turn = PI - (s - flat * 4.0 - PI * r) / r
			p = Vector2(-flat, 0) + Vector2.from_angle(PI * .5 + turn) * r
		slab(st, rounded(Vector2(.2, .12), .03, 2), width + .06, at + Vector3(0, p.y, -p.x), belt.darkened(.25), Vector3(0, PI * .5, turn), .02)
	for side in [-1.0, 1.0]:
		for z in [-flat, flat]:
			lathe(st, [[0, .05], [r * .32, .05], [r * .36, .02], [r * .62, .02], [r * .66, 0]], at + Vector3(side * width * .5, 0, z), steel, Vector3(0, 0, -side * PI * .5), 16)
		for k in 3: lathe(st, [[0, .04], [r * .28, .04], [r * .32, 0]], at + Vector3(side * width * .5, -r * .3, lerpf(-flat, flat, (k + 1) / 4.0)), steel, Vector3(0, 0, -side * PI * .5), 12)

# A tire with a deep rim, its axle along x; `side` is the way its face looks.
static func wheel(st: SurfaceTool, at: Vector3, radius: float, width: float, side: float, tire: Color, rim: Color):
	var h := width * .5
	lathe(st, [[radius * .55, -h], [radius * .9, -h], [radius, -h * .6], [radius, h * .6], [radius * .9, h], [radius * .62, h], [radius * .58, h * .7]], at, tire, Vector3(0, 0, -side * PI * .5), 20)
	lathe(st, [[radius * .6, h * .72], [radius * .3, h * .45], [radius * .28, h * .8], [radius * .2, h * .9], [0, h * .92]], at, rim, Vector3(0, 0, -side * PI * .5), 20)

# A thin rod for a lattice, open at its ends.
static func strut(st: SurfaceTool, a: Vector3, b: Vector3, radius: float, color: Color, sides := 6):
	var along := (b - a).normalized()
	var side := along.cross(Vector3.RIGHT if absf(along.x) < .8 else Vector3.UP).normalized()
	var up := along.cross(side)
	for k in sides:
		var n0 := side * cos(TAU * k / sides) + up * sin(TAU * k / sides)
		var n1 := side * cos(TAU * (k + 1) / sides) + up * sin(TAU * (k + 1) / sides)
		_quad(st, [a + n0 * radius, a + n1 * radius, b + n1 * radius, b + n0 * radius], [n0, n1, n1, n0], color)
