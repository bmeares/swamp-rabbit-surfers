# Display preferences (user://settings.json, next to env.gd's quality and Audio's volumes): "fullscreen"
# (borderless, desktop only; F11 toggles it anywhere) and "show_fps" (a small frame-rate pill, top right:
# fps and ms per frame, refreshed twice a second). menus.gd adds one of these under itself at the first
# loading screen, and its Settings panel has the two toggles.
extends CanvasLayer

const SETTINGS := "user://settings.json"
const MENUS = preload("res://ui/menus.gd")

var pill: PanelContainer
var label: Label
var _t := 0.0
var _frames := 0

static func read() -> Dictionary:
	var s = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS)) if FileAccess.file_exists(SETTINGS) else null
	return s if s is Dictionary else {}

static func write(key: String, v):  # keep the other settings
	var cur := read()
	if key == "show_fps": cur.display_version = 3
	cur[key] = v
	FileAccess.open(SETTINGS, FileAccess.WRITE).store_string(JSON.stringify(cur))

static func desktop() -> bool:
	return not OS.has_feature("mobile") and not OS.has_feature("web") and DisplayServer.get_name() != "headless"

static func fullscreen() -> bool:
	return bool(read().get("fullscreen", true))  # project default: borderless fullscreen

static func set_fullscreen(on: bool):
	write("fullscreen", on)
	if desktop():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)

static func show_fps() -> bool:
	var prefs := read()
	return int(prefs.get("display_version", 0)) >= 3 and bool(prefs.get("show_fps", false))

static func migrate():
	var prefs := read()
	if int(prefs.get("display_version", 0)) >= 3: return
	prefs.show_fps = false
	prefs.display_version = 3
	FileAccess.open(SETTINGS, FileAccess.WRITE).store_string(JSON.stringify(prefs))

func _init():
	name = "DisplayPrefs"
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS

func _ready():
	migrate()
	if desktop() and "--fullscreen" not in OS.get_cmdline_args() and "--windowed" not in OS.get_cmdline_args():
		var want := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen() else DisplayServer.WINDOW_MODE_WINDOWED
		var cur := DisplayServer.window_get_mode()
		if (cur in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]) != (want == DisplayServer.WINDOW_MODE_FULLSCREEN):
			DisplayServer.window_set_mode(want)
	pill = PanelContainer.new()
	pill.name = "Fps"
	pill.theme = MENUS.make_theme()
	var sb := MENUS._box(Color(MENUS.INK, 0.62), Color(MENUS.ACCENT, 0.35), 1, 10, 12, 4)
	pill.add_theme_stylebox_override("panel", sb)
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label = Label.new()
	label.theme_type_variation = "SmallCaps"
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", MENUS.TEXT)
	label.text = "-- FPS"
	pill.add_child(label)
	add_child(pill)
	set_fps(show_fps())

func set_fps(on: bool):
	pill.visible = on
	_t = 0.0
	_frames = 0

func _unhandled_input(e: InputEvent):
	if e.is_action_pressed("fullscreen") and not e.is_echo():
		set_fullscreen(not (DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]))
		var m := get_parent()
		if m and m.has_method("sync_display_toggles"):
			m.sync_display_toggles()
		get_viewport().set_input_as_handled()

func _process(dt: float):
	if not pill.visible:
		return
	_t += dt
	_frames += 1
	if _t >= 0.5:
		var fps := _frames / _t
		label.text = "%d FPS  %.1f MS" % [roundi(fps), 1000.0 * _t / _frames]
		_t = 0.0
		_frames = 0
		pill.reset_size()
		var s := get_viewport().get_visible_rect().size
		var ins: Array = load("res://ui/hud.gd").safe_insets(get_viewport())
		# phones: below the Map / Photo / Pause chips; desktop: the top-right corner
		pill.position = Vector2(s.x - ins[2] - pill.size.x - 18, ins[1] + (74.0 if OS.has_feature("mobile") or DisplayServer.is_touchscreen_available() else 14.0))
