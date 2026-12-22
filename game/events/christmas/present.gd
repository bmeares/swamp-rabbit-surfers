extends Node3D
# One wrapped present. It stands closed on the porch. Opened by hand it goes through pull() from 0 to 1, untie(), lift_lid()
# and shine(); what is inside then rises out of the light.
const ART := "res://events/christmas/art/"
const TOP := {"cube": .36, "flat": .17, "tall": .50, "round": .29}
const WIDE := {"cube": .42, "flat": .52, "tall": .30, "round": .44}
# One wrapping for every day, December 24 to January 1.
const PAPERS := [
	{"box": "cube", "ground": "a9212c", "mark": "fff0cf", "second": "2f6b3f", "pattern": 1, "size": .092, "ribbon": "fff0cf"},
	{"box": "cube", "ground": "2f6a45", "mark": "fbeed2", "second": "c5352f", "pattern": 6, "size": .105, "ribbon": "c8322e"},
	{"box": "flat", "ground": "c79a62", "mark": "fff3dc", "second": "2f6b3f", "pattern": 8, "size": .078, "ribbon": "b3262b"},
	{"box": "tall", "ground": "22355c", "mark": "f4c95a", "second": "f4c95a", "pattern": 1, "size": .080, "ribbon": "f0c04a"},
	{"box": "round", "ground": "fff4e0", "mark": "c5352f", "second": "2f7a4a", "pattern": 3, "size": .080, "ribbon": "2f7a4a"},
	{"box": "cube", "ground": "b4282c", "mark": "ffe9b8", "second": "1f4d36", "pattern": 4, "size": .100, "ribbon": "f0c04a"},
	{"box": "flat", "ground": "2f7f86", "mark": "f7fbf6", "second": "f7fbf6", "pattern": 7, "size": .088, "ribbon": "fdf7ea"},
	{"box": "tall", "ground": "2b2147", "mark": "ffd469", "second": "ffd469", "pattern": 2, "size": .058, "ribbon": "ffd469"},
	{"box": "round", "ground": "fffaf0", "mark": "2f6b3f", "second": "c5352f", "pattern": 5, "size": .098, "ribbon": "c8322e"},
]
static var _paper := {}
static var _ribbons := {}
static var _glow: ShaderMaterial

var day := 0
var box := "cube"
var _lid := Node3D.new()
var _ribbon := Node3D.new()
var _bow: MeshInstance3D
var _end: MeshInstance3D
var _tissue: MeshInstance3D
var _light: MeshInstance3D

static func _look(number: int) -> Dictionary:
	return PAPERS[posmod(number, PAPERS.size())]

static func paper(number: int) -> ShaderMaterial:
	if not _paper.has(number):
		var m := ShaderMaterial.new()
		m.shader = preload("res://events/christmas/paper.gdshader")
		for part in ["ground", "mark", "second"]: m.set_shader_parameter(part, Color(_look(number)[part]))
		m.set_shader_parameter("pattern", _look(number).pattern)
		m.set_shader_parameter("size", _look(number).size)
		_paper[number] = m
	return _paper[number]

static func ribbon(color: String) -> StandardMaterial3D:
	if not _ribbons.has(color):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(color)
		m.roughness = .42
		m.rim_enabled = true
		m.rim = .35
		m.rim_tint = .7
		_ribbons[color] = m
	return _ribbons[color]

func wrap(number: int):
	day = number
	var look := _look(number)
	box = look.box
	name = "Present%d" % number
	var satin := ribbon(look.ribbon)
	_part(box + "_body", self, paper(number))
	add_child(_ribbon)
	_part(box + "_band", _ribbon, satin)
	add_child(_lid)
	_part(box + "_lid", _lid, paper(number))
	_part(box + "_cross", _ribbon, satin)
	_bow = _part("bow", _ribbon, satin)
	_bow.position.y = TOP[box] + .006

func _part(mesh: String, parent: Node3D, material: Material = null) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = load(ART + mesh + ".res")
	piece.material_override = material
	piece.visibility_range_end = 80.0
	parent.add_child(piece)
	return piece

func top() -> Vector3:
	return global_transform * Vector3(0, TOP[box] + .02, 0)

# The ribbon between the knot and her hand: k from 0 (just taken) to 1 (it comes loose).
func pull(k: float, hand: Vector3):
	if _end == null:
		_end = _part("ribbon_end", self, ribbon(_look(day).ribbon))
	var knot := Vector3(0, TOP[box] + .022, 0)
	var to := global_transform.affine_inverse() * hand - knot
	if to.length() < .02: return
	var turn := Basis.looking_at(-to.normalized(), Vector3.UP if absf(to.normalized().y) < .98 else Vector3.RIGHT)
	turn = turn * Basis(Vector3.BACK, .9)          # its flat side to whoever looks on
	_end.transform = Transform3D(turn.scaled_local(Vector3(1.0 - .35 * k, 1, to.length())), knot)
	var small := 1.0 - .58 * k * k
	_bow.scale = Vector3(small, lerpf(1.0, .72, k), small)
	_bow.rotation.y = .5 * k

func untie():
	var satin := ribbon(_look(day).ribbon)
	var away := create_tween().set_parallel()
	away.tween_property(_ribbon, "scale", Vector3(1.06, .05, 1.06), .20).set_ease(Tween.EASE_IN)
	if _end: away.tween_property(_end, "scale", Vector3(.2, .2, .05), .20)
	away.chain().tween_callback(func():
		_ribbon.visible = false
		if _end: _end.visible = false)
	var loose := _part("ribbon_loose", self, satin)
	loose.position = Vector3(.10, 0, WIDE[box] * .5 + .15)
	loose.rotation.y = -.35
	loose.scale = Vector3(.2, 1.2, .2)
	create_tween().tween_property(loose, "scale", Vector3.ONE * .68, .34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

# Up, over to the far side, and down against the box.
func lift_lid():
	_tissue = _part(box + "_tissue", self)
	_light = _part("box_light", self, _shine_material())
	_light.position.y = TOP[box] - .03
	_light.scale = Vector3.ONE * (WIDE[box] / .42)
	_light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var half: float = WIDE[box] * .5
	var up := create_tween()
	up.tween_property(_lid, "transform", Transform3D(Basis(Vector3.BACK, .12), Vector3(-.02, .20, -.02)), .34).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	up.tween_property(_lid, "transform", Transform3D(Basis(Vector3.BACK, .85), Vector3(-half - .16 + TOP[box] * .75, .04 - TOP[box] * .30, -.06)), .30).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var turn := Basis(Vector3.BACK, 1.22)      # it leans against the side
	var rest := Vector3(-half - .085, WIDE[box] * .5 * .94 + .03, -.04)
	up.tween_property(_lid, "transform", Transform3D(turn, rest - turn * Vector3(0, TOP[box] - .035, 0)), .22).set_ease(Tween.EASE_IN)

static func _shine_material() -> ShaderMaterial:
	if _glow == null:
		_glow = ShaderMaterial.new()
		_glow.shader = preload("res://events/christmas/light.gdshader")
	return _glow

func shine(k: float):
	_shine_material().set_shader_parameter("power", k)
