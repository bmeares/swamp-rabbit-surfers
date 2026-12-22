extends Control
## Shared counter for ordering a meal, a delivery or a Bike Taxi.
## All counters keep the preview and the action in the same places.
const INK = preload("res://ui/palette.gd")
const TYPE = preload("res://ui/ui_fonts.gd")
const ICONS = preload("res://ui/icons.gd")
const PREFS = preload("res://ui/a11y_prefs.gd")
const PROMPTS = preload("res://ui/input_prompts.gd")
const SCROLLER = preload("res://ui/touch_scroll.gd")
const SIZE := Vector2(864,559)
const LINE := Color("795840")
const MILK := Color("fffaea")
const GREEN := Color("415938")

var board: Panel
var choices: VBoxContainer
var rows: Array[Button] = []
var items: Array[Dictionary] = []
var selected := -1
var browse: ScrollContainer
var wallet: Label
var purchase: Button
var leave: Button
var caption: Label
var cash := 0
var charged := false
var _device := ""

func _ready():
	mouse_filter = MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	visibility_changed.connect(_visibility)
	resized.connect(_layout)
	set_process(visible)

# The counter handles all three caption sizes, including long venue names.
# ControllerUI can still connect the rows and scroll the focused one into view.
func manages_pad_focus() -> bool:
	return false

func _visibility():
	set_process(visible)
	if visible: _layout()

func _draw():
	draw_rect(Rect2(Vector2.ZERO,size),Color("25170ea1"))

func _process(_dt: float):
	var dev := PROMPTS.device()
	if dev != _device:
		_device = dev
		_hints()

func _layout():
	if not is_inside_tree() or not is_instance_valid(board): return
	var inset: Array = load("res://ui/hud.gd").safe_insets(get_viewport())
	var space := size-Vector2(inset[0]+inset[2],inset[1]+inset[3])
	var base := 1.+(PREFS.caption_scale()-1.)*.45
	var margin := 16 if space.x<1000. or space.y<620. else 25
	var s := maxf(.1,minf(base,minf((space.x-margin)/SIZE.x,(space.y-margin)/SIZE.y)))
	board.scale = Vector2.ONE*s
	board.position = ((space-SIZE*s)*.5+Vector2(inset[0],inset[1])).round()

func _part(node: Control, parent: Control, bounds: Rect2):
	node.position = bounds.position
	node.size = bounds.size
	node.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(node)

func _type(parent: Control, value: String, bounds: Rect2, font: Font, px: int,
		tint: Color, centered := false, wrap := false) -> Label:
	var label := Label.new()
	_part(label,parent,bounds)
	label.text = value
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if wrap: label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if centered: label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font",font)
	label.add_theme_color_override("font_color",tint)
	label.add_theme_color_override("font_shadow_color",Color.TRANSPARENT)
	label.add_theme_constant_override("shadow_outline_size",0)
	label.add_theme_constant_override("outline_size",0)
	label.add_theme_constant_override("line_spacing",-2)
	label.clip_text = true
	_font(label,px,bounds.size.x)
	return label

func _font(label: Label, px: int, width: float):
	var face := label.get_theme_font("font")
	if label.autowrap_mode==TextServer.AUTOWRAP_OFF:
		while px>15 and face.get_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>width: px-=1
	label.add_theme_font_size_override("font_size",px)

func _picture(parent: Control, art: Texture2D, bounds: Rect2) -> TextureRect:
	var item := TextureRect.new()
	item.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	item.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	item.texture_filter=TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	item.texture=art
	_part(item,parent,bounds)
	return item

func _style(bg: Color, rim: Color, corner:=14, weight:=1) -> StyleBoxFlat:
	var box:=StyleBoxFlat.new()
	box.bg_color=bg
	box.border_color=rim
	box.set_border_width_all(weight)
	box.set_corner_radius_all(corner)
	box.set_content_margin_all(0.)
	return box

func _action(text: String, bounds: Rect2, primary: bool) -> Button:
	var b:=Button.new()
	_part(b,board,bounds)
	b.text=text
	b.focus_mode=FOCUS_ALL
	b.mouse_filter=MOUSE_FILTER_STOP
	b.mouse_default_cursor_shape=CURSOR_POINTING_HAND
	b.add_theme_font_override("font",TYPE.bold())
	b.add_theme_font_size_override("font_size",21)
	var fg:=INK.INK if primary else INK.PAPER
	for mode in ["normal","pressed","hover","focus"]:
		var c:=INK.HONEY if primary else INK.LEATHER
		if mode=="hover": c=c.lightened(.11)
		if mode=="pressed": c=c.darkened(.08)
		var box:=_style(c,INK.GOLD if primary else LINE,13)
		if mode=="focus":
			box=_style(Color.TRANSPARENT,INK.PAPER,15,3)
			box.set_expand_margin_all(3)
		b.add_theme_stylebox_override(mode,box)
		b.add_theme_color_override("font_color" if mode=="normal" else "font_"+mode+"_color",fg)
	b.add_theme_stylebox_override("disabled",_style(INK.LEATHER,LINE,13))
	b.add_theme_color_override("font_disabled_color",INK.OAT)
	return b

