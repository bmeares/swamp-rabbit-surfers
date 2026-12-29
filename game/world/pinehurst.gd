extends RefCounted
## Mid-century modern hillside residence on Pinehurst Drive (c. 1955).
## Stylized unbranded exterior based on the 2017/2018 Greenville Historic
## Resources Survey (p. 115), county building footprint #280 and 2026 aerial.
## Local frame is cardinal: +X east, +Y up, +Z south toward Pinehurst Drive.
const M = preload("res://world/civic_mesh.gd")

const ORIGIN := Vector2(1337.7, -3586.1)
const FRAME := Basis.IDENTITY

# Palette tuned for pickwick.gdshader:
#   a < 0.25 : warm emissive lamps
#   a < 0.50 : glossy architectural glass with warm evening interior glow
#   a < 0.75 : running-bond brick (UV in metres)
#   a >= 0.75: matte wood, roof, concrete, stone, mulch and foliage
const BRICK := Color("b89c7aa0")       # warm golden-buff Roman/mid-century brick
const BRICK_BASE := Color("9a7f62a0")  # shaded raised-basement brick
const BRICK_WARM := Color("c4a782a0")  # sunlit chimney & front-pier brick
const CEDAR := Color("8d5d3b")         # warm natural cedar siding & deck boards
const CEDAR_DARK := Color("6d462d")    # soffit wood & deep deck planks
const EAVE := Color("2e241f")          # deep espresso-brown fascia, mullions & posts
const EAVE_TRIM := Color("42352e")     # secondary dark bronze trim & deck slats
const ROOF := Color("ebe4d3")          # pale warm gravel/membrane roof top
const ROOF_SHADE := Color("d6cebc")    # secondary low-slope roof plane
const GLASS := Color("22353d65")       # deep dark-tinted mid-century glass
const GLASS_HI := Color("3b586265")    # angled sky-reflection band on glass
const CONCRETE := Color("d5cfc2")      # pale concrete driveway & carport slab
const WALK_STONE := Color("c7b799")    # warm buff flagstone front walkway & steps
const WALK_EDGE := Color("9a8669")     # walkway border curb & stair risers
const MULCH := Color("4c3b2f")         # dark pine-bark foundation mulch beds
const LAMP_GLOW := Color("ffe3a031")   # warm evening lamp glow (a < 0.25)

# Vertical datum (local y = 0 is terrain height at ORIGIN, ~16.01 m).
const MAIN_Y := 1.35
const DECK_Y := 1.35
const DECK_SOFFIT := 1.06
const MAIN_EAVE_Y := 4.20
const MAIN_RIDGE_Y := 5.45
const WEST_EAVE_Y := 4.08
const WEST_RIDGE_Y := 4.68

# Horizontal plan (local metres from ORIGIN), fitted to county footprint #280.
const MAIN_L := -8.65
const MAIN_R := 5.15
const MAIN_F := 8.65
const MAIN_B := -8.10
const RIDGE_X := -1.75
const ROOF_L := -9.55
const ROOF_R := 6.05
const ROOF_HALF := 7.80
const ROOF_F := 9.65
const ROOF_B := -8.85

const WEST_L := -16.40
const WEST_R := -8.65
const WEST_B := -4.20
const WEST_F := 2.15
const WEST_RIDGE_Z := -1.025
const WEST_ROOF_L := -17.25
const WEST_ROOF_B := -5.00
const WEST_ROOF_F := 2.95
const WEST_ROOF_HALF := 3.975

const BAY_L := 3.65
const BAY_R := 7.25
const BAY_B := -2.60
const BAY_F := 1.60

const DECK_L := 5.15
const DECK_R := 10.45
const DECK_B := 1.60
const DECK_F := 9.15

static func site(x: float, z: float) -> Vector2:
	return ORIGIN + Vector2(x, z)

static func _pose(w) -> Transform3D:
	return Transform3D(FRAME, w._at(ORIGIN, 0.0))

static func _main_roof_y(x: float) -> float:
	return MAIN_RIDGE_Y - (MAIN_RIDGE_Y - MAIN_EAVE_Y) * absf(x - RIDGE_X) / ROOF_HALF

static func _west_roof_y(z: float) -> float:
	return WEST_RIDGE_Y - (WEST_RIDGE_Y - WEST_EAVE_Y) * absf(z - WEST_RIDGE_Z) / WEST_ROOF_HALF

# Tree and scatter clearing for the house, lawn slope, walk and driveway.
# Keeps rear and flanking lot-line canopy intact and stops cleanly north of
# the Pinehurst Drive sidewalk (z ~ +21.3) and east of North Avondale Drive.
static func clearing() -> PackedVector2Array:
	return PackedVector2Array([
		site(-18.0, -9.6),
		site(12.6, -9.6),
		site(12.6, 11.5),
		site(14.0, 19.2),
		site(-17.8, 19.2),
	])

static func _solid(w, pose: Transform3D, at: Vector3, size: Vector3):
	var shape := BoxShape3D.new()
	shape.size = size
	w._collide(shape, pose.translated_local(at))

static func _slope(w, pose: Transform3D, x: float, width: float, a: Vector2, b: Vector2):
	var axis := Basis(Vector3.RIGHT, -a.direction_to(b).angle())
	var mid := (a + b) * 0.5
	_solid(w, pose * Transform3D(axis, Vector3(x, mid.y, mid.x)),
		Vector3(0, -0.2, 0), Vector3(width, 0.4, a.distance_to(b)))

static func _gable_col(w, pose: Transform3D, x0: float, x1: float, z0: float, z1: float,
		eave_y: float, ridge_x: float, ridge_y: float, thick := 0.28):
	var shape := ConvexPolygonShape3D.new()
	var pts := PackedVector3Array()
	for z in [z0, z1]:
		pts.append(Vector3(x0, eave_y - thick, z))
		pts.append(Vector3(x0, eave_y, z))
		pts.append(Vector3(x1, eave_y - thick, z))
		pts.append(Vector3(x1, eave_y, z))
		pts.append(Vector3(ridge_x, ridge_y - thick, z))
		pts.append(Vector3(ridge_x, ridge_y, z))
	shape.points = pts
	w._collide(shape, pose)

static func _side_gable_col(w, pose: Transform3D, x0: float, x1: float, z0: float, z1: float,
		eave_y: float, ridge_z: float, ridge_y: float, thick := 0.26):
	var shape := ConvexPolygonShape3D.new()
	var pts := PackedVector3Array()
	for x in [x0, x1]:
		pts.append(Vector3(x, eave_y - thick, z0))
		pts.append(Vector3(x, eave_y, z0))
		pts.append(Vector3(x, eave_y - thick, z1))
		pts.append(Vector3(x, eave_y, z1))
		pts.append(Vector3(x, ridge_y - thick, ridge_z))
		pts.append(Vector3(x, ridge_y, ridge_z))
	shape.points = pts
	w._collide(shape, pose)

