extends "res://games/stage.gd"
## Lily Pad Bump: everybody for themselves on a golden-afternoon Reedy River pool below the falls.
## Hop across bobbing lily pads (A), shoulder-bump rivals into the river (X), and hold the glowing lotus for points.

const PAD_SPECS := [
	# [x, z, radius, ring]  ring 0 = center, ring 1 = inner rotating ring, ring 2 = outer drifting ring
	[0.0, 0.0, 2.55, 0],
	[5.95, 0.0, 2.30, 1],
	[2.98, 5.15, 2.30, 1],
	[-2.97, 5.15, 2.30, 1],
	[-5.95, 0.0, 2.30, 1],
	[-2.98, -5.15, 2.30, 1],
	[2.98, -5.15, 2.30, 1],
	[11.45, 0.0, 2.25, 2],
	[-11.45, 0.0, 2.25, 2],
	[8.65, 5.45, 2.15, 2],
	[-8.65, 5.45, 2.15, 2],
	[8.65, -5.45, 2.15, 2],
	[-8.65, -5.45, 2.15, 2],
	[0.0, 9.55, 1.95, 2],
	[0.0, -9.55, 1.95, 2],
]
const START_ORDER := [1, 4, 2, 5, 3, 6, 7, 8, 9, 12, 10, 11]

const PAD_TOP_THICK := 0.85
const PAD_FLOAT_Y := 0.20
const BUMP_CD := 0.8
const BUMP_DUR := 0.22
const BUMP_SPEED := 13.8
const BUMP_HIT_R := 1.38
const BUMP_CREDIT_SECS := 3.0
const SWIM_SECS := 1.0
const LIFT_SECS := 0.85
const SAFE_AFTER_RESCUE := 1.5
const FINALE_AT := 30.0
const HIGH_WATER_Y := 0.55

var pads := []               # Array of Dictionary
var water_y := 0.0
var _water_node: MeshInstance3D
var _water_mat: ShaderMaterial
var _falls_mat: ShaderMaterial
var _pad_meshes := []        # 3 fallback hand-made lily pad meshes
var _foam_mesh: Mesh
var _halo_mesh: Mesh
var _foam_mat: StandardMaterial3D
var _lotus_ring_mat: StandardMaterial3D
var _turtle_scene: PackedScene

# Lotus state
var _lotus_node: Node3D
var _lotus_petals := []
var _lotus_motes := []
var _lotus_pad := -1
var _lotus_open := 0.0       # 0..1 visual bloom
var _lotus_timer := 2.4      # time until bloom / move
var _lotus_hold := {}        # seat id -> accumulated seconds on lotus pad

# Per-guest bump & water-rescue state
var _bump := {}              # seat id -> {dur, cd, dir, air, hit}
var _last_hit := {}          # seat id -> [attacker_id, time]
var _water_state := {}       # seat id -> {mode: ""|"swim"|"lift", t, from, to, pad, turtle, yaw}
var _on_pad := {}            # seat id -> pad index or -1
var _mind := {}              # CPU state per seat id

# Finale (last 30 s) state
var _finale := false
var _finale_t := 0.0
var _orbit_angle := 0.0
var _hazard_timer := 1.8
var _hazard_kind := 0        # alternates 0 = big fish leap, 1 = heron swoop
var _fish_node: Node3D
var _fish := {"active": false, "t": 0.0, "tele": 0.0, "dur": 1.45, "from": Vector3.ZERO, "to": Vector3.ZERO, "pad": 0, "tipped": false, "splashed": false}
var _heron_node: Node3D
var _heron_anim: AnimationPlayer
var _heron_home := Vector3(-12.6, 1.02, -11.4)
var _heron := {"active": false, "t": 0.0, "dur": 2.4, "from": Vector3.ZERO, "to": Vector3.ZERO, "pad": 0, "tipped": false}
var _tele_ring: MeshInstance3D

# Ambient lively wildlife & waterfall mist
var _dragonflies: MultiMesh
var _df_data := []
var _mist: MultiMesh
var _mist_data := []
var _ducks := []

func build():
	# Golden late afternoon on the Reedy River below Falls Park
	var env := light(Color("84bddb"), Color("ffdda4"), Vector3(-34, -38, 0), 1.32, 0.66, Color("f4d5a4"))
	env.fog_enabled = true
	env.fog_light_color = Color("eccca0")
	env.fog_density = 0.0045
	env.fog_sky_affect = 0.35

	_build_materials()
	_build_river_and_banks()
	_build_falls_and_bridge()
	_build_pads()
	_build_lotus()
	_build_hazards()
	_build_ambient_wildlife()

	# Place guests on balanced starting pads facing the center of the pool
	var spots := []
	for idx in START_ORDER:
		var sp: Array = PAD_SPECS[idx]
		spots.append(Vector3(sp[0], PAD_FLOAT_Y + 0.04, sp[1]))
	guests(spots, Vector3.ZERO)
	for s in seats:
		var a = av[s.id]
		a.pace = 7.0
		a.jump_v = 9.4
		a.gravity = 26.0
		_bump[s.id] = {"dur": 0.0, "cd": 0.0, "dir": Vector3.FORWARD, "air": false, "hit": []}
		_last_hit[s.id] = [-1, -99.0]
		_water_state[s.id] = {"mode": "", "t": 0.0, "from": Vector3.ZERO, "to": Vector3.ZERO, "pad": 0, "turtle": null, "yaw": 0.0}
		_on_pad[s.id] = -1
		_lotus_hold[s.id] = 0.0

	cam = preload("res://games/cam.gd").new()
	cam.pitch = 27.5
	cam.near_d = 15.0
	cam.far_d = 26.0
	cam.margin = 1.9
	cam.lift = 1.65
	cam.limit = Rect2(-5.0, -3.5, 10.0, 7.0)
	add_child(cam)
	cam.fov = 45.0
	cam.current = true

func _build_materials():
	var wshader: Shader = preload("res://games/play/lily_water.gdshader")
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = wshader
	_water_mat.set_shader_parameter("flow", Vector2(0.0, 0.45))
	_water_mat.set_shader_parameter("foaminess", 0.50)
	_water_mat.set_shader_parameter("waterfall_z", -13.2)
	_water_mat.set_shader_parameter("vertical_fall", 0.0)

	_falls_mat = ShaderMaterial.new()
	_falls_mat.shader = wshader
	_falls_mat.set_shader_parameter("vertical_fall", 1.0)

	_foam_mesh = KIT.ring(1.0, 0.022)
	_halo_mesh = KIT.ring(1.0, 0.036)
	_foam_mat = StandardMaterial3D.new()
	_foam_mat.albedo_color = Color("cbe6dd")
	_foam_mat.roughness = 0.72
	_foam_mat.emission_enabled = true
	_foam_mat.emission = Color("b6dfd3")
	_foam_mat.emission_energy_multiplier = 0.10

	_lotus_ring_mat = StandardMaterial3D.new()
	_lotus_ring_mat.albedo_color = Color("ffde70")
	_lotus_ring_mat.roughness = 0.35
	_lotus_ring_mat.emission_enabled = true
	_lotus_ring_mat.emission = Color("ffcb47")
	_lotus_ring_mat.emission_energy_multiplier = 1.25

	if ResourceLoader.exists("res://assets/v2/wildlife/turtle_on_log.glb"):
		_turtle_scene = load("res://assets/v2/wildlife/turtle_on_log.glb")

	for k in 3:
		_pad_meshes.append(_make_pad_mesh(k))

