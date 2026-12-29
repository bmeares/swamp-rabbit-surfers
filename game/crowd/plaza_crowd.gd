extends RefCounted
## ONE City Plaza. The sidewalk survey follows Main and stops at each end of
## Laurens. A few people take the long walk past the cafés and back by the water.
const ONE = preload("res://world/one_city_plaza.gd")
const GEO = preload("res://crowd/geo.gd")
const CENTER := ONE.ORIGIN + ONE.EAST * 24.0 + ONE.SOUTH * 8.0
const MAX_GUESTS := {"High": 6, "Low": 4, "Basic": 2}
const MAIN := Rect2(212, -694, 16, 32)
const WALK := [
	Vector2(-14,0), Vector2(-13,-2.5), Vector2(-9,-3.5), Vector2(-6,-2.6),
	Vector2(-4,-1.2), Vector2(-1,2.6), Vector2(5,3.6), Vector2(10,4.4),
	Vector2(20,6), Vector2(27,6), Vector2(36,5.45), Vector2(50,5.25),
	Vector2(59,5.8), Vector2(61.5,6.8), Vector2(61.9,9), Vector2(60.5,11.5),
	Vector2(58,12.1), Vector2(55,12.14), Vector2(49,13.2), Vector2(44,13.42),
	Vector2(40,13.34), Vector2(37,13.53), Vector2(31,13.72), Vector2(25,13.7),
	Vector2(18,13.1), Vector2(2,11.1), Vector2(-3,11.3), Vector2(-8,13.84),
	Vector2(-12.8,12), Vector2(-14,8)
]

static func route() -> Dictionary:
	# Ease each corner so neither of the two offset lanes jumps at a bend.
	var points := PackedVector2Array()
	for i in WALK.size():
		var p: Vector2 = WALK[i]
		var a := p.move_toward(WALK[i-1], .85)
		var b := p.move_toward(WALK[(i+1) % WALK.size()], .85)
		for j in 9:
			var t := j / 8.
			var q := a.lerp(p,t).lerp(p.lerp(b,t),t)
			points.append(ONE.point(q.x,q.y))
	points.append(points[0])
	return GEO.line(points)

# Both Main Street surveys run into the row of bollards. Pass on either
# side, between the round lawn and the street lamps. Leave room for a dog.
static func main_walk(at: Vector2, f: Vector2, off: float, dog: bool) -> Vector2:
	var u := (at - ONE.ORIGIN).dot(ONE.EAST)
	var v := (at - ONE.ORIGIN).dot(ONE.SOUTH)
	var right := GEO.right(f)
	var weight := smoothstep(2.,5.,v) * (1. - smoothstep(26.5,30.,v))
	if u < 64. or u > 66. or absf(f.dot(ONE.SOUTH)) < .95: weight = 0.
	var lane := 64.84 if u < 65.45 else 66.68
	return at + ONE.EAST * ((lane-u)*weight) + right * (lerpf(off, -.13, weight) if dog else off)

# No extra tables or stools among the permanent ones. The survey's Methodical
# patio marker lands inside the west building, behind the café window.
static func furnished(p: Vector2) -> bool:
	var relative := p - ONE.ORIGIN
	return Rect2(-25., -15., 90., 41.).has_point(Vector2(relative.dot(ONE.EAST), relative.dot(ONE.SOUTH)))

static func visitors(crowd, pos: Vector2, available: int) -> int:
	# Allow a full block beyond the render radius to populate the square
	# as a rider approaches, keeping the whole walk within the normal ring.
	if not crowd.enabled or available <= 0 or pos.distance_squared_to(CENTER) > 185.*185.: return 0
	var c: Dictionary = crowd.clock()
	var activity: float = crowd.busy("park", c.hour, int(c.day), c.season)
	return mini(available, roundi(MAX_GUESTS[crowd.quality] * crowd.MOBILE_SCALE * activity))

static func can_spawn(crowd, p: Vector2, pos: Vector2, rmin: float, rmax: float) -> bool:
	var d := p.distance_to(pos)
	if d > rmax or p.distance_to(crowd._spots[crowd._nearest(p)]) < crowd.ELBOW: return false
	return not crowd.in_exclusion(p, 2.) and (d >= rmin or not crowd._in_view(p))

