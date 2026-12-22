extends Control
## A self-contained ride inside the title. No world slot, RPC state or Party
## session is loaded. The viewport has its own environment and camera.
const Ride = preload("res://sunday/ride.gd")
const PALETTE = preload("res://ui/palette.gd")
const FONTS = preload("res://ui/ui_fonts.gd")
const PINE = PALETTE.WALNUT
const PAPER = PALETTE.PAPER
const HONEY = PALETTE.HONEY
const INK = PALETTE.INK
const JADE = PALETTE.MOSS

var trip := Ride.new()
var view := SubViewport.new()
var pad := false
var held_axis := -1
var header: Font
var body: Font
var title: Control

func _ready():
	name = "Sunday"
	title = get_parent()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for item in title.get_children():
		if item!=self and item is CanvasItem and item.visible:
			item.set_meta("sunday_return",true)
			item.hide()
	header = FONTS.heading()
	body = FONTS.body()
	pad = not Input.get_connected_joypads().is_empty()
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.msaa_3d = Viewport.MSAA_2X
	view.size = get_window().size
	view.handle_input_locally = false
	add_child(view)
	view.add_child(trip)
	trip.start()
	trip.hand = preload("res://coop/coop.gd").host_device()
	Input.joy_connection_changed.connect(func(device,connected): if device==trip.hand and not connected: trip.hand = -1)
	set_process_input(true)

func leave():
	trip.store_trip()
	for item in title.get_children():
		if item.has_meta("sunday_return"):
			item.remove_meta("sunday_return")
			item.show()
	title.get_node("Menu/Sunday").grab_focus.call_deferred()
	queue_free()

## Only the gamepad in her own hands: a second one on the couch neither steers nor presses anything here.
func _hers(event: InputEvent) -> bool:
	if not (event is InputEventJoypadButton or event is InputEventJoypadMotion): return true
	if trip.hand<0 and (event.pressed if event is InputEventJoypadButton else absf(event.axis_value)>.6): trip.hand = event.device
	return event.device==trip.hand

func _input(event):
	if is_queued_for_deletion(): return
	if not _hers(event):
		get_viewport().set_input_as_handled()
		return
	var key := ""
	if event is InputEventJoypadMotion:
		pad = true
		if absf(event.axis_value)<.3:
			if event.axis==held_axis: held_axis=-1
		elif absf(event.axis_value)>.7 and held_axis==-1 and event.axis==JOY_AXIS_LEFT_Y:
			key = "up" if event.axis_value<0 else "down"
			held_axis = event.axis
	elif event is InputEventJoypadButton and event.pressed:
		pad = true
		key = {JOY_BUTTON_A:"ok",JOY_BUTTON_X:"bell",JOY_BUTTON_Y:"reverse",JOY_BUTTON_B:"back",
			JOY_BUTTON_START:"menu",JOY_BUTTON_BACK:"leave",JOY_BUTTON_RIGHT_SHOULDER:"sun",
			JOY_BUTTON_DPAD_UP:"up",JOY_BUTTON_DPAD_DOWN:"down",JOY_BUTTON_DPAD_LEFT:"left",
			JOY_BUTTON_DPAD_RIGHT:"right"}.get(event.button_index,"")
	elif event is InputEventKey and event.pressed and not event.echo:
		pad = false
		key = {KEY_SPACE:"ok",KEY_ENTER:"ok",KEY_F:"bell",KEY_R:"reverse",KEY_ESCAPE:"back",
			KEY_M:"menu",KEY_Q:"leave",KEY_T:"sun",KEY_UP:"up",KEY_DOWN:"down",KEY_LEFT:"left",
			KEY_RIGHT:"right",KEY_W:"up",KEY_S:"down",KEY_A:"left",KEY_D:"right"}.get(event.keycode,"")
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
		get_viewport().set_input_as_handled()
	if key=="leave" and trip.page=="book": leave()
	elif key!="": trip.action(key)

func _process(_dt):
	if get_window().size != view.size and get_window().size.x>0 and get_window().size.y>0:
		view.size = get_window().size
	queue_redraw()

