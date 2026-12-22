extends PanelContainer
# Bike Valet modal: input, HUD and feedback. Rules and state live in
# bike_valet_rules.gd; the 3D diorama is bike_valet_board.gd.
const Rules := preload("res://ui/bike_valet_rules.gd")
const PROMPTS := preload("res://ui/input_prompts.gd")
const DROP := Rules.DROP
const PICKUP := Rules.PICKUP
const STEP_TIME := .11          # seconds per grid step while a direction is held
const STICK_DEADZONE := .35
const FINISH_DELAY := 1.8       # the finish banner plays before the results panel
const INK := Color("f5e7c8")
const MUTED := Color("a8c3bc")
const GOLD := Color("ffe1a0")
const HOT := Color("ff9f6e")
# Rules event -> [audio event, dB, pitch]
const SOUNDS := {
	"collect": ["ui_click", -8.0, 1.15], "park": ["ui_confirm", -9.0, 1.0], "repark": ["ui_click", -10.0, .9],
	"take": ["ui_click", -8.0, 1.3], "serve": ["party_pickup", -8.0, 1.0], "call": ["bicycle_bell", -12.0, 1.0],
	"mixup": ["party_bump", -8.0, 1.0], "walkout": ["party_trail_warning", -10.0, 1.0], "deny": ["ui_back", -12.0, 1.0],
	"hurry": ["party_tick", -12.0, 1.0], "wave": ["party_wave", -8.0, 1.0], "rush": ["party_ring", -14.0, 1.2],
	"challenge": ["coin_pickup", -8.0, 1.0], "streak_lost": ["party_fall", -14.0, 1.0], "go": ["party_go", -8.0, 1.0],
}

var life: Node
var rules = Rules.new()
var app_focused := true
var cancelled := false
var touch_direction := Vector2i.ZERO
var pad_direction := Vector2i.ZERO
var stick := Vector2.ZERO
var pad_device := -1
var held_pad := {}
var route: Array[Vector2i] = []
var route_interact := false
var move_wait := 0.0
var finish_scheduled := false
var reported := false

var status: Label
var streak_label: Label
var objective: Label
var queues: Label
var hint: Label
var banner: Label
var start_button: Button
var use_button: Button
var action_button: Button
var leave_button: Button
var prompt_device := ""
var movement_hint: Label
var board: Control

# Callers and checks address the shift through the panel; state lives in rules.
var config: Dictionary:
	get: return rules.config
var courier: Vector2i:
	get: return rules.courier
	set(v): rules.courier = v
var carrying: int:
	get: return rules.carrying
var jobs: Array:
	get: return rules.jobs
var racks: Array:
	get: return rules.racks
var served: int:
	get: return rules.served
var mistakes: int:
	get: return rules.mistakes
var score: int:
	get: return rules.score
var combo: int:
	get: return rules.combo
var elapsed: float:
	get: return rules.elapsed
var running: bool:
	get: return rules.running
var finished: bool:
	get: return rules.finished
var tutorial: bool:
	get: return rules.tutorial

func rack_cell(slot: int) -> Vector2i: return rules.rack_cell(slot)
func job(id: int) -> Dictionary: return rules.job(id)
func next_task() -> Dictionary: return rules.next_task()
func path_to(target: Vector2i) -> Array[Vector2i]: return rules.path_to(target)
func stars() -> int: return rules.stars()
func rating_title() -> String: return rules.rating_title()

func _ready():
	name = "BikeValet"
	add_to_group("shoulder_capture")
	var level := 0
	if life and life.get("main"): level = load("res://content/difficulty.gd").level(life.main)
	if rules.config.is_empty(): rules.setup(level)
	build_ui()
	refresh()
	Input.joy_connection_changed.connect(pad_connection)

func box(fill: Color, edge := Color.TRANSPARENT, border := 0, radius := 0, pad_x := 0, pad_y := 0) -> StyleBox:
	return preload("res://ui/menus.gd")._box(fill, edge, border, radius, pad_x, pad_y)

func label(parent: Node, size: int, color: Color, wrap := false) -> Label:
	var l := Label.new(); l.add_theme_font_size_override("font_size", size); l.add_theme_color_override("font_color", color)
	if wrap: l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l

