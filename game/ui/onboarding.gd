extends CanvasLayer
# b39 tutorial (Bennett: "a short tutorial to teach new players how to open the map, take pictures, sprint and jump; can
# be part of the Main St Mike mission"). Replaces the b32 seven-step "first steps" walkthrough and its welcome modal.
# Four quiet tips, one at a time, each a button and a few words at the bottom where the prompts are:
#   Sprint · Jump · Open the map · Take a picture
# A tip only comes while nobody else speaks (ui/ui_layout.gd), and not at all for a button she has used KNOWN times.
# Each finishes when the player actually does it, in whatever input they use, and shows that device's glyph (a key cap,
# a pad button or the touch button's icon). Never modal, never parks the rider; skip with the Skip button, Backspace
# or holding View. Only on a new story slot, while Main St Mike's first job (q_mike_pizza) is under way. Remembered
# per save ("first_steps") and per device (user://first_steps.json "tutorial"). World Missions → Help → "Replay first
# steps" calls start_tips(). This node also feeds ui/input_prompts.gd the last-used device (note_event).
# b93: a mission lesson (content/first_ride.gd: switch to Mike's bike after the pizza pickup) takes the same card over
# while it is pending: no counter, no Skip, shown whenever play is (hidden under menus, the map and talk, back after
# them); the tips wait underneath and resume after it.
const PROMPTS = preload("res://ui/input_prompts.gd")
const FIRST_RIDE = preload("res://content/first_ride.gd")
const MENUS = preload("res://ui/menus.gd")
const TOUCH = preload("res://ui/touch_controls.gd")
const LAYOUT = preload("res://ui/ui_layout.gd")
const DEVICE_FILE := "user://first_steps.json"
const QUEST := "q_mike_pizza"
const GAP_S := 1.2           # pause between one tip finishing and the next appearing
const DONE_S := 0.9          # the tick mark shows this long
const READ_S := 1.5          # b40 CAMTUNE: a tip stays up at least this long before its tick, so it is read, not flashed
const TIP_S := 8.0           # nobody has to obey a tip: after this long the next one comes, and other notices get their turn
const KNOWN := 3             # uses of a button before its tip: she knows it
const LOOK_S := 0.25         # with an empty card it looks for the next tip or lesson four times a second

var main: Node
var stage := ""              # "", "tips", "done"   ("welcome" no longer exists; mission_guide still compares to it)
var index := 0
var tips: Array = []         # [{id, title, body: Callable, glyph: action id, done: Callable}]
var panel: PanelContainer
var kicker: Label
var title: Label
var body: Label
var glyph: Control
var skip_b: Button
var hold_skip := 0.0
var _view_device := -1
var dp := 1.0
var auto_check := true       # checks drive tick() themselves
var fresh := false           # this session created the slot (main.begin erases "new_slot" once the world is up)
var forced := false          # start_tips(): replay regardless of the mission
var _offer_t := 0.0
var _nap := 0.0
var _gap := 0.0
var _done_t := 0.0
var _sprint_s := 0.0
var _jumped := false
var _photo_saved := false
var _photo_hooked: Object = null
var _rider_hooked: Object = null
var _last_device := ""
var _shown_t := 0.0          # b40 CAMTUNE: s the current tip has been on screen; actions count only once it was seen
var _map_seen := false       # b40 CAMTUNE: the map was opened while the map tip was current (latched; the tip hides then)
var _used := {}              # action -> how often she has pressed it in this session
var lesson: Dictionary = {}  # b93: FIRST_RIDE.lesson() on the card now ({} when none)

