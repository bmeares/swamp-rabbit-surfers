extends RefCounted
# What her catches bring onto the walls of the cottage (home/decor.json, "kit": "fish"): prints out of the book for every
# five kinds, portraits of the two great ones, and a shelf on which everything stands that the river has given back.
# Drawn with the furniture kit (home/decor_kit.gd): the middle of the piece is the origin, +Z looks into the room.
const TACKLE = preload("res://interact/fishing/tackle.gd")
const CARDS := "res://interact/fishing/art/cards.png"
const SHEET := Vector2(6, 5)
const PAPER := Color("f7efdc")
const INK := Color("43372c")
const SOFT := Color("7c6b57")
const PRINTS := {
	"fish_print_sunfish": ["redbreast_sunfish", "Redbreast sunfish", "in his good vest", Color("6b4631")],
	"fish_print_perch": ["yellow_perch", "Yellow perch", "from her good side", Color("46675c")],
	"fish_print_bass": ["largemouth_bass", "Largemouth bass", "mouth not to scale", Color("3b3a36")],
	"fish_portrait_bartholomew": ["bartholomew", "Bartholomew", "The Reedy, after lunch", Color("c39a45")],
	"fish_portrait_professor": ["professor", "The Professor", "Furman Lake, office hours", Color("c39a45")]}
# where each thing stands on the shelf (m from its middle) and how long it is there
const SHELF := {"one_skate": [-.60, .23], "library_book": [-.415, .27], "rubber_duck": [-.235, .17], "bike_bell": [-.075, .13], "message_bottle": [.065, .29],
	"reading_glasses": [.225, .16], "tennis_ball": [.375, .085], "straw_hat": [.565, .27]}

static func draw(kit, id: String, W: float, H: float):
	if id == "fish_shelf": _shelf(kit, W, H)
	elif id == "fish_print_all": _everybody(kit, W, H)
	elif PRINTS.has(id): _print(kit, PRINTS[id], W, H)

static func _fishing() -> Node: return Engine.get_main_loop().get_first_node_in_group("fishing")

static func _print(kit, what: Array, W: float, H: float):
	var gold: bool = what[3] == Color("c39a45")
	kit._frame(W - .06, H, what[3], .045 if gold else .03, .055 if gold else .04)
	kit.box(Vector3(0, 0, .006), Vector3(W - .13, H - .07, .004), PAPER)
	_plates(kit, [[what[0], Vector3(0, .068, .0115), minf(W - .24, (H - .24) * 320.0 / 224.0)]])
	kit.label(what[1], Vector3(0, -H * .5 + .160, .0125), 25, INK)
	kit.label(what[2], Vector3(0, -H * .5 + .102, .0125), 15, SOFT)

static func _everybody(kit, W: float, H: float):
	kit._frame(W - .06, H, Color("6b4631"), .03, .04)
	kit.box(Vector3(0, 0, .006), Vector3(W - .13, H - .07, .004), PAPER)
	kit.label("The other neighbors", Vector3(0, H * .5 - .115, .0125), 34, INK)
	var ids := _order().slice(0, 20)
	var rows := []
	var wide := (W - .24) / 5.0
	for i in ids.size(): rows.append([ids[i], Vector3((i % 5 - 2) * wide, H * .5 - .285 - (i / 5) * (H - .25) / 4.0, .0115), wide * .98])
	_plates(kit, rows)

# In the order of the sheet (tools/fish_cards.gd).
static func _order() -> Array:
	var fishing := _fishing()
	return fishing.book.by.keys() if fishing else []

# Any number of pictures out of the sheet as one mesh: [id, middle, width].
static func _plates(kit, rows: Array):
	var order := _order()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in rows:
		var n := order.find(row[0])
		if n < 0: continue
		var a := Vector2(n % int(SHEET.x), n / int(SHEET.x)) / SHEET
		var half := Vector3(row[2] * .5, row[2] * .5 * 224.0 / 320.0, 0)
		for k in [[-1, 1], [1, 1], [1, -1], [-1, 1], [1, -1], [-1, -1]]:
			st.set_normal(Vector3.BACK)
			st.set_uv(a + Vector2(.5 + .5 * k[0], .5 - .5 * k[1]) / SHEET)
			st.add_vertex(row[1] + Vector3(half.x * k[0], half.y * k[1], 0))
	var m := MeshInstance3D.new()
	m.name = "Picture"
	m.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load(CARDS)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = .9
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	kit.root.add_child(m)

static func _shelf(kit, W: float, H: float):
	var top := -H * .5 + .075
	kit.box(Vector3(0, top - .014, .105), Vector3(W - .06, .028, .21), Color("7a553b"))
	kit.box(Vector3(0, top - .034, .014), Vector3(W - .10, .055, .02), Color("6a4530"))
	for side in [-1, 1]:
		kit.box(Vector3(side * (W * .5 - .20), top - .055, .06), Vector3(.03, .055, .11), Color("6a4530"))
		kit.box(Vector3(side * (W * .5 - .20), top - .045, .11), Vector3(.03, .035, .05), Color("6a4530"))
	var fishing := _fishing()
	if fishing == null: return
	for id in SHELF:
		if not fishing.diary().seen.has(id): continue
		var thing: MeshInstance3D = TACKLE.piece(id)
		var turn := Basis(Vector3.UP, -PI * .5 - .55)          # it looks into the room, a little to the side
		if id == "library_book": turn = Basis(Vector3.UP, Vector3.BACK, Vector3.RIGHT) * Basis(Vector3.RIGHT, .10)
		elif id == "message_bottle": turn = Basis(Vector3.UP, .4) * Basis(Vector3.BACK, PI * .5)
		thing.basis = turn.scaled(Vector3.ONE * float(SHELF[id][1]))
		var box: AABB = Transform3D(thing.basis, Vector3.ZERO) * thing.mesh.get_aabb()
		thing.position = Vector3(float(SHELF[id][0]) - box.get_center().x, top - box.position.y, .108 - box.get_center().z)
		kit.root.add_child(thing)
