extends "res://games/stage.gd"
## Fort Fight: two teams build-and-blast soft foam castles on the infield of Fluor Field.
const HALF := Vector2(13.0, 7.1)      # playable infield from center
const CREEK := 0.54                   # half-width of the chalk creek nobody crosses
const FORT_X := 9.85                  # castle spine x on each half
const BLK_SZ := Vector3(0.60, 0.60, 1.00)
const COL_Z := 1.04
const ROW_Y := 0.61
const R_BALL := 0.27
const R_GIANT := 0.78
const BALL_GRAV := 19.0
const MAX_BALLS := 18
const ARC_DOTS := 12

var blocks := []                      # fort foam blocks
var balls := []                       # foam balls (normal + giant)
var _next_ball_id := 1
var _carry := {}                      # seat id -> ball id (-1 = empty)
var _aiming := {}                     # seat id -> bool (holding A to charge throw)
var _charge := {}                     # seat id -> 0..1
var _aim_dir := {}                    # seat id -> Vector3
var _dodge := {}                      # seat id -> [s left, dir, cooldown]
var _catch_win := {}                  # seat id -> s remaining in catch window
var _throw_t := {}                    # seat id -> s remaining in throw follow-through
var _mind := {}                       # CPU state per seat id

var _machine_t := [1.6, 1.6]          # ball machine timers per team
var _machine_nodes := []              # visual pitching machines (for recoil)
var _machine_recoil := [0.0, 0.0]
var _double_mode := false
var _next_giant := 25.0
var _giant_shown := false

var _arc_mm: MultiMesh                # pooled dotted arc spheres for human throwers
var _reticles := {}                   # seat id -> MeshInstance3D landing mark
var _reticle_pins := {}               # seat id -> MeshInstance3D elevated target beacon
var _giant_ring: MeshInstance3D       # pulsing drop target on the chalk creek
var _flag_nodes := []                 # [Node3D cloth, phase] animated in frame()
var _own_block_mesh: Mesh             # cached foam_block.glb mesh if present
var _own_block_rot := 0.0             # yaw to orient 1.0m length along Z
var _own_ball_mesh: Mesh              # cached foam_ball.glb mesh if present
var _own_ball_scale := 1.0
var _fallback_meshes := {}            # cached procedural castle block meshes
var _trim_meshes := {}                # cached single-draw castle trims for Astra foam_block.glb
var _ball_mesh: Mesh
var _giant_mesh: Mesh
var _mat_reticle := []                # [blue, gold, hot]
var _mat_giant_ring: StandardMaterial3D
var _spots := []
var _fort_done := false

func build():
	light(Color("82c2ea"), Color("ffebd0"), Vector3(-46, -28, 0), 1.32, 0.72, Color("f3ead2"))
	_probe_art()
	_build_ground()
	_build_perimeter()
	_build_fluor_field()
	_build_machines()
	_build_aim_fx()
	_build_forts()
	_build_spawn_spots()
	guests([Vector3.ZERO])
	_line_up()
	_spawn_initial_balls()
	cam = preload("res://games/cam.gd").new()
	cam.pitch = 28.0
	cam.near_d = 17.6
	cam.far_d = 27.0
	cam.margin = 2.0
	cam.lift = 1.95
	cam.limit = Rect2(-3.0, -1.5, 6.0, 3.0)
	add_child(cam)
	cam.current = true

func _probe_art():
	var b := KIT.own(null, "foam_block")
	if b:
		var ms := b.find_children("*", "MeshInstance3D", true, false)
		if not ms.is_empty():
			var mi: MeshInstance3D = ms[0]
			_own_block_mesh = mi.mesh
			var ab := _own_block_mesh.get_aabb()
			_own_block_rot = PI * 0.5 if ab.size.x > ab.size.z else 0.0
		b.free()
	var s := KIT.own(null, "foam_ball")
	if s:
		var ms := s.find_children("*", "MeshInstance3D", true, false)
		if not ms.is_empty():
			var mi: MeshInstance3D = ms[0]
			_own_ball_mesh = mi.mesh
			var ab := _own_ball_mesh.get_aabb()
			var d := maxf(0.1, maxf(ab.size.x, maxf(ab.size.y, ab.size.z)))
			_own_ball_scale = (R_BALL * 2.0) / d
		s.free()
	_build_procedural_meshes()

func _build_procedural_meshes():
	# Rounded castle foam block meshes (used directly when foam_block.glb is absent,
	# and their architectural crowns are always used for battlements/arch/flag look)
	_fallback_meshes["wall"] = _make_foam_block_mesh(false, false)
	_fallback_meshes["battlement"] = _make_foam_block_mesh(true, false)
	_fallback_meshes["arch"] = _make_arch_block_mesh()
	_fallback_meshes["tower"] = _make_tower_top_mesh()
	_fallback_meshes["flag"] = _make_flag_base_mesh()
	_trim_meshes["battlement"] = _make_battlement_trim()
	_trim_meshes["tower"] = _make_tower_trim()
	_trim_meshes["flag"] = _make_flag_trim()
	_ball_mesh = _make_foam_ball_mesh(R_BALL, false)
	_giant_mesh = _make_foam_ball_mesh(R_GIANT, true)

func _add_lump(st: SurfaceTool, m: Mesh, t: Transform3D, c_lo: Color, c_hi: Color, alpha := 0.75):
	var arr := m.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var ab := m.get_aabb()
	var h := maxf(0.001, ab.size.y)
	for i in arr[Mesh.ARRAY_INDEX]:
		var k := clampf((v[i].y - ab.position.y) / h, 0.0, 1.0)
		var c := c_lo.lerp(c_hi, k)
		c.a = alpha
		st.set_color(c)
		st.set_normal((t.basis.inverse().transposed() * n[i]).normalized())
		st.add_vertex(t * v[i])

func _make_foam_block_mesh(merlons: bool, window: bool) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_lump(st, KIT.box(BLK_SZ, 0.09), Transform3D(), Color(0.84, 0.84, 0.86), Color(1.0, 1.0, 1.0), 0.75)
	# subtle top cream bevel lip for handmade soft-foam seam
	_add_lump(st, KIT.box(Vector3(BLK_SZ.x * 0.88, 0.04, BLK_SZ.z * 0.90), 0.015), Transform3D(Basis(), Vector3(0, BLK_SZ.y * 0.5, 0)), Color(0.95, 0.93, 0.88), Color(1.0, 0.99, 0.95), 0.75)
	if merlons:
		for sz in [-0.28, 0.28]:
			_add_lump(st, KIT.box(Vector3(0.46, 0.26, 0.32), 0.06), Transform3D(Basis(), Vector3(0, BLK_SZ.y * 0.5 + 0.11, sz)), Color(0.88, 0.88, 0.9), Color(1.0, 1.0, 1.0), 0.75)
	if window:
		_add_lump(st, KIT.box(Vector3(BLK_SZ.x + 0.03, 0.28, 0.18), 0.03), Transform3D(), Color("2b1c14"), Color("433025"), 1.0)
	return st.commit()

func _make_arch_block_mesh() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# main lintel span slightly wider so it visually seats onto both gate piers
	_add_lump(st, KIT.box(Vector3(0.62, 0.44, 1.24), 0.08), Transform3D(Basis(), Vector3(0, 0.08, 0)), Color(0.86, 0.86, 0.88), Color(1.0, 1.0, 1.0), 0.75)
	# rounded arch shoulders curving down toward the gate opening
	for sz in [-0.46, 0.46]:
		_add_lump(st, KIT.box(Vector3(0.56, 0.34, 0.28), 0.07), Transform3D(Basis(), Vector3(0, -0.14, sz)), Color(0.82, 0.82, 0.85), Color(0.96, 0.96, 0.98), 0.75)
	# golden keystone accent at center of arch
	_add_lump(st, KIT.box(Vector3(0.66, 0.28, 0.24), 0.05), Transform3D(Basis(), Vector3(0, 0.06, 0)), KIT.HONEY.darkened(0.08), KIT.GOLD, 1.0)
	return st.commit()

func _make_tower_top_mesh() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_lump(st, KIT.box(Vector3(0.68, 0.58, 0.96), 0.09), Transform3D(), Color(0.86, 0.86, 0.88), Color(1.0, 1.0, 1.0), 0.75)
	# 4 chunky turret corner merlons
	for sx in [-0.21, 0.21]:
		for sz in [-0.32, 0.32]:
			_add_lump(st, KIT.box(Vector3(0.24, 0.28, 0.26), 0.05), Transform3D(Basis(), Vector3(sx, 0.38, sz)), Color(0.9, 0.9, 0.92), Color(1.0, 1.0, 1.0), 0.75)
	# cute arrow-slit window on both faces
	_add_lump(st, KIT.box(Vector3(0.71, 0.26, 0.16), 0.03), Transform3D(Basis(), Vector3(0, -0.02, 0)), Color("2b1c14"), Color("3f2b20"), 1.0)
	return st.commit()

func _make_flag_base_mesh() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# royal keep crown block with gold trim band
	_add_lump(st, KIT.box(Vector3(0.66, 0.58, 0.96), 0.09), Transform3D(), Color(0.88, 0.88, 0.9), Color(1.0, 1.0, 1.0), 0.75)
	_add_lump(st, KIT.box(Vector3(0.71, 0.13, 1.01), 0.03), Transform3D(Basis(), Vector3(0, 0.16, 0)), KIT.HONEY.darkened(0.06), KIT.GOLD, 1.0)
	for sz in [-0.32, 0.0, 0.32]:
		_add_lump(st, KIT.box(Vector3(0.48, 0.22, 0.22), 0.05), Transform3D(Basis(), Vector3(0, 0.36, sz)), KIT.HONEY.darkened(0.05), KIT.GOLD, 1.0)
	return st.commit()

func _make_battlement_trim() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sz: float in [-0.28, 0.28]:
		_add_lump(st, KIT.box(Vector3(0.44, 0.25, 0.30), 0.05), Transform3D(Basis(), Vector3(0, BLK_SZ.y * 0.5 + 0.10, sz)), Color(0.90, 0.90, 0.92), Color(1.0, 1.0, 1.0), 0.75)
	return st.commit()

func _make_tower_trim() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sx_m: float in [-0.19, 0.19]:
		for sz_m: float in [-0.31, 0.31]:
			_add_lump(st, KIT.box(Vector3(0.22, 0.26, 0.24), 0.045), Transform3D(Basis(), Vector3(sx_m, BLK_SZ.y * 0.5 + 0.10, sz_m)), Color(0.92, 0.92, 0.94), Color(1.0, 1.0, 1.0), 0.75)
	_add_lump(st, KIT.box(Vector3(0.64, 0.24, 0.16), 0.025), Transform3D(Basis(), Vector3(0, -0.02, 0)), KIT.INK, Color("3f2b20"), 1.0)
	_add_lump(st, KIT.pillar(0.032, 0.95, 0.025, 8), Transform3D(Basis(), Vector3(0, 0.30, 0)), KIT.OAT, KIT.PAPER, 1.0)
	return st.commit()

func _make_flag_trim() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_lump(st, KIT.box(Vector3(0.66, 0.12, 1.04), 0.03), Transform3D(Basis(), Vector3(0, 0.16, 0)), KIT.HONEY.darkened(0.05), KIT.GOLD, 1.0)
	for sz_c: float in [-0.32, 0.0, 0.32]:
		_add_lump(st, KIT.box(Vector3(0.44, 0.20, 0.22), 0.045), Transform3D(Basis(), Vector3(0, BLK_SZ.y * 0.5 + 0.08, sz_c)), KIT.HONEY.darkened(0.04), KIT.GOLD, 1.0)
	_add_lump(st, KIT.pillar(0.045, 1.55, 0.035, 10), Transform3D(Basis(), Vector3(0, 0.30, 0)), KIT.HONEY, KIT.GOLD, 1.0)
	_add_lump(st, KIT.ball(0.10), Transform3D(Basis(), Vector3(0, 1.88, 0)), KIT.HONEY, KIT.GOLD, 1.0)
	return st.commit()

