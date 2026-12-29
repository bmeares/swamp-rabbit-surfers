extends RefCounted
## Furman University Lakeside Gardens & Cultural Landmarks (Greenville, SC).
## Two iconic lakeside destinations beside Furman Lake & the Swamp Rabbit Trail:
##
##   1. Place of Peace (Heiwa-no-Hi / Tsuzuki Hondo) at (-3235.94, -9175.31):
##      Authentic Japanese Buddhist temple built in Nagoya, Japan (1984) and
##      reconstructed on Furman's northeast shore overlooking Asia Garden &
##      Furman Lake (OSM way/303958491, Wikidata Q24694623). Features a 3-tier
##      concave-flared dark-slate tiled irimoya hip-and-gable roof with upturned
##      eaves, golden lotus ridge finial (hoju) & ridge-end onigawara crests,
##      projecting WNW entrance portico (genkan) gable, natural keyaki/hinoki
##      timber columns & eave brackets, ivory shoji lattice sliding doors, white
##      shikkui plaster upper frieze, wrap-around raised wooden engawa veranda,
##      granite foundation & entry steps, dry Zen karesansui raked gravel
##      courtyard with viewing boulders & stepping stones, and 4 carved granite
##      toro garden lanterns.
##
##   2. Janie Earle Furman Rose Garden at (-3556.41, -8847.19):
##      Formal terraced Georgian red-brick & limestone rose parterre (est. 1961)
##      overlooking the southeast shore of Furman Lake toward the Bell Tower
##      (OSM way/59433995, circular plaza way/59434088, reflecting pool
##      way/59434005). Features an ornate 19th-century white wrought-iron domed
##      gazebo on a circular limestone centerpiece pad, concentric circular &
##      cruciform brick walkways, 8 symmetrical clipped-boxwood parterre beds
##      filled with blooming multi-color roses, lakeside topiary globes & white
##      arched rose trellises, Georgian brick retaining terraces with limestone
##      coping & staircases, twin white timber arched pergolas crowning the upper
##      terrace, and a brick-framed reflecting pool with a 2-tier limestone
##      pedestal fountain.
##
## Primary sources:
## - Greenville County GIS 2024 Orthophoto (ORTHO2024MDS; Furman University lies
##   north of the City of Greenville 2026 Pictometry municipal mask)
## - OpenStreetMap ways 303958491 (Place of Peace), 303958494 (temple steps),
##   59433995 (Rose Garden), 59434088 (gazebo circle), 59434005 (reflecting
##   pool), 59434066 & 59434101 (upper terrace steps), 306150279 (Lake Trail)
## - Furman University Place of Peace & Janie Earle Furman Rose Garden archival
##   architectural documentation
##
## One joined indexed opaque SurfaceTool mesh (< 4,000 tris) using
## court_square.gdshader plus distance-culled Label3D plaques and solid
## StaticBody3D BoxShape3D colliders.

const SHADER = preload("res://world/court_square.gdshader")
const FONTS = preload("res://ui/ui_fonts.gd")

# Joined mesh root anchored at midpoint between both lakeside landmarks
const MID_ORIGIN := Vector2(-3396.18, -9011.25)

# 1. Place of Peace local frame (origin = center of main square hall; +Z faces WNW toward Furman Lake)
const POP_ORIGIN := Vector2(-3235.94, -9175.31)
const POP_X := Vector2(-0.448469, 0.893798)
const POP_Z := Vector2(-0.893798, -0.448469)
const POP_BASIS := Basis(Vector3(POP_X.x, 0.0, POP_X.y), Vector3.UP, Vector3(POP_Z.x, 0.0, POP_Z.y))

# 2. Janie Earle Furman Rose Garden local frame (origin = circular gazebo pad center;
#    +X runs NE along the lakefront, +Z runs SE upslope toward the terraced reflecting pool)
const RG_ORIGIN := Vector2(-3556.41, -8847.19)
const RG_X := Vector2(0.586127, -0.810219)
const RG_Z := Vector2(0.810219, 0.586127)
const RG_BASIS := Basis(Vector3(RG_X.x, 0.0, RG_X.y), Vector3.UP, Vector3(RG_Z.x, 0.0, RG_Z.y))

# Replaced generic OSM footprint in buildings.bin / buildings.json:
# ONLY osm/way/303958491 (type=shed, 13.4x12.3 m, centroid (-3238.50, -9176.58)) for Place of Peace.
const POP_REPLACED_CENTER := Vector2(-3238.50, -9176.58)

const ARCH_RANGE := 850.0
const SIGN_FAR := 260.0
const SIGN_NEAR := 150.0

# court_square.gdshader finish IDs (UV2.x = finish / 16.0)
const F_MATTE := 0.0
const F_BRICK := 2.0
const F_STONE := 3.0
const F_LAMP := 6.0
const F_METAL := 8.0
const F_WATER := 15.0

# Place of Peace palette (sRGB vertex tints; court_square.gdshader squares to linear)
const TILE_SLATE := Color("3b414a")       # Dark ibushi-gawara fired clay roof tiles
const TILE_RIDGE := Color("4f5762")       # Highlighted silver-slate hip & ridge tiles
const TILE_DARK := Color("2b3038")        # Deep eave & bargeboard trim
const GOLD_FINIAL := Color("dfb048")      # Gilded bronze lotus finial (hoju) & crests
const KEYAKI_WOOD := Color("7d4f2c")      # Rich Japanese zelkova structural columns & beams
const KEYAKI_DARK := Color("56351c")      # Deep oiled cedar rails, lattice frames & fascia
const HINOKI_WOOD := Color("ba8a56")      # Warm Japanese cypress engawa deck & soffit
const SHOJI_PAPER := Color("efe7d2")      # Translucent warm ivory washi shoji screens
const SHIKKUI_WHITE := Color("ebe7dc")    # Traditional Japanese white lime plaster frieze
const GRANITE_LIGHT := Color("a5a39c")    # Carved granite foundation blocks & toro lanterns
const GRANITE_DARK := Color("6e6d68")     # Mossy viewing boulders & stepping stones
const ZEN_GRAVEL := Color("d9d6cc")       # Pale raked dry-garden gravel
const ZEN_RAKE := Color("c7c3b8")         # Subtle concentric raked gravel troughs
const MOSS_GREEN := Color("4f6e3c")       # Natural courtyard moss cushions
const LAMP_WARM := Color("ffe198")        # Warm amber lantern & shoji interior glow
const PLAQUE_DARK := Color("261a12")      # Dark lacquered hengaku timber sign panel

# Janie Earle Furman Rose Garden palette
const BRICK_FURMAN := Color("9a4435")     # Classic Furman Georgian red brick
const BRICK_PAVER := Color("a65242")      # Warm herringbone brick garden walkways
const BRICK_DARK := Color("7d3529")       # Shaded brick riser & retaining base
const LIMESTONE := Color("ddd7c8")        # Cream limestone coping, gazebo pad & fountain
const LIMESTONE_SHADE := Color("bfb8a8")  # Sculpted stone shadow trim
const WHITE_TIMBER := Color("f0ede4")     # White-painted arched pergola timber & trellises
const WHITE_IRON := Color("e6e4dc")       # Antique 19th-century white wrought-iron gazebo
const BOXWOOD_DARK := Color("2f572e")     # Trimmed formal boxwood hedges & topiary globes
const BOXWOOD_TOP := Color("3b6837")      # Sunlit top foliage of clipped hedges
const SOIL_MULCH := Color("4a382c")       # Dark hardwood mulch beneath rose beds
const ROSE_LEAF := Color("3f6e35")        # Lush rose bush foliage
const ROSE_RED := Color("bf2638")         # Classic crimson Furman roses
const ROSE_PINK := Color("e07692")        # Soft blush pink roses
const ROSE_CREAM := Color("f4ead0")       # Ivory heirloom roses
const ROSE_GOLD := Color("e6b038")        # Golden yellow tea roses
const FOUNTAIN_WATER := Color("3e7e8a")   # Reflecting pool water tint (with F_WATER ripples)
const BENCH_WOOD := Color("8c5d37")       # Teak garden benches
const BRONZE_PLAQUE := Color("33261b")    # Cast bronze garden dedication plaque

static var _mat: ShaderMaterial


static func _material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = SHADER
	return _mat


static func _pop_world(lx: float, lz: float) -> Vector2:
	return POP_ORIGIN + POP_X * lx + POP_Z * lz


static func _rg_world(lx: float, lz: float) -> Vector2:
	return RG_ORIGIN + RG_X * lx + RG_Z * lz


static func _rect_world(origin: Vector2, ax: Vector2, az: Vector2, x0: float, x1: float, z0: float, z1: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for c: Vector2 in [Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)]:
		pts.append(origin + ax * c.x + az * c.y)
	return pts


## Replaces ONLY the raw generic OSM shed (way/303958491) for Place of Peace.
static func owns_footprint(c: Vector2) -> bool:
	return c.distance_squared_to(POP_REPLACED_CENTER) < 25.0


## Two tight clearing polygons kept free of procedural forest/campus trees while
## preserving surrounding Asia Garden woodland and lakeside specimen trees.
static func clearings() -> Array[PackedVector2Array]:
	var pop_clear := _rect_world(POP_ORIGIN, POP_X, POP_Z, -7.8, 7.8, -6.5, 14.0)
	var rg_clear := _rect_world(RG_ORIGIN, RG_X, RG_Z, -25.4, 25.4, -15.0, 19.2)
	return [pop_clear, rg_clear]


