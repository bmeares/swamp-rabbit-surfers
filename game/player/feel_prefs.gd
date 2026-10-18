extends RefCounted
# b40 FEEL settings (user://settings.json, next to display_prefs / Audio's volumes). Read once, cached; setters write through.
#   "sprint_toggle"  false = hold Shift / L3 to sprint (default); true = press once to start, again (or stopping) to end
#   "reduce_motion"  true = no sprint FOV kick, no speed lines, no camera roll, no landing squash (the rider still leans)
#   "camera_sensitivity"  0.2 .. 2.0, default 0.75 (b40 CAMTUNE, below)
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

# b40 CAMTUNE: "camera_sensitivity" scales the right-stick look (and the right-drag mouse look). 1.0 = the calmer b40
# CAMTUNE stick rate (player.gd LOOK_YAW / LOOK_PITCH) and the unchanged mouse rate. Touch keeps its own slider.
const CAM_SENS_DEFAULT := 0.75
const CAM_SENS_MIN := 0.2
const CAM_SENS_MAX := 2.0
static func camera_sensitivity() -> float:
	return clampf(float(_read().get("camera_sensitivity", CAM_SENS_DEFAULT)), CAM_SENS_MIN, CAM_SENS_MAX)

static func set_camera_sensitivity(v: float):
	_write("camera_sensitivity", clampf(v, CAM_SENS_MIN, CAM_SENS_MAX))

static func reload():  # after something else rewrote settings.json wholesale
	_loaded = false

static func first_person() -> bool:
	return bool(_read().get("first_person", false))

static func set_first_person(on: bool):
	_write("first_person", on)

# Register at runtime so existing ABI-4 installers also get the new control.
static func ensure_view_action():
	if InputMap.has_action("toggle_view"): return
	InputMap.add_action("toggle_view", 0.2)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_V
	InputMap.action_add_event("toggle_view", key)
	var pad := InputEventJoypadButton.new()
	pad.device = -1
	pad.button_index = JOY_BUTTON_DPAD_LEFT
	InputMap.action_add_event("toggle_view", pad)