func build_ui():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_theme_stylebox_override("panel", box(Color("13272d")))
	var screen := MarginContainer.new(); add_child(screen)
	for edge in ["left", "right", "top", "bottom"]: screen.add_theme_constant_override("margin_" + edge, 16)
	var layout := VBoxContainer.new(); layout.add_theme_constant_override("separation", 8); screen.add_child(layout)
	var top := HBoxContainer.new(); top.add_theme_constant_override("separation", 20); layout.add_child(top)
	label(top, 24, INK).text = "BIKE VALET"
	streak_label = label(top, 20, GOLD)
	streak_label.pivot_offset = Vector2(40, 14)
	status = label(top, 18, MUTED)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL; status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	board = preload("res://ui/bike_valet_board.gd").new(); board.setup(self)
	board.size_flags_vertical = Control.SIZE_EXPAND_FILL; board.custom_minimum_size.y = 180; layout.add_child(board)
	board.mouse_filter = Control.MOUSE_FILTER_STOP; board.gui_input.connect(board_input)
	# Wave calls and the finish rating play over the diorama.
	banner = label(board, 46, GOLD)
	banner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	banner.add_theme_color_override("font_outline_color", Color("18282b")); banner.add_theme_constant_override("outline_size", 14)
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE; banner.modulate.a = 0.0
	var footer := PanelContainer.new(); layout.add_child(footer)
	footer.add_theme_stylebox_override("panel", box(Color("1c353a"), Color("55756b"), 1, 10, 14, 10))
	var bottom := VBoxContainer.new(); bottom.add_theme_constant_override("separation", 6); footer.add_child(bottom)
	objective = label(bottom, 22, GOLD, true)
	queues = label(bottom, 16, INK)
	hint = label(bottom, 17, MUTED, true)
	var controls := HBoxContainer.new(); controls.add_theme_constant_override("separation", 8); bottom.add_child(controls)
	movement_hint = label(controls, 16, INK)
	movement_hint.text = "L / D-pad  Move"; movement_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	start_button = control_button(controls, "A  Begin shift", begin_shift)
	use_button = control_button(controls, "A  Interact", interact)
	action_button = control_button(controls, "Y  Guide me", go_to_task)
	leave_button = control_button(controls, "B  Leave", cancel)
	# Touch movement is available without taking space from the board on desktop.
	if preload("res://ui/touch_controls.gd").wanted():
		for entry in [["Left", Vector2i.LEFT], ["Up", Vector2i.UP], ["Down", Vector2i.DOWN], ["Right", Vector2i.RIGHT]]:
			var button := Button.new()
			preload("res://ui/arrow_button.gd").fit(button,entry[1],entry[0],1.,true)
			button.focus_mode = Control.FOCUS_NONE
			button.button_down.connect(func(): route.clear(); touch_direction = entry[1]; move_wait = 0.0)
			button.button_up.connect(func(): touch_direction = Vector2i.ZERO)
			controls.add_child(button)
	for control in controls.get_children():
		if not control is Button or control.icon: continue
		control.add_theme_font_size_override("font_size", 16)
		control.add_theme_color_override("font_color", INK)
		for state in ["normal", "hover", "pressed"]:
			control.add_theme_stylebox_override(state, box(Color("365e5d") if state == "hover" else Color("274443"), Color("64847b"), 1, 8, 12, 8))

func control_button(parent: Node, text: String, callback: Callable) -> Button:
	var button := Button.new(); button.text = text; button.custom_minimum_size.y = 48
	button.focus_mode = Control.FOCUS_NONE; button.pressed.connect(callback); parent.add_child(button)
	return button

# The shared menu/coop router releases gameplay actions while a modal is open.
# Read this modal's stick events directly instead of relying on those actions.
func manages_pad_focus() -> bool: return true
func is_capturing_shoulder_input() -> bool: return visible
func reset_movement():
	stick = Vector2.ZERO; held_pad.clear(); pad_direction = Vector2i.ZERO; touch_direction = Vector2i.ZERO
	route.clear(); route_interact = false; move_wait = 0.0
func pad_connection(device: int, connected: bool):
	if not connected and device == pad_device: reset_movement(); pad_device = -1
func _notification(what: int):
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT: app_focused = false; reset_movement()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN: app_focused = true

func begin_shift():
	if running or finished: return
	rules.begin(); after_rules()