func _panel(x,y,w,h,color,r := 18):
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(r)
	s.shadow_color = Color(0.08,0.12,0.09,.17)
	s.shadow_size = 8
	s.shadow_offset = Vector2(0,4)
	draw_style_box(s,Rect2(x,y,w,h))

func _text(x,y,text,px,color,face := false):
	draw_string(header if face else body,Vector2(x,y),text,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)

func _flower(p: Vector2, radius: float, color: Color):
	for i in 6:
		draw_circle(p+Vector2.from_angle(i*PI/3)*radius*.58,radius*.46,color,true,-1,true)
	draw_circle(p,radius*.36,Color("e99731"),true,-1,true)

var portraits := {}
func _stamp(id: String, center: Vector2, diameter: float):
	if not portraits.has(id):
		portraits[id] = load("res://sunday/portraits/"+id+".png")
	var extent := Vector2.ONE*diameter
	draw_texture_rect(portraits[id],Rect2(center-extent*.5,extent),false)

func _key(x: float, y: float, key: String, label: String, dark := false):
	var width := maxf(30,body.get_string_size(key,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x+16)
	var fg := PAPER if dark else INK
	var bg := HONEY if dark else JADE
	draw_circle(Vector2(x+14,y),14,bg,true,-1,true)
	draw_circle(Vector2(x+width-14,y),14,bg,true,-1,true)
	draw_rect(Rect2(x+14,y-14,width-28,28),bg)
	draw_string(body,Vector2(x,y+6),key,HORIZONTAL_ALIGNMENT_CENTER,width,17,INK if dark else PAPER)
	_text(x+width+8,y+7,label,20,fg)

func _draw():
	if not is_instance_valid(trip) or not trip.active: return
	var k := minf(size.x/1280.,size.y/720.)
	var w := size.x/k
	var h := size.y/k
	var x := (w-1280)*.5
	var y := (h-720)*.5
	if trip.page=="book":
		draw_rect(Rect2(Vector2.ZERO,size),PINE)
	else:
		draw_texture_rect(view.get_texture(),Rect2(Vector2.ZERO,size),false)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*k)
	if trip.page in ["book","history"]:
		if trip.page=="history": draw_rect(Rect2(0,0,w,h),Color(PINE,.75))
		_book(x,y)
		return
	if trip.page in ["photo","print"]:
		_print(w,h)
		return
	if trip.page in ["tea","feast","cheese"]:
		_table_talk(w*.5-397,h-190)
		if trip.flash>0: draw_rect(Rect2(0,0,w,h),Color(PAPER,minf(1.,trip.flash)))
		return
	if trip.page in ["hello","reply","thanks"]:
		_dialogue(w*.5-397,h-198)
		return
	var name_here := "Swamp Rabbit Trail"
	if not trip.current.is_empty(): name_here = trip.current.area
	elif absf(trip.d-trip.valley.span)<10: name_here = "Liberty Bridge"
	elif trip.d<trip.valley.span: name_here = "Downtown"
	elif trip.d>trip.valley.length-12: name_here = "Swamp Rabbit Cafe"
	_panel(24,23,292,76,PAPER,23)
	_text(46,51,"S U N D A Y   R I D E S",15,JADE)
	_text(45,81,name_here,24,INK,true)
	_panel(w-232,25,207,52,PINE,26)
	_flower(Vector2(w-201,51),14,PAPER)
	_text(w-178,59,str(trip.flowers),22,PAPER)
	draw_line(Vector2(w-141,38),Vector2(w-141,64),PALETTE.EDGE,1)
	_text(w-125,58,"%d / 10 met" % trip.friends.size(),20,HONEY)
	if trip.ttl>0:
		_panel(w*.5-265,28,530,46,PINE,23)
		draw_string(body,Vector2(w*.5-265,59),trip.toast,HORIZONTAL_ALIGNMENT_CENTER,530,20,PAPER)
	if not trip.current.is_empty():
		var stop := trip.current
		_panel(w*.5-205,h-144,410,56,PAPER,28)
		_stamp(stop.id,Vector2(w*.5-175,h-116),50)
		_key(w*.5-134,h-116,"X" if pad else "F","Say hello to "+stop.person.name)
	elif trip.at_cafe():
		_panel(w*.5-226,h-108,452,56,PAPER,26)
		_key(w*.5-198,h-80,"A" if pad else "Space","Sit down for tea")
		_key(w*.5+36,h-80,"Y" if pad else "R","Turn around")
	elif trip.d==0:
		_panel(w*.5-116,h-144,232,53,PAPER,24)
		_key(w*.5-77,h-117,"Y" if pad else "R","Turn around")
	if trip.at_cafe(): pass          # one thing at a time
	elif trip.speed<.8:
		_panel(w*.5-403,h-75,806,50,PINE,25)
		_key(w*.5-380,h-50,"Stick" if pad else "WASD","Ride",true)
		_key(w*.5-230,h-50,"A" if pad else "Space","Hop",true)
		_key(w*.5-95,h-50,"X" if pad else "F","Bell",true)
		_key(w*.5+16,h-50,"Y" if pad else "R","Turn around",true)
		_key(w*.5+205,h-50,"Start" if pad else "M","Ride book",true)
	else:
		_panel(w-220,h-68,195,45,PINE,22)
		_key(w-201,h-46,"Start" if pad else "M","Ride book",true)

