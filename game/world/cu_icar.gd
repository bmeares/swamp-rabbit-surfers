extends RefCounted
## Clemson University International Center for Automotive Research (CU-ICAR)
## Campus along Research Drive & Millennium Boulevard, right beside the
## Verdae -> CU-ICAR -> Millennium Blvd Swamp Rabbit Trail extension.
##
## Primary sources:
## - City of Greenville 2026 Pictometry orthophoto (cuicar_campus_2026.jpg)
## - OSM footprints ways 904626741 (4 Research Dr CGEC), 161299382 (3 Research Dr CET),
##   368499056 (1 Research Dr), 37001342 (5 Research Dr ICAR AutoPark),
##   57832821 (2 Research Dr), 57832822 (7 Research Dr)
## - Mack Scogin Merrill Elam Architects CGEC exterior documentation
##
## Shared orthogonal campus grid:
##   ORIGIN := Vector2(6860.0, 3490.0)
##   ALONG (+X) := ENE (0.94698, -0.321293)
##   OUT   (+Z) := SSE toward Millennium Blvd (0.321293, 0.94698)
##
## One joined opaque SurfaceTool mesh using court_square.gdshader plus
## distance-culled Label3D campus signage and solid StaticBody3D collision.

const SHADER = preload("res://world/court_square.gdshader")
const FONTS = preload("res://ui/ui_fonts.gd")

const ORIGIN := Vector2(6860.0, 3490.0)
const ALONG := Vector2(0.94698, -0.321293)
const OUT := Vector2(0.321293, 0.94698)
const FRAME := Basis(Vector3(ALONG.x, 0.0, ALONG.y), Vector3.UP, Vector3(OUT.x, 0.0, OUT.y))

const ARCH_RANGE := 1150.0
const SIGN_FAR := 380.0
const SIGN_NEAR := 220.0

# court_square.gdshader finish IDs (UV2.x = finish / 16.0)
const F_MATTE := 0.0
const F_STONE := 3.0
const F_WIN := 4.0
const F_SHOP := 5.0
const F_LAMP := 6.0
const F_METAL := 8.0

# Modern architectural CU-ICAR palette (sRGB; court_square.gdshader squares to linear)
const WHITE_PANEL := Color("eaedf0")
const SILVER_PANEL := Color("c8cfd6")
const SILVER_DARK := Color("8d969f")
const CHARCOAL := Color("343a42")
const CONCRETE := Color("c2c0b8")
const CONCRETE_DARK := Color("8e8d87")
const PLAZA_STONE := Color("d6d3cb")
const GLASS_BLUE := Color("6c8ea6")
const GLASS_LIGHT := Color("9bb8cc")
const LOBBY_GLOW := Color("e6dec8")
const DECK_SHADOW := Color("2d3138")
const CLEMSON_ORANGE := Color("e86820")
const CLEMSON_PURPLE := Color("58367c")
const ROOF_WHITE := Color("e4e7ea")
const LAMP_WARM := Color("ffe3a6")

static var _mat: ShaderMaterial


static func _material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = SHADER
	return _mat


static func site(x: float, z: float) -> Vector2:
	return ORIGIN + ALONG * x + OUT * z


static func _rect_ring(x0: float, x1: float, z0: float, z1: float) -> PackedVector2Array:
	return PackedVector2Array([site(x0, z0), site(x1, z0), site(x1, z1), site(x0, z1)])


## Clearings added to lm_keep: automatically suppresses generic beige
## corridor_buildings.bin boxes on CU-ICAR lots and keeps forest trees out
## of the architectural footprints and central campus plaza.
static func clearings() -> Array[PackedVector2Array]:
	return [
		_rect_ring(-138.0, 9.0, -96.0, -33.0),     # 5 Research Dr: ICAR AutoPark
		_rect_ring(-64.0, 24.0, -17.0, 39.0),     # 3 Research Dr: Center for Emerging Technologies
		_rect_ring(-30.0, 52.0, 49.0, 89.0),      # 1 Research Dr: Deep Orange / Research Lab 1
		_rect_ring(-28.0, 32.0, 13.0, 52.0),      # Central campus courtyard plaza
		_rect_ring(30.0, 119.0, -151.0, -24.0),   # 4 Research Dr: Carroll Campbell GEC
		_rect_ring(70.0, 129.0, -8.0, 84.0),      # 2 Research Dr: Cruciform Research Lab
		_rect_ring(-145.0, -39.0, -200.0, -105.0),# 7 Research Dr: Sage Automotive Lab
	]