static func reserve(w):
	var pose := _pose(w)
	# Register solid building footprints in bld_grid (leaves carport, walk and lawn open).
	for rect in [
		[MAIN_L, MAIN_R, BAY_B, MAIN_F],
		[MAIN_L, BAY_L, MAIN_B, BAY_B],
		[MAIN_R, BAY_R, BAY_B, BAY_F],
		[WEST_L, WEST_R, WEST_B, WEST_F],
	]:
		w._index_poly(PackedVector2Array([
			site(rect[0], rect[2]), site(rect[1], rect[2]),
			site(rect[1], rect[3]), site(rect[0], rect[3]),
		]))
	# Main house core: front-gabled block & rear extension.
	_solid(w, pose, Vector3((MAIN_L + MAIN_R) * 0.5, 0.75, (BAY_B + MAIN_F) * 0.5),
		Vector3(MAIN_R - MAIN_L, 7.2, MAIN_F - BAY_B))
	_solid(w, pose, Vector3((MAIN_L + BAY_L) * 0.5, 0.75, (MAIN_B + BAY_B) * 0.5),
		Vector3(BAY_L - MAIN_L, 7.2, BAY_B - MAIN_B))
	# East study bay behind carport.
	_solid(w, pose, Vector3((MAIN_R + BAY_R) * 0.5, 0.65, (BAY_B + BAY_F) * 0.5),
		Vector3(BAY_R - MAIN_R, 7.1, BAY_F - BAY_B))
	# Recessed west side-gabled wing.
	_solid(w, pose, Vector3((WEST_L + WEST_R) * 0.5, 1.35, (WEST_B + WEST_F) * 0.5),
		Vector3(WEST_R - WEST_L, 5.7, WEST_F - WEST_B))
	# Roof hulls for clean landings / rooftop physics.
	_gable_col(w, pose, ROOF_L, ROOF_R, BAY_B - 0.1, ROOF_F, MAIN_EAVE_Y, RIDGE_X, MAIN_RIDGE_Y)
	_gable_col(w, pose, ROOF_L, BAY_L + 0.80, ROOF_B, BAY_B + 0.1, MAIN_EAVE_Y, RIDGE_X, MAIN_RIDGE_Y)
	_side_gable_col(w, pose, WEST_ROOF_L, WEST_R, WEST_ROOF_B, WEST_ROOF_F,
		WEST_EAVE_Y, WEST_RIDGE_Z, WEST_RIDGE_Y)
	_solid(w, pose, Vector3((MAIN_R + BAY_R + 0.4) * 0.5, 4.02, (BAY_B + BAY_F) * 0.5),
		Vector3(BAY_R + 0.4 - MAIN_R, 0.30, BAY_F - BAY_B + 0.55))
	# Centrally-located chimneys.
	_solid(w, pose, Vector3(-3.45, 5.65, 1.85), Vector3(1.12, 1.50, 1.42))
	_solid(w, pose, Vector3(-0.35, 5.80, -1.05), Vector3(1.92, 1.60, 1.12))
	# Right-side deck slab (leaves the carport completely open underneath).
	_solid(w, pose, Vector3((DECK_L + DECK_R) * 0.5, (DECK_SOFFIT + DECK_Y) * 0.5, (DECK_B + DECK_F) * 0.5),
		Vector3(DECK_R - DECK_L, DECK_Y - DECK_SOFFIT, DECK_F - DECK_B))
	# Deck perimeter railings.
	_solid(w, pose, Vector3((DECK_L + DECK_R) * 0.5, DECK_Y + 0.48, DECK_F - 0.06),
		Vector3(DECK_R - DECK_L, 0.96, 0.16))
	_solid(w, pose, Vector3(DECK_R - 0.06, DECK_Y + 0.48, (DECK_B + DECK_F) * 0.5),
		Vector3(0.16, 0.96, DECK_F - DECK_B))
	_solid(w, pose, Vector3((BAY_R + DECK_R) * 0.5, DECK_Y + 0.48, DECK_B + 0.06),
		Vector3(DECK_R - BAY_R, 0.96, 0.16))
	# Slender carport steel posts (open bays between them).
	for post in [Vector2(10.22, 8.92), Vector2(10.22, 5.40), Vector2(10.22, 1.90), Vector2(7.70, 8.92)]:
		_solid(w, pose, Vector3(post.x, -0.55, post.y), Vector3(0.20, 3.30, 0.20))
	# Low rear carport retaining wall.
	_solid(w, pose, Vector3((BAY_R + DECK_R) * 0.5, -0.85, DECK_B), Vector3(DECK_R - BAY_R, 2.30, 0.36))
	# Front entry landing, courtyard patio, smooth sloped steps & brick cheek wall.
	_solid(w, pose, Vector3(-9.82, MAIN_Y - 1.25, 5.4), Vector3(2.35, 2.50, 6.5))
	_solid(w, pose, Vector3(-3.6, MAIN_Y - 1.25, 9.15), Vector3(3.4, 2.50, 1.10))
	var step_bot_y: float = (pose.affine_inverse() * w._at(site(-3.7, 12.85), 0.06)).y
	_slope(w, pose, -3.7, 2.45, Vector2(9.65, MAIN_Y), Vector2(12.85, step_bot_y))
	_solid(w, pose, Vector3(-2.22, 0.35, 11.15), Vector3(0.42, 2.20, 3.05))
	# Lawn post lamp.
	var lamp_y: float = (pose.affine_inverse() * w._at(site(-0.7, 15.6), 0.0)).y
	_solid(w, pose, Vector3(-0.7, lamp_y + 0.90, 15.6), Vector3(0.24, 1.80, 0.24))

var st := SurfaceTool.new()
var _w
var _p: Transform3D

func build(w):
	_w = w
	_p = _pose(w)
	var root := Node3D.new()
	root.name = "PinehurstHouse"
	root.transform = _p
	w.add_child(root)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://world/pickwick.gdshader")

	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_main_shell()
	_front_facade()
	_west_wing()
	_east_bay_and_carport()
	_roofs_and_chimneys()
	_courtyard_and_steps()
	st.index()
	M.emit(root, st, "Residence", mat, 520.0)

	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_deck_railings()
	_driveway()
	_walkway()
	_mulch_and_shrubs()
	_lawn_lamp()
	st.index()
	M.emit(root, st, "Grounds", mat, 210.0)

func _g(x: float, z: float, lift := 0.0) -> Vector3:
	return _p.affine_inverse() * _w._at(site(x, z), lift)

func _box(x: float, y: float, z: float, w_: float, h_: float, d_: float, c: Color):
	M.box(st, Vector3(x, y, z), Vector3(w_, h_, d_), c)

func _tri(a: Vector3, b: Vector3, c: Vector3, tint: Color):
	st.set_color(tint)
	st.set_normal((b - a).cross(c - a).normalized())
	st.set_uv(Vector2.ZERO)
	for p in [a, c, b]:
		st.add_vertex(p)

