extends RefCounted
## Sunrift Adventures (1 Center Street, Travelers Rest, SC — old cotton gin).
## Greenville County 2024 ortho, public storefront photos at
## https://sunrift.com/?page_id=73 and the 14-corner OSM survey.
##   Local +X (ALONG) runs ENE along the front storefront toward the mural wall.
##   Local +Z (OUT)   runs SSE out the front door toward Center St & Main St.
##   Local -X         faces the Swamp Rabbit Trail and North Main Street.
##
## One joined opaque SurfaceTool mesh using court_square.gdshader plus
## distance-culled Label3D signage using the game's existing fonts.
## Full solid collision (walls, pitched roof slopes, stepped east wings,
## porch deck, and smooth wheeled ramp on the front stone steps).

const SHADER = preload("res://world/court_square.gdshader")
const FONTS = preload("res://ui/ui_fonts.gd")

const SOURCE := "osm/way/37299218"
const ORIGIN := Vector2(-3894.0, -13584.3) # SW front porch corner
const ALONG := Vector2(0.86131161, -0.50807707) # +X (ENE)
const OUT := Vector2(0.50807707, 0.86131161) # +Z (SSE, front facade normal)
const FRAME := Basis(Vector3(ALONG.x, 0.0, ALONG.y), Vector3.UP, Vector3(OUT.x, 0.0, OUT.y))

const ARCH_RANGE := 560.0
const SIGN_FAR := 280.0
const SIGN_NEAR := 165.0

# court_square.gdshader finish IDs (UV2.x = finish / 16.0)
const F_MATTE := 0.0
const F_STONE := 3.0
const F_WIN := 4.0
const F_SHOP := 5.0
const F_LAMP := 6.0
const F_METAL := 8.0

# Roof geometry constants (symmetric 14.6 deg cotton-gin gable pitch)
const RIDGE_X := 9.15
const RIDGE_Y := 5.95
const PITCH := 0.260
const POSTS := [-39.5, -33.8, -28.0, -22.2, -16.4, -12.6]
const STEP_END := 3.55
const STEP_DROP := .87

# Palette (sRGB vertex colours; court_square.gdshader squares them to linear)
const WALL_CREAM := Color("eee4d0")
const WALL_WARM := Color("e4d6bd")
const GABLE_TIN := Color("e2e9ec")
const ROOF_WHITE := Color("eef1f3")
const ROOF_RIB := Color("cfd7dc")
const ROOF_PATINA := Color("b49a83")
const ROOF_PATINA_RIB := Color("90745f")
const FOREST_GREEN := Color("387052")
const GREEN_TRIM := Color("2b5640")
const TIMBER_WARM := Color("c48a52")
const TIMBER_DARK := Color("946039")
const TIMBER_SOFFIT := Color("d4a46c")
const SIGN_CREAM := Color("f4e9cf")
const SIGN_YELLOW := Color("f5e5a6")
const PORCH_DECK := Color("cfc5b5")
const PORCH_EDGE := Color("9d9486")
const STONE_BASE := Color("999081")
const STONE_LIGHT := Color("b0a592")
const STONE_DARK := Color("787167")
const PLANTER_GRASS := Color("628446")
const CHARCOAL := Color("2a2d2f")
const GLASS_WARM := Color("c4d2d6")
const LAMP_WARM := Color("ffe2a4")
const SUN_GOLD := Color("f2b636")
const SUN_CORE := Color("ffda62")

# Kayaks & paddleboards (glossy F_METAL vertex colours)
const K_MAGENTA := Color("d84ea8")
const K_PURPLE := Color("8d49c6")
const K_AQUA := Color("6fd4dc")
const K_LIME := Color("6cd442")
const K_OCEAN := Color("2d92c2")
const K_ORANGE := Color("f26b2c")
const K_YELLOW := Color("f4cc3e")
const K_RED := Color("d83a30")
const K_TAN := Color("cfa46b")
const K_FOREST := Color("3b7a4a")
const K_COCKPIT := Color("222428")

# Waterfall mural colours (pure low-poly geometric painting on ENE wall;
# brightened for sRGB-squared linear albedo + afternoon east-wall shade)
const MURAL_PINE := Color("4b8259")
const MURAL_MOSS := Color("699f62")
const MURAL_MIST := Color("a9cdd8")
const MURAL_WATER := Color("4ea0c4")
const MURAL_POOL := Color("76c4dc")
const MURAL_FOAM := Color("f2f8fb")
const MURAL_ROCK := Color("94989a")

static var _mat: ShaderMaterial


static func _material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = SHADER
	return _mat


static func site(x: float, z: float) -> Vector2:
	return ORIGIN + ALONG * x + OUT * z


static func _roof_y(x: float) -> float:
	return RIDGE_Y - absf(x - RIDGE_X) * PITCH


static func _floor_y(w) -> float:
	# Anchor the porch slab cleanly above the high SW side so the deck never clips
	# terrain while the front cobble retaining wall emerges naturally down the slope.
	var y0: float = w.ground_y(site(0.0, 0.0), false, false)
	var y1: float = w.ground_y(site(0.0, -20.0), false, false)
	var y2: float = w.ground_y(site(0.0, -41.0), false, false)
	return maxf(y0, maxf(y1, y2)) + 0.07


static func _pose(w) -> Transform3D:
	return Transform3D(FRAME, Vector3(ORIGIN.x, _floor_y(w), ORIGIN.y))


static func forecourt() -> Dictionary:
	# The drive comes in from Center St, turns around the island east of
	# the old gin and slips between the two buildings behind the shop.
	# Leave the row against the stair open, as well as the trail verge.
	var ring := [site(-2.9,1.7),site(1.6,17.9),site(4.4,23.2),site(29.9,25.8),
		site(29.4,6.8),site(27.8,4.5),site(30.7,-3.4),site(42.,-10.),
		site(49.8,-28.4),site(50.,-40.5),site(44.7,-50.9),site(38.,-54.),
		site(36.,-63.),site(19.,-63.),site(18.7,-52.5),site(-.8,-52.5),
		site(-5.9,-46.8),site(-8.5,-28.9),site(-3.6,-4.2)]
	var island := [site(25.7,-38.3),site(30.2,-44.8),site(41.,-44.4),
		site(44.2,-34.3),site(41.9,-22.1),site(38.3,-16.1),site(31.8,-16.5),site(25.8,-24.)]
	var building := [site(.1,1.5),site(.1,-41.4),site(1.,-45.2),site(6.4,-45.2),
		site(6.4,-48.4),site(10.7,-48.4),site(10.7,-45.2),site(16.9,-45.2),
		site(16.9,-29.2),site(19.6,-29.2),site(19.6,-16.5),site(22.4,-16.5),
		site(22.4,2.6),site(17.7,2.6),site(17.7,3.2),site(14.3,3.2),site(14.3,2.6),site(.2,2.6)]
	var cars := []
	for x: float in [5.4, 22.8, 26., 29.2, 35.6]:
		var p := site(x, 14.7 if x < 6. else -59.)
		cars.append([p.x, p.y, (-OUT).angle()])
	return {"k":"lot", "ring":ring, "holes":[island,building], "cars":cars}


## Tight clearing ring around the building footprint and immediate front porch /
## cobble apron. Preserves all street trees along the Swamp Rabbit Trail and roads.
static func clearing() -> PackedVector2Array:
	return PackedVector2Array([
		site(-1.1, 4.1),
		site(22.6, 4.1),
		site(22.6, -17.0),
		site(20.0, -17.0),
		site(20.0, -29.6),
		site(17.3, -29.6),
		site(17.3, -45.6),
		site(11.1, -45.6),
		site(11.1, -48.8),
		site(6.0, -48.8),
		site(6.0, -45.6),
		site(-1.1, -45.6),
	])


static func _solid(w, pose: Transform3D, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(x1 - x0, y1 - y0, z1 - z0)
	var center := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	w._collide(shape, pose.translated_local(center))


static func _roof_slab_collider(w, pose: Transform3D, x0: float, x1: float, z0: float, z1: float, thick: float) -> void:
	var y0 := _roof_y(x0)
	var y1 := _roof_y(x1)
	var dx := x1 - x0
	var dy := y1 - y0
	var span := Vector2(dx, dy).length()
	var angle := atan2(dy, dx) # tilt around local +Z
	var mid := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5 - thick * 0.45, (z0 + z1) * 0.5)
	var shape := BoxShape3D.new()
	shape.size = Vector3(span, thick, z1 - z0)
	var local_xf := Transform3D(Basis(Vector3.BACK, angle), mid)
	w._collide(shape, pose * local_xf)