func _dialogue(x: float,y: float):
	var stop := trip.current
	_panel(x,y,794,168,PAPER,32)
	var name_w := header.get_string_size(stop.person.name,HORIZONTAL_ALIGNMENT_LEFT,-1,27).x+86
	_panel(x+24,y-28,name_w,53,PINE,26)
	_flower(Vector2(x+54,y-1),14,HONEY)
	_text(x+81,y+8,stop.person.name,27,PAPER,true)
	draw_string(body,Vector2(x+447,y+29),stop.area,HORIZONTAL_ALIGNMENT_RIGHT,314,19,JADE)
	draw_multiline_string(body,Vector2(x+36,y+62),trip.words(),HORIZONTAL_ALIGNMENT_LEFT,723,25,-1,INK)
	draw_dashed_line(Vector2(x+34,y+111),Vector2(x+758,y+111),Color("d9c8a4"),1.5,6)
	_key(x+36,y+138,"A" if pad else "Enter","Tell me more" if trip.page=="hello" else "Ride on")
	if trip.page=="hello":
		_key(x+614,y+138,"B" if pad else "Esc","Leave")
	elif trip.page=="thanks":
		draw_circle(Vector2(x+496,y+138),15,PINE,true,-1,true)
		draw_circle(Vector2(x+496,y+138),12,Color(trip.PALETTE[trip.gifts.size()]),true,-1,true)
		_text(x+522,y+145,"New bike paint unlocked",20,JADE)
	elif stop.id in trip.gifts:
		_flower(Vector2(x+552,y+138),13,HONEY)
		_text(x+577,y+145,"Bouquet delivered",20,JADE)
	elif trip.flowers>=3:
		_key(x+524,y+138,"X" if pad else "F","Give three flowers")
	else:
		_text(x+463,y+145,"Gather three flowers for a gift",20,JADE)

func _table_talk(x: float,y: float):
	_panel(x,y,794,160,PAPER,32)
	var who: String = trip.speaker
	if trip.page=="cheese": who = "main_st_mike" if trip.moment>=1.1 else ""
	var label: String = trip.valley.data.people[who].name if who!="" else "Swamp Rabbit Cafe"
	var name_w := header.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,27).x+92
	_panel(x+24,y-28,name_w,53,PINE,26)
	if who!="": _stamp(who,Vector2(x+54,y-1),44)
	else: _flower(Vector2(x+54,y-1),14,HONEY)
	_text(x+84,y+8,label,27,PAPER,true)
	if trip.page=="cheese":
		draw_multiline_string(header if who=="" else body,Vector2(x+36,y+(88 if who=="" else 78)),trip.table_words(),HORIZONTAL_ALIGNMENT_LEFT,723,38 if who=="" else 27,-1,INK)
		return
	draw_multiline_string(body,Vector2(x+36,y+60),trip.table_words(),HORIZONTAL_ALIGNMENT_LEFT,723,25,-1,INK)
	draw_dashed_line(Vector2(x+34,y+105),Vector2(x+758,y+105),Color("d9c8a4"),1.5,6)
	_key(x+36,y+131,"X" if pad else "F","Raise your cup")
	if trip.page=="feast":
		_key(x+290,y+131,"A" if pad else "Space","Take a photo" if trip.picture==null else "Take another photo")
		_key(x+620,y+131,"B" if pad else "Esc","Ride on")
	else: _key(x+620,y+131,"A" if pad else "Space","Ride on")

