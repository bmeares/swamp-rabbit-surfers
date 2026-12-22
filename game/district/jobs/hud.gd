extends CanvasLayer
# Knox's finale on screen (b93): one readout per job (a pill at the top, with the swing or beat gauge under it
# when the job has one), a short title card between jobs, and walkie-style captions. Every panel goes through the
# shared HUD overlap arbiter (ui/ui_layout.gd) and reads at 1280 x 800, Deck and phone sizes.
const LAYOUT = preload("res://ui/ui_layout.gd")
const PROPS = preload("res://district/jobs/props.gd")
const CAPTION_SECONDS := 3.6
var main: Node
var caption: Label
var block: VBoxContainer
var meter: Label
var gauge: Control
var card: Label
var _queue: Array = []
var _caption_t := 0.0
var _card_t := 0.0
var gauge_mode := ""           # "", "swing" or "beat"
var gauge_value := 0.0         # swing: -1 back .. +1 forward; beat: 0 .. 1 of the beat
var gauge_sweet := 0.2         # swing: share of a period that is the sweet spot
var gauge_flash := 0.0
var gauge_flash_color := Color.WHITE
var crew: Control              # the rally stops as small portraits under the readout (gold once visited)
var crew_names: Array = []
var crew_on: Array = []
var gauge_label := ""          # a word over the gauge's gold zone ("SWING!", "BEAT")

func _init(owner_main: Node):
	main = owner_main
	name = "DistrictFinaleHud"
	layer = 6
	process_mode = Node.PROCESS_MODE_PAUSABLE

func _ready():
	var root := Control.new(); root.name = "Root"; root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	if main and main.get("MENUS"): root.theme = main.MENUS.make_theme()
	add_child(root)
	caption = Label.new(); caption.theme_type_variation = "HudPill"; caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.custom_minimum_size = Vector2(440, 0); caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size", 19); caption.visible = false; caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(caption); LAYOUT.add(caption, "bc", 3)
	block = VBoxContainer.new(); block.visible = false; block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	block.alignment = BoxContainer.ALIGNMENT_CENTER; block.add_theme_constant_override("separation", 6)
	root.add_child(block); LAYOUT.add(block, "tc", 5)
	meter = Label.new(); meter.theme_type_variation = "HudPillCaps"; meter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	meter.add_theme_font_size_override("font_size", 20); meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	block.add_child(meter)
	gauge = Control.new(); gauge.custom_minimum_size = Vector2(360, 46); gauge.visible = false; gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gauge.draw.connect(_draw_gauge); block.add_child(gauge)
	crew = Control.new(); crew.custom_minimum_size = Vector2(360, 40); crew.visible = false; crew.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crew.draw.connect(_draw_crew); block.add_child(crew)
	card = Label.new(); card.visible = false; card.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; card.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	card.set_anchors_preset(Control.PRESET_CENTER); card.size = Vector2(760, 150); card.position = Vector2(-380, -174)   # clear of the readout above it at text size Large
	card.pivot_offset = card.size * .5; card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_font_size_override("font_size", 50); card.add_theme_color_override("font_color", PROPS.CREAM)
	card.add_theme_color_override("font_outline_color", PROPS.DARK); card.add_theme_constant_override("outline_size", 16)
	card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(card)

func _exit_tree():
	for c in [caption, block]: LAYOUT.remove(c)

# The job's own readout, always on screen while it runs: "Crew 3/7 · 1:12 · gold pace".
func show_meter(text: String):
	block.visible = text != ""
	if meter.text != text: meter.text = text

