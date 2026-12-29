extends RefCounted
## Travelers Rest Main Street traffic signal mast-arm geometry and streetscape
## brick-crosswalk helpers.
##
## Reference validation (2019 Wikimedia ground photos at US 276 / S Main St &
## S Poinsett Hwy + current ESRI z19 aerials of S Poinsett Hwy, Center St /
## McElhaney Rd, and Roe Rd): Travelers Rest uses black tapered single-arm
## cantilever masts with vertical 3-section SC highway-yellow signal heads,
## black cutaway visors, green-and-white highway street-name signs mounted on
## the mast arm, pole-mounted pedestrian signals, and stamped brick-red
## crosswalks bordered by solid white lines. Downtown Greenville's black/gold
## closed-loop signals stay completely untouched in world_builder.gd.

const LANDMARK_SIGNS := preload("res://world/landmark_signs.gd")

const STEEL := Color("#14181a")
const STEEL_TRIM := Color("#1f2529")
const YELLOW_BODY := Color("#d8a220")
const YELLOW_SHADE := Color("#c08b18")
const HOUSING_FACE := Color("#15191c")
const VISOR_DARK := Color("#161a1d")
const SIGN_GREEN := Color("#135a38")
const SIGN_WHITE := Color("#eef1eb")
const LENS_RED := Color("#6e241e")
const LENS_AMBER := Color("#74541d")
const LENS_GREEN := Color("#3ee89e")
const PED_GLOW := Color("#b65425")

const ARM_START := Vector3(0.14, 5.65, 0.0)
const ARM_END := Vector3(5.90, 5.84, 0.0)
const SIGN_X := 3.65
const SIGN_W := 2.48
const SIGN_H := 0.50
const SIGN_DROP := 0.35  # hangs directly below the tapered mast arm so both faces stay 100% unobstructed
const HEAD_XS := [2.00, 5.30]

static var _mesh: ArrayMesh

static func _arm_y(x: float) -> float:
	var t := clampf((x - ARM_START.x) / (ARM_END.x - ARM_START.x), 0.0, 1.0)
	return lerpf(ARM_START.y, ARM_END.y, t)

static func _arm_r(x: float) -> float:
	var t := clampf((x - ARM_START.x) / (ARM_END.x - ARM_START.x), 0.0, 1.0)
	return lerpf(0.102, 0.062, t)

static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, col: Color):
	st.set_normal(n)
	st.set_color(col)
	for p in [a, b, c, a, c, d]:
		st.add_vertex(p)

static func _box(st: SurfaceTool, center: Vector3, size: Vector3, col: Color, shade := Color(-1, 0, 0)):
	var h := size * 0.5
	var bot := shade if shade.r >= 0.0 else col
	var x0 := center.x - h.x
	var x1 := center.x + h.x
	var y0 := center.y - h.y
	var y1 := center.y + h.y
	var z0 := center.z - h.z
	var z1 := center.z + h.z
	# Front (-Z)
	_quad(st, Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3(x0, y0, z0), Vector3.FORWARD, col)
	# Back (+Z)
	_quad(st, Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y0, z1), Vector3.BACK, bot)
	# Left (-X)
	_quad(st, Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x0, y1, z1), Vector3(x0, y0, z1), Vector3.LEFT, col)
	# Right (+X)
	_quad(st, Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x1, y0, z0), Vector3.RIGHT, col)
	# Top (+Y)
	_quad(st, Vector3(x0, y1, z1), Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3.UP, col)
	# Bottom (-Y)
	_quad(st, Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3.DOWN, bot)

static func _taper_tube(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float, col: Color, sides := 8, cap_a := false, cap_b := false):
	var d := (b - a).normalized()
	var ref := Vector3.BACK if absf(d.z) < 0.9 else Vector3.UP
	var u := d.cross(ref).normalized()
	var v := d.cross(u).normalized()
	for i in sides:
		var t0 := TAU * float(i) / float(sides)
		var t1 := TAU * float(i + 1) / float(sides)
		var n0 := u * cos(t0) + v * sin(t0)
		var n1 := u * cos(t1) + v * sin(t1)
		var p0 := a + n0 * ra
		var p1 := b + n0 * rb
		var p2 := b + n1 * rb
		var p3 := a + n1 * ra
		st.set_color(col)
		st.set_normal(n0); st.add_vertex(p0)
		st.set_normal(n0); st.add_vertex(p1)
		st.set_normal(n1); st.add_vertex(p2)
		st.set_normal(n0); st.add_vertex(p0)
		st.set_normal(n1); st.add_vertex(p2)
		st.set_normal(n1); st.add_vertex(p3)
		if cap_a:
			st.set_normal(-d)
			st.add_vertex(a); st.add_vertex(p3); st.add_vertex(p0)
		if cap_b:
			st.set_normal(d)
			st.add_vertex(b); st.add_vertex(p1); st.add_vertex(p2)

