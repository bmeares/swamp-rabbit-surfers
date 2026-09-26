# Side-by-side lineups: our Codex / Opus assets vs the CC0 external conversions (game/assets/v2/external/, docs/CHECKPOINT-external.md).
# A copy of render_stills.gd's harness (frames / settle / shot, same `--out` / `--only` arguments) with lineup poses
# instead of the world poses: the game's own Env (sky, sun, fog, exposure, golden_hour.tres) over a flat lawn, and
# every asset drawn the way the game draws it: foliage with world_builder's wind shader (+ the summer tint fallback on
# assets without a seasonal twin, like apply_season), Codex impostor cards with impostor.gdshader, cars with
# car_paint.gdshader and a paint from traffic.gd's PAINTS, wildlife playing the clip wildlife.gd would play.
# Run from game/: Godot --path . --rendering-driver metal --fullscreen -s ../tools/render_lineups.gd [-- --out=/abs --only=a,b]
# Headless (no renderer): builds every pose, reports missing assets, skips the PNGs (a load check).
extends SceneTree

const SETTLE_S := 2.0
var out := ProjectSettings.globalize_path("res://").path_join("../build/renders_lineups").simplify_path()
var only := []
var cam: Camera3D
var env: Node3D
var stage: Node3D
var headless := false
var missing := []
const PAINTS := [Color8(65, 96, 137), Color8(145, 58, 43), Color8(190, 196, 202), Color8(38, 40, 44), Color8(232, 232, 226), Color8(74, 92, 70)]
const V2 := "res://assets/v2/%s/%s.glb"
const EXT := "res://assets/v2/external/%s/%s.glb"

func frames(n: int):
	for i in n:
		await process_frame

func settle(secs := SETTLE_S):
	var t := Time.get_ticks_msec() + secs * 1000.0
	var n := 0
	while Time.get_ticks_msec() < t or n < 20:
		await process_frame
		n += 1

func shot(name: String):
	if headless:
		print("RENDER %s (headless: skipped)" % name)
		return
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out.path_join(name + ".png"))
	print("RENDER %s %s -> %s" % [name, img.get_size(), out.path_join(name + ".png")])

func _initialize():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.substr(6)
		elif a.begins_with("--only="): only = a.substr(7).split(",")
	headless = DisplayServer.get_name() == "headless"
	DirAccess.make_dir_recursive_absolute(out)
	env = load("res://world/env.gd").new()
	root.add_child(env)
	env.frozen = true
	cam = Camera3D.new()
	cam.fov = 45.0
	cam.far = 3000.0
	root.add_child(cam)
	cam.make_current()
	var lawn := MeshInstance3D.new()
	lawn.mesh = PlaneMesh.new()
	lawn.mesh.size = Vector2(1200, 1200)
	var lm := StandardMaterial3D.new()
	lm.albedo_color = Color("#5E7F32")  # world_builder SEASON_GRASS summer
	lm.roughness = 1.0
	lawn.material_override = lm
	root.add_child(lawn)
	_run.call_deferred()

func _run():
	var poses := [["lineup_trees", _trees_a], ["lineup_trees_flat", _trees_b], ["lineup_trees_close", _trees_close],
		["lineup_trees_lod", _trees_lod], ["lineup_ground", _ground], ["lineup_animals", _animals_small],
		["lineup_animals_large", _animals_large], ["lineup_animals_ours", _animals_close_ours], ["lineup_animals_ext", _animals_close_ext], ["lineup_cars", _cars], ["lineup_cars_lod1", _cars_lod1],
		["lineup_cars_night", _cars_night], ["lineup_props", _props_small], ["lineup_props_tall", _props_tall]]
	for p in poses:
		if only and not p[0] in only:
			continue
		if stage: stage.free()
		stage = Node3D.new()
		root.add_child(stage)
		env.set_season("summer")
		env.set_hour(11.0)
		await p[1].call()
		await settle()
		shot(p[0])
	print("LINEUPS done; missing: ", missing)
	quit()

