extends RefCounted
## City Trails gives us the eight approaches. Fill their missing circular
## garden and the short connection to the greenway from the county aerial.
## The whole group goes through the Falls grading and collision pass.
const RING := Vector2(-265.43, -424.19)
const EAST := Vector2(-253.5, -420.0)  # gis_13_0
const WEST := Vector2(-274.3, -416.1)  # gis_12_0 / gis_274_0
const ARBOR := Vector2(-238.1, -399.3) # gis_14_0 / gis_273_0
const PATH_NAME := "Linky Stone Park Trail"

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
		_path("entry", 1.68, [ARBOR, Vector2(-239.7, -395.52), Vector2(-240.92, -393.87), Vector2(-242.06, -391.98)]),
	]
