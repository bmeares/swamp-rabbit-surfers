extends SkeletonModifier3D
# A pleased dog, on top of its clip: the tail goes and the head comes up. For every dog model in the game: the bones are found
# by name, and which way the model faces is read from its rest pose. Not on top of its own dance ("happy"), which has all that.
const WAG := 0.42            # rad
var _tails: Array[int] = []
var _head := -1
var _clips: AnimationPlayer
var _faces := -1.0           # -1: the model looks down its own -Z
var _joy := 0.0              # s left
var _weight := 0.0
var _toss := 0.0             # s left of the jerk of a bark
var _t := 0.0

static func of(dog: Node3D) -> SkeletonModifier3D:
	var rig: Skeleton3D = null
	for sk: Skeleton3D in dog.find_children("*", "Skeleton3D", true, false):
		if sk.has_node("Joy"): return sk.get_node("Joy")
		if rig == null: rig = sk
	if rig == null: return null
	var joy: SkeletonModifier3D = new()
	joy.name = "Joy"
	joy.active = false
	rig.add_child(joy)
	joy._learn(rig)
	return joy

func _learn(rig: Skeleton3D):
	for i in rig.get_bone_count():
		var bone := rig.get_bone_name(i).to_lower()
		if bone.begins_with("tail") and _tails.size() < 3: _tails.append(i)
		elif bone == "head": _head = i
	if _head >= 0 and not _tails.is_empty():
		_faces = signf(rig.get_bone_global_rest(_head).origin.z - rig.get_bone_global_rest(_tails[0]).origin.z)
	var above := rig.get_parent()
	for up in 3:
		if above == null or _clips: break
		for n in above.get_children(): if n is AnimationPlayer: _clips = n
		above = above.get_parent()

func please(secs: float):
	_joy = maxf(_joy, secs)
	active = true

func bark():
	_toss = .3
	please(1.6)

func _process_modification_with_delta(dt: float):
	_t += dt
	_joy -= dt
	_toss = maxf(0.0, _toss - dt)
	var dances: bool = is_instance_valid(_clips) and _clips.current_animation == "happy"
	_weight = move_toward(_weight, 1.0 if _joy > 0.0 and not dances else 0.0, dt * 3.5)
	if _weight <= 0.0 and _joy <= 0.0:
		active = false
		return
	var rig := get_skeleton()
	for n in _tails.size():
		_roll(rig, _tails[n], Basis(Vector3.UP, sin(_t * 17.0 - n * .6) * WAG * _weight))
	if _head >= 0: _roll(rig, _head, Basis(Vector3.RIGHT, -_faces * (.20 * _weight + .35 * sin(PI * _toss / .3))))

func _roll(rig: Skeleton3D, bone: int, by: Basis):
	var pose := rig.get_bone_global_pose(bone)
	pose.basis = by * pose.basis
	rig.set_bone_global_pose(bone, pose)