func _mount(banner: String, heading: String, balance: int, title_id: String) -> Panel:
	if is_instance_valid(board):
		remove_child(board)
		board.queue_free()
	rows.clear()
	items.clear()
	cash=balance
	selected=-1
	charged=false
	board=Panel.new()
	board.name="Menu"
	_part(board,self,Rect2(Vector2.ZERO,SIZE))
	board.mouse_filter=MOUSE_FILTER_STOP
	board.add_theme_stylebox_override("panel",INK.cover(1.,0.,26))
	_type(board,banner.to_upper(),Rect2(29,12,595,23),TYPE.bold(),16,INK.HONEY)
	var title:=_type(board,heading,Rect2(27,31,613,53),TYPE.heading(),39,INK.PAPER)
	title.name=title_id
	var purse:=Panel.new()
	_part(purse,board,Rect2(659,23,178,51))
	purse.add_theme_stylebox_override("panel",_style(INK.LEATHER,LINE,20))
	_picture(purse,ICONS.texture("bucks",44,INK.GOLD,INK.HONEY),Rect2(9,9,33,33))
	wallet=_type(purse,str(cash),Rect2(47,0,121,50),TYPE.bold(),26,INK.PAPER,true)
	wallet.name="RabbitBucks"
	var paper:=Panel.new()
	_part(paper,board,Rect2(19,95,341,375))
	paper.add_theme_stylebox_override("panel",_style(INK.PAPER,INK.OAT,18,2))
	browse=SCROLLER.new()
	browse.name="Options"
	_part(browse,board,Rect2(375,93,472,379))
	browse.mouse_filter=MOUSE_FILTER_STOP
	browse.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	browse.follow_focus=true
	browse.focus_mode=FOCUS_NONE
	choices=VBoxContainer.new()
	choices.size_flags_horizontal=SIZE_EXPAND_FILL
	choices.add_theme_constant_override("separation",6)
	browse.add_child(choices)
	return paper

func _footer(cancel: Callable):
	leave=_action("Leave",Rect2(20,489,145,51),false)
	leave.name="Leave"
	leave.pressed.connect(cancel)
	purchase=_action("Order",Rect2(568,489,275,51),true)
	purchase.name="Order"
	purchase.pressed.connect(_place_order)
	caption=_type(board,"",Rect2(181,485,370,56),TYPE.bold(),18,INK.GOLD,true,true)
	caption.name="Notice"
	show()
	_layout()
	_device=PROMPTS.device()
	if rows.is_empty(): leave.grab_focus()
	else:
		_select(0)
		rows[0].grab_focus()

func _option(b: Button, height: int, index: int):
	b.custom_minimum_size.y=height
	b.focus_mode=FOCUS_ALL
	b.mouse_default_cursor_shape=CURSOR_POINTING_HAND
	b.mouse_filter=MOUSE_FILTER_PASS
	choices.add_child(b)
	rows.append(b)
	var focus:=_style(Color.TRANSPARENT,INK.PAPER,14,3)
	b.add_theme_stylebox_override("focus",focus)
	b.add_theme_stylebox_override("pressed",_style(INK.HONEY,INK.GOLD,14,3))
	b.focus_entered.connect(_select.bind(index))
	b.mouse_entered.connect(func():
		if PROMPTS.device()=="kb" and visible and browse.get_global_rect().has_point(get_global_mouse_position()):
			b.grab_focus())
	b.pressed.connect(_pick.bind(index))
	_highlight(index,false)

func _highlight(i: int, yes: bool):
	if i<0 or i>=rows.size(): return
	var color:=INK.HONEY if yes else INK.PAPER
	rows[i].add_theme_stylebox_override("normal",_style(color,INK.GOLD if yes else INK.OAT,14))
	rows[i].add_theme_stylebox_override("hover",_style(color if yes else MILK,INK.GOLD,14,2))

func _price(b: Button, price: int, bonus := false, hidden := false):
	var cost:=Panel.new()
	_part(cost,b,Rect2(0,0,80,34))
	cost.set_anchors_preset(PRESET_CENTER_RIGHT)
	cost.offset_left=-91.
	cost.offset_right=-11.
	cost.offset_top=-17.
	cost.offset_bottom=17.
	cost.add_theme_stylebox_override("panel",_style(INK.WALNUT,INK.LEATHER,14))
	if bonus:
		cost.visible=not hidden
		_type(cost,"+%d"%price,Rect2(0,0,80,34),TYPE.bold(),20,INK.HONEY,true)
	else:
		_picture(cost,ICONS.texture("bucks",31,INK.HONEY,INK.GOLD),Rect2(8,6,22,22))
		_type(cost,str(price),Rect2(32,0,42,34),TYPE.bold(),20,INK.PAPER,true)

func _select(_index: int): pass
func _place_order(): pass
func _hints(): pass

func _pick(i: int):
	_select(i)
	# A tap always previews before spending. An order is made with the
	# visible button, Enter, or A on the controller.
	if Input.is_action_just_pressed("ui_accept") or Input.is_action_just_released("ui_accept"):
		_place_order()
