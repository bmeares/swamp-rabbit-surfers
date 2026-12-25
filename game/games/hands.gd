extends SkeletonModifier3D
## Puts hands and feet where a game wants them, on top of whatever animation runs: on a steering wheel, around a crate,
## over the head. Targets are in the character's own space (x left+, y up, z back+; the face looks toward -z).
const LOCO := preload("res://player/locomotion.gd")
const LIMBS := {"hand_l": ["upper_arm.L", "forearm.L", "hand.L", Vector3(.5, -.5, .6)], "hand_r": ["upper_arm.R", "forearm.R", "hand.R", Vector3(-.5, -.5, .6)],
	"foot_l": ["thigh.L", "shin.L", "foot.L", Vector3(.15, 0, -1)], "foot_r": ["thigh.R", "shin.R", "foot.R", Vector3(-.15, 0, -1)]}
var goal := {}       # limb -> [Vector3, weight]
var bend := Vector3.ZERO   # extra turn of the spine, radians
var _bones := {}

func _process_modification():
	var sk := get_skeleton()
	if sk == null: return
	if _bones.is_empty():
		for l in LIMBS: _bones[l] = [sk.find_bone(LIMBS[l][0]), sk.find_bone(LIMBS[l][1]), sk.find_bone(LIMBS[l][2])]
		_bones.spine = sk.find_bone("spine")
	if bend != Vector3.ZERO: sk.set_bone_pose_rotation(_bones.spine, sk.get_bone_pose_rotation(_bones.spine) * Quaternion.from_euler(bend))
	for l in goal:
		var w: float = goal[l][1]
		if w <= .01: continue
		var b: Array = _bones[l]
		var up := sk.get_bone_global_pose(b[0])
		var mid := sk.get_bone_global_pose(b[1])
		var end := sk.get_bone_global_pose(b[2])
		var to := end.origin.lerp(goal[l][0], w)
		var l1 := up.origin.distance_to(mid.origin)
		var l2 := mid.origin.distance_to(end.origin)
		var reach := l1 + l2 - .005
		if up.origin.distance_to(to) > reach: to = up.origin + (to - up.origin).normalized() * reach
		var j := LOCO.joint(up.origin, to, l1, l2, LIMBS[l][3])
		up.basis = Basis(Quaternion((mid.origin - up.origin).normalized(), (j - up.origin).normalized())) * up.basis
		sk.set_bone_global_pose(b[0], up)
		mid = sk.get_bone_global_pose(b[1])
		end = sk.get_bone_global_pose(b[2])
		mid.basis = Basis(Quaternion((end.origin - mid.origin).normalized(), (to - mid.origin).normalized())) * mid.basis
		sk.set_bone_global_pose(b[1], mid)