func _make_foam_ball_mesh(r: float, giant: bool) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const U := 24
	const V := 12
	var at := func(i: int, j: int) -> Vector3:
		var a := TAU * i / U
		var b := PI * j / V
		return Vector3(sin(b) * cos(a), cos(b), sin(b) * sin(a))
	for j in V:
		for i in U:
			var col: Color
			if giant:
				var stripe: bool = (i / 3) % 2 == 0
				col = KIT.HONEY if stripe else KIT.RUST
				if j < 2 or j >= V - 2: col = KIT.GOLD
				col.a = 1.0
			else:
				# foam ball with soft cream seam band so spin reads clearly
				var band: bool = (j == 5 or j == 6) or (i % 6 == 0)
				col = Color(0.98, 0.96, 0.90, 1.0) if band else Color(0.95, 0.95, 0.95, 0.75)
			for q in [[i, j], [i + 1, j], [i + 1, j + 1], [i, j], [i + 1, j + 1], [i, j + 1]]:
				var v: Vector3 = at.call(q[0], q[1])
				st.set_color(col)
				st.set_normal(v)
				st.add_vertex(v * r)
	return st.commit()

func _make_flag_cloth_mesh(length: float, tall: float, c_a: Color, c_b: Color) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGS := 5
	for i in SEGS:
		var t0 := float(i) / SEGS
		var t1 := float(i + 1) / SEGS
		var x0 := t0 * length
		var x1 := t1 * length
		var h0 := tall * (1.0 - t0 * 0.45)
		var h1 := tall * (1.0 - t1 * 0.45)
		var w0 := sin(t0 * PI) * 0.08
		var w1 := sin(t1 * PI) * 0.08
		var p00 := Vector3(x0, -h0 * 0.5, w0)
		var p10 := Vector3(x1, -h1 * 0.5, w1)
		var p11 := Vector3(x1, h1 * 0.5, w1)
		var p01 := Vector3(x0, h0 * 0.5, w0)
		var col := c_a if i % 2 == 0 else c_b
		col.a = 1.0
		for tri in [[p00, p10, p11], [p00, p11, p01], [p00, p11, p10], [p00, p01, p11]]:
			var n: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
			for pt in tri:
				st.set_color(col)
				st.set_normal(n)
				st.add_vertex(pt)
	return st.commit()

