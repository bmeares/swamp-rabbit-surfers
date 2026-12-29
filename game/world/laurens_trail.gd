extends RefCounted
## Green Line trusses and cored slab approaches. Dimensions per Carolina TEA,
## alignment and unpainted central decks per the city's 2026 Pictometry.
## https://www.carolina-tea.com/projects/srt-value-engineering
## https://citygis.greenvillesc.gov/arcgis/rest/services/CityImagery/2026_Pictometry_SP/MapServer
const Beams = preload("res://world/trail_decks.gd")
const APPROACH := 70. * .3048
const WEAR := .012
const LAURENS := {
	"name": "LaurensDeck", "area": Rect2(1810., -727., 156., 70.),
	"center": Vector2(1887.258, -690.7485), "axis": Vector2(.95632236, -.29231412),
	"truss": 160. * .3048, "before": 3, "after": 1, "panels": 16,
	"top": .58, "grade": Vector2.ZERO, "hw": 2.24,
}
# OSM 1180057700 between 1180057699 and 1099633845. Both railed
# approaches reach about 85 m. Fit four of the seven spans to the lower
# southeast bank and continue the northwest rails onto fill for one bay.
# Heights and grades fit the game terrain.
const HAYWOOD_AXIS := Vector2(.50627219, .86237374)
const HAYWOOD := {
	"name": "HaywoodDeck", "area": Rect2(4917., 1073., 125., 184.),
	"center": Vector2(4978.605, 1156.83) + HAYWOOD_AXIS * (APPROACH * .5), "axis": HAYWOOD_AXIS,
	"truss": 116. * .3048, "before": 3, "after": 4, "panels": 12,
	"top": 17.25, "grade": Vector2(.0395, .0395), "hw": 1.9,
}
const NORTH_WALK := [4968.5, 1150.]
const SOUTH_WALK := [4978.7, 1170.1]
const NORTH_BEND := [4940.4, 1101.5]
const NONE := {}

static func half(site: Dictionary) -> float:
	return (site.truss + (site.before + site.after) * APPROACH) * .5

static func ends(site: Dictionary) -> PackedVector2Array:
	var delta: Vector2 = site.axis * half(site)
	return PackedVector2Array([site.center - delta, site.center + delta])

static func surveyed(line: PackedVector2Array) -> bool:
	return line.size() >= 3 and line[-3].is_equal_approx(Vector2(1812.8, -668.)) \
		and line[-2].is_equal_approx(Vector2(1933.6, -704.8)) and line[-1].is_equal_approx(Vector2(1975.9, -718.))

# The old rail survey has a vertex inside Laurens' east span.
static func split(line: PackedVector2Array):
	if surveyed(line):
		line.remove_at(line.size() - 2)
		for p in ends(LAURENS): line.insert(line.size() - 1, p)

# OSM 1180057698 and 1180057701 are separate six-foot paths to the
# sidewalks. Keep every existing route index and direction.
static func reroute(w: Dictionary):
	var paths: Array = w.get("trail", [])
	if paths.size() <= 64 or not w.has("srt"): return
	if not (63. in w.srt or 63 in w.srt) or not (64. in w.srt or 64 in w.srt): return
	var upper: Array = paths[63]
	var lower: Array = paths[64]
	if upper.size() != 6 or lower.size() != 12 or upper[0] != [4912.1, 1044.7] or upper[-1] != [5040.7, 1265.9]: return
	if lower[0] != upper[-1] or lower[-1] != upper[0] or lower[6] != [4986.5, 1181.6] or lower[7] != [4947.5, 1113.4]: return
	var ab := ends(HAYWOOD)
	var rail: Vector2 = ab[0] - HAYWOOD.axis * APPROACH
	paths[63] = [upper[0], [rail.x, rail.y], [ab[0].x, ab[0].y], [ab[1].x, ab[1].y], upper[-1]]
	paths[64] = lower.slice(0, 7) + [SOUTH_WALK]
	w.srt.append(paths.size())
	paths.append([NORTH_WALK, NORTH_BEND] + lower.slice(8))

