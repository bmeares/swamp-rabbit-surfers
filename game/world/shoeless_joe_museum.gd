extends RefCounted
## Shoeless Joe Jackson Museum and Baseball Library
## (356 Field Street, West End, Greenville, SC — corner of Field St / District 356
##  & South Markley St, directly across Field Street from Fluor Field's Green Monster).
##
## Primary sources:
## - City of Greenville 2026 Pictometry orthophoto (shoeless_joe_museum_2026.jpg)
## - OSM footprint game/data/buildings.json [347] (14 vertices, centroid (-664.9, 470.6))
## - Official museum exterior photographs (shoelessjoejackson.org: Premier+087.JPG,
##   EXTERIOR+SJJ+MUSEUM+OCT+2013.jpg, DSC_0117.JPG)
## - SC Picture Project photography of SC Historical Marker 23-43 & front entry plaque
##
## Architectural note (primary-source verified):
## Built in 1940 by Joe and Katie Jackson at 119 E. Wilburn Ave, relocated to 356 Field St
## in 2006 (opened 2008), and shifted ~100 yds in July 2020 to the Field & S. Markley corner
## with a ~837 sq ft rear gift-shop & baseball-library annex (reopened June 2021).
## Historic north half: 1940 single-story Greenville red-brick bungalow, dark charcoal shingle
## cross-gable roof with signature nested double-gable east front bay, twin brick chimneys,
## recessed brick front porch with white curved barrel awning, black wrought-iron railings,
## white-striped aluminum window awnings, vintage "SHOELESS JOE JACKSON MUSEUM" wall medallion,
## SC Historical Marker 23-43, and front-lawn flagpole.
## South rear annex: matching red-brick & glass flat-roofed pavilion with white TPO membrane
## roof, dark metal parapet coping, illuminated library/gift-shop glazing, and curved west patio.
##
## Local right-handed frame aligned to the straight north/south walls of buildings.json [347]:
##   Local +X (ALONG) runs ENE parallel to Field Street (0.0 .. 13.65 m).
##   Local +Z (OUT)   runs SSE away from Field Street (0.0 .. 19.64 m).
##   Local -Z         faces NNW directly across District 356 toward Fluor Field's Green Monster.
##
## One joined opaque indexed SurfaceTool mesh using court_square.gdshader plus
## distance-culled Label3D signage and solid StaticBody3D collision.

const SHADER = preload("res://world/court_square.gdshader")
const FONTS = preload("res://ui/ui_fonts.gd")

const ORIGIN := Vector2(-673.665, 463.674)
const ALONG := Vector2(0.975133, -0.221621)
const OUT := Vector2(0.221621, 0.975133)
const FRAME := Basis(Vector3(ALONG.x, 0.0, ALONG.y), Vector3.UP, Vector3(OUT.x, 0.0, OUT.y))

# Exact vertex-mean centroid of game/data/buildings.json [347]
const FOOTPRINT_CENTER := Vector2(-664.9, 470.6)

const ARCH_RANGE := 620.0
const SIGN_FAR := 260.0
const SIGN_NEAR := 145.0
const SIGN_PLAQUE := 95.0

# Structural vertical levels (local Y relative to _floor_y(w) ~= 26.62 m world)
const BASE_Y := -1.80   # Deep brick foundation skirt (world ~24.82 m, >0.8 m below lowest SE lot)
const FLOOR_Y := 0.56   # Raised main floor & front porch stoop (4-5 brick steps above front yard)
const EAVE_Y := 3.45    # Historic 1940 bungalow eave line
const RIDGE_W := 5.42   # West side-gabled ridge height
const RIDGE_E := 5.58   # Main east cross-gable ridge height
const RIDGE_N := 4.90   # Nested front-east projecting gable ridge height

# court_square.gdshader finish IDs (UV2.x = finish / 16.0)
const F_MATTE := 0.0
const F_BRICK := 2.0
const F_STONE := 3.0
const F_WIN := 4.0
const F_SHOP := 5.0
const F_LAMP := 6.0
const F_METAL := 8.0
const F_BOOKS := 11.0

# Authentic 356 Field Street palette (sRGB vertex colors; court_square.gdshader squares to linear)
const BRICK_RED := Color("9e4b3a")        # 1940 Greenville red running-bond brick
const BRICK_DARK := Color("823b2d")       # Weathered foundation plinth & chimney brick
const BRICK_ANNEX := Color("944839")      # 2021 matching annex brick
const ROOF_SHINGLE := Color("3b3e42")     # Dark charcoal architectural shingles (2026 aerial)
const ROOF_RIDGE := Color("2e3135")       # Charcoal shingle ridge cap
const ROOF_WHITE := Color("edeae2")       # 2021 annex white TPO flat membrane roof
const TRIM_WHITE := Color("ebe7de")       # White fascia, rake boards, window sash, door & downspouts
const AWNING_WHITE := Color("ece9e0")     # White aluminum awning slat base
const AWNING_STRIPE := Color("c9c2b2")    # Subtle warm-tan/gray awning stripes
const STONE_TRIM := Color("d4cec2")       # Concrete porch cap, lintels & water-table band
const PATIO_STONE := Color("a8a49c")      # Curved bluestone/flagstone west patio
const WALK_CONCRETE := Color("cfc9be")    # Front concrete entry walkway
const STEEL_DARK := Color("25282c")       # Wrought-iron railings, parapet coping & awning frame
const STEEL_MID := Color("50565d")        # HVAC housings & window mullions
const SILVER_MARKER := Color("d5dae0")    # SC Historical Marker 23-43 cast aluminum
const GLASS_HOME := Color("8aa2b0")       # Residential 6-over-6 window pane tint
const GLASS_SHOP := Color("ffe4b5")       # Warm illuminated gift-shop showcase tint
const GLASS_LIB := Color("d6c3a4")        # Baseball library bookshelf window tint
const LAMP_WARM := Color("ffe098")        # Warm carriage-lantern & sconce glow

# Iconic signage, flag & landscaping accents
const BADGE_NAVY := Color("1f2c44")       # Vintage Shoeless Joe diamond badge backing
const BADGE_RED := Color("b82c2a")        # Vintage red circle medallion
const BADGE_CREAM := Color("f3ead6")      # Cream ribbon plaque
const BRASS_GOLD := Color("d4a848")       # Front entry portrait plaque & flagpole finial
const WOOD_BENCH := Color("966238")       # Classic ballpark wood bench slats
const MULCH_DARK := Color("4b382b")       # Landscaped planting bed mulch
const SHRUB_GREEN := Color("3f6438")      # Boxwood evergreen shrubs
const SHRUB_LIGHT := Color("567b44")      # Sunlit foliage highlights
const GRASS_PLUME := Color("c4a892")      # Ornamental front-yard pampas/muhly grass plumes
const FLAG_BLUE := Color("253f74")        # U.S. flag canton
const FLAG_RED := Color("b8302c")         # U.S. flag stripes

static var _mat: ShaderMaterial


static func _material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = SHADER
	return _mat


static func site(x: float, z: float) -> Vector2:
	return ORIGIN + ALONG * x + OUT * z


static func owns_footprint(c: Vector2) -> bool:
	return c.distance_squared_to(FOOTPRINT_CENTER) < 36.0


static func _floor_y(w) -> float:
	var y_nw: float = w.ground_y(site(0.0, 1.5), false, false)
	var y_front: float = w.ground_y(site(6.0, 0.5), false, false)
	var y_mid: float = w.ground_y(site(6.0, 10.0), false, false)
	return maxf(y_nw, maxf(y_front, y_mid)) + 0.04


static func _pose(w) -> Transform3D:
	return Transform3D(FRAME, Vector3(ORIGIN.x, _floor_y(w), ORIGIN.y))


## Tight parcel clearing ring keeping procedural trees & groundcover off the museum
## house, 2021 annex, front lawn, SC marker, and west patio while leaving District 356
## pavers (z <= -8.5), Field St / Markley St sidewalks, and .408 Jackson (x >= 19.7) untouched.
static func clearing() -> PackedVector2Array:
	return PackedVector2Array([
		site(-3.4, -4.1),
		site(14.6, -4.1),
		site(14.8, 21.0),
		site(3.4, 21.0),
		site(-0.8, 17.4),
		site(-3.4, 11.2),
	])