static func _add_signal_head(st: SurfaceTool, x: float):
	var ay := _arm_y(x)
	var ar := _arm_r(x)
	var yc := ay - 0.16  # top ~ay+0.37, bottom ~ay-0.69 (>= 5.02 m clearance)
	var zc := -0.22
	# Astro-bracket collar around the mast arm + strut to housing back.
	_taper_tube(st, Vector3(x - 0.08, ay, 0.0), Vector3(x + 0.08, ay, 0.0), ar + 0.025, ar + 0.025, STEEL_TRIM, 8, true, true)
	_box(st, Vector3(x, ay, -0.085), Vector3(0.11, 0.20, 0.14), STEEL)
	# Vertical 3-section SC highway-yellow housing body.
	_box(st, Vector3(x, yc, zc), Vector3(0.36, 1.06, 0.26), YELLOW_BODY, YELLOW_SHADE)
	# Subtle dark section-seam bands between the 3 stacked modules (readable from side & back).
	for sy in [yc + 0.165, yc - 0.165]:
		_box(st, Vector3(x, sy, zc + 0.005), Vector3(0.372, 0.022, 0.268), STEEL)
	# Dark recessed front door panel (-Z) inset inside the yellow bezel.
	var front_z := zc - 0.132
	_quad(st,
		Vector3(x + 0.15, yc - 0.49, front_z),
		Vector3(x + 0.15, yc + 0.49, front_z),
		Vector3(x - 0.15, yc + 0.49, front_z),
		Vector3(x - 0.15, yc - 0.49, front_z),
		Vector3.FORWARD, HOUSING_FACE)
	# Three 12-inch vertical lenses + angled black cutaway tunnel visors.
	var lenses := [[yc + 0.32, LENS_RED], [yc, LENS_AMBER], [yc - 0.32, LENS_GREEN]]
	var r_lens := 0.112
	var r_visor := 0.128
	var segs := 12
	for lens in lenses:
		var ly: float = lens[0]
		var lcol: Color = lens[1]
		var lc := Vector3(x, ly, front_z - 0.006)
		st.set_normal(Vector3.FORWARD)
		st.set_color(lcol)
		for i in segs:
			var a0 := TAU * float(i) / float(segs)
			var a1 := TAU * float(i + 1) / float(segs)
			st.add_vertex(lc)
			st.add_vertex(lc + Vector3(cos(a1) * r_lens, sin(a1) * r_lens, 0.0))
			st.add_vertex(lc + Vector3(cos(a0) * r_lens, sin(a0) * r_lens, 0.0))
		# Cutaway black visor hood over the upper ~230 deg of the lens.
		var v_steps := 8
		var ang0 := deg_to_rad(-25.0)
		var ang1 := deg_to_rad(205.0)
		for i in v_steps:
			var a0 := lerpf(ang0, ang1, float(i) / float(v_steps))
			var a1 := lerpf(ang0, ang1, float(i + 1) / float(v_steps))
			var n0 := Vector3(cos(a0), sin(a0), 0.0)
			var n1 := Vector3(cos(a1), sin(a1), 0.0)
			# Longer visor at the top crown, angled back along the cheeks.
			var d0 := lerpf(0.11, 0.22, clampf((sin(a0) + 0.45) / 1.45, 0.0, 1.0))
			var d1 := lerpf(0.11, 0.22, clampf((sin(a1) + 0.45) / 1.45, 0.0, 1.0))
			var b0 := Vector3(x, ly, front_z) + n0 * r_visor
			var b1 := Vector3(x, ly, front_z) + n1 * r_visor
			var f0 := b0 + Vector3(0.0, 0.0, -d0)
			var f1 := b1 + Vector3(0.0, 0.0, -d1)
			st.set_color(VISOR_DARK)
			st.set_normal(n0); st.add_vertex(b0)
			st.set_normal(n0); st.add_vertex(f0)
			st.set_normal(n1); st.add_vertex(f1)
			st.set_normal(n0); st.add_vertex(b0)
			st.set_normal(n1); st.add_vertex(f1)
			st.set_normal(n1); st.add_vertex(b1)