func _build_river_and_banks():
	# Wide calm river surface (no visible world edge!)
	_water_node = KIT.put(self, KIT.flat(Vector2(170, 140)), Vector3(0, 0.0, -14), _water_mat)
	_water_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Warm mossy grassy valley banks framing left, right, and rear hills (split so the upper Reedy River flows naturally between them under Liberty Bridge!)
	var bank_mat := KIT.ground(Color("6d8e46"), Color("5e7e3e"), 0.0, 1.0)
	KIT.put(self, KIT.flat(Vector2(65, 130)), Vector3(-47, 1.55, -18), bank_mat, Vector3(0, 0, -0.05))
	KIT.put(self, KIT.flat(Vector2(65, 130)), Vector3(47, 1.55, -18), bank_mat, Vector3(0, 0, 0.05))
	KIT.put(self, KIT.flat(Vector2(68, 70)), Vector3(-40, 4.4, -48), bank_mat, Vector3(0.05, 0, -0.04))
	KIT.put(self, KIT.flat(Vector2(68, 70)), Vector3(40, 4.4, -48), bank_mat, Vector3(0.05, 0, 0.04))
	KIT.put(self, KIT.flat(Vector2(170, 50)), Vector3(0, 5.4, -76), bank_mat, Vector3(0.06, 0, 0))

	# Stone retaining walls & stepped Falls Park granite ledges on left and right rims
	var stone_a := Color("8b8378")
	var stone_b := Color("766e64")
	var cap_c := Color("a89e8c")
	for sx in [-1.0, 1.0]:
		# Lower mossy river stone terrace along the water
		KIT.put(self, KIT.box(Vector3(6.5, 2.2, 34.0), 0.35), Vector3(sx * 18.2, 0.45, -2.5), stone_b, Vector3(0, sx * 0.06, 0))
		KIT.put(self, KIT.box(Vector3(7.0, 0.35, 34.4), 0.12), Vector3(sx * 18.3, 1.62, -2.5), cap_c, Vector3(0, sx * 0.06, 0))
		# Upper garden wall behind the terrace
		KIT.put(self, KIT.box(Vector3(4.5, 3.0, 38.0), 0.35), Vector3(sx * 22.8, 2.2, -4.5), stone_a, Vector3(0, sx * 0.04, 0))
		KIT.put(self, KIT.box(Vector3(5.0, 0.35, 38.5), 0.12), Vector3(sx * 22.8, 3.8, -4.5), cap_c, Vector3(0, sx * 0.04, 0))

	# Sculpted Piedmont granite boulders along the left, right, and rear shoreline (one MultiMesh for stones + larger hero rocks)
	var rock_mesh := _make_boulder_mesh()
	var hero_rocks := [
		[Vector3(-15.8, 0.2, -9.2), Vector3(2.8, 1.4, 2.4), 0.4],
		[Vector3(-16.5, 0.0, -3.5), Vector3(2.4, 1.1, 2.2), 1.3],
		[Vector3(-16.2, 0.1, 3.8), Vector3(2.6, 1.3, 2.3), 2.1],
		[Vector3(-14.5, -0.1, 9.6), Vector3(2.4, 1.0, 2.1), 0.8],
		[Vector3(15.8, 0.2, -9.0), Vector3(2.9, 1.5, 2.5), 2.5],
		[Vector3(16.6, 0.0, -2.2), Vector3(2.3, 1.1, 2.0), 0.6],
		[Vector3(16.0, 0.1, 4.4), Vector3(2.7, 1.3, 2.4), 1.9],
		[Vector3(14.8, -0.1, 9.8), Vector3(2.3, 1.0, 2.2), 1.1],
		# Granite gorge shelves framing the waterfall (natural rounded boulders, no boxy shelves)
		[Vector3(-12.6, 0.30, -11.4), Vector3(1.65, 1.12, 1.55), 0.7],   # heron perch boulder!
		[Vector3(12.8, 0.25, -11.6), Vector3(1.85, 1.05, 1.65), 1.9],
		[Vector3(-10.8, 0.9, -14.8), Vector3(4.0, 2.3, 3.3), 0.3],
		[Vector3(10.8, 0.9, -14.8), Vector3(4.0, 2.3, 3.3), 2.7],
		[Vector3(-6.7, 1.75, -15.8), Vector3(3.3, 2.75, 2.9), 1.2],
		[Vector3(6.7, 1.75, -15.8), Vector3(3.3, 2.75, 2.9), 1.9],
		[Vector3(-14.8, 2.1, -18.2), Vector3(5.0, 3.4, 4.2), 0.9],
		[Vector3(14.8, 2.1, -18.2), Vector3(5.0, 3.4, 4.2), 2.2],
		# Grounding rocks beneath both Liberty Bridge abutments & along upper riverbanks
		[Vector3(-18.2, 2.4, -20.6), Vector3(4.2, 2.8, 3.6), 0.4],
		[Vector3(18.2, 2.4, -20.6), Vector3(4.2, 2.8, 3.6), 2.1],
		[Vector3(-9.0, 3.1, -21.5), Vector3(4.2, 2.2, 4.4), 0.6],
		[Vector3(9.0, 3.1, -21.5), Vector3(4.2, 2.2, 4.4), 2.3],
		[Vector3(-10.5, 3.3, -28.0), Vector3(5.0, 2.5, 5.2), 1.4],
		[Vector3(10.5, 3.3, -28.0), Vector3(5.0, 2.5, 5.2), 0.9],
		# Wet mossy river boulders tucked into the plunge pool
		[Vector3(-2.6, 0.15, -13.4), Vector3(1.45, 0.95, 1.25), 0.5],
		[Vector3(2.9, 0.12, -13.2), Vector3(1.35, 0.88, 1.20), 2.4],
		# Dark rocky cliff backing cleanly BEHIND the waterfall curtain
		[Vector3(-3.2, 1.5, -18.2), Vector3(3.6, 2.4, 2.6), 0.8],
		[Vector3(0.0, 1.6, -18.5), Vector3(3.8, 2.5, 2.8), 1.6],
		[Vector3(3.2, 1.5, -18.2), Vector3(3.6, 2.4, 2.6), 2.5],
	]
	var rock_mm := MultiMesh.new()
	rock_mm.transform_format = MultiMesh.TRANSFORM_3D
	rock_mm.mesh = rock_mesh
	var small_rocks := 34
	rock_mm.instance_count = hero_rocks.size() + small_rocks
	for i in hero_rocks.size():
		var h: Array = hero_rocks[i]
		rock_mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, h[2]).scaled(h[1]), h[0]))
	var sr := RandomNumberGenerator.new()
	sr.seed = 4109
	for j in small_rocks:
		var side := -1.0 if j % 2 == 0 else 1.0
		var rz := sr.randf_range(-14.0, 13.0)
		var rx := side * sr.randf_range(13.8, 17.8)
		var sc := Vector3(sr.randf_range(0.55, 1.35), sr.randf_range(0.38, 0.85), sr.randf_range(0.55, 1.25))
		rock_mm.set_instance_transform(hero_rocks.size() + j, Transform3D(Basis(Vector3.UP, sr.randf() * TAU).scaled(sc), Vector3(rx, -0.05, rz)))
	var rock_inst := MultiMeshInstance3D.new()
	rock_inst.multimesh = rock_mm
	rock_inst.material_override = KIT.paint()
	add_child(rock_inst)

	# Reeds & cattails tucked along both riverbanks as one MultiMesh
	_build_reeds()

	# Falls Park overlook props, lamps, benches, bunting, trees & watching crowd
	for sx in [-1.0, 1.0]:
		KIT.model(self, "props/bench.glb", Vector3(sx * 16.8, 1.78, -5.2), -sx * PI * 0.5, 1.05)
		KIT.model(self, "props/bench.glb", Vector3(sx * 16.8, 1.78, 2.2), -sx * PI * 0.5, 1.05)
		KIT.model(self, "props/lamp_post_main_st.glb", Vector3(sx * 16.6, 1.78, -9.8), 0.0, 0.95)
		KIT.model(self, "props/lamp_post_main_st.glb", Vector3(sx * 16.6, 1.78, 6.8), 0.0, 0.95)
	KIT.model(self, "props/gazebo.glb", Vector3(-22.5, 3.95, -13.5), 0.35, 1.05)

	# Warm party bunting across the stone terraces
	KIT.bunting(self, Vector3(-16.6, 6.2, -9.8), Vector3(-16.6, 6.2, 6.8), [KIT.HONEY, KIT.TEAL, KIT.PAPER, KIT.RUST], 0.8)
	KIT.bunting(self, Vector3(16.6, 6.2, -9.8), Vector3(16.6, 6.2, 6.8), [KIT.HONEY, KIT.TEAL, KIT.PAPER, KIT.RUST], 0.8)

	# Watching crowd standing cleanly on both flat stone overlooks (zero rock clipping!)
	var watchers := []
	for i in 5:
		watchers.append(Vector3(-16.2, 1.8, -10.4 + i * 3.5))
		watchers.append(Vector3(16.2, 1.8, -10.4 + i * 3.5))
	crowd(watchers, Vector3.ZERO)

	# Leafy riverside canopy (warm greens + golden late-afternoon autumn touches)
	var tr := RandomNumberGenerator.new()
	tr.seed = 2026
	for i in 22:
		var tx := -36.0 + i * 3.4 + tr.randf_range(-0.8, 0.8)
		var tz := -29.0 - tr.randf_range(0.0, 11.0)
		KIT.tree(self, Vector3(tx, 3.4, tz), tr.randf_range(6.4, 10.0), i, i % 3 == 0)
	for sx in [-1.0, 1.0]:
		for i in 7:
			var tz := -19.0 + i * 5.0 + tr.randf_range(-0.9, 0.9)
			KIT.tree(self, Vector3(sx * (20.8 + (i % 2) * 3.0), 3.1 if tz < -11.0 else 2.0, tz), tr.randf_range(5.8, 8.8), i + (2 if sx > 0 else 0), i % 3 == 1)
			KIT.bush(self, Vector3(sx * (17.5 + tr.randf_range(0.2, 1.6)), 1.75, tz + 1.5), tr.randf_range(0.85, 1.3), i, i % 4 == 0)
		KIT.bush(self, Vector3(sx * 9.5, 2.2, -16.8), 1.35, 1 if sx > 0 else 2, sx > 0)
		KIT.bush(self, Vector3(sx * 16.5, 2.8, -19.8), 1.6, 0 if sx > 0 else 3, sx < 0)
		KIT.bush(self, Vector3(sx * 8.4, 3.6, -21.2), 1.5, 2 if sx > 0 else 1, sx > 0)
		KIT.tree(self, Vector3(sx * 18.8, 2.9, -21.2), 6.8, 1 if sx > 0 else 3, sx < 0)

func _build_falls_and_bridge():
	# Upper river channel flowing cleanly under Liberty Bridge to the natural granite waterfall
	KIT.put(self, KIT.flat(Vector2(20, 42)), Vector3(0, 3.35, -37.2), _water_mat).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Natural curved waterfall cascade pouring smoothly over the granite ledge into the pool
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const W_SEGS := 18
	const H_SEGS := 12
	for j in H_SEGS:
		var v0 := float(j) / H_SEGS
		var v1 := float(j + 1) / H_SEGS
		var y0 := lerpf(3.38, -0.35, v0 * v0 * 0.55 + v0 * 0.45)
		var y1 := lerpf(3.38, -0.35, v1 * v1 * 0.55 + v1 * 0.45)
		var z0 := -16.4 + sin(v0 * PI * 0.5) * 3.0
		var z1 := -16.4 + sin(v1 * PI * 0.5) * 3.0
		for i in W_SEGS:
			var u0 := lerpf(-5.6, 5.6, float(i) / W_SEGS)
			var u1 := lerpf(-5.6, 5.6, float(i + 1) / W_SEGS)
			var tuck0 := -pow(maxf(0.0, absf(u0) - 4.0) / 1.6, 2.0) * 0.75
			var tuck1 := -pow(maxf(0.0, absf(u1) - 4.0) / 1.6, 2.0) * 0.75
			var bump0 := sin(u0 * 0.9) * 0.32 + cos(u0 * 1.9) * 0.12 + tuck0
			var bump1 := sin(u1 * 0.9) * 0.32 + cos(u1 * 1.9) * 0.12 + tuck1
			var p00 := Vector3(u0, y0, z0 + bump0)
			var p10 := Vector3(u1, y0, z0 + bump1)
			var p01 := Vector3(u0, y1, z1 + bump0)
			var p11 := Vector3(u1, y1, z1 + bump1)
			var nrm := Vector3(0, 0.35, 0.94).normalized()
			for q in [p00, p10, p11, p00, p11, p01]:
				st.set_normal(nrm)
				st.add_vertex(q)
	st.index()
	var falls := KIT.put(self, st.commit(), Vector3.ZERO, _falls_mat)
	falls.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Iconic Liberty Bridge (lod1 keeps background triangle budget super light for Steam Deck 60 fps!)
	var bridge_path := "landmarks/liberty_bridge_lod1.glb" if ResourceLoader.exists("res://assets/v2/landmarks/liberty_bridge_lod1.glb") else "landmarks/liberty_bridge.glb"
	var bridge := KIT.model(self, bridge_path, Vector3(-1.0, 2.6, -22.0), 0.03, 0.37)
	if bridge:
		for m: MeshInstance3D in bridge.find_children("*", "MeshInstance3D", true, false):
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Soft waterfall plunge-pool spray (small subtle seafoam puffs, 1 MultiMesh)
	_mist = MultiMesh.new()
	_mist.transform_format = MultiMesh.TRANSFORM_3D
	_mist.use_colors = true
	_mist.mesh = KIT.ball(0.18)
	_mist.instance_count = 20
	var mr := RandomNumberGenerator.new()
	mr.seed = 808
	for i in 20:
		_mist_data.append([mr.randf_range(-5.4, 5.4), mr.randf(), mr.randf_range(0.6, 1.1)])
	var mist_mat := StandardMaterial3D.new()
	mist_mat.vertex_color_use_as_albedo = true
	mist_mat.roughness = 0.95
	mist_mat.emission_enabled = true
	mist_mat.emission = Color("d8efe6")
	mist_mat.emission_energy_multiplier = 0.14
	var mist_inst := MultiMeshInstance3D.new()
	mist_inst.multimesh = _mist
	mist_inst.material_override = mist_mat
	mist_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mist_inst.custom_aabb = AABB(Vector3(-12, -2, -20), Vector3(24, 8, 12))
	add_child(mist_inst)

