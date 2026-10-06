# Diagnostic for a real Launch-to-title run. Invoke with Godot's normal renderer;
# the caller supplies an isolated XDG_DATA_HOME and a quiet machine.
extends SceneTree

var milestones := {}

func _node_added(node: Node) -> void:
	if node.name in ["Main", "World", "Terrain", "FallsDistrict", "Zoo"] and not milestones.has(node.name):
		milestones[node.name] = Time.get_ticks_msec()

func _initialize() -> void:
	var start_ms := Time.get_ticks_msec()
	var user_dir := OS.get_user_data_dir()
	var prelaunch_cache := {
		"build_files": DirAccess.get_files_at("user://cache/build").size()
			if DirAccess.dir_exists_absolute("user://cache/build") else 0,
		"tile_entries": (DirAccess.get_files_at("user://cache/tiles").size()
			+ DirAccess.get_directories_at("user://cache/tiles").size())
			if DirAccess.dir_exists_absolute("user://cache/tiles") else 0,
	}
	print("V3_PROFILE_PRELAUNCH user_dir=%s build_files=%d tile_entries=%d" % [
		user_dir, prelaunch_cache.build_files, prelaunch_cache.tile_entries])
	var requested_quality := OS.get_environment("SRS_PROFILE_QUALITY")
	load("res://world/env.gd").save_quality(requested_quality if requested_quality in ["Basic","Low","High","Ultra"] else "Low")
	node_added.connect(_node_added)
	var main: Node = load("res://main.tscn").instantiate()
	var scene_loaded_ms := Time.get_ticks_msec()
	root.add_child(main)
	var deadline := Time.get_ticks_msec() + 120000
	while (main.menus == null or main.menus.title_ui == null) and Time.get_ticks_msec() < deadline:
		await process_frame
	var title_ms := Time.get_ticks_msec()
	await main.begin(false)
	while not main.world_ready and Time.get_ticks_msec() < deadline:
		await process_frame
	var world_ready_ms := Time.get_ticks_msec()
	var world: Node = main.get_node_or_null("World")
	var result := {
		"complete": main.menus != null and main.world_ready,
		"process_to_script_ms": start_ms,
		"user_data_dir": user_dir,
		"prelaunch_cache": prelaunch_cache,
		"scene_load_ms": scene_loaded_ms - start_ms,
		"title_ms": title_ms,
		"world_ready_ms": world_ready_ms,
		"milestones_ms": milestones,
		"world_stages_ms": world.stats.get("ms", {}) if world else {},
		"scatter_stages_ms": world.stats.get("scatter_stages_ms", {}) if world else {},
		"world_stage_memory_mb": world.stats.get("mem", {}) if world else {},
		"build_cache": world.stats.get("build_cache", "") if world else "",
		"build_cache_path": world._bc_path if world else "",
		"tiles_built": world.stats.get("tiles_built", 0) if world else 0,
		"video_memory_mib": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		"renderer": RenderingServer.get_current_rendering_method(),
		"adapter": RenderingServer.get_video_adapter_name(),
	}
	var scatter_points_path := OS.get_environment("SRS_SCATTER_POINTS")
	if world and not scatter_points_path.is_empty():
		var points := FileAccess.open(scatter_points_path, FileAccess.WRITE)
		if points:
			points.store_line("species,x,z")
			var point_count := 0
			for species in world.nature:
				for transform: Transform3D in world.nature[species]:
					points.store_line("%s,%.5f,%.5f" % [species, transform.origin.x, transform.origin.z])
					point_count += 1
			points.close()
			result["scatter_points"] = {"path": scatter_points_path, "count": point_count}
	print("V3_LAUNCH_PROFILE ", JSON.stringify(result))
	quit(0 if result.complete else 1)
