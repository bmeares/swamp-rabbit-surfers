# The boards in front of the restaurants and beside the hammocks (December 2026 round). They used to be one small easel for all, with
# the name on a dark plate floating over it. Now the name is painted on the board itself, on both sides, over a picture of what is
# cooked inside. Models: assets-src/december24/north/chalk_signs.py. A few are set up per frame, the nearest ones first.
extends Node3D

const MODELS := "res://assets/v3/north/chalk_signs.glb"
const Fonts = preload("res://ui/ui_fonts.gd")
const Plaza = preload("res://world/honor_plaza.gd")
const INK := Color("4a3328")
const MILK := Color("fff3da")
const PLATE := Vector2(.74, .285)      # room for the name on an easel
const BOARD := Vector2(1.06, .40)      # and on a hammock's board
const LEAN := .20
const NEAR := 26.0
const FAR := 62.0
const PICTURES := {
	"cone": ["ice_cream", "frozen_yogurt"], "cake": ["bakery", "belgian", "toast"],
	"coffee": ["coffee", "coffee_shop", "tea", "bubble_tea", "juice", "broth", "bagel"], "crepe": ["crepe", "french", "breakfast"],
	"pizza": ["pizza", "italian"], "taco": ["mexican", "tex-mex", "honduran"], "burger": ["burger", "american"],
	"bowl": ["chinese", "japanese", "asian", "thai", "vietnamese", "korean", "ramen", "indian", "nepalese"], "mug": ["bar", "german"],
	"fish": ["seafood", "sushi", "cajun"], "wing": ["chicken", "wings", "barbecue", "jamaican", "caribbean"]}
static var _meshes := {}
static var _kitchen := {}
var _todo: Array = []

static func picture(cuisine: String) -> String:
	if _kitchen.is_empty():
		for k: String in PICTURES:
			for c: String in PICTURES[k]: _kitchen[c] = k
	return _kitchen.get(cuisine.get_slice(",", 0).strip_edges(), "plate")

func _mesh(id: String) -> Mesh:
	if _meshes.is_empty():
		var all: Node = load(MODELS).instantiate()
		for m: MeshInstance3D in all.find_children("*", "MeshInstance3D", true, false): _meshes[str(m.name)] = m.mesh
		all.free()
	return _meshes.get(id)

func easel(at: Vector3, yaw: float, title: String, cuisine: String) -> Node3D:
	return _stand(at, yaw, title, "sign_" + picture(cuisine))

func hammock(at: Vector3, yaw: float, title: String) -> Node3D:
	var board := _stand(at, yaw, title, "place_board")
	board.scale = Vector3.ONE * .82
	return board

func _stand(at: Vector3, yaw: float, title: String, model: String) -> Node3D:
	var stand := Node3D.new()
	stand.position = at
	stand.rotation.y = yaw
	add_child(stand)
	_todo.append([stand, title, model])
	set_process(true)
	return stand

func _process(_dt: float):
	if _todo.is_empty():
		set_process(false)
		return
	var cam := get_viewport().get_camera_3d()
	if cam and _todo.size() > 40 and Engine.get_process_frames() % 30 == 0:
		var eye := cam.global_position
		_todo.sort_custom(func(a, b): return a[0].position.distance_squared_to(eye) > b[0].position.distance_squared_to(eye))
	for i in mini(6, _todo.size()): _build(_todo.pop_back())

func _build(row: Array):
	var stand: Node3D = row[0]
	if not is_instance_valid(stand): return
	var easel_like: bool = row[2] != "place_board"
	_body(stand, row[2], 0.0, NEAR if easel_like else FAR)
	if easel_like: _body(stand, row[2] + "_far", NEAR, FAR)
	for side in 2:
		var turn := Node3D.new()
		turn.rotation.y = PI * side
		stand.add_child(turn)
		if easel_like: _letter(turn, row[1], Transform3D(Basis(Vector3.RIGHT, -LEAN), Vector3(0, 1.40, .045)) * Vector3(0, -.168, .052), -LEAN, PLATE, INK)
		else: _letter(turn, row[1], Vector3(.20, 1.165, .060), 0.0, BOARD, MILK)

func _body(stand: Node3D, id: String, from: float, to: float):
	var m := MeshInstance3D.new()
	m.mesh = _mesh(id)
	m.material_override = Plaza.paint()
	m.visibility_range_begin = from
	m.visibility_range_end = to
	if from > 0.0: m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stand.add_child(m)

func _letter(on: Node3D, title: String, at: Vector3, lean: float, room: Vector2, colour: Color):
	var l := Label3D.new()
	l.font = Fonts.heading()
	l.font_size = 64
	var fit := fitted(title, l.font, room)
	l.text = fit[0]
	l.pixel_size = fit[1]
	l.line_spacing = -14.0
	l.modulate = colour
	l.outline_size = 0
	l.shaded = true
	l.double_sided = false
	l.position = at
	l.rotation.x = lean
	l.visibility_range_end = NEAR
	on.add_child(l)

# The name on one, two or three lines, whichever way its letters come out largest: [text, metres per font pixel].
static func fitted(title: String, font: Font, room: Vector2) -> Array:
	var words := title.split(" ", false)
	var best := ["", 0.0]
	for lines in range(1, mini(3, words.size()) + 1):
		var widest := 0.0
		for w in words: widest = maxf(widest, font.get_string_size(w, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x)
		var whole := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
		var limit := maxf(widest, whole / lines)
		for tries in 12:
			var rows: PackedStringArray = [""]
			var wide := 0.0
			for w in words:
				var next: String = w if rows[-1] == "" else rows[-1] + " " + w
				var span := font.get_string_size(next, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
				if span > limit + 1.0 and rows[-1] != "":
					rows.append(w)
					span = font.get_string_size(w, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
				else: rows[-1] = next
				wide = maxf(wide, span)
			if rows.size() <= lines:
				var size := minf(minf(room.x / wide, room.y / (rows.size() * 66.0)), .0021)
				if size > best[1]: best = ["\n".join(rows), size]
				break
			limit *= 1.06
	return best
