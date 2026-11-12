extends RefCounted
# b40 UX accessibility settings (user://settings.json, next to display_prefs, FEEL's feel_prefs and Audio's volumes):
#   "colorblind"    true = the concert / parade lanes use the Okabe-Ito colour-blind-safe set (every lane also keeps its
#                   own note shape and button letter, so colour is never the only cue)
#   "caption_size"  "Standard" / "Large" / "Largest": dialogue, cutscene lines and conversation text
#   "bindings"      {action: {"key": physical keycode, "pad": joypad button}}: the player's own keys and buttons,
#                   applied over project.godot's defaults at boot (ui/controller_ui.gd) and live from Settings
const SETTINGS := "user://settings.json"
const CAPTION := {"Standard": 1.0, "Large": 1.2, "Largest": 1.4}
const CAPTION_ORDER := ["Standard", "Large", "Largest"]
# Okabe & Ito (2008): orange, sky blue, bluish green, reddish purple. Distinct for protan, deutan and tritan vision.
const SAFE := [Color("e69f00"), Color("56b4e9"), Color("009e73"), Color("cc79a7")]
# What the Controls page lets you rebind, in reading order: [action, label].
const REBINDABLE := [["move_forward", "Forward"], ["move_back", "Back"], ["move_left", "Left"], ["move_right", "Right"],
	["jump", "Jump"], ["sprint", "Sprint"], ["use", "Use / talk"], ["interact", "Board / get off"], ["cycle_mode", "Wheels"],
	["map", "Map"], ["photo", "Camera"], ["toggle_view", "Switch perspective"], ["quest_log", "Mission card"], ["bell", "Bell"], ["hammock", "Hammock"]]
static var _defaults := {}       # action -> Array[InputEvent] as project.godot had them (for Reset)

static func read() -> Dictionary:
	var s = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS)) if FileAccess.file_exists(SETTINGS) else null
	return s if s is Dictionary else {}

static func write(key: String, v):
	var cur := read()
	if v == null: cur.erase(key)
	else: cur[key] = v
	var f := FileAccess.open(SETTINGS, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(cur))

static func colorblind() -> bool:
	return bool(read().get("colorblind", false))

static func set_colorblind(on: bool):
	write("colorblind", on)

# n lane colours: the colour-blind-safe set when chosen, else the given set.
static func lane_colors(base: Array) -> Array:
	if not colorblind(): return base
	match base.size():
		2: return [SAFE[0], SAFE[1]]
		3: return [SAFE[0], SAFE[2], SAFE[1]]
	return SAFE.slice(0, base.size())

static func caption_size() -> String:
	var s := str(read().get("caption_size", "Standard"))
	return s if CAPTION.has(s) else "Standard"

static func caption_scale() -> float:
	return float(CAPTION[caption_size()])

static func set_caption_size(s: String):
	write("caption_size", s if CAPTION.has(s) else "Standard")

# --- rebinding ------------------------------------------------------------------------------------------------------
static func _remember_defaults():
	if not _defaults.is_empty(): return
	for r in REBINDABLE:
		if InputMap.has_action(r[0]): _defaults[r[0]] = InputMap.action_get_events(r[0]).duplicate()

static func bindings() -> Dictionary:
	var b = read().get("bindings", {})
	return b if b is Dictionary else {}

# Re-applies every saved binding over the defaults (boot, and after each change).
static func apply_bindings():
	_remember_defaults()
	var saved := bindings()
	for action in _defaults:
		InputMap.action_erase_events(action)
		var mine: Dictionary = saved.get(action, {}) if saved.get(action, {}) is Dictionary else {}
		for e in _defaults[action]:
			if e is InputEventKey and mine.has("key"): continue
			if e is InputEventJoypadButton and mine.has("pad"): continue
			InputMap.action_add_event(action, e)
		if int(mine.get("key", -1)) > 0:
			var k := InputEventKey.new()
			k.physical_keycode = int(mine.key)
			InputMap.action_add_event(action, k)
		if int(mine.get("pad", -1)) >= 0:
			var j := InputEventJoypadButton.new()
			j.button_index = int(mine.pad)
			j.device = -1
			InputMap.action_add_event(action, j)
	# Local gameplay has one controller per seat. Restore that ownership in
	# this call, before a live rebind can leak through an any-device event.
	var tree := Engine.get_main_loop() as SceneTree
	var main := tree.root.get_node_or_null("Main") if tree else null
	var coop: Node = main.get("coop") if main else null
	if is_instance_valid(coop) and coop.has_method("refresh_input_bindings"):
		coop.refresh_input_bindings()

