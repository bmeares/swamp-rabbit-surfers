extends VBoxContainer
## A compact trail sign shared by finds, sightings, and the Scrapbook.
## The whole background lives within the rect reserved by UILayout.
const ART = preload("res://ui/hud_art.gd")
const TOUCH = preload("res://ui/touch_controls.gd")
const SCALE = preload("res://ui/touch_scroll.gd")
var symbol: String
var kicker := Label.new()
var title := Label.new()
var line := Label.new()
var hint := Label.new()
const TICKET=preload("res://ui/green_ticket.gd")
var ticket:TICKET
var paper: StyleBoxFlat
var dp := 1.0

func _init(icon := "journal"):
	symbol = icon
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 1)
	for pair in [[kicker, "Kicker"], [title, "Title"], [line, "Line"], [hint, "Hint"]]:
		var part: Label = pair[0]
		part.name = pair[1]
		part.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(part)
	hint.hide()

func _ready():
	get_viewport().size_changed.connect(layout)
	minimum_size_changed.connect(_fit_height)
	layout()

func _fit_height():
	# Labels can reflow one frame after placement. Measure again once their
	# real widths are known, including when a long note replaces a short one.
	if not is_inside_tree(): return
	var target: Control = get_parent() if get_parent() is PanelContainer else self
	target.size.y = target.get_combined_minimum_size().y

func show_stamps(progress:Dictionary,key:String):
	if not ticket:
		ticket=TICKET.new()
		add_child(ticket)
	ticket.show_progress(progress,key,ART.PAPER)
	layout()

func show_text(kind: String, heading: String, body := "", footer := ""):
	if ticket: ticket.hide()
	kicker.text = kind.to_upper()
	title.text = heading
	line.text = body
	line.visible = not body.is_empty()
	hint.text = footer
	hint.visible = not footer.is_empty()
	if is_inside_tree(): layout()

func layout():
	var vp := get_viewport()
	if vp == null: return
	dp = SCALE.dp(vp) if TOUCH.wanted() else 1.0
	if ticket: ticket.custom_minimum_size.y=66.*dp
	var extent := vp.get_visible_rect().size
	var width := minf(extent.x - 32 * dp, clampf(extent.x * 0.32, 302, 362) * dp)
	custom_minimum_size.x = width
	size.x = width
	paper = ART.sign(ART.PAPER, roundi(18 * dp), 0, 0)
	ART.type(kicker, ART.bold(), roundi(14 * dp), ART.JADE)
	ART.type(title, ART.heading(), roundi(21 * dp), ART.INK)
	ART.type(line, ART.body(), roundi(17 * dp), ART.INK)
	ART.type(hint, ART.bold(), roundi(14 * dp), ART.JADE)
	for part: Label in [kicker,title,line,hint]:
		var space := StyleBoxEmpty.new()
		space.content_margin_left = (55 if part == kicker or part == title else 16) * dp
		space.content_margin_right = 16 * dp
		space.content_margin_top = (10 if part == kicker else 0 if part == title else 3) * dp
		if part == (hint if hint.visible else line if line.visible else title):
			space.content_margin_bottom = 12 * dp
		part.add_theme_stylebox_override("normal",space)
	for part: Label in [kicker,title,line,hint]: part.size.x = width
	if get_parent() is PanelContainer: get_parent().size.x = width
	_fit_height.call_deferred()
	queue_redraw()

func _draw():
	if paper == null: return
	draw_style_box(paper, Rect2(Vector2.ZERO, size))
	var point := Vector2(28, 31) * dp
	draw_circle(point, 18 * dp, ART.HONEY, true, -1, true)
	ART.icon(self, point, symbol, 23 * dp, ART.INK)