## The photo of all of them, as a print in her hand.
func _print(w: float,h: float):
	draw_rect(Rect2(0,0,w,h),Color(PINE,.62 if trip.page=="photo" else .9))
	var k := minf(size.x/1280.,size.y/720.)
	var settle: float = clampf(1.-trip.flash,0.,1.)
	var turn := lerpf(-.09,-.022,settle)
	draw_set_transform(Vector2(w*.5,h*.45)*k,turn,Vector2.ONE*k)
	_panel(-392,-262,784,566,Color("fffaf0"),6)
	if trip.picture: draw_texture_rect(trip.picture,Rect2(-368,-238,736,490.7),false)
	else: draw_rect(Rect2(-368,-238,736,490.7),JADE)
	draw_string(header,Vector2(-368,289),"Sunday at the Swamp Rabbit Cafe",HORIZONTAL_ALIGNMENT_CENTER,736,26,INK)
	draw_set_transform(Vector2.ZERO,0,Vector2.ONE*k)
	if trip.flash>0: draw_rect(Rect2(0,0,w,h),Color(PAPER,minf(1.,trip.flash)))
	if trip.page=="print":
		_key(w*.5-96,h-36,"B" if pad else "Esc","Back to my ride book",true)
		return
	_panel(w*.5-397,h-62,794,48,PAPER,24)
	_text(w*.5-370,h-31,"It's in your ride book. A print is on its way to your cottage.",20,INK)
	_key(w*.5+264,h-38,"A" if pad else "Space","Ride on")

