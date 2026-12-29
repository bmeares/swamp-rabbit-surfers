extends SceneTree
## Isolated automated verification + visual capture for Nicholtown Community Center.
## Run with tools/run_check.sh check_nicholtown_center.
## On a graphical renderer, pass -- --out=/path/to/shots for the camera checks.

const Nicholtown = preload("res://world/nicholtown_center.gd")

var out_dir := ""
var failures: Array[String] = []
var checks := 0

class MiniTerrain extends Node:
	var img: Image
	var px: float = 4.0
	var origin: Vector2 = Vector2.ZERO
	var cols: int = 0
	var rows: int = 0

	func load_slice(wx0: float, wz0: float, wx1: float, wz1: float) -> void:
		var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/heightmap_4m.json"))
		var full_cols := int(meta.cols)
		var full_rows := int(meta.rows)
		var ox := float(meta.top_left_x_m)
		var oz := float(meta.top_left_z_m)
		px = float(meta.px_m)
		var compressed := FileAccess.get_file_as_bytes("res://data/heightmap_4m.bin")
		var raw := compressed.decompress(int(meta.bytes), FileAccess.COMPRESSION_DEFLATE)
		var i0 := clampi(int(floorf((wx0 - ox) / px)) - 2, 0, full_cols - 2)
		var i1 := clampi(int(ceilf((wx1 - ox) / px)) + 2, 0, full_cols - 1)
		var j0 := clampi(int(floorf((wz0 - oz) / px)) - 2, 0, full_rows - 2)
		var j1 := clampi(int(ceilf((wz1 - oz) / px)) + 2, 0, full_rows - 1)
		cols = i1 - i0 + 1
		rows = j1 - j0 + 1
		origin = Vector2(ox + (float(i0) + 0.5) * px, oz + (float(j0) + 0.5) * px)
		img = Image.create(cols, rows, false, Image.FORMAT_RF)
		for j in rows:
			for i in cols:
				var idx := ((j0 + j) * full_cols + (i0 + i)) * 2
				var bits := raw.decode_u16(idx)
				img.set_pixel(i, j, Color(_f16(bits), 0.0, 0.0))

	static func _f16(h: int) -> float:
		var s := -1.0 if (h & 0x8000) != 0 else 1.0
		var e := (h >> 10) & 0x1F
		var m := h & 0x3FF
		if e == 0:
			return s * (float(m) / 1024.0) * pow(2.0, -14.0)
		if e == 31:
			return INF if m == 0 else NAN
		return s * (1.0 + float(m) / 1024.0) * pow(2.0, float(e - 15))

	func height(wx: float, wz: float) -> float:
		var fx := (wx - origin.x) / px
		var fz := (wz - origin.y) / px
		var ix := clampi(int(floorf(fx)), 0, cols - 2)
		var iz := clampi(int(floorf(fz)), 0, rows - 2)
		var tx := clampf(fx - float(ix), 0.0, 1.0)
		var tz := clampf(fz - float(iz), 0.0, 1.0)
		var y00 := img.get_pixel(ix, iz).r
		var y10 := img.get_pixel(ix + 1, iz).r
		var y01 := img.get_pixel(ix, iz + 1).r
		var y11 := img.get_pixel(ix + 1, iz + 1).r
		return lerpf(lerpf(y00, y10, tx), lerpf(y01, y11, tx), tz)


func _check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures.append(msg)
		print("FAIL: ", msg)
	else:
		print("PASS: ", msg)


func _initialize() -> void:
	call_deferred("_run")