func pulse(color := Color("8fe08a")):
	meter.pivot_offset = meter.size * .5
	var tween := meter.create_tween()
	meter.scale = Vector2.ONE * 1.22; meter.modulate = color
	tween.tween_property(meter, "scale", Vector2.ONE, .35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(meter, "modulate", Color.WHITE, .5)

func set_gauge(mode: String, value := 0.0, sweet := 0.2):
	gauge_mode = mode; gauge_value = value; gauge_sweet = sweet
	gauge.visible = mode != ""

func set_crew(names: Array, on: Array):
	crew_names = names; crew_on = on
	crew.visible = not names.is_empty()
	crew.queue_redraw()

func _draw_crew():
	var n := crew_names.size()
	if n == 0: return
	var font := crew.get_theme_font("font", "Label")
	var step := minf(46.0, crew.size.x / n)
	var x0 := crew.size.x * .5 - step * (n - 1) * .5
	for i in n:
		var c := Vector2(x0 + step * i, 20)
		var on: bool = i < crew_on.size() and bool(crew_on[i])
		crew.draw_circle(c, 16.0, PROPS.GOLD if on else Color(0.1, 0.09, 0.08, .75))
		crew.draw_arc(c, 16.0, 0, TAU, 24, PROPS.CREAM if on else Color(PROPS.CREAM, .4), 2.0)
		if font: crew.draw_string(font, c + Vector2(-16, 6), str(crew_names[i]).substr(0, 1), HORIZONTAL_ALIGNMENT_CENTER, 32, 18, PROPS.DARK if on else Color(PROPS.CREAM, .6))

func flash_gauge(color: Color):
	gauge_flash = .35; gauge_flash_color = color

# A big title between jobs, or a result ("GOLD FIT!"); fades on its own.
func show_card(text: String, seconds := 1.8, color := PROPS.CREAM):
	card.text = text; card.visible = true; _card_t = seconds
	card.add_theme_color_override("font_color", color)
	card.scale = Vector2.ONE * 1.25; card.modulate.a = 1.0
	card.create_tween().tween_property(card, "scale", Vector2.ONE, .3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func card_showing() -> bool:
	return card.visible

func say(speaker: String, text: String, seconds := CAPTION_SECONDS):
	if _queue.size() > 3: _queue.pop_front()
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

func hide_all():
	clear_captions(); show_meter(""); set_gauge(""); card.visible = false

func _process(dt: float):
	if caption.visible and not LAYOUT.held(caption):
		_caption_t -= dt
		if _caption_t <= 0.0: _next_caption()
	if card.visible:
		_card_t -= dt
		if _card_t < .4: card.modulate.a = clampf(_card_t / .4, 0.0, 1.0)
		if _card_t <= 0.0: card.visible = false
	gauge_flash = maxf(0.0, gauge_flash - dt)
	if gauge.visible: gauge.queue_redraw()

func _draw_gauge():
	var w := gauge.size.x; var h := gauge.size.y
	var bg := Color(0.1, 0.09, 0.08, .8)
	gauge.draw_rect(Rect2(0, 16, w, h - 20), bg)
	match gauge_mode:
		"swing":
			# back on the left, the strike end on the right; gold sweet spot at the right end
			var good := w * .5
			gauge.draw_rect(Rect2(w - good, 16, good, h - 20), Color(PROPS.GOLD, .28))
			var sweet := w * clampf(gauge_sweet, .05, .9)
			gauge.draw_rect(Rect2(w - sweet, 16, sweet, h - 20), Color(PROPS.GOLD, .85))
			var x := (gauge_value * .5 + .5) * (w - 16.0) + 8.0
			gauge.draw_circle(Vector2(x, (h + 12.0) * .5), 12.0, Color("3a3d40")); gauge.draw_arc(Vector2(x, (h + 12.0) * .5), 12.0, 0, TAU, 20, PROPS.CREAM, 2.5)
			_gauge_word(w - sweet * .5, "SWING!")
		"beat":
			# two marks slide in from the ends and meet on the gold line at each beat: press as they meet
			var k := clampf(gauge_value, 0.0, 1.0)
			var mid := w * .5
			gauge.draw_rect(Rect2(mid - w * gauge_sweet * .5, 16, w * gauge_sweet, h - 20), Color(PROPS.GOLD, .35))
			gauge.draw_rect(Rect2(mid - 3, 13, 6, h - 14), PROPS.GOLD)
			for sgn in [-1.0, 1.0]:
				var x: float = mid + sgn * (1.0 - k) * (mid - 10.0)
				gauge.draw_circle(Vector2(x, (h + 12.0) * .5), 9.0, PROPS.CREAM)
			_gauge_word(mid, "ON THE BEAT")
	if gauge_flash > 0.0:
		gauge.draw_rect(Rect2(0, 16, w, h - 20), Color(gauge_flash_color, gauge_flash * 1.6), false, 4.0)

# A small word over the gauge's gold zone, so the target reads without a manual.
func _gauge_word(x: float, word: String):
	var font := gauge.get_theme_font("font", "Label")
	if font == null: return
	gauge.draw_string_outline(font, Vector2(x - 70, 12), word, HORIZONTAL_ALIGNMENT_CENTER, 140, 13, 4, PROPS.DARK)
	gauge.draw_string(font, Vector2(x - 70, 12), word, HORIZONTAL_ALIGNMENT_CENTER, 140, 13, PROPS.GOLD)