static func _pop_floor_y(w) -> float:
	var y0: float = w.ground_y(_pop_world(0.0, 0.0), false, false)
	var y1: float = w.ground_y(_pop_world(0.0, -4.0), false, false)
	return maxf(y0, y1) + 0.06


static func _rg_floor_y(w) -> float:
	var y0: float = w.ground_y(_rg_world(0.0, 0.0), false, false)
	var y1: float = w.ground_y(_rg_world(0.0, -6.0), false, false)
	var y2: float = w.ground_y(_rg_world(0.0, 6.0), false, false)
	return maxf(y0, (y1 + y2) * 0.5) + 0.10


static func _pop_world_xf(w) -> Transform3D:
	return Transform3D(POP_BASIS, Vector3(POP_ORIGIN.x, _pop_floor_y(w), POP_ORIGIN.y))


static func _rg_world_xf(w) -> Transform3D:
	return Transform3D(RG_BASIS, Vector3(RG_ORIGIN.x, _rg_floor_y(w), RG_ORIGIN.y))


static func _solid(w, pose: Transform3D, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> void:
	var shape := BoxShape3D.new()
	shape.size = Vector3(x1 - x0, y1 - y0, z1 - z0)
	var center := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	w._collide(shape, pose.translated_local(center))


static func reserve(w) -> void:
	# 1. Place of Peace colliders & arrival clearance
	var pop_pose := _pop_world_xf(w)
	w._index_line([_pop_world(-4.5, 13.0), _pop_world(4.5, 13.0)], 2.0)

	# Main sanctuary core, raised veranda & overhanging roof canopy
	_solid(w, pop_pose, -4.65, 4.65, -1.8, 3.4, -4.55, 4.55)
	_solid(w, pop_pose, -2.55, 2.55, -1.6, 4.8, 4.55, 6.95)
	_solid(w, pop_pose, -5.5, 5.5, 3.25, 6.9, -5.4, 5.4)
	# Courtyard granite terrace pad & stepped entry cheek walls
	_solid(w, pop_pose, -6.4, 6.4, -1.9, -0.30, 6.6, 12.2)
	_solid(w, pop_pose, -6.35, -5.85, -0.30, 0.80, 6.8, 10.2)
	_solid(w, pop_pose, 5.85, 6.35, -0.30, 0.80, 6.8, 10.2)
	# Four carved stone toro lanterns
	for lp: Vector2 in [Vector2(-2.55, 8.35), Vector2(2.55, 8.35), Vector2(-2.45, 11.45), Vector2(2.45, 11.45)]:
		_solid(w, pop_pose, lp.x - 0.36, lp.x + 0.36, -0.32, 1.60, lp.y - 0.36, lp.y + 0.36)

	# 2. Janie Earle Furman Rose Garden colliders & lakefront arrival clearance
	var rg_pose := _rg_world_xf(w)
	w._index_line([_rg_world(-23.0, -14.8), _rg_world(23.0, -14.8)], 2.2)

	# Lower parterre retaining brick borders (leaving NW/SW/NE axial walkways open!)
	_solid(w, rg_pose, -24.1, -2.3, -1.2, 0.55, -13.4, -12.9)
	_solid(w, rg_pose, 2.3, 24.1, -1.2, 0.55, -13.4, -12.9)
	_solid(w, rg_pose, -24.1, -23.6, -1.2, 0.55, -13.0, -1.7)
	_solid(w, rg_pose, -24.1, -23.6, -1.2, 0.55, 1.7, 9.5)
	_solid(w, rg_pose, 23.6, 24.1, -1.2, 0.55, -13.0, -1.7)
	_solid(w, rg_pose, 23.6, 24.1, -1.2, 0.55, 1.7, 9.5)

	# Central circular gazebo elevated pad & overhead iron cupola dome (open pass-through bays)
	_solid(w, rg_pose, -2.4, 2.4, -0.3, 0.16, -2.4, 2.4)
	_solid(w, rg_pose, -2.5, 2.5, 3.0, 6.1, -2.5, 2.5)
	# Upper brick terrace retaining deck & reflecting pool fountain basin
	_solid(w, rg_pose, -23.9, 23.9, -0.8, 1.12, 9.6, 18.2)
	_solid(w, rg_pose, -5.2, 7.7, 1.05, 1.72, 10.6, 17.6)
	_solid(w, rg_pose, 0.25, 2.25, 1.4, 3.35, 13.1, 15.1)
	# Twin white timber arched pergolas on upper terrace (overhead trellis + piers)
	_solid(w, rg_pose, -20.8, -7.2, 3.6, 4.9, 11.2, 15.8)
	_solid(w, rg_pose, 9.2, 21.8, 3.6, 4.9, 11.2, 15.8)
	for px: float in [-20.4, -14.0, -7.6, 9.6, 15.5, 21.4]:
		_solid(w, rg_pose, px - 0.30, px + 0.30, 1.1, 4.1, 11.35, 11.95)
		_solid(w, rg_pose, px - 0.30, px + 0.30, 1.1, 4.1, 15.05, 15.65)


static func build(w) -> Node3D:
	var root := Node3D.new()
	root.name = "FurmanGardens"
	root.position = Vector3(MID_ORIGIN.x, 0.0, MID_ORIGIN.y)
	w.add_child(root)

	var pop_y := _pop_floor_y(w)
	var rg_y := _rg_floor_y(w)
	var pop_xf := Transform3D(POP_BASIS, Vector3(POP_ORIGIN.x - MID_ORIGIN.x, pop_y, POP_ORIGIN.y - MID_ORIGIN.y))
	var rg_xf := Transform3D(RG_BASIS, Vector3(RG_ORIGIN.x - MID_ORIGIN.x, rg_y, RG_ORIGIN.y - MID_ORIGIN.y))

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	_build_place_of_peace(st, pop_xf)
	_build_rose_garden(st, rg_xf)

	st.index()
	var mi := MeshInstance3D.new()
	mi.name = "FurmanGardens_mesh"
	mi.mesh = st.commit()
	mi.material_override = _material()
	mi.visibility_range_end = ARCH_RANGE
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)

	_build_signs(root, pop_xf, rg_xf)
	return root


# ==============================================================================
# 1. PLACE OF PEACE (HEIWA-NO-HI / TSUZUKI HONDO)
# ==============================================================================

