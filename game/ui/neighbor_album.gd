extends VBoxContainer
## The book of neighbors in the Free Play scrapbook, and it fills up: everybody in Greenville, the ones she has met with their
## faces and hearts, the others as grey shapes. The page beside them says where somebody can be found at which time of the day
## and what they love, as far as she knows. Choosing somebody is a destination, not a fast travel shortcut: the book closes
## and she rides the ordinary street network. On a narrow window the page beside becomes the line below.
const N = preload("res://content/neighbor_visits.gd")
const ART = preload("res://ui/hud_art.gd")
const P = preload("res://ui/palette.gd")
const HEARTS = preload("res://content/hearts.gd")
const TOUCH = preload("res://ui/touch_controls.gd")
const RIDE = preload("res://interact/river_ride.gd")
const OUTLINES = preload("res://ui/neighbors/outlines.png")   # tools/neighbor_outlines.py, in the order of the ids
const CELL := 96.0
const SHADOW := Color("c3b08d")
# After the ten hosts of the town: everybody by where they spend the day, from the river outward, and the drivers last.
const TOWN := ["elena_rivera", "mateo_rivera", "ivy_rivera", "walt_pruitt", "gus_petrakis", "jo_pemberton",
	"hollis_kemp", "ana_beltran", "wes_lindqvist", "louise_farr", "dev_kapoor", "ted_albright",
	"benji_tran", "odessa_pike", "ray_mabry", "mira_castellanos", "rosa_alvarado", "grace_holloway", "tasha_grier", "otis_greer", "nan_whitaker",
	"marcus_bell", "tomas_ruiz", "sofia_marsh", "carlos_mendez",
	"june_okafor", "kim_yarbrough", "pearl_oakes", "nico_vance", "dale_whitlock", "hattie_sims",
	"priya_natarajan", "quinn_delgado", "frank_duckett", "bev_tolliver", "sam_hartsell", "abby_lusk",
	"carla_ayers", "lena_sorensen", "earl_maddox",
	"cab_darius", "cab_hannah", "cab_pete", "cab_marisol", "cab_jonah", "cab_tess", "trolley_driver"]
const TITLES := ["Ranger", "Coach"]
const WIDE := 860.0          # px: room for the page beside the faces
const PAGE := 344.0
const FACE := 95.0           # px a card may be narrow