# ------------------------------------------------------------------ placement helpers
func _load(path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		missing.append(path)
		var n := Node3D.new()
		return n
	return load(path).instantiate()

func label(text: String, at: Vector3, size := 0.05, col := Color(1, 1, 1)):
	var l := Label3D.new()
	l.text = text
	l.position = at
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.pixel_size = size
	l.font_size = 48
	l.outline_size = 12
	l.modulate = col
	stage.add_child(l)

func _wind(mi: MeshInstance3D, tint: bool):
	var src := mi.get_active_material(0) as BaseMaterial3D
	var m := ShaderMaterial.new()
	var dsh := "res://interact/foliage_wind_disturb.gdshader"
	m.shader = load(dsh if ResourceLoader.exists(dsh) else "res://world/foliage_wind.gdshader")
	if src:
		m.set_shader_parameter("albedo_tex", src.albedo_texture)
		m.set_shader_parameter("normal_tex", src.normal_texture)
		m.set_shader_parameter("orm_tex", src.roughness_texture)
	if tint:  # world_builder SEASON_TINT summer fallback on base (non-seasonal) foliage
		m.set_shader_parameter("season_tint", Color("#3E7A2E"))
		m.set_shader_parameter("tint_mix", 0.3)
	mi.material_override = m

# ours: <species>_<age> (the summer twin when Codex delivered one, as apply_season swaps it); theirs: external id
func tree(id: String, x: float, z := 0.0, ext := false, lod := 0, tag := "") -> float:
	var path: String
	if ext:
		path = EXT % ["foliage", id + ("_lod1" if lod == 1 else "")]
	else:
		var base := id + ("_lod1" if lod == 1 else "")
		var summer := (id + "_summer_lod1") if lod == 1 else (id + "_summer")
		path = V2 % ["foliage", summer] if ResourceLoader.exists(V2 % ["foliage", summer]) else V2 % ["foliage", base]
	var n: Node3D
	if lod == 2:
		n = _impostor(id, ext)
	else:
		n = _load(path)
		var seasonal := path.contains("_summer")
		for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			_wind(mi, not seasonal)
	n.position = Vector3(x, 0, z)
	stage.add_child(n)
	var h := _aabb(n).end.y if lod != 2 else 10.0
	label((tag if tag else id) + (["", " LOD1", " impostor"][lod]), Vector3(x, h + 1.5, z), 0.06, Color(1, 0.9, 0.6) if ext else Color(1, 1, 1))
	return h

func _impostor(id: String, ext: bool) -> Node3D:
	var dir := "res://assets/v2/external/foliage/" if ext else "res://assets/v2/foliage/"
	var js := dir + id + "_impostor.json"
	if not FileAccess.file_exists(js):
		js = dir + id + "_summer_impostor.json"
	if not FileAccess.file_exists(js):
		missing.append(js)
		return Node3D.new()
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(js))
	var q := QuadMesh.new()
	var m := ShaderMaterial.new()
	m.shader = load("res://world/impostor.gdshader")
	m.set_shader_parameter("albedo_tex", TexAlias.tex(js.get_basename() + ".png"))
	m.set_shader_parameter("normal_tex", TexAlias.tex(js.get_basename() + "_normal.png"))
	m.set_shader_parameter("frame_w", meta.frame_width_m)
	m.set_shader_parameter("frame_h", meta.frame_height_m)
	m.set_shader_parameter("center_h", meta.center_height_m)
	m.set_shader_parameter("alpha_cut", meta.get("alpha_cutoff", 0.5))
	if ext:
		m.set_shader_parameter("season_tint", Color("#3E7A2E"))
		m.set_shader_parameter("tint_mix", 0.3)
	q.custom_aabb = AABB(Vector3(-meta.frame_width_m / 2, 0, -meta.frame_width_m / 2), Vector3(meta.frame_width_m, meta.frame_height_m, meta.frame_width_m))
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	return mi