static func _build_place_of_peace(st: SurfaceTool, xf: Transform3D) -> void:
	# --- A. Stepped granite foundation plinth & raised wooden engawa veranda ---
	_box5(st, xf, -5.3, 5.3, -1.85, 0.02, -5.2, 5.2, GRANITE_DARK, F_STONE, 0.1)
	_box5(st, xf, -2.9, 2.9, -1.85, 0.02, 5.2, 7.1, GRANITE_DARK, F_STONE, 0.15)

	# Perimeter raised wooden foundation posts resting on granite foundation stones (soseki)
	for sp: Vector2 in [
		Vector2(-4.35, -4.25), Vector2(4.35, -4.25),
		Vector2(-4.35, 4.25), Vector2(4.35, 4.25),
		Vector2(-2.25, 6.60), Vector2(2.25, 6.60),
	]:
		_col4(st, xf, sp.x - 0.14, sp.x + 0.14, 0.12, 0.52, sp.y - 0.14, sp.y + 0.14, KEYAKI_DARK, F_MATTE)
		_box5(st, xf, sp.x - 0.24, sp.x + 0.24, -0.02, 0.14, sp.y - 0.24, sp.y + 0.24, GRANITE_LIGHT, F_STONE, 0.0)

	# Wrap-around hinoki cypress engawa veranda deck + projecting front portico floor
	_box(st, xf, -4.60, 4.60, 0.44, 0.64, -4.50, 4.50, HINOKI_WOOD, F_MATTE, 0.0)
	_box(st, xf, -2.46, 2.46, 0.44, 0.64, 4.50, 6.88, HINOKI_WOOD, F_MATTE, 0.0)

	# Traditional low timber engawa railings (koran) around rear & sides (front entry open!)
	_pop_rail_x(st, xf, -4.50, 4.50, 0.64, -4.40, 3)
	_pop_rail_z(st, xf, -4.50, 0.64, -4.40, 4.40, 3)
	_pop_rail_z(st, xf, 4.50, 0.64, -4.40, 4.40, 3)
	_pop_rail_x(st, xf, -4.50, -2.42, 0.64, 4.40, 2)
	_pop_rail_x(st, xf, 2.42, 4.50, 0.64, 4.40, 2)
	_pop_rail_z(st, xf, -2.38, 0.64, 4.45, 6.72, 2)
	_pop_rail_z(st, xf, 2.38, 0.64, 4.45, 6.72, 2)

	# Wide granite entrance steps descending from portico to Zen courtyard
	for i in 4:
		var sy := 0.52 - float(i) * 0.21
		var sz0 := 6.86 + float(i) * 0.34
		_box5(st, xf, -1.62, 1.62, -0.38, sy, sz0, sz0 + 0.38, GRANITE_LIGHT, F_STONE, 0.0)
	_box5(st, xf, -1.92, -1.62, -0.40, 0.68, 6.80, 8.22, GRANITE_DARK, F_STONE, 0.0)
	_box5(st, xf, 1.62, 1.92, -0.40, 0.68, 6.80, 8.22, GRANITE_DARK, F_STONE, 0.0)

	# --- B. Sanctuary core: Keyaki columns, shoji lattice doors & white shikkui frieze ---
	_col4(st, xf, -3.45, 3.45, 0.64, 2.52, -3.45, 3.45, SHOJI_PAPER, F_MATTE)
	_col4(st, xf, -3.52, 3.52, 2.52, 3.22, -3.52, 3.52, SHIKKUI_WHITE, F_MATTE)
	# Dark keyaki sill, mid-transom & top tie beams (nuki / keta)
	_box5(st, xf, -3.62, 3.62, 0.64, 0.80, -3.62, 3.62, KEYAKI_DARK, F_MATTE, 0.0)
	_box(st, xf, -3.64, 3.64, 2.44, 2.60, -3.64, 3.64, KEYAKI_WOOD, F_MATTE, 0.0)
	_box(st, xf, -3.66, 3.66, 3.16, 3.34, -3.66, 3.66, KEYAKI_WOOD, F_MATTE, 0.0)

	# Perimeter Keyaki columns (12 posts) + corner/front stepped tokyo eave brackets
	for bx: float in [-3.52, -1.18, 1.18, 3.52]:
		for bz: float in [-3.52, -1.18, 1.18, 3.52]:
			if absf(bx) < 3.0 and absf(bz) < 3.0:
				continue
			_col4(st, xf, bx - 0.13, bx + 0.13, 0.64, 3.20, bz - 0.13, bz + 0.13, KEYAKI_WOOD, F_MATTE)
			if absf(bx) > 3.0 and absf(bz) > 3.0:
				_col4(st, xf, bx - 0.24, bx + 0.24, 3.08, 3.28, bz - 0.24, bz + 0.24, KEYAKI_DARK, F_MATTE)

	# Crisp flush exterior cedar shoji kumiko lattice strips (2 tris per strip!) + warm glowing transoms
	for cx: float in [-2.35, 0.0, 2.35]:
		_quad_pz(st, xf, cx - 0.04, cx + 0.04, 0.80, 2.44, 3.47, KEYAKI_DARK, F_MATTE, 0.0)
		_quad_nz(st, xf, cx - 0.04, cx + 0.04, 0.80, 2.44, -3.47, KEYAKI_DARK, F_MATTE, 0.0)
	for cz: float in [-2.35, 0.0, 2.35]:
		_quad_px(st, xf, 3.47, 0.80, 2.44, cz - 0.04, cz + 0.04, KEYAKI_DARK, F_MATTE, 0.0)
		_quad_nx(st, xf, -3.47, 0.80, 2.44, cz - 0.04, cz + 0.04, KEYAKI_DARK, F_MATTE, 0.0)
	for ry: float in [1.35, 1.92]:
		_quad_pz(st, xf, -3.46, 3.46, ry - 0.035, ry + 0.035, 3.48, KEYAKI_DARK, F_MATTE, 0.0)
		_quad_nz(st, xf, -3.46, 3.46, ry - 0.035, ry + 0.035, -3.48, KEYAKI_DARK, F_MATTE, 0.0)
		_quad_px(st, xf, 3.48, ry - 0.035, ry + 0.035, -3.46, 3.46, KEYAKI_DARK, F_MATTE, 0.0)
		_quad_nx(st, xf, -3.48, ry - 0.035, ry + 0.035, -3.46, 3.46, KEYAKI_DARK, F_MATTE, 0.0)
	# Warm glowing shoji transom panels (subtle ivory day, warm amber lantern glow at night!)
	_quad_pz(st, xf, -1.02, 1.02, 2.02, 2.40, 3.49, LAMP_WARM, F_LAMP, 0.0)
	_quad_px(st, xf, 3.49, 2.02, 2.40, -1.02, 1.02, LAMP_WARM, F_LAMP, 0.0)
	_quad_nx(st, xf, -3.49, 2.02, 2.40, -1.02, 1.02, LAMP_WARM, F_LAMP, 0.0)

	# Front entrance portico (genkan) stout keyaki pillars, tie beams & hengaku name plaque
	for px: float in [-2.26, 2.26]:
		_col4(st, xf, px - 0.16, px + 0.16, 0.64, 3.12, 6.46, 6.78, KEYAKI_WOOD, F_MATTE)
		_col4(st, xf, px - 0.24, px + 0.24, 2.94, 3.14, 6.38, 6.86, KEYAKI_DARK, F_MATTE)
		_box(st, xf, px - 0.13, px + 0.13, 2.86, 3.12, 3.50, 6.72, KEYAKI_WOOD, F_MATTE, 0.0)
	_box(st, xf, -2.46, 2.46, 2.86, 3.14, 6.48, 6.76, KEYAKI_WOOD, F_MATTE, 0.0)
	# Lacquered cedar hengaku plaque board with gilded brass border
	_box5(st, xf, -1.16, 1.16, 2.66, 3.24, 6.74, 6.86, GOLD_FINIAL, F_METAL, 0.0)
	_quad_pz(st, xf, -1.08, 1.08, 2.72, 3.18, 6.88, PLAQUE_DARK, F_MATTE, 0.0)

	# --- C. Curved Flared 3-Tier Dark-Slate Irimoya Temple Roof ---
	_quad_ny(st, xf, -5.50, 5.50, -5.40, 5.40, 3.24, HINOKI_WOOD, F_MATTE, 0.0)
	_quad_ny(st, xf, -2.75, 2.75, 4.30, 7.25, 3.04, HINOKI_WOOD, F_MATTE, 0.0)

	# Tier 1 & Tier 2: Concave flared hipped roof skirt with upturned corners (sori)
	_curved_roof_tier(st, xf, 5.65, 5.55, 3.20, 3.44, 4.30, 4.20, 4.35, 4.42, TILE_SLATE)
	_curved_roof_tier(st, xf, 4.30, 4.20, 4.35, 4.42, 2.75, 2.65, 5.42, 5.45, TILE_SLATE)

	# Tier 3: Upper irimoya gable crown (ridge along X from x=-2.08..+2.08 at z=0, y=6.88)
	var gx := 2.75
	var gz := 2.65
	var rx := 2.08
	var y_col := 5.42
	var y_top := 6.88
	var n_front := Vector3(0.0, gz, y_top - y_col).normalized()
	var n_back := Vector3(0.0, gz, -(y_top - y_col)).normalized()
	_emit_quad(st, xf, Vector3(-rx, y_top, 0.0), Vector3(rx, y_top, 0.0),
		Vector3(gx, y_col, gz), Vector3(-gx, y_col, gz), n_front, TILE_SLATE, F_MATTE, 0.0)
	_emit_quad(st, xf, Vector3(rx, y_top, 0.0), Vector3(-rx, y_top, 0.0),
		Vector3(-gx, y_col, -gz), Vector3(gx, y_col, -gz), n_back, TILE_SLATE, F_MATTE, 0.0)
	_tri(st, xf, Vector3(rx, y_top, 0.0), Vector3(gx, y_col, -gz), Vector3(gx, y_col, gz), Vector3.RIGHT, SHIKKUI_WHITE, F_MATTE)
	_tri(st, xf, Vector3(-rx, y_top, 0.0), Vector3(-gx, y_col, gz), Vector3(-gx, y_col, -gz), Vector3.LEFT, SHIKKUI_WHITE, F_MATTE)
	# Dark sculpted gable verge bargeboards (hafu)
	_beam3(st, xf, Vector3(rx, y_top + 0.04, 0.0), Vector3(gx + 0.14, y_col - 0.06, gz + 0.10), 0.18, TILE_DARK, F_MATTE)
	_beam3(st, xf, Vector3(rx, y_top + 0.04, 0.0), Vector3(gx + 0.14, y_col - 0.06, -gz - 0.10), 0.18, TILE_DARK, F_MATTE)
	_beam3(st, xf, Vector3(-rx, y_top + 0.04, 0.0), Vector3(-gx - 0.14, y_col - 0.06, gz + 0.10), 0.18, TILE_DARK, F_MATTE)
	_beam3(st, xf, Vector3(-rx, y_top + 0.04, 0.0), Vector3(-gx - 0.14, y_col - 0.06, -gz - 0.10), 0.18, TILE_DARK, F_MATTE)

	# Heavy main ridge beam (omune) + 4 sweeping hip ridges (kudari-mune)
	_box5(st, xf, -rx - 0.14, rx + 0.14, y_top - 0.06, y_top + 0.28, -0.22, 0.22, TILE_RIDGE, F_MATTE, 0.0)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_beam3(st, xf, Vector3(sx * gx, y_col + 0.04, sz * gz), Vector3(sx * 4.30, 4.46, sz * 4.20), 0.19, TILE_RIDGE, F_MATTE)
			_beam3(st, xf, Vector3(sx * 4.30, 4.46, sz * 4.20), Vector3(sx * 5.72, 3.50, sz * 5.62), 0.21, TILE_RIDGE, F_MATTE)

	# Crowning Golden Lotus Finial (hoju) at apex + gilded ridge-end onigawara crests
	_box5(st, xf, -0.22, 0.22, y_top + 0.28, y_top + 0.44, -0.22, 0.22, GOLD_FINIAL, F_METAL, 0.0)
	_pyramid(st, xf, 0.0, y_top + 0.44, y_top + 0.96, 0.0, 0.16, GOLD_FINIAL, F_METAL)
	for ex: float in [-rx - 0.18, rx + 0.18]:
		_box5(st, xf, ex - 0.12, ex + 0.12, y_top + 0.12, y_top + 0.56, -0.18, 0.18, TILE_DARK, F_MATTE, 0.0)
		_box5(st, xf, ex - 0.08, ex + 0.08, y_top + 0.34, y_top + 0.64, -0.10, 0.10, GOLD_FINIAL, F_METAL, 0.0)

	# Intersecting Front Entrance Portico Gable Roof (projecting WNW over z=4.10..7.42)
	var px0 := 2.90
	var py_eave := 3.04
	var py_top := 4.78
	var pz_back := 4.10
	var pz_front := 7.42
	var pn_r := Vector3(py_top - py_eave, px0, 0.0).normalized()
	var pn_l := Vector3(-(py_top - py_eave), px0, 0.0).normalized()
	_emit_quad(st, xf, Vector3(0.0, py_top, pz_back), Vector3(0.0, py_top, pz_front),
		Vector3(px0, py_eave + 0.14, pz_front), Vector3(px0, py_eave, pz_back), pn_r, TILE_SLATE, F_MATTE, 0.0)
	_emit_quad(st, xf, Vector3(0.0, py_top, pz_front), Vector3(0.0, py_top, pz_back),
		Vector3(-px0, py_eave, pz_back), Vector3(-px0, py_eave + 0.14, pz_front), pn_l, TILE_SLATE, F_MATTE, 0.0)
	_tri(st, xf, Vector3(0.0, py_top - 0.05, pz_front - 0.16), Vector3(px0 - 0.20, py_eave + 0.08, pz_front - 0.16),
		Vector3(-px0 + 0.20, py_eave + 0.08, pz_front - 0.16), Vector3.BACK, SHIKKUI_WHITE, F_MATTE)
	_beam3(st, xf, Vector3(0.0, py_top + 0.04, pz_front + 0.04), Vector3(px0 + 0.10, py_eave + 0.10, pz_front + 0.04), 0.18, TILE_DARK, F_MATTE)
	_beam3(st, xf, Vector3(0.0, py_top + 0.04, pz_front + 0.04), Vector3(-px0 - 0.10, py_eave + 0.10, pz_front + 0.04), 0.18, TILE_DARK, F_MATTE)
	_box5(st, xf, -0.16, 0.16, py_top - 0.04, py_top + 0.22, pz_back, pz_front + 0.12, TILE_RIDGE, F_MATTE, 0.0)
	_box5(st, xf, -0.12, 0.12, py_top + 0.10, py_top + 0.44, pz_front + 0.02, pz_front + 0.18, GOLD_FINIAL, F_METAL, 0.0)

	# --- D. Dry Zen Gravel Courtyard (Karesansui), Stepping Stones & 4 Stone Toro Lanterns ---
	_box5(st, xf, -6.35, 6.35, -1.95, -0.32, 6.60, 12.15, GRANITE_DARK, F_STONE, 0.2)
	_quad_py(st, xf, -5.95, 5.95, 6.95, 11.75, -0.28, ZEN_GRAVEL, F_MATTE, 0.0)
	_quad_py(st, xf, -5.05, 5.05, 7.50, 11.20, -0.27, ZEN_RAKE, F_MATTE, 0.0)
	_quad_py(st, xf, -4.15, 4.15, 8.05, 10.65, -0.26, ZEN_GRAVEL, F_MATTE, 0.0)

	# Low white-plaster & dark-tile Zen screen wing walls flanking courtyard corners
	for sx: float in [-6.12, 6.12]:
		_col4(st, xf, sx - 0.16, sx + 0.16, -0.32, 0.72, 6.80, 10.15, SHIKKUI_WHITE, F_MATTE)
		_box5(st, xf, sx - 0.28, sx + 0.28, 0.72, 0.88, 6.72, 10.23, TILE_SLATE, F_MATTE, 0.0)

	# Wide granite courtyard entry steps descending toward Asia Garden & OSM way/303958494
	for i in 3:
		var sy := -0.40 - float(i) * 0.26
		var sz0 := 12.15 + float(i) * 0.48
		_box5(st, xf, -1.75, 1.75, -1.95, sy, sz0, sz0 + 0.52, GRANITE_LIGHT, F_STONE, 0.0)

	# Natural flagstone stepping stones (tobi-ishi) across Zen gravel to portico stairs
	for sz: float in [8.85, 9.80, 10.75, 11.65]:
		var ox := 0.16 if (int(sz * 10.0) % 2 == 0) else -0.16
		_box5(st, xf, ox - 0.58, ox + 0.58, -0.30, -0.20, sz - 0.30, sz + 0.30, GRANITE_DARK, F_STONE, 0.0)

	# Asymmetric Zen viewing boulders (iwakura) on moss cushions
	_zen_boulder(st, xf, -4.35, -0.28, 9.35, 0.78, 0.62)
	_zen_boulder(st, xf, 4.25, -0.28, 9.75, 0.74, 0.56)

	# 4 Carved Granite Toro Lanterns (glowing amber fireboxes at dusk/night!)
	_stone_toro(st, xf, -2.55, -0.30, 8.35)
	_stone_toro(st, xf, 2.55, -0.30, 8.35)
	_stone_toro(st, xf, -2.45, -0.30, 11.45)
	_stone_toro(st, xf, 2.45, -0.30, 11.45)