static func _step_ramp(w, pose: Transform3D, x0: float, x1: float, z_top: float, y_top: float, z_bot: float, y_bot: float) -> void:
	var dz := z_bot - z_top
	var dy := y_bot - y_top
	var run := Vector2(dz, dy).length()
	var pitch := -atan2(dy, dz)
	var mid := Vector3((x0 + x1) * 0.5, (y_top + y_bot) * 0.5, (z_top + z_bot) * 0.5)
	var shape := BoxShape3D.new()
	shape.size = Vector3(x1 - x0, 0.36, run)
	var local_xf := Transform3D(Basis(Vector3.RIGHT, pitch), mid) * Transform3D(Basis.IDENTITY, Vector3(0.0, -0.18, 0.0))
	w._collide(shape, pose * local_xf)


## Called in world_builder._cached_span() beside WADE_HAMPTON.reserve(self).
## Installs full building + pitched roof + porch + step ramp collision while
## keeping the Swamp Rabbit Trail, Main Street, Center Street, and street trees clear.
static func reserve(w) -> void:
	var pose := _pose(w)
	# Keep stray parked cars and lawn scatter off the immediate cobble wall & front steps.
	w._index_line([site(0.5, 2.3), site(21.4, 2.3)], 1.8)

	# Main enclosed store hall (walls up to eave height)
	_solid(w, pose, 1.65, 16.65, -2.2, 4.02, -45.0, -0.38)
	# Rear SW enclosed corner step-out (z = -45.0..-41.3)
	_solid(w, pose, 1.16, 1.65, -2.2, 3.85, -45.0, -41.3)
	# Rear loading annex (v8..v11)
	_solid(w, pose, 6.62, 10.52, -2.2, 3.95, -48.20, -45.0)
	# Front-right rental & mural wing
	_solid(w, pose, 16.65, 21.85, -2.2, 2.75, -16.40, -0.35)
	# Mid-east shed wing
	_solid(w, pose, 16.65, 19.33, -2.2, 3.35, -29.00, -16.40)

	# Sloped pitched roof colliders (full building roof coverage including overhangs)
	_roof_slab_collider(w, pose, -0.45, RIDGE_X, -45.35, 1.78, 0.34)
	_roof_slab_collider(w, pose, RIDGE_X, 16.75, -45.35, 1.78, 0.34)
	_roof_slab_collider(w, pose, 16.55, 22.15, -16.50, 1.55, 0.28)
	_roof_slab_collider(w, pose, 16.55, 19.55, -29.10, -16.35, 0.28)
	# Gable attic prism volume (central ridge spine solid)
	_solid(w, pose, 3.2, 15.1, 4.0, 5.45, -45.0, 1.35)

	# Walkable / rideable concrete porch decks & front retaining ledge
	_solid(w, pose, -0.15, 22.0, -2.2, 0.0, -0.45, 1.35)
	_solid(w, pose, -0.15, 1.70, -2.2, 0.0, -41.35, -0.40)
	# Front cobble retaining wall left & right of the steps
	_solid(w, pose, -0.25, 14.35, -2.2, -0.18, 1.35, 2.50)
	_solid(w, pose, 17.65, 22.10, -2.2, -0.18, 1.35, 2.50)
	# Carry the ramp through the drawn pavement into the terrain collider.
	# Leaving it at the last stone catches the rider on the uphill approach.
	_step_ramp(w, pose, 14.35, 17.65, 1.35, 0.0, STEP_END + .27, -STEP_DROP - .12)

	# Carry the hulls down to their cradles. There is a narrow passage
	# between the upright boats and the front lip of the porch.
	_solid(w, pose, 3.18, 6.96, 0.0, 2.8, -0.35, 0.52)
	_solid(w, pose, 13.4, 14.82, 0.0, 2.6, -0.35, 0.52)
	_solid(w, pose, .36, 1.54, 0., 2.82, -18.38, -14.02)
	_solid(w, pose, .40, 1.40, 0., 1.8, -31.53, -27.87)
	for pz: float in POSTS:
		_solid(w, pose, -.02, .16, 0., 3.22, pz - .09, pz + .09)