func _ready():
	name = "FirstSteps"
	layer = 10
	panel = PanelContainer.new()
	panel.name = "FirstStepsCard"
	panel.theme = MENUS.make_theme()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(row)
	glyph = Control.new()
	glyph.name = "Glyph"
	glyph.custom_minimum_size = Vector2(64, 52)
	glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glyph.draw.connect(_draw_glyph)
	row.add_child(glyph)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(top)
	kicker = Label.new()
	kicker.theme_type_variation = "SmallCaps"
	kicker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kicker.add_theme_color_override("font_color", MENUS.ACCENT)
	top.add_child(kicker)
	skip_b = Button.new()
	skip_b.name = "Skip"
	skip_b.text = "Skip"
	skip_b.flat = true
	skip_b.focus_mode = Control.FOCUS_NONE
	skip_b.tooltip_text = "Skip the tutorial"
	skip_b.pressed.connect(skip)
	top.add_child(skip_b)
	title = Label.new()
	title.name = "Title"
	title.theme_type_variation = "Heading"
	col.add_child(title)
	body = Label.new()
	body.name = "Body"
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_color_override("font_color", MENUS.TEXT)
	col.add_child(body)
	for l in [kicker, title, body]: l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.hide()
	_build_tips()
	get_viewport().size_changed.connect(_layout)
	_layout()
	LAYOUT.add(panel, "bc", 2, {"coop": true, "voice": "tip"})

func _build_tips():
	tips = [
		{"id": "sprint", "title": "Sprint", "words": "Hold to sprint", "glyph": "sprint",
			"body": func(): return "Hold %s while you move. It works on your bike too." % _name("sprint"),
			"done": func(): return _sprint_s >= 0.5},
		{"id": "jump", "title": "Jump", "words": "Jump over curbs", "glyph": "jump",
			"body": func(): return "%s to hop over curbs and benches." % PROMPTS.action("jump"),
			"done": func(): return _jumped},
		{"id": "map", "title": "Open the map", "words": "Open the map", "glyph": "map",
			"body": func(): return "%s. Your route is the blue line. Close it the same way." % PROMPTS.action("map"),
			"done": func(): return _map_seen},
		{"id": "photo", "title": "Take a picture", "words": "Take a picture", "glyph": "photo",
			"body": func(): return _photo_text(),
			"done": func(): return _photo_saved},
	]

func _name(id: String) -> String:
	if id == "sprint" and PROMPTS.device() == "touch": return "the Sprint button"
	if id == "sprint" and PROMPTS.pad():
		return preload("res://ui/a11y_prefs.gd").pad_name("sprint").replace(" / ", " or ")
	return PROMPTS.key(id)  # b40 CAMTUNE: the player's own (rebound) key / button

func _photo_text() -> String:
	match PROMPTS.device():
		"touch": return "Tap the camera button, then Save to keep a postcard."
	return "Press %s for the camera, then %s to take the picture." % [PROMPTS.key("photo"), PROMPTS.key("photo_save")]

# --- persistence -------------------------------------------------------------------------------------------------

static func device_done() -> bool:
	if not FileAccess.file_exists(DEVICE_FILE): return false
	var d = JSON.parse_string(FileAccess.get_file_as_string(DEVICE_FILE))
	return d is Dictionary and str(d.get("tutorial", "")) in ["done", "skipped"]

static func remember_device(result: String) -> void:
	var d = JSON.parse_string(FileAccess.get_file_as_string(DEVICE_FILE)) if FileAccess.file_exists(DEVICE_FILE) else {}
	if not d is Dictionary: d = {}
	d.tutorial = result
	var f := FileAccess.open(DEVICE_FILE, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(d))

# A new story slot with Mike's first job under way. Old saves never get an unexpected tutorial.
func wanted() -> bool:
	# b40 CAMTUNE (playtester on 2.19: "add back the tutorial"): every new story slot teaches the four steps again. b39
	# also skipped it when this device had finished or skipped it once (user://first_steps.json), so anyone who played
	# 2.18 never saw it in a new 2.19 game. The device file is still written (device_done() for anything that asks).
	if main == null or not fresh or main.save.has("first_steps"): return false
	if main.has_method("free_play") and main.free_play(): return false
	return main.save.get("quests", {}).has(QUEST)