static func _base_y(w, x: float, z: float) -> float:
	return w.ground_y(site(x, z), false, false)


static func _pose(w) -> Transform3D:
	return Transform3D(FRAME, Vector3(ORIGIN.x, _base_y(w, 0.0, 0.0), ORIGIN.y))


static func _solid(w, pose: Transform3D, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(x1 - x0, y1 - y0, z1 - z0)
	var center := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	w._collide(shape, pose.translated_local(center))


static func reserve(w) -> void:
	var y_ref := _base_y(w, 0.0, 0.0)
	var pose := Transform3D(FRAME, Vector3(ORIGIN.x, y_ref, ORIGIN.y))

	# 3 Research Dr (Center for Emerging Technologies)
	var y3 := _base_y(w, -20.0, 5.0) - y_ref
	_solid(w, pose, -60.2, 20.0, y3 - 3.5, y3 + 18.2, -13.2, 14.0)
	_solid(w, pose, -60.2, -26.7, y3 - 3.5, y3 + 18.2, 14.0, 35.8)

	# 1 Research Dr (Research Building 1 / Deep Orange)
	var y1 := _base_y(w, 12.0, 68.0) - y_ref
	_solid(w, pose, -15.8, 48.5, y1 - 3.5, y1 + 13.5, 52.2, 85.5)
	_solid(w, pose, -26.7, -15.8, y1 - 3.5, y1 + 13.5, 52.0, 67.1)

	# 5 Research Dr (ICAR AutoPark)
	var y5 := _base_y(w, -75.0, -64.0) - y_ref
	_solid(w, pose, -134.5, -17.4, y5 - 4.0, y5 + 15.8, -92.5, -36.3)
	_solid(w, pose, -17.4, 5.5, y5 - 4.0, y5 + 16.5, -54.0, -36.3)

	# 4 Research Dr (Carroll Campbell GEC)
	var y4 := _base_y(w, 85.0, -85.0) - y_ref
	_solid(w, pose, 72.0, 112.0, y4 - 5.0, y4 + 17.5, -144.0, -32.0)
	_solid(w, pose, 36.0, 72.0, y4 - 5.0, y4 + 14.2, -52.0, -30.0)

	# 2 Research Dr (Cruciform Lab)
	var y2 := _base_y(w, 100.0, 38.0) - y_ref
	_solid(w, pose, 86.5, 114.4, y2 - 6.0, y2 + 20.0, -4.5, 77.5)
	_solid(w, pose, 74.0, 126.0, y2 + 5.0, y2 + 21.5, 33.5, 48.0)

	# 7 Research Dr (NW Automotive Lab)
	var y7 := _base_y(w, -92.0, -152.0) - y_ref
	_solid(w, pose, -141.5, -42.5, y7 - 4.0, y7 + 15.0, -196.5, -108.5)

	# CU-ICAR Trailhead / Research Drive Monument Sign
	var ym := _base_y(w, 55.0, 102.0) - y_ref
	_solid(w, pose, 48.0, 62.0, ym - 1.5, ym + 3.4, 100.5, 102.5)


static func build(w) -> Node3D:
	var y_ref := _base_y(w, 0.0, 0.0)
	var root := Node3D.new()
	root.name = "CU_ICAR"
	root.transform = Transform3D(FRAME, Vector3(ORIGIN.x, y_ref, ORIGIN.y))
	w.add_child(root)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var y3 := _base_y(w, -20.0, 5.0) - y_ref
	var y1 := _base_y(w, 12.0, 68.0) - y_ref
	var y5 := _base_y(w, -75.0, -64.0) - y_ref
	var y4 := _base_y(w, 85.0, -85.0) - y_ref
	var y2 := _base_y(w, 100.0, 38.0) - y_ref
	var y7 := _base_y(w, -92.0, -152.0) - y_ref
	var ym := _base_y(w, 55.0, 102.0) - y_ref

	_build_plaza(st, minf(y3, y1))
	_build_cet_3research(st, y3)
	_build_lab_1research(st, y1)
	_build_autopark_5research(st, y5)
	_build_cgec_4research(st, y4)
	_build_cruciform_2research(st, y2)
	_build_sage_7research(st, y7)
	_build_monument(st, ym)

	var mi := MeshInstance3D.new()
	mi.name = "CU_ICAR_mesh"
	mi.mesh = st.commit()
	mi.material_override = _material()
	mi.visibility_range_end = ARCH_RANGE
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)

	_build_signs(root, y1, y3, y4, ym)
	return root


