extends RefCounted
# b40 FEEL settings (user://settings.json, next to display_prefs / Audio's volumes). Read once, cached; setters write through.
#   "sprint_toggle"  false = hold Shift / L3 to sprint (default); true = press once to start, again (or stopping) to end
#   "reduce_motion"  true = no sprint FOV kick, no speed lines, no camera roll, no landing squash (the rider still leans)
const SETTINGS := "user://settings.json"
static var _cache := {}
static var _loaded := false

static func _read() -> Dictionary:
	if not _loaded:
		_loaded = true
		var s = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS)) if FileAccess.file_exists(SETTINGS) else null
		_cache = s if s is Dictionary else {}
	return _cache

static func _write(key: String, v):
	var s = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS)) if FileAccess.file_exists(SETTINGS) else null
	var cur: Dictionary = s if s is Dictionary else {}
	cur[key] = v
	var f := FileAccess.open(SETTINGS, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(cur))
	_cache = cur
	_loaded = true

static func sprint_toggle() -> bool:
	return bool(_read().get("sprint_toggle", false))

static func set_sprint_toggle(on: bool):
	_write("sprint_toggle", on)

static func reduce_motion() -> bool:
	return bool(_read().get("reduce_motion", false))

static func set_reduce_motion(on: bool):
	_write("reduce_motion", on)

static func reload():  # after something else rewrote settings.json wholesale
	_loaded = false
