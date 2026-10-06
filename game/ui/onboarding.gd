extends CanvasLayer
# b32 First steps: a short, skippable walkthrough for a fresh slot (docs/CHECKPOINT-b32-lore-intuitive.md).
# Move, look, follow the gold beacon, talk with Use, switch rides and open the map. Each tip finishes when
# the player actually does the thing, in whatever input they use; nothing is timed except the last line.
# The choice is remembered per device (user://first_steps.json) and per save ("first_steps"), and
# Help → "Replay first steps" brings it back. This node also feeds ui/input_prompts.gd the last-used device.
const PROMPTS = preload("res://ui/input_prompts.gd")
const DEVICE_FILE := "user://first_steps.json"
const INK := Color("14261f")
const GOLD := Color("e5bc6b")
const CREAM := Color("fffaf0")

var main: Node
var stage := ""            # "", "welcome", "tips", "done"
var index := 0             # current tip while stage == "tips"
var tips: Array = []       # [{id, title, body: Callable, done: Callable}]
var panel: PanelContainer
var backdrop: ColorRect
var kicker: Label
var title: Label
var body: Label
var progress: Label
var buttons: HBoxContainer
var primary: Button
var secondary: Button
var hold_skip := 0.0
var moved := 0.0
var turned := 0.0
var _last_pos := Vector3.INF
var _last_yaw := INF
var _start_mode := ""
var _finish_t := 0.0
var _parked_by_us := false
var dp := 1.0
var auto_check := true     # checks drive tick() themselves
var _offer_t := 0.0
var fresh := false         # this session created the slot (see tick)

func _ready():
	name = "FirstSteps"
	layer = 10  # above the mission card (9)
	backdrop = ColorRect.new()
	backdrop.color = Color(0.03, 0.06, 0.05, 0.55)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.hide()
	add_child(backdrop)
	panel = PanelContainer.new()
	panel.name = "FirstStepsCard"
	panel.theme = preload("res://ui/menus.gd").make_theme()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)
	var top := HBoxContainer.new()
	column.add_child(top)
	kicker = Label.new()
	kicker.theme_type_variation = "SmallCaps"
	kicker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(kicker)
	progress = Label.new()
	progress.theme_type_variation = "SmallCaps"
	top.add_child(progress)
	title = Label.new()
	title.theme_type_variation = "Heading"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(title)
	body = Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_color_override("font_color", CREAM)
	column.add_child(body)
	buttons = HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	column.add_child(buttons)
	primary = Button.new()
	primary.name = "Primary"
	primary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	primary.pressed.connect(_on_primary)
	buttons.add_child(primary)
	secondary = Button.new()
	secondary.name = "Secondary"
	secondary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	secondary.pressed.connect(_on_secondary)
	buttons.add_child(secondary)
	panel.hide()
	_build_tips()
	get_viewport().size_changed.connect(_layout)
	_layout()

func _build_tips():
	tips = [
		{"id": "move", "title": "Walk around",
			"body": func(): return "Use %s to walk. Hold %s to jog. Nothing here can hurt you, and falling in the river just means a swim." % [PROMPTS.key("move"), PROMPTS.key("sprint")],
			"done": func(): return moved >= 6.0},
		{"id": "look", "title": "Look around",
			"body": func(): return "Turn the camera with %s." % PROMPTS.key("look"),
			"done": func(): return turned >= 1.0},
		{"id": "beacon", "title": "Follow the gold beacon", "story": true,
			"body": func(): return "The gold beam, the arrow and the blue arrows on the road lead to your next stop. The card at the top of the screen always says what to do next.",
			"done": func(): return _near_target(10.0) or _talking() or _any_quest()},
		{"id": "talk", "title": "Say hello", "story": true,
			"body": func(): return "%s next to someone to talk. Main St Mike has your first job: a pizza run on a loaner bike." % PROMPTS.action("use"),
			"done": func(): return _talking() or _any_quest()},
		{"id": "ride", "title": "Switch rides",
			"body": func(): return "%s to hop between walking and your rides; hold %s to pick one from the wheel. You earn new rides by helping people around town." % [PROMPTS.action("cycle_mode"), PROMPTS.key("cycle_mode")],
			"ready": func(): return _can_ride(),
			"done": func(): return _ride_changed()},
		{"id": "map", "title": "Open the map",
			"body": func(): return "%s for the map. Your route is the blue line; places you've visited become fast-travel stops. Close it the same way." % PROMPTS.action("map"),
			"done": func(): return main.get("map") != null and main.map.visible},
		{"id": "help", "title": "You're set",
			"body": func(): return "Stuck? The mission card's Help button (or Pause → Current mission) explains every task and what counts. Greenville notes you collect live in Pause → Journal.",
			"done": func(): return _finish_t >= 7.0},
	]