## Stepped central stone & concrete plaza between 3 Research Dr and 1 Research Dr.
static func _build_plaza(st: SurfaceTool, y_plaza: float) -> void:
	# Courtyard terrace deck
	_box(st, -26.5, 42.0, y_plaza - 1.4, y_plaza + 0.12, 13.5, 52.5, PLAZA_STONE, F_STONE, 0.1)
	# Landscaped stone seat planters across the stepped plaza
	for pz: float in [21.0, 31.0, 41.0]:
		_box(st, -16.0, 18.0, y_plaza + 0.12, y_plaza + 0.56, pz - 1.4, pz + 1.4, CONCRETE_DARK, F_STONE, 0.2)
		_box(st, -15.4, 17.4, y_plaza + 0.56, y_plaza + 0.68, pz - 1.0, pz + 1.0, Color("567d46"), F_MATTE, 0.0)
	# Circular plaza medallion on the west lawn overlook (visible in cuicar_campus_2026.jpg)
	_box(st, -45.0, -34.0, y_plaza - 1.4, y_plaza + 0.08, 42.0, 53.0, CONCRETE, F_STONE, 0.15)
	_box(st, -42.5, -36.5, y_plaza + 0.08, y_plaza + 0.16, 44.5, 50.5, CONCRETE_DARK, F_STONE, 0.2)


## 3 Research Dr — Center for Emerging Technologies (L-shaped modern glass & metal lab).
static func _build_cet_3research(st: SurfaceTool, y0: float) -> void:
	var h := 18.0
	# Main north bar & south-west wing
	_modern_wing(st, -60.2, 20.0, y0, h, -13.2, 14.0, 4, WHITE_PANEL, SILVER_PANEL, true)
	_modern_wing(st, -60.2, -26.7, y0, h, 14.0, 35.8, 4, WHITE_PANEL, SILVER_PANEL, true)
	# Sleek recessed rooftop mechanical penthouse & white parapet
	_box(st, -32.0, 8.0, y0 + h, y0 + h + 2.4, -7.0, 7.0, SILVER_PANEL, F_METAL, 0.1)
	# Cantilevered glass-and-steel main entrance canopy facing the courtyard plaza
	_box(st, -18.0, 8.0, y0 + 4.3, y0 + 4.85, 14.0, 18.5, CHARCOAL, F_METAL, 0.0)
	for cx: float in [-16.5, -5.0, 6.5]:
		_box(st, cx - 0.18, cx + 0.18, y0 - 0.5, y0 + 4.3, 17.6, 17.96, SILVER_DARK, F_METAL, 0.0)
	# Accent Clemson Orange entry portal band
	_box(st, -18.0, 8.0, y0 + 4.85, y0 + 5.15, 18.2, 18.55, CLEMSON_ORANGE, F_METAL, 0.0)