static func _pop_rail_x(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, y: float, z: float, posts: int) -> void:
	_box5(st, xf, x0, x1, y + 0.58, y + 0.68, z - 0.05, z + 0.05, KEYAKI_WOOD, F_MATTE, 0.0)
	for i in posts:
		var px := lerpf(x0, x1, float(i) / float(posts - 1))
		_col4(st, xf, px - 0.05, px + 0.05, y, y + 0.62, z - 0.05, z + 0.05, KEYAKI_DARK, F_MATTE)


static func _pop_rail_z(st: SurfaceTool, xf: Transform3D, x: float, y: float, z0: float, z1: float, posts: int) -> void:
	_box5(st, xf, x - 0.05, x + 0.05, y + 0.58, y + 0.68, z0, z1, KEYAKI_WOOD, F_MATTE, 0.0)
	for i in posts:
		var pz := lerpf(z0, z1, float(i) / float(posts - 1))
		_col4(st, xf, x - 0.05, x + 0.05, y, y + 0.62, pz - 0.05, pz + 0.05, KEYAKI_DARK, F_MATTE)


## Curved hipped Japanese roof tier with subtly upturned corner eaves (sori).
static func _curved_roof_tier(st: SurfaceTool, xf: Transform3D,
		rx0: float, rz0: float, y0_mid: float, y0_cor: float,
		rx1: float, rz1: float, y1_mid: float, y1_cor: float, col: Color) -> void:
	var ring_b := [
		Vector3(-rx0, y0_cor, rz0), Vector3(0.0, y0_mid, rz0),
		Vector3(rx0, y0_cor, rz0), Vector3(rx0, y0_mid, 0.0),
		Vector3(rx0, y0_cor, -rz0), Vector3(0.0, y0_mid, -rz0),
		Vector3(-rx0, y0_cor, -rz0), Vector3(-rx0, y0_mid, 0.0),
	]
	var ring_t := [
		Vector3(-rx1, y1_cor, rz1), Vector3(0.0, y1_mid, rz1),
		Vector3(rx1, y1_cor, rz1), Vector3(rx1, y1_mid, 0.0),
		Vector3(rx1, y1_cor, -rz1), Vector3(0.0, y1_mid, -rz1),
		Vector3(-rx1, y1_cor, -rz1), Vector3(-rx1, y1_mid, 0.0),
	]
	for i in 8:
		var j := (i + 1) % 8
		var tl: Vector3 = ring_t[i]
		var tr: Vector3 = ring_t[j]
		var br: Vector3 = ring_b[j]
		var bl: Vector3 = ring_b[i]
		var n := (br - tl).cross(tr - tl).normalized()
		if n.y < 0.0:
			n = -n
		_emit_quad(st, xf, tl, tr, br, bl, n, col, F_MATTE, 0.0)


static func _zen_boulder(st: SurfaceTool, xf: Transform3D, cx: float, y: float, cz: float, r: float, h: float) -> void:
	_quad_py(st, xf, cx - r * 1.15, cx + r * 1.15, cz - r * 1.15, cz + r * 1.15, y + 0.02, MOSS_GREEN, F_MATTE, 0.0)
	_col4(st, xf, cx - r * 0.72, cx + r * 0.72, y + 0.02, y + h * 0.50, cz - r * 0.72, cz + r * 0.72, GRANITE_DARK, F_STONE)
	_pyramid(st, xf, cx, y + h * 0.50, y + h, cz, r * 0.72, GRANITE_LIGHT, F_STONE)


static func _stone_toro(st: SurfaceTool, xf: Transform3D, cx: float, y: float, cz: float) -> void:
	_box5(st, xf, cx - 0.30, cx + 0.30, y, y + 0.16, cz - 0.30, cz + 0.30, GRANITE_DARK, F_STONE, 0.0)
	_col4(st, xf, cx - 0.12, cx + 0.12, y + 0.16, y + 0.84, cz - 0.12, cz + 0.12, GRANITE_LIGHT, F_STONE)
	_box5(st, xf, cx - 0.28, cx + 0.28, y + 0.84, y + 0.96, cz - 0.28, cz + 0.28, GRANITE_LIGHT, F_STONE, 0.0)
	_col4(st, xf, cx - 0.17, cx + 0.17, y + 0.96, y + 1.28, cz - 0.17, cz + 0.17, LAMP_WARM, F_LAMP)
	_pyramid(st, xf, cx, y + 1.28, y + 1.58, cz, 0.42, GRANITE_LIGHT, F_STONE)


# ==============================================================================
# 2. JANIE EARLE FURMAN ROSE GARDEN
# ==============================================================================

