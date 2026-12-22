extends "res://content/handwork/body.gd"
# The same hands as at every other work (content/handwork/body.gd), for somebody with a rod: her shoulders turn into the
# cast, she leans back against a big one, and she looks where the float is.
var turn := 0.0              # rad: shoulders, + to her left
var back := 0.0              # rad: leans back
var nod := 0.0               # rad: looks down
var tip_head := 0.0          # rad: head to one side, for a laugh
var quick := 9.0             # how fast she gets there, 1/s
var _turn := 0.0
var _back := 0.0
var _nod := 0.0
var _tip := 0.0

func solve(sk: Skeleton3D, dt: float):
	var ease_ := 1.0 - exp(-quick * dt)
	_turn = lerpf(_turn, turn, ease_)
	_back = lerpf(_back, back, ease_)
	_nod = lerpf(_nod, nod, ease_)
	_tip = lerpf(_tip, tip_head, ease_)
	if absf(_turn) + absf(_back) + absf(_nod) + absf(_tip) > .004:
		sk.set_bone_pose_rotation(_i.spine, sk.get_bone_pose_rotation(_i.spine) * Quaternion(Vector3.UP, _turn) * Quaternion(Vector3.RIGHT, _back))
		sk.set_bone_pose_rotation(_i.head, sk.get_bone_pose_rotation(_i.head) * Quaternion(Vector3.UP, -_turn * .7) * Quaternion(Vector3.RIGHT, -_nod - _back * .5) * Quaternion(Vector3.BACK, _tip))
	super.solve(sk, dt)

func still() -> bool:
	return idle() and absf(_turn) + absf(_back) + absf(_nod) < .02