## 1 Research Dr — CU-ICAR Research Building 1 / Deep Orange Lab (right beside SRT!).
static func _build_lab_1research(st: SurfaceTool, y0: float) -> void:
	var h := 13.4
	# Main crisp white/silver 3-story automotive lab facing the Swamp Rabbit Trail & Millennium Blvd
	_modern_wing(st, -15.8, 48.5, y0, h, 52.2, 85.5, 3, WHITE_PANEL, CHARCOAL, true)
	# West cantilevered glass showcase bay facing the incoming Swamp Rabbit Trail
	_modern_wing(st, -26.7, -15.8, y0, h - 0.6, 52.0, 67.1, 3, SILVER_PANEL, CHARCOAL, true)
	# Double-height showroom glazing along south trail-facing facade
	_quad_pz(st, -11.0, 42.0, y0 + 0.4, y0 + 4.6, 85.58, LOBBY_GLOW, F_SHOP, 0.2)
	# Deep architectural steel overhang canopy facing the trail & plaza
	_box(st, -14.0, 46.0, y0 + 4.7, y0 + 5.25, 85.5, 89.2, CHARCOAL, F_METAL, 0.0)
	_box(st, -14.0, 46.0, y0 + 5.25, y0 + 5.52, 88.9, 89.25, CLEMSON_ORANGE, F_METAL, 0.0)
	# Rooftop crisp parapet & skylight monitor
	_box(st, -8.0, 38.0, y0 + h, y0 + h + 1.4, 60.0, 77.0, SILVER_PANEL, F_METAL, 0.1)


## 5 Research Dr — ICAR AutoPark (5-level exposed architectural concrete parking deck).
static func _build_autopark_5research(st: SurfaceTool, y0: float) -> void:
	var levels := 5
	var lh := 3.1
	var h := float(levels) * lh
	var x0 := -134.5
	var x1 := -17.4
	var z0 := -92.5
	var z1 := -36.3

	# Recessed shadowed parking core
	_box(st, x0 + 0.9, x1 - 0.9, y0 - 4.0, y0 + h - 0.3, z0 + 0.9, z1 - 0.9, DECK_SHADOW, F_MATTE, 0.0)
	# Crisp horizontal precast concrete spandrel bands for all 5 parking levels
	for lv in levels + 1:
		var sy := y0 + float(lv) * lh
		var band_h := 1.15 if lv < levels else 1.25
		_box(st, x0, x1, sy - 0.15, sy + band_h, z0, z1, CONCRETE, F_STONE, 0.15)
	# Exposed structural precast columns along south & north facades
	var bays := 12
	for i in bays + 1:
		var cx := lerpf(x0 + 0.8, x1 - 0.8, float(i) / float(bays))
		_box(st, cx - 0.42, cx + 0.42, y0 - 3.5, y0 + h + 1.2, z1 - 0.35, z1 + 0.25, CONCRETE_DARK, F_STONE, 0.1)
		_box(st, cx - 0.42, cx + 0.42, y0 - 3.5, y0 + h + 1.2, z0 - 0.25, z0 + 0.35, CONCRETE_DARK, F_STONE, 0.1)
	# Top open parking deck concrete slab & light poles (matching cuicar_campus_2026.jpg)
	_quad_py(st, x0 + 0.6, x1 - 0.6, z0 + 0.6, z1 - 0.6, y0 + h + 0.05, CONCRETE, F_STONE, 0.2)
	for lx: float in [-115.0, -85.0, -55.0, -30.0]:
		for lz: float in [-76.0, -52.0]:
			_box(st, lx - 0.12, lx + 0.12, y0 + h, y0 + h + 5.2, lz - 0.12, lz + 0.12, CHARCOAL, F_METAL, 0.0)
			_box(st, lx - 0.45, lx + 0.45, y0 + h + 5.05, y0 + h + 5.3, lz - 0.22, lz + 0.22, LAMP_WARM, F_LAMP, 0.0)
	# East glazed stair & elevator tower (x = -17.4 .. +5.5, z = -54.0 .. -36.3)
	_modern_wing(st, -17.4, 5.5, y0, h + 1.2, -54.0, -36.3, 4, SILVER_PANEL, CHARCOAL, true)