# --- flow --------------------------------------------------------------------------------------------------------

func start_tips():
	forced = true
	stage = "tips"
	index = 0
	_reset_counters()
	_gap = 0.4
	_render()

func _reset_counters():
	_sprint_s = 0.0
	_jumped = false
	_photo_saved = false
	_done_t = 0.0
	_shown_t = 0.0
	_map_seen = false

func skip():
	if stage != "tips" or not lesson.is_empty(): return
	_finish("skipped")

func _finish(result: String):
	stage = "done"
	_view_device = -1
	hold_skip = 0.0
	panel.hide()
	if main:
		main.save["first_steps"] = result
		if main.get("lifestyle") and main.lifestyle and main.lifestyle.has_method("save"): main.lifestyle.save()
	remember_device(result)

func _render():
	if stage != "tips" or index >= tips.size(): return
	var tip: Dictionary = tips[index]
	kicker.text = "QUICK TIP  ·  %d OF %d" % [index + 1, tips.size()]
	title.text = tip.words
	body.text = tip.body.call()
	skip_b.text = {"touch": "Skip", "pad": "Hold View to skip", "kb": "Backspace to skip"}[PROMPTS.device()]
	_small(true)
	glyph.queue_redraw()
	_layout()

# A tip is one line beside its button plus a brief skip hint; a lesson of the story keeps its sentence.
func _small(tip: bool):
	kicker.hide()
	body.visible = not tip
	skip_b.visible = tip
	var top := skip_b.get_parent()
	top.visible = skip_b.visible
	top.get_parent().move_child(top, 2 if tip else 0)

func _render_lesson():
	kicker.text = lesson.kicker
	title.text = lesson.title
	body.text = lesson.body
	_small(false)
	skip_b.hide()
	glyph.queue_redraw()
	_layout()

# The pending lesson owns the card (true: the tips wait this tick). Shown whenever play is; hidden under menus, the
# map and conversations, and back when they close.
func _tick_lesson() -> bool:
	var want: Dictionary = FIRST_RIDE.lesson(main)
	if want.is_empty():
		if lesson.is_empty(): return false
		lesson = {}
		LAYOUT.set_voice(panel, "tip")
		panel.hide()
		if stage == "tips" and _gap <= 0.0: _render()
		return false
	if want != lesson:
		lesson = want
		LAYOUT.set_voice(panel, "reply")     # she cannot go on without it: before birds and notes
		_render_lesson()
	var talking: bool = main.content != null and main.content.get("talk_npc") != null and main.content.talk_npc != ""
	var map_open: bool = main.get("map") != null and main.map.visible
	panel.visible = not _blocked() and not (ControllerUI.blocks_gameplay() and not map_open) and not talking and not map_open
	return true

func _layout():
	var touch: bool = TOUCH.wanted()
	dp = preload("res://ui/touch_scroll.gd").dp(get_viewport()) if touch else 1.0
	var size := get_viewport().get_visible_rect().size
	var width := minf(size.x - 36.0 * dp, clampf(size.x * 0.36, 360.0, 470.0) * dp)  # b40 UX: wide enough for ~45-character lines
	var style := MENUS._box(Color(MENUS.INK, 0.86), Color(MENUS.ACCENT, 0.5), 1, int(14 * dp), int(16 * dp), int(10 * dp))
	style.border_width_left = int(4 * dp)
	style.shadow_color = Color(0, 0, 0, 0.3)
	style.shadow_size = int(12 * dp)
	style.shadow_offset = Vector2(0, 3)
	panel.add_theme_stylebox_override("panel", style)
	kicker.add_theme_font_size_override("font_size", int(15 * dp))
	title.add_theme_font_size_override("font_size", int(24 * dp))
	body.add_theme_font_size_override("font_size", int(17 * dp))
	skip_b.add_theme_font_size_override("font_size", int((15 if touch else 13) * dp))
	skip_b.add_theme_color_override("font_color", MENUS.TEXT if touch else Color(MENUS.TEXT, 0.65))
	skip_b.alignment = HORIZONTAL_ALIGNMENT_CENTER if touch else HORIZONTAL_ALIGNMENT_LEFT
	skip_b.custom_minimum_size = Vector2(0, (44.0 if touch else 18.0) * dp)
	glyph.custom_minimum_size = Vector2(64, 52) * dp
	if lesson.is_empty(): width = 0.0
	panel.custom_minimum_size.x = width
	panel.size.x = width
	body.custom_minimum_size.x = maxf(0.0, width - (64 + 14 + 36) * dp)
	panel.reset_size()

