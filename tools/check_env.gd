# Sky and time: golden_hour.tres loads; sun elevation at 06:00 / 12:00 / 18:30 / 23:00 (fall), winter noon
# lower than summer noon; one game day ~5130 real s with the evening golden hour + dusk ~1080 s and night
# ~450 s; stars only once the sun is below -6 deg; moon light on at night only; one sky shader (sky.gdshader,
# clouds on) with no auto exposure: the exposure/ambient curve (env.LOOK) rises monotonically into the night and
# the ambient falls; depth fog on for every renderer; Low (and mobile) drop SDFGI/SSR/volumetric fog; LOD
# threshold per quality; settings round trip; env state round trip.
# Run: godot --headless --path game -s ../tools/check_env.gd
extends SceneTree

func _initialize(): call_deferred("run")

func run():
	var bad := 0
	var res: Environment = load("res://world/golden_hour.tres")
	print("golden_hour.tres loaded=%s sky=%s tonemap=%d renderer=%s" % [res != null, res.sky.sky_material.get_class() if res else "-", res.tonemap_mode if res else -1, RenderingServer.get_current_rendering_method()])
	bad += int(res == null or not res.sky.sky_material is ShaderMaterial or res.sky.sky_material.shader.resource_path != "res://world/sky.gdshader" or res.tonemap_mode not in [Environment.TONE_MAPPER_ACES, Environment.TONE_MAPPER_AGX])
	var env: Node3D = load("res://world/env.gd").new()
	root.add_child(env)
	var want := {6.0: [-30.0, -5.0], 12.0: [40.0, 55.0], 18.5: [2.0, 12.0], 23.0: [-60.0, -20.0]}
	for h in want:
		env.set_hour(h)
		var e: float = env.sun_elevation()
		var stars: float = env.stars_alpha()
		var sky: ShaderMaterial = env.world_env.environment.sky.sky_material
		var ex: float = env.world_env.camera_attributes.exposure_multiplier
		print("%05.2f sun elev=%6.1f az=%5.1f stars=%.2f (sky %s) moon_light=%s (%.3f) night=%.2f exposure=%.2f ambient=%.2f clouds=%s" % [h, e, env.solar(h).y, stars, sky.get_shader_parameter("stars"), env.moon.visible, env.moon.light_energy, env.night, ex, env.world_env.environment.ambient_light_energy, sky.get_shader_parameter("use_clouds")])
		bad += int(e < want[h][0] or e > want[h][1] or (stars > 0.0) != (e < -6.0) or env.moon.visible != (e < -2.0))
		bad += int(sky != env.sky_mat or (sky.get_shader_parameter("use_clouds") != null and not sky.get_shader_parameter("use_clouds")) or env.world_env.camera_attributes.auto_exposure_enabled or not env.world_env.environment.fog_enabled)
	var prev := [0.0, INF]
	for row in env.LOOK:  # rows ascend in elevation: exposure falls and ambient rises toward noon
		bad += int(row.e <= prev[0] - 1000.0 or row.exp > prev[1] + 1e-6)
		prev = [row.e, row.exp]
	var lo: Dictionary = env.look_at_elevation(-30.0)
	var hi: Dictionary = env.look_at_elevation(60.0)
	print("exposure night %.2f noon %.2f, ambient night %.2f noon %.2f" % [lo.exp, hi.exp, lo.amb_e, hi.amb_e])
	bad += int(lo.exp <= hi.exp or lo.amb_e >= hi.amb_e)
	# Night surfaces remain readable without flattening daylight or adding lights.
	bad += int(lo.amb_e < .27 or lo.amb_e > .35 or lo.amb.b < .55)
	bad += int(absf(hi.amb_e - .50) > .01 or absf(hi.exp - 1.0) > .01)
	bad += int(not env.moon.visible or env.moon.light_energy <= 0.0)  # still 23:00
	var md: MeshInstance3D = env.moon_disk
	print("moon disk: mesh=%s visible at 23:00=%s phase=%s; star panorama in the sky=%s" % [md.mesh != null, md.visible, md.material_override.get_shader_parameter("phase") if md.mesh else -1.0, env.night_sky.get_shader_parameter("use_tex")])
	bad += int(ResourceLoader.exists("res://assets/v2/sky/moon.glb") and (md.mesh == null or not md.visible)) + int(ResourceLoader.exists("res://assets/v2/sky/stars.png") and env.night_sky.get_shader_parameter("use_tex") != null and not env.night_sky.get_shader_parameter("use_tex"))
	env.set_season("summer")
	var su: float = env.solar(13.45).x
	env.set_season("winter")
	var wi: float = env.solar(12.45).x
	print("noon elevation summer=%.1f winter=%.1f" % [su, wi])
	bad += int(wi >= su - 30.0)
	env.set_season("fall")
	var total := 0.0
	var dusk := 0.0
	var nite := 0.0
	for i in 2400:
		var h := i * 0.01
		var s: float = env.secs_per_hour(h) * 0.01
		total += s
		if env.band(h) == "dusk": dusk += s
		if env.band(h) == "night": nite += s
	print("real seconds per game day=%.0f evening golden hour+dusk (15..-2 deg)=%.0f night=%.0f" % [total, dusk, nite])
	bad += int(absf(total - 5130) > 90 or absf(dusk - 1080) > 45 or absf(nite - 450) > 45)
	for c in [["Low", "forward_plus"], ["High", "forward_plus"], ["Ultra", "forward_plus"], ["Ultra", "mobile"]]:  # perf round: Low / High / Ultra
		env.apply(c[0], c[1])
		var e: Environment = env.world_env.environment
		var heavy := [e.sdfgi_enabled, e.ssr_enabled, e.volumetric_fog_enabled]
		print("%-6s %-12s sdfgi=%s ssr=%s volfog=%s ssao=%s glow=%s dof=%s lod_px=%.0f" % [c[0], c[1], heavy[0], heavy[1], heavy[2], e.ssao_enabled, e.glow_enabled, env.world_env.camera_attributes.dof_blur_far_enabled, env.lod_px])
		bad += int((c[0] == "Low" or c[1] == "mobile") != (heavy == [false, false, false]))
		bad += int(env.lod_px != (8.0 if c[0] == "Low" or c[1] == "mobile" else {"High": 4.0, "Ultra": 2.0}[c[0]]))
	# world-content round: desktop Low / High on the Mobile renderer (project default), Ultra on Forward+
	var rmap := {"Low": env.renderer_of("Low"), "High": env.renderer_of("High"), "Ultra": env.renderer_of("Ultra")}
	var pdef: String = ProjectSettings.get_setting("rendering/renderer/rendering_method", "")
	print("renderers by tier %s, project default %s" % [rmap, pdef])
	bad += int(rmap != {"Low": "mobile", "High": "mobile", "Ultra": "forward_plus"} or pdef != "mobile")
	# b35 integration: the 12 GB Ultra gate was lifted (env.gd: "Ultra even on a lower-memory system; renderer-specific
	# effects stay gated"), so every tier is honoured as chosen and Settings shows no memory note
	var gate := [env.effective_quality("Ultra", 8.0), env.effective_quality("Ultra", 16.0), env.effective_quality("High", 8.0), env.effective_quality("Low", 4.0)]
	print("quality honoured as chosen (Ultra 8 / 16 GB, High 8, Low 4) %s, note at 8 GB \"%s\"" % [gate, env.ultra_note(8.0)])
	bad += int(gate != ["Ultra", "Ultra", "High", "Low"] or env.ultra_note(8.0) != "")
	var old := FileAccess.get_file_as_string(env.SETTINGS) if FileAccess.file_exists(env.SETTINGS) else ""
	env.save_quality("Low")
	var back: String = env.load_quality()
	if old: FileAccess.open(env.SETTINGS, FileAccess.WRITE).store_string(old)
	else: DirAccess.remove_absolute(env.SETTINGS)
	env.set_season("winter")
	env.set_hour(7.25)
	env.frozen = true
	var st = JSON.parse_string(JSON.stringify(env.state()))
	var env2: Node3D = load("res://world/env.gd").new()
	env2.load_state(st)
	print("settings.json round trip: %s; state round trip %s -> season=%s hour=%.2f frozen=%s" % [back, st, env2.season, env2.hour, env2.frozen])
	bad += int(back != "Low" or env2.season != "winter" or absf(env2.hour - 7.25) > 0.01 or not env2.frozen)
	env2.free()
	print("PASS" if bad == 0 else "FAIL")
	quit(bad)