class Portrait extends Button:
	var image: Texture2D
	var met: bool
	var active: bool
	var place: String
	var who: String          # the whole name
	var short: String        # what stands under the face
	var level := 0
	var cell := Rect2()      # their grey shape in OUTLINES
	var dp := 1.0
	func _init():
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for state in ["normal","hover","pressed","hover_pressed","focus","disabled"]:
			add_theme_stylebox_override(state, StyleBoxEmpty.new())
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)
		mouse_entered.connect(queue_redraw)
		mouse_exited.connect(queue_redraw)
	func _draw():
		var focus := has_focus() or is_hovered()
		var page := P.HONEY if focus else (P.PAPER if met else P.PAPER.lerp(P.OAT,.55))
		draw_style_box(ART.MENUS._box(page, Color.WHITE if focus else P.GOLD, 3 if focus else 1, 14, 0, 0),Rect2(Vector2.ZERO,size))
		var caption := 40.0*dp
		var radius := minf((size.y-caption-9*dp)*0.5, size.x*0.4)
		var at := Vector2(size.x*0.5, (size.y-caption+5*dp)*0.5)
		face(self,at,radius,image if met else null,cell)
		if active:
			var badge := at + Vector2(radius*.74,radius*.66)
			draw_circle(badge,12.5*dp,page,true,-1,true)
			draw_circle(badge,10.5*dp,P.LEATHER,true,-1,true)
			ART.icon(self,badge,"bike",15*dp,P.PAPER)
		var px := roundi(16*dp)
		while px > 11 and ART.bold().get_string_size(short,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x > size.x-8*dp: px -= 1
		draw_string(ART.bold(),Vector2(0,size.y-22*dp),short,HORIZONTAL_ALIGNMENT_CENTER,size.x,px,P.INK if met else P.LEATHER)
		if met: hearts(self,Vector2(size.x*.5,size.y-11*dp),10.5*dp,level)
	static func face(on: CanvasItem, at: Vector2, radius: float, picture: Texture2D, shape: Rect2):
		var box := Rect2(at-Vector2.ONE*radius,Vector2.ONE*radius*2)
		on.draw_circle(at+Vector2(0,radius*.03),radius*1.03,Color(P.LEATHER,0.16),true,-1,true)
		if picture:
			on.draw_texture_rect(picture,box,false)
			return
		on.draw_circle(at,radius,P.PAPER,true,-1,true)
		on.draw_circle(at,radius*.94,P.OAT,true,-1,true)
		on.draw_texture_rect_region(OUTLINES,box,shape,SHADOW)
	static func hearts(on: CanvasItem, middle: Vector2, px: float, full: int):
		for i in 5: on.draw_colored_polygon(HEARTS.outline(middle+Vector2((i-2)*px*1.25,0),px),HEARTS.FULL if i<full else Color(P.EDGE,.3))

var book: Control
var content
var friends: Node
var where: Node              # content/whereabouts.gd
var grid := GridContainer.new()
var scroll: ScrollContainer
var caption := Label.new()
var _summary := HBoxContainer.new()
var _details := VBoxContainer.new()
var info := Label.new()
var count := Label.new()
var page := PanelContainer.new()
var selected := ""
var trip
var dp := 1.0
var _picked := ""            # touch: the first tap looks, the second one goes
var _picture := Control.new()
var _name := Label.new()
var _hearts: Control
var _level := Label.new()
var _facts := VBoxContainer.new()
var _words := Label.new()
var _go := Button.new()

func _init(owner_book: Control):
	book = owner_book
	content = book.main.content
	friends = content.friends
	where = friends.whereabouts
	name = "Neighbors"
	add_theme_constant_override("separation",8)
	var row := HBoxContainer.new()
	info.text = "Choose a neighbor to ride to."
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_type(info, ART.bold(),18,P.PAPER)
	row.add_child(info)
	_type(count,ART.bold(),17,P.HONEY)
	count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(count)
	add_child(row)
	scroll = preload("res://ui/touch_scroll.gd").new() if TOUCH.wanted() else ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.name = "Portraits"
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation",roundi(8*dp))
	grid.add_theme_constant_override("v_separation",roundi(8*dp))
	scroll.add_child(grid)
	var spread := HBoxContainer.new()
	spread.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spread.add_theme_constant_override("separation",roundi(14*dp))
	spread.add_child(scroll)
	spread.add_child(page)
	add_child(spread)
	_type(caption,ART.body(),17,P.GOLD)
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_summary.add_theme_constant_override("separation",10)
	add_child(_summary)
	_summary.add_child(caption)
	if TOUCH.wanted(): scroll.show_position()
	_build_page()
	var interaction: Node = content.get_node_or_null("/root/Interact")
	if interaction and interaction.explore:
		var games = interaction.explore.minigames
		if games and is_instance_valid(games.outing) and not games.outing.closed:
			trip = games
	var total := 0
	var people := everybody()
	var cells: Array = content.data.npcs.npcs.map(func(n): return n.id)
	cells.sort()
	for id in people:
		var b := _portrait(id,cells.find(id))
		if b.met: total += 1
		grid.add_child(b)
	count.text = "You've met everybody!" if total == people.size() else "%d / %d met" % [total, people.size()]
	if going() != "" and _met(going()): info.text = "Choose %s again to stop directions." % content.npc(going()).name
	elif going() != "": info.text = "Choose the marked card again to stop directions."
	resized.connect(_fit)
	_fit()

# The book opens at whoever she is on the way to. The scrapbook puts the focus on the first card at the end of this frame,
# so this comes one call later.
func _ready():
	if where.heading_for() != "": (func(): _open_at.call_deferred(where.heading_for())).call_deferred()

func _open_at(id: String):
	if _card(id) and is_visible_in_tree(): _card(id).grab_focus()

func _type(l: Label, font: Font, px: int, color: Color): ART.type(l,font,roundi(px*dp),color)

# Nobody is ever missing: somebody new in the timetable comes after the ones listed here.
func everybody() -> Array:
	var all: Array = content.data.npcs.npcs.map(func(n): return n.id)
	var out: Array = (N.STOPS.keys()+TOWN).filter(func(id): return id in all)
	return out + all.filter(func(id): return id not in out)

func going() -> String:
	return content.visiting if content.visiting != "" else where.heading_for()

func _met(id: String) -> bool:
	return N.met(content.st(),id)

static func first_name(whole: String) -> String:
	var words := whole.split(" ")
	return words[1] if words.size() > 2 and words[0] in TITLES else whole if words.size() > 2 else words[0]

func _portrait(id: String, cell: int) -> Portrait:
	var b := Portrait.new()
	b.name = id
	b.dp = dp
	b.met = _met(id)
	b.active = going() == id
	b.level = friends.level(id)
	b.cell = Rect2(Vector2(cell%8,cell/8)*CELL,Vector2.ONE*CELL)
	b.image = load("res://sunday/portraits/%s.png" % id) if b.met else null
	b.who = content.npc(id).name
	b.short = first_name(b.who)
	if id in ["ray_mabry","trolley_driver"]: b.short = "Ray " + b.who.get_slice(" ",1).left(1) + "."   # there are two of him
	var days: Array = where.days(id)
	b.place = days[0][1] if not days.is_empty() else ""
	var known: bool = b.met or N.STOPS.has(id)
	b.accessibility_name = ("" if friends.is_driver(id) else "Stop directions to " if b.active else "Ride to ") + (b.who if known else "somebody you haven’t met") + ", " + b.place + (", met" if b.met else "")
	if not known: b.short = "?"
	if id == RIDE.WHO and is_instance_valid(trip):
		b.place = "At The Commons" if trip.outing.done else "Riding with you"
		b.accessibility_name = b.who + ", " + b.place + (", open camera" if trip.outing.done else ", return to route")
	b.pressed.connect(_choose.bind(id))
	b.mouse_entered.connect(_describe.bind(id))
	b.focus_entered.connect(_describe.bind(id))
	return b

# --- the page beside the faces ----------------------------------------------------------------------------------------------
func _build_page():
	page.name = "Page"
	page.custom_minimum_size.x = PAGE*dp
	page.add_theme_stylebox_override("panel",ART.sign(P.PAPER,18,roundi(18*dp),roundi(12*dp)))
	var column := _details
	column.add_theme_constant_override("separation",roundi(4*dp))
	page.add_child(column)
	_picture.custom_minimum_size.y = 150*dp
	_picture.draw.connect(_draw_picture)
	column.add_child(_picture)
	_type(_name,ART.heading(),25,P.INK)
	column.add_child(_name)
	var friendship := HBoxContainer.new()
	friendship.alignment = BoxContainer.ALIGNMENT_CENTER
	friendship.add_theme_constant_override("separation",roundi(9*dp))
	column.add_child(friendship)
	_hearts = HEARTS.new(16.0*dp)
	_hearts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hearts.custom_minimum_size = Vector2(_hearts.heart*5+_hearts.gap*4,_hearts.heart)
	friendship.add_child(_hearts)
	_type(_level,ART.bold(),16,P.MOSS)
	friendship.add_child(_level)
	_facts.add_theme_constant_override("separation",roundi(1*dp))
	_facts.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_facts)
	_type(_words,ART.body(),16,P.LEATHER)
	column.add_child(_words)
	for l in [_name,_words]:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# For the mouse and a finger. With keys and a gamepad the card itself is the button.
	_go.name = "Go"
	_go.focus_mode = Control.FOCUS_NONE
	_go.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	P.primary_button(_go,dp)
	_go.add_theme_font_size_override("font_size",roundi(18*dp))
	_go.custom_minimum_size.y = 46
	_go.pressed.connect(func(): if not selected.is_empty(): _ride(selected))
	column.add_child(_go)

