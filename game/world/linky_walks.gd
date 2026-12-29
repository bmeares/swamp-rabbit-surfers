extends RefCounted
## City Trails gives us the eight approaches. Fill their missing circular
## garden and the short connection to the greenway from the county aerial.
## The whole group goes through the Falls grading and collision pass.
const RING := Vector2(-265.43, -424.19)
const EAST := Vector2(-253.5, -420.0)  # gis_13_0
const WEST := Vector2(-274.3, -416.1)  # gis_12_0 / gis_274_0
const ARBOR := Vector2(-238.1, -399.3) # gis_14_0 / gis_273_0
const PATH_NAME := "Linky Stone Park Trail"

# Greenville's 2026 aerial shows a semicircle of brick where the two walks
# meet Reedy View Drive. The GIS centre lines end on the same spot, so
# extruding both all the way put two retaining walls in the greenway.
const LANDING := Vector2(-221.76, -379.74)
const ALONG := Vector2(.821758, .569837)
const RADIUS := 3.8
const LEVEL := 5.76
const ENTRY := Vector2(-241.76, -392.48)
const EAST_LEG := "gis_16_0"
const WEST_LEG := "gis_273_0"
const THROAT := .50  # angle of each approach from the diameter, radians

static func _at(angle: float) -> Vector2:
	return LANDING + ALONG.rotated(-angle) * RADIUS

static func _axis(east: bool) -> Vector2:
	return ALONG.rotated(-THROAT if east else THROAT - PI)

static func _mouth(east: bool, hw: float) -> Vector2:
	return LANDING + _axis(east) * sqrt(RADIUS * RADIUS - hw * hw)

static func _level(p: Vector2) -> float:
	return LEVEL - .046 * (p - LANDING).dot(ALONG)

# Each path terminates on a chord of the brick landing. Use the full
# paving width, including the margin that the Falls mesh adds on each side.
static func approach(line: Dictionary, hw: float) -> Array:
	if line.id == EAST_LEG:
		return line.pts.slice(0, -3) + [_mouth(true, hw)]
	if line.id == WEST_LEG:
		return [_mouth(false, hw)] + line.pts.slice(3)
	return line.pts

static func seat(pf: Dictionary) -> void:
	if pf.id == "linky_entry":
		# The visible greenway sits 20 cm above its ground collider.
		var last: int = pf.h.size() - 1
		pf.h[last] = 6.075
		for i in range(last - 1, -1, -1):
			pf.h[i] = maxf(pf.h[i], pf.h[i + 1] - .05 * pf.ds)
		return
	var east: bool = pf.id == EAST_LEG
	var k: int = pf.P.size() - 1 if east else 0
	var normal := _axis(east).orthogonal()
	if normal.dot(pf.N[k]) < 0.: normal = -normal
	pf.N[k] = normal
	pf.h[k] = _level(pf.P[k])
	var step := -1 if east else 1
	var rise: float = pf.ds * .05
	# Beyond the bend the DEM has already dropped to the river. Carry
	# the grade to the existing walk, which sits on a retaining wall.
	for i in range(1, pf.P.size()):
		var prev: float = pf.h[k]
		k += step
		pf.h[k] = clampf(pf.h[k], prev - rise, prev + rise)

static func at_entrance(p: Vector2) -> bool:
	return p.distance_squared_to(LANDING) < 25. or p.distance_squared_to(ENTRY) < 12.

# Continue the trail's ground collider under each paved threshold. The
# drawn brick stays level with the asphalt. The rider follows that surface.
static func support(v: Vector3, ground) -> Vector3:
	var p := Vector2(v.x, v.z)
	if not at_entrance(p):
		return v
	var across := absf((p - LANDING).dot(ALONG.orthogonal()))
	if p.distance_squared_to(ENTRY) < 12.:
		across = absf((p - ENTRY).dot(ALONG.orthogonal()))
	if across < 2.8:
		var bed: float = ground.height(p.x, p.y)
		v.y = lerpf(minf(v.y, bed - .01), v.y, smoothstep(.1, 2.8, across))
	return v

static func rim(hw: float) -> PackedVector3Array:
	var turn := THROAT + asin(hw / RADIUS)
	var end := THROAT - asin(hw / RADIUS)
	var ring := PackedVector3Array()
	for angle: float in [0., end, turn]:
		var p := _at(angle)
		ring.append(Vector3(p.x, _level(_mouth(true, hw)), p.y))
	for i in range(1, 12):
		var p := _at(lerpf(turn, PI - turn, float(i) / 12.))
		ring.append(Vector3(p.x, _level(p), p.y))
	for angle: float in [PI - turn, PI - end, PI]:
		var p := _at(angle)
		ring.append(Vector3(p.x, _level(_mouth(false, hw)), p.y))
	return ring

static func _arc(radius: float, a: float, b: float, n: int) -> Array:
	var pts := []
	for i in n + 1:
		pts.append(RING + Vector2.from_angle(lerpf(a, b, float(i) / n)) * radius)
	return pts

static func _path(id: String, width: float, pts: Array) -> Dictionary:
	return {"id": "linky_" + id, "name": PATH_NAME, "kind": "garden", "width_m": width, "pts": pts}

static func connections() -> Array:
	var east := (EAST - RING).angle()
	var west := (WEST - RING).angle()
	var rim := _arc(12.46, east, west - TAU, 48)
	rim[0] = EAST
	rim[-1] = WEST
	# Two arcs keep both entrances level through the junction solver. Account
	# for profile smoothing on the tight turn around the reading garden.
	var north := _arc(6.05, east, west - TAU, 28)
	var south := _arc(6.05, east, west, 16)
	return [
		_path("rim", 1.74, rim),
		_path("north", 1.25, north),
		_path("south", 1.25, south),
		_path("east", 1.39, [EAST, north[0]]),
		_path("west", 1.39, [WEST, north[-1]]),
		_path("cottage", 1.26, [Vector2(-236.65,-398.14), Vector2(-232.62,-403.22), Vector2(-232.72,-404.63), Vector2(-233.69,-406.76)]),
		_path("entry", 1.68, [ARBOR, Vector2(-239.7, -395.52), Vector2(-240.92, -393.87), ENTRY]),
	]