func _build_reeds():
	# One clump mesh of slender reeds + warm brown cattails, placed along the shoreline as 1 MultiMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blades := [
		[Vector2(0.0, 0.0), 1.45, 0.08, true],
		[Vector2(0.16, 0.09), 1.15, -0.14, false],
		[Vector2(-0.15, 0.12), 1.30, 0.16, true],
		[Vector2(0.07, -0.16), 0.95, -0.09, false],
		[Vector2(-0.12, -0.11), 1.10, 0.11, false],
	]
	for bl in blades:
		var base: Vector2 = bl[0]
		var h: float = bl[1]
		var lean: float = bl[2]
		var has_head: bool = bl[3]
		var stalk := KIT.pillar(0.032, h, 0.012, 6)
		var t := Transform3D(Basis.from_euler(Vector3(lean, 0.0, lean * 0.7)), Vector3(base.x, 0.0, base.y))
		KIT._lump(st, stalk, t, Color("3c6936"), Color("6c9a45"))
		if has_head:
			var head := KIT.pillar(0.055, 0.28, 0.048, 8)
			var ht := Transform3D(Basis.from_euler(Vector3(lean, 0.0, lean * 0.7)), Vector3(base.x + lean * h * 0.72, h * 0.74, base.y - lean * h * 0.72))
			KIT._lump(st, head, ht, Color("5a3622"), Color("784b30"))
	var reed_mesh := st.commit()
	var spots := []
	var rr := RandomNumberGenerator.new()
	rr.seed = 7731
	for sx: float in [-1.0, 1.0]:
		for i in 16:
			var rz := lerpf(-12.2, 11.2, float(i) / 15.0) + rr.randf_range(-0.35, 0.35)
			var rx: float = sx * rr.randf_range(13.5, 14.8)
			spots.append([Vector3(rx, -0.12, rz), rr.randf() * TAU, rr.randf_range(0.95, 1.45)])
	for sx: float in [-1.0, 1.0]:
		for i in 4:
			var rx: float = sx * lerpf(6.8, 12.2, float(i) / 3.0)
			spots.append([Vector3(rx, -0.10, -13.1 + rr.randf_range(-0.5, 0.4)), rr.randf() * TAU, rr.randf_range(1.0, 1.35)])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = reed_mesh
	mm.instance_count = spots.size()
	for i in spots.size():
		var sp: Array = spots[i]
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, sp[1]).scaled(Vector3.ONE * sp[2]), sp[0]))
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.material_override = KIT.paint()
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)

func _build_pads():
	var pr := RandomNumberGenerator.new()
	pr.seed = 31415
	for i in PAD_SPECS.size():
		var sp: Array = PAD_SPECS[i]
		var base := Vector3(sp[0], PAD_FLOAT_Y, sp[1])
		var r: float = sp[2]
		var ring: int = sp[3]
		var body := AnimatableBody3D.new()
		body.name = "Pad%d" % i
		body.sync_to_physics = true
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = base
		add_child(body)

		# Thick cylinder collider whose TOP sits cleanly at local y = 0.0 so nobody ever clips through!
		var col := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = r * 0.96
		cyl.height = PAD_TOP_THICK
		col.shape = cyl
		col.position.y = -PAD_TOP_THICK * 0.5
		body.add_child(col)

		# Visual holder (receives gentle tilt & shiver while physics body stays level and rock-solid)
		var vis := Node3D.new()
		body.add_child(vis)
		var variant := i % 3
		var yaw := pr.randf() * TAU
		var tint: Color = [Color("f6fff0"), Color("edf8e5"), Color("f3f9e0")][variant]
		var own_node := KIT.own(vis, "lily_%d" % (variant + 1), Vector3.ZERO, yaw, r / 2.4, tint)
		var tint_meshes := []
		if own_node != null:
			# Astra's lily_1..3.glb have their flat standing surface authored at local y = 0.0 (lip curls up to +0.08..0.14)
			for m: MeshInstance3D in own_node.find_children("*", "MeshInstance3D", true, false):
				tint_meshes.append(m)
		else:
			var mesh_inst := KIT.put(vis, _pad_meshes[variant], Vector3.ZERO, KIT.paint(), Vector3(0, yaw, 0))
			mesh_inst.scale = Vector3(r, 1.0, r)
			mesh_inst.set_instance_shader_parameter("tint", tint)
			tint_meshes.append(mesh_inst)

		# Water foam ring where the pad touches the river (delicate seafoam ripple)
		var foam := MeshInstance3D.new()
		foam.mesh = _foam_mesh
		foam.material_override = _foam_mat
		foam.position = Vector3(base.x, 0.015, base.z)
		foam.scale = Vector3(r * 1.04, 0.16, r * 1.04)
		foam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(foam)

		# Golden lotus indicator halo (visible only when the glowing lotus is on this pad)
		var halo := MeshInstance3D.new()
		halo.mesh = _halo_mesh
		halo.material_override = _lotus_ring_mat
		halo.position = Vector3(0, 0.07, 0)
		halo.scale = Vector3(r * 0.94, 0.25, r * 0.94)
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halo.visible = false
		vis.add_child(halo)

		pads.append({
			"idx": i,
			"base": base,
			"pos": base,
			"r": r,
			"ring": ring,
			"orbit_r": Vector2(base.x, base.z).length(),
			"orbit_a0": atan2(base.z, base.x),
			"phase": pr.randf() * TAU,
			"body": body,
			"col": col,
			"vis": vis,
			"foam": foam,
			"halo": halo,
			"meshes": tint_meshes,
			"base_tint": tint,
			"stress": 0.0,
			"sunk": false,
			"sunk_t": 0.0,
			"sink_y": 0.0,
			"dip_y": 0.0,
			"dip_v": 0.0,
			"tilt": Vector2.ZERO,      # (pitch_x, roll_z)
			"tilt_v": Vector2.ZERO,
			"drifting": false,
			"drift_t": 0.0,
			"drift_off": Vector2.ZERO,
			"gone": false,
			"occ": 0,
			"empty_t": 0.0,
		})

func _make_pad_mesh(variant: int) -> ArrayMesh:
	# Chunky, hand-crafted notched lily pad with upturned lip, subtle radial veins, and darker underside
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGS := 30
	var notch_half := 0.22 + variant * 0.03
	var c_top: Color = [Color("4f8c47"), Color("5a964d"), Color("48844c")][variant]
	var c_vein: Color = c_top.lightened(0.22)
	var c_rim: Color = c_top.lightened(0.10)
	var c_under := Color("2f5732")
	var c_center: Color = c_top.darkened(0.08)

	var top_h := func(rad: float, ang: float) -> float:
		var rim_curl := pow(maxf(0.0, (rad - 0.76) / 0.24), 2.0) * 0.085
		var dome := (1.0 - rad * rad) * 0.035
		var wave := sin(ang * (5.0 + variant)) * 0.012 * rad
		return dome + rim_curl + wave - 0.04

	var bot_h := -0.14
	var rads := [0.0, 0.38, 0.76, 0.96, 1.0]
	var ring_pts := []
	for k in rads.size():
		var row := []
		var rr: float = rads[k]
		for i in SEGS + 1:
			var t := float(i) / SEGS
			var a := lerpf(notch_half, TAU - notch_half, t)
			var organic := 1.0 + sin(a * 3.0 + variant * 2.1) * 0.025 + cos(a * 5.0 - variant) * 0.015
			var r_act := rr * organic
			row.append(Vector3(cos(a) * r_act, top_h.call(rr, a), sin(a) * r_act))
		ring_pts.append(row)

	# Top surface rings (with subtle lighter radial veins every few wedges)
	for k in range(0, rads.size() - 1):
		for i in SEGS:
			var p00: Vector3 = ring_pts[k][i]
			var p10: Vector3 = ring_pts[k][i + 1]
			var p01: Vector3 = ring_pts[k + 1][i]
			var p11: Vector3 = ring_pts[k + 1][i + 1]
			var is_vein := (i % 5 == 2) and k >= 1 and k <= 2
			var col_in: Color = c_center if k == 0 else (c_vein if is_vein else c_top)
			var col_out: Color = c_rim if k == rads.size() - 2 else (c_vein if is_vein else c_top)
			var nrm := (p10 - p00).cross(p01 - p00).normalized()
			if nrm.y < 0: nrm = -nrm
			for q in [[p00, col_in], [p10, col_in], [p11, col_out], [p00, col_in], [p11, col_out], [p01, col_out]]:
				st.set_color(Color(q[1].r, q[1].g, q[1].b, 0.75))  # alpha 0.75 accepts instance tint!
				st.set_normal(nrm)
				st.add_vertex(q[0])

	# Thick rounded outer rim & underside
	var outer: Array = ring_pts[rads.size() - 1]
	for i in SEGS:
		var t0: Vector3 = outer[i]
		var t1: Vector3 = outer[i + 1]
		var b0 := Vector3(t0.x * 0.92, bot_h, t0.z * 0.92)
		var b1 := Vector3(t1.x * 0.92, bot_h, t1.z * 0.92)
		var nrm := Vector3((t0.x + t1.x) * 0.5, -0.2, (t0.z + t1.z) * 0.5).normalized()
		for q in [t0, b1, t1, t0, b0, b1]:
			st.set_color(Color(c_under.r, c_under.g, c_under.b, 0.75))
			st.set_normal(nrm)
			st.add_vertex(q)
		# Bottom cap
		for q in [Vector3(0, bot_h, 0), b1, b0]:
			st.set_color(Color(c_under.r, c_under.g, c_under.b, 0.75))
			st.set_normal(Vector3.DOWN)
			st.add_vertex(q)

	# Close the two notch walls cleanly
	for edge_idx in [0, SEGS]:
		var dir_sign := 1.0 if edge_idx == 0 else -1.0
		for k in range(0, rads.size() - 1):
			var t0: Vector3 = ring_pts[k][edge_idx]
			var t1: Vector3 = ring_pts[k + 1][edge_idx]
			var b0 := Vector3(t0.x * 0.92, bot_h, t0.z * 0.92)
			var b1 := Vector3(t1.x * 0.92, bot_h, t1.z * 0.92)
			var nrm := Vector3(0, 0, -dir_sign)
			var tris := [t0, t1, b1, t0, b1, b0] if edge_idx == 0 else [t0, b1, t1, t0, b0, b1]
			for q in tris:
				st.set_color(Color(c_under.r, c_under.g, c_under.b, 0.75))
				st.set_normal(nrm)
				st.add_vertex(q)

	st.index()
	return st.commit()

func _make_boulder_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base := KIT.ball(1.0)
	var a := base.surface_get_arrays(0)
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idxs: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var low := Color("5a544c")
	var mid := Color("8b8276")
	var moss := Color("637c46")
	var warped := PackedVector3Array()
	warped.resize(verts.size())
	for i in verts.size():
		var v := verts[i]
		var n := sin(v.x * 3.1 + v.z * 2.3) * 0.14 + cos(v.y * 2.8 - v.x * 2.5) * 0.11
		var p := v * (1.0 + n)
		if p.y > 0.35: p.y = 0.35 + (p.y - 0.35) * 0.55
		warped[i] = p
	st.set_smooth_group(0)
	for i in range(0, idxs.size(), 3):
		var v0 := warped[idxs[i]]
		var v1 := warped[idxs[i + 1]]
		var v2 := warped[idxs[i + 2]]
		var fn := (v2 - v0).cross(v1 - v0).normalized()
		for v in [v0, v1, v2]:
			var h := clampf((v.y + 0.8) / 1.5, 0.0, 1.0)
			var col := low.lerp(mid, h)
			if fn.y > 0.58 and v.y > 0.15:
				col = col.lerp(moss, clampf((fn.y - 0.58) * 2.2, 0.0, 0.65))
			st.set_color(col)
			st.add_vertex(v)
	st.index()
	st.generate_normals()
	return st.commit()