static func build(w) -> void:
	if w.server:
		return
	var root := Node3D.new()
	root.name = "SunriftAdventures"
	root.transform = _pose(w)
	w.add_child(root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var floor_y := _floor_y(w)

	_build_porch_and_stone(w, st, floor_y)
	_build_main_shells(st)
	_build_roofs_and_timber(st)
	_build_front_storefront(st, root)
	_build_sw_trail_facade(st, root)
	_build_east_wing_and_mural(st, root)
	_build_kayaks_and_racks(st)
	_build_rear_and_details(st)

	st.index()
	var mi := MeshInstance3D.new()
	mi.name = "SunriftStore"
	mi.mesh = st.commit()
	mi.material_override = _material()
	mi.visibility_range_end = ARCH_RANGE
	root.add_child(mi)


static func _build_porch_and_stone(w, st: SurfaceTool, floor_y: float) -> void:
	# Concrete porch deck slab along front and full SW covered walk
	_box(st, -0.15, 22.00, -0.16, 0.0, -0.45, 1.35, PORCH_DECK, F_MATTE, 0.0)
	_box(st, -0.15, 1.70, -0.16, 0.0, -41.35, -0.40, PORCH_DECK, F_MATTE, 0.0)
	# Crisp porch edge trim
	_box(st, -0.18, 22.03, -0.18, -0.01, 1.32, 1.38, PORCH_EDGE, F_MATTE, 0.0)
	_box(st, -0.18, -0.12, -0.18, -0.01, -41.35, 1.38, PORCH_EDGE, F_MATTE, 0.0)
	# Only skirt the two porches. The service drive follows the stepped
	# wall on the east and must remain open to the rear annex.
	_box(st, -0.14, 21.96, -2.20, -0.14, -.43, 1.32, STONE_BASE, F_STONE, 0.14)
	_box(st, -0.14, 1.68, -2.20, -0.14, -41.30, -.43, STONE_BASE, F_STONE, 0.14)

	# Stacked river-stone retaining terrace across front (left & right of stairs)
	# Left raised cobble planter bed (x = 0.2..14.35, z = 1.35..2.55)
	_box(st, 0.20, 14.35, -2.20, -0.32, 1.34, 2.52, STONE_BASE, F_STONE, 0.23)
	_quad_py(st, 0.35, 14.25, 1.36, 2.34, -0.31, PLANTER_GRASS, F_MATTE, 0.0)
	# Low overlapping cobble boulder border hugging the front of the planter bed
	for i in 22:
		var cx := lerpf(0.55, 14.05, float(i) / 21.0)
		var cw := 0.78 + fmod(float(i * 37), 5.0) * 0.08
		var ch := 0.24 + fmod(float(i * 19), 4.0) * 0.05
		var cz := 2.40 + fmod(float(i * 13), 3.0) * 0.07
		var scol := STONE_LIGHT if i % 3 == 0 else (STONE_DARK if i % 3 == 1 else STONE_BASE)
		_box(st, cx - cw * 0.5, cx + cw * 0.5, -0.78, -0.28 + ch * 0.45, cz - 0.26, cz + 0.26, scol, F_STONE, 0.11 + float(i) * 0.03)
	# Decorative front cobble curb stones & low stepping rock ledge on right side (x = 17.65..22.30)
	_box(st, 17.65, 22.30, -2.20, -0.22, 1.34, 2.56, STONE_BASE, F_STONE, 0.37)
	# Wrap the stacked river-stone foundation around the right SE corner under the waterfall mural
	_box(st, 21.82, 22.42, -2.20, -0.18, -16.45, 2.56, STONE_BASE, F_STONE, 0.41)
	for i in 9:
		var cx := lerpf(17.90, 22.05, float(i) / 8.0)
		var scol := STONE_LIGHT if i % 2 == 0 else STONE_DARK
		_box(st, cx - 0.34, cx + 0.34, -0.68, -0.12, 2.24, 2.66, scol, F_STONE, 0.43 + float(i) * 0.04)

	# Each tread meets the ramp at its center.
	const STEPS := 6
	for i in STEPS:
		var t0 := float(i) / float(STEPS)
		var t1 := float(i + 1) / float(STEPS)
		var sy := -STEP_DROP * (t0 + t1) * .5
		var sz0 := lerpf(1.35, STEP_END, t0)
		var sz1 := lerpf(1.35, STEP_END, t1)
		_box(st, 14.35, 17.65, -2.0, sy, sz0, sz1 + 0.04, STONE_BASE, F_STONE, 0.51 + float(i) * 0.05)
		_box(st, 14.32, 17.68, sy - 0.05, sy + 0.02, sz0 - 0.02, sz1 + 0.06, STONE_LIGHT, F_MATTE, 0.0)
	# Slim black iron handrail along left edge of steps (x = 14.55)
	var r_top := Vector3(14.55, 0.90, 1.38)
	var r_bot := Vector3(14.55, .90 - STEP_DROP, STEP_END)
	_beam(st, r_top, r_bot, 0.055, CHARCOAL, F_METAL)
	_beam(st, Vector3(14.55, -0.10, 1.38), r_top, 0.05, CHARCOAL, F_METAL)
	_beam(st, r_top.lerp(r_bot,.5) - Vector3.UP, r_top.lerp(r_bot,.5), 0.045, CHARCOAL, F_METAL)
	_beam(st, r_bot - Vector3.UP, r_bot, 0.05, CHARCOAL, F_METAL)

	# Three rustic dark timber parking wheel stops in front of the cobble terrace
	for wx: float in [6.4, 11.1, 19.6]:
		var gy: float = w.ground_y(site(wx, 3.55), false, false) - floor_y
		_box(st, wx - 1.15, wx + 1.15, gy - 0.08, gy + 0.13, 3.44, 3.66, TIMBER_DARK, F_MATTE, 0.0)


static func _build_main_shells(st: SurfaceTool) -> void:
	# Main hall (recessed behind SW covered porch at x = 1.65..16.65, z = -45.0..-0.40)
	_box(st, 1.65, 16.65, -2.20, 4.00, -45.00, -0.40, WALL_CREAM, F_MATTE, 0.0)
	# Rear SW enclosed step-out (v12..v13: x = 1.16..1.65, z = -45.00..-41.30)
	_box(st, 1.16, 1.68, -2.20, 3.84, -45.00, -41.30, WALL_WARM, F_MATTE, 0.0)
	# Rear loading annex (v8..v11: x = 6.62..10.52, z = -48.20..-45.00)
	_box(st, 6.62, 10.52, -2.20, 3.52, -48.20, -45.00, WALL_WARM, F_MATTE, 0.0)

	# Front-right rental & mural wing (v2..v3: x = 16.65..21.85, z = -16.40..-0.35)
	_box(st, 16.65, 21.85, -2.20, 2.66, -16.40, -0.35, WALL_CREAM, F_MATTE, 0.0)
	# Sloped gable wedge closing the top of the front-right wing up to roof_y(x)
	_sloped_wall_z(st, 16.65, 21.85, 2.66, _roof_y(16.65), _roof_y(21.85), -0.35, 1.0, WALL_CREAM)
	_sloped_wall_z(st, 16.65, 21.85, 2.66, _roof_y(16.65), _roof_y(21.85), -16.40, -1.0, WALL_WARM)

	# Mid-east shed wing (v4..v5: x = 16.65..19.33, z = -29.00..-16.40)
	_box(st, 16.65, 19.33, -2.20, 3.30, -29.00, -16.40, WALL_WARM, F_MATTE, 0.0)
	_sloped_wall_z(st, 16.65, 19.33, 3.30, _roof_y(16.65), _roof_y(19.33), -29.00, -1.0, WALL_WARM)

	# Dark forest-green corner trim boards & wainscot base bands
	for cx: float in [1.65, 16.65]:
		_box(st, cx - 0.07, cx + 0.07, -0.05, 4.02, -0.46, -0.32, FOREST_GREEN, F_MATTE, 0.0)
	_box(st, 21.78, 21.92, -0.05, 2.72, -0.42, -0.28, FOREST_GREEN, F_MATTE, 0.0)
	_box(st, 21.78, 21.92, -0.05, 2.72, -16.46, -16.32, FOREST_GREEN, F_MATTE, 0.0)
	_box(st, 1.58, 1.72, -0.05, 3.96, -41.36, -41.22, FOREST_GREEN, F_MATTE, 0.0)


static func _build_roofs_and_timber(st: SurfaceTool) -> void:
	var z_front := 1.75
	var z_back := -45.35
	var x_left := -0.45
	var x_main_r := 16.72
	var thick := 0.14

	# Main white corrugated tin peaked gable roof (left slope x = -0.45..9.15, right slope x = 9.15..16.72)
	_roof_plane(st, x_left, RIDGE_X, z_back, z_front, thick, ROOF_WHITE, TIMBER_SOFFIT, F_METAL)
	_roof_plane(st, RIDGE_X, x_main_r, z_back, z_front, thick, ROOF_WHITE, TIMBER_SOFFIT, F_METAL)

	# Standing-seam / corrugated metal ribs down both main white tin roof slopes
	var n_ribs := 44
	for i in n_ribs:
		var rz := lerpf(z_back + 0.35, z_front - 0.35, float(i) / float(n_ribs - 1))
		_roof_rib(st, x_left + 0.08, RIDGE_X - 0.08, rz, ROOF_RIB)
		_roof_rib(st, RIDGE_X + 0.08, x_main_r - 0.08, rz, ROOF_RIB)

	# Crisp white-tin ridge cap running the full length of the building
	_box(st, RIDGE_X - 0.20, RIDGE_X + 0.20, RIDGE_Y + 0.02, RIDGE_Y + 0.18, z_back - 0.04, z_front + 0.04, ROOF_WHITE, F_METAL, 0.0)

	# Rooftop mechanical/ventilator monitor visible mid-roof in the county aerial
	_box(st, 8.20, 10.25, 5.55, 6.45, -22.5, -16.2, GABLE_TIN, F_METAL, 0.0)
	_box(st, 8.10, 10.35, 6.42, 6.56, -22.65, -16.05, ROOF_WHITE, F_METAL, 0.0)

	# Vintage metal pinnacle spire above front gable peak
	var spire_z := 1.38
	_beam(st, Vector3(RIDGE_X - 0.38, RIDGE_Y + 0.05, spire_z), Vector3(RIDGE_X, RIDGE_Y + 1.68, spire_z), 0.05, ROOF_RIB, F_METAL)
	_beam(st, Vector3(RIDGE_X + 0.38, RIDGE_Y + 0.05, spire_z), Vector3(RIDGE_X, RIDGE_Y + 1.68, spire_z), 0.05, ROOF_RIB, F_METAL)
	_beam(st, Vector3(RIDGE_X, RIDGE_Y + 0.05, spire_z - 0.28), Vector3(RIDGE_X, RIDGE_Y + 1.68, spire_z), 0.045, ROOF_RIB, F_METAL)
	_beam(st, Vector3(RIDGE_X, RIDGE_Y + 1.50, spire_z), Vector3(RIDGE_X, RIDGE_Y + 2.05, spire_z), 0.032, ROOF_RIB, F_METAL)

	# Front-right weathered tin shed roof (x = 16.65..22.15, z = -16.50..+1.52)
	_roof_plane(st, 16.65, 22.15, -16.50, 1.52, 0.12, ROOF_PATINA, TIMBER_SOFFIT, F_METAL)
	for i in 16:
		var rz := lerpf(-16.25, 1.25, float(i) / 15.0)
		_roof_rib(st, 16.70, 22.05, rz, ROOF_PATINA_RIB)

	# Mid-east weathered tin shed roof (x = 16.65..19.55, z = -29.10..-16.35)
	_roof_plane(st, 16.65, 19.55, -29.10, -16.35, 0.12, ROOF_PATINA, TIMBER_SOFFIT, F_METAL)
	for i in 11:
		var rz := lerpf(-28.85, -16.60, float(i) / 10.0)
		_roof_rib(st, 16.70, 19.45, rz, ROOF_PATINA_RIB)

	# Rear loading annex shed roof (x = 6.45..10.68, z = -48.35..-44.95)
	_box(st, 6.45, 10.68, 3.50, 3.74, -48.35, -44.95, ROOF_WHITE, F_METAL, 0.0)

	# White corrugated-metal front gable face & rear gable face closing the attic
	var g_base := 3.85
	_gable_tri(st, 1.15, RIDGE_X, 16.70, g_base, RIDGE_Y, 1.32, 1.0, GABLE_TIN)
	# Subtle vertical corrugation strips across the front gable tin triangle
	for i in 15:
		var gx := lerpf(2.2, 15.9, float(i) / 14.0)
		var gy_top := _roof_y(gx) - 0.08
		if gy_top > g_base + 0.18:
			_box(st, gx - 0.03, gx + 0.03, g_base + 0.02, gy_top, 1.31, 1.35, ROOF_RIB, F_METAL, 0.0)
	_gable_tri(st, 1.16, RIDGE_X, 16.65, 3.84, RIDGE_Y, -45.02, -1.0, WALL_WARM)

	# Prominent dark-green & warm timber fascia boards along front eaves, rakes & SW eave
	var y_eave_l := _roof_y(x_left)
	var y_eave_r := _roof_y(22.15)
	# Front sloping gable bargeboards (left & right rakes)
	_beam(st, Vector3(x_left - 0.05, y_eave_l - 0.04, z_front + 0.04), Vector3(RIDGE_X, RIDGE_Y + 0.04, z_front + 0.04), 0.24, FOREST_GREEN, F_MATTE)
	_beam(st, Vector3(RIDGE_X, RIDGE_Y + 0.04, z_front + 0.04), Vector3(22.18, y_eave_r - 0.04, 1.54), 0.24, FOREST_GREEN, F_MATTE)
	# Warm timber under-fascia shadow trim right beneath the green rake
	_beam(st, Vector3(x_left, y_eave_l - 0.18, z_front - 0.04), Vector3(RIDGE_X, RIDGE_Y - 0.12, z_front - 0.04), 0.16, TIMBER_WARM, F_MATTE)
	_beam(st, Vector3(RIDGE_X, RIDGE_Y - 0.12, z_front - 0.04), Vector3(22.12, y_eave_r - 0.18, 1.48), 0.16, TIMBER_WARM, F_MATTE)

	# Long SW porch fascia & timber eaves header beam (running 47m along Trail / Main St side)
	_box(st, x_left - 0.06, x_left + 0.08, y_eave_l - 0.22, y_eave_l + 0.06, z_back, z_front + 0.04, FOREST_GREEN, F_MATTE, 0.0)
	_box(st, -0.06, 0.18, 3.16, 3.44, -41.35, 1.38, TIMBER_DARK, F_MATTE, 0.0)
	# Right east wing eaves fascia
	_box(st, 22.08, 22.22, y_eave_r - 0.22, y_eave_r + 0.05, -16.50, 1.54, FOREST_GREEN, F_MATTE, 0.0)
	_box(st, 19.48, 19.62, _roof_y(19.55) - 0.20, _roof_y(19.55) + 0.05, -29.10, -16.35, FOREST_GREEN, F_MATTE, 0.0)

	# Exposed warm timber rafter tails all along the SW overhanging porch & front eaves
	for i in 36:
		var rz := lerpf(-41.0, 1.2, float(i) / 35.0)
		_beam(st, Vector3(x_left + 0.05, y_eave_l - 0.14, rz), Vector3(1.65, _roof_y(1.65) - 0.16, rz), 0.11, TIMBER_DARK, F_MATTE)
	# Exposed front porch rafters & horizontal timber soffit beams
	_box(st, 0.0, 16.70, 3.48, 3.68, 1.18, 1.42, TIMBER_DARK, F_MATTE, 0.0)
	for i in 12:
		var rx := lerpf(0.6, 16.2, float(i) / 11.0)
		_box(st, rx - 0.055, rx + 0.055, 3.54, 3.72, -0.40, 1.52, TIMBER_DARK, F_MATTE, 0.0)

	# Warm timber porch posts along the SW porch edge
	for pz: float in POSTS:
		_box(st, -0.02, 0.16, -0.02, 3.22, pz - 0.09, pz + 0.09, TIMBER_DARK, F_MATTE, 0.0)
		# Diagonal timber knee brace at post top
		_beam(st, Vector3(0.07, 2.75, pz), Vector3(0.55, 3.22, pz), 0.075, TIMBER_DARK, F_MATTE)
	# Subtle front porch ceiling soffit & warm glowing downlights
	_quad_ny(st, -0.10, 16.65, -0.40, 1.35, 3.55, TIMBER_SOFFIT, F_MATTE, 0.0)
	for lx: float in [2.6, 6.2, 9.6, 13.0, 19.2]:
		var ly := 3.52 if lx < 16.6 else _roof_y(lx) - 0.18
		_box(st, lx - 0.12, lx + 0.12, ly - 0.06, ly, 0.48, 0.72, LAMP_WARM, F_LAMP, 0.4)
	for lz: float in [-3.5, -9.5, -16.5, -24.5, -34.0]:
		_box(st, 0.65, 0.89, 3.52, 3.58, lz - 0.12, lz + 0.12, LAMP_WARM, F_LAMP, 0.6)


static func _build_front_storefront(st: SurfaceTool, root: Node3D) -> void:
	var heading_font := FONTS.face(FONTS.FRAUNCES, {"wght": 750})
	var body_font := FONTS.face(FONTS.SOURCE_SANS, {"wght": 700})

	# Golden Sunburst Medallion & "SUN RIFT" on the white tin front gable
	var sun_c := Vector3(RIDGE_X, 5.10, 1.37)
	# 12 alternating long & short golden sunbeams
	for i in 12:
		var a0 := float(i) * TAU / 12.0 - 0.13
		var a1 := float(i) * TAU / 12.0 + 0.13
		var r_in := 0.36
		var r_out := 0.82 if i % 2 == 0 else 0.62
		var p0 := sun_c + Vector3(cos(a0) * r_in, sin(a0) * r_in, 0.0)
		var p1 := sun_c + Vector3(cos(a1) * r_in, sin(a1) * r_in, 0.0)
		var tip := sun_c + Vector3(cos((a0 + a1) * 0.5) * r_out, sin((a0 + a1) * 0.5) * r_out, 0.01)
		_tri(st, p0, tip, p1, Vector3.BACK, SUN_GOLD, Vector2(F_MATTE / 16.0, 0.0))
	# Warm sunburst core disk
	_disk_z(st, sun_c + Vector3(0.0, 0.0, 0.02), 0.38, SUN_CORE)
	_label(root, "SUN", Vector3(RIDGE_X - 1.55, 4.92, 1.41), 0.0, 2.05, Color("4b4a42"), heading_font, SIGN_FAR, 4, Color("f2efe6"))
	_label(root, "RIFT", Vector3(RIDGE_X + 1.65, 4.92, 1.41), 0.0, 2.15, Color("4b4a42"), heading_font, SIGN_FAR, 4, Color("f2efe6"))

	# Long Forest-Green Hanging Signboard under front eaves
	# Sized strictly under the main gable (x = 2.0..16.2, y = 3.42..3.88) so both ends
	# clear the sloping gable rake beams with zero roof intersection.
	_box(st, 2.00, 16.20, 3.42, 3.88, 1.30, 1.44, FOREST_GREEN, F_MATTE, 0.0)
	_box(st, 1.96, 16.24, 3.86, 3.91, 1.29, 1.46, SIGN_CREAM, F_MATTE, 0.0)
	_box(st, 1.96, 16.24, 3.39, 3.44, 1.29, 1.46, SIGN_CREAM, F_MATTE, 0.0)
	_label(root, "BACKPACKING   •   CANOEING   •   CLIMBING", Vector3(9.10, 3.65, 1.47), 0.0, 12.6, SIGN_CREAM, body_font, SIGN_FAR, 3, GREEN_TRIM)

	# Main Front Frieze Signboard ("SUNRIFT ADVENTURES")
	_box(st, 1.72, 16.58, 2.84, 3.46, -0.44, -0.28, SIGN_CREAM, F_MATTE, 0.0)
	_box(st, 1.70, 16.60, 3.44, 3.51, -0.44, -0.24, GREEN_TRIM, F_MATTE, 0.0)
	_box(st, 1.70, 16.60, 2.80, 2.87, -0.44, -0.24, GREEN_TRIM, F_MATTE, 0.0)
	_label(root, "SUNRIFT  ADVENTURES", Vector3(9.15, 3.14, -0.25), 0.0, 11.4, Color("25221e"), heading_font, SIGN_FAR, 0, Color.BLACK)

	# Floor-to-Ceiling Glass Storefront Windows & Rustic Entry Door
	# Dark forest-green storefront surround & kickplate (x = 1.85..16.45, y = 0.0..2.84)
	_box(st, 1.80, 16.50, 0.0, 2.85, -0.44, -0.32, GREEN_TRIM, F_MATTE, 0.0)
	# Left showcase glass bays (x = 2.00..8.80, 3 wide panes behind upright kayaks)
	var left_bays := [2.00, 4.26, 6.53, 8.80]
	for i in 3:
		var bx0: float = left_bays[i] + 0.06
		var bx1: float = left_bays[i + 1] - 0.06
		_quad_pz(st, bx0, bx1, 0.24, 2.74, -0.30, GLASS_WARM, F_SHOP, 0.19 + float(i) * 0.17)
	# Right showcase glass bays (x = 10.45..16.30, 3 panes beside entry door)
	var right_bays := [10.45, 12.40, 14.35, 16.30]
	for i in 3:
		var bx0: float = right_bays[i] + 0.06
		var bx1: float = right_bays[i + 1] - 0.06
		_quad_pz(st, bx0, bx1, 0.24, 2.74, -0.30, GLASS_WARM, F_SHOP, 0.58 + float(i) * 0.15)
	# Crisp dark-green vertical mullions & horizontal transom rail
	for mx: float in [4.26, 6.53, 8.82, 10.43, 12.40, 14.35]:
		_box(st, mx - 0.05, mx + 0.05, 0.0, 2.84, -0.35, -0.26, GREEN_TRIM, F_MATTE, 0.0)
	_box(st, 1.85, 8.85, 2.18, 2.26, -0.35, -0.27, GREEN_TRIM, F_MATTE, 0.0)
	_box(st, 10.40, 16.45, 2.18, 2.26, -0.35, -0.27, GREEN_TRIM, F_MATTE, 0.0)
	# Warm rustic wooden main entry door (x = 8.95..10.30, y = 0.0..2.22)
	_box(st, 8.94, 10.31, 0.0, 2.24, -0.36, -0.26, TIMBER_WARM, F_MATTE, 0.0)
	_quad_pz(st, 9.10, 10.15, 1.05, 2.08, -0.25, GLASS_WARM, F_SHOP, 0.42)
	_box(st, 9.05, 10.20, 0.12, 0.94, -0.30, -0.24, TIMBER_DARK, F_MATTE, 0.0)
	# Brass door handle
	_box(st, 10.06, 10.14, 0.88, 1.22, -0.26, -0.18, SUN_GOLD, F_METAL, 0.0)
	# Dark green "QUALITY OUTDOOR EQUIPMENT" transom plaque over the door
	_box(st, 8.88, 10.38, 2.26, 2.80, -0.35, -0.24, FOREST_GREEN, F_MATTE, 0.0)
	_label(root, "QUALITY\nOUTDOOR\nEQUIPMENT", Vector3(9.63, 2.53, -0.21), 0.0, 0.96, SIGN_CREAM, body_font, SIGN_NEAR, 2, GREEN_TRIM, -16.0)


static func _build_sw_trail_facade(st: SurfaceTool, root: Node3D) -> void:
	var heading_font := FONTS.face(FONTS.FRAUNCES, {"wght": 750})
	var body_font := FONTS.face(FONTS.SOURCE_SANS, {"wght": 700})

	# Prominent SW Trail-Facing "SUNRIFT ADVENTURES" Yellow-Cream Signboard
	# Directly visible from North Main Street (look_sunrift) & Swamp Rabbit Trail (look_sunrift_trail)
	_box(st, 1.50, 1.66, 2.34, 2.94, -12.60, -0.85, SIGN_YELLOW, F_MATTE, 0.0)
	_box(st, 1.48, 1.66, 2.94, 3.24, -12.62, -0.83, FOREST_GREEN, F_MATTE, 0.0)
	_box(st, 1.47, 1.66, 2.30, 2.36, -12.62, -0.83, FOREST_GREEN, F_MATTE, 0.0)
	_label(root, "SUNRIFT ADVENTURES", Vector3(1.47, 2.63, -6.72), -PI * 0.5, 9.6, Color("8a4814"), heading_font, SIGN_FAR, 2, Color("3c2008"))
	_label(root, "QUALITY OUTDOOR EQUIPMENT  •  BACKPACKING  •  CANOEING", Vector3(1.45, 3.09, -6.72), -PI * 0.5, 10.0, SIGN_YELLOW, body_font, SIGN_NEAR, 2, GREEN_TRIM)

	# Five Large Multi-Pane Showcase Windows facing the Swamp Rabbit Trail
	_box(st, 1.56, 1.68, 0.58, 2.36, -12.55, -0.90, GREEN_TRIM, F_MATTE, 0.0)
	for i in 5:
		var wz0 := lerpf(-12.40, -1.05, float(i) / 5.0) + 0.09
		var wz1 := lerpf(-12.40, -1.05, float(i + 1) / 5.0) - 0.09
		_quad_nx(st, 1.54, 0.68, 2.26, wz0, wz1, GLASS_WARM, F_SHOP, 0.14 + float(i) * 0.16)
		# Crisp mid-pane muntin bar
		_box(st, 1.51, 1.58, 1.44, 1.51, wz0, wz1, SIGN_CREAM, F_MATTE, 0.0)
	# Cream timber wainscoting & sill beneath the SW showcase windows
	_box(st, 1.54, 1.68, 0.52, 0.62, -12.65, -0.80, SIGN_CREAM, F_MATTE, 0.0)
	_box(st, 1.58, 1.68, 0.0, 0.54, -12.65, -0.80, WALL_WARM, F_MATTE, 0.0)

	# Side Entry Porch Door & Bike Shop Bay (farther down SW porch, z = -22..-40)
	# Rustic side wooden steps & railing at z = -21.5..-23.5
	_box(st, 1.55, 1.68, 0.0, 2.24, -23.1, -21.7, TIMBER_WARM, F_MATTE, 0.0)
	_quad_nx(st, 1.53, 1.05, 2.08, -22.95, -21.85, GLASS_WARM, F_SHOP, 0.66)
	# Bike Shop windows & hanging sign
	for wz_c: float in [-26.8, -30.4, -36.8]:
		_box(st, 1.56, 1.68, 0.72, 2.26, wz_c - 1.18, wz_c + 1.18, GREEN_TRIM, F_MATTE, 0.0)
		_quad_nx(st, 1.54, 0.80, 2.18, wz_c - 1.10, wz_c + 1.10, GLASS_WARM, F_SHOP, 0.33)
	# Bike Shop entrance door
	_box(st, 1.55, 1.68, 0.0, 2.24, -34.2, -32.8, TIMBER_DARK, F_MATTE, 0.0)
	_quad_nx(st, 1.53, 1.08, 2.08, -34.05, -32.95, GLASS_WARM, F_SHOP, 0.52)
	# Hanging dark-green "BICYCLE SHOP" porch sign at z = -33.5
	_box(st, -0.05, 0.16, 2.42, 3.12, -34.75, -32.25, FOREST_GREEN, F_MATTE, 0.0)
	_box(st, -0.06, 0.17, 3.10, 3.15, -34.78, -32.22, SIGN_CREAM, F_MATTE, 0.0)
	_box(st, -0.06, 0.17, 2.39, 2.44, -34.78, -32.22, SIGN_CREAM, F_MATTE, 0.0)
	_label(root, "BICYCLE\nSHOP", Vector3(-0.08, 2.77, -33.5), -PI * 0.5, 1.45, SIGN_CREAM, body_font, SIGN_NEAR, 2, GREEN_TRIM, -16.0)


static func _build_east_wing_and_mural(st: SurfaceTool, root: Node3D) -> void:
	var body_font := FONTS.face(FONTS.SOURCE_SANS, {"wght": 700})

	# Front Rental Double Wooden Doors (x = 17.85..20.55, z = -0.35)
	_box(st, 17.75, 20.65, 0.0, 2.24, -0.40, -0.26, GREEN_TRIM, F_MATTE, 0.0)
	# Left & right warm cedar doors with upper glazed panes
	for dx0: float in [17.86, 19.24]:
		var dx1 := dx0 + 1.28
		_box(st, dx0, dx1, 0.02, 2.16, -0.35, -0.23, TIMBER_WARM, F_MATTE, 0.0)
		_box(st, dx0 + 0.10, dx1 - 0.10, 0.14, 0.96, -0.26, -0.20, TIMBER_DARK, F_MATTE, 0.0)
		_quad_pz(st, dx0 + 0.14, dx1 - 0.14, 1.08, 2.02, -0.22, GLASS_WARM, F_SHOP, 0.77)
	# Center astragal & brass pulls
	_box(st, 19.16, 19.24, 0.0, 2.18, -0.30, -0.20, TIMBER_DARK, F_MATTE, 0.0)
	_box(st, 18.96, 19.04, 0.92, 1.16, -0.22, -0.16, SUN_GOLD, F_METAL, 0.0)
	_box(st, 19.36, 19.44, 0.92, 1.16, -0.22, -0.16, SUN_GOLD, F_METAL, 0.0)
	# Header sign strip: "KAYAKS FOR RENT • CANOES FOR RENT"
	_box(st, 17.55, 20.85, 2.25, 2.48, -0.38, -0.24, FOREST_GREEN, F_MATTE, 0.0)
	_label(root, "KAYAKS FOR RENT  •  CANOES FOR RENT", Vector3(19.20, 2.365, -0.21), 0.0, 3.05, SIGN_CREAM, body_font, SIGN_NEAR, 2, GREEN_TRIM)

	# Stylized Low-Poly Blue Ridge Waterfall & River Mural (ENE wall, x = 21.85)
	var mx := 21.88
	var m_uv2 := Vector2(F_MATTE / 16.0, 0.0)
	# Misty Blue Ridge sky & warm sunlit forest backdrop (z = -9.6..-0.45, y = 0.05..2.52)
	_quad_px(st, mx, 0.05, 2.52, -9.60, -0.45, MURAL_MIST, F_MATTE, 0.0)
	# Distant Blue Ridge hills (sloped low-poly ridge triangles)
	_tri(st, Vector3(mx + 0.01, 1.05, -9.60), Vector3(mx + 0.01, 1.05, -4.20), Vector3(mx + 0.01, 2.30, -7.40), Vector3.RIGHT, MURAL_MOSS, m_uv2)
	_tri(st, Vector3(mx + 0.01, 1.05, -5.60), Vector3(mx + 0.01, 1.05, -0.45), Vector3(mx + 0.01, 2.22, -2.40), Vector3.RIGHT, MURAL_MOSS, m_uv2)
	# Midground evergreen pine banks framing the waterfall
	_quad_px(st, mx + 0.015, 0.72, 1.65, -9.60, -6.05, MURAL_PINE, F_MATTE, 0.0)
	_quad_px(st, mx + 0.015, 0.72, 1.58, -5.15, -0.45, MURAL_PINE, F_MATTE, 0.0)
	for pt: Array in [[-8.9, 2.15, 1.1], [-7.6, 2.32, 1.2], [-6.5, 2.05, 1.0], [-4.5, 2.12, 1.1], [-1.7, 2.24, 1.2], [-0.9, 1.98, 0.9]]:
		var pz: float = pt[0]
		var py: float = pt[1]
		var pw: float = pt[2] * 0.5
		_tri(st, Vector3(mx + 0.02, 1.25, pz - pw), Vector3(mx + 0.02, 1.25, pz + pw), Vector3(mx + 0.02, py, pz), Vector3.RIGHT, MURAL_PINE, m_uv2)
	# Cascading Blue Ridge waterfall & diagonal foaming creek
	_quad_px(st, mx + 0.025, 0.75, 2.05, -6.20, -5.05, MURAL_WATER, F_MATTE, 0.0)
	_quad_px(st, mx + 0.030, 0.80, 2.00, -5.92, -5.32, MURAL_FOAM, F_MATTE, 0.0)
	_quad_px(st, mx + 0.025, 0.12, 0.98, -9.55, -0.50, MURAL_WATER, F_MATTE, 0.0)
	_quad_px(st, mx + 0.030, 0.24, 0.82, -8.80, -1.10, MURAL_POOL, F_MATTE, 0.0)
	# Sparkling white rapid streaks
	for fz: float in [-8.1, -6.4, -5.5, -4.1, -2.5, -1.4]:
		_quad_px(st, mx + 0.035, 0.44, 0.55, fz - 0.52, fz + 0.48, MURAL_FOAM, F_MATTE, 0.0)
	# Faceted angular river boulders along the creek banks
	for rb: Array in [[-8.6, 0.12, 0.72, 1.25], [-6.6, 0.16, 0.68, 1.05], [-4.7, 0.12, 0.66, 1.15], [-1.5, 0.14, 0.76, 1.30]]:
		var rz: float = rb[0]
		var ry0: float = rb[1]
		var ry1: float = rb[2]
		var rw: float = rb[3] * 0.5
		_tri(st, Vector3(mx + 0.04, ry0, rz - rw), Vector3(mx + 0.04, ry0, rz + rw), Vector3(mx + 0.04, ry1, rz - rw * 0.15), Vector3.RIGHT, MURAL_ROCK, m_uv2)
		_tri(st, Vector3(mx + 0.04, ry0, rz + rw), Vector3(mx + 0.04, ry1 * 0.85, rz + rw * 0.45), Vector3(mx + 0.04, ry1, rz - rw * 0.15), Vector3.RIGHT, STONE_LIGHT, m_uv2)
	# Framed dark-wood showcase window set inside the mural wall
	_box(st, 21.82, 22.02, 0.72, 2.12, -3.95, -2.55, TIMBER_DARK, F_MATTE, 0.0)
	_quad_px(st, 22.03, 0.84, 2.00, -3.82, -2.68, GLASS_WARM, F_SHOP, 0.31)

	# Utility window & rear service door on the mid-east wing (x = 19.33)
	_box(st, 19.26, 19.42, 0.0, 2.18, -21.8, -20.5, TIMBER_DARK, F_MATTE, 0.0)
	_box(st, 19.28, 19.42, 1.05, 2.15, -26.5, -24.5, GREEN_TRIM, F_MATTE, 0.0)
	_quad_px(st, 19.43, 1.14, 2.06, -26.4, -24.6, GLASS_WARM, F_WIN, 0.44)


static func _build_kayaks_and_racks(st: SurfaceTool) -> void:
	# Upright kayaks and paddleboard by the shop windows
	# Leaning gently backward (~8 deg) against the storefront windows
	var lean_front := Basis(Vector3.RIGHT, -0.14)
	# 1. Magenta-purple touring kayak (x = 3.55)
	_kayak(st, Transform3D(lean_front * Basis(Vector3.UP, 0.08), Vector3(3.55, 1.48, 0.22)), 2.96, 0.72, 0.36, K_MAGENTA, K_COCKPIT, false)
	# 2. Deep violet-purple kayak (x = 5.00)
	_kayak(st, Transform3D(lean_front * Basis(Vector3.UP, -0.05), Vector3(5.00, 1.44, 0.22)), 2.88, 0.70, 0.35, K_PURPLE, K_COCKPIT, false)
	# 3. Tall bright Aqua / Teal Stand-Up Paddleboard (x = 6.55)
	_kayak(st, Transform3D(lean_front * Basis(Vector3.UP, 0.06), Vector3(6.55, 1.60, 0.24)), 3.16, 0.80, 0.16, K_AQUA, SIGN_CREAM, true)
	# 4. Vivid Lime-Green kayak right of the front door (x = 13.75)
	_kayak(st, Transform3D(lean_front * Basis(Vector3.UP, -0.10), Vector3(13.75, 1.40, 0.22)), 2.78, 0.68, 0.36, K_LIME, K_COCKPIT, false)
	# 5. Ocean-Blue / Teal kayak tucked beside the green one (x = 14.48)
	_kayak(st, Transform3D(lean_front * Basis(Vector3.UP, -0.22), Vector3(14.48, 1.34, 0.16)), 2.66, 0.64, 0.34, K_OCEAN, K_COCKPIT, false)
	# Small dark display cradles beneath the upright boats
	for kx: float in [3.55, 5.00, 6.55, 13.75, 14.48]:
		_box(st, kx - 0.26, kx + 0.26, 0.0, 0.10, 0.10, 0.48, CHARCOAL, F_MATTE, 0.0)

	# Horizontal Sunset-Orange Kayak mounted over the rental double doors
	var horiz_front := Basis(Vector3.BACK, PI * 0.5)
	_kayak(st, Transform3D(horiz_front, Vector3(19.20, 2.76, -0.06)), 2.95, 0.66, 0.34, K_ORANGE, K_COCKPIT, false)
	# Wall mount brackets holding the orange kayak
	for bx: float in [18.35, 20.05]:
		_box(st, bx - 0.04, bx + 0.04, 2.52, 2.86, -0.35, -0.04, CHARCOAL, F_METAL, 0.0)

	# Blue and yellow kayak projecting over the southwest eave
	var roof_k_xf := Transform3D(Basis(Vector3.BACK, -0.66) * Basis(Vector3.UP, 0.50), Vector3(0.35, 4.18, 0.90))
	_kayak(st, roof_k_xf, 2.68, 0.56, 0.30, K_OCEAN, K_YELLOW, false)

	# Covered SW Porch Horizontal Kayak & Canoe Rack (z = -18.8..-13.5, facing trail)
	# Timber rack uprights & cross-arms under the deep overhanging eaves
	for rz: float in [-18.2, -14.2]:
		_box(st, 0.42, 0.56, 0.0, 2.82, rz - 0.07, rz + 0.07, TIMBER_DARK, F_MATTE, 0.0)
		_box(st, 1.38, 1.52, 0.0, 2.82, rz - 0.07, rz + 0.07, TIMBER_DARK, F_MATTE, 0.0)
		for ry: float in [0.48, 1.08, 1.68, 2.28]:
			_box(st, 0.36, 1.54, ry - 0.04, ry + 0.04, rz - 0.06, rz + 0.06, TIMBER_WARM, F_MATTE, 0.0)
	# 4 stacked multicolored horizontal boats facing the Swamp Rabbit Trail
	var horiz_side := Basis(Vector3.RIGHT, PI * 0.5) * Basis(Vector3.UP, -PI * 0.5)
	_kayak(st, Transform3D(horiz_side, Vector3(0.90, 0.68, -16.2)), 3.85, 0.68, 0.36, K_OCEAN, K_COCKPIT, false)
	_kayak(st, Transform3D(horiz_side, Vector3(0.90, 1.28, -16.2)), 3.95, 0.70, 0.36, K_RED, K_COCKPIT, false)
	_kayak(st, Transform3D(horiz_side, Vector3(0.90, 1.88, -16.2)), 4.10, 0.72, 0.38, K_FOREST, K_COCKPIT, false)
	_kayak(st, Transform3D(horiz_side, Vector3(0.90, 2.48, -16.2)), 4.35, 0.78, 0.42, K_TAN, TIMBER_DARK, false)

	# Second Outdoor Boat Rack near the Bike Shop end (z = -31.8..-27.6)
	for rz: float in [-31.0, -28.4]:
		_box(st, 0.45, 0.57, 0.0, 1.75, rz - 0.06, rz + 0.06, TIMBER_DARK, F_MATTE, 0.0)
		_box(st, 1.25, 1.37, 0.0, 1.75, rz - 0.06, rz + 0.06, TIMBER_DARK, F_MATTE, 0.0)
		for ry: float in [0.55, 1.25]:
			_box(st, 0.40, 1.40, ry - 0.04, ry + 0.04, rz - 0.05, rz + 0.05, TIMBER_WARM, F_MATTE, 0.0)
	_kayak(st, Transform3D(horiz_side, Vector3(0.88, 0.76, -29.7)), 3.65, 0.66, 0.35, K_RED, K_COCKPIT, false)
	_kayak(st, Transform3D(horiz_side, Vector3(0.88, 1.46, -29.7)), 3.55, 0.66, 0.35, K_YELLOW, K_COCKPIT, false)


static func _build_rear_and_details(st: SurfaceTool) -> void:
	# Rear loading annex double utility doors (z = -48.20, facing -Z)
	_box(st, 7.65, 9.50, -0.10, 2.45, -48.26, -48.16, FOREST_GREEN, F_MATTE, 0.0)
	_box(st, 7.75, 9.40, -0.05, 2.36, -48.28, -48.20, TIMBER_DARK, F_MATTE, 0.0)
	# Simple high clerestory windows along the rear east wall (x = 16.65, z = -43..-30)
	for wz: float in [-32.5, -37.0, -41.5]:
		_box(st, 16.60, 16.72, 1.40, 2.60, wz - 1.10, wz + 1.10, GREEN_TRIM, F_MATTE, 0.0)
		_quad_px(st, 16.73, 1.48, 2.52, wz - 1.02, wz + 1.02, GLASS_WARM, F_WIN, 0.28)
	# Two rustic wooden bicycle-rack bars on the SW porch by the Bike Shop (z = -38.0..-36.0)
	for bx: float in [0.45, 0.95]:
		_box(st, bx - 0.03, bx + 0.03, 0.0, 0.72, -38.2, -38.14, CHARCOAL, F_METAL, 0.0)
		_box(st, bx - 0.03, bx + 0.03, 0.0, 0.72, -36.2, -36.14, CHARCOAL, F_METAL, 0.0)
		_box(st, bx - 0.03, bx + 0.03, 0.68, 0.74, -38.2, -36.14, CHARCOAL, F_METAL, 0.0)


# Procedural Low-Poly Geometry Primitives

## Tapered low-poly kayak or stand-up paddleboard hull.
## Local Y is bow-to-stern length (-L/2..+L/2), X is beam width, +Z is deck/cockpit side.
static func _kayak(st: SurfaceTool, xf: Transform3D, length: float, width: float, depth: float, hull_col: Color, accent_col: Color, is_sup: bool) -> void:
	const RINGS := 6 # 7 stations from -0.5 to +0.5
	const SIDES := 8
	var profile_w := [0.08, 0.62, 0.94, 1.0, 0.94, 0.60, 0.08] if not is_sup else [0.45, 0.88, 0.98, 1.0, 0.96, 0.80, 0.34]
	var profile_d := [0.22, 0.74, 0.98, 1.0, 0.98, 0.72, 0.22] if not is_sup else [0.55, 0.92, 1.0, 1.0, 1.0, 0.92, 0.55]
	var hw := width * 0.5
	var hd := depth * 0.5

	var rings: Array = []
	for r in RINGS + 1:
		var t := float(r) / float(RINGS)
		var ly := lerpf(-length * 0.5, length * 0.5, t)
		var rw: float = hw * profile_w[r]
		var rd: float = hd * profile_d[r]
		var ring := PackedVector3Array()
		for s in SIDES:
			var ang := float(s) * TAU / float(SIDES)
			# Slightly flatter deck (+Z) and V-keel hull (-Z)
			var lx := cos(ang) * rw
			var lz := sin(ang) * rd
			if lz < 0.0 and not is_sup:
				lz *= 1.12
			ring.append(xf * Vector3(lx, ly, lz))
		rings.append(ring)

	var uv2 := Vector2(F_METAL / 16.0, 0.0)
	for r in RINGS:
		var a: PackedVector3Array = rings[r]
		var b: PackedVector3Array = rings[r + 1]
		for s in SIDES:
			var sn := (s + 1) % SIDES
			var p0 := a[s]
			var p1 := a[sn]
			var p2 := b[sn]
			var p3 := b[s]
			var n := (p2 - p0).cross(p1 - p0).normalized()
			var col := hull_col
			if is_sup and (s == 1 or s == 2) and r >= 1 and r <= RINGS - 2:
				col = accent_col # Cream deck traction pad on SUP
			_emit_quad(st, p3, p2, p1, p0, n, col, F_METAL, 0.0)

	# Pointed bow & stern caps
	var bot_tip := xf * Vector3(0.0, -length * 0.52, 0.0)
	var top_tip := xf * Vector3(0.0, length * 0.52, 0.0)
	var first_ring: PackedVector3Array = rings[0]
	var last_ring: PackedVector3Array = rings[RINGS]
	for s in SIDES:
		var sn := (s + 1) % SIDES
		var nb := (first_ring[s] - bot_tip).cross(first_ring[sn] - bot_tip).normalized()
		_tri(st, bot_tip, first_ring[s], first_ring[sn], nb, hull_col, uv2)
		var nt := (last_ring[sn] - top_tip).cross(last_ring[s] - top_tip).normalized()
		_tri(st, top_tip, last_ring[sn], last_ring[s], nt, hull_col, uv2)

	# Dark oval cockpit coaming on kayaks (makes them read unmistakably as kayaks)
	if not is_sup:
		var coam_c := xf * Vector3(0.0, -length * 0.02, hd * 1.03)
		var coam_n := (xf.basis * Vector3.BACK).normalized()
		var cx_axis := xf.basis * Vector3.RIGHT * (width * 0.21)
		var cy_axis := xf.basis * Vector3.UP * (length * 0.145)
		var uv2_c := Vector2(F_MATTE / 16.0, 0.0)
		for s in 10:
			var a0 := float(s) * TAU / 10.0
			var a1 := float(s + 1) * TAU / 10.0
			var q0 := coam_c + cx_axis * cos(a0) + cy_axis * sin(a0)
			var q1 := coam_c + cx_axis * cos(a1) + cy_axis * sin(a1)
			_tri(st, coam_c, q1, q0, coam_n, accent_col, uv2_c)


static func _roof_plane(st: SurfaceTool, x0: float, x1: float, z0: float, z1: float, thick: float, top_col: Color, bot_col: Color, top_fin: float) -> void:
	var y0 := _roof_y(x0)
	var y1 := _roof_y(x1)
	var n_top := Vector3(y0 - y1, x1 - x0, 0.0).normalized()
	var n_bot := -n_top
	# Top roof skin
	_emit_quad(st, Vector3(x0, y0, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y0, z1), n_top, top_col, top_fin, 0.0)
	# Underside timber soffit skin
	_emit_quad(st, Vector3(x1, y1 - thick, z0), Vector3(x0, y0 - thick, z0), Vector3(x0, y0 - thick, z1), Vector3(x1, y1 - thick, z1), n_bot, bot_col, F_MATTE, 0.0)
	# Front & back fascia edge caps
	_emit_quad(st, Vector3(x0, y0, z1), Vector3(x1, y1, z1), Vector3(x1, y1 - thick, z1), Vector3(x0, y0 - thick, z1), Vector3.BACK, top_col, top_fin, 0.0)
	_emit_quad(st, Vector3(x1, y1, z0), Vector3(x0, y0, z0), Vector3(x0, y0 - thick, z0), Vector3(x1, y1 - thick, z0), Vector3.FORWARD, top_col, top_fin, 0.0)
	# Left & right eave edge caps
	_quad_nx(st, x0, y0 - thick, y0, z0, z1, top_col, top_fin, 0.0)
	_quad_px(st, x1, y1 - thick, y1, z0, z1, top_col, top_fin, 0.0)


static func _roof_rib(st: SurfaceTool, x0: float, x1: float, z: float, col: Color) -> void:
	var y0 := _roof_y(x0) + 0.025
	var y1 := _roof_y(x1) + 0.025
	var hw := 0.028
	var n := Vector3(y0 - y1, x1 - x0, 0.0).normalized()
	_emit_quad(st, Vector3(x0, y0, z - hw), Vector3(x1, y1, z - hw), Vector3(x1, y1, z + hw), Vector3(x0, y0, z + hw), n, col, F_METAL, 0.0)


static func _gable_tri(st: SurfaceTool, x_left: float, x_mid: float, x_right: float, y_base: float, y_tip: float, z: float, sign_z: float, col: Color) -> void:
	var n := Vector3(0.0, 0.0, sign_z)
	var uv2 := Vector2(F_MATTE / 16.0, 0.0)
	var a := Vector3(x_left, y_base, z)
	var b := Vector3(x_right, y_base, z)
	var c := Vector3(x_mid, y_tip, z)
	if sign_z > 0.0:
		_tri(st, a, c, b, n, col, uv2)
	else:
		_tri(st, a, b, c, n, col, uv2)


static func _sloped_wall_z(st: SurfaceTool, x0: float, x1: float, y_base: float, y0_top: float, y1_top: float, z: float, sign_z: float, col: Color) -> void:
	var n := Vector3(0.0, 0.0, sign_z)
	if sign_z > 0.0:
		_emit_quad(st, Vector3(x0, y0_top, z), Vector3(x1, y1_top, z), Vector3(x1, y_base, z), Vector3(x0, y_base, z), n, col, F_MATTE, 0.0)
	else:
		_emit_quad(st, Vector3(x1, y1_top, z), Vector3(x0, y0_top, z), Vector3(x0, y_base, z), Vector3(x1, y_base, z), n, col, F_MATTE, 0.0)


static func _disk_z(st: SurfaceTool, center: Vector3, r: float, col: Color) -> void:
	const N := 18
	var uv2 := Vector2(F_MATTE / 16.0, 0.0)
	for i in N:
		var a0 := float(i) * TAU / float(N)
		var a1 := float(i + 1) * TAU / float(N)
		_tri(st, center, center + Vector3(cos(a1) * r, sin(a1) * r, 0.0), center + Vector3(cos(a0) * r, sin(a0) * r, 0.0), Vector3.BACK, col, uv2)


static func _beam(st: SurfaceTool, a: Vector3, b: Vector3, width: float, col: Color, fin: float) -> void:
	var along := (b - a).normalized()
	var across := along.cross(Vector3.BACK)
	if across.length_squared() < 0.01:
		across = along.cross(Vector3.UP)
	across = across.normalized() * (width * 0.5)
	var up := along.cross(across).normalized() * (width * 0.5)
	_emit_quad(st, a - across - up, b - across - up, b + across - up, a + across - up, -up.normalized(), col, fin, 0.0)
	_emit_quad(st, a + across + up, b + across + up, b - across + up, a - across + up, up.normalized(), col, fin, 0.0)
	_emit_quad(st, a - across + up, b - across + up, b - across - up, a - across - up, -across.normalized(), col, fin, 0.0)
	_emit_quad(st, a + across - up, b + across - up, b + across + up, a + across + up, across.normalized(), col, fin, 0.0)


static func _box(st: SurfaceTool, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, col: Color, fin: float, seed: float) -> void:
	_quad_pz(st, x0, x1, y0, y1, z1, col, fin, seed)
	_quad_nz(st, x0, x1, y0, y1, z0, col, fin, seed)
	_quad_px(st, x1, y0, y1, z0, z1, col, fin, seed)
	_quad_nx(st, x0, y0, y1, z0, z1, col, fin, seed)
	_quad_py(st, x0, x1, z0, z1, y1, col, fin, seed)
	_quad_ny(st, x0, x1, z0, z1, y0, col, fin, seed)


static func _quad_pz(st: SurfaceTool, x0: float, x1: float, y0: float, y1: float, z: float, col: Color, fin: float, seed: float) -> void:
	_emit_quad(st, Vector3(x0, y1, z), Vector3(x1, y1, z), Vector3(x1, y0, z), Vector3(x0, y0, z), Vector3.BACK, col, fin, seed)


static func _quad_nz(st: SurfaceTool, x0: float, x1: float, y0: float, y1: float, z: float, col: Color, fin: float, seed: float) -> void:
	_emit_quad(st, Vector3(x1, y1, z), Vector3(x0, y1, z), Vector3(x0, y0, z), Vector3(x1, y0, z), Vector3.FORWARD, col, fin, seed)


static func _quad_px(st: SurfaceTool, x: float, y0: float, y1: float, z0: float, z1: float, col: Color, fin: float, seed: float) -> void:
	_emit_quad(st, Vector3(x, y1, z1), Vector3(x, y1, z0), Vector3(x, y0, z0), Vector3(x, y0, z1), Vector3.RIGHT, col, fin, seed)


static func _quad_nx(st: SurfaceTool, x: float, y0: float, y1: float, z0: float, z1: float, col: Color, fin: float, seed: float) -> void:
	_emit_quad(st, Vector3(x, y1, z0), Vector3(x, y1, z1), Vector3(x, y0, z1), Vector3(x, y0, z0), Vector3.LEFT, col, fin, seed)


static func _quad_py(st: SurfaceTool, x0: float, x1: float, z0: float, z1: float, y: float, col: Color, fin: float, seed: float) -> void:
	_emit_quad(st, Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1), Vector3.UP, col, fin, seed)


