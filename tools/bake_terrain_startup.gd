extends SceneTree
# Rebuild a lossless post-_init terrain raster from the original constructor.
# Run with isolated XDG and -- --write; without it this only verifies output.
const TERRAIN := "res://world/terrain.gd"

func _initialize():
	call_deferred("run")

func run():
	for node in root.get_children():
		node.process_mode = Node.PROCESS_MODE_DISABLED
	var script: Script = load(TERRAIN)
	var began := Time.get_ticks_msec()
	var hashes: Dictionary = script.startup_source_hashes()
	if not script.startup_sources().all(func(path): return FileAccess.file_exists(path)) or hashes.values().any(func(value): return not value is String or value.length() != 32) or script.get_source_code().md5_text() != hashes[TERRAIN]:
		push_error("Terrain startup bake requires every original source file")
		quit(1)
		return
	var terrain: Node3D = script.new(false)
	terrain.server = true
	var raw: PackedByteArray = terrain.img.get_data()
	var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var state := var_to_bytes({"lake_levels": terrain.lake_levels, "srt_slot": terrain.srt_slot})
	var metadata := {"schema": script.STARTUP_SCHEMA, "compression": "zstd", "format": Image.FORMAT_RH,
		"cols": terrain.img.get_width(), "rows": terrain.img.get_height(), "raw_bytes": raw.size(),
		"compressed_bytes": packed.size(), "sha256": script._startup_sha(packed), "source_files": hashes,
		"state_encoding": "godot4-variant", "state": state.hex_encode(), "state_sha256": script._startup_sha(state)}
	if raw != packed.decompress(raw.size(), FileAccess.COMPRESSION_ZSTD) or hashes != script.startup_source_hashes():
		push_error("Terrain startup bake changed inputs or failed its lossless round trip")
		terrain.free()
		quit(1)
		return
	var write := "--write" in OS.get_cmdline_user_args()
	var encoded := JSON.stringify(metadata, "\t", true, true) + "\n"
	var same := FileAccess.file_exists(script.STARTUP_RASTER) and FileAccess.file_exists(script.STARTUP_META)
	if same:
		same = FileAccess.get_file_as_bytes(script.STARTUP_RASTER) == packed and FileAccess.get_file_as_string(script.STARTUP_META) == encoded
	if write and not same:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(script.STARTUP_RASTER.get_base_dir()))
		var raster := FileAccess.open(script.STARTUP_RASTER + ".tmp", FileAccess.WRITE)
		var sidecar := FileAccess.open(script.STARTUP_META + ".tmp", FileAccess.WRITE)
		if raster == null or sidecar == null:
			push_error("Could not open terrain startup bake output")
			terrain.free()
			quit(1)
			return
		raster.store_buffer(packed)
		raster.close()
		sidecar.store_string(encoded)
		sidecar.close()
		if DirAccess.rename_absolute(ProjectSettings.globalize_path(script.STARTUP_RASTER + ".tmp"), ProjectSettings.globalize_path(script.STARTUP_RASTER)) != OK or DirAccess.rename_absolute(ProjectSettings.globalize_path(script.STARTUP_META + ".tmp"), ProjectSettings.globalize_path(script.STARTUP_META)) != OK:
			push_error("Could not publish terrain startup bake")
			terrain.free()
			quit(1)
			return
		same = true
	print("TERRAIN_STARTUP_BAKE ", "PASS" if same else "STALE", " write=", write, " raw=", raw.size(), " packed=", packed.size(), " lakes=", terrain.lake_levels.size(), " elapsed_ms=", Time.get_ticks_msec() - began)
	terrain.free()
	quit(0 if same else 1)