static func _add_street_sign(st: SurfaceTool):
	var ay := _arm_y(SIGN_X)
	var sy := ay - SIGN_DROP
	var hw := SIGN_W * 0.5
	var hh := SIGN_H * 0.5
	var bd := 0.032  # crisp white border strip width
	# Two vertical steel hanger brackets clamping the sign cleanly beneath the mast arm.
	for sx in [SIGN_X - 0.74, SIGN_X + 0.74]:
		var s_ay := _arm_y(sx)
		var s_ar := _arm_r(sx)
		_taper_tube(st, Vector3(sx - 0.035, s_ay, 0.0), Vector3(sx + 0.035, s_ay, 0.0), s_ar + 0.018, s_ar + 0.018, STEEL_TRIM, 8, true, true)
		var top_y := s_ay - s_ar * 0.6
		var bot_y := sy + hh + 0.01
		_box(st, Vector3(sx, (top_y + bot_y) * 0.5, 0.0), Vector3(0.055, maxf(top_y - bot_y, 0.06), 0.07), STEEL)
	# Dark aluminum backing core.
	_box(st, Vector3(SIGN_X, sy, 0.0), Vector3(SIGN_W, SIGN_H, 0.046), STEEL_TRIM)
	# Both front (-Z) and back (+Z) faces: non-overlapping green center + 4 white border strips.
	var ix0 := SIGN_X - hw + bd
	var ix1 := SIGN_X + hw - bd
	var iy0 := sy - hh + bd
	var iy1 := sy + hh - bd
	var ox0 := SIGN_X - hw + 0.012
	var ox1 := SIGN_X + hw - 0.012
	var oy0 := sy - hh + 0.012
	var oy1 := sy + hh - 0.012
	for side: float in [-1.0, 1.0]:
		var z := side * 0.026
		var n := Vector3(0.0, 0.0, side)
		var q := func(x0: float, x1: float, y0: float, y1: float, col: Color):
			if side < 0.0:
				_quad(st, Vector3(x1, y0, z), Vector3(x1, y1, z), Vector3(x0, y1, z), Vector3(x0, y0, z), n, col)
			else:
				_quad(st, Vector3(x0, y0, z), Vector3(x0, y1, z), Vector3(x1, y1, z), Vector3(x1, y0, z), n, col)
		# Green field
		q.call(ix0, ix1, iy0, iy1, SIGN_GREEN)
		# 4 non-overlapping white border strips
		q.call(ox0, ox1, iy1, oy1, SIGN_WHITE)
		q.call(ox0, ox1, oy0, iy0, SIGN_WHITE)
		q.call(ox0, ix0, iy0, iy1, SIGN_WHITE)
		q.call(ix1, ox1, iy0, iy1, SIGN_WHITE)

static func _add_ped_head(st: SurfaceTool):
	var py := 2.95  # clear of rider/pedestrian headroom
	var px := 0.27
	_taper_tube(st, Vector3(0.0, py, 0.0), Vector3(px - 0.12, py, 0.0), 0.036, 0.036, STEEL, 6, false, false)
	_box(st, Vector3(px, py, 0.0), Vector3(0.28, 0.32, 0.18), STEEL, STEEL_TRIM)
	# Compact dark visor + muted amber pedestrian indicator on -Z.
	var fz := -0.094
	_quad(st, Vector3(px + 0.11, py - 0.13, fz), Vector3(px + 0.11, py + 0.13, fz), Vector3(px - 0.11, py + 0.13, fz), Vector3(px - 0.11, py - 0.13, fz), Vector3.FORWARD, HOUSING_FACE)
	_quad(st, Vector3(px + 0.055, py - 0.06, fz - 0.004), Vector3(px + 0.055, py + 0.06, fz - 0.004), Vector3(px - 0.055, py + 0.06, fz - 0.004), Vector3(px - 0.055, py - 0.06, fz - 0.004), Vector3.FORWARD, PED_GLOW)
	_box(st, Vector3(px, py + 0.14, fz - 0.05), Vector3(0.26, 0.02, 0.10), VISOR_DARK)
	_box(st, Vector3(px - 0.12, py + 0.04, fz - 0.045), Vector3(0.02, 0.20, 0.09), VISOR_DARK)
	_box(st, Vector3(px + 0.12, py + 0.04, fz - 0.045), Vector3(0.02, 0.20, 0.09), VISOR_DARK)

