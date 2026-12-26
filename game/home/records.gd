extends PanelContainer
## The small stack of LPs in Steve's console. The home owns the current
## selection so closing the lid leaves the music playing while you decorate.
const P = preload("res://ui/palette.gd")
const Art = preload("res://ui/hud_art.gd")
const Menus = preload("res://ui/menus.gd")
const Feel = preload("res://player/feel_prefs.gd")
const SCORE := "res://assets/v2/audio/music_b40/"
const RECORDS := [
	{"title":"The Long Way Home", "subtitle":"A guitar & piano duet", "time":"1:19", "db":-6.,
	 "path":"res://assets/v3/audio/music/pinckney.ogg","art":preload("res://home/prints/stage.webp"),"ink":Color("b35438")},
	{"title":"Two Mugs on the Steps", "subtitle":"Afternoon on the trail", "time":"2:44", "db":-7.,
	 "path":SCORE+"porch_day.ogg","art":preload("res://home/prints/unity.webp"),"ink":Color("46634a")},
	{"title":"Saturday Paper", "subtitle":"A walk down Main Street", "time":"2:28", "db":-9.,
	 "path":SCORE+"keys_day.ogg","art":preload("res://home/prints/court.webp"),"ink":Color("35636a")},
	{"title":"The Last Porch Light", "subtitle":"A quiet ride home", "time":"3:27", "db":-5.,
	 "path":SCORE+"porch_soft.ogg","art":preload("res://home/prints/falls.webp"),"ink":Color("586886")},
	{"title":"Rain at the Rialto", "subtitle":"Main Street after dark", "time":"3:12", "db":-7.,
	 "path":SCORE+"keys_soft.ogg","art":preload("res://home/prints/lamps.webp"),"ink":Color("753d4b")},
	{"title":"Under the Dogwoods", "subtitle":"Live at NOMA Square", "time":"2:00", "db":-7.,
	 "path":preload("res://events/noma_concert.gd").SONG,"art":preload("res://home/prints/noma.webp"),"ink":Color("266753")}
]

var home: Node
var _sleeve: Control
var _tracks: Array[Button] = []
var _status: Label
var _body: BoxContainer
var _current := 0
var _angle := 0.
var _dp := 1.

func _ready():
	name = "RecordPlayer"
	var touch := preload("res://ui/touch_controls.gd").wanted()
	if touch: _dp = preload("res://ui/touch_scroll.gd").dp(get_viewport())
	theme = home.main.menus.touch_theme(_dp)
	add_theme_stylebox_override("panel",P.cover(_dp,19.,25))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",roundi(13*_dp))
	add_child(column)
	var head := HBoxContainer.new()
	column.add_child(head)
	var title := Label.new()
	title.text = "Record player"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Art.type(title,Art.heading(),roundi(28*_dp),P.PAPER)
	head.add_child(title)
	var back := Button.new()
	back.text = "Back"
	back.icon = preload("res://ui/icons.gd").texture("arrow_left",roundi(20*_dp),P.WALNUT)
	P.primary_button(back,_dp)
	back.custom_minimum_size = Vector2(103,46)*_dp
	back.pressed.connect(func(): home.main.lifestyle.close_panel())
	head.add_child(back)
	_body = BoxContainer.new()
	_body.add_theme_constant_override("separation",roundi(16*_dp))
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_body)
	_sleeve = Control.new()
	_sleeve.name = "RecordSleeve"
	_sleeve.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sleeve.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sleeve.size_flags_stretch_ratio = 1.12
	_sleeve.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sleeve.draw.connect(_draw_sleeve)
	_body.add_child(_sleeve)
	var scroll := preload("res://ui/touch_scroll.gd").new()
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(scroll)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation",roundi(7*_dp))
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(stack)
	_current = maxi(0,home.record_index)
	for i in home.record_count():
		var button := Button.new()
		button.name = "Track"+str(i+1)
		button.custom_minimum_size.y = 53*_dp
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.size_flags_vertical = Control.SIZE_EXPAND_FILL
		button.add_theme_font_override("font",Art.bold())
		button.add_theme_font_size_override("font_size",roundi(18*_dp))
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.focus_entered.connect(_browse.bind(i))
		button.mouse_entered.connect(_browse.bind(i))
		button.pressed.connect(_play.bind(i))
		for state in ["normal","hover","pressed"]:
			var fill := P.LEATHER if state=="normal" else Color("78482e")
			button.add_theme_stylebox_override(state, Menus._box(fill,P.EDGE,1,14,roundi(13*_dp),roundi(7*_dp)))
		button.add_theme_stylebox_override("focus",Menus._box(Color.TRANSPARENT,P.HONEY,2,14,0,0))
		stack.add_child(button)
		_tracks.append(button)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	Art.type(_status,Art.bold(),roundi(17*_dp),P.GOLD)
	column.add_child(_status)
	get_viewport().size_changed.connect(_layout)
	_layout()
	_sync()
	_tracks[_current].grab_focus.call_deferred()

