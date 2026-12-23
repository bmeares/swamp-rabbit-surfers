extends VBoxContainer
## Name and costumes use the same studio as the full wardrobe. The party
## controller owns the draft and commits only after Ready.
const P = preload("res://ui/palette.gd")
const F = preload("res://ui/ui_fonts.gd")
const ART = preload("res://ui/hud_art.gd")

var dp := 1.
var choice_grid := GridContainer.new()
var details := VBoxContainer.new()
var tabs := HBoxContainer.new()
var preview := TextureRect.new()
var entry := LineEdit.new()
var portrait := VBoxContainer.new()
var columns := BoxContainer.new()
var name_card := Label.new()
var scroll := ScrollContainer.new()
var heading := Label.new()
var wardrobe := Button.new()
var apply := Button.new()
var back := Button.new()
var _ride: Control
var _viewing_ride := false

func setup(density: float, who: String, fallback: String):
	dp = density
	name = "ParticipantEditor"
	add_theme_constant_override("separation",roundi(12*dp))
	heading.text = "Dress your rider"
	ART.type(heading,F.heading(),roundi(29*dp),P.PAPER)
	add_child(heading)
	scroll.name = "ParticipantScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(scroll)
	columns.name = "RiderColumns"
	columns.size_flags_horizontal = SIZE_EXPAND_FILL
	columns.size_flags_vertical = SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation",roundi(20*dp))
	scroll.add_child(columns)
	portrait.name = "RiderPortrait"
	portrait.add_theme_constant_override("separation",roundi(5*dp))
	columns.add_child(portrait)
	_make_mirror()
	details.size_flags_horizontal = SIZE_EXPAND_FILL
	details.alignment = BoxContainer.ALIGNMENT_CENTER
	details.add_theme_constant_override("separation",roundi(13*dp))
	columns.add_child(details)
	var label := Label.new()
	label.text = "Name"
	ART.type(label,F.bold(),roundi(17*dp),P.GOLD)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",roundi(15*dp))
	row.add_child(label)
	entry.name = "PlayerName"
	entry.max_length = 18
	entry.placeholder_text = "Your name"
	entry.text = who
	entry.set_meta("controller_keyboard_title","Player name")
	entry.custom_minimum_size = Vector2(0,48)*dp
	entry.size_flags_horizontal = SIZE_EXPAND_FILL
	entry.add_theme_font_override("font",F.bold())
	entry.add_theme_font_size_override("font_size",roundi(20*dp))
	for state in ["normal","focus"]:
		var border := P.HONEY if state=="focus" else P.EDGE
		entry.add_theme_stylebox_override(state,ART.MENUS._box(P.INK,border,2,roundi(13*dp),roundi(16*dp),5))
	entry.add_theme_color_override("font_color",P.PAPER)
	entry.add_theme_color_override("caret_color",P.HONEY)
	row.add_child(entry)
	details.add_child(row)
	name_card.text = who
	entry.text_changed.connect(func(value): name_card.text=preload("res://party/profiles.gd").clean(value,fallback))
	details.add_child(tabs)
	tabs.hide()
	choice_grid.name = "RiderChoices"
	choice_grid.add_theme_constant_override("h_separation",roundi(23*dp))
	choice_grid.add_theme_constant_override("v_separation",roundi(13*dp))
	details.add_child(choice_grid)
	wardrobe.name = "Wardrobe"
	wardrobe.text = "Open the wardrobe"
	wardrobe.tooltip_text = "Choose a face, glasses, outfit and accessories"
	wardrobe.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	wardrobe.custom_minimum_size.y = 46*dp
	details.add_child(wardrobe)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation",roundi(12*dp))
	add_child(footer)
	back.text = "Back"
	back.custom_minimum_size = Vector2(112,48)*dp
	footer.add_child(back)
	apply.name = "ApplyParticipant"
	apply.text = "Ready"
	apply.custom_minimum_size.y = 52*dp
	apply.size_flags_horizontal = SIZE_EXPAND_FILL
	P.primary_button(apply,dp)
	footer.add_child(apply)

func _make_mirror():
	var rim := PanelContainer.new()
	var border:=P.cover(dp,4.,20)
	border.bg_color=P.OAT
	border.border_color=P.OAT
	border.shadow_size=0
	rim.add_theme_stylebox_override("panel",border)
	rim.size_flags_vertical=SIZE_EXPAND_FILL
	portrait.add_child(rim)
	var mirror := PanelContainer.new()
	mirror.add_theme_stylebox_override("panel", ART.MENUS._box(P.PAPER,Color.TRANSPARENT,0,roundi(16*dp),0,0))
	mirror.clip_children=CanvasItem.CLIP_CHILDREN_ONLY
	rim.add_child(mirror)
	var room := preload("res://ui/fitting_room.gd").new()
	mirror.add_child(room)
	preview.name = "PlayerPreview"
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mirror.add_child(preview)
	ART.type(name_card,F.heading(),roundi(22*dp),P.PAPER)
	name_card.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	name_card.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	portrait.add_child(name_card)

func add_ride(ride: Control):
	_ride=ride
	details.add_child(ride)
	tabs.show()
	for title in ["Rider","Wheels"]:
		var b:=Button.new()
		b.text=title
		b.toggle_mode=true
		b.size_flags_horizontal=SIZE_EXPAND_FILL
		b.custom_minimum_size.y=43*dp
		b.pressed.connect(_select_ride.bind(title=="Wheels"))
		tabs.add_child(b)
	_select_ride(false)

func _select_ride(active: bool):
	_viewing_ride=active
	choice_grid.visible=not active
	wardrobe.visible=not active
	_ride.visible=active
	tabs.get_child(0).set_pressed_no_signal(not active)
	tabs.get_child(1).set_pressed_no_signal(active)

func fit(view: Vector2, width: float):
	var space:=minf(view.x/dp-32.,width/dp)-54.
	columns.vertical=(view.x/dp-32.)<700
	var mirror_width:=clampf(space*.329,229.,364.)
	portrait.custom_minimum_size.x=0 if columns.vertical else roundf(mirror_width*dp)
	preview.custom_minimum_size.y=(219 if columns.vertical else 327)*dp
	choice_grid.columns=2 if space-(0. if columns.vertical else mirror_width+20.)>522 else 1
	heading.visible=view.y/dp>462
