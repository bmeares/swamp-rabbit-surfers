extends RefCounted
## The Huguenot Mill, mill office and river walk at West Broad Street.
## Local X follows the cotton mill's ridge. Y is the city's elevation.
## The compound collision and both views use this same survey frame.
const FRAME := Transform3D(Basis(Vector3.UP, -.3630284844), Vector3(-81.8, 0., -270.7))
const OFFICE := Transform3D(Basis(Vector3.UP, -.552920307), Vector3(-43.53, 0., -11.22))
const MESH := "res://world/market/huguenot"
const CHANGE := 139.
const MARGIN := 4.
# Centreline follows the east bank between the city light poles, clear of
# the Broad Street oak at the north end and the Peace stairs at the south.
const WALK := [
	Vector2(-53.84,-25.21), Vector2(-54.41,-21.35), Vector2(-56.32,-16.04),
	Vector2(-56.5,-12.47), Vector2(-55.67,-8.35), Vector2(-52.88,-3.11),
	Vector2(-50.96,1.99), Vector2(-49.67,5.83), Vector2(-47.49,9.72),
	Vector2(-44.62,13.08), Vector2(-41.8,17.067), Vector2(-38.32,21.46),
	Vector2(-34.78,25.6), Vector2(-31.067,30.57), Vector2(-28.2,34.21),
	Vector2(-25.68,37.72), Vector2(-22.13,39.63), Vector2(-18.02,42.71),
	Vector2(-13.449,48.93), Vector2(-9.76,53.845), Vector2(-6.24,57.28),
	Vector2(-2.74,61.35), Vector2(.02,64.24), Vector2(3.74,66.65)
]

static func install(district: Node3D) -> void:
	var mill := Node3D.new()
	mill.name = "HuguenotMill"
	mill.transform = FRAME
	var near_mesh: Mesh = load(MESH + ".res")
	var far_mesh: Mesh = load(MESH + "_far.res")
	# Range is measured to the centre of the culling box. Use the same
	# centre so the two views switch together from both sides of Broad.
	var bounds := near_mesh.get_aabb().merge(far_mesh.get_aabb())
	for part in ["", "_far", "_walk"]:
		var view := MeshInstance3D.new()
		view.name = "Mill" + part
		match part:
			"_far":
				view.mesh = far_mesh
				view.custom_aabb = bounds
				view.visibility_range_begin = CHANGE
				view.visibility_range_begin_margin = MARGIN
				view.visibility_range_end = 525.
			"_walk":
				view.mesh = load(MESH + "_walk.res")
				view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				view.visibility_range_end = 224.
			_:
				view.mesh = near_mesh
				view.custom_aabb = bounds
				view.visibility_range_end = CHANGE
		view.visibility_range_end_margin = MARGIN
		mill.add_child(view)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = load(MESH + "_solid.res")
	body.add_child(shape)
	mill.add_child(body)
	district.add_child(mill)
	district.collision_count += 1