func _build_lotus():
	_lotus_node = Node3D.new()
	_lotus_node.visible = false
	add_child(_lotus_node)

	# Glowing golden lotus heart (alpha 0.25 -> glows warmly in paint.gdshader!)
	var heart_st := SurfaceTool.new()
	heart_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hb := KIT.ball(0.28)
	var ha := hb.surface_get_arrays(0)
	var hv: PackedVector3Array = ha[Mesh.ARRAY_VERTEX]
	var hn: PackedVector3Array = ha[Mesh.ARRAY_NORMAL]
	for idx in ha[Mesh.ARRAY_INDEX]:
		heart_st.set_color(Color(1.0, 0.84, 0.32, 0.25))
		heart_st.set_normal(hn[idx])
		heart_st.add_vertex(hv[idx] * Vector3(1.0, 0.72, 1.0) + Vector3(0, 0.22, 0))
	KIT.put(_lotus_node, heart_st.commit(), Vector3.ZERO, KIT.paint()).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Petal mesh: soft rounded spoon-shaped pink/cream lotus petal
	var petal_mesh := _make_petal_mesh()
	for layer in 2:
		var count := 8 if layer == 0 else 6
		var radius := 0.22 if layer == 0 else 0.14
		var sc := Vector3(0.46, 0.72, 0.54) if layer == 0 else Vector3(0.36, 0.56, 0.42)
		for i in count:
			var ang := TAU * float(i) / count + (0.35 if layer == 1 else 0.0)
			var piv := Node3D.new()
			piv.rotation.y = ang
			piv.position = Vector3(0, 0.05 + layer * 0.05, 0)
			_lotus_node.add_child(piv)
			var m := KIT.put(piv, petal_mesh, Vector3(0, 0, -radius), KIT.paint())
			m.scale = sc
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_lotus_petals.append([piv, layer])

	# 6 magical floating golden pollen motes orbiting above the lotus
	var mote_mesh := KIT.ball(0.055)
	for i in 6:
		var m := KIT.put(_lotus_node, mote_mesh, Vector3.ZERO, _lotus_ring_mat)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_lotus_motes.append(m)

func _make_petal_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var b := KIT.ball(1.0)
	var a := b.surface_get_arrays(0)
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var nrms: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var c_base := Color(0.95, 0.32, 0.55, 0.25)   # rich glowing rosy-magenta lotus base
	var c_tip := Color(1.0, 0.82, 0.86, 0.25)     # warm blush-cream tip
	for idx in a[Mesh.ARRAY_INDEX]:
		var v := verts[idx]
		var y01 := clampf((v.y + 1.0) * 0.5, 0.0, 1.0)
		var width := sin(y01 * PI) * (1.0 - y01 * 0.25)
		var p := Vector3(v.x * width * 0.55, y01 * 1.15, v.z * 0.14 - sin(y01 * PI) * 0.16)
		st.set_color(c_base.lerp(c_tip, y01))
		st.set_normal(nrms[idx])
		st.add_vertex(p)
	st.index()
	return st.commit()

func _build_hazards():
	# Big chunky Reedy River fish (golden-copper carp/trout) that leaps over pads in the last 30 s
	_fish_node = Node3D.new()
	_fish_node.visible = false
	_fish_node.scale = Vector3.ONE * 1.35
	add_child(_fish_node)
	var fish_mesh := _make_fish_mesh()
	KIT.put(_fish_node, fish_mesh, Vector3.ZERO, KIT.paint())

	# Telegraph splash ring on the water before the fish leaps
	_tele_ring = MeshInstance3D.new()
	_tele_ring.mesh = KIT.ring(1.0, 0.11)
	_tele_ring.material_override = _lotus_ring_mat
	_tele_ring.scale = Vector3(1.5, 0.3, 1.5)
	_tele_ring.visible = false
	_tele_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_tele_ring)

	# Great Blue Heron perched on a river boulder at the rim; takes off and swoops over pads in the finale!
	_heron_node = KIT.model(self, "wildlife/great_blue_heron.glb", _heron_home, 0.75, 1.35)
	if _heron_node:
		var aps := _heron_node.find_children("*", "AnimationPlayer", true, false)
		if not aps.is_empty():
			_heron_anim = aps[0]
			for nm in _heron_anim.get_animation_list():
				_heron_anim.get_animation(nm).loop_mode = Animation.LOOP_LINEAR
			if _heron_anim.has_animation("stand"):
				_heron_anim.play("stand")

func _make_fish_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Plump unified Reedy River golden carp facing -Z (nose at z = -1.0, tail stem at z = +0.98)
	var body_prof := [
		Vector2(0.0, 0.0), Vector2(0.20, 0.18), Vector2(0.35, 0.48),
		Vector2(0.43, 0.88), Vector2(0.37, 1.32), Vector2(0.21, 1.70), Vector2(0.08, 1.98), Vector2(0.0, 2.02)
	]
	var body_m := KIT.lathe(body_prof, 18)
	# +PI/2 around +X maps lathe +Y to +Z, so nose is at z = -1.0 and tail is at z = +1.02!
	var t_body := Transform3D(Basis(Vector3.RIGHT, PI * 0.5).scaled(Vector3(0.72, 1.12, 1.0)), Vector3(0, 0, -1.0))
	KIT._lump(st, body_m, t_body, Color("f4d898"), Color("cf662e"))

	# Sculpted forked caudal tail fin cleanly embedded into the tail stem (z = +0.86 .. +1.52)
	var fin_a := Color("df7438")
	var fin_b := Color("f8cc72")
	var add_fin := func(p0: Vector3, p1: Vector3, p2: Vector3, c0: Color, c1: Color):
		var n := (p1 - p0).cross(p2 - p0).normalized()
		for tri in [[p0, p1, p2, n], [p0, p2, p1, -n]]:
			for idx in 3:
				st.set_color(c0 if idx == 0 else c1)
				st.set_normal(tri[3])
				st.add_vertex(tri[idx])
	var t_root := Vector3(0, 0.0, 0.84)
	var t_up := Vector3(0, 0.50, 1.50)
	var t_mid := Vector3(0, 0.0, 1.24)
	var t_dn := Vector3(0, -0.46, 1.48)
	for sx: float in [-0.025, 0.025]:
		var o := Vector3(sx, 0, 0)
		add_fin.call(t_root + o, t_up + o, t_mid + o, fin_a, fin_b)
		add_fin.call(t_root + o, t_mid + o, t_dn + o, fin_a, fin_b)

	# Sculpted dorsal fin embedded cleanly into the fish's back (z = -0.32 .. +0.44)
	var d0 := Vector3(0, 0.34, -0.30)
	var d1 := Vector3(0, 0.72, 0.04)
	var d2 := Vector3(0, 0.56, 0.44)
	var d3 := Vector3(0, 0.24, 0.42)
	for sx: float in [-0.02, 0.02]:
		var o := Vector3(sx, 0, 0)
		add_fin.call(d0 + o, d1 + o, d2 + o, fin_a, fin_b)
		add_fin.call(d0 + o, d2 + o, d3 + o, fin_a, fin_b)

	# Cute pectoral side fins tucked into the sides
	for sx: float in [-1.0, 1.0]:
		var f0 := Vector3(sx * 0.22, -0.14, -0.34)
		var f1 := Vector3(sx * 0.56, -0.28, -0.02)
		var f2 := Vector3(sx * 0.24, -0.22, 0.06)
		add_fin.call(f0, f1, f2, fin_a, fin_b)

	# Bright expressive eyes embedded right on the head sides (z = -0.60)
	for sx: float in [-1.0, 1.0]:
		KIT._lump(st, KIT.ball(0.082), Transform3D(Basis(), Vector3(sx * 0.20, 0.10, -0.60)), KIT.PAPER, KIT.PAPER)
		KIT._lump(st, KIT.ball(0.048), Transform3D(Basis(), Vector3(sx * 0.25, 0.11, -0.63)), KIT.INK, KIT.INK)
	return st.commit()

func _build_ambient_wildlife():
	# Calm mallard ducks floating quietly in the sheltered eddies near the rim
	var m_path := "wildlife/mallard_lod1.glb" if ResourceLoader.exists("res://assets/v2/wildlife/mallard_lod1.glb") else "wildlife/mallard.glb"
	var h_path := "wildlife/mallard_hen_lod1.glb" if ResourceLoader.exists("res://assets/v2/wildlife/mallard_hen_lod1.glb") else "wildlife/mallard_hen.glb"
	for d_info in [
		[Vector3(-13.8, -0.02, -12.0), 0.8, m_path],
		[Vector3(-12.5, -0.02, -11.2), 1.4, h_path],
		[Vector3(13.6, -0.02, -11.5), -0.9, m_path],
	]:
		var duck := KIT.model(self, d_info[2], d_info[0], d_info[1], 1.2)
		if duck:
			var aps := duck.find_children("*", "AnimationPlayer", true, false)
			if not aps.is_empty() and aps[0].has_animation("float"):
				aps[0].get_animation("float").loop_mode = Animation.LOOP_LINEAR
				aps[0].play("float")
			_ducks.append([duck, d_info[0], d_info[1]])

	# Graceful teal-and-gold dragonflies hovering mostly along the shoreline reeds and edges (1 MultiMesh)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	KIT._lump(st, KIT.box(Vector3(0.04, 0.04, 0.36), 0.018), Transform3D(), Color("1f7a8c"), Color("58c8c0"))
	KIT._lump(st, KIT.box(Vector3(0.32, 0.012, 0.06), 0.005), Transform3D(Basis.from_euler(Vector3(0, 0.22, 0.12)), Vector3(-0.02, 0.025, -0.04)), Color("e8d9a8"), Color("f8ecc8"))
	KIT._lump(st, KIT.box(Vector3(0.24, 0.012, 0.05), 0.005), Transform3D(Basis.from_euler(Vector3(0, -0.18, -0.10)), Vector3(0.02, 0.02, 0.05)), Color("e8d9a8"), Color("f8ecc8"))
	_dragonflies = MultiMesh.new()
	_dragonflies.transform_format = MultiMesh.TRANSFORM_3D
	_dragonflies.mesh = st.commit()
	_dragonflies.instance_count = 8
	var dr := RandomNumberGenerator.new()
	dr.seed = 9021
	for i in 8:
		var side := -1.0 if i % 2 == 0 else 1.0
		_df_data.append([
			Vector3(side * dr.randf_range(9.5, 14.2), dr.randf_range(0.95, 2.3), dr.randf_range(-10.5, 7.5)),
			dr.randf_range(1.6, 3.2),
			dr.randf_range(0.7, 1.35),
			dr.randf() * TAU,
		])
	var df_inst := MultiMeshInstance3D.new()
	df_inst.multimesh = _dragonflies
	df_inst.material_override = KIT.paint()
	df_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	df_inst.custom_aabb = AABB(Vector3(-25, -2, -25), Vector3(50, 12, 50))
	add_child(df_inst)