static func _quad_ny(st: SurfaceTool, x0: float, x1: float, z0: float, z1: float, y: float, col: Color, fin: float, seed: float) -> void:
	_emit_quad(st, Vector3(x0, y, z1), Vector3(x1, y, z1), Vector3(x1, y, z0), Vector3(x0, y, z0), Vector3.DOWN, col, fin, seed)


static func _emit_quad(st: SurfaceTool, tl: Vector3, tr: Vector3, br: Vector3, bl: Vector3, normal: Vector3, col: Color, fin: float, seed: float) -> void:
	var uv2 := Vector2(fin / 16.0, seed)
	st.set_color(col)
	st.set_normal(normal)
	st.set_uv2(uv2)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(tl)
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(tr)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(br)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(tl)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(br)
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(bl)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3, col: Color, uv2: Vector2) -> void:
	st.set_color(col)
	st.set_normal(normal)
	st.set_uv2(uv2)
	st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(a)
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(b)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(c)


static func _label(parent: Node3D, text: String, pos: Vector3, rot_y: float, width_m: float, col: Color, font: Font, far: float, outline := 4, outline_col := Color("181512"), line_gap := -8.0) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = font
	l.font_size = 96
	var widest := 1.0
	for line in text.split("\n"):
		widest = maxf(widest, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 96).x)
	l.pixel_size = width_m / widest
	l.modulate = col
	l.outline_modulate = outline_col
	l.outline_size = outline
	l.shaded = false
	l.double_sided = false
	l.line_spacing = line_gap
	l.position = pos
	l.rotation.y = rot_y
	l.visibility_range_end = far
	parent.add_child(l)
	return l