static func access(line: PackedVector2Array) -> bool:
	return line[0].is_equal_approx(Vector2(NORTH_WALK[0], NORTH_WALK[1])) or line[-1].is_equal_approx(Vector2(SOUTH_WALK[0], SOUTH_WALK[1]))

static func haywood_line(line: PackedVector2Array) -> bool:
	return line.size() == 5 and HAYWOOD.area.has_point(line[2]) and line[2].is_equal_approx(ends(HAYWOOD)[0]) and line[3].is_equal_approx(ends(HAYWOOD)[1])

# The routing graph has intermediate trail points every 20 m. Retain
# their IDs, align the through route and cut just the false road crossing.
static func reroute_guide(data: Dictionary):
	var pts: Array = data.points
	var i := pts.find([4920.9, 1059.4])
	if i < 0 or i + 26 >= pts.size() or pts[i+6] != [4976., 1155.2]: return
	if pts[i+22] != [4976.8, 1164.5] or pts[i+23] != [4967., 1147.5]: return
	for k in data.edges.size():
		var edge: Array = data.edges[k]
		if edge[0] != i+22 or edge[1] != i+23: continue
		data.edges.remove_at(k)
		pts[i+22] = SOUTH_WALK
		pts[i+23] = NORTH_WALK
		pts[i+26] = NORTH_BEND
		var ab := ends(HAYWOOD)
		for j in range(i, i+14):
			var q := Geometry2D.get_closest_point_to_segment(Vector2(pts[j][0], pts[j][1]),
					ab[0] - HAYWOOD.axis * APPROACH, ab[1])
			pts[j] = [q.x, q.y]
		return

# X along the full deck, zero at its midpoint. Both truss bearings are
# level. The same two approach grades drive the mesh, physics and walkers.
static func rise(site: Dictionary, x: float) -> float:
	var h := half(site)
	return minf(0., x + h - APPROACH * site.before) * site.grade.x + minf(0., h - x - APPROACH * site.after) * site.grade.y

static func top(site: Dictionary, p: Vector2) -> float:
	return site.top + rise(site, (p - site.center).dot(site.axis))

static func record(site: Dictionary) -> Array:
	var x := Vector3(site.axis.x, 0., site.axis.y)
	var origin := Vector3(site.center.x, site.top - .2, site.center.y)
	var h := half(site)
	return [Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), origin), h * 2.,
		site.top + rise(site, -h), site.top + rise(site, h), site.center, site.axis]

static func on_deck(site: Dictionary, p: Vector2, width: float) -> bool:
	var d: Vector2 = p - site.center
	return absf(d.dot(site.axis)) < half(site) and absf(d.cross(site.axis)) <= width

static func above_road(p: Vector2) -> bool:
	return (LAURENS.area.has_point(p) and on_deck(LAURENS, p, 3.)) or (HAYWOOD.area.has_point(p) and on_deck(HAYWOOD, p, 3.))

static func end_lift(site: Dictionary, p: Vector2, lift: float) -> float:
	var d: Vector2 = p - site.center
	var over := absf(d.dot(site.axis)) - half(site)
	if over < -4.6 or over >= 8. or absf(d.cross(site.axis)) > 3.2: return -1.
	return lerpf(WEAR, lift, smoothstep(0., 8., over))