static func mesh() -> ArrayMesh:
	if _mesh != null:
		return _mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Stepped octagonal base shroud (extends 10 cm below ground for sloped curbs) + collar ring.
	_taper_tube(st, Vector3(0.0, -0.10, 0.0), Vector3(0.0, 0.42, 0.0), 0.215, 0.16, STEEL, 8, false, true)
	_taper_tube(st, Vector3(0.0, 0.42, 0.0), Vector3(0.0, 0.49, 0.0), 0.175, 0.165, STEEL_TRIM, 8, true, true)
	# Main tapered vertical steel mast + top finial cap.
	_taper_tube(st, Vector3(0.0, 0.48, 0.0), Vector3(0.0, 6.70, 0.0), 0.145, 0.102, STEEL, 8, false, true)
	_taper_tube(st, Vector3(0.0, 6.70, 0.0), Vector3(0.0, 6.80, 0.0), 0.118, 0.052, STEEL_TRIM, 8, false, true)
	# Heavy mast-arm clamp collar & gusset flange on pole.
	_taper_tube(st, Vector3(0.0, 5.47, 0.0), Vector3(0.0, 5.83, 0.0), 0.148, 0.144, STEEL_TRIM, 8, true, true)
	_box(st, Vector3(0.15, 5.65, 0.0), Vector3(0.12, 0.34, 0.23), STEEL_TRIM)
	# Single tapered horizontal cantilever mast arm with end cap.
	_taper_tube(st, ARM_START, ARM_END, 0.102, 0.062, STEEL, 8, false, true)
	# Two vertical 3-section yellow signal heads + green highway street-name sign + pole ped head.
	for hx in HEAD_XS:
		_add_signal_head(st, hx)
	_add_street_sign(st)
	_add_ped_head(st)
	_mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.68
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mesh.surface_set_material(0, mat)
	return _mesh

static func emit(spec: Array, far: float) -> Node3D:
	var root_node := Node3D.new()
	root_node.name = "tr_mast_signal"
	root_node.transform = spec[0]
	var visual := MeshInstance3D.new()
	visual.mesh = mesh()
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visual.visibility_range_end = far
	root_node.add_child(visual)
	var sy := _arm_y(SIGN_X) - SIGN_DROP
	var sign_font := LANDMARK_SIGNS.font()
	for face: float in [-1.0, 1.0]:
		var label := Label3D.new()
		label.text = spec[1]
		label.position = Vector3(SIGN_X, sy, 0.038 * face)
		label.rotation.y = PI if face < 0.0 else 0.0
		label.double_sided = false
		label.font = sign_font
		label.font_size = 32
		var width := sign_font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 32).x
		label.pixel_size = minf(0.0125, 2.20 / maxf(width, 1.0))
		label.modulate = Color("#f6f8f4")
		label.outline_size = 0
		label.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
		label.no_depth_test = false
		label.visibility_range_end = far
		root_node.add_child(label)
	return root_node

## Return crosswalk centre distance along `arm` for a Travelers Rest signalized
## streetscape intersection, measured strictly from crossing arms so opposite
## straight-through arms do not push the brick crosswalk into curbside parking.
static func crosswalk_along(arm: Array, drive_arms: Array, crosswalk_w: float) -> float:
	var cr_reach := 0.0
	for other in drive_arms:
		if other != arm and (arm[3] as Vector2).dot(other[3]) > -0.7:
			cr_reach = maxf(cr_reach, float(other[4]) / maxf(absf((arm[3] as Vector2).cross(other[3])), 0.5))
	cr_reach = minf(cr_reach, float(arm[4]) * 2.0 + 4.0) + 1.0
	var along := cr_reach + crosswalk_w * 0.5
	if arm[5] == "main_st":
		along = maxf(along, 9.0)
	return along