func _smooth_tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3,
		ca: Color, cb: Color, cc: Color):
	# Ensure Godot front-facing (CW from outside) winding so cull_disabled shaders never flip normals.
	var want := na + nb + nc
	var flip := (b - a).cross(c - a).dot(want) > 0.0
	var pts := [a, c, b] if flip else [a, b, c]
	var nms := [na, nc, nb] if flip else [na, nb, nc]
	var cls := [ca, cc, cb] if flip else [ca, cb, cc]
	for i in 3:
		st.set_normal(nms[i])
		st.set_color(cls[i])
		st.set_uv(Vector2.ZERO)
		st.add_vertex(pts[i])

func _brick_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color):
	var u_len := a.distance_to(b)
	var h_b := b.y - a.y
	var h_c := c.y - a.y
	var h_d := d.y - a.y
	M.quad(st, a, b, c, d, tint, [
		Vector2(0.0, a.y),
		Vector2(u_len, a.y + h_b),
		Vector2(u_len, a.y + h_c),
		Vector2(0.0, a.y + h_d),
	])

func _brick_wall(a: Vector2, b: Vector2, lo: float, hi: float, tint := BRICK):
	var p := Vector3(a.x, lo, a.y)
	var q := Vector3(b.x, lo, b.y)
	var up := Vector3.UP * (hi - lo)
	_brick_quad(p, q, q + up, p + up, tint)

func _glass_pane(a: Vector3, b: Vector3, c: Vector3, d: Vector3):
	M.quad(st, a, b, c, d, GLASS)
	var n := (b - a).cross(c - a).normalized() * 0.012
	var p0 := a.lerp(b, 0.16) + n
	var p1 := a.lerp(b, 0.34) + n
	var p2 := d.lerp(c, 0.56) + n
	var p3 := d.lerp(c, 0.38) + n
	M.quad(st, p0, p1, p2, p3, GLASS_HI)

func _main_shell():
	# Rear north wall (z = MAIN_B, x = MAIN_L .. BAY_L) with gable fill up to roof.
	_brick_wall(Vector2(BAY_L, MAIN_B), Vector2(MAIN_L, MAIN_B), -2.8, MAIN_EAVE_Y + 0.14, BRICK)
	_gable_wall_fill(MAIN_L, BAY_L, MAIN_B, MAIN_EAVE_Y + 0.14, true)
	# Rear-east step return walls.
	_brick_wall(Vector2(BAY_L, BAY_B), Vector2(BAY_L, MAIN_B), -2.8, _main_roof_y(BAY_L), BRICK)
	_brick_wall(Vector2(BAY_R, BAY_B), Vector2(BAY_L, BAY_B), -2.8, 4.10, BRICK)
	# West wall of main block.
	_brick_wall(Vector2(MAIN_L, MAIN_B), Vector2(MAIN_L, MAIN_F), -2.8, _main_roof_y(MAIN_L), BRICK)
	# East wall of main block facing the carport & deck.
	_brick_wall(Vector2(MAIN_R, MAIN_F), Vector2(MAIN_R, BAY_F), -3.0, MAIN_Y, BRICK_BASE)
	_brick_wall(Vector2(MAIN_R, MAIN_F), Vector2(MAIN_R, 7.60), MAIN_Y, _main_roof_y(MAIN_R), BRICK)
	_brick_wall(Vector2(MAIN_R, 3.00), Vector2(MAIN_R, BAY_F), MAIN_Y, _main_roof_y(MAIN_R), BRICK)
	# Deck-side panoramic glass doors / windows opening onto the right deck.
	var deck_h := _main_roof_y(MAIN_R) - 0.10
	_glass_pane(
		Vector3(MAIN_R + 0.02, MAIN_Y + 0.12, 7.60),
		Vector3(MAIN_R + 0.02, MAIN_Y + 0.12, 3.00),
		Vector3(MAIN_R + 0.02, deck_h, 3.00),
		Vector3(MAIN_R + 0.02, deck_h, 7.60))
	for z_m in [3.00, 4.53, 6.06, 7.60]:
		_box(MAIN_R + 0.05, (MAIN_Y + deck_h) * 0.5, z_m, 0.10, deck_h - MAIN_Y, 0.09, EAVE)
	for y_m in [MAIN_Y + 0.08, MAIN_Y + 2.18, deck_h]:
		_box(MAIN_R + 0.05, y_m, 5.30, 0.10, 0.09, 4.68, EAVE)
	# Shaded carport basement ribbon window under deck.
	_glass_pane(
		Vector3(MAIN_R + 0.03, 0.15, 7.20),
		Vector3(MAIN_R + 0.03, 0.15, 3.90),
		Vector3(MAIN_R + 0.03, 0.85, 3.90),
		Vector3(MAIN_R + 0.03, 0.85, 7.20))
	for z_b in [3.90, 5.55, 7.20]:
		_box(MAIN_R + 0.05, 0.50, z_b, 0.08, 0.72, 0.07, EAVE)
	_box(MAIN_R + 0.05, 0.12, 5.55, 0.12, 0.08, 3.40, EAVE_TRIM)
	# Rear north horizontal window band.
	_glass_pane(
		Vector3(2.2, 2.35, MAIN_B - 0.03),
		Vector3(-6.8, 2.35, MAIN_B - 0.03),
		Vector3(-6.8, 3.85, MAIN_B - 0.03),
		Vector3(2.2, 3.85, MAIN_B - 0.03))
	for x_b in [-6.8, -4.55, -2.3, -0.05, 2.2]:
		_box(x_b, 3.10, MAIN_B - 0.05, 0.09, 1.54, 0.10, EAVE)
	for y_b in [2.32, 3.88]:
		_box(-2.3, y_b, MAIN_B - 0.05, 9.10, 0.09, 0.11, EAVE)

func _gable_wall_fill(x0: float, x1: float, z: float, base_y: float, flip_back: bool):
	var xs := [x0, RIDGE_X, x1] if x0 < RIDGE_X and x1 > RIDGE_X else [x0, x1]
	for i in xs.size() - 1:
		var xa: float = xs[i]
		var xb: float = xs[i + 1]
		var ya := _main_roof_y(xa)
		var yb := _main_roof_y(xb)
		var a := Vector3(xa, base_y, z)
		var b := Vector3(xb, base_y, z)
		var c := Vector3(xb, yb, z)
		var d := Vector3(xa, ya, z)
		if flip_back:
			_brick_quad(b, a, d, c, BRICK)
		else:
			_brick_quad(a, b, c, d, BRICK_WARM)

