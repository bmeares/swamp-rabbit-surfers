extends RefCounted
# Puts a person's hands where the work is: on a handlebar, on a pump, on a dog's head, round a flower pot. It works on
# top of whatever the legs are doing. Everything is given in the world, eased in and out, so nothing snaps.
# drop: how far they go down on their knees (m), lean: how far forward (rad).
const FIT = preload("res://player/ride_contact.gd")

class Limbs extends SkeletonModifier3D:
	var work: RefCounted
	func _process_modification_with_delta(dt: float): if work: work.solve(get_skeleton(), dt)

var drop := 0.0
var lean := 0.0
var pace := 5.0              # how quickly hands and knees get there
var _hands := {}             # "L" / "R" -> [world position, world direction of the fingers]
var _weight := {"L": 0.0, "R": 0.0}
var _last := {}
var _drop := 0.0
var _lean := 0.0
var _limbs: Limbs
var _i := {}
var _rest := {}

func attach(sk: Skeleton3D):
	release()
	if sk == null: return
	for i in sk.get_bone_count():
		_i[sk.get_bone_name(i)] = i
		_rest[sk.get_bone_name(i)] = sk.get_bone_global_rest(i)
	_limbs = Limbs.new()
	_limbs.name = "HandsAtWork"
	_limbs.work = self
	sk.add_child(_limbs)

func attached() -> bool:
	return is_instance_valid(_limbs)

func rig() -> Skeleton3D:
	return _limbs.get_skeleton() if attached() else null

# hand: "L" is the hand at +X, "R" the one at -X.
func reach(hand: String, at: Vector3, fingers := Vector3.DOWN):
	_hands[hand] = [at, fingers]
	_last[hand] = _hands[hand]

func rest(hand := ""):
	if hand == "": _hands.clear()
	else: _hands.erase(hand)

func idle() -> bool:
	return _hands.is_empty() and _drop < .01 and _lean < .01 and _weight.L < .01 and _weight.R < .01

# A cut can put a prop straight into someone's hands. Start the new shot
# already holding it, then ease subsequent reaches normally.
func pose_at_cut():
	for side in _weight: _weight[side] = 1. if _hands.has(side) else 0.

func release():
	if is_instance_valid(_limbs):
		_limbs.work = null
		_limbs.queue_free()
	_limbs = null

func solve(sk: Skeleton3D, dt: float):
	var ease_ := 1.0 - exp(-pace * 1.8 * dt)
	_drop = lerpf(_drop, drop, ease_)
	_lean = lerpf(_lean, lean, ease_)
	for side in _weight: _weight[side] = move_toward(_weight[side], 1.0 if _hands.has(side) else 0.0, dt * pace)
	var tall: float = _rest.hips.origin.y / .98
	if _drop > .004 or _lean > .004:
		var feet := {}
		for side in ["L", "R"]: feet[side] = sk.get_bone_global_pose(_i["foot." + side]).origin
		sk.set_bone_pose_position(_i.hips, sk.get_bone_pose_position(_i.hips) + Vector3(0, -_drop * tall, _drop * .30 * tall))
		sk.set_bone_pose_rotation(_i.spine, sk.get_bone_pose_rotation(_i.spine) * Quaternion(Vector3.RIGHT, -_lean))
		sk.set_bone_pose_rotation(_i.head, sk.get_bone_pose_rotation(_i.head) * Quaternion(Vector3.RIGHT, _lean * .35))
		for side in ["L", "R"]:
			FIT.chain(sk, _i, _rest, ["thigh." + side, "shin." + side, "foot." + side], feet[side], Vector3(.25 if side == "L" else -.25, 0, -1), Vector3.ZERO)
	var local := sk.global_transform.affine_inverse()
	for side in ["L", "R"]:
		var w: float = smoothstep(0.0, 1.0, _weight[side])
		if w < .01 or not _last.has(side): continue
		var fingers: Vector3 = (local.basis * (_last[side][1] as Vector3)).normalized()
		var wrist: Vector3 = local * (_last[side][0] as Vector3) - fingers * FIT.PALM_LENGTH
		var now := sk.get_bone_global_pose(_i["hand." + side])
		var s := 1.0 if side == "L" else -1.0
		FIT.chain(sk, _i, _rest, ["upper_arm." + side, "forearm." + side, "hand." + side], now.origin.lerp(wrist, w),
			Vector3(s * .5, -.35, 1.0), now.basis.y.normalized().slerp(fingers, w) if now.basis.y.normalized().dot(fingers) > -.98 else fingers)