static func _build_rose_garden(st: SurfaceTool, xf: Transform3D) -> void:
	# --- A. Georgian red-brick parterre retaining apron & cruciform brick walkways ---
	_box5(st, xf, -24.0, 24.0, -1.15, 0.0, -13.2, 9.5, BRICK_DARK, F_BRICK, 0.1)

	# Perimeter low red-brick retaining wall with cream limestone coping (open at NW/SW/NE axial entries!)
	_brick_wall_x(st, xf, -24.0, -2.2, -0.05, 0.52, -13.15)
	_brick_wall_x(st, xf, 2.2, 24.0, -0.05, 0.52, -13.15)
	_brick_wall_z(st, xf, -23.85, -0.05, 0.52, -13.0, -1.6)
	_brick_wall_z(st, xf, -23.85, -0.05, 0.52, 1.6, 9.4)
	_brick_wall_z(st, xf, 23.85, -0.05, 0.52, -13.0, -1.6)
	_brick_wall_z(st, xf, 23.85, -0.05, 0.52, 1.6, 9.4)

	# NW lakeside overlook limestone steps descending toward Furman Lake Trail lawn
	for i in 3:
		var sy := -0.04 - float(i) * 0.16
		var sz := -13.25 - float(i) * 0.36
		_box5(st, xf, -2.25, 2.25, -0.85, sy, sz - 0.38, sz, LIMESTONE, F_STONE, 0.0)

	# Formal warm red-brick cruciform & cross walkways (matching 2024 orthophoto parterre!)
	_quad_py(st, xf, -23.8, 23.8, -1.25, 1.25, 0.03, BRICK_PAVER, F_MATTE, 0.0)
	_quad_py(st, xf, -1.30, 1.30, -13.1, 9.4, 0.035, BRICK_PAVER, F_MATTE, 0.0)
	_quad_py(st, xf, -12.75, -11.15, -12.9, 9.3, 0.032, BRICK_PAVER, F_MATTE, 0.0)
	_quad_py(st, xf, 11.15, 12.75, -12.9, 9.3, 0.032, BRICK_PAVER, F_MATTE, 0.0)
	_quad_py(st, xf, -23.6, 23.6, -12.9, -11.9, 0.028, BRICK_PAVER, F_MATTE, 0.0)
	_quad_py(st, xf, -23.6, 23.6, 8.3, 9.4, 0.028, BRICK_PAVER, F_MATTE, 0.0)

	# Central circular brick promenade ring (12-seg smooth ring) + circular clipped boxwood collar
	_annulus_py(st, xf, 0.0, 0.0, 3.45, 6.25, 0.045, 12, BRICK_PAVER, F_MATTE)
	_ring_hedge_arcs(st, xf, 0.0, 0.0, 2.65, 3.38, 0.04, 0.56)
	# Elevated circular white limestone centerpiece pad for the antique gazebo
	_disk_cyl(st, xf, 0.0, 0.0, 2.62, 0.0, 0.16, 12, LIMESTONE, F_STONE)

	# --- B. 8 Symmetrical Clipped-Boxwood Rose Parterre Beds & Multi-Color Rose Blooms ---
	_rose_bed_rect(st, xf, -22.6, -13.0, -11.7, -1.45, 0)
	_rose_bed_rect(st, xf, -22.6, -13.0, 1.45, 8.15, 1)
	_rose_bed_rect(st, xf, 13.0, 22.6, -11.7, -1.45, 2)
	_rose_bed_rect(st, xf, 13.0, 22.6, 1.45, 8.15, 3)

	_rose_bed_quad(st, xf, -1.0, -1.0, 0)
	_rose_bed_quad(st, xf, 1.0, -1.0, 1)
	_rose_bed_quad(st, xf, -1.0, 1.0, 2)
	_rose_bed_quad(st, xf, 1.0, 1.0, 3)

	# 6 Manicured dark boxwood topiary globes lining the NW lakeside overlook (visible on ortho!)
	for tx: float in [-21.8, -17.4, -13.0, 13.0, 17.4, 21.8]:
		_topiary_globe(st, xf, tx, -0.04, -14.0)

	# 4 Classic teak garden benches facing the central circular gazebo ring
	for bx: float in [-6.85, 6.85]:
		for bz: float in [-4.5, 4.5]:
			_garden_bench(st, xf, bx, 0.04, bz)

	# --- C. Centerpiece: Antique 19th-Century Ornate White Wrought-Iron Domed Gazebo ---
	_build_gazebo(st, xf, 0.0, 0.16, 0.0)

	# --- D. White Arched Rose Trellis Gateways at NW Lakeside & SW/NE Axial Entrances ---
	_rose_arch_x(st, xf, 0.0, 0.03, -13.05, 1.85, 3.25)
	_rose_arch_z(st, xf, -23.65, 0.03, 0.0, 1.65, 3.15)
	_rose_arch_z(st, xf, 23.65, 0.03, 0.0, 1.65, 3.15)

	# --- E. Upper Georgian Brick Terrace, Framed Reflecting Pool & Tiered Fountain ---
	var y_up := 1.12
	_box5(st, xf, -23.9, 23.9, -0.60, y_up, 9.65, 18.25, BRICK_FURMAN, F_BRICK, 0.25)
	_quad_py(st, xf, -23.85, 23.85, 9.70, 18.20, y_up + 0.015, BRICK_PAVER, F_MATTE, 0.0)
	# Cream limestone terrace coping cap along the overlook edge (broken cleanly at twin pool stairs)
	for seg: Vector2 in [Vector2(-23.95, -7.25), Vector2(-4.95, 7.45), Vector2(9.75, 23.95)]:
		_box5(st, xf, seg.x, seg.y, y_up - 0.02, y_up + 0.12, 9.52, 9.96, LIMESTONE, F_STONE, 0.0)
	# Corner & central vista brick parapet piers with limestone caps
	for px: float in [-23.6, -7.4, 9.9, 23.6]:
		_col4(st, xf, px - 0.32, px + 0.32, y_up, y_up + 0.96, 9.48, 10.02, BRICK_FURMAN, F_BRICK)
		_box5(st, xf, px - 0.38, px + 0.38, y_up + 0.96, y_up + 1.08, 9.42, 10.08, LIMESTONE, F_STONE, 0.0)

	# Twin symmetrical brick & limestone terrace staircases flanking the reflecting pool (matching OSM ways 59434066/59434101)
	for sx: float in [-6.10, 8.60]:
		for i in 4:
			var sy := y_up - float(i + 1) * (y_up / 4.5)
			var sz := 9.65 - float(i + 1) * 0.38
			_box5(st, xf, sx - 1.10, sx + 1.10, 0.0, sy, sz, sz + 0.40, LIMESTONE, F_STONE, 0.0)

	# Brick & Limestone Reflecting Pool framing exact OSM way/59434005 (world.water[242])
	# Exact local coords: x in [-4.92..+7.44] (cx=1.26), z in [+10.93..+17.28] (cz=14.11)
	var wx0 := -5.15
	var wx1 := 7.65
	var wz0 := 10.70
	var wz1 := 17.50
	var wall_t := 0.50
	var y_rim := y_up + 0.54
	_box5(st, xf, wx0, wx1, y_up, y_rim, wz0, wz0 + wall_t, BRICK_FURMAN, F_BRICK, 0.0)
	_box5(st, xf, wx0, wx1, y_up, y_rim, wz1 - wall_t, wz1, BRICK_FURMAN, F_BRICK, 0.0)
	_box5(st, xf, wx0, wx0 + wall_t, y_up, y_rim, wz0 + wall_t, wz1 - wall_t, BRICK_FURMAN, F_BRICK, 0.0)
	_box5(st, xf, wx1 - wall_t, wx1, y_up, y_rim, wz0 + wall_t, wz1 - wall_t, BRICK_FURMAN, F_BRICK, 0.0)
	# Cream limestone coping cap ledges around the reflecting pool
	_box5(st, xf, wx0 - 0.08, wx1 + 0.08, y_rim, y_rim + 0.12, wz0 - 0.06, wz0 + wall_t + 0.06, LIMESTONE, F_STONE, 0.0)
	_box5(st, xf, wx0 - 0.08, wx1 + 0.08, y_rim, y_rim + 0.12, wz1 - wall_t - 0.06, wz1 + 0.06, LIMESTONE, F_STONE, 0.0)
	_box5(st, xf, wx0 - 0.08, wx0 + wall_t + 0.06, y_rim, y_rim + 0.12, wz0 + wall_t, wz1 - wall_t, LIMESTONE, F_STONE, 0.0)
	_box5(st, xf, wx1 - wall_t - 0.06, wx1 + 0.08, y_rim, y_rim + 0.12, wz0 + wall_t, wz1 - wall_t, LIMESTONE, F_STONE, 0.0)
	# Rippling animated fountain water plane (F_WATER = 15.0) cleanly above terrain
	_quad_py(st, xf, wx0 + wall_t, wx1 - wall_t, wz0 + wall_t, wz1 - wall_t, y_up + 0.42, FOUNTAIN_WATER, F_WATER, 0.0)

	# Classical 2-tier limestone pedestal fountain centered in the reflecting pool
	var fcx := 1.26
	var fcz := 14.11
	_disk_cyl(st, xf, fcx, fcz, 1.05, y_up + 0.05, y_up + 0.62, 6, LIMESTONE, F_STONE)
	_col4(st, xf, fcx - 0.28, fcx + 0.28, y_up + 0.62, y_up + 1.38, fcz - 0.28, fcz + 0.28, LIMESTONE_SHADE, F_STONE)
	_disk_cyl(st, xf, fcx, fcz, 0.92, y_up + 1.34, y_up + 1.54, 6, LIMESTONE, F_STONE)
	_col4(st, xf, fcx - 0.16, fcx + 0.16, y_up + 1.54, y_up + 2.02, fcz - 0.16, fcz + 0.16, LIMESTONE_SHADE, F_STONE)
	_disk_cyl(st, xf, fcx, fcz, 0.50, y_up + 1.98, y_up + 2.12, 6, LIMESTONE, F_STONE)
	_pyramid(st, xf, fcx, y_up + 2.12, y_up + 2.52, fcz, 0.14, SHIKKUI_WHITE, F_WATER)

	# --- F. Twin Signature White Timber Arched Pergolas Flanking the Reflecting Pool ---
	_build_pergola(st, xf, -20.4, -7.6, y_up, 11.65, 15.35, 3, 4)
	_build_pergola(st, xf, 9.6, 21.4, y_up, 11.65, 15.35, 3, 4)

	# Dedication brick-and-bronze monument pier facing the lakeside entrance
	_col4(st, xf, -3.55, -2.55, 0.0, 1.32, -13.38, -12.78, BRICK_FURMAN, F_BRICK)
	_box5(st, xf, -3.62, -2.48, 1.32, 1.44, -13.45, -12.71, LIMESTONE, F_STONE, 0.0)
	_quad_nz(st, xf, -3.42, -2.68, 0.62, 1.18, -13.41, BRONZE_PLAQUE, F_METAL, 0.0)