func cancel():
	rules.stop(); cancelled = true
	# pad_input consumes Back before the shared menu router can clear aliases.
	# Do not carry B's gear/dive or Start's pause into the restored rider.
	for action in ["gear", "jet_down", "dive", "pause", "jump", "use", "interact", "cycle_mode", "ui_cancel"]:
		if InputMap.has_action(action): Input.action_release(action)
	life.main._pause_escape_frame = Engine.get_process_frames()
	life.end_story_concert(); life.close_panel()

func move(direction: Vector2i):
	if rules.move(direction): refresh()

func interact():
	if not running and not finished: begin_shift(); return
	rules.interact(); after_rules()

func tick(dt: float):
	rules.tick(dt); after_rules()

# Y: during the untimed first bike it demonstrates the full handoff; once the
# clock runs it only walks to the suggested station, so A stays the player's call.
func go_to_task():
	if not running: begin_shift(); return
	var task := next_task()
	if task.cell.x < 0: return
	route_to(task.cell, tutorial)

func route_to(target: Vector2i, then_interact := true):
	route_interact = then_interact and (target in [DROP, PICKUP] or rules.is_rack(target))
	for slot in racks.size():
		if target == rack_cell(slot): target = rules.rack_front(slot)
	route = path_to(target)
	if route.is_empty() and courier == target and route_interact: route_interact = false; interact()

func _process(dt: float):
	if not running or finished or get_tree().paused or not app_focused: return
	move_wait -= dt
	var vector := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if stick.length() > STICK_DEADZONE: vector = stick
	if move_wait <= 0:
		if touch_direction != Vector2i.ZERO: route.clear(); move(touch_direction); move_wait = STEP_TIME
		elif pad_direction != Vector2i.ZERO: route.clear(); move(pad_direction); move_wait = STEP_TIME
		elif vector.length() > .4:
			route.clear()
			move(Vector2i(int(signf(vector.x)), 0) if absf(vector.x) > absf(vector.y) else Vector2i(0, int(signf(vector.y))))
			move_wait = STEP_TIME
		elif not route.is_empty():
			var next: Vector2i = route.pop_front()
			move(next - courier); move_wait = STEP_TIME
			if route.is_empty() and route_interact: route_interact = false; interact()
	tick(dt)

# ---- Feedback --------------------------------------------------------------------
func after_rules():
	for e in rules.take_events(): react(e)
	refresh()

func react(e: Dictionary):
	var kind: String = e.kind
	if SOUNDS.has(kind):
		var s: Array = SOUNDS[kind]
		var pitch: float = s[2]
		if kind in ["park", "serve"]: pitch *= 1.0 + .04 * float(mini(combo, 8))  # climbing pitch sells the streak
		cue(s[0], s[1], pitch)
	var color := GOLD
	match kind:
		"serve":
			color = Color("9be38a") if e.get("quick", false) else GOLD
			pop(e.cell, ("Quick! " if e.get("quick", false) else "Thanks! ") + e.text, color, true)
			if e.get("quick", false): cue("coin_pickup", -12.0, 1.1)
			pulse_streak()
		"park":
			pop(e.cell, e.text, Color("ffd36e") if e.get("match", false) else INK, e.get("match", false)); pulse_streak()
		"collect", "call": pop(e.cell, e.text, ticket_color(int(e.get("color", 0))))
		"take": pop(e.cell, e.text, INK)
		"mixup", "walkout", "streak_lost": pop(e.cell, e.text, HOT, kind == "mixup"); shake()
		"hurry": pop(e.cell, e.text, HOT)
		"challenge": pop(e.cell, e.text, Color("9be38a"), true); show_banner("Mary's challenge done!", Color("9be38a"))
		"wave": show_banner(e.text, GOLD)
		"rush": pop(e.cell, e.text, Color("ffd36e"))
		"go": show_banner("SHIFT START!", GOLD)
		"finish": finish(int(e.get("stars", 0)))

func pop(at: Vector2i, text: String, color: Color, big := false):
	if text != "" and board.has_method("pop"): board.pop(at, text, color, big)
	if board.has_method("react"): board.react(at, text)

func pulse_streak():
	if combo < 2 or not is_inside_tree(): return
	streak_label.scale = Vector2.ONE * 1.35
	create_tween().tween_property(streak_label, "scale", Vector2.ONE, .25).set_trans(Tween.TRANS_BACK)

