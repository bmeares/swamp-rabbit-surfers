extends RefCounted
## A saved game on the disk.

# Written beside the old one first, so that a crash or an empty battery in the middle of it leaves the last good one.
# On a full disk there is no room for that: then over the old one, whose place is not given up before the new one is in.
static func write(path: String, save: Dictionary) -> bool:
	var bytes := JSON.stringify(save).to_utf8_buffer()
	if _put(path + ".new", FileAccess.WRITE, bytes): return DirAccess.rename_absolute(path + ".new", path) == OK
	DirAccess.remove_absolute(path + ".new")
	var old := FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()
	if old.is_empty(): return false
	if _put(path, FileAccess.READ_WRITE, bytes): return true
	_put(path, FileAccess.READ_WRITE, old)
	return false

# Only reading it back tells whether it is all there: when just the last block finds no room, no error is reported.
static func _put(path: String, mode: int, bytes: PackedByteArray) -> bool:
	var file := FileAccess.open(path, mode)
	if file == null: return false
	file.store_buffer(bytes)
	if file.get_length() > bytes.size(): file.resize(bytes.size())
	file.close()
	return FileAccess.get_file_as_bytes(path) == bytes

# The game in a file, or null.
static func read(path: String):
	var save = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not save is Dictionary: return null
	# Until 2.66.1 a game left through the title screen kept its clock standing still for good. Only a clock the player has
	# stopped in the pause menu ("stopped", since then) stays where it is.
	var clock = save.get("time")
	if clock is Dictionary and not clock.has("stopped"): clock.frozen = false
	return save

# Before a new version writes into the saved games for the first time, each of them is put aside as it was.
static func keep_copies(version: String):
	var shelf := "user://saves_before_%s/" % version
	if version == "" or DirAccess.dir_exists_absolute(shelf): return
	var games: Array = range(1, 7).map(func(i): return "slot_%d.json" % i).filter(func(name): return FileAccess.file_exists("user://" + name))
	if games.is_empty() or DirAccess.make_dir_absolute(shelf) != OK: return
	for name: String in games: DirAccess.copy_absolute("user://" + name, shelf + name)
