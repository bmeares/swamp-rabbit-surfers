extends RefCounted
# b36 (Bennett: "Ensure the Peace Center sign label is visible"). The glb's only lettering is "THE PEACE CENTER" in 6 mm
# letters on the low seat wall at the plaza's street edge: lost at any distance and invisible from the river or the TD
# Stage lawn. Cheap runtime lettering under the landmark node (it stays when the glb streams out, like the skirts):
#   - "PEACE CENTER" letter by letter round the front of the curved brick concert hall, between its stone bands, facing
#     S Main St and the plaza (the real building's street-side name);
#   - the same on the stage house's blank rear wall (the TD Stage lawn) and its west wall (the river terrace).
# Label3D, unshaded warm cream with a dark bronze outline (reads on red brick by day and glows softly at night), MSDF
# font (sharp at any distance), opaque prepass (depth-written, so the far DOF and sorting can't smear it), no billboard.
# Peace Center glb frame (Godot, from assets-src/build_civic_v2.py, Blender (x, y, z) -> (x, z, -y)): the concert hall
# is an ellipse x = 24 sin a, z = 1 - 17 cos a, from y 9.6 to 23.1 (bands at 10.1 and 13.2); the stage house is
# x -21..21, z -1.5..25.5, 26 m tall.

const SOURCE_SANS := "res://ui/fonts/sourcesans3/SourceSans3.ttf"
const CREAM := Color(1.0, 0.95, 0.84)
const BRONZE := Color(0.16, 0.10, 0.06)
const VIS_END := 650.0

static var _font: Font

static func font() -> Font:
	if _font == null:
		var base = load(SOURCE_SANS)
		if base is FontFile:
			var f: FontFile = (base as FontFile).duplicate()
			f.multichannel_signed_distance_field = true
			f.msdf_pixel_range = 16
			f.msdf_size = 64
			var fv := FontVariation.new()
			fv.base_font = f
			fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 640}
			fv.spacing_glyph = 6
			_font = fv
	return _font

# b37 (Bennett: "the PEACE CENTER words sign flickers"): a Label3D draws its glyphs and its outline as two coplanar
# surfaces whose quads differ in size (so their interpolated depths differ by rounding), and the opaque prepass wrote
# both: the fill fought the outline pixel by pixel. A sign is now two Label3Ds with real separation: a bronze "plate" (the
# glyphs and their outline, ONE colour, so any coplanar fight inside it is invisible) and the cream glyphs SEP in front
# (no outline surface at all). Both stand OFF m proud of the wall, well clear of the brick and the bands behind them.
const SEP := 0.035      # m between the plate and the cream glyphs
const WALL_GAP := 0.10  # m from the wall to the plate

static func _layer(text: String, cap_m: float, fill: Color, outline: int, prio: int) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = font()
	l.font_size = 96
	l.pixel_size = cap_m / (96.0 * 0.66)  # Source Sans caps are ~0.66 em
	l.outline_size = outline
	l.modulate = fill
	l.outline_modulate = fill
	l.shaded = false
	l.double_sided = false
	l.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	l.render_priority = prio
	l.outline_render_priority = prio
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	l.visibility_range_end = VIS_END
	l.add_to_group("landmark_sign")
	return l

# A sign facing `nrm` (the readable +Z side), centred at `at` on the wall: returns the pivot node.
static func _sign(text: String, cap_m: float, at: Vector3, nrm: Vector3, nm: String, fill := CREAM, back := BRONZE, gap := WALL_GAP) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = nm
	pivot.position = at + nrm * gap
	pivot.basis = Basis.looking_at(-nrm, Vector3.UP)  # +Z (the readable side) faces out
	var plate := _layer(text, cap_m, back, 10, 0)
	plate.name = "plate"
	pivot.add_child(plate)
	var glyphs := _layer(text, cap_m, fill, 0, 1)
	glyphs.name = "glyphs"
	glyphs.position = Vector3(0.0, 0.0, SEP)
	pivot.add_child(glyphs)
	return pivot