func start():
	_lotus_timer = 1.6

# ---- Controls: stick = run, A = hop, X = shoulder bump
func steer(s, a, dt: float):
	var ws: Dictionary = _water_state[s.id]
	var bm: Dictionary = _bump[s.id]
	bm.cd = maxf(0.0, bm.cd - dt)

	if ws.mode != "":
		# Swimming or being lifted by the turtle-on-log: ignore walk/bump input
		a.safe = maxf(a.safe, 0.1)
		return

	var dir := world_dir(s.move)
	if bm.dur > 0.0:
		bm.dur = maxf(0.0, bm.dur - dt)
		var k := clampf(bm.dur / BUMP_DUR, 0.25, 1.0)
		var spd := BUMP_SPEED * (1.16 if bm.air else 1.0) * k
		a.shove_v = bm.dir * spd
		a.look_at_dir = bm.dir
		a.walk(Vector3.ZERO, dt)
		if bm.dur <= 0.0:
			a.look_at_dir = Vector3.ZERO
			a.reach("hand_r")
			a.reach("hand_l")
		return

	if s.hit("a"): a.jump()
	if s.let("a"): a.cut_jump()

	if s.hit("x") and bm.cd <= 0.0 and a.able():
		var bdir: Vector3 = dir.normalized() if dir.length() > 0.25 else a.forward()
		bdir.y = 0.0
		if bdir.length_squared() < 0.01: bdir = Vector3.FORWARD
		else: bdir = bdir.normalized()
		var in_air: bool = not a.grounded()
		bm.dur = BUMP_DUR
		bm.cd = BUMP_CD
		bm.dir = bdir
		bm.air = in_air
		bm.hit = []
		a.look_at_dir = bdir
		a.shove_v = bdir * (BUMP_SPEED * (1.16 if in_air else 1.0))
		if in_air:
			a.velocity.y = maxf(a.velocity.y, 2.2)
		# Shoulder-check pose
		a.reach("hand_r", Vector3(-0.34, 1.15, -0.45))
		a.reach("hand_l", Vector3(0.32, 0.95, 0.18))
		sound("whoosh", a.global_position, -6.0, 1.24 if in_air else 1.0)
		puff(a.global_position + Vector3.UP * 0.25, 6)
		if in_air:
			burst(a.global_position + Vector3.UP * 0.9, KIT.GOLD, 8, 4.5)
		s.rumble(0.22, 0.35 if in_air else 0.22, 0.09)
		a.walk(Vector3.ZERO, dt)
		return

	a.walk(dir, dt)

# ---- 60 Hz Rules
func tick(dt: float):
	# Last 30 seconds: High Water!
	if not _finale and clock <= FINALE_AT:
		_trigger_finale()

	if _finale:
		_finale_t += dt
		water_y = move_toward(water_y, HIGH_WATER_Y, dt * 0.14)
		var orbit_ramp := clampf((_finale_t - 1.35) / 1.4, 0.0, 1.0)
		_orbit_angle += dt * 0.28 * orbit_ramp
		_tick_hazards(dt)

	_tick_bumps()
	_tick_water_and_rescues(dt)
	_tick_pads(dt)
	_tick_lotus(dt)

func _trigger_finale():
	_finale = true
	banner("High water!", KIT.GOLD, 1.6)
	sound("last")
	cheer_crowd(2.8)
	_water_mat.set_shader_parameter("flow", Vector2(0.0, 1.15))
	_water_mat.set_shader_parameter("foaminess", 0.78)
	for p in pads:
		if p.ring == 2:
			p.drifting = true
			p.drift_t = 0.0

func _tick_bumps():
	for s in seats:
		var bm: Dictionary = _bump[s.id]
		if bm.dur <= 0.0: continue
		var a = av[s.id]
		if _water_state[s.id].mode != "" or a.out: continue
		for q in others(s):
			if q.id in bm.hit: continue
			if _water_state[q.id].mode != "": continue
			var qa = av[q.id]
			var d: Vector3 = qa.global_position - a.global_position
			var flat := Vector3(d.x, 0.0, d.z)
			if flat.length() > BUMP_HIT_R or absf(d.y) > 1.55: continue
			bm.hit.append(q.id)
			var qbm: Dictionary = _bump[q.id]
			var hit_dir: Vector3 = (flat.normalized() * 0.65 + bm.dir * 0.35).normalized()
			if qbm.dur > 0.0:
				# Simultaneous shoulder clash!
				bm.dur = 0.0; qbm.dur = 0.0
				a.shove_v = -hit_dir * 7.5
				qa.shove_v = hit_dir * 7.5
				a.look_at_dir = Vector3.ZERO; qa.look_at_dir = Vector3.ZERO
				a.reach("hand_r"); a.reach("hand_l"); qa.reach("hand_r"); qa.reach("hand_l")
				sound("clang", (a.global_position + qa.global_position) * 0.5, -2.0)
				burst((a.global_position + qa.global_position) * 0.5 + Vector3.UP, KIT.GOLD, 14, 6.0)
				shake(0.16)
				break

			var kb := 15.8 if bm.air else 12.2
			var up := 6.8 if bm.air else 5.2
			if qa.bonk(hit_dir * kb, up, 0.42):
				_last_hit[q.id] = [s.id, time]
				# Small self-recoil & end dash cleanly
				bm.dur = 0.0
				a.look_at_dir = Vector3.ZERO
				a.reach("hand_r"); a.reach("hand_l")
				a.shove_v = -hit_dir * 3.0
				sound("pow" if bm.air else "bonk", qa.global_position, 0.0 if bm.air else -2.0)
				burst(qa.global_position + Vector3.UP * 1.0, KIT.GOLD if bm.air else KIT.PAPER, 16 if bm.air else 11, 7.2 if bm.air else 5.2)
				shake(0.24 if bm.air else 0.14)
				s.rumble(0.3, 0.65 if bm.air else 0.42, 0.14)
				if bm.air:
					pop("POW!", qa.global_position + Vector3.UP * 2.2, KIT.GOLD, 64)
				break

func _tick_water_and_rescues(dt: float):
	for s in seats:
		var a = av[s.id]
		var ws: Dictionary = _water_state[s.id]
		if ws.mode == "":
			if a.global_position.y < water_y - 0.36:
				_enter_water(s, a, ws)
		elif ws.mode == "swim":
			ws.t += dt
			# Bob & paddle lightly in the river toward the center
			var to_mid := Vector3(-a.position.x, 0, -a.position.z)
			if to_mid.length() > 0.2:
				to_mid = to_mid.normalized()
				a.facing = lerp_angle(a.facing, atan2(-to_mid.x, -to_mid.z), 1.0 - exp(-6.0 * dt))
				a.position += to_mid * 0.9 * dt
			a.position.y = water_y - 0.62 + sin(time * 9.0 + s.id) * 0.08
			a.clip = "swim"
			if fmod(ws.t, 0.28) < dt:
				puff(Vector3(a.position.x, water_y + 0.05, a.position.z), 3)
			if ws.t >= SWIM_SECS:
				_begin_lift(s, a, ws)
		elif ws.mode == "lift":
			ws.t += dt
			var k := clampf(ws.t / LIFT_SECS, 0.0, 1.0)
			# Track the target pad even if it is rotating!
			var dest_pad: Dictionary = pads[ws.pad]
			if dest_pad.sunk or dest_pad.gone:
				ws.pad = _best_rescue_pad(ws.from)
				dest_pad = pads[ws.pad]
			var dest: Vector3 = dest_pad.pos + Vector3(0, 0.08, 0)
			var p: Vector3 = ws.from.lerp(dest, _smooth(k))
			var arc := sin(k * PI) * 2.4
			p.y = lerpf(ws.from.y, dest.y, k) + arc
			a.position = p + Vector3.UP * 0.35 * (1.0 - k * 0.5)
			a.facing = lerp_angle(a.facing, ws.yaw, 1.0 - exp(-8.0 * dt))
			if is_instance_valid(ws.turtle):
				ws.turtle.position = Vector3(p.x, p.y - 0.28, p.z)
				ws.turtle.rotation.y = ws.yaw + PI * 0.5
				ws.turtle.rotation.z = sin(k * PI) * 0.25
			if k >= 1.0:
				_finish_lift(s, a, ws, dest)

func _enter_water(s, a, ws: Dictionary):
	ws.mode = "swim"
	ws.t = 0.0
	var bm: Dictionary = _bump[s.id]
	bm.dur = 0.0
	a.look_at_dir = Vector3.ZERO
	a.reach("hand_r"); a.reach("hand_l")
	a.frozen = true
	a.floored = 0.0
	a.dazed = 0.0
	a.velocity = Vector3.ZERO
	a.shove_v = Vector3.ZERO
	a.clip = "swim"
	_lotus_hold[s.id] = 0.0

	var sp_at := Vector3(a.global_position.x, water_y + 0.08, a.global_position.z)
	splash(sp_at, 26)
	sound("splash", sp_at, 0.0)
	shake(0.14)
	s.rumble(0.35, 0.55, 0.2)

	# Scoring: +2 to whoever bumped them in the last 3 s, otherwise -1 for falling in alone
	var hit: Array = _last_hit[s.id]
	if hit[0] >= 0 and (time - float(hit[1])) <= BUMP_CREDIT_SECS:
		var attacker = null
		for q in seats:
			if q.id == hit[0]: attacker = q; break
		if attacker != null and attacker != s:
			give(attacker, 2)
			sound("coin", av[attacker.id].global_position, -2.0)
			cheer_crowd(1.4)
	else:
		give(s, -1, sp_at + Vector3.UP * 2.85)
		sound("fall", sp_at, -3.0)
	_last_hit[s.id] = [-1, -99.0]

func _begin_lift(s, a, ws: Dictionary):
	ws.mode = "lift"
	ws.t = 0.0
	ws.pad = _best_rescue_pad(a.position)
	ws.from = Vector3(a.position.x, water_y - 0.15, a.position.z)
	var dest: Vector3 = pads[ws.pad].pos
	ws.yaw = atan2(-(dest.x - ws.from.x), -(dest.z - ws.from.z))
	a.clip = "sit"
	var turtle: Node3D = null
	if _turtle_scene:
		turtle = _turtle_scene.instantiate()
		for c in turtle.find_children("*", "CollisionObject3D", true, false): c.free()
		turtle.position = ws.from + Vector3.DOWN * 0.2
		turtle.rotation.y = ws.yaw + PI * 0.5
		turtle.scale = Vector3.ONE * 2.25
		add_child(turtle)
	else:
		turtle = KIT.put(self, KIT.box(Vector3(1.5, 0.36, 0.72), 0.16), ws.from, Color("7e5a3b"))
	ws.turtle = turtle
	splash(ws.from + Vector3.UP * 0.2, 12)
	sound("pop", ws.from, -2.0, 0.9)

