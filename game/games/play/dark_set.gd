extends RefCounted
## Scenery, toy-like Main Street shop fronts, fountain, jars, string lights, glow discs, and fallback fox for After Dark.
const KIT := preload("res://games/kit.gd")

const HALF := Vector2(13.0, 8.0)      # playable plaza interior: 26 x 16 m
const FOUNTAIN_AT := Vector3(0.0, 0.0, -0.4)
const FOUNTAIN_R := 1.68

const JAR_SPOTS := [
	Vector3(-8.8, 0.0, -1.5),
	Vector3(8.8, 0.0, -1.5),
	Vector3(0.0, 0.0, 5.2),
]

const TABLE_SPOTS := [
	Vector3(-4.9, 0.0, -4.2),
	Vector3(4.9, 0.0, -4.2),
	Vector3(-4.9, 0.0, 3.6),
	Vector3(4.9, 0.0, 3.6),
]

const HEDGE_SPECS := [
	{"pos": Vector3(-9.5, 0.0, 3.8), "size": Vector3(2.2, 1.25, 1.15), "planter": true},
	{"pos": Vector3(9.5, 0.0, 3.8), "size": Vector3(2.2, 1.25, 1.15), "planter": true},
	{"pos": Vector3(0.0, 0.0, -5.5), "size": Vector3(2.5, 1.2, 1.1), "planter": false},
	{"pos": Vector3(-4.6, 0.0, 0.1), "size": Vector3(1.55, 1.0, 0.95), "planter": false},
	{"pos": Vector3(4.6, 0.0, 0.1), "size": Vector3(1.55, 1.0, 0.95), "planter": false},
]

const LAMP_SPECS := [
	{"pos": Vector3(-13.25, 0.14, -8.35), "yaw": -PI * 0.25},
	{"pos": Vector3(-4.4,   0.14, -8.35), "yaw": -PI * 0.5},
	{"pos": Vector3(4.4,    0.14, -8.35), "yaw": -PI * 0.5},
	{"pos": Vector3(13.25,  0.14, -8.35), "yaw": -PI * 0.75},
	{"pos": Vector3(-13.45, 0.14, 1.8),   "yaw": 0.0},
	{"pos": Vector3(13.45,  0.14, 1.8),   "yaw": PI},
]

static var _disc_mesh: ArrayMesh
static var _cone_mesh: ArrayMesh
static var _bulb_mesh: ArrayMesh
static var _jar_glass_mat: StandardMaterial3D
static var _add_mats := {}

## Additive unshaded material for ground light discs & lantern cones (built once, reused).
static func glow_mat(c: Color) -> StandardMaterial3D:
	if not _add_mats.has(c):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.albedo_color = c
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_add_mats[c] = m
	return _add_mats[c]

## Soft radial light disc (unit radius, lies on XZ plane).
static func disc_mesh() -> ArrayMesh:
	if _disc_mesh: return _disc_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGS := 24
	var rings := [[0.0, 1.0], [0.36, 0.56], [0.70, 0.18], [1.0, 0.0]]
	for r in rings.size() - 1:
		var r0: float = rings[r][0]; var a0: float = rings[r][1]
		var r1: float = rings[r + 1][0]; var a1: float = rings[r + 1][1]
		for i in SEGS:
			var t0 := TAU * i / SEGS
			var t1 := TAU * (i + 1) / SEGS
			var p00 := Vector3(cos(t0) * r0, 0.0, sin(t0) * r0)
			var p01 := Vector3(cos(t1) * r0, 0.0, sin(t1) * r0)
			var p10 := Vector3(cos(t0) * r1, 0.0, sin(t0) * r1)
			var p11 := Vector3(cos(t1) * r1, 0.0, sin(t1) * r1)
			var c0 := Color(a0, a0, a0, 1.0)
			var c1 := Color(a1, a1, a1, 1.0)
			for tri in [[p00, c0], [p10, c1], [p11, c1], [p00, c0], [p11, c1], [p01, c0]]:
				st.set_normal(Vector3.UP)
				st.set_color(tri[1])
				st.add_vertex(tri[0])
	_disc_mesh = st.commit()
	return _disc_mesh

## Soft radial lantern cone on XZ plane pointing toward -Z (length 1, half-angle ~30 deg).
static func cone_mesh() -> ArrayMesh:
	if _cone_mesh: return _cone_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const ANG_SEGS := 16
	const HALF_A := deg_to_rad(30.0)
	var dists := [[0.04, 0.95], [0.28, 0.72], [0.64, 0.34], [1.0, 0.0]]
	for r in dists.size() - 1:
		var d0: float = dists[r][0]; var b0: float = dists[r][1]
		var d1: float = dists[r + 1][0]; var b1: float = dists[r + 1][1]
		for i in ANG_SEGS:
			var u0 := -1.0 + 2.0 * float(i) / ANG_SEGS
			var u1 := -1.0 + 2.0 * float(i + 1) / ANG_SEGS
			var e0 := pow(maxf(0.0, 1.0 - absf(u0)), 0.78)
			var e1 := pow(maxf(0.0, 1.0 - absf(u1)), 0.78)
			var a0 := u0 * HALF_A
			var a1 := u1 * HALF_A
			var p00 := Vector3(sin(a0) * d0, 0.0, -cos(a0) * d0)
			var p01 := Vector3(sin(a1) * d0, 0.0, -cos(a1) * d0)
			var p10 := Vector3(sin(a0) * d1, 0.0, -cos(a0) * d1)
			var p11 := Vector3(sin(a1) * d1, 0.0, -cos(a1) * d1)
			var c00 := Color.WHITE * (b0 * e0); c00.a = 1.0
			var c01 := Color.WHITE * (b0 * e1); c01.a = 1.0
			var c10 := Color.WHITE * (b1 * e0); c10.a = 1.0
			var c11 := Color.WHITE * (b1 * e1); c11.a = 1.0
			for tri in [[p00, c00], [p10, c10], [p11, c11], [p00, c00], [p11, c11], [p01, c01]]:
				st.set_normal(Vector3.UP)
				st.set_color(tri[1])
				st.add_vertex(tri[0])
	_cone_mesh = st.commit()
	return _cone_mesh

## Low-poly fairy light bulb mesh (saves ~45k tris across all string lights!).
static func _fairy_bulb() -> ArrayMesh:
	if _bulb_mesh: return _bulb_mesh
	var s := SphereMesh.new()
	s.radius = 0.088; s.height = 0.176; s.radial_segments = 8; s.rings = 4
	var st := SurfaceTool.new()
	st.create_from(s, 0)
	_bulb_mesh = st.commit()
	return _bulb_mesh

static func _add_box(st: SurfaceTool, center: Vector3, size: Vector3, col: Color, yaw := 0.0):
	var h := size * 0.5
	var b := Basis(Vector3.UP, yaw)
	var faces := [
		[Vector3(0, 1, 0), Vector3(-1, 1, -1), Vector3(1, 1, -1), Vector3(1, 1, 1), Vector3(-1, 1, 1)],
		[Vector3(0, -1, 0), Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, -1, -1), Vector3(-1, -1, -1)],
		[Vector3(0, 0, 1), Vector3(-1, -1, 1), Vector3(-1, 1, 1), Vector3(1, 1, 1), Vector3(1, -1, 1)],
		[Vector3(0, 0, -1), Vector3(1, -1, -1), Vector3(1, 1, -1), Vector3(-1, 1, -1), Vector3(-1, -1, -1)],
		[Vector3(1, 0, 0), Vector3(1, -1, 1), Vector3(1, 1, 1), Vector3(1, 1, -1), Vector3(1, -1, -1)],
		[Vector3(-1, 0, 0), Vector3(-1, -1, -1), Vector3(-1, 1, -1), Vector3(-1, 1, 1), Vector3(-1, -1, 1)],
	]
	for f in faces:
		var n: Vector3 = (b * f[0]).normalized()
		var v := []
		for k in range(1, 5):
			var p: Vector3 = f[k]
			v.append(center + b * Vector3(p.x * h.x, p.y * h.y, p.z * h.z))
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_normal(n)
			st.set_color(col)
			st.add_vertex(v[idx])

