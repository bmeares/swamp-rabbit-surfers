extends RefCounted
## Span-wire signals. The reference is Wade Hampton at Chick Springs, city
## corridor plan p.34 (existing conditions). Use surveyed lane counts only
## at mapped signals. Only reviewed split junctions share a rig.
const NAMES = preload("res://world/street_names.gd")
const SHAPES = preload("res://world/west_end.gd")
const STEEL := Color("586066")
const CABLE := Color("2d3236")
const CASE := Color("e6a743")
const FACE := Color("222832")
const HEIGHT := .43
const SAG := .64
const DROP := 1.37

# Work around the crossing in angular order. Add a virtual fourth arm at a
# T so the far-side cable has a pair of anchors even there.
static func _ring(drive: Array) -> Array:
	if drive.size() < 3 or drive.size() > 4: return []
	var arms := drive.duplicate()
	if arms.size() == 3:
		var stem := -1
		for i in 3:
			if arms[(i+1)%3][3].dot(arms[(i+2)%3][3]) < -.92:
				stem = i
		if stem < 0: return []
		var opposite: Array = arms[stem].duplicate()
		opposite[0] = -1
		opposite[3] = -opposite[3]
		arms.append(opposite)
	arms.sort_custom(func(a, b): return a[3].angle() < b[3].angle())
	for i in 4:
		if arms[i][3].cross(arms[(i+1)%4][3]) < .73 or arms[i][3].dot(arms[(i+2)%4][3]) > -.90:
			return []
	return arms

# The support is at the intersection of two offset curb lines. Protect the
# inside corners of bends and skip the whole rig if any anchor cannot fit.
static func _corner(w, p: Vector2, a: Array, b: Array) -> Vector3:
	var u: Vector2 = a[3]
	var v: Vector2 = b[3]
	for gap: float in [1.35, 2.15, 3.1, 4.25]:
		var q: Vector2 = p + (u*(b[4]+gap) + v*(a[4]+gap)) / u.cross(v)
		if w.in_carriageway(q, .55) or w._in_jhull([q]) or w._in_keep(q) or w._on_trail(q) or w._in_falls(q): continue
		return w._at(q, w.lift_at(q))
	return Vector3.INF

static func _lanes(a: Array, way: Array) -> Array:
	# An arm points out. Traffic heading in comes from the reverse direction
	# when we followed the way forward from the junction.
	var section: Array = way[7] if way.size() > 7 else []
	if section.is_empty(): return [a[4] - .66, .68]
	var inbound := int(section[1] if a[2] > 0 else section[0])
	var width: float = (section[3] - .6) / (section[0] + section[1] + section[2])
	var offsets := []
	for i in inbound:
		offsets.append(a[4] - .30 - (i + .5) * width)
	return offsets

static func _wire(start: Vector3, end: Vector3, t: float, support := false) -> Vector3:
	var sag := 4. * t * (1. - t)
	var lift := 1.08 - .42 * sag if support else -SAG * sag
	return start.lerp(end, t) + Vector3.UP * lift

static func plan(w, p: Vector2, drive: Array, ways: Array) -> Dictionary:
	if not drive.any(func(a): return ways[a[0]].size() > 7): return {}
	if drive.any(func(a): return ways[a[0]][4] or a[4] < 2.85): return {}
	var arms := _ring(drive)
	if arms.is_empty(): return {}
	var posts := PackedVector3Array()
	var level: float = w.surface_y(p)
	for i in 4:
		var pole := _corner(w, p, arms[i], arms[(i+1)%4])
		if not pole.is_finite(): return {}
		level = maxf(level, pole.y)
		posts.append(pole)
	var spans := []
	var main := 0
	for i in range(1,4):
		if arms[i][4] > arms[main][4]: main = i
	for i in 4:
		var a: Array = arms[i]
		if a[0] < 0: continue
		var crossing := NAMES.crossing(a, drive, ways)
		if crossing.is_empty(): return {}
		var incoming: Vector2 = a[3]
		var right := incoming.orthogonal()
		var start := posts[(i+1)%4]
		var end := posts[(i+2)%4]
		var xz := Vector2(start.x, start.z)
		var delta := Vector2(end.x, end.z) - xz
		var across := delta.dot(right)
		if absf(across) < 6.5: return {}
		var offsets := _lanes(a, ways[a[0]])
		var heads := PackedFloat32Array()
		for offset: float in offsets:
			var t := (right.dot(p - xz) + offset) / across
			if t < .05 or t > .95: return {}
			heads.append(t)
		# On the far side of a T, the wire would hang over the sidewalk.
		# Reach in from the curb with a pair of braced steel arms. The
		# entire span moves together, preserving the lane offsets.
		var inset := -1.
		for reach: float in [0., 1.65, 2.55, 3.45, 4.35]:
			var aligned := true
			for t: float in heads:
				var q := xz + t * delta + incoming*reach
				if incoming.dot(q-p) > -1.65 or not w.in_carriageway(q):
					aligned = false
					break
			if aligned:
				inset = reach
				break
		if inset < 0.: return {}
		for t: float in heads:
			level = maxf(level, w.surface_y(xz + t*delta + incoming*inset))
		var center: float = offsets[-1] - 2.28
		var blade := (right.dot(p - xz) + center) / across
		if minf(blade, 1.-blade)*absf(across) < 1.85: return {}
		spans.append([incoming, (i+1)%4, (i+2)%4, heads, crossing[0], blade, i%2 == main%2, inset])
	# Both wires are attached to a level collar. Leave five metres under
	# the lowest face even on the uphill side of the intersection.
	return {"junction":p, "posts":posts, "level":level + 5.0 + SAG + DROP, "spans":spans}