func _front_facade():
	# Continuous raised brick basement wall along entire front.
	_brick_wall(Vector2(MAIN_L, MAIN_F), Vector2(MAIN_R, MAIN_F), -3.0, MAIN_Y, BRICK_BASE)
	_box((MAIN_L + MAIN_R) * 0.5, MAIN_Y + 0.03, MAIN_F + 0.04, MAIN_R - MAIN_L + 0.08, 0.09, 0.10, EAVE_TRIM)

	# Left broad buff-brick pier (x = -8.65 .. -5.25), rising cleanly to roof slope.
	_brick_quad(
		Vector3(MAIN_L, MAIN_Y, MAIN_F),
		Vector3(-5.25, MAIN_Y, MAIN_F),
		Vector3(-5.25, _main_roof_y(-5.25), MAIN_F),
		Vector3(MAIN_L, _main_roof_y(MAIN_L), MAIN_F),
		BRICK_WARM)
	_brick_wall(Vector2(-5.25, MAIN_F), Vector2(-5.25, 8.15), MAIN_Y, _main_roof_y(-5.25), BRICK)
	_brick_wall(Vector2(-1.95, 8.15), Vector2(-1.95, MAIN_F), MAIN_Y, _main_roof_y(-1.95), BRICK)

	# Recessed central-left tall glazed entry bay (pure exterior detail, no door trigger).
	var ez := 8.15
	var ey_top_l := _main_roof_y(-5.25) - 0.08
	var ey_top_r := _main_roof_y(-1.95) - 0.08
	_glass_pane(
		Vector3(-5.25, MAIN_Y, ez),
		Vector3(-1.95, MAIN_Y, ez),
		Vector3(-1.95, ey_top_r, ez),
		Vector3(-5.25, ey_top_l, ez))
	_box(-4.25, MAIN_Y + 1.12, ez + 0.04, 1.05, 2.24, 0.09, CEDAR)
	_box(-4.25, MAIN_Y + 1.12, ez + 0.09, 0.84, 1.98, 0.03, CEDAR_DARK)
	_box(-3.84, MAIN_Y + 1.05, ez + 0.12, 0.05, 0.24, 0.05, WALK_STONE)
	for xm in [-5.22, -4.80, -3.70, -2.82, -1.98]:
		var yt := _main_roof_y(xm) - 0.06
		_box(xm, (MAIN_Y + yt) * 0.5, ez + 0.06, 0.09, yt - MAIN_Y, 0.12, EAVE)
	_box(-3.60, MAIN_Y + 2.28, ez + 0.06, 3.30, 0.10, 0.12, EAVE)

	# Center-right buff-brick hearth pier framing the gable peak.
	_gable_wall_fill(-1.95, 0.05, MAIN_F, MAIN_Y, false)
	_box(-1.68, MAIN_Y + 1.92, MAIN_F + 0.07, 0.16, 0.28, 0.14, EAVE)
	_box(-1.68, MAIN_Y + 1.88, MAIN_F + 0.12, 0.10, 0.14, 0.06, LAMP_GLOW)

	# Right-hand panoramic glass wall following the low roof pitch.
	var sill_y := MAIN_Y + 0.24
	_brick_wall(Vector2(0.05, MAIN_F), Vector2(4.75, MAIN_F), MAIN_Y, sill_y, BRICK_WARM)
	_box(2.40, sill_y + 0.02, MAIN_F + 0.05, 4.76, 0.09, 0.14, EAVE_TRIM)
	_glass_pane(
		Vector3(0.05, sill_y, MAIN_F - 0.10),
		Vector3(4.75, sill_y, MAIN_F - 0.10),
		Vector3(4.75, _main_roof_y(4.75) - 0.08, MAIN_F - 0.10),
		Vector3(0.05, _main_roof_y(0.05) - 0.08, MAIN_F - 0.10))
	for i in 5:
		var xm := lerpf(0.05, 4.75, float(i) / 4.0)
		var yt := _main_roof_y(xm) - 0.06
		_box(xm, (sill_y + yt) * 0.5, MAIN_F - 0.05, 0.09, yt - sill_y, 0.13, EAVE)
	_box(2.40, MAIN_Y + 2.15, MAIN_F - 0.05, 4.74, 0.09, 0.12, EAVE)

	# Right-hand corner brick return pier.
	_brick_quad(
		Vector3(4.75, MAIN_Y, MAIN_F),
		Vector3(MAIN_R, MAIN_Y, MAIN_F),
		Vector3(MAIN_R, _main_roof_y(MAIN_R), MAIN_F),
		Vector3(4.75, _main_roof_y(4.75), MAIN_F),
		BRICK_WARM)

func _west_wing():
	# Recessed side-gabled west wing (x = -16.40 .. -8.65, z = -4.20 .. +2.15).
	_brick_wall(Vector2(WEST_L, WEST_F), Vector2(WEST_R, WEST_F), -1.5, 2.30, BRICK)
	_brick_wall(Vector2(WEST_L, WEST_F), Vector2(-15.20, WEST_F), 2.30, WEST_EAVE_Y + 0.05, BRICK_WARM)
	_brick_wall(Vector2(-9.60, WEST_F), Vector2(WEST_R, WEST_F), 2.30, WEST_EAVE_Y + 0.05, BRICK_WARM)
	_glass_pane(
		Vector3(-15.20, 2.35, WEST_F - 0.06),
		Vector3(-9.60, 2.35, WEST_F - 0.06),
		Vector3(-9.60, 3.90, WEST_F - 0.06),
		Vector3(-15.20, 3.90, WEST_F - 0.06))
	for i in 5:
		var xm := lerpf(-15.20, -9.60, float(i) / 4.0)
		_box(xm, 3.12, WEST_F - 0.02, 0.08, 1.60, 0.12, EAVE)
	for ym in [2.34, 3.92]:
		_box(-12.40, ym, WEST_F - 0.02, 5.68, 0.09, 0.14, EAVE)
	# North wall of west wing.
	_brick_wall(Vector2(WEST_R, WEST_B), Vector2(WEST_L, WEST_B), -1.5, WEST_EAVE_Y + 0.05, BRICK)
	_glass_pane(
		Vector3(-10.2, 2.55, WEST_B - 0.03),
		Vector3(-14.8, 2.55, WEST_B - 0.03),
		Vector3(-14.8, 3.72, WEST_B - 0.03),
		Vector3(-10.2, 3.72, WEST_B - 0.03))
	for xm in [-14.8, -13.25, -11.75, -10.2]:
		_box(xm, 3.13, WEST_B - 0.05, 0.08, 1.22, 0.10, EAVE)
	# West gable-end wall (facing North Avondale Drive).
	_brick_wall(Vector2(WEST_L, WEST_B), Vector2(WEST_L, WEST_F), -1.5, WEST_EAVE_Y + 0.02, BRICK)
	var wa := Vector3(WEST_L, WEST_EAVE_Y, WEST_B)
	var wb := Vector3(WEST_L, WEST_EAVE_Y, WEST_F)
	var wc := Vector3(WEST_L, WEST_RIDGE_Y, WEST_RIDGE_Z)
	_tri(wa, wb, wc, CEDAR)
	_glass_pane(
		Vector3(WEST_L - 0.03, 2.85, -2.55),
		Vector3(WEST_L - 0.03, 2.85, 0.55),
		Vector3(WEST_L - 0.03, 3.82, 0.55),
		Vector3(WEST_L - 0.03, 3.82, -2.55))
	for zm in [-2.55, -1.00, 0.55]:
		_box(WEST_L - 0.05, 3.33, zm, 0.10, 1.02, 0.08, EAVE)
	for ym in [2.84, 3.84]:
		_box(WEST_L - 0.05, ym, -1.00, 0.11, 0.08, 3.18, EAVE)

