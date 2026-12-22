extends RefCounted
# Three switches of the settings page that other parts of the game ask about, some of them on every frame. They live in
# user://settings.json beside display_prefs, a11y_prefs and feel_prefs, are read once and then answered from memory.
#   "walk_point"  on foot she walks where the stick points (off: the stick turns and pushes her, as on the bike)
#   "vibration"   the gamepad gives small taps
#   "talk_voice"  the little letter by letter voice in conversations
# All three are on until somebody switches them off, so a settings file from before they existed needs nothing.
const SETTINGS := "user://settings.json"
const KEYS := ["walk_point", "vibration", "talk_voice"]
static var _off := {}
static var _loaded := false

static func on(key: String) -> bool:
	if not _loaded: reload()
	return not _off.has(key)

static func set_on(key: String, value: bool) -> void:
	var saved := _read()
	saved[key] = value
	var f := FileAccess.open(SETTINGS, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(saved))
		f.close()  # reload() reads the file right after
	reload()
	if value: _off.erase(key)
	else: _off[key] = true  # also where the file cannot be written

static func reload() -> void:
	_loaded = true
	_off.clear()
	var saved := _read()
	for key: String in KEYS:
		if not bool(saved.get(key, true)): _off[key] = true

static func _read() -> Dictionary:
	var s = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS)) if FileAccess.file_exists(SETTINGS) else null
	return s if s is Dictionary else {}
