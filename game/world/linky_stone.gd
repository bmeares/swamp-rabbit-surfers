extends RefCounted
## Park entrance off the bend in the greenway, between the SRT and the Reedy.
## Geographic coordinates in the same TM frame as the road and trail survey.
const BASE := Vector3(-249.,5.,-409.)
# At the center of the walk the surveyed bank is 95 cm lower than the
# riding surface. Carry the masonry down to the bank on both sides.
const ARCH_LIFT := .935
const COTTAGE := Vector2(-234.89,-408.46)
const COTTAGE_YAW := .618
const ARCH_YAW := .849
const ARCH := Vector2(-243.18,-403.66)
const GATE := Vector2(-236.32,-390.71)
const YAW := -.544
const RING := preload("res://world/linky_walks.gd").RING
const SHRUBS := [
	[Vector2(-256.24,-416.83),5.93],
	[RING,8.11],
	[Vector2(-284.24,-430.57),6.15],
	[Vector2(-245.61,-431.64),8.79],
	[Vector2(-228.89,-400.18),7.51],
	[Vector2(-222.16,-393.07),5.24],
]
const RAILS := [
	[Vector2(-244.72,-396.27),Vector2(-242.39,-394.84)],
	[Vector2(-239.44,-392.98),Vector2(-232.37,-388.70)],
	[Vector2(-230.82,-387.82),Vector2(-224.45,-384.10)],
	[Vector2(-248.72,-398.88),Vector2(-255.24,-402.46)],
]
const READING := Vector2(-267.04,-416.33)

static func at(q: Vector2, y: float) -> Vector3:
	return Vector3(q.x,y,q.y)-BASE

static func axes(yaw := YAW) -> Basis:
	return Basis(Vector3.UP,yaw)