func _finish_lift(s, a, ws: Dictionary, dest: Vector3):
	ws.mode = ""
	ws.t = 0.0
	if is_instance_valid(ws.turtle):
		ws.turtle.queue_free()
	ws.turtle = null
	a.frozen = false
	a.clip = ""
	a.place(dest, atan2(dest.x, dest.z))
	a.safe = SAFE_AFTER_RESCUE
	sound("land", dest, -4.0)
	puff(dest, 7)

func _best_rescue_pad(from: Vector3) -> int:
	var best := 0
	var best_score := -1e9
	for p in pads:
		if p.sunk or p.gone: continue
		if p.drifting and p.drift_t > 1.5: continue
		# Prefer active inner pads with low stress and few guests
		var sc: float = 20.0 - float(p.occ) * 8.0 - float(p.stress) * 12.0 - p.pos.distance_to(from) * 0.35
		if p.ring <= 1: sc += 5.0
		if sc > best_score:
			best_score = sc
			best = p.idx
	return best

func _tick_pads(dt: float):
	# 1. Detect which pad each standing guest is on & accumulate weight / tilt torque
	var occ_list := []
	occ_list.resize(pads.size())
	for i in pads.size(): occ_list[i] = []
	for s in seats:
		_on_pad[s.id] = -1
		if _water_state[s.id].mode != "": continue
		var a = av[s.id]
		if a.out: continue
		var best_p := -1
		var best_d := 1e9
		for p in pads:
			if p.sunk or p.gone: continue
			var dx: float = a.position.x - p.pos.x
			var dz: float = a.position.z - p.pos.z
			var dist := sqrt(dx * dx + dz * dz)
			if dist <= p.r + 0.35 and absf(a.position.y - p.pos.y) < 0.65 and a.is_on_floor():
				if dist < best_d:
					best_d = dist
					best_p = p.idx
		if best_p >= 0:
			_on_pad[s.id] = best_p
			occ_list[best_p].append(s.id)

	# Safeguard: keep at least 3 non-drifted pads above water
	var active_count := 0
	for p in pads:
		if not p.sunk and not p.gone and not (p.drifting and p.drift_t > 3.5):
			active_count += 1

	# 2. Update every pad's position, bob, tilt, stress, sinking & drifting
	for p in pads:
		var occ: Array = occ_list[p.idx]
		var prev_occ: int = p.occ
		p.occ = occ.size()
		if p.occ > prev_occ and not p.sunk:
			p.dip_v -= 0.85 * (p.occ - prev_occ)  # springy dip when someone lands!

		# Horizontal target position (idle vs orbiting inner ring vs drifting outer ring)
		var tx: float = p.base.x
		var tz: float = p.base.z
		if _finale and p.ring == 1:
			var ang: float = p.orbit_a0 + _orbit_angle
			tx = cos(ang) * p.orbit_r
			tz = sin(ang) * p.orbit_r
		elif p.drifting:
			p.drift_t += dt
			# Drift cleanly OUTWARD right away so orbiting inner pads never intersect outer pads!
			var out_dir := Vector2(p.base.x, p.base.z).normalized()
			var drift_vec := out_dir
			if p.base.z >= 2.0:
				drift_vec = (out_dir * 0.78 + Vector2(0.0, 0.62)).normalized()
			elif p.base.z <= -2.0:
				drift_vec = (out_dir * 0.92 + Vector2(signf(p.base.x) * 0.35 if absf(p.base.x) > 0.5 else 0.55, -0.25)).normalized()
			else:
				drift_vec = (out_dir * 0.90 + Vector2(0.0, 0.35)).normalized()
			var drift_spd := lerpf(0.9, 2.7, clampf(p.drift_t / 2.2, 0.0, 1.0))
			p.drift_off += drift_vec * drift_spd * dt
			tx = p.base.x + p.drift_off.x + sin(p.drift_t * 2.1 + p.phase) * 0.12
			tz = p.base.z + p.drift_off.y
			# Submerge smoothly before touching the stone riverbanks or waterfall rocks!
			if tz > 13.5 or tz < -11.4 or absf(tx) > 12.6:
				p.gone = true

		# Stress & anti-camping sink state
		if p.gone:
			p.sink_y = move_toward(p.sink_y, -1.6, dt * 1.4)
			p.col.disabled = true
		elif p.sunk:
			p.sunk_t += dt
			if p.sunk_t < 4.5:
				p.sink_y = move_toward(p.sink_y, -1.15, dt * 2.0)
				if p.sink_y < -0.45: p.col.disabled = true
			else:
				p.sink_y = move_toward(p.sink_y, 0.0, dt * 1.35)
				if p.sink_y > -0.35: p.col.disabled = false
				if p.sink_y >= -0.01:
					p.sunk = false
					p.sunk_t = 0.0
					p.stress = 0.0
					p.col.disabled = false
					sound("pop", p.pos, -10.0, 1.15)
					puff(p.pos + Vector3.UP * 0.05, 5)
		else:
			p.col.disabled = false
			if p.occ == 0:
				p.empty_t = float(p.empty_t) + dt
				if float(p.empty_t) >= 0.75:
					p.stress = maxf(0.0, float(p.stress) - 0.28 * dt)
			else:
				p.empty_t = 0.0
				var rate := 0.145 if p.occ == 1 else (0.32 if p.occ == 2 else 0.58)
				if p.idx == _lotus_pad and p.occ == 1:
					rate = 0.12
				p.stress = minf(1.0, float(p.stress) + rate * dt)
				if active_count <= 3:
					p.stress = minf(float(p.stress), 0.55)
			if p.stress >= 1.0:
				p.sunk = true
				p.sunk_t = 0.0
				active_count -= 1
				splash(p.pos + Vector3.UP * 0.05, 16)
				sound("splash", p.pos, -6.0, 1.18)
				if p.idx == _lotus_pad:
					_lotus_timer = 0.0  # lotus relocates immediately when its pad sinks

		# Vertical spring bob + weight dip (keeps pad dry above water until it actually sinks!)
		var target_dip := -minf(0.11, float(p.occ) * 0.045) - maxf(0.0, float(p.stress) - 0.58) * 0.12
		p.dip_v += ((target_dip - p.dip_y) * 26.0 - p.dip_v * 6.5) * dt
		p.dip_y = clampf(p.dip_y + p.dip_v * dt, -0.15, 0.12)
		var wave_bob := sin(time * 2.1 + p.phase) * 0.032
		var ty: float = water_y + PAD_FLOAT_Y + wave_bob + p.dip_y + p.sink_y

		# Visual tilt toward guests' weight (spring-damped)
		var want_tilt := Vector2.ZERO
		if not p.sunk and p.occ > 0:
			var sum_off := Vector2.ZERO
			for sid in occ:
				var gp: Vector3 = av[sid].position
				sum_off += Vector2(gp.x - tx, gp.z - tz)
			var avg := sum_off / maxf(1.0, float(p.occ))
			var k := minf(1.0, float(p.occ) * 0.65)
			want_tilt = Vector2(clampf(avg.y / p.r, -1.0, 1.0), clampf(-avg.x / p.r, -1.0, 1.0)) * 0.095 * k
		p.tilt_v += ((want_tilt - p.tilt) * 28.0 - p.tilt_v * 5.8) * dt
		p.tilt += p.tilt_v * dt
		p.tilt = p.tilt.clamp(Vector2(-0.18, -0.18), Vector2(0.18, 0.18))

		# Move AnimatableBody3D gently (level, translation-only -> rock-solid standing!)
		p.pos = Vector3(tx, ty, tz)
		p.body.position = p.pos

func _tick_lotus(dt: float):
	if _lotus_pad < 0:
		_lotus_timer -= dt
		_lotus_open = move_toward(_lotus_open, 0.0, dt * 2.4)
		if _lotus_timer <= 0.0:
			_spawn_lotus()
		return

	_lotus_open = move_toward(_lotus_open, 1.0, dt * 2.2)
	_lotus_timer -= dt
	var lp: Dictionary = pads[_lotus_pad]
	if lp.sunk or lp.gone or (lp.drifting and lp.drift_t > 2.2) or _lotus_timer <= 0.0:
		lp.halo.visible = false
		_lotus_pad = -1
		_lotus_timer = 2.0
		for sid in _lotus_hold: _lotus_hold[sid] = 0.0
		return

	# Award +1 every second a guest stays upright on the lotus pad
	for s in seats:
		var a = av[s.id]
		if _on_pad[s.id] == _lotus_pad and _water_state[s.id].mode == "" and a.able():
			_lotus_hold[s.id] = float(_lotus_hold[s.id]) + dt
			if float(_lotus_hold[s.id]) >= 1.0:
				_lotus_hold[s.id] -= 1.0
				give(s, 1)
				sound("coin", a.global_position, -4.0, 1.1)
				burst(a.global_position + Vector3.UP * 1.4, KIT.GOLD, 8, 3.8)
		else:
			_lotus_hold[s.id] = maxf(0.0, float(_lotus_hold[s.id]) - dt * 1.5)

func _spawn_lotus():
	var pool := []
	for p in pads:
		if p.sunk or p.gone: continue
		if _finale and p.ring == 2: continue
		if p.idx == _lotus_pad: continue
		pool.append(p.idx)
	if pool.is_empty():
		pool = [0]
	# First bloom prefers center or inner pads to pull everyone together right away
	if time < 6.0 and 0 in pool:
		_lotus_pad = 0
	else:
		_lotus_pad = pool[rng.randi() % pool.size()]
	_lotus_timer = rng.randf_range(8.5, 11.0)
	var lp: Dictionary = pads[_lotus_pad]
	lp.halo.visible = true
	sound("power", lp.pos, -3.0)
	burst(lp.pos + Vector3.UP * 0.4, KIT.GOLD, 14, 4.5)

