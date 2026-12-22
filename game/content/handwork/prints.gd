extends RefCounted
# What the print tables print: three blocks (drawn by tools/build_handwork_prints.py), six inks, and the finished sheet as
# it hangs on a line, stands on an easel or on her wall at home. A print is {a, b, n}: its two inks and how many she has
# pulled from this block.
const ART := "res://content/handwork/art/print_%s.png"
const INKS := [["Brick", "b84a2f"], ["Honey", "f0b43e"], ["Fern", "3f7a46"], ["River", "2f7f93"], ["Night", "2c4a78"], ["Plum", "7a4f92"]]
const FIRST := {"west_end": {"a": 0, "b": 3}, "bell_tower": {"a": 4, "b": 1}, "relay": {"a": 2, "b": 1}}      # where her own is not known
const WIDE := .8             # width of a sheet, as a share of its height

static func ink(i: int) -> Color:
	return Color(INKS[clampi(i, 0, INKS.size() - 1)][1])

static func paint(design: String, row: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://content/handwork/paper.gdshader")
	m.set_shader_parameter("plates", load(ART % design))
	m.set_shader_parameter("ink_a", ink(int(row.get("a", FIRST[design].a))))
	m.set_shader_parameter("ink_b", ink(int(row.get("b", FIRST[design].b))))
	return m

# A finished print, `tall` m high, its middle at the origin, facing +Z.
static func sheet(design: String, row: Dictionary, tall: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = "Print"
	var quad := QuadMesh.new()
	quad.size = Vector2(tall * WIDE, tall)
	m.mesh = quad
	m.material_override = paint(design, row)
	m.visibility_range_end = 45.0
	return m
