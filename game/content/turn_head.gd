extends SkeletonModifier3D
## Somebody who sits, at a table or in the saddle, turns the head to whoever they talk with. The neck does a third of it.
const MOST := 1.2            # rad: nobody looks over their own back
var body: Node3D             # faces -Z
var at := Vector3.INF        # what they look at, in the world; INF: straight ahead again
var _yaw := 0.0
var _neck := -1
var _head := -1

static func look(who: Node3D, there: Vector3):
	if not is_instance_valid(who): return
	for sk: Skeleton3D in who.find_children("*", "Skeleton3D", true, false):
		var turn := sk.get_node_or_null("TurnHead") as SkeletonModifier3D
		if turn == null:
			if not there.is_finite() or sk.find_bone("head") < 0: continue
			turn = new()
			turn.name = "TurnHead"
			turn.body = who
			sk.add_child(turn)
		turn.at = there
		if there.is_finite(): turn.active = true

func _process_modification_with_delta(dt: float):
	var sk := get_skeleton()
	if sk == null or not is_instance_valid(body): return
	if _head < 0:
		_head = sk.find_bone("head")
		_neck = sk.find_bone("neck")
	var want := 0.0
	if at.is_finite():
		var to := body.global_basis.inverse() * (at - sk.global_transform * sk.get_bone_global_pose(_head).origin)
		want = clampf(atan2(-to.x, -to.z), -MOST, MOST)
	_yaw = lerpf(_yaw, want, 1.0 - exp(-dt * 5.0))
	if not at.is_finite() and absf(_yaw) < 0.004:
		_yaw = 0.0
		active = false
		return
	var up := (sk.global_basis.inverse() * body.global_basis.y).normalized()
	if _neck >= 0: _turn(sk, _neck, up, _yaw * 0.35)
	_turn(sk, _head, up, _yaw * (0.65 if _neck >= 0 else 1.0))

func _turn(sk: Skeleton3D, bone: int, up: Vector3, angle: float):
	var pose := sk.get_bone_global_pose(bone)
	sk.set_bone_global_pose(bone, Transform3D(Basis(up, angle) * pose.basis, pose.origin))
