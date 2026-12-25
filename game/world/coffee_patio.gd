extends RefCounted
## The six picnic tables in build_cafe_exterior.py. Work from the landmark
## transform so the seats exist even when the exterior is streamed out.
const NAME := "Swamp Rabbit Café"
const ID := "swamp_rabbit_cafe"
const WINDOW := Vector3(-3.3,.12,-3.5)
const RAIL := .72
const HIP := .59
# Authoring X is mirrored by the Z-up to Y-up export. These centers
# match the vertices at .49 m in the final visual, in GLB coordinates.
const TABLES := [Vector2(-.5,-4.4), Vector2(-6.9,-4.4), Vector2(6.6,-7.2),
	Vector2(-.5,-7.2), Vector2(6.6,-4.4), Vector2(-6.9,-7.2)]

var guests: Array[Array] = []
var riders: Array[Array] = []
var center := Vector3.INF
var frame: Transform3D

func _init(at: Transform3D):
	frame = at
	center = at * Vector3(0., .4, -5.8)
	var yaw := at.basis.get_euler().y
	# Keep the trail side for riders, even when residents change shifts.
	# Seat one resident at each table before pairing neighbors.
	for x: float in [.46, -.46]:
		for point: Vector2 in TABLES:
			# The center post is directly behind the east end of this bench.
			if point == Vector2(-.5,-7.2) and x > 0.: continue
			guests.append([at * Vector3(point.x+x, HIP, point.y+RAIL), yaw, NAME])
			riders.append([at * Vector3(point.x+x, HIP, point.y-RAIL), yaw+PI, NAME])

func seat_guest(taken: Dictionary) -> Array:
	for seat in guests:
		if not taken.has(seat[0]):
			taken[seat[0]] = true
			return seat
	return []

func near(pos: Vector3, d2: float) -> Array:
	if pos.distance_squared_to(center) > 11.*11.: return []
	var best: Array = []
	for seat in riders:
		var d := pos.distance_squared_to(seat[0])
		if d < d2:
			d2 = d
			best = seat
	return best

func place_setting(hip: Vector3) -> Transform3D:
	var local := frame.affine_inverse() * hip
	for point: Vector2 in TABLES:
		if absf(point.x-local.x) < 1. and absf(point.y-RAIL-local.z) < .12:
			var side := signf(local.x-point.x)
			return frame * Transform3D(Basis(Vector3.UP, PI if side < 0. else 0.),
				Vector3(point.x+.275*side,.824,point.y-.084))
	return Transform3D.IDENTITY

func view(hip: Vector3) -> Transform3D:
	# Shoot from the nearer end, leaving the other bench in the frame
	# and keeping the lens inside the line of canopy posts.
	var seat := frame.affine_inverse() * hip
	var side := 1.
	for point: Vector2 in TABLES:
		if absf(point.x-seat.x) < 1. and absf(point.y-RAIL-seat.z) < .12:
			side = signf(seat.x-point.x)
			break
	var look := hip + frame.basis * Vector3(-.135*side,1.058,.673)
	var at := look + frame.basis * Vector3(2.126*side,.424,.422)
	return Transform3D(Basis.looking_at(look-at,Vector3.UP),at)

static func furnish(parent: Node3D):
	var body := StaticBody3D.new()
	body.name = "Patio"
	parent.add_child(body)
	# Use the actual post footprints, leaving the two long through-aisles
	# clear. The old building collider stopped at the café wall.
	for x: float in [-9.2,-4.6,0.,4.6,9.2]:
		block(body,Vector3(x,1.752,-8.6),Vector3(.206,3.264,.206))
	for point: Vector2 in TABLES:
		block(body,Vector3(point.x,.463,point.y),Vector3(2.23,.706,.696))
	# The break aligns with both the bakery window and its exit through the yard.
	for x:float in [-8.15,-6.75,-1.35,.05,1.45,2.85,4.25]:
		block(body,Vector3(x,.571,-10.7),Vector3(.766,.903,.066))
	# Keep the orbit below the timber rafters. The approach stays open.
	block(body,Vector3(0.,3.515,-5.45),Vector3(9.39,.502,6.67))
	# The same under the two sails and their crossbars: a timber filled the picture when she got up from an outer table.
	for x: float in [-7.32,7.32]: block(body,Vector3(x,3.51,-5.41),Vector3(5.26,.56,6.63))
	block(body,Vector3(-3.3,.59,-2.61),Vector3(4.14,.94,1.115))
	block(body,Vector3(-3.3,2.604,-3.15),Vector3(2.114,.47,.065))

static func block(body: StaticBody3D, pos: Vector3, size: Vector3):
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = pos
	body.add_child(collider)
