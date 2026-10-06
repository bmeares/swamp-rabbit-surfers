extends RefCounted
# b33: one global UI size (Settings → Display → "Text & menu size"). The whole 2D layer is canvas_items-stretched
# from the 1280x720 design canvas, so a size is just Window.content_scale_factor on top of the project's own
# factor (phones: scale.mobile 1.15). A Steam Deck (1280x800, 7") defaults to "Large" so body text lands at
# 20 px and the smallest small caps at 18; a desktop monitor keeps "Standard". Stored in user://settings.json
# ("ui_size") next to the other display preferences. ControllerUI applies it at boot; the Settings row
# re-applies it live.
const SIZES := {"Standard": 1.0, "Large": 1.2, "Larger": 1.32}
const ORDER := ["Standard", "Large", "Larger"]
const DISPLAY = preload("res://ui/display_prefs.gd")
static var _base := -1.0
static var _cur := ""

# A Steam Deck (or anything that looks like one): env.gd's DMI check, Steam's SteamDeck=1, or a
# 1280x800 Linux screen. --deck forces it for tests.
static func deck() -> bool:
	if "--deck" in OS.get_cmdline_user_args() or OS.get_environment("SteamDeck") == "1": return true
	if load("res://world/env.gd").steam_deck(): return true
	if OS.get_name() == "Linux" and DisplayServer.get_name() != "headless":
		return DisplayServer.screen_get_size() == Vector2i(1280, 800)
	return false

static func default_size() -> String:
	return "Large" if deck() else "Standard"

static func current() -> String:
	if _cur == "":
		var s := str(DISPLAY.read().get("ui_size", ""))
		_cur = s if SIZES.has(s) else default_size()
	return _cur

# Extra design units for hand-drawn text (map labels) when the UI is above Standard.
static func boost() -> int:
	return 0 if current() == "Standard" else 2

static func apply(win: Window, size := "") -> void:
	if win == null: return
	if _base < 0.0: _base = win.content_scale_factor
	if size == "": size = current()
	win.content_scale_factor = _base * float(SIZES.get(size, 1.0))

static func choose(win: Window, size: String) -> void:
	DISPLAY.write("ui_size", size)
	_cur = size
	apply(win, size)
