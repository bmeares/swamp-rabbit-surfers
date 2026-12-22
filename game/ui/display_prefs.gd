# Display preferences (user://settings.json, next to env.gd's quality and Audio's volumes): "fullscreen"
# (borderless, desktop only; F11 toggles it anywhere) and "show_fps" (a small frame-rate pill, bottom right:
# fps and ms per frame, refreshed twice a second). menus.gd adds one of these under itself at the first
# loading screen, and its Settings panel has the two toggles.
# Desktop gameplay hides the pointer; first person captures it for continuous
# mouse look. Interactive screens release it, with a custom Linux pause cursor.
# The title fallback retains fullscreen idle hiding. Touch-emulated motion never
# wakes the pointer; phones and the web retain their platform input behavior.
extends CanvasLayer

const SETTINGS := "user://settings.json"
const MENUS = preload("res://ui/menus.gd")

var pill: PanelContainer
var label: Label
var _t := 0.0
var _frames := 0
const CURSOR_IDLE := 2.0
const CURSOR_WAKE_PX := 6.0      # accumulated real mouse travel that shows the cursor (ignores trackpad / sensor jitter)
var cursor_hidden := false       # we hid it (checks read this)
var _mouse_idle := 0.0
var _wake := 0.0
var pause_cursor: Texture2D
var pause_cursor_active := false
var previous_mouse_mode := Input.MOUSE_MODE_VISIBLE
var session_cursor_active := false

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

static func vsync() -> bool:
	return bool(read().get("vsync", true))

static func set_vsync(on: bool):
	write("vsync", on)
	if desktop(): DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if on else DisplayServer.VSYNC_DISABLED)

const FRAME_LIMITS := [60, 90, 120]
static func frame_limit() -> int:
	var limit := int(read().get("frame_limit", 120))
	return limit if limit in FRAME_LIMITS else 120

static func set_frame_limit(limit: int):
	if limit not in FRAME_LIMITS: return
	write("frame_limit", limit)
	Engine.max_fps = limit

static func target_fps() -> float:
	var target := float(Engine.max_fps if Engine.max_fps > 0 else 120)
	if desktop() and DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED:
		var refresh := DisplayServer.screen_get_refresh_rate(DisplayServer.window_get_current_screen())
		if refresh > 0.0: target = minf(target, refresh)
	return target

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
	Engine.max_fps = frame_limit()
	if desktop(): DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync() else DisplayServer.VSYNC_DISABLED)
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

# Fullscreen on a desktop OS: the only place the cursor auto-hides.
static func cursor_autohide() -> bool:
	return desktop() and DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]

func _input(e: InputEvent):
	if e is InputEventMouseMotion:
		if session_cursor_active: return
		if e.device == InputEvent.DEVICE_ID_EMULATION: return
		if e.button_mask != 0 and not _ui_open(): return  # a right-drag camera orbit in play keeps it hidden
		_wake += e.relative.length()
		if _wake >= CURSOR_WAKE_PX: _show_cursor()
	elif e is InputEventMouseButton:
		if e.device != InputEvent.DEVICE_ID_EMULATION and e.pressed and _ui_open(): _show_cursor()
	elif (e is InputEventKey and e.pressed) or e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.5):
		_mouse_idle = CURSOR_IDLE  # keyboard / pad: hide on the next frame

func _ui_open() -> bool:  # a menu, panel or the map owns input (ControllerUI.screen())
	var ctl := get_node_or_null("/root/ControllerUI")
	return ctl == null or ctl.screen() != null

func _show_cursor():
	_mouse_idle = 0.0
	_wake = 0.0
	if cursor_hidden and Input.mouse_mode == Input.MOUSE_MODE_HIDDEN:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	cursor_hidden = false

func _pause_cursor() -> bool:
	var menu := get_parent()
	var active: bool = OS.get_name() == "Linux" and desktop() and is_instance_valid(menu.pause_ui)
	if active:
		if not pause_cursor_active:
			previous_mouse_mode = Input.mouse_mode
			if pause_cursor == null:
				var image := Image.new()
				image.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="40" height="48" viewBox="0 0 40 48"><path d="M4 3L33 29L20 30L15 43L4 3Z" fill="#f4e8ce" stroke="#163c38" stroke-width="3" stroke-linejoin="round"/><path d="M9 14L14 32L18 26L25 26Z" fill="#4f9c89"/></svg>')
				pause_cursor = ImageTexture.create_from_image(image)
			Input.set_custom_mouse_cursor(pause_cursor, Input.CURSOR_ARROW, Vector2(4,3))
			Input.set_custom_mouse_cursor(pause_cursor, Input.CURSOR_POINTING_HAND, Vector2(4,3))
			pause_cursor_active = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		cursor_hidden = false; _mouse_idle = 0.0
		return true
	if pause_cursor_active:
		Input.set_custom_mouse_cursor(null)
		Input.set_custom_mouse_cursor(null, Input.CURSOR_POINTING_HAND)
		pause_cursor_active = false
		Input.mouse_mode = previous_mouse_mode
		cursor_hidden = previous_mouse_mode == Input.MOUSE_MODE_HIDDEN
	return false

func _cursor(dt: float):
	# Gameplay owns the pointer; all interactive screens release it immediately.
	# First person captures it so turning never stops at the edge of the monitor.
	var rider: Node = session_rider()
	if desktop() and get_window().has_focus() and rider:
		if pause_cursor_active: _pause_cursor()
		session_cursor_active = true
		cursor_hidden = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if rider.first_person_mouse_look() else Input.MOUSE_MODE_HIDDEN
		return
	if session_cursor_active:
		session_cursor_active = false
		cursor_hidden = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _pause_cursor(): return
	if _ui_open():
		_show_cursor()
		return
	_wake = maxf(0.0, _wake - 40.0 * dt)  # slow drift never adds up to a wake
	if not cursor_autohide():
		if cursor_hidden:  # left fullscreen: give the cursor back
			cursor_hidden = false
			if Input.mouse_mode == Input.MOUSE_MODE_HIDDEN: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE and Input.mouse_mode != Input.MOUSE_MODE_HIDDEN: return  # captured
	if Input.get_mouse_button_mask() != 0:  # a drag (camera orbit, map pan) keeps it
		_mouse_idle = 0.0
		return
	_mouse_idle += dt
	if _mouse_idle >= CURSOR_IDLE and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
		cursor_hidden = true

func session_rider() -> Node:
	if get_tree().paused or _ui_open(): return null
	var menu := get_parent()
	var main: Node = menu.get("main") if menu else null
	if main == null or not main.get("world_ready") or not main.has_method("me"): return null
	var content: Node = main.get("content")
	if content and is_instance_valid(content.get("photo_cam")): return null
	return main.me()

func _exit_tree():
	if session_cursor_active: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _process(dt: float):
	_cursor(dt)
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
		# Flush in the bottom right corner: with large text the mission card, the small map and every menu's way out share the top.
		# On phones the action buttons are down there, so it stays below the Map / Photo / Pause chips.
		pill.position = Vector2(s.x - ins[2] - pill.size.x - 4, s.y - ins[3] - pill.size.y - 3)
		if OS.has_feature("mobile") or (OS.has_feature("web") and DisplayServer.is_touchscreen_available()): pill.position = Vector2(s.x - ins[2] - pill.size.x - 18, ins[1] + 74.0)
