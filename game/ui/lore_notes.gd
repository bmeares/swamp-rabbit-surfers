extends CanvasLayer
# b32 Greenville notes: when a mission step finishes, one short, sourced piece of real Greenville history
# appears beside the action for a few seconds and is filed in Scrapbook → Journal → Greenville Lore.
# Never modal, never in the way: it waits while a conversation, menu, chapter scene or world game runs.
const ART = preload("res://ui/hud_art.gd")
const P = preload("res://ui/palette.gd")
const SHOW_S := 5.0           # the text is kept in the Journal

var main: Node
var queue: Array = []
var current: Dictionary = {}
var shown_for := 0.0
var _wait_until := 0          # ms
var panel: PanelContainer
var kicker: Label
var title: Label
var body: Label
var footer: Label
var close: Button
var dp := 1.0

func _ready():
	name = "LoreNotes"
	layer = 8
	panel = PanelContainer.new()
	panel.name = "GreenvilleNote"
	panel.theme = preload("res://ui/menus.gd").make_theme()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 4)
	panel.add_child(column)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(top)
	kicker = Label.new()
	kicker.theme_type_variation = "SmallCaps"
	kicker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(kicker)
	close = Button.new()
	close.text = "×"
	close.flat = true
	close.focus_mode = Control.FOCUS_NONE
	close.tooltip_text = "Hide this note (it stays in the Journal)"
	close.pressed.connect(func(): shown_for = SHOW_S)
	top.add_child(close)
	title = Label.new()
	title.theme_type_variation = "Heading"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(title)
	body = Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(body)
	footer = Label.new()
	footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(footer)
	for l in [kicker, title, body, footer]: l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.hide()
	get_viewport().size_changed.connect(_layout)
	_layout()
	# b39: placed by the arbiter (ui/ui_layout.gd) on the right under the minimap; one notice at a time, it waits while held
	preload("res://ui/ui_layout.gd").add(panel, "tr", 22, {"group": "notice", "coop": true})

# note: {title, text, source, url}
func show_note(note: Dictionary, heading := "GREENVILLE NOTE"):
	if note.is_empty() or str(note.get("text", "")) == "": return
	var entry := note.duplicate()
	entry.heading = heading
	for q in queue + [current]:
		if q.get("text", "") == entry.text: return
	queue.append(entry)

# Somebody speaks or holds something up: whoever runs that scene asks again every frame, and the note comes after it.
func wait(seconds := .3):
	_wait_until = Time.get_ticks_msec() + int(seconds * 1000.0)

func _blocked() -> bool:
	if main == null or main.get("menus") == null or main.me() == null: return true
	if Time.get_ticks_msec() < _wait_until or main.get("travel_pending") == true: return true   # nor under the picture of a journey
	if main.menus.title_ui != null or main.menus.pause_ui != null or get_tree().paused: return true
	if ControllerUI.blocks_gameplay(): return true
	if main.get("map") != null and main.map.visible: return true
	var life = main.get("lifestyle")
	if life and life.director and is_instance_valid(life.director.panel): return true
	if life and not life.concert_return.is_empty(): return true
	var wm = main.get("world_missions")
	if wm and wm.arena and wm.arena.active(): return true
	if wm and wm.hands and wm.hands.place and wm.hands.place.get("who") != null: return true  # somebody is printing: the note waits
	if main.content and main.content.has_method("in_a_task") and wm and wm.get("hands") and wm.get("stops") and main.content.in_a_task(): return true  # not in the middle of a task
	if main.content and main.content.photo_cam != null: return true
	return false

func _process(dt):
	if current.is_empty() and queue.is_empty():  # nothing to tell
		if panel.visible: panel.hide()
		return
	# Labels reflow after the width is set; keep the card exactly as tall as its text.
	panel.size.y = panel.get_combined_minimum_size().y
	var blocked := _blocked()
	if current.is_empty():
		if blocked:
			panel.hide()
			return
		current = queue.pop_front()
		shown_for = 0.0
		kicker.text = current.heading
		title.text = current.get("title", "")
		title.visible = title.text != ""
		body.text = current.text
		footer.text = "Saved in Scrapbook → Journal"
		if str(current.get("source", "")) != "": footer.text += "\n" + str(current.source)
		panel.reset_size()
		_layout()
	if blocked:
		panel.hide()
		return
	if not preload("res://ui/ui_layout.gd").held(panel): shown_for += dt
	panel.visible = shown_for < SHOW_S
	panel.modulate.a = clampf(shown_for / 0.4, 0.0, 1.0) * clampf((SHOW_S - shown_for) / 0.8, 0.0, 1.0)
	if shown_for >= SHOW_S:
		current = {}

func _layout():
	var touch: bool = preload("res://ui/touch_controls.gd").wanted()
	dp = preload("res://ui/touch_scroll.gd").dp(get_viewport()) if touch else 1.0
	var size := get_viewport().get_visible_rect().size
	var width := minf(size.x - 32 * dp, 380 * dp)
	var style := ART.sign(P.PAPER, roundi(20 * dp), roundi(15 * dp), roundi(10 * dp))
	panel.add_theme_stylebox_override("panel", style)
	ART.type(kicker, ART.bold(), roundi(14 * dp), P.MOSS)
	ART.type(title, ART.heading(), roundi(22 * dp), P.INK)
	ART.type(body, ART.body(), roundi(17 * dp), P.WALNUT)
	ART.type(footer, ART.bold(), roundi(14 * dp), P.MOSS)
	close.add_theme_color_override("font_color", P.LEATHER)
	close.add_theme_font_size_override("font_size", roundi(22 * dp))
	close.custom_minimum_size = Vector2(36, 28) * dp
	panel.custom_minimum_size.x = width
	panel.size.x = width
	for l in [title, body, footer]: l.custom_minimum_size.x = width - style.get_minimum_size().x
	panel.reset_size()
	var portrait := size.y > size.x
	# Left column under the HUD card: clear of the centred mission card, the minimap and the
	# off-screen objective arrow (which hugs the side edges at mid-height).
	panel.position = Vector2(20 * dp, (size.y * 0.55 if portrait else 100 * dp))

# b39: hidden the moment the pause lands (its _process stops while paused, so it would stay frozen behind the menu)
func _notification(what):
	if what == NOTIFICATION_PAUSED and is_instance_valid(panel): panel.visible = false
