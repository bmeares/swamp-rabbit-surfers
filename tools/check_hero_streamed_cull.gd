extends SceneTree
func _initialize(): call_deferred("run")
func triangles(mesh: Mesh) -> int:
	var n := 0
	for si in mesh.get_surface_count():
		var arrays = mesh.surface_get_arrays(si)
		var index = arrays[Mesh.ARRAY_INDEX]
		n += index.size()/3 if index != null and index.size()>0 else arrays[Mesh.ARRAY_VERTEX].size()/3
	return n
func run():
	var world = load("res://world/world_builder.gd").new()
	var heroes = JSON.parse_string(FileAccess.get_file_as_string(world.DT_HERO_FACADES)).entries
	var catalog = JSON.parse_string(FileAccess.get_file_as_string(world.DT_CAT)).buildings
	var culls = JSON.parse_string(FileAccess.get_file_as_string(world.HERO_CULL)).massings
	var b = catalog.filter(func(entry): return entry.slug == "dt_p0088_m0416")[0]
	world.dt_hero_skins[b.slug] = heroes.filter(func(hero): return hero.massing_slug == b.slug)
	for path in [b.path, b.lod1]:
		var host: Node3D = load(path).instantiate()
		var source := {}
		var expected_total := 0
		for mi in host.find_children("*", "MeshInstance3D", true, false):
			var key: String = str(host.get_path_to(mi))
			var dropped := 0
			for si in mi.mesh.get_surface_count(): dropped += culls.get(path,{}).get("%s:%d" % [key,si],[]).size()
			source[key] = {"mesh":mi.mesh,"original":triangles(mi.mesh),"dropped":dropped}
			expected_total += dropped
		assert(expected_total > 0)
		# Match production order: rename first, apply cleanup second. Cold cache
		# previously missed all cull keys, then contaminated later audit instances.
		world._dt_meshes(host,b.slug + ("_lod1" if path == b.lod1 else ""),0,900)
		world._dt_hero_base(b,host)
		for mi in host.find_children("*", "MeshInstance3D", true, false):
			var key: String = mi.get_meta("hero_source_node")
			assert(triangles(mi.mesh) == source[key].original - source[key].dropped)
		host.free()
		var raw: Node3D = load(path).instantiate()
		world._dt_hero_base(b,raw)
		for mi in raw.find_children("*", "MeshInstance3D", true, false):
			var key: String = str(raw.get_path_to(mi))
			assert(triangles(mi.mesh) == source[key].original-source[key].dropped)
		raw.free()
		print("HERO_STREAM_CULL ",path.get_file()," removed triangles=",expected_total)
	# Run the geometric skin audit after the production streaming order has
	# populated the shared mesh cache. Do not prime it with an audit first.
	world.dt_list = [b]
	var audit = load("res://../tools/geometry_audit.gd").new()
	audit.w = world
	audit.hero_skins(false)
	for finding in audit.findings:
		assert(finding.kind not in ["skin_zfight", "skin_poke", "skin_gap", "skin_inverted"], str(finding))
	print("HERO_STREAM_AUDIT findings=",audit.findings.size())
	world.free()
	print("PASS: streamed rename-first and audit raw-first hosts share correctly culled hero meshes at both LODs")
	quit()