func _aabb(n: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = mi.global_transform * mi.get_aabb() if mi.is_inside_tree() else mi.transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	if n is MeshInstance3D:
		box = n.get_aabb()
	return box

func look(from: Vector3, at: Vector3, fov := 45.0):
	cam.fov = fov
	cam.position = from
	cam.look_at(at)

func thing(cat: String, id: String, pos: Vector3, ext: bool, yaw := 0.0, clip := "", t := 0.4, tag := "", lsize := 0.02, lod1 := false) -> Node3D:
	var n: Node3D
	if not ext and id == "swamp_rabbit":
		n = load("res://world/wildlife.gd").rabbit_visual()
	else:
		n = _load((EXT if ext else V2) % [cat, id + ("_lod1" if lod1 else "")])
	n.position = pos
	n.rotation.y = yaw
	stage.add_child(n)
	var aps := n.find_children("*", "AnimationPlayer", true, false)
	if aps and clip != "":
		var ap: AnimationPlayer = aps[0]
		if ap.has_animation(clip):
			ap.play(clip)
			ap.seek(t * ap.get_animation(clip).length, true)
			ap.pause()
		else:
			print("LINEUP clip missing: %s %s (has %s)" % [id, clip, ap.get_animation_list()])
	var h := _aabb(n).end.y - pos.y
	label((tag if tag else id) + ((" [" + clip + "]") if clip else ""), pos + Vector3(0, maxf(h, 0.2) + 0.25 * lsize / 0.02, 0), lsize, Color(1, 0.9, 0.6) if ext else Color(1, 1, 1))
	return n

func car(id: String, pos: Vector3, ext: bool, paint: Color, yaw := 0.0, lod1 := false):
	var n := thing("vehicles", id, pos, ext, yaw, "", 0.0, id + (" LOD1" if lod1 else ""), 0.03, lod1)
	var cat_path := "res://assets/v2/external/vehicles/external_catalog.json" if ext else "res://assets/v2/vehicles/ambient_vehicle_catalog.json"
	var md := {}
	if FileAccess.file_exists(cat_path):
		var cat = JSON.parse_string(FileAccess.get_file_as_string(cat_path))
		for m in cat.get("modules", []):
			if m.name == id:
				md = m.metadata
	var d: Array = md.get("paint_default_srgb", [190, 196, 202])
	var mask: String = ("res://assets/v2/external/vehicles/" + id + "_paint_mask.png") if ext else "res://assets/v2/vehicles/ambient_vehicle_paint_mask.png"
	var emi: String = ("res://assets/v2/external/vehicles/" + id + "_emissive.png") if ext else "res://assets/v2/vehicles/ambient_vehicle_emissive.png"
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var src := mi.get_active_material(0) as BaseMaterial3D
		var m := ShaderMaterial.new()
		m.shader = load("res://crowd/car_paint.gdshader")
		if src:
			m.set_shader_parameter("albedo_tex", src.albedo_texture)
			m.set_shader_parameter("normal_tex", src.normal_texture)
			m.set_shader_parameter("orm_tex", src.roughness_texture)
		if ResourceLoader.exists(emi): m.set_shader_parameter("emission_tex", load(emi))
		if ResourceLoader.exists(mask): m.set_shader_parameter("paint_mask", load(mask))
		m.set_shader_parameter("paint_default", Color8(d[0], d[1], d[2]))
		m.set_shader_parameter("paint", paint)
		mi.material_override = m

# ------------------------------------------------------------------ poses
func _trees_a():  # ours (white labels) vs Quaternius Ultimate Stylized Nature (gold), the species pairs
	var pairs := [["willow_oak_mature", "usn_oak_mature"], ["red_maple_mature", "usn_maple_mature"], ["loblolly_pine_medium", "usn_pine_medium"],
		["southern_magnolia_mature", "usn_birch_mature"], ["crepe_myrtle_mature", "usn_maple_medium"]]
	var x := -100.0
	for p in pairs:
		tree(p[0], x)
		tree(p[1], x + 19.0, 0.0, true)
		x += 44.0
	look(Vector3(0, 16, 130), Vector3(0, 10, 0), 50.0)
	env.set_hour(17.6)

func _trees_b():  # ours vs the flat-colour packs (Quaternius Ultimate Nature, Kenney Nature Kit)
	var ours := ["willow_oak_medium", "red_maple_medium", "loblolly_pine_medium", "dogwood_mature"]
	var theirs := ["un_common_medium", "un_common_medium_fall", "un_pine_medium", "un_willow_medium", "un_birch_medium", "kn_oak_medium", "kn_detailed_medium", "kn_pine_medium"]
	var x := -110.0
	for id in ours:
		tree(id, x); x += 20.0
	x += 6.0
	for id in theirs:
		tree(id, x, 0.0, true); x += 17.0
	look(Vector3(0, 14, 120), Vector3(0, 8, 0), 55.0)
	env.set_hour(17.6)

func _trees_close():  # eye level, 25 m: leaf-card quality
	tree("red_maple_medium", -14.0)
	tree("usn_maple_medium", 0.0, 0.0, true)
	tree("un_common_medium", 14.0, 0.0, true)
	look(Vector3(0, 1.7, 30), Vector3(0, 6, 0), 60.0)
	env.set_hour(10.0)

func _trees_lod():  # the three draw tiers side by side at the same distance (popping)
	var rows := [["willow_oak_medium", false], ["usn_oak_medium", true], ["un_common_medium", true]]
	var z := 0.0
	for r in rows:
		for lod in 3:
			tree(r[0], -56.0 + z + lod * 16.0, 0.0, r[1], lod)
		z += 50.0
	look(Vector3(8, 9, 95), Vector3(8, 7, 0), 65.0)
	env.set_hour(14.0)

func _ground():  # groundcover and shrubs, 6 m
	var ours := ["grass_cluster_1", "grass_cluster_2", "grass_cluster_3", "fern_cluster", "wildflowers_black_eyed_susan", "wildflowers_coneflower", "river_cane"]
	var theirs := ["usn_grass_large", "usn_grass_small", "usn_flowers_a", "usn_flowers_b", "usn_bush", "usn_bush_large", "usn_bush_flowers", "un_bush"]
	var x := -6.5
	for id in ours:
		var n := _load(V2 % ["foliage", id]); n.position = Vector3(x, 0, 1.0); stage.add_child(n)
		for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false): _wind(mi, true)
		label(id, Vector3(x, 1.3, 1.0), 0.006)
		x += 1.9
	x = -7.5
	for id in theirs:
		var n := _load(EXT % ["foliage", id]); n.position = Vector3(x, 0, -2.0); stage.add_child(n)
		for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false): _wind(mi, true)
		label(id, Vector3(x, 2.0, -2.0), 0.006, Color(1, 0.9, 0.6))
		x += 2.1
	look(Vector3(0, 2.2, 8.5), Vector3(0, 0.4, -0.5), 60.0)