## 4 Research Dr — Carroll A. Campbell Jr. Graduate Engineering Center (CGEC).
## Iconic faceted silver/white & glass campus centerpiece + curved elevated skybridge.
static func _build_cgec_4research(st: SurfaceTool, y0: float) -> void:
	# 1. Sweeping 3-segment curved metallic & glass eastern spine (Mack Scogin Merrill Elam)
	_modern_wing(st, 78.0, 108.0, y0, 17.6, -144.0, -104.0, 4, WHITE_PANEL, SILVER_DARK, true)
	_modern_wing(st, 72.0, 109.0, y0, 18.4, -104.0, -64.0, 4, SILVER_PANEL, CHARCOAL, true)
	_modern_wing(st, 76.0, 114.5, y0, 17.2, -64.0, -32.0, 4, WHITE_PANEL, SILVER_DARK, true)
	# 2. Dramatic cantilevered angular southwest seminar wing fronting Research Drive
	_modern_wing(st, 36.0, 74.0, y0, 14.2, -52.0, -30.5, 3, SILVER_PANEL, CHARCOAL, true)
	# Sculptural angled roof fin / clerestory spine catching the Carolina sun
	_box(st, 82.0, 100.0, y0 + 18.4, y0 + 20.6, -128.0, -44.0, WHITE_PANEL, F_METAL, 0.1)
	_quad_nx(st, 81.92, y0 + 18.5, y0 + 20.3, -126.0, -46.0, GLASS_LIGHT, F_WIN, 0.2)
	# 3. Signature elevated curved glass-and-steel skybridge arching west over the lawn
	# (distinctive curved arc clearly visible in cuicar_campus_2026.jpg!)
	var bridge_pts := [
		Vector2(72.0, -90.0), Vector2(54.0, -96.0), Vector2(36.0, -96.0),
		Vector2(22.0, -84.0), Vector2(18.0, -66.0), Vector2(22.0, -52.0),
	]
	var by := y0 + 6.8
	for i in bridge_pts.size() - 1:
		var a: Vector2 = bridge_pts[i]
		var b: Vector2 = bridge_pts[i + 1]
		var dir := (b - a).normalized()
		var side := dir.orthogonal() * 2.1
		var p0 := Vector3(a.x, by, a.y)
		var p1 := Vector3(b.x, by, b.y)
		var s3 := Vector3(side.x, 0.0, side.y)
		# Steel deck soffit & floor
		_emit_quad(st, p0 - s3, p1 - s3, p1 + s3, p0 + s3, Vector3.UP, CONCRETE, F_STONE, 0.0)
		_emit_quad(st, p0 + s3 - Vector3.UP * 0.55, p1 + s3 - Vector3.UP * 0.55,
			p1 - s3 - Vector3.UP * 0.55, p0 - s3 - Vector3.UP * 0.55, Vector3.DOWN, CHARCOAL, F_METAL, 0.0)
		# Translucent blue-glass side walls & white roof canopy
		var h3 := Vector3.UP * 3.1
		_emit_quad(st, p0 + s3 + h3, p1 + s3 + h3, p1 + s3, p0 + s3, side.normalized().x * Vector3.RIGHT + side.normalized().y * Vector3.BACK, GLASS_LIGHT, F_WIN, 0.1)
		_emit_quad(st, p1 - s3 + h3, p0 - s3 + h3, p0 - s3, p1 - s3, -(side.normalized().x * Vector3.RIGHT + side.normalized().y * Vector3.BACK), GLASS_LIGHT, F_WIN, 0.1)
		_emit_quad(st, p0 - s3 + h3, p1 - s3 + h3, p1 + s3 + h3, p0 + s3 + h3, Vector3.UP, WHITE_PANEL, F_METAL, 0.0)
		# Slender cylindrical-style steel support piers beneath the skybridge
		if i > 0:
			_box(st, a.x - 0.32, a.x + 0.32, y0 - 4.0, by - 0.5, a.y - 0.32, a.y + 0.32, SILVER_DARK, F_METAL, 0.0)


## 2 Research Dr — Iconic Cruciform Modern Research Lab (east of Research Dr).
static func _build_cruciform_2research(st: SurfaceTool, y0: float) -> void:
	# Main N-S tall white & glass research bar
	_modern_wing(st, 86.5, 114.4, y0, 19.6, -4.5, 77.5, 4, WHITE_PANEL, CHARCOAL, true)
	# Signature elevated E-W cantilevered cross wing spanning over the main roof
	_modern_wing(st, 74.0, 126.0, y0 + 5.8, 15.2, 33.5, 48.0, 3, WHITE_PANEL, SILVER_DARK, false)
	# Piers under west & east cantilevers
	for cx: float in [76.5, 123.5]:
		for cz: float in [35.5, 46.0]:
			_box(st, cx - 0.45, cx + 0.45, y0 - 5.0, y0 + 5.8, cz - 0.45, cz + 0.45, SILVER_DARK, F_METAL, 0.0)