# A short fill on each bank. Level across each threshold for one raster
# cell, feather back to the original ground away from the paths. Leave
# both roads alone, including their shoulders and sidewalks.
static func grade(terrain):
	if not terrain.img: return
	for site: Dictionary in [LAURENS, HAYWOOD]:
		var ab := ends(site)
		for k in 2:
			var end := ab[k]
			var axis: Vector2 = site.axis if k else -site.axis
			var y := top(site, end) - WEAR
			var haywood: bool = site == HAYWOOD
			var reach := 175. if haywood else 38.
			var start := (68. if not k else 92.) if haywood else 12.
			var center := Vector2i((end - terrain.origin) / terrain.px)
			var radius := ceili((reach + 16.) / terrain.px)
			for j in range(center.y - radius, center.y + radius + 1):
				for i in range(center.x - radius, center.x + radius + 1):
					var q: Vector2 = terrain.origin + Vector2(i, j) * terrain.px - end
					var s := q.dot(axis)
					var d := absf(q.cross(axis))
					if s < -start or s > reach or d >= 16.: continue
					var weight := 1. - smoothstep(6., 8.5, d)
					var h := y
					if haywood:
						# The forks and both lower paths share the earth bank.
						var across := q.cross(HAYWOOD_AXIS)
						weight = 1. - smoothstep(8., 14., absf(across + 2.5))
						weight *= smoothstep(-start, -56. if not k else -78., s)
						weight *= 1. - smoothstep(48. if not k else 130., 90. if not k else 175., s)
						if not k:
							h += .039 * minf(s + 2.5, 0.) + .042 * minf(s + 32., 0.) - .036 * maxf(s - 2.5, 0.)
						else:
							h += .035 * minf(s + 2.5, 0.) - .036 * maxf(s - 2.5, 0.)
					else:
						weight *= smoothstep(-12., -5., s) * (1. - smoothstep(31., 38., s))
						# Keep Laurens' junction with the short Hillside spur level.
						h += .018 * maxf(s - 22., 0.) if k else -.061 * maxf(s - 3., 0.)
					if weight <= 0.: continue
					var old: float = terrain.img.get_pixel(i, j).r
					terrain.img.set_pixel(i, j, Color(lerpf(old, h, weight), 0., 0.))