# One rig per physical crossing. The split carriageways have several signal
# nodes each, and no two-way section. Match every node before replacing any
# ordinary posts. Reviewed against county centrelines, SC RFA orthoimagery,
# Realizing Laurens Road pp. 22–24 and Augusta Road Master Plan fig. 28.
# Clockwise corner poles. Each row serves traffic approaching from across
# the junction: face direction, hook fractions between this pole and the
# next, cross street on the driver's right, optional braced reach.
const OUTER := [
	{
		"nodes": [Vector2(5511.3,2906), Vector2(5516.2,2917.8), Vector2(5526.5,2901.2), Vector2(5529.6,2912)],
		"poles": [Vector2(5500.8,2902.5), Vector2(5530.8,2891), Vector2(5540,2915.5), Vector2(5511.4,2928)],
		"bars": [
			[Vector2(5503.29,2888.86), Vector2(-3.91,1.91)],
			[Vector2(5536.17,2927.14), Vector2(3.94,-1.84)],
		],
		"rows": [
			[Vector2(3.6,8.8), [.81,.72,.64], "Verdae Boulevard"],
			[Vector2(-10.7,4.1), [.83,.69], "Laurens Road"],
			[Vector2(-4.9,-10.8), [.79,.64], "East Parkins Mill Road"],
			[Vector2(11.7,-3.4), [.84,.76,.67], "Laurens Road"],
		],
	},
	{
		"nodes": [Vector2(1947.6,4252.1), Vector2(1936.1,4252.3), Vector2(1950.6,4265.2), Vector2(1939.2,4265.2)],
		"poles": [Vector2(1926.6,4245.5), Vector2(1955,4243.5), Vector2(1960,4273), Vector2(1938.1,4286)],
		"bars": [
			[Vector2(1932.91,4240.66), Vector2(-4.19,1.15)],
			[Vector2(1954.34,4280.24), Vector2(3.74,-0.91)],
		],
		"rows": [
			[Vector2(2.9,11.6), [.77,.67,.57], "Mauldin Road"],
			[Vector2(-7.7,0), [.82,.75], "Augusta Road"],
			[Vector2(-2,-7.3), [.80,.63], "Potomac Avenue"],
			[Vector2(14,.2), [.90,.78], "Augusta Street", 7.95],
		],
	},
	{
		"nodes": [Vector2(4744.4,1410.9), Vector2(4734.3,1419.9)],
		"poles": [Vector2(4719,1406), Vector2(4745,1395), Vector2(4760,1414), Vector2(4734,1439)],
		"bars": [
			[Vector2(4726.73,1405.79), Vector2(-3.83,2.06)],
			[Vector2(4756.31,1432.79), Vector2(4.02,-1.67)],
		],
		"rows": [
			[Vector2(8.6,13.9), [.79,.68,.57], "Haywood Road"],
			[],
			[Vector2(-8.9,-16.6), [.80,.66], "Haywood Road"],
			[Vector2(9.3,-15.1), [.35,.22], "Laurens Road", 4.35],
		],
	},
	{
		"nodes": [Vector2(1034.9,2598.3)],
		"poles": [Vector2(1023,2598), Vector2(1036.4,2590.35), Vector2(1046,2599), Vector2(1033.65,2606.6)],
		"bars": [
			[Vector2(1020.64,2592.90), Vector2(-0.68,1.06)],
			[Vector2(1048.14,2603.70), Vector2(0.72,-1.04)],
		],
		"rows": [
			[Vector2(6.2,4.3), [.75,.62], "East Augusta Place"],
			[Vector2(-7.5,6.7), [.56,.42], "Augusta Street"],
			[Vector2(-8.7,-5.5), [.71,.57], "West Augusta Place"],
			[Vector2(5.9,-4.1), [.56,.43], "Augusta Street"],
		],
	},
	{
		"nodes": [Vector2(3300.3,82.7)],
		"poles": [Vector2(3286,85), Vector2(3295,68), Vector2(3316,82), Vector2(3301,96)],
		"bars": [
			[Vector2(3284.43,75.68), Vector2(-2.41,3.59)],
			[Vector2(3316.14,88.94), Vector2(2.28,-3.68)],
		],
		"rows": [
			[Vector2(12.5,7.7), [.81,.65,.49], "West Antrim Drive"],
			[Vector2(-2.3,11.8), [.39,.30], "Laurens Road", 3.8],
			[Vector2(-11.2,-7.5), [.77,.62,.47], "West Antrim Drive"],
			[],
		],
	},
]

