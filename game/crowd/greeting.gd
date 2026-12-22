extends "res://content/handwork/body.gd"
# Somebody notices her: the head turns, a hand goes up, or it is just a nod, on top of whatever the legs are doing. All of it is
# given in the body's own frame, because most of them walk or ride on meanwhile.
const NOD_S := 0.6
var hand := ""               # "L" / "R": this hand is up and waves
var turn := 0.0              # rad the head turns, + is to their left
var nod := 0.0               # s left of a nod
var _turned := 0.0
var _t := 0.0

func _init():
	pace = 3.6

func solve(sk: Skeleton3D, dt: float):
	_t += dt
	if hand == "": rest()
	for side in _weight:
		if side != hand and _weight[side] <= 0.0: continue
		var s := 1.0 if side == "L" else -1.0
		var tall: float = _rest.hips.origin.y / .98
		var sway := sin(_t * 9.5)
		var shoulder := sk.get_bone_global_pose(_i["upper_arm." + side]).origin
		var at := sk.global_transform * (shoulder + Vector3(s * (.17 + .05 * sway), .35, -.15) * tall)
		var fingers := sk.global_basis * Vector3(s * (.12 + .32 * sway), 1.0, -.12)
		if side == hand: reach(side, at, fingers)
		else: _last[side] = [at, fingers]      # on its way down it still moves along with the body
	super(sk, dt)
	_turned = lerpf(_turned, turn, 1.0 - exp(-6.0 * dt))
	nod = maxf(0.0, nod - dt)
	var down := .36 * sin(PI * nod / NOD_S)
	if absf(_turned) < .01 and down < .005: return
	_bend(sk, "neck", _turned * .35, down * .3)
	_bend(sk, "head", _turned * .65, down * .7)

func _bend(sk: Skeleton3D, bone: String, about: float, down: float):
	if not _i.has(bone): return
	var pose := sk.get_bone_global_pose(_i[bone])
	pose.basis = Basis(Vector3.UP, about) * Basis(Vector3.RIGHT, -down) * pose.basis
	sk.set_bone_global_pose(_i[bone], pose)

func idle() -> bool:
	return hand == "" and nod <= 0.0 and absf(_turned) < .03 and super()