func _animals_small():  # 0.2 - 0.8 m animals in profile (facing right), the clip wildlife.gd plays, ~5 m
	var ours := [["dog", "walk"], ["grey_squirrel", "sit"], ["swamp_rabbit", ""], ["mallard", "float"], ["cardinal", "perch"], ["blue_jay", "perch"], ["turtle_on_log", ""]]
	var theirs := [["pp_dog", "walk"], ["uaa_husky", "walk"], ["uaa_shiba", "trot"], ["uaa_fox", "walk"], ["pp_raccoon", "walk"], ["pp_bunny", "sit"], ["pp_bird", ""]]
	var x := -5.4
	for a in ours:
		thing("wildlife", a[0], Vector3(x, 0, 1.2), false, -PI / 2, a[1], 0.35, "", 0.004); x += 1.8
	x = -5.4
	for a in theirs:
		thing("wildlife", a[0], Vector3(x, 0, -1.2), true, -PI / 2, a[1], 0.35, "", 0.004); x += 1.8
	look(Vector3(0, 1.3, 6.5), Vector3(0, 0.25, 0), 62.0)

func _animals_close_ours():
	var ours := [["dog", "sit"], ["grey_squirrel", "run"], ["swamp_rabbit", ""], ["mallard", "idle"], ["cardinal", "fly"], ["mockingbird", "perch"]]
	var x := -2.5
	for a in ours:
		thing("wildlife", a[0], Vector3(x, 0, 0), false, -PI / 2, a[1], 0.5, "", 0.0025); x += 1.0
	look(Vector3(0, 0.8, 3.2), Vector3(0, 0.2, 0), 55.0)

func _animals_close_ext():
	var ext := [["uaa_husky", "trot"], ["uaa_shiba", "sit"], ["uaa_fox", "graze"], ["pp_raccoon", "eat"], ["pp_bunny", "hop"], ["pp_bird", ""]]
	var x := -3.0
	for a in ext:
		thing("wildlife", a[0], Vector3(x, 0, 0), true, -PI / 2, a[1], 0.5, "", 0.0025); x += 1.2
	look(Vector3(0, 0.8, 3.6), Vector3(0, 0.25, 0), 60.0)