# --- persistence ---------------------------------------------------------------------------

static func device_done() -> bool:
	if not FileAccess.file_exists(DEVICE_FILE): return false
	var d = JSON.parse_string(FileAccess.get_file_as_string(DEVICE_FILE))
	return d is Dictionary and str(d.get("first_steps", "")) in ["done", "skipped"]

static func remember_device(result: String) -> void:
	var f := FileAccess.open(DEVICE_FILE, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify({"first_steps": result}))

# A fresh slot: nothing started and nothing finished. Old saves never get an unexpected tutorial.
func wanted() -> bool:
	if main == null or not fresh or main.save.has("first_steps") or device_done(): return false
	# b36: the opening scene (content/cutscenes.gd) fades into its mission already accepted; that alone still counts as
	# fresh, or the welcome only appeared when its offer raced in ahead of the scene's end
	var qs: Dictionary = main.save.get("quests", {})
	var cs = main.get("cutscenes")
	var opening: String = cs.opening_quest() if cs and cs.has_method("opening_quest") else ""
	return (qs.is_empty() or (qs.size() == 1 and opening != "" and qs.has(opening))) and main.save.get("done", []).is_empty()

# --- flow -----------------------------------------------------------------------------------

func offer():
	stage = "welcome"
	panel.show()
	_park(true)
	_render()
	primary.grab_focus.call_deferred()

func start_tips():
	_park(false)
	stage = "tips"
	index = 0
	moved = 0.0
	turned = 0.0
	_last_pos = Vector3.INF
	_last_yaw = INF
	_finish_t = 0.0
	_had_wheels = false
	_waiting = false
	_start_mode = main.me().mode if main.me() else ""
	_skip_finished()
	panel.show()
	_render()

func skip():
	_finish("skipped")
	if main: main.msg = "Tips skipped. Help on the mission card explains any task; replay first steps from Help."

func _finish(result: String):
	_park(false)
	stage = "done"
	panel.hide()
	if main:
		main.save["first_steps"] = result
		if main.get("lifestyle") and main.lifestyle and main.lifestyle.has_method("save"): main.lifestyle.save()
	remember_device(result)

func _on_primary():
	if stage == "welcome": start_tips()
	elif stage == "tips" and tips[index].id == "help": _finish("done")

func _on_secondary():
	skip()

func _park(on: bool):
	var p = main.me() if main else null
	if p == null: return
	if on and not p.parked:
		p.parked = true
		_parked_by_us = true
	elif not on and _parked_by_us:
		p.parked = false
		_parked_by_us = false

func _story() -> bool:
	return main != null and not main.free_play()

func _usable(tip: Dictionary) -> bool:
	if tip.get("story", false) and not _story(): return false
	return true

func _skip_finished():
	# Steps already done (e.g. the player talked to Mike before the beacon tip) are passed over.
	while index < tips.size() and (not _usable(tips[index]) or (tips[index].id != "help" and tips[index].done.call())):
		index += 1
	if index >= tips.size(): _finish("done")

