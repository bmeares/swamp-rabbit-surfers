extends Node3D
## Clover, the rabbit who runs the party. Made up; dry; owns the watch.
const KIT := preload("res://games/kit.gd")
var _p := {}
var _t := randf() * 9.0
var _twitch := 2.0
var _beat := 0.0          # an arm goes up: "over there", "go on"
static func make(parent: Node, at: Vector3, yaw := PI, size := 1.0) -> Node3D:
	var c: Node3D = load("res://games/clover.gd").new()
	parent.add_child(c)
	c.position = at; c.rotation.y = yaw; c.scale = Vector3.ONE * size
	var m := KIT.own(c, "rabbit")
	if m: for n in ["body", "head", "ear_l", "ear_r", "arm_l", "arm_r"]: c._p[n] = m.find_child(n, true, false)
	return c
func wave(): _beat = 1.6
func _process(dt: float):
	_t += dt
	_beat = maxf(0, _beat - dt)
	_twitch -= dt
	if _twitch < -.3: _twitch = randf_range(1.5, 5.0)
	if _p.is_empty() or _p.head == null: return
	if _p.body: _p.body.scale = Vector3(1, 1 + sin(_t * 2.0) * .012, 1)
	_p.head.rotation = Vector3(sin(_t * .7) * .05, sin(_t * .43) * .3, sin(_t * .9) * .04)
	var tw := sin(minf(0, _twitch) * 40.0) * .16
	if _p.ear_l: _p.ear_l.rotation.z = sin(_t * 1.1) * .04 + tw
	if _p.ear_r: _p.ear_r.rotation.z = -sin(_t * 1.1) * .04
	var up := smoothstep(0, .25, minf(_beat, 1.6 - _beat + .001)) if _beat > 0 else 0.0
	if _p.arm_r: _p.arm_r.rotation = Vector3(-2.3 * up, 0, -.25 * up + sin(_t * 9) * .12 * up)
	if _p.arm_l: _p.arm_l.rotation.x = sin(_t * 2.0) * .04