func _build_terrain_mesh(t: MiniTerrain, wx0: float, wz0: float, wx1: float, wz1: float, step := 2.0) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := int(roundf((wx1 - wx0) / step))
	var nz := int(roundf((wz1 - wz0) / step))
	for j in nz:
		for i in nx:
			var x0 := wx0 + i * step
			var x1 := x0 + step
			var z0 := wz0 + j * step
			var z1 := z0 + step
			var p00 := Vector3(x0, t.height(x0, z0), z0)
			var p10 := Vector3(x1, t.height(x1, z0), z0)
			var p11 := Vector3(x1, t.height(x1, z1), z1)
			var p01 := Vector3(x0, t.height(x0, z1), z1)
			var c_lawn := Color(0.36, 0.50, 0.24)
			var cx := 0.5 * (x0 + x1)
			var cz := 0.5 * (z0 + z1)
			# Color Rebecca St road, west sidewalk, and South/North parking lots for visual context!
			var col := c_lawn
			if cx >= 2070.5 and cx <= 2078.5:
				col = Color(0.22, 0.24, 0.27)  # Rebecca Street asphalt
			elif cx >= 2066.8 and cx <= 2069.2 and cz >= 480.0 and cz <= 586.0:
				col = Color(0.76, 0.74, 0.69)  # West concrete sidewalk
			elif cx >= 2044.8 and cx <= 2066.8 and cz >= 545.0 and cz <= 583.0:
				col = Color(0.26, 0.27, 0.30)  # South parking lot asphalt
			elif cx >= 2028.0 and cx <= 2067.0 and cz >= 460.0 and cz <= 490.0:
				col = Color(0.26, 0.27, 0.30)  # North parking lot asphalt
			st.set_color(col)
			st.add_vertex(p00); st.add_vertex(p10); st.add_vertex(p11)
			st.add_vertex(p00); st.add_vertex(p11); st.add_vertex(p01)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.92
	mi.material_override = mat
	return mi


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out_dir = arg.trim_prefix("--out=")
	var render_mode := not out_dir.is_empty()
	if render_mode:
		DirAccess.make_dir_recursive_absolute(out_dir)

	# Set global shader parameters if running standalone without main.tscn
	RenderingServer.global_shader_parameter_set("night", 0.0)
	RenderingServer.global_shader_parameter_set("weather_snow", 0.0)
	RenderingServer.global_shader_parameter_set("weather_wetness", 0.0)
	RenderingServer.global_shader_parameter_set("interact_wind", Vector2(0.15, 0.05))

	# 1. Load terrain slice & verify grading preserves Rebecca St while leveling building pads
	var terrain := MiniTerrain.new()
	terrain.load_slice(1980.0, 470.0, 2110.0, 615.0)
	var street_before := terrain.height(2074.5, 531.4)
	var sidewalk_before := terrain.height(2067.6, 517.2)
	Nicholtown.grade(terrain)
	var street_after := terrain.height(2074.5, 531.4)
	var sidewalk_after := terrain.height(2067.6, 517.2)
	var main_pad_y := terrain.height(2042.6, 531.4)
	var gym_pad_y := terrain.height(2030.7, 566.0)
	var shelter_pad_y := terrain.height(2033.9, 502.5)

	_check(absf(street_after - street_before) < 0.01,
		"Rebecca Street elevation preserved (%.3f -> %.3f)" % [street_before, street_after])
	_check(absf(sidewalk_after - sidewalk_before) < 0.05,
		"Rebecca St sidewalk elevation preserved (%.3f -> %.3f)" % [sidewalk_before, sidewalk_after])
	_check(absf(main_pad_y - 13.85) < 0.05,
		"Main center pad graded to 13.85 m (actual %.3f)" % main_pad_y)
	_check(absf(gym_pad_y - 13.00) < 0.05,
		"Gym wing pad graded to 13.00 m (actual %.3f)" % gym_pad_y)
	_check(absf(shelter_pad_y - 14.80) < 0.08,
		"North shelter pad graded to 14.80 m (actual %.3f)" % shelter_pad_y)

	# 2. Verify metadata, keep_rings, park exclusion, and floor_y queries
	var plan := Nicholtown.plan()
	_check(not plan.is_empty(), "nicholtown_center.json loaded")
	_check(bool(plan.get("ramp_verification", {}).get("ada_compliant", false)),
		"ADA ramp slope compliant (max %.2f%%)" % float(plan.get("ramp_verification", {}).get("max_slope_pct", 99.0)))
	var rings := Nicholtown.keep_rings()
	_check(rings.size() == 3, "keep_rings returns 3 campus exclusion polygons (%d)" % rings.size())
	_check(Nicholtown.exclude_park_prop(Vector2(2042.6, 531.4)), "exclude_park_prop suppresses props at main pin")
	_check(Nicholtown.exclude_park_prop(Vector2(2030.0, 566.0)), "exclude_park_prop suppresses props at gym wing")
	_check(not Nicholtown.exclude_park_prop(Vector2(2074.5, 531.4)), "exclude_park_prop leaves Rebecca Street clear")

	var fy_plaza := Nicholtown.floor_y(Vector2(2056.5, 536.5))
	var fy_porch := Nicholtown.floor_y(Vector2(2036.0, 544.0))
	var fy_off := Nicholtown.floor_y(Vector2(2085.0, 531.4))
	_check(not is_nan(fy_plaza) and absf(fy_plaza - 13.85) < 0.05, "floor_y on entry plaza == 13.85 (%.3f)" % fy_plaza)
	_check(not is_nan(fy_porch) and absf(fy_porch - 13.85) < 0.05, "floor_y on covered porch == 13.85 (%.3f)" % fy_porch)
	_check(is_nan(fy_off), "floor_y returns NAN outside paved surfaces")

	# 3. Build live 3D scene & mount NicholtownCenter.add()
	var host := Node3D.new()
	host.name = "VerifyWorld"
	root.add_child(host)
	var pooled_lights: Array[Vector3] = []
	var site := Nicholtown.add(host)
	_check(site != null, "Nicholtown.add() instantiated scene")
	if site == null:
		print("VERIFY SUMMARY: %d/%d checks passed" % [checks - failures.size(), checks])
		quit(1)
		return

	var bodies := site.find_children("*", "StaticBody3D", true, false)
	var meshes := site.find_children("*", "MeshInstance3D", true, false)
	var night_nodes := get_nodes_in_group("night_only")
	_check(bodies.size() >= 2, "StaticBody3D colliders created (%d)" % bodies.size())
	_check(meshes.size() >= 8, "Visual LOD meshes present (%d)" % meshes.size())
	_check(night_nodes.size() >= 1, "night_only glow mesh registered (%d)" % night_nodes.size())

	# Let physics server register StaticBody3D trimeshes
	await physics_frame
	await physics_frame
	await process_frame

	# 4. Physics raycast verification: continuous walkable ramp + solid walls + open entry plaza!
	var space := host.get_world_3d().direct_space_state
	var ramp_pts := [
		Vector2(2066.5, 517.2),  # sidewalk junction
		Vector2(2063.8, 521.5),  # ramp seg 1
		Vector2(2062.5, 527.2),  # mid landing 1
		Vector2(2061.4, 532.0),  # ramp seg 2
		Vector2(2060.3, 537.0),  # mid landing 2
		Vector2(2059.3, 541.0),  # ramp seg 3
		Vector2(2056.5, 543.5),  # lower entry plaza
		Vector2(2056.0, 536.7),  # front of double doors
		Vector2(2038.0, 544.0),  # covered south porch
		Vector2(2042.6, 550.5),  # gym breezeway walk
	]
	var ramp_hits := 0
	var prev_y := NAN
	var max_step_jump := 0.0
	for p: Vector2 in ramp_pts:
		var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 22.0, p.y), Vector3(p.x, 8.0, p.y))
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			ramp_hits += 1
			var hy: float = hit.position.y
			if not is_nan(prev_y):
				max_step_jump = maxf(max_step_jump, absf(hy - prev_y))
			prev_y = hy
		else:
			print("  MISS ramp/walk ray at ", p)
	_check(ramp_hits == ramp_pts.size(),
		"Physics raycast hits all %d/%d accessible walk/ramp/porch points" % [ramp_hits, ramp_pts.size()])

	# Wall collision test: horizontal ray into main building wall & gym wing must hit solid wall!
	var wall_q := PhysicsRayQueryParameters3D.create(Vector3(2058.0, 15.0, 536.7), Vector3(2048.0, 15.0, 536.7))
	var wall_hit := space.intersect_ray(wall_q)
	_check(not wall_hit.is_empty() and wall_hit.position.x > 2054.5,
		"Entrance facade solid wall blocks clipping (hit x=%.2f)" % (wall_hit.position.x if not wall_hit.is_empty() else -1.0))

	var gym_q := PhysicsRayQueryParameters3D.create(Vector3(2046.0, 15.0, 566.0), Vector3(2035.0, 15.0, 566.0))
	var gym_hit := space.intersect_ray(gym_q)
	_check(not gym_hit.is_empty() and gym_hit.position.x > 2041.0,
		"Gym wing east wall blocks clipping (hit x=%.2f)" % (gym_hit.position.x if not gym_hit.is_empty() else -1.0))

	# Open porch headroom test: horizontal ray along covered porch at chest height (y=15.0) must be clear!
	var porch_q := PhysicsRayQueryParameters3D.create(Vector3(2047.0, 15.0, 543.8), Vector3(2031.0, 15.0, 543.8))
	var porch_hit := space.intersect_ray(porch_q)
	_check(porch_hit.is_empty(),
		"Covered south porch walkway is clear and walkable (hit=%s)" % str(porch_hit.get("position", "none")))

	# 5. Optional visual rendering of 6 camera views
	if render_mode:
		root.size = Vector2i(1080, 720)
		root.content_scale_size = Vector2i(1080, 720)
		host.add_child(_build_terrain_mesh(terrain, 1988.0, 476.0, 2096.0, 604.0, 2.0))

		# Lighting & sky matching golden-afternoon Greenville sunlight
		var env := WorldEnvironment.new()
		var e := Environment.new()
		var sky := Sky.new()
		var sm := ProceduralSkyMaterial.new()
		sm.sky_top_color = Color(0.28, 0.52, 0.86)
		sm.sky_horizon_color = Color(0.76, 0.84, 0.92)
		sm.ground_horizon_color = Color(0.55, 0.60, 0.50)
		sky.sky_material = sm
		e.background_mode = Environment.BG_SKY
		e.sky = sky
		e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		e.ambient_light_energy = 0.65
		e.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.environment = e
		host.add_child(env)

		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-36.0, 42.0, 0.0)  # afternoon sun from SE lighting East & South facades!
		sun.light_energy = 1.45
		sun.light_color = Color(1.0, 0.97, 0.90)
		sun.shadow_enabled = true
		host.add_child(sun)

		var cam := Camera3D.new()
		cam.far = 1200.0
		host.add_child(cam)
		cam.make_current()

		var shots := [
			# [filename, eye_xz, eye_dy, target_xz, target_dy, fov, night_val]
			["01_street_sign_entry", Vector2(2073.5, 519.5), 1.65, Vector2(2052.5, 533.0), 2.30, 50.0, 0.0],
			["02_entry_closeup",     Vector2(2066.2, 531.5), 1.65, Vector2(2053.0, 535.0), 2.75, 52.0, 0.0],
			["03_sign_closeup",      Vector2(2069.5, 522.0), 1.55, Vector2(2064.2, 524.5), 1.80, 40.0, 0.0],
			["04_south_approach",    Vector2(2069.5, 571.3), 1.65, Vector2(2042.6, 536.0), 2.80, 50.0, 0.0],
			["05_aerial_campus",     Vector2(2098.0, 592.0), 28.0, Vector2(2038.0, 542.0), 1.00, 52.0, 0.0],
			["06_dusk_entry",        Vector2(2071.5, 522.5), 1.65, Vector2(2053.5, 534.5), 2.35, 50.0, 0.90],
		]

		for s in shots:
			var nval: float = s[6]
			RenderingServer.global_shader_parameter_set("night", nval)
			for gn in night_nodes:
				gn.visible = nval > 0.3
			if nval > 0.3:
				sm.sky_top_color = Color(0.04, 0.07, 0.16)
				sm.sky_horizon_color = Color(0.18, 0.14, 0.22)
				sun.light_energy = 0.22
				sun.light_color = Color(0.62, 0.70, 0.92)
				e.ambient_light_energy = 0.28
				# Add local warm point lights for dusk preview
				if host.get_node_or_null("DuskLights") == null:
					var dl := Node3D.new()
					dl.name = "DuskLights"
					for lt: Dictionary in plan.get("lights", []):
						var pl := OmniLight3D.new()
						pl.position = Vector3(lt.world[0], lt.world[1], lt.world[2])
						pl.light_color = Color(1.0, 0.80, 0.50)
						pl.light_energy = 2.6
						pl.omni_range = 14.0
						dl.add_child(pl)
					host.add_child(dl)
			var eye_xz: Vector2 = s[1]
			var tgt_xz: Vector2 = s[3]
			var eye := Vector3(eye_xz.x, terrain.height(eye_xz.x, eye_xz.y) + float(s[2]), eye_xz.y)
			var tgt := Vector3(tgt_xz.x, terrain.height(tgt_xz.x, tgt_xz.y) + float(s[4]), tgt_xz.y)
			cam.fov = float(s[5])
			cam.look_at_from_position(eye, tgt)
			for _f in 4:
				await process_frame
			await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			var p := out_dir.path_join(String(s[0]) + ".jpg")
			var err := shot.save_jpg(p, 0.92)
			print("CAPTURE ", s[0], " err=", err, " path=", p)

	print("VERIFY SUMMARY: %d/%d checks passed" % [checks - failures.size(), checks])
	quit(0 if failures.is_empty() else 1)