func _tick_hazards(dt: float):
	# Launch alternating big river fish leaps and Great Blue Heron swoops across active inner pads!
	if not _fish.active and not _heron.active:
		_hazard_timer -= dt
		if _hazard_timer <= 0.0:
			var targets := []
			for p in pads:
				if p.ring <= 1 and not p.sunk and not p.gone:
					targets.append(p.idx)
			if targets.is_empty(): targets = [0]
			var target_idx: int = targets[rng.randi() % targets.size()]
			var tp: Vector3 = pads[target_idx].pos
			if _hazard_kind % 2 == 0:
				var side_a := rng.randf() * TAU
				var span := Vector3(cos(side_a), 0, sin(side_a)) * 4.4
				_fish.active = true
				_fish.tele = 0.85
				_fish.t = 0.0
				_fish.from = Vector3(tp.x - span.x, water_y - 0.6, tp.z - span.z)
				_fish.to = Vector3(tp.x + span.x, water_y - 0.6, tp.z + span.z)
				_fish.pad = target_idx
				_fish.tipped = false
				_fish.splashed = false
			else:
				_heron.active = true
				_heron.t = 0.0
				_heron.from = _heron_home
				_heron.to = Vector3(-_heron_home.x, _heron_home.y + 3.5, _heron_home.z - 2.0)
				_heron.pad = target_idx
				_heron.tipped = false
				if _heron_anim and _heron_anim.has_animation("fly"):
					_heron_anim.play("fly", 0.15)
				sound("whoosh", tp, -4.0, 0.8)
			_hazard_kind += 1
			_hazard_timer = rng.randf_range(4.0, 5.4)

	if _fish.active:
		if _fish.tele > 0.0:
			_fish.tele -= dt
			if _fish.tele <= 0.0:
				splash(Vector3(_fish.from.x, water_y + 0.1, _fish.from.z), 22)
				sound("splash", _fish.from, -2.0, 0.82)
		else:
			_fish.t += dt
			var k: float = clampf(_fish.t / _fish.dur, 0.0, 1.0)
			if k >= 0.45 and not _fish.tipped:
				_fish.tipped = true
				_tip_pad(_fish.pad, (_fish.to - _fish.from).normalized())
			if k >= 0.96 and not _fish.splashed:
				_fish.splashed = true
				splash(Vector3(_fish.to.x, water_y + 0.1, _fish.to.z), 24)
				sound("splash", _fish.to, -2.0, 0.78)
			if k >= 1.0:
				_fish.active = false

	if _heron.active:
		_heron.t += dt
		var k: float = clampf(_heron.t / _heron.dur, 0.0, 1.0)
		if k >= 0.48 and not _heron.tipped:
			_heron.tipped = true
			_tip_pad(_heron.pad, (_heron.to - _heron.from).normalized())
		if k >= 1.0:
			_heron.active = false
			if _heron_node:
				_heron_node.position = _heron_home
				_heron_node.rotation = Vector3(0, 0.75, 0)
			if _heron_anim and _heron_anim.has_animation("stand"):
				_heron_anim.play("stand", 0.25)

func _tip_pad(pad_idx: int, dir: Vector3):
	var p: Dictionary = pads[pad_idx]
	if p.sunk or p.gone: return
	var flat := Vector2(dir.x, dir.z).normalized()
	p.tilt_v += Vector2(flat.y, -flat.x) * 2.2
	p.dip_v -= 2.4
	p.stress = minf(0.92, p.stress + 0.28)
	splash(p.pos + Vector3.UP * 0.12, 16)
	sound("thud", p.pos, -2.0, 0.85)
	shake(0.18)
	# Nudge guests standing on the tipped pad (hop over it to dodge!)
	for s in seats:
		if _on_pad[s.id] == pad_idx and _water_state[s.id].mode == "":
			var a = av[s.id]
			if a.grounded() and a.safe <= 0.0:
				var out_d: Vector3 = (a.position - p.pos)
				out_d.y = 0.0
				if out_d.length() < 0.2: out_d = Vector3(flat.x, 0, flat.y)
				else: out_d = out_d.normalized()
				a.shove_v += out_d * 6.8
				a.velocity.y = 4.2
				s.rumble(0.25, 0.45, 0.14)

# ---- Looks only (every render frame, also before start and after end)
func frame(dt: float):
	var t := Time.get_ticks_msec() * 0.001
	_water_node.position.y = water_y

	# Update pad visuals: gentle pre-start bob, shaking warning, foam ring, and wet tint
	for p in pads:
		var shake_x := 0.0
		var shake_z := 0.0
		var shake_rot := 0.0
		var warn := 0.0
		if not p.sunk and not p.gone:
			if p.stress >= 0.58:
				warn = clampf((p.stress - 0.58) / 0.42, 0.0, 1.0)
			elif p.drifting and p.drift_t < 1.8:
				warn = 0.45
			if warn > 0.0:
				var freq := 26.0 + warn * 18.0
				shake_x = sin(t * freq + p.phase) * 0.07 * warn
				shake_z = cos(t * freq * 1.13 + p.phase) * 0.07 * warn
				shake_rot = sin(t * freq * 0.9) * 0.055 * warn
		var pre_bob := sin(t * 2.0 + p.phase) * 0.04 if not playing else 0.0
		p.vis.position = Vector3(shake_x, pre_bob, shake_z)
		p.vis.rotation = Vector3(p.tilt.x + shake_rot, (t * 0.14 if _finale and p.ring == 0 else 0.0), p.tilt.y - shake_rot)

		# Tint pad slightly warm-wet-amber as it warns of sinking
		var col: Color = p.base_tint.lerp(Color("e2b96a"), warn * 0.52)
		for m: MeshInstance3D in p.meshes:
			m.set_instance_shader_parameter("tint", col)

		# Foam ring rides delicately at water surface and fades away cleanly as a pad sinks
		var sink_k := clampf(1.0 + float(p.sink_y) / 0.52, 0.0, 1.0)
		var foam_vis: bool = sink_k > 0.05
		p.foam.visible = foam_vis
		if foam_vis:
			var pulse := 1.0 + sin(t * 2.6 + p.phase) * 0.025 + warn * 0.06 + minf(0.06, absf(p.dip_y) * 0.3)
			p.foam.position = Vector3(p.pos.x, water_y + 0.015, p.pos.z)
			p.foam.scale = Vector3(p.r * 1.04 * pulse * sink_k, 0.16 * sink_k, p.r * 1.04 * pulse * sink_k)

		if p.halo.visible:
			var hp := 1.0 + sin(t * 5.0) * 0.035
			p.halo.scale = Vector3(p.r * 0.94 * hp, 0.26, p.r * 0.94 * hp)

	# Glowing lotus blossom animation
	if _lotus_pad >= 0 and _lotus_open > 0.01:
		var lp: Dictionary = pads[_lotus_pad]
		_lotus_node.visible = true
		_lotus_node.position = lp.pos + Vector3(0, 0.08 + sin(t * 3.2) * 0.04, 0)
		_lotus_node.rotation = Vector3(lp.tilt.x, t * 0.45, lp.tilt.y)
		_lotus_node.scale = Vector3.ONE * lerpf(0.15, 1.32, _smooth(_lotus_open))
		for pt in _lotus_petals:
			var open_ang := (0.95 if pt[1] == 0 else 0.55) * _smooth(_lotus_open)
			pt[0].rotation.x = -open_ang
		for i in _lotus_motes.size():
			var ma := t * 2.2 + i * (TAU / 6.0)
			var mh := 0.55 + fmod(t * 0.55 + i * 0.17, 1.0) * 1.05
			var mr := 0.45 + sin(t * 3.0 + i) * 0.14
			_lotus_motes[i].position = Vector3(cos(ma) * mr, mh, sin(ma) * mr)
			var ms := sin(clampf((mh - 0.55) / 1.05, 0.0, 1.0) * PI)
			_lotus_motes[i].scale = Vector3.ONE * maxf(0.01, ms)
	else:
		_lotus_node.visible = false

	# Big river fish leap & telegraph ring
	if _fish.active:
		if _fish.tele > 0.0:
			_fish_node.visible = false
			_tele_ring.visible = true
			var sc: float = 0.8 + (1.0 - float(_fish.tele) / 0.85) * 1.4
			_tele_ring.position = Vector3(_fish.from.x, water_y + 0.05, _fish.from.z)
			_tele_ring.scale = Vector3(sc, 0.3, sc)
		else:
			_tele_ring.visible = false
			_fish_node.visible = true
			var k: float = clampf(_fish.t / _fish.dur, 0.0, 1.0)
			var p: Vector3 = _fish.from.lerp(_fish.to, k)
			p.y = water_y - 0.5 + sin(k * PI) * 4.4
			var dp: Vector3 = (_fish.to - _fish.from) / _fish.dur
			dp.y = cos(k * PI) * PI * 4.4 / _fish.dur
			_fish_node.position = p
			if dp.length() > 0.05:
				_fish_node.look_at(p + dp, Vector3.UP)
			_fish_node.rotate_object_local(Vector3.FORWARD, sin(k * 16.0) * 0.22)
	else:
		_fish_node.visible = false
		_tele_ring.visible = false

	# Great Blue Heron swoop in finale
	if _heron.active and _heron_node:
		var k: float = clampf(_heron.t / _heron.dur, 0.0, 1.0)
		var mid: Vector3 = pads[_heron.pad].pos + Vector3(0, 1.55, 0)
		var p: Vector3 = _heron.from.lerp(mid, k * 2.0) if k < 0.5 else mid.lerp(_heron.to, (k - 0.5) * 2.0)
		p.y += sin(k * PI) * 0.65
		var nxt_k := minf(1.0, k + 0.04)
		var p2: Vector3 = _heron.from.lerp(mid, nxt_k * 2.0) if nxt_k < 0.5 else mid.lerp(_heron.to, (nxt_k - 0.5) * 2.0)
		_heron_node.position = p
		var flat_d := p2 - p
		flat_d.y = 0.0
		if flat_d.length() > 0.01:
			_heron_node.rotation = Vector3(0.0, atan2(flat_d.x, flat_d.z), sin(t * 7.0) * 0.1)
	elif _heron_node:
		_heron_node.position = _heron_home + Vector3(0, sin(t * 1.4) * 0.02, 0)

	# Ambient ducks bobbing on the river
	for d in _ducks:
		d[0].position = Vector3(d[1].x, water_y - 0.02 + sin(t * 1.8 + d[2]) * 0.04, d[1].z)
		d[0].rotation.y = d[2] + sin(t * 0.6 + d[2]) * 0.25

	# Ambient dragonflies darting over the pool
	for i in _df_data.size():
		var df: Array = _df_data[i]
		var ang: float = t * df[2] + df[3]
		var pos: Vector3 = df[0] + Vector3(cos(ang) * df[1], sin(ang * 2.3) * 0.35 + water_y, sin(ang * 1.5) * df[1] * 0.65)
		var vel := Vector3(-sin(ang) * df[1], 0.0, cos(ang * 1.5) * df[1] * 0.65 * 1.5)
		var yaw := atan2(-vel.x, -vel.z)
		_dragonflies.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaw), pos))

	# Waterfall mist rising gently (soft small seafoam droplets at plunge pool)
	for i in _mist_data.size():
		var md: Array = _mist_data[i]
		var life := fmod(md[1] + t * 0.55 * float(md[2]), 1.0)
		var mp := Vector3(float(md[0]) + sin(t * 1.8 + i) * 0.35, water_y + 0.04 + life * 0.95, -13.1 + life * 1.1)
		var sc: float = sin(life * PI) * 0.85 * float(md[2])
		_mist.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(maxf(0.01, sc), maxf(0.01, sc * 0.65), maxf(0.01, sc))), mp))
		_mist.set_instance_color(i, Color("d8efe6"))

	# Show subtle cooldown/charge feedback on each guest's ring
	for s in seats:
		var a = av[s.id]
		var bm: Dictionary = _bump[s.id]
		var is_lotus_scorer: bool = (_on_pad[s.id] == _lotus_pad and _lotus_pad >= 0 and _water_state[s.id].mode == "")
		var sc: float = 1.25 + sin(t * 12.0) * 0.12 if is_lotus_scorer else (1.35 if bm.dur > 0.0 else 1.0)
		a.ring.scale = Vector3(sc, 0.35 if is_lotus_scorer else 0.3, sc)