func _draw_picture():
	var b := _card(selected)
	if b: Portrait.face(_picture,_picture.size*.5,_picture.size.y*.48,b.image,b.cell)

func _card(id: String) -> Portrait:
	return grid.get_node_or_null(NodePath(id)) as Portrait if id != "" else null

func _fact(what: String, text: String, tint := P.INK):
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation",roundi(8*dp))
	var key := Label.new()
	key.text = what
	_type(key,ART.bold(),15,P.MOSS)
	key.custom_minimum_size.x = 108*dp
	key.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.add_child(key)
	var value := Label.new()
	value.text = text
	value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_type(value,ART.body(),16,tint)
	line.add_child(value)
	_facts.add_child(line)

func _fill_page(id: String):
	var b := _card(id)
	var known: bool = b.met or N.STOPS.has(id)
	_picture.queue_redraw()
	_name.text = b.who if known else "Somebody new"
	_hearts.get_parent().visible = b.met
	_hearts.set_value(friends.level(id),friends.progress(id))
	_level.text = friends.level_name(id)
	for c in _facts.get_children():
		_facts.remove_child(c)
		c.queue_free()
	for d in where.days(id): _fact(d[0],d[1])
	if b.met:
		var loves: Array = friends.known_loves(id)
		_fact("Loves",", ".join(PackedStringArray(loves)) if not loves.is_empty() else "Bring a gift and find out.",P.INK if not loves.is_empty() else P.LEATHER)
	_words.text = _remembered(id,b)
	_go.visible = not friends.is_driver(id)
	_go.disabled = where.now(id) == ""
	_go.text = "Stop directions" if b.active else "Ride there" if not _go.disabled else "Not out right now"
	if id == RIDE.WHO and is_instance_valid(trip): _go.text = "Open the camera" if trip.outing.done else "Back to the ride"

