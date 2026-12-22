# Focused WP11 guard: each authored downtown skin attaches to its matched city massing.
# Run: godot --headless --path game -s ../tools/check_v3_hero_facades.gd
extends SceneTree

func _initialize():
	var world: Node3D = load("res://world/world_builder.gd").new()
	world._dt_load()
	var entries: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/v3_hero_facades.json")).entries
	var catalog_entries := entries
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="): only = arg.trim_prefix("--only=")
	if not only.is_empty(): entries = entries.filter(func(hero): return hero.id in only.split(","))
	var failures := 0
	for hero: Dictionary in entries:
		var slug: String = hero.massing_slug
		var key := Vector2i.ZERO
		var index := -1
		for tile_key: Vector2i in world.dt_tiles:
			for i in world.dt_tiles[tile_key].b.size():
				if world.dt_tiles[tile_key].b[i].slug == slug:
					key = tile_key
					index = i
		if index < 0 or not world.dt_hero_skins.has(slug):
			print("HERO_FACADE %s missing matched massing FAIL" % hero.id)
			failures += 1
			continue
		var holder := Node3D.new()
		world._dt_add(key, holder, index)
		var skins: Array[Node] = holder.find_children("hero_facade_*", "Node3D", true, false)
		var expected_ids := []
		for catalog_hero: Dictionary in catalog_entries:
			if catalog_hero.massing_slug == slug:
				expected_ids.append(catalog_hero.id)
		var actual_ids := []
		var meshes: Array[Node] = []
		for skin in skins:
			actual_ids.append(skin.name.trim_prefix("hero_facade_"))
			if skin.name == "hero_facade_" + hero.id:
				meshes = skin.find_children("*", "MeshInstance3D", true, false)
		expected_ids.sort()
		actual_ids.sort()
		var ok := actual_ids == expected_ids and not meshes.is_empty()
		print("HERO_FACADE %s slug=%s meshes=%d %s" % [hero.id, slug, meshes.size(), "PASS" if ok else "FAIL"])
		failures += int(not ok)
		holder.free()
	# The December buildings stand in for a whole City block: one near and one far model, and a hull to ride against.
	var whole := 0
	for tile_key: Vector2i in world.dt_tiles:
		for i in world.dt_tiles[tile_key].b.size():
			var slug: String = world.dt_tiles[tile_key].b[i].slug
			if not world.dt_whole.has(slug) or world.dt_skip.has(slug): continue
			var holder := Node3D.new()
			world._dt_add(tile_key, holder, i)
			var drawn := holder.find_children("december_*", "MeshInstance3D", true, false).size()
			var hulls := holder.find_children("*", "CollisionShape3D", true, false).size()
			if drawn < 2 or hulls == 0:
				print("DECEMBER %s meshes=%d hulls=%d FAIL" % [slug, drawn, hulls])
				failures += 1
			whole += 1
			holder.free()
	print("DECEMBER count=%d" % whole)
	if whole != world.dt_whole.size(): failures += 1
	world.free()
	print("HERO_FACADE count=%d failures=%d %s" % [entries.size(), failures, "PASS" if failures == 0 else "FAIL"])
	quit(0 if failures == 0 else 1)