func _east_bay_and_carport():
	# NE study bay behind carport.
	_brick_wall(Vector2(BAY_R, BAY_F), Vector2(BAY_R, BAY_B), -3.0, 4.02, BRICK)
	_brick_wall(Vector2(MAIN_R, BAY_F), Vector2(BAY_R, BAY_F), -3.0, 4.02, BRICK_BASE)
	_glass_pane(
		Vector3(BAY_R + 0.03, 2.55, 1.10),
		Vector3(BAY_R + 0.03, 2.55, -2.10),
		Vector3(BAY_R + 0.03, 3.70, -2.10),
		Vector3(BAY_R + 0.03, 3.70, 1.10))
	for zm in [-2.10, -0.50, 1.10]:
		_box(BAY_R + 0.05, 3.12, zm, 0.10, 1.18, 0.08, EAVE)
	for ym in [2.54, 3.72]:
		_box(BAY_R + 0.05, ym, -0.50, 0.11, 0.08, 3.28, EAVE)

	# Right-side open deck over open carport.
	var dw := DECK_R - DECK_L
	var dd := DECK_F - DECK_B
	var dcx := (DECK_L + DECK_R) * 0.5
	var dcz := (DECK_B + DECK_F) * 0.5
	_box(dcx, DECK_Y - 0.04, dcz, dw - 0.06, 0.08, dd - 0.06, CEDAR)
	_box(dcx, DECK_SOFFIT + 0.03, dcz, dw - 0.12, 0.06, dd - 0.12, CEDAR_DARK)
	_box(dcx, (DECK_SOFFIT + DECK_Y) * 0.5, DECK_F - 0.07, dw + 0.08, DECK_Y - DECK_SOFFIT, 0.16, EAVE)
	_box(DECK_R - 0.07, (DECK_SOFFIT + DECK_Y) * 0.5, dcz, 0.16, DECK_Y - DECK_SOFFIT, dd + 0.04, EAVE)
	_box((BAY_R + DECK_R) * 0.5, (DECK_SOFFIT + DECK_Y) * 0.5, DECK_B + 0.07,
		DECK_R - BAY_R + 0.04, DECK_Y - DECK_SOFFIT, 0.16, EAVE)
	for i in 5:
		var zj := lerpf(DECK_B + 0.70, DECK_F - 0.70, float(i) / 4.0)
		_box(dcx, DECK_SOFFIT + 0.09, zj, dw - 0.10, 0.18, 0.12, EAVE)
	for zl in [3.8, 7.2]:
		_box(7.85, DECK_SOFFIT - 0.01, zl, 0.34, 0.04, 0.34, EAVE)
		_box(7.85, DECK_SOFFIT - 0.03, zl, 0.24, 0.03, 0.24, LAMP_GLOW)
	# Slender dark steel carport posts anchored cleanly below grade.
	for post in [Vector2(10.22, 8.92), Vector2(10.22, 5.40), Vector2(10.22, 1.90), Vector2(7.70, 8.92)]:
		var gy := _g(post.x, post.y, -0.45).y
		_box(post.x, (gy + DECK_SOFFIT) * 0.5, post.y, 0.13, DECK_SOFFIT - gy + 0.06, 0.13, EAVE)
		_box(post.x, _g(post.x, post.y, 0.08).y, post.y, 0.26, 0.14, 0.26, EAVE_TRIM)
	# Low rear carport retaining wall holding the north garden bank.
	_brick_wall(Vector2(BAY_R, DECK_B), Vector2(DECK_R, DECK_B), -2.5, 0.32, BRICK_BASE)
	_box((BAY_R + DECK_R) * 0.5, 0.36, DECK_B, DECK_R - BAY_R + 0.10, 0.10, 0.38, WALK_STONE)

func _roof_slab(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, thick: float, top_col: Color,
		skip_edge := -1):
	var drop := Vector3.DOWN * thick
	M.quad(st, p0, p1, p2, p3, top_col)
	M.quad(st, p3 + drop, p2 + drop, p1 + drop, p0 + drop, CEDAR_DARK)
	var edges := [[p0, p1], [p1, p2], [p2, p3], [p3, p0]]
	for i in 4:
		if i == skip_edge:
			continue
		var ea: Vector3 = edges[i][0]
		var eb: Vector3 = edges[i][1]
		M.quad(st, ea + drop, eb + drop, eb, ea, EAVE)