func _layout():
	var frame := get_viewport().get_visible_rect().size
	_body.vertical = frame.x<630*_dp
	_sleeve.visible = not _body.vertical or frame.y>684*_dp
	_sleeve.size_flags_stretch_ratio = .7 if _body.vertical else 1.12
	size = Vector2(minf(frame.x-32*_dp,858*_dp),minf(frame.y-32*_dp,(740 if _body.vertical else 512 + maxi(0,_tracks.size()-5)*60)*_dp))
	position = (frame-size)*.5

func _sync():
	for i in _tracks.size():
		var active: bool = home.record_index==i
		var track := _tracks[i]
		track.text = ("Stop    " if active else "%02d     "%(i+1))+str(RECORDS[i].title)
		track.add_theme_color_override("font_color",P.HONEY if active else P.PAPER)
		track.accessibility_name = ("Stop " if active else "Play ")+str(RECORDS[i].title)
	var audio := get_node_or_null("/root/Audio")
	if audio and audio.soundtrack != audio.FULL:
		_status.text = "Choose Full soundtrack in Sound settings to hear these records."
	elif audio and float(audio.vol.get("music",1.))<=.001:
		_status.text = "Music is muted in Sound settings."
	elif home.record_index>=0:
		_status.text = "Playing  ·  "+str(RECORDS[home.record_index].title)
	else:
		_status.text = "Pick a record. It’ll keep playing while you decorate."
	_sleeve.queue_redraw()

func _browse(index: int):
	_current = index
	_sleeve.queue_redraw()

func _play(index: int):
	_browse(index)
	var same: bool = home.record_index==index
	home.change_record(-1 if same else index)
	_sync()

func _process(dt: float):
	if home.record_index!=_current or not _sleeve.visible or Feel.reduce_motion(): return
	_angle = fposmod(_angle+dt*.65,TAU)
	_sleeve.queue_redraw()

func _draw_sleeve():
	var s := _sleeve.size
	var side := minf(s.x*.776,s.y*.99)
	if side<52.: return
	var left := Vector2((s.x-side*1.265)*.5,(s.y-side)*.5)
	var lp := left+Vector2(.788,.5)*side
	var item: Dictionary=RECORDS[_current]
	var ink: Color = item.ink
	_sleeve.draw_circle(lp,side*.476,Color("151117"),true,-1.,true)
	for i in 18:
		var radius := side*(.215+.014*i)
		_sleeve.draw_arc(lp,radius,0.,TAU,88,Color("3c3031"),1.,true)
		for half in [0.,PI]:
			_sleeve.draw_arc(lp,radius,_angle+half,_angle+half+.264,9,Color("5c4b41"),1.,true)
	_sleeve.draw_circle(lp,side*.2,ink,true,-1.,true)
	var rect := Rect2(left,Vector2.ONE*side)
	_sleeve.draw_rect(rect,P.PAPER)
	_sleeve.draw_rect(rect.grow(-side*.022),ink,false,1.5)
	var image_rect := Rect2(left+Vector2(.052,.054)*side,Vector2(.896,.56)*side)
	_sleeve.draw_texture_rect(item.art,image_rect,false)
	var text_at := left+Vector2(.061,.764)*side
	var px := roundi(side*.086)
	var title: String = item.title
	while px>10 and Art.heading().get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>side*.89: px-=1
	_sleeve.draw_string(Art.heading(),text_at,title,HORIZONTAL_ALIGNMENT_LEFT,side*.89,px,ink)
	_sleeve.draw_line(left+Vector2(.061,.812)*side,left+Vector2(.939,.812)*side,P.EDGE,1.)
	var sub := left+Vector2(.061,.901)*side
	_sleeve.draw_string(Art.bold(),sub,item.subtitle,HORIZONTAL_ALIGNMENT_LEFT,side*.736,roundi(side*.052),P.LEATHER)
	_sleeve.draw_string(Art.bold(),sub,item.time,HORIZONTAL_ALIGNMENT_RIGHT,side*.876,roundi(side*.052),ink)