# --- the device glyph --------------------------------------------------------------------------------------------

const PAD := {"sprint": ["RT", "pill"], "jump": ["A", "a"], "map": ["LB", "pill"], "photo": ["RB", "pill"], "cycle_mode": ["Y", "a"]}
const KEYS := {"sprint": "Shift", "jump": "Space", "map": "M", "photo": "P", "cycle_mode": "Tab"}
const TOUCH_ICON := {"cycle_mode": "wheels"}  # touch_controls' icon where it differs from the action id
const FACE := {"Y": Color(0.86, 0.64, 0.16), "B": Color(0.78, 0.26, 0.22), "X": Color(0.24, 0.44, 0.78)}  # A stays green

# The action whose glyph the card shows: the lesson's, else the current tip's ("" for none).
func glyph_id() -> String:
	if not lesson.is_empty(): return str(lesson.glyph)
	return tips[index].glyph if stage == "tips" and index < tips.size() else ""

func _draw_glyph():
	var id := glyph_id()
	if id == "": return
	var c := glyph.size * 0.5
	var font: Font = MENUS._face(MENUS.SOURCE_SANS, {"wght": 720})
	if _done_t > 0.0 and lesson.is_empty():  # a gold tick while the finished tip lingers
		glyph.draw_circle(c, 20 * dp, Color(MENUS.ACCENT, 0.95))
		glyph.draw_polyline(PackedVector2Array([c + Vector2(-9, 0) * dp, c + Vector2(-2, 7) * dp, c + Vector2(10, -7) * dp]), MENUS.INK, 3.5 * dp, true)
		return
	match PROMPTS.device():
		"touch":
			glyph.draw_circle(c, 22 * dp, Color(MENUS.INK, 0.55))
			glyph.draw_arc(c, 22 * dp, 0, TAU, 40, Color(MENUS.TEXT, 0.7), 1.5 * dp, true)
			TOUCH.icon(glyph, TOUCH_ICON.get(id, id), c, 11.0 * dp, Color(MENUS.TEXT, 0.95))
		"pad":
			var p: Array = PAD[id].duplicate()
			var own: String = PROMPTS.key(id)  # b40 CAMTUNE: a rebound button shows itself
			if own != "" and own != PROMPTS.LABELS[id][1]: p = [own, "a" if own in ["A", "B", "X", "Y"] else "pill"]
			if p[1] == "a":
				glyph.draw_circle(c + Vector2(0, 2) * dp, 19 * dp, Color(MENUS.INK, 0.6))
				glyph.draw_circle(c, 19 * dp, FACE.get(p[0], Color(0.34, 0.62, 0.3)))
				glyph.draw_arc(c, 18 * dp, 0, TAU, 32, Color(1, 1, 1, 0.35), 1.4 * dp, true)
			else:
				var r := Rect2(c - Vector2(26, 15) * dp, Vector2(52, 30) * dp)
				var sb := MENUS._box(Color(0.22, 0.2, 0.19), Color(1, 1, 1, 0.3), 1, int(10 * dp))
				glyph.draw_style_box(sb, r)
			var fs := int(19 * dp)
			var t: String = p[0]
			var sz := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			glyph.draw_string(font, c + Vector2(-sz.x / 2, sz.y * 0.32), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1))
		_:
			var t: String = PROMPTS.key(id) if PROMPTS.key(id) != "" else KEYS[id]
			var fs := int(18 * dp)
			var sz := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			var w := maxf(34 * dp, sz.x + 18 * dp)
			var r := Rect2(c - Vector2(w * 0.5, 17 * dp), Vector2(w, 34 * dp))
			var cap := StyleBoxFlat.new()
			cap.bg_color = Color(MENUS.TEXT, 0.96)
			cap.set_corner_radius_all(int(7 * dp))
			cap.border_width_bottom = int(4 * dp)
			cap.border_color = Color(0.72, 0.62, 0.48)
			cap.anti_aliasing = true
			glyph.draw_style_box(cap, r)
			glyph.draw_string(font, c + Vector2(-sz.x / 2, sz.y * 0.28 - 1 * dp), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, MENUS.INK)

