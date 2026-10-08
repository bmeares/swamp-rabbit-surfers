extends SceneTree
# b40 CANOPY probe (headless): boots the world at Falls Park, then reports which shader every tree MultiMesh draws with,
# the foliage_mats shaders, and (with -- --canopy) that the canopy meshes / impostors / season colours are bound.
# godot --headless --path game -s res://../tools/probe_b40_canopy.gd -- [--canopy] [--season=fall]
var host: Node
var w: Node

func _initialize(): call_deferred("run")

func settle(secs: float):
	var t := Time.get_ticks_msec() + secs * 1000.0
	for i in 20: await process_frame
	while w and w.has_method("stream_pending") and w.stream_pending() > 0 and Time.get_ticks_msec() < t:
		await process_frame
	for i in 24: await process_frame

func run():
	var season := "summer"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--season="): season = a.trim_prefix("--season=")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	if host.menus.title_ui: host.menus.hide_title()
	host.env.load_state({"season": season, "hour": 15.0, "frozen": true})
	w = host.get_node("World")
	w.stream_focus = Vector2(0.0, 95.0)
	w.stream([Vector2(0.0, 95.0)])
	await settle(60)
	for i in 90: await process_frame  # Interact's shader swap runs once a second
	var C = load("res://world/canopy.gd")
	print("CANOPY on=", C.on(), " season=", w.season)
	var shaders := {}
	var meshes := {}
	var bad := 0
	for mmi: MultiMeshInstance3D in w.find_children("nature_*", "MultiMeshInstance3D", true, false):
		var m = mmi.material_override
		var sp: String = m.shader.resource_path if m is ShaderMaterial and m.shader else str(m)
		shaders[sp] = shaders.get(sp, 0) + 1
		if mmi.multimesh and mmi.multimesh.mesh:
			var mp: String = mmi.multimesh.mesh.resource_path.get_file() if mmi.multimesh.mesh.resource_path != "" else mmi.multimesh.mesh.get_class()
			meshes[mp] = meshes.get(mp, 0) + 1
		if C.on() and String(mmi.name).contains("oak") and not String(mmi.name).contains("card") and sp.find("canopy") < 0:
			bad += 1
	print("CANOPY tree MMI shaders: ", shaders)
	print("CANOPY tree MMI meshes: ", meshes.keys().slice(0, 30))
	var fm := {}
	for k in w.foliage_mats:
		var m: ShaderMaterial = w.foliage_mats[k]
		fm[k.get_file() + " -> " + m.shader.resource_path.get_file()] = true
		if String(k).begins_with("impostor:"):
			print("CANOPY imp ", k, " shader=", m.shader.resource_path.get_file(), " atlas=", m.get_meta("atlas", "?"), " albedo=", m.get_shader_parameter("albedo_tex").resource_path if m.get_shader_parameter("albedo_tex") else null, " tint=", m.get_shader_parameter("season_tint"), " mix=", m.get_shader_parameter("tint_mix"))
	print("CANOPY foliage_mats: ", fm.keys().slice(0, 40))
	if C.on():
		for k in C.mats:
			var m: ShaderMaterial = C.mats[k]
			print("CANOPY mat ", k.get_file(), " shader=", m.shader.resource_path.get_file(), " leaf=", m.get_shader_parameter("leaf_color"), " thin=", m.get_shader_parameter("thin"))
	print("CANOPY bad=", bad)
	var lay := {}
	for mmi: MultiMeshInstance3D in w.find_children("*", "MultiMeshInstance3D", true, false):
		var mp: String = mmi.multimesh.mesh.resource_path if mmi.multimesh and mmi.multimesh.mesh else ""
		if String(mmi.name).contains("shrub") or mp.contains("shrub"):
			var k := "%s layers=%d" % [String(mmi.name).rsplit("_", true, 2)[0], mmi.layers]
			lay[k] = lay.get(k, 0) + 1
	print("CANOPY shrub MMIs: ", lay)
	print("CANOPY DONE")
	quit(0)