# Binds a key or pad button to an action. A key / button another rebindable action already uses moves over (the other
# action loses it), so two actions never share one press. Returns the action that lost it ("" if none).
static func bind(action: String, e: InputEvent) -> String:
	_remember_defaults()
	var saved := bindings()
	var kind := "key" if e is InputEventKey else "pad"
	var code: int = (e.physical_keycode if e.physical_keycode != 0 else e.keycode) if e is InputEventKey else e.button_index
	var lost := ""
	for r in REBINDABLE:
		var other: String = r[0]
		if other == action: continue
		if _code(other, kind) == code:
			var o: Dictionary = saved.get(other, {})
			o[kind] = -1  # unbound
			saved[other] = o
			lost = other
	var mine: Dictionary = saved.get(action, {})
	mine[kind] = code
	saved[action] = mine
	write("bindings", saved)
	apply_bindings()
	return lost

static func reset_bindings():
	write("bindings", null)
	apply_bindings()

# The current key / button code of an action (-1: none).
static func _code(action: String, kind: String) -> int:
	if not InputMap.has_action(action): return -1
	for e in InputMap.action_get_events(action):
		if kind == "key" and e is InputEventKey:
			var c: int = e.physical_keycode if e.physical_keycode != 0 else e.keycode
			if c > 0: return c
		if kind == "pad" and e is InputEventJoypadButton and e.button_index >= 0: return e.button_index
	return -1

const PAD_NAMES := {JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y", JOY_BUTTON_BACK: "View",
	JOY_BUTTON_START: "Menu", JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3", JOY_BUTTON_LEFT_SHOULDER: "LB",
	JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_DPAD_UP: "D-pad up", JOY_BUTTON_DPAD_DOWN: "D-pad down",
	JOY_BUTTON_DPAD_LEFT: "D-pad left", JOY_BUTTON_DPAD_RIGHT: "D-pad right"}

static func key_name(action: String) -> String:
	var c := _code(action, "key")
	return OS.get_keycode_string(c) if c > 0 else "—"

static func pad_name(action: String) -> String:
	var c := _code(action, "pad")
	if c >= 0: return str(PAD_NAMES.get(c, "Button %d" % c))
	var axes := axis_names(action)  # b93: stick / trigger bindings (move, sprint) read as such, not as "unbound"
	return " / ".join(axes) if not axes.is_empty() else "—"

# The stick / trigger directions bound to an action, Xbox names like the prompts ("Left stick up", "RT").
static func axis_names(action: String) -> PackedStringArray:
	var out := PackedStringArray()
	if not InputMap.has_action(action): return out
	for e in InputMap.action_get_events(action):
		if not (e is InputEventJoypadMotion): continue
		var neg: bool = e.axis_value < 0.0
		var n: String = {JOY_AXIS_LEFT_X: "Left stick " + ("left" if neg else "right"), JOY_AXIS_LEFT_Y: "Left stick " + ("up" if neg else "down"),
			JOY_AXIS_RIGHT_X: "Right stick " + ("left" if neg else "right"), JOY_AXIS_RIGHT_Y: "Right stick " + ("up" if neg else "down"),
			JOY_AXIS_TRIGGER_LEFT: "LT", JOY_AXIS_TRIGGER_RIGHT: "RT"}.get(e.axis, "")
		if n != "" and n not in out: out.append(n)
	return out

# For prompts: the player's own key / button when they rebound this action, else "" (the prompt keeps its label).
static func rebound_label(action: String, pad: bool) -> String:
	var mine = bindings().get(action, {})
	if not (mine is Dictionary): return ""
	if pad and mine.has("pad"): return pad_name(action)
	if not pad and mine.has("key"): return key_name(action)
	return ""
