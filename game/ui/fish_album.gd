extends VBoxContainer
## The Fish page of the scrapbook: everybody who lives in the water and has been in her hands, as in an old field guide, and
## under them what the river has given back. Whoever is still to come is a pale shape with a few words of where and when.
## The page beside them shows the one she looks at, turning slowly, how large the largest was and where they first met; the
## letters out of the bottles can be read there again. On a narrow window that page becomes the line below.
const ART = preload("res://ui/hud_art.gd")
const P = preload("res://ui/palette.gd")
const TOUCH = preload("res://ui/touch_controls.gd")
const BOOK = preload("res://interact/fishing/book.gd")
const SHOWCASE = preload("res://interact/fishing/showcase.gd")
const CARDS := "res://interact/fishing/art/cards.png"      # tools/fish_cards.gd, in the order of fish.json
const SHAPES := "res://interact/fishing/art/shapes.png"    # the same, white
const SHEET := Vector2(6, 5)
const SHADOW := Color("cdbb95")
const WIDE := 860.0          # px: room for the page beside the cards
const PAGE := 344.0
const CARD := 132.0          # px a card may be narrow
const TALL := 118.0

class Card extends Button:
	var id: String
	var met: bool
	var said: String         # what stands under the picture
	var sheet: Texture2D
	var cell: Rect2          # its picture, in parts of the sheet
	var dp := 1.0
	func _init():
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]: add_theme_stylebox_override(state, StyleBoxEmpty.new())
		for change in [focus_entered, focus_exited, mouse_entered, mouse_exited]: change.connect(queue_redraw)
	func _draw():
		var focus := has_focus() or is_hovered()
		var page := P.HONEY if focus else (P.PAPER if met else P.PAPER.lerp(P.OAT, .55))
		draw_style_box(ART.MENUS._box(page, Color.WHITE if focus else P.GOLD, 3 if focus else 1, 14, 0, 0), Rect2(Vector2.ZERO, size))
		picture(self, Rect2(7 * dp, 6 * dp, size.x - 14 * dp, size.y - 33 * dp))
		var px := roundi(16 * dp)
		while px > 11 and ART.bold().get_string_size(said, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > size.x - 10 * dp: px -= 1
		draw_string(ART.bold(), Vector2(0, size.y - 10 * dp), said, HORIZONTAL_ALIGNMENT_CENTER, size.x, px, P.INK if met else P.LEATHER)
	# As large as fits into the box, in its middle.
	func picture(on: CanvasItem, box: Rect2):
		var wide := minf(box.size.x, box.size.y * 320.0 / 224.0)
		var full := Vector2(wide, wide * 224.0 / 320.0)
		on.draw_texture_rect_region(sheet, Rect2(box.get_center() - full * .5, full), Rect2(cell.position * sheet.get_size(), cell.size * sheet.get_size()), Color.WHITE if met else SHADOW)

var book: Control
var fishing: Node
var scroll: ScrollContainer
var page := PanelContainer.new()
var caption := Label.new()
var info := Label.new()
var count := Label.new()
var selected := ""
var dp := 1.0
var _cards := {}             # id -> Card
var _grids: Array[GridContainer] = []
var _picture := Control.new()
var _stage: SHOWCASE
var _name := Label.new()
var _under := Label.new()
var _facts := VBoxContainer.new()
var _words := Label.new()
var _more := Button.new()
var _letter := 0
var _colored: Texture2D = load(CARDS)
var _shapes: Texture2D = load(SHAPES)

func _init(owner_book: Control, fishing_: Node):
	book = owner_book
	fishing = fishing_
	name = "Fish"
	add_theme_constant_override("separation", 8)
	var row := HBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_type(info, ART.bold(), 18, P.PAPER)
	row.add_child(info)
	_type(count, ART.bold(), 17, P.HONEY)
	count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(count)
	add_child(row)
	scroll = preload("res://ui/touch_scroll.gd").new() if TOUCH.wanted() else ScrollContainer.new()
	scroll.name = "Cards"
	if TOUCH.wanted(): scroll.show_position()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", roundi(8 * dp))
	scroll.add_child(column)
	var data: Dictionary = fishing.book.data
	_grid(column, data.species + data.great, 0)
	var head := Label.new()
	head.text = "Lost and found"
	_type(head, ART.heading(), 21, P.GOLD)
	column.add_child(head)
	_grid(column, data.finds, data.species.size() + data.great.size())
	var spread := HBoxContainer.new()
	spread.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spread.add_theme_constant_override("separation", roundi(14 * dp))
	spread.add_child(scroll)
	spread.add_child(page)
	add_child(spread)
	_type(caption, ART.body(), 17, P.GOLD)
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(caption)
	_build_page()
	var all: int = data.species.size() + data.great.size()
	var met: int = fishing.kinds()
	info.text = "Nobody yet. Stand still by any river or pond and cast a line." if met == 0 else "Everybody went home again afterward." if met < all else "You know the whole river now. The river knows you."
	count.text = "%d / %d met" % [met, all]
	resized.connect(_fit)
	_fit()

func _grid(column: Node, rows: Array, first: int):
	var g := GridContainer.new()
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	g.add_theme_constant_override("h_separation", roundi(8 * dp))
	g.add_theme_constant_override("v_separation", roundi(8 * dp))
	for i in rows.size(): g.add_child(_card(rows[i], first + i))
	column.add_child(g)
	_grids.append(g)

func _card(f: Dictionary, n: int) -> Card:
	var c := Card.new()
	c.name = f.id
	c.id = f.id
	c.dp = dp
	c.met = _seen().has(f.id)
	c.said = str(f.name) if c.met else "?"
	c.sheet = _colored if c.met else _shapes
	c.cell = Rect2(Vector2(n % int(SHEET.x), n / int(SHEET.x)) / SHEET, Vector2.ONE / SHEET)
	c.accessibility_name = str(f.name) if c.met else "Still to come. " + str(f.hint)
	c.pressed.connect(_touch.bind(c.id))
	c.mouse_entered.connect(_describe.bind(c.id))
	c.focus_entered.connect(_describe.bind(c.id))
	_cards[f.id] = c
	return c

func _type(l: Label, font: Font, px: int, color: Color): ART.type(l, font, roundi(px * dp), color)

func _seen() -> Dictionary: return fishing.diary().seen

# The book opens at whoever was here last.
func first() -> Control:
	return _cards.get(fishing.last(), _cards.values()[0])

# --- the page beside the cards ----------------------------------------------------------------------------------------------
func _build_page():
	page.name = "Page"
	page.custom_minimum_size.x = PAGE * dp
	page.add_theme_stylebox_override("panel", ART.sign(P.PAPER, 18, roundi(18 * dp), roundi(12 * dp)))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", roundi(5 * dp))
	page.add_child(column)
	_picture.custom_minimum_size.y = 196 * dp
	_picture.draw.connect(_draw_picture)
	column.add_child(_picture)
	_stage = SHOWCASE.new()
	_stage.set_anchors_preset(Control.PRESET_FULL_RECT)
	_picture.add_child(_stage)
	_type(_name, ART.heading(), 26, P.INK)
	_type(_under, ART.body(), 16, P.MOSS)
	for l in [_name, _under]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(l)
	_facts.add_theme_constant_override("separation", roundi(2 * dp))
	column.add_child(_facts)
	_type(_words, ART.body(), 17, P.LEATHER)
	_words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_words.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_words)
	# For the mouse and a finger. With keys and a gamepad the card itself is the button.
	_more.name = "More"
	_more.focus_mode = Control.FOCUS_NONE
	_more.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	P.primary_button(_more, dp)
	_more.add_theme_font_size_override("font_size", roundi(18 * dp))
	_more.pressed.connect(func(): _touch(selected))
	column.add_child(_more)