func shake():
	if not is_inside_tree(): return
	# The board sits at x 0 in its VBox; a few pixels of shake settle back there.
	var t := create_tween()
	for x in [10.0, -8.0, 5.0, 0.0]: t.tween_property(board, "position:x", x, .04)

func ticket_color(index: int) -> Color:
	return board.PALETTE[index % board.PALETTE.size()]

func show_banner(text: String, color: Color, hold := 1.1):
	banner.text = text; banner.add_theme_color_override("font_color", color)
	if not is_inside_tree(): banner.modulate.a = 1.0; return
	banner.modulate.a = 1.0; banner.scale = Vector2.ONE
	var t := create_tween()
	t.tween_interval(hold); t.tween_property(banner, "modulate:a", 0.0, .35)

func finish(star_count: int):
	if finish_scheduled: return
	finish_scheduled = true
	var line := "★".repeat(star_count) + "☆".repeat(3 - star_count)
	show_banner("SHIFT DONE!\n%s  %s" % [line, rating_title()], GOLD, FINISH_DELAY)
	cue("party_finish" if rules.passed() else "party_trail_penalty", -8.0, 1.0)
	if star_count == 3: cue("party_crown", -8.0, 1.0)
	reset_movement()
	if is_inside_tree(): get_tree().create_timer(FINISH_DELAY, false).timeout.connect(finish_shift)
	else: finish_shift()

func finish_shift():
	if reported or cancelled or not is_instance_valid(life): return
	reported = true
	life.finish_bike_valet(rules.passed(), served, mistakes)

# Backstop: if anything closes the panel during the finish banner, the result is
# still reported (deferred, after that close) so a passed shift is never lost.
func _exit_tree():
	if finish_scheduled and not reported and not cancelled and is_instance_valid(life):
		reported = true
		life.finish_bike_valet.call_deferred(rules.passed(), served, mistakes)

func refresh():
	if not is_instance_valid(status): return
	var left: int = int(config.customers) - served - int(rules.walkouts)
	status.text = "%s   |   %d returned · %d to go   |   %d pts" % ["Practice · no timer" if tutorial else rules.wave_name(), served, maxi(0, left), score]
	streak_label.text = "STREAK ×%s" % String.num(rules.multiplier(), 2) if combo >= 2 else ""
	streak_label.add_theme_color_override("font_color", HOT if combo >= Rules.STREAK_CAP else GOLD)
	var holding := "Hands free" if carrying < 0 else "Carrying " + Rules.tag(job(carrying))
	queues.text = "%s   ·   %d in line   ·   %d owners waiting   ·   Mary: %s" % [holding, rules.drop_line().size(), rules.waiting_owners().size(), rules.challenge_text()]
	objective.text = next_task().text if running else ("Shift over!" if finished else "Park festival bikes. Hand back the RIGHT bike when its owner shows the claim tag.")
	hint.text = rules.feedback if running or finished else "First bike is untimed. Then riders arrive faster and faster: match bike colors to racks for bonus points, keep the streak alive."
	action_button.visible = running
	use_button.visible = running
	start_button.visible = not running and not finished
	refresh_prompts()
	board.queue_redraw()

func refresh_prompts():
	if not is_instance_valid(start_button): return
	var device:=prompt_device if prompt_device!="" else PROMPTS.device()
	var use_key:=""
	var guide_key:=""
	var back_key:=""
	if device=="pad":
		use_key="A  ";guide_key="Y  ";back_key="B  "
		movement_hint.text="Left stick / D-pad  Move"
	elif device=="kb":
		var bindings: Script=load("res://ui/a11y_prefs.gd")
		var use_name: String=bindings.key_name("use")
		use_key="Space"+(" / "+use_name if use_name not in ["Space","Tab","Escape","Esc","—",""] else "")+"  "
		guide_key="Tab  ";back_key="Esc  "
		movement_hint.text=" / ".join([bindings.key_name("move_forward"),bindings.key_name("move_left"),bindings.key_name("move_back"),bindings.key_name("move_right")])+"  Move"
	else:
		movement_hint.text="Tap a station to move"
	start_button.text=use_key+"Begin shift"
	use_button.text=use_key+interaction_label()
	action_button.text=guide_key+"Guide me"
	leave_button.text=back_key+"Leave"