## 7 Research Dr — Sage Automotive / West Research Facility.
static func _build_sage_7research(st: SurfaceTool, y0: float) -> void:
	_modern_wing(st, -141.5, -42.5, y0, 14.8, -196.5, -148.0, 3, WHITE_PANEL, SILVER_DARK, true)
	_modern_wing(st, -124.0, -48.0, y0, 14.8, -148.0, -108.5, 3, WHITE_PANEL, SILVER_DARK, true)
	# Signature white steel roof pergola trellises visible in cuicar_campus_2026.jpg
	for rz: float in [-192.0, -184.0, -176.0, -168.0, -160.0]:
		_box(st, -42.5, -34.5, y0 + 13.8, y0 + 14.3, rz - 0.28, rz + 0.28, WHITE_PANEL, F_METAL, 0.0)


## Architectural brick-and-stone Clemson University / CU-ICAR Monument Sign
## fronting Millennium Boulevard & the Swamp Rabbit Trailhead.
static func _build_monument(st: SurfaceTool, y0: float) -> void:
	# Stepped stone plinth
	_box(st, 47.5, 62.5, y0 - 1.5, y0 + 0.65, 100.0, 103.0, CONCRETE_DARK, F_STONE, 0.1)
	# Main crisp charcoal & Clemson Purple architectural sign wall
	_box(st, 48.2, 61.8, y0 + 0.65, y0 + 3.25, 100.8, 102.2, CHARCOAL, F_STONE, 0.1)
	# Bold Clemson Orange vertical accent fin & top cap
	_box(st, 48.2, 50.0, y0 + 0.65, y0 + 3.55, 100.7, 102.3, CLEMSON_ORANGE, F_METAL, 0.0)
	_box(st, 48.1, 61.9, y0 + 3.25, y0 + 3.45, 100.72, 102.28, SILVER_PANEL, F_METAL, 0.0)
	# Subtle Clemson Purple lower accent stripe
	_box(st, 50.0, 61.8, y0 + 0.65, y0 + 1.10, 100.74, 102.26, CLEMSON_PURPLE, F_METAL, 0.0)