func _book(x: float,y: float):
	_panel(x+71,y+39,1138,580,Color("c28b51"),28)
	_panel(x+75,y+30,1130,580,PAPER,26)
	_panel(x+630,y+30,575,580,Color("fff9e9"),26)
	for i in 9:
		var at := Vector2(x+630,y+80+i*60)
		for side in [-1,1]:
			draw_circle(at+Vector2(side*15,0),6,Color("b2885e"),true,-1,true)
		draw_line(at-Vector2(16,0),at+Vector2(16,0),Color("edb668"),6,true)
		draw_line(at-Vector2(16,1),at+Vector2(16,-1),Color("fff2bf"),2,true)
	_text(x+113,y+88,"My Sunday ride",37,INK,true)
	_text(x+484,y+85,"%d / 10 met" % trip.friends.size(),20,JADE)
	_text(x+119,y+122,"N E I G H B O R S",15,JADE)
	_text(x+371,y+122,"S T O P S",15,JADE)
	for i in 12:
		var row := y+156+i*38
		var stop: Dictionary = trip.valley.stops[i] if i<10 else {}
		var here := trip.selected==i
		if here: _panel(x+106,row-27,490,37,PINE,16)
		var c := PAPER if here else INK
		var area: String = stop.area if i<10 else ("Swamp Rabbit Cafe" if i==10 else "Liberty Bridge")
		var who: String = stop.person.name if i<10 else ("Trail’s end" if i==10 else "Falls Park")
		if i<10:
			_stamp(stop.id,Vector2(x+128,row-8),32)
			if stop.id in trip.gifts: _flower(Vector2(x+573,row-8),11,HONEY)
			elif stop.id in trip.friends: draw_circle(Vector2(x+573,row-8),5,HONEY if here else JADE)
		else: _flower(Vector2(x+128,row-8),11,HONEY)
		_text(x+153,row,who,20,c)
		_text(x+371,row,area,19,PAPER if here else JADE)
	var sx := x+676
	if trip.page=="history":
		var stop: Dictionary = trip.valley.stops[trip.selected]
		_stamp(stop.id,Vector2(sx+39,y+108),78)
		_text(sx+97,y+99,"G R E E N V I L L E   H I S T O R Y",16,JADE)
		_text(sx+97,y+131,stop.area,24,INK,true)
		draw_multiline_string(header,Vector2(sx,y+221),stop.card.title,HORIZONTAL_ALIGNMENT_LEFT,474,34,-1,INK)
		draw_multiline_string(body,Vector2(sx,y+326),stop.card.detail,HORIZONTAL_ALIGNMENT_LEFT,475,23,-1,INK)
		_key(x+113,y+659,"B" if pad else "Esc","Back to my ride book",true)
		return
	_text(sx,y+86,"Bike & rider",32,INK,true)
	_flower(Vector2(sx+314,y+76),14,HONEY)
	_text(sx+337,y+83,str(trip.flowers)+" picked",20,JADE)
	# Crop the center of the same live viewport, preserving the bike's aspect ratio.
	var extent := Vector2(view.size)
	var crop := Vector2.ONE*extent.y*.85
	crop.x = minf(extent.x,crop.y*1.44)
	var preview := Vector2(crop.aspect()*199,199)
	var card := Rect2(Vector2(sx,y+107),Vector2(482,199))
	# The edge pixel includes the active lighting and fog color.
	draw_texture_rect_region(view.get_texture(),card,Rect2(extent*.06,Vector2.ONE))
	draw_texture_rect_region(view.get_texture(),Rect2(card.get_center()-preview*.5,preview),Rect2((extent-crop)*.5,crop))
	for i in trip.PALETTE.size():
		var dot := Vector2(sx+19+i*44,y+339)
		if i==trip.paint: draw_circle(dot,18,INK,true,-1,true)
		draw_circle(dot,14,Color(trip.PALETTE[i]) if i<=trip.gifts.size() else Color("e6ddc7"),true,-1,true)
		if i>trip.gifts.size(): draw_circle(dot,3,Color("b7aa8d"))
	_key(sx,y+388,"Left / right","Paint")
	_key(sx+177,y+388,"Y" if pad else "R","Outfit")
	_key(sx+323,y+388,"RB" if pad else "T",["Day","Sunset","Dusk"][trip.sun_time])
	draw_dashed_line(Vector2(sx,y+419),Vector2(sx+476,y+419),Color("decda8"),1.5,6)
	_text(sx,y+459,"Flowers for friends",26,INK,true)
	_text(sx+341,y+457,"%d / 10 gifts" % trip.gifts.size(),20,JADE)
	var tip := "Ring your bell near daisies and hop for the high ones. Give a friend three flowers, and you get a new paint color and a seat at the café."
	if trip.gifts.size()==10: tip = "Every color is yours, and your ten friends are at the café. Tea is on."
	if trip.picture: tip = "Every color is yours. The photo is from the long table at the café."
	draw_multiline_string(body,Vector2(sx,y+493),tip,HORIZONTAL_ALIGNMENT_LEFT,300 if trip.picture else 476,20,-1,INK)
	if trip.picture:
		var k := minf(size.x/1280.,size.y/720.)
		draw_set_transform(Vector2(sx+402,y+513)*k,.045,Vector2.ONE*k)
		_panel(-67,-45,134,94,Color("fffaf0"),4)
		draw_texture_rect(trip.picture,Rect2(-62,-40,124,83),false)
		draw_set_transform(Vector2.ZERO,0,Vector2.ONE*k)
	_text(sx,y+583,"© OpenStreetMap contributors   ·   Fictional conversations",16,JADE)
	_key(x+108,y+660,"D-pad" if pad else "Up / down","Choose",true)
	_key(x+305,y+660,"A" if pad else "Enter","Travel",true)
	var can_read: bool = trip.selected<10 and trip.valley.stops[trip.selected].id in trip.friends
	if can_read: _key(x+467,y+660,"X" if pad else "F","Read story",true)
	elif trip.selected<10: _text(x+467,y+667,"Say hello first",20,PAPER)      # no key: it would do nothing
	elif trip.selected==10 and trip.picture: _key(x+467,y+660,"X" if pad else "F","See the photo",true)
	_key(x+765,y+660,"B" if pad else "Esc","Resume",true)
	_key(x+961,y+660,"View" if pad else "Q","Save & exit",true)
