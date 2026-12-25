# b40 UX: Pause -> Settings -> Controls -> "Rebind keys and buttons". One row per action (ui/a11y_prefs.gd REBINDABLE):
# the action, its key and its pad button. Press a cell, then the new key (keyboard cell) or button (pad cell); Esc / B
# while listening cancels. A press another action already uses moves over and that action shows "—" until rebound.
# Reset restores project.godot's defaults. Saved in user://settings.json "bindings"; prompts follow (input_prompts.gd).
# It is explore.page while open, so B / Esc closes it from the pad focus (ui/controller_ui.gd) like the Scrapbook.
extends Control

const MENUS = preload("res://ui/menus.gd")
const A11Y = preload("res://ui/a11y_prefs.gd")
var ex: Node
var listening := {}     # {action, kind, button}
var cells := {}         # "action:kind" -> Button
var note: Label

func _init(explore: Node = null):
	ex = explore
	name = "Rebind"

func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(MENUS.INK, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.add_theme_stylebox_override("panel", MENUS._box(Color(MENUS.INK, 0.97), Color(MENUS.ACCENT, 0.45), 1, 14, 24, 18))
	panel.set_anchors_preset(Control.PRESET_CENTER)
	add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	panel.add_child(v)
	var h := Label.new()
	h.text = "Keys and buttons"
	h.theme_type_variation = "Heading"
	v.add_child(h)
	note = Label.new()
	note.name = "Note"
	note.text = "Choose a key or button, then press the new one."
	note.add_theme_color_override("font_color", Color(MENUS.TEXT, 0.78))
	v.add_child(note)
	var sc := ScrollContainer.new()
	sc.name = "Scroll"
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var g := GridContainer.new()
	g.name = "Rows"
	g.columns = 3
	g.add_theme_constant_override("h_separation", 12)
	g.add_theme_constant_override("v_separation", 6)
	for t in ["", "KEYBOARD", "CONTROLLER"]:
		var l := Label.new()
		l.text = t
		l.theme_type_variation = "SmallCaps"
		g.add_child(l)
	for r in A11Y.REBINDABLE:
		if not InputMap.has_action(r[0]): continue
		var l := Label.new()
		l.text = r[1]
		l.custom_minimum_size.x = 170
		g.add_child(l)
		for kind in ["key", "pad"]:
			var b := Button.new()
			b.name = "%s_%s" % [r[0], kind]
			b.custom_minimum_size = Vector2(150, 0)
			b.alignment = HORIZONTAL_ALIGNMENT_CENTER
			b.pressed.connect(_listen.bind(r[0], kind, b))
			g.add_child(b)
			cells["%s:%s" % [r[0], kind]] = b
	sc.add_child(g)
	v.add_child(sc)
	var foot := HBoxContainer.new()
	foot.name = "Footer"
	foot.add_theme_constant_override("separation", 10)
	for a in [["Reset to defaults", func(): A11Y.reset_bindings(); _refresh(); note.text = "Back to the default keys and buttons."], ["Done", close]]:
		var b := Button.new()
		b.name = str(a[0]).replace(" ", "")
		b.text = a[0]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.pressed.connect(a[1])
		foot.add_child(b)
	v.add_child(foot)
	_refresh()
	_fit()
	get_viewport().size_changed.connect(_fit)
	var first: Control = cells.values()[0] if not cells.is_empty() else null
	if first: first.grab_focus.call_deferred()

func _fit():
	var vp := get_viewport().get_visible_rect().size
	var panel: Control = get_node("Panel")
	var want: Vector2 = panel.get_combined_minimum_size()
	var rows: Control = find_child("Rows", true, false)
	var hgt := minf(want.y + (rows.get_combined_minimum_size().y if rows else 0.0), vp.y - 32.0)
	var wid := minf(maxf(want.x, (rows.get_combined_minimum_size().x + 60.0) if rows else 560.0), vp.x - 24.0)
	panel.size = Vector2(wid, hgt)
	panel.position = (vp - panel.size) * 0.5

func _refresh():
	for k in cells:
		var a: String = k.get_slice(":", 0)
		cells[k].text = A11Y.key_name(a) if k.ends_with(":key") else A11Y.pad_name(a)

func _listen(action: String, kind: String, b: Button):
	listening = {"action": action, "kind": kind, "button": b}
	b.text = "Press a key…" if kind == "key" else "Press a button…"
	note.text = "Esc or B cancels." if kind == "key" else "Esc or Start cancels."

func _input(e: InputEvent):
	if listening.is_empty() or not e.is_pressed() or e.is_echo(): return
	var kind: String = listening.kind
	if (e is InputEventKey and e.physical_keycode == KEY_ESCAPE) or (e is InputEventJoypadButton and (e.button_index == JOY_BUTTON_START or (e.button_index == JOY_BUTTON_B and kind == "key"))):
		get_viewport().set_input_as_handled()
		listening = {}
		_refresh()
		note.text = "Choose a key or button, then press the new one."
		return
	var ok: bool = (kind == "key" and e is InputEventKey) or (kind == "pad" and e is InputEventJoypadButton and e.button_index != JOY_BUTTON_START)
	if not ok: return
	get_viewport().set_input_as_handled()
	var action: String = listening.action
	var b: Button = listening.button
	listening = {}
	var lost := A11Y.bind(action, e)
	_refresh()
	var label := ""
	for r in A11Y.REBINDABLE:
		if r[0] == lost: label = r[1]
	note.text = ("Moved from %s; give it a new one." % label) if lost != "" else "Saved."
	b.grab_focus.call_deferred()

func close():
	if ex and ex.get("page") == self: ex.page = null
	queue_free()
