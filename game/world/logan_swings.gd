extends Node3D
## The playground stays still until somebody sits down. One live pivot
## per swing, no physics bodies or scripts ticking while it's empty.
const PLAN = preload("res://world/logan_park.gd")
const GROUND = preload("res://world/market/logan_park.res")
const PLAY = preload("res://world/market/logan_play.res")
const SEAT = preload("res://world/market/logan_swing.res")
const HIP := .58
const YAW := PI*.5
var chairs: Array[MeshInstance3D] = []

func _piece(model: Mesh, at: Vector3, end: float) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = model
	part.position = at
	part.visibility_range_end = end
	part.visibility_range_end_margin = 6.
	add_child(part)
	return part

func install(seats: Array):
	name = "EllaMaeLogan"
	transform = PLAN.frame()
	_piece(GROUND,Vector3.ZERO,198.)
	_piece(PLAY,Vector3.ZERO,158.)
	for i in 3:
		var axis := PLAN.pivot(i)
		chairs.append(_piece(SEAT,axis,128.))
		seats.append([transform*(axis-Vector3.UP*PLAN.DROP),PLAN.YAW+YAW,PLAN.NAME,i])
	for z: float in PLAN.TABLES:
		for side: float in [-1.,1.]:
			var at := PLAN.SHED + Vector3(.0,.557,z+.682*side)
			seats.append([transform*at,PLAN.YAW+(0. if side>0 else PI),PLAN.NAME])

func stop():
	for chair in chairs: chair.rotation.z = 0.

func swing(rider: Node3D, index: int, t: float):
	if index<0 or index>=chairs.size(): return
	var pitch := .348*sin(sqrt(9.81/PLAN.DROP)*t)*smoothstep(0.,2.1,t)
	var chair := chairs[index]
	chair.rotation.z = pitch
	rider.global_transform = chair.global_transform*Transform3D(Basis(Vector3.UP,YAW),Vector3.DOWN*(PLAN.DROP+HIP))

func view(index: int) -> Transform3D:
	# Keep the eye stationary. The far chains must stay behind the sitter.
	var base := PLAN.pivot(clampi(index,0,2))
	var side := 1. if index==2 else -1.
	var at := base+Vector3(-3.13,-1.388,1.49*side)
	var target := base+Vector3(0.,-1.863,0.)
	return global_transform*Transform3D(Basis.looking_at(target-at,Vector3.UP),at)
