extends PanelContainer
# The seed packets from the kitchen drawer, laid out on the lid of the box: choose one and it goes into the bed.
# Opened by home/flower_beds.gd.
const P = preload("res://ui/palette.gd")
const ART = preload("res://ui/hud_art.gd")
const FLOWERS = preload("res://home/flowers.gd")
const CARD := Vector2(148, 186)
const LINES := {
	"zinnia": "Every color at once.",
	"susan": "Sunny side up.",
	"pansy": "Little faces with big opinions.",
	"cosmos": "They sway at the slightest excuse.",
	"tulip": "Good posture, every one of them.",
	"daffodil": "Like a small brass band in yellow.",
	"coneflower": "The butterflies already know the address.",
	"sunflower": "They like to see who is coming up the street.",
}

var garden: Node
var bed := 0
var _dp := 1.0
var _grid := GridContainer.new()
var _line := Label.new()
var _scroll: ScrollContainer

func _ready():
	name = "SeedPackets"
	if preload("res://ui/touch_controls.gd").wanted(): _dp = preload("res://ui/touch_scroll.gd").dp(get_viewport())
	theme = garden.home.main.menus.touch_theme(_dp)
	add_theme_stylebox_override("panel", P.cover(_dp, 22.0, 25))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", roundi(14 * _dp))
	add_child(column)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", roundi(28 * _dp))
	column.add_child(head)
	var title := Label.new()
	title.text = "What would you like to grow?"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ART.type(title, ART.heading(), roundi(28 * _dp), P.PAPER)
	head.add_child(title)
	var back := Button.new()
	back.text = "Back"
	back.icon = preload("res://ui/icons.gd").texture("arrow_left", roundi(20 * _dp), P.WALNUT)
	P.primary_button(back, _dp)
	back.custom_minimum_size = Vector2(103, 46) * _dp
	back.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	back.pressed.connect(func(): garden.home.main.lifestyle.close_panel())
	head.add_child(back)
	_scroll = preload("res://ui/touch_scroll.gd").new()
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_scroll)
	_grid.add_theme_constant_override("h_separation", roundi(14 * _dp))
	_grid.add_theme_constant_override("v_separation", roundi(14 * _dp))
	var room := MarginContainer.new()    # for the ring around the chosen packet
	for edge in ["left", "right", "top", "bottom"]: room.add_theme_constant_override("margin_" + edge, roundi(6 * _dp))
	room.add_child(_grid)
	_scroll.add_child(room)
	for kind in garden.packets(): _grid.add_child(_packet(kind))
	ART.type(_line, ART.body(), roundi(19 * _dp), P.GOLD)
	column.add_child(_line)
	get_viewport().size_changed.connect(_layout)
	_layout()
	_layout.call_deferred()              # the words have found their lines by then
	_grid.get_child(0).grab_focus.call_deferred()

func _layout():
	var frame := get_viewport().get_visible_rect().size
	var gap := 14 * _dp
	var fits := maxi(1, floori((frame.x - 100 * _dp + gap) / (CARD.x * _dp + gap)))
	_grid.columns = mini(fits, mini(4, maxi(3, _grid.get_child_count())))
	var rows := ceili(float(_grid.get_child_count()) / _grid.columns)
	var wide := _grid.columns * (CARD.x * _dp + gap) - gap
	size = Vector2(minf(frame.x - 24 * _dp, maxf(wide, 470 * _dp) + 64 * _dp), minf(frame.y - 24 * _dp, rows * (CARD.y * _dp + gap) + 150 * _dp))
	position = (frame - size) * .5

func _packet(kind: String) -> Button:
	var card := Button.new()
	card.name = kind.capitalize()
	card.custom_minimum_size = CARD * _dp
	card.accessibility_name = FLOWERS.word(kind)
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for mode in ["normal", "hover", "pressed"]:
		var paper := P.cover(_dp, 0.0, 14)
		paper.bg_color = P.PAPER if mode == "normal" else Color("fff9ea")
		paper.border_color = P.EDGE
		paper.set_border_width_all(1)
		paper.shadow_size = 0
		card.add_theme_stylebox_override(mode, paper)
	var ring := P.cover(_dp, 0.0, 17)
	ring.bg_color = Color.TRANSPARENT
	ring.border_color = P.HONEY
	ring.set_border_width_all(roundi(4 * _dp))
	ring.set_expand_margin_all(4 * _dp)
	ring.shadow_size = 0
	card.add_theme_stylebox_override("focus", ring)
	card.draw.connect(_draw_packet.bind(card, kind))
	card.focus_entered.connect(func(): _line.text = LINES[kind])
	card.mouse_entered.connect(func(): _line.text = LINES[kind])
	card.pressed.connect(func(): garden.sow(bed, kind))
	return card

func _draw_packet(card: Button, kind: String):
	var s := card.size
	var tint := Color(FLOWERS.TINTS[kind][0])
	var picture := Rect2(Vector2(10, 10) * _dp, Vector2(s.x - 20 * _dp, s.y - 62 * _dp))
	card.draw_rect(picture, tint.lerp(P.PAPER, .74))
	card.draw_line(Vector2(10 * _dp, 10 * _dp), Vector2(s.x - 10 * _dp, 10 * _dp), tint, 5 * _dp)
	FLOWERS.icon(card, picture.get_center() - Vector2(0, 15 * _dp), 33 * _dp, kind)
	var font := ART.bold()
	var px := roundi(18 * _dp)
	var words := FLOWERS.word(kind)
	while px > 10 and font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > s.x - 14 * _dp: px -= 1
	card.draw_string(font, Vector2(7 * _dp, s.y - 19 * _dp), words, HORIZONTAL_ALIGNMENT_CENTER, s.x - 14 * _dp, px, P.INK)