## Builds one clean ultra-modern architectural volume with foundation skirt,
## continuous blue-tinted ribbon curtain-wall glazing bands, silver/white spandrels,
## vertical aluminum mullions, and a recessed white membrane roof with parapet.
static func _modern_wing(st: SurfaceTool, x0: float, x1: float, y0: float, h: float, z0: float, z1: float,
		floors: int, wall_col: Color, trim_col: Color, ground_skirt: bool) -> void:
	var y_bot := (y0 - 4.5) if ground_skirt else y0
	# Main architectural body & roof slab
	_box(st, x0, x1, y_bot, y0 + h, z0, z1, wall_col, F_METAL, 0.15)
	# Crisp dark charcoal parapet cap & recessed bright white membrane roof
	_box(st, x0 - 0.12, x1 + 0.12, y0 + h - 0.25, y0 + h + 0.45, z0 - 0.12, z1 + 0.12, trim_col, F_METAL, 0.0)
	_quad_py(st, x0 + 0.6, x1 - 0.6, z0 + 0.6, z1 - 0.6, y0 + h + 0.12, ROOF_WHITE, F_MATTE, 0.0)

	# Continuous modern horizontal glass curtain-wall ribbons on all 4 facades
	var fh := h / float(floors)
	for f in floors:
		var gy0 := y0 + float(f) * fh + 0.85
		var gy1 := y0 + float(f + 1) * fh - 0.55
		if gy1 <= gy0 + 0.4:
			continue
		var gcol := GLASS_LIGHT if (f % 2 == 0) else GLASS_BLUE
		_quad_pz(st, x0 + 1.2, x1 - 1.2, gy0, gy1, z1 + 0.04, gcol, F_WIN, 0.25)
		_quad_nz(st, x0 + 1.2, x1 - 1.2, gy0, gy1, z0 - 0.04, gcol, F_WIN, 0.25)
		_quad_px(st, x1 + 0.04, gy0, gy1, z0 + 1.2, z1 - 1.2, gcol, F_WIN, 0.25)
		_quad_nx(st, x0 - 0.04, gy0, gy1, z0 + 1.2, z1 - 1.2, gcol, F_WIN, 0.25)
		# Sleek projecting aluminum sunshade eyebrow above each glass ribbon
		_box(st, x0 + 0.8, x1 - 0.8, gy1, gy1 + 0.14, z1, z1 + 0.42, trim_col, F_METAL, 0.0)
		_box(st, x0 + 0.8, x1 - 0.8, gy1, gy1 + 0.14, z0 - 0.42, z0, trim_col, F_METAL, 0.0)

	# Crisp vertical aluminum curtain-wall mullions spaced every ~8 m
	var nx := clampi(int((x1 - x0) / 8.5), 2, 10)
	for i in range(1, nx):
		var mx := lerpf(x0 + 1.2, x1 - 1.2, float(i) / float(nx))
		_box(st, mx - 0.14, mx + 0.14, y0 + 0.3, y0 + h - 0.3, z1, z1 + 0.12, trim_col, F_METAL, 0.0)
		_box(st, mx - 0.14, mx + 0.14, y0 + 0.3, y0 + h - 0.3, z0 - 0.12, z0, trim_col, F_METAL, 0.0)
	var nz := clampi(int((z1 - z0) / 8.5), 2, 10)
	for i in range(1, nz):
		var mz := lerpf(z0 + 1.2, z1 - 1.2, float(i) / float(nz))
		_box(st, x1, x1 + 0.12, y0 + 0.3, y0 + h - 0.3, mz - 0.14, mz + 0.14, trim_col, F_METAL, 0.0)
		_box(st, x0 - 0.12, x0, y0 + 0.3, y0 + h - 0.3, mz - 0.14, mz + 0.14, trim_col, F_METAL, 0.0)


static func _build_signs(root: Node3D, y1: float, y3: float, y4: float, ym: float) -> void:
	var heading: Font = FONTS.caps()
	var body: Font = FONTS.bold()
	# Campus entrance monument facing Millennium Blvd (+Z) & reverse facing Research Dr (-Z)
	_label(root, "CLEMSON UNIVERSITY", Vector3(55.8, ym + 2.55, 102.28), 0.0, 9.6, Color("ffffff"), heading, SIGN_FAR, 5, Color("1a1424"))
	_label(root, "CU-ICAR  •  AUTOMOTIVE RESEARCH", Vector3(55.8, ym + 1.62, 102.28), 0.0, 9.2, Color("ff9e58"), body, SIGN_NEAR, 4, Color("1a1424"))
	_label(root, "CU-ICAR", Vector3(55.8, ym + 2.25, 100.72), PI, 6.4, Color("ffffff"), heading, SIGN_NEAR, 5, Color("1a1424"))

	# Building 1 facade sign centered cleanly on solid top parapet fascia (+Z)
	_label(root, "CU-ICAR", Vector3(16.0, y1 + 13.05, 85.75), 0.0, 9.5, Color("202832"), heading, SIGN_FAR, 4, Color("f0f4f8"))
	# Center for Emerging Technologies sign centered on dark cantilevered entrance canopy fascia (+Z)
	_label(root, "CENTER FOR EMERGING TECHNOLOGIES", Vector3(-5.0, y3 + 4.58, 18.62), 0.0, 17.5, Color("ffffff"), body, SIGN_NEAR, 4, Color("14181e"))
	# Carroll Campbell Graduate Engineering Center sign on top parapet fascia facing SW Research Dr
	_label(root, "CARROLL A. CAMPBELL JR.\nGRADUATE ENGINEERING CENTER", Vector3(55.0, y4 + 13.4, -30.25), 0.0, 16.5, Color("eef4f8"), body, SIGN_FAR, 5, Color("1a1f26"))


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