func _render():
	if stage == "welcome":
		kicker.text = "WELCOME TO GREENVILLE"
		progress.text = ""
		title.text = "New here?"
		body.text = "A one-minute walkthrough shows how to move, talk to people, switch rides and use the map. You can skip it now or at any time."
		primary.text = "Show me the basics"
		secondary.text = "Skip, I know my way"
		primary.show()
		secondary.show()
	elif stage == "tips":
		var usable := tips.filter(_usable)
		var tip: Dictionary = tips[index]
		kicker.text = "FIRST STEPS"
		progress.text = "%d / %d" % [usable.find(tip) + 1, usable.size()]
		title.text = tip.title
		var waiting: bool = tip.has("ready") and not tip.ready.call()
		body.text = tip.body.call() if not waiting else "Your first ride arrives with Mike's pizza job. Meet him first; this tip waits until you have wheels."
		var skip_hint: String = {"touch": "", "pad": "  ·  Hold View to skip tips", "kb": "  ·  Backspace skips tips"}[PROMPTS.device()]
		if tip.id != "help": body.text += "\n" + "This tip finishes when you try it." + skip_hint
		primary.text = "Got it"
		primary.visible = tip.id == "help"
		secondary.text = "Skip tips"
	panel.reset_size()
	_layout()

func _layout():
	var touch: bool = preload("res://ui/touch_controls.gd").wanted()
	dp = preload("res://ui/touch_scroll.gd").dp(get_viewport()) if touch else 1.0
	var size := get_viewport().get_visible_rect().size
	var width := minf(size.x - 32 * dp, 400 * dp)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(INK, 0.95)
	style.border_color = GOLD
	style.set_border_width_all(1)
	style.set_corner_radius_all(int(12 * dp))
	style.content_margin_left = 18 * dp
	style.content_margin_right = 18 * dp
	style.content_margin_top = 12 * dp
	style.content_margin_bottom = 12 * dp
	style.shadow_color = Color(0, 0, 0, 0.35)
	style.shadow_size = int(18 * dp)
	panel.add_theme_stylebox_override("panel", style)
	title.add_theme_font_size_override("font_size", int((30 if stage == "welcome" else 24) * dp))
	body.add_theme_font_size_override("font_size", int(17 * dp))
	for b in [primary, secondary]:
		b.custom_minimum_size.y = 44 * dp
		b.add_theme_font_size_override("font_size", int(16 * dp))
	panel.custom_minimum_size.x = width
	panel.size.x = width
	for l in [title, body]: l.custom_minimum_size.x = width - 36 * dp
	panel.reset_size()
	_layout_position()

func _layout_position():
	var size := get_viewport().get_visible_rect().size
	var width := panel.size.x
	if stage == "welcome":
		panel.position = Vector2((size.x - width) * 0.5, maxf(16 * dp, size.y * 0.5 - panel.size.y * 0.5))
	else:
		# Left edge, below the HUD card and clear of the centred mission card and the bottom prompts.
		panel.position = Vector2(20 * dp, clampf(size.y * 0.30, 150 * dp, size.y - panel.size.y - 140 * dp))

# --- detection ------------------------------------------------------------------------------

func _talking() -> bool:
	return main.content != null and main.content.talk_npc != ""

func _any_quest() -> bool:
	return not main.save.get("quests", {}).is_empty() or not main.save.get("done", []).is_empty()

func _near_target(r: float) -> bool:
	var p = main.me()
	var guide = main.lifestyle.guide if main.get("lifestyle") and main.lifestyle else null
	if p == null or guide == null or not guide.target.is_finite(): return false
	return Vector2(p.global_position.x - guide.target.x, p.global_position.z - guide.target.z).length() < r

func _can_ride() -> bool:
	var p = main.me()
	if p == null: return false
	if main.free_play() or _had_wheels: return true
	_had_wheels = p.mode != "walk"
	return p.mode != "walk" or main.save.get("owned", []).any(func(o): return o in ["bike", "ebike", "skates", "scooter", "cargo_bike", "trishaw", "jetpack"])

func _ride_changed() -> bool:
	var p = main.me()
	if p == null: return false
	if p.get("selector") and is_instance_valid(p.selector) and p.selector.is_open: return true
	return p.mode != _start_mode