# b38 (Bennett: "two Peace Center signs: remove the top one, keep the bottom one, but it is cut off by the ground"). The
# facade lettering is gone. The street monument ("THE PEACE CENTER" on a steel panel over a stone planter) used to be in the
# glb at plaza level, but the terrain along S Main stands 1.1 to 2.1 m above the plaza origin there and swallowed it. It is
# built here from the terrain instead: a stone plinth that follows the ground's slope along the street (rolled about the
# street axis), a coping, a dark steel panel on top and the silver lettering 1.5 m or more above the ground at every point.
const MON_X := 1.0
const MON_Z := -29.5     # planter centre (glb frame, Godot z)
const MON_W := 23.0
const MON_D := 2.1
const STONE := Color(0.60, 0.56, 0.50)
const COPING := Color(0.72, 0.69, 0.63)
const STEEL := Color(0.20, 0.23, 0.26)

static func _box(parent: Node3D, size: Vector3, at: Vector3, col: Color, rough := 0.85, metal := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	mi.material_override = m
	mi.position = at
	parent.add_child(mi)
	return mi

static func _monument(node: Node3D, wb) -> void:
	var xf := node.transform
	var h := func(lx: float) -> float:  # terrain height (landmark-local y) at street-axis offset lx, on the monument's face
		var w: Vector3 = xf * Vector3(lx, 0.0, MON_Z - 1.0)
		return wb.terrain.height(w.x, w.z) - xf.origin.y
	var x0 := MON_X - MON_W * 0.5
	var x1 := MON_X + MON_W * 0.5
	var yw: float = h.call(x0)
	var ye: float = h.call(x1)
	var yc: float = h.call(MON_X)
	var roll := atan2(ye - yw, MON_W)
	var base := (yw + ye) * 0.5
	if absf(yc - base) > 0.25: base = (base + yc) * 0.5  # a bowed street: split the difference, the plinth is deep
	var piv := Node3D.new()
	piv.name = "monument"
	piv.position = Vector3(MON_X, base, MON_Z)
	piv.rotation = Vector3(0.0, 0.0, roll)
	node.add_child(piv)
	var depth := 2.6 + absf(ye - yw) * 0.5  # plinth sunk well below the ground
	var wall := _box(piv, Vector3(MON_W, depth, MON_D), Vector3(0.0, 1.1 - depth * 0.5, 0.0), STONE)
	wall.name = "plinth"
	_box(piv, Vector3(MON_W + 0.16, 0.16, MON_D + 0.4), Vector3(0.0, 1.18, 0.0), COPING).name = "coping"
	var pz := -1.12
	_box(piv, Vector3(21.0, 1.55, 0.15), Vector3(0.0, 1.26 + 0.775, pz), STEEL, 0.45, 0.5).name = "panel"
	var body := StaticBody3D.new()
	body.name = "monument_body"
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(MON_W, depth, MON_D)
	cs.shape = bs
	cs.position = Vector3(0.0, 1.1 - depth * 0.5, 0.0)
	body.add_child(cs)
	var ps := CollisionShape3D.new()
	var pb := BoxShape3D.new()
	pb.size = Vector3(21.0, 1.55, 0.15)
	ps.shape = pb
	ps.position = Vector3(0.0, 1.26 + 0.775, pz)
	body.add_child(ps)
	piv.add_child(body)
	# the lettering: raised silver on the dark panel, facing the street (-Z), centred on the panel
	piv.add_child(_sign("THE PEACE CENTER", 0.80, Vector3(0.0, 1.26 + 0.775, pz - 0.075), Vector3(0, 0, -1), "monument_text", Color(0.86, 0.88, 0.90), Color(0.10, 0.11, 0.13), 0.02))
	piv.add_child(_sign("THE PEACE CENTER", 0.80, Vector3(0.0, 1.26 + 0.775, pz + 0.075), Vector3(0, 0, 1), "monument_text_back", Color(0.86, 0.88, 0.90), Color(0.10, 0.11, 0.13), 0.02))  # the plaza side reads too

static func add(lm: Dictionary, node: Node3D, wb = null) -> Node3D:
	if str(lm.get("id", "")) != "peace_center" or node == null:
		return null
	var root := Node3D.new()
	root.name = "signs"
	node.add_child(root)
	if wb != null and wb.get("terrain") != null: _monument(node, wb)
	# the concert hall's street-face letters were removed in b38 (one sign on the street is enough)
	# the stage house's rear wall (z 25.5) over the TD Stage lawn, and its west wall (x -21) toward the river
	root.add_child(_sign("PEACE CENTER", 2.2, Vector3(0.0, 20.5, 25.5), Vector3(0, 0, 1), "stage_house_rear"))
	root.add_child(_sign("PEACE CENTER", 2.0, Vector3(-21.0, 20.5, 12.0), Vector3(-1, 0, 0), "stage_house_west"))
	return root
