extends Node
## Drawing on its own thread, for the Steam Deck at Ultra.
##
## Godot can hand the finished frame to a second thread, so that the game's scripts and the drawing work at the same time.
## The same 45 s ride downtown went from 40 to 58 frames a second. The engine still calls the mode experimental, so it is
## watched here:
##  * The engine reads the switch before any script runs, from the override file env.gd writes (RENDERER_CFG). Every start
##    takes the switch out first thing and puts it back once the title is up. A start that fails is followed by a plain one.
##  * A note in user:// says what the game is doing. Riding or pressing buttons right before the end means a crash or a
##    freeze: then the mode stays off until the next version. So does a second end in the middle of loading. Steam's
##    "Exit game" ends the game just as abruptly, but by then the last button is seconds old.
##  * The first start of a new version restarts once, at once, so the first ride is already the fast one. The version's
##    prepared graphics (deck_graphics.gd) go in place right before that.
## Two of the engine's own lists are shared between the threads without a lock: the smoothing of instanced figures and of
## 2D items. Both stay empty when nothing asks for that smoothing (_calm).
const ENV := "res://world/env.gd"  # loaded when needed: main.gd preloads both
const GRAPHICS = preload("res://world/deck_graphics.gd")
const NOTE := "user://draw_thread.json"
const QUIET := 2.0          # s without a button or a held stick: the end of the program is no longer blamed on the mode
const STEADY := 20.0        # s of play after which a start counts as good
const TITLE_FRAMES := 30    # frames of the title before the next start may use the mode again
const LAUNCHER_ARGS := ["--perf", "--steam-deck", "--deck", "--deck-default-ultra"]  # tools/steamdeck/launch.sh: a person started the game

static var on := false      # this start draws on its own thread
static var note := {}       # {"version", "state": "title" | "loading" | "quiet" | "busy" | "", "fails", "off", "tried", "graphics"}

var main: Node
var _touched := 0           # ms: the last button, key or click
var _t := 0.0
var _steady := 0.0
var _title := 0

# First thing in main._ready. True: the game wants one restart now (the caller quits).
static func start(host: Node) -> bool:
	on = not RenderingServer.is_on_render_thread()
	if not host.get_tree().node_added.is_connected(_calm): host.get_tree().node_added.connect(_calm)
	if not fits(): return false
	var by_hand := plain_start()
	var again := judge(_read(), str(ProjectSettings.get_setting("application/config/version", "0.0.0")), on, by_hand)
	if by_hand and not note.has("graphics") and not note.get("off", false):  # once for every version
		var put := GRAPHICS.install()
		print("DECK_GRAPHICS ", put)
		if put != "no room": note.graphics = put      # she may have made room by the next start
		again = again or put.begins_with("installed")
	else: GRAPHICS.unlock()
	_next_start(again)
	if not _write(): return false  # nothing can be remembered: never restart
	if again: return true
	if note.get("off", false): return false
	var watch := new()
	watch.name = "DrawThread"
	watch.main = host
	watch.process_mode = Node.PROCESS_MODE_ALWAYS
	host.add_child(watch)
	return false

# What the last session's note means for this one. Sets `note`; true: restart now to get the mode.
static func judge(last: Dictionary, version: String, running: bool, by_hand: bool) -> bool:
	note = last if str(last.get("version", "")) == version else {"version": version}
	match str(note.get("state", "")):
		"busy": note.off = true
		"loading", "start": note.fails = int(note.get("fails", 0)) + 1
	if int(note.get("fails", 0)) >= 2: note.off = true
	note.state = "start" if running else ""
	if note.get("off", false):
		note.state = ""
		return false
	if not running and by_hand and not note.get("tried", false):
		note.tried = true
		return true
	return false

static func fits() -> bool:
	var asked := _asked()
	if asked == "off" or OS.get_name() != "Linux" or DisplayServer.get_name() == "headless": return false
	var env: GDScript = load(ENV)
	return (asked == "on" or env.steam_deck()) and env.load_quality() == "Ultra"

# Whether the next start of the game draws on its own thread.
static func _next_start(own: bool):
	var env: GDScript = load(ENV)
	env.own_thread = own
	env.renderer_for(env.load_quality())

static func _asked() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--draw-thread="): return arg.trim_prefix("--draw-thread=")
	return ""

static func plain_start() -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg not in LAUNCHER_ARGS and not arg.begins_with("--draw-thread="): return false
	return not OS.has_feature("editor") or _asked() == "on"

# Everything this program was started with. OS.get_cmdline_args() leaves out what the engine itself understood.
static func launch_args() -> PackedStringArray:
	var out := PackedStringArray()
	var f := FileAccess.open("/proc/self/cmdline", FileAccess.READ)
	if f == null: return out
	var word := PackedByteArray()
	for b in f.get_buffer(16384):  # /proc files have no length
		if b == 0:
			out.append(word.get_string_from_utf8())
			word = PackedByteArray()
		else: word.append(b)
	return out.slice(1)

# 2D items move once per drawn frame, never with the physics clock: smoothing them only makes them trail behind.
static func _calm(n: Node):
	if (n is CanvasItem or n is CanvasLayer or (on and n is MultiMeshInstance3D)) and n.is_physics_interpolated():
		n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

## Wait until everything set up so far has really been drawn, e.g. before a picture of the screen is taken. With the
## drawing thread the first finished frame can still be the one before.
static func drawn():
	await RenderingServer.frame_post_draw
	if on: await RenderingServer.frame_post_draw

## A proper end: main.quit_now, or the tree going away.
static func finish():
	if note.is_empty() or note.get("off", false) or str(note.get("state", "")) == "": return
	note.state = ""
	_write()

static func _read() -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string(NOTE)) if FileAccess.file_exists(NOTE) else null
	return d if d is Dictionary else {}

# True when it is really on the disk: on a full one the file stays empty and no call says so, and a start that finds no
# note wants its one restart again and again.
static func _write() -> bool:
	var text := JSON.stringify(note)
	var f := FileAccess.open(NOTE, FileAccess.WRITE)
	if f == null: return false
	f.store_string(text)
	f.close()
	return FileAccess.get_file_as_string(NOTE) == text

func _input(event: InputEvent):
	if event is InputEventJoypadButton or event is InputEventKey or event is InputEventMouseButton: _touched = Time.get_ticks_msec()

func _exit_tree(): finish()

func _process(dt: float):
	if _title >= 0:
		if main.menus == null and not main.world_ready: return
		_title += 1
		if _title < TITLE_FRAMES: return
		_title = -1
		_next_start(true)
	if not on: return
	_t -= dt
	if _t > 0.0: return
	_t = 0.25
	var state := "title"
	if main.world_ready:
		state = "busy" if _held() or Time.get_ticks_msec() - _touched < QUIET * 1000.0 else "quiet"
		_steady += 0.25
		if _steady >= STEADY and int(note.get("fails", 0)) > 0:
			note.fails = 0
			_write()
	elif main.begin_pending: state = "loading"
	if state == str(note.get("state", "")): return
	note.state = state
	_write()

func _held() -> bool:
	for pad in Input.get_connected_joypads():
		for axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y, JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
			if absf(Input.get_joy_axis(pad, axis)) > 0.3: return true
	return Input.is_anything_pressed()
