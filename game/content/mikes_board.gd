extends RefCounted
# Mike's chalkboard on the sidewalk beside his door. After her first delivery there is a new pizza on it, and it is named
# for her: one good tomato (Walt Pruitt's, content/first_door.gd) and lots of cheese. It stays there for good.
const GEAR = preload("res://player/gear_visuals.gd")
const FONTS = preload("res://ui/ui_fonts.gd")
const AT := Vector2(141.02, -598.75)   # in front of the flower box, between the door and the window
const FACE := Vector2(0.394, -0.919)   # to the street, like the shop itself
const WOOD := Color("a9703c")
const SLATE := Color("2f3a36")
const CHALK := Color("f4efe2")

# Its front looks along +Z.
static func build() -> Node3D:
	var easel := Node3D.new()
	easel.name = "MikesBoard"
	for lean in [-12.0, 12.0]:
		var leaf := Node3D.new()
		leaf.position = Vector3(0, 1.16, 0)
		leaf.rotation_degrees.x = lean
		easel.add_child(leaf)
		GEAR.box(leaf, Vector3(0.62, 1.04, 0.018), Vector3(0, -0.55, 0), SLATE)
		for x in [-0.32, 0.32]: GEAR.box(leaf, Vector3(0.045, 1.18, 0.034), Vector3(x, -0.58, 0), WOOD)
		for y in [-0.022, -1.07]: GEAR.box(leaf, Vector3(0.64, 0.045, 0.034), Vector3(0, y, 0), WOOD)
	var front: Node3D = easel.get_child(0)
	_write(front, "NEW TODAY", FONTS.caps(), 50, -0.13)
	_write(front, "The New\nNeighbor", FONTS.heading(), 112, -0.34)
	_write(front, "one good tomato,\nlots of cheese", FONTS.body(), 52, -0.60)
	# and a drawing, so that everybody understands it
	for ring in [[0.145, "c98a45", 0.012], [0.122, "f2c14e", 0.016], [0.052, "d93a26", 0.020]]:
		GEAR.cyl(front, ring[0], ring[0], 0.004, Vector3(0, -0.86, ring[2]), Color(ring[1]), Vector3(90, 0, 0), 0.0, 20)
	for part in easel.find_children("*", "GeometryInstance3D", true, false):
		part.visibility_range_end = 60.0
		part.visibility_range_end_margin = 6.0
	return easel

static func _write(leaf: Node3D, words: String, font: Font, size: int, y: float):
	var l := Label3D.new()
	l.text = words
	l.font = font
	l.font_size = size
	l.pixel_size = 0.001
	l.line_spacing = -12.0
	l.outline_size = 0
	l.modulate = CHALK
	l.shaded = true
	l.double_sided = false
	l.position = Vector3(0, y, 0.012)
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	leaf.add_child(l)