# --- input & detection -------------------------------------------------------------------------------------------

func _talking() -> bool:
	return main != null and main.content != null and main.content.get("talk_npc") != null and main.content.talk_npc != ""

func _input(e: InputEvent):
	PROMPTS.note_event(e)
	if stage != "tips" and not fresh: return
	if stage == "tips" and e is InputEventJoypadButton and e.button_index == JOY_BUTTON_BACK:
		if not e.pressed and e.device == _view_device:
			_view_device = -1
			hold_skip = 0.0
		elif e.pressed and lesson.is_empty() and not _blocked() and not ControllerUI.blocks_gameplay() and not _talking():
			_view_device = e.device
			get_viewport().set_input_as_handled()
			return
	for id in ["sprint", "jump", "map", "photo"]:
		if not e.is_echo() and e.is_action_pressed(id) and not ControllerUI.blocks_gameplay(): _used[id] = int(_used.get(id, 0)) + 1
	if e.is_action_pressed("jump") and not e.is_echo(): _jumped = _jumped or (_current() == "jump" and _seen())
	if stage == "tips" and e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_BACKSPACE and lesson.is_empty() and not _blocked() and not ControllerUI.blocks_gameplay() and not _talking():
		skip()
		get_viewport().set_input_as_handled()

func _current() -> String:
	return tips[index].id if stage == "tips" and index < tips.size() and lesson.is_empty() else ""

func _hook_photo():
	var ix := get_node_or_null("/root/Interact")
	var ex = ix.get("explore") if ix else null
	var ph = ex.get("photo") if ex else null
	if ph and ph != _photo_hooked and ph.has_signal("postcard_saved"):
		_photo_hooked = ph
		ph.postcard_saved.connect(func(_m): photo_taken())
	var rider = main.me()
	if rider and rider != _rider_hooked and rider.has_signal("jump_started"):
		if is_instance_valid(_rider_hooked):
			_rider_hooked.jump_started.disconnect(jump_taken)
		_rider_hooked = rider
		rider.jump_started.connect(jump_taken)

func jump_taken():
	if _current() == "jump" and _seen() and panel.visible and not _blocked():
		_jumped = true

# Public: a postcard was saved (photo_mode's signal; checks call it directly).
func photo_taken():
	if _current() == "photo" and _seen(): _photo_saved = true

# b40 CAMTUNE: an action counts for the current tip only once the tip has been on screen (b39 counted during the gap
# before it showed, so a rider already sprinting or hopping only ever saw a flash of ticks).
func _seen() -> bool:
	return _gap <= 0.0 and _shown_t > 0.0

# The game asks her something right now (a button prompt, an open conversation), or did a moment ago: a hint can wait.
var _asked_t := 0.0
func _asked(dt: float) -> bool:
	var hud: Node = main.get_node_or_null("HUD")
	if hud and hud.get("prompt") != null and hud.prompt.visible or main.content != null and main.content.talk.visible: _asked_t = 1.5
	else: _asked_t = maxf(0.0, _asked_t - dt)
	return _asked_t > 0.0