func _roofs_and_chimneys():
	var rt := 0.24
	# 1. Main front-gabled roof (front broad span).
	var z_mid := BAY_B - 0.10
	var rl_f := Vector3(ROOF_L, MAIN_EAVE_Y, ROOF_F)
	var rr_f := Vector3(ROOF_R, MAIN_EAVE_Y, ROOF_F)
	var pk_f := Vector3(RIDGE_X, MAIN_RIDGE_Y, ROOF_F)
	var rl_m := Vector3(ROOF_L, MAIN_EAVE_Y, z_mid)
	var rr_m := Vector3(ROOF_R, MAIN_EAVE_Y, z_mid)
	var pk_m := Vector3(RIDGE_X, MAIN_RIDGE_Y, z_mid)
	_roof_slab(rl_f, pk_f, pk_m, rl_m, rt, ROOF)
	_roof_slab(pk_f, rr_f, rr_m, pk_m, rt, ROOF)

	# 2. Main rear section, east edge stepped in at x = BAY_L + 0.80.
	var rear_r := BAY_L + 0.80
	var rear_ry := _main_roof_y(rear_r)
	var rl_b := Vector3(ROOF_L, MAIN_EAVE_Y, ROOF_B)
	var pk_b := Vector3(RIDGE_X, MAIN_RIDGE_Y, ROOF_B)
	var rr_mb := Vector3(rear_r, rear_ry, z_mid)
	var rr_b := Vector3(rear_r, rear_ry, ROOF_B)
	_roof_slab(rl_m, pk_m, pk_b, rl_b, rt, ROOF)
	_roof_slab(pk_m, rr_mb, rr_b, pk_b, rt, ROOF)

	# Exposed dark mid-century ridge beam & crisp front gable rake fascia.
	_box(RIDGE_X, MAIN_RIDGE_Y - 0.26, (ROOF_B + ROOF_F) * 0.5 + 0.14, 0.22, 0.30, ROOF_F - ROOF_B + 0.34, EAVE)
	M.beam(st, rl_f + Vector3(0, -0.09, 0.04), pk_f + Vector3(0, -0.09, 0.04), 0.20, EAVE)
	M.beam(st, pk_f + Vector3(0, -0.09, 0.04), rr_f + Vector3(0, -0.09, 0.04), 0.20, EAVE)

	# 3. East study bay roof tucked cleanly under main east eave.
	_roof_slab(
		Vector3(MAIN_R - 0.1, 4.16, BAY_F + 0.30),
		Vector3(BAY_R + 0.45, 4.00, BAY_F + 0.30),
		Vector3(BAY_R + 0.45, 4.00, BAY_B - 0.30),
		Vector3(MAIN_R - 0.1, 4.16, BAY_B - 0.30),
		0.22, ROOF_SHADE, 3)

	# 4. Recessed west side-gabled roof tucked seamlessly into main west roof slope
	# (east inner edge clipped cleanly where WEST_RIDGE meets main roof slope, no exposed dark seam).
	var w_in_eave := ROOF_L + 0.12
	var w_in_ridge := -6.80  # exact x where _main_roof_y(x) ~ 4.64 meets WEST_RIDGE_Y (4.68)
	var wf_l := Vector3(WEST_ROOF_L, WEST_EAVE_Y, WEST_ROOF_F)
	var wf_r := Vector3(w_in_eave, WEST_EAVE_Y, WEST_ROOF_F)
	var wp_l := Vector3(WEST_ROOF_L, WEST_RIDGE_Y, WEST_RIDGE_Z)
	var wp_r := Vector3(w_in_ridge, WEST_RIDGE_Y - 0.04, WEST_RIDGE_Z)
	var wb_l := Vector3(WEST_ROOF_L, WEST_EAVE_Y, WEST_ROOF_B)
	var wb_r := Vector3(w_in_eave, WEST_EAVE_Y, WEST_ROOF_B)
	_roof_slab(wf_l, wf_r, wp_r, wp_l, 0.22, ROOF, 1)
	_roof_slab(wp_l, wp_r, wb_r, wb_l, 0.22, ROOF, 1)
	# Recessed dark louver / pergola skylight frame on SW corner of west wing roof (aerial cue).
	var sk_y := _west_roof_y(1.25) + 0.04
	_box(-14.40, sk_y, 1.25, 2.75, 0.10, 1.35, EAVE)
	for i in 5:
		_box(lerpf(-15.55, -13.25, float(i) / 4.0), sk_y + 0.04, 1.25, 0.09, 0.08, 1.25, EAVE_TRIM)
	_box(-14.40, sk_y + 0.01, 1.25, 2.48, 0.04, 1.08, GLASS)

	# 5. Centrally-located buff-brick chimneys & low east-slope skylight monitor.
	_chimney(-3.45, 1.85, 1.05, 1.35, 6.28)
	_chimney(-0.35, -1.05, 1.82, 1.02, 6.48)
	var cl_y := _main_roof_y(2.45) + 0.14
	_box(2.45, cl_y, 0.72, 3.30, 0.26, 0.92, EAVE)
	_box(2.45, cl_y + 0.13, 0.72, 3.08, 0.06, 0.72, GLASS)

func _chimney(cx: float, cz: float, w_: float, d_: float, top_y: float):
	var lo := 4.05
	var hw := w_ * 0.5
	var hd := d_ * 0.5
	_brick_wall(Vector2(cx - hw, cz + hd), Vector2(cx + hw, cz + hd), lo, top_y, BRICK_WARM)
	_brick_wall(Vector2(cx + hw, cz - hd), Vector2(cx - hw, cz - hd), lo, top_y, BRICK)
	_brick_wall(Vector2(cx - hw, cz - hd), Vector2(cx - hw, cz + hd), lo, top_y, BRICK)
	_brick_wall(Vector2(cx + hw, cz + hd), Vector2(cx + hw, cz - hd), lo, top_y, BRICK_WARM)
	_box(cx, top_y + 0.05, cz, w_ + 0.14, 0.11, d_ + 0.14, WALK_STONE)
	_box(cx, top_y + 0.14, cz, w_ * 0.56, 0.12, d_ * 0.56, EAVE)

func _courtyard_and_steps():
	# Front-left sunny courtyard patio & entry landing.
	_box(-9.82, MAIN_Y - 1.25, 5.40, 2.35, 2.50, 6.50, BRICK_BASE)
	_box(-9.82, MAIN_Y - 0.04, 5.40, 2.44, 0.08, 6.58, WALK_STONE)
	_box(-3.60, MAIN_Y - 1.25, 9.15, 3.35, 2.50, 1.10, BRICK_BASE)
	_box(-3.60, MAIN_Y - 0.04, 9.15, 3.42, 0.08, 1.18, WALK_STONE)
	_box(-10.82, MAIN_Y + 0.18, 5.40, 0.34, 0.40, 6.40, BRICK_WARM)
	_box(-10.82, MAIN_Y + 0.40, 5.40, 0.40, 0.07, 6.46, WALK_STONE)

	# 7 broad mid-century stone/brick steps from curved walk up to entry landing.
	var bot_y := _g(-3.70, 12.85, 0.06).y
	var n_steps := 7
	for i in n_steps:
		var t0 := float(i) / float(n_steps)
		var t1 := float(i + 1) / float(n_steps)
		var z0 := lerpf(9.65, 12.85, t0)
		var z1 := lerpf(9.65, 12.85, t1)
		var ty := lerpf(MAIN_Y, bot_y, t1)
		var lo := ty - 1.15
		_box(-3.70, (lo + ty) * 0.5, (z0 + z1) * 0.5, 2.40, ty - lo, z1 - z0 + 0.02, WALK_EDGE)
		_box(-3.70, ty - 0.03, (z0 + z1) * 0.5 + 0.02, 2.46, 0.07, z1 - z0 + 0.06, WALK_STONE)

	# Low buff-brick planter / cheek wall on right side of front steps.
	_brick_wall(Vector2(-2.42, 12.60), Vector2(-2.42, 9.65), -1.6, 1.32, BRICK_WARM)
	_brick_wall(Vector2(-2.02, 9.65), Vector2(-2.02, 12.60), -1.6, 1.32, BRICK)
	_brick_wall(Vector2(-2.42, 12.60), Vector2(-2.02, 12.60), -1.6, 1.32, BRICK_WARM)
	_box(-2.22, 1.36, 11.12, 0.48, 0.09, 3.05, WALK_STONE)
	_brick_wall(Vector2(-2.02, 11.45), Vector2(1.40, 11.45), -1.6, 0.88, BRICK_BASE)
	_box(-0.30, 0.92, 11.45, 3.48, 0.08, 0.34, WALK_STONE)

	# Sleek dark pipe handrail on left side of front steps.
	var r_top := Vector3(-4.82, MAIN_Y + 0.88, 9.65)
	var r_bot := Vector3(-4.82, bot_y + 0.88, 12.75)
	M.beam(st, r_top, r_bot, 0.055, EAVE)
	for i in 3:
		var t := float(i) * 0.5
		var p := r_top.lerp(r_bot, t)
		M.beam(st, p, p - Vector3.UP * 1.15, 0.048, EAVE)