func _build_ground():
	# Wide ballpark outfield grass so no world edge ever shows
	KIT.put(self, KIT.flat(Vector2(180, 140)), Vector3(0, -0.06, -16), KIT.ground(Color("66943f"), Color("5b8737"), 3.6)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Warm ballpark infield clay apron framing the playable diamond
	KIT.put(self, KIT.flat(Vector2(HALF.x * 2.0 + 7.2, HALF.y * 2.0 + 5.6)), Vector3(0, -0.028, -0.4), KIT.ground(Color("c69262"), Color("b78353"), 0.0, 1.0)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Main playable infield grass: calm, warm, readable medium green with mowed ballpark stripes
	KIT.put(self, KIT.flat(Vector2(HALF.x * 2.0 + 0.6, HALF.y * 2.0 + 0.6)), Vector3(0, 0.0, 0.0), KIT.ground(Color("7ba94e"), Color("709d45"), 2.4)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Subtle warm clay pitcher's path & base paths around the rim
	var clay_mat := KIT.ground(Color("cc9b6c"), Color("be8c5e"), 0.0, 0.8)
	for sz in [-1.0, 1.0]:
		KIT.put(self, KIT.flat(Vector2(HALF.x * 2.0 + 0.2, 1.15)), Vector3(0, 0.004, sz * (HALF.y - 0.55)), clay_mat).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for sx in [-1.0, 1.0]:
		KIT.put(self, KIT.flat(Vector2(3.6, HALF.y * 2.0 - 1.2)), Vector3(sx * (HALF.x - 1.8), 0.005, 0), clay_mat).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Solid floor collider
	KIT.solid(self, KIT.box_shape(Vector3(70, 1.0, 50)), Vector3(0, -0.5, 0))
	# Invisible tall creek collider (layer 1) keeps players on their own half while balls fly right over!
	KIT.solid(self, KIT.box_shape(Vector3(CREEK * 2.0, 8.0, HALF.y * 2.0 + 2.0)), Vector3(0, 4.0, 0))
	# Chalk lines & Chalk Creek
	var chalk := Color("f5f0df")
	var chalk_soft := Color("e6e0cc")
	var put_line := func(sz: Vector2, at: Vector3, c: Color = chalk, y := 0.013):
		var m := KIT.put(self, KIT.flat(sz), at + Vector3.UP * y, c)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Outer chalk foul/play lines
	put_line.call(Vector2(HALF.x * 2.0, 0.14), Vector3(0, 0, -HALF.y + 0.08))
	put_line.call(Vector2(HALF.x * 2.0, 0.14), Vector3(0, 0, HALF.y - 0.08))
	for sx in [-1.0, 1.0]:
		put_line.call(Vector2(0.14, HALF.y * 2.0), Vector3(sx * (HALF.x - 0.08), 0, 0))
		# Soft team-colored castle foundation mat under each fort
		var tc: Color = KIT.TEAM[0 if sx < 0 else 1]
		var mat_pad := KIT.put(self, KIT.box(Vector3(2.4, 0.05, 7.6), 0.02), Vector3(sx * (FORT_X - 0.3), 0.018, 0), tc.lerp(KIT.OAT, 0.42))
		mat_pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Team-tinted chalk border inside each half near the creek
		put_line.call(Vector2(0.12, HALF.y * 2.0 - 0.6), Vector3(sx * (CREEK + 0.16), 0, 0), tc.lightened(0.28), 0.012)
	# Chalk Creek down the middle: grass shows through between twin wavy chalk banks + playful chalk ripples!
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const STEPS := 32
	var add_strip := func(x_off: float, amp: float, phase: float, w: float, c: Color):
		for i in STEPS:
			var t0 := float(i) / STEPS
			var t1 := float(i + 1) / STEPS
			var z0 := lerpf(-HALF.y + 0.15, HALF.y - 0.15, t0)
			var z1 := lerpf(-HALF.y + 0.15, HALF.y - 0.15, t1)
			var x0 := x_off + sin(t0 * TAU * 3.5 + phase) * amp
			var x1 := x_off + sin(t1 * TAU * 3.5 + phase) * amp
			var p00 := Vector3(x0 - w, 0.016, z0)
			var p01 := Vector3(x0 + w, 0.016, z0)
			var p10 := Vector3(x1 - w, 0.016, z1)
			var p11 := Vector3(x1 + w, 0.016, z1)
			# Upward-facing (+Y) winding!
			for pt in [p00, p11, p10, p00, p01, p11]:
				st.set_color(Color(c.r, c.g, c.b, 1.0))
				st.set_normal(Vector3.UP)
				st.add_vertex(pt)
	add_strip.call(-CREEK, 0.085, 0.0, 0.075, chalk)
	add_strip.call(CREEK, 0.085, 2.0, 0.075, chalk)
	# Playful broken chalk wave dashes inside the creek (upward-facing!)
	for k in 9:
		var zc := lerpf(-HALF.y + 0.9, HALF.y - 0.9, float(k) / 8.0)
		if absf(zc) < 1.35: continue
		var xo := -0.14 if k % 2 == 0 else 0.14
		for seg in 5:
			var s0 := float(seg) / 5.0
			var s1 := float(seg + 1) / 5.0
			var za := zc - 0.42 + s0 * 0.84
			var zb := zc - 0.42 + s1 * 0.84
			var xa := xo + sin(s0 * PI) * 0.13
			var xb := xo + sin(s1 * PI) * 0.13
			for pt in [Vector3(xa - 0.038, 0.015, za), Vector3(xb + 0.038, 0.015, zb), Vector3(xb - 0.038, 0.015, zb),
					Vector3(xa - 0.038, 0.015, za), Vector3(xa + 0.038, 0.015, za), Vector3(xb + 0.038, 0.015, zb)]:
				st.set_color(Color(chalk_soft.r, chalk_soft.g, chalk_soft.b, 1.0))
				st.set_normal(Vector3.UP)
				st.add_vertex(pt)
	var creek_m := KIT.put(self, st.commit(), Vector3.ZERO, KIT.paint())
	creek_m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Center pitcher's ring (Giant Ball drop spot)
	var mid_ring := KIT.put(self, KIT.ring(1.30, 0.07), Vector3(0, 0.012, 0), chalk)
	mid_ring.scale.y = 0.2
	mid_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Cute ballpark white canvas bases at corners
	for bp in [Vector3(-HALF.x + 0.9, 0.03, -HALF.y + 0.85), Vector3(-HALF.x + 0.9, 0.03, HALF.y - 0.85), Vector3(HALF.x - 0.9, 0.03, -HALF.y + 0.85), Vector3(HALF.x - 0.9, 0.03, HALF.y - 0.85)]:
		var base := KIT.put(self, KIT.box(Vector3(0.56, 0.07, 0.56), 0.025), bp, KIT.PAPER, Vector3(0, PI * 0.25, 0))
		base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _build_perimeter():
	# Low rounded ballpark outfield railing around the play area (low in front so camera never clips!)
	var green := Color("2e623c")
	var yellow := Color("f0c44b")
	var brick := Color("a5503b")
	# Invisible perimeter solid walls so guests stay cleanly inside the infield
	KIT.solid(self, KIT.box_shape(Vector3(HALF.x * 2.0 + 2.0, 8.0, 0.8)), Vector3(0, 4.0, -HALF.y - 0.45))
	KIT.solid(self, KIT.box_shape(Vector3(HALF.x * 2.0 + 2.0, 8.0, 0.8)), Vector3(0, 4.0, HALF.y + 0.45))
	for sx in [-1.0, 1.0]:
		KIT.solid(self, KIT.box_shape(Vector3(0.8, 8.0, HALF.y * 2.0 + 2.0)), Vector3(sx * (HALF.x + 0.45), 4.0, 0))
	# Visual padded rim batched into one clean SurfaceTool mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Back wall (low padded wall + yellow rail)
	for sx: float in [-1.0, 1.0]:
		var tc: Color = KIT.TEAM[0 if sx < 0 else 1]
		var wx: float = sx * (HALF.x * 0.5)
		_add_lump(st, KIT.box(Vector3(HALF.x - 0.2, 0.58, 0.42), 0.08), Transform3D(Basis(), Vector3(wx, 0.29, -HALF.y - 0.25)), green.darkened(0.08), green.lightened(0.06), 1.0)
		_add_lump(st, KIT.box(Vector3(HALF.x - 0.3, 0.14, 0.46), 0.05), Transform3D(Basis(), Vector3(wx, 0.62, -HALF.y - 0.25)), yellow.darkened(0.05), yellow.lightened(0.1), 1.0)
		# Team accent bumper strip facing inward
		_add_lump(st, KIT.box(Vector3(HALF.x - 1.2, 0.18, 0.12), 0.04), Transform3D(Basis(), Vector3(wx, 0.32, -HALF.y - 0.04)), tc.darkened(0.1), tc.lightened(0.15), 1.0)
		# Low front rail (camera side)
		_add_lump(st, KIT.box(Vector3(HALF.x - 0.2, 0.26, 0.34), 0.06), Transform3D(Basis(), Vector3(wx, 0.13, HALF.y + 0.22)), green.darkened(0.06), green.lightened(0.05), 1.0)
		_add_lump(st, KIT.box(Vector3(HALF.x - 0.3, 0.09, 0.38), 0.03), Transform3D(Basis(), Vector3(wx, 0.29, HALF.y + 0.22)), tc.darkened(0.08), tc.lightened(0.14), 1.0)
		# Left & right end walls
		_add_lump(st, KIT.box(Vector3(0.46, 0.66, HALF.y * 2.0 + 0.6), 0.08), Transform3D(Basis(), Vector3(sx * (HALF.x + 0.25), 0.33, 0)), green.darkened(0.08), green.lightened(0.05), 1.0)
		_add_lump(st, KIT.box(Vector3(0.50, 0.15, HALF.y * 2.0 + 0.5), 0.05), Transform3D(Basis(), Vector3(sx * (HALF.x + 0.25), 0.70, 0)), tc.darkened(0.08), tc.lightened(0.12), 1.0)
		# Corner brick bollards
		for sz in [-1.0, 1.0]:
			_add_lump(st, KIT.box(Vector3(0.72, 0.92, 0.72), 0.08), Transform3D(Basis(), Vector3(sx * (HALF.x + 0.28), 0.46, sz * (HALF.y + 0.26))), brick.darkened(0.1), brick.lightened(0.08), 1.0)
			_add_lump(st, KIT.box(Vector3(0.80, 0.16, 0.80), 0.04), Transform3D(Basis(), Vector3(sx * (HALF.x + 0.28), 0.96, sz * (HALF.y + 0.26))), KIT.OAT.darkened(0.05), KIT.PAPER, 1.0)
	KIT.put(self, st.commit(), Vector3.ZERO, KIT.paint())

func _build_fluor_field():
	# Toy-scale miniature Fluor Field framed cleanly inside the 31-deg camera:
	# Green Monster outfield wall + yellow line + manual board, West End red brick stadium + warehouse loft,
	# grand FLUOR FIELD scoreboard (offset left of HUD), 4 stadium light towers, dugouts, bleachers, bunting & trees!
	var monster := Color("2b5e3b")
	var monster_dk := Color("1f462c")
	var yellow := Color("f0c44b")
	var brick := Color("a8523d")
	var brick_dk := Color("8b3f2e")
	var stone := Color("e8d9be")
	var steel := Color("59636c")
	var wood := Color("b48458")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 1. Iconic GREEN MONSTER left/center-left outfield wall (x = -28 to +1.8, z = -12.6, height 4.1m)
	_add_lump(st, KIT.box(Vector3(30.0, 4.1, 1.3), 0.12), Transform3D(Basis(), Vector3(-13.1, 2.05, -12.6)), monster_dk, monster, 1.0)
	# Yellow home-run top rail along the Green Monster
	_add_lump(st, KIT.box(Vector3(30.2, 0.24, 1.46), 0.07), Transform3D(Basis(), Vector3(-13.1, 4.16, -12.6)), yellow.darkened(0.08), yellow.lightened(0.12), 1.0)
	# Monster roof railing posts & rail
	for i in 10:
		var rx := -26.5 + i * 3.0
		_add_lump(st, KIT.pillar(0.06, 0.85, 0.05, 8), Transform3D(Basis(), Vector3(rx, 4.24, -12.1)), monster_dk, monster, 1.0)
	_add_lump(st, KIT.box(Vector3(28.0, 0.10, 0.10), 0.03), Transform3D(Basis(), Vector3(-13.1, 5.04, -12.1)), monster_dk, monster.lightened(0.15), 1.0)
	# Recessed manual Fenway-style green scoreboard panel built into the Green Monster
	_add_lump(st, KIT.box(Vector3(8.4, 2.15, 0.22), 0.05), Transform3D(Basis(), Vector3(-9.6, 2.15, -11.9)), Color("1b3925"), Color("234a30"), 1.0)
	_add_lump(st, KIT.box(Vector3(8.65, 0.12, 0.26), 0.03), Transform3D(Basis(), Vector3(-9.6, 3.24, -11.9)), KIT.OAT, KIT.PAPER, 1.0)
	_add_lump(st, KIT.box(Vector3(8.65, 0.12, 0.26), 0.03), Transform3D(Basis(), Vector3(-9.6, 1.06, -11.9)), KIT.OAT, KIT.PAPER, 1.0)
	for row in 3:
		for col in 7:
			var bx := -12.9 + col * 1.10
			var by := 2.75 - row * 0.58
			var lit := (row + col) % 3 == 0
			_add_lump(st, KIT.box(Vector3(0.74, 0.36, 0.08), 0.02), Transform3D(Basis(), Vector3(bx, by, -11.78)), KIT.HONEY if lit else Color("d8d5c2"), KIT.GOLD if lit else KIT.PAPER, 0.25 if lit else 1.0)

	# 2. Iconic West End RED BRICK stadium wall & warehouse loft (right-center + left warehouse)
	_add_lump(st, KIT.box(Vector3(27.0, 3.8, 1.4), 0.12), Transform3D(Basis(), Vector3(15.2, 1.9, -12.5)), brick_dk, brick, 1.0)
	_add_lump(st, KIT.box(Vector3(27.4, 0.30, 1.65), 0.07), Transform3D(Basis(), Vector3(15.2, 3.90, -12.5)), stone.darkened(0.08), stone, 1.0)
	for i in 6:
		var bx := 3.2 + i * 4.0
		_add_lump(st, KIT.box(Vector3(0.75, 4.15, 1.72), 0.07), Transform3D(Basis(), Vector3(bx, 2.08, -12.45)), brick_dk, brick.lightened(0.06), 1.0)
		_add_lump(st, KIT.box(Vector3(0.90, 0.20, 1.85), 0.04), Transform3D(Basis(), Vector3(bx, 4.22, -12.45)), stone.darkened(0.06), KIT.PAPER, 1.0)
		if i < 5:
			var wx := bx + 2.0
			_add_lump(st, KIT.box(Vector3(1.9, 1.8, 0.24), 0.05), Transform3D(Basis(), Vector3(wx, 2.25, -11.75)), Color("364652"), Color("4b6172"), 1.0)
			_add_lump(st, KIT.box(Vector3(2.1, 0.18, 0.32), 0.04), Transform3D(Basis(), Vector3(wx, 1.32, -11.72)), stone.darkened(0.06), stone, 1.0)
			_add_lump(st, KIT.box(Vector3(2.1, 0.18, 0.32), 0.04), Transform3D(Basis(), Vector3(wx, 3.18, -11.72)), stone.darkened(0.06), stone, 1.0)
	# Warm brick West End warehouse rising behind right-center brick wall (reads cleanly in top-right!)
	_add_lump(st, KIT.box(Vector3(11.5, 6.2, 3.4), 0.14), Transform3D(Basis(), Vector3(10.8, 3.1, -15.4)), brick_dk, brick, 1.0)
	_add_lump(st, KIT.box(Vector3(12.0, 0.34, 3.7), 0.07), Transform3D(Basis(), Vector3(10.8, 6.32, -15.4)), stone.darkened(0.08), stone, 1.0)
	for i in 3:
		var wx := 7.6 + i * 3.2
		_add_lump(st, KIT.box(Vector3(1.5, 1.45, 0.22), 0.04), Transform3D(Basis(), Vector3(wx, 5.05, -13.68)), Color("576b79"), Color("8fb2c4"), 1.0)

	# 3. Grand FLUOR FIELD SCOREBOARD above the Green Monster (x = -9.9, completely clear of HUD & towers!)
	for sx: float in [-3.0, 3.0]:
		_add_lump(st, KIT.box(Vector3(0.48, 6.1, 0.48), 0.06), Transform3D(Basis(), Vector3(-9.9 + sx, 3.05, -13.5)), steel.darkened(0.15), steel.lightened(0.1), 1.0)
	_add_lump(st, KIT.box(Vector3(7.6, 2.75, 0.68), 0.11), Transform3D(Basis(), Vector3(-9.9, 5.7, -13.5)), Color("1d3a27"), Color("284e35"), 1.0)
	_add_lump(st, KIT.box(Vector3(8.0, 0.25, 0.80), 0.06), Transform3D(Basis(), Vector3(-9.9, 7.12, -13.5)), brick_dk, brick, 1.0)
	_add_lump(st, KIT.box(Vector3(6.7, 1.32, 0.18), 0.05), Transform3D(Basis(), Vector3(-9.9, 5.32, -13.12)), Color("14231b"), Color("1c3125"), 1.0)
	# Ballpark clock medallion on top of scoreboard
	_add_lump(st, KIT.pillar(0.58, 0.24, 0.58, 16), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(-9.9, 7.48, -13.45)), brick_dk, brick, 1.0)
	_add_lump(st, KIT.pillar(0.39, 0.28, 0.39, 16), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(-9.9, 7.48, -13.42)), KIT.OAT, KIT.PAPER, 1.0)
	for row in 2:
		for col in 5:
			var dx := -12.3 + col * 1.20
			var dy := 5.65 - row * 0.60
			var c := KIT.TEAM[0] if (row == 0 and col == 0) else (KIT.TEAM[1] if (row == 1 and col == 0) else KIT.HONEY)
			_add_lump(st, KIT.box(Vector3(0.70, 0.32, 0.08), 0.02), Transform3D(Basis(), Vector3(dx, dy, -13.02)), c.darkened(0.05), c.lightened(0.15), 0.25 if col > 0 else 1.0)

	# 4. Four Tall STADIUM LIGHT TOWERS symmetrically framing the scoreboard, HUD & brick warehouse!
	for tx: float in [-16.6, -5.6, 6.2, 16.4]:
		var tz := -14.8 if absf(tx) < 10.0 else -13.8
		var th := 7.05 if absf(tx) < 10.0 else 6.80
		var bw := 2.35 if absf(tx) < 10.0 else 2.75
		_add_lump(st, KIT.pillar(0.24, th, 0.14, 10), Transform3D(Basis(), Vector3(tx, 0, tz)), steel.darkened(0.18), steel.lightened(0.12), 1.0)
		var bank_t := Transform3D(Basis(Vector3.RIGHT, 0.42), Vector3(tx, th, tz + 0.26))
		_add_lump(st, KIT.box(Vector3(bw, 1.12, 0.24), 0.05), bank_t, steel.darkened(0.12), steel.lightened(0.08), 1.0)
		for lr in 2:
			for lc in 4:
				var lp := Vector3((-0.31 + float(lc) * 0.207) * bw, -0.22 + lr * 0.44, 0.15)
				_add_lump(st, KIT.box(Vector3(bw * 0.15, 0.27, 0.09), 0.02), bank_t * Transform3D(Basis(), lp), Color("fff6db"), Color("ffffff"), 0.25)

	# 5. Center ballpark brick home-plate planter & mini team pennant stand between bleachers
	_add_lump(st, KIT.box(Vector3(2.4, 0.56, 1.3), 0.07), Transform3D(Basis(), Vector3(0.0, 0.28, -10.1)), brick_dk, brick, 1.0)
	_add_lump(st, KIT.box(Vector3(2.58, 0.14, 1.45), 0.04), Transform3D(Basis(), Vector3(0.0, 0.62, -10.1)), stone.darkened(0.06), KIT.PAPER, 1.0)
	_add_lump(st, KIT.box(Vector3(1.1, 0.72, 0.24), 0.05), Transform3D(Basis(), Vector3(0.0, 1.02, -10.1)), monster_dk, monster, 1.0)
	_add_lump(st, KIT.ball(0.24), Transform3D(Basis(), Vector3(0.0, 1.54, -10.1)), KIT.OAT, KIT.PAPER, 1.0)
	_add_lump(st, KIT.box(Vector3(0.66, 0.08, 0.28), 0.02), Transform3D(Basis(), Vector3(0.0, 1.02, -10.1)), KIT.HONEY, KIT.GOLD, 1.0)

	# 6. Two Team DUGOUTS flanking left & right foul lines
	for sx: float in [-1.0, 1.0]:
		var tc: Color = KIT.TEAM[0 if sx < 0 else 1]
		var dx: float = sx * (HALF.x + 2.3)
		var dz := -3.4
		_add_lump(st, KIT.box(Vector3(2.2, 0.80, 5.8), 0.08), Transform3D(Basis(), Vector3(dx, 0.40, dz)), brick_dk, brick, 1.0)
		_add_lump(st, KIT.box(Vector3(2.6, 0.24, 6.4), 0.06), Transform3D(Basis(Vector3.FORWARD, sx * 0.12), Vector3(dx, 2.55, dz)), tc.darkened(0.15), tc.lightened(0.08), 1.0)
		for sz: float in [-2.4, 2.4]:
			_add_lump(st, KIT.pillar(0.09, 2.5, 0.08, 10), Transform3D(Basis(), Vector3(dx - sx * 0.95, 0, dz + sz)), steel, steel.lightened(0.12), 1.0)
		_add_lump(st, KIT.box(Vector3(0.60, 0.14, 4.8), 0.04), Transform3D(Basis(), Vector3(dx - sx * 0.35, 0.52, dz)), wood.darkened(0.1), wood.lightened(0.1), 1.0)

	# 7. Cozy Wooden BLEACHERS behind left & right far sideline (12 cheering spectators)
	var crowd_spots := []
	for side_x: float in [-7.6, 7.6]:
		for row in 2:
			var by := 0.44 + row * 0.46
			var bz := -HALF.y - 1.9 - row * 1.02
			_add_lump(st, KIT.box(Vector3(7.4, by, 0.92), 0.08), Transform3D(Basis(), Vector3(side_x, by * 0.5, bz)), wood.darkened(0.08 + row * 0.06), wood.lightened(0.08), 1.0)
			for i in 3:
				crowd_spots.append(Vector3(side_x - 2.1 + i * 2.1 + row * 0.35, by, bz))

	KIT.put(self, st.commit(), Vector3.ZERO, KIT.paint())

	# Clean ballpark sign on the scoreboard
	var sign := Label3D.new()
	sign.text = "FLUOR FIELD"
	sign.font = KIT.display(800)
	sign.font_size = 56
	sign.outline_size = 13
	sign.pixel_size = 0.0095
	sign.modulate = KIT.PAPER
	sign.outline_modulate = KIT.INK
	sign.position = Vector3(-9.9, 6.46, -13.10)
	add_child(sign)

	# Cheering ballpark crowd in the bleachers
	crowd(crowd_spots, Vector3(0, 1.0, 0), true)

	# Festive ballpark bunting draped along the Monster, brick concourse & dugouts
	var ball_bunt := [KIT.RUST, KIT.PAPER, KIT.TEAM[0], KIT.HONEY]
	KIT.bunting(self, Vector3(-16.5, 4.1, -11.9), Vector3(-1.5, 4.1, -11.9), ball_bunt, 0.65)
	KIT.bunting(self, Vector3(3.2, 3.85, -11.7), Vector3(15.2, 3.85, -11.7), ball_bunt, 0.65)
	KIT.bunting(self, Vector3(-15.2, 2.5, -6.2), Vector3(-15.2, 2.5, -0.5), [KIT.TEAM[0], KIT.PAPER], 0.40)
	KIT.bunting(self, Vector3(15.2, 2.5, -6.2), Vector3(15.2, 2.5, -0.5), [KIT.TEAM[1], KIT.PAPER], 0.40)

	# Authentic Greenville ballpark props along the outer concourse
	KIT.model(self, "props/food_truck_1.glb", Vector3(18.0, 0, -9.2), -0.35, 0.85)
	KIT.model(self, "props/market_tent_2.glb", Vector3(-18.0, 0, -9.2), 0.28, 0.88)

	# Lush Greenville tree skyline with gentle height rhythm so sunny blue sky peeks warmly above!
	for i in 15:
		var x := -33.0 + i * 4.7
		var z := -20.5 - float((i * 7) % 8)
		var h := 5.6 + float((i * 5) % 4) * 0.85
		if absf(x) < 3.5: h = 4.9
		KIT.tree(self, Vector3(x, 0, z), h, i, i % 5 == 0)
	for i in 4:
		KIT.tree(self, Vector3(-20.5 - float(i % 2) * 2.4, 0, -5.5 + i * 4.5), 5.6 + float(i % 3), i + 1, i % 4 == 0)
		KIT.tree(self, Vector3(20.5 + float(i % 2) * 2.4, 0, -5.5 + i * 4.5), 5.6 + float((i + 2) % 3), i + 3, i % 4 == 1)
	for i in 6:
		var bx := -12.0 + i * 4.8
		KIT.bush(self, Vector3(bx, 0, -10.9), 0.80, i)

func _build_machines():
	# Two vintage toy ballpark ball-pitching machines, one on each team's sideline
	_machine_nodes.clear()
	for team in 2:
		var sx := -1.0 if team == 0 else 1.0
		var tc: Color = KIT.TEAM[team]
		var root := Node3D.new()
		root.position = Vector3(sx * 4.5, 0.0, -HALF.y + 0.62)
		root.rotation.y = sx * 0.35
		add_child(root)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		# Tripod base
		_add_lump(st, KIT.pillar(0.42, 0.24, 0.36, 14), Transform3D(), Color("49525a"), Color("636f79"), 1.0)
		_add_lump(st, KIT.pillar(0.12, 0.82, 0.10, 12), Transform3D(Basis(), Vector3(0, 0.2, 0)), Color("49525a"), Color("6b7782"), 1.0)
		# Pitched barrel chute
		var chute_t := Transform3D(Basis(Vector3.RIGHT, 1.32), Vector3(0, 1.02, 0.1))
		_add_lump(st, KIT.pillar(0.28, 0.86, 0.32, 16), chute_t, tc.darkened(0.12), tc.lightened(0.15), 1.0)
		# Yellow nozzle collar
		_add_lump(st, KIT.pillar(0.34, 0.14, 0.34, 16), Transform3D(Basis(Vector3.RIGHT, 1.32), Vector3(0, 0.85, 0.86)), KIT.HONEY.darkened(0.08), KIT.GOLD, 1.0)
		# Top ball hopper with colorful foam balls peeking out
		_add_lump(st, KIT.pillar(0.24, 0.56, 0.44, 14), Transform3D(Basis(), Vector3(0, 1.18, -0.08)), KIT.OAT.darkened(0.06), KIT.PAPER, 1.0)
		for bp in [Vector3(-0.16, 1.72, -0.14), Vector3(0.16, 1.74, -0.12), Vector3(0.0, 1.78, 0.06)]:
			_add_lump(st, KIT.ball(0.19), Transform3D(Basis(), bp), tc.darkened(0.06), tc.lightened(0.22), 1.0)
		KIT.put(root, st.commit(), Vector3.ZERO, KIT.paint())
		_machine_nodes.append(root)

func _build_aim_fx():
	# Pooled MultiMesh for dotted throwing arcs (1 draw call for all human throwers)
	_arc_mm = MultiMesh.new()
	_arc_mm.transform_format = MultiMesh.TRANSFORM_3D
	_arc_mm.use_colors = true
	_arc_mm.mesh = KIT.ball(0.14)
	_arc_mm.instance_count = 12 * ARC_DOTS
	_arc_mm.visible_instance_count = 0
	var arc_mat := StandardMaterial3D.new()
	arc_mat.vertex_color_use_as_albedo = true
	arc_mat.vertex_color_is_srgb = true
	arc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var arc_inst := MultiMeshInstance3D.new()
	arc_inst.multimesh = _arc_mm
	arc_inst.material_override = arc_mat
	arc_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arc_inst.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	arc_inst.custom_aabb = AABB(Vector3(-30, -5, -20), Vector3(60, 25, 40))
	add_child(arc_inst)
	# Landing mark materials (pre-created in build())
	_mat_reticle = [
		KIT.mat(KIT.TEAM[0].lightened(0.22), 0.4, 0.75),
		KIT.mat(KIT.TEAM[1].lightened(0.18), 0.4, 0.75),
		KIT.mat(KIT.GOLD, 0.35, 1.0),
	]
	for s in seats:
		var r := KIT.put(self, KIT.ring(0.84, 0.11), Vector3(0, 0.09, 0), _mat_reticle[s.team])
		r.scale.y = 0.30
		r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var dot := KIT.put(r, KIT.pillar(0.24, 0.08, 0.24, 12), Vector3.ZERO, _mat_reticle[2])
		dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		r.visible = false
		_reticles[s.id] = r
		# Floating pulsing diamond pin right at the target height (clearly highlights aimed fort blocks!)
		var pin := KIT.put(self, KIT.box(Vector3(0.32, 0.32, 0.32), 0.05), Vector3.ZERO, _mat_reticle[2], Vector3(PI * 0.25, PI * 0.25, 0))
		pin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pin.visible = false
		_reticle_pins[s.id] = pin
	# Giant ball drop beacon ring on the middle line
	_mat_giant_ring = KIT.mat(KIT.HONEY, 0.4, 0.85)
	_giant_ring = KIT.put(self, KIT.ring(1.2, 0.10), Vector3(0, 0.06, 0), _mat_giant_ring)
	_giant_ring.scale.y = 0.28
	_giant_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_giant_ring.visible = false

func _build_forts():
	# 23-block toy castle per team: 2 outer pennant towers, recessed curtain walls,
	# 2 gatehouse piers flanking an open central arched gateway, arch lintel, keep & 5-pt Flag Block,
	# plus 2 low crenellated front bastions for rich 3D castle depth!
	blocks.clear()
	_flag_nodes.clear()
	var layout := [
		# [col, row, dx_inward, kind, worth]
		# Left Tower (col 0)
		[0, 0, 0.36, "wall", 1],
		[0, 1, 0.36, "wall", 1],
		[0, 2, 0.36, "wall", 1],
		[0, 3, 0.36, "tower", 1],
		# Left Curtain Wall (col 1)
		[1, 0, 0.0, "wall", 1],
		[1, 1, 0.0, "battlement", 1],
		# Left Gatehouse Pier (col 2)
		[2, 0, 0.20, "wall", 1],
		[2, 1, 0.20, "wall", 1],
		[2, 2, 0.20, "battlement", 1],
		# Central Open Gate (col 3 rows 0..1 empty!) -> Arch (row 2), Keep (row 3), Flag (row 4)
		[3, 2, 0.20, "arch", 1],
		[3, 3, 0.20, "wall", 1],
		[3, 4, 0.20, "flag", 5],
		# Right Gatehouse Pier (col 4)
		[4, 0, 0.20, "wall", 1],
		[4, 1, 0.20, "wall", 1],
		[4, 2, 0.20, "battlement", 1],
		# Right Curtain Wall (col 5)
		[5, 0, 0.0, "wall", 1],
		[5, 1, 0.0, "battlement", 1],
		# Right Tower (col 6)
		[6, 0, 0.36, "wall", 1],
		[6, 1, 0.36, "wall", 1],
		[6, 2, 0.36, "wall", 1],
		[6, 3, 0.36, "tower", 1],
		# Front Bastion Parapets (cols 7 & 8 in front of outer towers)
		[7, 0, 1.02, "battlement", 1],
		[8, 0, 1.02, "battlement", 1],
	]
	var bid := 0
	for team in 2:
		var sx := -1.0 if team == 0 else 1.0
		var tc: Color = KIT.TEAM[team]
		for spec in layout:
			var col: int = spec[0]
			var row: int = spec[1]
			var dx: float = spec[2]
			var kind: String = spec[3]
			var worth: int = spec[4]
			var z_col := -3.0 if col == 7 else (3.0 if col == 8 else float(col - 3))
			var pos := _grid_pos(team, col, row, dx)
			var root := Node3D.new()
			root.position = pos
			root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
			add_child(root)
			# Subtle playful foam tone variation brick-by-brick so every block reads individually
			var tone_shift := ((col * 3 + row * 5) % 3 - 1) * 0.07
			var tint := tc.lightened(maxf(0.0, tone_shift)).darkened(maxf(0.0, -tone_shift))
			if kind == "arch": tint = tc.lerp(KIT.OAT, 0.26)
			elif kind == "flag": tint = tc.lightened(0.12)
			# Use Astra's foam_block.glb if present + single batched castle trim mesh (saves ~40 draw calls!)
			if _own_block_mesh and kind != "arch":
				var mi := KIT.put(root, _own_block_mesh, Vector3.ZERO, KIT.paint(), Vector3(0, _own_block_rot, 0))
				mi.set_instance_shader_parameter("tint", tint)
				if _trim_meshes.has(kind):
					var tm := KIT.put(root, _trim_meshes[kind], Vector3.ZERO, KIT.paint())
					tm.set_instance_shader_parameter("tint", tint.lightened(0.08))
			else:
				var mi := KIT.put(root, _fallback_meshes[kind], Vector3.ZERO, KIT.paint())
				mi.set_instance_shader_parameter("tint", tint)
				if kind == "tower":
					KIT.put(root, KIT.pillar(0.032, 0.95, 0.025, 8), Vector3(0, 0.30, 0), KIT.PAPER)
				elif kind == "flag":
					KIT.put(root, KIT.pillar(0.045, 1.55, 0.035, 10), Vector3(0, 0.30, 0), KIT.GOLD)
					KIT.put(root, KIT.ball(0.10), Vector3(0, 1.88, 0), KIT.GOLD)
			# Animated fluttering pennants & grand castle flag
			if kind == "tower":
				var pen := KIT.put(root, _make_flag_cloth_mesh(0.62, 0.34, tc.lightened(0.18), KIT.PAPER), Vector3(0, 1.06, 0), KIT.paint())
				pen.rotation.y = 0.0 if team == 0 else PI
				pen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_flag_nodes.append([pen, float(bid) * 1.3, 0.0 if team == 0 else PI])
			if kind == "flag":
				var fl := KIT.put(root, _make_flag_cloth_mesh(1.18, 0.62, tc.lightened(0.12), KIT.GOLD), Vector3(0, 1.48, 0), KIT.paint())
				fl.rotation.y = 0.0 if team == 0 else PI
				fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				_flag_nodes.append([fl, float(bid) * 0.9, 0.0 if team == 0 else PI])
			blocks.append({
				"id": bid,
				"team": team,
				"col": col,
				"row": row,
				"dx": dx,
				"kind": kind,
				"worth": worth,
				"state": 0,           # 0=standing, 1=tumbling, 2=gone
				"pos": pos,
				"vel": Vector3.ZERO,
				"rot": Vector3.ZERO,
				"ang": Vector3.ZERO,
				"fade": 2.6,
				"wobble": 0.0,
				"node": root,
			})
			bid += 1

func _grid_pos(team: int, col: int, row: int, dx: float) -> Vector3:
	var sx := -1.0 if team == 0 else 1.0
	var z_idx := -3.0 if col == 7 else (3.0 if col == 8 else float(col - 3))
	return Vector3(sx * (FORT_X - dx), 0.04 + BLK_SZ.y * 0.5 + row * ROW_Y, z_idx * COL_Z)

func _build_spawn_spots():
	_spots = [
		Vector3(4.5, 0, -2.4),
		Vector3(4.5, 0, 2.4),
		Vector3(6.8, 0, 0.0),
		Vector3(6.6, 0, -4.4),
		Vector3(6.6, 0, 4.4),
		Vector3(2.8, 0, 0.0),
	]

func _line_up():
	var n := [0, 0]
	for s in seats:
		var p: Vector3 = _spots[n[s.team] % _spots.size()]
		var extra := Vector3(0.7, 0, 0.6) * float(n[s.team] / _spots.size())
		n[s.team] += 1
		var sx := -1.0 if s.team == 0 else 1.0
		var pos := Vector3(clampf((p.x + extra.x) * sx, -HALF.x + 1.0, HALF.x - 1.0), 0.02, clampf(p.z + extra.z, -HALF.y + 0.8, HALF.y - 0.8))
		if absf(pos.x) < CREEK + 0.8: pos.x = sx * (CREEK + 1.2)
		av[s.id].place(pos, -PI * 0.5 if s.team == 0 else PI * 0.5)
		_carry[s.id] = -1
		_aiming[s.id] = false
		_charge[s.id] = 0.0
		_aim_dir[s.id] = Vector3(1.0 if s.team == 0 else -1.0, 0, 0)
		_dodge[s.id] = [0.0, Vector3.ZERO, 0.0]
		_catch_win[s.id] = 0.0
		_throw_t[s.id] = 0.0

func _spawn_initial_balls():
	# 2 foam balls waiting on each team's half right at Go!
	for team in 2:
		var sx := -1.0 if team == 0 else 1.0
		for bp in [Vector3(sx * 3.0, R_BALL + 0.02, -2.4), Vector3(sx * 3.4, R_BALL + 0.02, 2.5)]:
			_make_ball(bp, Vector3.ZERO, team, false)

func _make_ball(pos: Vector3, vel: Vector3, team: int, giant: bool) -> Dictionary:
	var id := _next_ball_id
	_next_ball_id += 1
	var r := R_GIANT if giant else R_BALL
	var root := Node3D.new()
	root.position = pos
	root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	add_child(root)
	var tc: Color = KIT.HONEY if giant else KIT.TEAM[team]
	if _own_ball_mesh and not giant:
		var mi := KIT.put(root, _own_ball_mesh, Vector3.ZERO, KIT.paint())
		mi.scale = Vector3.ONE * _own_ball_scale
		mi.set_instance_shader_parameter("tint", tc)
	else:
		var mi := KIT.put(root, _giant_mesh if giant else _ball_mesh, Vector3.ZERO, KIT.paint())
		mi.set_instance_shader_parameter("tint", tc)
	var b := {
		"id": id,
		"pos": pos,
		"vel": vel,
		"r": r,
		"giant": giant,
		"team": team,
		"carrier": -1,
		"thrower": -1,
		"hot": 0.0,
		"age": 0.0,
		"node": root,
		"dead": false,
	}
	balls.append(b)
	return b

func _ball_by_id(id: int):
	for b in balls:
		if b.id == id and not b.dead: return b
	return null

func _set_ball_tint(b: Dictionary, team: int):
	b.team = team
	if b.giant: return
	var tc: Color = KIT.TEAM[team]
	for m: MeshInstance3D in b.node.find_children("*", "MeshInstance3D", true, false):
		m.set_instance_shader_parameter("tint", tc)

# ---- player controls
func steer(s, a, dt: float):
	var dir := world_dir(s.move)
	var dj: Array = _dodge[s.id]
	dj[2] = maxf(0.0, dj[2] - dt)
	_catch_win[s.id] = maxf(0.0, _catch_win[s.id] - dt)
	if _throw_t[s.id] > 0.0:
		_throw_t[s.id] -= dt
		if _throw_t[s.id] <= 0.0 and _carry[s.id] == -1:
			a.reach("hand_r")
	# Dodge roll active
	if dj[0] > 0.0:
		dj[0] -= dt
		a.clip = "motion/slide"
		a.look_at_dir = Vector3.ZERO
		a.push(dj[1] * 11.2 * clampf(dj[0] / 0.22, 0.35, 1.0))
		a.walk(Vector3.ZERO, dt)
		if dj[0] <= 0.0: a.clip = ""
		_enforce_bounds_and_fort(s, a)
		return
	if not a.able():
		if _carry[s.id] != -1: _drop_carried(s, a)
		_aiming[s.id] = false
		_charge[s.id] = 0.0
		a.look_at_dir = Vector3.ZERO
		a.walk(Vector3.ZERO, dt)
		_enforce_bounds_and_fort(s, a)
		return
	# X = dodge roll with a moment of safety
	if s.hit("x") and dj[2] <= 0.0 and a.grounded():
		var roll_dir: Vector3 = (dir if dir.length() > 0.25 else a.forward()).normalized()
		# Never dodge-launch straight into the creek wall if pressing towards it right at the edge
		var b_carried = _ball_by_id(_carry[s.id])
		if b_carried and b_carried.giant:
			_drop_carried(s, a)
		_aiming[s.id] = false
		_charge[s.id] = 0.0
		dj[0] = 0.34
		dj[1] = roll_dir
		dj[2] = 0.85
		a.safe = maxf(a.safe, 0.38)
		sound("whoosh", a.global_position, -6)
		puff(a.global_position, 6)
		s.rumble(0.15, 0.25, 0.08)
		return
	var carried = _ball_by_id(_carry[s.id])
	if carried == null:
		_carry[s.id] = -1
		_aiming[s.id] = false
		_charge[s.id] = 0.0
		a.look_at_dir = Vector3.ZERO
		if s.hit("a"):
			if not _try_catch(s, a):
				_catch_win[s.id] = 0.22
				_try_pickup(s, a)
		a.pace = 7.0
		a.walk(dir, dt)
	else:
		# Update aim direction smoothly toward rival half
		var atk := 1.0 if s.team == 0 else -1.0
		if dir.length() > 0.14:
			var ax := atk * (maxf(0.50, absf(dir.x)) if dir.x * atk > -0.1 else 0.72)
			var az := clampf(dir.z * 1.15, -0.88, 0.88)
			_aim_dir[s.id] = _aim_dir[s.id].lerp(Vector3(ax, 0, az).normalized(), 1.0 - exp(-14.0 * dt)).normalized()
		if s.hit("a"):
			_aiming[s.id] = true
			_charge[s.id] = 0.0
		if _aiming[s.id]:
			if s.held("a"):
				_charge[s.id] = minf(1.0, _charge[s.id] + dt / 0.65)
			else:
				_launch_ball(s, a, carried)
				_aiming[s.id] = false
				_charge[s.id] = 0.0
		a.look_at_dir = _aim_dir[s.id] if _aiming[s.id] else Vector3.ZERO
		var base_pace := 4.1 if carried.giant else 6.4
		a.pace = base_pace * (0.28 if _aiming[s.id] else 1.0)
		a.walk(dir, dt)
	_enforce_bounds_and_fort(s, a)

func _enforce_bounds_and_fort(s, a):
	var p: Vector3 = a.position
	var sx := -1.0 if s.team == 0 else 1.0
	# Keep strictly on own side of the chalk creek
	if s.team == 0: p.x = clampf(p.x, -HALF.x + 0.5, -CREEK - 0.44)
	else: p.x = clampf(p.x, CREEK + 0.44, HALF.x - 0.5)
	p.z = clampf(p.z, -HALF.y + 0.5, HALF.y - 0.5)
	# Push cleanly out of standing fort blocks on ground/waist height so guests don't clip through walls
	for blk in blocks:
		if blk.state != 0 or blk.team != s.team: continue
		if blk.pos.y > 1.35: continue
		var hx := BLK_SZ.x * 0.5 + 0.44
		var hz := BLK_SZ.z * 0.5 + 0.44
		var dx: float = p.x - blk.pos.x
		var dz: float = p.z - blk.pos.z
		if absf(dx) < hx and absf(dz) < hz:
			if hx - absf(dx) < hz - absf(dz):
				p.x = blk.pos.x + (hx if dx >= 0.0 else -hx)
			else:
				p.z = blk.pos.z + (hz if dz >= 0.0 else -hz)
	a.position = p

func _try_catch(s, a) -> bool:
	var best = null
	var best_d := 2.45
	var center: Vector3 = a.global_position + Vector3.UP * 1.0
	for b in balls:
		if b.dead or b.carrier != -1 or b.hot <= 0.0 or b.team == s.team: continue
		var d: float = b.pos.distance_to(center)
		if d < best_d:
			best_d = d
			best = b
	if best == null: return false
	_do_catch(s, a, best)
	return true

func _do_catch(s, a, b: Dictionary):
	b.carrier = s.id
	b.hot = 0.0
	b.vel = Vector3.ZERO
	_set_ball_tint(b, s.team)
	_carry[s.id] = b.id
	_aiming[s.id] = false
	_charge[s.id] = 0.0
	_catch_win[s.id] = 0.0
	var to_fort := Vector3((FORT_X if s.team == 0 else -FORT_X) - a.global_position.x, 0, -a.global_position.z * 0.7)
	_aim_dir[s.id] = to_fort.normalized()
	a.safe = maxf(a.safe, 0.45)
	a.carry(true, 1.48 if b.giant else 1.12)
	sound("pick", a.global_position, 2.0, 1.25)
	burst(a.global_position + Vector3.UP * 1.2, KIT.GOLD, 12, 5.0)
	pop("CATCH!", a.global_position + Vector3.UP * 2.4, KIT.TEAL.lightened(0.35), 72)
	s.rumble(0.25, 0.55, 0.14)

func _try_pickup(s, a) -> bool:
	var best = null
	var best_score := 99.0
	var p: Vector3 = a.global_position
	for b in balls:
		if b.dead or b.carrier != -1 or b.hot > 0.0: continue
		var reach := 2.35 if b.giant else 1.85
		var flat := Vector2(b.pos.x - p.x, b.pos.z - p.z).length()
		if flat > reach or b.pos.y > 2.0: continue
		# Prefer giant ball if in reach
		var sc := flat - (0.75 if b.giant else 0.0)
		if sc < best_score:
			best_score = sc
			best = b
	if best == null: return false
	best.carrier = s.id
	best.vel = Vector3.ZERO
	best.hot = 0.0
	_set_ball_tint(best, s.team)
	_carry[s.id] = best.id
	_aiming[s.id] = false
	_charge[s.id] = 0.0
	_catch_win[s.id] = 0.0
	var to_fort := Vector3((FORT_X if s.team == 0 else -FORT_X) - p.x, 0, -p.z * 0.7)
	_aim_dir[s.id] = to_fort.normalized()
	a.carry(true, 1.48 if best.giant else 1.12)
	sound("pick", p, -2.0, 0.85 if best.giant else 1.05)
	s.rumble(0.15, 0.25, 0.07)
	return true

func _drop_carried(s, a):
	var b = _ball_by_id(_carry[s.id])
	_carry[s.id] = -1
	a.carry(false)
	if b:
		b.carrier = -1
		b.hot = 0.0
		b.vel = Vector3(rng.randf_range(-2.2, 2.2), 3.4, rng.randf_range(-2.2, 2.2))

func _solve_aim(s, a, b: Dictionary) -> Dictionary:
	var atk := 1.0 if s.team == 0 else -1.0
	var aim: Vector3 = _aim_dir.get(s.id, Vector3(atk, 0, 0))
	var charge: float = _charge.get(s.id, 0.0)
	var start: Vector3 = a.global_position + Vector3.UP * (1.65 if b.giant else 1.28) + aim * 0.42
	var dist := lerpf(11.5, 22.0, charge) if b.giant else lerpf(11.0, 23.5, charge)
	var target := Vector3(start.x, 0.35, start.z) + aim * dist
	# Keep landing inside the opposing half
	var min_x := 1.2 if atk > 0 else -HALF.x + 0.5
	var max_x := HALF.x - 0.5 if atk > 0 else -1.2
	target.x = clampf(target.x, min_x, max_x)
	target.z = clampf(target.z, -HALF.y + 0.5, HALF.y - 0.5)
	# Gentle aim help toward rival blocks and rival guests (full for humans & giant ball, light for CPUs so they miss naturally!)
	var assist_r := 6.5 if b.giant else (2.7 if s.human() else 1.15)
	var best_pt := target
	var best_d := assist_r
	var locked := false
	for blk in blocks:
		if blk.state != 0 or blk.team == s.team: continue
		var d := Vector2(blk.pos.x - target.x, blk.pos.z - target.z).length()
		var eff := d - (0.35 if blk.kind == "flag" else 0.0)
		if eff < best_d:
			best_d = eff
			best_pt = blk.pos
			locked = true
	if not b.giant:
		for q in rivals(s):
			var qp: Vector3 = av[q.id].global_position + Vector3.UP * 0.95
			var d := Vector2(qp.x - target.x, qp.z - target.z).length()
			if d < best_d:
				best_d = d
				best_pt = qp
				locked = true
	if locked:
		var w := 0.92 if b.giant else (clampf(1.0 - best_d / assist_r, 0.35, 0.85) if s.human() else 0.20)
		target = target.lerp(best_pt, w)
	var apex := maxf(start.y, target.y) + (1.45 if b.giant else 0.95) + start.distance_to(target) * 0.10
	var vy := sqrt(2.0 * BALL_GRAV * maxf(0.25, apex - start.y))
	var t_up := vy / BALL_GRAV
	var t_dn := sqrt(2.0 * maxf(0.05, apex - target.y) / BALL_GRAV)
	var flight := t_up + t_dn
	var vel := Vector3((target.x - start.x) / flight, vy, (target.z - start.z) / flight)
	return {"start": start, "target": target, "vel": vel, "flight": flight, "locked": locked}

func _launch_ball(s, a, b: Dictionary):
	var sol := _solve_aim(s, a, b)
	b.carrier = -1
	b.thrower = s.id
	b.team = s.team
	b.hot = 4.0
	b.pos = sol.start
	b.vel = sol.vel
	b.node.position = b.pos
	if b.node.is_inside_tree(): b.node.reset_physics_interpolation()
	_carry[s.id] = -1
	a.carry(false)
	a.reach("hand_r", Vector3(-0.18, 1.48, -0.78))
	_throw_t[s.id] = 0.20
	var c: float = _charge.get(s.id, 0.0)
	sound("throw", sol.start, 0.0 if b.giant else -3.0, 0.72 if b.giant else (0.95 + c * 0.2))
	puff(sol.start, 4)
	s.rumble(0.2, 0.3 + 0.45 * c, 0.11)

# ---- game rules tick (60 Hz)
func tick(dt: float):
	# Last 30 seconds: two balls per machine at once!
	if not _double_mode and clock <= 30.0:
		_double_mode = true
		banner("Double balls!", KIT.HONEY, 1.4)
		sound("power")
		cheer_crowd(2.2)
	# Every 25 s: drop a Giant Ball on the middle line!
	if time >= _next_giant:
		_next_giant += 25.0
		if not _has_giant_ball():
			var gz := rng.randf_range(-2.3, 2.3)
			_make_ball(Vector3(0.0, 8.0, gz), Vector3(0.0, -1.0, 0.0), 0, true)
			sound("power", Vector3(0, 2, gz), 2.0, 0.85)
			if not _giant_shown:
				_giant_shown = true
				banner("Giant Ball!", KIT.HONEY, 1.3)
			else:
				pop("GIANT BALL!", Vector3(0, 3.0, gz), KIT.HONEY, 84)
			cheer_crowd(1.8)
	# Ball machines fire foam balls onto each team's half
	for team in 2:
		_machine_recoil[team] = maxf(0.0, _machine_recoil[team] - dt * 4.5)
		_machine_t[team] -= dt
		if _machine_t[team] <= 0.0:
			_machine_t[team] = 3.2 if _double_mode else 4.9
			_fire_machine(team)
	_tick_balls(dt)
	_tick_blocks(dt)

func _has_giant_ball() -> bool:
	for b in balls:
		if not b.dead and b.giant: return true
	return false

func _count_team_balls(team: int) -> int:
	var n := 0
	for b in balls:
		if b.dead or b.giant: continue
		if b.carrier >= 0:
			if av.has(b.carrier) and av[b.carrier].seat.team == team: n += 1
		elif (b.pos.x < 0.0) == (team == 0):
			n += 1
	return n

func _fire_machine(team: int):
	var cap := 7 if _double_mode else (4 if seats.size() <= 6 else 5)
	if _count_team_balls(team) >= cap or balls.size() >= MAX_BALLS: return
	var sx := -1.0 if team == 0 else 1.0
	var shots := 2 if _double_mode else 1
	var origin := Vector3(sx * 4.5, 0.95, -HALF.y + 1.35)
	for i in shots:
		if balls.size() >= MAX_BALLS: break
		var spread := (float(i) - 0.5) * 2.4 if shots == 2 else rng.randf_range(-1.4, 1.4)
		var vel := Vector3(sx * rng.randf_range(-1.8, 2.2) + spread, rng.randf_range(3.6, 4.8), rng.randf_range(5.2, 7.6))
		_make_ball(origin + Vector3(spread * 0.15, 0, 0), vel, team, false)
	_machine_recoil[team] = 1.0
	sound("pop", origin, -5.0, 1.05)
	puff(origin, 5)

func _tick_balls(dt: float):
	for b in balls:
		if b.dead: continue
		b.age += dt
		if b.carrier >= 0:
			if not av.has(b.carrier) or av[b.carrier].out:
				b.carrier = -1
				continue
			var a = av[b.carrier]
			var h := 1.85 if b.giant else 1.18
			var fwd := 0.22 if b.giant else 0.48
			b.pos = a.global_position + Vector3.UP * h + a.forward() * fwd
			b.vel = Vector3.ZERO
			b.node.position = b.pos
			continue
		var p: Vector3 = b.pos
		var v: Vector3 = b.vel
		var r: float = b.r
		v.y -= BALL_GRAV * dt
		var on_ground := p.y <= r + 0.03
		var drag := (1.55 if on_ground else 0.06) * dt
		v.x *= maxf(0.0, 1.0 - drag)
		v.z *= maxf(0.0, 1.0 - drag)
		p += v * dt
		# Floor bounce
		if p.y < r:
			p.y = r
			if v.y < -2.0:
				sound("thud", p, clampf(-15.0 - v.y * 0.7, -15.0, -3.0), 0.75 if b.giant else 1.1)
				if b.giant and v.y < -5.0:
					shake(0.16)
					puff(Vector3(p.x, 0.05, p.z), 8)
				v.y *= -0.52
			else:
				v.y = 0.0
			if b.hot > 0.0:
				b.hot = 0.0
		# Arena walls
		if absf(p.x) > HALF.x - r:
			p.x = signf(p.x) * (HALF.x - r)
			v.x *= -0.62
			b.hot = 0.0
		if absf(p.z) > HALF.y - r:
			p.z = signf(p.z) * (HALF.y - r)
			v.z *= -0.62
			b.hot = 0.0
		# Nudge normal loose balls off the exact chalk creek strip so they're always reachable;
		# keep an untouched Giant Ball centered on the chalk creek line until grabbed!
		if not b.giant and b.hot <= 0.0 and on_ground and absf(p.x) < CREEK + 0.35:
			var push_dir := -1.0 if p.x < 0.0 else (1.0 if p.x > 0.0 else (-1.0 if b.team == 0 else 1.0))
			v.x += push_dir * 7.5 * dt
		elif b.giant and b.thrower == -1 and absf(p.x) < 1.2:
			v.x *= maxf(0.0, 1.0 - 4.0 * dt)
		if b.hot > 0.0:
			b.hot = maxf(0.0, b.hot - dt)
			# 1. Check rival fort blocks
			if _check_ball_blocks(b, p, v):
				continue
			# 2. Check rival guests (catch window or bonk!)
			b.vel = v
			_check_ball_guests(b, p, v)
			if b.carrier >= 0 or b.dead:
				continue
			v = b.vel # a regular ball rebounds off the player it hit
		# Visual rolling rotation
		var horiz := Vector3(v.x, 0, v.z)
		if horiz.length() > 0.15:
			b.node.basis = (Basis(Vector3.UP.cross(horiz).normalized(), horiz.length() * dt / r) * b.node.basis).orthonormalized()
		b.pos = p
		b.vel = v.limit_length(34.0)
		b.node.position = p
	# Clean up dead balls (and cull very old excess loose balls)
	var alive := []
	for b in balls:
		if b.dead:
			if is_instance_valid(b.node): b.node.queue_free()
		else:
			alive.append(b)
	balls = alive

func _check_ball_blocks(b: Dictionary, p: Vector3, v: Vector3) -> bool:
	var hit_blk = null
	var best_d := 99.0
	var pad: float = b.r * (1.05 if b.giant else 0.85)
	for blk in blocks:
		if blk.state != 0 or blk.team == b.team: continue
		var d: Vector3 = (p - blk.pos).abs()
		if d.x < BLK_SZ.x * 0.5 + pad and d.y < BLK_SZ.y * 0.5 + pad and d.z < BLK_SZ.z * 0.5 + pad:
			var dist := p.distance_to(blk.pos)
			if dist < best_d:
				best_d = dist
				hit_blk = blk
	if hit_blk == null: return false
	var defender: int = hit_blk.team
	var attacker: int = b.team
	if b.giant:
		# Giant ball smashes 3 to 4 blocks at once!
		var victims := [hit_blk]
		var others_blk := []
		for blk in blocks:
			if blk.state == 0 and blk.team == defender and blk != hit_blk:
				var d: float = blk.pos.distance_to(hit_blk.pos)
				if d < 2.25: others_blk.append([d, blk])
		others_blk.sort_custom(func(x, y): return x[0] < y[0])
		var extra := mini(others_blk.size(), 3)
		for i in extra: victims.append(others_blk[i][1])
		for vb in victims:
			_knock_block(vb, attacker, v * 1.15, true)
		sound("pow", hit_blk.pos, 2.0)
		sound("crumble", hit_blk.pos, 1.0)
		burst(hit_blk.pos, KIT.HONEY, 24, 9.0)
		confetti(hit_blk.pos + Vector3.UP, 28, 3.0)
		shake(0.38)
		cheer_crowd(2.2)
		b.dead = true
	else:
		_knock_block(hit_blk, attacker, v, false)
		b.hot = 0.0
		b.pos = p
		b.vel = Vector3(-v.x * 0.32, maxf(3.2, absf(v.y) * 0.4), v.z * 0.35 + rng.randf_range(-2.2, 2.2))
		b.node.position = b.pos
		sound("crumble" if hit_blk.kind == "flag" else "bop", hit_blk.pos, 0.0, 0.9 if hit_blk.kind == "flag" else 1.05)
		shake(0.12 if hit_blk.kind != "flag" else 0.32)
	if b.thrower >= 0:
		for s in seats:
			if s.id == b.thrower:
				s.rumble(0.3, 0.75 if b.giant else 0.45, 0.16)
				break
	_settle_fort(defender)
	_check_fort_gone(defender, attacker)
	return true

func _knock_block(blk: Dictionary, attacker: int, impact_v: Vector3, giant: bool):
	if blk.state != 0: return
	blk.state = 1
	var away := -1.0 if blk.team == 0 else 1.0
	blk.vel = Vector3(
		impact_v.x * 0.45 + away * (5.5 if giant else 3.8),
		maxf(4.2, absf(impact_v.y) * 0.35 + (6.0 if giant else 4.6)),
		impact_v.z * 0.4 + rng.randf_range(-3.0, 3.0)
	)
	blk.ang = Vector3(rng.randf_range(-10.0, 10.0), rng.randf_range(-8.0, 8.0), rng.randf_range(-10.0, 10.0))
	blk.fade = 2.6
	team_point(attacker, blk.worth)
	var tc: Color = KIT.TEAM[blk.team]
	burst(blk.pos, tc.lightened(0.18), 14 if blk.kind == "flag" else 9, 6.5 if giant else 5.0)
	if blk.kind == "flag":
		pop("+5 FLAG!", blk.pos + Vector3.UP * 1.4, KIT.GOLD, 92)
		sound("goal", blk.pos, -2.0)
		confetti(blk.pos + Vector3.UP, 45, 3.5)
		cheer_crowd(2.5)
	else:
		pop("+1", blk.pos + Vector3.UP * 0.9, KIT.TEAM[attacker].lightened(0.3), 58)

func _settle_fort(team: int):
	# Grid support rule: settle all regular/pier columns FIRST, then check whether a gate pier
	# still reaches row >= 1 to support the central gate arch at row 2! Zero floating arches ever.
	for col in [0, 1, 2, 4, 5, 6, 7, 8]:
		var stack := []
		for blk in blocks:
			if blk.state == 0 and blk.team == team and blk.col == col:
				stack.append(blk)
		stack.sort_custom(func(a, b): return a.row < b.row)
		var next_r := 0
		for blk in stack:
			if blk.row > next_r:
				blk.row = next_r
			next_r = blk.row + 1
	var pier_ok := false
	for blk in blocks:
		if blk.state == 0 and blk.team == team and blk.col in [2, 4] and blk.row >= 1:
			pier_ok = true
			break
	var mid_stack := []
	for blk in blocks:
		if blk.state == 0 and blk.team == team and blk.col == 3:
			mid_stack.append(blk)
	mid_stack.sort_custom(func(a, b): return a.row < b.row)
	var mid_r := 0
	for blk in mid_stack:
		if blk.kind == "arch" and mid_r < 2 and pier_ok:
			mid_r = 2
		if blk.row > mid_r:
			blk.row = mid_r
		mid_r = blk.row + 1

func _check_fort_gone(defender: int, attacker: int):
	if _fort_done: return
	for blk in blocks:
		if blk.team == defender and blk.state == 0:
			return
	_fort_done = true
	banner("%s fort down!" % KIT.TEAM_NAME[defender], KIT.TEAM[attacker].lightened(0.25), 1.8)
	sound("goal")
	var fx_at := Vector3((-FORT_X if defender == 0 else FORT_X), 1.5, 0.0)
	confetti(fx_at, 90, 5.5)
	cheer_crowd(3.0)
	shake(0.45)
	for s in seats:
		if s.team == attacker: av[s.id].cheer(true)
	finish()

func _check_ball_guests(b: Dictionary, p: Vector3, v: Vector3):
	for s in seats:
		if s.team == b.team: continue
		var a = av[s.id]
		if a.out: continue
		var flat := Vector2(p.x - a.global_position.x, p.z - a.global_position.z).length()
		if flat > b.r + 0.56 or p.y < a.global_position.y - 0.1 or p.y > a.global_position.y + 2.1:
			continue
		# Catch window check!
		if _catch_win.get(s.id, 0.0) > 0.0 and _carry.get(s.id, -1) == -1 and a.able():
			_do_catch(s, a, b)
			return
		if a.safe > 0.0 or a.floored > 0.0:
			continue
		var push_v := Vector3(v.x, 0, v.z)
		push_v = push_v.normalized() * (8.5 if b.giant else 5.8) if push_v.length() > 0.1 else Vector3(1.0 if b.team == 0 else -1.0, 0, 0) * 5.8
		if a.bonk(push_v, 4.6 if b.giant else 3.5, 1.15 if b.giant else 0.9):
			if _carry.get(s.id, -1) != -1:
				_drop_carried(s, a)
			_aiming[s.id] = false
			_charge[s.id] = 0.0
			sound("bonk", a.global_position)
			burst(a.global_position + Vector3.UP * 1.1, KIT.PAPER, 10, 5.0)
			pop("BONK!", a.global_position + Vector3.UP * 2.3, KIT.RUST, 64)
			if not b.giant:
				b.hot = 0.0
				b.vel = Vector3(-v.x * 0.35, 3.6, v.z * 0.4 + rng.randf_range(-2.0, 2.0))
			return

func _tick_blocks(dt: float):
	for blk in blocks:
		if blk.state == 0:
			var tgt := _grid_pos(blk.team, blk.col, blk.row, blk.dx)
			if blk.pos.y > tgt.y + 0.005:
				blk.vel.y -= 24.0 * dt
				blk.pos.y += blk.vel.y * dt
				if blk.pos.y <= tgt.y:
					blk.pos.y = tgt.y
					if blk.vel.y < -1.8:
						sound("thud", blk.pos, -10.0, 0.95)
						puff(blk.pos - Vector3.UP * 0.25, 3)
						blk.wobble = 0.22
					blk.vel.y = 0.0
			blk.wobble = maxf(0.0, blk.wobble - dt * 1.6)
			blk.node.position = blk.pos
			blk.node.rotation = Vector3.ZERO
			var sq: float = sin(blk.wobble * PI * 4.0) * blk.wobble * 0.55
			blk.node.scale = Vector3(1.0 + sq * 0.5, 1.0 - sq, 1.0 + sq * 0.5)
		elif blk.state == 1:
			blk.vel.y -= 22.0 * dt
			blk.pos += blk.vel * dt
			blk.rot += blk.ang * dt
			if blk.pos.y < 0.30:
				blk.pos.y = 0.30
				if blk.vel.y < -1.8:
					blk.vel.y *= -0.42
					blk.vel.x *= 0.68
					blk.vel.z *= 0.68
					blk.ang *= 0.62
					sound("thud", blk.pos, -12.0, 1.15)
				else:
					blk.vel.y = 0.0
					blk.vel.x *= maxf(0.0, 1.0 - 5.5 * dt)
					blk.vel.z *= maxf(0.0, 1.0 - 5.5 * dt)
					blk.ang *= maxf(0.0, 1.0 - 6.0 * dt)
			blk.fade -= dt
			if blk.fade <= 0.0:
				blk.state = 2
				blk.node.visible = false
			else:
				blk.node.position = blk.pos
				blk.node.rotation = blk.rot
				blk.node.scale = Vector3.ONE * clampf(blk.fade / 0.65, 0.02, 1.0)

# ---- visuals every frame
func frame(dt: float):
	# Flutter castle flags & tower pennants in the sunny afternoon breeze
	var t_now := Time.get_ticks_msec() * 0.001
	for f in _flag_nodes:
		var n: Node3D = f[0]
		if is_instance_valid(n):
			n.rotation.y = f[2] + sin(t_now * 4.8 + f[1]) * 0.22
			n.rotation.z = sin(t_now * 3.1 + f[1] * 1.4) * 0.06
	# Ball machine launch recoil
	for team in 2:
		if team < _machine_nodes.size():
			var r: float = _machine_recoil[team]
			_machine_nodes[team].scale = Vector3(1.0 + r * 0.14, 1.0 - r * 0.16, 1.0 + r * 0.14)
	# Keep tumbling blocks coasting smoothly during the brief "Finish!" curtain moment
	if ended:
		_tick_blocks(dt)
	# Dotted aim arcs & landing marks for human players carrying a ball
	var dot_i := 0
	for s in seats:
		var ret: MeshInstance3D = _reticles.get(s.id)
		var pin: MeshInstance3D = _reticle_pins.get(s.id)
		var a = av.get(s.id)
		if ret == null or a == null: continue
		var b = _ball_by_id(_carry.get(s.id, -1))
		if b != null and s.human() and playing and not ended and a.able():
			var sol := _solve_aim(s, a, b)
			var col: Color = KIT.HONEY if (b.giant or sol.locked) else KIT.TEAM[s.team].lightened(0.22)
			ret.visible = true
			ret.position = Vector3(sol.target.x, 0.09, sol.target.z)
			ret.material_override = _mat_reticle[2 if (b.giant or sol.locked) else s.team]
			var pulse := 1.0 + sin(t_now * 9.0) * (0.14 if sol.locked else 0.06)
			var rs := (1.55 if b.giant else 1.0) * pulse
			ret.scale = Vector3(rs, 0.30, rs)
			if pin:
				pin.visible = sol.locked or b.giant
				pin.position = sol.target + Vector3.UP * (0.45 + sin(t_now * 8.0) * 0.14)
				pin.rotation.y = t_now * 3.5
			for i in ARC_DOTS:
				if dot_i >= _arc_mm.instance_count: break
				var k := fmod((float(i) + 0.5) / float(ARC_DOTS) + t_now * 0.55, 1.0)
				k = clampf(k, 0.05, 0.98)
				var tt: float = sol.flight * k
				var pt: Vector3 = sol.start + sol.vel * tt - Vector3.UP * (0.5 * BALL_GRAV * tt * tt)
				var sc := (1.45 if b.giant else 1.05) * (0.65 + 0.55 * sin(k * PI))
				_arc_mm.set_instance_transform(dot_i, Transform3D(Basis().scaled(Vector3.ONE * sc), pt))
				_arc_mm.set_instance_color(dot_i, col)
				dot_i += 1
		else:
			ret.visible = false
			if pin: pin.visible = false
		# Subtle charge pulse on player's ground ring
		var c: float = _charge.get(s.id, 0.0)
		a.ring.scale = Vector3(1.0 + c * 0.42, 0.3 + c * 0.5, 1.0 + c * 0.42)
	_arc_mm.visible_instance_count = dot_i
	# Giant ball drop beacon on the center line while falling
	var giant_falling = null
	for b in balls:
		if not b.dead and b.giant and b.carrier == -1 and b.pos.y > R_GIANT + 0.4:
			giant_falling = b
			break
	if giant_falling != null:
		_giant_ring.visible = true
		_giant_ring.position = Vector3(giant_falling.pos.x, 0.06, giant_falling.pos.z)
		var g_pulse := 1.0 + sin(t_now * 12.0) * 0.18
		_giant_ring.scale = Vector3(g_pulse, 0.28, g_pulse)
	else:
		_giant_ring.visible = false

func focus() -> Array:
	var out := super()
	# Anchor both castles cleanly inside the 1280x800 frame (including outer towers)
	for sx: float in [-1.0, 1.0]:
		out.append(Vector3(sx * (FORT_X + 0.5), 1.4, -3.2))
		out.append(Vector3(sx * (FORT_X + 0.5), 1.4, 3.2))
	return out

# ---- computer players (three levels: 0 easy, 1 fair, 2 sharp)
func think(s, a, dt: float):
	var m: Dictionary = _mind.get_or_add(s.id, {"t": 0.0, "to": a.global_position, "hold": 0.0, "want_charge": 0.35, "tgt": Vector3.ZERO})
	m.t -= dt
	var here: Vector3 = a.global_position
	var sx := -1.0 if s.team == 0 else 1.0
	var btn := []
	var go := Vector3.ZERO

	# 1. Defensive reaction to incoming enemy flying balls
	for b in balls:
		if b.dead or b.carrier != -1 or b.hot <= 0.0 or b.team == s.team: continue
		var rel: Vector3 = here - b.pos
		rel.y = 0
		var vflat := Vector3(b.vel.x, 0, b.vel.z)
		if rel.length() < 4.5 and vflat.length() > 3.0 and rel.normalized().dot(vflat.normalized()) > 0.75:
			var tta := rel.length() / vflat.length()
			if tta < 0.28 and _carry.get(s.id, -1) == -1 and rng.randf() < [0.18, 0.45, 0.72][s.level]:
				btn.append("a")
				s.put(stick_to(Vector3.ZERO, -vflat.normalized()), btn)
				return
			elif tta < 0.38 and _dodge[s.id][2] <= 0.0 and rng.randf() < [0.22, 0.55, 0.82][s.level]:
				var side := Vector3(0, 0, 1.0 if here.z < 0.0 else -1.0)
				btn.append("x")
				s.put(stick_to(Vector3.ZERO, side), btn)
				return

	var carried = _ball_by_id(_carry.get(s.id, -1))
	if carried == null:
		m.hold = 0.0
		# Find best loose ball (Giant Ball on center line is top priority!)
		var pick = null
		var best_sc := 999.0
		for b in balls:
			if b.dead or b.carrier != -1 or b.hot > 0.0: continue
			var on_my_side: bool = (b.pos.x < 0.0) == (s.team == 0)
			if b.giant:
				if not on_my_side and absf(b.pos.x) > CREEK + 1.6: continue
			elif not on_my_side:
				continue
			var d := here.distance_to(b.pos)
			# Small deterministic per-seat jitter so teammates spread across different balls
			var sc := d - (5.5 if b.giant else 0.0) + float((b.id * 7 + s.id * 13) % 5) * 0.4
			if sc < best_sc:
				best_sc = sc
				pick = b
		if pick != null:
			var dest := Vector3(pick.pos.x, 0, pick.pos.z)
			if pick.giant: dest.x = sx * (CREEK + 0.55)
			go = dest - here
			go.y = 0
			var flat := Vector2(pick.pos.x - here.x, pick.pos.z - here.z).length()
			if flat < (2.15 if pick.giant else 1.65) and pick.pos.y < 1.9:
				btn.append("a")
		else:
			if m.t <= 0.0:
				m.t = [0.6, 0.45, 0.35][s.level]
				m.to = Vector3(sx * rng.randf_range(2.6, 6.2), 0, rng.randf_range(-4.5, 4.5))
			go = m.to - here
			go.y = 0
	else:
		# Carrying a ball: pick a rival block or rival player, move into a nice lane, charge & throw!
		if m.t <= 0.0:
			m.t = [0.75, 0.50, 0.32][s.level] * rng.randf_range(0.85, 1.35)
			var tgt_pos := _cpu_pick_target(s)
			var err: float = [2.6, 1.45, 0.70][s.level]
			m.tgt = tgt_pos + Vector3(rng.randf_range(-err, err), 0, rng.randf_range(-err, err))
			var stand_x := sx * clampf(rng.randf_range(2.4, 7.2), 2.0, 7.5)
			var stand_z := clampf(m.tgt.z + rng.randf_range(-2.2, 2.2), -HALF.y + 1.0, HALF.y - 1.0)
			m.to = Vector3(stand_x, 0, stand_z)
		if m.hold > 0.0:
			m.hold -= dt
			var aim_vec: Vector3 = m.tgt - here
			aim_vec.y = 0
			go = aim_vec.normalized()
			if m.hold > 0.0:
				btn.append("a")
			else:
				m.t = [0.65, 0.45, 0.25][s.level]
		else:
			go = m.to - here
			go.y = 0
			var dist_to_tgt := Vector2(m.tgt.x - here.x, m.tgt.z - here.z).length()
			var in_lane := go.length() < 1.15
			if in_lane and m.t < [0.25, 0.22, 0.18][s.level]:
				var need_c := clampf((dist_to_tgt - 11.0) / 12.5, 0.06, 0.96)
				m.hold = maxf(0.10, need_c * 0.65)
				btn.append("a")
				go = (m.tgt - here)
				go.y = 0
	s.put(stick_to(Vector3.ZERO, go.normalized() if go.length() > 1.0 else go), btn)

func _cpu_pick_target(s) -> Vector3:
	# 35% chance to bonk a rival carrying a ball (always prioritize Giant Ball carrier!)
	for q in rivals(s):
		var cb = _ball_by_id(_carry.get(q.id, -1))
		if cb != null and (cb.giant or rng.randf() < 0.38):
			return av[q.id].global_position
	var standing := []
	var flag_blk = null
	for blk in blocks:
		if blk.state == 0 and blk.team != s.team:
			standing.append(blk)
			if blk.kind == "flag": flag_blk = blk
	if standing.is_empty():
		return Vector3(FORT_X if s.team == 0 else -FORT_X, 0.6, 0.0)
	if flag_blk != null and rng.randf() < [0.15, 0.35, 0.55][s.level]:
		return flag_blk.pos
	# Aim for lower support blocks often (just as Clover hinted!)
	if rng.randf() < [0.25, 0.5, 0.7][s.level]:
		var lows := standing.filter(func(b): return b.row <= 1)
		if not lows.is_empty():
			return lows[rng.randi() % lows.size()].pos
	return standing[rng.randi() % standing.size()].pos

# ---- online state sync
func save_state() -> Dictionary:
	return {
		"ts": team_score.duplicate(),
		"bl": blocks.map(func(b): return [b.state, b.pos, b.rot, b.fade]),
		"ba": balls.map(func(b): return [b.id, b.pos, b.vel, b.carrier, b.team, b.giant, b.hot]),
	}

func load_state(d: Dictionary):
	if d.has("ts"): team_score = d.ts.duplicate()
	if d.has("bl"):
		for i in mini(blocks.size(), d.bl.size()):
			var s_arr: Array = d.bl[i]
			var blk: Dictionary = blocks[i]
			blk.state = int(s_arr[0])
			blk.pos = s_arr[1]
			blk.rot = s_arr[2]
			blk.fade = float(s_arr[3])
			blk.node.visible = blk.state != 2
			blk.node.position = blk.pos
			blk.node.rotation = blk.rot
			blk.node.scale = Vector3.ONE * (clampf(blk.fade / 0.65, 0.02, 1.0) if blk.state == 1 else 1.0)
	if d.has("ba"):
		var seen := {}
		for row in d.ba:
			var bid := int(row[0])
			seen[bid] = true
			var b = _ball_by_id(bid)
			if b == null:
				b = _make_ball(row[1], row[2], int(row[4]), bool(row[5]))
				b.id = bid
			b.pos = row[1]
			b.vel = row[2]
			b.carrier = int(row[3])
			if b.team != int(row[4]): _set_ball_tint(b, int(row[4]))
			b.hot = float(row[6])
			b.node.position = b.pos
		var keep := []
		for b in balls:
			if seen.has(b.id):
				keep.append(b)
			elif is_instance_valid(b.node):
				b.node.queue_free()
		balls = keep
