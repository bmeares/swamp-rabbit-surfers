extends Node3D
# The cat on the cat bed. It sleeps and breathes; under a hand it lifts its head, flicks its tail and purrs (home/at_home.gd).
const COAT := Color("e39a4b")
const STRIPE := Color("bf7430")
const CREAM := Color("f6e7cd")
static var _parts := {}
var petted := false
var _body: MeshInstance3D
var _head: Node3D
var _tail: Node3D
var _t := randf() * 9.0
var _up := 0.0

func _ready():
	name = "Cat"
	scale = Vector3.ONE * 1.16
	if _parts.is_empty(): _draw_parts()
	_body = _part("body", self, Vector3(.02, .10, -.01))
	_tail = _part("tail", self, Vector3(.13, .105, -.05))
	_head = Node3D.new()
	_head.position = Vector3(-.105, .165, .065)
	add_child(_head)
	_part("head", _head, Vector3.ZERO)

func _part(part: String, parent: Node3D, at: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _parts[part]
	mi.position = at
	parent.add_child(mi)
	return mi

func _process(dt: float):
	_t += dt
	_up = move_toward(_up, 1.0 if petted else 0.0, dt * 1.6)
	var u := smoothstep(0.0, 1.0, _up)
	var breath := sin(_t * (2.1 + .9 * u))
	_body.scale = Vector3(1.0 + .008 * breath, 1.0 + .028 * breath, 1.0 + .008 * breath)
	_head.position.y = .165 + .055 * u + .003 * breath
	_head.rotation = Vector3(-.22 * u + .03 * sin(_t * 1.3) * u, .10 * sin(_t * .9) * u, .16 - .30 * u + .07 * sin(_t * 2.3) * u)
	_tail.rotation.y = .16 * sin(_t * 2.6) * u + .03 * sin(_t * .4)

static func _draw_parts():
	var kit = load("res://home/decor_kit.gd")
	var k = kit.new()
	k.orb(Vector3(0, .055, 0), .155, COAT, Vector3(1.12, .66, 1.0), 0, Basis(), 18, 11)
	k.orb(Vector3(.075, .05, .055), .095, COAT.lightened(.04), Vector3(1.1, .8, 1.0), 0, Basis(), 14, 9)   # the haunch
	for i in 3:   # stripes over the back
		var turn := Basis(Vector3.UP, -.35 + i * .34)
		k.orb(Vector3(-.045 + i * .062, .062, -.012), .15, STRIPE, Vector3(.13, .665, .93), 0, turn, 10, 11)
	k.orb(Vector3(-.075, .0, .125), .042, CREAM, Vector3(1.5, .7, 1.0), 0, Basis(), 10, 6)   # a paw under the chin
	_parts.body = _mesh(k)
	k = kit.new()
	for i in 9:   # the tail curls round to the front
		var a := -.55 + i * .30
		var at := Vector3(cos(a) * .185 - .15, -.02 + .012 * sin(i * .5), sin(a) * .175 + .06)
		k.orb(at, .038 - .0012 * i, CREAM if i > 6 else (STRIPE if i % 3 == 1 else COAT), Vector3.ONE * 1.05, 0, Basis(), 9, 6)
	_parts.tail = _mesh(k)
	k = kit.new()
	k.orb(Vector3.ZERO, .088, COAT, Vector3(1.12, .94, .96), 0, Basis(), 16, 10)
	var face := Basis(Vector3.UP, -.35)   # looks to the open side of its bed
	for side: float in [-1.0, 1.0]:
		k.orb(face * Vector3(side * .024, -.026, .076), .027, CREAM, Vector3(1.1, .85, .8), 0, Basis(), 10, 6)
		for i in 5:   # a closed, content eye: a small curve
			var a := -.95 + i * .475
			k.orb(face * Vector3(side * .043 + sin(a) * .017, .016 - cos(a) * .009, .0795 - absf(side * .043 + sin(a) * .017) * .22), .0052, Color("3a2418"), Vector3.ONE, 0, Basis(), 6, 4)
		var tilt: Basis = face * Basis(Vector3(0, 0, 1), -side * .30)
		_ear(k, face * Vector3(side * .056, .055, .0), tilt, .040, .066, COAT)
		_ear(k, face * Vector3(side * .056, .058, .012), tilt, .024, .044, Color("e7a7a0"))
	k.orb(face * Vector3(0, -.008, .094), .0095, Color("c96f6a"), Vector3(1.3, .8, .8), 0, Basis(), 8, 5)
	for i in 3: k.orb(face * Vector3((i - 1) * .026, .076, .012), .034, STRIPE, Vector3(.2, .42, 1.0), 0, face, 8, 6)
	_parts.head = _mesh(k)

static func _ear(k, at: Vector3, basis: Basis, r: float, h: float, col: Color):
	k.cyl(at + basis * Vector3(0, h * .5, 0), r, h, col, 10, 0, basis * Basis.from_scale(Vector3(1, 1, .55)), .004)

static func _mesh(k) -> Mesh:
	var n: Node3D = k.finish()
	var m: Mesh = n.get_node("Mesh").mesh
	n.free()
	return m