static func _brick_wall_x(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, y0: float, y1: float, z: float) -> void:
	_col4(st, xf, x0, x1, y0, y1, z - 0.18, z + 0.18, BRICK_FURMAN, F_BRICK)
	_box5(st, xf, x0 - 0.04, x1 + 0.04, y1, y1 + 0.09, z - 0.23, z + 0.23, LIMESTONE, F_STONE, 0.0)


static func _brick_wall_z(st: SurfaceTool, xf: Transform3D, x: float, y0: float, y1: float, z0: float, z1: float) -> void:
	_col4(st, xf, x - 0.18, x + 0.18, y0, y1, z0, z1, BRICK_FURMAN, F_BRICK)
	_box5(st, xf, x - 0.23, x + 0.23, y1, y1 + 0.09, z0 - 0.04, z1 + 0.04, LIMESTONE, F_STONE, 0.0)


static func _rose_bed_rect(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, z0: float, z1: float, seed_i: int) -> void:
	_quad_py(st, xf, x0 + 0.45, x1 - 0.45, z0 + 0.45, z1 - 0.45, 0.05, SOIL_MULCH, F_MATTE, 0.0)
	var ht := 0.56
	var hw := 0.52
	_box5(st, xf, x0, x1, 0.02, ht, z0, z0 + hw, BOXWOOD_DARK, F_MATTE, 0.0)
	_box5(st, xf, x0, x1, 0.02, ht, z1 - hw, z1, BOXWOOD_DARK, F_MATTE, 0.0)
	_box5(st, xf, x0, x0 + hw, 0.02, ht, z0 + hw, z1 - hw, BOXWOOD_DARK, F_MATTE, 0.0)
	_box5(st, xf, x1 - hw, x1, 0.02, ht, z0 + hw, z1 - hw, BOXWOOD_DARK, F_MATTE, 0.0)
	# Lush blooming rose bush clusters (2 generous vibrant varieties per bed)
	var palette := [ROSE_RED, ROSE_PINK, ROSE_CREAM, ROSE_GOLD]
	var zm := (z0 + z1) * 0.5
	_rose_cluster(st, xf, lerpf(x0, x1, 0.32), 0.05, zm, 1.25, palette[seed_i % 4])
	_rose_cluster(st, xf, lerpf(x0, x1, 0.68), 0.05, zm, 1.25, palette[(seed_i + 2) % 4])


static func _rose_bed_quad(st: SurfaceTool, xf: Transform3D, sx: float, sz: float, seed_i: int) -> void:
	var x_in := sx * 1.45
	var x_out := sx * 10.95
	var z_in := sz * 1.45
	var z_out := sz * (11.70 if sz < 0.0 else 8.15)
	var x0 := minf(x_in, x_out)
	var x1 := maxf(x_in, x_out)
	var z0 := minf(z_in, z_out)
	var z1 := maxf(z_in, z_out)
	var ht := 0.56
	var hw := 0.52

	_box5(st, xf, x0, x1, 0.02, ht, (z0 if sz < 0.0 else z1 - hw), (z0 + hw if sz < 0.0 else z1), BOXWOOD_DARK, F_MATTE, 0.0)
	_box5(st, xf, (x0 if sx < 0.0 else x1 - hw), (x0 + hw if sx < 0.0 else x1), 0.02, ht, z0, z1, BOXWOOD_DARK, F_MATTE, 0.0)
	var cx_edge := sx * 6.35
	var cz_edge := sz * 6.35
	_box5(st, xf, minf(cx_edge, x_out), maxf(cx_edge, x_out), 0.02, ht,
		minf(z_in, z_in + sz * hw), maxf(z_in, z_in + sz * hw), BOXWOOD_DARK, F_MATTE, 0.0)
	if absf(z_out) > 6.5:
		_box5(st, xf, minf(x_in, x_in + sx * hw), maxf(x_in, x_in + sx * hw), 0.02, ht,
			minf(cz_edge, z_out), maxf(cz_edge, z_out), BOXWOOD_DARK, F_MATTE, 0.0)
	# Beveled inner boxwood hedge hugging the circular promenade
	var p0 := Vector3(sx * 6.35, 0.28, sz * 1.65)
	var p1 := Vector3(sx * 5.05, 0.28, sz * 4.35)
	var p2 := Vector3(sx * 1.65, 0.28, sz * 6.35)
	_beam3(st, xf, p0, p1, 0.54, BOXWOOD_DARK, F_MATTE)
	_beam3(st, xf, p1, p2, 0.54, BOXWOOD_DARK, F_MATTE)

	var palette := [ROSE_RED, ROSE_PINK, ROSE_CREAM, ROSE_GOLD]
	_rose_cluster(st, xf, sx * 8.4, 0.04, sz * 4.2, 1.05, palette[seed_i % 4])
	_rose_cluster(st, xf, sx * 5.5, 0.04, sz * (6.6 if sz > 0.0 else 8.8), 1.05, palette[(seed_i + 2) % 4])


static func _rose_cluster(st: SurfaceTool, xf: Transform3D, cx: float, y: float, cz: float, r: float, bloom: Color) -> void:
	# Lush leafy rose mound + sculpted floral crown (only 12 tris per cluster!)
	_col4(st, xf, cx - r * 0.72, cx + r * 0.72, y, y + 0.54, cz - r * 0.72, cz + r * 0.72, ROSE_LEAF, F_MATTE)
	_pyramid(st, xf, cx, y + 0.52, y + 0.96, cz, r * 0.74, bloom, F_MATTE)


static func _topiary_globe(st: SurfaceTool, xf: Transform3D, cx: float, y: float, cz: float) -> void:
	_col4(st, xf, cx - 0.14, cx + 0.14, y, y + 0.42, cz - 0.14, cz + 0.14, KEYAKI_DARK, F_MATTE)
	_col4(st, xf, cx - 0.72, cx + 0.72, y + 0.42, y + 1.44, cz - 0.72, cz + 0.72, BOXWOOD_DARK, F_MATTE)
	_pyramid(st, xf, cx, y + 1.44, y + 1.88, cz, 0.72, BOXWOOD_TOP, F_MATTE)


static func _garden_bench(st: SurfaceTool, xf: Transform3D, cx: float, y: float, cz: float) -> void:
	_box5(st, xf, cx - 0.28, cx + 0.28, y + 0.40, y + 0.49, cz - 0.85, cz + 0.85, BENCH_WOOD, F_MATTE, 0.0)
	var bx := cx + (0.24 if cx > 0.0 else -0.24)
	_box5(st, xf, bx - 0.04, bx + 0.04, y + 0.48, y + 0.86, cz - 0.85, cz + 0.85, BENCH_WOOD, F_MATTE, 0.0)
	_col4(st, xf, cx - 0.24, cx + 0.24, y, y + 0.40, cz - 0.76, cz - 0.66, KEYAKI_DARK, F_METAL)
	_col4(st, xf, cx - 0.24, cx + 0.24, y, y + 0.40, cz + 0.66, cz + 0.76, KEYAKI_DARK, F_METAL)


static func _ring_hedge_arcs(st: SurfaceTool, xf: Transform3D, cx: float, cz: float, r0: float, r1: float, y0: float, y1: float) -> void:
	var rm := (r0 + r1) * 0.5
	var thick := r1 - r0
	for q in 4:
		var a0 := float(q) * (PI * 0.5) + 0.36
		var a1 := float(q + 1) * (PI * 0.5) - 0.36
		var p0 := Vector3(cx + cos(a0) * rm, (y0 + y1) * 0.5, cz + sin(a0) * rm)
		var p1 := Vector3(cx + cos(a1) * rm, (y0 + y1) * 0.5, cz + sin(a1) * rm)
		_beam3(st, xf, p0, p1, thick, BOXWOOD_DARK, F_MATTE)