func _draw_picture():
	var c: Card = _cards.get(selected)
	if c and not c.met: c.picture(_picture, Rect2(Vector2.ZERO, _picture.size).grow(-14 * dp))

func _fact(what: String, text: String):
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", roundi(8 * dp))
	for spec in [[what, ART.bold(), 15, P.MOSS], [text, ART.body(), 16, P.INK]]:
		var l := Label.new()
		l.text = spec[0]
		_type(l, spec[1], spec[2], spec[3])
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if line.get_child_count() == 0: l.custom_minimum_size.x = 76 * dp
		else: l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(l)
	_facts.add_child(line)

func _letters() -> Array:
	return fishing.book.data.bottles.slice(0, int(fishing.diary().get("mail", 0)))

func _fill(id: String):
	var f: Dictionary = fishing.book.by[id]
	var c: Card = _cards[id]
	for old in _facts.get_children():
		_facts.remove_child(old)
		old.queue_free()
	_picture.queue_redraw()
	_stage.visible = c.met
	_name.text = str(f.name) if c.met else "Still out there"
	_under.text = str(f.get("title", "")) if c.met else ""
	_under.visible = _under.text != ""
	_more.visible = false
	if not c.met:
		_words.text = str(f.hint)
		_words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		return
	_stage.put(id, f.kind != "finds")
	_words.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var was: Dictionary = _seen()[id]
	if float(was.get("best", 0.0)) > 0.0: _fact("Largest", BOOK.inches(float(was.best)))
	var n := int(was.get("n", 1))
	_fact("Found" if f.kind == "finds" else "Met", ["once", "twice"][n - 1] if n < 3 else "%d times" % n)
	var where: String = ", ".join(PackedStringArray([str(was.get("at", "")), str(was.get("when", ""))].filter(func(x): return x != "")))
	if where != "": _fact("First", where)
	_words.text = str(f.lines[0])
	var mail := _letters() if id == "message_bottle" else []
	if not mail.is_empty():
		_letter %= mail.size()
		_words.text = str(mail[_letter].text)
		_more.visible = mail.size() > 1
		_more.text = "Next letter"

func _describe(id: String):
	if selected == id: return
	selected = id
	_letter = 0
	_fill(id)
	caption.text = "%s. %s" % [_name.text, _words.text.replace("\n", " ")]

# A letter turns to the next one, and everybody else is happy to be asked.
func _touch(id: String):
	if selected != id: _describe(id)
	if id == "message_bottle" and _letters().size() > 1:
		_letter += 1
		_fill(id)
	elif _cards[id].met: _stage.wiggle()

func _fit():
	var wide: bool = size.x >= WIDE * dp and book.area.size.y >= 440.
	page.visible = wide
	caption.visible = not wide
	var room := size.x - (PAGE + 14) * dp if wide else size.x
	for g in _grids: g.columns = clampi(floori((room + 8 * dp) / ((CARD + 8) * dp)), 1, 7)
	for c in _cards.values(): c.custom_minimum_size.y = TALL * dp