func _input(e: InputEvent):
	PROMPTS.note_event(e)
	if stage != "tips": return
	# Looking counts from the input itself too (the camera may lag or be absent headless).
	if e is InputEventMouseMotion: turned += absf(e.relative.x) * 0.004
	elif e is InputEventScreenDrag and e.position.x > get_viewport().get_visible_rect().size.x * 0.5: turned += absf(e.relative.x) * 0.006
	elif e is InputEventJoypadMotion and e.axis in [JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y] and absf(e.axis_value) > 0.4: turned += 0.04
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_BACKSPACE:
		skip()
		get_viewport().set_input_as_handled()

func _process(dt):
	panel.size.y = panel.get_combined_minimum_size().y
	if stage == "welcome": _layout_position()
	backdrop.visible = panel.visible and stage == "welcome"
	if auto_check: tick(dt)

# One step of the walkthrough. Public so headless checks can drive it with synthetic input.
func tick(dt: float):
	if main == null or main.get("menus") == null: return
	var p = main.me()
	if stage == "":
		# Offer once the world is visible on a slot created this session (main.begin erases
		# "new_slot" once the world is up, so latch it while loading). Checked twice a second.
		if main.save.get("new_slot", false): fresh = true
		_offer_t -= dt
		if _offer_t > 0.0: return
		_offer_t = 0.5
		if p != null and main.menus.title_ui == null and not main.get("begin_pending") and wanted() and not ControllerUI.blocks_gameplay():
			offer()
		return
	if stage == "done": return
	var blocked: bool = p == null or main.menus.title_ui != null or get_tree().paused or (main.menus.pause_ui != null)
	var modal: bool = ControllerUI.blocks_gameplay() and not _talking()
	var note_up: bool = main.get("lifestyle") and main.lifestyle.guide and main.lifestyle.guide.lore_notes and main.lifestyle.guide.lore_notes.panel.visible
	panel.visible = not blocked and not modal and not _talking() and not (main.get("map") != null and main.map.visible) and not (note_up and stage == "tips")
	if stage == "welcome" and panel.visible and get_viewport().gui_get_focus_owner() == null: primary.grab_focus()
	if blocked or stage != "tips": return
	# progress counters
	var at: Vector3 = p.global_position
	if _last_pos.is_finite() and not p.parked: moved += minf(Vector2(at.x - _last_pos.x, at.z - _last_pos.z).length(), 8.0 * maxf(dt, 0.016))
	_last_pos = at
	var cam: Camera3D = p.get("cam") if p.get("cam") else get_viewport().get_camera_3d()
	if cam:
		var f := -cam.global_basis.z
		var yaw := atan2(f.x, f.z)
		if _last_yaw != INF: turned += absf(wrapf(yaw - _last_yaw, -PI, PI))
		_last_yaw = yaw
	if Input.is_joy_button_pressed(0, JOY_BUTTON_BACK) or Input.is_joy_button_pressed(1, JOY_BUTTON_BACK):
		hold_skip += dt
		if hold_skip >= 0.8:
			hold_skip = 0.0
			skip()
			return
	else:
		hold_skip = 0.0
	var tip: Dictionary = tips[index]
	if tip.id == "help": _finish_t += dt
	if tip.id == "ride" and _start_mode == "" : _start_mode = p.mode
	if tip.has("ready") and not tip.ready.call():
		_waiting = true
		_render_if_changed()
		return
	if _waiting:  # wheels just arrived (Mike's loaner bike): start counting from this ride
		_waiting = false
		_start_mode = p.mode
		_render()
		return
	if tip.done.call():
		index += 1
		if index < tips.size() and tips[index].id == "ride": _start_mode = p.mode
		_skip_finished()
		if stage == "tips": _render()
		return
	_render_if_changed()

var _last_device := ""
var _waiting := false
var _had_wheels := false    # a loaner counts even after you hop off it
func _render_if_changed():
	var dev := PROMPTS.device()
	if dev != _last_device:
		_last_device = dev
		_render()