## Antique 19th-Century Ornate White Wrought-Iron & Timber Domed Gazebo.
static func _build_gazebo(st: SurfaceTool, xf: Transform3D, cx: float, y0: float, cz: float) -> void:
	var r := 2.28
	var y_eave := y0 + 2.98
	var n := 8
	var pts: Array[Vector2] = []
	for i in n:
		var ang := float(i) * (TAU / float(n)) + (PI / 8.0)
		pts.append(Vector2(cx + cos(ang) * r, cz + sin(ang) * r))

	# 8 slender octagonal iron columns + frieze ring + balustrade on 4 diagonal bays (4 axial bays open!)
	for i in n:
		var p: Vector2 = pts[i]
		var q: Vector2 = pts[(i + 1) % n]
		_col4(st, xf, p.x - 0.08, p.x + 0.08, y0, y_eave + 0.06, p.y - 0.08, p.y + 0.08, WHITE_IRON, F_METAL)
		_beam3(st, xf, Vector3(p.x, y_eave, p.y), Vector3(q.x, y_eave, q.y), 0.14, WHITE_IRON, F_METAL)
		if i % 2 == 0:
			_beam3(st, xf, Vector3(p.x, y0 + 0.86, p.y), Vector3(q.x, y0 + 0.86, q.y), 0.08, WHITE_IRON, F_METAL)
			var mid := (p + q) * 0.5
			_col4(st, xf, mid.x - 0.04, mid.x + 0.04, y0, y0 + 0.86, mid.y - 0.04, mid.y + 0.04, WHITE_IRON, F_METAL)

	# Openwork 2-tier curved ogive wrought-iron cupola dome (8 arched ribs + mid ring + spire finial!)
	var r1 := r * 0.68
	var y1 := y_eave + 1.48
	var y_cup := y_eave + 2.55
	var y_tip := y_eave + 3.18
	for i in n:
		var ang := float(i) * (TAU / float(n)) + (PI / 8.0)
		var ang_n := float((i + 1) % n) * (TAU / float(n)) + (PI / 8.0)
		var c0 := Vector3(cx + cos(ang) * r, y_eave + 0.06, cz + sin(ang) * r)
		var c1 := Vector3(cx + cos(ang) * r1, y1, cz + sin(ang) * r1)
		var top := Vector3(cx, y_cup, cz)
		_beam3(st, xf, c0, c1, 0.08, WHITE_IRON, F_METAL)
		_beam3(st, xf, c1, top, 0.065, WHITE_IRON, F_METAL)
		var c1n := Vector3(cx + cos(ang_n) * r1, y1, cz + sin(ang_n) * r1)
		_beam3(st, xf, c1, c1n, 0.055, WHITE_IRON, F_METAL)
	# Crown spire finial & warm hanging central pendant lantern
	_pyramid(st, xf, cx, y_cup - 0.04, y_tip, cz, 0.16, WHITE_IRON, F_METAL)
	_col4(st, xf, cx - 0.16, cx + 0.16, y_eave - 0.62, y_eave - 0.30, cz - 0.16, cz + 0.16, LAMP_WARM, F_LAMP)


## Classic Furman White Timber Arched Garden Pergola on Brick Plinth Piers.
static func _build_pergola(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, y0: float, z0: float, z1: float, piers: int, arches: int) -> void:
	var zm := (z0 + z1) * 0.5
	var y_beam := y0 + 2.88
	var y_arch := y0 + 3.68
	# Longitudinal white carrying beams & overhead barrel-arch purlins
	_box(st, xf, x0 - 0.38, x1 + 0.38, y_beam - 0.12, y_beam + 0.12, z0 - 0.10, z0 + 0.10, WHITE_TIMBER, F_MATTE, 0.0)
	_box(st, xf, x0 - 0.38, x1 + 0.38, y_beam - 0.12, y_beam + 0.12, z1 - 0.10, z1 + 0.10, WHITE_TIMBER, F_MATTE, 0.0)
	_box5(st, xf, x0 - 0.32, x1 + 0.32, y_arch - 0.06, y_arch + 0.08, zm - 0.07, zm + 0.07, WHITE_TIMBER, F_MATTE, 0.0)
	_box5(st, xf, x0 - 0.32, x1 + 0.32, y_beam + 0.56, y_beam + 0.68, lerpf(z0, zm, 0.45) - 0.05, lerpf(z0, zm, 0.45) + 0.05, WHITE_TIMBER, F_MATTE, 0.0)
	_box5(st, xf, x0 - 0.32, x1 + 0.32, y_beam + 0.56, y_beam + 0.68, lerpf(z1, zm, 0.45) - 0.05, lerpf(z1, zm, 0.45) + 0.05, WHITE_TIMBER, F_MATTE, 0.0)

	# Columns on Georgian red-brick pier plinths
	for i in piers:
		var px := lerpf(x0, x1, float(i) / float(piers - 1))
		for pz: float in [z0, z1]:
			_box5(st, xf, px - 0.25, px + 0.25, y0, y0 + 0.78, pz - 0.25, pz + 0.25, BRICK_FURMAN, F_BRICK, 0.0)
			_col4(st, xf, px - 0.12, px + 0.12, y0 + 0.78, y_beam, pz - 0.12, pz + 0.12, WHITE_TIMBER, F_MATTE)
	# Graceful 3-segment barrel-arched rafters spanning z0..z1 + warm pendant lantern globes
	for j in arches:
		var ax := lerpf(x0, x1, float(j) / float(arches - 1))
		var p_a := Vector3(ax, y_beam + 0.06, z0 - 0.24)
		var p_b := Vector3(ax, y_arch - 0.06, lerpf(z0, zm, 0.55))
		var p_c := Vector3(ax, y_arch - 0.06, lerpf(z1, zm, 0.55))
		var p_d := Vector3(ax, y_beam + 0.06, z1 + 0.24)
		_beam3(st, xf, p_a, p_b, 0.12, WHITE_TIMBER, F_MATTE)
		_beam3(st, xf, p_b, p_c, 0.12, WHITE_TIMBER, F_MATTE)
		_beam3(st, xf, p_c, p_d, 0.12, WHITE_TIMBER, F_MATTE)
		if j == 1 or j == arches - 2:
			_col4(st, xf, ax - 0.11, ax + 0.11, y_arch - 0.34, y_arch - 0.10, zm - 0.11, zm + 0.11, LAMP_WARM, F_LAMP)


## White timber arched rose gateway spanning an entrance along X (facing +/-Z).
static func _rose_arch_x(st: SurfaceTool, xf: Transform3D, cx: float, y0: float, cz: float, hw: float, h: float) -> void:
	for sx: float in [-hw, hw]:
		_col4(st, xf, cx + sx - 0.10, cx + sx + 0.10, y0, y0 + h - 0.68, cz - 0.16, cz + 0.16, WHITE_TIMBER, F_MATTE)
	var a := Vector3(cx - hw, y0 + h - 0.68, cz)
	var b := Vector3(cx - hw * 0.45, y0 + h - 0.06, cz)
	var c := Vector3(cx + hw * 0.45, y0 + h - 0.06, cz)
	var d := Vector3(cx + hw, y0 + h - 0.68, cz)
	_beam3(st, xf, a, b, 0.15, WHITE_TIMBER, F_MATTE)
	_beam3(st, xf, b, c, 0.15, WHITE_TIMBER, F_MATTE)
	_beam3(st, xf, c, d, 0.15, WHITE_TIMBER, F_MATTE)
	# Climbing rose accents on arch shoulders
	_box5(st, xf, cx - hw - 0.18, cx - hw + 0.22, y0 + 1.65, y0 + 2.25, cz - 0.24, cz + 0.24, ROSE_RED, F_MATTE, 0.0)
	_box5(st, xf, cx + hw - 0.22, cx + hw + 0.18, y0 + 1.65, y0 + 2.25, cz - 0.24, cz + 0.24, ROSE_PINK, F_MATTE, 0.0)


## White timber arched rose gateway spanning an entrance along Z (facing +/-X).
static func _rose_arch_z(st: SurfaceTool, xf: Transform3D, cx: float, y0: float, cz: float, hw: float, h: float) -> void:
	for sz: float in [-hw, hw]:
		_col4(st, xf, cx - 0.16, cx + 0.16, y0, y0 + h - 0.68, cz + sz - 0.10, cz + sz + 0.10, WHITE_TIMBER, F_MATTE)
	var a := Vector3(cx, y0 + h - 0.68, cz - hw)
	var b := Vector3(cx, y0 + h - 0.06, cz - hw * 0.45)
	var c := Vector3(cx, y0 + h - 0.06, cz + hw * 0.45)
	var d := Vector3(cx, y0 + h - 0.68, cz + hw)
	_beam3(st, xf, a, b, 0.15, WHITE_TIMBER, F_MATTE)
	_beam3(st, xf, b, c, 0.15, WHITE_TIMBER, F_MATTE)
	_beam3(st, xf, c, d, 0.15, WHITE_TIMBER, F_MATTE)


# ==============================================================================
# DISTANCE-CULLED SIGNAGE & PLAQUES
# ==============================================================================