# Stop bars cover only inbound lanes. Centre and half-width vectors follow
# each approach at the bar, outside the skewed junction. Sample the grade
# in short strips and bake into the same tile batch as the wire hardware.
static func _bars(w, rows: Array) -> Array:
	var bars := []
	for row: Array in rows:
		var points := PackedVector3Array()
		var center: Vector2 = row[0]
		var half: Vector2 = row[1]
		var depth := half.orthogonal().normalized() * .21
		var count := ceili(half.length() * 4.)
		for i in count + 1:
			var q := center + half * (2. * i / count - 1.)
			for p: Vector2 in [q-depth, q+depth]:
				points.append(w._at(p, w.Y.roads + w.CROSSWALK_ROAD_LIFT))
		bars.append(points)
	return bars

static func outer_plan(w, layout: Dictionary, junctions: Dictionary, ways: Array) -> Dictionary:
	var center := Vector2.ZERO
	var roads := {}
	for p: Vector2 in layout.nodes:
		if junctions[p].is_empty() or not w._signal_near(p): return {}
		center += p
		for arm: Array in junctions[p]:
			var way: Array = ways[arm[0]]
			if way[4]: return {}
			roads[way[6]] = true
	center /= layout.nodes.size()
	var level: float = w.surface_y(center)
	var posts := PackedVector3Array()
	for q: Vector2 in layout.poles:
		if w.in_carriageway(q,.55) or w._in_jhull([q]) or w._in_keep(q) or w._on_trail(q) or w._in_falls(q): return {}
		var foot: Vector3 = w._at(q, w.lift_at(q))
		posts.append(foot)
		level = maxf(level, foot.y)
	var spans := []
	for i in 4:
		var row: Array = layout.rows[i]
		if row.is_empty(): continue
		if not roads.has(row[2]): return {}
		var face: Vector2 = row[0].normalized()
		var heads := PackedFloat32Array(row[1])
		var inset: float = row[3] if row.size() > 3 else 0.
		var a: Vector2 = layout.poles[i] + face*inset
		var b: Vector2 = layout.poles[(i+1)%4] + face*inset
		for t: float in heads:
			var hit := a.lerp(b,t)
			if not w.in_carriageway(hit) or face.dot(center-hit) < 1.65: return {}
			level = maxf(level, w.surface_y(hit))
		var blade := heads[-1] - 2.45 / a.distance_to(b)
		spans.append([face, i, (i+1)%4, heads, row[2], blade, i%2 == 0, inset])
	return {"junction":center, "posts":posts, "level":level + 5.16 + SAG + DROP, "spans":spans, "bars":_bars(w,layout.bars)}

static func _top(site: Dictionary, i: int) -> Vector3:
	var q: Vector3 = site.posts[i]
	return Vector3(q.x, site.level, q.z)

static func _head(st: SurfaceTool, hook: Vector3, face: Vector3, through: bool):
	var up := Vector3.UP
	var right := up.cross(face)
	var mid := hook - up * .78
	SHAPES.beam(st, hook + up * .04, mid, .068, STEEL)
	# Yellow shell, black front and short projecting visors over each lens.
	var side := right * .235
	var height := up * .585
	var front := mid + face * .145
	var back := mid - face * .145
	SHAPES.quad(st, back+side-height, back-side-height, back-side+height, back+side+height, CASE)
	SHAPES.quad(st, front-side-height, front+side-height, front+side+height, front-side+height, FACE)
	for sign: float in [-1., 1.]:
		var d := side * sign
		SHAPES.quad(st, back+d-height, front+d-height, front+d+height, back+d+height, CASE)
		var h := height * sign
		SHAPES.quad(st, back-side+h, back+side+h, front+side+h, front-side+h, CASE)
	for light in 3:
		var at := front + up * (.38 * (1-light)) + face*.01
		var shade := Color("784439")
		if light == 1: shade = Color("815e31")
		if light == 2: shade = Color("2a554d")
		if light == (2 if through else 0):
			shade = Color(.19,1.,.62,.2) if through else Color(1.,.23,.13,.2)
		for j in 8:
			var u := (right*cos(TAU*j/8.) + up*sin(TAU*j/8.)) * .147
			var v := (right*cos(TAU*(j+1)/8.) + up*sin(TAU*(j+1)/8.)) * .147
			st.set_normal(face)
			st.set_color(shade)
			for vertex in [at, at+v, at+u]: st.add_vertex(vertex)
			if j < 4:
				SHAPES.quad(st, at+u, at+v, at+v+face*.155, at+u+face*.155, FACE)

