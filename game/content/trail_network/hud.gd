extends CanvasLayer
# Trail Network presentation: short walkie captions and the task's one score
# pill. Both are placed by the shared HUD overlap arbiter.
const LAYOUT = preload("res://ui/ui_layout.gd")
const CAPTION_SECONDS := 4.5
var main: Node
var caption: Label
var meter: Label
var _queue: Array = []
var _caption_t := 0.0

func _init(owner_main: Node):
	main = owner_main
	name = "TrailNetworkHud"
	layer = 6
	process_mode = Node.PROCESS_MODE_PAUSABLE

func _ready():
	var root := Control.new(); root.name = "Root"; root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	if main and main.get("MENUS"): root.theme = main.MENUS.make_theme()
	add_child(root)
	caption = Label.new(); caption.theme_type_variation = "HudPill"; caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.custom_minimum_size = Vector2(420, 0); caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size", 19); caption.visible = false; caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(caption); LAYOUT.add(caption, "bc", 3)
	meter = Label.new(); meter.theme_type_variation = "HudPillCaps"; meter.visible = false; meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter.add_theme_font_size_override("font_size", 20); meter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(meter); LAYOUT.add(meter, "tc", 5)

func _exit_tree():
	for c in [caption, meter]: LAYOUT.remove(c)

# The task's own score, always on screen while it runs: "Wishes heard 2 / 5".
func show_meter(text: String):
	meter.visible = text != ""
	if meter.text != text: meter.text = text

# A short pop of the score pill when it changes for the better.
func pulse_meter(color := Color("8fe08a")):
	meter.pivot_offset = meter.size * .5
	var tween := meter.create_tween()
	meter.scale = Vector2.ONE * 1.25; meter.modulate = color
	tween.tween_property(meter, "scale", Vector2.ONE, .35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(meter, "modulate", Color.WHITE, .5)

# --- captions ---------------------------------------------------------------------
func say(speaker: String, text: String, seconds := CAPTION_SECONDS):
	_queue.append([speaker, text, seconds])
	if not caption.visible: _next_caption()

func _next_caption():
	if _queue.is_empty():
		caption.visible = false; return
	var line: Array = _queue.pop_front()
	caption.text = ("%s · %s" % [line[0], line[1]]) if str(line[0]) != "" else str(line[1])
	_caption_t = float(line[2]); caption.visible = true

func clear_captions():
	_queue.clear(); caption.visible = false

func _process(dt: float):
	if caption.visible and not LAYOUT.held(caption):
		_caption_t -= dt
		if _caption_t <= 0.0: _next_caption()