static func _build_signs(root: Node3D, pop_xf: Transform3D, rg_xf: Transform3D) -> void:
	var head_f: Font = FONTS.heading()
	var caps_f: Font = FONTS.caps()
	var bold_f: Font = FONTS.bold()

	# 1. Place of Peace plaques (in POP local coordinates)
	var pop_signs := Node3D.new()
	pop_signs.name = "PlaceOfPeace_signs"
	pop_signs.transform = pop_xf
	root.add_child(pop_signs)
	_label(pop_signs, "PLACE OF PEACE", Vector3(0.0, 3.01, 6.94), 0.0, 1.96, Color("f6d47a"), head_f, SIGN_FAR, 5, Color("1a120b"))
	_label(pop_signs, "HEIWA-NO-HI  •  NAGOYA 1984", Vector3(0.0, 2.81, 6.94), 0.0, 1.72, Color("f0e6d2"), caps_f, SIGN_NEAR, 3, Color("1a120b"))

	# 2. Janie Earle Furman Rose Garden plaques (in RG local coordinates)
	var rg_signs := Node3D.new()
	rg_signs.name = "RoseGarden_signs"
	rg_signs.transform = rg_xf
	root.add_child(rg_signs)
	_label(rg_signs, "JANIE EARLE FURMAN", Vector3(-3.05, 1.01, -13.46), PI, 0.68, Color("f6e4b8"), caps_f, SIGN_NEAR, 3, Color("1b130c"))
	_label(rg_signs, "ROSE GARDEN  •  1961", Vector3(-3.05, 0.82, -13.46), PI, 0.62, Color("e8d29c"), bold_f, SIGN_NEAR, 3, Color("1b130c"))
	_label(rg_signs, "JANIE EARLE FURMAN ROSE GARDEN", Vector3(0.0, 3.46, -13.18), PI, 3.45, Color("fffaf0"), head_f, SIGN_FAR, 5, Color("241914"))


# ==============================================================================
# LOW-LEVEL TRANSFORMED GEOMETRY PRIMITIVES (ONE JOINED SURFACETOOL MESH)
# ==============================================================================

static func _annulus_py(st: SurfaceTool, xf: Transform3D, cx: float, cz: float, r0: float, r1: float, y: float, segs: int, col: Color, fin: float) -> void:
	for i in segs:
		var a0 := float(i) * (TAU / float(segs))
		var a1 := float(i + 1) * (TAU / float(segs))
		var p00 := Vector3(cx + cos(a0) * r0, y, cz + sin(a0) * r0)
		var p01 := Vector3(cx + cos(a1) * r0, y, cz + sin(a1) * r0)
		var p11 := Vector3(cx + cos(a1) * r1, y, cz + sin(a1) * r1)
		var p10 := Vector3(cx + cos(a0) * r1, y, cz + sin(a0) * r1)
		_emit_quad(st, xf, p00, p01, p11, p10, Vector3.UP, col, fin, 0.0)


static func _disk_cyl(st: SurfaceTool, xf: Transform3D, cx: float, cz: float, r: float, y0: float, y1: float, segs: int, col: Color, fin: float) -> void:
	var top_c := Vector3(cx, y1, cz)
	for i in segs:
		var a0 := float(i) * (TAU / float(segs))
		var a1 := float(i + 1) * (TAU / float(segs))
		var x0 := cx + cos(a0) * r
		var z0 := cz + sin(a0) * r
		var x1 := cx + cos(a1) * r
		var z1 := cz + sin(a1) * r
		_tri(st, xf, top_c, Vector3(x0, y1, z0), Vector3(x1, y1, z1), Vector3.UP, col, fin)
		var am := (a0 + a1) * 0.5
		var n := Vector3(cos(am), 0.0, sin(am))
		_emit_quad(st, xf, Vector3(x1, y1, z1), Vector3(x0, y1, z0), Vector3(x0, y0, z0), Vector3(x1, y0, z1), n, col, fin, 0.0)


static func _pyramid(st: SurfaceTool, xf: Transform3D, cx: float, y_base: float, y_top: float, cz: float, r: float, col: Color, fin: float) -> void:
	var apex := Vector3(cx, y_top, cz)
	var c0 := Vector3(cx - r, y_base, cz - r)
	var c1 := Vector3(cx + r, y_base, cz - r)
	var c2 := Vector3(cx + r, y_base, cz + r)
	var c3 := Vector3(cx - r, y_base, cz + r)
	_tri(st, xf, apex, c1, c0, (c1 - apex).cross(c0 - apex).normalized(), col, fin)
	_tri(st, xf, apex, c2, c1, (c2 - apex).cross(c1 - apex).normalized(), col, fin)
	_tri(st, xf, apex, c3, c2, (c3 - apex).cross(c2 - apex).normalized(), col, fin)
	_tri(st, xf, apex, c0, c3, (c0 - apex).cross(c3 - apex).normalized(), col, fin)


## Lean 3-sided ridge/rib prism (6 tris) for roof ridges, hedges & slender iron/timber ribs.
static func _beam3(st: SurfaceTool, xf: Transform3D, a: Vector3, b: Vector3, thick: float, col: Color, fin: float) -> void:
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
	_emit_quad(st, xf, a - side + up, b - side + up, b + side + up, a + side + up, up.normalized(), col, fin, 0.0)
	_emit_quad(st, xf, a - side - up, b - side - up, b - side + up, a - side + up, -side.normalized(), col, fin, 0.0)
	_emit_quad(st, xf, a + side + up, b + side + up, b + side - up, a + side - up, side.normalized(), col, fin, 0.0)


## Full 6-sided box (12 tris) for floating beams & soffit decks.
static func _box(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, col: Color, fin: float, seed: float) -> void:
	_box5(st, xf, x0, x1, y0, y1, z0, z1, col, fin, seed)
	_quad_ny(st, xf, x0, x1, z0, z1, y0, col, fin, seed)


## Grounded 5-sided box (10 tris — omits buried bottom face).
static func _box5(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, col: Color, fin: float, seed: float) -> void:
	_quad_pz(st, xf, x0, x1, y0, y1, z1, col, fin, seed)
	_quad_nz(st, xf, x0, x1, y0, y1, z0, col, fin, seed)
	_quad_px(st, xf, x1, y0, y1, z0, z1, col, fin, seed)
	_quad_nx(st, xf, x0, y0, y1, z0, z1, col, fin, seed)
	_quad_py(st, xf, x0, x1, z0, z1, y1, col, fin, seed)


## Vertical 4-sided column/wall shaft (8 tris — omits buried top & bottom caps).
static func _col4(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, col: Color, fin: float) -> void:
	_quad_pz(st, xf, x0, x1, y0, y1, z1, col, fin, 0.0)
	_quad_nz(st, xf, x0, x1, y0, y1, z0, col, fin, 0.0)
	_quad_px(st, xf, x1, y0, y1, z0, z1, col, fin, 0.0)
	_quad_nx(st, xf, x0, y0, y1, z0, z1, col, fin, 0.0)


static func _quad_pz(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, y0: float, y1: float, z: float, col: Color, fin: float, seed: float) -> void:
	_emit_quad(st, xf, Vector3(x0, y1, z), Vector3(x1, y1, z), Vector3(x1, y0, z), Vector3(x0, y0, z), Vector3.BACK, col, fin, seed)


static func _quad_nz(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, y0: float, y1: float, z: float, col: Color, fin: float, seed: float) -> void:
	_emit_quad(st, xf, Vector3(x1, y1, z), Vector3(x0, y1, z), Vector3(x0, y0, z), Vector3(x1, y0, z), Vector3.FORWARD, col, fin, seed)


static func _quad_px(st: SurfaceTool, xf: Transform3D, x: float, y0: float, y1: float, z0: float, z1: float, col: Color, fin: float, seed: float) -> void:
	_emit_quad(st, xf, Vector3(x, y1, z1), Vector3(x, y1, z0), Vector3(x, y0, z0), Vector3(x, y0, z1), Vector3.RIGHT, col, fin, seed)


static func _quad_nx(st: SurfaceTool, xf: Transform3D, x: float, y0: float, y1: float, z0: float, z1: float, col: Color, fin: float, seed: float) -> void:
	_emit_quad(st, xf, Vector3(x, y1, z0), Vector3(x, y1, z1), Vector3(x, y0, z1), Vector3(x, y0, z0), Vector3.LEFT, col, fin, seed)


static func _quad_py(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, z0: float, z1: float, y: float, col: Color, fin: float, seed: float) -> void:
	_emit_quad(st, xf, Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1), Vector3.UP, col, fin, seed)


static func _quad_ny(st: SurfaceTool, xf: Transform3D, x0: float, x1: float, z0: float, z1: float, y: float, col: Color, fin: float, seed: float) -> void:
	_emit_quad(st, xf, Vector3(x0, y, z1), Vector3(x1, y, z1), Vector3(x1, y, z0), Vector3(x0, y, z0), Vector3.DOWN, col, fin, seed)


static func _emit_quad(st: SurfaceTool, xf: Transform3D, tl: Vector3, tr: Vector3, br: Vector3, bl: Vector3, normal: Vector3, col: Color, fin: float, seed: float) -> void:
	var n := (xf.basis * normal).normalized()
	var uv2 := Vector2(fin / 16.0, seed)
	var v0 := xf * tl
	var v1 := xf * tr
	var v2 := xf * br
	var v3 := xf * bl
	st.set_color(col)
	st.set_normal(n)
	st.set_uv2(uv2)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(v0)
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(v1)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(v2)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(v0)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(v2)
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(v3)


static func _tri(st: SurfaceTool, xf: Transform3D, a: Vector3, b: Vector3, c: Vector3, normal: Vector3, col: Color, fin: float) -> void:
	var n := (xf.basis * normal).normalized()
	var uv2 := Vector2(fin / 16.0, 0.0)
	st.set_color(col)
	st.set_normal(n)
	st.set_uv2(uv2)
	st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(xf * a)
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(xf * b)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(xf * c)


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
