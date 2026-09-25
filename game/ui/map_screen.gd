# M: top-down map drawn at runtime from world.json (parks, river, roads, trail) plus landmark pins.
# Click / tap anywhere -> travel(world XZ); pick a landmark in the search list -> travel there.
# main.gd owns the rules (blocked during mini-games) and the terrain-height teleport.
extends Control

signal travel(xz: Vector2)

var w: Dictionary
var world_rect: Rect2          # world XZ covered (the heightmap extent)
var pins := []                 # [name, Vector2 xz]
var search := LineEdit.new()
var list := ItemList.new()
var shown := []                # pins currently in the list
var areas := []                # [name, xz] iconic neighborhoods (labels on the map)
var park_list := []            # places.json parks
var park_found := Callable()   # name -> bool (content.gd save state)
var park_filter := OptionButton.new()
var park_items := ItemList.new()
var park_count := Label.new()

func setup(world: Dictionary, rect: Rect2, lms: Dictionary, extra := [], hoods := {}, found := Callable()):
	w = world
	world_rect = rect
	park_found = found
	for np in hoods.get("neighborhoods", []):
		areas.append([np.name, Vector2(np.c[0], np.c[1])])
	park_list = hoods.get("parks", [])
	extra = extra + areas.map(func(a): return [a[0] + " (neighborhood)", a[1]]) + hoods.get("plats", []).map(func(pl): return [pl.name, Vector2(pl.c[0], pl.c[1])]) \
		+ park_list.map(func(pk): return [pk.display + " (park)", Vector2(pk.c[0], pk.c[1])])
	pins = lms.keys().map(func(k): return [lms[k].name, Vector2(lms[k].x, lms[k].z)]) + extra  # extra: [name, xz] (tower top)
	pins.sort_custom(func(a, b): return a[0] < b[0])
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var side := VBoxContainer.new()
	side.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	side.offset_left = -300
	search.placeholder_text = "Search landmarks"
	search.text_changed.connect(func(_t): _filter())
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.item_activated.connect(func(i): travel.emit(shown[i][1]))
	list.item_clicked.connect(func(i, _p, _b): travel.emit(shown[i][1]))
	var close := Button.new()
	close.text = "Close (M)"
	close.pressed.connect(func(): visible = false)
	for cl in ["all", "pocket", "neighborhood", "community", "regional"]:
		park_filter.add_item("Parks: " + cl)
	park_filter.item_selected.connect(func(_i): refresh_parks())
	park_items.custom_minimum_size.y = 180
	park_items.item_activated.connect(func(i): travel.emit(_park_shown[i]))
	var phone := Button.new()  # crowd/: call a Bike Taxi
	phone.text = "Call a Bike Taxi"
	phone.pressed.connect(func(): if has_node("/root/Crowd"): get_node("/root/Crowd").open_phone())
	for c in [search, list, park_count, park_filter, park_items, phone, close]:
		side.add_child(c)
	add_child(side)
	_filter()

var _park_shown := []
# Parks checklist: found / total for the chosen class, found ones ticked
func refresh_parks():
	park_items.clear()
	_park_shown.clear()
	var cl := park_filter.get_item_text(park_filter.selected).trim_prefix("Parks: ")
	var sel := park_list.filter(func(pk): return cl == "all" or pk["class"] == cl)
	var n := 0
	for pk in sel:
		var got: bool = park_found.is_valid() and park_found.call(pk.name)
		n += int(got)
		park_items.add_item(("[x] " if got else "[ ] ") + pk.display)
		_park_shown.append(Vector2(pk.c[0], pk.c[1]))
	park_count.text = "Parks found %d / %d" % [n, sel.size()]

func _filter():
	list.clear()
	shown = pins.filter(func(p): return search.text == "" or search.text.to_lower() in p[0].to_lower())
	for p in shown:
		list.add_item(p[0])

# Map area: the largest world_rect-shaped box left of the side panel.
func map_rect() -> Rect2:
	var avail := Vector2(maxf(size.x - 320, 100), maxf(size.y - 20, 100))
	var s := minf(avail.x / world_rect.size.x, avail.y / world_rect.size.y)
	return Rect2(Vector2(10, 10), world_rect.size * s)

func to_world(p: Vector2) -> Vector2:
	var r := map_rect()
	return world_rect.position + (p - r.position) / r.size * world_rect.size

func to_map(xz: Vector2) -> Vector2:
	var r := map_rect()
	return r.position + (xz - world_rect.position) / world_rect.size * r.size

func _gui_input(e):
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and map_rect().has_point(e.position):
		travel.emit(to_world(e.position))
		accept_event()

func _notification(what):
	if what == NOTIFICATION_RESIZED or what == NOTIFICATION_VISIBILITY_CHANGED:
		queue_redraw()
		if visible:
			refresh_parks()

# ponytail: canvas items retain these commands, so the ~7k polylines cost only when resized/opened.
func _draw():
	if w.is_empty() or not visible:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.6))
	draw_rect(map_rect(), Color("#A3BC64"))
	for p in w.parks:
		var pts := PackedVector2Array(p.map(func(q): return to_map(Vector2(q[0], q[1]))))
		if pts.size() >= 3 and not Geometry2D.triangulate_polygon(pts).is_empty():
			draw_colored_polygon(pts, Color("#659751"))
	for layer in [[w.river, Color("#43868A"), 3.0], [w.roads.map(func(r): return r.pts), Color("#343D44"), 1.0],
			[w.get("runways", []).map(func(r): return r.pts), Color("#2B3136"), 3.0], [w.trail, Color("#E0A030"), 2.0]]:
		for line in layer[0]:
			if line.size() >= 2:
				draw_polyline(PackedVector2Array(line.map(func(q): return to_map(Vector2(q[0], q[1])))), layer[1], layer[2])
	var font := get_theme_default_font()
	for a in areas:  # neighborhood names
		draw_string(font, to_map(a[1]) - Vector2(30, 0), a[0].to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 1, 1, 0.55))
	for pk in park_list:
		draw_circle(to_map(Vector2(pk.c[0], pk.c[1])), 2.5, Color("#9BE07A") if park_found.is_valid() and park_found.call(pk.name) else Color("#3E6B2E"))
	for p in pins:
		var at := to_map(p[1])
		draw_circle(at, 4, Color("#DFA63D"))
		draw_string(font, at + Vector2(6, 4), p[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