func _animals_large():
	thing("wildlife", "great_blue_heron", Vector3(-4.5, 0, 0), false, 0.6, "stand", 0.3, "", 0.006)
	thing("wildlife", "dog", Vector3(-2.5, 0, 0), false, 0.6, "trot", 0.3, "", 0.006)
	thing("wildlife", "uaa_deer", Vector3(0.0, 0, 0), true, 0.6, "walk", 0.3, "", 0.006)
	thing("wildlife", "uaa_stag", Vector3(3.0, 0, 0), true, 0.6, "graze", 0.5, "", 0.006)
	thing("wildlife", "uaa_deer", Vector3(6.0, 0, -1.5), true, -0.4, "run", 0.5, "uaa_deer", 0.006)
	look(Vector3(0.8, 1.8, 9.0), Vector3(0.8, 0.9, 0), 55.0)
	env.set_hour(17.8)

const OUR_CARS := ["sedan", "small_suv", "pickup", "delivery_van"]
const EXT_CARS := ["q_sedan", "q_compact", "q_suv", "q_taxi", "k_sedan", "k_suv", "k_pickup", "k_van", "k_delivery", "kk_sedan", "kk_wagon"]
func _cars(lod1 := false):
	var x := -17.0
	var i := 0
	for id in OUR_CARS:
		car(id, Vector3(x, 0, 0), false, PAINTS[i % 6], -0.5, lod1); x += 3.0; i += 1
	thing("vehicles", "greenlink_bus", Vector3(-10, 0, -9), false, -PI / 2, "", 0, "greenlink_bus", 0.03)
	thing("vehicles", "q_bus", Vector3(6, 0, -9), true, -PI / 2, "", 0, "q_bus", 0.03)
	thing("vehicles", "q_schoolbus", Vector3(20, 0, -9), true, -PI / 2, "", 0, "q_schoolbus", 0.03)
	x += 1.5
	for id in EXT_CARS:
		car(id, Vector3(x, 0, 0), true, PAINTS[i % 6], -0.5, lod1); x += 3.0; i += 1
	look(Vector3(0, 5.5, 22), Vector3(0, 0.8, -2), 62.0)
	env.set_hour(16.5)

func _cars_lod1():
	await _cars(true)
	look(Vector3(0, 5.5, 22), Vector3(0, 0.8, -2), 62.0)

func _cars_night():
	await _cars()
	env.set_hour(21.5)
	RenderingServer.global_shader_parameter_set("night", 1.0)
	look(Vector3(0, 2.0, -14), Vector3(0, 0.8, 0), 70.0)  # from behind: tail lamps; headlights face -Z

func _props_small():
	var ours := ["bench", "bike_rack", "picnic_table", "sidewalk_planter", "drinking_fountain", "trail_sign", "mailbox_post"]
	var theirs := ["kk_bench", "kk_hydrant", "kk_dumpster", "ks_planter", "k_dumpster", "qt_cone", "k_cone", "q_stop_sign", "k_stop_sign", "qt_sign"]
	var x := -10.0
	for id in ours:
		thing("props", id, Vector3(x, 0, 0.5), false, 0.3, "", 0, "", 0.008); x += 2.8
	x = -11.5
	for id in theirs:
		thing("props", id, Vector3(x, 0, -3.0), true, 0.3, "", 0, "", 0.008); x += 2.5
	look(Vector3(0, 3.5, 12), Vector3(0, 0.6, -1), 60.0)

func _props_tall():
	var ours := ["lamp_post_cobra", "lamp_post_main_st", "trolley_stop"]
	var theirs := ["kk_streetlight", "q_streetlight", "k_streetlight", "kk_traffic_light", "q_traffic_light", "qt_traffic_light", "k_traffic_light"]
	var x := -14.0
	for id in ours:
		thing("vehicles" if id == "trolley_stop" else "props", id, Vector3(x, 0, 0), false, 0.0, "", 0, "", 0.015); x += 4.0
	x += 1.0
	for id in theirs:
		thing("props", id, Vector3(x, 0, 0), true, 0.0, "", 0, "", 0.015); x += 3.5
	look(Vector3(0, 4.0, 24), Vector3(0, 3.2, 0), 60.0)
	env.set_hour(17.8)