static func _add_mesh_colored(st: SurfaceTool, mesh: Mesh, xform: Transform3D, low: Color, high: Color):
	var a := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var box := mesh.get_aabb()
	var inv_t := xform.basis.inverse().transposed()
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	if idx.is_empty():
		for i in v.size():
			var k := clampf((v[i].y - box.position.y) / maxf(0.001, box.size.y), 0.0, 1.0)
			st.set_color(low.lerp(high, k))
			st.set_normal((inv_t * n[i]).normalized())
			st.add_vertex(xform * v[i])
	else:
		for i in idx:
			var k := clampf((v[i].y - box.position.y) / maxf(0.001, box.size.y), 0.0, 1.0)
			st.set_color(low.lerp(high, k))
			st.set_normal((inv_t * n[i]).normalized())
			st.add_vertex(xform * v[i])

## Build the complete Main Street night plaza. Returns handles for blackout lights, jars, cover, and obstacles.
static func build_plaza(stage: Node3D) -> Dictionary:
	var out := {
		"lamp_mat": null,      # duplicated StandardMaterial3D of lamp_post_main_st.glb (emission dims to 0 in blackout!)
		"lamp_pools": [],      # additive ground disc MeshInstance3D that fade out at blackout
		"window_glows": null,  # MeshInstance3D of shop windows (alpha 0.10 -> tints dark + dims in blackout!)
		"string_glows": null,  # MeshInstance3D of string light bulbs (alpha 0.10)
		"candle_glows": null,  # MeshInstance3D of café table candles (alpha 0.10)
		"plaza_fill": null,    # 4th OmniLight3D (turns off in blackout)
		"jars": [],            # [{pos, light, core, ring, ring_mat, pool, count, pulse}]
		"cover": [],           # [{pos, radius, kind}]
		"obstacles": [],       # [{pos, radius}] for fox & CPU steering
	}

	# Ground layers: deep twilight city street outside + warm slate-violet Main Street plaza
	KIT.put(stage, KIT.flat(Vector2(140, 110)), Vector3(0, -0.06, -8), KIT.ground(Color("26253e"), Color("1e1d34"), 0.0, 0.7)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	KIT.put(stage, KIT.flat(Vector2(HALF.x * 2 + 2.4, HALF.y * 2 + 2.2)), Vector3(0, 0.0, 0), KIT.ground(Color("524d6a"), Color("46415e"), 0.0, 1.25)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	KIT.solid(stage, KIT.box_shape(Vector3(64, 1, 44)), Vector3(0, -0.5, 0))

	# Plaza brick trim, walkways, and concentric fountain medallion
	_build_paving(stage)

	# Boundary walls enclosing the 26 x 16 m plaza
	KIT.solid(stage, KIT.box_shape(Vector3(HALF.x * 2 + 2.0, 6.0, 1.0)), Vector3(0, 3.0, -HALF.y - 0.5))
	KIT.solid(stage, KIT.box_shape(Vector3(HALF.x * 2 + 2.0, 6.0, 1.0)), Vector3(0, 3.0, HALF.y + 0.5))
	KIT.solid(stage, KIT.box_shape(Vector3(1.0, 6.0, HALF.y * 2 + 2.0)), Vector3(-HALF.x - 0.5, 3.0, 0))
	KIT.solid(stage, KIT.box_shape(Vector3(1.0, 6.0, HALF.y * 2 + 2.0)), Vector3(HALF.x + 0.5, 3.0, 0))

	# Center Fountain
	_build_fountain(stage)
	out.obstacles.append({"pos": FOUNTAIN_AT, "radius": FOUNTAIN_R + 0.35})

	# Warm central plaza fill OmniLight (1 of 4 max OmniLights — shuts off during blackout!)
	var fill := OmniLight3D.new()
	fill.position = Vector3(0.0, 6.4, -0.4)
	fill.light_color = Color("ffd591")
	fill.light_energy = 1.15
	fill.omni_range = 18.0
	fill.omni_attenuation = 1.25
	fill.shadow_enabled = false
	stage.add_child(fill)
	out.plaza_fill = fill

	# Three Big Firefly Jars (uses the remaining 3 of 4 max OmniLights!)
	for i in JAR_SPOTS.size():
		var jar := _build_jar(stage, JAR_SPOTS[i])
		out.jars.append(jar)
		out.obstacles.append({"pos": JAR_SPOTS[i], "radius": 1.05})

	# Café tables (hop over OR tuck beside to hide) + tintable glowing candles (alpha 0.10!)
	var st_candle := SurfaceTool.new()
	st_candle.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_holder := SurfaceTool.new()
	st_holder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in TABLE_SPOTS:
		KIT.model(stage, "props/patio_table_set.glb", p, 0.0, 1.0, false)
		KIT.solid(stage, KIT.box_shape(Vector3(1.55, 0.78, 0.72)), p + Vector3(0, 0.39, 0))
		_add_mesh_colored(st_holder, KIT.pillar(0.075, 0.13, 0.065, 10), Transform3D(Basis(), p + Vector3(0, 0.74, 0)), Color("463428"), Color("5c4839"))
		_add_mesh_colored(st_candle, _fairy_bulb(), Transform3D(Basis().scaled(Vector3.ONE * 0.85), p + Vector3(0, 0.89, 0)), Color(1.0, 0.84, 0.42, 0.10), Color(1.0, 0.96, 0.68, 0.10))
		out.cover.append({"pos": p, "radius": 1.95, "kind": "table"})
		out.obstacles.append({"pos": p, "radius": 1.18})
	KIT.put(stage, st_holder.commit(), Vector3.ZERO, KIT.paint()).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var candles := KIT.put(stage, st_candle.commit(), Vector3.ZERO, KIT.paint())
	candles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	candles.set_instance_shader_parameter("glow", 1.55)
	candles.set_instance_shader_parameter("tint", Color.WHITE)
	out.candle_glows = candles

	# Planters & Boxwood Hedges (matching floral blossoms on custom hedges -> cohesive Greenville look!)
	var st_bloom := SurfaceTool.new()
	st_bloom.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bloom_cols := [Color("f48b7b"), Color("ffe594"), Color("e2a6e8"), Color("fff2d6")]
	var bloom_m := _fairy_bulb()
	for h in HEDGE_SPECS:
		var p: Vector3 = h.pos
		var sz: Vector3 = h.size
		if h.planter:
			KIT.model(stage, "props/sidewalk_planter.glb", p, 0.0, 1.0, false)
		else:
			KIT.put(stage, KIT.box(Vector3(sz.x, 0.48, sz.z), 0.08), p + Vector3(0, 0.24, 0), Color("885046"))
			KIT.put(stage, KIT.box(Vector3(sz.x + 0.12, 0.10, sz.z + 0.12), 0.04), p + Vector3(0, 0.49, 0), Color("a298a8"))
			var n_bush := 3 if sz.x > 2.0 else 2
			for k in n_bush:
				var bx := lerpf(-sz.x * 0.28, sz.x * 0.28, float(k) / maxf(1, n_bush - 1))
				KIT.bush(stage, p + Vector3(bx, 0.46, 0.0), 0.72 if sz.x > 2.0 else 0.64, (k + int(absf(p.x))) % 4)
			# Cute pastel blossoms resting neatly on top of the hedge foliage (all combined into 1 mesh!)
			var nb := 9 if sz.x > 2.0 else 6
			for k in nb:
				var fx := lerpf(-sz.x * 0.38, sz.x * 0.38, float(k) / maxf(1, nb - 1))
				var fz := sin(float(k) * 2.5 + p.x) * (sz.z * 0.26)
				var fy := 1.06 + cos(float(k) * 1.9) * 0.08
				var bc: Color = bloom_cols[(k + int(absf(p.x))) % bloom_cols.size()]
				_add_mesh_colored(st_bloom, bloom_m, Transform3D(Basis().scaled(Vector3.ONE * 0.92), p + Vector3(fx, fy, fz)), bc.darkened(0.12), bc.lightened(0.14))
		KIT.solid(stage, KIT.box_shape(sz), p + Vector3(0, sz.y * 0.5, 0))
		out.cover.append({"pos": p, "radius": maxf(sz.x, sz.z) * 0.5 + 1.15, "kind": "hedge"})
		out.obstacles.append({"pos": p, "radius": maxf(sz.x, sz.z) * 0.5 + 0.35})
	KIT.put(stage, st_bloom.commit(), Vector3.ZERO, KIT.paint()).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Main Street Lamp Posts (use their real built-in lantern glass + shared emissive material so blackout turns them off!)
	var lamp_mat: StandardMaterial3D = null
	for spec in LAMP_SPECS:
		var p: Vector3 = spec.pos
		var yaw: float = spec.yaw
		var lm := KIT.model(stage, "props/lamp_post_main_st.glb", p, yaw, 0.92, false)
		if lm:
			for mi: MeshInstance3D in lm.find_children("*", "MeshInstance3D", true, false):
				if lamp_mat == null and mi.mesh and mi.mesh.get_surface_count() > 0:
					var orig = mi.mesh.surface_get_material(0)
					if orig is StandardMaterial3D:
						lamp_mat = orig.duplicate()
						lamp_mat.emission_energy_multiplier = 1.35
				if lamp_mat:
					mi.material_override = lamp_mat
		KIT.solid(stage, KIT.drum_shape(0.24, 3.0), p + Vector3(0, 1.5, 0))
		# Soft additive warm pool on the cobblestones reaching into the plaza under the lamp arm
		var pool_off := Basis(Vector3.UP, yaw) * Vector3(0.95, 0.0, 0.0)
		var pool := KIT.put(stage, disc_mesh(), Vector3(p.x + pool_off.x, 0.032, p.z + pool_off.z), glow_mat(Color("ffb957") * 0.54))
		pool.scale = Vector3(4.2, 1.0, 4.2)
		pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.lamp_pools.append(pool)
	out.lamp_mat = lamp_mat

	# Brick shop fronts (North, West, East) + Low ornamental south rim + Distant skyline
	var shop_res := _build_shops(stage)
	out.window_glows = shop_res.windows

	# Trees & Festoon String Lights
	out.string_glows = _build_trees_and_strings(stage)

	# Evening benches + seated & standing evening watchers (6 total -> seated cleanly on front edge of bench)
	var sit_spots := []
	for bx in [-9.2, -1.7, 1.7, 9.2]:
		KIT.model(stage, "props/bench.glb", Vector3(bx, 0.14, -8.55), 0.0, 0.95, false)
		sit_spots.append(Vector3(bx + 0.12, 0.22, -8.24))
	stage.crowd(sit_spots, Vector3.ZERO, true)
	stage.crowd([Vector3(-13.75, 0.14, -4.8), Vector3(13.75, 0.14, -4.8)], Vector3.ZERO, false)

	return out

static func _build_paving(stage: Node3D):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var brick_trim := Color("764b52")
	var stone_light := Color("6a6382")
	var stone_mid := Color("5b5573")
	var curb := Color("887e96")

	# Brick border framing the 26 x 16 m plaza
	_add_box(st, Vector3(0, 0.01, -HALF.y - 0.12), Vector3(HALF.x * 2 + 1.0, 0.02, 0.55), brick_trim)
	_add_box(st, Vector3(0, 0.01, HALF.y + 0.12), Vector3(HALF.x * 2 + 1.0, 0.02, 0.55), brick_trim)
	_add_box(st, Vector3(-HALF.x - 0.12, 0.01, 0), Vector3(0.55, 0.02, HALF.y * 2 + 0.6), brick_trim)
	_add_box(st, Vector3(HALF.x + 0.12, 0.01, 0), Vector3(0.55, 0.02, HALF.y * 2 + 0.6), brick_trim)

	# Raised sidewalk aprons along North, West, East shopfronts
	_add_box(st, Vector3(0, 0.07, -HALF.y - 1.35), Vector3(HALF.x * 2 + 8.0, 0.14, 2.1), curb)
	_add_box(st, Vector3(-HALF.x - 1.35, 0.07, 0.6), Vector3(2.1, 0.14, HALF.y * 2 + 4.4), curb)
	_add_box(st, Vector3(HALF.x + 1.35, 0.07, 0.6), Vector3(2.1, 0.14, HALF.y * 2 + 4.4), curb)

	# Low south plaza brick curb wall + finished Main Street south sidewalk & subtle street markings (keeps camera view open!)
	for seg_x in [-9.2, -3.2, 3.2, 9.2]:
		_add_box(st, Vector3(seg_x, 0.22, HALF.y + 0.65), Vector3(4.2, 0.44, 0.42), Color("7d4c48"))
		_add_box(st, Vector3(seg_x, 0.47, HALF.y + 0.65), Vector3(4.36, 0.08, 0.52), curb)
	for px in [-12.6, -6.2, 0.0, 6.2, 12.6]:
		_add_box(st, Vector3(px, 0.34, HALF.y + 0.65), Vector3(0.58, 0.68, 0.58), Color("88544e"))
		_add_box(st, Vector3(px, 0.72, HALF.y + 0.65), Vector3(0.68, 0.10, 0.68), curb)
	# South brick-trimmed sidewalk & asphalt Main Street lane markings so bottom edge is finished
	_add_box(st, Vector3(0, 0.05, HALF.y + 1.95), Vector3(HALF.x * 2 + 12.0, 0.10, 2.2), curb.darkened(0.14))
	_add_box(st, Vector3(0, 0.01, HALF.y + 3.2), Vector3(HALF.x * 2 + 14.0, 0.02, 0.32), brick_trim)
	for dx in range(-18, 20, 4):
		_add_box(st, Vector3(float(dx), -0.02, HALF.y + 6.4), Vector3(1.8, 0.02, 0.18), Color("887e70"))

	# Clean brick-edged stone walkways connecting the fountain and the 3 big jars
	_add_box(st, Vector3(0, 0.010, -1.5), Vector3(17.8, 0.018, 1.85), brick_trim.darkened(0.08))
	_add_box(st, Vector3(0, 0.013, -1.5), Vector3(17.6, 0.018, 1.42), stone_light)
	_add_box(st, Vector3(0, 0.010, 2.2), Vector3(1.85, 0.018, 6.6), brick_trim.darkened(0.08))
	_add_box(st, Vector3(0, 0.013, 2.2), Vector3(1.42, 0.018, 6.4), stone_light)

	# Concentric carved stone & brick plaza medallion around the fountain
	_add_mesh_colored(st, KIT.pillar(3.45, 0.016, 3.45, 24), Transform3D(Basis(), FOUNTAIN_AT + Vector3(0, 0.002, 0)), stone_mid, stone_mid.lightened(0.04))
	_add_mesh_colored(st, KIT.pillar(3.05, 0.022, 3.05, 24), Transform3D(Basis(), FOUNTAIN_AT + Vector3(0, 0.003, 0)), stone_light, stone_light.lightened(0.05))
	_add_mesh_colored(st, KIT.pillar(2.38, 0.028, 2.38, 24), Transform3D(Basis(), FOUNTAIN_AT + Vector3(0, 0.004, 0)), brick_trim, brick_trim.lightened(0.05))

	# Circular brick paving pads beneath the 3 jars
	for jp in JAR_SPOTS:
		_add_mesh_colored(st, KIT.pillar(2.22, 0.018, 2.22, 20), Transform3D(Basis(), jp + Vector3(0, 0.002, 0)), stone_light, stone_light.lightened(0.04))
		_add_mesh_colored(st, KIT.pillar(1.22, 0.024, 1.22, 16), Transform3D(Basis(), jp + Vector3(0, 0.004, 0)), brick_trim, brick_trim.lightened(0.05))

	var p := KIT.put(stage, st.commit(), Vector3.ZERO, KIT.paint())
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func _build_fountain(stage: Node3D):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stone_lo := Color("7d7588")
	var stone_hi := Color("b0a8ba")
	var brass_lo := Color("8c6838")
	var brass_hi := Color("d9ac5e")

	# Outer carved stone basin wall
	var basin_prof := [
		Vector2(1.42, 0.0), Vector2(1.70, 0.04), Vector2(1.66, 0.48),
		Vector2(1.76, 0.56), Vector2(1.74, 0.65), Vector2(1.48, 0.65),
		Vector2(1.44, 0.54), Vector2(1.42, 0.16), Vector2(0.0, 0.16),
	]
	_add_mesh_colored(st, KIT.lathe(basin_prof, 18), Transform3D(Basis(), FOUNTAIN_AT), stone_lo, stone_hi)

	# Central tiered column & upper bowl + brass finial orb + 4 decorative brass water spouts
	var tier_prof := [
		Vector2(0.0, 0.16), Vector2(0.56, 0.16), Vector2(0.42, 0.42),
		Vector2(0.28, 0.85), Vector2(0.40, 1.05), Vector2(0.76, 1.24),
		Vector2(0.80, 1.34), Vector2(0.68, 1.36), Vector2(0.22, 1.24),
		Vector2(0.18, 1.62), Vector2(0.28, 1.74), Vector2(0.0, 1.84),
	]
	_add_mesh_colored(st, KIT.lathe(tier_prof, 16), Transform3D(Basis(), FOUNTAIN_AT), stone_lo, stone_hi.lightened(0.08))
	_add_mesh_colored(st, KIT.ball(0.15), Transform3D(Basis(), FOUNTAIN_AT + Vector3(0, 1.92, 0)), brass_lo, brass_hi)
	for k in 4:
		var sa := TAU * k / 4.0 + PI * 0.25
		_add_mesh_colored(st, KIT.box(Vector3(0.08, 0.08, 0.28), 0.02), Transform3D(Basis(Vector3.UP, sa), FOUNTAIN_AT + Vector3(sin(sa) * 0.34, 1.66, cos(sa) * 0.34)), brass_lo, brass_hi)
	KIT.put(stage, st.commit(), Vector3.ZERO, KIT.paint())

	# Animated fountain water
	var w_lower := KIT.put(stage, KIT.pillar(1.46, 0.04, 1.46, 18), FOUNTAIN_AT + Vector3(0, 0.48, 0), KIT.water(Vector2(0.25, 0.2), 0.55))
	w_lower.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var w_upper := KIT.put(stage, KIT.pillar(0.66, 0.03, 0.66, 14), FOUNTAIN_AT + Vector3(0, 1.31, 0), KIT.water(Vector2(-0.3, 0.3), 0.7))
	w_upper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Soft underwater teal shimmer disc
	var f_glow := KIT.put(stage, disc_mesh(), FOUNTAIN_AT + Vector3(0, 0.54, 0), glow_mat(Color("7be0e8") * 0.46))
	f_glow.scale = Vector3(1.48, 1.0, 1.48)
	f_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	KIT.solid(stage, KIT.drum_shape(FOUNTAIN_R, 1.55), FOUNTAIN_AT + Vector3(0, 0.78, 0))

static func _build_jar(stage: Node3D, at: Vector3) -> Dictionary:
	var root := Node3D.new()
	root.position = at
	stage.add_child(root)

	# Plinth + brass lantern cage + cork/brass lid
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stone_lo := Color("6e6678")
	var stone_hi := Color("9a91a4")
	var brass_lo := Color("8c6838")
	var brass_hi := Color("d9ac5e")
	var cork := Color("b07d4f")

	_add_mesh_colored(st, KIT.pillar(0.76, 0.28, 0.70, 14), Transform3D(), stone_lo, stone_hi)
	_add_mesh_colored(st, KIT.pillar(0.62, 0.10, 0.58, 16), Transform3D(Basis(), Vector3(0, 0.28, 0)), brass_lo, brass_hi)
	_add_mesh_colored(st, KIT.pillar(0.45, 0.14, 0.45, 16), Transform3D(Basis(), Vector3(0, 1.48, 0)), brass_lo, brass_hi)
	_add_mesh_colored(st, KIT.pillar(0.38, 0.18, 0.34, 14), Transform3D(Basis(), Vector3(0, 1.60, 0)), cork.darkened(0.15), cork.lightened(0.1))
	_add_mesh_colored(st, KIT.pillar(0.50, 0.18, 0.14, 16), Transform3D(Basis(), Vector3(0, 1.72, 0)), brass_lo, brass_hi)
	_add_mesh_colored(st, KIT.ball(0.12), Transform3D(Basis(), Vector3(0, 1.96, 0)), brass_lo, brass_hi)
	for k in 4:
		var a := TAU * k / 4.0 + PI * 0.25
		_add_mesh_colored(st, KIT.pillar(0.036, 1.24, 0.036, 8), Transform3D(Basis(), Vector3(cos(a) * 0.55, 0.32, sin(a) * 0.55)), brass_lo, brass_hi)
	KIT.put(root, st.commit(), Vector3.ZERO, KIT.paint())

	# Translucent glass jar body
	if _jar_glass_mat == null:
		_jar_glass_mat = StandardMaterial3D.new()
		_jar_glass_mat.albedo_color = Color(1.0, 0.93, 0.76, 0.30)
		_jar_glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_jar_glass_mat.roughness = 0.16
		_jar_glass_mat.rim_enabled = true
		_jar_glass_mat.rim = 0.55
		_jar_glass_mat.rim_tint = 0.25
		_jar_glass_mat.emission_enabled = true
		_jar_glass_mat.emission = Color("ffd072")
		_jar_glass_mat.emission_energy_multiplier = 0.35
	var glass_prof := [
		Vector2(0.0, 0.36), Vector2(0.48, 0.38), Vector2(0.54, 0.52),
		Vector2(0.54, 1.26), Vector2(0.42, 1.44), Vector2(0.40, 1.52),
	]
	var glass := KIT.put(root, KIT.lathe(glass_prof, 16), Vector3.ZERO, _jar_glass_mat)
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Glowing golden firefly heart inside the jar
	var st_core := SurfaceTool.new()
	st_core.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_mesh_colored(st_core, KIT.ball(0.32), Transform3D(Basis().scaled(Vector3(1.0, 1.25, 1.0)), Vector3(0, 0.92, 0)), Color(1.0, 0.78, 0.28, 0.25), Color(1.0, 0.96, 0.65, 0.25))
	var core := KIT.put(root, st_core.commit(), Vector3.ZERO, KIT.paint())
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core.set_instance_shader_parameter("glow", 1.3)

	# Delicate warm banking ring + lush soft additive ground glow pool
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color("ffd570")
	rmat.roughness = 0.5
	rmat.emission_enabled = true
	rmat.emission = Color("ffc855")
	rmat.emission_energy_multiplier = 0.65
	var ring := KIT.put(root, KIT.ring(2.15, 0.032), Vector3(0, 0.038, 0), rmat)
	ring.scale.y = 0.25
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var pool := KIT.put(root, disc_mesh(), Vector3(0, 0.034, 0), glow_mat(Color("ffbe48") * 0.75))
	pool.scale = Vector3(3.0, 1.0, 3.0)
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# OmniLight3D (no shadow!) — 3 jars use 3 of the 4 allowed OmniLights
	var l := OmniLight3D.new()
	l.position = Vector3(0, 1.35, 0)
	l.light_color = Color("ffc65c")
	l.light_energy = 1.5
	l.omni_range = 8.4
	l.omni_attenuation = 1.32
	l.shadow_enabled = false
	root.add_child(l)

	KIT.solid(stage, KIT.drum_shape(0.74, 2.0), at + Vector3(0, 1.0, 0))

	return {"pos": at, "root": root, "light": l, "core": core, "ring": ring, "ring_mat": rmat, "pool": pool, "count": 0, "pulse": 0.0}

static func _build_shops(stage: Node3D) -> Dictionary:
	var st_body := SurfaceTool.new()
	st_body.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_win := SurfaceTool.new()
	st_win.begin(Mesh.PRIMITIVE_TRIANGLES)

	# North row of 7 charming Main Street brick storefronts
	var north_shops := [
		{"x": -18.2, "w": 6.2, "h": 7.6, "d": 4.4, "brick": Color("7d454a"), "trim": Color("c4b49c"), "awn": KIT.TEAL},
		{"x": -12.0, "w": 5.8, "h": 8.4, "d": 4.6, "brick": Color("9e5546"), "trim": Color("d5c4aa"), "awn": KIT.RUST},
		{"x": -6.1,  "w": 5.9, "h": 7.2, "d": 4.2, "brick": Color("a6764f"), "trim": Color("e0d0b8"), "awn": KIT.MOSS},
		{"x": -0.1,  "w": 6.0, "h": 9.2, "d": 4.8, "brick": Color("884247"), "trim": Color("d9c8ae"), "awn": KIT.HONEY},
		{"x": 5.9,   "w": 5.8, "h": 7.6, "d": 4.3, "brick": Color("5f736b"), "trim": Color("dfd0b8"), "awn": KIT.RUST},
		{"x": 11.9,  "w": 6.0, "h": 8.6, "d": 4.6, "brick": Color("9c5d49"), "trim": Color("d4c4ab"), "awn": KIT.TEAL},
		{"x": 18.1,  "w": 6.2, "h": 7.4, "d": 4.4, "brick": Color("6e5268"), "trim": Color("cfc0aa"), "awn": KIT.HONEY},
	]
	for s in north_shops:
		_add_storefront(st_body, st_win, Vector3(s.x, 0.14, -HALF.y - 2.35 - s.d * 0.5), s.w, s.h, s.d, 0.0, s.brick, s.trim, s.awn)

	# West & East flanking brick storefronts (leaving cozy brick alleys at z = -1.5!)
	_add_storefront(st_body, st_win, Vector3(-HALF.x - 2.35 - 2.2, 0.14, -5.6), 5.4, 7.6, 4.4, PI * 0.5, Color("8d4c45"), Color("d4c3aa"), KIT.HONEY)
	_add_storefront(st_body, st_win, Vector3(-HALF.x - 2.35 - 2.2, 0.14, 3.6),  6.4, 7.2, 4.4, PI * 0.5, Color("6b5064"), Color("d0c1ab"), KIT.TEAL)
	_add_storefront(st_body, st_win, Vector3(HALF.x + 2.35 + 2.2, 0.14, -5.6),  5.4, 7.8, 4.4, -PI * 0.5, Color("9a654a"), Color("d8c8b0"), KIT.RUST)
	_add_storefront(st_body, st_win, Vector3(HALF.x + 2.35 + 2.2, 0.14, 3.6),   6.4, 7.0, 4.4, -PI * 0.5, Color("5a6f66"), Color("d6c7b2"), KIT.HONEY)

	# Alley back-walls
	_add_box(st_body, Vector3(-HALF.x - 6.2, 3.2, -1.5), Vector3(1.0, 6.4, 3.6), Color("4f3e4f"))
	_add_box(st_body, Vector3(HALF.x + 6.2, 3.2, -1.5), Vector3(1.0, 6.4, 3.6), Color("4f3e4f"))

	# Distant downtown skyline silhouettes behind North storefronts
	var skyline := [
		[-26.0, -21.0, 8.0, 12.5, 6.0, Color("3c3657")],
		[-16.0, -22.5, 9.5, 14.0, 6.5, Color("343150")],
		[-6.0,  -21.5, 8.5, 12.0, 6.0, Color("3f395c")],
		[4.5,   -23.0, 10.0, 15.0, 6.5, Color("322f4d")],
		[15.0,  -21.5, 9.0, 13.0, 6.0, Color("3d3758")],
		[25.5,  -21.0, 8.5, 11.8, 6.0, Color("353152")],
	]
	for b in skyline:
		_add_box(st_body, Vector3(b[0], b[3] * 0.5, b[1]), Vector3(b[2], b[3], b[4]), b[5])
		for row in 3:
			for col in 3:
				if (row + col + int(absf(b[0]))) % 2 == 0:
					_add_box(st_win, Vector3(b[0] - b[2] * 0.28 + col * b[2] * 0.28, 7.8 + row * 1.9, b[1] + b[4] * 0.5 + 0.05), Vector3(0.75, 1.05, 0.06), Color(1.0, 0.80, 0.45, 0.10))

	var body := KIT.put(stage, st_body.commit(), Vector3.ZERO, KIT.paint())
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var wins := KIT.put(stage, st_win.commit(), Vector3.ZERO, KIT.paint())
	wins.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wins.set_instance_shader_parameter("glow", 1.3)
	wins.set_instance_shader_parameter("tint", Color.WHITE)
	return {"body": body, "windows": wins}

## Builds one toy-like brick storefront centered at `at`, facing local +Z rotated by `yaw`.
## Window panes use alpha 0.10 so `tint` + `glow` smoothly switch them from warm gold to midnight glass in blackout!
static func _add_storefront(st_body: SurfaceTool, st_win: SurfaceTool, at: Vector3, w: float, h: float, d: float, yaw: float, brick: Color, trim: Color, awn: Color):
	var rot := Basis(Vector3.UP, yaw)
	var put_b := func(local_p: Vector3, size: Vector3, c: Color):
		_add_box(st_body, at + rot * local_p, size, c, yaw)
	var put_w := func(local_p: Vector3, size: Vector3, c: Color):
		_add_box(st_win, at + rot * local_p, size, c, yaw)

	var fz := d * 0.5
	put_b.call(Vector3(0, h * 0.5, 0), Vector3(w - 0.12, h, d), brick)
	put_b.call(Vector3(0, 0.38, fz + 0.04), Vector3(w - 0.04, 0.76, 0.14), trim.darkened(0.24))
	put_b.call(Vector3(0, h - 0.22, fz + 0.14), Vector3(w + 0.14, 0.38, 0.34), trim)
	put_b.call(Vector3(0, 3.45, fz + 0.08), Vector3(w + 0.06, 0.20, 0.22), trim.darkened(0.1))
	for sx in [-1.0, 1.0]:
		put_b.call(Vector3(sx * (w * 0.5 - 0.22), h * 0.5, fz + 0.04), Vector3(0.36, h, 0.14), brick.darkened(0.12))

	# Recessed wooden shop door + warm transom & pane + cozy wall sconce lantern (alpha 0.10)
	var door_x := -w * 0.24
	put_b.call(Vector3(door_x, 1.25, fz + 0.05), Vector3(1.26, 2.5, 0.16), trim.darkened(0.32))
	put_b.call(Vector3(door_x, 1.15, fz + 0.08), Vector3(1.02, 2.25, 0.12), Color("5a3829"))
	put_w.call(Vector3(door_x, 1.55, fz + 0.15), Vector3(0.66, 0.96, 0.05), Color(1.0, 0.84, 0.48, 0.10))
	put_w.call(Vector3(door_x, 2.58, fz + 0.14), Vector3(1.02, 0.34, 0.05), Color(1.0, 0.88, 0.55, 0.10))
	put_b.call(Vector3(door_x + 0.82, 2.15, fz + 0.14), Vector3(0.16, 0.28, 0.16), Color("3c2f2a"))
	put_w.call(Vector3(door_x + 0.82, 2.15, fz + 0.19), Vector3(0.12, 0.20, 0.10), Color(1.0, 0.86, 0.46, 0.10))

	# Large warm display window with cross mullions (alpha 0.10)
	var win_x := w * 0.15
	var win_w := w * 0.44
	put_b.call(Vector3(win_x, 1.72, fz + 0.05), Vector3(win_w + 0.22, 1.98, 0.16), trim.darkened(0.28))
	put_w.call(Vector3(win_x, 1.74, fz + 0.12), Vector3(win_w, 1.74, 0.06), Color(1.0, 0.82, 0.44, 0.10))
	put_b.call(Vector3(win_x, 1.74, fz + 0.16), Vector3(0.08, 1.78, 0.06), Color("402e28"))
	put_b.call(Vector3(win_x, 1.92, fz + 0.16), Vector3(win_w + 0.04, 0.08, 0.06), Color("402e28"))

	# Striped fabric shop awning
	var stripes := 7
	var awn_w := w - 0.65
	var sw := awn_w / stripes
	for i in stripes:
		var sx := -awn_w * 0.5 + sw * (i + 0.5)
		var sc: Color = awn if i % 2 == 0 else KIT.PAPER
		put_b.call(Vector3(sx, 3.05, fz + 0.58), Vector3(sw + 0.01, 0.24, 1.12), sc)
		put_b.call(Vector3(sx, 2.86, fz + 1.12), Vector3(sw + 0.01, 0.26, 0.08), sc.darkened(0.08))

	# Second-story cozy lit windows with greenery & blooms in flower boxes
	var n_up := 3 if w >= 5.6 else 2
	for i in n_up:
		var ux := lerpf(-w * 0.30, w * 0.30, float(i) / maxf(1, n_up - 1))
		put_b.call(Vector3(ux, 5.15, fz + 0.06), Vector3(1.14, 1.62, 0.14), trim)
		put_w.call(Vector3(ux, 5.18, fz + 0.12), Vector3(0.90, 1.38, 0.06), Color(1.0, 0.78, 0.40, 0.10) if (i + int(absf(at.x))) % 3 != 0 else Color(0.95, 0.72, 0.45, 0.10))
		put_b.call(Vector3(ux, 5.18, fz + 0.16), Vector3(0.07, 1.40, 0.05), Color("3c2b26"))
		put_b.call(Vector3(ux, 5.20, fz + 0.16), Vector3(0.94, 0.07, 0.05), Color("3c2b26"))
		put_b.call(Vector3(ux, 4.30, fz + 0.18), Vector3(1.22, 0.18, 0.24), Color("5b3a2e"))
		put_b.call(Vector3(ux, 4.44, fz + 0.19), Vector3(1.06, 0.14, 0.20), Color("4f7d44"))
	# Charming hanging wooden shop signboard near the door
	put_b.call(Vector3(door_x - 0.18, 3.68, fz + 0.44), Vector3(0.06, 0.06, 0.84), Color("382a24"))
	put_b.call(Vector3(door_x - 0.18, 3.44, fz + 0.62), Vector3(0.10, 0.38, 0.62), KIT.PAPER.darkened(0.08))

	if h >= 8.2:
		for i in n_up:
			var ux := lerpf(-w * 0.30, w * 0.30, float(i) / maxf(1, n_up - 1))
			put_b.call(Vector3(ux, 7.25, fz + 0.06), Vector3(1.04, 1.24, 0.14), trim)
			put_w.call(Vector3(ux, 7.25, fz + 0.12), Vector3(0.80, 1.02, 0.06), Color(0.98, 0.80, 0.46, 0.10))

static func _build_trees_and_strings(stage: Node3D) -> MeshInstance3D:
	var tree_spots := [
		[Vector3(-13.8, 0.14, -8.5), 5.6, 0],
		[Vector3(-6.8,  0.14, -9.0), 5.2, 2],
		[Vector3(6.8,   0.14, -9.0), 5.4, 1],
		[Vector3(13.8,  0.14, -8.5), 5.8, 3],
		[Vector3(-14.3, 0.14, -1.5), 5.0, 2],
		[Vector3(14.3,  0.14, -1.5), 5.1, 0],
		[Vector3(-13.9, 0.14, 7.6),  4.8, 1],
		[Vector3(13.9,  0.14, 7.6),  4.9, 3],
		[Vector3(-23.0, 0.0, -14.0), 7.2, 0],
		[Vector3(23.0,  0.0, -14.0), 7.4, 2],
		[Vector3(-18.0, 0.0, 10.5),  5.8, 1],
		[Vector3(18.0,  0.0, 10.5),  5.8, 3],
	]
	# Sidewalk brick tree-pits so every Main Street tree base sits neatly in soil (zero sidewalk clipping!)
	var st_pit := SurfaceTool.new()
	st_pit.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in tree_spots.size():
		var t: Array = tree_spots[i]
		var tp: Vector3 = t[0]
		if i < 8:
			_add_box(st_pit, Vector3(tp.x, 0.20, tp.z), Vector3(1.42, 0.14, 1.42), Color("7d4b48"))
			_add_box(st_pit, Vector3(tp.x, 0.24, tp.z), Vector3(1.16, 0.10, 1.16), Color("4a382e"))
			KIT.tree(stage, tp + Vector3(0, 0.10, 0), t[1], t[2], false, false)
		else:
			KIT.tree(stage, tp, t[1], t[2], false, false)
	KIT.put(stage, st_pit.commit(), Vector3.ZERO, KIT.paint()).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Warm festoon string lights draped cleanly from lamp post to lamp post around the plaza
	var strands := [
		[Vector3(-12.95, 5.08, -8.05), Vector3(-6.8, 5.10, -8.45), 0.62],
		[Vector3(-6.8,   5.10, -8.45), Vector3(-4.4, 5.05, -7.95), 0.38],
		[Vector3(-4.4,   5.05, -7.95), Vector3(4.4,  5.05, -7.95), 0.84],
		[Vector3(4.4,    5.05, -7.95), Vector3(6.8,  5.10, -8.45), 0.38],
		[Vector3(6.8,    5.10, -8.45), Vector3(12.95, 5.08, -8.05), 0.62],
		[Vector3(-12.95, 5.08, -8.05), Vector3(-12.85, 5.05, 1.8), 0.88],
		[Vector3(12.95,  5.08, -8.05), Vector3(12.85,  5.05, 1.8), 0.88],
		[Vector3(-12.85, 5.05, 1.8),   Vector3(-13.25, 4.75, 7.2), 0.52],
		[Vector3(12.85,  5.05, 1.8),   Vector3(13.25,  4.75, 7.2), 0.52],
	]
	var st_cord := SurfaceTool.new()
	st_cord.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_bulb := SurfaceTool.new()
	st_bulb.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bulb_mesh := _fairy_bulb()
	var bulb_lo := Color(1.0, 0.78, 0.36, 0.10)
	var bulb_hi := Color(1.0, 0.96, 0.68, 0.10)

	for s in strands:
		var a: Vector3 = s[0]
		var b: Vector3 = s[1]
		var sag: float = s[2]
		var segs := maxi(6, int(a.distance_to(b) / 0.92))
		for i in segs:
			var t0 := float(i) / segs
			var t1 := float(i + 1) / segs
			var p0 := a.lerp(b, t0) + Vector3.DOWN * sag * 4.0 * t0 * (1.0 - t0)
			var p1 := a.lerp(b, t1) + Vector3.DOWN * sag * 4.0 * t1 * (1.0 - t1)
			var mid := (p0 + p1) * 0.5
			var seg_len := p0.distance_to(p1)
			var yaw := atan2(-(p1.x - p0.x), -(p1.z - p0.z))
			_add_box(st_cord, mid, Vector3(0.028, 0.028, seg_len + 0.02), KIT.INK, yaw)
			if i > 0:
				_add_mesh_colored(st_bulb, bulb_mesh, Transform3D(Basis(), p0 + Vector3.DOWN * 0.08), bulb_lo, bulb_hi)

	var cords := KIT.put(stage, st_cord.commit(), Vector3.ZERO, KIT.paint())
	cords.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bulbs := KIT.put(stage, st_bulb.commit(), Vector3.ZERO, KIT.paint())
	bulbs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bulbs.set_instance_shader_parameter("glow", 1.7)
	bulbs.set_instance_shader_parameter("tint", Color.WHITE)
	return bulbs

## Builds a fox: uses KIT.own(self, "fox", ...) (Astra's fox.glb), falling back to our own nice 2.2 m toy fox when null.
static func build_fox(stage: Node3D, at: Vector3, tint := Color.WHITE) -> Dictionary:
	var root := Node3D.new()
	root.position = at
	root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	stage.add_child(root)

	var model := KIT.own(root, "fox", Vector3.ZERO, 0.0, 1.0, tint)
	var is_fallback := (model == null)
	if is_fallback:
		model = _make_fallback_fox(tint)
		root.add_child(model)

	var parts := {}
	var rest := {}
	for pname in ["body", "head", "tail", "arm_l", "arm_r", "leg_l", "leg_r"]:
		var n := model.find_child(pname, true, false)
		if n is Node3D:
			parts[pname] = n
			rest[pname] = [n.position, n.rotation]

	# Attach glowing brass lantern cleanly to arm_r paw
	var lantern_holder := Node3D.new()
	if parts.has("arm_r"):
		var ar: Node3D = parts.arm_r
		var ab := KIT.bounds(ar)
		lantern_holder.position = Vector3(0.0, ab.position.y + 0.10, ab.position.z - 0.04) if ab.size.length() > 0.01 else Vector3(0.0, -0.42, -0.34)
		ar.add_child(lantern_holder)
	else:
		lantern_holder.position = Vector3(-0.42, 0.92, -0.44)
		root.add_child(lantern_holder)

	var st_lan := SurfaceTool.new()
	st_lan.begin(Mesh.PRIMITIVE_TRIANGLES)
	var brass := Color("8d6634")
	var brass_hi := Color("e0b25f")
	_add_mesh_colored(st_lan, KIT.pillar(0.16, 0.05, 0.14, 12), Transform3D(Basis(), Vector3(0, -0.38, 0)), brass, brass_hi)
	_add_mesh_colored(st_lan, KIT.pillar(0.16, 0.08, 0.05, 12), Transform3D(Basis(), Vector3(0, -0.09, 0)), brass, brass_hi)
	_add_mesh_colored(st_lan, KIT.pillar(0.022, 0.12, 0.022, 6), Transform3D(Basis(), Vector3(0, -0.02, 0)), brass, brass_hi)
	_add_mesh_colored(st_lan, KIT.ball(0.135), Transform3D(Basis().scaled(Vector3(1.0, 1.2, 1.0)), Vector3(0, -0.23, 0)), Color(1.0, 0.80, 0.26, 0.25), Color(1.0, 0.97, 0.72, 0.25))
	var lan_mesh := KIT.put(lantern_holder, st_lan.commit(), Vector3.ZERO, KIT.paint())
	lan_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lan_mesh.set_instance_shader_parameter("glow", 2.2)

	# Ground lantern cone aligned right underneath arm_r's glowing lantern + underfoot warm glow disc
	var cone_mat := glow_mat(Color("ffbe4f") * 0.78).duplicate()
	var cone := KIT.put(root, cone_mesh(), Vector3(-0.28, 0.048, -0.44), cone_mat)
	cone.scale = Vector3(6.2, 1.0, 6.2)
	cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var aura_mat := glow_mat(Color("ffa842") * 0.50).duplicate()
	var aura := KIT.put(root, disc_mesh(), Vector3(0, 0.044, 0.0), aura_mat)
	aura.scale = Vector3(1.9, 1.0, 1.9)
	aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Floating alert icon ("!" on warn, "?" when confused by a hidden guest)
	var alert := Label3D.new()
	alert.text = "!"
	alert.font = KIT.display(900)
	alert.font_size = 114
	alert.outline_size = 32
	alert.modulate = Color("ffcb47")
	alert.outline_modulate = KIT.INK
	alert.pixel_size = 0.0092
	alert.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	alert.no_depth_test = true
	alert.render_priority = 12
	alert.position = Vector3(0, 2.55, 0)
	alert.visible = false
	root.add_child(alert)

	return {
		"root": root,
		"model": model,
		"parts": parts,
		"rest": rest,
		"cone": cone,
		"cone_mat": cone_mat,
		"aura": aura,
		"aura_mat": aura_mat,
		"lantern": lan_mesh,
		"alert": alert,
	}

## Fallback 2.2 m chunky toy fox with yellow scarf and matching named parts (body, head, tail, arm_l, arm_r, leg_l, leg_r).
static func _make_fallback_fox(tint: Color) -> Node3D:
	var m := Node3D.new()
	m.name = "FoxFallback"
	var fur := Color("d9682a").lerp(tint, 0.14)
	var fur_lo := fur.darkened(0.22)
	var fur_hi := fur.lightened(0.14)
	var cream := Color("f8ebd4")
	var dark := Color("2e1d16")
	var scarf_lo := Color("e8a81e")
	var scarf_hi := Color("ffe052")

	var make_part := func(pname: String, pivot: Vector3) -> Node3D:
		var n := Node3D.new()
		n.name = pname
		n.position = pivot
		m.add_child(n)
		return n

	var commit_part := func(parent: Node3D, st: SurfaceTool):
		var mi := KIT.put(parent, st.commit(), Vector3.ZERO, KIT.paint())
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	var body: Node3D = make_part.call("body", Vector3(0, 0.72, 0))
	var st_b := SurfaceTool.new()
	st_b.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_mesh_colored(st_b, KIT.ball(0.42), Transform3D(Basis().scaled(Vector3(0.95, 1.25, 0.88)), Vector3(0, 0.30, 0)), fur_lo, fur_hi)
	_add_mesh_colored(st_b, KIT.ball(0.32), Transform3D(Basis().scaled(Vector3(0.84, 1.15, 0.65)), Vector3(0, 0.28, -0.20)), cream.darkened(0.08), cream)
	_add_mesh_colored(st_b, KIT.ring(0.30, 0.115), Transform3D(Basis().scaled(Vector3(1.05, 0.95, 1.05)), Vector3(0, 0.74, -0.02)), scarf_lo, scarf_hi)
	_add_mesh_colored(st_b, KIT.box(Vector3(0.18, 0.46, 0.08), 0.03), Transform3D(Basis.from_euler(Vector3(0.22, 0.15, 0.18)), Vector3(0.22, 0.48, -0.26)), scarf_lo, scarf_hi)
	_add_mesh_colored(st_b, KIT.box(Vector3(0.16, 0.42, 0.08), 0.03), Transform3D(Basis.from_euler(Vector3(-0.32, -0.2, -0.15)), Vector3(0.16, 0.56, 0.28)), scarf_lo, scarf_hi)
	commit_part.call(body, st_b)

	var head: Node3D = make_part.call("head", Vector3(0, 1.54, -0.02))
	var st_h := SurfaceTool.new()
	st_h.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_mesh_colored(st_h, KIT.ball(0.36), Transform3D(Basis().scaled(Vector3(1.18, 0.94, 1.02)), Vector3(0, 0.22, 0.0)), fur_lo, fur_hi)
	for sx in [-1.0, 1.0]:
		_add_mesh_colored(st_h, KIT.ball(0.20), Transform3D(Basis().scaled(Vector3(1.15, 0.72, 0.95)), Vector3(sx * 0.26, 0.10, -0.10)), cream.darkened(0.08), cream)
	_add_mesh_colored(st_h, KIT.pillar(0.18, 0.34, 0.07, 12), Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 0.15, -0.22)), fur_lo, fur_hi)
	_add_mesh_colored(st_h, KIT.pillar(0.14, 0.28, 0.06, 12), Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, 0.10, -0.21)), cream.darkened(0.05), cream)
	_add_mesh_colored(st_h, KIT.ball(0.068), Transform3D(Basis(), Vector3(0, 0.17, -0.56)), dark, Color(0.25, 0.18, 0.15, 0.5))
	for sx in [-1.0, 1.0]:
		_add_mesh_colored(st_h, KIT.ball(0.062), Transform3D(Basis(), Vector3(sx * 0.17, 0.25, -0.32)), dark, dark)
		_add_mesh_colored(st_h, KIT.ball(0.026), Transform3D(Basis(), Vector3(sx * 0.16, 0.27, -0.37)), Color(1.0, 0.92, 0.65, 0.25), Color(1.0, 0.98, 0.85, 0.25))
		_add_mesh_colored(st_h, KIT.pillar(0.14, 0.42, 0.025, 10), Transform3D(Basis.from_euler(Vector3(0.08, 0.0, -sx * 0.24)), Vector3(sx * 0.22, 0.40, 0.02)), fur_lo, dark)
		_add_mesh_colored(st_h, KIT.pillar(0.085, 0.28, 0.015, 8), Transform3D(Basis.from_euler(Vector3(0.08, 0.0, -sx * 0.24)), Vector3(sx * 0.22, 0.41, -0.05)), cream.darkened(0.08), cream)
	commit_part.call(head, st_h)

	var tail: Node3D = make_part.call("tail", Vector3(0, 0.78, 0.28))
	var st_t := SurfaceTool.new()
	st_t.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_mesh_colored(st_t, KIT.ball(0.24), Transform3D(Basis().scaled(Vector3(0.85, 0.85, 1.65)), Vector3(0, 0.12, 0.34)), fur_lo, fur_hi)
	_add_mesh_colored(st_t, KIT.ball(0.26), Transform3D(Basis().scaled(Vector3(0.80, 0.92, 1.35)), Vector3(0, 0.34, 0.66)), fur, fur_hi)
	_add_mesh_colored(st_t, KIT.ball(0.18), Transform3D(Basis().scaled(Vector3(0.76, 0.82, 1.15)), Vector3(0, 0.50, 0.86)), cream.darkened(0.08), cream)
	commit_part.call(tail, st_t)

	for side in [["arm_l", 1.0], ["arm_r", -1.0]]:
		var arm: Node3D = make_part.call(side[0], Vector3(side[1] * 0.36, 1.34, -0.04))
		var st_a := SurfaceTool.new()
		st_a.begin(Mesh.PRIMITIVE_TRIANGLES)
		if side[0] == "arm_r":
			_add_mesh_colored(st_a, KIT.pillar(0.105, 0.44, 0.085, 10), Transform3D(Basis(Vector3.RIGHT, -PI * 0.34), Vector3(0, -0.04, 0.0)), fur_lo, fur_hi)
			_add_mesh_colored(st_a, KIT.ball(0.10), Transform3D(Basis(), Vector3(0, -0.22, -0.38)), dark, dark.lightened(0.12))
		else:
			_add_mesh_colored(st_a, KIT.pillar(0.105, 0.44, 0.085, 10), Transform3D(Basis(Vector3.RIGHT, PI), Vector3(0, 0.0, 0.0)), fur_lo, fur_hi)
			_add_mesh_colored(st_a, KIT.ball(0.10), Transform3D(Basis(), Vector3(0, -0.44, 0.0)), dark, dark.lightened(0.12))
		commit_part.call(arm, st_a)

	for side in [["leg_l", 1.0], ["leg_r", -1.0]]:
		var leg: Node3D = make_part.call(side[0], Vector3(side[1] * 0.19, 0.66, 0.0))
		var st_l := SurfaceTool.new()
		st_l.begin(Mesh.PRIMITIVE_TRIANGLES)
		_add_mesh_colored(st_l, KIT.pillar(0.12, 0.56, 0.095, 10), Transform3D(Basis(Vector3.RIGHT, PI), Vector3(0, 0.0, 0.0)), fur_lo, fur_hi)
		_add_mesh_colored(st_l, KIT.box(Vector3(0.18, 0.14, 0.28), 0.05), Transform3D(Basis(), Vector3(0, -0.58, -0.06)), dark, dark.lightened(0.1))
		commit_part.call(leg, st_l)

	return m