# The last thing they said to her. The ten have a sentence of their own for the book.
func _remembered(id: String, b: Portrait) -> String:
	if N.STOPS.has(id): return N.STOPS[id].memory if b.met else "Say hello to %s." % b.who
	if not b.met: return friends.small_talk.hint(id)
	var last: String = friends.small_talk.last_words(id)
	return "“%s”" % last if last != "" else ""

func _fit():
	var wide: bool = size.x >= WIDE*dp and book.area.size.y >= 440.
	page.visible = wide
	_summary.visible = not wide
	var action_row: Control = _details if wide else _summary
	if _go.get_parent()!=action_row: _go.reparent(action_row,false)
	_go.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var room := size.x-(PAGE+14)*dp if wide else size.x
	grid.columns = clampi(floori((room+8*dp)/((FACE+8)*dp)),1,12)
	for b in grid.get_children(): b.custom_minimum_size.y = 128*dp

func _describe(id: String):
	if selected == id: return
	selected = id
	_fill_page(id)
	var b := _card(id)
	if id == RIDE.WHO and is_instance_valid(trip):
		caption.text = "Open the camera for a postcard at The Commons." if trip.outing.done else "Mary is riding with you. Select her to follow the river route."
		_words.text = caption.text
		return
	var facts: Array = where.days(id).map(func(d): return "%s: %s" % d)
	if b.met and not friends.known_loves(id).is_empty(): facts.append("Loves: " + ", ".join(PackedStringArray(friends.known_loves(id))))
	caption.text = "%s. %s." % [_name.text, ". ".join(PackedStringArray(facts))]

func _choose(id: String):
	if TOUCH.wanted() and _picked != id:   # a finger cannot hover: the first tap looks
		_picked = id
		_describe(id)
		return
	_ride(id)

func _ride(id: String):
	if id == RIDE.WHO and is_instance_valid(trip) and is_instance_valid(trip.outing):
		if trip.outing.done:
			trip.ex.camera_from_book(book)
			return
		if not trip.is_guided(RIDE.ID): trip.toggle_pin(RIDE.ID)
		_resume()
		return
	if friends.is_driver(id):
		info.text = "Ray drives the trolley on Main Street. Hop on when it stops." if id == "trolley_driver" else "Call a Bike Taxi downtown, or walk up to one."
		return
	var stop := going() == id
	var ok: bool = content.guide_visit("" if stop else id) if N.STOPS.has(id) else where.ride_to("" if stop else id)
	if not ok:
		info.text = "They’ve stepped out for a moment. Try another visit." if N.STOPS.has(id) \
			else "%s not out right now. Look at the times and come back." % (first_name(_card(id).who) + " is" if _met(id) else "They’re")
		return
	_resume()

func _resume():
	var menus = book.main.menus
	book.close_book(false)
	menus.close_pause()
