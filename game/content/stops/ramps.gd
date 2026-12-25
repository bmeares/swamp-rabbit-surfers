extends "res://content/stops/stand.gd"
# Four little ramps in a ring on the lawn, each one leading to the next, and five balloons: one to ride through, four in the
# air behind the ramps. In the air she can turn the bike round. No clock and no points; the balloons grow back on another day.
const RING := 12.0
const LONG := 3.2
const HALF := 1.4
const POP_M := 2.5
const BIG := 1.45           # the balloons, and from the end of the string to the middle:
const UP := 1.75 * BIG
const BEHIND := 3.6          # m past the edge of a ramp hangs its balloon
const HIGH := 1.05           # m: the bottom of its string
const KINDS := ["balloon", "balloon_sky", "balloon_sun", "balloon_leaf", "balloon_red"]
const ROLLS := ["bike", "ebike", "cargo_bike", "bmx", "scooter", "skates", "longboard"]
var _ramps: Array = []
var _balloons: Array = []
var _cooldown := 0.0
var _t := 0.0
var _air := 0.0
var _mine := false           # air_tricks is on because of this lawn

func count() -> int: return 5

func build():
	for i in 4:
		var a := i * TAU / 4.0
		var out := Vector3(cos(a), 0, sin(a))
		var along := Vector3(-sin(a), 0, cos(a))
		var lip := _ramp(out * RING - along * LONG * .5, along)
		_balloon(i, out * RING + along * (LONG * .5 + BEHIND), HIGH, lip)
	_balloon(4, Vector3(0, 0, 2.5), .05)

func _ramp(at: Vector3, along: Vector3) -> float:
	var node := Node3D.new()
	add_child(node)
	node.position = at
	node.basis = Basis.looking_at(along, Vector3.UP)
	var foot: Vector3 = node.global_position
	var head: Vector3 = node.to_global(Vector3(0, 0, -LONG))
	var y0 := ground(foot)
	var y1 := ground(head)
	node.global_position.y = y0
	var up := 1.0 + maxf(-.25, y1 - y0)      # it stands on the lawn as the lawn is
	var m := piece("ramp", Vector3.ZERO, node)
	m.scale.y = up
	var hull := ConvexPolygonShape3D.new()
	hull.points = PackedVector3Array([Vector3(-HALF, .02, 0), Vector3(HALF, .02, 0), Vector3(HALF, up, -LONG), Vector3(-HALF, up, -LONG),
		Vector3(-HALF, -.5, 0), Vector3(HALF, -.5, 0), Vector3(HALF, -.5, -LONG), Vector3(-HALF, -.5, -LONG)])
	solid(hull, Transform3D.IDENTITY, node)
	_ramps.append(node)
	return y0 + up

func _balloon(i: int, at: Vector3, high: float, lip := -INF):
	var node := piece(KINDS[i], at)
	var g := ground(node.global_position)
	node.global_position.y = maxf(g + .35, lip - .15) if lip > -1e9 else g + high
	node.set_meta("base", node.global_position)
	node.scale = Vector3.ONE * BIG
	node.visible = i not in got
	_balloons.append(node)

func says() -> String: return "%s · %d of %d" % [row.goal, got.size(), count()]

func aim() -> Vector3:
	var best := global_position
	var gap := INF
	var here := rider().global_position
	for i in _balloons.size():
		if i in got: continue
		var d := here.distance_to(_balloons[i].global_position)
		if d < gap: gap = d; best = _balloons[i].global_position
	return Vector3(best.x, ground(best), best.z)

func tick(dt: float):
	_t += dt
	_cooldown = maxf(0.0, _cooldown - dt)
	for i in _balloons.size():
		var b: Node3D = _balloons[i]
		b.global_position = (b.get_meta("base") as Vector3) + Vector3(sin(_t * .7 + i) * .10, sin(_t * 1.3 + i * 1.9) * .09, 0)
		b.basis = Basis.from_euler(Vector3(sin(_t * .9 + i) * .05, _t * .2 + i, cos(_t * .8 + i) * .05)).scaled(Vector3.ONE * BIG)
	var p := rider()
	var on_wheels: bool = p.mode in ROLLS and away(p) < RING + 9.0
	if on_wheels != _mine:
		_mine = on_wheels
		p.air_tricks = on_wheels
		p.air_spin = 0.0
	if on_wheels: _fly(p, dt)
	var middle := p.global_position + Vector3.UP * 1.0
	for i in _balloons.size():
		if i not in got and middle.distance_to(_balloons[i].global_position + Vector3.UP * UP) < POP_M: _pop(i)
	if not working and got.size() >= count() and away(p) > RING + 12.0:      # and again
		got = []
		for b in _balloons: b.show()

func _fly(p: Node3D, dt: float):
	if p.is_on_floor():
		if _air > .35 and absf(p.air_spin) > PI * .75:
			FX.stars(self, p.global_position + Vector3.UP * .9)
			SOUNDS.play(self, "match", p.global_position)
		if _air > 0.0: p.air_spin = wrapf(p.air_spin, -PI, PI)
		_air = 0.0
		p.air_spin = lerp_angle(p.air_spin, 0.0, clampf(dt * 14.0, 0.0, 1.0))
		if absf(p.air_spin) < .02: p.air_spin = 0.0
		if _cooldown > 0.0 or float(p.speed) < 2.5: return
		for r in _ramps:
			var at: Vector3 = r.to_local(p.global_position)
			if at.z > -LONG * .78 or at.z < -LONG - .55 or absf(at.x) > HALF + .25 or (-p.global_basis.z).dot(-r.global_basis.z) < .55: continue
			p.velocity.y = clampf(5.4 + float(p.speed) * .18, 6.4, 8.2)
			_cooldown = .7
			SOUNDS.play(self, "flutter", p.global_position, -2.0, 1.3)
			break
	else: _air += dt

func _pop(i: int):
	var at: Vector3 = _balloons[i].global_position + Vector3.UP * UP
	_balloons[i].hide()
	FX.burst(self, at, FX.DOT, ["f28aa0", "ffd15c", "fff4d6", "6cb6d9"], 16, 2.6, .10, -3.0, .8)
	FX.stars(self, at)
	SOUNDS.play(self, "click", at, 3.0, 1.5)
	stops.wm._play_tone([523.25, 587.33, 659.25, 783.99, 1046.5][mini(got.size(), 4)])
	did(i)

func leave():
	if _mine and is_instance_valid(rider()):
		rider().air_tricks = false
		rider().air_spin = 0.0
	_mine = false