func _deck_railings():
	var rail_h := 0.95
	var slats := [0.22, 0.44, 0.66, 0.88]
	var zs := DECK_F - 0.07
	for dy in slats:
		_box((DECK_L + DECK_R) * 0.5, DECK_Y + dy, zs, DECK_R - DECK_L + 0.06, 0.095, 0.055, EAVE_TRIM)
	_box((DECK_L + DECK_R) * 0.5, DECK_Y + rail_h, zs, DECK_R - DECK_L + 0.08, 0.065, 0.11, EAVE)
	for i in 4:
		var xp := lerpf(DECK_L + 0.10, DECK_R - 0.07, float(i) / 3.0)
		_box(xp, DECK_Y + rail_h * 0.5, zs, 0.09, rail_h, 0.09, EAVE)
	var xe := DECK_R - 0.07
	for dy in slats:
		_box(xe, DECK_Y + dy, (DECK_B + DECK_F) * 0.5, 0.055, 0.095, DECK_F - DECK_B + 0.04, EAVE_TRIM)
	_box(xe, DECK_Y + rail_h, (DECK_B + DECK_F) * 0.5, 0.11, 0.065, DECK_F - DECK_B + 0.08, EAVE)
	for i in 5:
		var zp := lerpf(DECK_B + 0.07, DECK_F - 0.07, float(i) / 4.0)
		_box(xe, DECK_Y + rail_h * 0.5, zp, 0.09, rail_h, 0.09, EAVE)
	var zn := DECK_B + 0.07
	for dy in slats:
		_box((BAY_R + DECK_R) * 0.5, DECK_Y + dy, zn, DECK_R - BAY_R, 0.095, 0.055, EAVE_TRIM)
	_box((BAY_R + DECK_R) * 0.5, DECK_Y + rail_h, zn, DECK_R - BAY_R + 0.06, 0.065, 0.11, EAVE)
	_box(BAY_R + 0.08, DECK_Y + rail_h * 0.5, zn, 0.09, rail_h, 0.09, EAVE)

func _ribbon_path(samples: Array, top_col: Color, curb_col: Color, skirt := 0.34):
	# Watertight mitered terrain-conformed ribbon: adjacent quads share exact edge vertices.
	var n_pts := samples.size()
	var lefts: Array[Vector3] = []
	var rights: Array[Vector3] = []
	for i in n_pts:
		var c: Vector2 = samples[i][0]
		var hw: float = samples[i][1]
		var lift: float = samples[i][2]
		var dir: Vector2
		if i == 0:
			dir = (samples[1][0] - c).normalized()
		elif i == n_pts - 1:
			dir = (c - samples[i - 1][0]).normalized()
		else:
			dir = ((samples[i + 1][0] - c).normalized() + (c - samples[i - 1][0]).normalized()).normalized()
		var side := Vector2(-dir.y, dir.x)
		lefts.append(_g(c.x - side.x * hw, c.y - side.y * hw, lift))
		rights.append(_g(c.x + side.x * hw, c.y + side.y * hw, lift))
	var drop := Vector3.DOWN * skirt
	for i in n_pts - 1:
		var l0 := lefts[i]
		var r0 := rights[i]
		var l1 := lefts[i + 1]
		var r1 := rights[i + 1]
		M.quad(st, l0, r0, r1, l1, top_col)
		M.quad(st, l1 + drop, l0 + drop, l0, l1, curb_col)
		M.quad(st, r0 + drop, r1 + drop, r1, r0, curb_col)
	M.quad(st, lefts[0] + drop, rights[0] + drop, rights[0], lefts[0], curb_col)
	M.quad(st, rights[n_pts - 1] + drop, lefts[n_pts - 1] + drop, lefts[n_pts - 1], rights[n_pts - 1], curb_col)

func _driveway():
	var pts := [
		[Vector2(7.80, 1.85), 2.55, 0.07],
		[Vector2(7.80, 4.20), 2.55, 0.07],
		[Vector2(7.80, 6.70), 2.55, 0.07],
		[Vector2(7.78, 9.15), 2.55, 0.07],
		[Vector2(7.42, 11.20), 2.30, 0.07],
		[Vector2(6.82, 13.40), 2.08, 0.08],
		[Vector2(6.15, 15.60), 1.96, 0.09],
		[Vector2(5.52, 17.80), 2.02, 0.11],
		[Vector2(5.12, 19.40), 2.18, 0.13],
		[Vector2(4.95, 20.58), 2.40, 0.15],
	]
	_ribbon_path(pts, CONCRETE, Color("b4ad9f"), 0.36)

func _walkway():
	var pts := [
		[Vector2(-3.70, 12.75), 0.80, 0.06],
		[Vector2(-3.98, 13.70), 0.74, 0.06],
		[Vector2(-4.58, 14.75), 0.72, 0.07],
		[Vector2(-5.25, 15.85), 0.72, 0.08],
		[Vector2(-5.78, 17.00), 0.72, 0.09],
		[Vector2(-6.12, 18.20), 0.75, 0.11],
		[Vector2(-6.30, 19.40), 0.82, 0.13],
		[Vector2(-6.35, 20.50), 0.94, 0.15],
	]
	_ribbon_path(pts, WALK_STONE, WALK_EDGE, 0.32)

func _curved_bed(spine: Array, width_fn: Callable):
	# Soft organic curved pine-bark mulch bed conformed smoothly to the hillside.
	var samples := []
	for i in spine.size():
		var p: Vector2 = spine[i]
		samples.append([p, float(width_fn.call(i, spine.size())), 0.045])
	_ribbon_path(samples, MULCH, Color("382b22"), 0.24)

