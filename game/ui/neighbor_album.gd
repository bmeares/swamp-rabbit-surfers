extends VBoxContainer
## Personal pages in the Free Play scrapbook. A portrait is a destination, not
## a fast travel shortcut. Leave the screen to ride the ordinary street network.
const N = preload("res://content/neighbor_visits.gd")
const ART = preload("res://ui/hud_art.gd")
const P = preload("res://ui/palette.gd")

class Portrait extends Button:
	var image: Texture2D
	var met: bool
	var active: bool
	var place: String
	var who: String
	var ink := P.INK
	func _init():
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for state in ["normal","hover","pressed","hover_pressed","focus","disabled"]:
			add_theme_stylebox_override(state, StyleBoxEmpty.new())
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)
	func _draw():
		var focus := has_focus() or is_hovered()
		var page := P.HONEY if focus else P.PAPER
		var box := ART.MENUS._box(page, Color.WHITE if focus else P.GOLD, 3 if focus else 1, 16, 0, 0)
		draw_style_box(box,Rect2(Vector2.ZERO,size))
		var caption := 52.0
		var radius := minf((size.y-caption-14)*0.5, size.x*0.37)
		var point := Vector2(size.x*0.5, (size.y-caption+3)*0.5)
		draw_circle(point+Vector2(0,2),radius+2,Color(P.LEATHER,0.16),true,-1,true)
		if image:
			draw_texture_rect(image, Rect2(point - Vector2.ONE * radius, Vector2.ONE * radius*2), false)
		if met or active:
			var at := point + Vector2(radius*.71,radius*.64)
			draw_circle(at,14.5,page,true,-1,true)
			draw_circle(at,12.2,P.LEATHER if active else P.MOSS,true,-1,true)
			ART.icon(self,at,"bike" if active else "check",18,P.PAPER)
		var name_size := 18 if size.x > 180 else 17
		while name_size > 12 and ART.bold().get_string_size(who,HORIZONTAL_ALIGNMENT_LEFT,-1,name_size).x > size.x-10: name_size -= 1
		draw_string(ART.bold(),Vector2(0,size.y-31),who,HORIZONTAL_ALIGNMENT_CENTER,size.x,name_size,ink)
		var line := "On your map" if active else place
		var px := 16 if size.x > 150 else 14
		while px > 12 and ART.body().get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x > size.x-8: px -= 1
		draw_string(ART.body(),Vector2(0,size.y-11),line,HORIZONTAL_ALIGNMENT_CENTER,size.x,px,P.LEATHER)

var book: Control
var content
var grid := GridContainer.new()
var scroll := ScrollContainer.new()
var caption := Label.new()
var info := Label.new()
var count := Label.new()
var selected := ""
var trip
const RIDE = preload("res://interact/river_ride.gd")

func _init(owner_book: Control):
	book = owner_book
	content = book.main.content
	name = "Neighbors"
	add_theme_constant_override("separation",8)
	var row := HBoxContainer.new()
	info.text = "Choose a neighbor to ride to."
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ART.type(info, ART.bold(),18,P.PAPER)
	row.add_child(info)
	ART.type(count,ART.bold(),17,P.HONEY)
	count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(count)
	add_child(row)
	ART.type(caption,ART.body(),17,P.GOLD)
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.name = "Portraits"
	grid.columns = 5
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation",10)
	grid.add_theme_constant_override("v_separation",10)
	scroll.add_child(grid)
	add_child(scroll)
	add_child(caption)
	var total := 0
	var interaction: Node = content.get_node_or_null("/root/Interact")
	if interaction and interaction.explore:
		var games = interaction.explore.minigames
		if games and is_instance_valid(games.outing) and not games.outing.closed:
			trip = games
	var slot: Dictionary = content.st()
	for id in N.STOPS:
		var b := Portrait.new()
		b.name = id
		b.who = content.npc(id).name
		b.place = N.STOPS[id].place
		b.met = N.met(slot,id)
		b.active = content.visiting == id
		if b.met: total += 1
		b.image = load("res://sunday/portraits/%s.png" % id)
		b.accessibility_name = ("Stop directions to " if b.active else "Ride to ") + b.who + ", " + b.place + (", met" if b.met else "")
		if id == RIDE.WHO and is_instance_valid(trip):
			b.place = "At The Commons" if trip.outing.done else "Riding with you"
			b.accessibility_name = b.who + ", " + b.place + (", open camera" if trip.outing.done else ", return to route")
		b.pressed.connect(_ride.bind(id))
		b.mouse_entered.connect(_describe.bind(id))
		b.focus_entered.connect(_describe.bind(id))
		grid.add_child(b)
	count.text = "%d / %d met" % [total, N.STOPS.size()]
	if total == N.STOPS.size(): count.text = "Everyone met!"
	if content.visiting != "": info.text = "Choose %s again to stop directions." % content.npc(content.visiting).name
	caption.text = "Say hello to collect a memory from each stop."
	scroll.resized.connect(_fit)
	_fit()

func _fit():
	var w := scroll.size.x
	grid.columns = 5 if w >= 766 else 3 if w >= 485 else 2 if w >= 292 else 1
	var h := clampf(floorf((scroll.size.y-12)*.5),116.0,214.0) if grid.columns == 5 else 146.0
	for b in grid.get_children(): b.custom_minimum_size.y = h

func _describe(id: String):
	if selected == id: return
	selected = id
	var b := grid.get_node(id) as Portrait
	if id == RIDE.WHO and is_instance_valid(trip):
		caption.text = "Open the camera for a postcard at The Commons." if trip.outing.done else "Mary is riding with you. Select her to follow the river route."
		return
	caption.text = N.STOPS[id].memory if b.met else "Say hello to %s at %s." % [b.who,b.place]

func _ride(id: String):
	if id == RIDE.WHO and is_instance_valid(trip) and is_instance_valid(trip.outing):
		if trip.outing.done:
			trip.ex.camera_from_book(book)
			return
		if not trip.is_guided(RIDE.ID): trip.toggle_pin(RIDE.ID)
		_resume()
		return
	if not content.guide_visit("" if content.visiting == id else id):
		caption.text = "They’ve stepped out for a moment. Try another visit."
		return
	_resume()

func _resume():
	var menus = book.main.menus
	book.close_book(false)
	menus.close_pause()