# Single riding plane per straight grade. Railing posts and braces are
# batched visuals, with one simple guard collider along each run.
static func build(site: Dictionary, b: Array, id: String, terrain) -> Node3D:
	var root := Node3D.new()
	root.name = id
	root.transform = b[0]
	var body := StaticBody3D.new()
	body.name = site.name
	root.add_child(body)
	var concrete := SurfaceTool.new()
	var steel := SurfaceTool.new()
	var paint := SurfaceTool.new()
	var asphalt := SurfaceTool.new()
	for st in [concrete, steel, asphalt, paint]: st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := half(site)
	var left: float = -h + site.before * APPROACH
	var right: float = h - site.after * APPROACH
	var hw: float = site.hw
	var approaches := [Vector2(-h, left), Vector2(right, h)]
	var runs := [Vector2(-h, h)] if site.grade == Vector2.ZERO else approaches + [Vector2(left, right)]
	for run: Vector2 in runs:
		# Short slabs keep Godot's capsule in contact on the descent.
		# A single tilted 85 m box intermittently loses floor snap.
		var slope := rise(site, run.y) - rise(site, run.x)
		var count := 1 if is_zero_approx(slope) else roundi((run.y - run.x) * 2. / APPROACH)
		for k in count:
			var x0 := lerpf(run.x, run.y, float(k) / count)
			var x1 := lerpf(run.x, run.y, float(k + 1) / count)
			var a := Vector3(x0, rise(site, x0) - .08, 0.)
			var c := Vector3(x1, rise(site, x1) - .08, 0.)
			Beams._beam(concrete, body, a, c, hw * 2., .56)
	for run: Vector2 in approaches:
		var a := Vector3(run.x, rise(site, run.x), 0.)
		var c := Vector3(run.y, rise(site, run.y), 0.)
		Beams._beam(asphalt, body, a + Vector3.UP * .191, c + Vector3.UP * .191, hw * 2. - .48, .03, false)
		for k in roundi((run.y - run.x) / 12.192):
			var x := run.x + 3. + k * 12.192
			if x + 3.048 > run.y: break
			Beams._beam(paint, body, Vector3(x, rise(site, x) + .208, 0), Vector3(x + 3.048, rise(site, x + 3.048) + .208, 0), .1, .006, false)
	# One three-post bent under the inboard end of each approach bay.
	for k in site.before + site.after:
		var x: float = left - k * APPROACH if k < site.before else right + (k - site.before) * APPROACH
		var y := rise(site, x)
		Beams._beam(concrete, body, Vector3(x, y - .71, -hw - .21), Vector3(x, y - .71, hw + .21), 1.1, .7)
		for z: float in [-hw + .59, 0., hw - .59]:
			var p: Vector3 = root.transform * Vector3(x, 0., z)
			var foot: float = terrain.height(p.x, p.z) - root.position.y - .4
			if foot < y - 1.06:
				Beams._beam(concrete, body, Vector3(x, foot, z), Vector3(x, y - 1.05, z), .55, .55)
	for side: float in [-1., 1.]:
		var z := side * (hw - .12)
		var rails := runs.duplicate()
		if site == HAYWOOD: rails.append(Vector2(-h - APPROACH, -h))
		for run: Vector2 in rails:
			var a := Vector3(run.x, rise(site, run.x), z)
			var c := Vector3(run.y, rise(site, run.y), z)
			if run.x < -h: # The north rail continues onto the graded bank.
				var p := root.transform * a
				a.y = terrain.height(p.x, p.z) - root.position.y
				for k in 10:
					var post := a.lerp(c, float(k) / 9.)
					Beams._beam(steel, body, post - Vector3.UP * .18, post + Vector3.UP * 1.47, .09, .09, false)
			var guard := CollisionShape3D.new()
			guard.shape = BoxShape3D.new()
			guard.shape.size = Vector3(a.distance_to(c), 1.45, .16)
			guard.position = (a + c) * .5 + Vector3.UP * .925
			guard.rotation.z = atan2(c.y - a.y, c.x - a.x)
			body.add_child(guard)
			for y: float in [.34, .61, .88, 1.15, 1.46]:
				Beams._beam(steel, body, a + Vector3.UP * y, c + Vector3.UP * y, .075, .075, false)
		for run: Vector2 in approaches:
			var a := Vector3(run.x, rise(site, run.x), z)
			var c := Vector3(run.y, rise(site, run.y), z)
			Beams._beam(concrete, body, a + Vector3.UP * .4, c + Vector3.UP * .4, .23, .40, false)
			var posts := roundi((run.y - run.x) / 2.4)
			for k in posts + 1:
				var p := a.lerp(c, float(k) / posts)
				Beams._beam(steel, body, p + Vector3.UP * .60, p + Vector3.UP * 1.47, .09, .09, false)
		for y: float in [-.25, 2.52]:
			Beams._beam(steel, body, Vector3(left, y, z), Vector3(right, y, z), .23, .22, false)
		var bay: float = site.truss / site.panels
		for k in site.panels + 1:
			var x: float = left + k * bay
			Beams._beam(steel, body, Vector3(x, -.25, z), Vector3(x, 2.52, z), .16, .16, false)
			if k < site.panels:
				var low := Vector3(x, -.25, z)
				var high := Vector3(x + bay, 2.52, z)
				if (k % 2 == 0 if site == HAYWOOD else k * 2 < site.panels):
					low.x += bay
					high.x -= bay
				Beams._beam(steel, body, low, high, .14, .16, false)
	for part in [[paint, "Paint", Color("ecb82b")], [concrete, "Concrete", Color("b8b3a6")], [steel, "Truss", Color("60372b")], [asphalt, "Asphalt", Color("636261")]]:
		var node := MeshInstance3D.new()
		node.name = part[1]
		node.mesh = part[0].commit()
		var mat := StandardMaterial3D.new()
		mat.albedo_color = part[2]
		mat.roughness = .88
		node.material_override = mat
		root.add_child(node)
	return root