func note_prompt_event(event: InputEvent):
	var device:=""
	if event is InputEventScreenTouch or event is InputEventScreenDrag: device="touch"
	elif (event is InputEventJoypadButton and event.pressed) or (event is InputEventJoypadMotion and absf(event.axis_value)>STICK_DEADZONE): device="pad"
	elif ((event is InputEventKey and event.pressed) or (event is InputEventMouseButton and event.pressed)) and event.device!=InputEvent.DEVICE_ID_EMULATION: device="kb"
	if device=="":return
	PROMPTS.note_event(event)
	prompt_device=device
	refresh_prompts()

func interaction_label() -> String:
	if rules.near(DROP): return "Tag bike" if carrying < 0 else "Hands full"
	if rules.near(PICKUP): return "Hand over" if carrying >= 0 else "Pickup"
	if rules.rack_near() >= 0: return "Park bike" if carrying >= 0 else "Get bike"
	return "Interact"

# ---- Input -----------------------------------------------------------------------
func _input(event: InputEvent):
	if pad_input(event): get_viewport().set_input_as_handled()

func is_back(event: InputEvent) -> bool:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"): return true
	return event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_B, JOY_BUTTON_START]

func pad_input(event: InputEvent) -> bool:
	note_prompt_event(event)
	# During the SHIFT DONE banner, Back must not reach lifestyle's close-panel
	# handler: that would discard the result before it is reported.
	# main polls the pause action itself, so mark this press consumed as cancel() does.
	if finish_scheduled and not reported and not cancelled:
		if not is_back(event): return false
		if life and life.get("main") and "_pause_escape_frame" in life.main: life.main._pause_escape_frame = Engine.get_process_frames()
		return true
	if not visible or finished or get_tree().paused or not app_focused: return false
	if event is InputEventKey and event.echo: return false
	if event is InputEventJoypadMotion and event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		if pad_device >= 0 and event.device != pad_device and stick.length() > STICK_DEADZONE: return true
		if event.device != pad_device: stick = Vector2.ZERO; held_pad.clear(); pad_direction = Vector2i.ZERO
		pad_device = event.device
		stick.x = event.axis_value if event.axis == JOY_AXIS_LEFT_X else stick.x
		stick.y = event.axis_value if event.axis == JOY_AXIS_LEFT_Y else stick.y
		if stick.length() > STICK_DEADZONE: route.clear()
		return true
	if is_back(event):
		cancel(); return true
	if (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_Y) or (event is InputEventKey and event.pressed and (event.physical_keycode==KEY_TAB or event.keycode==KEY_TAB)):
		go_to_task(); return true
	var use_pressed: bool = event.is_action_pressed("use") or event.is_action_pressed("interact") or (event is InputEventKey and event.pressed and (event.physical_keycode == KEY_SPACE or event.keycode == KEY_SPACE))
	if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A: use_pressed = true
	if use_pressed:
		interact(); return true
	elif event is InputEventJoypadButton and event.button_index in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN]:
		var direction: Vector2i = {JOY_BUTTON_DPAD_LEFT: Vector2i.LEFT, JOY_BUTTON_DPAD_RIGHT: Vector2i.RIGHT, JOY_BUTTON_DPAD_UP: Vector2i.UP, JOY_BUTTON_DPAD_DOWN: Vector2i.DOWN}[event.button_index]
		if event.device != pad_device: reset_movement(); pad_device = event.device
		if event.pressed: route.clear(); held_pad[event.button_index] = direction; move_wait = 0.0
		else: held_pad.erase(event.button_index)
		pad_direction = Vector2i.ZERO if held_pad.is_empty() else held_pad.values().back()
		return true
	return false

# Click/tap walks a legal route to a station and works it; racks route to their aisle cell.
func board_input(event: InputEvent):
	if not running or finished: return
	var point := Vector2.INF
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT: point = event.position
	elif event is InputEventScreenTouch and event.pressed: point = event.position
	if not point.is_finite(): return
	var target: Vector2i = board.grid_from_local(point)
	if target.x < 0: return
	route_to(target)
	board.accept_event()

func cue(id: String, db: float, pitch := 1.0):
	var audio := get_node_or_null("/root/Audio")
	if audio: audio.play_event(id, null, db, pitch)