# Long spans vanish in alternating fragments at rider height. Liberty's
# coverage shader takes a tangent, a side bit and the radius in decimetres.
# The strips share one extra surface per reviewed tile, with two triangles
# per segment in place of each eight-triangle square beam.
static func _cable(st: SurfaceTool, a: Vector3, b: Vector3, width: float):
	st.set_normal((b-a).normalized())
	st.set_color(Color(CABLE, 0.))
	for uv: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
		st.set_uv(Vector2(uv.x, width * 5.))
		st.add_vertex(a if uv.y == 0. else b)

static func emit(sites: Array, parent: Node3D, distance: float):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var boards := []
	var wires: SurfaceTool
	for site: Dictionary in sites:
		var outer := site.has("bars")
		if outer and not wires:
			wires = SurfaceTool.new()
			wires.begin(Mesh.PRIMITIVE_TRIANGLES)
		for bar: PackedVector3Array in site.get("bars", []):
			for i in range(0, bar.size()-2, 2):
				SHAPES.quad(st, bar[i], bar[i+2], bar[i+3], bar[i+1], Color("c9c8bb"))
		for i in 4:
			var tip := _top(site, i)
			var foot: Vector3 = site.posts[i]
			SHAPES.beam(st, foot-Vector3.UP*.15, tip+Vector3.UP*1.3, .254, STEEL)
			SHAPES.box(st, foot+Vector3.UP*.35, Vector3(.39,.74,.39), Color("848889"))
			SHAPES.box(st, tip+Vector3.UP*1.3, Vector3(.28,.12,.28), CABLE)
		for span: Array in site.spans:
			var start := _top(site, span[1])
			var end := _top(site, span[2])
			var along: Vector2 = span[0]
			if span[7] > 0.:
				var arm := Vector3(along.x,0.,along.y)*float(span[7])
				for pole: Vector3 in [start,end]:
					SHAPES.beam(st,pole,pole+arm,.098,STEEL)
					SHAPES.beam(st,pole+Vector3.UP*1.08,pole+arm+Vector3.UP*1.08,.094,STEEL)
					SHAPES.beam(st,pole+Vector3.UP*1.08,pole+arm,.074,STEEL)
					SHAPES.beam(st,pole+arm,pole+arm+Vector3.UP*1.08,.074,STEEL)
				start += arm
				end += arm
			for support in [true, false]:
				var prev := _wire(start, end, 0., support)
				for j in range(1, 9):
					var tip := _wire(start, end, j/8., support)
					if outer:
						_cable(wires, prev, tip, .055 if support else .070)
					else:
						SHAPES.beam(st, prev, tip, .034 if support else .045, CABLE)
					prev = tip
			for t: float in span[3]:
				var q := _wire(start, end, t)
				if outer:
					_cable(wires, q, _wire(start, end, t, true), .044)
				else:
					SHAPES.beam(st, q, _wire(start, end, t, true), .029, CABLE)
				_head(st, q, Vector3(along.x, 0., along.y), span[6])
			var board := _wire(start, end, span[5]) - Vector3.UP*.36
			boards.append([board, span[4], along.orthogonal()])
			SHAPES.beam(st, board+Vector3.UP*.19, _wire(start, end, span[5]), .06, STEEL)
	var node := MeshInstance3D.new()
	node.name = "wire_signals"
	node.mesh = st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://world/pendleton.gdshader")
	if wires:
		var cable_mat := ShaderMaterial.new()
		cable_mat.shader = preload("res://world/liberty_wire.gdshader")
		wires.set_material(cable_mat)
		wires.commit(node.mesh)
		node.mesh.surface_set_material(0,mat)
	else:
		node.material_override = mat
	node.visibility_range_end = distance
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	var labels := NAMES.batch(boards, distance, HEIGHT)
	if labels: parent.add_child(labels)
