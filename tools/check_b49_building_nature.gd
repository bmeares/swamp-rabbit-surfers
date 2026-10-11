extends SceneTree
# Isolated native material exercise and persistence regression; no world save/cache.
var out := "res://../build/b49-building-nature"
func _initialize(): call_deferred("run")
func run():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	root.size = Vector2i(1280, 800)
	var builder = load("res://world/world_builder.gd").new()
	var catalog = JSON.parse_string(FileAccess.get_file_as_string(builder.DT_CAT))
	var heroes = JSON.parse_string(FileAccess.get_file_as_string(builder.DT_HERO_FACADES)).entries
	var count := 0
	var facade_hosts: Array[Node3D] = []
	for hero in heroes:
		if hero.style not in ["marble_fins", "glass", "office"]: continue
		assert(hero.style in builder.DT_PERSISTENT_STYLES)
		var b = catalog.buildings.filter(func(entry): return entry.slug == hero.massing_slug)[0]
		builder.dt_hero_skins[b.slug] = [hero]
		var key := Vector2i(b.tile[0], b.tile[1])
		builder.dt_tiles[key] = {"b": [b]}
		assert(hero.model in builder._dt_far_paths(key))
		var host := Node3D.new()
		builder._dt_hero_add(b, host, true)
		var skin = host.get_node("hero_facade_" + hero.id)
		assert(skin != null)
		for m in skin.find_children("*", "MeshInstance3D", true, false):
			assert(m.visibility_range_end == builder._dt_far_range())
			assert(m.material_override.shader.resource_path == "res://world/hero_masonry.gdshader")
		host.position.x = count * 85.0
		host.visible = false
		root.add_child(host)
		facade_hosts.append(host)
		count += 1
	assert(count == 3)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("95bad2")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.65
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -30, 0)
	root.add_child(sun)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	var canopy = load("res://world/canopy.gd")
	for idx in 3:
		var id: String = ["willow_oak_young", "river_birch_young", "crepe_myrtle_young"][idx]
		var path: String = canopy.DIR + id + ".glb"
		var tree = load(path).instantiate()
		tree.position.x = idx * 7.0
		for m in tree.find_children("*", "MeshInstance3D", true, false):
			m.material_override = canopy.material(path, "summer")
		root.add_child(tree)
	var grass = load("res://assets/v2/foliage/grass_cluster_1.glb").instantiate()
	for mesh in grass.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = builder._wind_mat(mesh, "res://assets/v2/foliage/grass_cluster_1.glb")
	grass.position = Vector3(9, 0, 3)
	root.add_child(grass)
	camera.position = Vector3(11, 4, 17)
	camera.look_at(Vector3(7, 3.5, 0))
	for i in 6: await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("nature-materials.png"))
		for host in facade_hosts: host.visible = true
		camera.position = Vector3(100, 85, 180)
		camera.look_at(Vector3(95, 30, 0))
		for i in 6: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("facade-materials.png"))
	print("PASS: 3 facade styles persist with far readiness; canopy and groundcover runtime materials exercised")
	builder.free()
	quit()