static func spawn(crowd, pos: Vector2, rmin: float, rmax: float):
	var guests: Array = crowd._spawn_memo.get_or_add("plaza", [])
	var here := guests.filter(func(a): return not a.dead)
	var seated := here.filter(func(a): return a.type == "diner")
	var walkers := here.size() - seated.size()
	# A pair between armrests, turned slightly inwards. Vary the bay by day.
	# If the arrival camera just rejected a sitter, try a passer-by instead.
	var rejected: bool = not guests.is_empty() and guests[-1].dead
	if seated.size() < mini(2, walkers) and not rejected:
		var side: float = -1. if seated.is_empty() else -seated[0].side
		# The fountain has 24 lengths. Armrests stand on alternating ones.
		var bay := lerpf(ONE.RILL_FROM, ONE.RILL_TO, (14.5 + 2 * (int(crowd.clock().day) % 3)) / 24.)
		var u := bay + side * .54
		var normal := (ONE.EAST + ONE.SOUTH * (ONE.runnel(1.) - ONE.runnel(0.))).normalized().orthogonal()
		var place := ONE.point(u, ONE.runnel(u)) + normal * .82
		if can_spawn(crowd, place, pos, rmin, rmax):
			var diner: Dictionary = crowd._agent("diner", "plaza", place)
			diner.yaw = GEO.yaw(normal.rotated(-side * .18))
			diner.side = side
			# Give close companions different shirts, including on their far models.
			if not seated.is_empty():
				var other: Color = seated[0].col
				var diff: Color = diner.col - other
				if Vector3(diff.r,diff.g,diff.b).length_squared() < .36:
					diner.col = crowd.SHIRTS[1 if other.r > other.b else 7]
			guests.append(diner)
			return
	# If the camera covers the stone on arrival, leave room for sitters
	# when it turns away. Six walkers on one loop look like a procession.
	if walkers >= 4: return
	var line: Dictionary = crowd.lines.sidewalk[-1]
	var s: float = crowd.rng.randf() * line.len
	var p := GEO.at(line, s)
	if not can_spawn(crowd, p, pos, rmin, rmax) or here.any(func(a): return a.xz.distance_squared_to(p) < 8.*8.): return
	var a: Dictionary = crowd._agent("walker", "plaza", p)
	a.kind = "sidewalk"
	a.li = crowd.lines.sidewalk.size()-1
	a.s = s
	a.dir = 1 if walkers % 2 == 0 else -1
	a.lane = .32
	a.yaw = GEO.yaw(GEO.tangent(line, s) * a.dir)
	a.cxs = PackedFloat32Array()  # the circuit stays inside the pedestrian plaza
	guests.append(a)

# The water garden has a .548 m seat and a .265 m step. Keep the normal
# seated clip above the knees and extend the shins to rest shoes on the step.
class Footrest extends SkeletonModifier3D:
	var lift: float
	func _process_modification_with_delta(_dt: float):
		var sk := get_skeleton()
		for side in [".L", ".R"]:
			var knee := sk.find_bone("shin"+side)
			var foot := sk.find_bone("foot"+side)
			if knee < 0 or foot < 0: continue
			var leg := sk.get_bone_global_pose(knee)
			var shoe := sk.get_bone_global_pose(foot)
			var down := shoe.origin - leg.origin
			# The sit clip's soles start at floor level. Raise the ankle by
			# the step above that floor and preserve the level shoe basis.
			var rise := .265 - lift - .012
			var angle := acos(clampf((-down.y - rise) / down.length(), -1., 1.))
			leg.basis = Basis(Vector3.RIGHT, angle - atan2(-down.z, -down.y)) * leg.basis
			sk.set_bone_global_pose(knee,leg)
			shoe.origin = sk.get_bone_global_pose(foot).origin
			sk.set_bone_global_pose(foot,shoe)

static func sit(n: Node3D, hip: float):
	# Hip to trouser seat, then allow for the uphill side of the paving.
	var lift := .548 - (hip - .13) - .008
	n.set_meta("lift", lift)
	for ap: AnimationPlayer in n.get_meta("aps"):
		ap.play("sit", 0.)
	for sk: Skeleton3D in n.find_children("*", "Skeleton3D", true, false):
		var fit := Footrest.new()
		fit.lift = lift
		sk.add_child(fit)