func _blocked() -> bool:
	var p = main.me()
	if p == null or main.menus.title_ui != null or main.menus.pause_ui != null or get_tree().paused: return true
	if main.get("cutscenes") and main.cutscenes and main.cutscenes.has_method("active") and main.cutscenes.active(): return true
	if main.get("begin_pending"): return true
	return false

func _process(dt):
	if stage != "tips" and lesson.is_empty() and not (main and main.save.has("new_slot")):  # a new game is seen at once
		_nap += dt
		if _nap < LOOK_S: return
		dt = _nap
		_nap = 0.0
	panel.size.y = panel.get_combined_minimum_size().y
	if auto_check: tick(dt)

# One step. Public so headless checks can drive it with synthetic input.
func tick(dt: float):
	if main == null or main.get("menus") == null: return
	if main.save.get("new_slot", false): fresh = true
	if _tick_lesson(): return
	if stage == "":
		_offer_t -= dt
		if _offer_t > 0.0: return
		_offer_t = 0.5
		if not _blocked() and wanted():
			stage = "tips"
			index = 0
			_reset_counters()
			_gap = GAP_S
		return
	if stage != "tips": return
	if not forced and not main.save.get("quests", {}).has(QUEST) and not main.save.get("done", []).has(QUEST):
		pass  # the mission was dropped: keep going quietly; the tips still teach
	_hook_photo()
	var blocked := _blocked()
	var talking: bool = main.content != null and main.content.get("talk_npc") != null and main.content.talk_npc != ""
	var map_open: bool = main.get("map") != null and main.map.visible
	var modal: bool = ControllerUI.blocks_gameplay() and not map_open
	# counters run whenever the game runs (the map step counts while the map is open)
	if not blocked and not modal:
		if _current() == "sprint" and Input.is_action_pressed("sprint") and _seen(): _sprint_s += dt
		if _current() == "map" and map_open and _seen(): _map_seen = true
	if _view_device >= 0 and Input.is_joy_button_pressed(_view_device, JOY_BUTTON_BACK) and lesson.is_empty() and not blocked and not modal and not talking and not map_open:
		hold_skip += dt
		if hold_skip >= 0.8:
			hold_skip = 0.0
			skip()
			return
	else:
		hold_skip = 0.0
		_view_device = -1
	var show := not blocked and not modal and not talking and not map_open and not _asked(dt)
	if _gap > 0.0:
		_gap -= dt
		panel.visible = false
		if _gap <= 0.0:
			if not forced and int(_used.get(tips[index].id, 0)) >= KNOWN: _next_tip()
			else: _render()
		return
	if _done_t > 0.0:
		_done_t -= dt
		if _done_t <= 0.0:
			_next_tip()
			return
		panel.visible = show
		return
	panel.visible = show
	if (show or (map_open and _map_seen)) and not LAYOUT.held(panel): _shown_t += dt  # the map tip reads on while its map is open
	if _shown_t >= TIP_S and not tips[index].done.call():
		_next_tip()
		return
	var tip: Dictionary = tips[index]
	if tip.id == "map" and main.has_method("map_block_reason") and main.map_block_reason() != "":
		return  # the story has the map closed for this beat: the tip waits
	if tip.done.call() and _shown_t >= READ_S:
		_done_t = DONE_S
		glyph.queue_redraw()
		return
	var dev := PROMPTS.device()
	if dev != _last_device:
		_last_device = dev
		_render()

func _next_tip():
	index += 1
	_reset_counters()
	panel.visible = false
	if index >= tips.size():
		_finish("done")
		return
	_gap = GAP_S

# b39: hidden the moment the pause lands (its _process stops while paused, so it would stay frozen behind the menu)
func _notification(what):
	if what == NOTIFICATION_PAUSED and is_instance_valid(panel): panel.visible = false