static func _solid(w, pose: Transform3D, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(x1 - x0, y1 - y0, z1 - z0)
	var center := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	w._collide(shape, pose.translated_local(center))


static func reserve(w) -> void:
	var pose := _pose(w)
	# Keep stray parked cars/props off the immediate museum frontage along Field St
	w._index_line([site(0.0, -4.0), site(12.2, -4.0)], 1.3)

	# 1. Historic 1940 red-brick house: west wing & east cross-gable wing
	_solid(w, pose, 0.0, 5.42, BASE_Y, RIDGE_W, 1.48, 7.56)
	_solid(w, pose, 5.40, 12.08, BASE_Y, RIDGE_E, 0.0, 9.12)
	# 2. Raised brick front entry stoop & steps
	_solid(w, pose, 5.45, 7.45, BASE_Y, FLOOR_Y, -0.05, 1.25)
	# 3. 2021 connector hyphen & rear gift-shop/library annex
	_solid(w, pose, 2.38, 10.98, BASE_Y, 4.18, 7.52, 12.48)
	_solid(w, pose, 4.62, 13.66, BASE_Y, 4.38, 12.44, 19.66)
	# 4. SC Historical Marker 23-43 & flagpole brick plinth
	_solid(w, pose, -2.05, -1.25, -0.6, 2.4, -1.65, -1.05)
	_solid(w, pose, 0.45, 1.35, -0.6, 0.8, -1.55, -0.65)


static func build(w) -> Node3D:
	var base_y := _floor_y(w)
	var root := Node3D.new()
	root.name = "ShoelessJoeMuseum"
	root.transform = Transform3D(FRAME, Vector3(ORIGIN.x, base_y, ORIGIN.y))
	w.add_child(root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	_build_historic_house(st)
	_build_historic_roofs_and_chimneys(st)
	_build_front_porch_and_awnings(st, w, base_y)
	_build_2021_annex(st)
	_build_grounds_and_props(st, w, base_y)

	st.index()
	var mi := MeshInstance3D.new()
	mi.name = "ShoelessJoeMuseum_mesh"
	mi.mesh = st.commit()
	mi.material_override = _material()
	mi.visibility_range_end = ARCH_RANGE
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)

	_build_signs(root, w, base_y)
	return root


static func _gy(w, base_y: float, x: float, z: float) -> float:
	return w.ground_y(site(x, z), false, false) - base_y


## Historic 1940 single-story red-brick bungalow walls, foundation plinth, water-table
## trim, multi-pane 6-over-6 windows, vintage wall medallion, and house burgee flag.
static func _build_historic_house(st: SurfaceTool) -> void:
	# Deep red-brick foundation plinth anchored solidly below lowest lot grade
	_box(st, -0.04, 5.44, BASE_Y, FLOOR_Y, 1.46, 7.58, BRICK_DARK, F_BRICK, 0.12)
	_box(st, 5.38, 12.10, BASE_Y, FLOOR_Y, 1.16, 9.14, BRICK_DARK, F_BRICK, 0.18)
	_box(st, 7.42, 12.10, BASE_Y, FLOOR_Y, -0.04, 1.24, BRICK_DARK, F_BRICK, 0.24)
	# Subtle limestone water-table band between foundation plinth and main walls
	_box(st, -0.06, 5.46, FLOOR_Y - 0.04, FLOOR_Y + 0.04, 1.44, 7.60, STONE_TRIM, F_STONE, 0.05)
	_box(st, 5.36, 12.12, FLOOR_Y - 0.04, FLOOR_Y + 0.04, 1.14, 9.16, STONE_TRIM, F_STONE, 0.08)
	_box(st, 7.40, 12.12, FLOOR_Y - 0.04, FLOOR_Y + 0.04, -0.06, 1.22, STONE_TRIM, F_STONE, 0.10)

	# Main red-brick exterior masonry shells (FLOOR_Y .. EAVE_Y)
	# 1. West main side-gabled wing (x=0.00..5.40, z=1.50..7.55)
	_box(st, 0.00, 5.42, FLOOR_Y, EAVE_Y, 1.50, 7.55, BRICK_RED, F_BRICK, 0.30)
	# 2. East main cross-gabled wing (x=5.40..12.06, z=1.20..9.10)
	_box(st, 5.40, 12.06, FLOOR_Y, EAVE_Y, 1.20, 9.10, BRICK_RED, F_BRICK, 0.35)
	# 3. Projecting front-east nested gable bay (x=7.45..12.06, z=0.00..1.24)
	_box(st, 7.45, 12.06, FLOOR_Y, EAVE_Y, 0.00, 1.24, BRICK_RED, F_BRICK, 0.40)

	# White corner aluminum downspouts (authentic crisp bungalow vertical accent)
	for dp: Vector2 in [Vector2(-0.04, 1.48), Vector2(12.10, -0.02), Vector2(12.10, 9.12)]:
		_box(st, dp.x - 0.045, dp.x + 0.045, BASE_Y + 0.8, EAVE_Y + 0.02, dp.y - 0.045, dp.y + 0.045, TRIM_WHITE, F_METAL, 0.0)

	# --- FRONT (NORTH, -Z) WINDOWS FACING FIELD ST / FLUOR FIELD ---
	# Single 6-over-6 window (west end of front wing)
	_window_nz(st, 0.48, 1.62, 1.22, 2.68, 1.50, 0.32)
	# Paired double 6-over-6 window (center-west front wing)
	_window_nz(st, 3.34, 5.04, 1.22, 2.68, 1.50, 0.58)
	# Paired double 6-over-6 window on projecting east front-gable bay
	_window_nz(st, 8.92, 10.68, 1.22, 2.68, 0.00, 0.44)

	# --- ICONIC VINTAGE "SHOELESS JOE JACKSON MUSEUM" FRONT WALL MEDALLION ---
	# Mounted on red brick between the two front windows (verified in Premier+087.JPG)
	var mx := 2.48
	var my := 2.08
	var mz := 1.46
	# Dark navy baseball-diamond plaque backing (rotated square = 2 triangles)
	var d_top := Vector3(mx, my + 0.66, mz)
	var d_r := Vector3(mx + 0.54, my, mz)
	var d_bot := Vector3(mx, my - 0.66, mz)
	var d_l := Vector3(mx - 0.54, my, mz)
	_emit_quad(st, d_top, d_l, d_bot, d_r, Vector3.FORWARD, BADGE_NAVY, F_MATTE, 0.0)
	# Crimson circular emblem disk (12-gon) slightly proud of the navy diamond
	_disc_nz(st, mx, my + 0.02, mz - 0.02, 0.42, 12, BADGE_RED, F_MATTE)
	# Cream white inner ring highlight & bottom "MUSEUM" ribbon bar
	_box(st, mx - 0.40, mx + 0.40, my - 0.86, my - 0.64, mz - 0.025, mz + 0.01, BADGE_CREAM, F_MATTE, 0.0)

	# --- SIDE & REAR WINDOWS + WEST WALL SEPIA TRIBUTE FRAME ---
	# West gable end (x=0.00, facing South Markley St)
	_window_nx(st, 0.00, 1.22, 2.68, 2.40, 3.55, 0.66)
	# Framed Shoeless Joe sepia mural/display panel on west brick wall (verified in DSC_0117.JPG)
	_box(st, -0.06, 0.01, 1.15, 2.65, 5.05, 6.25, STEEL_DARK, F_METAL, 0.0)
	_quad_nx(st, -0.065, 1.24, 2.56, 5.14, 6.16, Color("c4a47e"), F_MATTE, 0.0)

	# East facade of historic house (x=12.06, facing pedestrian ramp & .408 Jackson)
	_window_px(st, 12.06, 1.22, 2.68, 2.15, 3.30, 0.25)
	_window_px(st, 12.06, 1.22, 2.68, 5.45, 6.70, 0.72)

	# Angled museum house burgee flag beside the projecting east bay window (Premier+087.JPG)
	_beam(st, Vector3(11.35, 1.85, -0.02), Vector3(11.90, 2.55, -0.95), 0.032, TRIM_WHITE, F_METAL)
	var n_bf := Vector3(-0.88, 0.16, -0.44).normalized()
	_emit_quad(st, Vector3(11.88, 2.52, -0.92), Vector3(11.66, 2.24, -0.54),
		Vector3(11.58, 1.72, -0.58), Vector3(11.80, 1.98, -0.96), n_bf, BADGE_CREAM, F_MATTE, 0.0)
	_emit_quad(st, Vector3(11.80, 2.28, -0.84), Vector3(11.67, 2.12, -0.64),
		Vector3(11.63, 1.88, -0.66), Vector3(11.75, 2.02, -0.86), n_bf, BADGE_RED, F_MATTE, 0.0)


## Cross-gable & nested front double-gable dark charcoal shingle roofs, red-brick gable
## triangles, white fascia/rake trims, attic vents, and twin authentic brick chimneys.
static func _build_historic_roofs_and_chimneys(st: SurfaceTool) -> void:
	# 1. WEST SIDE-GABLED ROOF (ridge runs E-W at z=4.525, y=RIDGE_W=5.42)
	# Extends cleanly into east cross-gable roof at x=8.55 (strictly beneath east roof plane)
	_gable_roof_x(st, -0.36, 8.55, 1.12, 7.93, 4.525, EAVE_Y - 0.14, RIDGE_W, 0.14)
	# West red-brick gable triangle at x=0.00 + white gable rake trim + louver vent
	_gable_tri_nx(st, 0.00, 1.50, 7.55, 4.525, EAVE_Y, RIDGE_W - 0.04, BRICK_RED, F_BRICK)
	_gable_rake_x(st, -0.34, 1.12, 7.93, 4.525, EAVE_Y - 0.14, RIDGE_W)
	_box(st, -0.05, 0.02, 4.10, 4.78, 4.28, 4.77, TRIM_WHITE, F_MATTE, 0.0)

	# 2. MAIN EAST CROSS-GABLE ROOF (ridge runs N-S at x=8.73, y=RIDGE_E=5.58, z=0.85..9.46)
	_gable_roof_z(st, 5.04, 12.42, 8.73, 0.85, 9.46, EAVE_Y - 0.14, RIDGE_E, 0.14)
	# Front brick gable triangle of main east gable (at z=1.20) + crisp white rake trim
	_gable_tri_nz(st, 1.20, 5.40, 12.06, 8.73, EAVE_Y, RIDGE_E - 0.04, BRICK_RED, F_BRICK)
	_gable_rake_z(st, 0.86, 5.04, 12.42, 8.73, EAVE_Y - 0.14, RIDGE_E)
	# Rear south brick gable triangle at z=9.10 + white rake trim
	_gable_tri_pz(st, 9.10, 5.40, 12.06, 8.73, EAVE_Y, RIDGE_E - 0.04, BRICK_RED, F_BRICK)
	_gable_rake_z(st, 9.44, 5.04, 12.42, 8.73, EAVE_Y - 0.14, RIDGE_E)
	# Triangular white gable attic vent under main front gable peak
	_box(st, 8.38, 9.08, 4.65, 5.02, 1.15, 1.22, TRIM_WHITE, F_MATTE, 0.0)

	# 3. PROJECTING NESTED FRONT-EAST GABLE (x=7.45..12.06, z=0.00, ridge x=9.755, y=RIDGE_N=4.90)
	# Shares the exact east eave line with main cross-gable; east slope runs z=-0.36..0.85
	# (edge-to-edge with main roof, zero z-fighting!) while west slope tucks back to z=1.80.
	_nested_front_gable(st)
	# Front red-brick gable triangle at z=0.00 + white rake trim + louvered attic vent
	_gable_tri_nz(st, 0.00, 7.45, 12.06, 9.755, EAVE_Y, RIDGE_N - 0.04, BRICK_RED, F_BRICK)
	_gable_rake_z(st, -0.34, 7.12, 12.42, 9.755, EAVE_Y - 0.14, RIDGE_N)
	_box(st, 9.45, 10.06, 4.05, 4.42, -0.05, 0.02, TRIM_WHITE, F_MATTE, 0.0)

	# Crisp white horizontal fascia/gutter bands along eaves
	_box(st, -0.38, 5.42, EAVE_Y - 0.24, EAVE_Y - 0.04, 1.08, 1.22, TRIM_WHITE, F_MATTE, 0.0)
	_box(st, -0.38, 5.42, EAVE_Y - 0.24, EAVE_Y - 0.04, 7.82, 7.96, TRIM_WHITE, F_MATTE, 0.0)
	_box(st, 12.34, 12.46, EAVE_Y - 0.24, EAVE_Y - 0.04, -0.38, 9.48, TRIM_WHITE, F_MATTE, 0.0)

	# 4. TWIN AUTHENTIC RED-BRICK CHIMNEYS (exact positions from 2026 aerial & Premier+087.JPG)
	# Chimney A: Tall prominent west front-slope brick chimney
	_chimney(st, 1.28, 1.96, 2.66, 3.34, 4.10, 6.38)
	# Chimney B: Central ridge brick chimney
	_chimney(st, 5.18, 5.82, 4.32, 4.96, 4.80, 6.18)


static func _nested_front_gable(st: SurfaceTool) -> void:
	var x0 := 7.12
	var x1 := 12.42
	var xm := 9.755
	var z_front := -0.36
	var z_join_e := 0.85
	var z_join_w := 1.80
	var ye := EAVE_Y - 0.14
	var yr := RIDGE_N
	var thick := 0.14

	# East slope (z = -0.36 .. 0.85, coplanar edge-to-edge with main east roof slope)
	var ne := Vector3(yr - ye, x1 - xm, 0.0).normalized()
	_emit_quad(st, Vector3(xm, yr, z_join_e), Vector3(xm, yr, z_front),
		Vector3(x1, ye, z_front), Vector3(x1, ye, z_join_e), ne, ROOF_SHINGLE, F_MATTE, 0.0)
	_emit_quad(st, Vector3(x1, ye - thick, z_join_e), Vector3(x1, ye - thick, z_front),
		Vector3(xm, yr - thick, z_front), Vector3(xm, yr - thick, z_join_e), -ne, TRIM_WHITE, F_MATTE, 0.0)

	# West slope (z = -0.36 .. 1.80, terminates cleanly inside main east gable wall/slope)
	var nw := Vector3(-(yr - ye), xm - x0, 0.0).normalized()
	_emit_quad(st, Vector3(xm, yr, z_front), Vector3(xm, yr, z_join_w),
		Vector3(x0, ye, z_join_w), Vector3(x0, ye, z_front), nw, ROOF_SHINGLE, F_MATTE, 0.0)
	_emit_quad(st, Vector3(x0, ye - thick, z_front), Vector3(x0, ye - thick, z_join_w),
		Vector3(xm, yr - thick, z_join_w), Vector3(xm, yr - thick, z_front), -nw, TRIM_WHITE, F_MATTE, 0.0)

	# Ridge cap bar
	_box(st, xm - 0.11, xm + 0.11, yr - 0.03, yr + 0.06, z_front - 0.02, z_join_e + 0.05, ROOF_RIDGE, F_MATTE, 0.0)


static func _chimney(st: SurfaceTool, x0: float, x1: float, z0: float, z1: float, y0: float, y1: float) -> void:
	_box(st, x0, x1, y0, y1, z0, z1, BRICK_DARK, F_BRICK, 0.55)
	# Corbeled brick cap course
	_box(st, x0 - 0.06, x1 + 0.06, y1 - 0.16, y1 + 0.02, z0 - 0.06, z1 + 0.06, BRICK_RED, F_BRICK, 0.62)
	# Concrete chimney crown & dark flue pot
	_box(st, x0 - 0.04, x1 + 0.04, y1 + 0.02, y1 + 0.08, z0 - 0.04, z1 + 0.04, STONE_TRIM, F_STONE, 0.0)
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	_box(st, cx - 0.14, cx + 0.14, y1 + 0.08, y1 + 0.24, cz - 0.14, cz + 0.14, STEEL_DARK, F_MATTE, 0.0)


## Front entry brick stoop, ground-conforming brick steps, black wrought-iron railings,
## white paneled door with brass biographical plaque, curved white-striped barrel awning,
## and the three iconic sloped white-striped aluminum window awnings.
static func _build_front_porch_and_awnings(st: SurfaceTool, w, base_y: float) -> void:
	# --- RECESSED FRONT ENTRY PORCH (x = 5.45 .. 7.45, z = 0.00 .. 1.24) ---
	# Solid red-brick stoop with concrete tread cap
	_box(st, 5.45, 7.45, BASE_Y, FLOOR_Y - 0.06, 0.00, 1.24, BRICK_DARK, F_BRICK, 0.22)
	_box(st, 5.41, 7.49, FLOOR_Y - 0.06, FLOOR_Y + 0.02, -0.04, 1.24, STONE_TRIM, F_STONE, 0.0)

	# 4 risers (3 crisp protruding brick steps) descending cleanly onto front walkway at z=-0.98
	var g_foot := _gy(w, base_y, 6.45, -1.05) + 0.055
	var risers := 4
	var rise := (FLOOR_Y - g_foot) / float(risers)
	for i in range(risers - 1):
		var sy_top := FLOOR_Y - rise * float(i + 1)
		var sz1 := -0.02 - float(i) * 0.32
		var sz0 := sz1 - 0.34
		_box(st, 5.65, 7.25, g_foot - 0.45, sy_top, sz0, sz1, BRICK_RED, F_BRICK, 0.25 + float(i) * 0.05)
		_box(st, 5.63, 7.27, sy_top - 0.035, sy_top + 0.01, sz0 - 0.02, sz1 + 0.01, STONE_TRIM, F_STONE, 0.0)

	# Black wrought-iron porch balustrade & sloped stair handrails (verified in Premier+087.JPG)
	# Porch west railing (x=5.50, z=0.02..1.18)
	_box(st, 5.47, 5.53, FLOOR_Y + 0.86, FLOOR_Y + 0.92, 0.00, 1.18, STEEL_DARK, F_METAL, 0.0)
	_box(st, 5.48, 5.52, FLOOR_Y + 0.14, FLOOR_Y + 0.18, 0.00, 1.18, STEEL_DARK, F_METAL, 0.0)
	for pz: float in [0.02, 0.40, 0.78, 1.14]:
		_box(st, 5.48, 5.52, FLOOR_Y, FLOOR_Y + 0.90, pz - 0.02, pz + 0.02, STEEL_DARK, F_METAL, 0.0)
	# Twin sloped stair handrails flanking the brick steps
	for rx: float in [5.68, 7.22]:
		_beam(st, Vector3(rx, FLOOR_Y + 0.90, 0.00), Vector3(rx, g_foot + 0.90, -1.04), 0.042, STEEL_DARK, F_METAL)
		_beam(st, Vector3(rx, FLOOR_Y + 0.20, 0.00), Vector3(rx, g_foot + 0.20, -1.04), 0.028, STEEL_DARK, F_METAL)
		_box(st, rx - 0.025, rx + 0.025, FLOOR_Y, FLOOR_Y + 0.92, -0.025, 0.025, STEEL_DARK, F_METAL, 0.0)
		_box(st, rx - 0.025, rx + 0.025, g_foot - 0.15, g_foot + 0.92, -1.06, -1.01, STEEL_DARK, F_METAL, 0.0)

	# Classic white paneled front entry door + white casing + brass handle
	_box(st, 5.88, 7.02, FLOOR_Y + 0.02, 2.74, 1.14, 1.22, TRIM_WHITE, F_MATTE, 0.0)
	_box(st, 5.98, 6.92, FLOOR_Y + 0.04, 2.64, 1.12, 1.16, AWNING_WHITE, F_MATTE, 0.0)
	# Upper glazed door lite + brass handle
	_quad_nz(st, 6.14, 6.76, 1.88, 2.50, 1.115, GLASS_HOME, F_WIN, 0.82)
	_box(st, 6.78, 6.84, 1.48, 1.62, 1.09, 1.13, BRASS_GOLD, F_METAL, 0.0)
	# Black-and-gold Shoeless Joe biographical portrait plaque on brick pier beside door
	_box(st, 7.06, 7.36, 1.56, 2.02, 1.16, 1.21, STEEL_DARK, F_METAL, 0.0)
	_quad_nz(st, 7.08, 7.34, 1.58, 2.00, 1.155, BRASS_GOLD, F_METAL, 0.0)
	# Warm black carriage lantern beside the entry door
	_box(st, 5.62, 5.76, 2.18, 2.48, 1.06, 1.20, STEEL_DARK, F_METAL, 0.0)
	_box(st, 5.64, 5.74, 2.23, 2.42, 1.05, 1.17, LAMP_WARM, F_LAMP, 0.0)

	# --- SIGNATURE CURVED WHITE-STRIPED BARREL PORCH AWNING (x=5.52..7.45, z=-0.16..1.20) ---
	# 5-segment curved arch matching the exact white porch canopy on Premier+087.JPG & 2026 aerial!
	var aw_x0 := 5.52
	var aw_x1 := 7.45
	var aw_z0 := -0.16
	var aw_z1 := 1.22
	var segs := 5
	for i in segs:
		var t0 := float(i) / float(segs)
		var t1 := float(i + 1) / float(segs)
		var z_a := lerpf(aw_z1, aw_z0, t0)
		var z_b := lerpf(aw_z1, aw_z0, t1)
		var y_a := 3.08 - 0.36 * t0 * t0
		var y_b := 3.08 - 0.36 * t1 * t1
		var n_top := Vector3(0.0, z_a - z_b, y_b - y_a).normalized()
		var col := AWNING_WHITE if (i % 2 == 0) else AWNING_STRIPE
		_emit_quad(st, Vector3(aw_x1, y_a, z_a), Vector3(aw_x0, y_a, z_a),
			Vector3(aw_x0, y_b, z_b), Vector3(aw_x1, y_b, z_b), n_top, col, F_METAL, 0.0)
	# Front scalloped valance & decorative side cheek trim
	_box(st, aw_x0, aw_x1, 2.52, 2.74, aw_z0 - 0.02, aw_z0 + 0.03, AWNING_WHITE, F_METAL, 0.0)
	_box(st, aw_x0 - 0.02, aw_x0 + 0.03, 2.54, 2.90, aw_z0, aw_z1, AWNING_STRIPE, F_METAL, 0.0)
	# Subtle warm porch soffit downlight underneath
	_box(st, 6.32, 6.58, 2.94, 3.00, 0.45, 0.72, LAMP_WARM, F_LAMP, 0.0)

	# --- THREE SIGNATURE SLOPED WHITE-AND-TAN-STRIPED ALUMINUM WINDOW AWNINGS ---
	_window_awning_nz(st, 0.38, 1.72, 1.50, 2.80, 2.26, 0.62)  # West single window
	_window_awning_nz(st, 3.24, 5.14, 1.50, 2.80, 2.26, 0.62)  # Center-west double window
	_window_awning_nz(st, 8.82, 10.78, 0.00, 2.80, 2.26, 0.62) # Projecting east gable window


static func _window_awning_nz(st: SurfaceTool, x0: float, x1: float, z_wall: float, y_top: float, y_bot: float, depth: float) -> void:
	var z_out := z_wall - depth
	var n_top := Vector3(0.0, depth, -(y_top - y_bot)).normalized()
	# Alternating white/cream striped aluminum roof panels
	var stripes := maxi(3, int((x1 - x0) / 0.34))
	var sw := (x1 - x0) / float(stripes)
	for i in stripes:
		var sx0 := x0 + sw * float(i)
		var sx1 := sx0 + sw
		var col := AWNING_WHITE if (i % 2 == 0) else AWNING_STRIPE
		_emit_quad(st, Vector3(sx1, y_top, z_wall), Vector3(sx0, y_top, z_wall),
			Vector3(sx0, y_bot, z_out), Vector3(sx1, y_bot, z_out), n_top, col, F_METAL, 0.0)
	# Crisp front valance edge & triangular side cheek fins
	_box(st, x0, x1, y_bot - 0.14, y_bot + 0.02, z_out - 0.02, z_out + 0.02, AWNING_WHITE, F_METAL, 0.0)
	var uv2 := Vector2(F_METAL / 16.0, 0.0)
	_tri(st, Vector3(x0, y_top, z_wall), Vector3(x0, y_bot, z_wall), Vector3(x0, y_bot, z_out), Vector3.LEFT, AWNING_STRIPE, uv2)
	_tri(st, Vector3(x1, y_top, z_wall), Vector3(x1, y_bot, z_out), Vector3(x1, y_bot, z_wall), Vector3.RIGHT, AWNING_STRIPE, uv2)


## 2020-2021 ~837 sq ft rear gift-shop & baseball-library annex (matching the exact south
## footprint vertices of buildings.json [347] and the 2026 Pictometry orthophoto).
static func _build_2021_annex(st: SurfaceTool) -> void:
	# --- A. CONNECTOR HYPHEN (x=2.40..10.95, z=7.55..10.62; narrows x=4.63..10.95, z=10.62..12.46) ---
	_box(st, 2.40, 10.96, BASE_Y, 4.10, 7.52, 10.62, BRICK_ANNEX, F_BRICK, 0.45)
	_box(st, 4.63, 10.96, BASE_Y, 4.10, 10.58, 12.48, BRICK_ANNEX, F_BRICK, 0.48)
	# White TPO flat roof membrane recessed inside dark metal parapet coping
	_quad_py(st, 2.58, 10.78, 7.66, 10.48, 3.92, ROOF_WHITE, F_MATTE, 0.0)
	_quad_py(st, 4.80, 10.78, 10.48, 12.46, 3.92, ROOF_WHITE, F_MATTE, 0.0)
	_box(st, 2.36, 11.00, 4.06, 4.18, 7.50, 7.68, STEEL_DARK, F_METAL, 0.0)
	_box(st, 2.36, 2.56, 4.06, 4.18, 7.50, 10.66, STEEL_DARK, F_METAL, 0.0)
	_box(st, 2.36, 4.78, 4.06, 4.18, 10.48, 10.66, STEEL_DARK, F_METAL, 0.0)
	_box(st, 10.80, 11.00, 4.06, 4.18, 9.05, 12.50, STEEL_DARK, F_METAL, 0.0)

	# --- B. MAIN REAR GIFT-SHOP & LIBRARY PAVILION (x=4.63..13.65, z=12.46..19.64) ---
	_box(st, 4.63, 13.65, BASE_Y, FLOOR_Y, 12.46, 19.64, BRICK_DARK, F_BRICK, 0.52)
	_box(st, 4.60, 13.68, FLOOR_Y - 0.04, FLOOR_Y + 0.05, 12.43, 19.67, STONE_TRIM, F_STONE, 0.0)
	_box(st, 4.63, 13.65, FLOOR_Y, 4.30, 12.46, 19.64, BRICK_ANNEX, F_BRICK, 0.56)
	# White TPO flat roof membrane + crisp charcoal perimeter parapet coping
	_quad_py(st, 4.82, 13.46, 12.64, 19.46, 4.10, ROOF_WHITE, F_MATTE, 0.0)
	_box(st, 4.58, 13.70, 4.26, 4.40, 12.42, 12.64, STEEL_DARK, F_METAL, 0.0)
	_box(st, 4.58, 13.70, 4.26, 4.40, 19.46, 19.68, STEEL_DARK, F_METAL, 0.0)
	_box(st, 4.58, 4.82, 4.26, 4.40, 12.42, 19.68, STEEL_DARK, F_METAL, 0.0)
	_box(st, 13.46, 13.70, 4.26, 4.40, 12.42, 19.68, STEEL_DARK, F_METAL, 0.0)

	# Twin low-profile rooftop HVAC units matching the exact pair on 2026 Pictometry aerial
	_box(st, 8.25, 9.55, 4.10, 4.72, 14.35, 15.40, STEEL_MID, F_METAL, 0.0)
	_box(st, 9.65, 10.95, 4.10, 4.66, 17.05, 18.00, STEEL_MID, F_METAL, 0.0)

	# --- CONTEMPORARY GIFT-SHOP & BASEBALL-LIBRARY DISPLAY GLAZING ---
	# West patio facade (x=4.63): large warm gift-shop showcase & baseball-library bookshelf bay
	_quad_nx(st, 4.59, 0.90, 3.30, 13.25, 15.90, GLASS_SHOP, F_SHOP, 0.35)
	_quad_nx(st, 4.59, 0.90, 3.30, 16.35, 18.85, GLASS_LIB, F_BOOKS, 0.42)
	_box(st, 4.50, 4.66, 3.30, 3.44, 13.10, 19.00, STEEL_DARK, F_METAL, 0.0)
	_box(st, 4.52, 4.66, 0.78, 0.90, 13.10, 19.00, STONE_TRIM, F_STONE, 0.0)
	# Hyphen west library window (x=2.40, z=8.10..10.10)
	_quad_nx(st, 2.36, 1.05, 3.10, 8.15, 10.05, GLASS_LIB, F_BOOKS, 0.65)
	_box(st, 2.30, 2.42, 3.10, 3.22, 8.05, 10.15, STEEL_DARK, F_METAL, 0.0)

	# South facade (z=19.64, facing Vardry St / S Markley corner)
	# Covered garden/staff entry canopy + display window (clearly visible on 2026 aerial!)
	_quad_pz(st, 5.45, 7.65, 1.05, 3.20, 19.68, GLASS_SHOP, F_SHOP, 0.55)
	_box(st, 5.35, 7.75, 3.20, 3.34, 19.62, 19.76, STEEL_DARK, F_METAL, 0.0)
	# Small projecting flat steel canopy & brick step landing on south annex wall
	_box(st, 8.45, 10.55, 3.08, 3.24, 19.62, 20.65, STEEL_DARK, F_METAL, 0.0)
	_quad_pz(st, 8.95, 10.05, 0.62, 2.85, 19.67, GLASS_HOME, F_WIN, 0.74)
	_box(st, 8.60, 10.40, BASE_Y, FLOOR_Y - 0.12, 19.64, 20.52, BRICK_DARK, F_BRICK, 0.60)
	_box(st, 8.56, 10.44, FLOOR_Y - 0.12, FLOOR_Y - 0.04, 19.64, 20.56, STONE_TRIM, F_STONE, 0.0)
	# Subtle warm exterior wall sconce beside south door
	_box(st, 10.22, 10.36, 2.15, 2.42, 19.64, 19.76, LAMP_WARM, F_LAMP, 0.0)

	# East annex facade (x=13.65, facing pedestrian walkway beside .408 Jackson)
	_quad_px(st, 13.69, 1.15, 3.10, 13.55, 15.65, GLASS_LIB, F_BOOKS, 0.28)
	_quad_px(st, 13.69, 1.15, 3.10, 16.55, 18.65, GLASS_HOME, F_WIN, 0.62)
	_box(st, 13.64, 13.76, 3.10, 3.22, 13.45, 18.75, STEEL_DARK, F_METAL, 0.0)


## Ground-conforming front walkway, curved west bluestone patio, SC Historical Marker 23-43,
## front-lawn flagpole, museum hours board, classic ballpark bench, and landscaped shrubs.
static func _build_grounds_and_props(st: SurfaceTool, w, base_y: float) -> void:
	# 1. CONCRETE FRONT ENTRY WALKWAY (x=5.55..7.35, z=-4.15..-0.96; >4.3 m clear of Field St pavers!)
	var w_segs := 3
	for i in w_segs:
		var z0 := lerpf(-4.15, -0.96, float(i) / float(w_segs))
		var z1 := lerpf(-4.15, -0.96, float(i + 1) / float(w_segs))
		var gy_m := _gy(w, base_y, 6.45, (z0 + z1) * 0.5)
		_box(st, 5.55, 7.35, gy_m - 0.35, gy_m + 0.055, z0, z1 + 0.02, WALK_CONCRETE, F_STONE, 0.05 * float(i))

	# 2. CURVED BLUESTONE WEST PATIO (matching exact 2026 aerial patio outside annex west wall)
	var p_bands := [
		[2.20, 4.66, 10.65, 13.40],
		[1.85, 4.66, 13.40, 16.60],
		[2.30, 4.66, 16.60, 18.80],
		[3.10, 4.66, 18.80, 19.65],
	]
	for b in p_bands:
		var gy_p := _gy(w, base_y, (b[0] + b[1]) * 0.5, (b[2] + b[3]) * 0.5)
		_box(st, b[0], b[1], gy_p - 0.45, gy_p + 0.07, b[2], b[3], PATIO_STONE, F_STONE, 0.14)
		# Crisp low stone border edging along the curved west perimeter
		_box(st, b[0] - 0.14, b[0] + 0.04, gy_p - 0.45, gy_p + 0.11, b[2], b[3], STONE_TRIM, F_STONE, 0.22)

	# 3. OFFICIAL SOUTH CAROLINA HISTORICAL MARKER 23-43 ("SHOELESS JOE" JACKSON HOUSE)
	# Positioned at the prominent Field St & S Markley St corner (x=-1.65, z=-1.35)
	var mx := -1.65
	var mz := -1.35
	var gy_m := _gy(w, base_y, mx, mz)
	# Square granite/concrete base pad & fluted cast-aluminum post
	_box(st, mx - 0.42, mx + 0.42, gy_m - 0.40, gy_m + 0.09, mz - 0.42, mz + 0.42, STONE_TRIM, F_STONE, 0.0)
	_box(st, mx - 0.065, mx + 0.065, gy_m + 0.08, gy_m + 1.56, mz - 0.065, mz + 0.065, SILVER_MARKER, F_METAL, 0.0)
	# Iconic cast-aluminum SC marker tablet: black outer border + bright silver-aluminum face
	_box(st, mx - 0.50, mx + 0.50, gy_m + 1.54, gy_m + 2.74, mz - 0.055, mz + 0.055, STEEL_DARK, F_METAL, 0.0)
	_box(st, mx - 0.43, mx + 0.43, gy_m + 1.61, gy_m + 2.67, mz - 0.065, mz + 0.065, SILVER_MARKER, F_METAL, 0.0)
	# Triangular SC Palmetto crest crown atop marker
	_box(st, mx - 0.24, mx + 0.24, gy_m + 2.72, gy_m + 2.94, mz - 0.06, mz + 0.06, STEEL_DARK, F_METAL, 0.0)
	_box(st, mx - 0.18, mx + 0.18, gy_m + 2.74, gy_m + 2.90, mz - 0.07, mz + 0.07, SILVER_MARKER, F_METAL, 0.0)

	# 4. FRONT-LAWN FLAGPOLE ON RED-BRICK BASE PLINTH (Premier+087.JPG, right/west of front windows)
	var fx := 0.90
	var fz := -1.10
	var gy_f := _gy(w, base_y, fx, fz)
	_box(st, fx - 0.42, fx + 0.42, gy_f - 0.45, gy_f + 0.22, fz - 0.42, fz + 0.42, BRICK_RED, F_BRICK, 0.18)
	_box(st, fx - 0.45, fx + 0.45, gy_f + 0.22, gy_f + 0.28, fz - 0.45, fz + 0.45, STONE_TRIM, F_STONE, 0.0)
	# Slender white aluminum pole + gold finial orb
	_box(st, fx - 0.055, fx + 0.055, gy_f + 0.26, gy_f + 6.95, fz - 0.055, fz + 0.055, TRIM_WHITE, F_METAL, 0.0)
	_box(st, fx - 0.09, fx + 0.09, gy_f + 6.95, gy_f + 7.13, fz - 0.09, fz + 0.09, BRASS_GOLD, F_METAL, 0.0)
	# Gently unfurled U.S. flag flying toward Field St / east breeze
	var fy_top := gy_f + 6.84
	var fy_bot := gy_f + 5.94
	var n_fl := Vector3(-0.20, 0.0, -0.98).normalized()
	_emit_quad(st, Vector3(fx + 0.66, fy_top - 0.04, fz - 0.14), Vector3(fx + 0.06, fy_top, fz),
		Vector3(fx + 0.06, fy_top - 0.46, fz), Vector3(fx + 0.66, fy_top - 0.50, fz - 0.14), n_fl, FLAG_BLUE, F_MATTE, 0.0)
	_emit_quad(st, Vector3(fx + 1.56, fy_top - 0.10, fz - 0.30), Vector3(fx + 0.66, fy_top - 0.04, fz - 0.14),
		Vector3(fx + 0.66, fy_bot - 0.04, fz - 0.14), Vector3(fx + 1.56, fy_bot - 0.08, fz - 0.30), n_fl, FLAG_RED, F_MATTE, 0.0)
	_emit_quad(st, Vector3(fx + 0.66, fy_top - 0.50, fz - 0.14), Vector3(fx + 0.06, fy_top - 0.46, fz),
		Vector3(fx + 0.06, fy_bot, fz), Vector3(fx + 0.66, fy_bot - 0.04, fz - 0.14), n_fl, FLAG_RED, F_MATTE, 0.0)
	# Crisp white horizontal stripe bands across flag
	_emit_quad(st, Vector3(fx + 1.55, fy_top - 0.30, fz - 0.31), Vector3(fx + 0.66, fy_top - 0.24, fz - 0.15),
		Vector3(fx + 0.66, fy_top - 0.36, fz - 0.15), Vector3(fx + 1.55, fy_top - 0.42, fz - 0.31), n_fl, TRIM_WHITE, F_MATTE, 0.0)
	_emit_quad(st, Vector3(fx + 1.55, fy_bot + 0.18, fz - 0.31), Vector3(fx + 0.06, fy_bot + 0.26, fz - 0.01),
		Vector3(fx + 0.06, fy_bot + 0.14, fz - 0.01), Vector3(fx + 1.55, fy_bot + 0.06, fz - 0.31), n_fl, TRIM_WHITE, F_MATTE, 0.0)

	# 5. MUSEUM HOURS YARD SIGN BOARD (Premier+087.JPG, between flagpole & front walkway)
	var hx := 2.80
	var hz := -0.55
	var gy_h := _gy(w, base_y, hx, hz)
	_box(st, hx - 0.46, hx - 0.40, gy_h - 0.30, gy_h + 1.05, hz - 0.03, hz + 0.03, STEEL_DARK, F_METAL, 0.0)
	_box(st, hx + 0.40, hx + 0.46, gy_h - 0.30, gy_h + 1.05, hz - 0.03, hz + 0.03, STEEL_DARK, F_METAL, 0.0)
	_box(st, hx - 0.48, hx + 0.48, gy_h + 0.42, gy_h + 1.02, hz - 0.04, hz + 0.04, TRIM_WHITE, F_MATTE, 0.0)

	# 6. CLASSIC BALLPARK WOOD-AND-IRON BENCH (on west patio facing S. Markley St)
	_bench_nx(st, 2.85, _gy(w, base_y, 2.85, 15.0) + 0.07, 15.0)

	# 7. MANICURED MULCH BEDS, BOXWOOD SHRUBS & ORNAMENTAL PLUME GRASSES
	# Foundation planting bed along front west wing & curved west side yard (2026 aerial)
	var gy_fb := _gy(w, base_y, 2.5, 0.5)
	_box(st, -0.35, 5.40, gy_fb - 0.35, gy_fb + 0.04, -0.45, 1.52, MULCH_DARK, F_MATTE, 0.0)
	var gy_eb := _gy(w, base_y, 9.7, -0.6)
	_box(st, 7.45, 12.20, gy_eb - 0.35, gy_eb + 0.04, -1.20, 0.02, MULCH_DARK, F_MATTE, 0.0)
	# Ornamental grasses & clipped boxwoods matching Premier+087.JPG & 2026 aerial
	for sh: Array in [
		[4.65, 0.20, 0.62, 0.92, GRASS_PLUME],   # Tall front ornamental grass plume (left of sign)
		[1.55, 0.15, 0.58, 0.78, GRASS_PLUME],   # Pink muhly / plume grass near flagpole
		[3.15, 0.55, 0.44, 0.52, SHRUB_GREEN],   # Boxwood under front medallion
		[8.20, -0.55, 0.42, 0.48, SHRUB_LIGHT],  # Boxwood beside east porch steps
		[11.35, -0.55, 0.48, 0.62, SHRUB_GREEN], # Corner evergreen shrub (NE corner)
		[-0.90, 2.25, 0.52, 0.68, SHRUB_GREEN],  # West corner shrubs along Markley St bed
		[-1.10, 4.95, 0.46, 0.56, SHRUB_LIGHT],
		[-0.95, 7.60, 0.48, 0.58, SHRUB_GREEN],
		[0.65, 10.90, 0.44, 0.52, SHRUB_LIGHT],
		[1.40, 17.85, 0.46, 0.54, SHRUB_GREEN],
		[6.45, 20.15, 0.42, 0.50, SHRUB_LIGHT],  # South annex shrubs flanking entry
		[11.75, 20.15, 0.46, 0.56, SHRUB_GREEN],
	]:
		var gy_s := _gy(w, base_y, sh[0], sh[1])
		_shrub(st, sh[0], gy_s + 0.02, sh[1], sh[2], sh[3], sh[4])


static func _bench_nx(st: SurfaceTool, cx: float, y: float, cz: float) -> void:
	# Seat slats & backrest slats facing west (-X) toward South Markley Street
	_box(st, cx - 0.24, cx + 0.24, y + 0.42, y + 0.48, cz - 0.92, cz + 0.92, WOOD_BENCH, F_MATTE, 0.0)
	_box(st, cx + 0.16, cx + 0.24, y + 0.52, y + 0.92, cz - 0.92, cz + 0.92, WOOD_BENCH, F_MATTE, 0.0)
	# Twin black wrought-iron leg frames & armrests
	for lz: float in [cz - 0.80, cz + 0.80]:
		_box(st, cx - 0.24, cx + 0.24, y, y + 0.44, lz - 0.04, lz + 0.04, STEEL_DARK, F_METAL, 0.0)
		_box(st, cx - 0.24, cx + 0.24, y + 0.60, y + 0.66, lz - 0.04, lz + 0.04, STEEL_DARK, F_METAL, 0.0)
		_box(st, cx - 0.24, cx - 0.18, y + 0.44, y + 0.64, lz - 0.04, lz + 0.04, STEEL_DARK, F_METAL, 0.0)


static func _shrub(st: SurfaceTool, cx: float, y0: float, cz: float, r: float, h: float, col: Color) -> void:
	# Lean 8-triangle faceted evergreen dome/plume (super crisp, tiny tri count!)
	var ym := y0 + h * 0.45
	var yt := y0 + h
	var p0 := Vector3(cx - r, ym, cz)
	var p1 := Vector3(cx, ym, cz - r)
	var p2 := Vector3(cx + r, ym, cz)
	var p3 := Vector3(cx, ym, cz + r)
	var top := Vector3(cx, yt, cz)
	var bot := Vector3(cx, y0, cz)
	var uv2 := Vector2(F_MATTE / 16.0, 0.0)
	var dark := col.darkened(0.22)
	var pts := [p0, p1, p2, p3]
	for i in 4:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[(i + 1) % 4]
		var nu := (b - top).cross(a - top).normalized()
		var nd := (a - bot).cross(b - bot).normalized()
		_tri(st, top, a, b, nu, col, uv2)
		_tri(st, bot, b, a, nd, dark, uv2)


static func _build_signs(root: Node3D, w, base_y: float) -> void:
	var heading: Font = FONTS.heading()
	var caps: Font = FONTS.caps()
	var body: Font = FONTS.bold()

	# 1. Primary iconic front wall medallion text (facing -Z toward District 356 & Fluor Field!)
	_label(root, "SHOELESS", Vector3(2.48, 2.42, 1.41), PI, 0.72, Color("fff8eb"), caps, SIGN_FAR, 5, Color("141a28"))
	_label(root, "JOE", Vector3(2.48, 2.11, 1.41), PI, 0.68, Color("fff8eb"), heading, SIGN_FAR, 6, Color("141a28"))
	_label(root, "JACKSON", Vector3(2.48, 1.80, 1.41), PI, 0.70, Color("fff8eb"), caps, SIGN_FAR, 5, Color("141a28"))
	_label(root, "MUSEUM", Vector3(2.48, 1.33, 1.41), PI, 0.66, Color("1a263c"), body, SIGN_NEAR, 2, Color("f3ead6"))

	# 2. Prominent front-entry canopy & fascia title (crisp readability across District 356)
	_label(root, "SHOELESS JOE JACKSON MUSEUM", Vector3(6.48, 2.63, -0.20), PI, 1.88, Color("1b273d"), caps, SIGN_FAR, 3, Color("f5efe2"))
	_label(root, "356", Vector3(6.45, 2.79, 1.11), PI, 0.36, Color("1b2434"), body, SIGN_NEAR, 2, Color("f5efe2"))

	# 3. Museum hours yard board (facing Field St)
	var gy_h := _gy(w, base_y, 2.80, -0.55)
	_label(root, "SHOELESS JOE JACKSON\nMUSEUM & LIBRARY\n356 FIELD STREET", Vector3(2.80, gy_h + 0.72, -0.60), PI, 0.86, Color("1e2228"), body, SIGN_PLAQUE, 1, Color("f2ece0"))

	# 4. Official SC Historical Marker 23-43 (front & back faces!)
	var gy_m := _gy(w, base_y, -1.65, -1.35)
	_label(root, "23 - 43\n\"SHOELESS JOE\"\nJACKSON HOUSE\nBUILT 1940 • .356 AVG", Vector3(-1.65, gy_m + 2.15, -1.43), PI, 0.78, Color("181a1d"), body, SIGN_PLAQUE, 1, Color("d8dde2"))
	_label(root, "23 - 43\n\"SHOELESS JOE\"\nJACKSON HOUSE\nMOVED TO 356 FIELD ST", Vector3(-1.65, gy_m + 2.15, -1.27), 0.0, 0.78, Color("181a1d"), body, SIGN_PLAQUE, 1, Color("d8dde2"))

	# 5. 2021 Annex / Baseball Library corner signage (visible along S Markley & Vardry Sts)
	_label(root, "BASEBALL LIBRARY & GIFT SHOP", Vector3(4.56, 3.78, 16.05), -PI * 0.5, 4.6, Color("f6efe2"), caps, SIGN_NEAR, 5, Color("1d1c1a"))
	_label(root, "356 FIELD ST", Vector3(9.50, 3.74, 19.70), 0.0, 2.4, Color("f6efe2"), caps, SIGN_NEAR, 5, Color("1d1c1a"))


# --- WINDOW & GABLE GEOMETRY HELPERS ----------------------------------------------------------

static func _window_nz(st: SurfaceTool, x0: float, x1: float, y0: float, y1: float, z: float, seed: float) -> void:
	_box(st, x0 - 0.07, x1 + 0.07, y0 - 0.08, y0 + 0.02, z - 0.07, z + 0.02, STONE_TRIM, F_STONE, 0.0)
	_box(st, x0 - 0.06, x1 + 0.06, y0, y1 + 0.06, z - 0.03, z + 0.02, TRIM_WHITE, F_MATTE, 0.0)
	_quad_nz(st, x0, x1, y0 + 0.04, y1, z - 0.035, GLASS_HOME, F_WIN, seed)


static func _window_nx(st: SurfaceTool, x: float, y0: float, y1: float, z0: float, z1: float, seed: float) -> void:
	_box(st, x - 0.07, x + 0.02, y0 - 0.08, y0 + 0.02, z0 - 0.07, z1 + 0.07, STONE_TRIM, F_STONE, 0.0)
	_box(st, x - 0.03, x + 0.02, y0, y1 + 0.06, z0 - 0.06, z1 + 0.06, TRIM_WHITE, F_MATTE, 0.0)
	_quad_nx(st, x - 0.035, y0 + 0.04, y1, z0, z1, GLASS_HOME, F_WIN, seed)


static func _window_px(st: SurfaceTool, x: float, y0: float, y1: float, z0: float, z1: float, seed: float) -> void:
	_box(st, x - 0.02, x + 0.07, y0 - 0.08, y0 + 0.02, z0 - 0.07, z1 + 0.07, STONE_TRIM, F_STONE, 0.0)
	_box(st, x - 0.02, x + 0.03, y0, y1 + 0.06, z0 - 0.06, z1 + 0.06, TRIM_WHITE, F_MATTE, 0.0)
	_quad_px(st, x + 0.035, y0 + 0.04, y1, z0, z1, GLASS_HOME, F_WIN, seed)


static func _gable_roof_x(st: SurfaceTool, x0: float, x1: float, z0: float, z1: float, zm: float, ye: float, yr: float, thick: float) -> void:
	var n_n := Vector3(0.0, zm - z0, -(yr - ye)).normalized()
	var n_s := Vector3(0.0, z1 - zm, yr - ye).normalized()
	# North slope (-Z, facing Field St)
	_emit_quad(st, Vector3(x1, yr, zm), Vector3(x0, yr, zm), Vector3(x0, ye, z0), Vector3(x1, ye, z0), n_n, ROOF_SHINGLE, F_MATTE, 0.0)
	_emit_quad(st, Vector3(x1, ye - thick, z0), Vector3(x0, ye - thick, z0), Vector3(x0, yr - thick, zm), Vector3(x1, yr - thick, zm), -n_n, TRIM_WHITE, F_MATTE, 0.0)
	# South slope (+Z)
	_emit_quad(st, Vector3(x0, yr, zm), Vector3(x1, yr, zm), Vector3(x1, ye, z1), Vector3(x0, ye, z1), n_s, ROOF_SHINGLE, F_MATTE, 0.0)
	_emit_quad(st, Vector3(x0, ye - thick, z1), Vector3(x1, ye - thick, z1), Vector3(x1, yr - thick, zm), Vector3(x0, yr - thick, zm), -n_s, TRIM_WHITE, F_MATTE, 0.0)
	# Ridge cap
	_box(st, x0 - 0.02, x1, yr - 0.03, yr + 0.06, zm - 0.11, zm + 0.11, ROOF_RIDGE, F_MATTE, 0.0)


static func _gable_roof_z(st: SurfaceTool, x0: float, x1: float, xm: float, z0: float, z1: float, ye: float, yr: float, thick: float) -> void:
	var n_w := Vector3(-(yr - ye), xm - x0, 0.0).normalized()
	var n_e := Vector3(yr - ye, x1 - xm, 0.0).normalized()
	# West slope (-X)
	_emit_quad(st, Vector3(xm, yr, z0), Vector3(xm, yr, z1), Vector3(x0, ye, z1), Vector3(x0, ye, z0), n_w, ROOF_SHINGLE, F_MATTE, 0.0)
	_emit_quad(st, Vector3(x0, ye - thick, z0), Vector3(x0, ye - thick, z1), Vector3(xm, yr - thick, z1), Vector3(xm, yr - thick, z0), -n_w, TRIM_WHITE, F_MATTE, 0.0)
	# East slope (+X)
	_emit_quad(st, Vector3(xm, yr, z1), Vector3(xm, yr, z0), Vector3(x1, ye, z0), Vector3(x1, ye, z1), n_e, ROOF_SHINGLE, F_MATTE, 0.0)
	_emit_quad(st, Vector3(x1, ye - thick, z1), Vector3(x1, ye - thick, z0), Vector3(xm, yr - thick, z0), Vector3(xm, yr - thick, z1), -n_e, TRIM_WHITE, F_MATTE, 0.0)
	# Ridge cap
	_box(st, xm - 0.11, xm + 0.11, yr - 0.03, yr + 0.06, z0 - 0.02, z1 + 0.02, ROOF_RIDGE, F_MATTE, 0.0)


static func _gable_tri_nx(st: SurfaceTool, x: float, z0: float, z1: float, zm: float, y0: float, y_top: float, col: Color, fin: float) -> void:
	_tri(st, Vector3(x, y_top, zm), Vector3(x, y0, z1), Vector3(x, y0, z0), Vector3.LEFT, col, Vector2(fin / 16.0, 0.35))


static func _gable_tri_nz(st: SurfaceTool, z: float, x0: float, x1: float, xm: float, y0: float, y_top: float, col: Color, fin: float) -> void:
	_tri(st, Vector3(xm, y_top, z), Vector3(x0, y0, z), Vector3(x1, y0, z), Vector3.FORWARD, col, Vector2(fin / 16.0, 0.40))


static func _gable_tri_pz(st: SurfaceTool, z: float, x0: float, x1: float, xm: float, y0: float, y_top: float, col: Color, fin: float) -> void:
	_tri(st, Vector3(xm, y_top, z), Vector3(x1, y0, z), Vector3(x0, y0, z), Vector3.BACK, col, Vector2(fin / 16.0, 0.45))


static func _gable_rake_x(st: SurfaceTool, x: float, z0: float, z1: float, zm: float, ye: float, yr: float) -> void:
	_beam(st, Vector3(x, ye - 0.05, z0), Vector3(x, yr - 0.03, zm), 0.13, TRIM_WHITE, F_MATTE)
	_beam(st, Vector3(x, ye - 0.05, z1), Vector3(x, yr - 0.03, zm), 0.13, TRIM_WHITE, F_MATTE)


static func _gable_rake_z(st: SurfaceTool, z: float, x0: float, x1: float, xm: float, ye: float, yr: float) -> void:
	_beam(st, Vector3(x0, ye - 0.05, z), Vector3(xm, yr - 0.03, z), 0.13, TRIM_WHITE, F_MATTE)
	_beam(st, Vector3(x1, ye - 0.05, z), Vector3(xm, yr - 0.03, z), 0.13, TRIM_WHITE, F_MATTE)


static func _disc_nz(st: SurfaceTool, cx: float, cy: float, z: float, r: float, segs: int, col: Color, fin: float) -> void:
	var center := Vector3(cx, cy, z)
	var uv2 := Vector2(fin / 16.0, 0.0)
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var p0 := Vector3(cx + cos(a0) * r, cy + sin(a0) * r, z)
		var p1 := Vector3(cx + cos(a1) * r, cy + sin(a1) * r, z)
		_tri(st, center, p0, p1, Vector3.FORWARD, col, uv2)


# --- LOW-LEVEL PRIMITIVE EMITTERS (matching gather_gvl.gd conventions) ------------------------

static func _beam(st: SurfaceTool, a: Vector3, b: Vector3, thick: float, col: Color, fin: float) -> void:
	var d := b - a
	var length := d.length()
	if length < 0.001:
		return
	var dir := d / length
	var side := Vector3.UP.cross(dir)
	if side.length_squared() < 0.001:
		side = Vector3.RIGHT.cross(dir)
	side = side.normalized() * (thick * 0.5)
	var up := dir.cross(side).normalized() * (thick * 0.5)
	_emit_quad(st, a + side + up, b + side + up, b - side + up, a - side + up, up.normalized(), col, fin, 0.0)
	_emit_quad(st, a - side - up, b - side - up, b + side - up, a + side - up, -up.normalized(), col, fin, 0.0)
	_emit_quad(st, a - side + up, b - side + up, b - side - up, a - side - up, -side.normalized(), col, fin, 0.0)
	_emit_quad(st, a + side - up, b + side - up, b + side + up, a + side + up, side.normalized(), col, fin, 0.0)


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


static func _label(parent: Node3D, text: String, pos: Vector3, rot_y: float, width_m: float, col: Color, font: Font, far: float, outline := 4, outline_col := Color("181512")) -> Label3D:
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
	l.position = pos
	l.rotation.y = rot_y
	l.visibility_range_end = far
	parent.add_child(l)
	return l