func focus() -> Array:
	var out := []
	for s in seats:
		var a = av[s.id]
		if a.out: continue
		if _water_state[s.id].mode != "":
			out.append(a.global_position.clamp(Vector3(-12, -1, -10), Vector3(12, 4, 10)))
		else:
			out.append(a.global_position)
	if _lotus_pad >= 0:
		out.append(pads[_lotus_pad].pos)
	return out

# ---- Computer players at 3 levels (0 easy, 1 fair, 2 sharp): human-like, never stuck, watchable!
func think(s, a, dt: float):
	if _water_state[s.id].mode != "" or not a.able():
		s.put(Vector2.ZERO)
		return

	var m: Dictionary = _mind.get_or_add(s.id, {"t": 0.0, "pad": 0, "rival": -1, "hop_hold": 0.0, "jump_to": -1, "err": Vector3.ZERO})
	m.t -= dt
	var here: Vector3 = a.position
	var cur_idx: int = _on_pad[s.id]
	if cur_idx >= 0 and a.grounded():
		m.jump_to = -1
	var cur_pad = pads[cur_idx] if cur_idx >= 0 else null
	var danger: bool = cur_pad != null and (float(cur_pad.stress) > float([0.76, 0.64, 0.56][s.level]) or (bool(cur_pad.drifting) and float(cur_pad.drift_t) > 0.9))

	if m.t <= 0.0 or danger:
		m.t = [0.42, 0.24, 0.14][s.level] * rng.randf_range(0.8, 1.3)
		m.err = Vector3(rng.randfn(0, 0.5), 0, rng.randfn(0, 0.5)) * [1.1, 0.55, 0.22][s.level]
		m.pad = _cpu_pick_pad(s, a, cur_idx, danger)
		m.rival = -1
		var near_r = nearest(here, rivals(s))
		if near_r != null and _water_state[near_r.id].mode == "":
			m.rival = near_r.id

	var target_pad: Dictionary = pads[m.pad]
	if target_pad.sunk or target_pad.gone or (target_pad.drifting and target_pad.drift_t > 2.0):
		m.pad = _cpu_pick_pad(s, a, cur_idx, true)
		target_pad = pads[m.pad]

	var btn := []
	var goal: Vector3 = target_pad.pos + m.err * 0.45
	var bm: Dictionary = _bump[s.id]

	# Check if we have a good bump opportunity on a nearby rival!
	if m.rival >= 0 and av.has(m.rival) and _water_state[m.rival].mode == "" and bm.cd <= 0.0:
		var ra = av[m.rival]
		var rd: Vector3 = ra.position - here
		rd.y = 0.0
		var rdist := rd.length()
		var same_pad: bool = (cur_idx >= 0 and int(_on_pad[m.rival]) == cur_idx)
		if rdist < 3.6 and (same_pad or (not a.grounded() and rdist < 2.2) or rdist < 2.0) and ra.safe <= 0.0 and not danger:
			goal = ra.position + m.err * 0.35
			var bump_range: float = [2.2, 2.7, 3.1][s.level]
			var bump_chance: float = [0.45, 0.78, 0.96][s.level]
			if rdist < bump_range and rng.randf() < dt * 11.0 * bump_chance:
				# Sharp CPUs occasionally hop for a stronger air bump!
				if s.level == 2 and a.grounded() and rdist > 1.7 and rng.randf() < 0.35:
					btn.append("a")
					m.hop_hold = 0.16
					m.jump_to = cur_idx
				else:
					btn.append("x")
				s.put(stick_to(Vector3.ZERO, (rd + m.err * 0.25).normalized()), btn)
				return

	# Navigate to target pad: hop cleanly across gaps when approaching the edge of current pad!
	var to_goal := goal - here
	to_goal.y = 0.0
	if cur_idx >= 0 and m.pad != cur_idx:
		# Find best stepping-stone pad if target is far away
		var step_idx := _cpu_next_step(cur_idx, m.pad)
		var step_pad: Dictionary = pads[step_idx]
		var to_step: Vector3 = step_pad.pos - here
		to_step.y = 0.0
		to_goal = to_step
		var dist_from_center := Vector2(here.x - cur_pad.pos.x, here.z - cur_pad.pos.z).length()
		var toward_edge := Vector2(here.x - cur_pad.pos.x, here.z - cur_pad.pos.z).dot(Vector2(to_step.x, to_step.z)) > 0.0
		if a.grounded() and dist_from_center > cur_pad.r - 0.88 and toward_edge:
			btn.append("a")
			m.hop_hold = 0.36
			m.jump_to = step_idx
	elif cur_idx >= 0 and m.pad == cur_idx:
		# Stay safely inside our current pad (don't accidentally walk off!)
		var off := Vector2(here.x - cur_pad.pos.x, here.z - cur_pad.pos.z)
		if off.length() > cur_pad.r * 0.68:
			to_goal = cur_pad.pos - here
			to_goal.y = 0.0
		elif to_goal.length() < 0.55:
			to_goal = Vector3.ZERO
	elif not a.grounded():
		# In mid-air: keep steering cleanly toward our intended destination pad!
		var landing: int = int(m.jump_to)
		if landing < 0 or landing >= pads.size() or pads[landing].sunk or pads[landing].gone:
			landing = _cpu_nearest_safe(here)
		to_goal = pads[landing].pos - here
		to_goal.y = 0.0
		if m.hop_hold > 0.0:
			m.hop_hold -= dt
			btn.append("a")

	var move_vec := to_goal.normalized() if to_goal.length() > 0.35 else (to_goal / 0.35)
	s.put(stick_to(Vector3.ZERO, move_vec), btn)

func _cpu_pick_pad(s, a, cur_idx: int, urgent: bool) -> int:
	# If lotus is open and safe, strongly prefer it (unless we just need to escape a shaking pad fast)
	if _lotus_pad >= 0 and not urgent:
		var lp: Dictionary = pads[_lotus_pad]
		if not lp.sunk and not lp.gone and lp.stress < 0.72 and not (lp.drifting and lp.drift_t > 1.0):
			if rng.randf() < [0.65, 0.85, 0.95][s.level]:
				return _lotus_pad
	var best := cur_idx if cur_idx >= 0 else 0
	var best_sc := -1e9
	for p in pads:
		if p.sunk or p.gone: continue
		if p.drifting and p.drift_t > 0.8: continue
		if urgent and p.idx == cur_idx: continue
		var d: float = p.pos.distance_to(a.position)
		var sc: float = 15.0 - d * 1.15 - float(p.stress) * 14.0 - float(p.occ) * 2.5
		if p.ring <= 1: sc += 4.5
		if p.idx == _lotus_pad: sc += 9.0
		sc += rng.randf_range(-2.0, 2.0)
		if sc > best_sc:
			best_sc = sc
			best = p.idx
	return best

func _cpu_next_step(from_idx: int, dest_idx: int) -> int:
	var from_p: Dictionary = pads[from_idx]
	var dest_p: Dictionary = pads[dest_idx]
	var direct_gap: float = from_p.pos.distance_to(dest_p.pos) - from_p.r - dest_p.r
	if direct_gap <= 2.35:
		return dest_idx
	# Pick the reachable neighbor closest to dest_idx
	var best := dest_idx
	var best_d := 1e9
	for p in pads:
		if p.idx == from_idx or p.sunk or p.gone: continue
		var gap: float = from_p.pos.distance_to(p.pos) - from_p.r - p.r
		if gap <= 2.45:
			var dd: float = p.pos.distance_to(dest_p.pos) + p.stress * 3.0
			if dd < best_d:
				best_d = dd
				best = p.idx
	return best

func _cpu_nearest_safe(at: Vector3) -> int:
	var best := 0
	var best_d := 1e9
	for p in pads:
		if p.sunk or p.gone: continue
		var d: float = p.pos.distance_to(at)
		if d < best_d:
			best_d = d
			best = p.idx
	return best

static func _smooth(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)

# ---- Network sync (small plain values for remote friends)
func save_state() -> Dictionary:
	var pd := []
	for p in pads:
		pd.append([p.pos, p.stress, p.sunk, p.gone, p.tilt, p.sink_y])
	var tr := []
	for s in seats:
		var ws: Dictionary = _water_state[s.id]
		if ws.mode == "lift" and is_instance_valid(ws.turtle):
			tr.append([s.id, ws.turtle.position, ws.turtle.rotation.y])
	return {
		"wy": water_y,
		"fin": _finale,
		"lp": _lotus_pad,
		"lo": _lotus_open,
		"p": pd,
		"f": [_fish.active, _fish.tele, _fish.t, _fish.from, _fish.to],
		"h": [_heron.active, _heron.t, _heron.pad],
		"tr": tr,
	}

func load_state(d: Dictionary):
	water_y = float(d.get("wy", 0.0))
	var fin := bool(d.get("fin", false))
	if fin and not _finale:
		_finale = true
		_water_mat.set_shader_parameter("flow", Vector2(0.0, 1.15))
		_water_mat.set_shader_parameter("foaminess", 0.78)
	var new_lp := int(d.get("lp", -1))
	if new_lp != _lotus_pad:
		if _lotus_pad >= 0 and _lotus_pad < pads.size(): pads[_lotus_pad].halo.visible = false
		_lotus_pad = new_lp
		if _lotus_pad >= 0 and _lotus_pad < pads.size(): pads[_lotus_pad].halo.visible = true
	_lotus_open = float(d.get("lo", 0.0))
	var pd: Array = d.get("p", [])
	for i in mini(pd.size(), pads.size()):
		var q: Array = pd[i]
		pads[i].pos = q[0]; pads[i].body.position = q[0]
		pads[i].stress = q[1]; pads[i].sunk = q[2]; pads[i].gone = q[3]
		pads[i].tilt = q[4]; pads[i].sink_y = q[5]
		pads[i].col.disabled = pads[i].gone or (pads[i].sunk and pads[i].sink_y < -0.45)
	var f: Array = d.get("f", [])
	if f.size() >= 5:
		_fish.active = f[0]; _fish.tele = f[1]; _fish.t = f[2]; _fish.from = f[3]; _fish.to = f[4]
	var h: Array = d.get("h", [])
	if h.size() >= 3:
		_heron.active = h[0]; _heron.t = h[1]; _heron.pad = h[2]
	var active_ids := []
	for t_item in d.get("tr", []):
		var sid: int = t_item[0]
		active_ids.append(sid)
		if not _water_state.has(sid): continue
		var ws: Dictionary = _water_state[sid]
		if not is_instance_valid(ws.turtle):
			if _turtle_scene:
				ws.turtle = _turtle_scene.instantiate()
				for c in ws.turtle.find_children("*", "CollisionObject3D", true, false): c.free()
				ws.turtle.scale = Vector3.ONE * 2.25
				add_child(ws.turtle)
			else:
				ws.turtle = KIT.put(self, KIT.box(Vector3(1.5, 0.36, 0.72), 0.16), t_item[1], Color("7e5a3b"))
		if is_instance_valid(ws.turtle):
			ws.turtle.position = t_item[1]
			ws.turtle.rotation.y = t_item[2]
	for sid in _water_state:
		if sid not in active_ids and is_instance_valid(_water_state[sid].turtle):
			_water_state[sid].turtle.queue_free()
			_water_state[sid].turtle = null
