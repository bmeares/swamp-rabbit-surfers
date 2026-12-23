extends RefCounted
## The Steam Deck's graphics, prepared in advance.
##
## New art brings new shaders. Built in front of the player, each one stands the picture still, some for a second. So a
## release carries the finished ones (tools/steamdeck/bake_graphics.py writes data/deck_graphics). The engine reads its
## cache before any script runs, so they are put in place right before the one restart of a new version (draw_thread.gd).
## They fit exactly one engine, chip and driver. Everywhere else the engine builds its own, as always.
const DIR := "res://data/deck_graphics/"
const PIPELINES := "user://vulkan/"
const SHADERS := "user://shader_cache/"
const SPARE := 16 * 1048576     # bytes that stay free on the disk beside them: her saved games need room, too
const READ_ONLY := FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_READ_GROUP | FileAccess.UNIX_READ_OTHER

# In words, for the log. Only an answer that begins with "installed" is worth a restart.
static func install() -> String:
	var book = JSON.parse_string(FileAccess.get_file_as_string(DIR + "manifest.json")) if FileAccess.file_exists(DIR + "manifest.json") else null
	if not book is Dictionary: return "none shipped"
	if str(book.get("engine", "")) != engine(): return "made for another engine"
	var device := RenderingServer.get_rendering_device()
	if device == null: return "no graphics device"
	var driver := device.get_device_pipeline_cache_uuid()      # "c59f…881e-driver-109056099": the cache's id and the driver's version
	for entry: Dictionary in book.get("entries", []):
		if str(entry.get("renderer", "")) != RenderingServer.get_current_rendering_method(): continue
		if "%s-driver-%d" % [entry.get("uuid", ""), int(entry.get("driver", 0))] != driver: continue
		var target := PIPELINES + str(entry.target).get_file()
		var disk := DirAccess.open("user://")
		if disk == null or disk.get_space_left() < int(entry.bytes) + _missing_bytes(book.get("shaders", {})) + SPARE: return "no room"
		var fresh := _shaders(book.get("shaders", {}))
		if fresh < 0: return "shaders damaged"
		if FileAccess.file_exists(target) and FileAccess.get_sha256(target) == str(entry.sha256):
			return "already here" if fresh == 0 else "installed %d shaders" % fresh
		var packed := FileAccess.get_file_as_bytes(DIR + "pipelines.bin")
		if _sha(packed) != str(entry.compressed_sha256): return "pipelines damaged"
		var data := packed.decompress_dynamic(int(entry.bytes) + 64, FileAccess.COMPRESSION_GZIP)
		if data.size() != int(entry.bytes) or _sha(data) != str(entry.sha256): return "pipelines damaged"
		if not _put(target, data): return "no room"
		# On its way out the engine writes what it has learned in this short start over the file. Not this time.
		FileAccess.set_unix_permissions(target, READ_ONLY)
		return "installed %d shaders and %.1f MB of pipelines" % [fresh, data.size() / 1048576.0]
	return "made for another driver than " + driver

# From the start after that one the engine may add to its cache again.
static func unlock():
	for file in DirAccess.get_files_at(PIPELINES):
		var path := PIPELINES + file
		if file.ends_with(".cache") and FileAccess.get_unix_permissions(path) == READ_ONLY:
			FileAccess.set_unix_permissions(path, READ_ONLY | FileAccess.UNIX_WRITE_OWNER)

# What `godot --version` prints.
static func engine() -> String:
	var v := Engine.get_version_info()
	return "%d.%d%s.%s.%s.%s" % [v.major, v.minor, ".%d" % v.patch if v.patch > 0 else "", v.status, v.build, str(v.hash).left(9)]

static func _missing(entries: Dictionary) -> Array:
	return entries.keys().filter(func(name): return not FileAccess.file_exists(SHADERS + name))

static func _missing_bytes(list: Dictionary) -> int:
	var entries: Dictionary = list.get("entries", {})
	return _missing(entries).reduce(func(sum: int, name: String): return sum + int(entries[name].bytes), 0)

# Puts the missing ones beside the player's own; the names are fingerprints of the source. How many, or -1.
static func _shaders(list: Dictionary) -> int:
	var entries: Dictionary = list.get("entries", {})
	var missing := _missing(entries)
	if missing.is_empty(): return 0
	if FileAccess.get_sha256(DIR + "shaders.bin") != str(list.get("sha256", "")): return -1
	var archive := ZIPReader.new()
	if archive.open(DIR + "shaders.bin") != OK: return -1
	for name: String in missing:
		var data := archive.read_file(name)
		if data.size() != int(entries[name].bytes) or not _put(SHADERS + name, data): return -1
	archive.close()
	return missing.size()

static func _put(path: String, data: PackedByteArray) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path + ".new", FileAccess.WRITE)
	if file == null: return false
	var ok := file.store_buffer(data)
	file.close()
	return ok and DirAccess.rename_absolute(path + ".new", path) == OK

static func _sha(data: PackedByteArray) -> String:
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	if not data.is_empty(): hashing.update(data)
	return hashing.finish().hex_encode()