func _puff(center: Vector3, rx: float, ry: float, rz: float, lo_col: Color, hi_col: Color, segs := 10):
	# Smooth-shaded rounded cloud-foliage puff matching the game's stylized tree canopy.
	var lats := [-0.30 * PI, 0.0, 0.24 * PI, 0.42 * PI]
	var rings := []
	for li in lats.size():
		var lat: float = lats[li]
		var cl := cos(lat)
		var sl := sin(lat)
		# Keep the base plump (wider than a cone) so bushes hug slopes with zero taper gap.
		var rad_mul := 1.04 if li == 0 else cl
		var ring := []
		for si in segs:
			var lon := TAU * float(si) / float(segs)
			var dx := cos(lon) * rad_mul
			var dz := sin(lon) * rad_mul
			var pos := center + Vector3(dx * rx, sl * ry, dz * rz)
			var nrm := Vector3(cos(lon) * cl, sl * 0.78 + 0.32, sin(lon) * cl).normalized()
			var shade := clampf(sl * 0.62 + 0.46, 0.0, 1.0)
			ring.append([pos, nrm, lo_col.lerp(hi_col, shade)])
		rings.append(ring)
	for ri in rings.size() - 1:
		var r0: Array = rings[ri]
		var r1: Array = rings[ri + 1]
		for si in segs:
			var sn := (si + 1) % segs
			var a: Array = r0[si]
			var b: Array = r0[sn]
			var c: Array = r1[sn]
			var d: Array = r1[si]
			_smooth_tri(a[0], b[0], c[0], a[1], b[1], c[1], a[2], b[2], c[2])
			_smooth_tri(a[0], c[0], d[0], a[1], c[1], d[1], a[2], c[2], d[2])
	var top_p := center + Vector3.UP * ry
	var top_n := Vector3.UP
	var top_c := hi_col.lightened(0.06)
	var last_r: Array = rings[rings.size() - 1]
	for si in segs:
		var sn := (si + 1) % segs
		var a: Array = last_r[si]
		var b: Array = last_r[sn]
		_smooth_tri(a[0], b[0], top_p, a[1], b[1], top_n, a[2], b[2], top_c)

func _bush(x: float, z: float, r: float, h: float, lo: Color, hi: Color,
		bloom := Color(0, 0, 0, 0), elev_add := 0.0):
	var g := _g(x, z, elev_add)
	var ry := h * 0.72
	# Plump main mound + two soft offset lobes for painterly mid-century foliage silhouette.
	_puff(g + Vector3(0.0, ry * 0.38, 0.0), r, ry, r * 0.94, lo, hi, 10)
	_puff(g + Vector3(r * 0.42, ry * 0.24, r * 0.20), r * 0.66, ry * 0.76, r * 0.62,
		lo, hi.darkened(0.05), 8)
	_puff(g + Vector3(-r * 0.38, ry * 0.28, -r * 0.16), r * 0.62, ry * 0.80, r * 0.60,
		lo, hi.lightened(0.04), 8)
	if bloom.a > 0.5:
		for j in 6:
			var ang := float(j) * 1.08 + x * 0.65
			var bx := cos(ang) * r * 0.72
			var bz := sin(ang) * r * 0.66
			var by := ry * (0.72 + 0.26 * sin(ang * 1.7))
			_puff(g + Vector3(bx, by, bz), 0.17, 0.13, 0.17, bloom.darkened(0.14), bloom, 6)

func _mulch_and_shrubs():
	# Organic curved foundation mulch beds following the natural contour of the slope.
	_curved_bed([
		Vector2(-15.0, 8.6), Vector2(-13.2, 9.6), Vector2(-11.2, 10.4),
		Vector2(-9.2, 10.8), Vector2(-7.3, 11.0), Vector2(-5.4, 10.7),
	], func(i: int, n: int) -> float: return lerpf(1.15, 1.95, sin(PI * float(i + 1) / float(n + 1))))
	_curved_bed([
		Vector2(-2.0, 10.8), Vector2(0.0, 11.2), Vector2(2.2, 11.1), Vector2(4.4, 10.8),
	], func(i: int, n: int) -> float: return lerpf(1.30, 1.85, sin(PI * float(i + 1) / float(n + 1))))

	var deep := Color("2b4924")
	var mid := Color("3d6431")
	var bright := Color("527d3e")
	var fresh := Color("6c954a")
	var box_lo := Color("243f20")
	var box_hi := Color("355a2e")
	var rose := Color("e67f95")
	var hydra := Color("8ab0e6")
	var cream := Color("f2e8cc")

	# 1. Tall sculpted rounded evergreen framing the left edge of the front brick pier.
	_bush(-6.35, 9.55, 1.28, 2.35, deep, bright)
	# 2. Billowing lush evergreen bank cascading above & along the raised brick planter wall.
	_bush(-1.15, 10.10, 1.25, 1.78, deep, mid, Color(0, 0, 0, 0), 0.55)
	_bush(0.45, 10.20, 1.40, 1.95, deep, bright, Color(0, 0, 0, 0), 0.45)
	_bush(2.20, 10.15, 1.38, 1.98, deep, mid)
	_bush(3.55, 9.85, 1.18, 1.62, box_lo, mid)
	# Soft lower evergreen pillows hugging the front face of the brick cheek wall.
	_bush(-0.85, 11.85, 0.78, 0.88, box_lo, box_hi)
	_bush(0.65, 11.80, 0.84, 0.96, deep, mid)
	# 3. Compact rounded boxwoods flanking the concrete driveway entrance to the carport.
	_bush(3.75, 11.45, 0.86, 1.00, box_lo, box_hi)
	_bush(4.78, 11.15, 0.78, 0.94, box_lo, box_hi)
	# 4. Left-slope flowering shrubs (low enough for recessed west wing eaves to peek cleanly over!).
	_bush(-12.35, 9.65, 1.05, 1.22, deep, mid, rose)
	_bush(-10.05, 10.50, 1.02, 1.18, deep, bright, rose)
	_bush(-7.95, 11.05, 0.95, 1.02, box_lo, mid)
	_bush(-6.85, 11.85, 0.68, 0.76, mid, fresh, hydra)
	_bush(-14.30, 9.20, 0.92, 0.68, mid, fresh, cream)
	_bush(-10.60, 7.60, 0.92, 1.04, deep, mid)
	# 5. Right-side greenery softening outer east deck & carport edge.
	_bush(11.18, 8.65, 1.18, 1.75, deep, mid)
	_bush(11.35, 6.20, 1.12, 1.58, deep, bright)
	# 6. Soft low evergreen pair tucked along the eastern driveway flare edge.
	_bush(11.45, 15.80, 0.88, 0.90, box_lo, box_hi)
	_bush(12.25, 14.95, 0.78, 0.82, deep, mid)
	# 7. Low rear foundation shrubs behind the west wing.
	for i in 3:
		_bush(-14.8 + float(i) * 2.4, -5.25, 0.90, 0.98, box_lo, mid)

func _lawn_lamp():
	var g := _g(-0.70, 15.60, 0.0)
	M.disk(st, g, 0.14, -0.25, 0.12, EAVE, EAVE, 8)
	M.disk(st, g, 0.042, 0.10, 1.66, EAVE, EAVE, 8)
	M.disk(st, g, 0.11, 1.54, 1.68, LAMP_GLOW, LAMP_GLOW, 8)
	M.disk(st, g, 0.28, 1.68, 1.74, EAVE_TRIM, EAVE, 12)
	M.disk(st, g, 0.12, 1.74, 1.79, EAVE, EAVE, 8)
